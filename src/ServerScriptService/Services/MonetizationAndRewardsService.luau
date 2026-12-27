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
local unpersistedReceiptsByUser: {[number]: {[string]: boolean}} = {}
local MAX_INVENTORY_GRANT_CAP = 200
local KEEP_RELICS_FALLBACK_CASH = 5000
local EMERGENCY_SHIELD_FALLBACK_CASH = 2500

local function safeSavePlayer(player: Player): boolean
	local ok, saved = pcall(DataProfileService.SavePlayer, player, false)
	if not ok then
		warn("[Monetization] SavePlayer threw error: " .. tostring(saved))
		return false
	end
	return saved == true
end

local function markUnpersisted(userId: number, purchaseId: string)
	local bucket = unpersistedReceiptsByUser[userId]
	if not bucket then
		bucket = {}
		unpersistedReceiptsByUser[userId] = bucket
	end
	bucket[purchaseId] = true
end

local function clearUnpersisted(userId: number, purchaseId: string)
	local bucket = unpersistedReceiptsByUser[userId]
	if not bucket then return end
	bucket[purchaseId] = nil
	if next(bucket) == nil then
		unpersistedReceiptsByUser[userId] = nil
	end
end

local function hasUnpersisted(userId: number, purchaseId: string): boolean
	local bucket = unpersistedReceiptsByUser[userId]
	return bucket ~= nil and bucket[purchaseId] == true
end

local function grantGamePassPerk(player: Player, passKey: string, isFreshPurchase: boolean?, skipSync: boolean?): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end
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

	if isFreshPurchase then
		DataProfileService.RecordFunnelMilestone(player, "FirstPurchase", "GamePass_" .. passKey)
		Analytics.LogCustom(player, "GamePassPurchased", def and def.PriceRobux or 0, "Pass - " .. passKey)
	end

	local changed = (not alreadyOwned or isFreshPurchase == true)
	if changed then
		DataProfileService.Notify(player, "UNLOCKED: " .. (def and def.Name or passKey) .. "!", "Success", 5)
	end
	if not skipSync then
		BaseService.RefreshBaseVisuals(player)
		MovementAuthorityService.ApplyAuthorizedStats(player)
		if changed then
			DataProfileService.SyncClient(player)
		end
	end
	return changed
end

local function fulfillDevProduct(player: Player, productKey: string, isFromReceipt: boolean?): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end

	if productKey == "GlobalDoubleCash" then
		WorldCycleService.ActivateGlobalDoubleCash(player.DisplayName, GameConfig.GlobalDoubleCashDuration)
		DataProfileService.Broadcast("★ SPONSORED BY " .. player.DisplayName .. "! GLOBAL 2x CASH ACTIVE FOR 15 MINUTES!", "Secret", 6.5)
		return true

	elseif productKey == "SummonSmuggler" then
		if WorldCycleService.IsPrivateServer() then
			if isFromReceipt then
				prof.PendingSmugglerCredits = (prof.PendingSmugglerCredits or 0) + 1
				DataProfileService.Notify(player, "Private Server detected: +1 Smuggler Barge Credit saved for your next Public Server!", "Info", 6)
				DataProfileService.SyncClient(player)
				return true
			end
			local _, reason = WorldCycleService.CanSummonSmuggler()
			DataProfileService.Notify(player, reason or "Smuggler Overload cannot be summoned in Private Servers.", "Warning", 4.0)
			return false
		end
		local ok = WorldCycleService.SummonSmugglerEventNow(player.DisplayName, isFromReceipt == true)
		if not ok then
			if isFromReceipt then
				prof.PendingSmugglerCredits = (prof.PendingSmugglerCredits or 0) + 1
				DataProfileService.Notify(player, "Smuggler busy right now: +1 Smuggler Barge Credit saved for later!", "Info", 5.5)
				DataProfileService.SyncClient(player)
				return true
			end
			local _, reason = WorldCycleService.CanSummonSmuggler()
			DataProfileService.Notify(player, reason or "Smuggler Overload cannot be summoned right now.", "Warning", 4.0)
			return false
		end
		return true

	elseif productKey == "EmergencyShield" then
		local locked = RaidAndGadgetService.ForceActivateEmergencyShield(player, GameConfig.EmergencyShieldDuration)
		if not locked and isFromReceipt then
			prof.Coins += EMERGENCY_SHIELD_FALLBACK_CASH
			prof.TotalEarned += EMERGENCY_SHIELD_FALLBACK_CASH
			Analytics.LogSource(player, "Coins", EMERGENCY_SHIELD_FALLBACK_CASH, prof.Coins, Enum.AnalyticsEconomyTransactionType.IAP.Name, "EmergencyShieldFallback")
			DataProfileService.Notify(player, "No base assigned: credited $2.5K fallback cash for Emergency Shield.", "Info", 4.5)
			DataProfileService.SyncClient(player)
			return true
		end
		return locked

	elseif productKey == "KeepRelics" then
		local okRescue, rescuedOk, rescuedCount = pcall(CarryAndHatchService.RescueLastDropped, player)
		if okRescue and rescuedOk then
			local cnt = typeof(rescuedCount) == "number" and rescuedCount or 1
			BaseService.TeleportToOwnBase(player)
			DataProfileService.Notify(player, string.format("RELICS SAVED! %d relic(s) warped safely back to your Harbor Inventory!", cnt), "Success", 5)
			DataProfileService.SyncClient(player)
			return true
		end
		if isFromReceipt then
			-- Deterministic fallback ensures paid 49 R$ receipts never deadlock in NotProcessedYet forever
			prof.Coins += KEEP_RELICS_FALLBACK_CASH
			prof.TotalEarned += KEEP_RELICS_FALLBACK_CASH
			Analytics.LogSource(player, "Coins", KEEP_RELICS_FALLBACK_CASH, prof.Coins, Enum.AnalyticsEconomyTransactionType.IAP.Name, "KeepRelicsFallback")
			DataProfileService.Notify(player, "Drop expired before checkout finished — credited $5,000 rescue compensation!", "Info", 5)
			DataProfileService.SyncClient(player)
			return true
		end
		DataProfileService.Notify(player, "Rescue unavailable: dropped relics already expired or were picked up!", "Warning", 3.5)
		return false
	end
	return false
