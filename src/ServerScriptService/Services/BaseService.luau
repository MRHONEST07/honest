--!strict
-- Manages 12 Expandable 3-Floor Bases, Owner Collision Groups, Pedestal Unlocking, VIP/Rebirth Visuals & Auto Pulse Turret

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)

local BaseService = {}

local baseOwners: {[number]: number} = {} -- BaseIndex -> UserId
local userToBase: {[number]: number} = {} -- UserId -> BaseIndex
local baseModels: {[number]: Model} = {}

local function setupCollisionGroups()
	for i = 1, 12 do
		local pGroup = "BaseOwner_" .. i
		local wGroup = "BaseShield_" .. i
		pcall(function() PhysicsService:RegisterCollisionGroup(pGroup) end)
		pcall(function() PhysicsService:RegisterCollisionGroup(wGroup) end)
	end
	for i = 1, 12 do
		-- Owner passes right through their own shield wall; everyone else collides!
		pcall(function()
			PhysicsService:CollisionGroupSetCollidable("BaseOwner_" .. i, "BaseShield_" .. i, false)
		end)
	end
end

function BaseService.GetBaseModel(baseIndex: number): Model?
	return baseModels[baseIndex]
end

function BaseService.GetPlayerBaseIndex(player: Player): number
	return userToBase[player.UserId] or 0
end

function BaseService.GetPlayerBaseModel(player: Player): Model?
	local idx = userToBase[player.UserId]
	return idx and baseModels[idx] or nil
end

function BaseService.GetBaseOwnerUserId(baseIndex: number): number
	return baseOwners[baseIndex] or 0
end

function BaseService.GetUnlockedSlotCount(prof: DataProfileService.PlayerProfile): number
	local reb = prof.RebirthLevel or 0
	local maxFloorSlots = reb >= 2 and 24 or (reb >= 1 and 16 or 8)
	local baseUnlocked = 4 + (prof.Upgrades.PedestalSlots or 0) * 2
	return math.min(maxFloorSlots, baseUnlocked)
end

local charDescConns: {[number]: RBXScriptConnection} = {}

function BaseService.SetCharacterCollisionGroup(player: Player, baseIndex: number)
	local char = player.Character
	if not char or baseIndex <= 0 then return end
	local groupName = "BaseOwner_" .. baseIndex
	for _, desc in char:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CollisionGroup = groupName
		end
	end
	-- Keep applying owner CollisionGroup when ApplyDescriptionAsync adds new avatar limbs/accessories!
	if charDescConns[player.UserId] then
		charDescConns[player.UserId]:Disconnect()
	end
	charDescConns[player.UserId] = char.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			desc.CollisionGroup = groupName
		end
	end)
end

