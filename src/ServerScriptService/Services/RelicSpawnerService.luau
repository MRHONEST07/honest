--!strict
-- Zone-Weighted Relic Spawner, Starter Relic Manager, Meteor Drops & 3D Relic/Mutation Visual Factory

local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Debris = game:GetService("Debris")

local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local RelicSpawnerService = {}

local STARTER_PAD_RESTOCK_SECONDS = 10

local runtimeRelics: Folder
local relicTemplates: Folder
local serverLuckMultiplier = 1.0
local serverLuckUntil = 0
local meteorBoostUntil = 0
local starterRestockTokens: {[number]: number} = {}

function RelicSpawnerService.SetServerLuck(mult: number, durationSec: number)
	serverLuckMultiplier = math.max(1, mult)
	serverLuckUntil = workspace:GetServerTimeNow() + durationSec
end

function RelicSpawnerService.GetServerLuckMultiplier(): number
	if workspace:GetServerTimeNow() < serverLuckUntil then
		return serverLuckMultiplier
	end
	return 1.0
end

function RelicSpawnerService.SetMeteorBoost(enabled: boolean, durationSec: number?)
	if enabled then
		meteorBoostUntil = workspace:GetServerTimeNow() + (durationSec or 120)
	else
		meteorBoostUntil = 0
	end
end

function RelicSpawnerService.IsMeteorBoostActive(): boolean
	return workspace:GetServerTimeNow() < meteorBoostUntil
end

local function pickWeightedRarity(zone: string, luck: number): string
	local weights = RelicConfig.ZoneRarityWeights[zone] or RelicConfig.ZoneRarityWeights.Zone1
	local adjusted: {[string]: number} = {}
	local total = 0
	for rarity, w in weights do
		if w > 0 then
			local rank = GameConfig.RarityRank[rarity] or 1
			local boost = rank >= 3 and (1 + (luck - 1) * (rank - 1) * 0.35) or 1
			local aw = w * boost
			adjusted[rarity] = aw
			total += aw
		end
	end
	local roll = math.random() * total
	local acc = 0
	for _, rarity in GameConfig.RarityOrder do
		local aw = adjusted[rarity]
		if aw then
			acc += aw
			if roll <= acc then
				return rarity
			end
		end
	end
	return "Common"
end

