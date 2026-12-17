--!strict
-- Interactive Steal-an-Egg Style Speed Treadmill Service
-- Players can jog on any Base or Plaza Treadmill to train Speed XP and level up Speed for FREE,
-- OR tap [E] on the treadmill console to buy the next Speed level instantly with Cash!

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local UpgradeConfig = require(RS.Config.UpgradeConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local UpgradeShopService = require(script.Parent.UpgradeShopService)
local OnboardingAnalytics = require(SSS.Analytics.Onboarding)
local CustomAnalytics = require(SSS.Analytics.Custom)

local TreadmillService = {}

type TreadmillEntry = {
	Model: Model,
	Belt: BasePart,
	Stripes: {BasePart},
	BaseCFrame: CFrame,
	OwnerBaseModel: Model?, -- nil for shared Plaza Gym treadmills; Base_X Model for private base treadmills!
	Phase: number,
}

local treadmills: {TreadmillEntry} = {}
local lastTrainTick: {[number]: number} = {}

function TreadmillService.GetRequiredXP(speedLevel: number): number
	return 10 + speedLevel * 8
end

local function registerTreadmill(model: Model, ownerBase: Model?)
	local belt = model:FindFirstChild("BeltDeck") :: BasePart?
	if not belt then return end
	local stripes: {BasePart} = {}
	for _, c in model:GetChildren() do
		if c:IsA("BasePart") and c.Name:find("BeltStripe_") then
			table.insert(stripes, c)
		end
	end
	table.insert(treadmills, {
		Model = model,
		Belt = belt,
		Stripes = stripes,
		BaseCFrame = belt.CFrame,
		OwnerBaseModel = ownerBase,
		Phase = 0,
	})
end

local function awardTreadmillStep(player: Player, beltPos: Vector3)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local speedDef = UpgradeConfig.Upgrades.Speed
	local curLv = prof.Upgrades.Speed or 0
	if speedDef.MaxLevel > 0 and curLv >= speedDef.MaxLevel then
		return
	end

	local xpGain = (prof.OwnedPasses.VIP or prof.OwnedPasses.StarterPack) and 2 or 1
	prof.SpeedTrainXP = (prof.SpeedTrainXP or 0) + xpGain
	local needed = TreadmillService.GetRequiredXP(curLv)

	local fc = RS.Remotes:FindFirstChild("FloatingCash") :: RemoteEvent?
	if prof.SpeedTrainXP >= needed then
		prof.SpeedTrainXP = 0
		prof.Upgrades.Speed = curLv + 1
		MovementAuthorityService.ApplyAuthorizedStats(player)
		CustomAnalytics.Log(player, "TreadmillSpeedLevelUp", curLv + 1)

		if fc then
			fc:FireClient(player, beltPos + Vector3.new(0, 4.5, 0), "SPEED LV." .. tostring(curLv + 1) .. " UP!")
		end
		local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
		if vfx then vfx:FireClient(player, "UpgradeBought", "Speed") end

		if prof.Upgrades.Speed >= 1 and prof.OnboardingStep < 6 then
			prof.OnboardingStep = 6
			OnboardingAnalytics.LogStep(player, 6)
			local ob = RS.Remotes:FindFirstChild("OnboardingSync") :: RemoteEvent?
			if ob then ob:FireClient(player, 6, BaseService.GetPlayerBaseIndex(player)) end
			DataProfileService.Notify(player, "TREADMILL LEVEL UP! Speed Lv.1 (+18%)! Now outrun the Rookie Guards!", "Success", 5)
		else
			DataProfileService.Notify(player, string.format("TREADMILL LEVEL UP! Speed Lv.%d unlocked!", curLv + 1), "Success", 3.5)
		end
	else
		if fc then
			fc:FireClient(player, beltPos + Vector3.new(0, 3.6, 0), string.format("+%d SPEED (%d/%d)", xpGain, prof.SpeedTrainXP, needed))
		end
	end

	DataProfileService.SyncClient(player)
end

function TreadmillService.Start()
	table.clear(treadmills)
	local world = workspace:WaitForChild("World")

	-- Register all 12 Private Base Treadmills (strictly owner-only!)
	local bases = world:WaitForChild("Bases")
	for i = 1, 12 do
		local b = bases:FindFirstChild("Base_" .. i)
		local tm = b and b:FindFirstChild("SpeedTreadmill")
		if b and b:IsA("Model") and tm and tm:IsA("Model") then
			registerTreadmill(tm, b)
		end
	end

	-- Register Plaza Gym Treadmills (shared public gym)
	local gym = world:WaitForChild("SafeAvenue"):FindFirstChild("SpeedTreadmillGym")
	if gym then
		for _, tm in gym:GetChildren() do
			if tm:IsA("Model") then
				registerTreadmill(tm, nil)
			end
		end
	end

	-- Instant Cash Buy Prompt on Treadmill Console (enforce owner-only for Base treadmills!)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "TreadmillBuySpeedPrompt" then
			local console = prompt.Parent
			local tm = console and console.Parent
			local parentContainer = tm and tm.Parent
			if parentContainer and parentContainer:IsA("Model") and parentContainer.Name:find("Base_") then
				if parentContainer:GetAttribute("OwnerUserId") ~= player.UserId then
					DataProfileService.Notify(player, "Use YOUR own base's Treadmill (or the Central Plaza Gym)!", "Warning", 2.5)
					return
				end
			end
			UpgradeShopService.HandleBuyUpgrade(player, "Speed")
		end
	end)

	-- Animate Treadmill Belts & Detect Running Players (owner-only on Base treadmills!)
	RunService.Heartbeat:Connect(function(dt: number)
		local now = workspace:GetServerTimeNow()
		local players = Players:GetPlayers()

		for _, tm in treadmills do
			local ownerUserId = tm.OwnerBaseModel and tonumber(tm.OwnerBaseModel:GetAttribute("OwnerUserId")) or 0
			local anyRunner = false
			for _, p in players do
				-- Enforce strict ownership for private Base treadmills!
				if tm.OwnerBaseModel and ownerUserId ~= p.UserId then continue end
				local char = p.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not root then continue end
				local localPos = tm.BaseCFrame:PointToObjectSpace(root.Position)
				if math.abs(localPos.X) <= 3.0 and math.abs(localPos.Z) <= 4.6 and localPos.Y >= 0.2 and localPos.Y <= 6.0 then
					anyRunner = true
					if (now - (lastTrainTick[p.UserId] or 0)) >= 0.40 then
						lastTrainTick[p.UserId] = now
						awardTreadmillStep(p, tm.Belt.Position)
					end
				end
			end

			-- Scroll yellow belt stripes smoothly (faster when someone is jogging on it!)
			local beltSpeed = anyRunner and 11.0 or 3.2
			tm.Phase = (tm.Phase + dt * beltSpeed) % 8.0
			for idx, stripe in tm.Stripes do
				local zOff = -4.0 + ((tm.Phase + (idx - 1) * 2.0) % 8.0)
				stripe.CFrame = tm.BaseCFrame * CFrame.new(0, 0.24, zOff)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(p)
		lastTrainTick[p.UserId] = nil
	end)
end

return TreadmillService
