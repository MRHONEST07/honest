--!native
--!strict
-- Hybrid PvE Patrol Guards & Unique Biome Monsters (Zones 1-15 + Zone 6 & Zone 16 Bosses) & Unified Overlap Hazards
-- Empty-handed players see pure time-function Lerp + pingpong patrols; carrying thieves trigger leashed pursuit!
-- 20Hz server tick; static/dynamic local-space overlap checks; chase/turnaround flash telegraph; 25% Cash Insurance on drop.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local WorldCycleService = require(script.Parent.WorldCycleService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local BountyService = require(script.Parent.BountyService)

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

-- Multi-waypoint patrol loop across Zone 16 Omega Summit (all clear of Shelter_Z16_A at (-56, 124.9, -3880) Radius=8)
local APEX_BOSS_WAYPOINTS: {Vector3} = {
	Vector3.new(0, 124.0, -3915),
	Vector3.new(58, 124.0, -3855),
	Vector3.new(58, 124.0, -3955),
	Vector3.new(-24, 124.0, -3960),
	Vector3.new(-18, 124.0, -3842),
}

type BossStateName = "PATROL" | "CHASE" | "WINDUP" | "STRIKE" | "RECOVER"
type HazardDamage = {Lethal: boolean, PushForce: number, SlowDuration: number, CanDropRelic: boolean, Reason: string}
type FlashPart = {Part: BasePart, BaseColor: Color3, BaseTransparency: number}
type PlayerSnapshot = {Player: Player, Pos: Vector3, Root: BasePart, Hum: Humanoid, FeetOffset: number, HeadOffset: number, Cloaked: boolean, NewbieProtected: boolean, Carrying: boolean, SafeHaven: boolean}
type ShelterCircle = {CenterX: number, CenterZ: number, Radius: number, RadiusSq: number}
type GuardSpec = {Name: string, Rookie: boolean, TemplateName: string?, AbilityKind: string?, AbilityCooldown: number?, MotionStyle: string?, A: Vector3, B: Vector3, Speed: number, ChaseSpeed: number, DetectRadius: number, MinX: number, MaxX: number, MinZ: number, MaxZ: number, Phase: number, HoverY: number, Radius: number, VertTol: number, Label: string}
type GuardAgent = {Model: Model, PointA: Vector3, PointB: Vector3, DirAB: Vector3, LegTime: number, Phase: number, HoverY: number, HoverOffset: number, BodyRadius: number, SphereRadius: number, SkinMargin: number, ShelterCircles: {ShelterCircle}, FlankSign: number, CurrentPos: Vector3, ChaseSpeed: number, DetectRadiusSq: number, MinX: number, MaxX: number, MinZ: number, MaxZ: number, ContactRadiusSq: number, VerticalTolerance: number, UseWaddle: boolean, IsZone1Rookie: boolean, ZoneLabel: string, FlashParts: {FlashPart}, WarnState: number, IsChasing: boolean, PursuitTargetUserId: number?, BurstUntil: number, AlertGui: BillboardGui?, AlertLabel: TextLabel?, HideGuiWhenIdle: boolean, IdleLabel: string, IdleColor: Color3, AbilityKind: string?, AbilityCooldown: number, NextAbilityAt: number, MotionStyle: string, CloakUntil: number, ChargeUntil: number, ChargeDir: Vector3, ChargeSpeed: number}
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
	ZoneMinX: number,
	ZoneMaxX: number,
	ZoneMinZ: number,
	ZoneMaxZ: number,
	ZoneMinY: number,
	ZoneMaxY: number,
	WindupDuration: number,
	StrikeDuration: number,
	RecoverDuration: number,
	MoveDirectModel: boolean,
	IsApexBoss: boolean,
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
type TimedPoolHazard = {Part: BasePart, Center: Vector3, RadiusSq: number, ExpiresAt: number, Damage: HazardDamage}
type TimedStrikeTelegraph = {Ring: Part, Fill: Part, Center: Vector3, Radius: number, RadiusSq: number, StartAt: number, TriggerAt: number, Reason: string, Color: Color3}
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
	{Name = "StarterRookie_1", Rookie = true,  A = Vector3.new(-95, 3.6, -215),  B = Vector3.new(95, 3.6, -215),  Speed = 15.0, ChaseSpeed = 20.0, DetectRadius = 95,  MinX = -102, MaxX = 102, MinZ = -375,  MaxZ = -185,  Phase = 0.00, HoverY = 3.6,  Radius = 5.5, VertTol = 10, Label = "Rookie Guard"},
	{Name = "CanyonGuard_1",   Rookie = false, A = Vector3.new(-90, 12.2, -535), B = Vector3.new(90, 12.2, -535), Speed = 20.0, ChaseSpeed = 26.0, DetectRadius = 110, MinX = -100, MaxX = 100, MinZ = -618,  MaxZ = -410,  Phase = 0.20, HoverY = 12.2, Radius = 6.5, VertTol = 12, Label = "Candy Canyon Guard"},
	{Name = "SkywayGuard_1",   Rookie = false, A = Vector3.new(90, 20.2, -780),  B = Vector3.new(-90, 20.2, -780),Speed = 22.0, ChaseSpeed = 28.0, DetectRadius = 115, MinX = -100, MaxX = 100, MinZ = -858,  MaxZ = -650,  Phase = 0.45, HoverY = 20.2, Radius = 6.5, VertTol = 12, Label = "Aqua Skyway Guard"},
	{Name = "TempleGuard_1",   Rookie = false, A = Vector3.new(-90, 28.2, -935), B = Vector3.new(90, 28.2, -935), Speed = 24.0, ChaseSpeed = 30.0, DetectRadius = 120, MinX = -100, MaxX = 100, MinZ = -1098, MaxZ = -890,  Phase = 0.70, HoverY = 28.2, Radius = 6.8, VertTol = 12, Label = "Prism Temple Guard"},
	{Name = "VoidGuard_1",     Rookie = false, A = Vector3.new(90, 36.2, -1225), B = Vector3.new(-90, 36.2, -1225),Speed = 26.0, ChaseSpeed = 32.0, DetectRadius = 125, MinX = -100, MaxX = 100, MinZ = -1338, MaxZ = -1130, Phase = 0.15, HoverY = 36.2, Radius = 7.0, VertTol = 12, Label = "Ultra Rift Guard"},

	-- Zones 7-15: 9 Brand-New Unique Biome NPC Monsters (zero copies, escalating speed + unique signature combat abilities!)
	{Name = "MagmaStalker_Z7",      Rookie = false, TemplateName = "Monster_Z7_MagmaStalker",      AbilityKind = "LungePounce",    AbilityCooldown = 4.5, MotionStyle = "Stalker",    A = Vector3.new(-88, 53.0, -1730), B = Vector3.new(30, 53.0, -1730),  Speed = 27.5, ChaseSpeed = 34.0, DetectRadius = 128, MinX = -100, MaxX = 100, MinZ = -1838, MaxZ = -1630, Phase = 0.05, HoverY = 53.0,  Radius = 7.0, VertTol = 12, Label = "Magma Stalker"},
	{Name = "FrostWraith_Z8",       Rookie = false, TemplateName = "Monster_Z8_FrostWraith",       AbilityKind = "CryoNova",       AbilityCooldown = 5.0, MotionStyle = "Wraith",     A = Vector3.new(88, 62.0, -1965),  B = Vector3.new(-30, 62.0, -1965), Speed = 29.0, ChaseSpeed = 36.0, DetectRadius = 132, MinX = -100, MaxX = 100, MinZ = -2078, MaxZ = -1870, Phase = 0.25, HoverY = 62.0,  Radius = 7.2, VertTol = 12, Label = "Frost Wraith"},
	{Name = "VenomArachnid_Z9",     Rookie = false, TemplateName = "Monster_Z9_VenomArachnid",     AbilityKind = "AcidSpit",       AbilityCooldown = 4.8, MotionStyle = "Scuttle",    A = Vector3.new(-88, 69.0, -2205), B = Vector3.new(30, 69.0, -2205),  Speed = 30.5, ChaseSpeed = 38.0, DetectRadius = 136, MinX = -100, MaxX = 100, MinZ = -2318, MaxZ = -2110, Phase = 0.40, HoverY = 69.0,  Radius = 7.6, VertTol = 12, Label = "Venom Arachnid"},
	{Name = "PhantomMantis_Z10",    Rookie = false, TemplateName = "Monster_Z10_PhantomMantis",    AbilityKind = "PhaseBlink",     AbilityCooldown = 5.2, MotionStyle = "Assassin",   A = Vector3.new(88, 78.0, -2445),  B = Vector3.new(-26, 78.0, -2445), Speed = 32.0, ChaseSpeed = 40.0, DetectRadius = 140, MinX = -100, MaxX = 100, MinZ = -2558, MaxZ = -2350, Phase = 0.60, HoverY = 78.0,  Radius = 7.4, VertTol = 12, Label = "Phantom Mantis"},
	{Name = "SolarScarab_Z11",      Rookie = false, TemplateName = "Monster_Z11_SolarScarab",      AbilityKind = "SolarStrike",    AbilityCooldown = 5.0, MotionStyle = "Hover",      A = Vector3.new(-88, 86.0, -2685), B = Vector3.new(30, 86.0, -2685),  Speed = 33.5, ChaseSpeed = 42.0, DetectRadius = 144, MinX = -100, MaxX = 100, MinZ = -2798, MaxZ = -2590, Phase = 0.15, HoverY = 86.0,  Radius = 7.8, VertTol = 12, Label = "Solar Scarab"},
	{Name = "AbyssalKraken_Z12",    Rookie = false, TemplateName = "Monster_Z12_AbyssalKraken",    AbilityKind = "VortexPull",     AbilityCooldown = 5.2, MotionStyle = "Float",      A = Vector3.new(88, 95.0, -2925),  B = Vector3.new(-28, 95.0, -2925), Speed = 35.0, ChaseSpeed = 43.5, DetectRadius = 148, MinX = -100, MaxX = 100, MinZ = -3038, MaxZ = -2830, Phase = 0.35, HoverY = 95.0,  Radius = 8.2, VertTol = 14, Label = "Abyssal Kraken"},
	{Name = "VoltSerpent_Z13",      Rookie = false, TemplateName = "Monster_Z13_VoltSerpent",      AbilityKind = "ChainLightning", AbilityCooldown = 4.6, MotionStyle = "Serpent",    A = Vector3.new(-88, 102.0, -3165),B = Vector3.new(28, 102.0, -3165), Speed = 37.0, ChaseSpeed = 45.5, DetectRadius = 152, MinX = -100, MaxX = 100, MinZ = -3278, MaxZ = -3070, Phase = 0.55, HoverY = 102.0, Radius = 7.8, VertTol = 14, Label = "Volt Serpent"},
	{Name = "CrimsonJuggernaut_Z14",Rookie = false, TemplateName = "Monster_Z14_CrimsonJuggernaut",AbilityKind = "BullCharge",     AbilityCooldown = 5.0, MotionStyle = "Stomp",      A = Vector3.new(88, 111.0, -3405), B = Vector3.new(-26, 111.0, -3405),Speed = 38.0, ChaseSpeed = 46.5, DetectRadius = 156, MinX = -100, MaxX = 100, MinZ = -3518, MaxZ = -3310, Phase = 0.75, HoverY = 111.0, Radius = 8.4, VertTol = 14, Label = "Crimson Juggernaut"},
	{Name = "NebulaSeraph_Z15",     Rookie = false, TemplateName = "Monster_Z15_NebulaSeraph",     AbilityKind = "StarBarrage",    AbilityCooldown = 4.8, MotionStyle = "Seraph",     A = Vector3.new(-88, 120.0, -3645),B = Vector3.new(26, 120.0, -3645), Speed = 40.0, ChaseSpeed = 48.5, DetectRadius = 160, MinX = -100, MaxX = 100, MinZ = -3758, MaxZ = -3550, Phase = 0.90, HoverY = 120.0, Radius = 8.5, VertTol = 14, Label = "Nebula Seraph"},
}

