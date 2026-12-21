--!strict
-- Server-Authoritative Movement, Speed Validation, Shield Collision Integrity & Jump/Updraft Pads

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local UpgradeConfig = require(RS.Config.UpgradeConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local DataProfileService = require(script.Parent.DataProfileService)

local MovementAuthorityService = {}

local lastValidPos: {[number]: Vector3} = {}
local carryPenaltyProvider: ((Player) -> number)? = nil
local stolenCarryProvider: ((Player) -> boolean)? = nil
local jetpackFuel: {[number]: number} = {}
local lastLaunchPadAt: {[number]: number} = {}
local launchGraceUntil: {[number]: number} = {}
local overdriveUntil: {[number]: number} = {}
local overdriveCooldownUntil: {[number]: number} = {}
local chuteRideUntil: {[number]: number} = {}
local protoSpeedOverride: {[number]: number} = {}

function MovementAuthorityService.SetPrototypeSpeedOverride(player: Player, speedLevel: number?)
	if not RunService:IsStudio() then
		return
	end
	if speedLevel == nil then
		protoSpeedOverride[player.UserId] = nil
	else
		protoSpeedOverride[player.UserId] = math.clamp(math.floor(speedLevel), 0, 40)
	end
	MovementAuthorityService.ApplyAuthorizedStats(player)
end

function MovementAuthorityService.SetCarryPenaltyProvider(fn: (Player) -> number)
	carryPenaltyProvider = fn
end

function MovementAuthorityService.SetStolenCarryProvider(fn: (Player) -> boolean)
	stolenCarryProvider = fn
end

function MovementAuthorityService.ComputeAuthorizedSpeed(player: Player): number
	local prof = DataProfileService.GetProfile(player)
	local meta = DataProfileService.GetMeta(player)
	if not prof or not meta then return 17.5 end

	local now = workspace:GetServerTimeNow()
	if now < meta.StunnedUntil then
		return 0
	end

	local speedLv = prof.Upgrades.Speed or 0
	if RunService:IsStudio() then
		local ov = protoSpeedOverride[player.UserId]
		if ov ~= nil then
			speedLv = ov
		end
	end
	local baseSpeed = UpgradeConfig.GetBaseWalkSpeed(speedLv, meta.IsSprinting)
	if prof.OwnedPasses.StarterPack then
		baseSpeed *= 1.15
	end

	-- Apply relic carry weight slow, mitigated by Exoskeleton upgrade (-20% penalty per lv)
	local rawPenalty = carryPenaltyProvider and carryPenaltyProvider(player) or 0
	local exoLv = prof.Upgrades.Exoskeleton or 0
	local effectivePenalty = rawPenalty * math.max(0, 1 - exoLv * 0.20)
	local speed = baseSpeed * (1 - effectivePenalty)

	-- Unmitigated heist slow when carrying stolen rival loot so chases stay fair
	if stolenCarryProvider and stolenCarryProvider(player) then
		speed *= 0.88
	end

	if now < meta.SlowedUntil then
		speed *= 0.55
	end

	if now < (overdriveUntil[player.UserId] or 0) then
		speed *= 1.35
	end

	return math.clamp(speed, 6, 130)
end

function MovementAuthorityService.ApplyAuthorizedStats(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then return end

	local authorizedSpeed = MovementAuthorityService.ComputeAuthorizedSpeed(player)
	if math.abs(hum.WalkSpeed - authorizedSpeed) > 0.2 then
		hum.WalkSpeed = authorizedSpeed
	end
	root:SetAttribute("AuthorizedWalkSpeed", authorizedSpeed)
	root:SetAttribute("JetpackFuel", jetpackFuel[player.UserId] or 0)
end

function MovementAuthorityService.AllowTeleport(player: Player, targetPos: Vector3)
	lastValidPos[player.UserId] = targetPos
end

function MovementAuthorityService.GrantLaunchGrace(player: Player, durationSec: number?)
	local deadline = workspace:GetServerTimeNow() + (durationSec or 1.5)
	launchGraceUntil[player.UserId] = math.max(launchGraceUntil[player.UserId] or 0, deadline)
end

function MovementAuthorityService.GrantOverdrive(player: Player, durationSec: number?)
	local deadline = workspace:GetServerTimeNow() + (durationSec or 12)
	overdriveUntil[player.UserId] = math.max(overdriveUntil[player.UserId] or 0, deadline)
	MovementAuthorityService.ApplyAuthorizedStats(player)
end

local function wireOverdriveGates()
	local world = workspace:FindFirstChild("World")
	local z6 = world and world:FindFirstChild("Zone6_SingularityVault")
	local layout = z6 and z6:FindFirstChild("Layout")
	local trigger = layout and layout:FindFirstChild("OverdriveGateTrigger", true)
	local prompt = trigger and trigger:FindFirstChild("OverdriveGatePrompt") :: ProximityPrompt?
	if not prompt or not trigger:IsA("BasePart") then return end

	prompt.Triggered:Connect(function(player: Player)
		local now = workspace:GetServerTimeNow()
		local cd = overdriveCooldownUntil[player.UserId] or 0
		if now < cd then
			DataProfileService.Notify(player, string.format("Singularity Gate recharging (%ds left)!", math.ceil(cd - now)), "Info", 2.5)
			return
		end
		overdriveCooldownUntil[player.UserId] = now + 45
		MovementAuthorityService.GrantOverdrive(player, 12)
		DataProfileService.FireVFX(player, "OverdriveBoost", trigger.Position)
		DataProfileService.Notify(player, "SINGULARITY OVERDRIVE! +35% Escape Speed for 12s - SPRINT HOME!", "Success", 4.5)
	end)
end

local function wireJumpPads()
	local world = workspace:FindFirstChild("World")
	if not world then return end

	for _, zoneFolder in world:GetChildren() do
		local layout = zoneFolder:FindFirstChild("Layout")
		local pads = layout and layout:FindFirstChild("JumpBoostPads")
		if not pads then continue end

		for _, pad in pads:GetChildren() do
			if pad:IsA("BasePart") then
				local launchVel = pad:GetAttribute("LaunchVelocity")
				if typeof(launchVel) == "Vector3" then
					pad.Touched:Connect(function(hit)
						local char = hit.Parent
						local player = char and Players:GetPlayerFromCharacter(char)
						if not player then return end
						local now = workspace:GetServerTimeNow()
						if (now - (lastLaunchPadAt[player.UserId] or 0)) < 0.7 then return end
						lastLaunchPadAt[player.UserId] = now
							local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
							if root then
								root.AssemblyLinearVelocity = launchVel
								MovementAuthorityService.GrantLaunchGrace(player, 1.5)
								DataProfileService.FireVFX(player, "JumpPadBoost", pad.Position)
							end
					end)
				end
			end
		end
	end
end

function MovementAuthorityService.SetSprint(player: Player, isSprinting: boolean)
	local meta = DataProfileService.GetMeta(player)
	if not meta then return end
	meta.IsSprinting = isSprinting
	MovementAuthorityService.ApplyAuthorizedStats(player)
end

function MovementAuthorityService.SetJetpack(player: Player, isJetpacking: boolean)
	local meta = DataProfileService.GetMeta(player)
	if not meta then return end
	local prof = DataProfileService.GetProfile(player)
	local jpLv = prof and (prof.Upgrades.Jetpack or 0) or 0
	meta.IsJetpacking = isJetpacking and (jpLv >= 1)
end

local function wireReturnChute()
	local world = workspace:FindFirstChild("World")
	local z6 = world and world:FindFirstChild("Zone6_SingularityVault")
	local layout = z6 and z6:FindFirstChild("Layout")
	local chute = layout and layout:FindFirstChild("ReturnChute")
	local trigger = chute and chute:FindFirstChild("ChuteLaunchTrigger")
	if not trigger or not trigger:IsA("BasePart") then return end

	trigger.Touched:Connect(function(hit)
		local char = hit.Parent
		local player = char and Players:GetPlayerFromCharacter(char)
		if not player then return end
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then return end
		local now = workspace:GetServerTimeNow()
		if now < (chuteRideUntil[player.UserId] or 0) then return end
		local pos = root.Position
		if pos.Z > -1440 or pos.X < 95 or pos.Y < 36 then return end

		chuteRideUntil[player.UserId] = now + TsunamiConfig.Chute.RideDurationCap
		MovementAuthorityService.GrantLaunchGrace(player, TsunamiConfig.Chute.RideDurationCap)
		root:SetAttribute("InReturnChute", true)
		DataProfileService.FireVFX(player, "ReturnChuteStart", pos)
		DataProfileService.Notify(player, "ZONE 6 EXPRESS CHUTE! Hold tight — incoming exit ambush zone!", "Info", 3.2)
	end)
end

function MovementAuthorityService.Start()
	wireJumpPads()
	wireOverdriveGates()
	wireReturnChute()

	Players.PlayerRemoving:Connect(function(player)
		lastValidPos[player.UserId] = nil
		jetpackFuel[player.UserId] = nil
		lastLaunchPadAt[player.UserId] = nil
		launchGraceUntil[player.UserId] = nil
		overdriveUntil[player.UserId] = nil
		overdriveCooldownUntil[player.UserId] = nil
		chuteRideUntil[player.UserId] = nil
		protoSpeedOverride[player.UserId] = nil
	end)

	-- Server-Authoritative Heartbeat enforcement (speed cap, jetpack lift, anti-teleport, shield intrusion check)
	RunService.Heartbeat:Connect(function(dt: number)
		local now = workspace:GetServerTimeNow()
		for _, player in Players:GetPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local prof = DataProfileService.GetProfile(player)
			local meta = DataProfileService.GetMeta(player)
			if not root or not hum or not prof or not meta then continue end

			-- 1. Enforce authoritative WalkSpeed
			MovementAuthorityService.ApplyAuthorizedStats(player)

			-- 2. Authoritative Jetpack thrust & fuel regen
			local jpLv = prof.Upgrades.Jetpack or 0
			local maxFuel = jpLv * 1.4
			local fuel = jetpackFuel[player.UserId]
			if fuel == nil then fuel = maxFuel end
			if meta.IsJetpacking and jpLv >= 1 and fuel > 0 and now >= meta.StunnedUntil then
				fuel = math.max(0, fuel - dt)
				local curVel = root.AssemblyLinearVelocity
				if curVel.Y < 26 then
					root.AssemblyLinearVelocity = Vector3.new(curVel.X, math.min(28, curVel.Y + 95 * dt), curVel.Z)
				end
			else
				fuel = math.min(maxFuel, fuel + dt * 0.75)
			end
			jetpackFuel[player.UserId] = fuel
			root:SetAttribute("JetpackFuel", fuel)
			root:SetAttribute("JetpackMaxFuel", maxFuel)

			-- 3. Anti-speedhack / anti-teleport sanity check (generous tolerance for jump pads & grapple)
			local prev = lastValidPos[player.UserId]
			local cur = root.Position
			if prev then
				local horizDist = Vector3.new(cur.X - prev.X, 0, cur.Z - prev.Z).Magnitude
				local maxAllowed = math.max(95, (hum.WalkSpeed + 35)) * math.max(dt, 0.05) + 18
				if horizDist > maxAllowed and (now - (lastLaunchPadAt[player.UserId] or 0)) > 1.5 and now >= (launchGraceUntil[player.UserId] or 0) then
					root.CFrame = CFrame.new(prev)
					cur = prev
				end
			end

			-- 4. Track active Return Chute rides & prevent reverse entry
			local curRideEnd = chuteRideUntil[player.UserId] or 0
			local isRidingChute = now < curRideEnd
			if isRidingChute and cur.Z >= -56 then
				chuteRideUntil[player.UserId] = 0
				isRidingChute = false
				root:SetAttribute("InReturnChute", false)
			elseif not isRidingChute and root:GetAttribute("InReturnChute") == true then
				root:SetAttribute("InReturnChute", false)
			end
			if not isRidingChute and TsunamiConfig.IsInChuteVolume(cur) then
				local ejectPos = (cur.Z > -110)
					and Vector3.new(TsunamiConfig.Chute.CenterX, 3.5, TsunamiConfig.Chute.LandingPos.Z)
					or Vector3.new(98, TsunamiConfig.GetFloorYAtZ(cur.Z) + 4, cur.Z)
				root.CFrame = CFrame.new(ejectPos)
				root.AssemblyLinearVelocity = Vector3.zero
				DataProfileService.Notify(player, "ONE-WAY CHUTE! Enter from Zone 6 Summit!", "Warning", 2.8)
				cur = ejectPos
			end

			-- 5. Keep players safely out of void (Y < -45) and enforce corridor Z >= WorldMinZ (-1600)
			local minZ = GameConfig.WorldMinZ or -1600
			if cur.Y < -45 then
				local clampedZ = math.clamp(cur.Z, minZ, 40)
				local clampedX = (clampedZ < -180) and math.clamp(cur.X, -100, 100) or math.clamp(cur.X, -290, 290)
				local safePos = Vector3.new(clampedX, TsunamiConfig.GetFloorYAtZ(clampedZ) + 4, clampedZ)
				root.CFrame = CFrame.new(safePos)
				root.AssemblyLinearVelocity = Vector3.zero
				cur = safePos
			elseif cur.Z < minZ then
				local safePos = Vector3.new(math.clamp(cur.X, -100, 100), TsunamiConfig.GetFloorYAtZ(minZ) + 4, minZ)
				root.CFrame = CFrame.new(safePos)
				root.AssemblyLinearVelocity = Vector3.zero
				cur = safePos
			end

			lastValidPos[player.UserId] = cur
		end
	end)
end

return MovementAuthorityService
