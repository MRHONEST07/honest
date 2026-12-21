--!strict
-- Single Source of Truth for v2.0 Step 0: 600-Stud Whitebox Tsunami-Dealer Prototype
-- Shared across Server, Client, and Studio Edit whitebox builder.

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
	CenterX = 1200,
	HalfWidth = 70, -- X = 1130..1270
	SafeDeckMinZ = 0,
	SafeDeckMaxZ = 50,
	SpawnPos = Vector3.new(1200, 3.5, 24),
	ReturnPortalPos = Vector3.new(1172, 0.4, 30),
	SafeAvenuePortalPos = Vector3.new(24, 0.4, 16),
	StartZ = -635,
	EndZ = -70, -- Newbie Safe Line
	DissipateTailZ = -52,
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

TsunamiConfig.Segments = {
	{Index = 1, Name = "Seg1_Novice", MinZ = -118, MaxZ = -74, FloorY = 0.0, TriggerZ = -70, Count = 4, AquaZone = "Zone1", VoidZone = "Zone2", GoldZone = "Zone2", AquaLuck = 1.0, VoidLuck = 1.3, GoldLuck = 1.5},
	{Index = 2, Name = "Seg2_Canyon", MinZ = -236, MaxZ = -144, FloorY = 4.0, TriggerZ = -122, Count = 4, AquaZone = "Zone2", VoidZone = "Zone3", GoldZone = "Zone3", AquaLuck = 1.0, VoidLuck = 1.5, GoldLuck = 1.8},
	{Index = 3, Name = "Seg3_Mid", MinZ = -356, MaxZ = -264, FloorY = 8.0, TriggerZ = -242, Count = 5, AquaZone = "Zone3", VoidZone = "Zone4", GoldZone = "Zone4", AquaLuck = 1.0, VoidLuck = 1.8, GoldLuck = 2.0, GoldMeteorPool = "MeteorMid"},
	{Index = 4, Name = "Seg4_Temple", MinZ = -476, MaxZ = -384, FloorY = 12.0, TriggerZ = -362, Count = 5, AquaZone = "Zone4", VoidZone = "Zone4", GoldZone = "Zone5", AquaLuck = 1.0, VoidLuck = 2.0, GoldLuck = 2.2},
	{Index = 5, Name = "Seg5_Summit", MinZ = -594, MaxZ = -504, FloorY = 16.0, TriggerZ = -482, Count = 5, AquaZone = "Zone5", VoidZone = "Zone5", GoldZone = "Zone6", AquaLuck = 1.0, VoidLuck = 2.2, GoldLuck = 2.5, GoldMeteorPool = "Meteor"},
} :: {SegmentDef}

TsunamiConfig.SafeSideSpots = {
	Vector3.new(1178, 0.0, -30),
	Vector3.new(1200, 0.0, -45),
	Vector3.new(1222, 0.0, -58),
}

TsunamiConfig.Shelters = {
	{Id = "Shelter_1", Label = "S1 CENTER BUNKER", Archetype = "Bunker", Center = Vector3.new(1200, 7.0, -105), VisualSize = Vector3.new(34, 14, 24), FloorY = 0.0, DeckY = 0.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_2", Label = "S2 WEST ALCOVE", Archetype = "AlcoveWest", Center = Vector3.new(1166, 11.0, -215), VisualSize = Vector3.new(30, 14, 22), FloorY = 4.0, DeckY = 4.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_3", Label = "S3 EAST ALCOVE", Archetype = "AlcoveEast", Center = Vector3.new(1234, 15.0, -335), VisualSize = Vector3.new(30, 14, 22), FloorY = 8.0, DeckY = 8.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
	{Id = "Shelter_4", Label = "S4 HIGH PLATFORM", Archetype = "HighPlatform", Center = Vector3.new(1200, 24.5, -455), VisualSize = Vector3.new(28, 13, 22), FloorY = 12.0, DeckY = 18.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.5},
	{Id = "Shelter_5", Label = "S5 SUMMIT BUNKER", Archetype = "Bunker", Center = Vector3.new(1172, 23.0, -565), VisualSize = Vector3.new(24, 14, 20), FloorY = 16.0, DeckY = 16.0, PadXZ = 3.5, PadYUp = 4.0, PadYDown = 2.0},
} :: {ShelterDef}

function TsunamiConfig.IsInWhiteboxX(pos: Vector3): boolean
	return pos.X >= 1080 and pos.X <= 1320
end

function TsunamiConfig.IsInTrackHitBounds(pos: Vector3): boolean
	return pos.X >= 1120 and pos.X <= 1280 and pos.Z < -70 and pos.Z >= -640
end

function TsunamiConfig.GetFloorYAtZ(z: number): number
	if z >= -120 then
		return 0.0
	elseif z >= -140 then
		return ((-120 - z) / 20) * 4.0
	elseif z >= -240 then
		return 4.0
	elseif z >= -260 then
		return 4.0 + ((-240 - z) / 20) * 4.0
	elseif z >= -360 then
		return 8.0
	elseif z >= -380 then
		return 8.0 + ((-360 - z) / 20) * 4.0
	elseif z >= -480 then
		return 12.0
	elseif z >= -500 then
		return 12.0 + ((-480 - z) / 20) * 4.0
	else
		return 16.0
	end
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