function RelicSpawnerService.RollRelicForZone(zone: string, luckMultiplier: number, guaranteedHighMut: boolean?): (RelicConfig.RelicDef, {string})
	local totalLuck = math.max(1, luckMultiplier) * RelicSpawnerService.GetServerLuckMultiplier()
	local rarity = pickWeightedRarity(zone, totalLuck)
	local pool = RelicConfig.ByRarity[rarity]
	if not pool or #pool == 0 then
		pool = RelicConfig.ByRarity.Common
	end
	local def = pool[math.random(1, #pool)]
	local muts = MutationConfig.RollMutations(zone, totalLuck, guaranteedHighMut, RelicSpawnerService.IsMeteorBoostActive())
	return def, muts
end

-- Build a complete 3D Relic visual Model (shows actual unique cartoon egg/item silhouette right on the map!)
function RelicSpawnerService.BuildRelicVisual(relicId: string, mutations: {string}?, isRustShell: boolean?, includeSkyBeam: boolean?): Model
	local def = RelicConfig.ById[relicId] or RelicConfig.Relics[1]
	local rarityColor = GameConfig.RarityColors[def.Rarity] or Color3.fromRGB(62, 188, 255)
	-- Show each egg & treasure item's REAL unique 3D cartoon shape right in the world!
	local template = relicTemplates:FindFirstChild(def.ModelKey) or relicTemplates:FindFirstChild("CyberEgg")
	local model = template:Clone() :: Model
	model.Name = def.Name

	local scale = isRustShell and 1.0 or MutationConfig.ComputeScale(mutations)
	if scale ~= 1.0 then
		pcall(function() model:ScaleTo(scale) end)
	end

	-- Tint Accent parts to Relic/Rarity color (clean cartoon SmoothPlastic - no dizzying neon!)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CastShadow = false
			d.Material = Enum.Material.SmoothPlastic
			if d:GetAttribute("TintRole") == "Accent" then
				d.Color = def.Color
			end
		end
	end

	local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart") :: BasePart
	model.PrimaryPart = primary

	-- Apply stackable Mutation VFX!
	if not isRustShell and mutations then
		for _, mutId in mutations do
			if mutId == "Neon" then
				local hl = Instance.new("Highlight")
				hl.FillColor = Color3.fromRGB(0, 245, 255)
				hl.FillTransparency = 0.72
				hl.OutlineColor = Color3.fromRGB(255, 80, 220)
				hl.OutlineTransparency = 0.1
				hl.Parent = model
			elseif mutId == "DarkMatter" then
				local pe = Instance.new("ParticleEmitter")
				pe.Name = "DarkMatterVFX"
				pe.Color = ColorSequence.new(Color3.fromRGB(160, 40, 255), Color3.fromRGB(20, 5, 45))
				pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0)})
				pe.Rate = 18
				pe.Speed = NumberRange.new(1.5, 4)
				pe.Lifetime = NumberRange.new(0.6, 1.1)
				pe.SpreadAngle = Vector2.new(180, 180)
				pe.Parent = primary
			elseif mutId == "Glitch" then
				local pe = Instance.new("ParticleEmitter")
				pe.Name = "GlitchVFX"
				pe.Color = ColorSequence.new(Color3.fromRGB(45, 255, 140), Color3.fromRGB(255, 45, 140))
				pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.1)})
				pe.Rate = 24
				pe.Speed = NumberRange.new(3, 7)
				pe.Lifetime = NumberRange.new(0.25, 0.45)
				pe.SpreadAngle = Vector2.new(180, 180)
				pe.Parent = primary
			elseif mutId == "Cosmic" then
				local ring = Instance.new("Part")
				ring.Name = "CosmicHalo"
				ring.Shape = Enum.PartType.Cylinder
				ring.Size = Vector3.new(0.2, 4.4 * scale, 4.4 * scale)
				ring.CFrame = primary.CFrame * CFrame.Angles(math.rad(20), 0, math.rad(90))
				ring.Color = Color3.fromRGB(255, 218, 84)
				ring.Material = Enum.Material.SmoothPlastic
				ring.Transparency = 0.25
				ring.Anchored = true
				ring.CanCollide = false
				ring.Parent = model

				local pe = Instance.new("ParticleEmitter")
				pe.Name = "CosmicStarsVFX"
				pe.Color = ColorSequence.new(Color3.fromRGB(255, 230, 110), Color3.fromRGB(110, 185, 255))
				pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0)})
				pe.Rate = 22
				pe.Speed = NumberRange.new(2, 5)
				pe.Lifetime = NumberRange.new(0.7, 1.3)
				pe.SpreadAngle = Vector2.new(180, 180)
				pe.Parent = primary
			end
		end
	end

	-- Soft Cartoon Sky Beam Beacon for readable loot visibility without harsh neon glare!
	local rank = GameConfig.RarityRank[def.Rarity] or 1
	if includeSkyBeam and (rank >= 3 or isRustShell) then
		local beamHeight = rank >= 6 and 220 or (rank >= 5 and 160 or (rank >= 4 and 100 or 42))
		local beamWidth = rank >= 5 and 2.8 or 1.4
		local beam = Instance.new("Part")
		beam.Name = "RarityBeaconBeam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(beamHeight, beamWidth, beamWidth)
		beam.CFrame = primary.CFrame * CFrame.new(0, beamHeight * 0.5, 0) * CFrame.Angles(0, 0, math.rad(90))
		beam.Color = rarityColor
		beam.Material = Enum.Material.SmoothPlastic
		beam.Transparency = rank >= 5 and 0.62 or 0.78
		beam.Anchored = true
		beam.CanCollide = false
		beam.CastShadow = false
		beam.Parent = model
	end

	return model
end

