--!native
--!strict
-- Hybrid PvE Patrol Guards (6 Patrol Guards + 1 Zone 6 Boss) & 3 Unified Overlap Hazard Classes (Pulse / Sweeper / Rotator)
-- Empty-handed players see pure time-function Lerp + pingpong patrols; carrying thieves trigger leashed pursuit!
-- 20Hz server tick; static/dynamic local-space overlap checks; chase/turnaround flash telegraph; 25% Cash Insurance on drop.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local GameConfig = require(RS.Config.GameConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local FormatUtil = require(RS.Shared.FormatUtil)
local DataProfileService = require(script.Parent.DataProfileService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local WorldCycleService = require(script.Parent.WorldCycleService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local BountyService = require(script.Parent.BountyService)
local Analytics = require(game:GetService("ServerScriptService"):WaitForChild("Analytics"))

local PvEGuardService = {}

local TICK_INTERVAL = 0.05
local TURN_WARN_WINDOW = 0.5
local COLOR_WARN_RED = Color3.fromRGB(255, 55, 65)
local COLOR_WARN_AMBER = Color3.fromRGB(255, 190, 45)
local GUARD_HOVER_BOB_AMP = 0.6
local GUARD_MIN_FLOOR_CLEARANCE = 0.45
local GUARD_ROOKIE_TILT_MARGIN = 0.15
local GUARD_ROOKIE_MIN_CLEARANCE = 0.50
local GUARD_SHELTER_MARGIN = 1.0
local GUARD_WALL_SKIN_PAD = 0.35
local RAY_WALL_MAX_NORMAL_Y = 0.7
local BOSS_HOVER_BOB_AMP = 1.4
local BOSS_MIN_FLOOR_CLEARANCE = 1.40
local BOSS_HOME_POS = Vector3.new(0, 42.0, -1502)
local BOSS_MIN_X = -88
local BOSS_MAX_X = 88
local BOSS_MIN_Z = -1555
local BOSS_MAX_Z = -1390
local BOSS_ZONE_MIN_X = -108
local BOSS_ZONE_MAX_X = 108
local BOSS_ZONE_MIN_Z = -1585
local BOSS_ZONE_MAX_Z = -1374
local BOSS_ZONE_MIN_Y = 38.0
local BOSS_ZONE_MAX_Y = 66.0
local BOSS_PATROL_SPEED = 18.0
local BOSS_CHASE_SPEED = 29.0
local BOSS_ATTACK_TRIGGER_RADIUS = 24.0
local BOSS_ATTACK_RADIUS = 24.0
local BOSS_WINDUP_DURATION = 1.25
local BOSS_STRIKE_DURATION = 0.35
local BOSS_RECOVER_DURATION = 1.25
local BOSS_BODY_RADIUS = 5.5
local BOSS_STRIKE_MIN_DY = -4.0
local BOSS_STRIKE_MAX_DY = 14.0

-- Multi-waypoint patrol loop across Zone 6 (all clear of Shelter_Z6_A at (-56, 42.9, -1460) Radius=8)
local BOSS_WAYPOINTS: {Vector3} = {
	Vector3.new(0, 42.0, -1495),
	Vector3.new(54, 42.0, -1445),
	Vector3.new(56, 42.0, -1535),
	Vector3.new(-28, 42.0, -1538),
	Vector3.new(-24, 42.0, -1432),
}

type BossStateName = "PATROL" | "CHASE" | "WINDUP" | "STRIKE" | "RECOVER"
type HazardDamage = {Lethal: boolean, PushForce: number, SlowDuration: number, CanDropRelic: boolean, Reason: string}
type PlayerSnapshot = {Player: Player, Pos: Vector3, FeetOffset: number, HeadOffset: number, Cloaked: boolean, NewbieProtected: boolean, Carrying: boolean}
type FlashPart = {Part: BasePart, BaseColor: Color3}
type ShelterCircle = {CenterX: number, CenterZ: number, Radius: number, RadiusSq: number}
type GuardSpec = {Name: string, Rookie: boolean, A: Vector3, B: Vector3, Speed: number, ChaseSpeed: number, DetectRadius: number, MinX: number, MaxX: number, MinZ: number, MaxZ: number, Phase: number, HoverY: number, Radius: number, VertTol: number, Label: string}
type GuardAgent = {Model: Model, PointA: Vector3, PointB: Vector3, DirAB: Vector3, LegTime: number, Phase: number, HoverY: number, HoverOffset: number, BodyRadius: number, SphereRadius: number, SkinMargin: number, ShelterCircles: {ShelterCircle}, FlankSign: number, CurrentPos: Vector3, ChaseSpeed: number, DetectRadiusSq: number, MinX: number, MaxX: number, MinZ: number, MaxZ: number, ContactRadiusSq: number, VerticalTolerance: number, UseWaddle: boolean, IsZone1Rookie: boolean, ZoneLabel: string, FlashParts: {FlashPart}, WarnState: number, IsChasing: boolean, PursuitTargetUserId: number?, BurstUntil: number, AlertGui: BillboardGui?, AlertLabel: TextLabel?, HideGuiWhenIdle: boolean, IdleLabel: string, IdleColor: Color3}
type BossEntity = {
	Name: string,
	Model: Model,
	RootPart: BasePart,
	HomePos: Vector3,
	CurrentPos: Vector3,
	LookDir: Vector3,
	HoverOffset: number,
	BodyRadius: number,
	SphereRadius: number,
	SkinMargin: number,
	ShelterCircles: {ShelterCircle},
	FlankSign: number,
	MinX: number,
	MaxX: number,
	MinZ: number,
	MaxZ: number,
	Waypoints: {Vector3},
	WaypointIndex: number,
	StuckTime: number,
	PatrolSpeed: number,
	ChaseSpeed: number,
	AttackTriggerRadius: number,
	AttackRadius: number,
	State: BossStateName,
	StateStart: number,
	StateEnd: number,
	TargetUserId: number?,
	StrikePos: Vector3,
	StrikeHitApplied: boolean,
	WarningRing: Part?,
	WarningFill: Part?,
}
type PulseStyle = {Cycle: number, WarnAt: number, ActiveAt: number, OffColor: Color3, OffTrans: number, WarnColor: Color3, WarnTrans: number, ActiveColor: Color3, ActiveTrans: number}
type PulseHazard = {Part: BasePart, Half: Vector3, IsCylinder: boolean, HalfX: number, RadiusSq: number, CycleOffset: number, Style: PulseStyle?, LastPhase: number, Damage: HazardDamage, VisualBars: {BasePart}?}
type SweeperHazard = {Part: BasePart, Half: Vector3, BaseX: number, BaseY: number, BaseZ: number, Phase: number, YAmp: number, YFreq: number, ZAmp: number, ZFreq: number, Damage: HazardDamage}
type RotatorHazard = {Part: BasePart, Half: Vector3, CenterPos: Vector3, SpinSpeed: number, Phase: number, Damage: HazardDamage}

local DMG_STARTER: HazardDamage = {Lethal = false, PushForce = 38, SlowDuration = 1.0, CanDropRelic = false, Reason = "Warning Laser"}
local DMG_SWEEP: HazardDamage   = {Lethal = false, PushForce = 52, SlowDuration = 1.8, CanDropRelic = true,  Reason = "Radiation Sweeper Laser"}
local DMG_SPINNER: HazardDamage = {Lethal = false, PushForce = 64, SlowDuration = 2.0, CanDropRelic = true,  Reason = "Canyon Spinner Bar"}
local DMG_PULSE: HazardDamage   = {Lethal = true,  PushForce = 0,  SlowDuration = 0,   CanDropRelic = false, Reason = "Abyss Pulse Laser"}
local DMG_GEYSER: HazardDamage  = {Lethal = true,  PushForce = 0,  SlowDuration = 0,   CanDropRelic = false, Reason = "Temple Crystal Geyser"}
local DMG_ROTATOR: HazardDamage = {Lethal = true,  PushForce = 0,  SlowDuration = 0,   CanDropRelic = false, Reason = "Temple Rune Sweep"}

local STYLE_PULSE_LASER: PulseStyle = {Cycle = 4.4, WarnAt = 1.6, ActiveAt = 2.2, OffColor = Color3.fromRGB(140, 80, 200), OffTrans = 0.92, WarnColor = Color3.fromRGB(255, 220, 45), WarnTrans = 0.45, ActiveColor = Color3.fromRGB(255, 40, 100), ActiveTrans = 0.10}
local STYLE_GEYSER: PulseStyle = {Cycle = 4.4, WarnAt = 1.5, ActiveAt = 2.6, OffColor = Color3.fromRGB(168, 122, 235), OffTrans = 0.94, WarnColor = Color3.fromRGB(255, 214, 62), WarnTrans = 0.55, ActiveColor = Color3.fromRGB(255, 72, 168), ActiveTrans = 0.15}

local GUARD_SPECS: {GuardSpec} = {
	{Name = "StarterRookie_1", Rookie = true,  A = Vector3.new(-95, 3.6, -125),  B = Vector3.new(95, 3.6, -125),  Speed = 15.0, ChaseSpeed = 20.0, DetectRadius = 95,  MinX = -102, MaxX = 102, MinZ = -375,  MaxZ = -8,    Phase = 0.00, HoverY = 3.6,  Radius = 5.5, VertTol = 10, Label = "Rookie Guard"},
	{Name = "CanyonGuard_1",   Rookie = false, A = Vector3.new(-90, 12.2, -535), B = Vector3.new(90, 12.2, -535), Speed = 20.0, ChaseSpeed = 26.0, DetectRadius = 110, MinX = -100, MaxX = 100, MinZ = -618,  MaxZ = -410,  Phase = 0.20, HoverY = 12.2, Radius = 6.5, VertTol = 12, Label = "Candy Canyon Guard"},
	{Name = "SkywayGuard_1",   Rookie = false, A = Vector3.new(90, 20.2, -780),  B = Vector3.new(-90, 20.2, -780),Speed = 22.0, ChaseSpeed = 28.0, DetectRadius = 115, MinX = -100, MaxX = 100, MinZ = -858,  MaxZ = -650,  Phase = 0.45, HoverY = 20.2, Radius = 6.5, VertTol = 12, Label = "Aqua Skyway Guard"},
	{Name = "TempleGuard_1",   Rookie = false, A = Vector3.new(-90, 28.2, -935), B = Vector3.new(90, 28.2, -935), Speed = 24.0, ChaseSpeed = 30.0, DetectRadius = 120, MinX = -100, MaxX = 100, MinZ = -1098, MaxZ = -890,  Phase = 0.70, HoverY = 28.2, Radius = 6.8, VertTol = 12, Label = "Prism Temple Guard"},
	{Name = "VoidGuard_1",     Rookie = false, A = Vector3.new(90, 36.2, -1225), B = Vector3.new(-90, 36.2, -1225),Speed = 26.0, ChaseSpeed = 32.0, DetectRadius = 125, MinX = -100, MaxX = 100, MinZ = -1338, MaxZ = -1130, Phase = 0.15, HoverY = 36.2, Radius = 7.0, VertTol = 12, Label = "Ultra Rift Guard"},
	{Name = "VaultGuard_1",    Rookie = false, A = Vector3.new(-90, 46.2, -1425),B = Vector3.new(90, 46.2, -1425),Speed = 27.0, ChaseSpeed = 34.0, DetectRadius = 130, MinX = -100, MaxX = 100, MinZ = -1590, MaxZ = -1375, Phase = 0.55, HoverY = 46.2, Radius = 7.2, VertTol = 14, Label = "Singularity Sentinel"},
}

local hitCooldown: {[number]: number} = {}
local lastAlertNotify: {[number]: number} = {}
local hitWaveIdByUser: {[number]: number} = {}
local dealtSegments: {[number]: boolean} = {}
local lastWaveId = -1
local guards: {GuardAgent} = {}
local bosses: {BossEntity} = {}
local pulseHazards: {PulseHazard} = {}
local sweeperHazards: {SweeperHazard} = {}
local rotatorHazards: {RotatorHazard} = {}
local hazardsFolder: Folder
local guardCastParams: RaycastParams? = nil

type DomeTracker = {OverloadTimer: number, DisabledUntil: number, LastState: string, LastCount: number, LastMaxSafe: number}
local domeTrackers: {[string]: DomeTracker} = {}
local lastDomeBroadcastAt = 0
local lastTickNow = 0

local function measureModelBounds(model: Model): (number, number)
	local pivot = model:GetPivot()
	local minLocalY = math.huge
	local maxHoriz = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local rel = pivot:ToObjectSpace(d.CFrame)
			local sz = d.Size
			local hx = (math.abs(rel.XVector.X) * sz.X + math.abs(rel.YVector.X) * sz.Y + math.abs(rel.ZVector.X) * sz.Z) * 0.5
			local hy = (math.abs(rel.XVector.Y) * sz.X + math.abs(rel.YVector.Y) * sz.Y + math.abs(rel.ZVector.Y) * sz.Z) * 0.5
			local hz = (math.abs(rel.XVector.Z) * sz.X + math.abs(rel.YVector.Z) * sz.Y + math.abs(rel.ZVector.Z) * sz.Z) * 0.5
			minLocalY = math.min(minLocalY, rel.Position.Y - hy)
			maxHoriz = math.max(maxHoriz, math.abs(rel.Position.X) + hx, math.abs(rel.Position.Z) + hz)
		end
	end
	if minLocalY == math.huge then
		minLocalY = -3.6
	end
	return minLocalY, math.clamp(maxHoriz, 2.8, 4.2)
end

local function measureModelMinYRelativeTo(model: Model, refCF: CFrame): number
	local minLocalY = math.huge
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local rel = refCF:ToObjectSpace(d.CFrame)
			local sz = d.Size
			local hy = (math.abs(rel.XVector.Y) * sz.X + math.abs(rel.YVector.Y) * sz.Y + math.abs(rel.ZVector.Y) * sz.Z) * 0.5
			minLocalY = math.min(minLocalY, rel.Position.Y - hy)
		end
	end
	return (minLocalY == math.huge) and -11.5 or minLocalY
end

local function buildShelterCircles(minX: number, maxX: number, minZ: number, maxZ: number, padXZ: number): {ShelterCircle}
	local circles: {ShelterCircle} = {}
	for _, s in TsunamiConfig.Shelters do
		local r = s.Radius + padXZ
		if s.Center.X + r >= minX - padXZ and s.Center.X - r <= maxX + padXZ and s.Center.Z + r >= minZ - padXZ and s.Center.Z - r <= maxZ + padXZ then
			table.insert(circles, {
				CenterX = s.Center.X,
				CenterZ = s.Center.Z,
				Radius = r,
				RadiusSq = r * r,
			})
		end
	end
	return circles
end

local function isStrictlyInsideCircle(x: number, z: number, c: ShelterCircle): boolean
	local dx, dz = x - c.CenterX, z - c.CenterZ
	return (dx * dx + dz * dz) < c.RadiusSq
end

local function pushOutOfCircle(x: number, z: number, c: ShelterCircle): (number, number)
	local dx, dz = x - c.CenterX, z - c.CenterZ
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 0.001 then
		return c.CenterX, c.CenterZ + c.Radius
	end
	local scale = c.Radius / d
	return c.CenterX + dx * scale, c.CenterZ + dz * scale
end

local function castHorizontalWall(origin: Vector3, dirXZ: Vector3, dist: number, sphereR: number): RaycastResult?
	if not guardCastParams or dist <= 0.001 then return nil end
	local hit = workspace:Spherecast(origin, sphereR, dirXZ * dist, guardCastParams)
	if hit and math.abs(hit.Normal.Y) < RAY_WALL_MAX_NORMAL_Y then
		return hit
	end
	return nil
end

local function trySphereMoveParams(originY: number, fromX: number, fromZ: number, moveX: number, moveZ: number, sphereR: number, skinMargin: number): (number, number)
	local moveLen = math.sqrt(moveX * moveX + moveZ * moveZ)
	if moveLen <= 0.0001 then
		return fromX, fromZ
	end
	local dir = Vector3.new(moveX / moveLen, 0, moveZ / moveLen)
	local origin = Vector3.new(fromX, originY, fromZ)
	local hit = castHorizontalWall(origin, dir, moveLen + skinMargin, sphereR)
	if not hit then
		return fromX + moveX, fromZ + moveZ
	end

	local allowed = math.max(0, hit.Distance - skinMargin)
	local curX = fromX + dir.X * allowed
	local curZ = fromZ + dir.Z * allowed
	local remX = moveX - dir.X * allowed
	local remZ = moveZ - dir.Z * allowed

	local nLen = math.sqrt(hit.Normal.X * hit.Normal.X + hit.Normal.Z * hit.Normal.Z)
	if nLen > 0.01 then
		local nx, nz = hit.Normal.X / nLen, hit.Normal.Z / nLen
		local dot = remX * nx + remZ * nz
		local slideX = remX - nx * dot
		local slideZ = remZ - nz * dot
		local slideLen = math.sqrt(slideX * slideX + slideZ * slideZ)
		if slideLen > 0.01 then
			local slideDir = Vector3.new(slideX / slideLen, 0, slideZ / slideLen)
			local slideHit = castHorizontalWall(Vector3.new(curX, originY, curZ), slideDir, slideLen + skinMargin, sphereR)
			if not slideHit then
				curX += slideX
				curZ += slideZ
			else
				local slideAllowed = math.max(0, slideHit.Distance - skinMargin)
				curX += slideDir.X * slideAllowed
				curZ += slideDir.Z * slideAllowed
			end
		end
	end
	return curX, curZ
end

local function trySphereMove(originY: number, fromX: number, fromZ: number, moveX: number, moveZ: number, g: GuardAgent): (number, number)
	return trySphereMoveParams(originY, fromX, fromZ, moveX, moveZ, g.SphereRadius, g.SkinMargin)
end

local function moveGuardWithCollision(g: GuardAgent, aimX: number, aimZ: number, stepDist: number): (number, number, number)
	local prevX, prevZ = g.CurrentPos.X, g.CurrentPos.Z
	local dx, dz = aimX - prevX, aimZ - prevZ
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist <= 0.0001 or stepDist <= 0.0001 then
		local fy = TsunamiConfig.GetFloorYAtZ(prevZ)
		return prevX, prevZ, fy + g.HoverOffset
	end

	local moveLen = math.min(dist, stepDist)
	local moveX = (dx / dist) * moveLen
	local moveZ = (dz / dist) * moveLen
	local originY = TsunamiConfig.GetFloorYAtZ(prevZ) + math.max(g.HoverOffset, 3.8)

	local candX, candZ = trySphereMove(originY, prevX, prevZ, moveX, moveZ, g)
	local hitShelter = false

	for _, c in g.ShelterCircles do
		if not isStrictlyInsideCircle(candX, candZ, c) then continue end
		hitShelter = true
		if isStrictlyInsideCircle(prevX, prevZ, c) then
			candX, candZ = pushOutOfCircle(candX, candZ, c)
			continue
		end

		-- Tangent flank steering around circular dome (sticky sign prevents oscillation)
		local rx, rz = prevX - c.CenterX, prevZ - c.CenterZ
		local rLen = math.sqrt(rx * rx + rz * rz)
		if rLen < 0.001 then
			candX, candZ = pushOutOfCircle(candX, candZ, c)
			continue
		end
		local tx, tz = -rz / rLen, rx / rLen
		if g.FlankSign == 0 then
			local aimDot = (aimX - prevX) * tx + (aimZ - prevZ) * tz
			g.FlankSign = (aimDot >= 0) and 1 or -1
		end
		candX, candZ = trySphereMove(originY, prevX, prevZ, tx * g.FlankSign * moveLen, tz * g.FlankSign * moveLen, g)
		if isStrictlyInsideCircle(candX, candZ, c) then
			candX, candZ = pushOutOfCircle(candX, candZ, c)
		end
	end

	if not hitShelter then
		g.FlankSign = 0
	end

	candX = math.clamp(candX, g.MinX, g.MaxX)
	candZ = math.clamp(candZ, g.MinZ, g.MaxZ)
	for _, c in g.ShelterCircles do
		if isStrictlyInsideCircle(candX, candZ, c) then
			candX, candZ = pushOutOfCircle(candX, candZ, c)
		end
	end
	candX = math.clamp(candX, g.MinX, g.MaxX)
	candZ = math.clamp(candZ, g.MinZ, g.MaxZ)

	local finalFloorY = TsunamiConfig.GetFloorYAtZ(candZ)
	return candX, candZ, finalFloorY + g.HoverOffset
end

local function moveBossWithCollision(b: BossEntity, aimX: number, aimZ: number, stepDist: number): (number, number, number)
	local prevX, prevZ = b.CurrentPos.X, b.CurrentPos.Z
	local dx, dz = aimX - prevX, aimZ - prevZ
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist <= 0.0001 or stepDist <= 0.0001 then
		local fy = TsunamiConfig.GetFloorYAtZ(prevZ)
		return prevX, prevZ, fy + b.HoverOffset
	end

	local moveLen = math.min(dist, stepDist)
	local moveX = (dx / dist) * moveLen
	local moveZ = (dz / dist) * moveLen
	local originY = TsunamiConfig.GetFloorYAtZ(prevZ) + math.max(b.HoverOffset, 5.5)

	local candX, candZ = trySphereMoveParams(originY, prevX, prevZ, moveX, moveZ, b.SphereRadius, b.SkinMargin)
	local hitShelter = false

	for _, c in b.ShelterCircles do
		if not isStrictlyInsideCircle(candX, candZ, c) then continue end
		hitShelter = true
		if isStrictlyInsideCircle(prevX, prevZ, c) then
			candX, candZ = pushOutOfCircle(candX, candZ, c)
			continue
		end

		-- Tangent flank steering around Shelter_Z6_A circular dome (sticky sign prevents oscillation)
		local rx, rz = prevX - c.CenterX, prevZ - c.CenterZ
		local rLen = math.sqrt(rx * rx + rz * rz)
		if rLen < 0.001 then
			candX, candZ = pushOutOfCircle(candX, candZ, c)
			continue
		end
		local tx, tz = -rz / rLen, rx / rLen
		if b.FlankSign == 0 then
			local aimDot = (aimX - prevX) * tx + (aimZ - prevZ) * tz
			b.FlankSign = (aimDot >= 0) and 1 or -1
		end
		candX, candZ = trySphereMoveParams(originY, prevX, prevZ, tx * b.FlankSign * moveLen, tz * b.FlankSign * moveLen, b.SphereRadius, b.SkinMargin)
		if isStrictlyInsideCircle(candX, candZ, c) then
			candX, candZ = pushOutOfCircle(candX, candZ, c)
		end
	end

	if not hitShelter then
		b.FlankSign = 0
	end

	candX = math.clamp(candX, b.MinX, b.MaxX)
	candZ = math.clamp(candZ, b.MinZ, b.MaxZ)
	for _, c in b.ShelterCircles do
		if isStrictlyInsideCircle(candX, candZ, c) then
			candX, candZ = pushOutOfCircle(candX, candZ, c)
		end
	end
	candX = math.clamp(candX, b.MinX, b.MaxX)
	candZ = math.clamp(candZ, b.MinZ, b.MaxZ)

	local finalFloorY = TsunamiConfig.GetFloorYAtZ(candZ)
	return candX, candZ, finalFloorY + b.HoverOffset
end

local function isInAnyShelterCircle(g: GuardAgent, x: number, z: number): boolean
	for _, c in g.ShelterCircles do
		if isStrictlyInsideCircle(x, z, c) then return true end
	end
	return false
end

local function pingpong(t: number): (number, boolean, number)
	local u = t % 2
	if u < 1 then return u, true, 1 - u end
	return 2 - u, false, 2 - u
end

local function grantSingleEntryCashInsurance(player: Player, entry: CarryAndHatchService.CarriedEntry)
	if entry.StolenFromUserId ~= nil or entry.InsurancePaid then return end
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	entry.InsurancePaid = true
	local cashGain = math.max(15, math.floor(FormatUtil.GetRelicMarketValue(entry.RelicId, entry.Mutations) * GameConfig.CashInsuranceRate))
	prof.Coins += cashGain
	prof.TotalEarned += cashGain
	Analytics.LogSource(player, "Coins", cashGain, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PvECashInsurance")
	DataProfileService.Notify(player, string.format("25%% Cash Insurance! +%s credited!", FormatUtil.Cash(cashGain)), "Info", 4)
end

local function grantCashInsurance(player: Player)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local cashGain = 0
	for _, entry in CarryAndHatchService.GetCarried(player) do
		if entry.StolenFromUserId ~= nil or entry.InsurancePaid then continue end
		entry.InsurancePaid = true
		cashGain += math.max(15, math.floor(FormatUtil.GetRelicMarketValue(entry.RelicId, entry.Mutations) * GameConfig.CashInsuranceRate))
	end
	if cashGain > 0 then
		prof.Coins += cashGain
		prof.TotalEarned += cashGain
		Analytics.LogSource(player, "Coins", cashGain, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PvECashInsurance")
		DataProfileService.Notify(player, string.format("25%% Cash Insurance! +%s credited!", FormatUtil.Cash(cashGain)), "Info", 4)
	end
end

local function handleRelicDrop(player: Player, origin: Vector3, dropReason: string?)
	if dropReason and #CarryAndHatchService.GetCarried(player) > 0 then
		grantCashInsurance(player)
		CarryAndHatchService.DropCarriedRelics(player, dropReason, true)
	end
	DataProfileService.FireVFX(player, "HazardHit", origin)
end

local function killPlayerByNpc(player: Player, origin: Vector3, npcName: string)
	local now = workspace:GetServerTimeNow()
	if (now - (hitCooldown[player.UserId] or 0)) < 1.2 then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or not char:FindFirstChild("HumanoidRootPart") then return end
	hitCooldown[player.UserId] = now
	handleRelicDrop(player, origin, "Eliminated by " .. npcName)
	DataProfileService.Notify(player, "CAUGHT by " .. npcName .. "! Train Speed on the Treadmill to outrun them!", "Warning", 3.5)
	hum.Health = 0
end

-- Dedicated Boss lethal strike: never silently dropped by prior non-lethal hitCooldown
local function killPlayerByBoss(player: Player, origin: Vector3, bossName: string)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or not char:FindFirstChild("HumanoidRootPart") then return end
	hitCooldown[player.UserId] = workspace:GetServerTimeNow()
	handleRelicDrop(player, origin, "Eliminated by " .. bossName)
	DataProfileService.Notify(player, "CRUSHED by " .. bossName .. "! Escape the red impact ring or shelter in Dome 6!", "Warning", 3.5)
	hum.Health = 0
end

local function hitPlayerNonLethal(player: Player, origin: Vector3, pushForce: number, slowDuration: number, canDropRelic: boolean, reason: string)
	local now = workspace:GetServerTimeNow()
	if (now - (hitCooldown[player.UserId] or 0)) < 1.6 then return end
	hitCooldown[player.UserId] = now
	local meta = DataProfileService.GetMeta(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not meta or not root then return end

	local dir = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
	dir = (dir.Magnitude < 0.5) and Vector3.new(0, 0, 1) or dir.Unit
	root.AssemblyLinearVelocity = dir * pushForce + Vector3.new(0, 34, 0)
	meta.SlowedUntil = math.max(meta.SlowedUntil, now + slowDuration)

	local isNewbieProtected = now < meta.NewbieEndTime and root.Position.Z > -380
	local shouldDrop = canDropRelic and not isNewbieProtected and #CarryAndHatchService.GetCarried(player) > 0
	handleRelicDrop(player, origin, shouldDrop and reason or nil)
	if not shouldDrop then DataProfileService.Notify(player, "Knocked back by " .. reason .. "!", "Warning", 2.2) end
end

local function applyHazardDamage(snap: PlayerSnapshot, origin: Vector3, dmg: HazardDamage)
	if dmg.Lethal then
		killPlayerByNpc(snap.Player, origin, dmg.Reason)
	else
		hitPlayerNonLethal(snap.Player, origin, dmg.PushForce, dmg.SlowDuration, dmg.CanDropRelic, dmg.Reason)
	end
end

local function isOverlappingHazard(snap: PlayerSnapshot, part: BasePart, half: Vector3, isCyl: boolean, halfX: number, radiusSq: number): boolean
	local lp = part.CFrame:PointToObjectSpace(snap.Pos)
	if isCyl then
		return math.abs(lp.X) <= halfX + 2.2 and (lp.Y * lp.Y + lp.Z * lp.Z) <= radiusSq
	end
	if math.abs(lp.X) > half.X + 1.1 or math.abs(lp.Z) > half.Z + 1.1 then return false end
	return (lp.Y - snap.FeetOffset) <= half.Y and (lp.Y + snap.HeadOffset) >= -half.Y
end

local function clearBossWarningParts(b: BossEntity)
	if b.WarningRing then
		if b.WarningRing.Parent then b.WarningRing:Destroy() end
		b.WarningRing = nil
	end
	if b.WarningFill then
		if b.WarningFill.Parent then b.WarningFill:Destroy() end
		b.WarningFill = nil
	end
end

local function spawnBossWarningParts(b: BossEntity, center: Vector3, radius: number)
	clearBossWarningParts(b)

	local ring = Instance.new("Part")
	ring.Name = "BossWarningRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 52, 68)
	ring.Transparency = 0.68
	ring.Size = Vector3.new(0.18, radius * 2, radius * 2)
	ring.CFrame = CFrame.new(center.X, center.Y + 0.28, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = hazardsFolder

	local fill = Instance.new("Part")
	fill.Name = "BossWarningFill"
	fill.Shape = Enum.PartType.Cylinder
	fill.Anchored = true
	fill.CanCollide = false
	fill.CanQuery = false
	fill.CanTouch = false
	fill.CastShadow = false
	fill.Material = Enum.Material.SmoothPlastic
	fill.Color = Color3.fromRGB(255, 78, 68)
	fill.Transparency = 0.58
	fill.Size = Vector3.new(0.24, 4, 4)
	fill.CFrame = CFrame.new(center.X, center.Y + 0.34, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	fill.Parent = hazardsFolder

	b.WarningRing = ring
	b.WarningFill = fill
end

local function updateBossWarningParts(b: BossEntity, alpha: number)
	local clamped = math.clamp(alpha, 0, 1)
	local fill = b.WarningFill
	if fill and fill.Parent then
		local maxDia = b.AttackRadius * 2
		local dia = 4 + (maxDia - 4) * clamped
		fill.Size = Vector3.new(0.24, dia, dia)
		fill.Transparency = 0.58 - clamped * 0.32
		fill.Color = Color3.fromRGB(255, math.floor(110 - clamped * 72), math.floor(68 - clamped * 24))
	end
	local ring = b.WarningRing
	if ring and ring.Parent then
		ring.Transparency = 0.68 - clamped * 0.22
	end
end

local function executeBossStrikeHit(b: BossEntity)
	local flashColor = Color3.fromRGB(255, 218, 72)
	if b.WarningRing and b.WarningRing.Parent then
		b.WarningRing.Color = flashColor
		b.WarningRing.Transparency = 0.12
	end
	if b.WarningFill and b.WarningFill.Parent then
		local maxDia = b.AttackRadius * 2
		b.WarningFill.Size = Vector3.new(0.28, maxDia, maxDia)
		b.WarningFill.Color = flashColor
		b.WarningFill.Transparency = 0.12
	end

	local center = b.StrikePos
	local radiusSq = b.AttackRadius * b.AttackRadius
	DataProfileService.FireVFX(nil, "BossShockwave", center, b.AttackRadius)

	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then continue end
		if WorldCycleService.IsPositionShielded(root.Position) then continue end
		local dx = root.Position.X - center.X
		local dz = root.Position.Z - center.Z
		if (dx * dx + dz * dz) > radiusSq then continue end
		local dy = root.Position.Y - center.Y
		if dy < BOSS_STRIKE_MIN_DY or dy > BOSS_STRIKE_MAX_DY then continue end
		killPlayerByBoss(player, center, b.Name)
	end
end

local function createHoverChaseTag(model: Model): (BillboardGui?, TextLabel?)
	local adornee = (model:FindFirstChild("Chassis") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")) :: BasePart?
	if not adornee then return nil, nil end
	local bb = Instance.new("BillboardGui")
	bb.Name = "ChaseAlertTag"
	bb.Size = UDim2.new(7.5, 0, 2.0, 0)
	bb.StudsOffset = Vector3.new(0, 4.8, 0)
	bb.MaxDistance = 200
	bb.Enabled = false
	bb.Parent = adornee

	local fr = Instance.new("Frame")
	fr.Size = UDim2.fromScale(1, 1)
	fr.BackgroundColor3 = Color3.fromRGB(130, 18, 28)
	fr.BackgroundTransparency = 0.12
	fr.Parent = bb
	Instance.new("UICorner", fr).CornerRadius = UDim.new(0.25, 0)
	local st = Instance.new("UIStroke", fr)
	st.Color = Color3.fromRGB(255, 210, 65)
	st.Thickness = 2

	local lbl = Instance.new("TextLabel")
	lbl.Name = "StatusText"
	lbl.Size = UDim2.fromScale(0.94, 0.84)
	lbl.Position = UDim2.fromScale(0.03, 0.08)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = "! CHASING THIEF !"
	lbl.TextColor3 = Color3.fromRGB(255, 235, 85)
	lbl.TextScaled = true
	lbl.Parent = fr
	return bb, lbl
end

local function spawnEnemies()
	table.clear(guards)
	table.clear(bosses)
	local templates = RS:WaitForChild("AssetModels"):WaitForChild("Enemies")
	local guardTpl = templates:WaitForChild("Guard_HoverMech")
	local rookieTpl = templates:FindFirstChild("Guard_StarterRookie") or guardTpl

	for _, sp in GUARD_SPECS do
		local m = (sp.Rookie and rookieTpl or guardTpl):Clone() :: Model
		m.Name = sp.Name
		m:SetAttribute("TurnWarning", false)
		m:SetAttribute("Chasing", false)
		local minLocalY, bodyRadius = measureModelBounds(m)
		local bobClearance = sp.Rookie and (GUARD_ROOKIE_TILT_MARGIN + GUARD_ROOKIE_MIN_CLEARANCE) or (GUARD_HOVER_BOB_AMP + GUARD_MIN_FLOOR_CLEARANCE)
		local hoverOffset = math.max(0, -minLocalY) + bobClearance
		local spawnHoverY = TsunamiConfig.GetFloorYAtZ(sp.A.Z) + hoverOffset
		local spawnPos = Vector3.new(sp.A.X, spawnHoverY, sp.A.Z)
		local sphereR = math.clamp(bodyRadius * 0.6, 1.6, 2.2)
		local skinMargin = math.max(0.5, bodyRadius - sphereR + GUARD_WALL_SKIN_PAD)
		local shelterCircles = buildShelterCircles(sp.MinX, sp.MaxX, sp.MinZ, sp.MaxZ, bodyRadius + GUARD_SHELTER_MARGIN)
		m:PivotTo(CFrame.new(spawnPos))
		m.Parent = hazardsFolder
		local flashParts: {FlashPart} = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then table.insert(flashParts, {Part = d, BaseColor = d.Color}) end
		end

		local alertGui: BillboardGui? = nil
		local alertLabel: TextLabel? = nil
		local hideWhenIdle = true
		local idleLabel = ""
		local idleColor = Color3.fromRGB(255, 235, 85)
		if sp.Rookie then
			local torso = m:FindFirstChild("Torso")
			local rTag = torso and torso:FindFirstChild("RookieTag") :: BillboardGui?
			local rLbl = rTag and rTag:FindFirstChild("StatusText", true) :: TextLabel?
			if rTag and rLbl then
				alertGui = rTag
				alertLabel = rLbl
				hideWhenIdle = false
				idleLabel = rLbl.Text
				idleColor = rLbl.TextColor3
			end
		end
		if not alertGui then
			alertGui, alertLabel = createHoverChaseTag(m)
		end

		local delta = sp.B - sp.A
		local horiz = Vector3.new(delta.X, 0, delta.Z)
		local pointA = Vector3.new(sp.A.X, spawnHoverY, sp.A.Z)
		local pointB = Vector3.new(sp.B.X, TsunamiConfig.GetFloorYAtZ(sp.B.Z) + hoverOffset, sp.B.Z)
		table.insert(guards, {
			Model = m, PointA = pointA, PointB = pointB,
			DirAB = horiz.Magnitude > 0.01 and horiz.Unit or Vector3.new(1, 0, 0),
			LegTime = math.max(1, delta.Magnitude) / sp.Speed, Phase = sp.Phase,
			HoverY = spawnHoverY, HoverOffset = hoverOffset,
			BodyRadius = bodyRadius, SphereRadius = sphereR, SkinMargin = skinMargin,
			ShelterCircles = shelterCircles, FlankSign = 0,
			CurrentPos = spawnPos, ChaseSpeed = sp.ChaseSpeed, DetectRadiusSq = sp.DetectRadius * sp.DetectRadius,
			MinX = sp.MinX, MaxX = sp.MaxX, MinZ = sp.MinZ, MaxZ = sp.MaxZ,
			ContactRadiusSq = sp.Radius * sp.Radius, VerticalTolerance = sp.VertTol,
			UseWaddle = sp.Rookie, IsZone1Rookie = sp.Rookie, ZoneLabel = sp.Label,
			FlashParts = flashParts, WarnState = 0, IsChasing = false,
			PursuitTargetUserId = nil, BurstUntil = 0,
			AlertGui = alertGui, AlertLabel = alertLabel, HideGuiWhenIdle = hideWhenIdle, IdleLabel = idleLabel, IdleColor = idleColor,
		})
	end

	local now = workspace:GetServerTimeNow()
	local overlordTpl = templates:FindFirstChild("Boss_SingularityOverlord")
	if overlordTpl then
		local vaultBoss = overlordTpl:Clone() :: Model
		vaultBoss.Name = "SingularityOverlordBoss"
		vaultBoss.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

		for _, d in vaultBoss:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end

		local torso = (vaultBoss:FindFirstChild("Torso") or vaultBoss.PrimaryPart or vaultBoss:FindFirstChildWhichIsA("BasePart")) :: BasePart?
		local bossMinY = torso and measureModelMinYRelativeTo(vaultBoss, torso.CFrame) or -11.5
		local bossHoverOffset = math.max(0, -bossMinY) + BOSS_HOVER_BOB_AMP + BOSS_MIN_FLOOR_CLEARANCE
		local wp1 = BOSS_WAYPOINTS[1]
		local initPos = Vector3.new(wp1.X, wp1.Y + bossHoverOffset, wp1.Z)
		if torso then
			vaultBoss.PrimaryPart = torso
			vaultBoss:PivotTo(CFrame.new(initPos))
		else
			vaultBoss:PivotTo(CFrame.new(initPos))
		end

		-- Single replicated root anchor so server sends 1 CFrame/tick instead of 200+ anchored parts
		local bossRoot = Instance.new("Part")
		bossRoot.Name = "BossRoot"
		bossRoot.Size = Vector3.new(1, 1, 1)
		bossRoot.Anchored = true
		bossRoot.CanCollide = false
		bossRoot.CanQuery = false
		bossRoot.CanTouch = false
		bossRoot.CastShadow = false
		bossRoot.Transparency = 1
		bossRoot.CFrame = CFrame.new(initPos)
		bossRoot.Parent = vaultBoss
		vaultBoss.PrimaryPart = bossRoot

		vaultBoss:SetAttribute("BossState", "PATROL")
		vaultBoss:SetAttribute("BossStateStart", now)
		vaultBoss:SetAttribute("BossStateDuration", 0)
		vaultBoss:SetAttribute("BossStrikePos", initPos)
		vaultBoss:SetAttribute("BossAttackRadius", BOSS_ATTACK_RADIUS)
		vaultBoss.Parent = hazardsFolder

		local bossSphereR = math.clamp(BOSS_BODY_RADIUS * 0.6, 1.8, 2.8)
		local bossSkinMargin = math.max(0.8, BOSS_BODY_RADIUS - bossSphereR + GUARD_WALL_SKIN_PAD)
		local bossShelters = buildShelterCircles(BOSS_MIN_X, BOSS_MAX_X, BOSS_MIN_Z, BOSS_MAX_Z, BOSS_BODY_RADIUS + GUARD_SHELTER_MARGIN)

		table.insert(bosses, {
			Name = "Singularity Overlord",
			Model = vaultBoss,
			RootPart = bossRoot,
			HomePos = BOSS_HOME_POS,
			CurrentPos = initPos,
			LookDir = Vector3.new(0, 0, -1),
			HoverOffset = bossHoverOffset,
			BodyRadius = BOSS_BODY_RADIUS,
			SphereRadius = bossSphereR,
			SkinMargin = bossSkinMargin,
			ShelterCircles = bossShelters,
			FlankSign = 0,
			MinX = BOSS_MIN_X,
			MaxX = BOSS_MAX_X,
			MinZ = BOSS_MIN_Z,
			MaxZ = BOSS_MAX_Z,
			Waypoints = BOSS_WAYPOINTS,
			WaypointIndex = 2,
			StuckTime = 0,
			PatrolSpeed = BOSS_PATROL_SPEED,
			ChaseSpeed = BOSS_CHASE_SPEED,
			AttackTriggerRadius = BOSS_ATTACK_TRIGGER_RADIUS,
			AttackRadius = BOSS_ATTACK_RADIUS,
			State = "PATROL",
			StateStart = now,
			StateEnd = 0,
			TargetUserId = nil,
			StrikePos = initPos,
			StrikeHitApplied = false,
			WarningRing = nil,
			WarningFill = nil,
		})
	end
end

local function collectHazards(world: Instance)
	table.clear(pulseHazards)
	table.clear(sweeperHazards)
	table.clear(rotatorHazards)

	local function layoutOf(zoneName: string): Instance?
		local z = world:FindFirstChild(zoneName)
		return z and z:FindFirstChild("Layout")
	end
	local z1, z2, z3, z4 = layoutOf("Zone1_OuterRuins"), layoutOf("Zone2_MidWreck"), layoutOf("Zone3_AbyssBridges"), layoutOf("Zone4_SunkenTemple")
	local z5, z6 = layoutOf("Zone5_VoidRift"), layoutOf("Zone6_SingularityVault")

	local function eachPart(folder: Instance?, fn: (BasePart) -> ())
		if not folder then return end
		for _, p in folder:GetChildren() do
			if p:IsA("BasePart") then fn(p) end
		end
	end

	eachPart(z1 and z1:FindFirstChild("StarterLasers"), function(p)
		if p:GetAttribute("HazardType") == "StarterLaser" then
			p:SetAttribute("Active", true)
			table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = false, HalfX = 0, RadiusSq = 0, CycleOffset = 0, Style = nil, LastPhase = 2, Damage = DMG_STARTER})
		end
	end)
	eachPart(z3 and z3:FindFirstChild("BridgePulseLasers"), function(p)
		local bars: {BasePart} = {}
		for _, child in p:GetChildren() do
			if child:IsA("BasePart") then table.insert(bars, child) end
		end
		if #bars > 0 then
			p.Transparency = 1
		end
		table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = false, HalfX = 0, RadiusSq = 0, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_PULSE_LASER, LastPhase = -1, Damage = DMG_PULSE, VisualBars = #bars > 0 and bars or nil})
	end)
	eachPart(z4 and z4:FindFirstChild("TempleObstacles"), function(p)
		if p.Name:find("TempleGeyser_") then
			local r = math.min(p.Size.Y, p.Size.Z) * 0.5 + 1.0
			table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = true, HalfX = p.Size.X * 0.5, RadiusSq = r * r, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_GEYSER, LastPhase = -1, Damage = DMG_GEYSER})
		elseif p.Name:find("TempleRotator_") then
			local cp = p:GetAttribute("CenterPos")
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(cp) == "Vector3" and cp or Vector3.new(0, 3.2, -1860), SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 0.68, Phase = tonumber(p:GetAttribute("Phase")) or 0, Damage = DMG_ROTATOR})
		end
	end)
	eachPart(z5 and z5:FindFirstChild("VoidPulseLasers"), function(p)
		table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = false, HalfX = 0, RadiusSq = 0, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_PULSE_LASER, LastPhase = -1, Damage = DMG_PULSE})
	end)
	eachPart(z5 and z5:FindFirstChild("VoidSweepers"), function(p)
		table.insert(sweeperHazards, {Part = p, Half = p.Size * 0.5, BaseX = tonumber(p:GetAttribute("BaseX")) or p.Position.X, BaseY = tonumber(p:GetAttribute("BaseY")) or 12.8, BaseZ = tonumber(p:GetAttribute("BaseZ")) or p.Position.Z, Phase = tonumber(p:GetAttribute("PhaseOffset")) or 0, YAmp = 1.6, YFreq = 2.8, ZAmp = 28, ZFreq = 1.85, Damage = DMG_SWEEP})
	end)
	eachPart(z6 and z6:FindFirstChild("VaultObstacles"), function(p)
		if p.Name:find("VaultGeyser_") then
			local r = math.min(p.Size.Y, p.Size.Z) * 0.5 + 1.0
			table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = true, HalfX = p.Size.X * 0.5, RadiusSq = r * r, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_GEYSER, LastPhase = -1, Damage = DMG_GEYSER})
		elseif p.Name:find("VaultRotator_") then
			local cp = p:GetAttribute("CenterPos")
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(cp) == "Vector3" and cp or Vector3.new(0, 24.4, -3120), SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 0.78, Phase = tonumber(p:GetAttribute("Phase")) or 0, Damage = DMG_ROTATOR})
		end
	end)
	eachPart(z2 and z2:FindFirstChild("SweepingLasers"), function(p)
		table.insert(sweeperHazards, {Part = p, Half = p.Size * 0.5, BaseX = tonumber(p:GetAttribute("BaseX")) or p.Position.X, BaseY = 2.8, BaseZ = tonumber(p:GetAttribute("BaseZ")) or -380, Phase = tonumber(p:GetAttribute("PhaseOffset")) or 0, YAmp = 1.6, YFreq = 2.8, ZAmp = 28, ZFreq = 1.75, Damage = DMG_SWEEP})
	end)
	eachPart(z2 and z2:FindFirstChild("CanyonSpinners"), function(p)
		if p.Name:find("SpinnerBar_") then
			local c = p:GetAttribute("CenterPos")
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(c) == "Vector3" and c or p.Position, SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 1.35, Phase = 0, Damage = DMG_SPINNER})
		end
	end)
