--!strict
local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")

local Funnels = {}

function Funnels.NewSessionId(): string
	return HttpService:GenerateGUID(false)
end

function Funnels.LogStep(player: Player, funnelName: string, sessionId: string, step: number, stepName: string, customFields: {[string]: string}?)
	pcall(function()
		AnalyticsService:LogFunnelStepEvent(player, funnelName, sessionId, step, stepName, customFields)
	end)
end

return Funnels
