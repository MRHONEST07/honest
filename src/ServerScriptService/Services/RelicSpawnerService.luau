--!strict
-- Zone-Weighted Relic Spawner, Starter Relic Manager, Meteor Drops & 3D Relic/Mutation Visual Factory

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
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
local spawnRng = Random.new()
local sharedOverlapParams = OverlapParams.new()
sharedOverlapParams.FilterType = Enum.RaycastFilterType.Exclude
local sharedRayParams = RaycastParams.new()
sharedRayParams.FilterType = Enum.RaycastFilterType.Exclude
local serverLuckMultiplier = 1.0
local serverLuckUntil = 0
local meteorBoostUntil = 0
local smugglerBoostUntil = 0
local smugglerLuckProvider: (() -> number)? = nil
local restockEpoch = 0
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
	local now = workspace:GetServerTimeNow()
	if now < serverLuckUntil then
		serverLuckMultiplier = math.max(serverLuckMultiplier, math.max(1, mult))
		serverLuckUntil = math.max(serverLuckUntil, now + durationSec)
	else
		serverLuckMultiplier = math.max(1, mult)
		serverLuckUntil = now + durationSec
	end
end

function RelicSpawnerService.GetServerLuckMultiplier(): number
	if workspace:GetServerTimeNow() < serverLuckUntil then
		return serverLuckMultiplier
	end
	return 1.0
end

function RelicSpawnerService.SetMeteorBoost(enabled: boolean, durationSec: number?)
	if enabled then
		local dur = durationSec or TsunamiConfig.Track.GoldScanBoostSeconds
		meteorBoostUntil = math.max(meteorBoostUntil, workspace:GetServerTimeNow() + dur)
	else
		meteorBoostUntil = 0
	end
end

function RelicSpawnerService.IsMeteorBoostActive(): boolean
	return workspace:GetServerTimeNow() < meteorBoostUntil
end

function RelicSpawnerService.GetMeteorBoostEndsAt(): number
	return meteorBoostUntil
end

function RelicSpawnerService.SetSmugglerBoost(enabled: boolean, durationSec: number?)
	if game.PrivateServerId ~= "" then
		smugglerBoostUntil = 0
		return
	end
	if enabled then
		local dur = durationSec or GameConfig.SmugglerEvent.DurationSeconds
		smugglerBoostUntil = math.max(smugglerBoostUntil, workspace:GetServerTimeNow() + dur)
	else
		smugglerBoostUntil = 0
	end
end

function RelicSpawnerService.SetSmugglerLuckProvider(fn: () -> number)
	smugglerLuckProvider = fn
end

function RelicSpawnerService.IsSmugglerBoostActive(): boolean
	if game.PrivateServerId ~= "" then
		return false
	end
	if smugglerLuckProvider then
		return smugglerLuckProvider() > 1.0
	end
	return workspace:GetServerTimeNow() < smugglerBoostUntil
end

function RelicSpawnerService.GetSmugglerLuckMultiplier(): number
	if game.PrivateServerId ~= "" then
		return 1.0
	end
	if smugglerLuckProvider then
		return smugglerLuckProvider()
	end
	if workspace:GetServerTimeNow() < smugglerBoostUntil then
		return GameConfig.SmugglerEvent.LuckMultiplier
	end
	return 1.0
end

local function pickWeightedRarity(zone: string, luck: number): string
	local weights = RelicConfig.ZoneRarityWeights[zone] or RelicConfig.ZoneRarityWeights.Zone1
	local adjusted: {[string]: number} = {}
	local total = 0
	local lastValidRarity: string? = nil
	for _, rarity in GameConfig.RarityOrder do
		local w = weights[rarity]
		if w and w > 0 then
			local rank = GameConfig.RarityRank[rarity] or 1
			local boost = rank >= 3 and (1 + (luck - 1) * (rank - 1) * 0.35) or 1
			local aw = w * boost
			adjusted[rarity] = aw
			total += aw
			lastValidRarity = rarity
		end
	end
	if total <= 0 then
		return lastValidRarity or "Common"
	end
	local roll = spawnRng:NextNumber() * total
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
	return lastValidRarity or "Common"
end

function RelicSpawnerService.RollRelicForZone(zone: string, luckMultiplier: number, guaranteedHighMut: boolean?): (RelicConfig.RelicDef, {string})
	local totalLuck = math.max(1, luckMultiplier)
		* RelicSpawnerService.GetServerLuckMultiplier()
		* RelicSpawnerService.GetSmugglerLuckMultiplier()
	local rarity = pickWeightedRarity(zone, totalLuck)
	local def: RelicConfig.RelicDef? = nil
	local exclusiveByRarity = RelicConfig.ZoneExclusiveRelics and RelicConfig.ZoneExclusiveRelics[zone]
	local exclusiveIds = exclusiveByRarity and exclusiveByRarity[rarity]
	if exclusiveIds and #exclusiveIds > 0 and spawnRng:NextNumber() < 0.80 then
		local pickedId = exclusiveIds[spawnRng:NextInteger(1, #exclusiveIds)]
		def = RelicConfig.ById[pickedId]
	end
	if not def then
		local pool = RelicConfig.ByRarity[rarity]
		if not pool or #pool == 0 then
			pool = RelicConfig.ByRarity.Common
		end
		def = pool[spawnRng:NextInteger(1, #pool)]
	end
	local muts = MutationConfig.RollMutations(zone, totalLuck, guaranteedHighMut, RelicSpawnerService.IsMeteorBoostActive())
	return def :: RelicConfig.RelicDef, muts
end

local PARTICLE_ORB_TEX = "rbxassetid://243098098"
local PARTICLE_STAR_TEX = "rbxassetid://241685484"

local function addMutationParticles(parent: BasePart, name: string, colorA: Color3, colorB: Color3, sizeStart: number, sizeEnd: number, rate: number, speedMin: number, speedMax: number, lifeMin: number, lifeMax: number, textureId: string?, emitDir: Enum.NormalId?)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = name
	pe.Texture = textureId or PARTICLE_ORB_TEX
	pe.Color = ColorSequence.new(colorA, colorB)
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, sizeStart), NumberSequenceKeypoint.new(0.65, sizeStart * 0.55 + sizeEnd * 0.45), NumberSequenceKeypoint.new(1, sizeEnd)})
	pe.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(0.75, 0.45), NumberSequenceKeypoint.new(1, 1)})
	pe.LightEmission = 0.92
	pe.Rate = rate
	pe.Speed = NumberRange.new(speedMin, speedMax)
	pe.Lifetime = NumberRange.new(lifeMin, lifeMax)
	pe.SpreadAngle = emitDir and Vector2.new(32, 32) or Vector2.new(180, 180)
	if emitDir then
		pe.EmissionDirection = emitDir
	end
	pe.Parent = parent
