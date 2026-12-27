--!strict
-- Server-Authoritative Movement, Speed/Fly/Noclip Validation & Jump/Updraft Pads

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local UpgradeConfig = require(RS.Config.UpgradeConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local DataProfileService = require(script.Parent.DataProfileService)

local MovementAuthorityService = {}

local lastValidPos: {[number]: Vector3} = {}
local lastCharByUser: {[number]: Model} = {}
local moveBudget: {[number]: number} = {}
local vertBudget: {[number]: number} = {}
local airborneClimbTime: {[number]: number} = {}
local lastAttrSpeed: {[number]: number} = {}
local lastAttrFuel: {[number]: number} = {}
local lastAttrMaxFuel: {[number]: number} = {}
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
local wiredInstances: {[Instance]: boolean} = setmetatable({}, {__mode = "k"}) :: any
local shieldWalls: {BasePart} = {}
local shieldRayParams = RaycastParams.new()
shieldRayParams.FilterType = Enum.RaycastFilterType.Include
local started = false

local MAX_HORIZ_BURST = 24.0
local MAX_VERT_BURST = 16.0
local MAX_GRACE_SPEED = 165.0
local MAX_AIR_CLIMB_SEC = 1.25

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

	-- Apply relic carry weight slow, mitigated by Exoskeleton Lv.1-5 (-20%/lv)
	-- Lv.6-15 unlock Heavy-Haul Sprint Boost (+3.5%/lv up to +35% while carrying non-stolen relics)
	local rawPenalty = carryPenaltyProvider and carryPenaltyProvider(player) or 0
	local exoLv = prof.Upgrades.Exoskeleton or 0
	local effectivePenalty = rawPenalty * math.max(0, 1 - exoLv * 0.20)
	local speed = baseSpeed * (1 - effectivePenalty)

	-- Unmitigated heist slow when carrying stolen rival loot so chases stay fair (and suppress Overdrive & Heavy-Haul boost)
	local carryingStolen = stolenCarryProvider ~= nil and stolenCarryProvider(player)
	if carryingStolen then
		speed *= 0.72
	elseif rawPenalty > 0 and exoLv > 5 then
		local haulBonus = math.min(0.35, (exoLv - 5) * 0.035)
		speed *= (1 + haulBonus)
	end

	if now < meta.SlowedUntil then
		speed *= 0.55
	end

	if not carryingStolen and now < (overdriveUntil[player.UserId] or 0) then
		speed *= 1.35
	end

	return math.clamp(speed, 6, 130)
end

function MovementAuthorityService.ApplyAuthorizedStats(player: Player, skipFuelAttr: boolean?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then return end

	local uid = player.UserId
	local authorizedSpeed = MovementAuthorityService.ComputeAuthorizedSpeed(player)
	if math.abs(hum.WalkSpeed - authorizedSpeed) > 0.2 then
		hum.WalkSpeed = authorizedSpeed
	end
	if math.abs((lastAttrSpeed[uid] or -1) - authorizedSpeed) > 0.1 then
		lastAttrSpeed[uid] = authorizedSpeed
		root:SetAttribute("AuthorizedWalkSpeed", authorizedSpeed)
	end
	if not skipFuelAttr then
		local fuel = jetpackFuel[uid] or 0
		if math.abs((lastAttrFuel[uid] or -1) - fuel) > 0.05 then
			lastAttrFuel[uid] = fuel
			root:SetAttribute("JetpackFuel", fuel)
		end
	end
end

function MovementAuthorityService.AllowTeleport(player: Player, targetPos: Vector3)
	local uid = player.UserId
	lastValidPos[uid] = targetPos
	moveBudget[uid] = MAX_HORIZ_BURST
	vertBudget[uid] = MAX_VERT_BURST
	airborneClimbTime[uid] = 0
end

function MovementAuthorityService.ResetCharacterTracking(player: Player)
	local uid = player.UserId
	lastValidPos[uid] = nil
	lastCharByUser[uid] = nil
	moveBudget[uid] = MAX_HORIZ_BURST
	vertBudget[uid] = MAX_VERT_BURST
	airborneClimbTime[uid] = 0
	lastLaunchPadAt[uid] = nil
	launchGraceUntil[uid] = nil
	lastAttrSpeed[uid] = nil
	lastAttrFuel[uid] = nil
	lastAttrMaxFuel[uid] = nil
	local meta = DataProfileService.GetMeta(player)
	if meta then
		meta.IsJetpacking = false
	end
end

function MovementAuthorityService.ResetForRebirth(player: Player)
	local uid = player.UserId
	overdriveUntil[uid] = nil
	overdriveCooldownUntil[uid] = nil
	jetpackFuel[uid] = 0
	lastAttrFuel[uid] = nil
	lastAttrMaxFuel[uid] = nil
	local meta = DataProfileService.GetMeta(player)
	if meta then
		meta.IsJetpacking = false
	end
	MovementAuthorityService.ApplyAuthorizedStats(player)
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

local function refreshShieldWallCache(world: Instance)
	table.clear(shieldWalls)
	for _, desc in world:GetDescendants() do
		if desc:IsA("BasePart") and (desc.Name == "ShieldWall" or desc.Name == "LaserShieldWall") then
			table.insert(shieldWalls, desc)
		end
	end
	shieldRayParams.FilterDescendantsInstances = shieldWalls
end

local function wireOverdriveGates(world: Instance)
	local z6 = world:FindFirstChild("Zone6_SingularityVault")
	local layout = z6 and z6:FindFirstChild("Layout")
	local trigger = layout and layout:FindFirstChild("OverdriveGateTrigger", true)
	local prompt = trigger and trigger:FindFirstChild("OverdriveGatePrompt") :: ProximityPrompt?
	if not prompt or not trigger or not trigger:IsA("BasePart") or wiredInstances[prompt] then return end
	wiredInstances[prompt] = true

	prompt.Triggered:Connect(function(player: Player)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then return end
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

local function wireSinglePad(pad: Instance)
	if not pad:IsA("BasePart") or wiredInstances[pad] then return end
	local launchVel = pad:GetAttribute("LaunchVelocity")
	if typeof(launchVel) ~= "Vector3" then return end
	wiredInstances[pad] = true

	pad.Touched:Connect(function(hit)
		local char = hit.Parent
		local player = char and Players:GetPlayerFromCharacter(char)
		if not player then return end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then return end
		local meta = DataProfileService.GetMeta(player)
		local now = workspace:GetServerTimeNow()
		if meta and now < meta.StunnedUntil then return end
		if stolenCarryProvider and stolenCarryProvider(player) then
			notifyStolenMovementLock(player, "MOVEMENT BOOST LOCKED while carrying stolen loot!")
			return
		end
		if (now - (lastLaunchPadAt[player.UserId] or 0)) < 0.7 then return end
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then return end
		lastLaunchPadAt[player.UserId] = now
		root.AssemblyLinearVelocity = launchVel
		MovementAuthorityService.GrantLaunchGrace(player, 1.5)
		DataProfileService.FireVFX(player, "JumpPadBoost", pad.Position)
	end)
end

local function wireJumpPads(world: Instance)
	for _, zoneFolder in world:GetChildren() do
		local layout = zoneFolder:FindFirstChild("Layout")
		local pads = layout and layout:FindFirstChild("JumpBoostPads")
		if pads then
			for _, pad in pads:GetChildren() do
				wireSinglePad(pad)
			end
		end
	end
end

local function bindWorld(world: Instance)
	wireJumpPads(world)
	wireOverdriveGates(world)
	refreshShieldWallCache(world)
	world.ChildAdded:Connect(function()
		task.defer(function()
			wireJumpPads(world)
			wireOverdriveGates(world)
			refreshShieldWallCache(world)
		end)
	end)
end

function MovementAuthorityService.SetSprint(player: Player, isSprinting: boolean)
	local meta = DataProfileService.GetMeta(player)
	if not meta then return end
	local flag = isSprinting == true
	if meta.IsSprinting == flag then return end
	meta.IsSprinting = flag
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
	local nextState = (isJetpacking == true) and (jpLv >= 1)
	if meta.IsJetpacking == nextState then return end
	meta.IsJetpacking = nextState
end

local function crossesLockedEnemyShield(player: Player, prevPos: Vector3, curPos: Vector3): boolean
	if #shieldWalls == 0 then return false end
	local delta = curPos - prevPos
	if delta.Magnitude < 0.2 then return false end
	local hit = workspace:Raycast(prevPos, delta, shieldRayParams)
	if not hit or not hit.Instance or not hit.Instance:IsA("BasePart") then
		return false
	end
	local wall = hit.Instance :: BasePart
	if not wall.CanCollide then return false end
	-- Walk up to the base model holding OwnerUserId / ShieldProtected
	local cur: Instance? = wall.Parent
	while cur and cur ~= workspace do
		local ownerAttr = cur:GetAttribute("OwnerUserId")
		if ownerAttr ~= nil then
			local ownerId = tonumber(ownerAttr) or 0
			local protected = cur:GetAttribute("ShieldProtected") == true
			if protected and ownerId ~= 0 and ownerId ~= player.UserId then
				return true
			end
			return false
		end
		cur = cur.Parent
	end
	return false
end

function MovementAuthorityService.Start()
	if started then return end
	started = true

	local world = workspace:FindFirstChild("World")
	if world then
		bindWorld(world)
	else
		task.spawn(function()
			local w = workspace:WaitForChild("World", 20)
			if w then
				bindWorld(w)
			end
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		local uid = player.UserId
		lastValidPos[uid] = nil
		lastCharByUser[uid] = nil
		moveBudget[uid] = nil
		vertBudget[uid] = nil
		airborneClimbTime[uid] = nil
		lastAttrSpeed[uid] = nil
		lastAttrFuel[uid] = nil
		lastAttrMaxFuel[uid] = nil
		jetpackFuel[uid] = nil
		lastLaunchPadAt[uid] = nil
		launchGraceUntil[uid] = nil
		overdriveUntil[uid] = nil
		overdriveCooldownUntil[uid] = nil
		stolenBlockNoticeAt[uid] = nil
		protoSpeedOverride[uid] = nil
	end)

	-- Server-Authoritative Heartbeat enforcement (speed budget, jetpack lift, vertical/noclip checks, relative void rescue)
	RunService.Heartbeat:Connect(function(dt: number)
		local now = workspace:GetServerTimeNow()
		local effDt = math.clamp(dt, 0.005, 0.25)
		local safeHarborZ = GameConfig.SafeHarborZ or -180
		local minZ = GameConfig.WorldMinZ or -4020

		for _, player in Players:GetPlayers() do
			local uid = player.UserId
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local prof = DataProfileService.GetProfile(player)
			local meta = DataProfileService.GetMeta(player)
			if not char or not root or not hum or not prof or not meta or hum.Health <= 0 then
				continue
			end

			-- Detect character swap/respawn automatically so stale lastValidPos never snaps players back across the map
			if lastCharByUser[uid] ~= char then
				lastCharByUser[uid] = char
				lastValidPos[uid] = root.Position
				moveBudget[uid] = MAX_HORIZ_BURST
				vertBudget[uid] = MAX_VERT_BURST
				airborneClimbTime[uid] = 0
				lastAttrSpeed[uid] = nil
				lastAttrFuel[uid] = nil
				lastAttrMaxFuel[uid] = nil
			end

			-- 1. Enforce authoritative WalkSpeed (skip redundant fuel attr write here)
			MovementAuthorityService.ApplyAuthorizedStats(player, true)

			-- 2. Authoritative Jetpack thrust & fuel regen (blocked while carrying stolen loot)
			local carryingStolen = stolenCarryProvider ~= nil and stolenCarryProvider(player)
			if carryingStolen and meta.IsJetpacking then
				meta.IsJetpacking = false
			end
			local jpLv = prof.Upgrades.Jetpack or 0
			local maxFuel = jpLv * 1.4
			local fuel = jetpackFuel[uid]
			if fuel == nil then fuel = maxFuel end
			local thrusting = false
			if not carryingStolen and meta.IsJetpacking and jpLv >= 1 and fuel > 0 and now >= meta.StunnedUntil then
				thrusting = true
				fuel = math.max(0, fuel - effDt)
				local curVel = root.AssemblyLinearVelocity
				if curVel.Y < 26 then
					root.AssemblyLinearVelocity = Vector3.new(curVel.X, math.min(28, curVel.Y + 95 * effDt), curVel.Z)
				end
			else
				local regenRate = 0.75 + math.max(0, jpLv - 1) * 0.12
				fuel = math.min(maxFuel, fuel + effDt * regenRate)
			end
			jetpackFuel[uid] = fuel
			if math.abs((lastAttrFuel[uid] or -1) - fuel) > 0.05 then
				lastAttrFuel[uid] = fuel
				root:SetAttribute("JetpackFuel", fuel)
			end
			if math.abs((lastAttrMaxFuel[uid] or -1) - maxFuel) > 0.05 then
				lastAttrMaxFuel[uid] = maxFuel
				root:SetAttribute("JetpackMaxFuel", maxFuel)
			end

			-- 3. Sliding-window speed budget + vertical anti-fly + locked-shield noclip check
			local prev = lastValidPos[uid]
			local cur = root.Position
			if prev then
				local inGrace = (now - (lastLaunchPadAt[uid] or 0)) <= 1.5 or now < (launchGraceUntil[uid] or 0)
				local authSpeed = lastAttrSpeed[uid] or MovementAuthorityService.ComputeAuthorizedSpeed(player)
				local horizDist = Vector3.new(cur.X - prev.X, 0, cur.Z - prev.Z).Magnitude
				local dy = cur.Y - prev.Y

				local maxAllowedRate = inGrace and math.max(authSpeed * 1.5, MAX_GRACE_SPEED) or math.max(authSpeed * 1.35, 24.0)
				local maxBurst = inGrace and 42.0 or MAX_HORIZ_BURST
				local hBudget = math.min(maxBurst, (moveBudget[uid] or maxBurst) + maxAllowedRate * effDt)
				local rolledBack = false

				if horizDist > hBudget then
					rolledBack = true
				else
					moveBudget[uid] = hBudget - horizDist
				end

				-- Vertical climb / fly envelope check (ignore climbing ladders, swimming, jetpack thrust, or launch grace)
				if not rolledBack then
					local state = hum:GetState()
					local grounded = hum.FloorMaterial ~= Enum.Material.Air
					local exemptVert = grounded or inGrace or thrusting or state == Enum.HumanoidStateType.Climbing or state == Enum.HumanoidStateType.Swimming
					if exemptVert then
						airborneClimbTime[uid] = 0
						vertBudget[uid] = MAX_VERT_BURST
					else
						local vBudget = math.min(MAX_VERT_BURST, (vertBudget[uid] or MAX_VERT_BURST) + 65.0 * effDt)
						if dy > 0 then
							airborneClimbTime[uid] = (airborneClimbTime[uid] or 0) + effDt
							if dy > vBudget or (airborneClimbTime[uid] or 0) > MAX_AIR_CLIMB_SEC then
								rolledBack = true
							else
								vertBudget[uid] = vBudget - dy
							end
						else
							vertBudget[uid] = vBudget
						end
					end
				end

				-- Noclip check against locked enemy base shields
				if not rolledBack and crossesLockedEnemyShield(player, prev, cur) then
					rolledBack = true
				end

				if rolledBack then
					root.CFrame = CFrame.new(prev) * root.CFrame.Rotation
					root.AssemblyLinearVelocity = Vector3.zero
					cur = prev
				end
			end

			-- 4. Keep players safely out of relative void (FloorY - 45) and enforce corridor Z >= WorldMinZ (-4020)
			local floorY = TsunamiConfig.GetFloorYAtZ(cur.Z)
			if cur.Y < (floorY - 45) then
				local safePos: Vector3
				if cur.Z < safeHarborZ then
					local clampedZ = math.clamp(cur.Z, minZ, safeHarborZ)
					safePos = Vector3.new(math.clamp(cur.X, -85, 85), TsunamiConfig.GetFloorYAtZ(clampedZ) + 4, clampedZ)
				else
					local rescuePos = safeRescueProvider and safeRescueProvider(player) or nil
					if rescuePos then
						safePos = rescuePos
					else
						local w = workspace:FindFirstChild("World")
						local safeAve = w and w:FindFirstChild("SafeAvenue")
						local fallback = safeAve and safeAve:FindFirstChild("FallbackSpawn") :: BasePart?
						if fallback then
							safePos = fallback.Position + Vector3.new(0, 4, 0)
						else
							safePos = Vector3.new(math.clamp(cur.X, -220, 220), 4, math.clamp(cur.Z, 0, 220))
						end
					end
				end
				root.CFrame = CFrame.new(safePos) * root.CFrame.Rotation
				root.AssemblyLinearVelocity = Vector3.zero
				cur = safePos
				moveBudget[uid] = MAX_HORIZ_BURST
				vertBudget[uid] = MAX_VERT_BURST
				airborneClimbTime[uid] = 0
			elseif cur.Z < minZ then
				local safePos = Vector3.new(math.clamp(cur.X, -85, 85), TsunamiConfig.GetFloorYAtZ(minZ) + 4, minZ)
				root.CFrame = CFrame.new(safePos) * root.CFrame.Rotation
				root.AssemblyLinearVelocity = Vector3.zero
				cur = safePos
				moveBudget[uid] = MAX_HORIZ_BURST
			end

			lastValidPos[uid] = cur
		end
	end)
end

return MovementAuthorityService
