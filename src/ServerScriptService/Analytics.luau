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
	[7] = "FirstMidZoneOrRaid",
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

function Analytics.LogSource(
	player: Player,
	currencyName: string,
	amount: number,
	endingBalance: number,
	transactionType: string,
	itemSku: string?,
	customFields: {[string]: string}?
)
	if amount <= 0 then return end
	pcall(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Source,
			currencyName,
			math.floor(amount),
			math.floor(math.max(0, endingBalance)),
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
	if amount <= 0 then return end
	pcall(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Sink,
			currencyName,
			math.floor(amount),
			math.floor(math.max(0, endingBalance)),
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
	local fields: {[string]: string}? = nil
	if field1 or field2 or field3 then
		fields = {}
		if field1 then
			fields[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = field1
		end
		if field2 then
			fields[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = field2
		end
		if field3 then
			fields[Enum.AnalyticsCustomFieldKeys.CustomField03.Name] = field3
		end
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, eventName, value or 1, fields)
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
	map[step] = true
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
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
