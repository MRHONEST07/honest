--!strict
-- 5 Stackable Visual & Income Mutations + PolicyService-Compliant % Odds Table

export type MutationDef = {
	Id: string,
	Name: string,
	Multiplier: number,
	ScaleBonus: number,
	Color: Color3,
	AccentColor: Color3,
	BaseChance: number, -- probability per roll (stackable!)
	Description: string,
}

local MutationConfig = {}

MutationConfig.Order = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"}

MutationConfig.Mutations = {
	Neon = {
		Id = "Neon",
		Name = "Neon",
		Multiplier = 1.5,
		ScaleBonus = 1.0,
		Color = Color3.fromRGB(0, 245, 255),
		AccentColor = Color3.fromRGB(255, 70, 215),
		BaseChance = 0.28,
		Description = "Vibrant flowing cyber glow (+50% income)",
	},
	Giant = {
		Id = "Giant",
		Name = "Giant",
		Multiplier = 2.0,
		ScaleBonus = 1.8,
		Color = Color3.fromRGB(255, 200, 45),
		AccentColor = Color3.fromRGB(255, 130, 35),
		BaseChance = 0.14,
		Description = "1.8x colossal size & high visibility (2.0x income)",
	},
	DarkMatter = {
		Id = "DarkMatter",
		Name = "Dark Matter",
		Multiplier = 2.5,
		ScaleBonus = 1.08,
		Color = Color3.fromRGB(150, 45, 255),
		AccentColor = Color3.fromRGB(45, 15, 85),
		BaseChance = 0.10,
		Description = "Swirling obsidian-violet dark energy (2.5x income)",
	},
	Glitch = {
		Id = "Glitch",
		Name = "Glitch",
		Multiplier = 3.0,
		ScaleBonus = 1.1,
		Color = Color3.fromRGB(50, 255, 140),
		AccentColor = Color3.fromRGB(255, 45, 130),
		BaseChance = 0.055,
		Description = "Cybernetic phase-shift sparks & afterimages (3.0x income)",
	},
	Cosmic = {
		Id = "Cosmic",
		Name = "Cosmic",
		Multiplier = 5.0,
		ScaleBonus = 1.2,
		Color = Color3.fromRGB(255, 225, 95),
		AccentColor = Color3.fromRGB(95, 155, 255),
		BaseChance = 0.025,
		Description = "Starlight nebula aura & orbiting planetary halo (5.0x income)",
	},
}

-- Zone-allowed mutations matching GDD Section 3.1
MutationConfig.ZoneAllowed = {
	Zone1 = {"Neon"},
	Zone2 = {"Neon", "Giant", "DarkMatter"},
	Zone3 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone4 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone5 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone6 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone7 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone8 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone9 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone10 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone11 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone12 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone13 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone14 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone15 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Zone16 = {"Neon", "Giant", "DarkMatter", "Glitch", "Cosmic"},
	Meteor = {"DarkMatter", "Giant", "Glitch", "Cosmic"},
}

local function applyMeteorBoostRolls(result: {string}, hasMut: {[string]: boolean}, luck: number)
	local dmChance = math.min(0.65, math.max(0.28, MutationConfig.Mutations.DarkMatter.BaseChance * luck * 2.5))
	if not hasMut.DarkMatter and math.random() < dmChance then
		table.insert(result, "DarkMatter")
		hasMut.DarkMatter = true
	end
	local cosChance = math.min(0.45, math.max(0.16, MutationConfig.Mutations.Cosmic.BaseChance * luck * 4.0))
	if not hasMut.Cosmic and math.random() < cosChance then
		table.insert(result, "Cosmic")
		hasMut.Cosmic = true
	end
end

function MutationConfig.RollMeteorBonus(existing: {string}, luckMultiplier: number): {string}
	local luck = math.max(1, luckMultiplier or 1)
	local result = {}
	local hasMut: {[string]: boolean} = {}
	for _, id in existing do
		table.insert(result, id)
		hasMut[id] = true
	end
	applyMeteorBoostRolls(result, hasMut, luck)
	return result
end

function MutationConfig.RollMutations(zone: string, luckMultiplier: number, guaranteedHigh: boolean?, meteorBoost: boolean?): {string}
	local allowed = MutationConfig.ZoneAllowed[zone] or MutationConfig.Order
	local luck = math.max(1, luckMultiplier or 1)
	local result = {}
	local hasMut: {[string]: boolean} = {}

	for _, id in allowed do
		local def = MutationConfig.Mutations[id]
		if def then
			local chance = math.min(0.85, def.BaseChance * luck)
			if math.random() < chance then
				table.insert(result, id)
				hasMut[id] = true
			end
		end
	end

	if meteorBoost == true then
		applyMeteorBoostRolls(result, hasMut, luck)
	end

	-- Guarantee at least one high-tier mutation (DarkMatter / Glitch / Cosmic) when triggered by Meteor
	if guaranteedHigh then
		local hasHigh = hasMut.DarkMatter or hasMut.Glitch or hasMut.Cosmic
		if not hasHigh then
			local r = math.random()
			if r < 0.2 then
				table.insert(result, "Cosmic")
			elseif r < 0.55 then
				table.insert(result, "Glitch")
			else
				table.insert(result, "DarkMatter")
			end
		end
	end

	return result
end

function MutationConfig.ComputeMultiplier(mutations: {string}?): number
	if not mutations or #mutations == 0 then return 1 end
	local mult = 1
	for _, id in mutations do
		local def = MutationConfig.Mutations[id]
		if def then
			mult *= def.Multiplier
		end
	end
	return mult
end

function MutationConfig.ComputeScale(mutations: {string}?): number
	if not mutations or #mutations == 0 then return 1 end
	local scale = 1
	for _, id in mutations do
		local def = MutationConfig.Mutations[id]
		if def and def.ScaleBonus > scale then
			scale = def.ScaleBonus
		end
	end
	return scale
end

-- Exact PolicyService-compliant displayed % odds (summing to 100%) for UI Luck Scanner / Spin Wheel transparency
function MutationConfig.GetDisplayedOdds(luckMultiplier: number): {{Name: string, Percent: number}}
	local luck = math.max(1, luckMultiplier or 1)
	local wCosmic = math.min(25, 2.5 * luck)
	local wGlitch = math.min(30, 5.5 * luck)
	local wDark = math.min(35, 10.0 * luck)
	local wGiant = math.min(35, 14.0 * luck)
	local wNeon = math.min(45, 28.0 * luck)
	local wStandard = math.max(5, 100 - (wCosmic + wGlitch + wDark + wGiant + wNeon))
	local total = wCosmic + wGlitch + wDark + wGiant + wNeon + wStandard
	return {
		{Name = "Standard (No Mutation)", Percent = math.floor((wStandard / total) * 1000) / 10},
		{Name = "Neon (1.5x)", Percent = math.floor((wNeon / total) * 1000) / 10},
		{Name = "Giant (2.0x)", Percent = math.floor((wGiant / total) * 1000) / 10},
		{Name = "Dark Matter (2.5x)", Percent = math.floor((wDark / total) * 1000) / 10},
		{Name = "Glitch (3.0x)", Percent = math.floor((wGlitch / total) * 1000) / 10},
		{Name = "Cosmic (5.0x)", Percent = math.floor((wCosmic / total) * 1000) / 10},
	}
end

return MutationConfig
