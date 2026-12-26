--!strict
-- Global Rules: Rarities, Rebirth, Index Milestones, Fusion Forge, Black Market, Events, Rewards, Monetization

local GameConfig = {}

GameConfig.GameTitle = "ABYSS STEAL: NEON BLACK MARKET"
GameConfig.NewbieShieldSeconds = 180 -- 3 minutes FTUE newbie protection
GameConfig.DeRustDuration = 3.0 -- 3-second laser de-rust hatch
GameConfig.InstantDeRustDuration = 0.5 -- InstantDeRust GamePass laser scan duration
GameConfig.EmergencyShieldDuration = 30 -- Remote EmergencyShield DevProduct lock duration
GameConfig.KeepRelicsWindowSeconds = 5.0 -- KeepRelics rescue countdown window on PvE/Wave KO
GameConfig.KeepRelicsMinRarityRank = 3 -- Epic (3), Legendary (4), Mythic (5), Secret (6)
GameConfig.GlobalDoubleCashDuration = 900 -- 15-minute server-wide 2x cash boost
GameConfig.StarterPackCashGrant = 5000 -- One-time deterministic StarterPack cash grant
GameConfig.StarterPackShieldBonus = 15 -- +15s base shield duration for StarterPack owners
GameConfig.VIPShieldBonus = 10 -- +10s base shield duration for VIP owners
GameConfig.VIPIncomeBonus = 0.5 -- +0.5x permanent cash multiplier for VIP owners
GameConfig.CashInsuranceRate = 0.25 -- 25% Cash guaranteed insurance on PvE loss / completed raid steal
GameConfig.FriendBonusPerFriend = 0.10 -- +10% per friend in server
GameConfig.DayDuration = 180
GameConfig.NightDuration = 90
GameConfig.WorldMinZ = -4020
GameConfig.Zones = {
	{Id = "Zone1",  Folder = "Zone1_OuterRuins",       Name = "Sunny Neon Park",            MinZ = -380,  MaxZ = 0},
	{Id = "Zone2",  Folder = "Zone2_MidWreck",         Name = "Sunset Candy Canyon",        MinZ = -620,  MaxZ = -380},
	{Id = "Zone3",  Folder = "Zone3_AbyssBridges",     Name = "Electric Aqua Skyway",       MinZ = -860,  MaxZ = -620},
	{Id = "Zone4",  Folder = "Zone4_SunkenTemple",     Name = "Hyper Prism Temple",         MinZ = -1100, MaxZ = -860},
	{Id = "Zone5",  Folder = "Zone5_VoidRift",         Name = "Ultraviolet Rift",           MinZ = -1340, MaxZ = -1100},
	{Id = "Zone6",  Folder = "Zone6_SingularityVault", Name = "Candy Gold Singularity",     MinZ = -1600, MaxZ = -1340},
	{Id = "Zone7",  Folder = "Zone7_MagmaFoundry",     Name = "Molten Magma Foundry",       MinZ = -1840, MaxZ = -1600},
	{Id = "Zone8",  Folder = "Zone8_CryoGlacier",      Name = "Cryo Shatter Glacier",       MinZ = -2080, MaxZ = -1840},
	{Id = "Zone9",  Folder = "Zone9_ToxicBiolab",      Name = "Toxic Bio-Spore Lab",        MinZ = -2320, MaxZ = -2080},
	{Id = "Zone10", Folder = "Zone10_CyberMetro",      Name = "Cyberpunk Synth Megacity",   MinZ = -2560, MaxZ = -2320},
	{Id = "Zone11", Folder = "Zone11_SolarDesert",     Name = "Solar Dune Citadel",         MinZ = -2800, MaxZ = -2560},
	{Id = "Zone12", Folder = "Zone12_AbyssalTrench",   Name = "Bioluminescent Deep Trench", MinZ = -3040, MaxZ = -2800},
	{Id = "Zone13", Folder = "Zone13_StormSpire",      Name = "Tempest Thunder Spire",      MinZ = -3280, MaxZ = -3040},
	{Id = "Zone14", Folder = "Zone14_CrimsonCitadel",  Name = "Crimson Blood-Iron Citadel", MinZ = -3520, MaxZ = -3280},
	{Id = "Zone15", Folder = "Zone15_AstralNebula",    Name = "Astral Starforge Nebula",    MinZ = -3760, MaxZ = -3520},
	{Id = "Zone16", Folder = "Zone16_OmegaApex",       Name = "Omega Chronos Nexus",        MinZ = -4020, MaxZ = -3760},
}
GameConfig.ZoneFolderById = {} :: {[string]: string}
for _, z in GameConfig.Zones do
	GameConfig.ZoneFolderById[z.Id] = z.Folder
