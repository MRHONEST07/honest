--!strict
-- Consolidated HUD Modal Panels (Black Market, Fusion Forge, Upgrades, Index, Rebirth, Rewards, Robux Shop)

local RS = game:GetService("ReplicatedStorage")
local RelicConfig = require(RS:WaitForChild("Config"):WaitForChild("RelicConfig"))
local UpgradeConfig = require(RS.Config:WaitForChild("UpgradeConfig"))
local GameConfig = require(RS.Config:WaitForChild("GameConfig"))
local FormatUtil = require(RS:WaitForChild("Shared"):WaitForChild("FormatUtil"))
local UIKit = require(script.Parent.UIKit)

local C = UIKit.Colors
local Panels = {}

local function canFireAction(ctx: any, key: string, cd: number?): boolean
	if typeof(ctx.CanFireAction) == "function" then
		return ctx.CanFireAction(key, cd)
	end
	return true
end

local function hasRequiredRarity(state: any, reqRank: number): boolean
	for _, pData in (state.Pedestals or {}) do
		if typeof(pData) == "table" and typeof(pData.Item) == "table" then
			local d = RelicConfig.ById[pData.Item.RelicId]
			if d and (GameConfig.RarityRank[d.Rarity] or 0) >= reqRank then
				return true
			end
		end
	end
	for _, item in (state.Inventory or {}) do
		if typeof(item) == "table" then
			local d = RelicConfig.ById[item.RelicId]
			if d and (GameConfig.RarityRank[d.Rarity] or 0) >= reqRank then
				return true
			end
		end
	end
	return false
end

function Panels.RenderBlackMarket(ctx: any)
	ctx.ModalTitleLbl.Text = "NEON BLACK MARKET - HOT DEMAND & INSTANT SELL"
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local marketState = ctx.MarketState or {}
	local state = ctx.State or {}
	local isCarryingStolen = (ctx.IsCarryingStolen == true)

	local hotCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 92, C.GOLD)
	local rem: number
	if typeof(marketState.RefreshRemaining) == "number" and typeof(ctx.MarketReceivedAt) == "number" then
		rem = math.max(0, marketState.RefreshRemaining - (os.clock() - ctx.MarketReceivedAt))
	elseif typeof(marketState.RefreshAt) == "number" then
		rem = math.max(0, marketState.RefreshAt - workspace:GetServerTimeNow())
	else
		rem = math.max(0, tonumber(marketState.RefreshRemaining) or 0)
	end
	local smugglerSellMult = tonumber(ctx.SmugglerSellMult) or tonumber(marketState.SmugglerSellMult) or 1.0
	local globalCashMult = tonumber(ctx.GlobalCashMult) or tonumber(marketState.GlobalCashMult) or 1.0
	local streetCut = math.max(0, tonumber(ctx.StreetCut) or 0)
	local hasDoubleCash = state.OwnedPasses and state.OwnedPasses.DoubleCash == true
	local hasVIP = state.OwnedPasses and state.OwnedPasses.VIP == true
	local passMult = FormatUtil.GetPassCashMultiplier(hasDoubleCash, hasVIP)
	local hotHeader = string.format("15-MIN HOT DEMAND (Refreshes in %s)", FormatUtil.Time(rem))
	if smugglerSellMult > 1.01 then
		hotHeader ..= string.format("  |  ★ SMUGGLER: %.1fx SELL!", smugglerSellMult)
	end
	if globalCashMult > 1.01 then
		hotHeader ..= "  |  ★ GLOBAL 2x CASH!"
	end
	if passMult > 1.01 then
		hotHeader ..= string.format("  |  PASS x%.1f", passMult)
	end
	if streetCut > 0 then
		hotHeader ..= string.format("  |  +%d%% BM CUT", math.floor(streetCut * 100 + 0.5))
	end
	UIKit.MakeLabel(hotCard, hotHeader, UDim2.new(0.96, 0, 0.34, 0), UDim2.new(0.02, 0, 0.06, 0), C.GOLD, {AlignLeft = true, Wrapped = true, ZIndex = 13, MinTextSize = 8, MaxTextSize = 15})

	local hotTexts = {}
	for _, h in (marketState.HotList or {}) do
		if typeof(h) == "table" and h.Label and tonumber(h.Multiplier) then
			table.insert(hotTexts, string.format("%s: %.1fx", tostring(h.Label), tonumber(h.Multiplier) :: number))
		end
	end
	UIKit.MakeLabel(hotCard, #hotTexts > 0 and table.concat(hotTexts, "   |   ") or "Loading market trends...", UDim2.new(0.96, 0, 0.48, 0), UDim2.new(0.02, 0, 0.46, 0), C.WHITE, {AlignLeft = true, Wrapped = true, ZIndex = 13})

	local invHeaderText = isCarryingStolen
		and "HEIST LOCK: Deliver or drop stolen loot before selling at the Black Market!"
		or "YOUR INVENTORY RELICS (Pick up from pedestals to instant-sell or Vault-Lock for Rebirth):"
	local invHeader = UIKit.MakeLabel(ctx.ModalBody, invHeaderText, UDim2.new(0.98, 0, 0, 26), UDim2.new(), isCarryingStolen and C.CRIMSON or C.CYAN, {AlignLeft = true, Wrapped = true, ZIndex = 12})
	invHeader.LayoutOrder = nextOrder()

	local inv = state.Inventory or {}
	if #inv == 0 then
		local empty = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 56)
		UIKit.MakeLabel(empty, "Inventory empty! De-rust relics or pick one up from a pedestal to instant-sell.", UDim2.new(0.94, 0, 0.7, 0), UDim2.new(0.03, 0, 0.15, 0), C.TEXT_MUTED, {Bold = false, Wrapped = true, ZIndex = 13})
		return
	end

	for _, item in inv do
		if typeof(item) ~= "table" then continue end
		local def = RelicConfig.ById[item.RelicId]
		if not def then continue end
		local rCol = GameConfig.RarityColors[def.Rarity] or C.CYAN
		local baseVal = FormatUtil.GetRelicMarketValue(item.RelicId, item.Mutations)
		local hotMult = 1.0
		for _, h in (marketState.HotList or {}) do
			if typeof(h) ~= "table" or not tonumber(h.Multiplier) then continue end
			local hMult = tonumber(h.Multiplier) :: number
			if h.Kind == "Series" and h.Key == def.Series then hotMult = math.max(hotMult, hMult) end
			if h.Kind == "Mutation" then
				for _, m in (item.Mutations or {}) do
					if m == h.Key then hotMult = math.max(hotMult, hMult) end
				end
			end
		end
		local baseTotalMult = hotMult * smugglerSellMult * globalCashMult * passMult
		local priceBeforeCut = math.floor(baseVal * baseTotalMult + 0.5)
		local sellPrice = math.floor(priceBeforeCut * (1 + streetCut) + 0.5)
		local displayMult = baseTotalMult * (1 + streetCut)

		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 68, rCol)
		UIKit.MakeLabel(row, string.format("%s (%s) %s %s", def.Name, def.Rarity, FormatUtil.FormatMutations(item.Mutations), item.Locked and "[LOCKED]" or ""), UDim2.new(0.52, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), rCol, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, string.format("Series: %s  |  Instant Payout: %s (%.1fx)", def.Series, FormatUtil.Cash(sellPrice), displayMult), UDim2.new(0.52, 0, 0.38, 0), UDim2.new(0.02, 0, 0.56, 0), C.WHITE, {AlignLeft = true, Bold = false, ZIndex = 13})

		local lockBtn = UIKit.MakeButton(row, item.Locked and "UNLOCK" or "LOCK", UDim2.new(0.18, 0, 0.66, 0), UDim2.new(0.56, 0, 0.17, 0), item.Locked and C.GOLD or C.SURFACE_ALT, item.Locked and C.TEXT_DARK or C.WHITE, item.Locked and C.GOLD or C.OUTLINE, 13)
		lockBtn.MouseButton1Click:Connect(function()
			if not canFireAction(ctx, "ToggleLock:" .. tostring(item.Uid)) then return end
			ctx.ShopAction:FireServer("ToggleLock", item.Uid)
		end)

		local canSell = (not item.Locked) and (not isCarryingStolen)
		local sellText = isCarryingStolen and "HEIST LOCK" or (item.Locked and "VAULT LOCKED" or ("SELL " .. FormatUtil.Cash(sellPrice)))
		local sellBg = canSell and C.EMERALD or C.MUTED
		local sellFg = canSell and C.TEXT_DARK or C.TEXT_MUTED
		local sellStroke = canSell and C.EMERALD or C.OUTLINE
		local sellBtn = UIKit.MakeButton(row, sellText, UDim2.new(0.22, 0, 0.66, 0), UDim2.new(0.76, 0, 0.17, 0), sellBg, sellFg, sellStroke, 13)
		if canSell then
			sellBtn.MouseButton1Click:Connect(function()
				if not canFireAction(ctx, "InstantSell:" .. tostring(item.Uid)) then return end
				ctx.ShopAction:FireServer("InstantSell", item.Uid)
			end)
		end
	end
