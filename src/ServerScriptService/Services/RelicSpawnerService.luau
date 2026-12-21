--!strict
-- Zone-Weighted Relic Spawner, Starter Relic Manager, Meteor Drops & 3D Relic/Mutation Visual Factory

local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Debris = game:GetService("Debris")

local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local GameConfig = require(RS.Config.GameConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local RelicSpawnerService = {}

local STARTER_PAD_RESTOCK_SECONDS = 10

local runtimeRelics: Folder
local relicTemplates: Folder
local serverLuckMultiplier = 1.0
local serverLuckUntil = 0
local meteorBoostUntil = 0
local starterRestockTokens: {[number]: number} = {}

local function ensureFolders()
	if not runtimeRelics or not runtimeRelics.Parent then
		local world = workspace:FindFirstChild("World")
		if world then
			runtimeRelics = world:FindFirstChild("RuntimeRelics") :: Folder
		end
	end
	if not relicTemplates or not relicTemplates.Parent then
		local assets = RS:FindFirstChild("AssetModels")
		if assets then
			relicTemplates = assets:FindFirstChild("Relics") :: Folder
		end
	end
end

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

local function addMutationParticles(parent: BasePart, name: string, colorA: Color3, colorB: Color3, sizeStart: number, sizeEnd: number, rate: number, speedMin: number, speedMax: number, lifeMin: number, lifeMax: number)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = name
	pe.Color = ColorSequence.new(colorA, colorB)
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, sizeStart), NumberSequenceKeypoint.new(1, sizeEnd)})
	pe.Rate = rate
	pe.Speed = NumberRange.new(speedMin, speedMax)
	pe.Lifetime = NumberRange.new(lifeMin, lifeMax)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = parent
end

-- Build a complete 3D Relic visual Model (shows actual unique cartoon egg/item silhouette right on the map!)
function RelicSpawnerService.BuildRelicVisual(relicId: string, mutations: {string}?, isRustShell: boolean?, includeSkyBeam: boolean?): Model
	ensureFolders()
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
				addMutationParticles(primary, "DarkMatterVFX", Color3.fromRGB(160, 40, 255), Color3.fromRGB(20, 5, 45), 0.7, 0, 18, 1.5, 4, 0.6, 1.1)
			elseif mutId == "Glitch" then
				addMutationParticles(primary, "GlitchVFX", Color3.fromRGB(45, 255, 140), Color3.fromRGB(255, 45, 140), 0.5, 0.1, 24, 3, 7, 0.25, 0.45)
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

				addMutationParticles(primary, "CosmicStarsVFX", Color3.fromRGB(255, 230, 110), Color3.fromRGB(110, 185, 255), 0.55, 0, 22, 2, 5, 0.7, 1.3)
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

local function attachTemporaryCrater(model: Model, groundPos: Vector3)
	-- Non-collidable temporary impact crater attached to the Meteor Egg model so stealing or despawning cleans it up automatically!
	local outer = Instance.new("Part")
	outer.Name = "MeteorCraterOuter"
	outer.Shape = Enum.PartType.Cylinder
	outer.Size = Vector3.new(0.45, 19.0, 19.0)
	outer.CFrame = CFrame.new(groundPos.X, groundPos.Y + 0.12, groundPos.Z) * CFrame.Angles(0, 0, math.rad(90))
	outer.Material = Enum.Material.Basalt
	outer.Color = Color3.fromRGB(36, 28, 48)
	outer.Anchored = true
	outer.CanCollide = false
	outer.CastShadow = false
	outer.Parent = model

	local inner = Instance.new("Part")
	inner.Name = "MeteorCraterGlow"
	inner.Shape = Enum.PartType.Cylinder
	inner.Size = Vector3.new(0.55, 13.0, 13.0)
	inner.CFrame = CFrame.new(groundPos.X, groundPos.Y + 0.14, groundPos.Z) * CFrame.Angles(0, 0, math.rad(90))
	inner.Material = Enum.Material.Neon
	inner.Color = Color3.fromRGB(255, 78, 204)
	inner.Transparency = 0.25
	inner.Anchored = true
	inner.CanCollide = false
	inner.CastShadow = false
	inner.Parent = model

	local coreRing = Instance.new("Part")
	coreRing.Name = "MeteorCraterGold"
	coreRing.Shape = Enum.PartType.Cylinder
	coreRing.Size = Vector3.new(0.62, 7.2, 7.2)
	coreRing.CFrame = CFrame.new(groundPos.X, groundPos.Y + 0.16, groundPos.Z) * CFrame.Angles(0, 0, math.rad(90))
	coreRing.Material = Enum.Material.Neon
	coreRing.Color = Color3.fromRGB(255, 214, 72)
	coreRing.Transparency = 0.15
	coreRing.Anchored = true
	coreRing.CanCollide = false
	coreRing.CastShadow = false
	coreRing.Parent = model

	for i = 1, 4 do
		local ang = (i - 1) * (math.pi * 0.5) + math.rad(28)
		local sx = groundPos.X + math.cos(ang) * 7.8
		local sz = groundPos.Z + math.sin(ang) * 7.8
		local shard = Instance.new("Part")
		shard.Name = "MeteorShard_" .. i
		shard.Size = Vector3.new(2.2, 1.4, 3.2)
		shard.CFrame = CFrame.new(sx, groundPos.Y + 0.55, sz) * CFrame.Angles(math.rad(-26), -ang + math.pi * 0.5, 0)
		shard.Material = Enum.Material.Basalt
		shard.Color = Color3.fromRGB(48, 34, 62)
		shard.Anchored = true
		shard.CanCollide = false
		shard.CastShadow = false
		shard.Parent = model
	end
