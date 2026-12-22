--!strict
-- Consolidated HUD Modal Panels (Black Market, Fusion Forge, Upgrades, Index, Rebirth, Rewards, Robux Shop)

local RS = game:GetService("ReplicatedStorage")
local RelicConfig = require(RS:WaitForChild("Config"):WaitForChild("RelicConfig"))
local MutationConfig = require(RS.Config:WaitForChild("MutationConfig"))
local UpgradeConfig = require(RS.Config:WaitForChild("UpgradeConfig"))
local GameConfig = require(RS.Config:WaitForChild("GameConfig"))
local FormatUtil = require(RS:WaitForChild("Shared"):WaitForChild("FormatUtil"))
local UIKit = require(script.Parent.UIKit)

local C = UIKit.Colors
local Panels = {}

function Panels.RenderBlackMarket(ctx: any)
	ctx.ModalTitleLbl.Text = "NEON BLACK MARKET - HOT DEMAND & INSTANT SELL"
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)
	local marketState = ctx.MarketState
	local state = ctx.State

	local hotCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 92, C.GOLD)
	local rem = marketState.RefreshAt and math.max(0, marketState.RefreshAt - os.time()) or (marketState.RefreshRemaining or 0)
	UIKit.MakeLabel(hotCard, string.format("15-MIN HOT DEMAND (Refreshes in %s)", FormatUtil.Time(rem)), UDim2.new(0.96, 0, 0.34, 0), UDim2.new(0.02, 0, 0.06, 0), C.GOLD, {AlignLeft = true, ZIndex = 13})

	local hotTexts = {}
	for _, h in (marketState.HotList or {}) do
		table.insert(hotTexts, string.format("%s: %.1fx", h.Label, h.Multiplier))
	end
	UIKit.MakeLabel(hotCard, #hotTexts > 0 and table.concat(hotTexts, "   |   ") or "Loading market trends...", UDim2.new(0.96, 0, 0.48, 0), UDim2.new(0.02, 0, 0.46, 0), C.WHITE, {AlignLeft = true, Wrapped = true, ZIndex = 13})

	local invHeader = UIKit.MakeLabel(ctx.ModalBody, "YOUR INVENTORY RELICS (Pick up from pedestals to instant-sell or Vault-Lock for Rebirth):", UDim2.new(0.98, 0, 0, 26), UDim2.new(), C.CYAN, {AlignLeft = true, Wrapped = true, ZIndex = 12})
	invHeader.LayoutOrder = nextOrder()

	local inv = state.Inventory or {}
	if #inv == 0 then
		local empty = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 56)
		UIKit.MakeLabel(empty, "Inventory empty! De-rust relics or pick one up from a pedestal to instant-sell.", UDim2.new(0.94, 0, 0.7, 0), UDim2.new(0.03, 0, 0.15, 0), Color3.fromRGB(175, 185, 210), {Bold = false, Wrapped = true, ZIndex = 13})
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

function Panels.RenderForge(ctx: any)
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
		local tb = UIKit.MakeButton(tabBar, cat:upper(), UDim2.new(0.235, 0, 1, 0), UDim2.new(), isSel and C.CYAN or C.CARD_BG, isSel and C.PURE_WHITE or C.WHITE, C.OUTLINE, 13)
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
		local buyBtn = UIKit.MakeButton(row, btnText, UDim2.new(0.26, 0, 0.68, 0), UDim2.new(0.72, 0, 0.16, 0), isMax and Color3.fromRGB(168, 178, 198) or (canAfford and C.EMERALD or C.MUTED), canAfford and C.PURE_WHITE or C.WHITE, nil, 13)
		if not isMax then
			buyBtn.MouseButton1Click:Connect(function()
				ctx.ShopAction:FireServer("BuyUpgrade", upgId)
			end)
		end
	end
end

