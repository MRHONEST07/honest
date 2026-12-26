--!strict
-- 100% Deterministic (Non-PRI) Game Passes & Developer Products (ProcessReceipt with 50-entry RecentPurchaseIds),
-- 7-Day Login Streak & 10/20/30-Min Free Online Spin Wheel (no Robux sales of random items!)

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local HttpService = game:GetService("HttpService")

local GameConfig = require(RS.Config.GameConfig)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local BaseIncomeService = require(script.Parent.BaseIncomeService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local RaidAndGadgetService = require(script.Parent.RaidAndGadgetService)
local WorldCycleService = require(script.Parent.WorldCycleService)
local Analytics = require(SSS:WaitForChild("Analytics"))

local MonetizationAndRewardsService = {}

local processingReceipts: {[string]: boolean} = {}
local unpersistedReceipts: {[string]: boolean} = {}

local function grantGamePassPerk(player: Player, passKey: string, isFreshPurchase: boolean?)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local alreadyOwned = prof.OwnedPasses[passKey] == true
	prof.OwnedPasses[passKey] = true

	local def = GameConfig.GamePasses[passKey]

	if passKey == "StarterPack" then
		-- Persistent one-time cash grant prevents rejoin farming (100% deterministic, zero random items)
		if not prof.ClaimedStarterPackCash then
			prof.ClaimedStarterPackCash = true
			local grant = GameConfig.StarterPackCashGrant
			prof.Coins += grant
			prof.TotalEarned += grant
			Analytics.LogSource(player, "Coins", grant, prof.Coins, Enum.AnalyticsEconomyTransactionType.IAP.Name, "StarterPack")
		end
	elseif passKey == "AutoCollect" and not alreadyOwned then
		BaseIncomeService.SweepAllStoredCash(player)
	end

	BaseService.RefreshBaseVisuals(player)
	MovementAuthorityService.ApplyAuthorizedStats(player)

	if isFreshPurchase then
		DataProfileService.RecordFunnelMilestone(player, "FirstPurchase", "GamePass_" .. passKey)
		Analytics.LogCustom(player, "GamePassPurchased", def and def.PriceRobux or 0, "Pass - " .. passKey)
	end

	if not alreadyOwned or isFreshPurchase then
		DataProfileService.Notify(player, "UNLOCKED: " .. (def and def.Name or passKey) .. "!", "Success", 5)
		DataProfileService.SyncClient(player)
	end
end

local function fulfillDevProduct(player: Player, productKey: string, isFromReceipt: boolean?): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end

	if productKey == "GlobalDoubleCash" then
		WorldCycleService.ActivateGlobalDoubleCash(player.DisplayName, GameConfig.GlobalDoubleCashDuration)
		DataProfileService.Broadcast("★ SPONSORED BY " .. player.DisplayName .. "! GLOBAL 2x CASH ACTIVE FOR 15 MINUTES!", "Secret", 6.5)
		return true

	elseif productKey == "SummonSmuggler" then
		local ok = WorldCycleService.SummonSmugglerEventNow(player.DisplayName, isFromReceipt == true)
		if not ok then
			local _, reason = WorldCycleService.CanSummonSmuggler()
			DataProfileService.Notify(player, reason or "Smuggler Overload cannot be summoned right now.", "Warning", 4.0)
			return false
		end
		return true

	elseif productKey == "EmergencyShield" then
		return RaidAndGadgetService.ForceActivateEmergencyShield(player, GameConfig.EmergencyShieldDuration)

	elseif productKey == "KeepRelics" then
		local batch = CarryAndHatchService.GetLastDroppedForRescue(player)
		if not batch then
			DataProfileService.Notify(player, "Rescue unavailable: dropped relics already expired or were picked up!", "Warning", 3.5)
			return false
		end
		local rescuedCount = 0
		for _, rec in batch.Entries do
			if rec.WorldModel and rec.WorldModel.Parent then
				rec.WorldModel:Destroy()
				table.insert(prof.Inventory, {
					Uid = rec.Item.Uid,
					RelicId = rec.Item.RelicId,
					Mutations = rec.Item.Mutations,
				})
				CarryAndHatchService.UnlockIndexEntry(player, rec.Item.RelicId, rec.Item.Mutations)
				rescuedCount += 1
			end
		end
		CarryAndHatchService.ClearLastDroppedForRescue(player)
		if rescuedCount == 0 then
			DataProfileService.Notify(player, "Rescue unavailable: dropped relics were already picked up!", "Warning", 3.5)
			return false
		end
		BaseService.TeleportToOwnBase(player)
		DataProfileService.Notify(player, string.format("RELICS SAVED! %d relic(s) warped safely back to your Harbor Inventory!", rescuedCount), "Success", 5)
		DataProfileService.SyncClient(player)
		return true
	end
	return false
end

function MonetizationAndRewardsService.CheckOwnedPassesOnJoin(player: Player)
	for passKey, def in GameConfig.GamePasses do
		-- Strictly guard Id == 0 placeholders: never call UserOwnsGamePassAsync(uid, 0)
		if typeof(def.Id) == "number" and def.Id > 0 then
			task.spawn(function()
				local ok, owns = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, def.Id)
				end)
				if ok and owns and player.Parent then
					grantGamePassPerk(player, passKey, false)
				end
			end)
		end
	end
