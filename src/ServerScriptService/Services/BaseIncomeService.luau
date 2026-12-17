--!native
--!strict
-- High-Frequency Native Pedestal Cash Generator (12 Bases x 24 Slots = 288 Pedestals) + Green Collect Pads

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local FormatUtil = require(RS.Shared.FormatUtil)
local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CurrencyAnalytics = require(SSS.Analytics.Currency)
local OnboardingAnalytics = require(SSS.Analytics.Onboarding)

local BaseIncomeService = {}

local padCooldown: {[string]: number} = {}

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
	local plinth = ped and ped:FindFirstChild("Plinth")
	local bb = plinth and plinth:FindFirstChild("PedestalInfo")
	local bg = bb and bb:FindFirstChildOfClass("Frame")
	local bankLbl = bg and bg:FindFirstChild("BankLabel") :: TextLabel?
	if bankLbl then bankLbl.Text = "$0" end

	local fc = RS.Remotes:FindFirstChild("FloatingCash") :: RemoteEvent?
	if fc and pad then
		fc:FireClient(player, pad.Position + Vector3.new(0, 2.5, 0), "+" .. FormatUtil.Cash(amount))
	end

	CurrencyAnalytics.LogSource(player, "Coins", amount, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PedestalCollect")

	if prof.OnboardingStep < 5 then
		prof.OnboardingStep = 5
		OnboardingAnalytics.LogStep(player, 5)
		local ob = RS.Remotes:FindFirstChild("OnboardingSync") :: RemoteEvent?
		if ob then ob:FireClient(player, 5, BaseService.GetPlayerBaseIndex(player)) end
	end

	DataProfileService.SyncClient(player)
end

-- Native-accelerated per-second pedestal calculation across all active players
local function tickAllPedestals()
	local players = Players:GetPlayers()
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
					hasVIP
				)
				totalRate += rate
				if autoCollect then
					autoGain += rate
				else
					pData.StoredCash += rate
				end

				-- Update world billboard
				if peds then
					local ped = peds:FindFirstChild("Pedestal_" .. slotKey)
					local plinth = ped and ped:FindFirstChild("Plinth")
					local bb = plinth and plinth:FindFirstChild("PedestalInfo")
					local bg = bb and bb:FindFirstChildOfClass("Frame")
					if bg then
						local rl = bg:FindFirstChild("RateLabel") :: TextLabel?
						local bl = bg:FindFirstChild("BankLabel") :: TextLabel?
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
	-- Wire all 288 Green Collect Pads across all 12 bases
	local world = workspace:WaitForChild("World")
	local basesFolder = world:WaitForChild("Bases")
	for idx = 1, 12 do
		local base = basesFolder:FindFirstChild("Base_" .. idx)
		local peds = base and base:FindFirstChild("Pedestals")
		if base and peds then
			for slot = 1, 24 do
				local ped = peds:FindFirstChild("Pedestal_" .. slot)
				local pad = ped and ped:FindFirstChild("CollectPad") :: BasePart?
				if pad then
					pad.Touched:Connect(function(hit)
						local char = hit.Parent
						local player = char and Players:GetPlayerFromCharacter(char)
						if not player then return end
						if base:GetAttribute("OwnerUserId") ~= player.UserId then return end
						local cdKey = player.UserId .. "_" .. slot
						local now = workspace:GetServerTimeNow()
						if (now - (padCooldown[cdKey] or 0)) < 0.45 then return end
						padCooldown[cdKey] = now
						collectSlot(player, base :: Model, slot, true)
					end)
				end
			end
		end
	end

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
