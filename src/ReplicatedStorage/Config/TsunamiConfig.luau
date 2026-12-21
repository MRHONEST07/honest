--!strict
-- Single Source of Truth for v2.0 Step 1: 1600-Stud 6-Zone Vibrant Ascending Neon Staircase
-- Shared across Server, Client, and Studio Edit world builder.

export type WaveTierDef = {
	Id: string,
	Name: string,
	Speed: number,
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
	Archetype: string,
	Center: Vector3,
	VisualSize: Vector3,
	FloorY: number,
	DeckY: number,
	PadXZ: number,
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
	WaveHitHalfBack = 14,
	FirstWaveDelay = 18,
	CadenceMin = 60,
	CadenceMax = 75,
	TelegraphSeconds = 5.0,
	GoldWaveMinGap = 5,
	GoldWaveMaxGap = 6,
	GoldScanBoostSeconds = 60,
}

TsunamiConfig.Chute = {
	CenterX = 126,
	HalfWidth = 9, -- X = 117..135
	EntryZ = -1472,
	EntryY = 42.0,
	MidExitZ = -70,
	MidExitY = 16.0,
	PlungeEndZ = -50,
	PlungeEndY = 4.0,
	LandingPos = Vector3.new(126, 0.0, -36),
	RideSpeed = 165,
	RideDurationCap = 11.5,
}

TsunamiConfig.TierOrder = {"Aqua", "Void", "Gold"}

