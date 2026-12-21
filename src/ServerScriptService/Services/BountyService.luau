--!strict
-- Single Writer: Original Neon Black Market Electronic Bounty System
-- Manages rolling cash Bounty Pool, Street Cut bonus, Delivery Dividends, Safe Zone Launder,
-- AI Enforcer Drones, Telegraphed Sky-Lock Lasers, Sky Beacons & PvP Bounty Takedowns.
-- Zero circular requires: PvEGuardService registers enforcerHitHandler during Start().

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local BountyConfig = require(RS.Config.BountyConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local FormatUtil = require(RS.Shared.FormatUtil)
local DataProfileService = require(script.Parent.DataProfileService)
local Analytics = require(SSS:WaitForChild("Analytics"))

type DroneEntry = {
	Model: Model,
	Pos: Vector3,
	OrbitSign: number,
}

type BountyRecord = {
	Bounty: number,
	CloakJammed: boolean,
	LastBroadcastTier: number,
	LastSurvivedWaveId: number,
	SafeZoneSince: number,
	NextLaserAt: number,
	LastEnforcerHitAt: number,
	Drones: {DroneEntry},
}

local BountyService = {}

local records: {[number]: BountyRecord} = {}
local enforcerHitHandler: ((player: Player, origin: Vector3, reason: string, pushVel: Vector3) -> ())? = nil
local hazardsFolder: Folder? = nil

function BountyService.SetEnforcerHitHandler(fn: (player: Player, origin: Vector3, reason: string, pushVel: Vector3) -> ())
	enforcerHitHandler = fn
end

local function ensureHazardsFolder(): Folder?
	if hazardsFolder and hazardsFolder.Parent then
		return hazardsFolder
	end
	local world = workspace:FindFirstChild("World")
	hazardsFolder = world and world:FindFirstChild("RuntimeHazards") :: Folder?
	return hazardsFolder
end

local function getOrCreateRecord(uid: number): BountyRecord
	local rec = records[uid]
	if not rec then
		rec = {
			Bounty = 0,
			CloakJammed = false,
			LastBroadcastTier = 0,
			LastSurvivedWaveId = -1,
			SafeZoneSince = 0,
			NextLaserAt = 0,
			LastEnforcerHitAt = 0,
			Drones = {},
		}
		records[uid] = rec
	end
	return rec
end

local function despawnDrones(rec: BountyRecord)
	for _, d in rec.Drones do
		if d.Model and d.Model.Parent then
			d.Model:Destroy()
		end
	end
	table.clear(rec.Drones)
end

local function buildDroneModel(ownerName: string, idx: number, color: Color3): Model
	local m = Instance.new("Model")
	m.Name = string.format("EnforcerDrone_%s_%d", ownerName, idx)

	local body = Instance.new("Part")
	body.Name = "Chassis"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(4.2, 3.0, 4.2)
	body.Color = Color3.fromRGB(22, 28, 44)
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CastShadow = false
	body.Parent = m
	m.PrimaryPart = body

	local ring = Instance.new("Part")
	ring.Name = "HaloRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.45, 6.4, 6.4)
	ring.CFrame = CFrame.Angles(0, 0, math.rad(90))
	ring.Color = color
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.25
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Parent = m

	local eye = Instance.new("Part")
	eye.Name = "VisorEye"
	eye.Size = Vector3.new(2.2, 0.9, 1.0)
	eye.CFrame = CFrame.new(0, 0.1, -1.9)
	eye.Color = Color3.fromRGB(255, 48, 82)
	eye.Material = Enum.Material.Neon
	eye.Anchored = true
	eye.CanCollide = false
	eye.CanQuery = false
	eye.CanTouch = false
	eye.CastShadow = false
	eye.Parent = m

	local bb = Instance.new("BillboardGui")
	bb.Name = "DroneTag"
	bb.Size = UDim2.new(6.8, 0, 1.5, 0)
	bb.StudsOffset = Vector3.new(0, 3.4, 0)
	bb.MaxDistance = 180
	bb.Parent = body

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(14, 18, 32)
	lbl.BackgroundTransparency = 0.2
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = "ENFORCER DRONE"
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.3
	lbl.TextScaled = true
	lbl.Parent = bb
	Instance.new("UICorner", lbl).CornerRadius = UDim.new(0.25, 0)

	return m
end

local function pivotDrone(entry: DroneEntry, pos: Vector3, lookAtPos: Vector3, color: Color3?)
	entry.Pos = pos
	local dir = lookAtPos - pos
	local flat = Vector3.new(dir.X, 0, dir.Z)
	local baseCF = (flat.Magnitude > 0.1)
		and CFrame.lookAt(pos, pos + flat)
		or CFrame.new(pos)
	local body = entry.Model:FindFirstChild("Chassis") :: BasePart?
	local ring = entry.Model:FindFirstChild("HaloRing") :: BasePart?
	local eye = entry.Model:FindFirstChild("VisorEye") :: BasePart?
	if body then body.CFrame = baseCF end
	if ring then
		ring.CFrame = baseCF * CFrame.Angles(0, 0, math.rad(90))
		if color then ring.Color = color end
	end
	if eye then eye.CFrame = baseCF * CFrame.new(0, 0.1, -1.9) end
end

local function isTopBountyUser(uid: number): boolean
	local myRec = records[uid]
	if not myRec or myRec.Bounty < 1500 then
		return false
	end
	local topUid = uid
	local topVal = myRec.Bounty
	for otherUid, otherRec in records do
		if otherRec.Bounty > topVal then
			topVal = otherRec.Bounty
			topUid = otherUid
		end
	end
	return topUid == uid
end

local function updateCharacterBountyVisuals(player: Player, rec: BountyRecord)
	local char = player.Character
	if not char then return end
	local old = char:FindFirstChild("NeonBountyVisual")
	if old then old:Destroy() end

	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	root:SetAttribute("BountyAmount", rec.Bounty)
	root:SetAttribute("BountyCloakJammed", rec.CloakJammed)

	if rec.Bounty <= 0 or rec.CloakJammed then
		return
	end

	local tier = BountyConfig.GetTierForBounty(rec.Bounty)
	if not tier then return end

	local folder = Instance.new("Folder")
	folder.Name = "NeonBountyVisual"
	folder.Parent = char

	local bb = Instance.new("BillboardGui")
	bb.Name = "BountyPriceTag"
	bb.Size = UDim2.new(9.6, 0, 2.5, 0)
	bb.StudsOffset = Vector3.new(0, 7.8, 0)
	bb.MaxDistance = 360
	bb.AlwaysOnTop = false
	bb.Adornee = root
	bb.Parent = folder

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(12, 16, 30)
	bg.BackgroundTransparency = 0.12
	bg.Parent = bb
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0.24, 0)
	local st = Instance.new("UIStroke", bg)
	st.Color = tier.Color
	st.Thickness = 2.6

	local t1 = Instance.new("TextLabel")
	t1.Size = UDim2.fromScale(0.94, 0.54)
	t1.Position = UDim2.fromScale(0.03, 0.05)
	t1.BackgroundTransparency = 1
	t1.Font = Enum.Font.GothamBlack
	t1.Text = FormatUtil.Cash(rec.Bounty) .. " BOUNTY"
	t1.TextColor3 = tier.Accent
	t1.TextScaled = true
	t1.Parent = bg

	local t2 = Instance.new("TextLabel")
	t2.Size = UDim2.fromScale(0.94, 0.36)
	t2.Position = UDim2.fromScale(0.03, 0.58)
	t2.BackgroundTransparency = 1
	t2.Font = Enum.Font.GothamBold
	t2.Text = string.format("%s · +%d%% BM CUT", tier.Tag, math.floor(tier.StreetCut * 100 + 0.5))
	t2.TextColor3 = tier.Color
	t2.TextScaled = true
	t2.Parent = bg

	if tier.BeamHeight > 0 then
		local width = (tier.MinBounty >= 15000) and 3.6 or 2.4
		local beam = Instance.new("Part")
		beam.Name = "BountySkyBeam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(tier.BeamHeight, width, width)
		beam.CFrame = root.CFrame * CFrame.new(0, tier.BeamHeight * 0.5 + 3.0, 0) * CFrame.Angles(0, 0, math.rad(90))
		beam.Color = tier.Color
		beam.Material = Enum.Material.Neon
		beam.Transparency = (tier.MinBounty >= 15000) and 0.42 or 0.56
		beam.Anchored = false
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Massless = true

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = beam
		weld.Parent = beam
		beam.Parent = folder
	end
