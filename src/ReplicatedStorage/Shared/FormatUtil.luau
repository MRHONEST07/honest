--!strict
-- Shared formatting & economy math helpers

local RS = game:GetService("ReplicatedStorage")
local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local GameConfig = require(RS.Config.GameConfig)

local FormatUtil = {}

local SUFFIXES = {"", "K", "M", "B", "T", "Qa", "Qi", "Sx"}

function FormatUtil.IsFiniteNumber(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function FormatUtil.Cash(n: number): string
	if not FormatUtil.IsFiniteNumber(n) then
		return "$0"
	end
	local abs = math.abs(n)
	if abs < 999.5 then
		local rounded = math.floor(abs + 0.5)
		if rounded == 0 then
			return "$0"
		end
		return (n < 0 and "-$" or "$") .. tostring(rounded)
	end
	local tier = math.max(2, math.min(#SUFFIXES, math.floor(math.log10(abs) / 3) + 1))
	local scaled = abs / (1000 ^ (tier - 1))
	while scaled >= 999.995 and tier < #SUFFIXES do
		tier += 1
		scaled = abs / (1000 ^ (tier - 1))
	end
	return string.format("%s$%.2f%s", n < 0 and "-" or "", scaled, SUFFIXES[tier])
end

function FormatUtil.Time(seconds: number): string
	if not FormatUtil.IsFiniteNumber(seconds) then
		return "0:00"
	end
	local s = math.max(0, math.floor(seconds + 0.5))
	local m = math.floor(s / 60)
	local rem = s % 60
	return string.format("%d:%02d", m, rem)
end

function FormatUtil.FormatMutations(mutations: {string}?): string
	if not mutations or #mutations == 0 then return "" end
	local names = {}
	for _, id in mutations do
		local def = MutationConfig.Mutations[id]
		table.insert(names, def and def.Name or id)
	end
	return "[" .. table.concat(names, " + ") .. "]"
end

function FormatUtil.GetRebirthMultiplier(rebirthLevel: number): number
	if rebirthLevel <= 0 then return 1.0 end
	local tier = GameConfig.RebirthTiers[math.min(rebirthLevel, #GameConfig.RebirthTiers)]
	return tier and tier.IncomeMult or 1.0
end

function FormatUtil.NormalizeMutations(mutations: {string}?): {string}
	local seen: {[string]: boolean} = {}
	if mutations then
		for _, id in mutations do
			if MutationConfig.Mutations[id] then
				seen[id] = true
			end
		end
	end
	local out: {string} = {}
	for _, id in MutationConfig.Order do
		if seen[id] then
			table.insert(out, id)
		end
	end
	return out
end

function FormatUtil.MakeRelicComboKey(relicId: string, mutations: {string}?): string
	local norm = FormatUtil.NormalizeMutations(mutations)
	if #norm == 0 then
		return relicId .. "|Standard"
	end
	return relicId .. "|" .. table.concat(norm, "+")
end

function FormatUtil.ParseRelicComboKey(comboKey: string): (string, string)
	local sep = string.find(comboKey, "|", 1, true)
	if not sep then
		return comboKey, "Standard"
	end
	local relicId = string.sub(comboKey, 1, sep - 1)
	local variant = string.sub(comboKey, sep + 1)
	if variant == "" then
		variant = "Standard"
	end
	return relicId, variant
end

function FormatUtil.FormatVariantLabel(mutations: {string}?): string
	local norm = FormatUtil.NormalizeMutations(mutations)
	if #norm == 0 then
		return "Standard"
	end
	local names: {string} = {}
	for _, id in norm do
		local def = MutationConfig.Mutations[id]
		table.insert(names, def and def.Name or id)
	end
	return table.concat(names, " + ")
end

function FormatUtil.GetCollectionProgress(
	unlockedRelics: {[string]: boolean}?,
	collectionMilestones: {[string]: boolean}?
): {
	UnlockedCombos: number,
	TargetEntries: number,
	UnlockedSpecies: number,
	TotalSpecies: number,
	Percent: number,
	IncomeBonus: number,
	LuckBonus: number,
}
	local targetEntries = math.max(1, GameConfig.CollectionIndex.TargetEntries)
	local totalSpecies = #RelicConfig.Relics
	local unlockedCombos = 0
	local speciesSeen: {[string]: boolean} = {}
	local unlockedSpecies = 0

	if unlockedRelics then
		for key, unlocked in unlockedRelics do
			if unlocked == true then
				local relicId = FormatUtil.ParseRelicComboKey(key)
				if RelicConfig.ById[relicId] then
					unlockedCombos += 1
					if not speciesSeen[relicId] then
						speciesSeen[relicId] = true
						unlockedSpecies += 1
					end
				end
			end
		end
	end

	local percent = math.min(100, math.floor((unlockedCombos / targetEntries) * 100 + 1e-6))
	local incomeBonus = 0
	local luckBonus = 0
	for _, ms in GameConfig.CollectionIndex.Milestones do
		local achieved = (collectionMilestones ~= nil and collectionMilestones[ms.Id] == true) or percent >= ms.Percent
		if achieved then
			incomeBonus += ms.IncomeDelta
			if ms.LuckBonus > luckBonus then
				luckBonus = ms.LuckBonus
			end
		end
	end
	incomeBonus = math.min(GameConfig.CollectionIndex.MaxIncomeBonus, incomeBonus)

	return {
		UnlockedCombos = unlockedCombos,
		TargetEntries = targetEntries,
		UnlockedSpecies = unlockedSpecies,
		TotalSpecies = totalSpecies,
		Percent = percent,
		IncomeBonus = incomeBonus,
		LuckBonus = luckBonus,
	}
end

function FormatUtil.GetIndexBonuses(indexCount: number, collectionMilestones: {[string]: boolean}?): (number, number)
	local targetEntries = math.max(1, GameConfig.CollectionIndex.TargetEntries)
	local percent = math.min(100, math.floor((indexCount / targetEntries) * 100 + 1e-6))
	local incomeBonus = 0
	local luckBonus = 0
	for _, ms in GameConfig.CollectionIndex.Milestones do
		local achieved = (collectionMilestones ~= nil and collectionMilestones[ms.Id] == true) or percent >= ms.Percent
		if achieved then
			incomeBonus += ms.IncomeDelta
			if ms.LuckBonus > luckBonus then
				luckBonus = ms.LuckBonus
			end
		end
	end
	incomeBonus = math.min(GameConfig.CollectionIndex.MaxIncomeBonus, incomeBonus)
	return incomeBonus, luckBonus
end

function FormatUtil.GetPassCashMultiplier(hasDoubleCash: boolean, hasVIP: boolean): number
	return (hasDoubleCash and 2.0 or 1.0) + (hasVIP and GameConfig.VIPIncomeBonus or 0.0)
end

-- Canonical income/sec formula: BaseIncome * MutationMult * RebirthMult * (1 + IndexBonus) * FriendMult * PassMult * VaultOverclockMult
function FormatUtil.GetRelicIncomePerSec(
	relicId: string,
	mutations: {string}?,
	rebirthLevel: number,
	indexCount: number,
	friendCount: number,
	hasDoubleCash: boolean,
	hasVIP: boolean,
	collectionMilestones: {[string]: boolean}?,
	vaultOverclockLevel: number?
): number
	local def = RelicConfig.ById[relicId]
	if not def then return 0 end
	local mutMult = MutationConfig.ComputeMultiplier(mutations)
	local rebMult = FormatUtil.GetRebirthMultiplier(rebirthLevel)
	local idxIncome, _ = FormatUtil.GetIndexBonuses(indexCount, collectionMilestones)
	local friendMult = 1 + math.min(5, friendCount) * GameConfig.FriendBonusPerFriend
	local passMult = FormatUtil.GetPassCashMultiplier(hasDoubleCash, hasVIP)
	local vaultMult = 1 + math.max(0, vaultOverclockLevel or 0) * 0.15
	return math.max(1, math.floor(def.BaseIncome * mutMult * rebMult * (1 + idxIncome) * friendMult * passMult * vaultMult + 0.5))
end

-- Canonical Black Market base value: BaseValue * MutationMult
function FormatUtil.GetRelicMarketValue(relicId: string, mutations: {string}?): number
	local def = RelicConfig.ById[relicId]
	if not def then return 10 end
	return math.floor(def.BaseValue * MutationConfig.ComputeMultiplier(mutations) + 0.5)
end

return FormatUtil