end

GameConfig.Lighting = {
	Day = {ClockTime = 14.0, Brightness = 2.6, Ambient = Color3.fromRGB(145, 162, 188), OutdoorAmbient = Color3.fromRGB(165, 185, 215)},
	Night = {ClockTime = 20.5, Brightness = 1.6, Ambient = Color3.fromRGB(108, 124, 178), OutdoorAmbient = Color3.fromRGB(115, 132, 192)},
	Meteor = {ClockTime = 16.5, Ambient = Color3.fromRGB(165, 140, 195), OutdoorAmbient = Color3.fromRGB(190, 160, 220)},
}

GameConfig.RarityOrder = {"Common", "Rare", "Epic", "Legendary", "Mythic", "Secret"}
GameConfig.RarityRank = {Common = 1, Rare = 2, Epic = 3, Legendary = 4, Mythic = 5, Secret = 6}
GameConfig.RarityColors = {
	Common = Color3.fromRGB(205, 220, 240),
	Rare = Color3.fromRGB(0, 235, 255),
	Epic = Color3.fromRGB(195, 75, 255),
	Legendary = Color3.fromRGB(255, 200, 45),
	Mythic = Color3.fromRGB(255, 65, 95),
	Secret = Color3.fromRGB(0, 255, 225),
}

-- Rebirth Ascension Tiers (matching GDD Section 2.4)
GameConfig.RebirthTiers = {
	{Level = 1, CostCoins = 100000, RequiredRarity = "Epic", IncomeMult = 1.5, ShieldBonus = 5, FloorUnlock = 2, Title = "Neon Raider", TitleColor = Color3.fromRGB(0, 245, 255)},
	{Level = 2, CostCoins = 500000, RequiredRarity = "Legendary", IncomeMult = 2.0, ShieldBonus = 10, FloorUnlock = 3, Title = "Abyss Tycoon", TitleColor = Color3.fromRGB(255, 205, 50)},
	{Level = 3, CostCoins = 2500000, RequiredRarity = "Legendary", IncomeMult = 3.0, ShieldBonus = 15, FloorUnlock = 3, Title = "Cyber Mogul", TitleColor = Color3.fromRGB(210, 75, 255)},
	{Level = 4, CostCoins = 12000000, RequiredRarity = "Mythic", IncomeMult = 4.5, ShieldBonus = 20, FloorUnlock = 3, Title = "Void Sovereign", TitleColor = Color3.fromRGB(255, 75, 115)},
	{Level = 5, CostCoins = 50000000, RequiredRarity = "Mythic", IncomeMult = 6.5, ShieldBonus = 25, FloorUnlock = 3, Title = "Black Market King", TitleColor = Color3.fromRGB(255, 225, 90)},
	{Level = 6, CostCoins = 200000000, RequiredRarity = "Secret", IncomeMult = 10.0, ShieldBonus = 30, FloorUnlock = 3, Title = "Neon Singularity", TitleColor = Color3.fromRGB(0, 255, 230)},
}

