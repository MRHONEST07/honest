--!strict
-- Modern Roblox Audio API Cue Catalog & VFX-to-Audio Mapping

export type AudioCueSpec = {
	Asset: string,
	Volume: number,
	PlaybackSpeed: number,
	Looping: boolean,
	PitchJitter: number?,
}

local AudioConfig = {}

AudioConfig.Cues = {
	DayBGM = {
		Asset = "rbxassetid://9041964767",
		Volume = 0.14,
		PlaybackSpeed = 1.0,
		Looping = true,
	},
	UIClick = {
		Asset = "rbxassetid://109686139331431",
		Volume = 0.45,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.06,
	},
	CashCollect = {
		Asset = "rbxassetid://92486275191948",
		Volume = 0.55,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.06,
	},
	DeRustStart = {
		Asset = "rbxassetid://88130568524452",
		Volume = 0.55,
		PlaybackSpeed = 1.0,
		Looping = false,
	},
	DeRustComplete = {
		Asset = "rbxassetid://137298617974043",
		Volume = 0.70,
		PlaybackSpeed = 1.0,
		Looping = false,
	},
	UpgradeBought = {
		Asset = "rbxassetid://97069579625373",
		Volume = 0.65,
		PlaybackSpeed = 1.0,
		Looping = false,
	},
	RewardChime = {
		Asset = "rbxassetid://138007687545003",
		Volume = 0.65,
		PlaybackSpeed = 1.0,
		Looping = false,
	},
	SpringBoing = {
		Asset = "rbxassetid://111237552536869",
		Volume = 0.60,
		PlaybackSpeed = 1.0,
		Looping = false,
	},
	SwishAction = {
		Asset = "rbxassetid://87663626769514",
		Volume = 0.55,
		PlaybackSpeed = 1.0,
		Looping = false,
	},
	ImpactHit = {
		Asset = "rbxassetid://73168198865721",
		Volume = 0.70,
		PlaybackSpeed = 1.0,
		Looping = false,
	},
	EpicFanfare = {
		Asset = "rbxassetid://9042539915",
		Volume = 0.65,
		PlaybackSpeed = 1.0,
		Looping = false,
	},
	TsunamiTelegraph = {
		Asset = "rbxassetid://87663626769514",
		Volume = 0.65,
		PlaybackSpeed = 0.52,
		Looping = false,
	},
	TsunamiGoldAlert = {
		Asset = "rbxassetid://9042539915",
		Volume = 0.72,
		PlaybackSpeed = 0.92,
		Looping = false,
	},
	TsunamiSplash = {
		Asset = "rbxassetid://73168198865721",
		Volume = 0.75,
		PlaybackSpeed = 0.68,
		Looping = false,
	},
	BountyAlert = {
		Asset = "rbxassetid://9042539915",
		Volume = 0.62,
		PlaybackSpeed = 1.18,
		Looping = false,
	},
	BountyClaimed = {
		Asset = "rbxassetid://138007687545003",
		Volume = 0.72,
		PlaybackSpeed = 1.08,
		Looping = false,
	},
	BountyLaunder = {
		Asset = "rbxassetid://92486275191948",
		Volume = 0.72,
		PlaybackSpeed = 1.12,
		Looping = false,
	},
	BountyLaser = {
		Asset = "rbxassetid://73168198865721",
		Volume = 0.70,
		PlaybackSpeed = 1.25,
		Looping = false,
	},
} :: {[string]: AudioCueSpec}

AudioConfig.VFXToCue = {
	DeRustStart = "DeRustStart",
	DeRustComplete = "DeRustComplete",
	SecretSkyBurst = "EpicFanfare",
	MeteorStrike = "EpicFanfare",
	BossTelegraph = "SwishAction",
	GuardAlert = "SwishAction",
	BossShockwave = "ImpactHit",
	HazardHit = "ImpactHit",
	StunSwing = "SwishAction",
	StunHit = "ImpactHit",
	GrappleZip = "SwishAction",
	ReturnChuteStart = "SwishAction",
	ShieldLocked = "RewardChime",
	JumpPadBoost = "SpringBoing",
	UpgradeBought = "UpgradeBought",
	FusionComplete = "DeRustComplete",
	SpinResult = "RewardChime",
	RebirthBurst = "EpicFanfare",
	RaidAlert = "ImpactHit",
	StolenRelicReturned = "RewardChime",
	TsunamiHit = "TsunamiSplash",
	TsunamiDeal = "SwishAction",
	BountyAlert = "BountyAlert",
	BountyClaimed = "BountyClaimed",
	BountyLaunder = "BountyLaunder",
	BountyDroneHit = "ImpactHit",
	BountyLaserTelegraph = "SwishAction",
	BountyLaserStrike = "BountyLaser",
} :: {[string]: string}

return AudioConfig
