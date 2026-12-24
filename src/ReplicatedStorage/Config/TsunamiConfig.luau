--!strict
-- Single Source of Truth for v2.0 Step 1: 1600-Stud 6-Zone Vibrant Ascending Neon Staircase
-- Shared across Server, Client, and Studio Edit world builder.

export type WaveTierDef = {
	Id: string,
	Name: string,
	Speed: number,
	HitHalfFront: number,
	HitHalfBack: number,
	MaxSafe: number,
	OverloadGrace: number,
	Color: Color3,
	CrestColor: Color3,
	ShellColor: Color3,
	HitMode: string, -- "WashBack" | "HeavySlam" | "DrownKO"
	KnockbackZ: number,
	KnockbackY: number,
	TumbleSeconds: number,
	CarrySeconds: number,
	SlowSeconds: number,
}

export type SegmentDef = {
	Index: number,
	ZoneId: string,
	Name: string,
	MinZ: number,
	MaxZ: number,
	FloorY: number,
	TriggerZ: number,
	Count: number,
	AquaZone: string,
	VoidZone: string,
	GoldZone: string,
	AquaLuck: number,
	VoidLuck: number,
	GoldLuck: number,
	GoldMeteorPool: string?,
}

export type ShelterDef = {
	Id: string,
	ZoneId: string,
	Label: string,
	Center: Vector3, -- Center XZ at raised DeckY surface
	Radius: number,  -- Exact circular safe inner radius (zero hidden buffer)
	Height: number,  -- Dome interior apex height above DeckY
	FloorY: number,
	DeckY: number,
	PadYUp: number,
	PadYDown: number,
}

local TsunamiConfig = {}

TsunamiConfig.Track = {
	CenterX = 0,
	HalfWidth = 110, -- X = -110..110 formal corridor
	StartZ = -1625,
	EndZ = -180, -- Newbie Safe Line
	DissipateTailZ = -155,
	WaveHeight = 120,
	WaveHitHalfFront = 12,
	WaveHitHalfBack = 60,
	FirstWaveDelay = 18,
	CadenceMin = 60,
	CadenceMax = 75,
	TelegraphSeconds = 5.0,
	GoldWaveMinGap = 5,
	GoldWaveMaxGap = 6,
	GoldScanBoostSeconds = 60,
}

TsunamiConfig.TierOrder = {"Aqua", "Void", "Gold"}

TsunamiConfig.Tiers = {
	Aqua = {
		Id = "Aqua",
		Name = "EMP SWEEP",
		Speed = 48,
		HitHalfFront = 12,
		HitHalfBack = 60,
		MaxSafe = 3,
		OverloadGrace = 2.5,
		Color = Color3.fromRGB(0, 212, 255),
		CrestColor = Color3.fromRGB(190, 248, 255),
		ShellColor = Color3.fromRGB(14, 24, 38),
		HitMode = "WashBack",
		KnockbackZ = 96,
		KnockbackY = 42,
		TumbleSeconds = 1.15,
		CarrySeconds = 0.95,
		SlowSeconds = 1.4,
	},
	Void = {
		Id = "Void",
		Name = "BLACKOUT PURGE",
		Speed = 74,
		HitHalfFront = 12,
		HitHalfBack = 84,
		MaxSafe = 2,
		OverloadGrace = 2.2,
		Color = Color3.fromRGB(178, 72, 255),
		CrestColor = Color3.fromRGB(238, 198, 255),
		ShellColor = Color3.fromRGB(20, 12, 34),
		HitMode = "HeavySlam",
		KnockbackZ = 138,
		KnockbackY = 54,
		TumbleSeconds = 1.55,
		CarrySeconds = 1.25,
		SlowSeconds = 2.2,
	},
	Gold = {
		Id = "Gold",
		Name = "OVERDRIVE SCAN",
		Speed = 102,
		HitHalfFront = 12,
		HitHalfBack = 114,
		MaxSafe = 1,
		OverloadGrace = 2.0,
		Color = Color3.fromRGB(255, 68, 72),
		CrestColor = Color3.fromRGB(255, 196, 84),
		ShellColor = Color3.fromRGB(28, 10, 14),
		HitMode = "DrownKO",
		KnockbackZ = 95,
		KnockbackY = 26,
		TumbleSeconds = 1.2,
		CarrySeconds = 0.0,
		SlowSeconds = 0.0,
	},
} :: {[string]: WaveTierDef}