end

local function attachPickupBillboardAndPrompt(model: Model, def: RelicConfig.RelicDef, mutations: {string}, isStarter: boolean, isRustShell: boolean, isMeteorDrop: boolean?)
	local primary = model.PrimaryPart :: BasePart
	local rarityColor = isMeteorDrop and Color3.fromRGB(255, 92, 224) or (GameConfig.RarityColors[def.Rarity] or Color3.fromRGB(0, 235, 255))

	local bb = Instance.new("BillboardGui")
	bb.Name = "RelicLabel"
	bb.Size = isMeteorDrop and UDim2.new(10.5, 0, 3.2, 0) or UDim2.new(8.5, 0, 2.8, 0)
	bb.StudsOffset = Vector3.new(0, isMeteorDrop and 4.4 or 3.6, 0)
	bb.MaxDistance = isMeteorDrop and 280 or (isStarter and 220 or 140)
	bb.Parent = primary

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = isMeteorDrop and Color3.fromRGB(32, 12, 46) or Color3.fromRGB(10, 14, 28)
	bg.BackgroundTransparency = isMeteorDrop and 0.14 or 0.25
	bg.Parent = bb
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0.22, 0)
	local st = Instance.new("UIStroke", bg)
	st.Color = isMeteorDrop and Color3.fromRGB(255, 212, 72) or rarityColor
	st.Thickness = isMeteorDrop and 2.8 or 2.2

	local t1 = Instance.new("TextLabel")
	t1.Size = UDim2.fromScale(0.96, 0.54)
	t1.Position = UDim2.fromScale(0.02, 0.04)
	t1.BackgroundTransparency = 1
	t1.Font = Enum.Font.GothamBlack
	if isMeteorDrop then
		t1.Text = "★ METEOR EGG: " .. def.Name:upper() .. " [" .. def.Rarity:upper() .. "]"
	elseif isStarter then
		t1.Text = "STARTER: " .. def.Name:upper()
	else
		t1.Text = def.Name .. " [" .. def.Rarity:upper() .. "]"
	end
	t1.TextColor3 = rarityColor
	t1.TextScaled = true
	t1.Parent = bg

	local t2 = Instance.new("TextLabel")
	t2.Size = UDim2.fromScale(0.96, 0.4)
	t2.Position = UDim2.fromScale(0.02, 0.56)
	t2.BackgroundTransparency = 1
	t2.Font = Enum.Font.GothamBold
	local mutText = FormatUtil.FormatMutations(mutations)
	if isMeteorDrop then
		t2.Text = "LIMITED EVENT DROP! GRAB & SCAN NOW!"
	elseif isStarter then
		t2.Text = "GRAB & CARRY TO BASE (+$15/s)"
	elseif isRustShell then
		t2.Text = "Carry to Base -> 3s Scanner for Mutations!"
	else
		t2.Text = string.format("%s %s", def.Rarity, mutText)
	end
	t2.TextColor3 = isMeteorDrop and Color3.fromRGB(255, 224, 96) or Color3.fromRGB(238, 245, 255)
	t2.TextScaled = true
	t2.Parent = bg

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GrabRelicPrompt"
	prompt.ActionText = isMeteorDrop and "Grab Meteor Egg" or "Steal / Grab"
	prompt.ObjectText = def.Name .. " (" .. def.Rarity .. ")"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = isMeteorDrop and 14 or 12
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
	IsMeteorDrop: boolean?,
	BountyAwarded: boolean?,
}?): Model
	local o = opts or {}
	ensureFolders()
	local def: RelicConfig.RelicDef
	local muts: {string}

	if o.ForcedDef then
		def = o.ForcedDef
		muts = o.ForcedMutations or {}
	elseif o.IsStarter then
		def = RelicConfig.ById["r_cyber_egg"] or RelicConfig.Relics[7]
		muts = {"Neon"}
	else
		def, muts = RelicSpawnerService.RollRelicForZone(zone, 1.0, zone == "Meteor" or zone == "MeteorMid")
	end

	local isRust = not o.AlreadyHatched
	local isMeteorDrop = o.IsMeteorDrop == true
	local model = RelicSpawnerService.BuildRelicVisual(def.Id, muts, isRust, not isMeteorDrop)
	model.Name = (isMeteorDrop and "MeteorRelic_" or "WorldRelic_") .. HttpService:GenerateGUID(false):sub(1, 8)
	model:PivotTo(CFrame.new(pos + Vector3.new(0, isMeteorDrop and 2.5 or 2.2, 0)))

	model:SetAttribute("RelicUid", HttpService:GenerateGUID(false))
	model:SetAttribute("RelicId", def.Id)
	model:SetAttribute("Rarity", def.Rarity)
	model:SetAttribute("Zone", zone)
	model:SetAttribute("MutationsCsv", table.concat(muts, ","))
	model:SetAttribute("IsRustShell", isRust)
	model:SetAttribute("IsStarter", o.IsStarter == true)
	model:SetAttribute("InsurancePaid", o.InsurancePaid == true)
	model:SetAttribute("Dropped", o.IsDropped == true)
	model:SetAttribute("IsMeteorDrop", isMeteorDrop)
	model:SetAttribute("BountyAwarded", o.BountyAwarded == true)
	if o.StarterPadIndex then
		model:SetAttribute("StarterPadIndex", o.StarterPadIndex)
	end

	if isMeteorDrop then
		local primary = model.PrimaryPart :: BasePart
		local beam = Instance.new("Part")
		beam.Name = "RarityBeaconBeam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(260, 3.8, 3.8)
		beam.CFrame = primary.CFrame * CFrame.new(0, 130, 0) * CFrame.Angles(0, 0, math.rad(90))
		beam.Color = Color3.fromRGB(255, 80, 210)
		beam.Material = Enum.Material.Neon
		beam.Transparency = 0.45
		beam.Anchored = true
		beam.CanCollide = false
		beam.CastShadow = false
		beam.Parent = model

		attachTemporaryCrater(model, pos)
	end

	attachPickupBillboardAndPrompt(model, def, muts, o.IsStarter == true, isRust, isMeteorDrop)
	model.Parent = runtimeRelics

	if o.DespawnSeconds and o.DespawnSeconds > 0 then
		Debris:AddItem(model, o.DespawnSeconds)
	end

	return model
