--!strict
-- Shared formatting & economy math helpers

local RS = game:GetService("ReplicatedStorage")
local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local GameConfig = require(RS.Config.GameConfig)

local FormatUtil = {}

local SUFFIXES = {"", "K", "M", "B", "T", "Qa", "Qi"}

function FormatUtil.Cash(n: number): string
	local abs = math.abs(n)
	if abs < 1000 then
		return "$" .. tostring(math.floor(n + 0.5))
	end
	local tier = math.min(#SUFFIXES, math.floor(math.log10(abs) / 3) + 1)
	local scaled = n / (1000 ^ (tier - 1))
	return string.format("$%.2f%s", scaled, SUFFIXES[tier])
end

function FormatUtil.Number(n: number): string
	local abs = math.abs(n)
	if abs < 1000 then
		return tostring(math.floor(n + 0.5))
	end
	local tier = math.min(#SUFFIXES, math.floor(math.log10(abs) / 3) + 1)
	local scaled = n / (1000 ^ (tier - 1))
	return string.format("%.1f%s", scaled, SUFFIXES[tier])
end

function FormatUtil.Time(seconds: number): string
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

function FormatUtil.GetIndexBonuses(indexCount: number): (number, number)
	local incomeBonus = 0
	local luckBonus = 0
	for _, ms in GameConfig.IndexMilestones do
		if indexCount >= ms.Count then
			incomeBonus = ms.IncomeBonus
			luckBonus = ms.LuckBonus
		end
	end
	return incomeBonus, luckBonus
end

-- Canonical income/sec formula: BaseIncome * MutationMult * RebirthMult * (1 + IndexBonus) * FriendMult * PassMult
function FormatUtil.GetRelicIncomePerSec(
	relicId: string,
	mutations: {string}?,
	rebirthLevel: number,
	indexCount: number,
	friendCount: number,
	hasDoubleCash: boolean,
	hasVIP: boolean
): number
	local def = RelicConfig.ById[relicId]
	if not def then return 0 end
	local mutMult = MutationConfig.ComputeMultiplier(mutations)
	local rebMult = FormatUtil.GetRebirthMultiplier(rebirthLevel)
	local idxIncome, _ = FormatUtil.GetIndexBonuses(indexCount)
	local friendMult = 1 + math.min(5, friendCount) * GameConfig.FriendBonusPerFriend
	local passMult = (hasDoubleCash and 2.0 or 1.0) * (hasVIP and 1.25 or 1.0)
	return math.max(1, math.floor(def.BaseIncome * mutMult * rebMult * (1 + idxIncome) * friendMult * passMult + 0.5))
end

-- Canonical Black Market base value: BaseValue * MutationMult
function FormatUtil.GetRelicMarketValue(relicId: string, mutations: {string}?): number
	local def = RelicConfig.ById[relicId]
	if not def then return 10 end
	return math.floor(def.BaseValue * MutationConfig.ComputeMultiplier(mutations) + 0.5)
end

return FormatUtil
