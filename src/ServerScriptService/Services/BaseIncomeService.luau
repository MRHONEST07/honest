--!native
--!strict
-- High-Frequency Native Pedestal Cash Generator (Dynamic Bases x Slots) + Green Collect Pads

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local FormatUtil = require(RS.Shared.FormatUtil)
local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local WorldCycleService = require(script.Parent.WorldCycleService)
local Analytics = require(SSS:WaitForChild("Analytics"))

local BaseIncomeService = {}

type PedestalVisualCache = {
	Pad: BasePart?,
	RateLabel: TextLabel?,
	BankLabel: TextLabel?,
	LastRateText: string,
	LastBankText: string,
}

local padCooldown: {[number]: {[number]: number}} = {}
local pedVisualCache: {[number]: {[number]: PedestalVisualCache}} = {}
local autoAnalyticsAccum: {[number]: number} = {}
local ANALYTICS_FLUSH_SECONDS = 60

local function isFinitePositive(n: any): boolean
	return typeof(n) == "number" and n == n and n > 0 and n < math.huge
end

local function flushAutoAnalytics(player: Player)
	local uid = player.UserId
	local accum = autoAnalyticsAccum[uid]
	if not accum or accum <= 0 then return end
	autoAnalyticsAccum[uid] = 0
	local prof = DataProfileService.GetProfile(player)
	if prof then
		Analytics.LogSource(player, "Coins", math.floor(accum), prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "AutoCollectIncome")
	end
end

local function setCachedBankText(cache: PedestalVisualCache?, text: string)
	if not cache or not cache.BankLabel then return end
	if cache.LastBankText ~= text then
		cache.LastBankText = text
		cache.BankLabel.Text = text
	end
end

local function setCachedRateText(cache: PedestalVisualCache?, text: string)
	if not cache or not cache.RateLabel then return end
	if cache.LastRateText ~= text then
		cache.LastRateText = text
		cache.RateLabel.Text = text
	end
end

local function collectSlot(player: Player, baseIndex: number, slotIndex: number)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local key = tostring(slotIndex)
	local pData = prof.Pedestals[key]
	if not pData or not pData.Item or not isFinitePositive(pData.StoredCash) then
		if pData and pData.StoredCash ~= 0 and not isFinitePositive(pData.StoredCash) then
			pData.StoredCash = 0
		end
		return
	end

	local amount = math.floor(pData.StoredCash)
	if amount <= 0 then return end

	pData.StoredCash = 0
	prof.Coins += amount
	prof.TotalEarned += amount

	local baseCache = pedVisualCache[baseIndex]
	local slotCache = baseCache and baseCache[slotIndex]
	setCachedBankText(slotCache, "$0")

	if slotCache and slotCache.Pad then
		DataProfileService.FireFloatingCash(player, slotCache.Pad.Position + Vector3.new(0, 2.5, 0), "+" .. FormatUtil.Cash(amount))
	end

	Analytics.LogSource(player, "Coins", amount, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PedestalCollect")
	DataProfileService.AdvanceOnboarding(player, 5)

	DataProfileService.SyncClient(player)
end

function BaseIncomeService.SweepAllStoredCash(player: Player): number
	local prof = DataProfileService.GetProfile(player)
	if not prof then return 0 end
	local baseIdx = BaseService.GetPlayerBaseIndex(player)
	local baseCache = baseIdx > 0 and pedVisualCache[baseIdx] or nil
	local total = 0
	for slotKey, pData in prof.Pedestals do
		if pData then
			if not isFinitePositive(pData.StoredCash) then
				if pData.StoredCash ~= 0 then pData.StoredCash = 0 end
			else
				local amt = math.floor(pData.StoredCash)
				if amt > 0 then
					pData.StoredCash = 0
					total += amt
				end
				local slotNum = tonumber(slotKey)
				if slotNum and baseCache then
					setCachedBankText(baseCache[slotNum], "AUTO-BANKED")
				end
			end
		end
	end
	if total > 0 then
		prof.Coins += total
		prof.TotalEarned += total
		Analytics.LogSource(player, "Coins", total, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "AutoCollectSweep")
	end
	return total
end

-- Native-accelerated per-second pedestal calculation across all active players (zero per-tick FindFirstChild)
local function tickAllPedestals()
	local players = Players:GetPlayers()
	local smugglerMult = WorldCycleService.GetSmugglerIncomeMultiplier()
	local globalCashMult = WorldCycleService.GetGlobalCashMultiplier()
	local eventMult = smugglerMult * globalCashMult
	for i = 1, #players do
		local player = players[i]
		local ok, err = pcall(function()
			local prof = DataProfileService.GetProfile(player)
			local meta = DataProfileService.GetMeta(player)
			if not prof or not meta then return end

			local baseIdx = meta.BaseIndex
			if not baseIdx or baseIdx <= 0 then return end
			local baseCache = pedVisualCache[baseIdx]

			local totalRate = 0
			local autoGain = 0
			local autoCollect = prof.OwnedPasses.AutoCollect == true
			local hasDouble = prof.OwnedPasses.DoubleCash == true
			local hasVIP = prof.OwnedPasses.VIP == true
			local vaultOverclockLv = prof.Upgrades.VaultOverclock or 0
			local unlockedSlots = BaseService.GetUnlockedSlotCount(prof)

			for slotKey, pData in prof.Pedestals do
				if not pData or not pData.Item then continue end
				local slotNum = tonumber(slotKey)
				if not slotNum or slotNum ~= math.floor(slotNum) or slotNum < 1 or slotNum > unlockedSlots then
					continue
				end

				local rate = FormatUtil.GetRelicIncomePerSec(
					pData.Item.RelicId,
					pData.Item.Mutations,
					prof.RebirthLevel,
					prof.IndexCount,
					meta.FriendCount,
					hasDouble,
					hasVIP,
					prof.CollectionMilestones,
					vaultOverclockLv
				)
				if eventMult > 1 then
					rate = math.max(1, math.floor(rate * eventMult + 0.5))
				end
				if not isFinitePositive(rate) then
					continue
				end

				totalRate += rate
				if autoCollect then
					autoGain += rate
				else
					local prev = pData.StoredCash
					if typeof(prev) ~= "number" or prev ~= prev or prev < 0 or prev == math.huge then
						prev = 0
					end
					pData.StoredCash = prev + rate
				end

				local slotCache = baseCache and baseCache[slotNum]
				if slotCache then
					setCachedRateText(slotCache, "+" .. FormatUtil.Cash(rate) .. "/s")
					setCachedBankText(slotCache, autoCollect and "AUTO-BANKED" or FormatUtil.Cash(pData.StoredCash))
				end
			end

			meta.IncomePerSec = totalRate
			if autoGain > 0 then
				prof.Coins += autoGain
				prof.TotalEarned += autoGain
				autoAnalyticsAccum[player.UserId] = (autoAnalyticsAccum[player.UserId] or 0) + autoGain
			end
		end)
		if not ok then
			warn(string.format("[BaseIncomeService] tickAllPedestals error for user %d: %s", player.UserId, tostring(err)))
		end
	end
end

function BaseIncomeService.Start()
	table.clear(pedVisualCache)
	-- Wire all Green Collect Pads & cache billboard refs dynamically across all deployed bases
	for _, base in BaseService.GetAllBaseModels() do
		local baseIdx = tonumber(base:GetAttribute("BaseIndex")) or tonumber(string.match(base.Name, "^Base_(%d+)$")) or 0
		local cacheMap: {[number]: PedestalVisualCache} = {}
		if baseIdx > 0 then
			pedVisualCache[baseIdx] = cacheMap
		end

		local peds = base:FindFirstChild("Pedestals") or base:FindFirstChild("Pedestals", true)
		if peds then
			for _, ped in peds:GetChildren() do
				local slot = tonumber(ped:GetAttribute("SlotIndex")) or tonumber(string.match(ped.Name, "^Pedestal_(%d+)$"))
				local pad = ped:FindFirstChild("CollectPad") :: BasePart?
				local _, rl, bl = BaseService.GetPedestalLabels(ped)
				if slot then
					cacheMap[slot] = {
						Pad = pad,
						RateLabel = rl,
						BankLabel = bl,
						LastRateText = rl and rl.Text or "",
						LastBankText = bl and bl.Text or "",
					}
				end
				if slot and pad then
					pad.Touched:Connect(function(hit)
						local char = hit:FindFirstAncestorOfClass("Model")
						local player = char and Players:GetPlayerFromCharacter(char)
						if not player or not char then return end
						local hum = char:FindFirstChildOfClass("Humanoid")
						if not hum or hum.Health <= 0 then return end
						if base:GetAttribute("OwnerUserId") ~= player.UserId then return end
						local userCooldowns = padCooldown[player.UserId]
						if not userCooldowns then
							userCooldowns = {}
							padCooldown[player.UserId] = userCooldowns
						end
						local now = workspace:GetServerTimeNow()
						if (now - (userCooldowns[slot] or 0)) < 0.45 then return end
						userCooldowns[slot] = now
						collectSlot(player, baseIdx, slot)
					end)
				end
			end
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		flushAutoAnalytics(player)
		autoAnalyticsAccum[player.UserId] = nil
		padCooldown[player.UserId] = nil
	end)

	-- 1 Hz Native Income Loop + periodic client sync & batched AutoCollect analytics flush
	task.spawn(function()
		local tickCount = 0
		while true do
			task.wait(1)
			tickCount += 1
			local ok, err = pcall(tickAllPedestals)
			if not ok then
				warn("[BaseIncomeService] tickAllPedestals loop error: " .. tostring(err))
			end
			if tickCount % ANALYTICS_FLUSH_SECONDS == 0 then
				for _, p in Players:GetPlayers() do
					flushAutoAnalytics(p)
				end
			end
			if tickCount % 2 == 0 then
				for _, p in Players:GetPlayers() do
					DataProfileService.SyncClient(p)
				end
			end
		end
	end)
end

return BaseIncomeService