function BaseService.UpdateCharacterTitle(player: Player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	local prof = DataProfileService.GetProfile(player)
	if not head or not prof then return end

	local old = head:FindFirstChild("TitleBillboard")
	if old then old:Destroy() end

	local titleText = ""
	local titleColor = Color3.fromRGB(0, 245, 255)
	if prof.RebirthLevel > 0 then
		local tier = GameConfig.RebirthTiers[math.min(prof.RebirthLevel, #GameConfig.RebirthTiers)]
		if tier then
			titleText = string.format("[%s • R%d]", tier.Title, prof.RebirthLevel)
			titleColor = tier.TitleColor
		end
	end
	if prof.OwnedPasses.VIP then
		titleText = "[VIP] " .. titleText
		if prof.RebirthLevel == 0 then
			titleColor = Color3.fromRGB(255, 215, 65)
		end
	end
	if titleText == "" then return end

	local bb = Instance.new("BillboardGui")
	bb.Name = "TitleBillboard"
	bb.Size = UDim2.new(8, 0, 1.8, 0)
	bb.StudsOffset = Vector3.new(0, 2.6, 0)
	bb.MaxDistance = 120
	bb.Parent = head

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = titleText
	lbl.TextColor3 = titleColor
	lbl.TextStrokeTransparency = 0.2
	lbl.TextScaled = true
	lbl.Parent = bb
end

function BaseService.RefreshBaseVisuals(player: Player)
	local idx = userToBase[player.UserId]
	local base = idx and baseModels[idx]
	local prof = DataProfileService.GetProfile(player)
	local meta = DataProfileService.GetMeta(player)
	if not base or not prof or not meta then return end

	base:SetAttribute("OwnerUserId", player.UserId)
	base:SetAttribute("OwnerName", player.DisplayName)
	base:SetAttribute("RebirthLevel", prof.RebirthLevel)
	base:SetAttribute("TurretLevel", prof.Upgrades.AutoTurret or 0)

	-- Header sign
	local lintel = base:FindFirstChild("DoorLintel")
	local sg = lintel and lintel:FindFirstChild("BaseHeaderSign")
	local fr = sg and sg:FindFirstChildOfClass("Frame")
	local ownerLbl = fr and fr:FindFirstChild("OwnerLabel") :: TextLabel?
	if ownerLbl then
		local vipPrefix = prof.OwnedPasses.VIP and "[VIP] " or ""
		ownerLbl.Text = string.format("BASE #%d  |  %s%s (R%d)", idx, vipPrefix, player.DisplayName, prof.RebirthLevel)
		if prof.OwnedPasses.VIP then
			ownerLbl.TextColor3 = Color3.fromRGB(255, 215, 65)
		end
	end

	-- VIP Gold Trim
	if prof.OwnedPasses.VIP then
		local ltrim = base:FindFirstChild("LintelTrim") :: BasePart?
		if ltrim then ltrim.Color = Color3.fromRGB(255, 210, 50) end
	end

	-- Floor 2 & 3 Rebirth Expansion Gates
	local f2 = base:FindFirstChild("Floor2Expansion")
	local f2Gate = f2 and f2:FindFirstChild("Floor2LockGate") :: BasePart?
	if f2Gate then
		local unlocked = prof.RebirthLevel >= 1
		f2Gate.CanCollide = not unlocked
		f2Gate.Transparency = unlocked and 1 or 0.45
	end
	local f3 = base:FindFirstChild("Floor3Expansion")
	local f3Gate = f3 and f3:FindFirstChild("Floor3LockGate") :: BasePart?
	if f3Gate then
		local unlocked = prof.RebirthLevel >= 2
		f3Gate.CanCollide = not unlocked
		f3Gate.Transparency = unlocked and 1 or 0.45
	end

	-- Auto Pulse Turret visibility
	local turret = base:FindFirstChild("AutoSlowTurret") :: BasePart?
	if turret then
		local tLv = prof.Upgrades.AutoTurret or 0
		turret.Transparency = tLv >= 1 and 0.05 or 0.85
		turret.Color = tLv >= 3 and Color3.fromRGB(255, 215, 50) or (tLv >= 2 and Color3.fromRGB(210, 65, 255) or Color3.fromRGB(255, 55, 90))
	end

	-- Unlocked Pedestals
	local unlockedCount = BaseService.GetUnlockedSlotCount(prof)
	local peds = base:FindFirstChild("Pedestals")
	if peds then
		for slot = 1, 24 do
			local ped = peds:FindFirstChild("Pedestal_" .. slot)
			if ped then
				local isUnlocked = slot <= unlockedCount
				ped:SetAttribute("Unlocked", isUnlocked)
				local plinth = ped:FindFirstChild("Plinth")
				local trim = ped:FindFirstChild("PlinthTrim") :: BasePart?
				local bb = plinth and plinth:FindFirstChild("PedestalInfo")
				local bg = bb and bb:FindFirstChildOfClass("Frame")
				local title = bg and bg:FindFirstChild("TitleLabel") :: TextLabel?
				local rate = bg and bg:FindFirstChild("RateLabel") :: TextLabel?
				local data = prof.Pedestals[tostring(slot)]
				if not data or not data.Item then
					if trim then
						trim.Color = isUnlocked and Color3.fromRGB(0, 240, 255) or Color3.fromRGB(70, 75, 95)
					end
					if title then
						title.Text = isUnlocked and ("SLOT #" .. slot .. " (EMPTY)") or ("SLOT #" .. slot .. " (LOCKED)")
					end
					if rate then
						if isUnlocked then
							rate.Text = "Place Relic Here"
						elseif slot > 16 then
							rate.Text = "Requires Rebirth 2 + Expand"
						elseif slot > 8 then
							rate.Text = "Requires Rebirth 1 + Expand"
						else
							rate.Text = "Buy Expand Pedestals"
						end
					end
				end
			end
		end
	end

	BaseService.UpdateCharacterTitle(player)
end

function BaseService.TeleportToOwnBase(player: Player)
	local base = BaseService.GetPlayerBaseModel(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not base or not root then return end
	local spawnPad = base:FindFirstChild("SpawnPad") :: BasePart?
	if spawnPad then
		local targetCF = CFrame.lookAt(spawnPad.Position + Vector3.new(0, 3.6, 0), spawnPad.Position + Vector3.new(0, 3.6, -40))
		MovementAuthorityService.AllowTeleport(player, targetCF.Position)
		root.CFrame = targetCF
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

function BaseService.AssignBase(player: Player): number
	if userToBase[player.UserId] then
		return userToBase[player.UserId]
	end
	local chosen = 0
	-- Prefer center-ish bases first for best sightlines on small servers!
	local order = {6, 7, 5, 8, 4, 9, 3, 10, 2, 11, 1, 12}
	for _, idx in order do
		if not baseOwners[idx] or baseOwners[idx] == 0 then
			chosen = idx
			break
		end
	end
	if chosen == 0 then return 0 end

	baseOwners[chosen] = player.UserId
	userToBase[player.UserId] = chosen

	local meta = DataProfileService.GetMeta(player)
	if meta then
		meta.BaseIndex = chosen
	end

	BaseService.RefreshBaseVisuals(player)
	BaseService.SetCharacterCollisionGroup(player, chosen)
	return chosen
end

function BaseService.ReleaseBase(player: Player)
	if charDescConns[player.UserId] then
		charDescConns[player.UserId]:Disconnect()
		charDescConns[player.UserId] = nil
	end
	local idx = userToBase[player.UserId]
	if not idx then return end
	baseOwners[idx] = 0
	userToBase[player.UserId] = nil

	local base = baseModels[idx]
	if not base then return end
	base:SetAttribute("OwnerUserId", 0)
	base:SetAttribute("OwnerName", "")
	base:SetAttribute("ShieldEndTime", 0)
	base:SetAttribute("NewbieEndTime", 0)

	local shieldWall = base:FindFirstChild("ShieldWall") :: BasePart?
	if shieldWall then
		shieldWall.CanCollide = false
		shieldWall.Transparency = 0.92
	end
	local lintel = base:FindFirstChild("DoorLintel")
	local sg = lintel and lintel:FindFirstChild("BaseHeaderSign")
	local fr = sg and sg:FindFirstChildOfClass("Frame")
	if fr then
		local ol = fr:FindFirstChild("OwnerLabel") :: TextLabel?
		local sl = fr:FindFirstChild("ShieldLabel") :: TextLabel?
		if ol then ol.Text = "BASE #" .. idx .. "  |  AVAILABLE" end
		if sl then sl.Text = "OPEN" end
	end

	-- Clear displayed relic models
	local peds = base:FindFirstChild("Pedestals")
	if peds then
		for _, ped in peds:GetChildren() do
			local disp = ped:FindFirstChild("DisplayedRelic")
			if disp then disp:Destroy() end
			local plinth = ped:FindFirstChild("Plinth")
			local bb = plinth and plinth:FindFirstChild("PedestalInfo")
			local bg = bb and bb:FindFirstChildOfClass("Frame")
			if bg then
				local slot = ped:GetAttribute("SlotIndex") or 1
				local tl = bg:FindFirstChild("TitleLabel") :: TextLabel?
				local rl = bg:FindFirstChild("RateLabel") :: TextLabel?
				local bl = bg:FindFirstChild("BankLabel") :: TextLabel?
				if tl then tl.Text = "SLOT #" .. tostring(slot) .. " (EMPTY)" end
				if rl then rl.Text = "Place Relic Here" end
				if bl then bl.Text = "$0" end
			end
		end
	end
end

function BaseService.IsPointInsideBase(baseIndex: number, pos: Vector3): boolean
	local base = baseModels[baseIndex]
	local floor = base and base:FindFirstChild("Floor1") :: BasePart?
	if not floor then return false end
	return math.abs(pos.X - floor.Position.X) <= 23.5 and pos.Z >= 55.2 and pos.Z <= 96
end

function BaseService.Start()
	setupCollisionGroups()

	local world = workspace:WaitForChild("World")
	local basesFolder = world:WaitForChild("Bases")
	for i = 1, 12 do
		local b = basesFolder:FindFirstChild("Base_" .. i) :: Model?
		if b then
			baseModels[i] = b
			baseOwners[i] = 0
			local wall = b:FindFirstChild("ShieldWall") :: BasePart?
			if wall then
				wall.CollisionGroup = "BaseShield_" .. i
			end
		end
	end

	-- Auto Pulse Turret Defense Loop (slows & marks raiders inside bases with AutoTurret >= 1!)
	local turretLastAlert: {[number]: number} = {}
	task.spawn(function()
		local beamRe = RS.Remotes:WaitForChild("BaseTurretBeam") :: RemoteEvent
		while true do
			task.wait(0.8)
			local now = workspace:GetServerTimeNow()
			for idx = 1, 12 do
				local ownerId = baseOwners[idx]
				if not ownerId or ownerId == 0 then continue end
				local owner = Players:GetPlayerByUserId(ownerId)
				local ownerProf = owner and DataProfileService.GetProfile(owner)
				local turretLv = ownerProf and (ownerProf.Upgrades.AutoTurret or 0) or 0
				if turretLv < 1 then continue end

				local base = baseModels[idx]
				local turret = base and base:FindFirstChild("AutoSlowTurret") :: BasePart?
				if not turret then continue end

				for _, intruder in Players:GetPlayers() do
					if intruder.UserId == ownerId then continue end
					local char = intruder.Character
					local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not root then continue end
					if BaseService.IsPointInsideBase(idx, root.Position) then
						local iMeta = DataProfileService.GetMeta(intruder)
						if iMeta then
							iMeta.SlowedUntil = math.max(iMeta.SlowedUntil, now + 1.5 + turretLv * 0.6)
							beamRe:FireAllClients(turret.Position, root.Position, turret.Color)
							if owner and (now - (turretLastAlert[ownerId] or 0)) > 6 then
								turretLastAlert[ownerId] = now
								DataProfileService.Notify(owner, "ALERT! " .. intruder.DisplayName .. " is inside your base! Turret slowing them!", "Warning", 4)
							end
						end
					end
				end
			end
		end
	end)
end

return BaseService