end

local function syncPlayer(player: Player, rec: BountyRecord)
	local re = RS.Remotes:FindFirstChild("BountySync") :: RemoteEvent?
	if not re or not player.Parent then return end
	local tier = BountyConfig.GetTierForBounty(rec.Bounty)
	re:FireClient(player, {
		Bounty = rec.Bounty,
		Tag = tier and tier.Tag or "",
		StreetCut = tier and tier.StreetCut or 0,
		LaunderPayout = rec.Bounty > 0 and math.max(50, math.floor(rec.Bounty * BountyConfig.LaunderRate)) or 0,
		CloakJammed = rec.CloakJammed,
		ActiveDrones = #rec.Drones,
		IsTopTarget = isTopBountyUser(player.UserId),
	})
end

local function syncAllTopFlags()
	for _, p in Players:GetPlayers() do
		local rec = records[p.UserId]
		if rec and rec.Bounty > 0 then
			syncPlayer(p, rec)
		end
	end
end

function BountyService.GetBounty(player: Player): number
	local rec = records[player.UserId]
	return rec and rec.Bounty or 0
end

function BountyService.GetStreetCutBonus(player: Player): number
	local rec = records[player.UserId]
	if not rec or rec.Bounty <= 0 then
		return 0
	end
	local tier = BountyConfig.GetTierForBounty(rec.Bounty)
	return tier and tier.StreetCut or 0
