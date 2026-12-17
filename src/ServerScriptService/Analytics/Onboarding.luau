--!strict
local AnalyticsService = game:GetService("AnalyticsService")

local Onboarding = {}

Onboarding.STEPS = {
	[1] = "JoinedAndBaseAssigned",
	[2] = "FirstRelicGrabbed",
	[3] = "FirstDeRustCompleted",
	[4] = "FirstPedestalPlaced",
	[5] = "FirstCashCollected",
	[6] = "FirstSpeedUpgradeBought",
	[7] = "FirstMidZoneOrRaid",
}

local completedByUser: {[number]: {[number]: boolean}} = {}

function Onboarding.LogStep(player: Player, step: number)
	local name = Onboarding.STEPS[step]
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

function Onboarding.ClearPlayer(userId: number)
	completedByUser[userId] = nil
end

return Onboarding
