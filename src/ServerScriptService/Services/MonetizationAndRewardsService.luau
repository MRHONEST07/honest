--!strict
-- Game Passes, Developer Products (ProcessReceipt), PolicyService Random-Item Compliance,
-- 7-Day Login Streak, 10/20/30-Min Online Spin Wheel & Private Server Safe Bonus

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local HttpService = game:GetService("HttpService")

local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local ShieldAndRaidService = require(script.Parent.ShieldAndRaidService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local GlobalEventService = require(script.Parent.GlobalEventService)
local CurrencyAnalytics = require(SSS.Analytics.Currency)
local CustomAnalytics = require(SSS.Analytics.Custom)

local MonetizationAndRewardsService = {}

local function grantGamePassPerk(player: Player, passKey: string)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	if prof.OwnedPasses[passKey] then return end
	prof.OwnedPasses[passKey] = true

	if passKey == "StarterPack" then
		prof.Coins += 1500
		prof.TotalEarned += 1500
		table.insert(prof.Inventory, {
			Uid = HttpService:GenerateGUID(false),
			RelicId = "r_plasma_cube",
			Mutations = {"Neon"},
		})
		CurrencyAnalytics.LogSource(player, "Coins", 1500, prof.Coins, Enum.AnalyticsEconomyTransactionType.IAP.Name, "StarterPack")
	elseif passKey == "VIP" then
		prof.FreeSpins += 1
	end

	BaseService.RefreshBaseVisuals(player)
	DataProfileService.Notify(player, "UNLOCKED: " .. (GameConfig.GamePasses[passKey] and GameConfig.GamePasses[passKey].Name or passKey) .. "!", "Success", 5)
	DataProfileService.SyncClient(player)
end

local function fulfillDevProduct(player: Player, productKey: string): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end

	if productKey == "SaveMyLoot" then
		local rec = CarryAndHatchService.GetLastDroppedForRescue(player)
		if rec then
			if rec.WorldModel and rec.WorldModel.Parent then
				rec.WorldModel:Destroy()
			end
			table.insert(prof.Inventory, {
				Uid = rec.Item.Uid,
				RelicId = rec.Item.RelicId,
				Mutations = rec.Item.Mutations,
			})
			CarryAndHatchService.ClearLastDroppedForRescue(player)
		end
		BaseService.TeleportToOwnBase(player)
		DataProfileService.Notify(player, "LOOT SAVED! Safely rescued back to your Base Inventory!", "Success", 5)
		DataProfileService.SyncClient(player)
		return true

	elseif productKey == "ShieldExtend" then
		ShieldAndRaidService.ActivateShield(player, 180)
		return true

	elseif productKey == "ServerLuck2x" then
		RelicSpawnerService.SetServerLuck(2.0, 900)
		DataProfileService.Broadcast("THANK YOU " .. player.DisplayName .. "! SERVER 2x LUCK ACTIVE FOR 15 MINUTES!", "Secret", 6)
		return true

	elseif productKey == "SummonMeteor" then
		GlobalEventService.TriggerEvent("MeteorSecret", player.DisplayName)
		return true

	elseif productKey == "ShieldBreaker" then
		return ShieldAndRaidService.BreakNearestRivalShield(player)
	end
	return false
end

function MonetizationAndRewardsService.CheckOwnedPassesOnJoin(player: Player)
	for passKey, def in GameConfig.GamePasses do
		if def.Id and def.Id > 0 then
			task.spawn(function()
				local ok, owns = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, def.Id)
				end)
				if ok and owns then
					grantGamePassPerk(player, passKey)
				end
			end)
		end
	end
end

