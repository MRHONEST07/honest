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

local function buildAllowedSet(zone: string?): {[string]: boolean}
	local allowed = (zone and MutationConfig.ZoneAllowed[zone]) or MutationConfig.Order
	local set: {[string]: boolean} = {}
	for _, id in allowed do
		set[id] = true
	end
	return set
end

local function applyMeteorBoostRolls(result: {string}, hasMut: {[string]: boolean}, luck: number, allowedSet: {[string]: boolean})
	local dmChance = math.min(0.65, math.max(0.28, MutationConfig.Mutations.DarkMatter.BaseChance * luck * 2.5))
	if allowedSet.DarkMatter and not hasMut.DarkMatter and math.random() < dmChance then
		table.insert(result, "DarkMatter")
		hasMut.DarkMatter = true
	end
	local cosChance = math.min(0.45, math.max(0.16, MutationConfig.Mutations.Cosmic.BaseChance * luck * 4.0))
	if allowedSet.Cosmic and not hasMut.Cosmic and math.random() < cosChance then
		table.insert(result, "Cosmic")
		hasMut.Cosmic = true
	end
end

function MutationConfig.RollMeteorBonus(existing: {string}, luckMultiplier: number, zone: string?): {string}
	local luck = math.max(1, luckMultiplier or 1)
	local result = {}
	local hasMut: {[string]: boolean} = {}
	for _, id in existing do
		if not hasMut[id] and MutationConfig.Mutations[id] then
			table.insert(result, id)
			hasMut[id] = true
		end
	end
	applyMeteorBoostRolls(result, hasMut, luck, buildAllowedSet(zone))
	return result
end

function MutationConfig.RollMutations(zone: string, luckMultiplier: number, guaranteedHigh: boolean?, meteorBoost: boolean?): {string}
	local allowed = MutationConfig.ZoneAllowed[zone] or MutationConfig.Order
	local allowedSet = buildAllowedSet(zone)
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
		applyMeteorBoostRolls(result, hasMut, luck, allowedSet)
	end

	-- Guarantee at least one allowed high-tier mutation (DarkMatter / Glitch / Cosmic) when triggered by Meteor
	if guaranteedHigh then
		local hasHigh = hasMut.DarkMatter or hasMut.Glitch or hasMut.Cosmic
		if not hasHigh then
			local candidates: {{Id: string, Weight: number}} = {}
			local totalW = 0
			if allowedSet.Cosmic then
				table.insert(candidates, {Id = "Cosmic", Weight = 0.20})
				totalW += 0.20
			end
			if allowedSet.Glitch then
				table.insert(candidates, {Id = "Glitch", Weight = 0.35})
				totalW += 0.35
			end
			if allowedSet.DarkMatter then
				table.insert(candidates, {Id = "DarkMatter", Weight = 0.45})
				totalW += 0.45
			end
			if totalW > 0 then
				local r = math.random() * totalW
				local acc = 0
				for _, c in candidates do
					acc += c.Weight
					if r <= acc then
						table.insert(result, c.Id)
						hasMut[c.Id] = true
						break
					end
				end
			end
		end
	end

	return result
end

function MutationConfig.ComputeMultiplier(mutations: {string}?): number
	if not mutations or #mutations == 0 then return 1 end
	local mult = 1
	local seen: {[string]: boolean} = {}
	for _, id in mutations do
		if not seen[id] then
			seen[id] = true
			local def = MutationConfig.Mutations[id]
			if def then
				mult *= def.Multiplier
			end
		end
	end
	return mult
end

function MutationConfig.ComputeScale(mutations: {string}?): number
	if not mutations or #mutations == 0 then return 1 end
	local scale = 1
	local seen: {[string]: boolean} = {}
	for _, id in mutations do
		if not seen[id] then
			seen[id] = true
			local def = MutationConfig.Mutations[id]
			if def and def.ScaleBonus > scale then
				scale = def.ScaleBonus
			end
		end
	end
	return scale
end

-- Exact independent per-mutation Bernoulli roll chances (%) for the active zone.
-- Note: mutations stack independently, so individual chances do not sum to 100%;
-- "Standard (No Mutation)" is the exact product of (1 - p_i) across allowed mutations.
function MutationConfig.GetDisplayedOdds(luckMultiplier: number, zone: string?): {{Name: string, Percent: number}}
	local luck = math.max(1, luckMultiplier or 1)
	local allowed = (zone and MutationConfig.ZoneAllowed[zone]) or MutationConfig.Order
	local pNone = 1.0
	local entries: {{Name: string, Percent: number}} = {}
	for _, id in allowed do
		local def = MutationConfig.Mutations[id]
		if def then
			local p = math.min(0.85, def.BaseChance * luck)
			pNone *= (1 - p)
			table.insert(entries, {
				Name = string.format("%s (%.1fx)", def.Name, def.Multiplier),
				Percent = math.floor(p * 1000 + 0.5) / 10,
			})
		end
	end
	table.insert(entries, 1, {
		Name = "Standard (No Mutation)",
		Percent = math.floor(pNone * 1000 + 0.5) / 10,
	})
	return entries
end

return MutationConfig
