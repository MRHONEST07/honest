--!strict
-- Progression Hub: Upgrade Shop, Speed Treadmills, Abyss Fusion Forge (3-to-1), Rebirth Ascension & Vault Locking

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local HttpService = game:GetService("HttpService")

local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local UpgradeConfig = require(RS.Config.UpgradeConfig)
local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local Analytics = require(SSS:WaitForChild("Analytics"))

local ProgressionService = {}

type TreadmillEntry = {
	Model: Model,
	Belt: BasePart,
	Stripes: {BasePart},
	BaseCFrame: CFrame,
	OwnerBaseModel: Model?,
	Phase: number,
}

local treadmills: {TreadmillEntry} = {}
local lastTrainTick: {[number]: number} = {}

-- === UPGRADE SHOP ===
function ProgressionService.HandleBuyUpgrade(player: Player, upgradeId: string): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end
	local def = UpgradeConfig.Upgrades[upgradeId]
	if not def then return false end

	local curLv = prof.Upgrades[upgradeId] or 0
	if def.MaxLevel > 0 and curLv >= def.MaxLevel then
		DataProfileService.Notify(player, def.Name .. " is already MAX level!", "Info", 2.5)
		return false
	end

	local cost = UpgradeConfig.GetCost(upgradeId, curLv)
	if prof.Coins < cost then
		DataProfileService.Notify(player, "Need " .. FormatUtil.Cash(cost) .. " for " .. def.Name .. "!", "Warning", 2.5)
		return false
	end

	prof.Coins -= cost
	prof.Upgrades[upgradeId] = curLv + 1

	Analytics.LogSink(player, "Coins", cost, prof.Coins, Enum.AnalyticsEconomyTransactionType.Shop.Name, "Upgrade_" .. upgradeId)
	BaseService.RefreshBaseVisuals(player)
	MovementAuthorityService.ApplyAuthorizedStats(player)

	if upgradeId == "Speed" and prof.Upgrades.Speed >= 1 and DataProfileService.AdvanceOnboarding(player, 6) then
		DataProfileService.Notify(player, "SPEED BOOSTED (+18%)! Head deep into Pillar Canyon or Raid Rivals!", "Success", 5)
	else
		DataProfileService.Notify(player, string.format("Upgraded %s to Lv.%d!", def.Name, curLv + 1), "Success", 3)
	end

	DataProfileService.FireVFX(player, "UpgradeBought", upgradeId)
	DataProfileService.SyncClient(player)
	return true
end

-- === SPEED TREADMILLS ===
local function registerTreadmill(model: Model, ownerBase: Model?)
	local belt = model:FindFirstChild("BeltDeck") :: BasePart?
	if not belt then return end
	local stripes: {BasePart} = {}
	for _, c in model:GetChildren() do
		if c:IsA("BasePart") and c.Name:find("BeltStripe_") then
			table.insert(stripes, c)
		end
	end
	table.insert(treadmills, {
		Model = model,
		Belt = belt,
		Stripes = stripes,
		BaseCFrame = belt.CFrame,
		OwnerBaseModel = ownerBase,
		Phase = 0,
	})
end

local function awardTreadmillStep(player: Player, beltPos: Vector3)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local speedDef = UpgradeConfig.Upgrades.Speed
	local curLv = prof.Upgrades.Speed or 0
	if speedDef.MaxLevel > 0 and curLv >= speedDef.MaxLevel then return end

	local xpGain = (prof.OwnedPasses.VIP or prof.OwnedPasses.StarterPack) and 2 or 1
	prof.SpeedTrainXP = (prof.SpeedTrainXP or 0) + xpGain
	local needed = UpgradeConfig.GetSpeedTrainRequired(curLv)

	if prof.SpeedTrainXP >= needed then
		prof.SpeedTrainXP = 0
		prof.Upgrades.Speed = curLv + 1
		MovementAuthorityService.ApplyAuthorizedStats(player)
		Analytics.LogCustom(player, "TreadmillSpeedLevelUp", curLv + 1)

		DataProfileService.FireFloatingCash(player, beltPos + Vector3.new(0, 4.5, 0), "SPEED LV." .. tostring(curLv + 1) .. " UP!")
		DataProfileService.FireVFX(player, "UpgradeBought", "Speed")

		if prof.Upgrades.Speed >= 1 and DataProfileService.AdvanceOnboarding(player, 6) then
			DataProfileService.Notify(player, "TREADMILL LEVEL UP! Speed Lv.1 (+18%)! Now outrun the Rookie Guards!", "Success", 5)
		else
			DataProfileService.Notify(player, string.format("TREADMILL LEVEL UP! Speed Lv.%d unlocked!", curLv + 1), "Success", 3.5)
		end
	else
		DataProfileService.FireFloatingCash(player, beltPos + Vector3.new(0, 3.6, 0), string.format("+%d SPEED (%d/%d)", xpGain, prof.SpeedTrainXP, needed))
	end

	DataProfileService.SyncClient(player)
end