end

function MonetizationAndRewardsService.CheckOwnedPassesOnJoin(player: Player)
	local prof = DataProfileService.GetProfile(player)
	if prof and (prof.PendingSmugglerCredits or 0) > 0 and not WorldCycleService.IsPrivateServer() then
		DataProfileService.Notify(player, string.format("You have %d saved Smuggler Barge Credit(s)! Click Summon Smuggler in Shop to use one free.", prof.PendingSmugglerCredits or 0), "Info", 5.5)
	end

	local checks: {string} = {}
	for passKey, def in GameConfig.GamePasses do
		-- Strictly guard Id == 0 placeholders: never call UserOwnsGamePassAsync(uid, 0)
		if typeof(def.Id) == "number" and def.Id > 0 then
			table.insert(checks, passKey)
		end
	end
	if #checks == 0 then return end

	local remaining = #checks
	local anyChanged = false
	for _, passKey in checks do
		local def = GameConfig.GamePasses[passKey]
		task.spawn(function()
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, def.Id)
			end)
			if ok and owns and player.Parent then
				if grantGamePassPerk(player, passKey, false, true) then
					anyChanged = true
				end
			end
			remaining -= 1
			if remaining == 0 and player.Parent and anyChanged then
				BaseService.RefreshBaseVisuals(player)
				MovementAuthorityService.ApplyAuthorizedStats(player)
				DataProfileService.SyncClient(player)
			end
		end)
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
			if DataProfileService.IsUnsaved(player) then
				DataProfileService.Notify(player, "Cannot process Robux purchases during an unsaved session.", "Warning", 3.5)
				return
			end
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

		-- Allow consuming a previously credited Smuggler Barge without charging Robux again
		if key == "SummonSmuggler" then
			local canSummon, reason = WorldCycleService.CanSummonSmuggler()
			if not canSummon then
				DataProfileService.Notify(player, reason or "Smuggler Overload cannot be summoned right now.", "Warning", 4.0)
				return
			end
			if (prof.PendingSmugglerCredits or 0) > 0 then
				prof.PendingSmugglerCredits = (prof.PendingSmugglerCredits or 1) - 1
				local summoned = WorldCycleService.SummonSmugglerEventNow(player.DisplayName, false)
				if not summoned then
					prof.PendingSmugglerCredits = (prof.PendingSmugglerCredits or 0) + 1
					DataProfileService.Notify(player, "Could not redeem Smuggler Credit right now.", "Warning", 3.5)
				else
					DataProfileService.Notify(player, "Redeemed 1 saved Smuggler Barge Credit!", "Success", 4)
					DataProfileService.SyncClient(player)
					task.spawn(safeSavePlayer, player)
				end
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
			if DataProfileService.IsUnsaved(player) then
				DataProfileService.Notify(player, "Cannot process Robux purchases during an unsaved session.", "Warning", 3.5)
				return
			end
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
		CarryAndHatchService.UnlockIndexEntry(player, reward.RelicId, muts)
		if #prof.Inventory >= MAX_INVENTORY_GRANT_CAP then
			local cashFallback = 2500
			prof.Coins += cashFallback
			prof.TotalEarned += cashFallback
			Analytics.LogSource(player, "Coins", cashFallback, prof.Coins, Enum.AnalyticsEconomyTransactionType.TimedReward.Name, txSource .. "_InvFull")
			DataProfileService.Notify(player, "Inventory full! Reward converted to +$2.5K Cash.", "Info", 3.5)
		else
			table.insert(prof.Inventory, {
				Uid = HttpService:GenerateGUID(false),
				RelicId = reward.RelicId,
				Mutations = muts,
			})
		end
	end
