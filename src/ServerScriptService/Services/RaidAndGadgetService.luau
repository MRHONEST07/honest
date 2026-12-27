--!strict
-- PvP Base Shielding, Raid Stealing & 3 Core Gadgets (Stun Baton, Optical Cloak, Quantum Grapple)
-- Enforces shield timer integrity, stolen-loot gadget lock, safe-zone anti-griefing, and one-hit stolen return.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local RelicConfig = require(RS.Config.RelicConfig)
local GameConfig = require(RS.Config.GameConfig)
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
local BREACH_HOLD_SECONDS = 0.25
local BREACH_SHATTER_DURATION = 15.0
local BREACH_TRACK_DURATION = 4.0
local BREACH_TRACK_DURATION_UTILITY = 2.5
local BREACH_OWNER_PASS_DURATION = 3.0
local BASE_ALERT_DURATION = 9.0
local NEWBIE_WARN_SECONDS = 30
local ALERT_GLOBAL_COOLDOWN = 1.5
local ALERT_KEY_COOLDOWN = 4.0
local INTERCEPT_SHOVE_RANGE = 11.0
local INTERCEPT_SHOVE_SPEED = 48
local HIGH_VALUE_STEAL_RARITIES: {[string]: boolean} = {
	Legendary = true,
	Mythic = true,
	Secret = true,
}
local USE_GADGET_DEBOUNCE_SECONDS = 0.15
local USE_GADGET_NOTIFY_COOLDOWN = 0.25
local STUN_WHIFF_COOLDOWN = 0.5
local RAID_STEAL_MAX_DIST = 14.0
local VERTICAL_HIT_TOLERANCE = 7.5
local VALID_GADGETS: {[string]: boolean} = {
	StunBaton = true,
	OpticalCloak = true,
	QuantumGrapple = true,
}

type BreachWindowRec = {
	BaseIndex: number,
	Base: Model,
	WindowModel: Model,
	GlassPane: BasePart,
	Prompt: ProximityPrompt,
	OrigTransparency: number,
	State: string, -- "Intact" | "Shattered" | "OwnerPass"
	Token: number,
}

local cooldowns: {[number]: {[string]: number}} = {}
local stealthTokenByUser: {[number]: number} = {}
local stealthSavedByUser: {[number]: {{Part: BasePart, Trans: number}}} = {}
local breachWindowsByBase: {[number]: BreachWindowRec} = {}
local breachTrackTokenByUser: {[number]: number} = {}
local shoveCasterCdUntil: {[number]: number} = {}
local shoveTargetCdUntil: {[number]: {[number]: number}} = {}
local shoveVictimImmuneUntil: {[number]: number} = {}
local newbieActiveByUser: {[number]: boolean} = {}
local newbieWarned30sByUser: {[number]: boolean} = {}
local lastGlobalAlertAt = 0
local lastAlertByKey: {[string]: number} = {}
local useGadgetLastAt: {[number]: number} = {}
local useGadgetNotifyAt: {[number]: number} = {}
local lastRaidStealBountyAt: {[number]: {[number]: number}} = {}
local lastShieldVisualByBase: {[number]: {Protected: boolean, IsNewbie: boolean, LockAction: string, ShieldText: string, ShieldColor: Color3, WallColor: Color3, WallTrans: number}} = {}
local charRemovingConns: {[number]: RBXScriptConnection} = {}

local function broadcastHarborAlert(alertKind: string, actor: Player, baseIndex: number, rarity: string?, relicName: string?)
	local now = os.clock()
	local key = string.format("%s_%d_%d", alertKind, actor.UserId, baseIndex)
	if (now - (lastAlertByKey[key] or 0)) < ALERT_KEY_COOLDOWN then
		return
	end
	if rarity ~= "Secret" and (now - lastGlobalAlertAt) < ALERT_GLOBAL_COOLDOWN then
		return
	end
	lastAlertByKey[key] = now
	lastGlobalAlertAt = now
	DataProfileService.FireVFX(nil, "HarborAlertBanner", {
		Kind = alertKind,
		Actor = actor.DisplayName,
		BaseIndex = baseIndex,
		Rarity = rarity,
		RelicName = relicName,
		Duration = 3.8,
	})
end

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

local function restoreBreachWindow(rec: BreachWindowRec, fireVfx: boolean)
	rec.Token += 1
	rec.State = "Intact"
	rec.WindowModel:SetAttribute("BreachState", "Intact")
	rec.GlassPane.CollisionGroup = "Default"
	rec.GlassPane.CanCollide = true
	rec.GlassPane.Transparency = rec.OrigTransparency
	rec.Prompt.Enabled = true
	if fireVfx then
		DataProfileService.FireVFX(nil, "BreachWindowRestore", rec.GlassPane.Position)
	end
end

local function restoreShatteredBreachForBase(base: Model?)
	if not base then return end
	local idx = tonumber(base:GetAttribute("BaseIndex")) or tonumber(string.match(base.Name, "^Base_(%d+)$"))
	local rec = idx and breachWindowsByBase[idx]
	if rec and rec.State == "Shattered" then
		restoreBreachWindow(rec, true)
	end
end

local function setShieldWallState(base: Model?, locked: boolean)
	local wall = base and BaseService.GetBaseShieldWall(base)
	if wall then
		wall.CanCollide = locked
		wall.Transparency = locked and 0.45 or 0.94
	end
	if base then
		base:SetAttribute("ShieldProtected", locked)
		local baseIdx = tonumber(base:GetAttribute("BaseIndex")) or tonumber(string.match(base.Name, "^Base_(%d+)$"))
		if baseIdx then
			BaseService.SyncHarborVisualState(baseIdx, locked)
		end
	end
	if locked then
		restoreShatteredBreachForBase(base)
		if wall then
			DataProfileService.FireVFX(nil, "ShieldLocked", wall.Position)
		end
	end
end