end

function Panels.RenderForge(ctx: any)
	local reqCount = (GameConfig.Fusion and GameConfig.Fusion.RequiredCount) or 3
	local secretPct = math.floor(((GameConfig.Fusion and GameConfig.Fusion.MythicSecretChance) or 0.15) * 100 + 0.5)
	ctx.ModalTitleLbl.Text = string.format("ABYSS FUSION FORGE - %d-TO-1 SYNTHESIS", reqCount)
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local state = ctx.State or {}

	local byRarity: {[string]: {any}} = {Common = {}, Rare = {}, Epic = {}, Legendary = {}, Mythic = {}}
	local unlockedByUid: {[string]: string} = {}
	for _, item in (state.Inventory or {}) do
		if typeof(item) == "table" and not item.Locked and typeof(item.Uid) == "string" then
			local def = RelicConfig.ById[item.RelicId]
			if def and byRarity[def.Rarity] ~= nil then
				table.insert(byRarity[def.Rarity], {
					Item = item,
					Def = def,
					Val = FormatUtil.GetRelicMarketValue(item.RelicId, item.Mutations),
				})
				unlockedByUid[item.Uid] = def.Rarity
			end
		end
	end
	for _, list in byRarity do
		table.sort(list, function(a, b)
			if a.Val ~= b.Val then return a.Val < b.Val end
			return a.Item.Uid < b.Item.Uid
		end)
	end

	local pickRarity = (typeof(ctx.ActiveForgePickRarity) == "string" and ctx.ActiveForgePickRarity ~= "") and ctx.ActiveForgePickRarity or nil
	local selectedUids: {string} = {}
	local selectedSet: {[string]: boolean} = {}
	if pickRarity and typeof(ctx.SelectedFuseUids) == "table" then
		for _, uid in ctx.SelectedFuseUids do
			if typeof(uid) == "string" and unlockedByUid[uid] == pickRarity and not selectedSet[uid] and #selectedUids < reqCount then
				selectedSet[uid] = true
				table.insert(selectedUids, uid)
			end
		end
	end

	local pairsList = {
		{In = "Common", Out = "Rare"},
		{In = "Rare", Out = "Epic"},
		{In = "Epic", Out = "Legendary"},
		{In = "Legendary", Out = "Mythic"},
		{In = "Mythic", Out = string.format("Secret (%d%%) / High Mythic", secretPct)},
	}
	for _, pr in pairsList do
		local list = byRarity[pr.In] or {}
		local have = #list
		local ready = have >= reqCount
		local isPicking = (pickRarity == pr.In)
		local rCol = GameConfig.RarityColors[pr.In] or C.CYAN
		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 68, isPicking and C.GOLD or (ready and C.EMERALD or rCol))
		UIKit.MakeLabel(row, string.format("Fuse %dx %s  ->  1x %s", reqCount, pr.In, pr.Out), UDim2.new(0.54, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), rCol, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, string.format("Unlocked: %d / %d  (Auto picks lowest value)", have, reqCount), UDim2.new(0.54, 0, 0.38, 0), UDim2.new(0.02, 0, 0.56, 0), C.WHITE, {AlignLeft = true, Bold = false, ZIndex = 13})

		local pickBtn = UIKit.MakeButton(
			row,
			isPicking and "HIDE PICK" or string.format("PICK %d", reqCount),
			UDim2.new(0.18, 0, 0.66, 0),
			UDim2.new(0.58, 0, 0.17, 0),
			isPicking and C.GOLD or (ready and C.SURFACE_ALT or C.MUTED),
			isPicking and C.TEXT_DARK or (ready and C.WHITE or C.TEXT_MUTED),
			isPicking and C.GOLD or (ready and C.CYAN or C.OUTLINE),
			13
		)
		if ready then
			pickBtn.MouseButton1Click:Connect(function()
				if ctx.SetForgePickRarity then
					ctx.SetForgePickRarity(isPicking and nil or pr.In)
				end
				ctx.RenderActiveModal()
			end)
		end

		local fBtn = UIKit.MakeButton(
			row,
			ready and string.format("AUTO %d->1", reqCount) or string.format("NEED %d", reqCount),
			UDim2.new(0.20, 0, 0.66, 0),
			UDim2.new(0.78, 0, 0.17, 0),
			ready and C.MAGENTA or C.MUTED,
			ready and C.PURE_WHITE or C.TEXT_MUTED,
			ready and C.MAGENTA or C.OUTLINE,
			13
		)
		if ready then
			fBtn.MouseButton1Click:Connect(function()
				if not canFireAction(ctx, "FuseRelics:" .. pr.In) then return end
				ctx.ShopAction:FireServer("FuseRelics", pr.In, "")
			end)
		end

		if isPicking and ready then
			local hdr = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 44, C.GOLD)
			UIKit.MakeLabel(
				hdr,
				string.format("SELECT %d %s RELICS (%d / %d SELECTED)", reqCount, string.upper(pr.In), #selectedUids, reqCount),
				UDim2.new(0.62, 0, 0.78, 0),
				UDim2.new(0.02, 0, 0.11, 0),
				C.GOLD,
				{AlignLeft = true, ZIndex = 13, MinTextSize = 8, MaxTextSize = 14}
			)
			local selReady = (#selectedUids == reqCount)
			local confirmBtn = UIKit.MakeButton(
				hdr,
				selReady and "FUSE SELECTED" or string.format("PICK %d MORE", reqCount - #selectedUids),
				UDim2.new(0.32, 0, 0.74, 0),
				UDim2.new(0.66, 0, 0.13, 0),
				selReady and C.EMERALD or C.MUTED,
				selReady and C.TEXT_DARK or C.TEXT_MUTED,
				selReady and C.EMERALD or C.OUTLINE,
				13
			)
			if selReady then
				confirmBtn.MouseButton1Click:Connect(function()
					if not canFireAction(ctx, "FuseRelicsSel:" .. pr.In) then return end
					local uidCsv = table.concat(selectedUids, ",")
					if #uidCsv <= 200 then
						ctx.ShopAction:FireServer("FuseRelics", pr.In, uidCsv)
						if ctx.SetForgePickRarity then
							ctx.SetForgePickRarity(nil)
						end
					end
				end)
			end

			for _, entry in list do
				local it = entry.Item
				local def = entry.Def
				local isSel = selectedSet[it.Uid] == true
				local pickRow = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 48, isSel and C.EMERALD or C.OUTLINE)
				UIKit.MakeLabel(
					pickRow,
					string.format("%s %s  ·  %s", def.Name, FormatUtil.FormatMutations(it.Mutations), FormatUtil.Cash(entry.Val)),
					UDim2.new(0.72, 0, 0.78, 0),
					UDim2.new(0.02, 0, 0.11, 0),
					isSel and C.EMERALD or C.WHITE,
					{AlignLeft = true, ZIndex = 13, MinTextSize = 8, MaxTextSize = 14}
				)
				local togBtn = UIKit.MakeButton(
					pickRow,
					isSel and "SELECTED ✓" or "SELECT",
					UDim2.new(0.22, 0, 0.74, 0),
					UDim2.new(0.76, 0, 0.13, 0),
					isSel and C.EMERALD or C.SURFACE_ALT,
					isSel and C.TEXT_DARK or C.WHITE,
					isSel and C.EMERALD or C.OUTLINE,
					13
				)
				togBtn.MouseButton1Click:Connect(function()
					if ctx.ToggleFuseUid then
						ctx.ToggleFuseUid(pr.In, it.Uid, reqCount)
					end
					ctx.RenderActiveModal()
				end)
			end
		end
	end
end

function Panels.RenderUpgrades(ctx: any)
	ctx.ModalTitleLbl.Text = "UPGRADES SHOP - 4 CORE TRACKS"
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local state = ctx.State
	local activeCategory = ctx.ActiveUpgradeCategory

	local tabBar = Instance.new("Frame")
	tabBar.LayoutOrder = nextOrder()
	tabBar.Size = UDim2.new(0.98, 0, 0, 38)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 12
	tabBar.Parent = ctx.ModalBody
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.Padding = UDim.new(0.02, 0)
	tl.Parent = tabBar

	for _, cat in UpgradeConfig.Categories do
		local isSel = (cat == activeCategory)
		local tb = UIKit.MakeButton(tabBar, cat:upper(), UDim2.new(0.235, 0, 1, 0), UDim2.new(), isSel and C.CYAN or C.SURFACE_ALT, isSel and C.TEXT_DARK or C.WHITE, isSel and C.CYAN or C.OUTLINE, 13)
		tb.MouseButton1Click:Connect(function()
			ctx.SetUpgradeCategory(cat)
			ctx.RenderActiveModal()
		end)
	end

	if activeCategory == "Mobility" then
		local tmRow = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 56, C.EMERALD)
		local xp = state.SpeedTrainXP or 0
		local req = state.SpeedTrainRequired or 10
		UIKit.MakeLabel(tmRow, string.format("FREE SPEED TREADMILL:  %d / %d XP  -  Jog on your Base or Plaza Treadmill to level up Speed for FREE!", xp, req), UDim2.new(0.96, 0, 0.78, 0), UDim2.new(0.02, 0, 0.11, 0), C.EMERALD, {AlignLeft = true, Wrapped = true, ZIndex = 13})
	end

	for _, upgId in UpgradeConfig.OrderedIds do
		local def = UpgradeConfig.Upgrades[upgId]
		if not def or def.Category ~= activeCategory then continue end
		local lv = (state.Upgrades and state.Upgrades[upgId]) or 0
		local isUnlimited = def.MaxLevel <= 0
		local isMax = (not isUnlimited) and (lv >= def.MaxLevel)
		local cost = UpgradeConfig.GetCost(upgId, lv)
		local canAfford = (not isMax) and ((state.Coins or 0) >= cost)

		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 76, canAfford and C.EMERALD or C.CYAN)
		local lvText = isUnlimited
			and string.format("%s  (Lv.%d | UNLIMITED)", def.Name, lv)
			or string.format("%s  (Lv.%d / %d)", def.Name, lv, def.MaxLevel)
		UIKit.MakeLabel(row, lvText, UDim2.new(0.68, 0, 0.42, 0), UDim2.new(0.02, 0, 0.08, 0), C.CYAN, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, def.Description, UDim2.new(0.68, 0, 0.42, 0), UDim2.new(0.02, 0, 0.52, 0), C.WHITE, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13})

		local btnText = isMax and "MAXED" or ("BUY " .. FormatUtil.Cash(cost))
		local buyBtn = UIKit.MakeButton(row, btnText, UDim2.new(0.26, 0, 0.68, 0), UDim2.new(0.72, 0, 0.16, 0), isMax and C.MUTED or (canAfford and C.EMERALD or C.MUTED), canAfford and C.TEXT_DARK or C.TEXT_MUTED, canAfford and C.EMERALD or C.OUTLINE, 13)
		if canAfford then
			buyBtn.MouseButton1Click:Connect(function()
				if not canFireAction(ctx, "BuyUpgrade:" .. upgId) then return end
				ctx.ShopAction:FireServer("BuyUpgrade", upgId)
			end)
		end
	end