end

local function addHollowOrbitalRing(parent: BasePart, name: string, radius: number, thickness: number, colorA: Color3, colorB: Color3, tiltXDeg: number, tiltYDeg: number, yOffset: number, trans: number)
	local rot = CFrame.Angles(math.rad(tiltXDeg), math.rad(tiltYDeg), 0)
	local pA = Vector3.new(0, yOffset, 0) + (rot * Vector3.new(-radius, 0, 0))
	local pB = Vector3.new(0, yOffset, 0) + (rot * Vector3.new(radius, 0, 0))
	local axisRight = rot * Vector3.new(0, 0, 1)
	local axisUp = rot * Vector3.new(0, 1, 0)

	local att0 = Instance.new("Attachment")
	att0.Name = name .. "_A0"
	att0.Position = pA
	att0.Axis = axisRight
	att0.SecondaryAxis = axisUp
	att0.Parent = parent

	local att1 = Instance.new("Attachment")
	att1.Name = name .. "_A1"
	att1.Position = pB
	att1.Axis = axisRight
	att1.SecondaryAxis = axisUp
	att1.Parent = parent

	local curve = radius * 1.3333
	for side = 1, 2 do
		local b = Instance.new("Beam")
		b.Name = name .. "_Arc" .. side
		b.Attachment0 = att0
		b.Attachment1 = att1
		b.Color = ColorSequence.new(colorA, colorB)
		b.Width0 = thickness
		b.Width1 = thickness
		b.CurveSize0 = (side == 1) and curve or -curve
		b.CurveSize1 = (side == 1) and -curve or curve
		b.Segments = 16
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Transparency = NumberSequence.new(trans)
		b.Parent = parent
	end
end

local function addSkyBeaconBeam(parent: BasePart, height: number, width: number, color: Color3, baseTrans: number, startY: number)
	local att0 = Instance.new("Attachment")
	att0.Name = "SkyBeacon_A0"
	att0.Position = Vector3.new(0, startY, 0)
	att0.Parent = parent

	local att1 = Instance.new("Attachment")
	att1.Name = "SkyBeacon_A1"
	att1.Position = Vector3.new(0, startY + height, 0)
	att1.Parent = parent

	local b = Instance.new("Beam")
	b.Name = "RarityBeaconBeam"
	b.Attachment0 = att0
	b.Attachment1 = att1
	b.Color = ColorSequence.new(color, Color3.new(1, 1, 1):Lerp(color, 0.45))
	b.Width0 = width
	b.Width1 = width * 0.45
	b.Segments = 4
	b.FaceCamera = true
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, baseTrans),
		NumberSequenceKeypoint.new(0.45, math.min(0.92, baseTrans + 0.2)),
		NumberSequenceKeypoint.new(1, 1),
	})
	b.Parent = parent
end

