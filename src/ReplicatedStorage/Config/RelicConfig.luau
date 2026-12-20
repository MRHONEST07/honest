--!strict
-- Single Source of Truth: 50 Cartoon Eggs & Treasure Items across 6 Rarities, 5 Series & 14 Unique 3D Models

export type RelicDef = {
	Id: string,
	Name: string,
	Rarity: string,
	Series: string,
	BaseIncome: number,
	BaseValue: number,
	WeightSlow: number,
	ModelKey: string,
	Color: Color3,
}

local RelicConfig = {}

RelicConfig.SeriesList = {"Cyber", "Plasma", "Mecha", "Void", "Astral"}

RelicConfig.Relics = {
	-- COMMON (10) - WeightSlow 5%
	{Id="c_neon_cell", Name="Sky Candy Egg", Rarity="Common", Series="Cyber", BaseIncome=4, BaseValue=45, WeightSlow=0.05, ModelKey="CyberEgg", Color=Color3.fromRGB(115, 200, 255)},
	{Id="c_spotted_dino", Name="Spotted Dino Egg", Rarity="Common", Series="Mecha", BaseIncome=5, BaseValue=52, WeightSlow=0.05, ModelKey="SpottedDinoEgg", Color=Color3.fromRGB(78, 212, 118)},
	{Id="c_pastel_bunny", Name="Pastel Bunny Egg", Rarity="Common", Series="Astral", BaseIncome=5, BaseValue=58, WeightSlow=0.05, ModelKey="BunnyEgg", Color=Color3.fromRGB(255, 172, 212)},
	{Id="c_rubber_duck", Name="Rubber Ducky Egg", Rarity="Common", Series="Plasma", BaseIncome=6, BaseValue=64, WeightSlow=0.05, ModelKey="GoldenDuckEgg", Color=Color3.fromRGB(255, 222, 68)},
	{Id="c_wood_chest", Name="Starter Loot Chest", Rarity="Common", Series="Mecha", BaseIncome=6, BaseValue=68, WeightSlow=0.05, ModelKey="TreasureChest", Color=Color3.fromRGB(178, 114, 62)},
	{Id="c_rust_chip", Name="Toy Block Cube", Rarity="Common", Series="Mecha", BaseIncome=6, BaseValue=70, WeightSlow=0.05, ModelKey="QuantumCube", Color=Color3.fromRGB(152, 202, 232)},
	{Id="c_volt_pod", Name="Lemon Spark Egg", Rarity="Common", Series="Plasma", BaseIncome=7, BaseValue=74, WeightSlow=0.05, ModelKey="SpottedDinoEgg", Color=Color3.fromRGB(255, 214, 76)},
	{Id="c_drone_lens", Name="Orbit Toy Spinner", Rarity="Common", Series="Mecha", BaseIncome=7, BaseValue=78, WeightSlow=0.05, ModelKey="StarReactor", Color=Color3.fromRGB(132, 218, 245)},
	{Id="c_holo_prism", Name="Mint Crystal Blade", Rarity="Common", Series="Cyber", BaseIncome=8, BaseValue=85, WeightSlow=0.05, ModelKey="CrystalSword", Color=Color3.fromRGB(82, 224, 182)},
	{Id="c_void_pebble", Name="Lilac Idol Figurine", Rarity="Common", Series="Void", BaseIncome=8, BaseValue=95, WeightSlow=0.05, ModelKey="VoidIdol", Color=Color3.fromRGB(178, 146, 242)},

	-- RARE (10) - WeightSlow 8% (Starter guaranteed Rare + Neon = 10 * 1.5 = +15/s!)
	{Id="r_cyber_egg", Name="Sky Pulse Egg", Rarity="Rare", Series="Cyber", BaseIncome=10, BaseValue=150, WeightSlow=0.08, ModelKey="CyberEgg", Color=Color3.fromRGB(62, 188, 255)},
	{Id="r_sky_bunny", Name="Cloud Bunny Egg", Rarity="Rare", Series="Astral", BaseIncome=12, BaseValue=185, WeightSlow=0.08, ModelKey="BunnyEgg", Color=Color3.fromRGB(98, 212, 255)},
	{Id="r_plasma_cube", Name="Cryo Toy Cube", Rarity="Rare", Series="Plasma", BaseIncome=14, BaseValue=210, WeightSlow=0.08, ModelKey="QuantumCube", Color=Color3.fromRGB(62, 228, 184)},
	{Id="r_gold_duck", Name="Sunny Ducky Egg", Rarity="Rare", Series="Plasma", BaseIncome=16, BaseValue=235, WeightSlow=0.08, ModelKey="GoldenDuckEgg", Color=Color3.fromRGB(255, 198, 48)},
	{Id="r_mech_totem", Name="Chrome Bot Idol", Rarity="Rare", Series="Mecha", BaseIncome=18, BaseValue=260, WeightSlow=0.08, ModelKey="VoidIdol", Color=Color3.fromRGB(78, 178, 255)},
	{Id="r_aqua_sword", Name="Aqua Crystal Sword", Rarity="Rare", Series="Cyber", BaseIncome=20, BaseValue=295, WeightSlow=0.08, ModelKey="CrystalSword", Color=Color3.fromRGB(58, 212, 255)},
	{Id="r_star_gyro", Name="Orbital Gyro Egg", Rarity="Rare", Series="Astral", BaseIncome=22, BaseValue=320, WeightSlow=0.08, ModelKey="StarReactor", Color=Color3.fromRGB(92, 224, 255)},
	{Id="r_mint_ufo", Name="Mint Alien UFO Egg", Rarity="Rare", Series="Void", BaseIncome=25, BaseValue=355, WeightSlow=0.08, ModelKey="UFOEgg", Color=Color3.fromRGB(74, 232, 148)},
	{Id="r_neon_tiara", Name="Candy Spark Crown", Rarity="Rare", Series="Cyber", BaseIncome=28, BaseValue=395, WeightSlow=0.08, ModelKey="PlasmaCrown", Color=Color3.fromRGB(76, 198, 255)},
	{Id="r_rift_spark", Name="Berry Dino Egg", Rarity="Rare", Series="Void", BaseIncome=32, BaseValue=460, WeightSlow=0.08, ModelKey="SpottedDinoEgg", Color=Color3.fromRGB(168, 118, 255)},

	-- EPIC (10) - WeightSlow 12%
	{Id="e_synth_crown", Name="Royal Bubble Crown", Rarity="Epic", Series="Cyber", BaseIncome=65, BaseValue=1100, WeightSlow=0.12, ModelKey="PlasmaCrown", Color=Color3.fromRGB(185, 92, 255)},
	{Id="e_diamond_cup", Name="Diamond Victory Cup", Rarity="Epic", Series="Astral", BaseIncome=78, BaseValue=1320, WeightSlow=0.12, ModelKey="DiamondTrophy", Color=Color3.fromRGB(82, 206, 255)},
	{Id="e_rad_reactor", Name="Solar Gyro Core", Rarity="Epic", Series="Plasma", BaseIncome=90, BaseValue=1550, WeightSlow=0.12, ModelKey="StarReactor", Color=Color3.fromRGB(165, 108, 255)},
	{Id="e_pirate_chest", Name="Pirate Treasure Chest", Rarity="Epic", Series="Mecha", BaseIncome=105, BaseValue=1800, WeightSlow=0.12, ModelKey="TreasureChest", Color=Color3.fromRGB(224, 142, 58)},
	{Id="e_titan_idol", Name="Valkyrie Mech Idol", Rarity="Epic", Series="Mecha", BaseIncome=118, BaseValue=2020, WeightSlow=0.12, ModelKey="VoidIdol", Color=Color3.fromRGB(218, 86, 238)},
	{Id="e_cyber_ufo", Name="Cosmic UFO Egg", Rarity="Epic", Series="Void", BaseIncome=135, BaseValue=2300, WeightSlow=0.12, ModelKey="UFOEgg", Color=Color3.fromRGB(178, 92, 255)},
	{Id="e_phase_cube", Name="Phase Magic Cube", Rarity="Epic", Series="Void", BaseIncome=150, BaseValue=2550, WeightSlow=0.12, ModelKey="QuantumCube", Color=Color3.fromRGB(162, 82, 255)},
	{Id="e_hero_blade", Name="Hero Star Blade", Rarity="Epic", Series="Cyber", BaseIncome=168, BaseValue=2850, WeightSlow=0.12, ModelKey="CrystalSword", Color=Color3.fromRGB(205, 88, 255)},
	{Id="e_nebula_egg", Name="Magic Bunny Egg", Rarity="Epic", Series="Astral", BaseIncome=190, BaseValue=3250, WeightSlow=0.12, ModelKey="BunnyEgg", Color=Color3.fromRGB(228, 102, 255)},
	{Id="e_hyper_crest", Name="Winged Hyper Egg", Rarity="Epic", Series="Cyber", BaseIncome=220, BaseValue=3800, WeightSlow=0.12, ModelKey="AbyssDragonCore", Color=Color3.fromRGB(202, 82, 255)},

	-- LEGENDARY (8) - WeightSlow 16%
	{Id="l_solar_crown", Name="Solaris Gold Crown", Rarity="Legendary", Series="Astral", BaseIncome=420, BaseValue=8500, WeightSlow=0.16, ModelKey="PlasmaCrown", Color=Color3.fromRGB(255, 200, 48)},
	{Id="l_dragon_dino", Name="Golden Dino Egg", Rarity="Legendary", Series="Plasma", BaseIncome=500, BaseValue=10200, WeightSlow=0.16, ModelKey="SpottedDinoEgg", Color=Color3.fromRGB(255, 178, 42)},
	{Id="l_omega_core", Name="Omega Sun Egg", Rarity="Legendary", Series="Plasma", BaseIncome=580, BaseValue=11800, WeightSlow=0.16, ModelKey="CyberEgg", Color=Color3.fromRGB(255, 168, 38)},
	{Id="l_king_duck", Name="King Rubber Duck Egg", Rarity="Legendary", Series="Astral", BaseIncome=660, BaseValue=13600, WeightSlow=0.16, ModelKey="GoldenDuckEgg", Color=Color3.fromRGB(255, 214, 58)},
	{Id="l_gilded_mech", Name="Aegis Prime Idol", Rarity="Legendary", Series="Mecha", BaseIncome=750, BaseValue=15500, WeightSlow=0.16, ModelKey="VoidIdol", Color=Color3.fromRGB(255, 206, 62)},
	{Id="l_grand_trophy", Name="Champion Gold Trophy", Rarity="Legendary", Series="Cyber", BaseIncome=860, BaseValue=17800, WeightSlow=0.16, ModelKey="DiamondTrophy", Color=Color3.fromRGB(255, 196, 42)},
	{Id="l_chrono_ring", Name="Chrono Astrolabe", Rarity="Legendary", Series="Astral", BaseIncome=980, BaseValue=20500, WeightSlow=0.16, ModelKey="StarReactor", Color=Color3.fromRGB(255, 184, 48)},
	{Id="l_void_cube", Name="Singularity Chest", Rarity="Legendary", Series="Void", BaseIncome=1180, BaseValue=25000, WeightSlow=0.16, ModelKey="TreasureChest", Color=Color3.fromRGB(255, 152, 42)},

	-- MYTHIC (7) - WeightSlow 20% (Server-wide Banner!)
	{Id="m_abyss_wyrm", Name="Dragon Wing Egg", Rarity="Mythic", Series="Void", BaseIncome=2400, BaseValue=55000, WeightSlow=0.20, ModelKey="AbyssDragonCore", Color=Color3.fromRGB(255, 82, 112)},
	{Id="m_rainbow_star", Name="Rainbow Star Egg", Rarity="Mythic", Series="Astral", BaseIncome=2900, BaseValue=68000, WeightSlow=0.20, ModelKey="RainbowStarEgg", Color=Color3.fromRGB(255, 208, 64)},
	{Id="m_nova_crown", Name="Supernova Diadem", Rarity="Mythic", Series="Astral", BaseIncome=3400, BaseValue=79000, WeightSlow=0.20, ModelKey="PlasmaCrown", Color=Color3.fromRGB(255, 96, 78)},
	{Id="m_galaxy_ufo", Name="Galaxy Mothership Egg", Rarity="Mythic", Series="Cyber", BaseIncome=3900, BaseValue=91000, WeightSlow=0.20, ModelKey="UFOEgg", Color=Color3.fromRGB(255, 76, 152)},
	{Id="m_colossus_soul", Name="Colossus Reactor", Rarity="Mythic", Series="Mecha", BaseIncome=4500, BaseValue=105000, WeightSlow=0.20, ModelKey="StarReactor", Color=Color3.fromRGB(255, 68, 128)},
	{Id="m_emperor_chest", Name="Emperor Gold Vault", Rarity="Mythic", Series="Mecha", BaseIncome=5100, BaseValue=120000, WeightSlow=0.20, ModelKey="TreasureChest", Color=Color3.fromRGB(255, 92, 68)},
	{Id="m_crimson_egg", Name="Crimson Hero Blade", Rarity="Mythic", Series="Plasma", BaseIncome=5800, BaseValue=138000, WeightSlow=0.20, ModelKey="CrystalSword", Color=Color3.fromRGB(255, 72, 92)},

	-- SECRET (5) - WeightSlow 25% (Global Celebration Sky + Server Announcement!)
	{Id="s_celestial_dragon", Name="Celestial Dragon Sovereign", Rarity="Secret", Series="Astral", BaseIncome=12500, BaseValue=320000, WeightSlow=0.25, ModelKey="AbyssDragonCore", Color=Color3.fromRGB(62, 236, 214)},
	{Id="s_omega_duck", Name="Omega Rainbow Duck Egg", Rarity="Secret", Series="Plasma", BaseIncome=15500, BaseValue=400000, WeightSlow=0.25, ModelKey="GoldenDuckEgg", Color=Color3.fromRGB(255, 224, 68)},
	{Id="s_infinity_crown", Name="Infinity Toy Crown", Rarity="Secret", Series="Cyber", BaseIncome=18500, BaseValue=490000, WeightSlow=0.25, ModelKey="PlasmaCrown", Color=Color3.fromRGB(255, 108, 236)},
	{Id="s_rainbow_king", Name="Mythical Rainbow Egg", Rarity="Secret", Series="Astral", BaseIncome=22500, BaseValue=610000, WeightSlow=0.25, ModelKey="RainbowStarEgg", Color=Color3.fromRGB(98, 224, 255)},
	{Id="s_abyss_godcore", Name="Heart of the Sunken Temple", Rarity="Secret", Series="Void", BaseIncome=27500, BaseValue=760000, WeightSlow=0.25, ModelKey="DiamondTrophy", Color=Color3.fromRGB(255, 218, 76)},
}