end

function MonetizationAndRewardsService.HandlePurchaseRequest(player: Player, kind: string, key: string)
	local prof = DataProfileService.GetProfile(player)
	local meta = DataProfileService.GetMeta(player)
	if not prof or not meta then return end

	if kind == "GamePass" then
		local def = GameConfig.GamePasses[key]
		if not def then return end
		if prof.OwnedPasses[key] == true then
			DataProfileService.Notify(player, def.Name .. " is already owned!", "Info", 2.5)
			return
		end
		if typeof(def.Id) == "number" and def.Id > 0 then
			MarketplaceService:PromptGamePassPurchase(player, def.Id)
		elseif RunService:IsStudio() then
			grantGamePassPerk(player, key, true)
			DataProfileService.Notify(player, "[STUDIO SANDBOX] Simulated Pass: " .. def.Name, "Info", 3)
		else
			DataProfileService.Notify(player, "Coming soon! Game Pass ID is not configured yet.", "Info", 3)
		end

	elseif kind == "DevProduct" then
		local def = GameConfig.DevProducts[key]
		if not def then return end

		-- Deterministic pre-checks before prompting payment so players never waste Robux
		if key == "SummonSmuggler" then
			local canSummon, reason = WorldCycleService.CanSummonSmuggler()
			if not canSummon then
				DataProfileService.Notify(player, reason or "Smuggler Overload cannot be summoned right now.", "Warning", 4.0)
				return
			end
		elseif key == "KeepRelics" then
			if CarryAndHatchService.GetLastDroppedForRescue(player) == nil then
				DataProfileService.Notify(player, "No Epic+ dropped relic in an active rescue window!", "Warning", 3)
				return
			end
			CarryAndHatchService.ExtendRescueWindow(player, 30)
		elseif key == "EmergencyShield" then
			if BaseService.GetPlayerBaseIndex(player) <= 0 then
				DataProfileService.Notify(player, "No assigned harbor base yet!", "Warning", 3)
				return
			end
		end

		if typeof(def.Id) == "number" and def.Id > 0 then
			MarketplaceService:PromptProductPurchase(player, def.Id)
		elseif RunService:IsStudio() then
			if fulfillDevProduct(player, key, false) then
				DataProfileService.RecordFunnelMilestone(player, "FirstPurchase", "DevProduct_" .. key)
				DataProfileService.Notify(player, "[STUDIO SANDBOX] Simulated Product: " .. def.Name, "Info", 3)
			end
		else
			DataProfileService.Notify(player, "Coming soon! Dev Product ID is not configured yet.", "Info", 3)
		end
	end
end

local function applyRewardPayload(player: Player, prof: DataProfileService.PlayerProfile, reward: any, txSource: string)
	local now = os.time()
	if reward.Type == "Coins" then
		prof.Coins += reward.Amount
		prof.TotalEarned += reward.Amount
		Analytics.LogSource(player, "Coins", reward.Amount, prof.Coins, Enum.AnalyticsEconomyTransactionType.TimedReward.Name, txSource)
	elseif reward.Type == "LuckBoost" then
		prof.LuckBoostUntil = math.max(now, prof.LuckBoostUntil) + reward.Amount
	elseif reward.Type == "Relic" and reward.RelicId then
		local muts = reward.Mutations or {"Neon"}
		table.insert(prof.Inventory, {
			Uid = HttpService:GenerateGUID(false),
			RelicId = reward.RelicId,
			Mutations = muts,
		})
		CarryAndHatchService.UnlockIndexEntry(player, reward.RelicId, muts)
	end
end