end

local INDEX_FILTER_DEFS = {
	{Id = "All", Label = "ALL"},
	{Id = "Common", Label = "COM"},
	{Id = "Rare", Label = "RARE"},
	{Id = "Epic", Label = "EPIC"},
	{Id = "Legendary", Label = "LEG"},
	{Id = "Mythic", Label = "MYTH"},
	{Id = "Secret", Label = "SEC"},
}

local function formatShortVariantTag(variant: string): string
	if variant == "Standard" then
		return "STD"
	end
	local shortMap: {[string]: string} = {
		Neon = "NEON",
		Giant = "GIANT",
		DarkMatter = "DM",
		Glitch = "GLITCH",
		Cosmic = "COSMIC",
	}
	local tags: {string} = {}
	for mut in string.gmatch(variant, "[^+]+") do
		table.insert(tags, shortMap[mut] or string.upper(mut))
	end
	return table.concat(tags, "+")
end

function Panels.RenderIndex(ctx: any)
	local state = ctx.State
	local unlockedRelics = state.UnlockedRelics or {}
	local milestones = state.CollectionMilestones or {}
	local activeFilter = tostring(ctx.ActiveIndexFilter or "All")

	local progress = FormatUtil.GetCollectionProgress(unlockedRelics, milestones)
	ctx.ModalTitleLbl.Text = string.format(
		"COLLECTION INDEX · %d%% (%d/%d) · +%.2fx CASH",
		progress.Percent,
		progress.UnlockedCombos,
		progress.TargetEntries,
		progress.IncomeBonus
	)
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)

	-- Progress & Milestones Header Card (Galaxy A06 clean dark-matte contrast)
	local msCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 106, progress.Percent >= 100 and C.GOLD or C.CYAN)
	UIKit.MakeLabel(
		msCard,
		string.format("%d/%d SPECIES · %d COMBOS · PERMANENT (SAFE ON RAID & REBIRTH)", progress.UnlockedSpecies, progress.TotalSpecies, progress.UnlockedCombos),
		UDim2.new(0.68, 0, 0.24, 0),
		UDim2.new(0.02, 0, 0.06, 0),
		C.WHITE,
		{AlignLeft = true, Wrapped = true, ZIndex = 13, MinTextSize = 7, MaxTextSize = 15}
	)
	UIKit.MakeLabel(
		msCard,
		string.format("+%.2fx CASH | +%d%% LUCK", progress.IncomeBonus, math.floor(progress.LuckBonus * 100 + 0.5)),
		UDim2.new(0.28, 0, 0.24, 0),
		UDim2.new(0.70, 0, 0.06, 0),
		C.EMERALD,
		{ZIndex = 13, MinTextSize = 7, MaxTextSize = 15}
	)

	local barTrack = Instance.new("Frame")
	barTrack.Size = UDim2.new(0.96, 0, 0, 14)
	barTrack.Position = UDim2.new(0.02, 0, 0.36, 0)
	barTrack.BackgroundColor3 = Color3.fromRGB(28, 34, 52)
	barTrack.BorderSizePixel = 0
	barTrack.ZIndex = 13
	barTrack.Parent = msCard
	Instance.new("UICorner", barTrack).CornerRadius = UDim.new(1, 0)

	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(math.clamp(progress.Percent / 100, 0, 1), 1)
	barFill.BackgroundColor3 = progress.Percent >= 100 and C.GOLD or C.CYAN
	barFill.BorderSizePixel = 0
	barFill.ZIndex = 14
	barFill.Parent = barTrack
	Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

	local msRow = Instance.new("Frame")
	msRow.Size = UDim2.new(0.96, 0, 0, 36)
	msRow.Position = UDim2.new(0.02, 0, 0.58, 0)
	msRow.BackgroundTransparency = 1
	msRow.ZIndex = 13
	msRow.Parent = msCard
	local msLayout = Instance.new("UIListLayout")
	msLayout.FillDirection = Enum.FillDirection.Horizontal
	msLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	msLayout.Padding = UDim.new(0.015, 0)
	msLayout.Parent = msRow

	for _, ms in GameConfig.CollectionIndex.Milestones do
		local done = milestones[ms.Id] == true or progress.Percent >= ms.Percent
		local badge = Instance.new("Frame")
		badge.Size = UDim2.new(0.238, 0, 1, 0)
		badge.BackgroundColor3 = done and (ms.Percent >= 100 and Color3.fromRGB(64, 50, 16) or Color3.fromRGB(16, 48, 34)) or Color3.fromRGB(28, 33, 46)
		badge.ZIndex = 14
		badge.Parent = msRow
		UIKit.StyleCard(badge, done and (ms.Percent >= 100 and C.GOLD or C.EMERALD) or Color3.fromRGB(58, 66, 86), 8)
		local prefix = done and "✓ " or ""
		UIKit.MakeLabel(
			badge,
			string.format("%s%d%% +%.2fx", prefix, ms.Percent, ms.IncomeBonus),
			UDim2.fromScale(0.92, 0.84),
			UDim2.fromScale(0.04, 0.08),
			done and (ms.Percent >= 100 and C.GOLD or C.EMERALD) or Color3.fromRGB(152, 164, 188),
			{ZIndex = 15, MinTextSize = 7, MaxTextSize = 14}
		)
	end

	-- Rarity Filter Bar
	local filterBar = Instance.new("Frame")
	filterBar.LayoutOrder = nextOrder()
	filterBar.Size = UDim2.new(0.98, 0, 0, ctx.IsCompact and 44 or 38)
	filterBar.BackgroundTransparency = 1
	filterBar.ZIndex = 12
	filterBar.Parent = ctx.ModalBody
	local fLayout = Instance.new("UIListLayout")
	fLayout.FillDirection = Enum.FillDirection.Horizontal
	fLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	fLayout.Padding = UDim.new(0.012, 0)
	fLayout.Parent = filterBar

	for _, fDef in INDEX_FILTER_DEFS do
		local isSel = (activeFilter == fDef.Id)
		local fbCol = (fDef.Id == "All") and C.CYAN or (GameConfig.RarityColors[fDef.Id] or C.CYAN)
		local fb = UIKit.MakeButton(
			filterBar,
			fDef.Label,
			UDim2.new(0.132, 0, 1, 0),
			UDim2.new(),
			isSel and fbCol or Color3.fromRGB(32, 38, 56),
			isSel and Color3.fromRGB(12, 16, 28) or Color3.fromRGB(200, 212, 232),
			isSel and fbCol or Color3.fromRGB(62, 72, 98),
			13
		)
		fb.MouseButton1Click:Connect(function()
			if ctx.SetIndexFilter then
				ctx.SetIndexFilter(fDef.Id)
			end
			ctx.RenderActiveModal()
		end)
	end

	-- Group unlocked combos by species RelicId
	local variantsByRelic: {[string]: {string}} = {}
	for comboKey, unlocked in unlockedRelics do
		if unlocked == true and typeof(comboKey) == "string" then
			local rId, variant = FormatUtil.ParseRelicComboKey(comboKey)
			local list = variantsByRelic[rId]
			if not list then
				list = {}
				variantsByRelic[rId] = list
			end
			table.insert(list, variant)
		end
	end
	for _, list in variantsByRelic do
		table.sort(list, function(a, b)
			if a == "Standard" then return true end
			if b == "Standard" then return false end
			return a < b
		end)
	end

	-- 2-Column Relic Card Grid (mobile Galaxy A06 readable)
	local gridHost = Instance.new("Frame")
	gridHost.LayoutOrder = nextOrder()
	gridHost.Size = UDim2.new(0.98, 0, 0, 0)
	gridHost.AutomaticSize = Enum.AutomaticSize.Y
	gridHost.BackgroundTransparency = 1
	gridHost.ZIndex = 12
	gridHost.Parent = ctx.ModalBody

	local grid = Instance.new("UIGridLayout")
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.FillDirectionMaxCells = 2
	grid.CellSize = UDim2.new(0.49, 0, 0, 68)
	grid.CellPadding = UDim2.new(0.02, 0, 0, 6)
	grid.Parent = gridHost

	local cardOrder = 0
	for _, def in RelicConfig.Relics do
		if activeFilter ~= "All" and def.Rarity ~= activeFilter then
			continue
		end
		cardOrder += 1
		local variants = variantsByRelic[def.Id]
		local discovered = (variants ~= nil and #variants > 0) or (state.Index and state.Index[def.Id] == true)
		local rCol = GameConfig.RarityColors[def.Rarity] or C.CYAN

		local card = Instance.new("Frame")
		card.LayoutOrder = cardOrder
		card.BackgroundColor3 = discovered and Color3.fromRGB(22, 27, 42) or Color3.fromRGB(28, 33, 46)
		card.ZIndex = 12
		card.Parent = gridHost
		UIKit.StyleCard(card, discovered and rCol or Color3.fromRGB(52, 58, 76), 10)

		-- Emblem / Silhouette box
		local emblem = Instance.new("Frame")
		emblem.Size = UDim2.new(0, 44, 0, 44)
		emblem.AnchorPoint = Vector2.new(0, 0.5)
		emblem.Position = UDim2.new(0, 8, 0.5, 0)
		emblem.BackgroundColor3 = discovered and def.Color or Color3.fromRGB(16, 19, 28)
		emblem.ZIndex = 13
		emblem.Parent = card
		UIKit.StyleCard(emblem, discovered and rCol or Color3.fromRGB(62, 68, 86), 10)
		UIKit.MakeLabel(
			emblem,
			discovered and string.sub(def.Rarity, 1, 1) or "?",
			UDim2.fromScale(0.9, 0.9),
			UDim2.fromScale(0.05, 0.05),
			discovered and Color3.fromRGB(14, 18, 30) or Color3.fromRGB(86, 94, 118),
			{ZIndex = 14, MinTextSize = 10, MaxTextSize = 24}
		)

		local titleText = discovered and def.Name or "???"
		local subText = discovered
			and string.format("%s · %s · %s/s", def.Rarity, def.Series, FormatUtil.Cash(def.BaseIncome))
			or string.format("%s · %s", def.Rarity, def.Series)
		local varText = ""
		if discovered then
			if variants and #variants > 0 then
				local shortTags: {string} = {}
				for i = 1, math.min(3, #variants) do
					table.insert(shortTags, formatShortVariantTag(variants[i]))
				end
				if #variants > 3 then
					table.insert(shortTags, "+" .. tostring(#variants - 3))
				end
				varText = table.concat(shortTags, " · ")
			else
				varText = "STD"
			end
		else
			varText = "UNCOLLECTED · LOCKED"
		end

		UIKit.MakeLabel(
			card,
			titleText,
			UDim2.new(1, -64, 0, 20),
			UDim2.new(0, 58, 0, 7),
			discovered and rCol or Color3.fromRGB(122, 132, 156),
			{AlignLeft = true, ZIndex = 13, MinTextSize = 8, MaxTextSize = 16}
		)
		UIKit.MakeLabel(
			card,
			subText,
			UDim2.new(1, -64, 0, 17),
			UDim2.new(0, 58, 0, 27),
			discovered and Color3.fromRGB(205, 218, 240) or Color3.fromRGB(98, 108, 132),
			{AlignLeft = true, Bold = false, ZIndex = 13, MinTextSize = 7, MaxTextSize = 13}
		)
		UIKit.MakeLabel(
			card,
			varText,
			UDim2.new(1, -64, 0, 17),
			UDim2.new(0, 58, 0, 44),
			discovered and C.EMERALD or Color3.fromRGB(84, 92, 114),
			{AlignLeft = true, ZIndex = 13, MinTextSize = 7, MaxTextSize = 12}
		)
	end
end

function Panels.RenderRebirth(ctx: any)
	local state = ctx.State
	local curR = state.RebirthLevel or 0
	ctx.ModalTitleLbl.Text = string.format("REBIRTH ASCENSION  (CURRENT: R%d | %.1fx INCOME)", curR, FormatUtil.GetRebirthMultiplier(curR))
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)

	local nextTier = GameConfig.RebirthTiers[curR + 1]
	if not nextTier then
		local maxCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 96, C.GOLD)
		UIKit.MakeLabel(maxCard, "MAX REBIRTH TIER REACHED! You are the Neon Singularity (10.0x Permanent Cash)!", UDim2.new(0.94, 0, 0.8, 0), UDim2.new(0.03, 0, 0.1, 0), C.GOLD, {Wrapped = true, ZIndex = 13})
		return
	end

	local reqCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 120, C.GOLD)
	UIKit.MakeLabel(reqCard, string.format("NEXT TIER: REBIRTH %d  -  [%s]", nextTier.Level, nextTier.Title), UDim2.new(0.96, 0, 0.30, 0), UDim2.new(0.02, 0, 0.06, 0), nextTier.TitleColor, {AlignLeft = true, ZIndex = 13})
	UIKit.MakeLabel(reqCard, string.format("REWARDS: %.1fx Permanent Cash  |  +%ds Base Shield  |  Unlocks Base Floor %d  |  Glowing Title", nextTier.IncomeMult, nextTier.ShieldBonus, nextTier.FloorUnlock), UDim2.new(0.96, 0, 0.28, 0), UDim2.new(0.02, 0, 0.38, 0), C.EMERALD, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13})
	UIKit.MakeLabel(reqCard, string.format("REQUIREMENTS: %s Cash  +  Own any %s+ Relic (Placed or Inventory)", FormatUtil.Cash(nextTier.CostCoins), nextTier.RequiredRarity), UDim2.new(0.96, 0, 0.26, 0), UDim2.new(0.02, 0, 0.68, 0), C.WHITE, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13})

	local fairCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 76, C.CYAN)
	UIKit.MakeLabel(fairCard, "FAIR REBIRTH RULES: Resets ordinary Cash, basic upgrades & unlocked relics. YOU KEEP: Full Relic Index, All Game Passes, All 3 Gadgets, Jetpack, Vault Power Core, and up to 4 VAULT-LOCKED Relics!", UDim2.new(0.96, 0, 0.84, 0), UDim2.new(0.02, 0, 0.08, 0), C.CYAN, {Bold = false, Wrapped = true, ZIndex = 13})

	local canCash = (state.Coins or 0) >= nextTier.CostCoins
	local reqRank = GameConfig.RarityRank[nextTier.RequiredRarity] or 3
	local hasRelic = hasRequiredRarity(state, reqRank)
	local canRebirth = canCash and hasRelic
	local btnLabel = canRebirth
		and ("ASCEND TO REBIRTH " .. nextTier.Level)
		or (not canCash and ("NEED " .. FormatUtil.Cash(nextTier.CostCoins)) or ("NEED " .. nextTier.RequiredRarity .. "+ RELIC"))
	local rebBtn = UIKit.MakeButton(ctx.ModalBody, btnLabel, UDim2.new(0.98, 0, 0, 56), UDim2.new(), canRebirth and C.GOLD or C.MUTED, canRebirth and C.TEXT_DARK or C.TEXT_MUTED, canRebirth and C.GOLD or C.OUTLINE, 13)
	rebBtn.LayoutOrder = nextOrder()
	if canRebirth then
		rebBtn.MouseButton1Click:Connect(function()
			if not canFireAction(ctx, "DoRebirth", 0.5) then return end
			ctx.ShopAction:FireServer("DoRebirth")
		end)
	end
