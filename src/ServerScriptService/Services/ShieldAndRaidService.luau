--!strict
-- 60s-120s Laser Shield Door Locks, 5-Min Newbie Absolute Shield, PvP Base Raiding & 25% Abyss Scrap Compensation

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local RelicConfig = require(RS.Config.RelicConfig)
local UpgradeConfig = require(RS.Config.UpgradeConfig)
local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local CurrencyAnalytics = require(SSS.Analytics.Currency)
local OnboardingAnalytics = require(SSS.Analytics.Onboarding)
local CustomAnalytics = require(SSS.Analytics.Custom)

local ShieldAndRaidService = {}

local SHIELD_REARM_COOLDOWN = 20
local SHIELD_TOGGLE_COOLDOWN = 3

function ShieldAndRaidService.IsBaseProtected(baseIndex: number): (boolean, boolean, number)
	local ownerId = BaseService.GetBaseOwnerUserId(baseIndex)
	if ownerId == 0 then return false, false, 0 end
	local meta = DataProfileService.GetMetaByUserId(ownerId)
	if not meta then return false, false, 0 end
	if meta.ShieldManualOff then return false, false, 0 end

	local now = workspace:GetServerTimeNow()
	if now < meta.NewbieEndTime then
		return true, true, meta.NewbieEndTime - now
	end
	if now < meta.ShieldEndTime then
		return true, false, meta.ShieldEndTime - now
	end
	return false, false, 0
end

function ShieldAndRaidService.ActivateShield(player: Player, extraSeconds: number?): boolean
	local prof = DataProfileService.GetProfile(player)
	local meta = DataProfileService.GetMeta(player)
	if not prof or not meta then return false end

	local now = workspace:GetServerTimeNow()
	if extraSeconds and extraSeconds > 0 then
		meta.ShieldManualOff = false
		meta.ShieldEndTime = math.max(now, meta.ShieldEndTime) + extraSeconds
		meta.ShieldCooldownUntil = meta.ShieldEndTime + SHIELD_REARM_COOLDOWN
	else
		if now < meta.ShieldCooldownUntil then
			local waitSec = math.ceil(meta.ShieldCooldownUntil - now)
			DataProfileService.Notify(player, string.format("Shield recharging! Vulnerable window: %ds left.", waitSec), "Warning", 2.5)
			return false
		end
		local baseDur = UpgradeConfig.GetShieldDuration(prof.Upgrades.ShieldDuration or 0, prof.RebirthLevel or 0)
		meta.ShieldManualOff = false
		meta.ShieldEndTime = now + baseDur
		meta.ShieldCooldownUntil = meta.ShieldEndTime + SHIELD_REARM_COOLDOWN
	end

	local remaining = math.floor(math.max(meta.ShieldEndTime, meta.NewbieEndTime) - now + 0.5)
	DataProfileService.Notify(player, string.format("LASER SHIELD ON (%ds)! You can walk right through; rivals are blocked!", remaining), "Success", 3)

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	local base = BaseService.GetPlayerBaseModel(player)
	local wall = base and base:FindFirstChild("ShieldWall") :: BasePart?
	if wall then
		wall.CanCollide = true
		wall.Transparency = 0.45
	end
	if vfx and wall then
		vfx:FireAllClients("ShieldLocked", wall.Position)
	end

	DataProfileService.SyncClient(player)
	return true
end