-- 7-Day Free Login Streak Claim
function MonetizationAndRewardsService.HandleClaimDaily(player: Player)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local now = os.time()
	if prof.LastDailyClaim > 0 and (now - prof.LastDailyClaim) < 79200 then
		DataProfileService.Notify(player, "Daily reward already claimed! Come back tomorrow!", "Info", 3)
		return
	end

	-- Reset streak if missed > 48 hours
	if prof.LastDailyClaim > 0 and (now - prof.LastDailyClaim) > 172800 then
		prof.DailyStreak = 0
	end
	prof.DailyStreak = (prof.DailyStreak % 7) + 1
	prof.LastDailyClaim = now

	local reward = GameConfig.DailyRewards[prof.DailyStreak]
	if reward then
		applyRewardPayload(player, prof, reward, "DailyDay" .. prof.DailyStreak)
		DataProfileService.Notify(player, string.format("DAY %d REWARD CLAIMED: %s!", prof.DailyStreak, reward.Label), "Success", 4.5)
	end

	Analytics.LogCustom(player, "DailyLoginClaimed", prof.DailyStreak)
	DataProfileService.SyncClient(player)
end

-- 10/20/30-Min Free Online Spin Wheel
function MonetizationAndRewardsService.HandleSpinWheel(player: Player)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	if prof.FreeSpins < 1 then
		DataProfileService.Notify(player, "No spins ready! Stay online 10/20/30 mins to earn free spins!", "Info", 3)
		return
	end
	prof.FreeSpins -= 1

	local totalWeight = 0
	for _, p in GameConfig.SpinWheelPrizes do totalWeight += p.Weight end
	local roll = math.random() * totalWeight
	local acc = 0
	local won = GameConfig.SpinWheelPrizes[1]
	for _, p in GameConfig.SpinWheelPrizes do
		acc += p.Weight
		if roll <= acc then
			won = p
			break
		end
	end

	applyRewardPayload(player, prof, won, "SpinWheel")

	DataProfileService.FireVFX(player, "SpinResult", won.Label)
	DataProfileService.Notify(player, "SPIN WHEEL WIN: " .. won.Label .. "!", "Success", 4.5)
	DataProfileService.SyncClient(player)
end

function MonetizationAndRewardsService.HandleProcessReceipt(receiptInfo: any): Enum.ProductPurchaseDecision
	local purchaseId = receiptInfo and receiptInfo.PurchaseId
	if typeof(purchaseId) ~= "string" or purchaseId == "" then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if processingReceipts[purchaseId] then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player or not DataProfileService.GetProfile(player) or DataProfileService.IsUnsaved(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if DataProfileService.HasReceipt(player, purchaseId) then
		if unpersistedReceipts[purchaseId] then
			processingReceipts[purchaseId] = true
			local saved = DataProfileService.SavePlayer(player, false)
			processingReceipts[purchaseId] = nil
			if saved then
				unpersistedReceipts[purchaseId] = nil
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	for prodKey, def in GameConfig.DevProducts do
		if typeof(def.Id) == "number" and def.Id > 0 and def.Id == receiptInfo.ProductId then
			processingReceipts[purchaseId] = true
			local ok, granted = pcall(fulfillDevProduct, player, prodKey, true)
			if not ok then
				warn(string.format("[Monetization] fulfillDevProduct error for %s: %s", prodKey, tostring(granted)))
				processingReceipts[purchaseId] = nil
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end
			if not granted then
				processingReceipts[purchaseId] = nil
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end

			DataProfileService.RecordReceipt(player, purchaseId)
			DataProfileService.RecordFunnelMilestone(player, "FirstPurchase", "DevProduct_" .. prodKey)
			unpersistedReceipts[purchaseId] = true
			local saved = DataProfileService.SavePlayer(player, false)
			processingReceipts[purchaseId] = nil
			if saved then
				unpersistedReceipts[purchaseId] = nil
				Analytics.LogCustom(player, "DevProductPurchased", def.PriceRobux, "Product - " .. prodKey)
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end

			warn("[Monetization] Failed to persist receipt " .. purchaseId .. "; deferring grant for retry.")
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function MonetizationAndRewardsService.Start()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased or typeof(passId) ~= "number" or passId <= 0 then return end
		for passKey, def in GameConfig.GamePasses do
			if typeof(def.Id) == "number" and def.Id > 0 and def.Id == passId then
				grantGamePassPerk(player, passKey, true)
				break
			end
		end
	end)

	MarketplaceService.ProcessReceipt = MonetizationAndRewardsService.HandleProcessReceipt
end

return MonetizationAndRewardsService