end

function Panels.RenderRewards(ctx: any)
	ctx.ModalTitleLbl.Text = "DAILY 7-DAY STREAK  &  ONLINE SPIN WHEEL"
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local state = ctx.State

	local dCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 120, C.EMERALD)
	UIKit.MakeLabel(dCard, string.format("7-DAY LOGIN STREAK (Day %d / 7)  -  Day 7: Neon Mythic Relic!", state.DailyStreak or 0), UDim2.new(0.68, 0, 0.34, 0), UDim2.new(0.02, 0, 0.08, 0), C.EMERALD, {AlignLeft = true, ZIndex = 13})

	local dayStrs = {}
	for _, r in GameConfig.DailyRewards do
		table.insert(dayStrs, string.format("D%d: %s", r.Day, r.Label))
	end
	UIKit.MakeLabel(dCard, table.concat(dayStrs, "  |  "), UDim2.new(0.68, 0, 0.48, 0), UDim2.new(0.02, 0, 0.46, 0), C.WHITE, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13})

	local claimBtn = UIKit.MakeButton(dCard, state.CanClaimDaily and "CLAIM DAILY!" or "CLAIMED", UDim2.new(0.25, 0, 0.58, 0), UDim2.new(0.73, 0, 0.21, 0), state.CanClaimDaily and C.EMERALD or C.MUTED, state.CanClaimDaily and C.TEXT_DARK or C.TEXT_MUTED, state.CanClaimDaily and C.EMERALD or C.OUTLINE, 13)
	if state.CanClaimDaily then
		claimBtn.MouseButton1Click:Connect(function()
			if not canFireAction(ctx, "ClaimDaily", 0.4) then return end
			ctx.ActionRequest:FireServer("ClaimDaily")
		end)
	end

	local wCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 142, C.GOLD)
	local spins = state.FreeSpins or 0
	local playMin = math.floor((state.SessionPlaySeconds or 0) / 60)
	UIKit.MakeLabel(wCard, string.format("FREE ONLINE SPIN WHEEL  -  %d Spin(s) Ready  (Played: %dm | Free spins at 10m / 20m / 30m!)", spins, playMin), UDim2.new(0.70, 0, 0.28, 0), UDim2.new(0.02, 0, 0.06, 0), C.GOLD, {AlignLeft = true, ZIndex = 13})

	local oddsParts = {}
	for _, pr in GameConfig.SpinWheelPrizes do
		table.insert(oddsParts, string.format("%s (%d%%)", pr.Label, pr.Percent))
	end
	UIKit.MakeLabel(wCard, "EXACT ODDS (Total 100%): " .. table.concat(oddsParts, "  |  "), UDim2.new(0.70, 0, 0.56, 0), UDim2.new(0.02, 0, 0.38, 0), C.WHITE, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13})

	local spinBtn = UIKit.MakeButton(wCard, spins > 0 and ("SPIN (" .. spins .. ")") or "PLAY TO EARN", UDim2.new(0.24, 0, 0.56, 0), UDim2.new(0.74, 0, 0.22, 0), spins > 0 and C.GOLD or C.MUTED, spins > 0 and C.TEXT_DARK or C.TEXT_MUTED, spins > 0 and C.GOLD or C.OUTLINE, 13)
	if spins > 0 then
		spinBtn.MouseButton1Click:Connect(function()
			if not canFireAction(ctx, "SpinWheel", 0.4) then return end
			ctx.ActionRequest:FireServer("SpinWheel")
		end)
	end

	local fCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 56, C.CYAN)
	UIKit.MakeLabel(fCard, string.format("PLAY WITH FRIENDS AURA: +%d%% Active (%d Friend(s) in Server - +10%% per friend up to +50%%!)", math.min(5, state.FriendCount or 0) * 10, state.FriendCount or 0), UDim2.new(0.96, 0, 0.76, 0), UDim2.new(0.02, 0, 0.12, 0), C.CYAN, {Wrapped = true, ZIndex = 13})
