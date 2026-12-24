--!strict
-- PvP Base Shielding, Raid Stealing & 3 Core Gadgets (Stun Baton, Optical Cloak, Quantum Grapple)
-- Enforces shield timer integrity, stolen-loot gadget lock, safe-zone anti-griefing, and one-hit stolen return.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local RelicConfig = require(RS.Config.RelicConfig)
local UpgradeConfig = require(RS.Config.UpgradeConfig)
local BountyConfig = require(RS.Config.BountyConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local BountyService = require(script.Parent.BountyService)
local WorldCycleService = require(script.Parent.WorldCycleService)
local Analytics = require(SSS:WaitForChild("Analytics"))

local RaidAndGadgetService = {}

local SHIELD_REARM_COOLDOWN = 20
local SHIELD_TOGGLE_COOLDOWN = 3
local VALID_GADGETS: {[string]: boolean} = {
	StunBaton = true,
	OpticalCloak = true,
	QuantumGrapple = true,
}

local cooldowns: {[number]: {[string]: number}} = {}
local stealthTokenByUser: {[number]: number} = {}
local stealthSavedByUser: {[number]: {{Part: BasePart, Trans: number}}} = {}
local shoveCasterCdUntil: {[number]: number} = {}
local shoveTargetCdUntil: {[number]: {[number]: number}} = {}
local shoveVictimImmuneUntil: {[number]: number} = {}

-- === SHIELD & BASE RAID ===
function RaidAndGadgetService.IsBaseProtected(baseIndex: number): (boolean, boolean, number)
	local ownerId = BaseService.GetBaseOwnerUserId(baseIndex)
	if ownerId == 0 then return false, false, 0 end
	local meta = DataProfileService.GetMetaByUserId(ownerId)
	if not meta or meta.ShieldManualOff then return false, false, 0 end

	local now = workspace:GetServerTimeNow()
	if now < meta.NewbieEndTime then return true, true, meta.NewbieEndTime - now end
	if now < meta.ShieldEndTime then return true, false, meta.ShieldEndTime - now end
	return false, false, 0
end

local function setShieldWallState(base: Model?, locked: boolean)
	local wall = base and base:FindFirstChild("ShieldWall") :: BasePart?
	if wall then
		wall.CanCollide = locked
		wall.Transparency = locked and 0.45 or 0.94
	end
	if locked and wall then
		DataProfileService.FireVFX(nil, "ShieldLocked", wall.Position)
	end
end

function RaidAndGadgetService.ActivateShield(player: Player, extraSeconds: number?): boolean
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
			DataProfileService.Notify(player, string.format("Shield recharging! Vulnerable window: %ds left.", math.ceil(meta.ShieldCooldownUntil - now)), "Warning", 2.5)
			return false
		end
		local baseDur = UpgradeConfig.GetShieldDuration(prof.Upgrades.ShieldDuration or 0, prof.RebirthLevel or 0)
		meta.ShieldManualOff = false
		meta.ShieldEndTime = now + baseDur
		meta.ShieldCooldownUntil = meta.ShieldEndTime + SHIELD_REARM_COOLDOWN
	end

	local remaining = math.floor(math.max(meta.ShieldEndTime, meta.NewbieEndTime) - now + 0.5)
	DataProfileService.Notify(player, string.format("LASER SHIELD ON (%ds)! You can walk right through; rivals are blocked!", remaining), "Success", 3)
	setShieldWallState(BaseService.GetPlayerBaseModel(player), true)
	DataProfileService.SyncClient(player)
	return true
end

function RaidAndGadgetService.ToggleShield(player: Player)
	local meta = DataProfileService.GetMeta(player)
	if not meta then return end
	local baseIdx = BaseService.GetPlayerBaseIndex(player)
	if baseIdx <= 0 then return end

	local now = workspace:GetServerTimeNow()
	if now < meta.ShieldToggleCooldownUntil then
		DataProfileService.Notify(player, string.format("Shield switch cooling down (%ds)!", math.ceil(meta.ShieldToggleCooldownUntil - now)), "Info", 2)
		return
	end

	local base = BaseService.GetBaseModel(baseIdx)
	local protected = RaidAndGadgetService.IsBaseProtected(baseIdx)
	if protected then
		meta.ShieldManualOff = true
		meta.ShieldToggleCooldownUntil = now + SHIELD_TOGGLE_COOLDOWN
		setShieldWallState(base, false)
		DataProfileService.Notify(player, "LASER SHIELD TURNED OFF! Timer continues ticking; re-lock only resumes remaining time.", "Info", 3)
		DataProfileService.SyncClient(player)
	elseif now < meta.NewbieEndTime or now < meta.ShieldEndTime then
		meta.ShieldManualOff = false
		meta.ShieldToggleCooldownUntil = now + SHIELD_TOGGLE_COOLDOWN
		local rem = math.max(meta.NewbieEndTime - now, meta.ShieldEndTime - now)
		setShieldWallState(base, true)
		DataProfileService.Notify(player, string.format("LASER SHIELD RESUMED (%ds left)!", math.ceil(rem)), "Success", 3)
		DataProfileService.SyncClient(player)
	else
		if RaidAndGadgetService.ActivateShield(player) then
			meta.ShieldToggleCooldownUntil = now + SHIELD_TOGGLE_COOLDOWN
		end
	end
end

function RaidAndGadgetService.HandleQuickLockShield(player: Player)
	local base = BaseService.GetPlayerBaseModel(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not base or not root then return end
	local wall = base:FindFirstChild("ShieldWall") :: BasePart?
	if wall and (root.Position - wall.Position).Magnitude <= 85 then
		RaidAndGadgetService.ToggleShield(player)
	else
		DataProfileService.Notify(player, "Get closer to your Base to toggle the Laser Shield!", "Info", 2.5)
	end
end

function RaidAndGadgetService.BreakNearestRivalShield(attacker: Player): boolean
	local root = attacker.Character and attacker.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return false end

	local now = workspace:GetServerTimeNow()
	local bestTarget: Player? = nil
	local bestDist = math.huge

	for _, rival in Players:GetPlayers() do
		if rival == attacker then continue end
		local rMeta = DataProfileService.GetMeta(rival)
		if not rMeta or rMeta.BaseIndex == 0 then continue end
		if now < rMeta.NewbieEndTime or now < rMeta.ShieldBreakImmunityUntil or now >= rMeta.ShieldEndTime then continue end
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
		tMeta.ShieldBreakImmunityUntil = now + 900
		DataProfileService.Notify(attacker, "SHIELD BROKEN! " .. bestTarget.DisplayName .. "'s base is wide open!", "Success", 4.5)
		DataProfileService.Notify(bestTarget, "WARNING! " .. attacker.DisplayName .. " pulsed your shield! (15m pulse immunity granted!)", "Warning", 5)
		DataProfileService.SyncClient(bestTarget)
		return true
	end
	return false
end

local function handleRaidSteal(thief: Player, baseIndex: number, slotIndex: number): boolean
	local ownerId = BaseService.GetBaseOwnerUserId(baseIndex)
	if ownerId == 0 or ownerId == thief.UserId then return false end

	local protected, isNewbie, rem = RaidAndGadgetService.IsBaseProtected(baseIndex)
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
		IsRustShell = false,
		Zone = "Zone2",
		StolenFromUserId = ownerId,
		StolenFromSlot = slotIndex,
	}

	if not CarryAndHatchService.AddCarriedRelic(thief, entry) then return false end

	if pData.StoredCash > 0 then
		victimProf.Coins += pData.StoredCash
		victimProf.TotalEarned += pData.StoredCash
	end
	victimProf.Pedestals[key] = nil
	CarryAndHatchService.RenderPedestalItem(base, slotIndex, nil)

	local def = RelicConfig.ById[stolenItem.RelicId]
	local relicName = def and def.Name or "Relic"

	if victim then
		DataProfileService.FireVFX(victim, "RaidAlert", thief.UserId, relicName)
		DataProfileService.Notify(victim, string.format("RAID ALERT! %s stole your %s! Hit them once with [1] Stun Baton to return it instantly!", thief.DisplayName, relicName), "Warning", 6)
		DataProfileService.SyncClient(victim)
	end

	DataProfileService.Notify(thief, "HEIST! Stole " .. relicName .. "! Gadgets LOCKED - sprint back to YOUR base to secure it!", "Success", 4.5)
	BountyService.AddBounty(thief, BountyConfig.RaidStealAmount, "Base Heist")
	Analytics.LogCustom(thief, "BaseRaidSteal", 1, "Rarity - " .. (def and def.Rarity or "Common"))
	DataProfileService.AdvanceOnboarding(thief, 7)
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
		wall.Color = isNewbie and Color3.fromRGB(72, 196, 255) or (protected and Color3.fromRGB(68, 224, 138) or Color3.fromRGB(255, 92, 108))
		wall.Transparency = protected and 0.45 or 0.94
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

-- === 3 CORE GADGETS ===
local function getCooldownRemaining(player: Player, gadgetId: string): number
	local map = cooldowns[player.UserId]
	return map and math.max(0, (map[gadgetId] or 0) - workspace:GetServerTimeNow()) or 0
end

local function setCooldown(player: Player, gadgetId: string, level: number)
	local map = cooldowns[player.UserId]
	if not map then
		map = {}
		cooldowns[player.UserId] = map
	end
	map[gadgetId] = workspace:GetServerTimeNow() + UpgradeConfig.GetGadgetCooldown(gadgetId, level)
end

local function restoreStealthParts(uid: number)
	local saved = stealthSavedByUser[uid]
	stealthSavedByUser[uid] = nil
	if not saved then return end
	for _, rec in saved do
		if rec.Part and rec.Part.Parent then
			rec.Part.Transparency = rec.Trans
		end
	end
end

function RaidAndGadgetService.CancelStealth(player: Player)
	local uid = player.UserId
	stealthTokenByUser[uid] = (stealthTokenByUser[uid] or 0) + 1
	local meta = DataProfileService.GetMeta(player)
	if meta then meta.CloakedUntil = 0 end
	BountyService.SetCloakJammed(player, false)
	restoreStealthParts(uid)
end

local function setCharacterStealth(player: Player, stealthAlpha: number, duration: number)
	local uid = player.UserId
	local meta = DataProfileService.GetMeta(player)
	local char = player.Character
	if not meta or not char then return end

	restoreStealthParts(uid)
	local token = (stealthTokenByUser[uid] or 0) + 1
	stealthTokenByUser[uid] = token
	meta.CloakedUntil = workspace:GetServerTimeNow() + duration
	BountyService.SetCloakJammed(player, true)

	local saved: {{Part: BasePart, Trans: number}} = {}
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			table.insert(saved, {Part = d, Trans = d.Transparency})
			d.Transparency = math.max(d.Transparency, stealthAlpha)
		end
	end
	stealthSavedByUser[uid] = saved

	task.delay(duration, function()
		if stealthTokenByUser[uid] ~= token then return end
		RaidAndGadgetService.CancelStealth(player)
	end)
end

local function useStunBaton(player: Player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	DataProfileService.FireVFX(nil, "StunSwing", root.Position + root.CFrame.LookVector * 5)

	local myBaseIdx = BaseService.GetPlayerBaseIndex(player)
	local bestTarget: Player? = nil
	local bestDist = 17
	local blockedBySafeZone = false
	local blockedByShelter = false

	for _, other in Players:GetPlayers() do
		if other == player then continue end
		local oRoot = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not oRoot then continue end
		local d = (oRoot.Position - root.Position).Magnitude
		if d < bestDist then
			local isThief = CarryAndHatchService.IsCarryingStolen(other)
			local inMyBase = myBaseIdx > 0 and BaseService.IsPointInsideBase(myBaseIdx, oRoot.Position)
			if oRoot.Position.Z >= TsunamiConfig.Track.EndZ and not isThief and not inMyBase then
				blockedBySafeZone = true
				continue
			end
			if not isThief and not inMyBase and WorldCycleService.IsPositionShielded(oRoot.Position) then
				blockedByShelter = true
				continue
			end
			bestDist = d
			bestTarget = other
		end
	end

	if bestTarget then
		local tMeta = DataProfileService.GetMeta(bestTarget)
		local tRoot = bestTarget.Character and bestTarget.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if tMeta and tRoot then
			local now = workspace:GetServerTimeNow()
			if now < (tMeta.StunImmuneUntil or 0) then
				DataProfileService.Notify(player, bestTarget.DisplayName .. " has temporary stun immunity!", "Info", 2.0)
				return
			end
			RaidAndGadgetService.CancelStealth(bestTarget)
			tMeta.StunnedUntil = now + 2.0
			tMeta.StunImmuneUntil = now + 4.0
			local delta = tRoot.Position - root.Position
			local pushDir = (delta.Magnitude > 0.1) and delta.Unit or root.CFrame.LookVector
			if pushDir.Magnitude < 0.1 then pushDir = Vector3.new(0, 0, -1) end
			tRoot.AssemblyLinearVelocity = pushDir * 32 + Vector3.new(0, 22, 0)

			local targetBountyBefore = BountyService.GetBounty(bestTarget)
			local returned = CarryAndHatchService.ReturnStolenRelics(bestTarget, player.DisplayName)
			local droppedEntry = CarryAndHatchService.DropOneCarriedRelic(bestTarget, "Zapped by " .. player.DisplayName, true)
			local dropped = droppedEntry and 1 or 0
			DataProfileService.FireVFX(nil, "StunHit", tRoot.Position)

			if targetBountyBefore > 0 then
				BountyService.TryClaimBounty(player, bestTarget)
			else
				BountyService.AddBounty(player, BountyConfig.StunAssaultAmount, "Stun Attack")
			end

			if returned > 0 then
				DataProfileService.Notify(player, "INTERCEPTED! Sent " .. bestTarget.DisplayName .. "'s stolen loot right back to its pedestal!", "Success", 3.5)
			elseif dropped > 0 then
				DataProfileService.Notify(player, "ZAPPED " .. bestTarget.DisplayName .. "! They dropped 1 relic!", "Success", 3)
			else
				DataProfileService.Notify(player, "Zapped " .. bestTarget.DisplayName .. " for 2s!", "Success", 3)
			end
			DataProfileService.Notify(bestTarget, "ZAPPED by " .. player.DisplayName .. "'s Neon Stun Baton! (4s stun immunity)", "Warning", 3)
		end
	elseif blockedByShelter then
		DataProfileService.Notify(player, "Blocked! Target is inside a Signal Shield!", "Info", 2.5)
	elseif blockedBySafeZone then
		DataProfileService.Notify(player, "Safe Zone (Z >= -180)! You can only stun rivals north of Zone 1 Arch or intercept base thieves!", "Info", 2.5)
	else
		DataProfileService.Notify(player, "Zapped the air - get closer to a rival to stun them!", "Info", 2)
	end
end

local function useQuantumGrapple(player: Player, aimDirection: Vector3?)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	local validAim = typeof(aimDirection) == "Vector3"
		and aimDirection.X == aimDirection.X
		and aimDirection.Y == aimDirection.Y
		and aimDirection.Z == aimDirection.Z
		and aimDirection.Magnitude > 0.1
	local dir = validAim and (aimDirection :: Vector3).Unit or root.CFrame.LookVector
	local targetPos = root.Position + dir * 48 + Vector3.new(0, 8, 0)
	MovementAuthorityService.GrantLaunchGrace(player, 1.4)
	root.AssemblyLinearVelocity = dir * 92 + Vector3.new(0, 32, 0)

	DataProfileService.FireVFX(nil, "GrappleZip", root.Position, targetPos)
	DataProfileService.Notify(player, "QUANTUM GRAPPLE!", "Info", 1.8)
end

-- === DOME EMP SHOVE PvP (Single-target, per-target CD, zero forced loot drop) ===
function RaidAndGadgetService.HandleEMPShove(player: Player)
	local w = WorldCycleService.GetTsunamiState()
	if not w or (w.Phase ~= "Telegraph" and w.Phase ~= "Active") then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local meta = DataProfileService.GetMeta(player)
	if not root or not hum or hum.Health <= 0 or not meta then return end

	local now = workspace:GetServerTimeNow()
	if now < meta.StunnedUntil then
		return
	end

	local cfg = TsunamiConfig.Shove
	local uid = player.UserId
	if now < (shoveCasterCdUntil[uid] or 0) then
		return
	end

	local dome = TsunamiConfig.FindNearestDomeWithin(root.Position, cfg.UseRadius)
	if not dome then
		return
	end

	local targetMap = shoveTargetCdUntil[uid]
	local bestTarget: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDistSq = cfg.Range * cfg.Range
	local sawOnTargetCd = false
	local sawVictimImmune = false

	for _, other in Players:GetPlayers() do
		if other == player then continue end
		local oChar = other.Character
		local oRoot = oChar and oChar:FindFirstChild("HumanoidRootPart") :: BasePart?
		local oHum = oChar and oChar:FindFirstChildOfClass("Humanoid")
		if not oRoot or not oHum or oHum.Health <= 0 then continue end
		local delta = oRoot.Position - root.Position
		local dSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
		if dSq > bestDistSq then continue end

		local oUid = other.UserId
		if now < (shoveVictimImmuneUntil[oUid] or 0) then
			sawVictimImmune = true
			continue
		end
		if targetMap and now < (targetMap[oUid] or 0) then
			sawOnTargetCd = true
			continue
		end
		bestDistSq = dSq
		bestTarget = other
		bestRoot = oRoot
	end

	if not bestTarget or not bestRoot then
		shoveCasterCdUntil[uid] = now + 0.35
		DataProfileService.FireVFX(player, "EMPShoveCooldown", 0.35)
		if sawOnTargetCd then
			DataProfileService.Notify(player, "EMP Shove target is on 4s personal CD!", "Info", 1.5)
		elseif sawVictimImmune then
			DataProfileService.Notify(player, "Target has brief shove immunity!", "Info", 1.2)
		else
			DataProfileService.Notify(player, "No rival in shove range (9m)!", "Info", 1.2)
		end
		return
	end

	-- Apply cooldowns (caster 0.8s, per-target 4.0s, victim immunity 0.8s)
	shoveCasterCdUntil[uid] = now + cfg.CasterCooldown
	if not targetMap then
		targetMap = {}
		shoveTargetCdUntil[uid] = targetMap
	end
	targetMap[bestTarget.UserId] = now + cfg.TargetCooldown
	shoveVictimImmuneUntil[bestTarget.UserId] = now + cfg.VictimImmunity

	-- Direction strictly from dome center outward through target (horizontal XZ)
	local out = Vector3.new(bestRoot.Position.X - dome.Center.X, 0, bestRoot.Position.Z - dome.Center.Z)
	if out.Magnitude < 0.1 then
		out = Vector3.new(bestRoot.Position.X - root.Position.X, 0, bestRoot.Position.Z - root.Position.Z)
	end
	local outDir = (out.Magnitude >= 0.1) and out.Unit or Vector3.new(0, 0, 1)

	MovementAuthorityService.GrantLaunchGrace(bestTarget, cfg.GraceSeconds)
	bestRoot.AssemblyLinearVelocity = outDir * cfg.KnockbackSpeed + Vector3.new(0, cfg.KnockbackY, 0)

	DataProfileService.FireVFX(nil, "EMPShove", bestRoot.Position, outDir, dome.Center)
	DataProfileService.FireVFX(bestTarget, "EMPShoveVictim", outDir, cfg.KnockbackSpeed, cfg.KnockbackY)
	DataProfileService.FireVFX(player, "EMPShoveCooldown", cfg.CasterCooldown)
	DataProfileService.Notify(bestTarget, "SHOVED out by " .. player.DisplayName .. "!", "Warning", 1.6)
end

function RaidAndGadgetService.Start()
	CarryAndHatchService.SetRaidStealHandler(handleRaidSteal)
	CarryAndHatchService.SetStolenCarryHandler(RaidAndGadgetService.CancelStealth)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "LockShieldPrompt" then
			if BaseService.EnsureOwnBase(prompt, player, "You can only control YOUR own base shield!") then
				RaidAndGadgetService.ToggleShield(player)
			end
		end
	end)

	local useRe = RS.Remotes:WaitForChild("UseGadget") :: RemoteEvent
	useRe.OnServerEvent:Connect(function(player: Player, gadgetId: any, aimDir: any)
		if typeof(gadgetId) ~= "string" or not VALID_GADGETS[gadgetId] then return end
		local prof = DataProfileService.GetProfile(player)
		local meta = DataProfileService.GetMeta(player)
		if not prof or not meta then return end

		if CarryAndHatchService.IsCarryingStolen(player) then
			DataProfileService.Notify(player, "GADGETS LOCKED while carrying stolen loot! Sprint back to your Base!", "Warning", 2.2)
			return
		end
		if workspace:GetServerTimeNow() < meta.StunnedUntil then
			DataProfileService.Notify(player, "Stunned! Can't use gadgets right now!", "Warning", 1.8)
			return
		end
		local lv = prof.Upgrades[gadgetId] or 0
		if lv < 1 then
			local def = UpgradeConfig.Upgrades[gadgetId]
			DataProfileService.Notify(player, "Unlock " .. (def and def.Name or gadgetId) .. " in the Upgrades Shop first!", "Info", 2.8)
			return
		end
		local rem = getCooldownRemaining(player, gadgetId)
		if rem > 0.1 then
			DataProfileService.Notify(player, string.format("Cooldown: %.1fs", rem), "Info", 1.5)
			return
		end

		setCooldown(player, gadgetId, lv)
		Analytics.LogCustom(player, "GadgetUsed", 1, "Gadget - " .. gadgetId)

		if gadgetId == "StunBaton" then
			useStunBaton(player)
		elseif gadgetId == "OpticalCloak" then
			setCharacterStealth(player, 0.88, 5.0)
			DataProfileService.Notify(player, "OPTICAL CLOAK active for 5s! Guards & rivals can barely see you!", "Success", 3)
		elseif gadgetId == "QuantumGrapple" then
			useQuantumGrapple(player, typeof(aimDir) == "Vector3" and aimDir or nil)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local uid = player.UserId
		cooldowns[uid] = nil
		stealthTokenByUser[uid] = nil
		stealthSavedByUser[uid] = nil
		shoveCasterCdUntil[uid] = nil
		shoveTargetCdUntil[uid] = nil
		shoveVictimImmuneUntil[uid] = nil
		for _, map in shoveTargetCdUntil do
			map[uid] = nil
		end
	end)

	-- 0.5s Shield visual & anti-intrusion enforcement loop
	task.spawn(function()
		while true do
			task.wait(0.5)
			for idx = 1, 12 do
				local base = BaseService.GetBaseModel(idx)
				if not base then continue end
				local ownerId = BaseService.GetBaseOwnerUserId(idx)
				local wall = base:FindFirstChild("ShieldWall") :: BasePart?
				local _, shieldLbl = BaseService.GetHeaderLabels(base)

				if ownerId == 0 then
					if wall then
						wall.CanCollide = false
						wall.Transparency = 0.94
					end
					continue
				end

				local protected, isNewbie, rem = RaidAndGadgetService.IsBaseProtected(idx)
				base:SetAttribute("ShieldProtected", protected)
				applyShieldVisuals(base, wall, shieldLbl, protected, isNewbie, rem)

				if protected then
					local floor = base:FindFirstChild("Floor1") :: BasePart?
					if floor then
						for _, p in Players:GetPlayers() do
							if p.UserId == ownerId then continue end
							local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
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

return RaidAndGadgetService