local function attachPickupBillboardAndPrompt(model: Model, def: RelicConfig.RelicDef, mutations: {string}, isStarter: boolean, isRustShell: boolean)
	local primary = model.PrimaryPart :: BasePart
	local rarityColor = GameConfig.RarityColors[def.Rarity] or Color3.fromRGB(0, 235, 255)

	local bb = Instance.new("BillboardGui")
	bb.Name = "RelicLabel"
	bb.Size = UDim2.new(8.5, 0, 2.8, 0)
	bb.StudsOffset = Vector3.new(0, 3.6, 0)
	bb.MaxDistance = isStarter and 220 or 140
	bb.Parent = primary

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(10, 14, 28)
	bg.BackgroundTransparency = 0.25
	bg.Parent = bb
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0.22, 0)
	local st = Instance.new("UIStroke", bg)
	st.Color = rarityColor
	st.Thickness = 2.2

	local t1 = Instance.new("TextLabel")
	t1.Size = UDim2.fromScale(0.96, 0.54)
	t1.Position = UDim2.fromScale(0.02, 0.04)
	t1.BackgroundTransparency = 1
	t1.Font = Enum.Font.GothamBlack
	t1.Text = isStarter and ("STARTER: " .. def.Name:upper()) or (def.Name .. " [" .. def.Rarity:upper() .. "]")
	t1.TextColor3 = rarityColor
	t1.TextScaled = true
	t1.Parent = bg

	local t2 = Instance.new("TextLabel")
	t2.Size = UDim2.fromScale(0.96, 0.4)
	t2.Position = UDim2.fromScale(0.02, 0.56)
	t2.BackgroundTransparency = 1
	t2.Font = Enum.Font.GothamBold
	local mutText = FormatUtil.FormatMutations(mutations)
	if isStarter then
		t2.Text = "GRAB & CARRY TO BASE (+$15/s)"
	elseif isRustShell then
		t2.Text = "Carry to Base -> 3s Scanner for Mutations!"
	else
		t2.Text = string.format("%s %s", def.Rarity, mutText)
	end
	t2.TextColor3 = Color3.fromRGB(238, 245, 255)
	t2.TextScaled = true
	t2.Parent = bg

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GrabRelicPrompt"
	prompt.ActionText = "Steal / Grab"
	prompt.ObjectText = def.Name .. " (" .. def.Rarity .. ")"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = primary
end

function RelicSpawnerService.SpawnWorldRelic(zone: string, pos: Vector3, opts: {
	IsStarter: boolean?,
	StarterPadIndex: number?,
	ForcedDef: RelicConfig.RelicDef?,
	ForcedMutations: {string}?,
	AlreadyHatched: boolean?,
	DespawnSeconds: number?,
	InsurancePaid: boolean?,
	IsDropped: boolean?,
}?): Model
	local o = opts or {}
	local def: RelicConfig.RelicDef
	local muts: {string}

	if o.ForcedDef then
		def = o.ForcedDef
		muts = o.ForcedMutations or {}
	elseif o.IsStarter then
		def = RelicConfig.ById["r_cyber_egg"] or RelicConfig.Relics[7]
		muts = {"Neon"}
	else
		def, muts = RelicSpawnerService.RollRelicForZone(zone, 1.0, zone == "Meteor")
	end

	local isRust = not o.AlreadyHatched
	local model = RelicSpawnerService.BuildRelicVisual(def.Id, muts, isRust, true)
	model.Name = "WorldRelic_" .. HttpService:GenerateGUID(false):sub(1, 8)
	model:PivotTo(CFrame.new(pos + Vector3.new(0, 2.2, 0)))

	model:SetAttribute("RelicUid", HttpService:GenerateGUID(false))
	model:SetAttribute("RelicId", def.Id)
	model:SetAttribute("Rarity", def.Rarity)
	model:SetAttribute("Zone", zone)
	model:SetAttribute("MutationsCsv", table.concat(muts, ","))
	model:SetAttribute("IsRustShell", isRust)
	model:SetAttribute("IsStarter", o.IsStarter == true)
	model:SetAttribute("InsurancePaid", o.InsurancePaid == true)
	model:SetAttribute("Dropped", o.IsDropped == true)
	if o.StarterPadIndex then
		model:SetAttribute("StarterPadIndex", o.StarterPadIndex)
	end

	attachPickupBillboardAndPrompt(model, def, muts, o.IsStarter == true, isRust)
	model.Parent = runtimeRelics

	if o.DespawnSeconds and o.DespawnSeconds > 0 then
		Debris:AddItem(model, o.DespawnSeconds)
	end

	return model
end

function RelicSpawnerService.SpawnDroppedRelic(pos: Vector3, item: {Uid: string, RelicId: string, Mutations: {string}, IsRustShell: boolean?, Zone: string?, InsurancePaid: boolean?}): Model
	local def = RelicConfig.ById[item.RelicId] or RelicConfig.Relics[1]
	return RelicSpawnerService.SpawnWorldRelic(item.Zone or "Zone1", pos, {
		ForcedDef = def,
		ForcedMutations = item.Mutations,
		AlreadyHatched = not item.IsRustShell,
		DespawnSeconds = 45,
		InsurancePaid = item.InsurancePaid,
		IsDropped = true,
	})
end

function RelicSpawnerService.SpawnMeteorDrops(): number
	local spawned = 0
	for i = 1, 2 do
		local side = (i == 1) and -1 or 1
		local pos = Vector3.new(side * 108, 30.8, -3132)
		local def, muts = RelicSpawnerService.RollRelicForZone("Meteor", 1.8, true)
		RelicSpawnerService.SpawnWorldRelic("Meteor", pos, {
			ForcedDef = def,
			ForcedMutations = muts,
			AlreadyHatched = false,
			DespawnSeconds = 180,
		})
		spawned += 1
	end
	return spawned
