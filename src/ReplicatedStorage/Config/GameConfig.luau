--!strict
-- Global Rules: Rarities, Rebirth, Index Milestones, Fusion Forge, Black Market, Events, Rewards, Monetization

local GameConfig = {}

GameConfig.GameTitle = "ABYSS STEAL: NEON BLACK MARKET"
GameConfig.NewbieShieldSeconds = 300 -- 5 minutes absolute protection
GameConfig.DeRustDuration = 3.0 -- 3-second laser de-rust hatch
GameConfig.ScrapCompensationRate = 0.25 -- 25% Abyss Scrap guaranteed compensation on loss/raid
GameConfig.FriendBonusPerFriend = 0.10 -- +10% per friend in server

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

-- Index Collection Permanent Milestones (GDD Section 3.2)
GameConfig.IndexMilestones = {
	{Count = 5, IncomeBonus = 0.05, LuckBonus = 0.10, Label = "Novice Collector"},
	{Count = 10, IncomeBonus = 0.12, LuckBonus = 0.20, Label = "Neon Curator"},
	{Count = 25, IncomeBonus = 0.22, LuckBonus = 0.35, Label = "Vault Archivist"},
	{Count = 50, IncomeBonus = 0.35, LuckBonus = 0.55, Label = "Abyss Historian"},
	{Count = 100, IncomeBonus = 0.50, LuckBonus = 0.85, Label = "Grand Master Indexer"},
}

-- Abyss Fusion Forge Rules (3-to-1 + 10-Pity Bar!)
GameConfig.Fusion = {
	RequiredCount = 3,
	PityThreshold = 10, -- Every 10th fusion guarantees DarkMatter / Glitch / Cosmic!
	MythicSecretPityChance = 0.35, -- When fusing 3 Mythics at pity, 35% Secret roll!
	ScrapCostPerFusion = 0, -- Free with 3 relics, OR craft random Epic+ using Abyss Scrap!
	ScrapCraftCost = 250, -- 250 Abyss Scrap -> Guaranteed Rare/Epic+ Mutated Relic!
}

-- Black Market & Anonymous Auction House Anti-Exploit Economy Controls (GDD Section 2.3)
GameConfig.BlackMarket = {
	HotListRefreshSeconds = 900, -- 15 minutes
	HotListCount = 3,
	MinHotMult = 1.2,
	MaxHotMult = 2.5,
	AuctionDuration = 60, -- 60s fast anonymous auction
	MinPriceRatio = 0.80, -- 80% of reference value floor
	MaxPriceRatio = 2.00, -- 200% ceiling
	MinAuctionRarityRank = 3, -- Epic and above
	PairCooldownSeconds = 600, -- 10-minute cooldown between same pair / same item
	AIFloorMinRatio = 0.85,
	AIFloorMaxRatio = 1.15,
}

function GameConfig.GetAuctionTaxRate(amount: number): number
	-- Tiered 5% - 12% tax scaling with sale price
	if amount < 5000 then return 0.05 end
	if amount < 25000 then return 0.07 end
	if amount < 100000 then return 0.09 end
	return 0.12
end

-- 10-Minute Global Server Events (First event fires at 240s so new sessions experience excitement early!)
GameConfig.GlobalEvents = {
	FirstEventDelay = 240,
	IntervalSeconds = 600, -- Every 10 minutes
	Events = {
		MeteorSecret = {
			Id = "MeteorSecret",
			Name = "METEOR SECRET DROP",
			Duration = 120,
			BannerColor = Color3.fromRGB(255, 80, 210),
			Description = "A blazing meteor struck the Abyss Crater! 2 Mythic/Secret high-mutation relics spawned!",
		},
		MarketFrenzy = {
			Id = "MarketFrenzy",
			Name = "BLACK MARKET 2x FRENZY",
			Duration = 120,
			BannerColor = Color3.fromRGB(255, 200, 45),
			Description = "All Black Market instant sales pay 2x CASH for 120 seconds! Cash out now!",
		},
		NeonBlackout = {
			Id = "NeonBlackout",
			Name = "NEON BLACKOUT HEIST",
			Duration = 90,
			BannerColor = Color3.fromRGB(255, 45, 75),
			Description = "Emergency red power! All base shields cut by 60s & map-wide +22% Speed Aura active!",
		},
	},
}

-- 7-Day Login Streak Rewards (Creator Rewards retention driver!)
GameConfig.DailyRewards = {
	{Day = 1, Type = "Coins", Amount = 500, Label = "$500 Cash"},
	{Day = 2, Type = "Scrap", Amount = 100, Label = "100 Abyss Scrap"},
	{Day = 3, Type = "Coins", Amount = 2500, Label = "$2.5K Cash"},
	{Day = 4, Type = "LuckBoost", Amount = 300, Label = "5m 2x Luck"},
	{Day = 5, Type = "Scrap", Amount = 350, Label = "350 Abyss Scrap"},
	{Day = 6, Type = "Coins", Amount = 15000, Label = "$15K Cash"},
	{Day = 7, Type = "Relic", RelicId = "m_abyss_wyrm", Mutations = {"Neon"}, Label = "Neon Mythic Relic!"},
}

