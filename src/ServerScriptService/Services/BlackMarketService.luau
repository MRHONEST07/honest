--!native
--!strict
-- Deterministic 15-Minute Black Market Hot Demand List + Instant Cash Sell (Zero MemoryStore)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BountyService = require(script.Parent.BountyService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local WorldCycleService = require(script.Parent.WorldCycleService)
local Analytics = require(SSS:WaitForChild("Analytics"))

export type HotEntry = {
	Kind: string, -- "Series" | "Mutation"
	Key: string,
	Label: string,
	Multiplier: number,
}

local BlackMarketService = {}

local SNAPSHOT_DEBOUNCE = 0.5
local hotList: {HotEntry} = {}
local hotListRefreshAt = 0
local cachedBoardLabels: {TextLabel}? = nil
local lastSnapshotAt: {[number]: number} = {}
local cachedSnapshot: any = nil

local function generateHotList(slotBucket: number): {HotEntry}
	local candidates: {{Kind: string, Key: string, Label: string}} = {}
	for _, s in RelicConfig.SeriesList do
		table.insert(candidates, {Kind = "Series", Key = s, Label = s .. " Series"})
	end
	for _, m in MutationConfig.Order do
		local def = MutationConfig.Mutations[m]
		table.insert(candidates, {Kind = "Mutation", Key = m, Label = (def and def.Name or m) .. " Mutation"})
	end

	-- Deterministic seed from 15-min time bucket ensures identical Hot List across every server with 0 network calls
	local rng = Random.new(slotBucket)
	local chosen: {HotEntry} = {}
	local count = math.min(GameConfig.BlackMarket.HotListCount, #candidates)
	for i = 1, count do
		local pick = rng:NextInteger(i, #candidates)
		candidates[i], candidates[pick] = candidates[pick], candidates[i]
		local c = candidates[i]
		local span = GameConfig.BlackMarket.MaxHotMult - GameConfig.BlackMarket.MinHotMult
		local mult = math.floor((GameConfig.BlackMarket.MinHotMult + rng:NextNumber() * span) * 10 + 0.5) / 10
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
	local now = math.floor(workspace:GetServerTimeNow())
	local interval = GameConfig.BlackMarket.HotListRefreshSeconds
	local slotBucket = math.floor(now / interval)
	hotList = generateHotList(slotBucket)
	hotListRefreshAt = (slotBucket + 1) * interval
	cachedSnapshot = nil
	BlackMarketService.UpdateWorldBoards()
	BlackMarketService.BroadcastMarketState()
end

function BlackMarketService.GetSellPrice(item: DataProfileService.RelicItem, player: Player?): (number, number)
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
	local smugglerMult = WorldCycleService.GetSmugglerMarketMultiplier()
	local globalCashMult = WorldCycleService.GetGlobalCashMultiplier()
	local passMult = 1.0
	if player ~= nil then
		local prof = DataProfileService.GetProfile(player)
		if prof then
			passMult = FormatUtil.GetPassCashMultiplier(prof.OwnedPasses.DoubleCash == true, prof.OwnedPasses.VIP == true)
		end
	end
	local totalMult = bestHot * smugglerMult * globalCashMult * passMult
	return math.floor(baseVal * totalMult + 0.5), totalMult
end

function BlackMarketService.UpdateWorldBoards()
	local lines = {}
	for _, h in hotList do
		table.insert(lines, string.format("HOT: %s  ->  %.1fx CASH", h.Label, h.Multiplier))
	end
	table.insert(lines, "INSTANT CASH SELL READY")
	local bodyText = table.concat(lines, "\n")

	if not cachedBoardLabels then
		local found: {TextLabel} = {}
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
							if body then
								table.insert(found, body)
							end
						end
					end
				end
			end
		end
		if #found > 0 then
			cachedBoardLabels = found
		end
	end

	if cachedBoardLabels then
		for i = #cachedBoardLabels, 1, -1 do
			local body = cachedBoardLabels[i]
			if body and body.Parent then
				body.Text = bodyText
			else
				table.remove(cachedBoardLabels, i)
			end
		end
		if #cachedBoardLabels == 0 then
			cachedBoardLabels = nil
		end
	end
end

function BlackMarketService.GetSnapshot()
	local rem = math.max(0, math.floor(hotListRefreshAt - workspace:GetServerTimeNow() + 0.5))
	local snap = {
		HotList = hotList,
		RefreshAt = hotListRefreshAt,
		RefreshRemaining = rem,
		SmugglerSellMult = WorldCycleService.GetSmugglerMarketMultiplier(),
		GlobalCashMult = WorldCycleService.GetGlobalCashMultiplier(),
	}
	cachedSnapshot = snap
	return snap
end

function BlackMarketService.BroadcastMarketState()
	local re = RS.Remotes:FindFirstChild("MarketSync") :: RemoteEvent?
	if re then
		re:FireAllClients(BlackMarketService.GetSnapshot())
	end
end

-- Instant sell a relic from Inventory (Safe Harbor only, blocked while carrying stolen loot)
function BlackMarketService.HandleInstantSell(player: Player, itemUid: string): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end

	if CarryAndHatchService.IsCarryingStolen(player) then
		DataProfileService.Notify(player, "Return or drop stolen loot before selling at the Black Market!", "Warning", 3)
		return false
	end

	local safeHarborZ = GameConfig.SafeHarborZ or -180
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or root.Position.Z < safeHarborZ then
		DataProfileService.Notify(player, string.format("Return to the Safe Harbor (Z >= %d) to sell at the Black Market!", safeHarborZ), "Warning", 3)
		return false
	end

	local foundIdx: number? = nil
	for i, item in prof.Inventory do
		if item.Uid == itemUid then
			foundIdx = i
			break
		end
	end
	if not foundIdx then
		DataProfileService.Notify(player, "Relic not found in Inventory (pick it up from pedestal first)!", "Warning", 3)
		return false
	end

	local item = prof.Inventory[foundIdx]
	if item.Locked then
		DataProfileService.Notify(player, "Unlock this relic in Inventory before selling!", "Warning", 2.5)
		return false
	end

	local def = RelicConfig.ById[item.RelicId]
	if not def then
		DataProfileService.Notify(player, "Invalid relic data; cannot sell.", "Warning", 2.5)
		return false
	end

	local price, mult = BlackMarketService.GetSellPrice(item, player)
	local streetCut = BountyService.GetStreetCutBonus(player)
	local effectiveMult = mult * (1 + streetCut)
	local finalPrice = math.floor(price * (1 + streetCut) + 0.5)
	if finalPrice ~= finalPrice or finalPrice == math.huge or finalPrice < 0 then
		DataProfileService.Notify(player, "Invalid sale price; transaction cancelled.", "Warning", 2.5)
		return false
	end

	table.remove(prof.Inventory, foundIdx)
	prof.Coins += finalPrice
	prof.TotalEarned += finalPrice

	Analytics.LogSource(player, "Coins", finalPrice, prof.Coins, Enum.AnalyticsEconomyTransactionType.Shop.Name, "BlackMarketSell")
	Analytics.LogCustom(player, "BlackMarketInstantSell", finalPrice, "Mult - " .. string.format("%.1fx", effectiveMult))

	local cutNote = (streetCut > 0) and string.format(" (+%d%% BOUNTY CUT)", math.floor(streetCut * 100 + 0.5)) or ""
	DataProfileService.Notify(player, string.format("SOLD %s for %s (%.1fx)%s!", def.Name, FormatUtil.Cash(finalPrice), effectiveMult, cutNote), "Success", 3.5)
	DataProfileService.SyncClient(player)
	return true
end

function BlackMarketService.Start()
	BlackMarketService.RefreshHotList()

	local rf = RS.Remotes:WaitForChild("GetMarketSnapshot") :: RemoteFunction
	rf.OnServerInvoke = function(player: Player)
		local uid = player.UserId
		local now = os.clock()
		if cachedSnapshot and (now - (lastSnapshotAt[uid] or 0)) < SNAPSHOT_DEBOUNCE then
			return cachedSnapshot
		end
		lastSnapshotAt[uid] = now
		return BlackMarketService.GetSnapshot()
	end

	Players.PlayerRemoving:Connect(function(player)
		lastSnapshotAt[player.UserId] = nil
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "BlackMarketPrompt" then
			DataProfileService.FireVFX(player, "OpenPanel", "BlackMarket")
		end
	end)

	-- Lightweight Hot List refresh check loop
	task.spawn(function()
		while true do
			task.wait(1)
			if workspace:GetServerTimeNow() >= hotListRefreshAt then
				local ok, err = pcall(BlackMarketService.RefreshHotList)
				if not ok then
					warn("[BlackMarketService] RefreshHotList error: " .. tostring(err))
				end
			end
		end
	end)
end

return BlackMarketService