end

function BountyService.AddBounty(player: Player, amount: number, reason: string?)
	if amount <= 0 then return end
	local rec = getOrCreateRecord(player.UserId)
	local prevBounty = rec.Bounty
	local prevTierIdx = BountyConfig.GetTierIndex(prevBounty)
	rec.Bounty = math.min(BountyConfig.MaxBounty, math.floor(rec.Bounty + amount))
	local newTierIdx = BountyConfig.GetTierIndex(rec.Bounty)
	local tier = BountyConfig.GetTierForBounty(rec.Bounty)

	if tier and newTierIdx > prevTierIdx then
		if tier.ServerAlert and newTierIdx > rec.LastBroadcastTier then
			rec.LastBroadcastTier = newTierIdx
			DataProfileService.Broadcast(
				string.format("%s: %s now has a %s BOUNTY (+%d%% BM CUT)!", tier.Tag, player.DisplayName, FormatUtil.Cash(rec.Bounty), math.floor(tier.StreetCut * 100 + 0.5)),
				(tier.MinBounty >= 15000) and "Secret" or "Banner",
				5.5
			)
			DataProfileService.FireVFX(nil, "BountyAlert", player.UserId, rec.Bounty)
		else
			DataProfileService.Notify(
				player,
				string.format("%s: Bounty %s (+%d%% BM Cut)%s!", tier.Tag, FormatUtil.Cash(rec.Bounty), math.floor(tier.StreetCut * 100 + 0.5), reason and (" · " .. reason) or ""),
				"Warning",
				3.8
			)
			DataProfileService.FireVFX(player, "BountyAlert", player.UserId, rec.Bounty)
		end
	elseif reason then
		DataProfileService.Notify(
			player,
			string.format("Bounty +%s -> %s (%s)", FormatUtil.Cash(amount), FormatUtil.Cash(rec.Bounty), reason),
			"Info",
			2.8
		)
	end

	updateCharacterBountyVisuals(player, rec)
	syncAllTopFlags()
end

function BountyService.AwardDeliveryDividend(player: Player): number
	local rec = records[player.UserId]
	if not rec or rec.Bounty <= 0 then
		return 0
	end
	local prof = DataProfileService.GetProfile(player)
	if not prof then return 0 end

	local dividend = math.max(25, math.floor(rec.Bounty * BountyConfig.DeliveryDividendRate))
	prof.Coins += dividend
	prof.TotalEarned += dividend
	Analytics.LogSource(player, "Coins", dividend, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "BountyDividend")
	DataProfileService.Notify(player, string.format("BOUNTY DIVIDEND! +%s bonus cash for hauling hot loot home!", FormatUtil.Cash(dividend)), "Success", 4.0)
	return dividend
end

