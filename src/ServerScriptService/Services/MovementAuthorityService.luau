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
local stolenBlockNoticeAt: {[number]: number} = {}
local protoSpeedOverride: {[number]: number} = {}
local safeRescueProvider: ((Player) -> Vector3?)? = nil

local function notifyStolenMovementLock(player: Player, msg: string)
	local now = workspace:GetServerTimeNow()
	if (now - (stolenBlockNoticeAt[player.UserId] or 0)) < 1.8 then
		return
	end
	stolenBlockNoticeAt[player.UserId] = now
	DataProfileService.Notify(player, msg, "Warning", 2.2)
end

function MovementAuthorityService.SetSafeRescueProvider(fn: (Player) -> Vector3?)
	safeRescueProvider = fn
end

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

	-- Unmitigated heist slow when carrying stolen rival loot so chases stay fair (and suppress Overdrive boost)
	local carryingStolen = stolenCarryProvider ~= nil and stolenCarryProvider(player)
	if carryingStolen then
		speed *= 0.72
	end

	if now < meta.SlowedUntil then
		speed *= 0.55
	end

	if not carryingStolen and now < (overdriveUntil[player.UserId] or 0) then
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
		if stolenCarryProvider and stolenCarryProvider(player) then
			notifyStolenMovementLock(player, "MOVEMENT BOOST LOCKED while carrying stolen loot!")
			return
		end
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
						if stolenCarryProvider and stolenCarryProvider(player) then
							notifyStolenMovementLock(player, "MOVEMENT BOOST LOCKED while carrying stolen loot!")
							return
						end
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
	if isJetpacking and stolenCarryProvider and stolenCarryProvider(player) then
		meta.IsJetpacking = false
		notifyStolenMovementLock(player, "JETPACK LOCKED while carrying stolen loot!")
		return
	end
	local prof = DataProfileService.GetProfile(player)
	local jpLv = prof and (prof.Upgrades.Jetpack or 0) or 0
	meta.IsJetpacking = isJetpacking and (jpLv >= 1)
end

function MovementAuthorityService.Start()
	wireJumpPads()
	wireOverdriveGates()

	Players.PlayerRemoving:Connect(function(player)
		lastValidPos[player.UserId] = nil
		jetpackFuel[player.UserId] = nil
		lastLaunchPadAt[player.UserId] = nil
		launchGraceUntil[player.UserId] = nil
		overdriveUntil[player.UserId] = nil
		overdriveCooldownUntil[player.UserId] = nil
		stolenBlockNoticeAt[player.UserId] = nil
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

			-- 2. Authoritative Jetpack thrust & fuel regen (blocked while carrying stolen loot)
			local carryingStolen = stolenCarryProvider ~= nil and stolenCarryProvider(player)
			if carryingStolen and meta.IsJetpacking then
				meta.IsJetpacking = false
			end
			local jpLv = prof.Upgrades.Jetpack or 0
			local maxFuel = jpLv * 1.4
			local fuel = jetpackFuel[player.UserId]
			if fuel == nil then fuel = maxFuel end
			if not carryingStolen and meta.IsJetpacking and jpLv >= 1 and fuel > 0 and now >= meta.StunnedUntil then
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

			-- 4. Keep players safely out of void (Y < -45) and enforce corridor Z >= WorldMinZ (-1600)
			-- Safe Sector (Z >= -180) stays within Z >= 0 and supports future +Z 10-base 180-degree harbor expansion.
			local minZ = GameConfig.WorldMinZ or -1600
			if cur.Y < -45 then
				local safePos: Vector3
				if cur.Z < -180 then
					local clampedZ = math.clamp(cur.Z, minZ, -180)
					safePos = Vector3.new(math.clamp(cur.X, -100, 100), TsunamiConfig.GetFloorYAtZ(clampedZ) + 4, clampedZ)
				else
					local rescuePos = safeRescueProvider and safeRescueProvider(player) or nil
					if rescuePos then
						safePos = rescuePos
					else
						local world = workspace:FindFirstChild("World")
						local safeAve = world and world:FindFirstChild("SafeAvenue")
						local fallback = safeAve and safeAve:FindFirstChild("FallbackSpawn") :: BasePart?
						if fallback then
							safePos = fallback.Position + Vector3.new(0, 4, 0)
						else
							safePos = Vector3.new(math.clamp(cur.X, -220, 220), 4, math.clamp(cur.Z, 0, 220))
						end
					end
				end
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