-- === FUSION FORGE, VAULT LOCK & REBIRTH ===
local function hasRequiredRarity(prof: DataProfileService.PlayerProfile, reqRank: number): boolean
	for _, pData in prof.Pedestals do
		if pData and pData.Item then
			local d = RelicConfig.ById[pData.Item.RelicId]
			if d and (GameConfig.RarityRank[d.Rarity] or 0) >= reqRank then return true end
		end
	end
	for _, item in prof.Inventory do
		local d = RelicConfig.ById[item.RelicId]
		if d and (GameConfig.RarityRank[d.Rarity] or 0) >= reqRank then return true end
	end
	return false
end

function ProgressionService.HandleToggleLock(player: Player, itemUid: string)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local lockedCount = 0
	for _, item in prof.Inventory do
		if item.Locked then lockedCount += 1 end
	end
	for _, item in prof.Inventory do
		if item.Uid == itemUid then
			if not item.Locked and lockedCount >= 4 then
				DataProfileService.Notify(player, "Vault Lock limit reached (4 protected relics max)!", "Warning", 3)
				return
			end
			item.Locked = not item.Locked
			DataProfileService.Notify(player, item.Locked and "Relic VAULT-LOCKED (safe through Rebirth!)" or "Relic unlocked.", "Info", 2.5)
			DataProfileService.SyncClient(player)
			return
		end
	end
end