function BountyService.AwardTsunamiSurvivalBonus(player: Player, waveId: number)
	local rec = records[player.UserId]
	if not rec or rec.Bounty <= 0 or rec.LastSurvivedWaveId == waveId then
		return
	end
	rec.LastSurvivedWaveId = waveId
	local surge = math.min(BountyConfig.TsunamiSurvivalCap, math.max(150, math.floor(rec.Bounty * BountyConfig.TsunamiSurvivalRate)))
	BountyService.AddBounty(player, surge, "Survived Tsunami")
end

function BountyService.HandleLaunderRequest(player: Player): boolean
	local rec = records[player.UserId]
	if not rec or rec.Bounty <= 0 then
		DataProfileService.Notify(player, "No active Bounty to launder!", "Info", 2.5)
		return false
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or root.Position.Z < -2 then
		DataProfileService.Notify(player, "Reach the Safe Zone (Z >= 0) to launder your Bounty!", "Warning", 3.0)
		return false
	end
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end

	local payout = math.max(50, math.floor(rec.Bounty * BountyConfig.LaunderRate))
	prof.Coins += payout
	prof.TotalEarned += payout
	Analytics.LogSource(player, "Coins", payout, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "BountyLaunder")

	rec.Bounty = 0
	rec.CloakJammed = false
	rec.LastBroadcastTier = 0
	rec.SafeZoneSince = 0
	despawnDrones(rec)
	updateCharacterBountyVisuals(player, rec)
	DataProfileService.FireVFX(player, "BountyLaunder", root.Position, payout)
	DataProfileService.Notify(player, string.format("LAUNDERED %s CASH! Bounty & Drones cleared!", FormatUtil.Cash(payout)), "Success", 4.5)
	DataProfileService.SyncClient(player)
	syncPlayer(player, rec)
	syncAllTopFlags()
	return true
end

function BountyService.TryClaimBounty(hunter: Player, target: Player): number
	local rec = records[target.UserId]
	if not rec or rec.Bounty <= 0 then
		return 0
	end
	local bounty = rec.Bounty
	local hProf = DataProfileService.GetProfile(hunter)
	if hProf then
		hProf.Coins += bounty
		hProf.TotalEarned += bounty
		Analytics.LogSource(hunter, "Coins", bounty, hProf.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "BountyHunter")
		DataProfileService.SyncClient(hunter)
	end

	local tRoot = target.Character and target.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	DataProfileService.FireVFX(hunter, "BountyClaimed", tRoot and tRoot.Position or Vector3.zero, bounty)
	DataProfileService.Notify(hunter, string.format("BOUNTY CLAIMED! +%s for zapping %s!", FormatUtil.Cash(bounty), target.DisplayName), "Success", 4.5)

	if bounty >= 5000 then
		DataProfileService.Broadcast(
			string.format("%s cashed in %s's %s BOUNTY!", hunter.DisplayName, target.DisplayName, FormatUtil.Cash(bounty)),
			"Success",
			4.5
		)
	end

	rec.Bounty = 0
	rec.CloakJammed = false
	rec.LastBroadcastTier = 0
	rec.SafeZoneSince = 0
	despawnDrones(rec)
	updateCharacterBountyVisuals(target, rec)
	syncPlayer(target, rec)
	syncAllTopFlags()
	return bounty
end

function BountyService.SetCloakJammed(player: Player, jammed: boolean)
	local rec = records[player.UserId]
	if not rec or rec.CloakJammed == jammed then return end
	rec.CloakJammed = jammed
	updateCharacterBountyVisuals(player, rec)
	syncPlayer(player, rec)
end

function BountyService.ClearOnKO(player: Player, reason: string?)
	local rec = getOrCreateRecord(player.UserId)
	local hadBounty = rec.Bounty > 0
	rec.Bounty = 0
	rec.CloakJammed = false
	rec.LastBroadcastTier = 0
	rec.SafeZoneSince = 0
	despawnDrones(rec)
	updateCharacterBountyVisuals(player, rec)
	if hadBounty and reason then
		DataProfileService.Notify(player, string.format("Bounty wiped (%s)!", reason), "Info", 3.0)
	end
	syncPlayer(player, rec)
	syncAllTopFlags()
end