-- Index Collection Permanent Milestones (GDD Section 3.2: 25%/50%/75%/100%, max cumulative +0.50x income)
GameConfig.CollectionIndex = {
	TargetEntries = 100, -- 100 unique (Relic + Mutation) combos = 100% Master Collection
	MaxIncomeBonus = 0.50,
	Milestones = {
		{Id = "M25", Percent = 25, Count = 25, IncomeDelta = 0.10, IncomeBonus = 0.10, LuckBonus = 0.10, Label = "Street Cataloger"},
		{Id = "M50", Percent = 50, Count = 50, IncomeDelta = 0.10, IncomeBonus = 0.20, LuckBonus = 0.25, Label = "Neon Archivist"},
		{Id = "M75", Percent = 75, Count = 75, IncomeDelta = 0.15, IncomeBonus = 0.35, LuckBonus = 0.45, Label = "Abyss Curator"},
		{Id = "M100", Percent = 100, Count = 100, IncomeDelta = 0.15, IncomeBonus = 0.50, LuckBonus = 0.75, Label = "Black Market Sovereign"},
	},
}
GameConfig.IndexMilestones = GameConfig.CollectionIndex.Milestones

-- Every 6 minutes: 90s Smuggler Overload / Harbor Barge Event (15s pre-warning, guaranteed high-rarity drops + income/sell boost)
GameConfig.SmugglerEvent = {
	IntervalSeconds = 360,
	WarningSeconds = 15,
	DurationSeconds = 90,
	IncomeMultiplier = 2.0,
	MarketSellMultiplier = 1.5,
	LuckMultiplier = 2.0,
	DropCount = 3,
	DropZones = {"Zone1", "Zone2", "Zone3"},
	EventName = "SMUGGLER OVERLOAD",
}

-- Abyss Fusion Forge Rules (3-to-1 Synthesis)
GameConfig.Fusion = {
	RequiredCount = 3,
	MythicSecretChance = 0.15,
}

-- Black Market Deterministic 15-Min Hot Demand List + Instant Sell
GameConfig.BlackMarket = {
	HotListRefreshSeconds = 900, -- 15 minutes
	HotListCount = 3,
	MinHotMult = 1.2,
	MaxHotMult = 2.5,
}

-- 7-Day Login Streak Rewards (Creator Rewards retention driver!)
GameConfig.DailyRewards = {
	{Day = 1, Type = "Coins", Amount = 500, Label = "$500 Cash"},
	{Day = 2, Type = "Coins", Amount = 1200, Label = "$1.2K Cash"},
	{Day = 3, Type = "Coins", Amount = 2500, Label = "$2.5K Cash"},
	{Day = 4, Type = "LuckBoost", Amount = 300, Label = "5m 2x Luck"},
	{Day = 5, Type = "Coins", Amount = 6000, Label = "$6K Cash"},
	{Day = 6, Type = "Coins", Amount = 15000, Label = "$15K Cash"},
	{Day = 7, Type = "Relic", RelicId = "m_abyss_wyrm", Mutations = {"Neon"}, Label = "Neon Mythic Relic!"},
}

-- 10 / 20 / 30 Minute Online Spin Wheel (Exact % Odds summing to 100%!)
GameConfig.OnlineWheelMilestones = {600, 1200, 1800} -- 10m, 20m, 30m per session (new players also start with 1 welcome FreeSpin)
GameConfig.SpinWheelPrizes = {
	{Id = "coins_s", Label = "$1,200 Cash", Type = "Coins", Amount = 1200, Weight = 30, Percent = 30},
	{Id = "coins_m", Label = "$3,000 Cash", Type = "Coins", Amount = 3000, Weight = 25, Percent = 25},
	{Id = "luck_5m", Label = "5m 2x Luck Boost", Type = "LuckBoost", Amount = 300, Weight = 20, Percent = 20},
	{Id = "coins_l", Label = "$8,000 Cash", Type = "Coins", Amount = 8000, Weight = 15, Percent = 15},
	{Id = "epic_neon", Label = "Neon Epic Relic", Type = "Relic", RelicId = "e_synth_crown", Mutations = {"Neon"}, Weight = 8, Percent = 8},
	{Id = "leg_glitch", Label = "Glitch Legendary Relic!", Type = "Relic", RelicId = "l_solar_crown", Mutations = {"Glitch"}, Weight = 2, Percent = 2},
}

