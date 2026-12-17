--!strict
-- Black Market / Anonymous Auction & Abyss Fusion Forge Modal Panels

local RS = game:GetService("ReplicatedStorage")
local RelicConfig = require(RS:WaitForChild("Config"):WaitForChild("RelicConfig"))
local GameConfig = require(RS.Config:WaitForChild("GameConfig"))
local FormatUtil = require(RS:WaitForChild("Shared"):WaitForChild("FormatUtil"))
local UIKit = require(script.Parent.UIKit)

local C = UIKit.Colors
local MarketForgePanels = {}

function MarketForgePanels.RenderBlackMarket(ctx: any)
	ctx.ModalTitleLbl.Text = "NEON BLACK MARKET  &  ANONYMOUS AUCTION"
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local marketState = ctx.MarketState
	local state = ctx.State

	-- Section A: 15-Minute Hot Demand Board
	local hotCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 92, C.GOLD)
	UIKit.MakeLabel(hotCard, string.format("15-MIN HOT DEMAND (Refreshes in %s)%s", FormatUtil.Time(marketState.RefreshRemaining or 0), marketState.Frenzy2x and "  •  2x FRENZY ACTIVE!" or ""), UDim2.new(0.96, 0, 0.34, 0), UDim2.new(0.02, 0, 0.06, 0), C.GOLD, {AlignLeft = true, ZIndex = 13})

	local hotTexts = {}
	for _, h in (marketState.HotList or {}) do
		table.insert(hotTexts, string.format("%s: %.1fx", h.Label, h.Multiplier))
	end
	UIKit.MakeLabel(hotCard, #hotTexts > 0 and table.concat(hotTexts, "   |   ") or "Loading market trends...", UDim2.new(0.96, 0, 0.48, 0), UDim2.new(0.02, 0, 0.46, 0), C.WHITE, {AlignLeft = true, ZIndex = 13})

	-- Section B: Live 60s Anonymous Auction House (with AI Floor Bidder)
	local aucCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 104, C.MAGENTA)
	local auc = marketState.Auction
	if auc then
		UIKit.MakeLabel(aucCard, string.format("LIVE AUCTION (%ds): %s (%s) %s", math.ceil(auc.Remaining or 0), auc.RelicName, auc.Rarity, FormatUtil.FormatMutations(auc.Mutations)), UDim2.new(0.70, 0, 0.40, 0), UDim2.new(0.02, 0, 0.08, 0), C.MAGENTA, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(aucCard, string.format("Current Bid: %s  |  Leader: %s  |  Cap: %s (5-12%% tax)", FormatUtil.Cash(auc.CurrentBid), auc.HighBidderAlias, FormatUtil.Cash(auc.MaxBid)), UDim2.new(0.70, 0, 0.40, 0), UDim2.new(0.02, 0, 0.52, 0), C.WHITE, {AlignLeft = true, Bold = false, ZIndex = 13})

		local nextBid = auc.HighBidderAlias == "Opening Reserve" and auc.CurrentBid or math.floor(auc.CurrentBid * 1.08 + 1)
		local bidBtn = UIKit.MakeButton(aucCard, "BID " .. FormatUtil.Cash(math.min(nextBid, auc.MaxBid)), UDim2.new(0.24, 0, 0.64, 0), UDim2.new(0.74, 0, 0.18, 0), C.GOLD, C.PURE_WHITE, nil, 13)
		bidBtn.MouseButton1Click:Connect(function()
			ctx.ShopAction:FireServer("PlaceBid", math.min(nextBid, auc.MaxBid))
		end)
	else
		UIKit.MakeLabel(aucCard, "ANONYMOUS AUCTION HOUSE — OPEN FOR LISTINGS!", UDim2.new(0.96, 0, 0.42, 0), UDim2.new(0.02, 0, 0.12, 0), C.MAGENTA, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(aucCard, "List any Epic+ relic from your Inventory below for a 60s auction! Smart AI Floor Brokers guarantee fair liquidity (85%-115%).", UDim2.new(0.96, 0, 0.40, 0), UDim2.new(0.02, 0, 0.54, 0), C.WHITE, {AlignLeft = true, Bold = false, ZIndex = 13})
	end

	-- Section C: Player Inventory (Instant Sell / List Auction / Vault Lock)
	local invHeader = UIKit.MakeLabel(ctx.ModalBody, "YOUR INVENTORY RELICS (Pick up from pedestals to sell, auction, or Vault-Lock for Rebirth):", UDim2.new(0.98, 0, 0, 26), UDim2.new(), C.CYAN, {AlignLeft = true, ZIndex = 12})
	invHeader.LayoutOrder = nextOrder()

	local inv = state.Inventory or {}
	if #inv == 0 then
		local empty = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 56)
		UIKit.MakeLabel(empty, "Inventory empty! De-rust relics or pick one up from a pedestal to sell/auction.", UDim2.new(0.94, 0, 0.7, 0), UDim2.new(0.03, 0, 0.15, 0), Color3.fromRGB(175, 185, 210), {Bold = false, ZIndex = 13})
		return
	end

	for _, item in inv do
		local def = RelicConfig.ById[item.RelicId]
		if not def then continue end
		local rCol = GameConfig.RarityColors[def.Rarity] or C.CYAN
		local baseVal = FormatUtil.GetRelicMarketValue(item.RelicId, item.Mutations)
		local hotMult = 1.0
		for _, h in (marketState.HotList or {}) do
			if h.Kind == "Series" and h.Key == def.Series then hotMult = math.max(hotMult, h.Multiplier) end
			if h.Kind == "Mutation" then
				for _, m in (item.Mutations or {}) do
					if m == h.Key then hotMult = math.max(hotMult, h.Multiplier) end
				end
			end
		end
		if marketState.Frenzy2x then hotMult *= 2.0 end
		local sellPrice = math.floor(baseVal * hotMult + 0.5)

		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 68, rCol)
		UIKit.MakeLabel(row, string.format("%s (%s) %s %s", def.Name, def.Rarity, FormatUtil.FormatMutations(item.Mutations), item.Locked and "[LOCKED]" or ""), UDim2.new(0.50, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), rCol, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, string.format("Series: %s  |  Instant Payout: %s (%.1fx)", def.Series, FormatUtil.Cash(sellPrice), hotMult), UDim2.new(0.50, 0, 0.38, 0), UDim2.new(0.02, 0, 0.56, 0), C.WHITE, {AlignLeft = true, Bold = false, ZIndex = 13})

		local lockBtn = UIKit.MakeButton(row, item.Locked and "UNLOCK" or "LOCK", UDim2.new(0.12, 0, 0.66, 0), UDim2.new(0.53, 0, 0.17, 0), item.Locked and C.GOLD or C.MUTED, item.Locked and C.PURE_WHITE or C.WHITE, nil, 13)
		lockBtn.MouseButton1Click:Connect(function()
			ctx.ShopAction:FireServer("ToggleLock", item.Uid)
		end)

		local sellBtn = UIKit.MakeButton(row, "SELL " .. FormatUtil.Cash(sellPrice), UDim2.new(0.16, 0, 0.66, 0), UDim2.new(0.66, 0, 0.17, 0), C.EMERALD, C.PURE_WHITE, nil, 13)
		sellBtn.MouseButton1Click:Connect(function()
			ctx.ShopAction:FireServer("InstantSell", item.Uid)
		end)

		local isAucEligible = (GameConfig.RarityRank[def.Rarity] or 1) >= GameConfig.BlackMarket.MinAuctionRarityRank
		local aucBtn = UIKit.MakeButton(row, isAucEligible and "AUCTION" or "EPIC+", UDim2.new(0.15, 0, 0.66, 0), UDim2.new(0.83, 0, 0.17, 0), isAucEligible and C.MAGENTA or C.MUTED, isAucEligible and C.PURE_WHITE or C.WHITE, nil, 13)
		if isAucEligible then
			aucBtn.MouseButton1Click:Connect(function()
				ctx.ShopAction:FireServer("ListAuction", item.Uid)
			end)
		end
	end