function ShieldAndRaidService.ToggleShield(player: Player)
	local meta = DataProfileService.GetMeta(player)
	if not meta then return end
	local baseIdx = BaseService.GetPlayerBaseIndex(player)
	if baseIdx <= 0 then return end

	local now = workspace:GetServerTimeNow()
	if now < meta.ShieldToggleCooldownUntil then
		DataProfileService.Notify(player, string.format("Shield switch cooling down (%ds)!", math.ceil(meta.ShieldToggleCooldownUntil - now)), "Info", 2)
		return
	end

	local protected = ShieldAndRaidService.IsBaseProtected(baseIdx)
	if protected then
		-- Turn Laser Shield OFF immediately (timer keeps ticking — cannot be reset by toggling!)
		meta.ShieldManualOff = true
		meta.ShieldToggleCooldownUntil = now + SHIELD_TOGGLE_COOLDOWN
		local base = BaseService.GetBaseModel(baseIdx)
		local wall = base and base:FindFirstChild("ShieldWall") :: BasePart?
		if wall then
			wall.CanCollide = false
			wall.Transparency = 0.94
		end
		DataProfileService.Notify(player, "LASER SHIELD TURNED OFF! Timer continues ticking; re-lock only resumes remaining time.", "Info", 3)
		DataProfileService.SyncClient(player)
	elseif now < meta.NewbieEndTime or now < meta.ShieldEndTime then
		-- Resume ONLY the remaining duration on the running shield timer (zero infinite reset!)
		meta.ShieldManualOff = false
		meta.ShieldToggleCooldownUntil = now + SHIELD_TOGGLE_COOLDOWN
		local rem = math.max(meta.NewbieEndTime - now, meta.ShieldEndTime - now)
		local base = BaseService.GetBaseModel(baseIdx)
		local wall = base and base:FindFirstChild("ShieldWall") :: BasePart?
		if wall then
			wall.CanCollide = true
			wall.Transparency = 0.45
		end
		local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
		if vfx and wall then
			vfx:FireAllClients("ShieldLocked", wall.Position)
		end
		DataProfileService.Notify(player, string.format("LASER SHIELD RESUMED (%ds left)!", math.ceil(rem)), "Success", 3)
		DataProfileService.SyncClient(player)
	else
		if ShieldAndRaidService.ActivateShield(player) then
			meta.ShieldToggleCooldownUntil = now + SHIELD_TOGGLE_COOLDOWN
		end
	end
end

-- Neon Blackout Global Event: immediately slash every non-newbie base's active shield by 60s!
function ShieldAndRaidService.ApplyBlackoutShieldCut()
	local now = workspace:GetServerTimeNow()
	for _, p in Players:GetPlayers() do
		local meta = DataProfileService.GetMeta(p)
		if meta and now >= meta.NewbieEndTime and meta.ShieldEndTime > now then
			meta.ShieldEndTime = math.max(now, meta.ShieldEndTime - 60)
			meta.ShieldCooldownUntil = meta.ShieldEndTime + SHIELD_REARM_COOLDOWN
			DataProfileService.SyncClient(p)
		end
	end
end