end

local function stepHazards(now: number, snaps: {PlayerSnapshot})
	for _, h in pulseHazards do
		local style = h.Style
		local isActive = (style == nil)
		if style then
			local t = (now + h.CycleOffset) % style.Cycle
			local phase = t < style.WarnAt and 0 or (t < style.ActiveAt and 1 or 2)
			if phase ~= h.LastPhase then
				h.LastPhase = phase
				h.Part:SetAttribute("Active", phase == 2)
				local trans = phase == 0 and style.OffTrans or (phase == 1 and style.WarnTrans or style.ActiveTrans)
				local col = phase == 0 and style.OffColor or (phase == 1 and style.WarnColor or style.ActiveColor)
				local bars = h.VisualBars
				if bars then
					h.Part.Transparency = 1
					for _, bp in bars do
						bp.Transparency = bp.Name == "LaserFloorStrip" and (phase == 2 and 0.15 or (phase == 1 and 0.35 or 0.7)) or trans
						bp.Color = col
					end
				else
					h.Part.Transparency = trans
					h.Part.Color = col
				end
			end
			isActive = (phase == 2)
		end
		if isActive then
			for _, snap in snaps do
				if isOverlappingHazard(snap, h.Part, h.Half, h.IsCylinder, h.HalfX, h.RadiusSq) then
					applyHazardDamage(snap, h.Part.Position, h.Damage)
				end
			end
		end
	end
	for _, h in sweeperHazards do
		local pos = Vector3.new(h.BaseX, h.BaseY + math.sin(now * h.YFreq + h.Phase) * h.YAmp, h.BaseZ + math.sin(now * h.ZFreq + h.Phase) * h.ZAmp)
		h.Part.Position = pos
		for _, snap in snaps do
			if isOverlappingHazard(snap, h.Part, h.Half, false, 0, 0) then applyHazardDamage(snap, pos, h.Damage) end
		end
	end
	for _, h in rotatorHazards do
		h.Part.CFrame = CFrame.new(h.CenterPos) * CFrame.Angles(0, now * h.SpinSpeed + h.Phase, 0)
		for _, snap in snaps do
			if isOverlappingHazard(snap, h.Part, h.Half, false, 0, 0) then applyHazardDamage(snap, h.CenterPos, h.Damage) end
		end
	end