local timedPools: {TimedPoolHazard} = {}
local timedStrikes: {TimedStrikeTelegraph} = {}

local lethalCooldown: {[number]: number} = {}
local nonLethalCooldown: {[number]: number} = {}
local lastAlertNotify: {[number]: number} = {}
local hitWaveIdByUser: {[number]: number} = {}
local dealtSegments: {[number]: boolean} = {}
local snapByUserId: {[number]: PlayerSnapshot} = {}
local domeCounts: {[string]: number} = {}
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

		-- Tangent flank steering around circular dome (sticky sign prevents oscillation)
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

local function handleRelicDrop(player: Player, origin: Vector3, dropReason: string?)
	if dropReason and #CarryAndHatchService.GetCarried(player) > 0 then
		-- 25% PvE Cash Insurance is deferred in CarryAndHatchService until rescue window expires unrecovered & unrescued.
		CarryAndHatchService.DropCarriedRelics(player, dropReason, true)
	end
	DataProfileService.FireVFX(player, "HazardHit", origin)
end

local function killPlayerByNpc(player: Player, origin: Vector3, npcName: string)
	local now = workspace:GetServerTimeNow()
	if (now - (lethalCooldown[player.UserId] or 0)) < 1.2 then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or not char:FindFirstChild("HumanoidRootPart") then return end
	lethalCooldown[player.UserId] = now
	handleRelicDrop(player, origin, "Eliminated by " .. npcName)
	DataProfileService.Notify(player, "CAUGHT by " .. npcName .. "! Train Speed on the Treadmill to outrun them!", "Warning", 3.5)
	hum.Health = 0
