--!strict
-- RTBF-Compliant DataStoreService with Session Lock + OrderedDataStore Leaderboard + Profile State Hub

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local FormatUtil = require(RS.Shared.FormatUtil)
local GameConfig = require(RS.Config.GameConfig)
local UpgradeConfig = require(RS.Config.UpgradeConfig)

export type RelicItem = {
	Uid: string,
	RelicId: string,
	Mutations: {string},
	Locked: boolean?,
}

export type PedestalData = {
	Item: RelicItem?,
	StoredCash: number,
}

export type PlayerProfile = {
	Coins: number,
	Scrap: number,
	TotalEarned: number,
	RebirthLevel: number,
	FusionPity: number,
	SpeedTrainXP: number,
	FirstDeRustDone: boolean,
	OnboardingStep: number,
	Upgrades: {[string]: number},
	Pedestals: {[string]: PedestalData},
	Inventory: {RelicItem},
	Index: {[string]: boolean},
	IndexCount: number,
	OwnedPasses: {[string]: boolean},
	LuckBoostUntil: number,
	DailyStreak: number,
	LastDailyClaim: number,
	SessionPlaySeconds: number,
	ClaimedWheelMilestones: {[string]: boolean},
	FreeSpins: number,
	SessionLock: string?,
	SessionTimestamp: number?,
}

local DataProfileService = {}

local PROFILE_STORE_NAME = "AbyssSteal_Profiles_v1"
local LB_COINS_NAME = "AbyssSteal_TopCoins_v1"
local SESSION_ID = HttpService:GenerateGUID(false)

local profileStore: GlobalDataStore? = nil
local topCoinsStore: OrderedDataStore? = nil

if game.PlaceId > 0 then
	pcall(function()
		profileStore = DataStoreService:GetDataStore(PROFILE_STORE_NAME)
		topCoinsStore = DataStoreService:GetOrderedDataStore(LB_COINS_NAME)
	end)
end

local profiles: {[number]: PlayerProfile} = {}
local nameCache: {[number]: string} = {}
local runtimeMeta: {[number]: {
	BaseIndex: number,
	FriendCount: number,
	ShieldEndTime: number,
	NewbieEndTime: number,
	ShieldManualOff: boolean,
	ShieldBreakImmunityUntil: number,
	PolicyRestrictedRandom: boolean,
	IncomePerSec: number,
	LoadedAt: number,
	IsSprinting: boolean,
	IsJetpacking: boolean,
	StunnedUntil: number,
	SlowedUntil: number,
	CloakedUntil: number,
}} = {}

local function createDefaultProfile(): PlayerProfile
	local upgrades: {[string]: number} = {}
	for _, id in UpgradeConfig.OrderedIds do
		upgrades[id] = 0
	end
	-- Give Starter Stun Baton Lv.1 for instant fun PvP defense!
	upgrades.StunBaton = 1

	return {
		Coins = 0,
		Scrap = 0,
		TotalEarned = 0,
		RebirthLevel = 0,
		FusionPity = 0,
		SpeedTrainXP = 0,
		FirstDeRustDone = false,
		OnboardingStep = 1,
		Upgrades = upgrades,
		Pedestals = {},
		Inventory = {},
		Index = {},
		IndexCount = 0,
		OwnedPasses = {},
		LuckBoostUntil = 0,
		DailyStreak = 0,
		LastDailyClaim = 0,
		SessionPlaySeconds = 0,
		ClaimedWheelMilestones = {},
		FreeSpins = 1,
		SessionLock = SESSION_ID,
		SessionTimestamp = os.time(),
	}
end