end

local function isSnapSafeHaven(snap: PlayerSnapshot): boolean
	return WorldCycleService.IsPositionShielded(snap.Pos)
end

local function isSnapInGuardBounds(g: GuardAgent, snap: PlayerSnapshot): boolean
	if not snap.Carrying or snap.Cloaked or isSnapSafeHaven(snap) then return false end
	if math.abs(snap.Pos.Y - g.HoverY) > g.VerticalTolerance + 8 then return false end
	return snap.Pos.X >= g.MinX - 18 and snap.Pos.X <= g.MaxX + 18 and snap.Pos.Z >= g.MinZ and snap.Pos.Z <= g.MaxZ
end

local function countPursuersForUser(userId: number): number
	local cnt = 0
	for _, g in guards do
		if g.PursuitTargetUserId == userId then
			cnt += 1
		end
	end
	return cnt
end

local function engageGuardOnPlayer(g: GuardAgent, player: Player, now: number, burstDuration: number)
	local wasChasingThis = (g.PursuitTargetUserId == player.UserId) and g.IsChasing
	g.PursuitTargetUserId = player.UserId
	g.BurstUntil = math.max(g.BurstUntil, now + burstDuration)
	g.IsChasing = true
	g.Model:SetAttribute("Chasing", true)

	if g.AlertGui and g.AlertLabel then
		g.AlertLabel.Text = "! CHASING THIEF !"
		g.AlertLabel.TextColor3 = Color3.fromRGB(255, 75, 75)
		g.AlertGui.Enabled = true
	end

	if not wasChasingThis then
		DataProfileService.FireVFX(player, "GuardAlert", g.CurrentPos)
		local uid = player.UserId
		if (now - (lastAlertNotify[uid] or 0)) >= 1.0 then
			lastAlertNotify[uid] = now
			local n = countPursuersForUser(uid)
			if n >= 2 then
				DataProfileService.Notify(player, string.format("ALERT! %d GUARDS CHASING YOU! Sprint or use [2] Cloak!", n), "Warning", 2.8)
			else
				DataProfileService.Notify(player, "SPOTTED! " .. g.ZoneLabel .. " is chasing you - RUN!", "Warning", 2.5)
			end
		end
	end