end

-- Dedicated Boss lethal strike: never silently dropped by prior non-lethal cooldown
local function killPlayerByBoss(player: Player, origin: Vector3, bossName: string)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or not char:FindFirstChild("HumanoidRootPart") then return end
	lethalCooldown[player.UserId] = workspace:GetServerTimeNow()
	handleRelicDrop(player, origin, "Eliminated by " .. bossName)
	DataProfileService.Notify(player, "CRUSHED by " .. bossName .. "! Escape the red impact ring or shelter in Dome!", "Warning", 3.5)
	hum.Health = 0
end

local function hitPlayerNonLethal(player: Player, origin: Vector3, pushForce: number, slowDuration: number, canDropRelic: boolean, reason: string)
	local now = workspace:GetServerTimeNow()
	if (now - (nonLethalCooldown[player.UserId] or 0)) < 1.6 then return end
	local meta = DataProfileService.GetMeta(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not meta or not root then return end
	nonLethalCooldown[player.UserId] = now

	local dir = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
	dir = (dir.Magnitude < 0.5) and Vector3.new(0, 0, 1) or dir.Unit
	MovementAuthorityService.GrantLaunchGrace(player, 1.0)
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

local function spawnTimedStrikeTelegraph(center: Vector3, radius: number, windupSec: number, color: Color3, reason: string)
	local now = workspace:GetServerTimeNow()
	local ring = Instance.new("Part")
	ring.Name = "MonsterStrikeRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true; ring.CanCollide = false; ring.CanQuery = false; ring.CanTouch = false; ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.55
	ring.Size = Vector3.new(0.22, radius * 2, radius * 2)
	ring.CFrame = CFrame.new(center.X, center.Y + 0.25, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = hazardsFolder

	local fill = Instance.new("Part")
	fill.Name = "MonsterStrikeFill"
	fill.Shape = Enum.PartType.Cylinder
	fill.Anchored = true; fill.CanCollide = false; fill.CanQuery = false; fill.CanTouch = false; fill.CastShadow = false
	fill.Material = Enum.Material.SmoothPlastic
	fill.Color = color
	fill.Transparency = 0.62
	fill.Size = Vector3.new(0.28, 3, 3)
	fill.CFrame = CFrame.new(center.X, center.Y + 0.30, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	fill.Parent = hazardsFolder

	table.insert(timedStrikes, {
		Ring = ring, Fill = fill, Center = center, Radius = radius, RadiusSq = radius * radius,
		StartAt = now, TriggerAt = now + windupSec, Reason = reason, Color = color,
	})
end

local function spawnTimedAcidPool(center: Vector3, radius: number, duration: number, reason: string)
	local now = workspace:GetServerTimeNow()
	local pool = Instance.new("Part")
	pool.Name = "VenomAcidPool"
	pool.Shape = Enum.PartType.Cylinder
	pool.Anchored = true; pool.CanCollide = false; pool.CanQuery = false; pool.CanTouch = false; pool.CastShadow = false
	pool.Material = Enum.Material.Neon
	pool.Color = Color3.fromRGB(108, 255, 48)
	pool.Transparency = 0.35
	pool.Size = Vector3.new(0.32, radius * 2, radius * 2)
	pool.CFrame = CFrame.new(center.X, center.Y + 0.22, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	pool.Parent = hazardsFolder
	table.insert(timedPools, {
		Part = pool, Center = center, RadiusSq = radius * radius, ExpiresAt = now + duration,
		Damage = {Lethal = false, PushForce = 56, SlowDuration = 2.4, CanDropRelic = true, Reason = reason},
	})
end

local function executeBossStrikeHit(b: BossEntity)
	local flashColor = b.IsApexBoss and Color3.fromRGB(0, 255, 215) or Color3.fromRGB(255, 218, 72)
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

	-- Zone 16 Apex Boss bonus phase: Twin Temporal Rift Strikes flanking the primary Chrono Nova!
	if b.IsApexBoss then
		for _, off in ipairs({Vector3.new(-22, 0, 14), Vector3.new(22, 0, -14)}) do
			local rx = math.clamp(center.X + off.X, b.MinX, b.MaxX)
			local rz = math.clamp(center.Z + off.Z, b.MinZ, b.MaxZ)
			local rPos = Vector3.new(rx, TsunamiConfig.GetFloorYAtZ(rz), rz)
			spawnTimedStrikeTelegraph(rPos, 14.5, 0.90, Color3.fromRGB(0, 255, 215), b.Name .. " Temporal Rift")
		end
	end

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
		local customTpl = sp.TemplateName and templates:FindFirstChild(sp.TemplateName) or nil
		local chosenTpl = customTpl or (sp.Rookie and rookieTpl or guardTpl)
		local m = chosenTpl:Clone() :: Model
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
			if d:IsA("BasePart") then table.insert(flashParts, {Part = d, BaseColor = d.Color, BaseTransparency = d.Transparency}) end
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
		elseif sp.TemplateName then
			local existingTag = m:FindFirstChild("ChaseAlertTag", true) :: BillboardGui?
			local existingLbl = existingTag and existingTag:FindFirstChild("StatusText", true) :: TextLabel?
			if existingTag and existingLbl then
				alertGui = existingTag
				alertLabel = existingLbl
				hideWhenIdle = false
				idleLabel = existingLbl.Text
				idleColor = existingLbl.TextColor3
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
			AbilityKind = sp.AbilityKind, AbilityCooldown = sp.AbilityCooldown or 5.0, NextAbilityAt = 0,
			MotionStyle = sp.MotionStyle or "Hover", CloakUntil = 0, ChargeUntil = 0, ChargeDir = Vector3.new(0, 0, -1), ChargeSpeed = 68,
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
			ZoneMinX = BOSS_ZONE_MIN_X,
			ZoneMaxX = BOSS_ZONE_MAX_X,
			ZoneMinZ = BOSS_ZONE_MIN_Z,
			ZoneMaxZ = BOSS_ZONE_MAX_Z,
			ZoneMinY = BOSS_ZONE_MIN_Y,
			ZoneMaxY = BOSS_ZONE_MAX_Y,
			WindupDuration = BOSS_WINDUP_DURATION,
			StrikeDuration = BOSS_STRIKE_DURATION,
			RecoverDuration = BOSS_RECOVER_DURATION,
			MoveDirectModel = false,
			IsApexBoss = false,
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

	-- Zone 16 Apex World Boss: Chronos Leviathan (completely unique dragon-titan boss!)
	local apexTpl = templates:FindFirstChild("Boss_Z16_ChronosLeviathan")
	if apexTpl then
		local apexBoss = apexTpl:Clone() :: Model
		apexBoss.Name = "ChronosLeviathanBoss"
		apexBoss.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		for _, d in apexBoss:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true; d.CanCollide = false; d.CanQuery = false; d.CanTouch = false
			end
		end
		local torso = (apexBoss:FindFirstChild("Torso") or apexBoss.PrimaryPart or apexBoss:FindFirstChildWhichIsA("BasePart")) :: BasePart?
		if not torso then
			warn("[PvEGuardService] ChronosLeviathanBoss template missing BasePart; skipping spawn")
			apexBoss:Destroy()
		else
			local apexMinY = measureModelMinYRelativeTo(apexBoss, torso.CFrame)
			local apexHoverOffset = math.max(0, -apexMinY) + 1.8
			local wp1 = APEX_BOSS_WAYPOINTS[1]
			local initPos = Vector3.new(wp1.X, wp1.Y + apexHoverOffset, wp1.Z)
			apexBoss.PrimaryPart = torso
			apexBoss:PivotTo(CFrame.new(initPos))
			apexBoss:SetAttribute("IsApexBoss", true)
			apexBoss:SetAttribute("BossState", "PATROL")
			apexBoss:SetAttribute("BossStateStart", now)
			apexBoss:SetAttribute("BossStateDuration", 0)
			apexBoss:SetAttribute("BossStrikePos", initPos)
			apexBoss:SetAttribute("BossAttackRadius", 26.0)
			apexBoss.Parent = hazardsFolder

			local apexBodyR = 6.5
			local apexSphereR = 2.8
			local apexSkin = math.max(0.8, apexBodyR - apexSphereR + GUARD_WALL_SKIN_PAD)
			local apexShelters = buildShelterCircles(-92, 92, -3995, -3805, apexBodyR + GUARD_SHELTER_MARGIN)
			-- Keep MoveDirectModel=true until client VFXAndGuideController drives BossRoot for ChronosLeviathanBoss.
			table.insert(bosses, {
				Name = "Chronos Leviathan",
				Model = apexBoss,
				RootPart = torso,
				HomePos = Vector3.new(0, 124.0, -3915),
				CurrentPos = initPos,
				LookDir = Vector3.new(0, 0, -1),
				HoverOffset = apexHoverOffset,
				BodyRadius = apexBodyR,
				SphereRadius = apexSphereR,
				SkinMargin = apexSkin,
				ShelterCircles = apexShelters,
				FlankSign = 0,
				MinX = -90, MaxX = 90, MinZ = -3990, MaxZ = -3810,
				ZoneMinX = -108, ZoneMaxX = 108, ZoneMinZ = -4018, ZoneMaxZ = -3785, ZoneMinY = 120.0, ZoneMaxY = 160.0,
				WindupDuration = 1.05, StrikeDuration = 0.35, RecoverDuration = 1.0,
				MoveDirectModel = true,
				IsApexBoss = true,
				Waypoints = APEX_BOSS_WAYPOINTS,
				WaypointIndex = 2,
				StuckTime = 0,
				PatrolSpeed = 24.0,
				ChaseSpeed = 44.0,
				AttackTriggerRadius = 28.0,
				AttackRadius = 26.0,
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
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(cp) == "Vector3" and cp or Vector3.new(0, 24.0, -990), SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 0.68, Phase = tonumber(p:GetAttribute("Phase")) or 0, Damage = DMG_ROTATOR})
		end
	end)
	eachPart(z5 and z5:FindFirstChild("VoidPulseLasers"), function(p)
		table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = false, HalfX = 0, RadiusSq = 0, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_PULSE_LASER, LastPhase = -1, Damage = DMG_PULSE})
	end)
	eachPart(z5 and z5:FindFirstChild("VoidSweepers"), function(p)
		table.insert(sweeperHazards, {Part = p, Half = p.Size * 0.5, BaseX = tonumber(p:GetAttribute("BaseX")) or p.Position.X, BaseY = tonumber(p:GetAttribute("BaseY")) or 32.0, BaseZ = tonumber(p:GetAttribute("BaseZ")) or p.Position.Z, Phase = tonumber(p:GetAttribute("PhaseOffset")) or 0, YAmp = 1.6, YFreq = 2.8, ZAmp = 28, ZFreq = 1.85, Damage = DMG_SWEEP})
	end)
	eachPart(z6 and z6:FindFirstChild("VaultObstacles"), function(p)
		if p.Name:find("VaultGeyser_") then
			local r = math.min(p.Size.Y, p.Size.Z) * 0.5 + 1.0
			table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = true, HalfX = p.Size.X * 0.5, RadiusSq = r * r, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_GEYSER, LastPhase = -1, Damage = DMG_GEYSER})
		elseif p.Name:find("VaultRotator_") then
			local cp = p:GetAttribute("CenterPos")
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(cp) == "Vector3" and cp or Vector3.new(0, 42.0, -1490), SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 0.78, Phase = tonumber(p:GetAttribute("Phase")) or 0, Damage = DMG_ROTATOR})
		end
	end)
	eachPart(z2 and z2:FindFirstChild("SweepingLasers"), function(p)
		table.insert(sweeperHazards, {Part = p, Half = p.Size * 0.5, BaseX = tonumber(p:GetAttribute("BaseX")) or p.Position.X, BaseY = 8.0, BaseZ = tonumber(p:GetAttribute("BaseZ")) or -500, Phase = tonumber(p:GetAttribute("PhaseOffset")) or 0, YAmp = 1.6, YFreq = 2.8, ZAmp = 28, ZFreq = 1.75, Damage = DMG_SWEEP})
	end)
	eachPart(z2 and z2:FindFirstChild("CanyonSpinners"), function(p)
		if p.Name:find("SpinnerBar_") then
			local c = p:GetAttribute("CenterPos")
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(c) == "Vector3" and c or p.Position, SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 1.35, Phase = 0, Damage = DMG_SPINNER})
		end
	end)

	-- Generic data-driven hazard collection for Zones 7-16 (Layout/BiomeHazards)
	for _, zDef in GameConfig.Zones do
		local lay = layoutOf(zDef.Folder)
		local bh = lay and lay:FindFirstChild("BiomeHazards")
		eachPart(bh, function(p)
			local kind = tostring(p:GetAttribute("HazardKind") or "")
			local isLethal = (p:GetAttribute("Lethal") ~= false)
			local reason = tostring(p:GetAttribute("Reason") or (zDef.Name .. " Hazard"))
			local dmg: HazardDamage = isLethal
				and {Lethal = true, PushForce = 0, SlowDuration = 0, CanDropRelic = false, Reason = reason}
				or {Lethal = false, PushForce = 56, SlowDuration = 2.0, CanDropRelic = true, Reason = reason}
			if kind == "Geyser" or kind == "Pulse" then
				local offCol = p:GetAttribute("OffColor")
				local warnCol = p:GetAttribute("WarnColor")
				local actCol = p:GetAttribute("ActiveColor")
				local style: PulseStyle = {
					Cycle = tonumber(p:GetAttribute("Cycle")) or 3.6,
					WarnAt = tonumber(p:GetAttribute("WarnAt")) or 1.2,
					ActiveAt = tonumber(p:GetAttribute("ActiveAt")) or 2.0,
					OffColor = typeof(offCol) == "Color3" and offCol or Color3.fromRGB(80, 40, 120),
					OffTrans = 0.92,
					WarnColor = typeof(warnCol) == "Color3" and warnCol or Color3.fromRGB(255, 220, 50),
					WarnTrans = 0.45,
					ActiveColor = typeof(actCol) == "Color3" and actCol or Color3.fromRGB(255, 50, 90),
					ActiveTrans = 0.12,
				}
				local isCyl = (kind == "Geyser")
				local r = isCyl and (math.min(p.Size.Y, p.Size.Z) * 0.5 + 1.0) or 0
				table.insert(pulseHazards, {
					Part = p, Half = p.Size * 0.5, IsCylinder = isCyl, HalfX = isCyl and (p.Size.X * 0.5) or 0,
					RadiusSq = r * r, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0,
					Style = style, LastPhase = -1, Damage = dmg,
				})
			elseif kind == "Sweeper" then
				table.insert(sweeperHazards, {
					Part = p, Half = p.Size * 0.5,
					BaseX = tonumber(p:GetAttribute("BaseX")) or p.Position.X,
					BaseY = tonumber(p:GetAttribute("BaseY")) or p.Position.Y,
					BaseZ = tonumber(p:GetAttribute("BaseZ")) or p.Position.Z,
					Phase = tonumber(p:GetAttribute("PhaseOffset")) or 0,
					YAmp = tonumber(p:GetAttribute("YAmp")) or 1.2,
					YFreq = tonumber(p:GetAttribute("YFreq")) or 2.8,
					ZAmp = tonumber(p:GetAttribute("ZAmp")) or 26,
					ZFreq = tonumber(p:GetAttribute("ZFreq")) or 2.0,
					Damage = dmg,
				})
			elseif kind == "Rotator" then
				local cp = p:GetAttribute("CenterPos")
				table.insert(rotatorHazards, {
					Part = p, Half = p.Size * 0.5,
					CenterPos = typeof(cp) == "Vector3" and cp or p.Position,
					SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 1.1,
					Phase = tonumber(p:GetAttribute("Phase")) or 0,
					Damage = dmg,
				})
			end
		end)
	end