-- Build a complete 3D Relic visual Model (bespoke 3D PBR mesh + hollow orbital Quality VFX + 5 Mutation VFX)
function RelicSpawnerService.BuildRelicVisual(relicId: string, mutations: {string}?, isRustShell: boolean?, includeSkyBeam: boolean?): Model
	ensureFolders()
	local def = RelicConfig.ById[relicId] or RelicConfig.Relics[1]
	local rarityColor = GameConfig.RarityColors[def.Rarity] or Color3.fromRGB(62, 188, 255)
	local rank = GameConfig.RarityRank[def.Rarity] or 1
	local template = relicTemplates and (relicTemplates:FindFirstChild(def.ModelKey) or relicTemplates:FindFirstChild("CyberEgg"))
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
	else
		warn("[RelicSpawnerService] Missing template for ModelKey: " .. tostring(def.ModelKey))
		model = Instance.new("Model")
		local fallback = Instance.new("Part")
		fallback.Name = "Body"
		fallback.Shape = Enum.PartType.Ball
		fallback.Size = Vector3.new(2.8, 3.4, 2.8)
		fallback.Color = def.Color
		fallback.Material = Enum.Material.Metal
		fallback.MaterialVariant = "BrushedSciFiArmorMetal"
		fallback.Anchored = true
		fallback.CanCollide = false
		fallback.CanTouch = false
		fallback.CanQuery = true
		fallback.CastShadow = false
		fallback.Parent = model
		model.PrimaryPart = fallback
	end
	model.Name = def.Name

	-- Assign PrimaryPart BEFORE ScaleTo so scaling pivots reliably
	local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	if not primary then
		local fallback = Instance.new("Part")
		fallback.Name = "Body"
		fallback.Shape = Enum.PartType.Ball
		fallback.Size = Vector3.new(2.8, 3.4, 2.8)
		fallback.Color = def.Color
		fallback.Material = Enum.Material.Metal
		fallback.MaterialVariant = "BrushedSciFiArmorMetal"
		fallback.Anchored = true
		fallback.CanCollide = false
		fallback.CanTouch = false
		fallback.CanQuery = true
		fallback.CastShadow = false
		fallback.Parent = model
		primary = fallback
	end
	model.PrimaryPart = primary :: BasePart

	local scale = isRustShell and 1.0 or MutationConfig.ComputeScale(mutations)
	if scale ~= 1.0 then
		pcall(function() model:ScaleTo(scale) end)
	end

	-- Preserve 3D PBR Mesh textures & materials; keep CanQuery=true for reliable ProximityPrompt pickup
	local meshTintStrength = isRustShell and 0.14 or (rank >= 5 and 0.32 or 0.24)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = true
			d.CastShadow = false
			if d:IsA("MeshPart") or d:GetAttribute("IsRemodeledMesh") == true then
				d.Color = Color3.new(1, 1, 1):Lerp(def.Color, meshTintStrength)
			else
				if d.MaterialVariant == "" and d.Material ~= Enum.Material.Neon and d.Material ~= Enum.Material.Glass and d.Material ~= Enum.Material.ForceField then
					d.Material = Enum.Material.Metal
					d.MaterialVariant = "BrushedSciFiArmorMetal"
				end
				if d:GetAttribute("TintRole") == "Accent" then
					d.Color = def.Color
				end
			end
		end
	end

	local prim = primary :: BasePart

	-- Compute actual bounding radius so hollow rings sit cleanly OUTSIDE the 3D sculpture without ever blocking it
	local _, bbSize = model:GetBoundingBox()
	local horizR = math.max(bbSize.X, bbSize.Z) * 0.5
	local halfH = bbSize.Y * 0.5
	local baseY = -halfH - 0.12
	local baseR = math.clamp(horizR + 0.55, 1.5, 2.8)
	local orbitR = math.clamp(horizR + 0.72, 1.8, 3.0)

	-- 6-Tier Rarity Quality VFX Ladder using TRUE HOLLOW BEAM RINGS (never solid neon discs blocking the 3D mesh!)
	if isRustShell then
		addHollowOrbitalRing(prim, "QualityBaseRing", baseR, 0.10, rarityColor, rarityColor, 0, 0, baseY, 0.42)
		if rank >= 3 then
			addMutationParticles(prim, "RarityAuraVFX", rarityColor, Color3.fromRGB(255, 255, 255), 0.18 * scale, 0, math.min(9, 2 + rank * 1.2), 0.8, 2.0, 0.5, 0.9, PARTICLE_ORB_TEX, Enum.NormalId.Top)
		end
	else
		if rank == 1 then
			addHollowOrbitalRing(prim, "QualityBaseRing", baseR, 0.08, rarityColor, rarityColor, 0, 0, baseY, 0.50)
		elseif rank == 2 then
			addHollowOrbitalRing(prim, "QualityBaseRing", baseR, 0.10, rarityColor, Color3.fromRGB(210, 248, 255), 0, 0, baseY, 0.32)
			addMutationParticles(prim, "RarityAuraVFX", rarityColor, Color3.fromRGB(220, 250, 255), 0.18 * scale, 0, 5, 0.9, 2.0, 0.5, 0.9, PARTICLE_ORB_TEX, Enum.NormalId.Top)
		elseif rank == 3 then
			addHollowOrbitalRing(prim, "QualityBaseRing", baseR, 0.11, rarityColor, Color3.fromRGB(255, 195, 255), 0, 0, baseY, 0.24)
			addHollowOrbitalRing(prim, "QualityHaloA", orbitR, 0.09, rarityColor, Color3.fromRGB(255, 180, 255), 18, 0, 0, 0.34)
			addMutationParticles(prim, "RarityAuraVFX", rarityColor, Color3.fromRGB(255, 190, 255), 0.22 * scale, 0, 8, 1.1, 2.4, 0.5, 0.95, PARTICLE_STAR_TEX, Enum.NormalId.Top)
		elseif rank == 4 then
			local goldAccent = Color3.fromRGB(255, 224, 92)
			addHollowOrbitalRing(prim, "QualityBaseRing", baseR, 0.12, rarityColor, goldAccent, 0, 0, baseY, 0.20)
			addHollowOrbitalRing(prim, "QualityHaloA", orbitR, 0.11, goldAccent, rarityColor, 22, 0, 0, 0.26)
			addMutationParticles(prim, "RarityAuraVFX", goldAccent, rarityColor, 0.26 * scale, 0, 11, 1.3, 3.0, 0.55, 1.05, PARTICLE_STAR_TEX, Enum.NormalId.Top)
		elseif rank == 5 then
			local hotAccent = Color3.fromRGB(255, 196, 120)
			addHollowOrbitalRing(prim, "QualityBaseRing", baseR, 0.13, rarityColor, hotAccent, 0, 0, baseY, 0.18)
			addHollowOrbitalRing(prim, "QualityHaloA", orbitR, 0.12, rarityColor, hotAccent, 24, 0, 0, 0.24)
			addHollowOrbitalRing(prim, "QualityHaloB", orbitR * 0.96, 0.10, hotAccent, rarityColor, -24, 50, 0, 0.30)
			addMutationParticles(prim, "RarityAuraVFX", rarityColor, hotAccent, 0.30 * scale, 0, 14, 1.5, 3.4, 0.60, 1.15, PARTICLE_ORB_TEX, Enum.NormalId.Top)
			addMutationParticles(prim, "RaritySparkVFX", Color3.fromRGB(255, 255, 255), rarityColor, 0.24 * scale, 0, 6, 1.6, 3.8, 0.45, 0.85, PARTICLE_STAR_TEX)
		else
			local sovereignGold = Color3.fromRGB(255, 232, 118)
			local sovereignCyan = Color3.fromRGB(95, 250, 255)
			addHollowOrbitalRing(prim, "QualityBaseRing", baseR, 0.14, rarityColor, sovereignGold, 0, 0, baseY, 0.14)
			addHollowOrbitalRing(prim, "QualityHaloA", orbitR, 0.12, sovereignGold, rarityColor, 26, 0, 0, 0.20)
			addHollowOrbitalRing(prim, "QualityHaloB", orbitR * 0.96, 0.11, sovereignCyan, rarityColor, -26, 60, 0, 0.24)
			addMutationParticles(prim, "RarityAuraVFX", rarityColor, sovereignGold, 0.32 * scale, 0, 16, 1.7, 3.8, 0.65, 1.2, PARTICLE_ORB_TEX, Enum.NormalId.Top)
			addMutationParticles(prim, "RaritySparkVFX", Color3.fromRGB(255, 255, 255), sovereignCyan, 0.26 * scale, 0, 8, 1.8, 4.2, 0.50, 0.95, PARTICLE_STAR_TEX)
		end
	end

	-- Apply stackable Mutation VFX (sleek hollow Beam rings + compact crisp particles — never solid slabs!)
	if not isRustShell and mutations then
		for _, mutId in mutations do
			if mutId == "Neon" then
				addHollowOrbitalRing(prim, "NeonGlowRing", orbitR * 1.05, 0.10, Color3.fromRGB(0, 245, 255), Color3.fromRGB(255, 80, 220), 0, 0, 0, 0.22)
				addMutationParticles(prim, "NeonVFX", Color3.fromRGB(0, 245, 255), Color3.fromRGB(255, 80, 220), 0.24 * scale, 0, 8, 1.0, 2.4, 0.35, 0.65, PARTICLE_ORB_TEX)
			elseif mutId == "DarkMatter" then
				addHollowOrbitalRing(prim, "DarkMatterRing", orbitR * 1.08, 0.12, Color3.fromRGB(160, 45, 255), Color3.fromRGB(45, 10, 95), -16, 25, 0, 0.26)
				addMutationParticles(prim, "DarkMatterVFX", Color3.fromRGB(175, 50, 255), Color3.fromRGB(25, 8, 60), 0.40 * scale, 0, 12, 1.2, 3.2, 0.55, 1.0, PARTICLE_ORB_TEX)
			elseif mutId == "Glitch" then
				addHollowOrbitalRing(prim, "GlitchPhaseRing", orbitR * 1.06, 0.09, Color3.fromRGB(50, 255, 145), Color3.fromRGB(255, 45, 140), 32, 15, 0, 0.22)
				addMutationParticles(prim, "GlitchVFX", Color3.fromRGB(45, 255, 140), Color3.fromRGB(255, 45, 140), 0.28 * scale, 0.04, 14, 2.2, 5.0, 0.25, 0.45, PARTICLE_STAR_TEX)
			elseif mutId == "Cosmic" then
				addHollowOrbitalRing(prim, "CosmicHalo", orbitR * 1.12, 0.12, Color3.fromRGB(255, 224, 92), Color3.fromRGB(105, 195, 255), 18, -30, 0, 0.18)
				addMutationParticles(prim, "CosmicStarsVFX", Color3.fromRGB(255, 236, 125), Color3.fromRGB(105, 195, 255), 0.34 * scale, 0, 14, 1.6, 4.0, 0.65, 1.2, PARTICLE_STAR_TEX)
			end
		end
	end

	-- Sleek translucent outdoor Sky Beacon Beam starting cleanly ABOVE the relic (never piercing indoor base ceilings!)
	if includeSkyBeam and (rank >= 3 or (isRustShell and rank >= 2)) then
		local beamHeight = rank >= 6 and 210 or (rank >= 5 and 150 or (rank >= 4 and 95 or 42))
		local beamWidth = rank >= 6 and 2.1 or (rank >= 5 and 1.6 or (rank >= 4 and 1.2 or 0.85))
		local beamTrans = rank >= 6 and 0.48 or (rank >= 5 and 0.56 or (rank >= 4 and 0.66 or 0.74))
		addSkyBeaconBeam(prim, beamHeight, beamWidth, rarityColor, beamTrans, halfH + 0.6)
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
	outer.CanTouch = false
	outer.CanQuery = false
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
	inner.CanTouch = false
	inner.CanQuery = false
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
	coreRing.CanTouch = false
	coreRing.CanQuery = false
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
		shard.CanTouch = false
		shard.CanQuery = false
		shard.CastShadow = false
		shard.Parent = model
	end