end

local function onRelicGrabbed(player: Player, grabPos: Vector3)
	if grabPos.Z >= 0 then return end
	local now = workspace:GetServerTimeNow()
	local meta = DataProfileService.GetMeta(player)
	if meta and now < meta.CloakedUntil then return end

	local bestFresh: GuardAgent? = nil
	local bestFreshDistSq = math.huge
	local bestAny: GuardAgent? = nil
	local bestAnyDistSq = math.huge

	for _, g in guards do
		if not g.Model.Parent then continue end
		if grabPos.Z < g.MinZ or grabPos.Z > g.MaxZ then continue end
		if grabPos.X < g.MinX - 18 or grabPos.X > g.MaxX + 18 then continue end
		if math.abs(grabPos.Y - g.HoverY) > g.VerticalTolerance + 14 then continue end
		local dx, dz = grabPos.X - g.CurrentPos.X, grabPos.Z - g.CurrentPos.Z
		local dSq = dx * dx + dz * dz
		if dSq < bestAnyDistSq then
			bestAnyDistSq = dSq
			bestAny = g
		end
		if g.PursuitTargetUserId ~= player.UserId and dSq < bestFreshDistSq then
			bestFreshDistSq = dSq
			bestFresh = g
		end
	end

	local chosen = bestFresh or bestAny
	if chosen then
		engageGuardOnPlayer(chosen, player, now, 3.0)
	end
