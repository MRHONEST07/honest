--!strict
-- Endgame Anti-Inflation Loop: Rebirth Ascension (2F/3F Expansion + Multipliers), Abyss Fusion Forge (3-to-1 + 10-Pity), Scrap Craft & Vault Locking

local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local HttpService = game:GetService("HttpService")

local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local CurrencyAnalytics = require(SSS.Analytics.Currency)
local CustomAnalytics = require(SSS.Analytics.Custom)

local ProgressionService = {}

local function grantForgedRelic(player: Player, prof: DataProfileService.PlayerProfile, def: RelicConfig.RelicDef, muts: {string}): DataProfileService.RelicItem
	local newItem: DataProfileService.RelicItem = {
		Uid = HttpService:GenerateGUID(false),
		RelicId = def.Id,
		Mutations = muts,
	}
	table.insert(prof.Inventory, newItem)
	CarryAndHatchService.UnlockIndexEntry(player, newItem.RelicId, newItem.Mutations)
	return newItem
end

local function hasRequiredRarity(prof: DataProfileService.PlayerProfile, reqRank: number): boolean
	for _, pData in prof.Pedestals do
		if pData and pData.Item then
			local d = RelicConfig.ById[pData.Item.RelicId]
			if d and (GameConfig.RarityRank[d.Rarity] or 0) >= reqRank then
				return true
			end
		end
	end
	for _, item in prof.Inventory do
		local d = RelicConfig.ById[item.RelicId]
		if d and (GameConfig.RarityRank[d.Rarity] or 0) >= reqRank then
			return true
		end
	end
	return false
end

-- Toggle Vault Lock on an Inventory relic (locked relics survive Rebirth and cannot be sold/fused accidentally!)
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