local function evictIntrudersFromBase(
	baseIdx: number,
	base: Model,
	ownerId: number,
	wall: BasePart?,
	ownerPlayer: Player?,
	returnStolen: boolean
): number
	local floor = BaseService.GetBaseFloor(base)
	if not floor then return 0 end
	local outDir = BaseService.GetBaseOutwardDir(base)
	local baseY = floor.Position.Y + floor.Size.Y * 0.5
	local pushOrigin = wall
		and (Vector3.new(wall.Position.X, baseY, wall.Position.Z) + outDir * 6.5)
		or (Vector3.new(floor.Position.X, baseY, floor.Position.Z) + outDir * (floor.Size.Z * 0.5 + 6.5))
	local pushPos = pushOrigin + Vector3.new(0, 3.5, 0)
	local evicted = 0
	for _, p in Players:GetPlayers() do
		if p.UserId == ownerId then continue end
		local pChar = p.Character
		local root = pChar and pChar:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = pChar and pChar:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and BaseService.IsPointInsideBase(baseIdx, root.Position) then
			-- Always return stolen loot belonging to this base/owner so shield re-lock never grants a free escape!
			local mustReturn = returnStolen or CarryAndHatchService.IsCarryingStolen(p)
			if mustReturn then
				CarryAndHatchService.ReturnStolenRelics(p, returnStolen and "Emergency Shield" or "Shield Locked", ownerPlayer)
			end
			MovementAuthorityService.AllowTeleport(p, pushPos)
			root.CFrame = CFrame.lookAt(pushPos, pushPos + outDir * 10)
			root.AssemblyLinearVelocity = outDir * 32 + Vector3.new(0, 12, 0)
			DataProfileService.Notify(
				p,
				returnStolen and "EVICTED! Owner triggered Emergency Laser Shield!" or "Blocked by Laser Shield!",
				"Warning",
				returnStolen and 3.0 or 2.0
			)
			evicted += 1
		end
	end
	return evicted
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
		if prof.OwnedPasses.VIP then
			baseDur += GameConfig.VIPShieldBonus
		end
		if prof.OwnedPasses.StarterPack then
			baseDur += GameConfig.StarterPackShieldBonus
		end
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

function RaidAndGadgetService.ForceActivateEmergencyShield(player: Player, durationSec: number?): boolean
	local meta = DataProfileService.GetMeta(player)
	local baseIdx = BaseService.GetPlayerBaseIndex(player)
	local base = (baseIdx > 0) and BaseService.GetBaseModel(baseIdx) or nil
	if not meta or baseIdx <= 0 or not base then
		DataProfileService.Notify(player, "No assigned harbor base to shield right now!", "Warning", 3)
		return false
	end

	local dur = durationSec or GameConfig.EmergencyShieldDuration
	local now = workspace:GetServerTimeNow()
	meta.ShieldManualOff = false
	meta.ShieldEndTime = math.max(now, meta.ShieldEndTime) + dur
	meta.ShieldCooldownUntil = meta.ShieldEndTime + SHIELD_REARM_COOLDOWN

	setShieldWallState(base, true)
	local wall = BaseService.GetBaseShieldWall(base)
	local evicted = evictIntrudersFromBase(baseIdx, base, player.UserId, wall, player, true)
	BaseService.ClearBaseAlert(baseIdx)
	BaseService.SyncHarborVisualState(baseIdx, true)

	local extraMsg = evicted > 0 and string.format(" (%d intruder(s) evicted!)", evicted) or ""
	DataProfileService.Notify(player, string.format("EMERGENCY SHIELD LOCKED (+%ds)! Intruders evicted & 2F window sealed!%s", math.floor(dur), extraMsg), "Success", 5)
	DataProfileService.SyncClient(player)
	return true
end

function RaidAndGadgetService.RestoreBreachWindowForBase(baseIndex: number)
	local rec = breachWindowsByBase[baseIndex]
	if rec and rec.State ~= "Intact" then
		restoreBreachWindow(rec, false)
	end
end

function RaidAndGadgetService.ToggleShield(player: Player)
	local meta = DataProfileService.GetMeta(player)
	if not meta then return end
	local baseIdx = BaseService.GetPlayerBaseIndex(player)
	if baseIdx <= 0 then return end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end

	local now = workspace:GetServerTimeNow()
	if now < meta.StunnedUntil then
		DataProfileService.Notify(player, "Stunned! Can't toggle shield right now!", "Warning", 1.8)
		return
	end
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
		if base then
			evictIntrudersFromBase(baseIdx, base, player.UserId, BaseService.GetBaseShieldWall(base), player, true)
		end
		DataProfileService.Notify(player, string.format("LASER SHIELD RESUMED (%ds left)!", math.ceil(rem)), "Success", 3)
		DataProfileService.SyncClient(player)
	else
		if RaidAndGadgetService.ActivateShield(player) then
			meta.ShieldToggleCooldownUntil = now + SHIELD_TOGGLE_COOLDOWN
			if base then
				evictIntrudersFromBase(baseIdx, base, player.UserId, BaseService.GetBaseShieldWall(base), player, true)
			end
		end
	end
end