end

local function setBossState(b: BossEntity, newState: BossStateName, now: number, duration: number, strikePos: Vector3?)
	b.State = newState
	b.StateStart = now
	b.StateEnd = (duration > 0) and (now + duration) or 0
	b.Model:SetAttribute("BossState", newState)
	b.Model:SetAttribute("BossStateStart", now)
	b.Model:SetAttribute("BossStateDuration", duration)
	if strikePos then
		b.StrikePos = strikePos
		b.Model:SetAttribute("BossStrikePos", strikePos)
	end
end

local function isSnapValidBossTarget(snap: PlayerSnapshot): boolean
	if snap.Cloaked or isSnapSafeHaven(snap) then return false end
	local p = snap.Pos
	return p.X >= BOSS_ZONE_MIN_X and p.X <= BOSS_ZONE_MAX_X
		and p.Z >= BOSS_ZONE_MIN_Z and p.Z <= BOSS_ZONE_MAX_Z
		and p.Y >= BOSS_ZONE_MIN_Y and p.Y <= BOSS_ZONE_MAX_Y
end

local function acquireBossTarget(b: BossEntity, snaps: {PlayerSnapshot}, snapByUserId: {[number]: PlayerSnapshot}): PlayerSnapshot?
	local lockedSnap: PlayerSnapshot? = nil
	local lockedDist = math.huge
	if b.TargetUserId then
		local cand = snapByUserId[b.TargetUserId]
		if cand and isSnapValidBossTarget(cand) then
			lockedSnap = cand
			local dx, dz = cand.Pos.X - b.CurrentPos.X, cand.Pos.Z - b.CurrentPos.Z
			lockedDist = math.sqrt(dx * dx + dz * dz)
		end
	end

	local bestSnap: PlayerSnapshot? = nil
	local bestDist = math.huge
	for _, snap in snaps do
		if not isSnapValidBossTarget(snap) then continue end
		local dx, dz = snap.Pos.X - b.CurrentPos.X, snap.Pos.Z - b.CurrentPos.Z
		local d = math.sqrt(dx * dx + dz * dz)
		if d < bestDist then
			bestDist = d
			bestSnap = snap
		end
	end

	if lockedSnap and (not bestSnap or bestDist >= lockedDist - 15) then
		return lockedSnap
	end
	return bestSnap