end

local function isSnapSafeHaven(snap: PlayerSnapshot): boolean
	return snap.SafeHaven
end

local function stepHazards(now: number, snaps: {PlayerSnapshot})
	for _, h in pulseHazards do
		if not h.Part.Parent then continue end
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
				if isSnapSafeHaven(snap) then continue end
				if isOverlappingHazard(snap, h.Part, h.Half, h.IsCylinder, h.HalfX, h.RadiusSq) then
					applyHazardDamage(snap, h.Part.Position, h.Damage)
				end
			end
		end
	end
	for _, h in sweeperHazards do
		if not h.Part.Parent then continue end
		local pos = Vector3.new(h.BaseX, h.BaseY + math.sin(now * h.YFreq + h.Phase) * h.YAmp, h.BaseZ + math.sin(now * h.ZFreq + h.Phase) * h.ZAmp)
		h.Part.Position = pos
		for _, snap in snaps do
			if isSnapSafeHaven(snap) then continue end
			if isOverlappingHazard(snap, h.Part, h.Half, false, 0, 0) then applyHazardDamage(snap, pos, h.Damage) end
		end
	end
	for _, h in rotatorHazards do
		if not h.Part.Parent then continue end
		h.Part.CFrame = CFrame.new(h.CenterPos) * CFrame.Angles(0, now * h.SpinSpeed + h.Phase, 0)
		for _, snap in snaps do
			if isSnapSafeHaven(snap) then continue end
			if isOverlappingHazard(snap, h.Part, h.Half, false, 0, 0) then applyHazardDamage(snap, h.CenterPos, h.Damage) end
		end
	end

	-- Step temporary monster acid pools (Venom Arachnid)
	for i = #timedPools, 1, -1 do
		local tp = timedPools[i]
		if now >= tp.ExpiresAt or not tp.Part.Parent then
			if tp.Part.Parent then tp.Part:Destroy() end
			table.remove(timedPools, i)
		else
			for _, snap in snaps do
				if isSnapSafeHaven(snap) then continue end
				local dx, dz = snap.Pos.X - tp.Center.X, snap.Pos.Z - tp.Center.Z
				if (dx * dx + dz * dz) <= tp.RadiusSq and math.abs(snap.Pos.Y - tp.Center.Y) <= 7.5 then
					applyHazardDamage(snap, tp.Center, tp.Damage)
				end
			end
		end
	end

	-- Step temporary telegraphed AoE strikes (Solar Scarab, Volt Serpent, Nebula Seraph, Chronos Leviathan)
	for i = #timedStrikes, 1, -1 do
		local ts = timedStrikes[i]
		local dur = math.max(0.1, ts.TriggerAt - ts.StartAt)
		local alpha = math.clamp((now - ts.StartAt) / dur, 0, 1)
		if ts.Fill.Parent then
			local dia = 3 + (ts.Radius * 2 - 3) * alpha
			ts.Fill.Size = Vector3.new(0.28, dia, dia)
			ts.Fill.Transparency = 0.62 - alpha * 0.40
		end
		if now >= ts.TriggerAt then
			DataProfileService.FireVFX(nil, "BossShockwave", ts.Center, ts.Radius)
			for _, snap in snaps do
				if isSnapSafeHaven(snap) then continue end
				local dx, dz = snap.Pos.X - ts.Center.X, snap.Pos.Z - ts.Center.Z
				if (dx * dx + dz * dz) <= ts.RadiusSq and math.abs(snap.Pos.Y - ts.Center.Y) <= 12 then
					killPlayerByNpc(snap.Player, ts.Center, ts.Reason)
				end
			end
			if ts.Ring.Parent then ts.Ring:Destroy() end
			if ts.Fill.Parent then ts.Fill:Destroy() end
			table.remove(timedStrikes, i)
		end
	end
