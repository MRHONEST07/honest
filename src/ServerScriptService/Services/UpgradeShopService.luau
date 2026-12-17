--!strict
-- 4 Core Upgrade Tracks Shop Server Logic + In-Base Shop ProximityPrompt

local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local UpgradeConfig = require(RS.Config.UpgradeConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local CurrencyAnalytics = require(SSS.Analytics.Currency)
local OnboardingAnalytics = require(SSS.Analytics.Onboarding)

local UpgradeShopService = {}

function UpgradeShopService.HandleBuyUpgrade(player: Player, upgradeId: string): boolean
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

	CurrencyAnalytics.LogSink(player, "Coins", cost, prof.Coins, Enum.AnalyticsEconomyTransactionType.Shop.Name, "Upgrade_" .. upgradeId)

	BaseService.RefreshBaseVisuals(player)
	MovementAuthorityService.ApplyAuthorizedStats(player)

	-- First Speed Lv.1 upgrade completes the 30-90s core onboarding climax!
	if upgradeId == "Speed" and prof.Upgrades.Speed >= 1 and prof.OnboardingStep < 6 then
		prof.OnboardingStep = 6
		OnboardingAnalytics.LogStep(player, 6)
		local ob = RS.Remotes:FindFirstChild("OnboardingSync") :: RemoteEvent?
		if ob then ob:FireClient(player, 6, BaseService.GetPlayerBaseIndex(player)) end
		DataProfileService.Notify(player, "SPEED BOOSTED (+18%)! Head deep into the Desert Canyon or Raid Rivals!", "Success", 5)
	else
		DataProfileService.Notify(player, string.format("Upgraded %s to Lv.%d!", def.Name, curLv + 1), "Success", 3)
	end

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then vfx:FireClient(player, "UpgradeBought", upgradeId) end

	DataProfileService.SyncClient(player)
	return true
end

function UpgradeShopService.Start()
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "UpgradeShopPrompt" then
			local term = prompt.Parent
			local base = term and term.Parent
			if base and base:IsA("Model") and base.Name:find("Base_") then
				if base:GetAttribute("OwnerUserId") ~= player.UserId then
					DataProfileService.Notify(player, "Use the Upgrade Terminal inside YOUR own base!", "Warning", 2.5)
					return
				end
			end
			local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
			if vfx then vfx:FireClient(player, "OpenPanel", "Upgrades") end
		end
	end)
end

return UpgradeShopService