end

local function faceBossTowardXZ(b: BossEntity, targetX: number, targetZ: number)
	local dx, dz = targetX - b.CurrentPos.X, targetZ - b.CurrentPos.Z
	local d = math.sqrt(dx * dx + dz * dz)
	if d > 0.1 then
		b.LookDir = Vector3.new(dx / d, 0, dz / d)
	end
end

local function stepBosses(now: number, dt: number, snaps: {PlayerSnapshot}, snapByUserId: {[number]: PlayerSnapshot})
	for _, b in bosses do
		if not b.Model.Parent or not b.RootPart.Parent then
			clearBossWarningParts(b)
			continue
		end

		if b.State == "PATROL" then
			clearBossWarningParts(b)
			local target = acquireBossTarget(b, snaps, snapByUserId)
			if target then
				b.TargetUserId = target.Player.UserId
				b.StuckTime = 0
				b.FlankSign = 0
				setBossState(b, "CHASE", now, 0, nil)
			else
				local wp = b.Waypoints[b.WaypointIndex] or b.HomePos
				local wdx, wdz = wp.X - b.CurrentPos.X, wp.Z - b.CurrentPos.Z
				local wDist = math.sqrt(wdx * wdx + wdz * wdz)
				if wDist <= 4.0 then
					b.WaypointIndex = (b.WaypointIndex % #b.Waypoints) + 1
					b.StuckTime = 0
					wp = b.Waypoints[b.WaypointIndex]
				end
				local prevX, prevZ = b.CurrentPos.X, b.CurrentPos.Z
				local nx, nz, nhy = moveBossWithCollision(b, wp.X, wp.Z, b.PatrolSpeed * dt)
				local mdx, mdz = nx - prevX, nz - prevZ
				local mLen = math.sqrt(mdx * mdx + mdz * mdz)
				b.CurrentPos = Vector3.new(nx, nhy, nz)
				if mLen > 0.05 then
					b.LookDir = Vector3.new(mdx / mLen, 0, mdz / mLen)
					b.StuckTime = 0
				else
					b.StuckTime += dt
					if b.StuckTime >= 0.6 then
						b.WaypointIndex = (b.WaypointIndex % #b.Waypoints) + 1
						b.StuckTime = 0
						b.FlankSign = 0
					end
				end
			end
		elseif b.State == "CHASE" then
			local target = acquireBossTarget(b, snaps, snapByUserId)
			if not target then
				b.TargetUserId = nil
				b.FlankSign = 0
				setBossState(b, "PATROL", now, 0, nil)
			else
				b.TargetUserId = target.Player.UserId
				local tPos = target.Pos
				local dx, dz = tPos.X - b.CurrentPos.X, tPos.Z - b.CurrentPos.Z
				local hDist = math.sqrt(dx * dx + dz * dz)
				faceBossTowardXZ(b, tPos.X, tPos.Z)

				if hDist <= b.AttackTriggerRadius then
					local sx = math.clamp(tPos.X, b.MinX, b.MaxX)
					local sz = math.clamp(tPos.Z, b.MinZ, b.MaxZ)
					local strikePos = Vector3.new(sx, TsunamiConfig.GetFloorYAtZ(sz), sz)
					faceBossTowardXZ(b, strikePos.X, strikePos.Z)
					b.FlankSign = 0
					b.StrikeHitApplied = false
					setBossState(b, "WINDUP", now, BOSS_WINDUP_DURATION, strikePos)
					spawnBossWarningParts(b, strikePos, b.AttackRadius)
					DataProfileService.FireVFX(nil, "BossTelegraph", strikePos, b.AttackRadius, BOSS_WINDUP_DURATION)
				else
					local nx, nz, nhy = moveBossWithCollision(b, tPos.X, tPos.Z, b.ChaseSpeed * dt)
					b.CurrentPos = Vector3.new(nx, nhy, nz)
					faceBossTowardXZ(b, tPos.X, tPos.Z)
				end
			end
		elseif b.State == "WINDUP" then
			faceBossTowardXZ(b, b.StrikePos.X, b.StrikePos.Z)
			local alpha = math.clamp((now - b.StateStart) / BOSS_WINDUP_DURATION, 0, 1)
			updateBossWarningParts(b, alpha)
			if now >= b.StateEnd then
				b.StrikeHitApplied = false
				setBossState(b, "STRIKE", now, BOSS_STRIKE_DURATION, nil)
			end
		elseif b.State == "STRIKE" then
			faceBossTowardXZ(b, b.StrikePos.X, b.StrikePos.Z)
			if not b.StrikeHitApplied then
				b.StrikeHitApplied = true
				executeBossStrikeHit(b)
			end
			if now >= b.StateEnd then
				clearBossWarningParts(b)
				setBossState(b, "RECOVER", now, BOSS_RECOVER_DURATION, nil)
			end
		elseif b.State == "RECOVER" then
			faceBossTowardXZ(b, b.StrikePos.X, b.StrikePos.Z)
			if now >= b.StateEnd then
				local target = acquireBossTarget(b, snaps, snapByUserId)
				if target then
					b.TargetUserId = target.Player.UserId
					b.FlankSign = 0
					setBossState(b, "CHASE", now, 0, nil)
				else
					b.TargetUserId = nil
					b.FlankSign = 0
					setBossState(b, "PATROL", now, 0, nil)
				end
			end
		end

		b.RootPart.CFrame = CFrame.lookAt(b.CurrentPos, b.CurrentPos + b.LookDir)
	end
end

local function stepGuardsAndBosses(now: number, dt: number, snaps: {PlayerSnapshot})
	local snapByUserId: {[number]: PlayerSnapshot} = {}
	for _, snap in snaps do
		snapByUserId[snap.Player.UserId] = snap
	end

	for i, g in guards do
		if not g.Model.Parent then continue end
		local alpha, forward, remFrac = pingpong(now / g.LegTime + g.Phase)
		local patrolPos = g.PointA:Lerp(g.PointB, alpha)
		local patrolDir = forward and g.DirAB or -g.DirAB

		-- 1. Sticky lock on existing thief while inside guard's zone bounds (no distance drop-off!)
		local targetSnap: PlayerSnapshot? = nil
		if g.PursuitTargetUserId then
			local lockedSnap = snapByUserId[g.PursuitTargetUserId]
			if lockedSnap and isSnapInGuardBounds(g, lockedSnap) then
				targetSnap = lockedSnap
			else
				g.PursuitTargetUserId = nil
			end
		end

		-- 2. Otherwise acquire any carrying thief entering DetectRadius (stacks 2nd/3rd guards!)
		if not targetSnap then
			local bestDistSq = g.DetectRadiusSq
			for _, snap in snaps do
				if not isSnapInGuardBounds(g, snap) then continue end
				local dx, dz = snap.Pos.X - g.CurrentPos.X, snap.Pos.Z - g.CurrentPos.Z
				local dSq = dx * dx + dz * dz
				if dSq <= bestDistSq then
					bestDistSq = dSq
					targetSnap = snap
				end
			end
			if targetSnap then
				engageGuardOnPlayer(g, targetSnap.Player, now, 2.0)
			end
		end

		local chasing = targetSnap ~= nil
		local pos: Vector3
		local lookDir: Vector3
		if targetSnap then
			local aimX, aimZ = targetSnap.Pos.X, targetSnap.Pos.Z
			local dxRaw, dzRaw = aimX - g.CurrentPos.X, aimZ - g.CurrentPos.Z
			local rawDist = math.sqrt(dxRaw * dxRaw + dzRaw * dzRaw)
			if rawDist > 10 then
				local ang = i * 1.7
				aimX += math.cos(ang) * 4.5
				aimZ += math.sin(ang) * 4.5
			end
			local dx, dz = aimX - g.CurrentPos.X, aimZ - g.CurrentPos.Z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > 0.2 then
				local spd = (now < g.BurstUntil) and (g.ChaseSpeed * 1.35) or g.ChaseSpeed
				local stepDist = math.min(dist, spd * TICK_INTERVAL)
				local nx, nz, nhy = moveGuardWithCollision(g, aimX, aimZ, stepDist)
				local mdx, mdz = nx - g.CurrentPos.X, nz - g.CurrentPos.Z
				local mLen = math.sqrt(mdx * mdx + mdz * mdz)
				g.HoverY = nhy
				pos = Vector3.new(nx, nhy, nz)
				lookDir = (mLen > 0.05) and Vector3.new(mdx / mLen, 0, mdz / mLen) or Vector3.new(dx / dist, 0, dz / dist)
			else
				pos = g.CurrentPos
				lookDir = patrolDir
			end
		else
			if g.IsChasing then
				g.IsChasing = false
				g.PursuitTargetUserId = nil
				g.FlankSign = 0
				g.Model:SetAttribute("Chasing", false)
				if g.AlertGui and g.AlertLabel then
					if g.HideGuiWhenIdle then
						g.AlertGui.Enabled = false
					else
						g.AlertLabel.Text = g.IdleLabel
						g.AlertLabel.TextColor3 = g.IdleColor
					end
				end
			end
			local dx, dz = patrolPos.X - g.CurrentPos.X, patrolPos.Z - g.CurrentPos.Z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > 1.5 then
				local stepDist = math.min(dist, g.ChaseSpeed * 1.1 * TICK_INTERVAL)
				local nx, nz, nhy = moveGuardWithCollision(g, patrolPos.X, patrolPos.Z, stepDist)
				local mdx, mdz = nx - g.CurrentPos.X, nz - g.CurrentPos.Z
				local mLen = math.sqrt(mdx * mdx + mdz * mdz)
				g.HoverY = nhy
				pos = Vector3.new(nx, nhy, nz)
				lookDir = (mLen > 0.05) and Vector3.new(mdx / mLen, 0, mdz / mLen) or Vector3.new(dx / dist, 0, dz / dist)
			elseif not isInAnyShelterCircle(g, patrolPos.X, patrolPos.Z) then
				g.FlankSign = 0
				g.HoverY = TsunamiConfig.GetFloorYAtZ(patrolPos.Z) + g.HoverOffset
				pos = Vector3.new(patrolPos.X, g.HoverY, patrolPos.Z)
				lookDir = patrolDir
			else
				pos = g.CurrentPos
				lookDir = patrolDir
			end
		end
		g.CurrentPos = pos

		local y = g.HoverY + (g.UseWaddle and (math.abs(math.sin(now * 5.5 + i)) * 0.45) or (math.sin(now * 3.5 + i) * GUARD_HOVER_BOB_AMP))
		local cf = CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(pos.X + lookDir.X, y, pos.Z + lookDir.Z))
		g.Model:PivotTo(g.UseWaddle and (cf * CFrame.Angles(0, 0, math.sin(now * 5.5 + i) * math.rad(7))) or cf)

		local shouldFlash = chasing or (remFrac * g.LegTime <= TURN_WARN_WINDOW)
		local targetWarn = shouldFlash and ((math.floor(now * 10) % 2 == 0) and 1 or 2) or 0
		if targetWarn ~= g.WarnState then
			g.WarnState = targetWarn
			g.Model:SetAttribute("TurnWarning", targetWarn ~= 0)
			for _, fp in g.FlashParts do
				if fp.Part.Parent then
					fp.Part.Color = targetWarn == 0 and fp.BaseColor or (targetWarn == 1 and COLOR_WARN_RED or COLOR_WARN_AMBER)
				end
			end
		end

		for _, snap in snaps do
			if snap.Cloaked or isSnapSafeHaven(snap) or math.abs(snap.Pos.Y - g.HoverY) > g.VerticalTolerance then continue end
			local dx, dz = snap.Pos.X - pos.X, snap.Pos.Z - pos.Z
			if (dx * dx + dz * dz) <= g.ContactRadiusSq then
				if g.IsZone1Rookie and snap.NewbieProtected then
					hitPlayerNonLethal(snap.Player, pos, 32, 0.8, false, g.ZoneLabel)
				else
					killPlayerByNpc(snap.Player, pos, g.ZoneLabel)
				end
			end
		end
	end

	stepBosses(now, dt, snaps, snapByUserId)
end

local function stepShelterDomes(now: number, dt: number, snaps: {PlayerSnapshot})
	local w = WorldCycleService.GetTsunamiState()
	local inWave = (w ~= nil and (w.Phase == "Telegraph" or w.Phase == "Active"))
	local maxSafe, overloadGrace = TsunamiConfig.GetWaveMaxSafe(w and w.WaveType or "Aqua")
	local counts: {[string]: number} = {}

	for _, snap in snaps do
		local s = TsunamiConfig.FindContainingShelter(snap.Pos)
		if s then
			counts[s.Id] = (counts[s.Id] or 0) + 1
		end
	end

	local dirty = false
	local anyUrgent = false
	for _, s in TsunamiConfig.Shelters do
		local tr = domeTrackers[s.Id]
		if not tr then
			tr = {OverloadTimer = 0, DisabledUntil = 0, LastState = "SAFE", LastCount = 0, LastMaxSafe = maxSafe}
			domeTrackers[s.Id] = tr
		end
		local count = counts[s.Id] or 0
		local state = "SAFE"
		local overloadRem = 0
		local overloadRatio = 0
		local disabledRem = 0

		if not inWave then
			tr.OverloadTimer = 0
			tr.DisabledUntil = 0
			state = "SAFE"
		elseif now < tr.DisabledUntil then
			tr.OverloadTimer = 0
			disabledRem = tr.DisabledUntil - now
			state = "DISABLED"
			anyUrgent = true
		elseif count > maxSafe then
			tr.OverloadTimer = math.min(overloadGrace, tr.OverloadTimer + dt)
			if tr.OverloadTimer >= overloadGrace then
				tr.DisabledUntil = now + TsunamiConfig.Shove.DisabledSeconds
				tr.OverloadTimer = 0
				disabledRem = TsunamiConfig.Shove.DisabledSeconds
				state = "DISABLED"
				DataProfileService.FireVFX(nil, "ShelterOverloadBreak", s.Center)
			else
				overloadRatio = tr.OverloadTimer / math.max(0.1, overloadGrace)
				overloadRem = overloadGrace - tr.OverloadTimer
				state = "OVERLOAD"
			end
			anyUrgent = true
		else
			if tr.OverloadTimer > 0 then
				tr.OverloadTimer = math.max(0, tr.OverloadTimer - dt)
				overloadRatio = tr.OverloadTimer / math.max(0.1, overloadGrace)
				overloadRem = overloadGrace - tr.OverloadTimer
				anyUrgent = true
			end
			state = (count >= 2) and "CONTESTED" or "SAFE"
		end

		if state ~= tr.LastState or count ~= tr.LastCount or maxSafe ~= tr.LastMaxSafe then
			tr.LastState = state
			tr.LastCount = count
			tr.LastMaxSafe = maxSafe
			dirty = true
		end
		WorldCycleService.SetDomeStateSnapshot(s.Id, state, count, maxSafe, overloadRatio, overloadRem, disabledRem, tr.DisabledUntil)
	end

	if dirty or (anyUrgent and (now - lastDomeBroadcastAt) >= 0.2) then
		lastDomeBroadcastAt = now
		WorldCycleService.BroadcastShelterStates()
	end
end

local function stepTsunamiWave(now: number, snaps: {PlayerSnapshot})
	local w = WorldCycleService.GetTsunamiState()
	if not w or w.Phase ~= "Active" then
		return
	end
	if w.WaveId ~= lastWaveId then
		lastWaveId = w.WaveId
		table.clear(dealtSegments)
	end

	local track = TsunamiConfig.Track
	local waveZ = TsunamiConfig.ComputeWaveZ(w.StartZ, w.StartTime, w.Speed, now)
	local tier = TsunamiConfig.Tiers[w.WaveType] or TsunamiConfig.Tiers.Aqua
	local halfFront, halfBack = TsunamiConfig.GetWaveHalfExtents(w.WaveType)

	-- Wave-dealt per-segment relic refresh (zero single-frame spike!)
	for _, seg in TsunamiConfig.Segments do
		if not dealtSegments[seg.Index] and waveZ >= seg.TriggerZ then
			dealtSegments[seg.Index] = true
			RelicSpawnerService.DealZoneSegment(seg.Index, w.WaveType, function(pos: Vector3)
				DataProfileService.FireVFX(nil, "MeteorStrike", pos)
			end)
			DataProfileService.FireVFX(nil, "TsunamiDeal", seg.Index, w.WaveType)
		end
	end

	if waveZ > w.EndZ + halfBack then
		return
	end

	local minWaveZ = waveZ - halfBack
	local maxWaveZ = waveZ + halfFront

	for _, snap in snaps do
		local uid = snap.Player.UserId
		local pos = snap.Pos
		if not TsunamiConfig.IsInTrackHitBounds(pos) then continue end
		if isSnapSafeHaven(snap) then
			if hitWaveIdByUser[uid] ~= w.WaveId
				and waveZ > pos.Z + halfBack + 4
				and WorldCycleService.IsPositionShielded(pos)
			then
				BountyService.AwardTsunamiSurvivalBonus(snap.Player, w.WaveId)
			end
			continue
		end

		if hitWaveIdByUser[uid] == w.WaveId then continue end
		if pos.Z < minWaveZ or pos.Z > maxWaveZ then continue end
		if pos.Y > TsunamiConfig.GetFloorYAtZ(pos.Z) + track.WaveHeight then continue end

		hitWaveIdByUser[uid] = w.WaveId
		local char = snap.Player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local meta = DataProfileService.GetMeta(snap.Player)
		local pushX = math.clamp((pos.X - w.CenterX) * 0.14, -18, 18)

		MovementAuthorityService.GrantLaunchGrace(snap.Player, 3.0)

		-- Always drop 1 relic + 25% Cash Insurance + SaveMyLoot across all 3 wave tiers
		if #CarryAndHatchService.GetCarried(snap.Player) > 0 then
			CarryAndHatchService.DropOneCarriedRelic(snap.Player, tier.Name, true, function(entry)
				grantSingleEntryCashInsurance(snap.Player, entry)
			end)
		end

		if tier.HitMode == "DrownKO" then
			DataProfileService.FireVFX(snap.Player, "TsunamiHit", pos, w.WaveType, {
				Mode = "DrownKO",
				PushX = pushX,
				PushY = tier.KnockbackY,
				PushZ = tier.KnockbackZ,
				Tumble = tier.TumbleSeconds,
				Carry = 0,
				WaveSpeed = w.Speed,
			})
			DataProfileService.Notify(snap.Player, "PURGED BY OVERDRIVE SCAN! System reset — 1 relic dropped & 25% Insurance paid!", "Warning", 4.0)
			if char then
				char:SetAttribute("TsunamiDrownKO", true)
			end
			BountyService.ClearOnKO(snap.Player, "Purged by Overdrive Scan")
			if hum and hum.Health > 0 then
				hum.Health = 0
			end
		else
			if root then
				root.AssemblyLinearVelocity = Vector3.new(pushX, tier.KnockbackY, tier.KnockbackZ)
			end
			if meta then
				meta.SlowedUntil = math.max(meta.SlowedUntil, now + tier.SlowSeconds)
			end
			if #CarryAndHatchService.GetCarried(snap.Player) == 0 then
				if tier.HitMode == "HeavySlam" then
					DataProfileService.Notify(snap.Player, "HIT BY BLACKOUT PURGE! Take cover inside a Signal Shield!", "Warning", 3.2)
				else
					DataProfileService.Notify(snap.Player, "SWEPT BY EMP SWEEP! Enter a Signal Shield!", "Warning", 2.8)
				end
			end
			DataProfileService.FireVFX(snap.Player, "TsunamiHit", pos, w.WaveType, {
				Mode = tier.HitMode,
				PushX = pushX,
				PushY = tier.KnockbackY,
				PushZ = tier.KnockbackZ,
				Tumble = tier.TumbleSeconds,
				Carry = tier.CarrySeconds,
				WaveSpeed = w.Speed,
			})
		end
	end
end

function PvEGuardService.GetSummary(): {[string]: number}
	return {GuardCount = #guards, BossCount = #bosses, PulseCount = #pulseHazards, SweeperCount = #sweeperHazards, RotatorCount = #rotatorHazards}
end

function PvEGuardService.Start()
	local world = workspace:WaitForChild("World")
	hazardsFolder = world:WaitForChild("RuntimeHazards") :: Folder
	hazardsFolder:ClearAllChildren()
	local staticWorld: {Instance} = {}
	for _, child in world:GetChildren() do
		if child.Name ~= "RuntimeHazards" and child.Name ~= "RuntimeRelics" and child.Name ~= "RuntimeVFX" then
			table.insert(staticWorld, child)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = staticWorld
	params.IgnoreWater = true
	params.RespectCanCollide = true
	guardCastParams = params
	spawnEnemies()
	collectHazards(world)
	CarryAndHatchService.SetRelicGrabbedHandler(onRelicGrabbed)
	BountyService.SetEnforcerHitHandler(function(player: Player, origin: Vector3, reason: string, pushVel: Vector3)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local meta = DataProfileService.GetMeta(player)
		if root then
			MovementAuthorityService.GrantLaunchGrace(player, 1.5)
			root.AssemblyLinearVelocity = pushVel
		end
		if meta then
			meta.SlowedUntil = math.max(meta.SlowedUntil, workspace:GetServerTimeNow() + 1.2)
		end
		if #CarryAndHatchService.GetCarried(player) > 0 then
			CarryAndHatchService.DropOneCarriedRelic(player, reason, true, function(entry)
				grantSingleEntryCashInsurance(player, entry)
			end)
		else
			DataProfileService.Notify(player, "HIT BY " .. reason .. "! -20% Bounty Fine!", "Warning", 2.8)
		end
		DataProfileService.FireVFX(player, "HazardHit", origin)
	end)
	Players.PlayerRemoving:Connect(function(player)
		hitCooldown[player.UserId] = nil
		lastAlertNotify[player.UserId] = nil
		hitWaveIdByUser[player.UserId] = nil
		for _, g in guards do
			if g.PursuitTargetUserId == player.UserId then
				g.PursuitTargetUserId = nil
			end
		end
		for _, b in bosses do
			if b.TargetUserId == player.UserId then
				b.TargetUserId = nil
			end
		end
	end)

	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < TICK_INTERVAL then return end
		accum %= TICK_INTERVAL

		local now = workspace:GetServerTimeNow()
		local stepDt = (lastTickNow > 0) and math.clamp(now - lastTickNow, 0.01, 0.25) or TICK_INTERVAL
		lastTickNow = now
		local snaps: {PlayerSnapshot} = {}
		for _, p in Players:GetPlayers() do
			local char = p.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local prof, meta = DataProfileService.GetProfile(p), DataProfileService.GetMeta(p)
			if not root or not hum or hum.Health <= 0 or not meta then continue end

			local pos = root.Position
			if prof and prof.OnboardingStep == 6 and pos.Z < -380 then
				if DataProfileService.AdvanceOnboarding(p, 7) then
					DataProfileService.SyncClient(p)
				end
			end
			table.insert(snaps, {
				Player = p, Pos = pos,
				FeetOffset = math.clamp((hum.HipHeight > 0.1 and hum.HipHeight or 2.0) + root.Size.Y * 0.5, 2.2, 3.6),
				HeadOffset = 1.8, Cloaked = now < meta.CloakedUntil, NewbieProtected = now < meta.NewbieEndTime,
				Carrying = #CarryAndHatchService.GetCarried(p) > 0,
			})
		end
		stepHazards(now, snaps)
		stepShelterDomes(now, stepDt, snaps)
		stepGuardsAndBosses(now, stepDt, snaps)
		stepTsunamiWave(now, snaps)
	end)
end

return PvEGuardService