end

function RelicSpawnerService.SpawnDroppedRelic(pos: Vector3, item: {Uid: string, RelicId: string, Mutations: {string}, IsRustShell: boolean?, Zone: string?, InsurancePaid: boolean?, BountyAwarded: boolean?}): Model
	local def = RelicConfig.ById[item.RelicId] or RelicConfig.Relics[1]
	return RelicSpawnerService.SpawnWorldRelic(item.Zone or "Zone1", pos, {
		ForcedDef = def,
		ForcedMutations = item.Mutations,
		AlreadyHatched = not item.IsRustShell,
		DespawnSeconds = 45,
		InsurancePaid = item.InsurancePaid,
		IsDropped = true,
		BountyAwarded = item.BountyAwarded,
	})
end

local ZONE_DISPLAY_LABELS: {[string]: string} = {
	Zone2 = "Canyon",
	Zone3 = "Sky Bridges",
	Zone4 = "Sunken Temple",
	Zone5 = "Void Rift",
	Zone6 = "Vault",
}

local Z3_UPDRAFTS: {Vector3} = {
	Vector3.new(0, -27, -1070),
	Vector3.new(0, -27, -1450),
	Vector3.new(-74, -27, -1180),
	Vector3.new(74, -27, -1180),
	Vector3.new(-74, -27, -1340),
	Vector3.new(74, -27, -1340),
}

