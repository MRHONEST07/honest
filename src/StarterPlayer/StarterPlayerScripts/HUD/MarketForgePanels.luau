--!strict
-- Black Market (Deterministic Hot Demand & Instant Sell) & Abyss Fusion Forge (3-to-1) Modal Panels

local RS = game:GetService("ReplicatedStorage")
local RelicConfig = require(RS:WaitForChild("Config"):WaitForChild("RelicConfig"))
local GameConfig = require(RS.Config:WaitForChild("GameConfig"))
local FormatUtil = require(RS:WaitForChild("Shared"):WaitForChild("FormatUtil"))
local UIKit = require(script.Parent.UIKit)

local C = UIKit.Colors
local MarketForgePanels = {}

function MarketForgePanels.RenderBlackMarket(ctx: any)
	ctx.ModalTitleLbl.Text = "NEON BLACK MARKET - HOT DEMAND & INSTANT SELL"
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local marketState = ctx.MarketState
	local state = ctx.State

	-- Section A: 15-Minute Hot Demand Board
	local hotCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 92, C.GOLD)
	local rem = marketState.RefreshAt and math.max(0, marketState.RefreshAt - os.time()) or (marketState.RefreshRemaining or 0)
	UIKit.MakeLabel(hotCard, string.format("15-MIN HOT DEMAND (Refreshes in %s)", FormatUtil.Time(rem)), UDim2.new(0.96, 0, 0.34, 0), UDim2.new(0.02, 0, 0.06, 0), C.GOLD, {AlignLeft = true, ZIndex = 13})

	local hotTexts = {}
	for _, h in (marketState.HotList or {}) do
		table.insert(hotTexts, string.format("%s: %.1fx", h.Label, h.Multiplier))
	end
	UIKit.MakeLabel(hotCard, #hotTexts > 0 and table.concat(hotTexts, "   |   ") or "Loading market trends...", UDim2.new(0.96, 0, 0.48, 0), UDim2.new(0.02, 0, 0.46, 0), C.WHITE, {AlignLeft = true, ZIndex = 13})

	-- Section B: Player Inventory (Instant Sell / Vault Lock)
	local invHeader = UIKit.MakeLabel(ctx.ModalBody, "YOUR INVENTORY RELICS (Pick up from pedestals to instant-sell or Vault-Lock for Rebirth):", UDim2.new(0.98, 0, 0, 26), UDim2.new(), C.CYAN, {AlignLeft = true, ZIndex = 12})
	invHeader.LayoutOrder = nextOrder()

	local inv = state.Inventory or {}
	if #inv == 0 then
		local empty = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 56)
		UIKit.MakeLabel(empty, "Inventory empty! De-rust relics or pick one up from a pedestal to instant-sell.", UDim2.new(0.94, 0, 0.7, 0), UDim2.new(0.03, 0, 0.15, 0), Color3.fromRGB(175, 185, 210), {Bold = false, ZIndex = 13})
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
		local sellPrice = math.floor(baseVal * hotMult + 0.5)

		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 68, rCol)
		UIKit.MakeLabel(row, string.format("%s (%s) %s %s", def.Name, def.Rarity, FormatUtil.FormatMutations(item.Mutations), item.Locked and "[LOCKED]" or ""), UDim2.new(0.52, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), rCol, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, string.format("Series: %s  |  Instant Payout: %s (%.1fx)", def.Series, FormatUtil.Cash(sellPrice), hotMult), UDim2.new(0.52, 0, 0.38, 0), UDim2.new(0.02, 0, 0.56, 0), C.WHITE, {AlignLeft = true, Bold = false, ZIndex = 13})

		local lockBtn = UIKit.MakeButton(row, item.Locked and "UNLOCK" or "LOCK", UDim2.new(0.18, 0, 0.66, 0), UDim2.new(0.56, 0, 0.17, 0), item.Locked and C.GOLD or C.MUTED, item.Locked and C.PURE_WHITE or C.WHITE, nil, 13)
		lockBtn.MouseButton1Click:Connect(function()
			ctx.ShopAction:FireServer("ToggleLock", item.Uid)
		end)

		local sellBtn = UIKit.MakeButton(row, "SELL " .. FormatUtil.Cash(sellPrice), UDim2.new(0.22, 0, 0.66, 0), UDim2.new(0.76, 0, 0.17, 0), C.EMERALD, C.PURE_WHITE, nil, 13)
		sellBtn.MouseButton1Click:Connect(function()
			ctx.ShopAction:FireServer("InstantSell", item.Uid)
		end)
	end
end

function MarketForgePanels.RenderForge(ctx: any)
	ctx.ModalTitleLbl.Text = "ABYSS FUSION FORGE - 3-TO-1 SYNTHESIS"
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local state = ctx.State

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
		{In = "Mythic", Out = "Secret (15%) / High Mythic"},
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
end

return MarketForgePanels