end

-- 7-Day Free Login Streak Claim
function MonetizationAndRewardsService.HandleClaimDaily(player: Player)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local now = os.time()
	if prof.LastDailyClaim > now + 300 then
		prof.LastDailyClaim = now
	end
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
	local prizes = GameConfig.SpinWheelPrizes
	if not prizes or #prizes == 0 then return end
	prof.FreeSpins -= 1

	local totalWeight = 0
	for _, p in prizes do totalWeight += p.Weight end
	local roll = math.random() * totalWeight
	local acc = 0
	local won = prizes[1]
	for _, p in prizes do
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

	local uid = player.UserId
	if DataProfileService.HasReceipt(player, purchaseId) then
		if hasUnpersisted(uid, purchaseId) then
			processingReceipts[purchaseId] = true
			local saved = safeSavePlayer(player)
			processingReceipts[purchaseId] = nil
			if saved then
				clearUnpersisted(uid, purchaseId)
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	for prodKey, def in GameConfig.DevProducts do
		if typeof(def.Id) == "number" and def.Id > 0 and def.Id == receiptInfo.ProductId then
			processingReceipts[purchaseId] = true

			-- Two-phase order for global/irreversible effects: persist receipt BEFORE broadcasting/activating
			if prodKey == "GlobalDoubleCash" or prodKey == "SummonSmuggler" or prodKey == "EmergencyShield" then
				DataProfileService.RecordReceipt(player, purchaseId)
				local saved = safeSavePlayer(player)
				if not saved then
					DataProfileService.ForgetReceipt(player, purchaseId)
					processingReceipts[purchaseId] = nil
					warn("[Monetization] Failed to persist receipt " .. purchaseId .. " before grant; deferring for retry.")
					return Enum.ProductPurchaseDecision.NotProcessedYet
				end

				local ok, granted = pcall(fulfillDevProduct, player, prodKey, true)
				if not ok then
					warn(string.format("[Monetization] fulfillDevProduct error for %s after commit: %s", prodKey, tostring(granted)))
				elseif not granted and prodKey == "SummonSmuggler" then
					local prof = DataProfileService.GetProfile(player)
					if prof then
						prof.PendingSmugglerCredits = (prof.PendingSmugglerCredits or 0) + 1
						DataProfileService.Notify(player, "Saved +1 Smuggler Barge Credit for later!", "Info", 5)
						DataProfileService.SyncClient(player)
					end
				end
				if prodKey == "SummonSmuggler" or prodKey == "EmergencyShield" then
					task.spawn(safeSavePlayer, player)
				end
				DataProfileService.RecordFunnelMilestone(player, "FirstPurchase", "DevProduct_" .. prodKey)
				Analytics.LogCustom(player, "DevProductPurchased", def.PriceRobux, "Product - " .. prodKey)
				processingReceipts[purchaseId] = nil
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end

			-- KeepRelics: rescue dropped batch / fallback, then persist receipt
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
			markUnpersisted(uid, purchaseId)
			local saved = safeSavePlayer(player)
			processingReceipts[purchaseId] = nil
			if saved then
				clearUnpersisted(uid, purchaseId)
				DataProfileService.RecordFunnelMilestone(player, "FirstPurchase", "DevProduct_" .. prodKey)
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
	Players.PlayerRemoving:Connect(function(player: Player)
		unpersistedReceiptsByUser[player.UserId] = nil
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased or typeof(passId) ~= "number" or passId <= 0 then return end
		for passKey, def in GameConfig.GamePasses do
			if typeof(def.Id) == "number" and def.Id > 0 and def.Id == passId then
				if grantGamePassPerk(player, passKey, true) then
					task.spawn(safeSavePlayer, player)
				end
				break
			end
		end
	end)

	MarketplaceService.ProcessReceipt = MonetizationAndRewardsService.HandleProcessReceipt
end

return MonetizationAndRewardsService
