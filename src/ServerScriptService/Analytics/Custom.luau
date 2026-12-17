--!strict
local AnalyticsService = game:GetService("AnalyticsService")

local Custom = {}

function Custom.Log(player: Player, eventName: string, value: number?, field1: string?, field2: string?, field3: string?)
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

return Custom
