--!native
--!strict
-- 15-Minute Black Market Hot Demand List (MemoryStore synced) + 60s Anonymous AI-Backed Auction House
-- Includes 80%-200% price clamp, 5%-12% tiered tax, 10-min anti-transfer cooldown, and live World HoloScreens!

local Players = game:GetService("Players")
local MemoryStoreService = game:GetService("MemoryStoreService")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local HttpService = game:GetService("HttpService")

local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local CurrencyAnalytics = require(SSS.Analytics.Currency)
local CustomAnalytics = require(SSS.Analytics.Custom)

export type HotEntry = {
	Kind: string, -- "Series" | "Mutation"
	Key: string,
	Label: string,
	Multiplier: number,
}

export type AuctionLot = {
	LotId: string,
	SellerUserId: number,
	Item: DataProfileService.RelicItem,
	RefValue: number,
	MinBid: number,
	MaxBid: number,
	CurrentBid: number,
	HighBidderUserId: number, -- 0 if AI or no bid
	HighBidderAlias: string,
	EndsAt: number,
	AITargetPrice: number,
	NextAIBidAt: number,
}

local BlackMarketService = {}

local hotList: {HotEntry} = {}
local hotListRefreshAt = 0
local frenzy2xActive = false
local activeAuction: AuctionLot? = nil
local pairCooldowns: {[string]: number} = {} -- "seller_buyer" -> expireTime
local itemCooldowns: {[string]: number} = {} -- itemUid -> expireTime

local AI_ALIASES = {"CyberBroker #104", "NeonWhale #88", "ShadowCollector", "VaultSyndicate", "VoidDealer #7"}

local marketMap: MemoryStoreHashMap? = nil
if game.PlaceId > 0 then
	pcall(function()
		marketMap = MemoryStoreService:GetHashMap("AbyssBlackMarket_v1")
	end)
end

function BlackMarketService.SetFrenzy2x(enabled: boolean)
	frenzy2xActive = enabled
	BlackMarketService.BroadcastMarketState()
end