-- 6 zone segments totaling 56 wave-dealt eggs (+ 12 safe starter pads = 68 live eggs; 72 on Gold Meteor Wave)
TsunamiConfig.Segments = {
	{Index = 1, ZoneId = "Zone1", Name = "Seg1_SunnyPark",    MinZ = -370,  MaxZ = -192,  FloorY = 0.0,  TriggerZ = -180,  Count = 10, AquaZone = "Zone1", VoidZone = "Zone2", GoldZone = "Zone2", AquaLuck = 1.0, VoidLuck = 1.3, GoldLuck = 1.5},
	{Index = 2, ZoneId = "Zone2", Name = "Seg2_CandyCanyon",  MinZ = -605,  MaxZ = -418,  FloorY = 8.0,  TriggerZ = -400,  Count = 10, AquaZone = "Zone2", VoidZone = "Zone3", GoldZone = "Zone3", AquaLuck = 1.0, VoidLuck = 1.5, GoldLuck = 1.8},
	{Index = 3, ZoneId = "Zone3", Name = "Seg3_AquaSkyway",   MinZ = -845,  MaxZ = -658,  FloorY = 16.0, TriggerZ = -640,  Count = 10, AquaZone = "Zone3", VoidZone = "Zone4", GoldZone = "Zone4", AquaLuck = 1.0, VoidLuck = 1.8, GoldLuck = 2.0, GoldMeteorPool = "MeteorMid"},
	{Index = 4, ZoneId = "Zone4", Name = "Seg4_PrismTemple",  MinZ = -1085, MaxZ = -898,  FloorY = 24.0, TriggerZ = -880,  Count = 9,  AquaZone = "Zone4", VoidZone = "Zone5", GoldZone = "Zone5", AquaLuck = 1.0, VoidLuck = 2.0, GoldLuck = 2.2, GoldMeteorPool = "MeteorMid"},
	{Index = 5, ZoneId = "Zone5", Name = "Seg5_UltraRift",    MinZ = -1325, MaxZ = -1138, FloorY = 32.0, TriggerZ = -1120, Count = 9,  AquaZone = "Zone5", VoidZone = "Zone5", GoldZone = "Zone6", AquaLuck = 1.0, VoidLuck = 2.2, GoldLuck = 2.5, GoldMeteorPool = "Meteor"},
	{Index = 6, ZoneId = "Zone6", Name = "Seg6_Singularity",  MinZ = -1575, MaxZ = -1382, FloorY = 42.0, TriggerZ = -1365, Count = 8,  AquaZone = "Zone6", VoidZone = "Zone6", GoldZone = "Zone6", AquaLuck = 1.2, VoidLuck = 2.4, GoldLuck = 2.8, GoldMeteorPool = "Meteor"},
} :: {SegmentDef}

-- Single Source of Truth for Dome EMP Shove PvP (server-authoritative)
TsunamiConfig.Shove = {
	UseRadius = 9.5,      -- caster must be inside dome or on edge (<= 9.5 studs)
	Range = 9.0,          -- max horizontal/3D distance from caster to target
	CasterCooldown = 0.8, -- short attacker global CD
	TargetCooldown = 4.0, -- per-target independent CD (attacker -> target)
	VictimImmunity = 0.8, -- anti-chain-shove protection
	KnockbackSpeed = 62,  -- tuned with client pulse (~0.26s) for ~18-22 studs push
	KnockbackY = 4.0,     -- slight upward velocity component
	GraceSeconds = 1.0,   -- MovementAuthorityService displacement grace
	DisabledSeconds = 2.0,-- dome shutdown duration after overload timer hits max
}

-- 6 Circular Energy Domes (1 per zone, core positions; Radius = 8.0 / 16-stud inner diameter, zero hidden buffer)
TsunamiConfig.Shelters = {
	{Id = "Shelter_Z1_A", ZoneId = "Zone1", Label = "S1 · DOME 1",       Center = Vector3.new(0, 0.90, -250),    Radius = 8.0, Height = 12.8, FloorY = 0.0,  DeckY = 0.90,  PadYUp = 2.0, PadYDown = 2.0},
	{Id = "Shelter_Z2_B", ZoneId = "Zone2", Label = "S2 · DOME 2",       Center = Vector3.new(0, 8.90, -595),    Radius = 8.0, Height = 12.8, FloorY = 8.0,  DeckY = 8.90,  PadYUp = 2.0, PadYDown = 2.0},
	{Id = "Shelter_Z3_A", ZoneId = "Zone3", Label = "S3 · DOME 3",       Center = Vector3.new(-54, 22.90, -720), Radius = 8.0, Height = 12.8, FloorY = 16.0, DeckY = 22.90, PadYUp = 2.0, PadYDown = 2.0},
	{Id = "Shelter_Z4_A", ZoneId = "Zone4", Label = "S4 · DOME 4",       Center = Vector3.new(0, 24.90, -990),   Radius = 8.0, Height = 12.8, FloorY = 24.0, DeckY = 24.90, PadYUp = 2.0, PadYDown = 2.0},
	{Id = "Shelter_Z5_A", ZoneId = "Zone5", Label = "S5 · DOME 5",       Center = Vector3.new(-68, 32.90, -1150),Radius = 8.0, Height = 12.8, FloorY = 32.0, DeckY = 32.90, PadYUp = 2.0, PadYDown = 2.0},
	{Id = "Shelter_Z6_A", ZoneId = "Zone6", Label = "S6 · SUMMIT DOME",  Center = Vector3.new(-56, 42.90, -1460),Radius = 8.0, Height = 12.8, FloorY = 42.0, DeckY = 42.90, PadYUp = 2.0, PadYDown = 2.0},
} :: {ShelterDef}

