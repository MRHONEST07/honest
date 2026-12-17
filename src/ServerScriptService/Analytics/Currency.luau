--!strict
local AnalyticsService = game:GetService("AnalyticsService")

local Currency = {}

function Currency.LogSource(player: Player, currencyName: string, amount: number, endingBalance: number, transactionType: string, itemSku: string?, customFields: {[string]: string}?)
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

function Currency.LogSink(player: Player, currencyName: string, amount: number, endingBalance: number, transactionType: string, itemSku: string?, customFields: {[string]: string}?)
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

return Currency
