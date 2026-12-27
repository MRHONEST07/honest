--!strict
-- RTBF-Compliant DataStoreService with Session Lock + OrderedDataStore Leaderboard + Profile State Hub

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local SSS = game:GetService("ServerScriptService")

local FormatUtil = require(RS.Shared.FormatUtil)
local GameConfig = require(RS.Config.GameConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local RelicConfig = require(RS.Config.RelicConfig)
local UpgradeConfig = require(RS.Config.UpgradeConfig)
local Analytics = require(SSS:WaitForChild("Analytics"))

export type RelicItem = {
	Uid: string,
	RelicId: string,
	Mutations: {string},
	Locked: boolean?,
	InsurancePaid: boolean?,
}

export type PedestalData = {
	Item: RelicItem?,
	StoredCash: number,
}

export type PlayerProfile = {
	Coins: number,
	TotalEarned: number,
	RebirthLevel: number,
	SpeedTrainXP: number,
	FirstDeRustDone: boolean,
	OnboardingStep: number,
	Upgrades: {[string]: number},
	Pedestals: {[string]: PedestalData},
	Inventory: {RelicItem},
	Index: {[string]: boolean},
	IndexCount: number,
	UnlockedRelics: {[string]: boolean},
	CollectionMilestones: {[string]: boolean},
	OwnedPasses: {[string]: boolean},
	ClaimedStarterPackCash: boolean,
	FirstFunnelFlags: {[string]: boolean},
	LuckBoostUntil: number,
	DailyStreak: number,
	LastDailyClaim: number,
	SessionPlaySeconds: number,
	ClaimedWheelMilestones: {[string]: boolean},
	FreeSpins: number,
	RecentPurchaseIds: {string},
	NewbieShieldRemaining: number?,
	PendingSmugglerCredits: number?,
	ActiveJobId: string?,
	SessionHeartbeat: number?,
	SessionLock: string?,
	SessionTimestamp: number?,
	SessionToken: string?,
}

local DataProfileService = {}

local PROFILE_STORE_NAME = "AbyssSteal_Profiles_v1"
local LB_COINS_NAME = "AbyssSteal_TopCoins_v1"
local SESSION_GUID = HttpService:GenerateGUID(false)
local ACTIVE_JOB_ID = if game.JobId ~= "" then game.JobId else ("Studio_" .. SESSION_GUID)
local MAX_LOAD_RETRIES = 4
local SESSION_LOCK_STALE_SECONDS = 120
local SESSION_HEARTBEAT_INTERVAL = 45
local LB_REFRESH_INTERVAL = 60
local LB_WRITE_MIN_INTERVAL = 120
local MAX_RECENT_PURCHASE_IDS = 150
local MAX_NAME_CACHE = 250
local NAME_CACHE_TTL = 600
local INITIAL_STATE_COOLDOWN = 1.0

local profileStore: GlobalDataStore? = nil
local topCoinsStore: OrderedDataStore? = nil

if game.PlaceId > 0 then
	pcall(function()
		profileStore = DataStoreService:GetDataStore(PROFILE_STORE_NAME)
		topCoinsStore = DataStoreService:GetOrderedDataStore(LB_COINS_NAME)
	end)
end

local profiles: {[number]: PlayerProfile} = {}
local nameCache: {[number]: {Name: string, CachedAt: number}} = {}
local nameCacheCount = 0
local activeSaves = 0
local saveInFlight: {[number]: boolean} = {}
local lastLeaderboardWriteAt: {[number]: number} = {}
local lastInitialStateAt: {[number]: number} = {}
local friendPairCache: {[string]: boolean} = {}
local preShutdownHooks: {(Player) -> ()} = {}
local started = false
local cachedLbLines: {string}? = nil
local runtimeMeta: {[number]: {
	BaseIndex: number,
	FriendCount: number,
	ShieldEndTime: number,
	NewbieEndTime: number,
	ShieldManualOff: boolean,
	ShieldBreakImmunityUntil: number,
	ShieldCooldownUntil: number,
	ShieldToggleCooldownUntil: number,
	Unsaved: boolean,
	Unloading: boolean,
	SessionToken: string,
	PolicyRestrictedRandom: boolean,
	IncomePerSec: number,
	LoadedAt: number,
	IsSprinting: boolean,
	IsJetpacking: boolean,
	StunnedUntil: number,
	StunImmuneUntil: number,
	SlowedUntil: number,
	CloakedUntil: number,
}} = {}

local function sanitizeNumber(v: any, defaultVal: number, minVal: number?, maxVal: number?, isInt: boolean?): number
	if not FormatUtil.IsFiniteNumber(v) then
		return defaultVal
	end
	local n = v :: number
	if isInt then
		n = math.floor(n)
	end
	if minVal ~= nil and n < minVal then
		n = minVal
	end
	if maxVal ~= nil and n > maxVal then
		n = maxVal
	end
	return n
end

local function makeFriendPairKey(a: number, b: number): string
	if a < b then
		return tostring(a) .. ":" .. tostring(b)
	end
	return tostring(b) .. ":" .. tostring(a)
end

local function deepClone(v: any): any
	if typeof(v) ~= "table" then
		return v
	end
	local out: {[any]: any} = {}
	for k, val in v do
		out[k] = deepClone(val)
	end
	return out
end

local function createDefaultProfile(): PlayerProfile
	local upgrades: {[string]: number} = {}
	for _, id in UpgradeConfig.OrderedIds do
		upgrades[id] = 0
	end
	-- Give Starter Stun Baton Lv.1 for instant fun PvP defense!
	upgrades.StunBaton = 1

	return {
		Coins = 0,
		TotalEarned = 0,
		RebirthLevel = 0,
		SpeedTrainXP = 0,
		FirstDeRustDone = false,
		OnboardingStep = 1,
		Upgrades = upgrades,
		Pedestals = {},
		Inventory = {},
		Index = {},
		IndexCount = 0,
		UnlockedRelics = {},
		CollectionMilestones = {},
		OwnedPasses = {},
		ClaimedStarterPackCash = false,
		FirstFunnelFlags = {},
		LuckBoostUntil = 0,
		DailyStreak = 0,
		LastDailyClaim = 0,
		SessionPlaySeconds = 0,
		ClaimedWheelMilestones = {},
		FreeSpins = 1,
		RecentPurchaseIds = {},
		NewbieShieldRemaining = GameConfig.NewbieShieldSeconds,
		PendingSmugglerCredits = 0,
		ActiveJobId = ACTIVE_JOB_ID,
		SessionHeartbeat = os.time(),
		SessionLock = ACTIVE_JOB_ID,
		SessionTimestamp = os.time(),
		SessionToken = nil,
	}
end

local function reconcileProfile(raw: any): PlayerProfile
	local def = createDefaultProfile()
	if typeof(raw) ~= "table" then
		return def
	end
	if FormatUtil.IsFiniteNumber(raw.Scrap) and raw.Scrap > 0 and raw.Scrap < 1e12 then
		raw.Coins = sanitizeNumber(raw.Coins, 0, 0) + math.floor(raw.Scrap * 4)
	end
	raw.Scrap = nil
	raw.FusionPity = nil
	for k, v in def do
		if raw[k] == nil then
			raw[k] = v
		end
	end
	raw.Coins = sanitizeNumber(raw.Coins, 0, 0)
	raw.TotalEarned = sanitizeNumber(raw.TotalEarned, 0, 0)
	raw.RebirthLevel = sanitizeNumber(raw.RebirthLevel, 0, 0, #GameConfig.RebirthTiers, true)
	raw.SpeedTrainXP = sanitizeNumber(raw.SpeedTrainXP, 0, 0, 1e9, true)
	raw.OnboardingStep = sanitizeNumber(raw.OnboardingStep, 1, 1, 100, true)
	raw.LuckBoostUntil = sanitizeNumber(raw.LuckBoostUntil, 0, 0)
	raw.DailyStreak = sanitizeNumber(raw.DailyStreak, 0, 0, 7, true)
	raw.LastDailyClaim = sanitizeNumber(raw.LastDailyClaim, 0, 0, nil, true)
	raw.SessionPlaySeconds = sanitizeNumber(raw.SessionPlaySeconds, 0, 0, nil, true)
	raw.FreeSpins = sanitizeNumber(raw.FreeSpins, 1, 0, 10000, true)
	raw.PendingSmugglerCredits = sanitizeNumber(raw.PendingSmugglerCredits, 0, 0, 1000, true)
	if raw.NewbieShieldRemaining ~= nil then
		raw.NewbieShieldRemaining = sanitizeNumber(raw.NewbieShieldRemaining, 0, 0, GameConfig.NewbieShieldSeconds)
	elseif raw.FirstDeRustDone == true then
		raw.NewbieShieldRemaining = 0
	else
		raw.NewbieShieldRemaining = GameConfig.NewbieShieldSeconds
	end
	if typeof(raw.Upgrades) ~= "table" then raw.Upgrades = def.Upgrades end
	local maxCarryLv = UpgradeConfig.Upgrades.CarryCapacity and UpgradeConfig.Upgrades.CarryCapacity.MaxLevel or 12
	if FormatUtil.IsFiniteNumber(raw.Upgrades.DualCarry) and raw.Upgrades.DualCarry > 0 then
		raw.Upgrades.CarryCapacity = math.max(sanitizeNumber(raw.Upgrades.CarryCapacity, 0, 0, maxCarryLv, true), math.min(maxCarryLv, math.floor(raw.Upgrades.DualCarry)))
	end
	for _, oldId in {"DualCarry", "AutoTurret", "TripwireTrap", "HoloDecoy", "RecallBeacon"} do
		raw.Upgrades[oldId] = nil
	end
	for _, id in UpgradeConfig.OrderedIds do
		local uDef = UpgradeConfig.Upgrades[id]
		local maxLv = (uDef and uDef.MaxLevel > 0) and uDef.MaxLevel or nil
		local defaultLv = (id == "StunBaton") and 1 or 0
		if raw.Upgrades[id] == nil then
			raw.Upgrades[id] = defaultLv
		else
			raw.Upgrades[id] = sanitizeNumber(raw.Upgrades[id], defaultLv, 0, maxLv, true)
		end
	end
	if typeof(raw.Pedestals) ~= "table" then raw.Pedestals = {} end
	for _, pData in raw.Pedestals do
		if typeof(pData) == "table" then
			pData.StoredCash = sanitizeNumber(pData.StoredCash, 0, 0)
		end
	end
	if typeof(raw.Inventory) ~= "table" then
		raw.Inventory = {}
	else
		local cleanInv: {RelicItem} = {}
		for _, item in raw.Inventory do
			if typeof(item) == "table" and typeof(item.RelicId) == "string" and typeof(item.Uid) == "string" then
				if typeof(item.Mutations) ~= "table" then
					item.Mutations = {}
				end
				table.insert(cleanInv, item :: RelicItem)
			end
		end
		raw.Inventory = cleanInv
	end
	if typeof(raw.Index) ~= "table" then raw.Index = {} end
	if typeof(raw.UnlockedRelics) ~= "table" then raw.UnlockedRelics = {} end
	if typeof(raw.CollectionMilestones) ~= "table" then raw.CollectionMilestones = {} end
	if typeof(raw.OwnedPasses) ~= "table" then raw.OwnedPasses = {} end
	if typeof(raw.FirstFunnelFlags) ~= "table" then raw.FirstFunnelFlags = {} end
	if raw.ClaimedStarterPackCash == nil then
		raw.ClaimedStarterPackCash = (raw.OwnedPasses.StarterPack == true)
	end
	if typeof(raw.ClaimedWheelMilestones) ~= "table" then raw.ClaimedWheelMilestones = {} end

	-- Backward-compatible migration to MAX_RECENT_PURCHASE_IDS ring buffer (preserve newest IDs!)
	local recentIds: {string} = {}
	local seenIds: {[string]: boolean} = {}
	local function pushUniqueId(idVal: any)
		if typeof(idVal) == "string" and idVal ~= "" and not seenIds[idVal] then
			seenIds[idVal] = true
			table.insert(recentIds, idVal)
		end
	end
	if typeof(raw.RecentPurchaseIds) == "table" then
		for _, idVal in raw.RecentPurchaseIds do
			pushUniqueId(idVal)
		end
	end
	if typeof(raw.ReceiptOrder) == "table" then
		for _, idVal in raw.ReceiptOrder do
			pushUniqueId(idVal)
		end
	end
	-- Trim ordered lists first so arbitrary-order hash entries from legacy raw.Receipts never evict newer IDs
	while #recentIds > MAX_RECENT_PURCHASE_IDS do
		table.remove(recentIds, 1)
	end
	if typeof(raw.Receipts) == "table" then
		for idVal, recorded in raw.Receipts do
			if #recentIds >= MAX_RECENT_PURCHASE_IDS then
				break
			end
			if recorded == true then
				pushUniqueId(idVal)
			end
		end
	end
	raw.RecentPurchaseIds = recentIds
	raw.Receipts = nil
	raw.ReceiptOrder = nil

	-- Backward-compatible migration: legacy Index -> permanent UnlockedRelics (combo keys)
	local speciesHasVariant: {[string]: boolean} = {}
	for comboKey, unlocked in raw.UnlockedRelics do
		if unlocked == true and typeof(comboKey) == "string" then
			local rId = FormatUtil.ParseRelicComboKey(comboKey)
			if RelicConfig.ById[rId] then
				speciesHasVariant[rId] = true
			end
		end
	end

	-- Pass 1: migrate legacy "<relicId>_<mutId>" entries
	for k, v in raw.Index do
		if v == true and typeof(k) == "string" and not RelicConfig.ById[k] then
			for mutId in MutationConfig.Mutations do
				local suffix = "_" .. mutId
				if #k > #suffix and string.sub(k, -#suffix) == suffix then
					local baseId = string.sub(k, 1, #k - #suffix)
					if RelicConfig.ById[baseId] then
						raw.UnlockedRelics[baseId .. "|" .. mutId] = true
						speciesHasVariant[baseId] = true
					end
					break
				end
			end
		end
	end

	-- Pass 2: migrate plain "<relicId>" entries only when no variant combo exists yet
	for k, v in raw.Index do
		if v == true and typeof(k) == "string" and RelicConfig.ById[k] and not speciesHasVariant[k] then
			raw.UnlockedRelics[k .. "|Standard"] = true
			speciesHasVariant[k] = true
		end
	end

	-- Backfill any relics currently placed on pedestals or held in inventory
	for _, pData in raw.Pedestals do
		if typeof(pData) == "table" and typeof(pData.Item) == "table" and typeof(pData.Item.RelicId) == "string" then
			if RelicConfig.ById[pData.Item.RelicId] then
				local ck = FormatUtil.MakeRelicComboKey(pData.Item.RelicId, typeof(pData.Item.Mutations) == "table" and pData.Item.Mutations or nil)
				raw.UnlockedRelics[ck] = true
			end
		end
	end
	for _, item in raw.Inventory do
		if typeof(item) == "table" and typeof(item.RelicId) == "string" and RelicConfig.ById[item.RelicId] then
			local ck = FormatUtil.MakeRelicComboKey(item.RelicId, typeof(item.Mutations) == "table" and item.Mutations or nil)
			raw.UnlockedRelics[ck] = true
		end
	end

	-- Rebuild legacy Index mirror from permanent UnlockedRelics & compute IndexCount (valid relics only)
	local cnt = 0
	for comboKey, unlocked in raw.UnlockedRelics do
		if unlocked == true and typeof(comboKey) == "string" then
			local rId, variant = FormatUtil.ParseRelicComboKey(comboKey)
			if RelicConfig.ById[rId] then
				cnt += 1
				raw.Index[rId] = true
				if variant ~= "Standard" then
					for mut in string.gmatch(variant, "[^+]+") do
						if MutationConfig.Mutations[mut] then
							raw.Index[rId .. "_" .. mut] = true
						end
					end
				end
			end
		end
	end
	raw.IndexCount = cnt

	-- Permanently grant any milestone already reached (never clear existing true flags)
	local colProg = FormatUtil.GetCollectionProgress(raw.UnlockedRelics, raw.CollectionMilestones)
	for _, ms in GameConfig.CollectionIndex.Milestones do
		if colProg.Percent >= ms.Percent then
			raw.CollectionMilestones[ms.Id] = true
		end
	end
	return raw :: PlayerProfile
end

function DataProfileService.GetKey(userId: number): string
	-- RTBF-compliant UserId key format
	return "User_" .. tostring(userId)
end

function DataProfileService.GetProfile(player: Player): PlayerProfile?
	return profiles[player.UserId]
end

function DataProfileService.GetProfileByUserId(userId: number): PlayerProfile?
	return profiles[userId]
end

function DataProfileService.GetMeta(player: Player)
	return runtimeMeta[player.UserId]
end

function DataProfileService.GetMetaByUserId(userId: number)
	return runtimeMeta[userId]
end

function DataProfileService.IsUnsaved(player: Player): boolean
	local meta = runtimeMeta[player.UserId]
	return not meta or meta.Unsaved == true
end

local function readLockOwner(oldData: any): (string?, number, string?)
	if typeof(oldData) ~= "table" then
		return nil, 0, nil
	end
	local owner: string? = nil
	if typeof(oldData.ActiveJobId) == "string" and oldData.ActiveJobId ~= "" then
		owner = oldData.ActiveJobId
	elseif typeof(oldData.SessionLock) == "string" and oldData.SessionLock ~= "" then
		owner = oldData.SessionLock
	end
	local token: string? = nil
	if typeof(oldData.SessionToken) == "string" and oldData.SessionToken ~= "" then
		token = oldData.SessionToken
	end
	local hb = tonumber(oldData.SessionHeartbeat) or tonumber(oldData.SessionTimestamp) or 0
	return owner, hb, token
end

function DataProfileService.RegisterPreShutdownHook(fn: (Player) -> ())
	table.insert(preShutdownHooks, fn)
end

function DataProfileService.HasReceipt(player: Player, purchaseId: string): boolean
	local prof = profiles[player.UserId]
	if not prof or typeof(prof.RecentPurchaseIds) ~= "table" then
		return false
	end
	for _, existingId in prof.RecentPurchaseIds do
		if existingId == purchaseId then
			return true
		end
	end
	return false
end

function DataProfileService.RecordReceipt(player: Player, purchaseId: string)
	local prof = profiles[player.UserId]
	if not prof then return end
	if typeof(prof.RecentPurchaseIds) ~= "table" then
		prof.RecentPurchaseIds = {}
	end
	for _, existingId in prof.RecentPurchaseIds do
		if existingId == purchaseId then
			return
		end
	end
	table.insert(prof.RecentPurchaseIds, purchaseId)
	while #prof.RecentPurchaseIds > MAX_RECENT_PURCHASE_IDS do
		table.remove(prof.RecentPurchaseIds, 1)
	end
end

function DataProfileService.ForgetReceipt(player: Player, purchaseId: string)
	local prof = profiles[player.UserId]
	if not prof or typeof(prof.RecentPurchaseIds) ~= "table" then return end
	for i = #prof.RecentPurchaseIds, 1, -1 do
		if prof.RecentPurchaseIds[i] == purchaseId then
			table.remove(prof.RecentPurchaseIds, i)
		end
	end
end

function DataProfileService.RecordFunnelMilestone(player: Player, milestoneName: string, detail: string?): boolean
	local prof = profiles[player.UserId]
	if not prof then return false end
	if typeof(prof.FirstFunnelFlags) ~= "table" then
		prof.FirstFunnelFlags = {}
	end
	if prof.FirstFunnelFlags[milestoneName] then
		return false
	end
	prof.FirstFunnelFlags[milestoneName] = true
	Analytics.LogFunnelMilestone(player, milestoneName, detail)
	return true
end

local function setStat(ls: Instance, className: "StringValue" | "IntValue", name: string, value: any)
	local stat = ls:FindFirstChild(name)
	if not stat then
		stat = Instance.new(className)
		stat.Name = name
		stat.Parent = ls
	end
	(stat :: any).Value = value
end

function DataProfileService.UpdateLeaderstats(player: Player)
	local prof = profiles[player.UserId]
	local meta = runtimeMeta[player.UserId]
	if not prof then return end
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		ls.Parent = player
	end
	setStat(ls, "StringValue", "Cash", FormatUtil.Cash(prof.Coins))
	setStat(ls, "StringValue", "Income/s", FormatUtil.Cash(meta and meta.IncomePerSec or 0) .. "/s")
	setStat(ls, "IntValue", "Rebirths", prof.RebirthLevel)
end

function DataProfileService.SyncClient(player: Player)
	local prof = profiles[player.UserId]
	local meta = runtimeMeta[player.UserId]
	if not prof or not meta then return end
	DataProfileService.UpdateLeaderstats(player)
	local re = RS.Remotes:FindFirstChild("StateSync") :: RemoteEvent?
	if re then
		local now = os.time()
		local colProg = FormatUtil.GetCollectionProgress(prof.UnlockedRelics, prof.CollectionMilestones)
		re:FireClient(player, {
			Coins = prof.Coins,
			TotalEarned = prof.TotalEarned,
			RebirthLevel = prof.RebirthLevel,
			SpeedTrainXP = prof.SpeedTrainXP or 0,
			SpeedTrainRequired = UpgradeConfig.GetSpeedTrainRequired(prof.Upgrades.Speed or 0),
			FirstDeRustDone = prof.FirstDeRustDone,
			OnboardingStep = prof.OnboardingStep,
			Upgrades = prof.Upgrades,
			Pedestals = prof.Pedestals,
			Inventory = prof.Inventory,
			Index = prof.Index,
			IndexCount = prof.IndexCount,
			UnlockedRelics = prof.UnlockedRelics,
			CollectionMilestones = prof.CollectionMilestones,
			CollectionPercent = colProg.Percent,
			CollectionIncomeBonus = colProg.IncomeBonus,
			CollectionSpeciesCount = colProg.UnlockedSpecies,
			OwnedPasses = prof.OwnedPasses,
			LuckBoostRemaining = math.max(0, prof.LuckBoostUntil - now),
			DailyStreak = prof.DailyStreak,
			CanClaimDaily = (now - prof.LastDailyClaim) >= 79200 or prof.LastDailyClaim == 0,
			SessionPlaySeconds = prof.SessionPlaySeconds,
			FreeSpins = prof.FreeSpins,
			BaseIndex = meta.BaseIndex,
			FriendCount = meta.FriendCount,
			IncomePerSec = meta.IncomePerSec,
			ShieldRemaining = meta.ShieldManualOff and 0 or math.max(0, meta.ShieldEndTime - workspace:GetServerTimeNow()),
			NewbieRemaining = meta.ShieldManualOff and 0 or math.max(0, meta.NewbieEndTime - workspace:GetServerTimeNow()),
			ShieldManualOff = meta.ShieldManualOff == true,
			PolicyRestrictedRandom = meta.PolicyRestrictedRandom,
			PendingSmugglerCredits = prof.PendingSmugglerCredits or 0,
			IsPrivateServer = game.PrivateServerId ~= "",
			IsStudio = RunService:IsStudio(),
		})
	end
end

function DataProfileService.Notify(player: Player, msg: string, kind: string?, duration: number?)
	local re = RS.Remotes:FindFirstChild("Notify") :: RemoteEvent?
	if re then
		re:FireClient(player, {
			Text = msg,
			Kind = kind or "Info",
			Duration = duration or 3.5,
		})
	end
end

function DataProfileService.Broadcast(msg: string, kind: string?, duration: number?)
	local re = RS.Remotes:FindFirstChild("Notify") :: RemoteEvent?
	if re then
		re:FireAllClients({
			Text = msg,
			Kind = kind or "Banner",
			Duration = duration or 5.0,
		})
	end
end

function DataProfileService.FireVFX(player: Player?, kind: string, ...: any)
	local re = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if not re then return end
	if player ~= nil then
		re:FireClient(player, kind, ...)
	else
		re:FireAllClients(kind, ...)
	end
end

function DataProfileService.FireFloatingCash(player: Player, pos: Vector3, text: string)
	local re = RS.Remotes:FindFirstChild("FloatingCash") :: RemoteEvent?
	if re then
		re:FireClient(player, pos, text)
	end
end

function DataProfileService.AdvanceOnboarding(player: Player, step: number, displayStep: number?): boolean
	local prof = profiles[player.UserId]
	if not prof or prof.OnboardingStep >= step then return false end
	prof.OnboardingStep = step
	Analytics.LogOnboardingStep(player, step)
	local re = RS.Remotes:FindFirstChild("OnboardingSync") :: RemoteEvent?
	if re then
		local meta = runtimeMeta[player.UserId]
		re:FireClient(player, displayStep or step, meta and meta.BaseIndex or 0)
	end
	return true
end

function DataProfileService.ComputeFriendCount(player: Player): number
	local cnt = 0
	local uid = player.UserId
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local pairKey = makeFriendPairKey(uid, other.UserId)
			local cached = friendPairCache[pairKey]
			if cached == nil then
				local ok, isFriend = pcall(function()
					return player:IsFriendsWith(other.UserId)
				end)
				cached = (ok and isFriend == true)
				if ok then
					friendPairCache[pairKey] = cached
				end
			end
			if cached then
				cnt += 1
			end
		end
	end
	return cnt
end

function DataProfileService.RefreshAllFriendCounts()
	local onlineIds: {[number]: boolean} = {}
	local players = Players:GetPlayers()
	for _, p in players do
		onlineIds[p.UserId] = true
	end
	-- Prune pair cache entries involving departed players
	for pairKey in friendPairCache do
		local aStr, bStr = string.match(pairKey, "^(%-?%d+):(%-?%d+)$")
		local a = tonumber(aStr)
		local b = tonumber(bStr)
		if not a or not b or not onlineIds[a] or not onlineIds[b] then
			friendPairCache[pairKey] = nil
		end
	end
	for _, p in players do
		local m = runtimeMeta[p.UserId]
		if m then
			m.FriendCount = DataProfileService.ComputeFriendCount(p)
		end
	end
end

function DataProfileService.LoadPlayer(player: Player): PlayerProfile?
	local userId = player.UserId
	local key = DataProfileService.GetKey(userId)
	local sessionToken = ACTIVE_JOB_ID .. "_" .. HttpService:GenerateGUID(false)
	local loaded: PlayerProfile? = nil
	local lockConflict = false
	local lastErr: any = nil

	if profileStore then
		for attempt = 1, MAX_LOAD_RETRIES do
			if not player.Parent then
				return nil
			end
			local ok, res = pcall(function()
				return profileStore:UpdateAsync(key, function(oldData)
					lockConflict = false
					local now = os.time()
					local owner, hb, token = readLockOwner(oldData)
					if owner ~= nil
						and token ~= sessionToken
						and (now - hb) < SESSION_LOCK_STALE_SECONDS
					then
						lockConflict = true
						return nil
					end
					local data = reconcileProfile(oldData)
					data.ActiveJobId = ACTIVE_JOB_ID
					data.SessionHeartbeat = now
					data.SessionLock = ACTIVE_JOB_ID
					data.SessionTimestamp = now
					data.SessionToken = sessionToken
					return data, {userId}
				end)
			end)
			if ok and res ~= nil and not lockConflict then
				-- UpdateAsync already returns the reconciled profile table
				loaded = res :: PlayerProfile
				break
			end
			lastErr = res
			if attempt < MAX_LOAD_RETRIES and player.Parent then
				task.wait(0.75 * (2 ^ (attempt - 1)))
			end
		end
	end

	-- Guard against player leaving mid-UpdateAsync so profiles[userId] never leaks
	if not player.Parent then
		if loaded ~= nil and profileStore ~= nil then
			task.spawn(function()
				pcall(function()
					profileStore:UpdateAsync(key, function(oldData)
						local owner, _, token = readLockOwner(oldData)
						if typeof(oldData) == "table" and owner == ACTIVE_JOB_ID and token == sessionToken then
							local now = os.time()
							oldData.ActiveJobId = nil
							oldData.SessionHeartbeat = now
							oldData.SessionLock = nil
							oldData.SessionTimestamp = now
							oldData.SessionToken = nil
							return oldData, {userId}
						end
						return nil
					end)
				end)
			end)
		end
		return nil
	end

	local unsaved = false
	if profileStore ~= nil and loaded == nil then
		if not RunService:IsStudio() then
			warn(string.format("[DataProfileService] LoadPlayer failed for %d (lockConflict=%s, err=%s)", userId, tostring(lockConflict), tostring(lastErr)))
			player:Kick(
				lockConflict
					and "Your save data is still syncing from another server. Please rejoin in a few seconds."
					or "Unable to load your save data right now. Please rejoin shortly."
			)
			return nil
		end
		warn(string.format("[DataProfileService] Studio DataStore load failed for %d (%s); starting Unsaved fallback session.", userId, tostring(lastErr)))
		loaded = createDefaultProfile()
		unsaved = true
	end

	local prof = loaded or createDefaultProfile()
	prof.SessionToken = sessionToken
	-- Reset per-session online spin wheel timer & claimed milestones on every join
	prof.SessionPlaySeconds = 0
	prof.ClaimedWheelMilestones = {}
	profiles[userId] = prof

	local nowServer = workspace:GetServerTimeNow()
	runtimeMeta[userId] = {
		BaseIndex = 0,
		FriendCount = 0,
		ShieldEndTime = 0,
		NewbieEndTime = 0, -- Activated authoritatively in BaseService.AssignBase for FTUE players
		ShieldManualOff = false,
		ShieldBreakImmunityUntil = 0,
		ShieldCooldownUntil = 0,
		ShieldToggleCooldownUntil = 0,
		Unsaved = unsaved,
		Unloading = false,
		SessionToken = sessionToken,
		PolicyRestrictedRandom = false,
		IncomePerSec = 0,
		LoadedAt = nowServer,
		IsSprinting = false,
		IsJetpacking = false,
		StunnedUntil = 0,
		StunImmuneUntil = 0,
		SlowedUntil = 0,
		CloakedUntil = 0,
	}

	if unsaved then
		DataProfileService.Notify(player, "Studio offline/DataStore unavailable - running UNSAVED test session.", "Warning", 5)
	end

	-- Check PolicyService compliance for Paid Random Items
	task.spawn(function()
		local PolicyService = game:GetService("PolicyService")
		local ok, info = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and info and runtimeMeta[userId] then
			runtimeMeta[userId].PolicyRestrictedRandom = info.ArePaidRandomItemsRestricted == true
			DataProfileService.SyncClient(player)
		end
	end)

	DataProfileService.UpdateLeaderstats(player)
	return prof
end

function DataProfileService.SavePlayer(player: Player, releaseLock: boolean?): boolean
	local userId = player.UserId
	local prof = profiles[userId]
	local meta = runtimeMeta[userId]
	if not prof or not meta or meta.Unsaved then
		return false
	end
	if not releaseLock and meta.Unloading then
		return false
	end

	local sessionToken = meta.SessionToken
	-- Serialize concurrent saves per user so older heartbeat snapshots never overwrite unload releases
	local waitDeadline = os.clock() + (releaseLock and 10.0 or 5.0)
	while saveInFlight[userId] do
		if os.clock() >= waitDeadline then
			warn(string.format("[DataProfileService] Timed out waiting for in-flight save for user %d", userId))
			return false
		end
		if profiles[userId] ~= prof or runtimeMeta[userId] ~= meta or meta.Unsaved then
			return false
		end
		if not releaseLock and meta.Unloading then
			return false
		end
		task.wait(0.05)
	end

	if profiles[userId] ~= prof or runtimeMeta[userId] ~= meta or meta.Unsaved then
		return false
	end
	if not releaseLock and meta.Unloading then
		return false
	end

	saveInFlight[userId] = true
	local saveOk = true
	if profileStore then
		local key = DataProfileService.GetKey(userId)
		local snapshot = deepClone(prof)
		local lockLost = false
		activeSaves += 1
		local ok, err = pcall(function()
			profileStore:UpdateAsync(key, function(oldData)
				lockLost = false
				local owner, _, token = readLockOwner(oldData)
				if (owner ~= nil and owner ~= ACTIVE_JOB_ID) or (token ~= nil and token ~= sessionToken) then
					lockLost = true
					return nil
				end
				local now = os.time()
				local copy = deepClone(snapshot)
				copy.SessionHeartbeat = now
				copy.SessionTimestamp = now
				if releaseLock then
					copy.ActiveJobId = nil
					copy.SessionLock = nil
					copy.SessionToken = nil
				else
					copy.ActiveJobId = ACTIVE_JOB_ID
					copy.SessionLock = ACTIVE_JOB_ID
					copy.SessionToken = sessionToken
				end
				return copy, {userId}
			end)
		end)
		activeSaves -= 1
		if lockLost then
			meta.Unsaved = true
			warn(string.format("[DataProfileService] SessionLock lost while saving user %d; marking session Unsaved.", userId))
			if not RunService:IsStudio() and player.Parent then
				player:Kick("Your save session was transferred to another server. Please rejoin.")
			end
			saveOk = false
		elseif not ok then
			warn(string.format("[DataProfileService] SavePlayer failed for user %d: %s", userId, tostring(err)))
			saveOk = false
		end
	end
	saveInFlight[userId] = nil

	local nowSec = os.time()
	local totalEarned = prof.TotalEarned
	if saveOk
		and topCoinsStore
		and userId > 0
		and FormatUtil.IsFiniteNumber(totalEarned)
		and totalEarned > 0
		and (releaseLock or (nowSec - (lastLeaderboardWriteAt[userId] or 0)) >= LB_WRITE_MIN_INTERVAL)
	then
		lastLeaderboardWriteAt[userId] = nowSec
		local score = math.floor(totalEarned)
		pcall(function()
			topCoinsStore:SetAsync(tostring(userId), score)
		end)
	end

	return saveOk
end

function DataProfileService.UnloadPlayer(player: Player)
	local userId = player.UserId
	local prof = profiles[userId]
	local meta = runtimeMeta[userId]
	if not prof or not meta then return end
	if meta.Unloading then return end
	meta.Unloading = true
	DataProfileService.SavePlayer(player, true)
	-- Only clear if this session still owns the slot (prevents wiping a fast same-server rejoin)
	if profiles[userId] == prof then
		profiles[userId] = nil
	end
	if runtimeMeta[userId] == meta then
		runtimeMeta[userId] = nil
	end
	lastLeaderboardWriteAt[userId] = nil
	lastInitialStateAt[userId] = nil
end

local function resolveDisplayName(userId: number): string
	local now = os.time()
	local online = Players:GetPlayerByUserId(userId)
	if online then
		if not nameCache[userId] then
			nameCacheCount += 1
		end
		nameCache[userId] = {Name = online.DisplayName, CachedAt = now}
		return online.DisplayName
	end
	local cached = nameCache[userId]
	if cached and (now - cached.CachedAt) < NAME_CACHE_TTL then
		return cached.Name
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local resolved = (ok and typeof(name) == "string" and name ~= "") and name or ("Player_" .. tostring(userId))
	if nameCacheCount >= MAX_NAME_CACHE and not nameCache[userId] then
		table.clear(nameCache)
		nameCacheCount = 0
	end
	if not nameCache[userId] then
		nameCacheCount += 1
	end
	nameCache[userId] = {Name = resolved, CachedAt = now}
	return resolved
end

function DataProfileService.UpdateWorldLeaderboard(forceRefresh: boolean?)
	local entries: {{Name: string, Score: number}} = {}
	local lines: {string}
	if forceRefresh or cachedLbLines == nil then
		if topCoinsStore then
			local ok, pages = pcall(function()
				return topCoinsStore:GetSortedAsync(false, 8)
			end)
			if ok and pages then
				local top = pages:GetCurrentPage()
				for _, row in top do
					local uid = tonumber(row.key)
					local val = tonumber(row.value)
					if uid and val and FormatUtil.IsFiniteNumber(val) then
						table.insert(entries, {Name = resolveDisplayName(uid), Score = val})
					end
				end
			end
		end

		-- Fall back to current server players when OrderedDataStore is empty or API access is disabled
		if #entries == 0 then
			for _, p in Players:GetPlayers() do
				local prof = profiles[p.UserId]
				if prof then
					table.insert(entries, {Name = p.DisplayName, Score = math.max(prof.Coins, prof.TotalEarned)})
				end
			end
			table.sort(entries, function(a, b) return a.Score > b.Score end)
		end

		lines = {}
		for idx = 1, math.min(8, #entries) do
			local e = entries[idx]
			table.insert(lines, string.format("#%d  %s  -  %s", idx, e.Name, FormatUtil.Cash(e.Score)))
		end
		if #lines == 0 then
			lines = {"No raiders online yet!"}
		end
		cachedLbLines = lines
	else
		lines = cachedLbLines :: {string}
	end
	local text = table.concat(lines, "\n")

	local world = workspace:FindFirstChild("World")
	local plaza = world and world:FindFirstChild("SafeAvenue") and world.SafeAvenue:FindFirstChild("CentralAbyssPlaza")
	local lb = plaza and plaza:FindFirstChild("GlobalLeaderboardBoard")
	if lb then
		for _, child in lb:GetChildren() do
			if child:IsA("SurfaceGui") then
				local fr = child:FindFirstChildOfClass("Frame")
				local lbl = fr and fr:FindFirstChild("LeaderboardRows") :: TextLabel?
				if lbl then lbl.Text = text end
			end
		end
	end
end

function DataProfileService.Start()
	if started then return end
	started = true

	-- RemoteFunction for client bootstrap (rate-limited after profile is loaded)
	local rf = RS.Remotes:WaitForChild("GetInitialState") :: RemoteFunction
	rf.OnServerInvoke = function(player: Player)
		local uid = player.UserId
		local tries = 0
		while not profiles[uid] and player.Parent and tries < 80 do
			task.wait(0.1)
			tries += 1
		end
		if not player.Parent or not profiles[uid] then
			return false
		end
		local nowClock = os.clock()
		if (nowClock - (lastInitialStateAt[uid] or -10)) >= INITIAL_STATE_COOLDOWN then
			lastInitialStateAt[uid] = nowClock
			DataProfileService.SyncClient(player)
		end
		return true
	end

	-- Periodic auto-save (every 45s) + cached world leaderboard refresh (every 60s) + session play timer (1s)
	task.spawn(function()
		local elapsed = 0
		local okInit, errInit = pcall(DataProfileService.UpdateWorldLeaderboard, true)
		if not okInit then
			warn("[DataProfileService] Initial leaderboard refresh error: " .. tostring(errInit))
		end
		while true do
			task.wait(1)
			elapsed += 1
			local okLoop, errLoop = pcall(function()
				for _, p in Players:GetPlayers() do
					local prof = profiles[p.UserId]
					if prof then
						prof.SessionPlaySeconds += 1
						-- Grant 10/20/30 min free spin wheel tokens automatically!
						for idx, sec in GameConfig.OnlineWheelMilestones do
							local mKey = "M_" .. idx
							if prof.SessionPlaySeconds >= sec and not prof.ClaimedWheelMilestones[mKey] then
								prof.ClaimedWheelMilestones[mKey] = true
								prof.FreeSpins += 1
								DataProfileService.Notify(p, string.format("ONLINE REWARD! +%dm reached: +1 Free Spin Wheel!", math.floor(sec / 60)), "Success", 4.5)
								DataProfileService.SyncClient(p)
							end
						end
					end
				end
				if elapsed % LB_REFRESH_INTERVAL == 0 then
					DataProfileService.UpdateWorldLeaderboard(true)
				end
				if elapsed % SESSION_HEARTBEAT_INTERVAL == 0 then
					for _, p in Players:GetPlayers() do
						local meta = runtimeMeta[p.UserId]
						if meta and not meta.Unloading and not meta.Unsaved then
							task.spawn(DataProfileService.SavePlayer, p, false)
						end
					end
				end
			end)
			if not okLoop then
				warn("[DataProfileService] 1s tick error: " .. tostring(errLoop))
			end
		end
	end)

	game:BindToClose(function()
		local onlinePlayers = Players:GetPlayers()
		-- Invoke pre-shutdown hooks (e.g. ReturnStolenRelics, FlushPendingHatchOnLeave) BEFORE saving any profile
		for _, p in onlinePlayers do
			for _, hook in preShutdownHooks do
				local okHook, errHook = pcall(hook, p)
				if not okHook then
					warn(string.format("[DataProfileService] Pre-shutdown hook error for %d: %s", p.UserId, tostring(errHook)))
				end
			end
		end
		local pending = 0
		for _, p in onlinePlayers do
			local uid = p.UserId
			local prof = profiles[uid]
			local meta = runtimeMeta[uid]
			if prof and meta and not meta.Unsaved and not meta.Unloading then
				meta.Unloading = true
				pending += 1
				task.spawn(function()
					DataProfileService.SavePlayer(p, true)
					if profiles[uid] == prof then
						profiles[uid] = nil
					end
					if runtimeMeta[uid] == meta then
						runtimeMeta[uid] = nil
					end
					pending -= 1
				end)
			end
		end
		local deadline = os.clock() + 25
		while (pending > 0 or activeSaves > 0) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataProfileService
