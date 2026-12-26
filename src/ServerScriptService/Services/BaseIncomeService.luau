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

local padCooldown: {[number]: {[number]: number}} = {}

local function collectSlot(player: Player, base: Model, slotIndex: number, silentIfZero: boolean?)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local key = tostring(slotIndex)
	local pData = prof.Pedestals[key]
	if not pData or not pData.Item or pData.StoredCash <= 0 then return end

	local amount = math.floor(pData.StoredCash)
	if amount <= 0 then return end

	pData.StoredCash = 0
	prof.Coins += amount
	prof.TotalEarned += amount

	local peds = base:FindFirstChild("Pedestals")
	local ped = peds and peds:FindFirstChild("Pedestal_" .. slotIndex)
	local pad = ped and ped:FindFirstChild("CollectPad") :: BasePart?
	if ped then
		local _, _, bankLbl = BaseService.GetPedestalLabels(ped)
		if bankLbl then bankLbl.Text = "$0" end
	end

	if pad then
		DataProfileService.FireFloatingCash(player, pad.Position + Vector3.new(0, 2.5, 0), "+" .. FormatUtil.Cash(amount))
	end

	Analytics.LogSource(player, "Coins", amount, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PedestalCollect")
	DataProfileService.AdvanceOnboarding(player, 5)

	DataProfileService.SyncClient(player)
end

function BaseIncomeService.SweepAllStoredCash(player: Player): number
	local prof = DataProfileService.GetProfile(player)
	if not prof then return 0 end
	local base = BaseService.GetPlayerBaseModel(player)
	local peds = base and base:FindFirstChild("Pedestals")
	local total = 0
	for slotKey, pData in prof.Pedestals do
		if pData and pData.StoredCash > 0 then
			local amt = math.floor(pData.StoredCash)
			if amt > 0 then
				pData.StoredCash = 0
				total += amt
			end
			if peds then
				local ped = peds:FindFirstChild("Pedestal_" .. slotKey)
				if ped then
					local _, _, bl = BaseService.GetPedestalLabels(ped)
					if bl then bl.Text = "AUTO-BANKED" end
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

-- Native-accelerated per-second pedestal calculation across all active players
local function tickAllPedestals()
	local players = Players:GetPlayers()
	local smugglerMult = WorldCycleService.GetSmugglerIncomeMultiplier()
	local globalCashMult = WorldCycleService.GetGlobalCashMultiplier()
	local eventMult = smugglerMult * globalCashMult
	for i = 1, #players do
		local player = players[i]
		local prof = DataProfileService.GetProfile(player)
		local meta = DataProfileService.GetMeta(player)
		if not prof or not meta then continue end

		local base = BaseService.GetPlayerBaseModel(player)
		if not base then continue end
		local peds = base:FindFirstChild("Pedestals")

		local totalRate = 0
		local autoGain = 0
		local autoCollect = prof.OwnedPasses.AutoCollect == true
		local hasDouble = prof.OwnedPasses.DoubleCash == true
		local hasVIP = prof.OwnedPasses.VIP == true

		for slotKey, pData in prof.Pedestals do
			if pData and pData.Item then
				local rate = FormatUtil.GetRelicIncomePerSec(
					pData.Item.RelicId,
					pData.Item.Mutations,
					prof.RebirthLevel,
					prof.IndexCount,
					meta.FriendCount,
					hasDouble,
					hasVIP,
					prof.CollectionMilestones
				)
				if eventMult > 1 then
					rate = math.max(1, math.floor(rate * eventMult + 0.5))
				end
				totalRate += rate
				if autoCollect then
					autoGain += rate
				else
					pData.StoredCash += rate
				end

				-- Update world billboard
				if peds then
					local ped = peds:FindFirstChild("Pedestal_" .. slotKey)
					if ped then
						local _, rl, bl = BaseService.GetPedestalLabels(ped)
						if rl then rl.Text = "+" .. FormatUtil.Cash(rate) .. "/s" end
						if bl then bl.Text = autoCollect and "AUTO-BANKED" or FormatUtil.Cash(pData.StoredCash) end
					end
				end
			end
		end

		meta.IncomePerSec = totalRate
		if autoGain > 0 then
			prof.Coins += autoGain
			prof.TotalEarned += autoGain
		end
	end
end

function BaseIncomeService.Start()
	-- Wire all Green Collect Pads dynamically across all deployed bases
	for _, base in BaseService.GetAllBaseModels() do
		local peds = base:FindFirstChild("Pedestals") or base:FindFirstChild("Pedestals", true)
		if peds then
			for _, ped in peds:GetChildren() do
				local slot = tonumber(ped:GetAttribute("SlotIndex")) or tonumber(string.match(ped.Name, "^Pedestal_(%d+)$"))
				local pad = ped:FindFirstChild("CollectPad") :: BasePart?
				if slot and pad then
					pad.Touched:Connect(function(hit)
						local char = hit.Parent
						local player = char and Players:GetPlayerFromCharacter(char)
						if not player then return end
						if base:GetAttribute("OwnerUserId") ~= player.UserId then return end
						local userCooldowns = padCooldown[player.UserId]
						if not userCooldowns then
							userCooldowns = {}
							padCooldown[player.UserId] = userCooldowns
						end
						local now = workspace:GetServerTimeNow()
						if (now - (userCooldowns[slot] or 0)) < 0.45 then return end
						userCooldowns[slot] = now
						collectSlot(player, base, slot, true)
					end)
				end
			end
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		padCooldown[player.UserId] = nil
	end)

	-- 1 Hz Native Income Loop + periodic client sync
	task.spawn(function()
		local tickCount = 0
		while true do
			task.wait(1)
			tickCount += 1
			tickAllPedestals()
			if tickCount % 2 == 0 then
				for _, p in Players:GetPlayers() do
					DataProfileService.SyncClient(p)
				end
			end
		end
	end)
end

return BaseIncomeService