end

local function isClearGroundPoint(pt: Vector3): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = runtimeRelics and {runtimeRelics} or {}
	local hits = workspace:GetPartBoundsInBox(CFrame.new(pt.X, pt.Y + 2.5, pt.Z), Vector3.new(4.5, 3.0, 4.5), params)
	for _, part in hits do
		if part.CanCollide then
			return false
		end
	end
	return true
end

local function randomPointForZone(zone: string): Vector3
	if zone == "Zone1" then
		for _ = 1, 6 do
			local pt = Vector3.new(math.random(-280, 280), 0.5, math.random(-360, -52))
			if isClearGroundPoint(pt) then return pt end
		end
		return Vector3.new(math.random(-40, 40), 0.5, math.random(-350, -60))
	elseif zone == "Zone2" then
		for _ = 1, 6 do
			local pt = Vector3.new(math.random(-265, 265), 0.5, math.random(-940, -405))
			if isClearGroundPoint(pt) then return pt end
		end
		return Vector3.new(math.random(-55, 55), 0.5, math.random(-920, -420))
	elseif zone == "Zone3" then
		-- Zone 3 Sky Twin Bridges (-960..-1560, Y=14.5) + 2 Floating Relay Islands (Y=12.5)
		local pick = math.random(1, 8)
		if pick == 1 or pick == 2 then
			local cx = (pick == 1) and -12 or 12
			local cz = (pick == 1) and -1172 or -1348
			for _ = 1, 6 do
				local ang = math.random() * math.pi * 2
				local rad = math.random(12, 22)
				local pt = Vector3.new(cx + math.cos(ang) * rad, 12.5, cz + math.sin(ang) * rad)
				if isClearGroundPoint(pt) then return pt end
			end
			return Vector3.new(cx, 12.5, cz + 16)
		else
			local bx = (math.random() < 0.5) and -110 or 110
			local span = math.random(1, 3)
			local z = span == 1 and math.random(-1142, -1024) or (span == 2 and math.random(-1318, -1202) or math.random(-1494, -1378))
			return Vector3.new(bx + math.random(-10, 10), 14.5, z)
		end
	elseif zone == "Zone4" then
		-- Zone 4 Concentric Meteor Crater (-1560..-2160, Center Z=-1860, 3 tiers: Y=-3.5 / -6.8 / -10.0)
		for _ = 1, 6 do
			local tier = math.random(1, 10)
			local pt: Vector3
			if tier <= 3 then
				local q = math.random(0, 3)
				local ang = q * math.pi * 0.5 + math.rad(22 + math.random() * 46)
				local rad = math.random(188, 214)
				pt = Vector3.new(math.cos(ang) * rad, -3.1, -1860 + math.sin(ang) * rad)
			elseif tier <= 6 then
				local q = math.random(0, 3)
				local ang = q * math.pi * 0.5 + math.rad(22 + math.random() * 46)
				local rad = math.random(152, 168)
				pt = Vector3.new(math.cos(ang) * rad, -6.4, -1860 + math.sin(ang) * rad)
			else
				local ang = math.random() * math.pi * 2
				local rad = math.random(44, 114)
				pt = Vector3.new(math.cos(ang) * rad, -9.6, -1860 + math.sin(ang) * rad)
			end
			if isClearGroundPoint(pt) then return pt end
		end
		local ang = math.random() * math.pi * 2
		return Vector3.new(math.cos(ang) * 75, -9.6, -1860 + math.sin(ang) * 75)
	elseif zone == "Zone5" then
		-- Zone 5 Void Rift 7 Floating Amethyst Islands (-2160..-2780, top Y=10.5)
		local islands = {
			Vector3.new(0, 10.5, -2285), Vector3.new(-165, 10.5, -2410), Vector3.new(165, 10.5, -2410),
			Vector3.new(0, 10.5, -2470), Vector3.new(-155, 10.5, -2615), Vector3.new(155, 10.5, -2615),
			Vector3.new(0, 10.5, -2715),
		}
		local c = islands[math.random(1, #islands)]
		local ang = math.random() * math.pi * 2
		local rad = math.random(14, 42)
		return Vector3.new(c.X + math.cos(ang) * rad, 10.5, c.Z + math.sin(ang) * rad)
	else
		-- Zone 6 Singularity Vault Sanctuary Deck (-2780..-3400, Center Z=-3120, top Y=22.5)
		local ang = math.random() * math.pi * 2
		local rad = math.random(74, 185)
		return Vector3.new(math.cos(ang) * rad, 22.5, -3120 + math.sin(ang) * rad)
	end
end

local ZONE_FOLDER_NAMES: {[string]: string} = {
	Zone1 = "Zone1_OuterRuins",
	Zone2 = "Zone2_MidWreck",
	Zone3 = "Zone3_AbyssBridges",
	Zone4 = "Zone4_MeteorCrater",
	Zone5 = "Zone5_VoidRift",
	Zone6 = "Zone6_SingularityVault",
}

local ZONE_CAPS: {[string]: number} = {
	Zone1 = 26,
	Zone2 = 30,
	Zone3 = 16,
	Zone4 = 16,
	Zone5 = 18,
	Zone6 = 16,
}

local STARTER_POOL = {"r_cyber_egg", "r_sky_bunny", "r_gold_duck", "r_aqua_sword", "r_mint_ufo", "r_rift_spark"}

local function hasStarterPadRelic(padIndex: number): boolean
	for _, child in runtimeRelics:GetChildren() do
		if child:GetAttribute("StarterPadIndex") == padIndex then
			return true
		end
	end
	return false
end

local function spawnStarterRelicAtPad(padIndex: number)
	if hasStarterPadRelic(padIndex) then
		return
	end
	local px = -297 + (padIndex - 1) * 54
	local starterId = STARTER_POOL[((padIndex - 1) % #STARTER_POOL) + 1]
	RelicSpawnerService.SpawnWorldRelic("Zone1", Vector3.new(px, 0.5, -25), {
		IsStarter = true,
		StarterPadIndex = padIndex,
		ForcedDef = RelicConfig.ById[starterId],
		ForcedMutations = {"Neon"},
	})
end

function RelicSpawnerService.ScheduleStarterPadRestock(padIndex: number, delaySec: number?)
	if padIndex < 1 or padIndex > 12 then return end
	local token = (starterRestockTokens[padIndex] or 0) + 1
	starterRestockTokens[padIndex] = token
	task.delay(delaySec or STARTER_PAD_RESTOCK_SECONDS, function()
		if starterRestockTokens[padIndex] ~= token then return end
		if not runtimeRelics or not runtimeRelics.Parent then return end
		spawnStarterRelicAtPad(padIndex)
	end)
end

function RelicSpawnerService.EnsureStarterRelics()
	for i = 1, 12 do
		spawnStarterRelicAtPad(i)
	end
end

function RelicSpawnerService.RefillAllZones()
	RelicSpawnerService.EnsureStarterRelics()
	local counts = {Zone1 = 0, Zone2 = 0, Zone3 = 0, Zone4 = 0, Zone5 = 0, Zone6 = 0}
	for _, child in runtimeRelics:GetChildren() do
		if not child:GetAttribute("IsStarter") and child:GetAttribute("Dropped") ~= true then
			local z = child:GetAttribute("Zone")
			if typeof(z) == "string" and counts[z] ~= nil then
				counts[z] += 1
			end
		end
	end
	local world = workspace:FindFirstChild("World")
	for zone, cap in ZONE_CAPS do
		local folderName = ZONE_FOLDER_NAMES[zone]
		if not world or not folderName or not world:FindFirstChild(folderName) then
			continue
		end
		while counts[zone] < cap do
			RelicSpawnerService.SpawnWorldRelic(zone, randomPointForZone(zone))
			counts[zone] += 1
		end
	end
end

function RelicSpawnerService.RestockAllZonesForNewDay(): number
	table.clear(starterRestockTokens)
	-- Clear uncollected daytime spawns while preserving player-dropped relics still in their rescue window!
	for _, child in runtimeRelics:GetChildren() do
		if child:GetAttribute("Dropped") ~= true then
			child:Destroy()
		end
	end
	RelicSpawnerService.RefillAllZones()
	return #runtimeRelics:GetChildren()
end

function RelicSpawnerService.Start()
	local world = workspace:WaitForChild("World")
	runtimeRelics = world:WaitForChild("RuntimeRelics") :: Folder
	relicTemplates = RS:WaitForChild("AssetModels"):WaitForChild("Relics") :: Folder

	-- One-time steal per day: spawn initial Day 1 batch now; subsequent refreshes happen ONLY at Nighttime!
	RelicSpawnerService.RestockAllZonesForNewDay()
end

return RelicSpawnerService