function BountyService.StudioCycleBounty(player: Player)
	local rec = getOrCreateRecord(player.UserId)
	if rec.Bounty < 1500 then
		rec.Bounty = 0
		BountyService.AddBounty(player, 2000, "Studio Drone Test")
	elseif rec.Bounty < 5000 then
		BountyService.AddBounty(player, 6000 - rec.Bounty, "Studio High Target Test")
	elseif rec.Bounty < 15000 then
		BountyService.AddBounty(player, 18000 - rec.Bounty, "Studio Apex Bounty Test")
	else
		BountyService.ClearOnKO(player, "Studio Reset")
	end
end

local function applyEnforcerFine(player: Player, rec: BountyRecord)
	local fine = math.floor(rec.Bounty * BountyConfig.EnforcerFineRate)
	if fine > 0 then
		rec.Bounty = math.max(0, rec.Bounty - fine)
		updateCharacterBountyVisuals(player, rec)
		syncPlayer(player, rec)
	end
end

function BountyService.Start()
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			task.delay(0.2, function()
				local rec = records[player.UserId]
				if rec and player.Parent then
					updateCharacterBountyVisuals(player, rec)
					syncPlayer(player, rec)
				end
			end)
		end)
		task.delay(1.5, function()
			if player.Parent then
				syncPlayer(player, getOrCreateRecord(player.UserId))
			end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local rec = records[player.UserId]
		if rec then
			despawnDrones(rec)
		end
		records[player.UserId] = nil
	end)

	-- 10Hz AI Enforcer Drone Pursuit & Telegraphed Sky-Lock Laser Loop
	local dt = 0.1
	task.spawn(function()
		while true do
			task.wait(dt)
			local now = workspace:GetServerTimeNow()
			local hFolder = ensureHazardsFolder()

			for _, player in Players:GetPlayers() do
				local rec = records[player.UserId]
				if not rec then continue end
				if rec.Bounty <= 0 then
					if #rec.Drones > 0 then despawnDrones(rec) end
					continue
				end

				local tier = BountyConfig.GetTierForBounty(rec.Bounty)
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if not tier or not root or not hum or hum.Health <= 0 then
					continue
				end

				local pos = root.Position
				local inSafe = pos.Z >= -4

				if inSafe then
					if rec.SafeZoneSince == 0 then
						rec.SafeZoneSince = now
					end
					-- Hold drones strictly north of Z = -12 and despawn after 8s safe
					if (now - rec.SafeZoneSince) >= BountyConfig.DroneSafeDespawnSec then
						if #rec.Drones > 0 then
							despawnDrones(rec)
							syncPlayer(player, rec)
						end
					else
						for i, d in rec.Drones do
							local ang = now * 1.4 + i * math.pi
							local holdPos = Vector3.new(pos.X + math.cos(ang) * 18, math.max(8, pos.Y + 6), -14 - math.abs(math.sin(ang)) * 10)
							pivotDrone(d, d.Pos:Lerp(holdPos, 0.18), pos, tier.Color)
						end
					end
					continue
				end

				-- In Loot Zones / Whitebox track
				rec.SafeZoneSince = 0
				local desired = tier.DroneCount
				if #rec.Drones ~= desired then
					while #rec.Drones > desired do
						local rem = table.remove(rec.Drones)
						if rem and rem.Model then rem.Model:Destroy() end
					end
					if hFolder then
						while #rec.Drones < desired do
							local idx = #rec.Drones + 1
							local dm = buildDroneModel(player.Name, idx, tier.Color)
							local spawnPos = pos + Vector3.new((idx == 1 and -24 or 24), 10, 26)
							dm.Parent = hFolder
							local entry: DroneEntry = {
								Model = dm,
								Pos = spawnPos,
								OrbitSign = (idx == 1) and -1 or 1,
							}
							pivotDrone(entry, spawnPos, pos, tier.Color)
							table.insert(rec.Drones, entry)
						end
					end
					syncPlayer(player, rec)
				end

				local inWB = TsunamiConfig.IsInWhiteboxX(pos)
				local sheltered = inWB and (TsunamiConfig.FindContainingShelter(pos) ~= nil)
				local cloaked = rec.CloakJammed

				for i, d in rec.Drones do
					local targetPos: Vector3
					if cloaked then
						local ang = now * 1.2 + i * math.pi
						targetPos = pos + Vector3.new(math.cos(ang) * 28, 10, math.sin(ang) * 28)
					elseif sheltered then
						local ang = now * 1.5 + i * math.pi
						targetPos = pos + Vector3.new(math.cos(ang) * 26, 9, math.sin(ang) * 26)
					else
						local flankX = (desired >= 2) and (d.OrbitSign * 10) or 0
						local targetY = inWB and (TsunamiConfig.GetFloorYAtZ(pos.Z) + 4.8) or (pos.Y + 3.5)
						targetPos = Vector3.new(pos.X + flankX * 0.25, targetY, pos.Z)
					end

					local delta = targetPos - d.Pos
					local dist = delta.Magnitude
					local nextPos: Vector3
					if dist > 0.2 then
						local step = math.min(dist, tier.DroneSpeed * dt)
						nextPos = d.Pos + delta.Unit * step
					else
						nextPos = targetPos
					end
					-- Enforce Safe Zone frontier Z <= -12
					if nextPos.Z > -12 then
						nextPos = Vector3.new(nextPos.X, nextPos.Y, -12)
					end
					pivotDrone(d, nextPos, pos, tier.Color)

					if not cloaked and not sheltered and (now - rec.LastEnforcerHitAt) >= BountyConfig.DroneHitCooldownSec then
						local dx, dz = pos.X - nextPos.X, pos.Z - nextPos.Z
						local dy = math.abs(pos.Y - nextPos.Y)
						if (dx * dx + dz * dz) <= (5.2 * 5.2) and dy <= 8.0 then
							rec.LastEnforcerHitAt = now
							local pushDir = Vector3.new(dx, 0, dz)
							pushDir = (pushDir.Magnitude > 0.2) and pushDir.Unit or Vector3.new(0, 0, 1)
							applyEnforcerFine(player, rec)
							DataProfileService.FireVFX(player, "BountyDroneHit", pos)
							if enforcerHitHandler then
								enforcerHitHandler(player, nextPos, "Black Market Enforcer Drone", pushDir * 44 + Vector3.new(0, 30, 0))
							end
						end
					end
				end

				-- Telegraphed Sky-Lock Laser Strike for High Target / Apex Bounty
				if tier.LaserInterval > 0 and not cloaked and not sheltered then
					if rec.NextLaserAt <= 0 then
						rec.NextLaserAt = now + tier.LaserInterval * 0.7
					elseif now >= rec.NextLaserAt then
						rec.NextLaserAt = now + tier.LaserInterval
						local floorY = inWB and TsunamiConfig.GetFloorYAtZ(pos.Z) or math.max(0, pos.Y - 3)
						local strikePos = Vector3.new(pos.X, floorY, pos.Z)
						local radius = BountyConfig.LaserRadius
						DataProfileService.FireVFX(nil, "BountyLaserTelegraph", strikePos, radius, BountyConfig.LaserTelegraphSec)

						task.delay(BountyConfig.LaserTelegraphSec, function()
							DataProfileService.FireVFX(nil, "BountyLaserStrike", strikePos, radius)
							if not player.Parent then return end
							local curRec = records[player.UserId]
							local cRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
							local cHum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
							if not curRec or curRec.Bounty <= 0 or curRec.CloakJammed or not cRoot or not cHum or cHum.Health <= 0 then
								return
							end
							local cPos = cRoot.Position
							if cPos.Z >= -4 then return end
							if TsunamiConfig.IsInWhiteboxX(cPos) and TsunamiConfig.FindContainingShelter(cPos) ~= nil then
								return
							end
							local hDist = Vector3.new(cPos.X - strikePos.X, 0, cPos.Z - strikePos.Z).Magnitude
							if hDist <= radius and math.abs(cPos.Y - strikePos.Y) <= 14 then
								local pushDir = Vector3.new(cPos.X - strikePos.X, 0, cPos.Z - strikePos.Z)
								pushDir = (pushDir.Magnitude > 0.2) and pushDir.Unit or Vector3.new(0, 0, 1)
								applyEnforcerFine(player, curRec)
								DataProfileService.FireVFX(player, "BountyDroneHit", cPos)
								if enforcerHitHandler then
									enforcerHitHandler(player, strikePos, "Sky-Lock Bounty Laser", pushDir * 52 + Vector3.new(0, 34, 0))
								end
							end
						end)
					end
				end
			end
		end
	end)
end

return BountyService