end

function Panels.RenderShop(ctx: any)
	local state = ctx.State
	local activeShopTab = tostring(ctx.ActiveShopTab or "Passes")
	local smugglerPhase = tostring(ctx.SmugglerPhase or "Idle")
	local globalCashMult = tonumber(ctx.GlobalCashMult) or 1.0
	local globalCashEndsAt = tonumber(ctx.GlobalCashEndsAt) or 0
	local isPrivateServer = (state.IsPrivateServer == true)
	local sNow = workspace:GetServerTimeNow()

	local passOrderList = GameConfig.GamePassOrder or {"StarterPack", "AutoCollect", "DoubleCash", "ExtraCarry", "InstantDeRust", "VIP", "RaidUtility"}
	local prodOrderList = GameConfig.DevProductOrder or {"GlobalDoubleCash", "SummonSmuggler", "EmergencyShield", "KeepRelics"}

	local hasSandboxItems = false
	if state.IsStudio then
		for _, k in passOrderList do
			local d = GameConfig.GamePasses[k]
			if d and (typeof(d.Id) ~= "number" or d.Id <= 0) then
				hasSandboxItems = true
				break
			end
		end
		if not hasSandboxItems then
			for _, k in prodOrderList do
				local d = GameConfig.DevProducts[k]
				if d and (typeof(d.Id) ~= "number" or d.Id <= 0) then
					hasSandboxItems = true
					break
				end
			end
		end
	end

	ctx.ModalTitleLbl.Text = "ROBUX SHOP · 100% DETERMINISTIC PERKS" .. (hasSandboxItems and " (STUDIO SANDBOX)" or "")
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)

	-- Two-tab header bar: PASSES / BOOSTS (Galaxy A06 clean, zero overlap, 0 lights/particles)
	local tabBar = Instance.new("Frame")
	tabBar.LayoutOrder = nextOrder()
	tabBar.Size = UDim2.new(0.98, 0, 0, 38)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 12
	tabBar.Parent = ctx.ModalBody
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tabLayout.Padding = UDim.new(0.02, 0)
	tabLayout.Parent = tabBar

	local isPassesTab = (activeShopTab == "Passes")
	local passesTabBtn = UIKit.MakeButton(
		tabBar,
		string.format("PASSES (%d)", #passOrderList),
		UDim2.new(0.49, 0, 1, 0),
		UDim2.new(),
		isPassesTab and C.CYAN or C.SURFACE_ALT,
		isPassesTab and C.TEXT_DARK or C.WHITE,
		isPassesTab and C.CYAN or C.OUTLINE,
		13
	)
	passesTabBtn.MouseButton1Click:Connect(function()
		if ctx.SetShopTab then ctx.SetShopTab("Passes") end
		ctx.RenderActiveModal()
	end)

	local boostsTabBtn = UIKit.MakeButton(
		tabBar,
		string.format("BOOSTS (%d)", #prodOrderList),
		UDim2.new(0.49, 0, 1, 0),
		UDim2.new(),
		(not isPassesTab) and C.MAGENTA or C.SURFACE_ALT,
		(not isPassesTab) and C.PURE_WHITE or C.WHITE,
		(not isPassesTab) and C.MAGENTA or C.OUTLINE,
		13
	)
	boostsTabBtn.MouseButton1Click:Connect(function()
		if ctx.SetShopTab then ctx.SetShopTab("Boosts") end
		ctx.RenderActiveModal()
	end)

	-- Deterministic guarantee banner (Non-PRI compliance)
	local infoCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 40, isPassesTab and C.CYAN or C.MAGENTA)
	local infoText = "100% DETERMINISTIC PERKS · EXACT PRICES · ZERO RANDOM LOOTBOXES" .. (hasSandboxItems and " · STUDIO SANDBOX" or "")
	UIKit.MakeLabel(infoCard, infoText, UDim2.new(0.96, 0, 0.80, 0), UDim2.new(0.02, 0, 0.10, 0), isPassesTab and C.CYAN or C.MAGENTA, {Wrapped = true, ZIndex = 13, MinTextSize = 7, MaxTextSize = 14})

	if isPassesTab then
		for _, passKey in passOrderList do
			local def = GameConfig.GamePasses[passKey]
			if not def then continue end
			local owned = state.OwnedPasses and state.OwnedPasses[passKey] == true
			local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 72, owned and C.EMERALD or C.GOLD)
			UIKit.MakeLabel(row, def.Name .. "  ·  PERMANENT", UDim2.new(0.68, 0, 0.36, 0), UDim2.new(0.02, 0, 0.08, 0), owned and C.EMERALD or C.GOLD, {AlignLeft = true, ZIndex = 13, MinTextSize = 8, MaxTextSize = 16})
			UIKit.MakeLabel(row, def.Description, UDim2.new(0.68, 0, 0.48, 0), UDim2.new(0.02, 0, 0.46, 0), C.WHITE, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13, MinTextSize = 7, MaxTextSize = 14})

			local b = UIKit.MakeButton(
				row,
				owned and "OWNED ✓" or (def.PriceRobux .. " R$"),
				UDim2.new(0.26, 0, 0.64, 0),
				UDim2.new(0.72, 0, 0.18, 0),
				owned and Color3.fromRGB(16, 52, 36) or C.GOLD,
				owned and C.EMERALD or C.TEXT_DARK,
				owned and C.EMERALD or C.GOLD,
				13
			)
			if not owned then
				b.MouseButton1Click:Connect(function()
					if not canFireAction(ctx, "BuyPass:" .. passKey, 0.5) then return end
					ctx.ShopAction:FireServer("BuyPass", passKey)
				end)
			end
		end
	else
		for _, prodKey in prodOrderList do
			local def = GameConfig.DevProducts[prodKey]
			if not def then continue end

			local descText = def.Description
			local btnText = def.PriceRobux .. " R$"
			local btnCol = C.MAGENTA
			local btnDisabled = false

			if prodKey == "SummonSmuggler" then
				if isPrivateServer then
					descText ..= " [Disabled in Private Servers for balance.]"
					btnText = "PRIVATE OFF"
					btnCol = C.MUTED
					btnDisabled = true
				elseif smugglerPhase ~= "Idle" and smugglerPhase ~= "Disabled" then
					descText ..= " [Already incoming or active!]"
					btnText = "ACTIVE NOW"
					btnCol = C.MUTED
					btnDisabled = true
				end
			elseif prodKey == "GlobalDoubleCash" then
				if globalCashMult > 1.01 and globalCashEndsAt > sNow then
					descText ..= string.format(" [Active: %s left — buying extends +15m!]", FormatUtil.Time(globalCashEndsAt - sNow))
					btnCol = C.EMERALD
				end
			end

			local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 74, btnDisabled and C.OUTLINE or (btnCol == C.EMERALD and C.EMERALD or C.MAGENTA))
			UIKit.MakeLabel(row, def.Name, UDim2.new(0.66, 0, 0.34, 0), UDim2.new(0.02, 0, 0.08, 0), btnDisabled and C.TEXT_MUTED or (btnCol == C.EMERALD and C.EMERALD or C.MAGENTA), {AlignLeft = true, ZIndex = 13, MinTextSize = 8, MaxTextSize = 16})
			UIKit.MakeLabel(row, descText, UDim2.new(0.66, 0, 0.50, 0), UDim2.new(0.02, 0, 0.44, 0), btnDisabled and C.TEXT_MUTED or C.WHITE, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13, MinTextSize = 7, MaxTextSize = 14})

			local b = UIKit.MakeButton(
				row,
				btnText,
				UDim2.new(0.28, 0, 0.64, 0),
				UDim2.new(0.70, 0, 0.18, 0),
				btnCol,
				btnDisabled and C.TEXT_MUTED or (btnCol == C.EMERALD and C.TEXT_DARK or C.PURE_WHITE),
				btnDisabled and C.OUTLINE or btnCol,
				13
			)
			if not btnDisabled then
				b.MouseButton1Click:Connect(function()
					if not canFireAction(ctx, "BuyProduct:" .. prodKey, 0.5) then return end
					ctx.ShopAction:FireServer("BuyProduct", prodKey)
				end)
			end
		end
	end
end

return Panels