end

local function isSnapInGuardBounds(g: GuardAgent, snap: PlayerSnapshot): boolean
	if not snap.Carrying or snap.Cloaked or isSnapSafeHaven(snap) then return false end
	if snap.Pos.Z >= TsunamiConfig.Track.EndZ then return false end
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
	if grabPos.Z >= TsunamiConfig.Track.EndZ then return end
	if WorldCycleService.IsPositionShielded(grabPos) then return end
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

local function isSnapValidBossTarget(b: BossEntity, snap: PlayerSnapshot): boolean
	if snap.Cloaked or isSnapSafeHaven(snap) then return false end
	local p = snap.Pos
	return p.X >= b.ZoneMinX and p.X <= b.ZoneMaxX
		and p.Z >= b.ZoneMinZ and p.Z <= b.ZoneMaxZ
		and p.Y >= b.ZoneMinY and p.Y <= b.ZoneMaxY
end

local function acquireBossTarget(b: BossEntity, snaps: {PlayerSnapshot}, snapByUserId: {[number]: PlayerSnapshot}): PlayerSnapshot?
	local lockedSnap: PlayerSnapshot? = nil
	local lockedDist = math.huge
	if b.TargetUserId then
		local cand = snapByUserId[b.TargetUserId]
		if cand and isSnapValidBossTarget(b, cand) then
			lockedSnap = cand
			local dx, dz = cand.Pos.X - b.CurrentPos.X, cand.Pos.Z - b.CurrentPos.Z
			lockedDist = math.sqrt(dx * dx + dz * dz)
		end
	end

	local bestSnap: PlayerSnapshot? = nil
	local bestDist = math.huge
	for _, snap in snaps do
		if not isSnapValidBossTarget(b, snap) then continue end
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
					setBossState(b, "WINDUP", now, b.WindupDuration, strikePos)
					spawnBossWarningParts(b, strikePos, b.AttackRadius)
					DataProfileService.FireVFX(nil, "BossTelegraph", strikePos, b.AttackRadius, b.WindupDuration)
				else
					local prevX, prevZ = b.CurrentPos.X, b.CurrentPos.Z
					local nx, nz, nhy = moveBossWithCollision(b, tPos.X, tPos.Z, b.ChaseSpeed * dt)
					local mdx, mdz = nx - prevX, nz - prevZ
					b.CurrentPos = Vector3.new(nx, nhy, nz)
					faceBossTowardXZ(b, tPos.X, tPos.Z)
					if (mdx * mdx + mdz * mdz) > 0.0025 then
						b.StuckTime = 0
					else
						b.StuckTime += dt
						if b.StuckTime >= 4.0 then
							b.TargetUserId = nil
							b.StuckTime = 0
							b.FlankSign = 0
							setBossState(b, "PATROL", now, 0, nil)
						elseif b.StuckTime >= 2.0 then
							b.FlankSign = (b.FlankSign == 0) and 1 or -b.FlankSign
						end
					end
				end
			end
		elseif b.State == "WINDUP" then
			faceBossTowardXZ(b, b.StrikePos.X, b.StrikePos.Z)
			local alpha = math.clamp((now - b.StateStart) / b.WindupDuration, 0, 1)
			updateBossWarningParts(b, alpha)
			if now >= b.StateEnd then
				b.StrikeHitApplied = false
				setBossState(b, "STRIKE", now, b.StrikeDuration, nil)
			end
		elseif b.State == "STRIKE" then
			faceBossTowardXZ(b, b.StrikePos.X, b.StrikePos.Z)
			if not b.StrikeHitApplied then
				b.StrikeHitApplied = true
				executeBossStrikeHit(b)
			end
			if now >= b.StateEnd then
				clearBossWarningParts(b)
				setBossState(b, "RECOVER", now, b.RecoverDuration, nil)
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

		if b.MoveDirectModel then
			local bob = (b.State == "WINDUP") and (2.2 + math.sin(now * 24) * 0.35) or (math.sin(now * 2.6) * 1.4)
			local tilt = (b.State == "STRIKE") and math.rad(-18) or ((b.State == "WINDUP") and math.rad(14) or 0)
			local p = Vector3.new(b.CurrentPos.X, b.CurrentPos.Y + bob, b.CurrentPos.Z)
			b.Model:PivotTo(CFrame.lookAt(p, p + b.LookDir) * CFrame.Angles(tilt, 0, 0))
		else
			b.RootPart.CFrame = CFrame.lookAt(b.CurrentPos, b.CurrentPos + b.LookDir)
		end
	end