local Z3_LANDMARKS: {Vector3} = {
	-- 4 Waterfall Pools
	Vector3.new(-192, -27.5, -1110),
	Vector3.new(192, -27.5, -1110),
	Vector3.new(-192, -27.5, -1390),
	Vector3.new(192, -27.5, -1390),
	-- 2 Ruined Arches
	Vector3.new(0, -27.2, -1052),
	Vector3.new(0, -27.2, -1468),
}

local Z4_LANDMARKS: {Vector3} = {
	Vector3.new(0, 2.0, -1844),
}

local Z5_UPDRAFTS: {Vector3} = {
	Vector3.new(-90, -30, -2315),
	Vector3.new(90, -30, -2315),
	Vector3.new(-92, -30, -2495),
	Vector3.new(92, -30, -2495),
	Vector3.new(-245, -30, -2510),
	Vector3.new(245, -30, -2510),
	Vector3.new(-92, -30, -2745),
	Vector3.new(92, -30, -2745),
}

local Z5_ABYSS_LANDMARKS: {Vector3} = {
	Vector3.new(-95, -31.0, -2385),
	Vector3.new(95, -31.0, -2385),
	Vector3.new(-95, -31.0, -2565),
	Vector3.new(95, -31.0, -2565),
}

local Z6_PAVILIONS: {Vector3} = {
	Vector3.new(-148, 22.2, -3062),
	Vector3.new(-148, 22.2, -3178),
	Vector3.new(148, 22.2, -3062),
	Vector3.new(148, 22.2, -3178),
}

local function isAwayFromPoints(pt: Vector3, avoid: {Vector3}, minDist: number): boolean
	for _, a in avoid do
		local dx = pt.X - a.X
		local dz = pt.Z - a.Z
		if (dx * dx + dz * dz) < (minDist * minDist) then
			return false
		end
	end
	return true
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