function RaidAndGadgetService.HandleQuickLockShield(player: Player)
	local base = BaseService.GetPlayerBaseModel(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not base or not root or not hum or hum.Health <= 0 then return end
	local wall = BaseService.GetBaseShieldWall(base)
	if wall and (root.Position - wall.Position).Magnitude <= 85 then
		RaidAndGadgetService.ToggleShield(player)
	else
		DataProfileService.Notify(player, "Get closer to your Base to toggle the Laser Shield!", "Info", 2.5)
	end
end

local function handleRaidSteal(thief: Player, baseIndex: number, slotIndex: number): boolean
	local ownerId = BaseService.GetBaseOwnerUserId(baseIndex)
	if ownerId == 0 or ownerId == thief.UserId then return false end

	local char = thief.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local meta = DataProfileService.GetMeta(thief)
	if not root or not hum or hum.Health <= 0 or not meta then return false end
	local now = workspace:GetServerTimeNow()
	if now < meta.StunnedUntil then return false end

	local base = BaseService.GetBaseModel(baseIndex)
	if not base or not BaseService.IsPointInsideBase(baseIndex, root.Position) then
		return false
	end
	local peds = base:FindFirstChild("Pedestals")
	local ped = peds and peds:FindFirstChild("Pedestal_" .. slotIndex)
	local plinth = ped and ped:FindFirstChild("Plinth") :: BasePart?
	if not plinth or (root.Position - plinth.Position).Magnitude > RAID_STEAL_MAX_DIST then
		return false
	end

	local protected, isNewbie, rem = RaidAndGadgetService.IsBaseProtected(baseIndex)
	if protected then
		if isNewbie then
			DataProfileService.Notify(thief, "Blocked! This player is protected by the 3-Minute Newbie Shield!", "Warning", 3)
		else
			DataProfileService.Notify(thief, string.format("Base Shield is LOCKED (%ds left)!", math.ceil(rem)), "Warning", 2.5)
		end
		return false
	end

	local victim = Players:GetPlayerByUserId(ownerId)
	local victimProf = DataProfileService.GetProfileByUserId(ownerId)
	if not victimProf then return false end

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
		InsurancePaid = stolenItem.InsurancePaid == true,
	}

	if not CarryAndHatchService.AddCarriedRelic(thief, entry) then return false end

	local storedCash = math.floor(pData.StoredCash or 0)
	if storedCash > 0 then
		victimProf.Coins += storedCash
		victimProf.TotalEarned += storedCash
		if victim then
			Analytics.LogSource(victim, "Coins", storedCash, victimProf.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PedestalStealRefund")
		end
	end
	victimProf.Pedestals[key] = nil
	CarryAndHatchService.RenderPedestalItem(base, slotIndex, nil)

	local def = RelicConfig.ById[stolenItem.RelicId]
	local relicName = def and def.Name or "Relic"
	local rarity = def and def.Rarity or "Common"

	if victim then
		DataProfileService.FireVFX(victim, "RaidAlert", thief.UserId, relicName)
		DataProfileService.FireVFX(victim, "HarborAlertBanner", {
			Kind = "OwnerRaidAlert",
			Actor = thief.DisplayName,
			BaseIndex = baseIndex,
			OwnerUserId = ownerId,
			Rarity = rarity,
			RelicName = relicName,
			Duration = 5.0,
		})
		DataProfileService.Notify(
			victim,
			string.format("RAID ALERT! %s stole your %s (Slot #%d)! Hit them with [1] Baton or [F] Shove to return it instantly!", thief.DisplayName, relicName, slotIndex),
			"Warning",
			6
		)
		DataProfileService.SyncClient(victim)
	end

	DataProfileService.Notify(
		thief,
		"HEIST ALARM! Stole " .. relicName .. "! Speed heavily reduced & ALL attack/movement gadgets LOCKED — sprint back to YOUR base!",
		"Warning",
		4.5
	)
	BaseService.TriggerBaseAlert(baseIndex, BASE_ALERT_DURATION)
	if HIGH_VALUE_STEAL_RARITIES[rarity] then
		broadcastHarborAlert("HighValueSteal", thief, baseIndex, rarity, relicName)
	end
	local pairCd = BountyConfig.RaidStealBountyPairCooldownSec or 60
	local pairMap = lastRaidStealBountyAt[thief.UserId]
	if not pairMap then
		pairMap = {}
		lastRaidStealBountyAt[thief.UserId] = pairMap
	end
	if (now - (pairMap[ownerId] or 0)) >= pairCd then
		pairMap[ownerId] = now
		BountyService.AddBounty(thief, BountyConfig.RaidStealAmount, "Base Heist")
	end
	Analytics.LogCustom(thief, "BaseRaidSteal", 1, "Rarity - " .. rarity)
	DataProfileService.RecordFunnelMilestone(thief, "FirstRaidOrBreach", "RaidSteal")
	DataProfileService.AdvanceOnboarding(thief, 7)
	return true
end

local function applyShieldVisuals(base: Model, baseIndex: number, wall: BasePart?, shieldLbl: TextLabel?, protected: boolean, isNewbie: boolean, rem: number)
	local wallColor = isNewbie and Color3.fromRGB(72, 196, 255) or (protected and Color3.fromRGB(68, 224, 138) or Color3.fromRGB(255, 92, 108))
	local wallTrans = protected and 0.45 or 0.94
	local lockAction = protected and "Turn Shield OFF" or "Lock Laser Shield"
	local shieldText: string
	local shieldColor: Color3
	if isNewbie then
		shieldText = "NEWBIE: " .. FormatUtil.Time(rem)
		shieldColor = Color3.fromRGB(70, 225, 255)
	elseif protected then
		shieldText = "LOCKED: " .. math.ceil(rem) .. "s"
		shieldColor = Color3.fromRGB(70, 255, 150)
	else
		shieldText = "UNLOCKED!"
		shieldColor = Color3.fromRGB(255, 85, 100)
	end

	local prev = lastShieldVisualByBase[baseIndex]
	if prev
		and prev.Protected == protected
		and prev.IsNewbie == isNewbie
		and prev.LockAction == lockAction
		and prev.ShieldText == shieldText
		and prev.ShieldColor == shieldColor
		and prev.WallColor == wallColor
		and prev.WallTrans == wallTrans
	then
		return
	end
	lastShieldVisualByBase[baseIndex] = {
		Protected = protected, IsNewbie = isNewbie, LockAction = lockAction,
		ShieldText = shieldText, ShieldColor = shieldColor, WallColor = wallColor, WallTrans = wallTrans,
	}

	local lockBtn = base:FindFirstChild("ShieldLockButton")
	local lockPrompt = lockBtn and lockBtn:FindFirstChild("LockShieldPrompt") :: ProximityPrompt?
	if lockPrompt then
		lockPrompt.ActionText = lockAction
		lockPrompt.ObjectText = protected and "Open Your Door" or "Protect Your Base"
	end

	if wall then
		wall.CanCollide = protected
		wall.Color = wallColor
		wall.Transparency = wallTrans
	end

	if shieldLbl then
		shieldLbl.Text = shieldText
		shieldLbl.TextColor3 = shieldColor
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
	local prof = DataProfileService.GetProfile(player)
	map[gadgetId] = workspace:GetServerTimeNow() + UpgradeConfig.GetEffectiveGadgetCooldown(gadgetId, level, prof and prof.OwnedPasses)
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

local function useStunBaton(player: Player, level: number): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then return false end

	local batonReach, stunDuration = UpgradeConfig.GetStunBatonStats(level)
	DataProfileService.FireVFX(nil, "StunSwing", root.Position + root.CFrame.LookVector * 5)

	local myBaseIdx = BaseService.GetPlayerBaseIndex(player)
	local bestTarget: Player? = nil
	local bestDist = batonReach
	local blockedBySafeZone = false
	local blockedByShelter = false

	for _, other in Players:GetPlayers() do
		if other == player then continue end
		local oChar = other.Character
		local oRoot = oChar and oChar:FindFirstChild("HumanoidRootPart") :: BasePart?
		local oHum = oChar and oChar:FindFirstChildOfClass("Humanoid")
		if not oRoot or not oHum or oHum.Health <= 0 then continue end
		if math.abs(oRoot.Position.Y - root.Position.Y) > VERTICAL_HIT_TOLERANCE then continue end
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
			local targetIsThief = CarryAndHatchService.IsCarryingStolen(bestTarget)
			if now < (tMeta.StunImmuneUntil or 0) and not targetIsThief then
				DataProfileService.Notify(player, bestTarget.DisplayName .. " has temporary stun immunity!", "Info", 2.0)
				return false
			end
			RaidAndGadgetService.CancelStealth(bestTarget)
			if now >= (tMeta.StunImmuneUntil or 0) then
				tMeta.StunnedUntil = now + stunDuration
				tMeta.StunImmuneUntil = now + math.max(4.0, stunDuration + 2.0)
			end
			local delta = tRoot.Position - root.Position
			local pushDir = (delta.Magnitude > 0.1) and delta.Unit or root.CFrame.LookVector
			if pushDir.Magnitude < 0.1 then pushDir = Vector3.new(0, 0, -1) end
			tRoot.AssemblyLinearVelocity = pushDir * 32 + Vector3.new(0, 22, 0)

			local targetBountyBefore = BountyService.GetBounty(bestTarget)
			local returned, details = CarryAndHatchService.ReturnStolenRelics(bestTarget, player.DisplayName, player)
			local targetIsNewbie = now < (tMeta.NewbieEndTime or 0)
			local droppedEntry = (returned == 0 and not targetIsNewbie) and CarryAndHatchService.DropOneCarriedRelic(bestTarget, "Zapped by " .. player.DisplayName, false) or nil
			local dropped = droppedEntry and 1 or 0
			DataProfileService.FireVFX(nil, "StunHit", tRoot.Position)

			if targetBountyBefore > 0 then
				BountyService.TryClaimBounty(player, bestTarget)
			end

			if returned > 0 then
				local first = details[1]
				local slotText = (first and first.SlotIndex) and ("Slot #" .. tostring(first.SlotIndex)) or "Vault"
				if first and first.OwnerId == player.UserId then
					DataProfileService.Notify(player, string.format("VAULT DEFENDED! Your %s returned safely to %s!", first.RelicName, slotText), "Success", 4.0)
				elseif first then
					DataProfileService.Notify(player, string.format("HERO INTERCEPT! Returned %s's %s to Vault %s!", first.OwnerName, first.RelicName, slotText), "Success", 4.0)
				else
					DataProfileService.Notify(player, "INTERCEPTED! Sent " .. bestTarget.DisplayName .. "'s stolen loot right back to its vault!", "Success", 4.0)
				end
				DataProfileService.Notify(bestTarget, "INTERCEPTED by " .. player.DisplayName .. "! Stolen loot warped back to its vault!", "Warning", 3.5)
			elseif dropped > 0 then
				DataProfileService.Notify(player, "ZAPPED " .. bestTarget.DisplayName .. "! They dropped 1 relic!", "Success", 3)
				DataProfileService.Notify(bestTarget, "ZAPPED by " .. player.DisplayName .. "'s Neon Stun Baton! (4s stun immunity)", "Warning", 3)
			else
				DataProfileService.Notify(player, string.format("Zapped %s for %.1fs!", bestTarget.DisplayName, stunDuration), "Success", 3)
				DataProfileService.Notify(bestTarget, string.format("ZAPPED by %s's Neon Stun Baton! (%.1fs stun)", player.DisplayName, stunDuration), "Warning", 3)
			end
			return true
		end
	elseif blockedByShelter then
		DataProfileService.Notify(player, "Blocked! Target is inside a Signal Shield!", "Info", 2.5)
	elseif blockedBySafeZone then
		DataProfileService.Notify(player, "Safe Zone (Z >= -180)! You can only stun rivals north of Zone 1 Arch or intercept base thieves!", "Info", 2.5)
	else
		DataProfileService.Notify(player, "Zapped the air - get closer to a rival to stun them!", "Info", 2)
	end
	return false
end

local function useQuantumGrapple(player: Player, level: number, aimDirection: Vector3?): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then return false end

	local grappleVel, grappleDist = UpgradeConfig.GetGrappleStats(level)
	local validAim = typeof(aimDirection) == "Vector3"
		and FormatUtil.IsFiniteNumber(aimDirection.X)
		and FormatUtil.IsFiniteNumber(aimDirection.Y)
		and FormatUtil.IsFiniteNumber(aimDirection.Z)
		and aimDirection.Magnitude > 0.1
		and aimDirection.Magnitude < 1e6
	local dir = validAim and (aimDirection :: Vector3).Unit or root.CFrame.LookVector
	if dir.Y > 0.65 then
		local clamped = Vector3.new(dir.X, 0.65, dir.Z)
		dir = (clamped.Magnitude > 0.01) and clamped.Unit or Vector3.new(0, 0.65, -0.76).Unit
	end
	local targetPos = root.Position + dir * grappleDist + Vector3.new(0, 8, 0)
	MovementAuthorityService.GrantLaunchGrace(player, 1.4 + math.max(0, level - 1) * 0.04)
	root.AssemblyLinearVelocity = dir * grappleVel + Vector3.new(0, 32, 0)

	DataProfileService.FireVFX(nil, "GrappleZip", root.Position, targetPos)
	DataProfileService.Notify(player, "QUANTUM GRAPPLE!", "Info", 1.8)
	return true
end

-- === DOME EMP SHOVE PvP + HARBOR THIEF INTERCEPT ===
function RaidAndGadgetService.HandleEMPShove(player: Player)
	if CarryAndHatchService.IsCarryingStolen(player) then
		DataProfileService.Notify(player, "SHOVE LOCKED while carrying stolen loot!", "Warning", 2.0)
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
	local prof = DataProfileService.GetProfile(player)
	local hasRaidUtil = prof ~= nil and prof.OwnedPasses.RaidUtility == true
	local casterCd = hasRaidUtil and (cfg.CasterCooldown * 0.75) or cfg.CasterCooldown
	local interceptRange = hasRaidUtil and (INTERCEPT_SHOVE_RANGE + 2.5) or INTERCEPT_SHOVE_RANGE
	local domeShoveRange = hasRaidUtil and (cfg.Range + 2.0) or cfg.Range
	local uid = player.UserId
	if now < (shoveCasterCdUntil[uid] or 0) then
		return
	end

	local w = WorldCycleService.GetTsunamiState()
	local inWave = w ~= nil and (w.Phase == "Telegraph" or w.Phase == "Active")
	local dome = inWave and TsunamiConfig.FindNearestDomeWithin(root.Position, cfg.UseRadius) or nil

	-- Mode 1: Harbor / Open-Field Thief Intercept (works anytime a thief carrying stolen loot is nearby)
	if not dome then
		local bestThief: Player? = nil
		local bestThiefRoot: BasePart? = nil
		local bestDistSq = interceptRange * interceptRange
		for _, other in Players:GetPlayers() do
			if other == player then continue end
			if not CarryAndHatchService.IsCarryingStolen(other) then continue end
			local oChar = other.Character
			local oRoot = oChar and oChar:FindFirstChild("HumanoidRootPart") :: BasePart?
			local oHum = oChar and oChar:FindFirstChildOfClass("Humanoid")
			if not oRoot or not oHum or oHum.Health <= 0 then continue end
			local delta = oRoot.Position - root.Position
			if math.abs(delta.Y) > VERTICAL_HIT_TOLERANCE then continue end
			local dSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
			if dSq <= bestDistSq then
				bestDistSq = dSq
				bestThief = other
				bestThiefRoot = oRoot
			end
		end
		if not bestThief or not bestThiefRoot then
			return
		end

		shoveCasterCdUntil[uid] = now + casterCd
		local delta = Vector3.new(bestThiefRoot.Position.X - root.Position.X, 0, bestThiefRoot.Position.Z - root.Position.Z)
		local outDir = (delta.Magnitude >= 0.1) and delta.Unit or root.CFrame.LookVector
		if outDir.Magnitude < 0.1 then outDir = Vector3.new(0, 0, -1) end

		MovementAuthorityService.GrantLaunchGrace(bestThief, 0.8)
		bestThiefRoot.AssemblyLinearVelocity = outDir * INTERCEPT_SHOVE_SPEED + Vector3.new(0, 10, 0)

		local targetBountyBefore = BountyService.GetBounty(bestThief)
		local returned, details = CarryAndHatchService.ReturnStolenRelics(bestThief, player.DisplayName, player)
		if returned > 0 and targetBountyBefore > 0 then
			BountyService.TryClaimBounty(player, bestThief)
		end

		DataProfileService.FireVFX(nil, "EMPShove", bestThiefRoot.Position, outDir, root.Position)
		DataProfileService.FireVFX(bestThief, "EMPShoveVictim", outDir, INTERCEPT_SHOVE_SPEED, 10)
		DataProfileService.FireVFX(player, "EMPShoveCooldown", casterCd)

		local first = details[1]
		local slotText = (first and first.SlotIndex) and ("Slot #" .. tostring(first.SlotIndex)) or "Vault"
		if first and first.OwnerId == player.UserId then
			DataProfileService.Notify(player, string.format("VAULT DEFENDED! Your %s returned safely to %s!", first.RelicName, slotText), "Success", 4.0)
		elseif first then
			DataProfileService.Notify(player, string.format("HERO INTERCEPT! Returned %s's %s to Vault %s!", first.OwnerName, first.RelicName, slotText), "Success", 4.0)
		end
		DataProfileService.Notify(bestThief, "INTERCEPTED by " .. player.DisplayName .. "! Stolen loot warped back to its vault!", "Warning", 3.5)
		return
	end

	-- Mode 2: Dome EMP Shove PvP (original PR #34 mechanics + stolen-loot intercept bypass)
	local targetMap = shoveTargetCdUntil[uid]
	local bestTarget: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDistSq = domeShoveRange * domeShoveRange
	local sawOnTargetCd = false
	local sawVictimImmune = false

	for _, other in Players:GetPlayers() do
		if other == player then continue end
		local oChar = other.Character
		local oRoot = oChar and oChar:FindFirstChild("HumanoidRootPart") :: BasePart?
		local oHum = oChar and oChar:FindFirstChildOfClass("Humanoid")
		if not oRoot or not oHum or oHum.Health <= 0 then continue end
		local delta = oRoot.Position - root.Position
		if math.abs(delta.Y) > VERTICAL_HIT_TOLERANCE then continue end
		local dSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
		if dSq > bestDistSq then continue end
		local domeDx, domeDz = oRoot.Position.X - dome.Center.X, oRoot.Position.Z - dome.Center.Z
		local maxDomeR = dome.Radius + 2.5
		if (domeDx * domeDx + domeDz * domeDz) > (maxDomeR * maxDomeR) then continue end

		local oUid = other.UserId
		local targetIsThief = CarryAndHatchService.IsCarryingStolen(other)
		if not targetIsThief then
			if now < (shoveVictimImmuneUntil[oUid] or 0) then
				sawVictimImmune = true
				continue
			end
			if targetMap and now < (targetMap[oUid] or 0) then
				sawOnTargetCd = true
				continue
			end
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

	-- Apply cooldowns (caster 0.8s [0.6s RaidUtility], per-target 4.0s, victim immunity 0.8s)
	shoveCasterCdUntil[uid] = now + casterCd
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

	local targetBountyBefore = BountyService.GetBounty(bestTarget)
	local returned, details = CarryAndHatchService.ReturnStolenRelics(bestTarget, player.DisplayName, player)
	if returned > 0 and targetBountyBefore > 0 then
		BountyService.TryClaimBounty(player, bestTarget)
	end

	DataProfileService.FireVFX(nil, "EMPShove", bestRoot.Position, outDir, dome.Center)
	DataProfileService.FireVFX(bestTarget, "EMPShoveVictim", outDir, cfg.KnockbackSpeed, cfg.KnockbackY)
	DataProfileService.FireVFX(player, "EMPShoveCooldown", casterCd)
	if returned > 0 then
		local first = details[1]
		local slotText = (first and first.SlotIndex) and ("Slot #" .. tostring(first.SlotIndex)) or "Vault"
		if first and first.OwnerId == player.UserId then
			DataProfileService.Notify(player, string.format("VAULT DEFENDED! Your %s returned safely to %s!", first.RelicName, slotText), "Success", 4.0)
		elseif first then
			DataProfileService.Notify(player, string.format("HERO INTERCEPT! Returned %s's %s to Vault %s!", first.OwnerName, first.RelicName, slotText), "Success", 4.0)
		end
		DataProfileService.Notify(bestTarget, "INTERCEPTED by " .. player.DisplayName .. "! Stolen loot warped back to its vault!", "Warning", 3.5)
	else
		DataProfileService.Notify(bestTarget, "SHOVED out by " .. player.DisplayName .. "!", "Warning", 1.6)
	end
end

-- === 3E: 2F BREACH PRESSURE WINDOW (Server-Authoritative Interior Check & Shield Safety) ===
local function isPlayerInsideFloor2ForBreach(base: Model, baseIdx: number, pane: BasePart, rootPos: Vector3): boolean
	local floor = BaseService.GetBaseFloor(base)
	if not floor then return false end
	if (rootPos - pane.Position).Magnitude > 14.0 then return false end
	if not BaseService.IsPointInsideBase(baseIdx, rootPos) then return false end

	local fPlayer = floor.CFrame:PointToObjectSpace(rootPos)
	local fPane = floor.CFrame:PointToObjectSpace(pane.Position)

	-- Strictly inside 2F behind front glass plane (local -Z is front facade, interior is Z > fPane.Z)
	if fPlayer.Z < (fPane.Z + 0.6) or fPlayer.Z > (fPane.Z + 14.0) or fPlayer.Z > (floor.Size.Z * 0.5 - 0.5) then
		return false
	end
	-- Horizontally inside side walls and near window width
	if math.abs(fPlayer.X) > (floor.Size.X * 0.5 - 0.8) or math.abs(fPlayer.X - fPane.X) > (pane.Size.X * 0.5 + 4.5) then
		return false
	end
	-- Strictly within 2F vertical band (rejects 1F ground & 3F!)
	local paneBottomLocalY = fPane.Y - pane.Size.Y * 0.5
	local paneTopLocalY = fPane.Y + pane.Size.Y * 0.5
	if fPlayer.Y < (paneBottomLocalY - 3.0) or fPlayer.Y > (paneTopLocalY + 3.5) then
		return false
	end
	return true
end

local function applyBreachTrackingHighlight(thief: Player): number
	local uid = thief.UserId
	local char = thief.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not root then return BREACH_TRACK_DURATION end

	local prof = DataProfileService.GetProfile(thief)
	local trackDur = (prof and prof.OwnedPasses.RaidUtility) and BREACH_TRACK_DURATION_UTILITY or BREACH_TRACK_DURATION

	local token = (breachTrackTokenByUser[uid] or 0) + 1
	breachTrackTokenByUser[uid] = token

	local old = char:FindFirstChild("BreachTrackerHighlight")
	if old then old:Destroy() end

	local hl = Instance.new("Highlight")
	hl.Name = "BreachTrackerHighlight"
	hl.FillColor = Color3.fromRGB(255, 55, 65)
	hl.FillTransparency = 0.45
	hl.OutlineColor = Color3.fromRGB(255, 205, 45)
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = char

	root:SetAttribute("BreachTrackedUntil", workspace:GetServerTimeNow() + trackDur)

	task.delay(trackDur, function()
		if breachTrackTokenByUser[uid] ~= token then return end
		if hl.Parent then hl:Destroy() end
		if root.Parent then
			root:SetAttribute("BreachTrackedUntil", 0)
		end
	end)
	return trackDur
end

local function setupBreachWindows()
	table.clear(breachWindowsByBase)
	for _, idx in BaseService.GetAllBaseIndices() do
		local base = BaseService.GetBaseModel(idx)
		if not base then continue end
		local bw, pane = BaseService.GetBreachWindow(base)
		if not bw or not pane then continue end

		local floor = BaseService.GetBaseFloor(base)
		local inwardWorld = floor
			and Vector3.new(floor.Position.X - pane.Position.X, 0, floor.Position.Z - pane.Position.Z)
			or -BaseService.GetBaseOutwardDir(base)
		if inwardWorld.Magnitude > 0.01 then
			inwardWorld = inwardWorld.Unit
		else
			inwardWorld = -BaseService.GetBaseOutwardDir(base)
		end

		local anchor = pane:FindFirstChild("BreachPromptAnchor") :: Attachment?
		if not anchor then
			anchor = Instance.new("Attachment")
			anchor.Name = "BreachPromptAnchor"
			anchor.Parent = pane
		end
		anchor.Position = pane.CFrame:VectorToObjectSpace(inwardWorld) * 2.5 + Vector3.new(0, -1.2, 0)

		local prompt = anchor:FindFirstChild("BreachWindowPrompt") :: ProximityPrompt?
		if not prompt then
			prompt = Instance.new("ProximityPrompt")
			prompt.Name = "BreachWindowPrompt"
			prompt.Parent = anchor
		end
		prompt.ActionText = "Breach Window"
		prompt.ObjectText = "2F Pressure Window"
		prompt.HoldDuration = BREACH_HOLD_SECONDS
		prompt.MaxActivationDistance = 10.0
		prompt.RequiresLineOfSight = true
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.ClickablePrompt = true
		prompt.Enabled = true

		bw:SetAttribute("BreachState", "Intact")
		breachWindowsByBase[idx] = {
			BaseIndex = idx,
			Base = base,
			WindowModel = bw,
			GlassPane = pane,
			Prompt = prompt,
			OrigTransparency = pane.Transparency,
			State = "Intact",
			Token = 0,
		}
	end
end

local function handleBreachWindowPrompt(prompt: ProximityPrompt, player: Player)
	local base = BaseService.FindOwningBase(prompt)
	if not base then return end
	local baseIdx = tonumber(base:GetAttribute("BaseIndex")) or tonumber(string.match(base.Name, "^Base_(%d+)$")) or 0
	local rec = breachWindowsByBase[baseIdx]
	if not rec or rec.Prompt ~= prompt then return end
	if rec.State ~= "Intact" then return end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local meta = DataProfileService.GetMeta(player)
	if not root or not hum or hum.Health <= 0 or not meta then return end
	if workspace:GetServerTimeNow() < meta.StunnedUntil then return end

	if not isPlayerInsideFloor2ForBreach(base, baseIdx, rec.GlassPane, root.Position) then
		DataProfileService.Notify(player, "You must be inside 2F to use the Pressure Window!", "Warning", 2.0)
		return
	end

	local ownerId = BaseService.GetBaseOwnerUserId(baseIdx)
	if ownerId == 0 then return end

	if player.UserId == ownerId then
		-- Owner quick-exit: no alarm, no tracking highlight; collision group keeps rivals 100% blocked!
		rec.Token += 1
		local tok = rec.Token
		rec.State = "OwnerPass"
		rec.WindowModel:SetAttribute("BreachState", "OwnerPass")
		rec.GlassPane.CollisionGroup = "BaseShield_" .. baseIdx
		rec.GlassPane.CanCollide = true
		rec.GlassPane.Transparency = 0.88
		rec.Prompt.Enabled = false

		MovementAuthorityService.GrantLaunchGrace(player, 1.5)
		DataProfileService.FireVFX(player, "BreachWindowOwnerPass", rec.GlassPane.Position)
		task.delay(BREACH_OWNER_PASS_DURATION, function()
			if rec.Token == tok then
				restoreBreachWindow(rec, false)
			end
		end)
	else
		-- Thief breach: blocked when base shield is locked
		local protected = RaidAndGadgetService.IsBaseProtected(baseIdx)
		if protected then
			DataProfileService.Notify(player, "Blocked by Base Laser Shield!", "Warning", 2.5)
			return
		end

		rec.Token += 1
		local tok = rec.Token
		rec.State = "Shattered"
		rec.WindowModel:SetAttribute("BreachState", "Shattered")
		rec.GlassPane.CollisionGroup = "Default"
		rec.GlassPane.CanCollide = false
		rec.GlassPane.Transparency = 1
		rec.Prompt.Enabled = false

		RaidAndGadgetService.CancelStealth(player)
		local trackDur = applyBreachTrackingHighlight(player)
		MovementAuthorityService.GrantLaunchGrace(player, 1.5)

		local outDir = BaseService.GetBaseOutwardDir(base)
		DataProfileService.FireVFX(nil, "BreachWindowShatter", rec.GlassPane.Position, outDir, player.UserId, baseIdx)
		BaseService.TriggerBaseAlert(baseIdx, BASE_ALERT_DURATION)
		broadcastHarborAlert("BreachWindow", player, baseIdx, nil, nil)
		DataProfileService.RecordFunnelMilestone(player, "FirstRaidOrBreach", "Breach2F")

		local owner = Players:GetPlayerByUserId(ownerId)
		if owner then
			DataProfileService.FireVFX(owner, "HarborAlertBanner", {
				Kind = "OwnerBreachAlert",
				Actor = player.DisplayName,
				BaseIndex = baseIdx,
				OwnerUserId = ownerId,
				Duration = 5.0,
			})
			DataProfileService.Notify(
				owner,
				string.format("BREACH ALARM! %s shattered your 2F window! Follow them out to intercept!", player.DisplayName),
				"Warning",
				5.0
			)
		end
		DataProfileService.Notify(player, string.format("2F WINDOW SHATTERED! Alarm triggered — tracked for %.1fs!", trackDur), "Warning", 3.5)

		task.delay(BREACH_SHATTER_DURATION, function()
			if rec.Token == tok then
				restoreBreachWindow(rec, true)
			end
		end)
	end
end

function RaidAndGadgetService.Start()
	CarryAndHatchService.SetRaidStealHandler(handleRaidSteal)
	CarryAndHatchService.SetStolenCarryHandler(RaidAndGadgetService.CancelStealth)
	setupBreachWindows()

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "LockShieldPrompt" then
			if BaseService.EnsureOwnBase(prompt, player, "You can only control YOUR own base shield!", false) then
				RaidAndGadgetService.ToggleShield(player)
			end
		elseif prompt.Name == "BreachWindowPrompt" then
			handleBreachWindowPrompt(prompt, player)
		end
	end)

	local function bindCharCleanup(p: Player)
		if charRemovingConns[p.UserId] then
			charRemovingConns[p.UserId]:Disconnect()
		end
		charRemovingConns[p.UserId] = p.CharacterRemoving:Connect(function()
			RaidAndGadgetService.CancelStealth(p)
		end)
	end
	for _, p in Players:GetPlayers() do
		bindCharCleanup(p)
	end
	Players.PlayerAdded:Connect(bindCharCleanup)

	local useRe = RS.Remotes:WaitForChild("UseGadget") :: RemoteEvent
	useRe.OnServerEvent:Connect(function(player: Player, gadgetId: any, aimDir: any)
		if typeof(gadgetId) ~= "string" or not VALID_GADGETS[gadgetId] then return end
		local prof = DataProfileService.GetProfile(player)
		local meta = DataProfileService.GetMeta(player)
		if not prof or not meta then return end

		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or not hum or hum.Health <= 0 then return end

		local uid = player.UserId
		local clockNow = os.clock()
		if (clockNow - (useGadgetLastAt[uid] or 0)) < USE_GADGET_DEBOUNCE_SECONDS then
			return
		end
		useGadgetLastAt[uid] = clockNow
		local function notifyThrottled(msg: string, kind: string, dur: number)
			if (clockNow - (useGadgetNotifyAt[uid] or 0)) < USE_GADGET_NOTIFY_COOLDOWN then return end
			useGadgetNotifyAt[uid] = clockNow
			DataProfileService.Notify(player, msg, kind, dur)
		end

		if CarryAndHatchService.IsCarryingStolen(player) then
			notifyThrottled("ATTACK & MOVEMENT GADGETS LOCKED while carrying stolen loot! Sprint back to your Base!", "Warning", 2.2)
			return
		end
		if workspace:GetServerTimeNow() < meta.StunnedUntil then
			notifyThrottled("Stunned! Can't use gadgets right now!", "Warning", 1.8)
			return
		end
		local lv = prof.Upgrades[gadgetId] or 0
		if lv < 1 then
			local def = UpgradeConfig.Upgrades[gadgetId]
			notifyThrottled("Unlock " .. (def and def.Name or gadgetId) .. " in the Upgrades Shop first!", "Info", 2.8)
			return
		end
		local rem = getCooldownRemaining(player, gadgetId)
		if rem > 0.1 then
			notifyThrottled(string.format("Cooldown: %.1fs", rem), "Info", 1.5)
			return
		end

		if gadgetId == "StunBaton" then
			if useStunBaton(player, lv) then
				setCooldown(player, gadgetId, lv)
				Analytics.LogCustom(player, "GadgetUsed", 1, "Gadget - " .. gadgetId)
			else
				local map = cooldowns[uid]
				if not map then
					map = {}
					cooldowns[uid] = map
				end
				map[gadgetId] = workspace:GetServerTimeNow() + STUN_WHIFF_COOLDOWN
			end
		elseif gadgetId == "OpticalCloak" then
			local cloakDur = UpgradeConfig.GetCloakDuration(lv, prof.OwnedPasses.RaidUtility == true)
			setCharacterStealth(player, 0.88, cloakDur)
			setCooldown(player, gadgetId, lv)
			Analytics.LogCustom(player, "GadgetUsed", 1, "Gadget - " .. gadgetId)
			DataProfileService.Notify(player, string.format("OPTICAL CLOAK active for %.1fs! Guards & rivals can barely see you!", cloakDur), "Success", 3)
		elseif gadgetId == "QuantumGrapple" then
			if useQuantumGrapple(player, lv, typeof(aimDir) == "Vector3" and aimDir or nil) then
				setCooldown(player, gadgetId, lv)
				Analytics.LogCustom(player, "GadgetUsed", 1, "Gadget - " .. gadgetId)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local uid = player.UserId
		if charRemovingConns[uid] then
			charRemovingConns[uid]:Disconnect()
			charRemovingConns[uid] = nil
		end
		cooldowns[uid] = nil
		stealthTokenByUser[uid] = nil
		stealthSavedByUser[uid] = nil
		breachTrackTokenByUser[uid] = nil
		shoveCasterCdUntil[uid] = nil
		shoveTargetCdUntil[uid] = nil
		shoveVictimImmuneUntil[uid] = nil
		newbieActiveByUser[uid] = nil
		newbieWarned30sByUser[uid] = nil
		useGadgetLastAt[uid] = nil
		useGadgetNotifyAt[uid] = nil
		lastRaidStealBountyAt[uid] = nil
		local needle = "_" .. tostring(uid) .. "_"
		for key in lastAlertByKey do
			if string.find(key, needle, 1, true) then
				lastAlertByKey[key] = nil
			end
		end
		for _, map in shoveTargetCdUntil do
			map[uid] = nil
		end
		for _, map in lastRaidStealBountyAt do
			map[uid] = nil
		end
	end)

	-- 0.5s Shield visual & local-space anti-intrusion enforcement loop (rotation-safe for 180-deg harbor!)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = workspace:GetServerTimeNow()
			for _, idx in BaseService.GetAllBaseIndices() do
				local base = BaseService.GetBaseModel(idx)
				if not base then continue end
				local ownerId = BaseService.GetBaseOwnerUserId(idx)
				local wall = BaseService.GetBaseShieldWall(base)
				local _, shieldLbl = BaseService.GetHeaderLabels(base)

				if ownerId == 0 then
					lastShieldVisualByBase[idx] = nil
					if wall then
						wall.CanCollide = false
						wall.Transparency = 0.94
					end
					base:SetAttribute("ShieldProtected", false)
					BaseService.SyncHarborVisualState(idx, false)
					continue
				end

				local ownerMeta = DataProfileService.GetMetaByUserId(ownerId)
				if ownerMeta and ownerMeta.NewbieEndTime > 0 then
					local nRem = ownerMeta.NewbieEndTime - now
					if nRem > 0 then
						newbieActiveByUser[ownerId] = true
						if base:GetAttribute("NewbieEndTime") ~= ownerMeta.NewbieEndTime then
							base:SetAttribute("NewbieEndTime", ownerMeta.NewbieEndTime)
						end
						if nRem <= NEWBIE_WARN_SECONDS and not newbieWarned30sByUser[ownerId] then
							newbieWarned30sByUser[ownerId] = true
							local owner = Players:GetPlayerByUserId(ownerId)
							if owner then
								DataProfileService.Notify(owner, "NEWBIE SHIELD ENDS IN 30s! Use your 1F Lock Shield button [L] to stay protected!", "Warning", 5.5)
								DataProfileService.SyncClient(owner)
							end
						end
					else
						ownerMeta.NewbieEndTime = 0
						if ownerMeta.ShieldManualOff and now >= ownerMeta.ShieldEndTime then
							ownerMeta.ShieldManualOff = false
						end
						base:SetAttribute("NewbieEndTime", 0)
						if newbieActiveByUser[ownerId] then
							newbieActiveByUser[ownerId] = nil
							newbieWarned30sByUser[ownerId] = nil
							local owner = Players:GetPlayerByUserId(ownerId)
							if owner then
								DataProfileService.Notify(owner, "NEWBIE SHIELD EXPIRED! Press [L] or use the 1F Lock Shield button to protect your base!", "Warning", 4.5)
								DataProfileService.SyncClient(owner)
							end
						end
					end
				end

				local protected, isNewbie, rem = RaidAndGadgetService.IsBaseProtected(idx)
				base:SetAttribute("ShieldProtected", protected)
				applyShieldVisuals(base, idx, wall, shieldLbl, protected, isNewbie, rem)
				BaseService.SyncHarborVisualState(idx, protected)

				if protected then
					-- Shield red line: immediately restore any shattered 2F breach window while shield is active
					restoreShatteredBreachForBase(base)
					evictIntrudersFromBase(idx, base, ownerId, wall, nil, false)
				end
			end
		end
	end)
end

return RaidAndGadgetService