end

local function triggerUniqueMonsterAbility(g: GuardAgent, targetSnap: PlayerSnapshot, now: number, snaps: {PlayerSnapshot})
	local kind = g.AbilityKind
	if not kind or now < g.NextAbilityAt then return end
	local tPos = targetSnap.Pos
	local dx, dz = tPos.X - g.CurrentPos.X, tPos.Z - g.CurrentPos.Z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist > 68 then return end

	g.NextAbilityAt = now + g.AbilityCooldown
	if kind == "LungePounce" then
		g.BurstUntil = math.max(g.BurstUntil, now + 1.35)
		DataProfileService.FireVFX(nil, "GuardAlert", g.CurrentPos)
	elseif kind == "CryoNova" then
		DataProfileService.FireVFX(nil, "BossShockwave", Vector3.new(g.CurrentPos.X, TsunamiConfig.GetFloorYAtZ(g.CurrentPos.Z), g.CurrentPos.Z), 20)
		for _, snap in snaps do
			if snap.Cloaked or snap.NewbieProtected or isSnapSafeHaven(snap) then continue end
			local sdx, sdz = snap.Pos.X - g.CurrentPos.X, snap.Pos.Z - g.CurrentPos.Z
			if (sdx * sdx + sdz * sdz) <= 20 * 20 and math.abs(snap.Pos.Y - g.CurrentPos.Y) <= 12 then
				hitPlayerNonLethal(snap.Player, g.CurrentPos, 46, 2.4, false, "Frost Wraith Cryo Nova")
			end
		end
	elseif kind == "AcidSpit" then
		local px = math.clamp(tPos.X, g.MinX, g.MaxX)
		local pz = math.clamp(tPos.Z, g.MinZ, g.MaxZ)
		spawnTimedAcidPool(Vector3.new(px, TsunamiConfig.GetFloorYAtZ(pz), pz), 9.5, 5.5, "Venom Arachnid Acid Pool")
	elseif kind == "PhaseBlink" then
		g.CloakUntil = now + 1.15
		if dist > 14 then
			local blinkDist = math.min(26, dist - 8)
			local bx, bz, by = moveGuardWithCollision(g, tPos.X, tPos.Z, blinkDist)
			g.CurrentPos = Vector3.new(bx, by, bz)
			g.HoverY = by
			DataProfileService.FireVFX(nil, "GuardAlert", g.CurrentPos)
		end
	elseif kind == "SolarStrike" then
		local sx = math.clamp(tPos.X, g.MinX, g.MaxX)
		local sz = math.clamp(tPos.Z, g.MinZ, g.MaxZ)
		spawnTimedStrikeTelegraph(Vector3.new(sx, TsunamiConfig.GetFloorYAtZ(sz), sz), 14.0, 1.10, Color3.fromRGB(255, 220, 52), "Solar Scarab Sunburst")
	elseif kind == "VortexPull" then
		DataProfileService.FireVFX(nil, "BossShockwave", Vector3.new(g.CurrentPos.X, TsunamiConfig.GetFloorYAtZ(g.CurrentPos.Z), g.CurrentPos.Z), 24)
		for _, snap in snaps do
			if snap.Cloaked or isSnapSafeHaven(snap) then continue end
			local sdx, sdz = g.CurrentPos.X - snap.Pos.X, g.CurrentPos.Z - snap.Pos.Z
			local sd = math.sqrt(sdx * sdx + sdz * sdz)
			if sd > 2 and sd <= 36 and math.abs(snap.Pos.Y - g.CurrentPos.Y) <= 12 then
				MovementAuthorityService.GrantLaunchGrace(snap.Player, 1.2)
				snap.Root.AssemblyLinearVelocity = Vector3.new((sdx / sd) * 38, 12, (sdz / sd) * 38)
			end
		end
		spawnTimedStrikeTelegraph(Vector3.new(g.CurrentPos.X, TsunamiConfig.GetFloorYAtZ(g.CurrentPos.Z), g.CurrentPos.Z), 15.0, 0.95, Color3.fromRGB(0, 255, 205), "Abyssal Kraken Slam")
	elseif kind == "ChainLightning" then
		local sx = math.clamp(tPos.X, g.MinX, g.MaxX)
		local sz = math.clamp(tPos.Z, g.MinZ, g.MaxZ)
		spawnTimedStrikeTelegraph(Vector3.new(sx, TsunamiConfig.GetFloorYAtZ(sz), sz), 12.0, 0.95, Color3.fromRGB(175, 240, 255), "Volt Serpent Lightning")
		local sx2 = math.clamp(tPos.X + math.random(-14, 14), g.MinX, g.MaxX)
		local sz2 = math.clamp(tPos.Z + math.random(-14, 14), g.MinZ, g.MaxZ)
		spawnTimedStrikeTelegraph(Vector3.new(sx2, TsunamiConfig.GetFloorYAtZ(sz2), sz2), 12.0, 1.35, Color3.fromRGB(255, 244, 96), "Volt Serpent Chain Arc")
	elseif kind == "BullCharge" then
		if dist > 4 then
			g.ChargeDir = Vector3.new(dx / dist, 0, dz / dist)
			g.ChargeUntil = now + 1.15
			DataProfileService.FireVFX(nil, "GuardAlert", g.CurrentPos)
		end
	elseif kind == "StarBarrage" then
		for k = 1, 3 do
			local ang = (k - 1) * (math.pi * 2 / 3) + now
			local ox = math.clamp(tPos.X + math.cos(ang) * 14, g.MinX, g.MaxX)
			local oz = math.clamp(tPos.Z + math.sin(ang) * 14, g.MinZ, g.MaxZ)
			spawnTimedStrikeTelegraph(Vector3.new(ox, TsunamiConfig.GetFloorYAtZ(oz), oz), 12.5, 0.95, Color3.fromRGB(165, 92, 255), "Nebula Seraph Starfall")
		end
	end
