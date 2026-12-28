--!strict
-- Modern Roblox Audio API Cue Catalog & VFX-to-Audio Mapping

export type AudioCueSpec = {
	Asset: string,
	Volume: number,
	PlaybackSpeed: number,
	Looping: boolean,
	PitchJitter: number?,
	Cooldown: number?,
}

local AudioConfig = {}

-- Mix hierarchy (mobile-speaker safe headroom, peak ceiling 0.68):
--   BGM (0.12) < UI (0.36) < Frequent/Global (0.46-0.50) < Mid/Alert (0.56-0.58)
--   < High Payoff/Bounty (0.60-0.62) < Peak Hatch/Tsunami (0.66-0.68)
AudioConfig.Cues = {
	DayBGM = {
		Asset = "rbxassetid://9041964767",
		Volume = 0.12,
		PlaybackSpeed = 1.0,
		Looping = true,
	},
	ChaseBGM = {
		Asset = "rbxassetid://1848090337", -- APMOfficial Intense Chase (107.8s, verified loaded)
		Volume = 0.26,
		PlaybackSpeed = 1.0,
		Looping = true,
	},
	RaidChaseBGM = {
		Asset = "rbxassetid://9045178906", -- APMOfficial Reckless Overload EDM/Siren Chase (72s, verified loaded)
		Volume = 0.28,
		PlaybackSpeed = 1.0,
		Looping = true,
	},
	UIClick = {
		Asset = "rbxassetid://109686139331431",
		Volume = 0.36,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.05,
		Cooldown = 0.06,
	},
	CashCollect = {
		Asset = "rbxassetid://92486275191948",
		Volume = 0.48,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.08,
		Cooldown = 0.08,
	},
	DeRustStart = {
		Asset = "rbxassetid://88130568524452",
		Volume = 0.46,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.04,
		Cooldown = 0.35,
	},
	DeRustComplete = {
		Asset = "rbxassetid://137298617974043",
		Volume = 0.66,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.03,
		Cooldown = 0.25,
	},
	UpgradeBought = {
		Asset = "rbxassetid://97069579625373",
		Volume = 0.58,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.03,
		Cooldown = 0.15,
	},
	RewardChime = {
		Asset = "rbxassetid://138007687545003",
		Volume = 0.56,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.04,
		Cooldown = 0.18,
	},
	SpringBoing = {
		Asset = "rbxassetid://111237552536869",
		Volume = 0.50,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.07,
		Cooldown = 0.18,
	},
	SwishAction = {
		Asset = "rbxassetid://87663626769514",
		Volume = 0.46,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.08,
		Cooldown = 0.10,
	},
	RelicPickup = {
		Asset = "rbxassetid://87663626769514", -- verified SwishAction asset; tuned brighter & tighter until a dedicated pickup SFX is uploaded
		Volume = 0.50,
		PlaybackSpeed = 1.28,
		Looping = false,
		PitchJitter = 0.06,
		Cooldown = 0.09,
	},
	ImpactHit = {
		Asset = "rbxassetid://73168198865721",
		Volume = 0.58,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.07,
		Cooldown = 0.12,
	},
	EpicFanfare = {
		Asset = "rbxassetid://9042539915",
		Volume = 0.60,
		PlaybackSpeed = 1.0,
		Looping = false,
		PitchJitter = 0.02,
		Cooldown = 0.80,
	},
	TsunamiTelegraph = {
		Asset = "rbxassetid://87663626769514", -- temp reuse of SwishAction pitched down until dedicated siren SFX is uploaded
		Volume = 0.62,
		PlaybackSpeed = 0.54,
		Looping = false,
		PitchJitter = 0.03,
		Cooldown = 1.50,
	},
	TsunamiGoldAlert = {
		Asset = "rbxassetid://9042539915", -- temp reuse of EpicFanfare pitched down until dedicated alert SFX is uploaded
		Volume = 0.66,
		PlaybackSpeed = 0.94,
		Looping = false,
		PitchJitter = 0.02,
		Cooldown = 1.50,
	},
	TsunamiSplash = {
		Asset = "rbxassetid://73168198865721", -- temp reuse of ImpactHit pitched down until dedicated wave splash SFX is uploaded
		Volume = 0.68,
		PlaybackSpeed = 0.68,
		Looping = false,
		PitchJitter = 0.04,
		Cooldown = 0.35,
	},
	BountyAlert = {
		Asset = "rbxassetid://9042539915", -- temp reuse of EpicFanfare pitched up until dedicated bounty alarm SFX is uploaded
		Volume = 0.56,
		PlaybackSpeed = 1.16,
		Looping = false,
		PitchJitter = 0.02,
		Cooldown = 0.80,
	},
	BountyClaimed = {
		Asset = "rbxassetid://138007687545003", -- temp reuse of RewardChime until dedicated takedown SFX is uploaded
		Volume = 0.62,
		PlaybackSpeed = 1.08,
		Looping = false,
		PitchJitter = 0.03,
		Cooldown = 0.30,
	},
	BountyLaunder = {
		Asset = "rbxassetid://92486275191948", -- temp reuse of CashCollect until dedicated launder SFX is uploaded
		Volume = 0.62,
		PlaybackSpeed = 1.12,
		Looping = false,
		PitchJitter = 0.04,
		Cooldown = 0.25,
	},
	BountyLaser = {
		Asset = "rbxassetid://73168198865721", -- temp reuse of ImpactHit pitched up until dedicated laser SFX is uploaded
		Volume = 0.60,
		PlaybackSpeed = 1.22,
		Looping = false,
		PitchJitter = 0.05,
		Cooldown = 0.18,
	},
	EMPShove = {
		Asset = "rbxassetid://73168198865721", -- verified ImpactHit asset tuned punchy for dome pushback
		Volume = 0.56,
		PlaybackSpeed = 1.28,
		Looping = false,
		PitchJitter = 0.06,
		Cooldown = 0.14,
	},
	WindowBreach = {
		Asset = "rbxassetid://73168198865721", -- verified ImpactHit asset tuned crisp for 2F glass shatter
		Volume = 0.56,
		PlaybackSpeed = 1.48,
		Looping = false,
		PitchJitter = 0.06,
		Cooldown = 0.20,
	},
} :: {[string]: AudioCueSpec}

-- Intentionally silent VFXEvent kinds (no cue needed here):
--   HarborAlertBanner (paired world/server cue already fires via VFXToCue)
--   EMPShoveVictim (covered by EMPShove)
--   EMPShoveCooldown (UI timer sync only)
--   OpenPanel (UI open state only)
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
	RelicPickup = "RelicPickup",
	ShieldLocked = "RewardChime",
	JumpPadBoost = "SpringBoing",
	OverdriveBoost = "UpgradeBought",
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
	EMPShove = "EMPShove",
	ShelterOverloadBreak = "TsunamiSplash",
	BreachWindowShatter = "WindowBreach",
	BreachWindowOwnerPass = "SwishAction",
	BreachWindowRestore = "RewardChime",
	CollectionUnlock = "RewardChime",
	SmugglerWarning = "BountyAlert",
	SmugglerArrival = "EpicFanfare",
} :: {[string]: string}

return AudioConfig