-- Tactical Shield Pulse Dev Product (enforces 15m target immunity & NEVER affects Newbie Shields!)
function ShieldAndRaidService.BreakNearestRivalShield(attacker: Player): boolean
	local char = attacker.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return false end

	local now = workspace:GetServerTimeNow()
	local bestTarget: Player? = nil
	local bestDist = math.huge

	for _, rival in Players:GetPlayers() do
		if rival == attacker then continue end
		local rMeta = DataProfileService.GetMeta(rival)
		if not rMeta or rMeta.BaseIndex == 0 then continue end
		if now < rMeta.NewbieEndTime then continue end -- Newbie absolute immunity!
		if now < rMeta.ShieldBreakImmunityUntil then continue end -- 15m anti-bullying immunity!
		if now >= rMeta.ShieldEndTime then continue end -- Already open!
		local base = BaseService.GetBaseModel(rMeta.BaseIndex)
		local floor = base and base:FindFirstChild("Floor1") :: BasePart?
		if floor then
			local d = (floor.Position - root.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestTarget = rival
			end
		end
	end

	if not bestTarget then
		DataProfileService.Notify(attacker, "No eligible shielded rival base nearby (Newbie & 15m immunity active)!", "Warning", 4)
		return false
	end

	local tMeta = DataProfileService.GetMeta(bestTarget)
	if tMeta then
		tMeta.ShieldEndTime = 0
		tMeta.ShieldCooldownUntil = now + SHIELD_REARM_COOLDOWN
		tMeta.ShieldBreakImmunityUntil = now + 900 -- 15-minute target immunity!
		DataProfileService.Notify(attacker, "SHIELD BROKEN! " .. bestTarget.DisplayName .. "'s base is wide open!", "Success", 4.5)
		DataProfileService.Notify(bestTarget, "WARNING! " .. attacker.DisplayName .. " pulsed your shield! (15m pulse immunity granted!)", "Warning", 5)
		DataProfileService.SyncClient(bestTarget)
		return true
	end
	return false
end

-- PvP Base Raid Steal handler (invoked when rival triggers PedestalPrompt inside an unlocked base!)
local function handleRaidSteal(thief: Player, baseIndex: number, slotIndex: number): boolean
	local ownerId = BaseService.GetBaseOwnerUserId(baseIndex)
	if ownerId == 0 or ownerId == thief.UserId then return false end

	local protected, isNewbie, rem = ShieldAndRaidService.IsBaseProtected(baseIndex)
	if protected then
		if isNewbie then
			DataProfileService.Notify(thief, "Blocked! This player is protected by the 5-Minute Newbie Shield!", "Warning", 3)
		else
			DataProfileService.Notify(thief, string.format("Base Shield is LOCKED (%ds left)!", math.ceil(rem)), "Warning", 2.5)
		end
		return false
	end

	local victim = Players:GetPlayerByUserId(ownerId)
	local victimProf = DataProfileService.GetProfileByUserId(ownerId)
	local base = BaseService.GetBaseModel(baseIndex)
	if not victimProf or not base then return false end

	local key = tostring(slotIndex)
	local pData = victimProf.Pedestals[key]
	if not pData or not pData.Item then
		DataProfileService.Notify(thief, "Nothing on this pedestal to steal!", "Info", 2)
		return false
	end

	local stolenItem = pData.Item
	local entry: CarryAndHatchService.CarriedEntry = {
		Uid = stolenItem.Uid,
		RelicId = stolenItem.RelicId,
		Mutations = stolenItem.Mutations,
		IsRustShell = false, -- Already hatched!
		Zone = "Zone2",
		StolenFromUserId = ownerId,
		StolenFromSlot = slotIndex,
	}

	if not CarryAndHatchService.AddCarriedRelic(thief, entry) then
		return false
	end

	-- Remove from victim's pedestal (bank any accumulated stored cash for fairness!)
	if pData.StoredCash > 0 then
		victimProf.Coins += pData.StoredCash
		victimProf.TotalEarned += pData.StoredCash
	end
	victimProf.Pedestals[key] = nil
	CarryAndHatchService.RenderPedestalItem(base, slotIndex, nil)

	-- Instant 25% Abyss Scrap Compensation for victim!
	local val = FormatUtil.GetRelicMarketValue(stolenItem.RelicId, stolenItem.Mutations)
	local scrapComp = math.max(15, math.floor(val * GameConfig.ScrapCompensationRate))
	victimProf.Scrap += scrapComp

	local def = RelicConfig.ById[stolenItem.RelicId]
	local relicName = def and def.Name or "Relic"

	if victim then
		CurrencyAnalytics.LogSource(victim, "AbyssScrap", scrapComp, victimProf.Scrap, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "RaidScrapInsurance")
		DataProfileService.Notify(victim, string.format("RAID ALERT! %s stole your %s! Zap them with [1] Stun Baton! (+%d Scrap insurance!)", thief.DisplayName, relicName, scrapComp), "Warning", 6)
		DataProfileService.SyncClient(victim)
	end

	DataProfileService.Notify(thief, "HEIST! Stole " .. relicName .. "! Sprint back to YOUR base to secure it!", "Success", 4.5)
	CustomAnalytics.Log(thief, "BaseRaidSteal", 1, "Rarity - " .. (def and def.Rarity or "Common"))

	local thiefProf = DataProfileService.GetProfile(thief)
	if thiefProf and thiefProf.OnboardingStep < 7 then
		thiefProf.OnboardingStep = 7
		OnboardingAnalytics.LogStep(thief, 7)
		local ob = RS.Remotes:FindFirstChild("OnboardingSync") :: RemoteEvent?
		if ob then ob:FireClient(thief, 7, BaseService.GetPlayerBaseIndex(thief)) end
	end

	return true
end

local function applyShieldVisuals(base: Model, wall: BasePart?, shieldLbl: TextLabel?, protected: boolean, isNewbie: boolean, rem: number)
	local lockBtn = base:FindFirstChild("ShieldLockButton")
	local lockPrompt = lockBtn and lockBtn:FindFirstChild("LockShieldPrompt") :: ProximityPrompt?
	if lockPrompt then
		lockPrompt.ActionText = protected and "Turn Shield OFF" or "Lock Laser Shield"
		lockPrompt.ObjectText = protected and "Open Your Door" or "Protect Your Base"
	end

	if wall then
		wall.CanCollide = protected
		if isNewbie then
			wall.Color = Color3.fromRGB(72, 196, 255)
			wall.Transparency = 0.45
		elseif protected then
			wall.Color = Color3.fromRGB(68, 224, 138)
			wall.Transparency = 0.45
		else
			wall.Color = Color3.fromRGB(255, 92, 108)
			wall.Transparency = 0.94
		end
	end

	if shieldLbl then
		if isNewbie then
			shieldLbl.Text = "NEWBIE: " .. FormatUtil.Time(rem)
			shieldLbl.TextColor3 = Color3.fromRGB(70, 225, 255)
		elseif protected then
			shieldLbl.Text = "LOCKED: " .. math.ceil(rem) .. "s"
			shieldLbl.TextColor3 = Color3.fromRGB(70, 255, 150)
		else
			shieldLbl.Text = "UNLOCKED!"
			shieldLbl.TextColor3 = Color3.fromRGB(255, 85, 100)
		end
	end
end

function ShieldAndRaidService.Start()
	CarryAndHatchService.SetRaidStealHandler(handleRaidSteal)

	-- Base Shield Lock ProximityPrompt
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "LockShieldPrompt" then
			local btn = prompt.Parent
			local base = btn and btn.Parent
			if not base or not base:IsA("Model") then return end
			if base:GetAttribute("OwnerUserId") ~= player.UserId then
				DataProfileService.Notify(player, "You can only control YOUR own base shield!", "Warning", 2.5)
				return
			end
			ShieldAndRaidService.ToggleShield(player)
		end
	end)

	-- Quick Toggle Shield action [L]
	local actionRe = RS.Remotes:WaitForChild("ActionRequest") :: RemoteEvent
	actionRe.OnServerEvent:Connect(function(player: Player, action: string)
		if action == "LockShield" then
			local base = BaseService.GetPlayerBaseModel(player)
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if base and root then
				local wall = base:FindFirstChild("ShieldWall") :: BasePart?
				if wall and (root.Position - wall.Position).Magnitude <= 85 then
					ShieldAndRaidService.ToggleShield(player)
				else
					DataProfileService.Notify(player, "Get closer to your Base to toggle the Laser Shield!", "Info", 2.5)
				end
			end
		end
	end)

	-- 0.5s Shield Visual & Anti-Intrusion Enforcement Loop
	task.spawn(function()
		while true do
			task.wait(0.5)
			for idx = 1, 12 do
				local base = BaseService.GetBaseModel(idx)
				if not base then continue end
				local ownerId = BaseService.GetBaseOwnerUserId(idx)
				local wall = base:FindFirstChild("ShieldWall") :: BasePart?
				local lintel = base:FindFirstChild("DoorLintel")
				local sg = lintel and lintel:FindFirstChild("BaseHeaderSign")
				local fr = sg and sg:FindFirstChildOfClass("Frame")
				local shieldLbl = fr and fr:FindFirstChild("ShieldLabel") :: TextLabel?

				if ownerId == 0 then
					if wall then
						wall.CanCollide = false
						wall.Transparency = 0.94
					end
					continue
				end

				local protected, isNewbie, rem = ShieldAndRaidService.IsBaseProtected(idx)
				base:SetAttribute("ShieldProtected", protected)
				applyShieldVisuals(base, wall, shieldLbl, protected, isNewbie, rem)

				-- Eject any rival who is inside a protected base (zero wall-clipping!)
				if protected then
					local floor = base:FindFirstChild("Floor1") :: BasePart?
					if floor then
						for _, p in Players:GetPlayers() do
							if p.UserId == ownerId then continue end
							local char = p.Character
							local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
							if root and BaseService.IsPointInsideBase(idx, root.Position) then
								local pushPos = Vector3.new(floor.Position.X, 4, 49)
								MovementAuthorityService.AllowTeleport(p, pushPos)
								root.CFrame = CFrame.new(pushPos)
								root.AssemblyLinearVelocity = Vector3.new(0, 12, -32)
								DataProfileService.Notify(p, "Blocked by Laser Shield!", "Warning", 2)
							end
						end
					end
				end
			end
		end
	end)
end

return ShieldAndRaidService