end

local function stepGuardsAndBosses(now: number, dt: number, snaps: {PlayerSnapshot})
	table.clear(snapByUserId)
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
			if g.AbilityKind then
				triggerUniqueMonsterAbility(g, targetSnap, now, snaps)
			end
			if now < g.ChargeUntil then
				local stepDist = g.ChargeSpeed * dt
				local nx, nz, nhy = moveGuardWithCollision(g, g.CurrentPos.X + g.ChargeDir.X * stepDist * 2, g.CurrentPos.Z + g.ChargeDir.Z * stepDist * 2, stepDist)
				g.HoverY = nhy
				pos = Vector3.new(nx, nhy, nz)
				lookDir = g.ChargeDir
			else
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
					local burstMult = (g.AbilityKind == "LungePounce") and 1.65 or 1.35
					local spd = (now < g.BurstUntil) and (g.ChaseSpeed * burstMult) or g.ChaseSpeed
					local stepDist = math.min(dist, spd * dt)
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
				local stepDist = math.min(dist, g.ChaseSpeed * 1.1 * dt)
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

		local bobY = g.UseWaddle and (math.abs(math.sin(now * 5.5 + i)) * 0.45) or (math.sin(now * 3.5 + i) * GUARD_HOVER_BOB_AMP)
		local extraRot = CFrame.identity
		if g.UseWaddle then
			extraRot = CFrame.Angles(0, 0, math.sin(now * 5.5 + i) * math.rad(7))
		elseif g.MotionStyle == "Stalker" then
			bobY = math.abs(math.sin(now * 7.5 + i)) * 0.65
			extraRot = CFrame.Angles(math.sin(now * 7.5 + i) * math.rad(8), 0, 0)
		elseif g.MotionStyle == "Wraith" or g.MotionStyle == "Float" then
			bobY = math.sin(now * 2.6 + i) * 1.15
			extraRot = CFrame.Angles(math.rad(-6), 0, math.sin(now * 2.2 + i) * math.rad(10))
		elseif g.MotionStyle == "Scuttle" then
			bobY = math.abs(math.sin(now * 9.0 + i)) * 0.35
			extraRot = CFrame.Angles(0, math.sin(now * 9.0 + i) * math.rad(8), math.cos(now * 9.0 + i) * math.rad(5))
		elseif g.MotionStyle == "Serpent" then
			bobY = math.sin(now * 4.8 + i) * 1.05
			extraRot = CFrame.Angles(0, math.sin(now * 4.8 + i) * math.rad(14), math.cos(now * 4.8 + i) * math.rad(12))
		elseif g.MotionStyle == "Stomp" then
			bobY = math.abs(math.sin(now * 4.4 + i)) * 0.55
			extraRot = CFrame.Angles((now < g.ChargeUntil) and math.rad(-14) or 0, 0, math.sin(now * 4.4 + i) * math.rad(5))
		elseif g.MotionStyle == "Seraph" then
			bobY = math.sin(now * 2.2 + i) * 1.45
			extraRot = CFrame.Angles(0, math.sin(now * 1.5 + i) * math.rad(10), math.cos(now * 2.2 + i) * math.rad(6))
		end
		local y = g.HoverY + bobY
		local cf = CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(pos.X + lookDir.X, y, pos.Z + lookDir.Z))
		g.Model:PivotTo(cf * extraRot)

		if g.AbilityKind == "PhaseBlink" then
			local cloaked = (now < g.CloakUntil)
			for _, fp in g.FlashParts do
				if fp.Part.Parent then
					local wantTrans = cloaked and math.max(fp.BaseTransparency, 0.72) or fp.BaseTransparency
					if fp.Part.Transparency ~= wantTrans then
						fp.Part.Transparency = wantTrans
					end
				end
			end
		end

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
			if snap.Cloaked or isSnapSafeHaven(snap) or snap.Pos.Z >= TsunamiConfig.Track.EndZ or math.abs(snap.Pos.Y - g.HoverY) > g.VerticalTolerance then continue end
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

	-- Sync per-player PvE chase state for client Chase Music (stops immediately outside chase line / shelter / bounds)
	local safeLineZ = GameConfig.SafeHarborZ or -180
	local chasedKindByUid: {[number]: string} = {}
	for _, g in guards do
		if g.IsChasing and g.PursuitTargetUserId then
			local snap = snapByUserId[g.PursuitTargetUserId]
			if snap and snap.Pos.Z < safeLineZ and not isSnapSafeHaven(snap) then
				if not chasedKindByUid[g.PursuitTargetUserId] then
					chasedKindByUid[g.PursuitTargetUserId] = "Guard"
				end
			end
		end
	end
	for _, b in bosses do
		if b.TargetUserId and b.State ~= "PATROL" then
			local snap = snapByUserId[b.TargetUserId]
			if snap and snap.Pos.Z < safeLineZ and not isSnapSafeHaven(snap) then
				chasedKindByUid[b.TargetUserId] = "Boss"
			end
		end
	end
	for _, p in Players:GetPlayers() do
		local kind = chasedKindByUid[p.UserId]
		local isChased = kind ~= nil
		if (p:GetAttribute("PvEChasing") == true) ~= isChased then
			p:SetAttribute("PvEChasing", isChased)
		end
		local kindStr = kind or ""
		if p:GetAttribute("PvEChaseKind") ~= kindStr then
			p:SetAttribute("PvEChaseKind", kindStr)
		end
	end