-- Abyss Fusion Forge: Fuse 3 same-rarity relics -> Next Rarity Tier + 10-Fusion Pity Bar!
function ProgressionService.HandleFuseRelics(player: Player, targetRarity: string): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end
	local rank = GameConfig.RarityRank[targetRarity]
	if not rank or rank >= 6 then
		DataProfileService.Notify(player, "Select Common, Rare, Epic, Legendary, or Mythic (3 unlocked in Inventory)!", "Warning", 3)
		return false
	end

	-- Find 3 unlocked relics of targetRarity in Inventory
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

	-- Remove 3 consumed relics (backwards so indices stay valid)
	for k = 3, 1, -1 do
		table.remove(prof.Inventory, indices[k])
	end

	prof.FusionPity += 1
	local hitPity = prof.FusionPity >= GameConfig.Fusion.PityThreshold
	if hitPity then
		prof.FusionPity = 0
	end

	-- Determine output rarity
	local outRarity = GameConfig.RarityOrder[math.min(6, rank + 1)]
	if targetRarity == "Mythic" then
		-- 3 Mythics -> 35% Secret on Pity, 12% Secret normally, else High-Mutation Mythic!
		local secretChance = hitPity and GameConfig.Fusion.MythicSecretPityChance or 0.12
		outRarity = (math.random() < secretChance) and "Secret" or "Mythic"
	end

	local pool = RelicConfig.ByRarity[outRarity] or RelicConfig.ByRarity.Rare
	local def = pool[math.random(1, #pool)]
	local _, idxLuck = FormatUtil.GetIndexBonuses(prof.IndexCount)
	local muts = MutationConfig.RollMutations("Zone4", 1.3 + idxLuck, hitPity)

	grantForgedRelic(player, prof, def, muts)

	CustomAnalytics.Log(player, "FusionCompleted", 1, "OutRarity - " .. outRarity, hitPity and "Pity - True" or "Pity - False")

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then
		vfx:FireClient(player, "FusionComplete", {
			RelicName = def.Name,
			Rarity = def.Rarity,
			Mutations = FormatUtil.FormatMutations(muts),
			HitPity = hitPity,
		})
	end

	if outRarity == "Secret" then
		DataProfileService.Broadcast("FORGE MIRACLE! " .. player.DisplayName .. " fused a SECRET " .. def.Name .. "!", "Secret", 7)
		if vfx then vfx:FireAllClients("SecretSkyBurst", def.Name) end
	end

	DataProfileService.Notify(player, string.format("FUSED! Created %s (%s) %s!", def.Name, def.Rarity, FormatUtil.FormatMutations(muts)), "Success", 4.5)
	DataProfileService.SyncClient(player)
	return true
end

-- Scrap Craft: Spend 250 Abyss Scrap to forge a guaranteed Mutated Rare/Epic/Legendary Relic!
function ProgressionService.HandleScrapCraft(player: Player): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end
	local cost = GameConfig.Fusion.ScrapCraftCost
	if prof.Scrap < cost then
		DataProfileService.Notify(player, string.format("Need %d Abyss Scrap (you have %d)!", cost, prof.Scrap), "Warning", 3)
		return false
	end

	prof.Scrap -= cost
	CurrencyAnalytics.LogSink(player, "AbyssScrap", cost, prof.Scrap, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "ScrapCraft")

	local r = math.random()
	local outRarity = r < 0.12 and "Legendary" or (r < 0.52 and "Epic" or "Rare")
	local pool = RelicConfig.ByRarity[outRarity]
	local def = pool[math.random(1, #pool)]
	local muts = MutationConfig.RollMutations("Zone3", 1.5, false)
	if #muts == 0 then table.insert(muts, "Neon") end

	grantForgedRelic(player, prof, def, muts)

	DataProfileService.Notify(player, string.format("SCRAP FORGED: %s (%s) %s!", def.Name, def.Rarity, FormatUtil.FormatMutations(muts)), "Success", 4)
	DataProfileService.SyncClient(player)
	return true
end

-- Rebirth Ascension: Reset cash & basic upgrades -> Keep Index/Passes/Scrap/Gadgets/Locked Vault Relics -> Permanent Multiplier + 2F/3F Base!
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

	-- Verify required milestone rarity relic exists on pedestals OR in inventory
	local reqRank = GameConfig.RarityRank[tier.RequiredRarity] or 3
	if not hasRequiredRarity(prof, reqRank) then
		DataProfileService.Notify(player, "Need at least 1 " .. tier.RequiredRarity .. "+ relic (placed or in inventory) to Rebirth!", "Warning", 4)
		return false
	end

	-- Execute Rebirth Reset while PRESERVING Index, OwnedPasses, Scrap, Gadgets, and Vault-Locked Inventory relics!
	local oldCoins = prof.Coins
	prof.Coins = 0
	prof.RebirthLevel = nextLv

	CurrencyAnalytics.LogSink(player, "Coins", oldCoins, 0, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "Rebirth_" .. nextLv)
	CustomAnalytics.Log(player, "RebirthCompleted", nextLv, "Title - " .. tier.Title)

	-- Reset non-gadget base upgrades (keep all 6 Gadgets unlocked!)
	for _, k in {"Speed", "Jetpack", "Exoskeleton", "DualCarry", "ShieldDuration", "AutoTurret", "PedestalSlots"} do
		prof.Upgrades[k] = 0
	end

	-- Clear pedestals visually & data
	for slot = 1, 24 do
		prof.Pedestals[tostring(slot)] = nil
		CarryAndHatchService.RenderPedestalItem(base, slot, nil)
	end

	-- Keep ONLY Vault-Locked relics in Inventory!
	local kept: {DataProfileService.RelicItem} = {}
	for _, item in prof.Inventory do
		if item.Locked then
			table.insert(kept, item)
		end
	end
	prof.Inventory = kept

	BaseService.RefreshBaseVisuals(player)
	MovementAuthorityService.ApplyAuthorizedStats(player)

	DataProfileService.Broadcast(string.format("ASCENSION! %s reached REBIRTH %d [%s] (%.1fx Income)!", player.DisplayName, nextLv, tier.Title, tier.IncomeMult), "Banner", 5.5)
	DataProfileService.Notify(player, string.format("REBIRTH %d COMPLETE! %.1fx Permanent Cash, +%ds Shield & Floor %d Unlocked!", nextLv, tier.IncomeMult, tier.ShieldBonus, tier.FloorUnlock), "Success", 6)

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then vfx:FireClient(player, "RebirthBurst", nextLv) end

	DataProfileService.SyncClient(player)
	return true
end

function ProgressionService.Start()
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
		if not vfx then return end
		if prompt.Name == "FusionForgePrompt" then
			local pad = prompt.Parent
			local parentModel = pad and pad.Parent
			if parentModel and parentModel:IsA("Model") and parentModel.Name:find("Base_") then
				if parentModel:GetAttribute("OwnerUserId") ~= player.UserId then
					DataProfileService.Notify(player, "Use YOUR own base's Fusion Pad or the Central Plaza Forge!", "Warning", 2.5)
					return
				end
			end
			vfx:FireClient(player, "OpenPanel", "Forge")
		elseif prompt.Name == "RebirthPrompt" then
			vfx:FireClient(player, "OpenPanel", "Rebirth")
		end
	end)
end

return ProgressionService