function ProgressionService.HandleFuseRelics(player: Player, targetRarity: string): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end
	local rank = GameConfig.RarityRank[targetRarity]
	if not rank or rank >= 6 then
		DataProfileService.Notify(player, "Select Common, Rare, Epic, Legendary, or Mythic (3 unlocked in Inventory)!", "Warning", 3)
		return false
	end

	local indices: {number} = {}
	for i, item in prof.Inventory do
		local def = RelicConfig.ById[item.RelicId]
		if def and def.Rarity == targetRarity and not item.Locked then
			table.insert(indices, i)
			if #indices == 3 then break end
		end
	end

	if #indices < 3 then
		DataProfileService.Notify(player, string.format("Need 3 unlocked %s relics in Inventory to fuse! (Pick them up from pedestals first)", targetRarity), "Warning", 3.5)
		return false
	end

	for k = 3, 1, -1 do
		table.remove(prof.Inventory, indices[k])
	end

	local outRarity = GameConfig.RarityOrder[math.min(6, rank + 1)]
	if targetRarity == "Mythic" then
		outRarity = (math.random() < GameConfig.Fusion.MythicSecretChance) and "Secret" or "Mythic"
	end

	local pool = RelicConfig.ByRarity[outRarity] or RelicConfig.ByRarity.Rare
	local def = pool[math.random(1, #pool)]
	local _, idxLuck = FormatUtil.GetIndexBonuses(prof.IndexCount, prof.CollectionMilestones)
	local muts = MutationConfig.RollMutations("Zone4", 1.3 + idxLuck, false, RelicSpawnerService.IsMeteorBoostActive())

	local newItem: DataProfileService.RelicItem = {
		Uid = HttpService:GenerateGUID(false),
		RelicId = def.Id,
		Mutations = muts,
	}
	table.insert(prof.Inventory, newItem)
	CarryAndHatchService.UnlockIndexEntry(player, newItem.RelicId, newItem.Mutations)

	Analytics.LogCustom(player, "FusionCompleted", 1, "OutRarity - " .. outRarity)
	DataProfileService.FireVFX(player, "FusionComplete", {
		RelicName = def.Name,
		Rarity = def.Rarity,
		Mutations = FormatUtil.FormatMutations(muts),
	})

	if outRarity == "Secret" then
		DataProfileService.Broadcast("FORGE MIRACLE! " .. player.DisplayName .. " fused a SECRET " .. def.Name .. "!", "Secret", 7)
		DataProfileService.FireVFX(nil, "SecretSkyBurst", def.Name)
	end

	DataProfileService.Notify(player, string.format("FUSED! Created %s (%s) %s!", def.Name, def.Rarity, FormatUtil.FormatMutations(muts)), "Success", 4.5)
	DataProfileService.SyncClient(player)
	return true
end

function ProgressionService.HandleRebirth(player: Player): boolean
	local prof = DataProfileService.GetProfile(player)
	local base = BaseService.GetPlayerBaseModel(player)
	if not prof or not base then return false end

	local nextLv = prof.RebirthLevel + 1
	local tier = GameConfig.RebirthTiers[nextLv]
	if not tier then
		DataProfileService.Notify(player, "You have reached MAX Rebirth Tier! True Neon Legend!", "Success", 4)
		return false
	end

	if prof.Coins < tier.CostCoins then
		DataProfileService.Notify(player, "Need " .. FormatUtil.Cash(tier.CostCoins) .. " Cash to Rebirth!", "Warning", 3.5)
		return false
	end

	local reqRank = GameConfig.RarityRank[tier.RequiredRarity] or 3
	if not hasRequiredRarity(prof, reqRank) then
		DataProfileService.Notify(player, "Need at least 1 " .. tier.RequiredRarity .. "+ relic (placed or in inventory) to Rebirth!", "Warning", 4)
		return false
	end

	local oldCoins = prof.Coins
	prof.Coins = 0
	prof.RebirthLevel = nextLv

	Analytics.LogSink(player, "Coins", oldCoins, 0, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "Rebirth_" .. nextLv)
	Analytics.LogCustom(player, "RebirthCompleted", nextLv, "Title - " .. tier.Title)
	DataProfileService.RecordFunnelMilestone(player, "FirstRebirth", "Rebirth_" .. tostring(nextLv))

	-- Keep all 3 Gadgets unlocked; reset base progression tracks
	for _, k in {"Speed", "Jetpack", "Exoskeleton", "CarryCapacity", "ShieldDuration", "PedestalSlots"} do
		prof.Upgrades[k] = 0
	end

	for slot = 1, 24 do
		prof.Pedestals[tostring(slot)] = nil
		CarryAndHatchService.RenderPedestalItem(base, slot, nil)
	end

	local kept: {DataProfileService.RelicItem} = {}
	for _, item in prof.Inventory do
		if item.Locked then table.insert(kept, item) end
	end
	prof.Inventory = kept
	-- Collection Index (UnlockedRelics, CollectionMilestones, Index, IndexCount) is PERMANENT and never cleared on Rebirth.

	BaseService.RefreshBaseVisuals(player)
	MovementAuthorityService.ApplyAuthorizedStats(player)

	DataProfileService.Broadcast(string.format("ASCENSION! %s reached REBIRTH %d [%s] (%.1fx Income)!", player.DisplayName, nextLv, tier.Title, tier.IncomeMult), "Banner", 5.5)
	DataProfileService.Notify(player, string.format("REBIRTH %d COMPLETE! %.1fx Permanent Cash, +%ds Shield & Floor %d Unlocked!", nextLv, tier.IncomeMult, tier.ShieldBonus, tier.FloorUnlock), "Success", 6)
	DataProfileService.FireVFX(player, "RebirthBurst", nextLv)
	DataProfileService.SyncClient(player)
	return true
end

function ProgressionService.Start()
	table.clear(treadmills)
	local world = workspace:WaitForChild("World")

	for _, b in BaseService.GetAllBaseModels() do
		local tm = b:FindFirstChild("SpeedTreadmill") or b:FindFirstChild("SpeedTreadmill", true)
		if tm and tm:IsA("Model") then
			registerTreadmill(tm, b)
		end
	end

	local gym = world:WaitForChild("SafeAvenue"):FindFirstChild("SpeedTreadmillGym")
	if gym then
		for _, tm in gym:GetChildren() do
			if tm:IsA("Model") then registerTreadmill(tm, nil) end
		end
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local name = prompt.Name
		if name == "UpgradeShopPrompt" then
			if BaseService.EnsureOwnBase(prompt, player, "Use the Upgrade Terminal inside YOUR own base!") then
				DataProfileService.FireVFX(player, "OpenPanel", "Upgrades")
			end
		elseif name == "TreadmillBuySpeedPrompt" then
			if BaseService.EnsureOwnBase(prompt, player, "Use YOUR own base's Treadmill (or the Central Plaza Gym)!") then
				ProgressionService.HandleBuyUpgrade(player, "Speed")
			end
		elseif name == "FusionForgePrompt" then
			if BaseService.EnsureOwnBase(prompt, player, "Use YOUR own base's Fusion Pad or the Central Plaza Forge!") then
				DataProfileService.FireVFX(player, "OpenPanel", "Forge")
			end
		elseif name == "RebirthPrompt" then
			DataProfileService.FireVFX(player, "OpenPanel", "Rebirth")
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		local now = workspace:GetServerTimeNow()
		local players = Players:GetPlayers()

		for _, tm in treadmills do
			local ownerUserId = tm.OwnerBaseModel and tonumber(tm.OwnerBaseModel:GetAttribute("OwnerUserId")) or 0
			local anyRunner = false
			for _, p in players do
				if tm.OwnerBaseModel and ownerUserId ~= p.UserId then continue end
				local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not root then continue end
				local lp = tm.BaseCFrame:PointToObjectSpace(root.Position)
				if math.abs(lp.X) <= 3.0 and math.abs(lp.Z) <= 4.6 and lp.Y >= 0.2 and lp.Y <= 6.0 then
					anyRunner = true
					if (now - (lastTrainTick[p.UserId] or 0)) >= 0.40 then
						lastTrainTick[p.UserId] = now
						awardTreadmillStep(p, tm.Belt.Position)
					end
				end
			end

			local beltSpeed = anyRunner and 11.0 or 3.2
			tm.Phase = (tm.Phase + dt * beltSpeed) % 8.0
			for idx, stripe in tm.Stripes do
				local zOff = -4.0 + ((tm.Phase + (idx - 1) * 2.0) % 8.0)
				stripe.CFrame = tm.BaseCFrame * CFrame.new(0, 0.24, zOff)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(p)
		lastTrainTick[p.UserId] = nil
	end)
end

return ProgressionService