end

local function stepShelterDomes(now: number, dt: number, snaps: {PlayerSnapshot})
	local w = WorldCycleService.GetTsunamiState()
	local inWave = (w ~= nil and (w.Phase == "Telegraph" or w.Phase == "Active"))
	local maxSafe, overloadGrace = TsunamiConfig.GetWaveMaxSafe(w and w.WaveType or "Aqua")
	table.clear(domeCounts)

	for _, snap in snaps do
		local s = TsunamiConfig.FindContainingShelter(snap.Pos)
		if s then
			domeCounts[s.Id] = (domeCounts[s.Id] or 0) + 1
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
		local count = domeCounts[s.Id] or 0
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
				BountyService.AwardTsunamiSurvivalBonus(snap.Player, w.WaveId, tier.Name)
			end
			continue
		end

		if hitWaveIdByUser[uid] == w.WaveId then continue end
		if pos.Z < minWaveZ or pos.Z > maxWaveZ then continue end
		if pos.Y > TsunamiConfig.GetFloorYAtZ(pos.Z) + track.WaveHeight then continue end

		hitWaveIdByUser[uid] = w.WaveId
		local char = snap.Player.Character
		local root = snap.Root
		local hum = snap.Hum
		local meta = DataProfileService.GetMeta(snap.Player)
		local pushX = math.clamp((pos.X - w.CenterX) * 0.14, -18, 18)

		MovementAuthorityService.GrantLaunchGrace(snap.Player, 3.0)

		local hadRelics = #CarryAndHatchService.GetCarried(snap.Player) > 0
		if tier.HitMode == "DrownKO" then
			-- Ensure stolen relics are always returned on lethal DrownKO (TsunamiDrownKO skips DropCarriedRelics on Died).
			CarryAndHatchService.ReturnStolenRelics(snap.Player, tier.Name)
		end
		-- Always drop 1 wild relic + SaveMyLoot (25% PvE insurance deferred by CarryAndHatchService until rescue window expires)
		if #CarryAndHatchService.GetCarried(snap.Player) > 0 then
			CarryAndHatchService.DropOneCarriedRelic(snap.Player, tier.Name, true)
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
			if not hadRelics then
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

-- Zones 1-15 patrol guards & unique biome monsters (14) + Zone 6 & 16 Bosses (2) + active overlap hazards
function PvEGuardService.GetSummary(): {[string]: number}
	return {
		GuardCount = #guards,
		ConfiguredGuardCount = #GUARD_SPECS,
		BossCount = #bosses,
		PulseCount = #pulseHazards,
		SweeperCount = #sweeperHazards,
		RotatorCount = #rotatorHazards,
	}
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
			CarryAndHatchService.DropOneCarriedRelic(player, reason, true)
		else
			DataProfileService.Notify(player, "HIT BY " .. reason .. "! -20% Bounty Fine!", "Warning", 2.8)
		end
		DataProfileService.FireVFX(player, "HazardHit", origin)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lethalCooldown[player.UserId] = nil
		nonLethalCooldown[player.UserId] = nil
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
				Player = p, Pos = pos, Root = root, Hum = hum,
				FeetOffset = math.clamp((hum.HipHeight > 0.1 and hum.HipHeight or 2.0) + root.Size.Y * 0.5, 2.2, 3.6),
				HeadOffset = 1.8, Cloaked = now < meta.CloakedUntil, NewbieProtected = now < meta.NewbieEndTime,
				Carrying = #CarryAndHatchService.GetCarried(p) > 0,
				SafeHaven = WorldCycleService.IsPositionShielded(pos),
			})
		end
		stepHazards(now, snaps)
		stepShelterDomes(now, stepDt, snaps)
		stepGuardsAndBosses(now, stepDt, snaps)
		stepTsunamiWave(now, snaps)
	end)
end

return PvEGuardService