function Panels.RenderIndex(ctx: any)
	local state = ctx.State
	local idxCount = state.IndexCount or 0
	local incBonus, luckBonus = FormatUtil.GetIndexBonuses(idxCount)
	ctx.ModalTitleLbl.Text = string.format("RELIC INDEX (%d DISCOVERED)  |  +%d%% CASH  |  +%d%% LUCK", idxCount, math.floor(incBonus * 100), math.floor(luckBonus * 100))
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)

	local msCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 72, C.CYAN)
	local parts = {}
	for _, ms in GameConfig.IndexMilestones do
		local done = idxCount >= ms.Count
		table.insert(parts, string.format("%s%d (+%d%% Cash/+%d%% Luck)", done and "[OK] " or "", ms.Count, math.floor(ms.IncomeBonus * 100), math.floor(ms.LuckBonus * 100)))
	end
	UIKit.MakeLabel(msCard, table.concat(parts, "  |  "), UDim2.new(0.96, 0, 0.84, 0), UDim2.new(0.02, 0, 0.08, 0), C.WHITE, {Bold = false, Wrapped = true, ZIndex = 13})

	for _, def in RelicConfig.Relics do
		local discovered = state.Index and state.Index[def.Id] == true
		local rCol = GameConfig.RarityColors[def.Rarity] or C.CYAN
		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 48, discovered and rCol or Color3.fromRGB(45, 50, 68))
		UIKit.MakeLabel(row, string.format("%s  [%s | %s]", discovered and def.Name or "??? (Undiscovered)", def.Rarity, def.Series), UDim2.new(0.68, 0, 0.72, 0), UDim2.new(0.02, 0, 0.14, 0), discovered and rCol or Color3.fromRGB(130, 140, 165), {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, discovered and ("Base: " .. FormatUtil.Cash(def.BaseIncome) .. "/s") or "LOCKED", UDim2.new(0.26, 0, 0.72, 0), UDim2.new(0.72, 0, 0.14, 0), discovered and C.EMERALD or Color3.fromRGB(110, 118, 140), {ZIndex = 13})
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
	UIKit.MakeLabel(fairCard, "FAIR REBIRTH RULES: Resets ordinary Cash, basic upgrades & unlocked relics. YOU KEEP: Full Relic Index, All Game Passes, All 3 Gadgets, and up to 4 VAULT-LOCKED Relics!", UDim2.new(0.96, 0, 0.84, 0), UDim2.new(0.02, 0, 0.08, 0), C.CYAN, {Bold = false, Wrapped = true, ZIndex = 13})

	local canCash = (state.Coins or 0) >= nextTier.CostCoins
	local rebBtn = UIKit.MakeButton(ctx.ModalBody, canCash and ("ASCEND TO REBIRTH " .. nextTier.Level) or ("NEED " .. FormatUtil.Cash(nextTier.CostCoins)), UDim2.new(0.98, 0, 0, 56), UDim2.new(), canCash and C.GOLD or C.MUTED, canCash and C.PURE_WHITE or C.WHITE, C.OUTLINE, 13)
	rebBtn.LayoutOrder = nextOrder()
	rebBtn.MouseButton1Click:Connect(function()
		ctx.ShopAction:FireServer("DoRebirth")
	end)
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

	local claimBtn = UIKit.MakeButton(dCard, state.CanClaimDaily and "CLAIM DAILY!" or "CLAIMED", UDim2.new(0.25, 0, 0.58, 0), UDim2.new(0.73, 0, 0.21, 0), state.CanClaimDaily and C.EMERALD or C.MUTED, state.CanClaimDaily and C.PURE_WHITE or C.WHITE, nil, 13)
	if state.CanClaimDaily then
		claimBtn.MouseButton1Click:Connect(function()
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

	local spinBtn = UIKit.MakeButton(wCard, spins > 0 and ("SPIN (" .. spins .. ")") or "PLAY TO EARN", UDim2.new(0.24, 0, 0.56, 0), UDim2.new(0.74, 0, 0.22, 0), spins > 0 and C.GOLD or C.MUTED, spins > 0 and C.PURE_WHITE or C.WHITE, nil, 13)
	if spins > 0 then
		spinBtn.MouseButton1Click:Connect(function()
			ctx.ActionRequest:FireServer("SpinWheel")
		end)
	end

	local fCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 56, C.CYAN)
	UIKit.MakeLabel(fCard, string.format("PLAY WITH FRIENDS AURA: +%d%% Active (%d Friend(s) in Server - +10%% per friend up to +50%%!)", math.min(5, state.FriendCount or 0) * 10, state.FriendCount or 0), UDim2.new(0.96, 0, 0.76, 0), UDim2.new(0.02, 0, 0.12, 0), C.CYAN, {Wrapped = true, ZIndex = 13})
end

function Panels.RenderShop(ctx: any)
	local state = ctx.State
	ctx.ModalTitleLbl.Text = "ROBUX SHOP - FAIR PERKS & SERVER BOOSTS" .. (state.IsStudio and " (STUDIO SANDBOX)" or "")
	local nextOrder = UIKit.ClearModalBody(ctx.ModalBody)

	local oddsCard = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 68, C.CYAN)
	local oStr = {}
	for _, o in MutationConfig.GetDisplayedOdds(2.0) do
		table.insert(oStr, string.format("%s: %.1f%%", o.Name, o.Percent))
	end
	UIKit.MakeLabel(oddsCard, "2x LUCK MUTATION ODDS (100% Transparent): " .. table.concat(oStr, " | "), UDim2.new(0.96, 0, 0.84, 0), UDim2.new(0.02, 0, 0.08, 0), C.CYAN, {Bold = false, Wrapped = true, ZIndex = 13})

	for _, passKey in {"StarterPack", "AutoCollect", "ExtraCarry", "LuckScanner", "DoubleCash", "VIP"} do
		local def = GameConfig.GamePasses[passKey]
		if not def or (def.IsRandomItem and state.PolicyRestrictedRandom) then continue end
		local owned = state.OwnedPasses and state.OwnedPasses[passKey] == true
		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 66, owned and C.EMERALD or C.GOLD)
		UIKit.MakeLabel(row, def.Name .. "  (Permanent Pass)", UDim2.new(0.68, 0, 0.44, 0), UDim2.new(0.02, 0, 0.08, 0), C.GOLD, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, def.Description, UDim2.new(0.68, 0, 0.40, 0), UDim2.new(0.02, 0, 0.54, 0), C.WHITE, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13})

		local b = UIKit.MakeButton(row, owned and "OWNED" or (def.PriceRobux .. " R$"), UDim2.new(0.24, 0, 0.66, 0), UDim2.new(0.74, 0, 0.17, 0), owned and C.EMERALD or C.GOLD, C.PURE_WHITE, nil, 13)
		if not owned then
			b.MouseButton1Click:Connect(function()
				ctx.ShopAction:FireServer("BuyPass", passKey)
			end)
		end
	end

	for _, prodKey in {"ShieldExtend", "ServerLuck2x", "ShieldBreaker"} do
		local def = GameConfig.DevProducts[prodKey]
		if not def or (def.IsRandomItem and state.PolicyRestrictedRandom) then continue end
		local row = UIKit.MakeRowCard(ctx.ModalBody, nextOrder, 66, C.MAGENTA)
		UIKit.MakeLabel(row, def.Name .. "  (Instant Boost)", UDim2.new(0.68, 0, 0.44, 0), UDim2.new(0.02, 0, 0.08, 0), C.MAGENTA, {AlignLeft = true, ZIndex = 13})
		UIKit.MakeLabel(row, def.Description, UDim2.new(0.68, 0, 0.40, 0), UDim2.new(0.02, 0, 0.54, 0), C.WHITE, {AlignLeft = true, Bold = false, Wrapped = true, ZIndex = 13})

		local b = UIKit.MakeButton(row, def.PriceRobux .. " R$", UDim2.new(0.24, 0, 0.66, 0), UDim2.new(0.74, 0, 0.17, 0), C.MAGENTA, C.PURE_WHITE, nil, 13)
		b.MouseButton1Click:Connect(function()
			ctx.ShopAction:FireServer("BuyProduct", prodKey)
		end)
	end
end

return Panels