RelicConfig.ById = {} :: {[string]: RelicDef}
RelicConfig.ByRarity = {
	Common = {},
	Rare = {},
	Epic = {},
	Legendary = {},
	Mythic = {},
	Secret = {},
}

for _, def in RelicConfig.Relics do
	RelicConfig.ById[def.Id] = def
	table.insert(RelicConfig.ByRarity[def.Rarity], def)
end

-- Zone spawn weights: STRICTLY lower spawn rate for better rarities in EVERY zone!
RelicConfig.ZoneRarityWeights = {
	Zone1 = {Common = 72, Rare = 24, Epic = 4, Legendary = 0, Mythic = 0, Secret = 0},
	Zone2 = {Common = 46, Rare = 34, Epic = 16, Legendary = 4, Mythic = 0, Secret = 0},
	Zone3 = {Common = 0, Rare = 50, Epic = 34, Legendary = 13, Mythic = 3, Secret = 0},
	Zone4 = {Common = 0, Rare = 0, Epic = 48, Legendary = 34, Mythic = 15, Secret = 3},
	Zone5 = {Common = 0, Rare = 0, Epic = 38, Legendary = 34, Mythic = 22, Secret = 6},
	Zone6 = {Common = 0, Rare = 0, Epic = 0, Legendary = 54, Mythic = 34, Secret = 12},
	MeteorMid = {Common = 0, Rare = 0, Epic = 0, Legendary = 55, Mythic = 38, Secret = 7},
	Meteor = {Common = 0, Rare = 0, Epic = 0, Legendary = 0, Mythic = 75, Secret = 25},
}

return RelicConfig