end

local function attachPickupBillboardAndPrompt(model: Model, def: RelicConfig.RelicDef, mutations: {string}, isStarter: boolean, isRustShell: boolean, isMeteorDrop: boolean?, isSmugglerDrop: boolean?)
	local primary = model.PrimaryPart :: BasePart
	local rarityColor = isSmugglerDrop and Color3.fromRGB(255, 208, 64)
		or (isMeteorDrop and Color3.fromRGB(255, 92, 224) or (GameConfig.RarityColors[def.Rarity] or Color3.fromRGB(0, 235, 255)))

	local bb = Instance.new("BillboardGui")
	bb.Name = "RelicLabel"
	bb.Size = (isMeteorDrop or isSmugglerDrop) and UDim2.new(10.5, 0, 3.2, 0) or UDim2.new(8.5, 0, 2.8, 0)
	bb.StudsOffset = Vector3.new(0, (isMeteorDrop or isSmugglerDrop) and 4.4 or 3.6, 0)
	bb.MaxDistance = isSmugglerDrop and 220 or (isMeteorDrop and 200 or (isStarter and 115 or 85))
	bb.Parent = primary

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = isSmugglerDrop and Color3.fromRGB(16, 18, 30) or (isMeteorDrop and Color3.fromRGB(32, 12, 46) or Color3.fromRGB(10, 14, 28))
	bg.BackgroundTransparency = (isMeteorDrop or isSmugglerDrop) and 0.14 or 0.25
	bg.Parent = bb
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0.22, 0)
	local st = Instance.new("UIStroke", bg)
	st.Color = (isMeteorDrop or isSmugglerDrop) and Color3.fromRGB(255, 212, 72) or rarityColor
	st.Thickness = (isMeteorDrop or isSmugglerDrop) and 2.8 or 2.2

	local t1 = Instance.new("TextLabel")
	t1.Size = UDim2.fromScale(0.96, 0.54)
	t1.Position = UDim2.fromScale(0.02, 0.04)
	t1.BackgroundTransparency = 1
	t1.Font = Enum.Font.GothamBlack
	if isSmugglerDrop then
		t1.Text = "★ SMUGGLER CARGO: " .. def.Name:upper() .. " [" .. def.Rarity:upper() .. "]"
	elseif isMeteorDrop then
		t1.Text = "★ OVERDRIVE DROP: " .. def.Name:upper() .. " [" .. def.Rarity:upper() .. "]"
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
	if isSmugglerDrop then
		t2.Text = "GUARANTEED " .. def.Rarity:upper() .. " " .. mutText .. " · GRAB NOW!"
	elseif isMeteorDrop then
		t2.Text = "LIMITED EVENT DROP! GRAB & SCAN NOW!"
	elseif isStarter then
		local starterIncome = math.max(1, math.floor(def.BaseIncome * MutationConfig.ComputeMultiplier(mutations) + 0.5))
		t2.Text = string.format("GRAB & CARRY TO BASE (+$%d/s)", starterIncome)
	elseif isRustShell then
		t2.Text = "Carry to Base -> 3s Scanner for Mutations!"
	else
		t2.Text = string.format("%s %s", def.Rarity, mutText)
	end
	t2.TextColor3 = (isMeteorDrop or isSmugglerDrop) and Color3.fromRGB(255, 224, 96) or Color3.fromRGB(238, 245, 255)
	t2.TextScaled = true
	t2.Parent = bg

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GrabRelicPrompt"
	prompt.ActionText = isSmugglerDrop and "Grab Smuggler Cargo" or (isMeteorDrop and "Grab Contraband" or "Steal / Grab")
	prompt.ObjectText = def.Name .. " (" .. def.Rarity .. ")"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = (isMeteorDrop or isSmugglerDrop) and 14 or 12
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
	IsSmugglerDrop: boolean?,
	BountyAwarded: boolean?,
	MeteorBonusApplied: boolean?,
	ReservedForUserId: number?,
	ReservedUntil: number?,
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
	local isSmugglerDrop = o.IsSmugglerDrop == true
	local scale = isRust and 1.0 or MutationConfig.ComputeScale(muts)
	local baseOffsetY = ((isMeteorDrop or isSmugglerDrop) and 2.5 or 2.2) * scale
	local model = RelicSpawnerService.BuildRelicVisual(def.Id, muts, isRust, not isMeteorDrop and not isSmugglerDrop)
	model.Name = (isSmugglerDrop and "SmugglerRelic_" or (isMeteorDrop and "MeteorRelic_" or "WorldRelic_")) .. HttpService:GenerateGUID(false):sub(1, 8)
	model:PivotTo(
		CFrame.new(pos + Vector3.new(0, baseOffsetY, 0))
			* CFrame.Angles(0, spawnRng:NextNumber(0, math.pi * 2), 0)
	)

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
	model:SetAttribute("IsSmugglerDrop", isSmugglerDrop)
	model:SetAttribute("BountyAwarded", o.BountyAwarded == true)
	model:SetAttribute("MeteorBonusApplied", o.MeteorBonusApplied == true or isMeteorDrop)
	if o.ReservedForUserId and o.ReservedUntil then
		model:SetAttribute("ReservedForUserId", o.ReservedForUserId)
		model:SetAttribute("ReservedUntil", o.ReservedUntil)
	end
	if o.StarterPadIndex then
		model:SetAttribute("StarterPadIndex", o.StarterPadIndex)
	end

	if isSmugglerDrop then
		-- Lightweight Galaxy A06 safe beacon (0 Lights, 0 extra ParticleEmitters, SmoothPlastic beam + thin ground disc)
		local primary = model.PrimaryPart :: BasePart
		local rarityColor = GameConfig.RarityColors[def.Rarity] or Color3.fromRGB(255, 208, 64)
		local beam = Instance.new("Part")
		beam.Name = "RarityBeaconBeam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(180, 2.2, 2.2)
		beam.CFrame = primary.CFrame * CFrame.new(0, 90, 0) * CFrame.Angles(0, 0, math.rad(90))
		beam.Color = rarityColor
		beam.Material = Enum.Material.SmoothPlastic
		beam.Transparency = 0.68
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanTouch = false
		beam.CanQuery = false
		beam.CastShadow = false
		beam.Parent = model

		local marker = Instance.new("Part")
		marker.Name = "SmugglerGroundDisc"
		marker.Shape = Enum.PartType.Cylinder
		marker.Size = Vector3.new(0.25, 10, 10)
		marker.CFrame = CFrame.new(pos.X, pos.Y + 0.14, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
		marker.Color = Color3.fromRGB(255, 208, 64)
		marker.Material = Enum.Material.Neon
		marker.Transparency = 0.35
		marker.Anchored = true
		marker.CanCollide = false
		marker.CanTouch = false
		marker.CanQuery = false
		marker.CastShadow = false
		marker.Parent = model
	elseif isMeteorDrop then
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
		beam.CanTouch = false
		beam.CanQuery = false
		beam.CastShadow = false
		beam.Parent = model

		attachTemporaryCrater(model, pos)
	end

	attachPickupBillboardAndPrompt(model, def, muts, o.IsStarter == true, isRust, isMeteorDrop, isSmugglerDrop)
	model.Parent = runtimeRelics

	if o.DespawnSeconds and o.DespawnSeconds > 0 then
		Debris:AddItem(model, o.DespawnSeconds)
	end

	return model
end

function RelicSpawnerService.SpawnDroppedRelic(pos: Vector3, item: {
	Uid: string,
	RelicId: string,
	Mutations: {string},
	IsRustShell: boolean?,
	Zone: string?,
	InsurancePaid: boolean?,
	BountyAwarded: boolean?,
	MeteorBonusApplied: boolean?,
	ReservedForUserId: number?,
	ReservedUntil: number?,
}): Model
	local def = RelicConfig.ById[item.RelicId] or RelicConfig.Relics[1]
	return RelicSpawnerService.SpawnWorldRelic(item.Zone or "Zone1", pos, {
		ForcedDef = def,
		ForcedMutations = item.Mutations,
		AlreadyHatched = not item.IsRustShell,
		DespawnSeconds = 45,
		InsurancePaid = item.InsurancePaid,
		IsDropped = true,
		BountyAwarded = item.BountyAwarded,
		MeteorBonusApplied = item.MeteorBonusApplied,
		ReservedForUserId = item.ReservedForUserId,
		ReservedUntil = item.ReservedUntil,
	})
end

local ZONE_DISPLAY_LABELS: {[string]: string} = {
	Zone1 = "Sunny Park",
	Zone2 = "Candy Canyon",
	Zone3 = "Aqua Skyway",
	Zone4 = "Prism Temple",
	Zone5 = "Ultra Rift",
	Zone6 = "Singularity",
	Zone7 = "Magma Foundry",
	Zone8 = "Cryo Glacier",
	Zone9 = "Toxic Biolab",
	Zone10 = "Synth Megacity",
	Zone11 = "Solar Citadel",
	Zone12 = "Deep Trench",
	Zone13 = "Storm Spire",
	Zone14 = "Crimson Citadel",
	Zone15 = "Astral Nebula",
	Zone16 = "Omega Nexus",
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

local function refreshGroundQueryExclusions()
	local exclude: {Instance} = {}
	if runtimeRelics then
		table.insert(exclude, runtimeRelics)
	end
	local world = workspace:FindFirstChild("World")
	if world then
		local hazards = world:FindFirstChild("RuntimeHazards")
		if hazards then table.insert(exclude, hazards) end
		local vfx = world:FindFirstChild("RuntimeVFX")
		if vfx then table.insert(exclude, vfx) end
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	sharedOverlapParams.FilterDescendantsInstances = exclude
	sharedRayParams.FilterDescendantsInstances = exclude
end

local function isClearGroundPoint(pt: Vector3, expectedY: number?): boolean
	if expectedY ~= nil then
		local hit = workspace:Raycast(Vector3.new(pt.X, expectedY + 12, pt.Z), Vector3.new(0, -18, 0), sharedRayParams)
		if not hit or not hit.Instance.CanCollide or math.abs(hit.Position.Y - expectedY) > 1.5 then
			return false
		end
	end
	local hits = workspace:GetPartBoundsInBox(CFrame.new(pt.X, pt.Y + 2.5, pt.Z), Vector3.new(4.8, 3.0, 4.8), sharedOverlapParams)
	for _, part in hits do
		if part.CanCollide then
			return false
		end
	end
	return true
end

local function shuffleList<T>(list: {T})
	for i = #list, 2, -1 do
		local j = spawnRng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function collectRelicPositions(filterFn: ((Instance) -> boolean)?): {Vector3}
	local pts: {Vector3} = {}
	if not runtimeRelics then return pts end
	for _, child in runtimeRelics:GetChildren() do
		if child:IsA("Model") and (not filterFn or filterFn(child)) then
			table.insert(pts, child:GetPivot().Position)
		end
	end
	return pts
end

local function getSegmentForZone(zoneId: string): TsunamiConfig.SegmentDef
	for _, seg in TsunamiConfig.Segments do
		if seg.ZoneId == zoneId then
			return seg
		end
	end
	return TsunamiConfig.Segments[1]
end

local function randomPointInSegment(
	seg: TsunamiConfig.SegmentDef,
	avoid: {Vector3}?,
	margin: number?,
	minSpacing: number?,
	cellBounds: {MinX: number, MaxX: number, MinZ: number, MaxZ: number}?
): Vector3
	local pad = margin or 7
	local segMinX = TsunamiConfig.Track.CenterX - TsunamiConfig.Track.HalfWidth + 14
	local segMaxX = TsunamiConfig.Track.CenterX + TsunamiConfig.Track.HalfWidth - 14
	local segMinZ = math.min(seg.MinZ, seg.MaxZ) + 5
	local segMaxZ = math.max(seg.MinZ, seg.MaxZ) - 5
	local baseSpacing = minSpacing or 22

	-- Pass 1: organic continuous pick inside assigned jittered cell (capped retry budget)
	if cellBounds then
		local cxMin = math.max(segMinX, cellBounds.MinX)
		local cxMax = math.min(segMaxX, cellBounds.MaxX)
		local czMin = math.max(segMinZ, cellBounds.MinZ)
		local czMax = math.min(segMaxZ, cellBounds.MaxZ)
		if cxMax > cxMin and czMax > czMin then
			for _ = 1, 6 do
				local pt = Vector3.new(spawnRng:NextNumber(cxMin, cxMax), seg.FloorY, spawnRng:NextNumber(czMin, czMax))
				if not TsunamiConfig.IsNearAnyShelterFootprint(pt, pad)
					and (not avoid or isAwayFromPoints(pt, avoid, baseSpacing))
					and isClearGroundPoint(pt, seg.FloorY)
				then
					return pt
				end
			end
		end
	end

	-- Pass 2: full-segment scatter with spacing relaxation (total <= 16 ground queries!)
	local spacingTiers = {baseSpacing, math.max(12, baseSpacing * 0.65)}
	for _, spacing in spacingTiers do
		for _ = 1, 4 do
			local pt = Vector3.new(spawnRng:NextNumber(segMinX, segMaxX), seg.FloorY, spawnRng:NextNumber(segMinZ, segMaxZ))
			if not TsunamiConfig.IsNearAnyShelterFootprint(pt, pad)
				and (not avoid or isAwayFromPoints(pt, avoid, spacing))
				and isClearGroundPoint(pt, seg.FloorY)
			then
				return pt
			end
		end
	end

	-- Fallback: still enforce shelter footprint clearance so eggs never spawn inside domes!
	for _ = 1, 10 do
		local pt = Vector3.new(spawnRng:NextNumber(segMinX, segMaxX), seg.FloorY, spawnRng:NextNumber(segMinZ, segMaxZ))
		if not TsunamiConfig.IsNearAnyShelterFootprint(pt, 4) then
			return pt
		end
	end

	return Vector3.new(spawnRng:NextNumber(segMinX, segMaxX), seg.FloorY, spawnRng:NextNumber(segMinZ, segMaxZ))
end

local function buildJitteredSegmentCells(seg: TsunamiConfig.SegmentDef, count: number): {{MinX: number, MaxX: number, MinZ: number, MaxZ: number}}
	local segMinX = TsunamiConfig.Track.CenterX - TsunamiConfig.Track.HalfWidth + 14
	local segMaxX = TsunamiConfig.Track.CenterX + TsunamiConfig.Track.HalfWidth - 14
	local segMinZ = math.min(seg.MinZ, seg.MaxZ) + 5
	local segMaxZ = math.max(seg.MinZ, seg.MaxZ) - 5
	local cols = 4
	local rows = math.max(3, math.ceil((count + 2) / cols))
	local cellW = (segMaxX - segMinX) / cols
	local cellD = (segMaxZ - segMinZ) / rows
	-- Slight 22% cell-overflow jitter erases any hint of a grid while guaranteeing wide coverage
	local overflowX = cellW * 0.22
	local overflowZ = cellD * 0.22
	local cells: {{MinX: number, MaxX: number, MinZ: number, MaxZ: number}} = {}
	for c = 0, cols - 1 do
		for r = 0, rows - 1 do
			table.insert(cells, {
				MinX = segMinX + c * cellW - overflowX,
				MaxX = segMinX + (c + 1) * cellW + overflowX,
				MinZ = segMinZ + r * cellD - overflowZ,
				MaxZ = segMinZ + (r + 1) * cellD + overflowZ,
			})
		end
	end
	shuffleList(cells)
	return cells
end

local function randomPointForZone(zone: string, meteorMode: boolean?): Vector3
	refreshGroundQueryExclusions()
	local seg = getSegmentForZone(zone)
	local existing = collectRelicPositions(function(child)
		return child:GetAttribute("Zone") == zone or child:GetAttribute("SegmentIndex") == seg.Index
	end)
	return randomPointInSegment(seg, existing, meteorMode and 10 or 7, meteorMode and 20 or 18)
end

function RelicSpawnerService.SpawnMeteorDrops(onStrike: ((Vector3) -> ())?): (number, {string})
	ensureFolders()
	local myEpoch = restockEpoch
	local midPool = {"Zone7", "Zone8", "Zone9", "Zone10", "Zone11"}
	local deepPool = {"Zone12", "Zone13", "Zone14", "Zone15", "Zone16"}
	local midZone = midPool[spawnRng:NextInteger(1, #midPool)]
	local deepZone = deepPool[spawnRng:NextInteger(1, #deepPool)]
	local targetZones = {"Zone3", "Zone6", midZone, deepZone}
	local labels: {string} = {}
	for i, z in targetZones do
		table.insert(labels, ZONE_DISPLAY_LABELS[z] or z)
		local seg = getSegmentForZone(z)
		local pos = randomPointForZone(z, true)
		local poolZone = (z == "Zone3") and "MeteorMid" or "Meteor"
		local def, muts = RelicSpawnerService.RollRelicForZone(poolZone, 1.8, true)
		local delaySec = (i - 1) * 0.7
		task.delay(delaySec, function()
			if myEpoch ~= restockEpoch or not runtimeRelics or not runtimeRelics.Parent then return end
			if onStrike then
				onStrike(pos)
			end
			task.delay(1.75, function()
				if myEpoch ~= restockEpoch or not runtimeRelics or not runtimeRelics.Parent then return end
				local m = RelicSpawnerService.SpawnWorldRelic("Meteor", pos, {
					ForcedDef = def,
					ForcedMutations = muts,
					AlreadyHatched = false,
					DespawnSeconds = 120,
					IsMeteorDrop = true,
				})
				m:SetAttribute("SegmentIndex", seg.Index)
			end)
		end)
	end
	return #targetZones, labels
end

function RelicSpawnerService.ClearSmugglerDrops()
	ensureFolders()
	if not runtimeRelics then return end
	for _, child in runtimeRelics:GetChildren() do
		if child:GetAttribute("IsSmugglerDrop") == true then
			child:Destroy()
		end
	end
end

function RelicSpawnerService.SpawnSmugglerCargoDrops(durationSec: number?): {string}
	if game.PrivateServerId ~= "" then
		return {}
	end
	ensureFolders()
	local dur = durationSec or GameConfig.SmugglerEvent.DurationSeconds
	local zones = GameConfig.SmugglerEvent.DropZones
	local manifest: {string} = {}
	local lowMutPool = {"Neon", "Giant", "DarkMatter"}
	local highMutPool = {"DarkMatter", "Glitch", "Cosmic"}

	for idx, z in zones do
		local pos = randomPointForZone(z, false)
		local rarity: string
		local guaranteedMut: string
		if idx == 1 then
			rarity = "Legendary"
			guaranteedMut = lowMutPool[spawnRng:NextInteger(1, #lowMutPool)]
		elseif idx == 2 then
			rarity = "Mythic"
			guaranteedMut = highMutPool[spawnRng:NextInteger(1, #highMutPool)]
		else
			rarity = (spawnRng:NextNumber() < 0.30) and "Secret" or "Mythic"
			guaranteedMut = highMutPool[spawnRng:NextInteger(1, #highMutPool)]
		end

		local pool = RelicConfig.ByRarity[rarity] or RelicConfig.ByRarity.Legendary
		local def = pool[spawnRng:NextInteger(1, #pool)]
		RelicSpawnerService.SpawnWorldRelic(z, pos, {
			ForcedDef = def,
			ForcedMutations = {guaranteedMut},
			AlreadyHatched = false,
			DespawnSeconds = dur,
			IsSmugglerDrop = true,
		})
		table.insert(manifest, string.format("%s [%s] · %s", def.Name, rarity:upper(), ZONE_DISPLAY_LABELS[z] or z))
	end
	return manifest
end

local STARTER_POOL = {"r_cyber_egg", "r_sky_bunny", "r_gold_duck", "r_aqua_sword", "r_mint_ufo", "r_rift_spark"}
type StarterAnchor = {Index: number, Pos: Vector3}
local starterAnchors: {StarterAnchor} = {}

local function refreshStarterAnchors(): {StarterAnchor}
	local list: {StarterAnchor} = {}
	-- Tier 1: Explicit CollectionService-tagged anchors ("StarterRelicAnchor")
	for _, inst in CollectionService:GetTagged("StarterRelicAnchor") do
		if inst:IsA("BasePart") then
			local idx = tonumber(inst:GetAttribute("StarterPadIndex")) or (#list + 1)
			table.insert(list, {Index = math.floor(idx), Pos = Vector3.new(inst.Position.X, 0.5, inst.Position.Z)})
		end
	end

	-- Tier 2: Existing scene StarterEggPad_<N> parts (auto-supports 12-pad current layout & 10-pad harbor)
	if #list == 0 then
		local world = workspace:FindFirstChild("World")
		if world then
			for _, desc in world:GetDescendants() do
				if desc:IsA("BasePart") then
					local idx = tonumber(string.match(desc.Name, "^StarterEggPad_(%d+)$"))
					if idx then
						table.insert(list, {Index = math.floor(idx), Pos = Vector3.new(desc.Position.X, 0.5, desc.Position.Z)})
					end
				end
			end
		end
	end

	-- Tier 3: Dynamically derive starter anchor positions from actual deployed bases along outward LookVector
	if #list == 0 then
		local world = workspace:FindFirstChild("World")
		local basesFolder = world and world:FindFirstChild("Bases")
		if basesFolder then
			for _, b in basesFolder:GetChildren() do
				if not b:IsA("Model") then continue end
				local idx = tonumber(b:GetAttribute("BaseIndex")) or tonumber(string.match(b.Name, "^Base_(%d+)$"))
				if not idx then continue end
				local fl = (b:FindFirstChild("Floor1") or b:FindFirstChild("Floor1", true)) :: BasePart?
				local piv = fl and fl.CFrame or b:GetPivot()
				local rawLook = piv.LookVector
				local flat = Vector3.new(rawLook.X, 0, rawLook.Z)
				local outDir = (flat.Magnitude > 0.01) and flat.Unit or Vector3.new(0, 0, -1)
				local anchorXZ = piv.Position + outDir * 60
				local z = math.min(-25, anchorXZ.Z)
				table.insert(list, {Index = math.floor(idx), Pos = Vector3.new(math.clamp(anchorXZ.X, -290, 290), 0.5, math.clamp(z, -68, -16))})
			end
		end
	end

	-- Safe final fallback for 10-base harbor if scene has no pads or bases yet
	if #list == 0 then
		local count = 10
		for i = 1, count do
			local x = -225 + (i - 1) * (450 / (count - 1))
			table.insert(list, {Index = i, Pos = Vector3.new(x, 0.5, -25)})
		end
	end

	table.sort(list, function(a, b)
		if a.Index ~= b.Index then return a.Index < b.Index end
		return a.Pos.X < b.Pos.X
	end)
	starterAnchors = list
	return starterAnchors
end

local function getStarterAnchor(padIndex: number): StarterAnchor?
	if #starterAnchors == 0 then
		refreshStarterAnchors()
	end
	for _, a in starterAnchors do
		if a.Index == padIndex then
			return a
		end
	end
	return nil
end

local function hasStarterPadRelic(padIndex: number): boolean
	for _, child in runtimeRelics:GetChildren() do
		if child:GetAttribute("StarterPadIndex") == padIndex then
			return true
		end
	end
	return false
end

local function pickStarterPoint(padIndex: number): Vector3
	refreshGroundQueryExclusions()
	local anchor = getStarterAnchor(padIndex)
	local centerX = anchor and anchor.Pos.X or 0
	local centerZ = anchor and anchor.Pos.Z or -25
	local expectedY = anchor and (anchor.Pos.Y - 0.5) or 0.0
	local existingStarters = collectRelicPositions(function(child)
		return child:GetAttribute("IsStarter") == true
	end)
	for _ = 1, 10 do
		local pt = Vector3.new(centerX + spawnRng:NextNumber(-15, 15), expectedY + 0.5, math.clamp(centerZ + spawnRng:NextNumber(-20, 12), -68, -16))
		if isAwayFromPoints(pt, existingStarters, 16) and isClearGroundPoint(pt, expectedY) then
			return pt
		end
	end
	return Vector3.new(centerX, expectedY + 0.5, math.clamp(centerZ, -68, -16))
end

local function spawnStarterRelicAtPad(padIndex: number)
	if hasStarterPadRelic(padIndex) then
		return
	end
	local starterId = STARTER_POOL[((padIndex - 1) % #STARTER_POOL) + 1]
	RelicSpawnerService.SpawnWorldRelic("Zone1", pickStarterPoint(padIndex), {
		IsStarter = true,
		StarterPadIndex = padIndex,
		ForcedDef = RelicConfig.ById[starterId],
		ForcedMutations = {"Neon"},
	})
end

function RelicSpawnerService.ScheduleStarterPadRestock(padIndex: number, delaySec: number?)
	if not getStarterAnchor(padIndex) then return end
	local token = (starterRestockTokens[padIndex] or 0) + 1
	starterRestockTokens[padIndex] = token
	task.delay(delaySec or STARTER_PAD_RESTOCK_SECONDS, function()
		if starterRestockTokens[padIndex] ~= token then return end
		if not runtimeRelics or not runtimeRelics.Parent then return end
		spawnStarterRelicAtPad(padIndex)
	end)
end

function RelicSpawnerService.EnsureStarterRelics()
	local anchors = refreshStarterAnchors()
	for _, a in anchors do
		spawnStarterRelicAtPad(a.Index)
	end
end

function RelicSpawnerService.DealZoneSegment(segIndex: number, waveType: string, onMeteorStrike: ((Vector3) -> ())?): number
	ensureFolders()
	if not runtimeRelics then return 0 end
	local seg = TsunamiConfig.Segments[segIndex]
	if not seg then return 0 end

	refreshGroundQueryExclusions()
	local now = workspace:GetServerTimeNow()
	-- 1. Sweep uncollected non-dropped, non-starter, non-smuggler, non-reserved relics belonging to this segment
	for _, child in runtimeRelics:GetChildren() do
		local reservedUntil = tonumber(child:GetAttribute("ReservedUntil")) or 0
		local isReserved = child:GetAttribute("ReservedForUserId") ~= nil and reservedUntil > now
		if child:GetAttribute("SegmentIndex") == segIndex
			and child:GetAttribute("IsStarter") ~= true
			and child:GetAttribute("Dropped") ~= true
			and child:GetAttribute("IsSmugglerDrop") ~= true
			and not isReserved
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

	local placed: {Vector3} = collectRelicPositions(function(child)
		return child:GetAttribute("SegmentIndex") == segIndex and child:GetAttribute("Dropped") == true
	end)
	local cells = buildJitteredSegmentCells(seg, seg.Count)
	local spawned = 0
	for i = 1, seg.Count do
		local pt = randomPointInSegment(seg, placed, 7, 22, cells[i])
		table.insert(placed, pt)
		local def, muts = RelicSpawnerService.RollRelicForZone(poolZone, luck, highMut)
		local m = RelicSpawnerService.SpawnWorldRelic(poolZone, pt, {
			ForcedDef = def,
			ForcedMutations = muts,
		})
		m:SetAttribute("SegmentIndex", segIndex)
		m:SetAttribute("WaveType", waveType)
		spawned += 1
	end

	-- 3. Gold Meteor Wave: spawn 1 bonus Meteor Egg on Meteor segments
	if waveType == "Gold" and seg.GoldMeteorPool then
		local mPos = randomPointInSegment(seg, placed, 10, 20)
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
		m:SetAttribute("SegmentIndex", segIndex)
		m:SetAttribute("WaveType", "Gold")
		spawned += 1
	end

	return spawned
end

function RelicSpawnerService.RefillAllZones()
	ensureFolders()
	RelicSpawnerService.EnsureStarterRelics()
	for segIndex = 1, #TsunamiConfig.Segments do
		RelicSpawnerService.DealZoneSegment(segIndex, "Aqua", nil)
	end
end

function RelicSpawnerService.RestockAllZonesForNewDay(): number
	restockEpoch += 1
	table.clear(starterRestockTokens)
	local now = workspace:GetServerTimeNow()
	-- Clear uncollected spawns while preserving player-dropped, reserved & active smuggler relics!
	for _, child in runtimeRelics:GetChildren() do
		local reservedUntil = tonumber(child:GetAttribute("ReservedUntil")) or 0
		local isReserved = child:GetAttribute("ReservedForUserId") ~= nil and reservedUntil > now
		if child:GetAttribute("Dropped") ~= true and child:GetAttribute("IsSmugglerDrop") ~= true and not isReserved then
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

	-- Initial 16-zone formal staircase stock
	RelicSpawnerService.RestockAllZonesForNewDay()
end

return RelicSpawnerService
