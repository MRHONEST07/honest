--!strict
-- Consolidated Server Analytics Module (Economy, Onboarding Funnel, Custom Events)

local AnalyticsService = game:GetService("AnalyticsService")

local Analytics = {}

Analytics.STEPS = {
	[1] = "JoinedAndBaseAssigned",
	[2] = "FirstRelicGrabbed",
	[3] = "FirstDeRustCompleted",
	[4] = "FirstPedestalPlaced",
	[5] = "FirstCashCollected",
	[6] = "FirstSpeedUpgradeBought",
	[7] = "FirstMidZoneOrRaid", -- kept verbatim for existing Creator Hub funnel continuity
	[8] = "FirstRaidOrBreach",
	[9] = "FirstRebirth",
	[10] = "FirstPurchase",
}

Analytics.MILESTONE_STEP_BY_NAME = {
	FirstRaidOrBreach = 8,
	FirstRebirth = 9,
	FirstPurchase = 10,
}

local completedByUser: {[number]: {[number]: boolean}} = {}

local function isFinitePositive(n: any): boolean
	return typeof(n) == "number" and n == n and n > 0 and n < math.huge
end

local function sanitizeBalance(n: any): number
	if typeof(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return math.floor(math.max(0, n))
end

local function sanitizeField(s: string?): string?
	if typeof(s) ~= "string" or #s == 0 then
		return nil
	end
	return string.sub(s, 1, 100)
end

function Analytics.LogSource(
	player: Player,
	currencyName: string,
	amount: number,
	endingBalance: number,
	transactionType: string,
	itemSku: string?,
	customFields: {[string]: string}?
)
	if not isFinitePositive(amount) then return end
	local safeBalance = sanitizeBalance(endingBalance)
	pcall(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Source,
			currencyName,
			math.floor(amount),
			safeBalance,
			transactionType,
			itemSku,
			customFields
		)
	end)
end

function Analytics.LogSink(
	player: Player,
	currencyName: string,
	amount: number,
	endingBalance: number,
	transactionType: string,
	itemSku: string?,
	customFields: {[string]: string}?
)
	if not isFinitePositive(amount) then return end
	local safeBalance = sanitizeBalance(endingBalance)
	pcall(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Sink,
			currencyName,
			math.floor(amount),
			safeBalance,
			transactionType,
			itemSku,
			customFields
		)
	end)
end

function Analytics.LogCustom(
	player: Player,
	eventName: string,
	value: number?,
	field1: string?,
	field2: string?,
	field3: string?
)
	local safeValue = (typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge) and value or 1
	local f1 = sanitizeField(field1)
	local f2 = sanitizeField(field2)
	local f3 = sanitizeField(field3)
	local fields: {[string]: string}? = nil
	if f1 or f2 or f3 then
		fields = {}
		if f1 then
			fields[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = f1
		end
		if f2 then
			fields[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = f2
		end
		if f3 then
			fields[Enum.AnalyticsCustomFieldKeys.CustomField03.Name] = f3
		end
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, eventName, safeValue, fields)
	end)
end

function Analytics.LogOnboardingStep(player: Player, step: number)
	local name = Analytics.STEPS[step]
	if not name then return end
	local map = completedByUser[player.UserId]
	if not map then
		map = {}
		completedByUser[player.UserId] = map
	end
	if map[step] then return end
	local ok = pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
	if ok then
		map[step] = true
	end
end

function Analytics.LogFunnelMilestone(player: Player, milestoneName: string, detail: string?)
	local step = Analytics.MILESTONE_STEP_BY_NAME[milestoneName]
	if step then
		Analytics.LogOnboardingStep(player, step)
	end
	Analytics.LogCustom(player, milestoneName, 1, detail)
end

function Analytics.ClearPlayer(userId: number)
	completedByUser[userId] = nil
end

return Analytics