local function generateHotList(): {HotEntry}
	local candidates: {{Kind: string, Key: string, Label: string}} = {}
	for _, s in RelicConfig.SeriesList do
		table.insert(candidates, {Kind = "Series", Key = s, Label = s .. " Series"})
	end
	for _, m in MutationConfig.Order do
		local def = MutationConfig.Mutations[m]
		table.insert(candidates, {Kind = "Mutation", Key = m, Label = (def and def.Name or m) .. " Mutation"})
	end

	local chosen: {HotEntry} = {}
	local used: {[number]: boolean} = {}
	for _ = 1, GameConfig.BlackMarket.HotListCount do
		local idx = math.random(1, #candidates)
		local tries = 0
		while used[idx] and tries < 20 do
			idx = math.random(1, #candidates)
			tries += 1
		end
		used[idx] = true
		local c = candidates[idx]
		local mult = math.floor((GameConfig.BlackMarket.MinHotMult + math.random() * (GameConfig.BlackMarket.MaxHotMult - GameConfig.BlackMarket.MinHotMult)) * 10 + 0.5) / 10
		table.insert(chosen, {
			Kind = c.Kind,
			Key = c.Key,
			Label = c.Label,
			Multiplier = mult,
		})
	end
	return chosen
end

function BlackMarketService.RefreshHotList()
	local now = os.time()
	local slotBucket = math.floor(now / GameConfig.BlackMarket.HotListRefreshSeconds)
	local bucketKey = "HotList_" .. tostring(slotBucket)

	hotList = generateHotList()
	hotListRefreshAt = (slotBucket + 1) * GameConfig.BlackMarket.HotListRefreshSeconds
	BlackMarketService.UpdateWorldBoards()
	BlackMarketService.BroadcastMarketState()

	if marketMap then
		task.spawn(function()
			local ok, val = pcall(function()
				return marketMap:GetAsync(bucketKey)
			end)
			if ok and typeof(val) == "table" and #val > 0 then
				hotList = val
				BlackMarketService.UpdateWorldBoards()
				BlackMarketService.BroadcastMarketState()
			else
				pcall(function()
					marketMap:SetAsync(bucketKey, hotList, GameConfig.BlackMarket.HotListRefreshSeconds + 60)
				end)
			end
		end)
	end
end

function BlackMarketService.GetSellPrice(item: DataProfileService.RelicItem): (number, number)
	local baseVal = FormatUtil.GetRelicMarketValue(item.RelicId, item.Mutations)
	local def = RelicConfig.ById[item.RelicId]
	local bestHot = 1.0
	if def then
		for _, h in hotList do
			if h.Kind == "Series" and h.Key == def.Series then
				bestHot = math.max(bestHot, h.Multiplier)
			elseif h.Kind == "Mutation" then
				for _, mut in item.Mutations do
					if mut == h.Key then
						bestHot = math.max(bestHot, h.Multiplier)
					end
				end
			end
		end
	end
	local frenzyMult = frenzy2xActive and 2.0 or 1.0
	local totalMult = bestHot * frenzyMult
	return math.floor(baseVal * totalMult + 0.5), totalMult
end

function BlackMarketService.UpdateWorldBoards()
	local lines = {}
	if frenzy2xActive then
		table.insert(lines, "*** 2x MARKET FRENZY ACTIVE! ***")
	end
	for _, h in hotList do
		table.insert(lines, string.format("HOT: %s  ->  %.1fx CASH", h.Label, h.Multiplier))
	end
	if activeAuction then
		local def = RelicConfig.ById[activeAuction.Item.RelicId]
		local rem = math.max(0, math.ceil(activeAuction.EndsAt - workspace:GetServerTimeNow()))
		table.insert(lines, string.format("AUCTION (%ds): %s | Bid: %s", rem, def and def.Name or "Relic", FormatUtil.Cash(activeAuction.CurrentBid)))
	else
		table.insert(lines, "LIVE AUCTION: OPEN FOR EPIC+ LISTINGS")
	end
	local bodyText = table.concat(lines, "\n")

	local world = workspace:FindFirstChild("World")
	local bmFolder = world and world:FindFirstChild("SafeAvenue") and world.SafeAvenue:FindFirstChild("BlackMarketTerminals")
	if bmFolder then
		for _, term in bmFolder:GetChildren() do
			local screen = term:FindFirstChild("HoloScreen")
			if screen then
				for _, gui in screen:GetChildren() do
					if gui:IsA("SurfaceGui") then
						local fr = gui:FindFirstChildOfClass("Frame")
						local body = fr and fr:FindFirstChild("HotListBody") :: TextLabel?
						if body then body.Text = bodyText end
					end
				end
			end
		end
	end
end

function BlackMarketService.GetSnapshot()
	local nowServer = workspace:GetServerTimeNow()
	local aucSnap: any = nil
	if activeAuction then
		local def = RelicConfig.ById[activeAuction.Item.RelicId]
		aucSnap = {
			LotId = activeAuction.LotId,
			RelicId = activeAuction.Item.RelicId,
			RelicName = def and def.Name or "Unknown Relic",
			Rarity = def and def.Rarity or "Epic",
			Mutations = activeAuction.Item.Mutations,
			CurrentBid = activeAuction.CurrentBid,
			MinBid = activeAuction.MinBid,
			MaxBid = activeAuction.MaxBid,
			HighBidderAlias = activeAuction.HighBidderAlias,
			SellerUserId = activeAuction.SellerUserId,
			HighBidderUserId = activeAuction.HighBidderUserId,
			Remaining = math.max(0, activeAuction.EndsAt - nowServer),
		}
	end
	return {
		HotList = hotList,
		RefreshRemaining = math.max(0, hotListRefreshAt - os.time()),
		Frenzy2x = frenzy2xActive,
		Auction = aucSnap,
	}
end

function BlackMarketService.BroadcastMarketState()
	local re = RS.Remotes:FindFirstChild("MarketSync") :: RemoteEvent?
	if re then
		re:FireAllClients(BlackMarketService.GetSnapshot())
	end
end

local function findInventoryIndex(prof: DataProfileService.PlayerProfile, itemUid: string): number?
	for i, item in prof.Inventory do
		if item.Uid == itemUid then
			return i
		end
	end
	return nil
end

local function refundHumanBidder(lot: AuctionLot, notice: string)
	if lot.HighBidderUserId == 0 then return end
	local prevProf = DataProfileService.GetProfileByUserId(lot.HighBidderUserId)
	local prevPlr = Players:GetPlayerByUserId(lot.HighBidderUserId)
	if prevProf then
		prevProf.Coins += lot.CurrentBid
		if prevPlr then
			DataProfileService.Notify(prevPlr, notice, "Info", 3)
			DataProfileService.SyncClient(prevPlr)
		end
	end
end

-- Instant sell a relic from Inventory
function BlackMarketService.HandleInstantSell(player: Player, itemUid: string): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end

	local foundIdx = findInventoryIndex(prof, itemUid)
	if not foundIdx then
		DataProfileService.Notify(player, "Relic not found in Inventory (pick it up from pedestal first)!", "Warning", 3)
		return false
	end

	local item = prof.Inventory[foundIdx]
	if item.Locked then
		DataProfileService.Notify(player, "Unlock this relic in Inventory before selling!", "Warning", 2.5)
		return false
	end

	local price, mult = BlackMarketService.GetSellPrice(item)
	table.remove(prof.Inventory, foundIdx)
	prof.Coins += price
	prof.TotalEarned += price

	CurrencyAnalytics.LogSource(player, "Coins", price, prof.Coins, Enum.AnalyticsEconomyTransactionType.Shop.Name, "BlackMarketSell")
	CustomAnalytics.Log(player, "BlackMarketInstantSell", price, "Mult - " .. string.format("%.1fx", mult))

	local def = RelicConfig.ById[item.RelicId]
	DataProfileService.Notify(player, string.format("SOLD %s for %s (%.1fx)!", def and def.Name or "Relic", FormatUtil.Cash(price), mult), "Success", 3.5)
	DataProfileService.SyncClient(player)
	return true
end

-- List an Epic+ relic on the 60-Second Anonymous Auction House
function BlackMarketService.HandleListAuction(player: Player, itemUid: string, askPrice: number?): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end

	if activeAuction then
		DataProfileService.Notify(player, "An auction is already live! Wait for it to finish or place a bid!", "Warning", 3)
		return false
	end

	local foundIdx = findInventoryIndex(prof, itemUid)
	if not foundIdx then
		DataProfileService.Notify(player, "Relic must be in Inventory to list for auction!", "Warning", 3)
		return false
	end

	local item = prof.Inventory[foundIdx]
	if item.Locked then
		DataProfileService.Notify(player, "Unlock this relic before listing for auction!", "Warning", 2.5)
		return false
	end

	local def = RelicConfig.ById[item.RelicId]
	if not def or (GameConfig.RarityRank[def.Rarity] or 1) < GameConfig.BlackMarket.MinAuctionRarityRank then
		DataProfileService.Notify(player, "Only Epic, Legendary, Mythic, or Secret relics can enter the Auction House!", "Warning", 3.5)
		return false
	end

	local now = os.time()
	if (itemCooldowns[item.Uid] or 0) > now then
		DataProfileService.Notify(player, "This relic is on 10-minute anti-flip auction cooldown!", "Warning", 3)
		return false
	end

	local refVal = FormatUtil.GetRelicMarketValue(item.RelicId, item.Mutations)
	local minBid = math.floor(refVal * GameConfig.BlackMarket.MinPriceRatio)
	local maxBid = math.floor(refVal * GameConfig.BlackMarket.MaxPriceRatio)
	local startBid = math.clamp(math.floor(askPrice or minBid), minBid, maxBid)

	table.remove(prof.Inventory, foundIdx)

	-- Smart AI Floor Bidder targets 85%-115% of market value so auctions always stay vibrant!
	local aiRatio = GameConfig.BlackMarket.AIFloorMinRatio + math.random() * (GameConfig.BlackMarket.AIFloorMaxRatio - GameConfig.BlackMarket.AIFloorMinRatio)
	local aiTarget = math.clamp(math.floor(refVal * aiRatio), minBid, maxBid)

	local nowServer = workspace:GetServerTimeNow()
	activeAuction = {
		LotId = HttpService:GenerateGUID(false):sub(1, 8),
		SellerUserId = player.UserId,
		Item = item,
		RefValue = refVal,
		MinBid = minBid,
		MaxBid = maxBid,
		CurrentBid = startBid,
		HighBidderUserId = 0,
		HighBidderAlias = "Opening Reserve",
		EndsAt = nowServer + GameConfig.BlackMarket.AuctionDuration,
		AITargetPrice = aiTarget,
		NextAIBidAt = nowServer + math.random(5, 11),
	}

	DataProfileService.Broadcast(string.format("ANONYMOUS AUCTION LIVE (60s): %s %s — Reserve %s!", def.Name, FormatUtil.FormatMutations(item.Mutations), FormatUtil.Cash(startBid)), "Banner", 4.5)
	DataProfileService.SyncClient(player)
	BlackMarketService.UpdateWorldBoards()
	BlackMarketService.BroadcastMarketState()
	return true
end

-- Place an anonymous bid on the active auction
function BlackMarketService.HandlePlaceBid(player: Player, bidAmount: number?): boolean
	if not activeAuction then
		DataProfileService.Notify(player, "No active auction right now!", "Info", 2.5)
		return false
	end
	if activeAuction.SellerUserId == player.UserId then
		DataProfileService.Notify(player, "You cannot bid on your own auction!", "Warning", 2.5)
		return false
	end
	if activeAuction.HighBidderUserId == player.UserId then
		DataProfileService.Notify(player, "You are already the highest bidder!", "Info", 2.5)
		return false
	end

	local now = os.time()
	local pairKey = activeAuction.SellerUserId .. "_" .. player.UserId
	if (pairCooldowns[pairKey] or 0) > now then
		DataProfileService.Notify(player, "10-minute trade cooldown active between you and this seller!", "Warning", 3.5)
		return false
	end

	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end

	local minNext = activeAuction.HighBidderAlias == "Opening Reserve" and activeAuction.CurrentBid or math.floor(activeAuction.CurrentBid * 1.08 + 1)
	local finalBid = math.clamp(math.floor(bidAmount or minNext), minNext, activeAuction.MaxBid)
	if finalBid <= activeAuction.CurrentBid and activeAuction.HighBidderAlias ~= "Opening Reserve" then
		DataProfileService.Notify(player, "Bid must exceed current bid (cap: " .. FormatUtil.Cash(activeAuction.MaxBid) .. ")!", "Warning", 2.5)
		return false
	end
	if prof.Coins < finalBid then
		DataProfileService.Notify(player, "Not enough cash! Need " .. FormatUtil.Cash(finalBid), "Warning", 2.5)
		return false
	end

	-- Refund previous human high bidder if any
	refundHumanBidder(activeAuction, "You were outbid on the Black Market! Cash refunded.")

	-- Escrow new bid
	prof.Coins -= finalBid
	activeAuction.CurrentBid = finalBid
	activeAuction.HighBidderUserId = player.UserId
	activeAuction.HighBidderAlias = "Anon Bidder #" .. tostring((math.abs(player.UserId) % 899) + 100)

	DataProfileService.Notify(player, "Bid placed: " .. FormatUtil.Cash(finalBid) .. "!", "Success", 2.5)
	DataProfileService.SyncClient(player)
	BlackMarketService.UpdateWorldBoards()
	BlackMarketService.BroadcastMarketState()
	return true
end

local function settleAuction(lot: AuctionLot)
	local seller = Players:GetPlayerByUserId(lot.SellerUserId)
	local sellerProf = DataProfileService.GetProfileByUserId(lot.SellerUserId)
	local def = RelicConfig.ById[lot.Item.RelicId]
	local relicName = def and def.Name or "Relic"
	local now = os.time()

	itemCooldowns[lot.Item.Uid] = now + GameConfig.BlackMarket.PairCooldownSeconds

	if lot.HighBidderAlias == "Opening Reserve" then
		-- Unsold (only possible if reserve > AI max & no players bid): return to seller!
		if sellerProf then
			table.insert(sellerProf.Inventory, lot.Item)
			if seller then
				DataProfileService.Notify(seller, "Auction ended with no bids — " .. relicName .. " returned to Inventory.", "Info", 4)
				DataProfileService.SyncClient(seller)
			end
		else
			warn(string.format("[BlackMarket] Seller %d disconnected before unsold lot %s (%s) could be returned", lot.SellerUserId, lot.LotId, relicName))
		end
	else
		local gross = lot.CurrentBid
		local taxRate = GameConfig.GetAuctionTaxRate(gross)
		local tax = math.floor(gross * taxRate)
		local net = gross - tax

		if sellerProf then
			sellerProf.Coins += net
			sellerProf.TotalEarned += net
			if seller then
				CurrencyAnalytics.LogSource(seller, "Coins", net, sellerProf.Coins, Enum.AnalyticsEconomyTransactionType.Shop.Name, "AuctionSaleNet")
				DataProfileService.Notify(seller, string.format("AUCTION SOLD! %s sold for %s (-%d%% tax = +%s)!", relicName, FormatUtil.Cash(gross), math.floor(taxRate * 100), FormatUtil.Cash(net)), "Success", 5)
				DataProfileService.SyncClient(seller)
			end
		end

		if lot.HighBidderUserId ~= 0 then
			pairCooldowns[lot.SellerUserId .. "_" .. lot.HighBidderUserId] = now + GameConfig.BlackMarket.PairCooldownSeconds
			local buyer = Players:GetPlayerByUserId(lot.HighBidderUserId)
			local buyerProf = DataProfileService.GetProfileByUserId(lot.HighBidderUserId)
			if buyerProf then
				table.insert(buyerProf.Inventory, lot.Item)
				if buyer then
					CarryAndHatchService.UnlockIndexEntry(buyer, lot.Item.RelicId, lot.Item.Mutations)
					CurrencyAnalytics.LogSink(buyer, "Coins", gross, buyerProf.Coins, Enum.AnalyticsEconomyTransactionType.Shop.Name, "AuctionPurchase")
					DataProfileService.Notify(buyer, "AUCTION WON! " .. relicName .. " added to your Inventory!", "Success", 5)
					DataProfileService.SyncClient(buyer)
				end
			end
		end
	end
end

function BlackMarketService.Start()
	BlackMarketService.RefreshHotList()

	local rf = RS.Remotes:WaitForChild("GetMarketSnapshot") :: RemoteFunction
	rf.OnServerInvoke = function()
		return BlackMarketService.GetSnapshot()
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "BlackMarketPrompt" then
			local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
			if vfx then vfx:FireClient(player, "OpenPanel", "BlackMarket") end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		if activeAuction and activeAuction.SellerUserId == player.UserId and activeAuction.HighBidderAlias == "Opening Reserve" then
			local prof = DataProfileService.GetProfile(player)
			if prof then
				table.insert(prof.Inventory, activeAuction.Item)
			end
			activeAuction = nil
			BlackMarketService.UpdateWorldBoards()
			BlackMarketService.BroadcastMarketState()
		end
	end)

	-- Auction & Hot List Tick Loop
	task.spawn(function()
		while true do
			task.wait(1)
			local nowUnix = os.time()
			local nowServer = workspace:GetServerTimeNow()

			if nowUnix >= hotListRefreshAt then
				BlackMarketService.RefreshHotList()
			end

			if activeAuction then
				local lot = activeAuction
				-- Smart AI Floor Bidder steps in smoothly up to AITargetPrice!
				if nowServer >= lot.NextAIBidAt and nowServer < lot.EndsAt - 3 then
					lot.NextAIBidAt = nowServer + math.random(7, 13)
					local nextBid = lot.HighBidderAlias == "Opening Reserve" and lot.CurrentBid or math.floor(lot.CurrentBid * 1.09 + 1)
					if nextBid <= lot.AITargetPrice and (lot.HighBidderUserId ~= 0 or lot.HighBidderAlias == "Opening Reserve") then
						-- Refund previous human bidder if AI outbids them
						refundHumanBidder(lot, "An anonymous Black Market broker outbid you! Cash refunded.")
						lot.CurrentBid = nextBid
						lot.HighBidderUserId = 0
						lot.HighBidderAlias = AI_ALIASES[math.random(1, #AI_ALIASES)]
						BlackMarketService.UpdateWorldBoards()
						BlackMarketService.BroadcastMarketState()
					end
				end

				-- Check Auction Completion
				if nowServer >= lot.EndsAt then
					activeAuction = nil
					settleAuction(lot)
					BlackMarketService.UpdateWorldBoards()
					BlackMarketService.BroadcastMarketState()
				end
			end
		end
	end)
end

return BlackMarketService