local function reconcileProfile(raw: any): PlayerProfile
	local def = createDefaultProfile()
	if typeof(raw) ~= "table" then
		return def
	end
	for k, v in def do
		if raw[k] == nil then
			raw[k] = v
		end
	end
	if typeof(raw.Upgrades) ~= "table" then raw.Upgrades = def.Upgrades end
	for _, id in UpgradeConfig.OrderedIds do
		if raw.Upgrades[id] == nil then
			raw.Upgrades[id] = (id == "StunBaton") and 1 or 0
		end
	end
	if typeof(raw.Pedestals) ~= "table" then raw.Pedestals = {} end
	if typeof(raw.Inventory) ~= "table" then raw.Inventory = {} end
	if typeof(raw.Index) ~= "table" then raw.Index = {} end
	if typeof(raw.OwnedPasses) ~= "table" then raw.OwnedPasses = {} end
	if typeof(raw.ClaimedWheelMilestones) ~= "table" then raw.ClaimedWheelMilestones = {} end
	local cnt = 0
	for _ in raw.Index do cnt += 1 end
	raw.IndexCount = cnt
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
		re:FireClient(player, {
			Coins = prof.Coins,
			Scrap = prof.Scrap,
			TotalEarned = prof.TotalEarned,
			RebirthLevel = prof.RebirthLevel,
			FusionPity = prof.FusionPity,
			SpeedTrainXP = prof.SpeedTrainXP or 0,
			SpeedTrainRequired = 10 + (prof.Upgrades.Speed or 0) * 8,
			FirstDeRustDone = prof.FirstDeRustDone,
			OnboardingStep = prof.OnboardingStep,
			Upgrades = prof.Upgrades,
			Pedestals = prof.Pedestals,
			Inventory = prof.Inventory,
			Index = prof.Index,
			IndexCount = prof.IndexCount,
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

function DataProfileService.ComputeFriendCount(player: Player): number
	local cnt = 0
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local ok, isFriend = pcall(function()
				return player:IsFriendsWith(other.UserId)
			end)
			if ok and isFriend then
				cnt += 1
			end
		end
	end
	return cnt
end

function DataProfileService.RefreshAllFriendCounts()
	for _, p in Players:GetPlayers() do
		local m = runtimeMeta[p.UserId]
		if m then
			m.FriendCount = DataProfileService.ComputeFriendCount(p)
		end
	end
end

function DataProfileService.LoadPlayer(player: Player): PlayerProfile
	local userId = player.UserId
	local key = DataProfileService.GetKey(userId)
	local loaded: PlayerProfile? = nil

	if profileStore then
		local ok, res = pcall(function()
			return profileStore:UpdateAsync(key, function(oldData)
				local data = reconcileProfile(oldData)
				-- Take over lock cleanly (handles stale locks across server crashes)
				data.SessionLock = SESSION_ID
				data.SessionTimestamp = os.time()
				return data, {userId}
			end)
		end)
		if ok and res then
			loaded = reconcileProfile(res)
		end
	end

	local prof = loaded or createDefaultProfile()
	profiles[userId] = prof

	local nowServer = workspace:GetServerTimeNow()
	runtimeMeta[userId] = {
		BaseIndex = 0,
		FriendCount = DataProfileService.ComputeFriendCount(player),
		ShieldEndTime = 0,
		NewbieEndTime = prof.FirstDeRustDone and 0 or (nowServer + GameConfig.NewbieShieldSeconds),
		ShieldManualOff = false,
		ShieldBreakImmunityUntil = 0,
		PolicyRestrictedRandom = false,
		IncomePerSec = 0,
		LoadedAt = nowServer,
		IsSprinting = false,
		IsJetpacking = false,
		StunnedUntil = 0,
		SlowedUntil = 0,
		CloakedUntil = 0,
	}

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

function DataProfileService.SavePlayer(player: Player, releaseLock: boolean?)
	local userId = player.UserId
	local prof = profiles[userId]
	if not prof then return end

	if profileStore then
		local key = DataProfileService.GetKey(userId)
		pcall(function()
			profileStore:UpdateAsync(key, function()
				local copy = table.clone(prof)
				copy.SessionTimestamp = os.time()
				if releaseLock then
					copy.SessionLock = nil
				else
					copy.SessionLock = SESSION_ID
				end
				return copy, {userId}
			end)
		end)
	end

	if topCoinsStore and userId > 0 and prof.TotalEarned > 0 then
		pcall(function()
			topCoinsStore:SetAsync(tostring(userId), math.floor(prof.TotalEarned))
		end)
	end
end

function DataProfileService.UnloadPlayer(player: Player)
	DataProfileService.SavePlayer(player, true)
	profiles[player.UserId] = nil
	runtimeMeta[player.UserId] = nil
end

local function resolveDisplayName(userId: number): string
	local online = Players:GetPlayerByUserId(userId)
	if online then
		nameCache[userId] = online.DisplayName
		return online.DisplayName
	end
	if nameCache[userId] then
		return nameCache[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local resolved = (ok and typeof(name) == "string" and name ~= "") and name or ("Player_" .. tostring(userId))
	nameCache[userId] = resolved
	return resolved
end

function DataProfileService.UpdateWorldLeaderboard()
	local entries: {{Name: string, Score: number}} = {}
	if topCoinsStore then
		local ok, pages = pcall(function()
			return topCoinsStore:GetSortedAsync(false, 8)
		end)
		if ok and pages then
			local top = pages:GetCurrentPage()
			for _, row in top do
				local uid = tonumber(row.key)
				if uid and tonumber(row.value) then
					table.insert(entries, {Name = resolveDisplayName(uid), Score = tonumber(row.value) :: number})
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

	local lines = {}
	for idx = 1, math.min(8, #entries) do
		local e = entries[idx]
		table.insert(lines, string.format("#%d  %s  —  %s", idx, e.Name, FormatUtil.Cash(e.Score)))
	end
	if #lines == 0 then
		lines = {"No raiders online yet!"}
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
	-- RemoteFunction for client bootstrap
	local rf = RS.Remotes:WaitForChild("GetInitialState") :: RemoteFunction
	rf.OnServerInvoke = function(player: Player)
		local tries = 0
		while not profiles[player.UserId] and tries < 50 do
			task.wait(0.1)
			tries += 1
		end
		DataProfileService.SyncClient(player)
		return true
	end

	-- Periodic auto-save (every 90s) + live world leaderboard refresh (every 5s) + session play timer (1s)
	task.spawn(function()
		local elapsed = 0
		while true do
			task.wait(1)
			elapsed += 1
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
			if elapsed % 5 == 0 then
				DataProfileService.UpdateWorldLeaderboard()
			end
			if elapsed % 90 == 0 then
				for _, p in Players:GetPlayers() do
					task.spawn(DataProfileService.SavePlayer, p, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		for _, p in Players:GetPlayers() do
			DataProfileService.SavePlayer(p, true)
		end
	end)
end

return DataProfileService