end

function MarketForgePanels.RenderForge(ctx: any)
	ctx.ModalTitleLbl.Text = "ABYSS FUSION FORGE  —  3-TO-1 SYNTHESIS & 10-PITY"
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local state = ctx.State

	local pity = state.FusionPity or 0
	local pCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 84, C.MAGENTA)
	UIKit.MakeLabel(pCard, string.format("HIGH-MUTATION PITY PROGRESS:  %d / 10  (10th Fusion GUARANTEES Dark Matter / Glitch / Cosmic!)", pity), UDim2.new(0.96, 0, 0.40, 0), UDim2.new(0.02, 0, 0.08, 0), C.MAGENTA, {AlignLeft = true, ZIndex = 13})

	local barBg = Instance.new("Frame")
	barBg.Size = UDim2.new(0.96, 0, 0.28, 0)
	barBg.Position = UDim2.new(0.02, 0, 0.58, 0)
	barBg.BackgroundColor3 = C.DARK_BG
	barBg.ZIndex = 13
	barBg.Parent = pCard
	UIKit.StyleCard(barBg, C.MAGENTA, 8)
	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(math.clamp(pity / 10, 0.03, 1), 1)
	barFill.BackgroundColor3 = C.MAGENTA
	barFill.ZIndex = 14
	barFill.Parent = barBg
	UIKit.StyleCard(barFill, nil, 8)

	local counts: {[string]: number} = {Common = 0, Rare = 0, Epic = 0, Legendary = 0, Mythic = 0}
	for _, item in (state.Inventory or {}) do
		if not item.Locked then
			local def = RelicConfig.ById[item.RelicId]
			if def and counts[def.Rarity] ~= nil then
				counts[def.Rarity] += 1
			end
		end
	end

	local pairsList = {
		{In = "Common", Out = "Rare"},
		{In = "Rare", Out = "Epic"},
		{In = "Epic", Out = "Legendary"},
		{In = "Legendary", Out = "Mythic"},
		{In = "Mythic", Out = "Secret (35% on Pity) / High Mythic"},
	}
	for _, pr in pairsList do
		local have = counts[pr.In] or 0
		local ready = have >= 3
		local rCol = GameConfig.RarityColors[pr.In] or C.CYAN
		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 66, ready and C.EMERALD or rCol)
		UIKit.MakeLabel(row, string.format("Fuse 3x %s  ->  1x %s", pr.In, pr.Out), UDim2.new(0.68, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), rCol, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, string.format("Unlocked in Inventory: %d / 3", have), UDim2.new(0.68, 0, 0.38, 0), UDim2.new(0.02, 0, 0.56, 0), C.WHITE, {AlignLeft = true, Bold = false, ZIndex = 13})

		local fBtn = UIKit.MakeButton(row, ready and "FUSE 3 -> 1" or "NEED 3", UDim2.new(0.24, 0, 0.66, 0), UDim2.new(0.74, 0, 0.17, 0), ready and C.MAGENTA or C.MUTED, ready and C.PURE_WHITE or C.WHITE, nil, 13)
		if ready then
			fBtn.MouseButton1Click:Connect(function()
				ctx.ShopAction:FireServer("FuseRelics", pr.In)
			end)
		end
	end

	-- Abyss Scrap Craft (250 Scrap -> Guaranteed Mutated Relic)
	local scRow = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 74, C.GOLD)
	local sHave = state.Scrap or 0
	local sCost = GameConfig.Fusion.ScrapCraftCost
	UIKit.MakeLabel(scRow, "ABYSS SCRAP SYNTHESIS (Guaranteed Mutated Rare / Epic / Legendary!)", UDim2.new(0.68, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), C.GOLD, {AlignLeft = true, ZIndex = 13})
	UIKit.MakeLabel(scRow, string.format("Your Abyss Scrap: %d  |  Cost: %d Scrap (Earn 25%% Scrap on any Raid/Boss drop!)", sHave, sCost), UDim2.new(0.68, 0, 0.40, 0), UDim2.new(0.02, 0, 0.54, 0), C.WHITE, {AlignLeft = true, Bold = false, ZIndex = 13})
	local sBtn = UIKit.MakeButton(scRow, "CRAFT (" .. sCost .. ")", UDim2.new(0.24, 0, 0.66, 0), UDim2.new(0.74, 0, 0.17, 0), sHave >= sCost and C.GOLD or C.MUTED, sHave >= sCost and C.PURE_WHITE or C.WHITE, nil, 13)
	sBtn.MouseButton1Click:Connect(function()
		ctx.ShopAction:FireServer("ScrapCraft")
	end)
end

return MarketForgePanels