local function randomPointForZone(zone: string, meteorMode: boolean?): Vector3
	if zone == "Zone1" then
		for _ = 1, 6 do
			local pt = Vector3.new(math.random(-280, 280), 0.5, math.random(-360, -52))
			if isClearGroundPoint(pt) then return pt end
		end
		return Vector3.new(math.random(-40, 40), 0.5, math.random(-350, -60))
	elseif zone == "Zone2" then
		for _ = 1, 6 do
			local pt = Vector3.new(math.random(-250, 250), 0.2, math.random(-920, -420))
			if isClearGroundPoint(pt) then return pt end
		end
		return Vector3.new(math.random(-50, 50), 0.2, math.random(-860, -460))
	elseif zone == "Zone3" then
		-- Redesigned Zone 3: 50% high bridges/hub (75% for meteors), 50% Sunken Riverbed (25% for meteors)
		local highRoll = meteorMode and (math.random() < 0.75) or (math.random() < 0.50)
		if highRoll then
			for _ = 1, 8 do
				local pt: Vector3
				if math.random() < 0.62 then
					local bx = (math.random() < 0.5) and -110 or 110
					pt = Vector3.new(bx + math.random(-10, 10), 14.0, math.random(-1490, -1030))
				elseif math.random() < 0.6 then
					local ang = math.random() * math.pi * 2
					local rad = math.random(14, 34)
					pt = Vector3.new(math.cos(ang) * rad, 14.0, -1260 + math.sin(ang) * rad)
				else
					pt = Vector3.new(math.random(-82, 82), 14.0, -1260 + math.random(-9, 9))
				end
				if isAwayFromPoints(pt, {Vector3.new(0, 14.0, -1260)}, 13) and isClearGroundPoint(pt) then
					return pt
				end
			end
			return Vector3.new(-110, 14.0, -1180)
		else
			for _ = 1, 12 do
				local pt: Vector3
				if math.random() < 0.52 then
					-- Causeway & Ruined Arches
					pt = Vector3.new(math.random(-46, 46), -27.2, math.random(-1470, -1045))
				else
					-- Outer Sandbars & Crystal Shoals
					local side = (math.random() < 0.5) and -1 or 1
					pt = Vector3.new(side * math.random(62, 202), -27.8, math.random(-1465, -1055))
				end
				if isAwayFromPoints(pt, {Vector3.new(0, -27.2, -1260)}, 34)
					and isAwayFromPoints(pt, Z3_UPDRAFTS, 18)
					and isClearGroundPoint(pt) then
					return pt
				end
			end
			return Vector3.new(-16, -27.2, -1150)
		end
	elseif zone == "Zone4" then
		-- Brand-new solid Sunken Crystal Temple (Z=-1560..-2160, ground Y=0.0, central Dais TopY=2.0)
		for _ = 1, 8 do
			local x = math.random(-225, 225)
			local z = math.random(-2110, -1610)
			local distCenter = math.sqrt(x * x + (z + 1860) * (z + 1860))
			local y = distCenter <= 44 and 2.0 or 0.0
			local pt = Vector3.new(x, y, z)
			if isClearGroundPoint(pt) then return pt end
		end
		return Vector3.new(0, 0.0, -1680)
	elseif zone == "Zone5" then
		-- Zone 5 Void Rift: 7 Floating Amethyst Islands (Y=10.0), bridges (Y=10.0) & lower Abyss Rift Floor (Y=-31.0)
		local islands = {
			Vector3.new(0, 10.0, -2285), Vector3.new(-165, 10.0, -2410), Vector3.new(165, 10.0, -2410),
			Vector3.new(0, 10.0, -2470), Vector3.new(-155, 10.0, -2615), Vector3.new(155, 10.0, -2615),
			Vector3.new(0, 10.0, -2715),
		}
		if meteorMode then
			local c = islands[math.random(1, #islands)]
			local ang = math.random() * math.pi * 2
			local rad = math.random(14, 42)
			return Vector3.new(c.X + math.cos(ang) * rad, 10.0, c.Z + math.sin(ang) * rad)
		end
		local r = math.random()
		if r < 0.62 then
			for _ = 1, 6 do
				local c = islands[math.random(1, #islands)]
				local ang = math.random() * math.pi * 2
				local rad = math.random(14, 42)
				local pt = Vector3.new(c.X + math.cos(ang) * rad, 10.0, c.Z + math.sin(ang) * rad)
				if isClearGroundPoint(pt) then return pt end
			end
			return Vector3.new(0, 10.0, -2470)
		elseif r < 0.75 then
			-- Connecting bridges & new West/East Wing Entry Bridges
			local bRoll = math.random(1, 3)
			if bRoll == 1 then
				return Vector3.new(-165 + math.random(-8, 8), 10.0, math.random(-2340, -2240))
			elseif bRoll == 2 then
				return Vector3.new(165 + math.random(-8, 8), 10.0, math.random(-2340, -2240))
			else
				return Vector3.new(math.random(-9, 9), 10.0, math.random(-2680, -2320))
			end
		else
			-- Lower Abyss Rift Floor (Y=-31.0)
			for _ = 1, 10 do
				local pt = Vector3.new(math.random(-240, 240), -31.0, math.random(-2730, -2295))
				if isAwayFromPoints(pt, Z5_UPDRAFTS, 22) and isClearGroundPoint(pt) then
					return pt
				end
			end
			return Vector3.new(-135, -31.0, -2440)
		end
	else
		-- Zone 6 Singularity Vault Sanctuary Deck (-2780..-3400, Center Z=-3120, top Y=22.0)
		for _ = 1, 6 do
			local ang = math.random() * math.pi * 2
			local rad = math.random(76, 175)
			local pt = Vector3.new(math.cos(ang) * rad, 22.0, -3120 + math.sin(ang) * rad)
			if isClearGroundPoint(pt) then return pt end
		end
		return Vector3.new(0, 22.0, -2965)
	end
end

function RelicSpawnerService.SpawnMeteorDrops(onStrike: ((Vector3) -> ())?): (number, {string})
	ensureFolders()
	local deepZone = (math.random() < 0.5) and "Zone5" or "Zone6"
	local targetZones = {"Zone2", "Zone3", "Zone4", deepZone}
	local labels: {string} = {}
	for i, z in targetZones do
		table.insert(labels, ZONE_DISPLAY_LABELS[z] or z)
		local pos = randomPointForZone(z, true)
		local poolZone = (z == "Zone5" or z == "Zone6") and "Meteor" or "MeteorMid"
		local def, muts = RelicSpawnerService.RollRelicForZone(poolZone, 1.8, true)
		local delaySec = (i - 1) * 0.7
		task.delay(delaySec, function()
			if not runtimeRelics or not runtimeRelics.Parent then return end
			if onStrike then
				onStrike(pos)
			end
			task.delay(1.75, function()
				if not runtimeRelics or not runtimeRelics.Parent then return end
				RelicSpawnerService.SpawnWorldRelic("Meteor", pos, {
					ForcedDef = def,
					ForcedMutations = muts,
					AlreadyHatched = false,
					DespawnSeconds = 120,
					IsMeteorDrop = true,
				})
			end)
		end)
	end
	return #targetZones, labels
end

local ZONE_CAPS: {[string]: number} = {
	Zone1 = 26,
	Zone2 = 30,
	Zone3 = 28,
	Zone4 = 22,
	Zone5 = 24,
	Zone6 = 22,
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
	ensureFolders()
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

	local function hasRelicNear(target: Vector3, maxDist: number): boolean
		for _, child in runtimeRelics:GetChildren() do
			if child:GetAttribute("Dropped") ~= true and child:IsA("Model") then
				local p = child:GetPivot().Position
				if (p - target).Magnitude <= maxDist then
					return true
				end
			end
		end
		return false
	end

	local function ensureLandmark(zone: string, pos: Vector3, luckBoost: number)
		local folderName = GameConfig.ZoneFolderById[zone]
		if not world or not folderName or not world:FindFirstChild(folderName) then return end
		if not hasRelicNear(pos, 10) then
			local def, muts = RelicSpawnerService.RollRelicForZone(zone, luckBoost, false)
			RelicSpawnerService.SpawnWorldRelic(zone, pos, {
				ForcedDef = def,
				ForcedMutations = muts,
			})
			counts[zone] += 1
		end
	end

	-- 1) Guaranteed Landmark Spawns FIRST so caps are respected cleanly!
	for _, pos in Z3_LANDMARKS do
		ensureLandmark("Zone3", pos, 1.35)
	end
	for _, pos in Z4_LANDMARKS do
		ensureLandmark("Zone4", pos, 1.6)
	end
	for _, pos in Z5_ABYSS_LANDMARKS do
		ensureLandmark("Zone5", pos, 1.35)
	end
	ensureLandmark("Zone6", Vector3.new(0, 28.5, -3098), 2.5)
	for _, side in {-1, 1} do
		ensureLandmark("Zone6", Vector3.new(side * 108, 30.8, -3132), 1.5)
	end
	for _, pos in Z6_PAVILIONS do
		ensureLandmark("Zone6", pos, 1.4)
	end

	-- 2) Top up remaining zone slots with weighted random spawns
	for zone, cap in ZONE_CAPS do
		local folderName = GameConfig.ZoneFolderById[zone]
		if not world or not folderName or not world:FindFirstChild(folderName) then
			continue
		end
		while counts[zone] < cap do
			RelicSpawnerService.SpawnWorldRelic(zone, randomPointForZone(zone, false))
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

function RelicSpawnerService.EnsureWhiteboxSafeRelics()
	ensureFolders()
	if not runtimeRelics then return end
	local world = workspace:FindFirstChild("World")
	if not world or not world:FindFirstChild("TsunamiWhiteboxPrototype") then return end

	for _, spot in TsunamiConfig.SafeSideSpots do
		local found = false
		for _, child in runtimeRelics:GetChildren() do
			if child:GetAttribute("IsWhiteboxRelic") == true
				and child:GetAttribute("WhiteboxSegment") == 0
				and child:GetAttribute("Dropped") ~= true
				and child:IsA("Model")
			then
				local p = child:GetPivot().Position
				if (Vector3.new(p.X - spot.X, 0, p.Z - spot.Z)).Magnitude < 8 then
					found = true
					break
				end
			end
		end
		if not found then
			local def, muts = RelicSpawnerService.RollRelicForZone("Zone1", 1.0, false)
			local m = RelicSpawnerService.SpawnWorldRelic("Zone1", spot, {
				ForcedDef = def,
				ForcedMutations = muts,
			})
			m:SetAttribute("IsWhiteboxRelic", true)
			m:SetAttribute("WhiteboxSegment", 0)
			m:SetAttribute("WaveType", "Safe")
		end
	end
end

function RelicSpawnerService.DealWhiteboxSegment(segIndex: number, waveType: string, onMeteorStrike: ((Vector3) -> ())?): number
	ensureFolders()
	if not runtimeRelics then return 0 end
	local seg = TsunamiConfig.Segments[segIndex]
	if not seg then return 0 end

	-- 1. Sweep uncollected non-dropped relics belonging to this segment
	for _, child in runtimeRelics:GetChildren() do
		if child:GetAttribute("IsWhiteboxRelic") == true
			and child:GetAttribute("WhiteboxSegment") == segIndex
			and child:GetAttribute("Dropped") ~= true
		then
			child:Destroy()
		end
	end

	-- 2. Choose zone & luck for wave tier
	local poolZone = seg.AquaZone
	local luck = seg.AquaLuck
	local highMut = false
	if waveType == "Void" then
		poolZone = seg.VoidZone
		luck = seg.VoidLuck
	elseif waveType == "Gold" then
		poolZone = seg.GoldZone
		luck = seg.GoldLuck
		highMut = true
	end

	local placed: {Vector3} = {}
	local minX = TsunamiConfig.Track.CenterX - TsunamiConfig.Track.HalfWidth + 10
	local maxX = TsunamiConfig.Track.CenterX + TsunamiConfig.Track.HalfWidth - 10
	local minZ = math.min(seg.MinZ, seg.MaxZ)
	local maxZ = math.max(seg.MinZ, seg.MaxZ)

	local function pickClearSpot(margin: number): Vector3
		for _ = 1, 24 do
			local pt = Vector3.new(math.random(minX, maxX), seg.FloorY, math.random(minZ, maxZ))
			if not TsunamiConfig.IsNearAnyShelterFootprint(pt, margin) and isAwayFromPoints(pt, placed, 12) then
				return pt
			end
		end
		local fallbackX = (math.random() < 0.5) and (TsunamiConfig.Track.CenterX - 42) or (TsunamiConfig.Track.CenterX + 42)
		return Vector3.new(fallbackX, seg.FloorY, math.floor((minZ + maxZ) * 0.5))
	end

	local spawned = 0
	for _ = 1, seg.Count do
		local pt = pickClearSpot(6)
		table.insert(placed, pt)
		local def, muts = RelicSpawnerService.RollRelicForZone(poolZone, luck, highMut)
		local m = RelicSpawnerService.SpawnWorldRelic(poolZone, pt, {
			ForcedDef = def,
			ForcedMutations = muts,
		})
		m:SetAttribute("IsWhiteboxRelic", true)
		m:SetAttribute("WhiteboxSegment", segIndex)
		m:SetAttribute("WaveType", waveType)
		spawned += 1
	end

	-- 3. Gold Meteor Wave: spawn 1 bonus Meteor Egg on Meteor segments
	if waveType == "Gold" and seg.GoldMeteorPool then
		local mPos = pickClearSpot(7)
		table.insert(placed, mPos)
		local mDef, mMuts = RelicSpawnerService.RollRelicForZone(seg.GoldMeteorPool, 2.0, true)
		if onMeteorStrike then
			onMeteorStrike(mPos)
		end
		local m = RelicSpawnerService.SpawnWorldRelic("Meteor", mPos, {
			ForcedDef = mDef,
			ForcedMutations = mMuts,
			AlreadyHatched = false,
			DespawnSeconds = 90,
			IsMeteorDrop = true,
		})
		m:SetAttribute("IsWhiteboxRelic", true)
		m:SetAttribute("WhiteboxSegment", segIndex)
		m:SetAttribute("WaveType", "Gold")
		spawned += 1
	end

	return spawned
end

function RelicSpawnerService.InitWhiteboxPrototype()
	ensureFolders()
	local world = workspace:FindFirstChild("World")
	if not world or not world:FindFirstChild("TsunamiWhiteboxPrototype") then
		return
	end
	RelicSpawnerService.EnsureWhiteboxSafeRelics()
	for segIndex = 1, #TsunamiConfig.Segments do
		RelicSpawnerService.DealWhiteboxSegment(segIndex, "Aqua", nil)
	end
end

function RelicSpawnerService.Start()
	local world = workspace:WaitForChild("World")
	runtimeRelics = world:WaitForChild("RuntimeRelics") :: Folder
	relicTemplates = RS:WaitForChild("AssetModels"):WaitForChild("Relics") :: Folder

	-- One-time steal per day: spawn initial Day 1 batch now; subsequent refreshes happen ONLY at Nighttime!
	RelicSpawnerService.RestockAllZonesForNewDay()
	RelicSpawnerService.InitWhiteboxPrototype()
end

return RelicSpawnerService