-- 100% Deterministic (Non-PRI) Monetization Catalog (Replace 0 IDs with published Creator Hub IDs!)
-- Studio Sandbox Mode allows safe testing of every perk when ID == 0 in RunService:IsStudio().
GameConfig.GamePassOrder = {
	"StarterPack", "AutoCollect", "DoubleCash", "ExtraCarry", "InstantDeRust", "VIP", "RaidUtility",
}
GameConfig.GamePasses = {
	StarterPack = {Id = 0, Key = "StarterPack", Name = "Starter Boost Pack", PriceRobux = 149, IsRandomItem = false, Description = "+$5,000 One-Time Cash, +15% Permanent Speed, +15s Base Shield & -15% Stun Baton CD (No random items)."},
	AutoCollect = {Id = 0, Key = "AutoCollect", Name = "Auto-Collect Base", PriceRobux = 149, IsRandomItem = false, Description = "All 24 pedestals auto-bank cash directly to your wallet every second."},
	DoubleCash = {Id = 0, Key = "DoubleCash", Name = "2x Cash Empire", PriceRobux = 299, IsRandomItem = false, Description = "Permanent 2x multiplier on ALL Base Pedestals AND Black Market instant sells!"},
	ExtraCarry = {Id = 0, Key = "ExtraCarry", Name = "+2 Extra Carry Slots", PriceRobux = 199, IsRandomItem = false, Description = "Permanently adds +2 Relic Carry Slots for field runs (stacks up to 6 slots!)."},
	InstantDeRust = {Id = 0, Key = "InstantDeRust", Name = "Instant Laser De-Rust", PriceRobux = 149, IsRandomItem = false, Description = "Cuts Base Laser De-Rust scan time from 3.0s down to 0.5s permanently."},
	VIP = {Id = 0, Key = "VIP", Name = "VIP Neon Tycoon", PriceRobux = 449, IsRandomItem = false, Description = "+0.5x Permanent Cash (Pedestals & Market), +10s Vault Shield, Gilded Door Trim & [VIP] Overhead Tag!"},
	RaidUtility = {Id = 0, Key = "RaidUtility", Name = "Tactical Raid Utility", PriceRobux = 249, IsRandomItem = false, Description = "Cuts 2F Breach tracking 4.0s -> 2.5s, -20% Gadget CDs, +1.5s Cloak, +2.5m Intercept & faster Shove!"},
}

GameConfig.DevProductOrder = {
	"GlobalDoubleCash", "SummonSmuggler", "EmergencyShield", "KeepRelics",
}
GameConfig.DevProducts = {
	GlobalDoubleCash = {Id = 0, Key = "GlobalDoubleCash", Name = "Global 2x Cash (15m)", PriceRobux = 249, IsRandomItem = false, Description = "2x Pedestal & Black Market Cash for the ENTIRE server for 15 minutes + Global Shoutout!"},
	SummonSmuggler = {Id = 0, Key = "SummonSmuggler", Name = "Summon Smuggler Barge", PriceRobux = 499, IsRandomItem = false, Description = "Instantly triggers a deterministic Smuggler Overload (90s, 3 Guaranteed Cargo, 2x Cash) + Global Shoutout! (Public Servers)"},
	EmergencyShield = {Id = 0, Key = "EmergencyShield", Name = "Emergency Remote Shield", PriceRobux = 39, IsRandomItem = false, Description = "Remotely locks your Vault Shield for 30s from anywhere, evicts intruders & seals shattered 2F windows!"},
	KeepRelics = {Id = 0, Key = "KeepRelics", Name = "Keep Relics Rescue", PriceRobux = 49, IsRandomItem = false, Description = "5s rescue window on PvE/Wave KO with Epic+ relics: saves dropped loot & warps it safely to your Harbor!"},
}

return GameConfig