function MonetizationAndRewardsService.HandlePurchaseRequest(player: Player, kind: string, key: string)
	local meta = DataProfileService.GetMeta(player)
	if not meta then return end

	if kind == "GamePass" then
		local def = GameConfig.GamePasses[key]
		if not def then return end
		if def.IsRandomItem and meta.PolicyRestrictedRandom then
			DataProfileService.Notify(player, "Unavailable in your region due to paid-random-item policy. Earn free Luck via Index Milestones!", "Info", 4.5)
			return
		end
		if def.Id > 0 then
			MarketplaceService:PromptGamePassPurchase(player, def.Id)
		elseif RunService:IsStudio() then
			-- Studio Sandbox mode so creator can test every perk immediately before assigning Creator Hub IDs!
			grantGamePassPerk(player, key)
			DataProfileService.Notify(player, "[STUDIO SANDBOX] Simulated Game Pass: " .. def.Name, "Info", 3)
		else
			DataProfileService.Notify(player, "Game Pass ID not yet configured in GameConfig.", "Info", 3)
		end

	elseif kind == "DevProduct" then
		local def = GameConfig.DevProducts[key]
		if not def then return end
		if def.IsRandomItem and meta.PolicyRestrictedRandom then
			DataProfileService.Notify(player, "Unavailable in your region due to paid-random-item policy.", "Info", 4)
			return
		end
		if def.Id > 0 then
			MarketplaceService:PromptProductPurchase(player, def.Id)
		elseif RunService:IsStudio() then
			fulfillDevProduct(player, key)
			DataProfileService.Notify(player, "[STUDIO SANDBOX] Simulated Product: " .. def.Name, "Info", 3)
		else
			DataProfileService.Notify(player, "Dev Product ID not yet configured in GameConfig.", "Info", 3)
		end
	end
end

-- 7-Day Login Streak Claim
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
		if reward.Type == "Coins" then
			prof.Coins += reward.Amount
			prof.TotalEarned += reward.Amount
			CurrencyAnalytics.LogSource(player, "Coins", reward.Amount, prof.Coins, Enum.AnalyticsEconomyTransactionType.TimedReward.Name, "DailyDay" .. prof.DailyStreak)
		elseif reward.Type == "Scrap" then
			prof.Scrap += reward.Amount
			CurrencyAnalytics.LogSource(player, "AbyssScrap", reward.Amount, prof.Scrap, Enum.AnalyticsEconomyTransactionType.TimedReward.Name, "DailyDay" .. prof.DailyStreak)
		elseif reward.Type == "LuckBoost" then
			prof.LuckBoostUntil = math.max(now, prof.LuckBoostUntil) + reward.Amount
		elseif reward.Type == "Relic" and reward.RelicId then
			table.insert(prof.Inventory, {
				Uid = HttpService:GenerateGUID(false),
				RelicId = reward.RelicId,
				Mutations = reward.Mutations or {"Neon"},
			})
			CarryAndHatchService.UnlockIndexEntry(player, reward.RelicId, reward.Mutations or {"Neon"})
		end
		DataProfileService.Notify(player, string.format("DAY %d REWARD CLAIMED: %s!", prof.DailyStreak, reward.Label), "Success", 4.5)
	end

	CustomAnalytics.Log(player, "DailyLoginClaimed", prof.DailyStreak)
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

	local now = os.time()
	if won.Type == "Coins" then
		prof.Coins += won.Amount
		prof.TotalEarned += won.Amount
		CurrencyAnalytics.LogSource(player, "Coins", won.Amount, prof.Coins, Enum.AnalyticsEconomyTransactionType.TimedReward.Name, "SpinWheel")
	elseif won.Type == "Scrap" then
		prof.Scrap += won.Amount
		CurrencyAnalytics.LogSource(player, "AbyssScrap", won.Amount, prof.Scrap, Enum.AnalyticsEconomyTransactionType.TimedReward.Name, "SpinWheel")
	elseif won.Type == "LuckBoost" then
		prof.LuckBoostUntil = math.max(now, prof.LuckBoostUntil) + won.Amount
	elseif won.Type == "Relic" and won.RelicId then
		table.insert(prof.Inventory, {
			Uid = HttpService:GenerateGUID(false),
			RelicId = won.RelicId,
			Mutations = won.Mutations or {"Neon"},
		})
		CarryAndHatchService.UnlockIndexEntry(player, won.RelicId, won.Mutations or {"Neon"})
	end

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then vfx:FireClient(player, "SpinResult", won.Label) end
	DataProfileService.Notify(player, "SPIN WHEEL WIN: " .. won.Label .. "!", "Success", 4.5)
	DataProfileService.SyncClient(player)
end

function MonetizationAndRewardsService.Start()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then return end
		for passKey, def in GameConfig.GamePasses do
			if def.Id == passId then
				grantGamePassPerk(player, passKey)
				break
			end
		end
	end)

	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		for prodKey, def in GameConfig.DevProducts do
			if def.Id == receiptInfo.ProductId then
				if fulfillDevProduct(player, prodKey) then
					CustomAnalytics.Log(player, "DevProductPurchased", def.PriceRobux, "Product - " .. prodKey)
					return Enum.ProductPurchaseDecision.PurchaseGranted
				end
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

return MonetizationAndRewardsService