function TsunamiConfig.IsInTrackHitBounds(pos: Vector3): boolean
	return pos.X >= -114 and pos.X <= 114 and pos.Z < -180 and pos.Z >= -1635
end

function TsunamiConfig.GetFloorYAtZ(z: number): number
	if z >= -380 then
		return 0.0
	elseif z >= -408 then
		return ((-380 - z) / 28) * 8.0
	elseif z >= -620 then
		return 8.0
	elseif z >= -648 then
		return 8.0 + ((-620 - z) / 28) * 8.0
	elseif z >= -860 then
		return 16.0
	elseif z >= -888 then
		return 16.0 + ((-860 - z) / 28) * 8.0
	elseif z >= -1100 then
		return 24.0
	elseif z >= -1128 then
		return 24.0 + ((-1100 - z) / 28) * 8.0
	elseif z >= -1340 then
		return 32.0
	elseif z >= -1372 then
		return 32.0 + ((-1340 - z) / 32) * 10.0
	else
		return 42.0
	end
end

function TsunamiConfig.ComputeWaveZ(startZ: number, startTime: number, speed: number, now: number): number
	return startZ + math.max(0, now - startTime) * speed
end

function TsunamiConfig.GetWaveHalfExtents(waveType: string?): (number, number)
	local tier = waveType and TsunamiConfig.Tiers[waveType]
	local halfFront = (tier and tier.HitHalfFront) or TsunamiConfig.Track.WaveHitHalfFront
	local halfBack = (tier and tier.HitHalfBack) or TsunamiConfig.Track.WaveHitHalfBack
	return halfFront, halfBack
end

function TsunamiConfig.GetWaveMaxSafe(waveType: string?): (number, number)
	local tier = waveType and TsunamiConfig.Tiers[waveType]
	local maxSafe = (tier and tier.MaxSafe) or TsunamiConfig.Tiers.Aqua.MaxSafe
	local grace = (tier and tier.OverloadGrace) or TsunamiConfig.Tiers.Aqua.OverloadGrace
	return maxSafe, grace
end

function TsunamiConfig.FormatCapLabel(maxSafe: number): string
	return (maxSafe <= 1) and "SOLO · 1" or string.format("CAP %d", maxSafe)
end

function TsunamiConfig.FindContainingShelter(pos: Vector3): ShelterDef?
	for _, s in TsunamiConfig.Shelters do
		local dx = pos.X - s.Center.X
		local dz = pos.Z - s.Center.Z
		if (dx * dx + dz * dz) <= (s.Radius * s.Radius)
			and pos.Y >= (s.DeckY - s.PadYDown)
			and pos.Y <= (s.DeckY + s.Height + s.PadYUp)
		then
			return s
		end
	end
	return nil
end

function TsunamiConfig.FindNearestDomeWithin(pos: Vector3, maxRadius: number): ShelterDef?
	local best: ShelterDef? = nil
	local bestDistSq = maxRadius * maxRadius
	for _, s in TsunamiConfig.Shelters do
		if pos.Y >= (s.DeckY - s.PadYDown) and pos.Y <= (s.DeckY + s.Height + s.PadYUp) then
			local dx = pos.X - s.Center.X
			local dz = pos.Z - s.Center.Z
			local dSq = dx * dx + dz * dz
			if dSq <= bestDistSq then
				bestDistSq = dSq
				best = s
			end
		end
	end
	return best
end

function TsunamiConfig.IsNearAnyShelterFootprint(pos: Vector3, extraMargin: number): boolean
	for _, s in TsunamiConfig.Shelters do
		local dx = pos.X - s.Center.X
		local dz = pos.Z - s.Center.Z
		local r = s.Radius + extraMargin
		if (dx * dx + dz * dz) <= (r * r) then
			return true
		end
	end
	return false
end

return TsunamiConfig