-- 10 / 20 / 30 Minute Online Spin Wheel (Exact % Odds summing to 100%!)
GameConfig.OnlineWheelMilestones = {600, 1200, 1800} -- 10m, 20m, 30m per session (new players also start with 1 welcome FreeSpin)
GameConfig.SpinWheelPrizes = {
	{Id = "coins_s", Label = "$1,200 Cash", Type = "Coins", Amount = 1200, Weight = 30, Percent = 30},
	{Id = "scrap_s", Label = "120 Abyss Scrap", Type = "Scrap", Amount = 120, Weight = 25, Percent = 25},
	{Id = "luck_5m", Label = "5m 2x Luck Boost", Type = "LuckBoost", Amount = 300, Weight = 20, Percent = 20},
	{Id = "coins_l", Label = "$8,000 Cash", Type = "Coins", Amount = 8000, Weight = 15, Percent = 15},
	{Id = "epic_neon", Label = "Neon Epic Relic", Type = "Relic", RelicId = "e_synth_crown", Mutations = {"Neon"}, Weight = 8, Percent = 8},
	{Id = "leg_glitch", Label = "Glitch Legendary Relic!", Type = "Relic", RelicId = "l_solar_crown", Mutations = {"Glitch"}, Weight = 2, Percent = 2},
}

-- Monetization Catalog (Replace 0 IDs with your published Creator Hub Pass/Product IDs!)
-- Studio Sandbox Mode allows safe testing of every perk when ID == 0 in RunService:IsStudio()!
GameConfig.GamePasses = {
	StarterPack = {Id = 0, Key = "StarterPack", Name = "Starter Boost Pack", PriceRobux = 49, IsRandomItem = false, Description = "+$1,500 Cash, +15% Permanent Speed & Starter Neon Relic!"},
	AutoCollect = {Id = 0, Key = "AutoCollect", Name = "Auto-Collect Base", PriceRobux = 99, IsRandomItem = false, Description = "Automatically banks pedestal cash every second — no pad stepping needed!"},
	ExtraCarry = {Id = 0, Key = "ExtraCarry", Name = "+1 Extra Carry Slot", PriceRobux = 149, IsRandomItem = false, Description = "Carry an extra relic at once (stacks with Dual-Carry Rig up to 3!)."},
	LuckScanner = {Id = 0, Key = "LuckScanner", Name = "Lucky Laser Scanner", PriceRobux = 199, IsRandomItem = true, Description = "Permanent 2x higher chance of rare & mutated relics during 3s De-Rust!"},
	DoubleCash = {Id = 0, Key = "DoubleCash", Name = "2x Pedestal Income", PriceRobux = 349, IsRandomItem = false, Description = "Permanent 2x multiplier on ALL base pedestal cash generation!"},
	VIP = {Id = 0, Key = "VIP", Name = "VIP Neon Tycoon", PriceRobux = 499, IsRandomItem = false, Description = "Golden VIP Base Trim, [VIP] Tag, +25% Cash & Daily Bonus Spin!"},
}

GameConfig.DevProducts = {
	SaveMyLoot = {Id = 0, Key = "SaveMyLoot", Name = "Save My Loot!", PriceRobux = 29, IsRandomItem = false, Description = "Instantly rescue your dropped relic & teleport safely back to your base!"},
	ShieldExtend = {Id = 0, Key = "ShieldExtend", Name = "Mega Shield (+180s)", PriceRobux = 39, IsRandomItem = false, Description = "Instantly lock & extend your base laser shield by +3 minutes!"},
	ServerLuck2x = {Id = 0, Key = "ServerLuck2x", Name = "Server 2x Luck (15m)", PriceRobux = 99, IsRandomItem = true, Description = "Boosts Luck 2x for EVERY player in the server for 15 minutes with global shoutout!"},
	SummonMeteor = {Id = 0, Key = "SummonMeteor", Name = "Summon Meteor Event", PriceRobux = 199, IsRandomItem = true, Description = "Immediately triggers a Meteor Secret Drop in the Abyss Crater for the whole server!"},
	ShieldBreaker = {Id = 0, Key = "ShieldBreaker", Name = "Tactical Shield Pulse", PriceRobux = 59, IsRandomItem = false, Description = "Disables nearest non-newbie rival shield (15m target immunity enforced for fairness!)."},
}

return GameConfig