TsunamiConfig.Tiers = {
	Aqua = {
		Id = "Aqua",
		Name = "AQUA WAVE",
		Speed = 48,
		Color = Color3.fromRGB(0, 220, 255),
		CrestColor = Color3.fromRGB(220, 252, 255),
		ShellColor = Color3.fromRGB(45, 240, 255),
		HitMode = "WashBack",
		KnockbackZ = 96,
		KnockbackY = 42,
		TumbleSeconds = 1.15,
		CarrySeconds = 0.95,
		SlowSeconds = 1.4,
	},
	Void = {
		Id = "Void",
		Name = "VOID WAVE",
		Speed = 74,
		Color = Color3.fromRGB(178, 60, 255),
		CrestColor = Color3.fromRGB(242, 205, 255),
		ShellColor = Color3.fromRGB(215, 90, 255),
		HitMode = "HeavySlam",
		KnockbackZ = 138,
		KnockbackY = 54,
		TumbleSeconds = 1.55,
		CarrySeconds = 1.25,
		SlowSeconds = 2.2,
	},
	Gold = {
		Id = "Gold",
		Name = "GOLD METEOR WAVE",
		Speed = 102,
		Color = Color3.fromRGB(255, 205, 42),
		CrestColor = Color3.fromRGB(255, 248, 200),
		ShellColor = Color3.fromRGB(255, 130, 40),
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

TsunamiConfig.Shelters = {
	{Id = "Shelter_Z1_A", ZoneId = "Zone1", Label = "S1 · SAFE SHELTER",   Archetype = "Bunker",       Center = Vector3.new(0, 7.0, -250),    VisualSize = Vector3.new(38, 14, 24), FloorY = 0.0,  DeckY = 0.0,  PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_Z1_B", ZoneId = "Zone1", Label = "S2 · WEST ALCOVE",    Archetype = "AlcoveWest",   Center = Vector3.new(-66, 7.0, -355),  VisualSize = Vector3.new(34, 14, 22), FloorY = 0.0,  DeckY = 0.0,  PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_Z2_A", ZoneId = "Zone2", Label = "S3 · EAST ALCOVE",    Archetype = "AlcoveEast",   Center = Vector3.new(66, 15.0, -475),  VisualSize = Vector3.new(32, 14, 22), FloorY = 8.0,  DeckY = 8.0,  PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_Z2_B", ZoneId = "Zone2", Label = "S4 · SAFE SHELTER",   Archetype = "Bunker",       Center = Vector3.new(0, 15.0, -595),   VisualSize = Vector3.new(32, 14, 22), FloorY = 8.0,  DeckY = 8.0,  PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_Z3_A", ZoneId = "Zone3", Label = "S5 · HIGH PLATFORM",  Archetype = "HighPlatform", Center = Vector3.new(-54, 28.5, -720), VisualSize = Vector3.new(30, 13, 20), FloorY = 16.0, DeckY = 22.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.5},
	{Id = "Shelter_Z3_B", ZoneId = "Zone3", Label = "S6 · EAST ALCOVE",    Archetype = "AlcoveEast",   Center = Vector3.new(68, 23.0, -840),  VisualSize = Vector3.new(28, 14, 20), FloorY = 16.0, DeckY = 16.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_Z4_A", ZoneId = "Zone4", Label = "S7 · SAFE SHELTER",   Archetype = "Bunker",       Center = Vector3.new(0, 31.0, -990),   VisualSize = Vector3.new(28, 14, 20), FloorY = 24.0, DeckY = 24.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_Z5_A", ZoneId = "Zone5", Label = "S8 · WEST ALCOVE",    Archetype = "AlcoveWest",   Center = Vector3.new(-68, 39.0, -1150),VisualSize = Vector3.new(26, 14, 20), FloorY = 32.0, DeckY = 32.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_Z5_B", ZoneId = "Zone5", Label = "S9 · HIGH PLATFORM",  Archetype = "HighPlatform", Center = Vector3.new(54, 44.5, -1300), VisualSize = Vector3.new(24, 13, 20), FloorY = 32.0, DeckY = 38.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.5},
	{Id = "Shelter_Z6_A", ZoneId = "Zone6", Label = "S10 · SUMMIT BUNKER", Archetype = "Bunker",       Center = Vector3.new(-56, 49.0, -1460),VisualSize = Vector3.new(24, 14, 20), FloorY = 42.0, DeckY = 42.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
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

function TsunamiConfig.GetChuteYAtZ(z: number): number
	local ch = TsunamiConfig.Chute
	if z <= ch.MidExitZ then
		local t = math.clamp((z - ch.EntryZ) / (ch.MidExitZ - ch.EntryZ), 0, 1)
		return ch.EntryY + (ch.MidExitY - ch.EntryY) * t
	else
		local t = math.clamp((z - ch.MidExitZ) / (ch.PlungeEndZ - ch.MidExitZ), 0, 1)
		return ch.MidExitY + (ch.PlungeEndY - ch.MidExitY) * t
	end
end

function TsunamiConfig.IsInChuteVolume(pos: Vector3): boolean
	if pos.X < 115 or pos.X > 138 then
		return false
	end
	if pos.Z > -58 or pos.Z < -1455 then
		return false
	end
	local cy = TsunamiConfig.GetChuteYAtZ(pos.Z)
	return pos.Y >= cy - 2.0 and pos.Y <= cy + 16.0
end

function TsunamiConfig.ComputeWaveZ(startZ: number, startTime: number, speed: number, now: number): number
	return startZ + math.max(0, now - startTime) * speed
end

function TsunamiConfig.FindContainingShelter(pos: Vector3): ShelterDef?
	for _, s in TsunamiConfig.Shelters do
		local half = s.VisualSize * 0.5
		local minX = s.Center.X - half.X - s.PadXZ
		local maxX = s.Center.X + half.X + s.PadXZ
		local minZ = s.Center.Z - half.Z - s.PadXZ
		local maxZ = s.Center.Z + half.Z + s.PadXZ
		local minY = s.Center.Y - half.Y - s.PadYDown
		local maxY = s.Center.Y + half.Y + s.PadYUp
		if pos.X >= minX and pos.X <= maxX
			and pos.Z >= minZ and pos.Z <= maxZ
			and pos.Y >= minY and pos.Y <= maxY
		then
			return s
		end
	end
	return nil
end

function TsunamiConfig.IsNearAnyShelterFootprint(pos: Vector3, extraMargin: number): boolean
	for _, s in TsunamiConfig.Shelters do
		local half = s.VisualSize * 0.5
		local extraZ = (s.Archetype == "HighPlatform") and (extraMargin + 16) or extraMargin
		if math.abs(pos.X - s.Center.X) <= half.X + extraMargin
			and math.abs(pos.Z - s.Center.Z) <= half.Z + extraZ
		then
			return true
		end
	end
	return false
end

return TsunamiConfig
