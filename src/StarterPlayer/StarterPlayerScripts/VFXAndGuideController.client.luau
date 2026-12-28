--!strict
-- 0-30s Dynamic 3D Guide Beam, Floating Cash Popups, Meteor Strike, Secret Nebula Aurora Sky & Gadget/Raid VFX

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local GameConfig = require(RS:WaitForChild("Config"):WaitForChild("GameConfig"))
local TsunamiConfig = require(RS:WaitForChild("Config"):WaitForChild("TsunamiConfig"))
local FormatUtil = require(RS:WaitForChild("Shared"):WaitForChild("FormatUtil"))
local UIKit = require(script.Parent:WaitForChild("HUD"):WaitForChild("UIKit"))
local Remotes = RS:WaitForChild("Remotes")
local VFXEvent = Remotes:WaitForChild("VFXEvent") :: RemoteEvent
local FloatingCash = Remotes:WaitForChild("FloatingCash") :: RemoteEvent
local OnboardingSync = Remotes:WaitForChild("OnboardingSync") :: RemoteEvent
local TsunamiSync = Remotes:WaitForChild("TsunamiSync") :: RemoteEvent
local ShelterStateSync = Remotes:WaitForChild("ShelterStateSync") :: RemoteEvent
local DayNightSync = Remotes:WaitForChild("DayNightSync") :: RemoteEvent

local clientBus = UIKit.GetClientBus()
local currentIsNight = false
local baseFieldOfView = 70
do
	local initCam = workspace.CurrentCamera
	if initCam and initCam.FieldOfView > 20 and initCam.FieldOfView < 120 then
		baseFieldOfView = initCam.FieldOfView
	end
end

DayNightSync.OnClientEvent:Connect(function(dn: any)
	if typeof(dn) ~= "table" then return end
	currentIsNight = dn.IsNight == true
end)

-- === CAMERA SAFETY CONTROLLER (Never show blank blue sky while loading, always lock Custom onto Humanoid!) ===
local function attachCameraToCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	local cam = workspace.CurrentCamera
	if hum and cam then
		cam.CameraType = Enum.CameraType.Custom
		cam.CameraSubject = hum
	end
end

player.CharacterAdded:Connect(attachCameraToCharacter)
if player.Character then
	task.spawn(attachCameraToCharacter, player.Character)
else
	-- Show a crisp live scenic view of Safe Avenue & ascending Zones 1-6 while avatar finishes spawning!
	task.spawn(function()
		local cam = workspace.CurrentCamera
		if cam and not player.Character then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(Vector3.new(0, 26, 62), Vector3.new(0, 11, -145))
		end
	end)
end

-- === SHARED VFX CAPS & POP HELPERS (Low-end mobile budget: Galaxy A06 50+ FPS) ===
local MAX_BURST_RINGS = 20
local MAX_PARTICLE_POPS = 8
local MAX_FLOATING_TEXTS = 14
local MAX_METEOR_VFX = 3
local MAX_LASER_VFX = 4
local activeBurstRings = 0
local activeParticlePops = 0
local activeFloatingTexts = 0
local activeMeteorVfx = 0
local activeLaserVfx = 0

local function spawnParticlePop(
	pos: Vector3,
	c1: Color3,
	c2: Color3,
	count: number,
	speed: number?,
	lifetime: number?
)
	if activeParticlePops >= MAX_PARTICLE_POPS then return end
	activeParticlePops += 1
	local life = lifetime or 0.55
	local spd = speed or 16

	local p = Instance.new("Part")
	p.Name = "VFXPopAnchor"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = pos
	p.Parent = workspace

	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.Rate = 0
	pe.Color = ColorSequence.new(c1, c2)
	pe.LightEmission = 0.6
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(0.4, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Speed = NumberRange.new(spd * 0.55, spd)
	pe.Lifetime = NumberRange.new(life * 0.55, life)
	pe.Drag = 4.5
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = p
	pe:Emit(count)

	local cleanupTime = life + 0.15
	Debris:AddItem(p, cleanupTime)
	task.delay(cleanupTime, function()
		activeParticlePops = math.max(0, activeParticlePops - 1)
	end)
end

-- === 3D ONBOARDING & TSUNAMI SHELTER GUIDE BEAM (Zero-Text Intuition, Zero Per-Frame Allocs!) ===
local GUIDE_COLORS: {[string]: ColorSequence} = {
	egg = ColorSequence.new(Color3.fromRGB(72, 212, 255), Color3.fromRGB(255, 224, 92)),
	base = ColorSequence.new(Color3.fromRGB(58, 255, 165), Color3.fromRGB(255, 224, 88)),
	shelter = ColorSequence.new(Color3.fromRGB(255, 178, 56), Color3.fromRGB(62, 255, 178)),
}
local GUIDE_RING_COLORS: {[string]: Color3} = {
	egg = Color3.fromRGB(72, 224, 255),
	base = Color3.fromRGB(60, 255, 155),
	shelter = Color3.fromRGB(64, 255, 178),
}
local GUIDE_PULSE_STEPS = 16
local GUIDE_PULSE_TRANSPARENCIES: {NumberSequence} = table.create(GUIDE_PULSE_STEPS)
for i = 1, GUIDE_PULSE_STEPS do
	local phase = (i - 1) / GUIDE_PULSE_STEPS
	local wave = 0.5 + 0.5 * math.sin(phase * math.pi * 2)
	local t0 = 0.42 + wave * 0.16
	local tMid = 0.24 + (1 - wave) * 0.14
	local t1 = 0.36 + wave * 0.18
	GUIDE_PULSE_TRANSPARENCIES[i] = NumberSequence.new({
		NumberSequenceKeypoint.new(0, t0),
		NumberSequenceKeypoint.new(0.5, tMid),
		NumberSequenceKeypoint.new(1, t1),
	})
end

local currentStep = 1
local myBaseIndex = 0
local onboardingInitialized = false
local guideBeam: Beam? = nil
local guideTargetPart: Part? = nil
local guideRingPart: Part? = nil
local guideAtt0: Attachment? = nil
local guideAtt1: Attachment? = nil
local currentGuidePos: Vector3? = nil
local currentGuideRingY = 0.18
local lastGuideMode = ""
local lastGuidePulseIdx = -1
local guideHidden = true
local lastRelicPickupAt = -10

type PickupStyle = {
	Main: Color3,
	Spark: Color3,
	Radius: number,
	Count: number,
	RingDur: number,
	ParticleLife: number,
	ParticleSpeed: number,
	Trauma: number,
}
local RELIC_PICKUP_STYLES: {[string]: PickupStyle} = {
	Common = { Main = Color3.fromRGB(145, 255, 210), Spark = Color3.fromRGB(240, 255, 248), Radius = 6.5, Count = 8, RingDur = 0.18, ParticleLife = 0.22, ParticleSpeed = 20, Trauma = 0.08 },
	Rare = { Main = Color3.fromRGB(64, 224, 255), Spark = Color3.fromRGB(215, 250, 255), Radius = 7.5, Count = 10, RingDur = 0.20, ParticleLife = 0.23, ParticleSpeed = 21, Trauma = 0.10 },
	Epic = { Main = Color3.fromRGB(190, 95, 255), Spark = Color3.fromRGB(242, 215, 255), Radius = 8.5, Count = 12, RingDur = 0.22, ParticleLife = 0.24, ParticleSpeed = 22, Trauma = 0.12 },
	Legendary = { Main = Color3.fromRGB(255, 215, 64), Spark = Color3.fromRGB(255, 248, 200), Radius = 10.0, Count = 14, RingDur = 0.24, ParticleLife = 0.25, ParticleSpeed = 24, Trauma = 0.15 },
}

local function ensureGuideBeam()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	if not guideTargetPart or not guideTargetPart.Parent then
		local tp = Instance.new("Part")
		tp.Name = "OnboardingGuideAnchor"
		tp.Anchored = true
		tp.CanCollide = false
		tp.CanQuery = false
		tp.CanTouch = false
		tp.CastShadow = false
		tp.Transparency = 1
		tp.Size = Vector3.new(0.5, 0.5, 0.5)
		tp.Parent = workspace
		guideTargetPart = tp
		guideAtt1 = Instance.new("Attachment")
		guideAtt1.Parent = tp
	end

	if not guideRingPart or not guideRingPart.Parent then
		local rp = Instance.new("Part")
		rp.Name = "OnboardingGuideRing"
		rp.Shape = Enum.PartType.Cylinder
		rp.Anchored = true
		rp.CanCollide = false
		rp.CanQuery = false
		rp.CanTouch = false
		rp.CastShadow = false
		rp.Material = Enum.Material.Neon
		rp.Color = GUIDE_RING_COLORS.egg
		rp.Transparency = 1
		rp.Size = Vector3.new(0.16, 4.8, 4.8)
		rp.Parent = workspace
		guideRingPart = rp
	end

	if not guideAtt0 or guideAtt0.Parent ~= root then
		guideAtt0 = Instance.new("Attachment")
		guideAtt0.Name = "GuideStartAtt"
		guideAtt0.Position = Vector3.new(0, -1.6, 0)
		guideAtt0.Parent = root
	end

	if not guideBeam or not guideBeam.Parent then
		local b = Instance.new("Beam")
		b.Name = "Onboarding3DBeam"
		b.Width0 = 0.52
		b.Width1 = 0.88
		b.Segments = 6
		b.FaceCamera = true
		b.LightInfluence = 0
		b.LightEmission = 0.6
		b.TextureSpeed = 1.8
		b.Color = GUIDE_COLORS.egg
		b.Transparency = GUIDE_PULSE_TRANSPARENCIES[1]
		b.Parent = workspace
		guideBeam = b
		lastGuideMode = "egg"
		lastGuidePulseIdx = 1
	end

	if guideBeam and guideAtt0 and guideAtt1 then
		guideBeam.Attachment0 = guideAtt0
		guideBeam.Attachment1 = guideAtt1
	end
end

local cachedBasesFolder: Instance? = nil

local function getBasesFolder(): Instance?
	if cachedBasesFolder and cachedBasesFolder.Parent then
		return cachedBasesFolder
	end
	local world = workspace:FindFirstChild("World")
	cachedBasesFolder = world and world:FindFirstChild("Bases")
	return cachedBasesFolder
end

local tsunamiState: any = nil
local shelterStates: {[string]: any} = {}

local function isDomeCurrentlyDisabled(shelterId: string): boolean
	local rec = shelterStates[shelterId]
	return rec ~= nil and rec.State == "DISABLED"
end

local function findNearestSafeShelterTarget(rootPos: Vector3, isActive: boolean, waveZ: number, halfFront: number): (Vector3, number)
	local track = TsunamiConfig.Track

	local bestPos = Vector3.new(math.clamp(rootPos.X, -track.HalfWidth + 12, track.HalfWidth - 12), 2.0, track.EndZ + 10)
	local bestRingY = 0.18
	local bestScore = (bestPos - rootPos).Magnitude + ((isActive and bestPos.Z < waveZ + halfFront) and 999 or 0)

	for _, s in TsunamiConfig.Shelters do
		if isDomeCurrentlyDisabled(s.Id) then continue end
		local cand = Vector3.new(s.Center.X, s.DeckY + 2.0, s.Center.Z)
		local score = (cand - rootPos).Magnitude
		local rec = shelterStates[s.Id]
		if rec and rec.State == "OVERLOAD" then
			score += 400
		end
		if isActive and s.Center.Z < waveZ + halfFront then
			score += 999
		end
		if score < bestScore then
			bestScore = score
			bestPos = cand
			bestRingY = s.DeckY + 0.18
		end
	end
	return bestPos, bestRingY
end

local function findMyBase(): Model?
	local bases = getBasesFolder()
	if not bases then return nil end
	if myBaseIndex > 0 then
		local byName = bases:FindFirstChild("Base_" .. myBaseIndex)
		if byName and byName:IsA("Model") then
			return byName
		end
	end
	for _, b in bases:GetChildren() do
		if b:IsA("Model") then
			if (myBaseIndex > 0 and tonumber(b:GetAttribute("BaseIndex")) == myBaseIndex)
				or tonumber(b:GetAttribute("OwnerUserId")) == player.UserId
			then
				return b
			end
		end
	end
	return nil
end

local baseTargetPartCache: {[Model]: {[string]: Instance?}} = setmetatable({}, { __mode = "k" }) :: any
local cachedStarterTargetPos: Vector3? = nil
local cachedStarterLookupAt = -10
local cachedStarterBaseIndex = -1

local function findBaseTargetPos(base: Model, names: {string}, fallbackOffset: Vector3?): Vector3?
	local cache = baseTargetPartCache[base]
	if not cache then
		cache = {}
		baseTargetPartCache[base] = cache
	end
	for _, name in names do
		local cached = cache[name]
		if cached ~= nil then
			if cached.Parent and cached:IsDescendantOf(base) then
				if cached:IsA("BasePart") then
					return cached.Position + (fallbackOffset or Vector3.zero)
				elseif cached:IsA("Model") then
					return cached:GetPivot().Position + (fallbackOffset or Vector3.zero)
				end
			else
				cache[name] = nil
			end
		end
		local inst = base:FindFirstChild(name) or base:FindFirstChild(name, true)
		if inst then
			cache[name] = inst
			if inst:IsA("BasePart") then
				return inst.Position + (fallbackOffset or Vector3.zero)
			elseif inst:IsA("Model") then
				return inst:GetPivot().Position + (fallbackOffset or Vector3.zero)
			end
		end
	end
	return base:GetPivot().Position + (fallbackOffset or Vector3.new(0, 3.0, 0))
end

local function findPedestal1CollectPadPos(base: Model): Vector3?
	local peds = base:FindFirstChild("Pedestals") or base:FindFirstChild("Pedestals", true)
	local p1 = peds and peds:FindFirstChild("Pedestal_1")
	if p1 then
		local pad = p1:FindFirstChild("CollectPad") or p1:FindFirstChild("Plinth")
		if pad and pad:IsA("BasePart") then
			return pad.Position + Vector3.new(0, 1.0, 0)
		end
	end
	return findBaseTargetPos(base, {"PedestalSlot_01", "Floor1"}, Vector3.new(0, 1.5, 0))
end

local function findStarterRelicTarget(myBase: Model, rootPos: Vector3?): Vector3
	local now = os.clock()
	if cachedStarterTargetPos and cachedStarterBaseIndex == myBaseIndex and (now - cachedStarterLookupAt) < 0.2 then
		return cachedStarterTargetPos
	end
	cachedStarterLookupAt = now
	cachedStarterBaseIndex = myBaseIndex

	local world = workspace:FindFirstChild("World")
	local relics = world and world:FindFirstChild("RuntimeRelics")
	if relics then
		local exactMatch: Vector3? = nil
		local nearestPos: Vector3? = nil
		local nearestDist = math.huge
		local refPos = rootPos or myBase:GetPivot().Position
		for _, m in relics:GetChildren() do
			if not m:IsA("Model") or m:GetAttribute("IsStarter") ~= true then continue end
			local p = m:GetPivot().Position
			if myBaseIndex > 0 and tonumber(m:GetAttribute("StarterPadIndex")) == myBaseIndex then
				exactMatch = p
				break
			end
			local d = (p - refPos).Magnitude
			if d < nearestDist then
				nearestDist = d
				nearestPos = p
			end
		end
		if exactMatch then
			cachedStarterTargetPos = exactMatch
			return exactMatch
		end
		if nearestPos then
			cachedStarterTargetPos = nearestPos
			return nearestPos
		end
	end
	local fl = (myBase:FindFirstChild("Floor1") or myBase:FindFirstChild("Floor1", true)) :: BasePart?
	local piv = fl and fl.CFrame or myBase:GetPivot()
	local flat = Vector3.new(piv.LookVector.X, 0, piv.LookVector.Z)
	local outDir = (flat.Magnitude > 0.01) and flat.Unit or Vector3.new(0, 0, -1)
	local est = piv.Position + outDir * 55
	local fallback = Vector3.new(est.X, 2.5, math.min(-25, est.Z))
	cachedStarterTargetPos = fallback
	return fallback
end

local function computeGuideTarget(root: BasePart?, hum: Humanoid?): (Vector3?, number, string?)
	-- Priority 1: During wave telegraph/active inside corridor, guide to nearest reachable safe shelter / Safe Line
	local st = tsunamiState
	if st and root and hum and hum.Health > 0 and (st.Phase == "Telegraph" or st.Phase == "Active") then
		local track = TsunamiConfig.Track
		local tier = TsunamiConfig.Tiers[st.WaveType] or TsunamiConfig.Tiers.Aqua
		local isActive = (st.Phase == "Active")
		local waveZ = track.StartZ
		if isActive then
			local serverNow = workspace:GetServerTimeNow()
			waveZ = TsunamiConfig.ComputeWaveZ(st.StartZ or track.StartZ, st.StartTime or serverNow, st.Speed or tier.Speed, serverNow)
		else
			waveZ = st.StartZ or track.StartZ
		end
		local halfFront, halfBack = TsunamiConfig.GetWaveHalfExtents(st.WaveType)
		local inDangerCorridor = root.Position.Z < track.EndZ + 4
		local waveStillApproaching = (not isActive) or (waveZ <= root.Position.Z + halfBack + 4 and waveZ <= track.EndZ + halfBack + 16)
		if inDangerCorridor and waveStillApproaching then
			local curShelter = TsunamiConfig.FindContainingShelter(root.Position)
			if curShelter ~= nil and not isDomeCurrentlyDisabled(curShelter.Id) then
				return nil, 0, nil
			end
			local sPos, sRingY = findNearestSafeShelterTarget(root.Position, isActive, waveZ, halfFront)
			return sPos, sRingY, "shelter"
		end
	end

	-- Priority 2: Carrying stolen relic -> live return line to own base DeRust / SpawnPad
	local myBase = findMyBase()
	if root and myBase and root:GetAttribute("CarryingStolen") == true then
		local retPos = findBaseTargetPos(myBase, {"ScannerPad", "DeRustStation", "SpawnPad", "SpawnPad_Slot", "Floor1"}, Vector3.new(0, 2.0, 0))
		return retPos, 0.18, "base"
	end

	-- Priority 3: 0-30s onboarding progression guide (100% live instance world coords, rotation-safe!)
	if not myBase or currentStep >= 7 then
		return nil, 0, nil
	end

	if currentStep == 1 then
		-- Point straight to nearest Starter Relic for this base
		return findStarterRelicTarget(myBase, root and root.Position or nil), 0.18, "egg"
	elseif currentStep == 2 then
		-- Carrying relic -> point straight to own 3s Laser De-Rust Station
		return findBaseTargetPos(myBase, {"ScannerPad", "DeRustStation", "SpawnPad", "Floor1"}, Vector3.new(0, 2.0, 0)), 0.18, "base"
	elseif currentStep == 3 or currentStep == 4 then
		-- Point to Pedestal #1 Green Collect Pad
		return findPedestal1CollectPadPos(myBase), 0.18, "base"
	elseif currentStep == 5 then
		-- Point straight to player's Base Speed Treadmill
		return findBaseTargetPos(myBase, {"BeltDeck", "SpeedTreadmill", "Floor1"}, Vector3.new(0, 1.5, 0)), 0.18, "base"
	elseif currentStep == 6 then
		-- Point into Zone 2 Sunset Candy Canyon across the Z = -380 ramp!
		return Vector3.new(0, 9.5, -415), TsunamiConfig.GetFloorYAtZ(-415) + 0.18, "egg"
	end
	return nil, 0, nil
end

local function updateGuideBeam(root: BasePart?, hum: Humanoid?, now: number, dt: number)
	local target, ringY, mode = computeGuideTarget(root, hum)
	if not target or not mode then
		guideHidden = true
		if guideBeam and guideBeam.Enabled then guideBeam.Enabled = false end
		if guideRingPart and guideRingPart.Transparency < 1 then guideRingPart.Transparency = 1 end
		return
	end

	ensureGuideBeam()
	local gb, tp, rp = guideBeam, guideTargetPart, guideRingPart
	if not gb or not tp or not rp then return end

	if guideHidden or not currentGuidePos then
		currentGuidePos = target
		currentGuideRingY = ringY
		guideHidden = false
	else
		local alpha = 1 - math.exp(-10 * dt)
		currentGuidePos = currentGuidePos:Lerp(target, alpha)
		currentGuideRingY += (ringY - currentGuideRingY) * alpha
	end

	local pos = currentGuidePos :: Vector3
	tp.Position = pos

	local dist = root and (pos - root.Position).Magnitude or 99
	if dist < 4.5 then
		if gb.Enabled then gb.Enabled = false end
		rp.Transparency = 1
		return
	end

	gb.Enabled = true
	local proxScale = math.clamp((dist - 4.5) / 7.0, 0.3, 1.0)
	local pulseRate = (mode == "shelter") and 7.2 or 4.2
	local pulseNorm = 0.5 + 0.5 * math.sin(now * pulseRate)
	local pulseIdx = math.clamp(math.floor(((now * pulseRate / (math.pi * 2)) % 1) * GUIDE_PULSE_STEPS) + 1, 1, GUIDE_PULSE_STEPS)

	if lastGuideMode ~= mode then
		lastGuideMode = mode
		gb.Color = GUIDE_COLORS[mode] or GUIDE_COLORS.egg
		rp.Color = GUIDE_RING_COLORS[mode] or GUIDE_RING_COLORS.egg
	end
	if lastGuidePulseIdx ~= pulseIdx then
		lastGuidePulseIdx = pulseIdx
		gb.Transparency = GUIDE_PULSE_TRANSPARENCIES[pulseIdx]
	end

	local widthBoost = (mode == "shelter") and 0.14 or 0
	gb.Width0 = (0.48 + widthBoost + pulseNorm * 0.12) * proxScale
	gb.Width1 = (0.82 + widthBoost + pulseNorm * 0.2) * proxScale

	local baseDiam = (mode == "shelter") and 8.2 or 4.6
	local diam = baseDiam + pulseNorm * ((mode == "shelter") and 2.2 or 1.4)
	rp.Size = Vector3.new(0.16, diam, diam)
	rp.CFrame = CFrame.new(pos.X, currentGuideRingY, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
	rp.Transparency = math.clamp(0.42 + (1 - pulseNorm) * 0.26 + (1 - proxScale) * 0.32, 0.25, 0.96)
end

-- === OWNER BASE PASS-THROUGH & PER-PLAYER ASSET INTERACTION FILTER ===
-- Guarantees: (1) Owner can ALWAYS walk through their own laser door (never blocked!),
-- (2) Players only see & interact with their OWN base's assets (treadmill, scanner, shop, forge, shield, pedestals)!
local OWNER_ONLY_PROMPTS = {
	LockShieldPrompt = true,
	DeRustPrompt = true,
	UpgradeShopPrompt = true,
	FusionForgePrompt = true,
	TreadmillBuySpeedPrompt = true,
}

type BaseCacheEntry = {
	Base: Model,
	ShieldWall: BasePart?,
	OwnerPrompts: {ProximityPrompt},
	PedestalPrompts: {ProximityPrompt},
	BreachPrompts: {ProximityPrompt},
	BreachWindowModel: Model?,
	DescConn: RBXScriptConnection?,
	DestroyConn: RBXScriptConnection?,
}
local baseCache: {[Model]: BaseCacheEntry} = {}

local function cleanupBaseCache(base: Model)
	local entry = baseCache[base]
	if not entry then return end
	baseCache[base] = nil
	baseTargetPartCache[base] = nil
	if entry.DescConn then
		entry.DescConn:Disconnect()
		entry.DescConn = nil
	end
	if entry.DestroyConn then
		entry.DestroyConn:Disconnect()
		entry.DestroyConn = nil
	end
	table.clear(entry.OwnerPrompts)
	table.clear(entry.PedestalPrompts)
	table.clear(entry.BreachPrompts)
end

local function prunePromptList(list: {ProximityPrompt}, idx: number)
	local last = #list
	if idx < last then
		list[idx] = list[last]
	end
	list[last] = nil
end

local function registerPromptInEntry(entry: BaseCacheEntry, inst: Instance)
	if not inst:IsA("ProximityPrompt") then return end
	if OWNER_ONLY_PROMPTS[inst.Name] then
		table.insert(entry.OwnerPrompts, inst)
	elseif inst.Name == "PedestalPrompt" then
		table.insert(entry.PedestalPrompts, inst)
	elseif inst.Name == "BreachWindowPrompt" then
		table.insert(entry.BreachPrompts, inst)
	end
end

local function ensureBaseCache(base: Model): BaseCacheEntry
	local existing = baseCache[base]
	if existing then
		return existing
	end
	local bwInst = base:FindFirstChild("BreachWindow_2F") or base:FindFirstChild("BreachWindow_2F", true)
	local swInst = base:FindFirstChild("ShieldWall") or base:FindFirstChild("ShieldWall", true)
	local entry: BaseCacheEntry = {
		Base = base,
		ShieldWall = (swInst and swInst:IsA("BasePart")) and swInst or nil,
		OwnerPrompts = {},
		PedestalPrompts = {},
		BreachPrompts = {},
		BreachWindowModel = (bwInst and bwInst:IsA("Model")) and bwInst or nil,
		DescConn = nil,
		DestroyConn = nil,
	}
	for _, desc in base:GetDescendants() do
		registerPromptInEntry(entry, desc)
	end
	entry.DescConn = base.DescendantAdded:Connect(function(desc)
		if desc.Name == "ShieldWall" and desc:IsA("BasePart") then
			entry.ShieldWall = desc
		elseif desc.Name == "BreachWindow_2F" and desc:IsA("Model") then
			entry.BreachWindowModel = desc
		else
			registerPromptInEntry(entry, desc)
		end
	end)
	entry.DestroyConn = base.Destroying:Connect(function()
		cleanupBaseCache(base)
	end)
	baseCache[base] = entry
	return entry
end

task.spawn(function()
	while true do
		task.wait(0.25)
		local bases = getBasesFolder()
		if not bases then continue end
		for base in baseCache do
			if not base.Parent or base.Parent ~= bases then
				cleanupBaseCache(base)
			end
		end
		for _, base in bases:GetChildren() do
			if not base:IsA("Model") then continue end
			local entry = ensureBaseCache(base)
			local ownerId = tonumber(base:GetAttribute("OwnerUserId")) or 0
			local isMine = (ownerId == player.UserId)
			local isProtected = base:GetAttribute("ShieldProtected") == true

			local wall = entry.ShieldWall
			if wall and wall.Parent then
				wall.CanCollide = (not isMine) and isProtected
			elseif wall then
				entry.ShieldWall = nil
			end

			for i = #entry.OwnerPrompts, 1, -1 do
				local pr = entry.OwnerPrompts[i]
				if pr.Parent then
					pr.Enabled = isMine
				else
					prunePromptList(entry.OwnerPrompts, i)
				end
			end
			for i = #entry.PedestalPrompts, 1, -1 do
				local pr = entry.PedestalPrompts[i]
				if pr.Parent then
					if isMine then
						pr.Enabled = true
					else
						local ped = pr.Parent.Parent
						local hasRelic = ped and ped:FindFirstChild("DisplayedRelic") ~= nil
						pr.Enabled = (ownerId ~= 0) and (not isProtected) and hasRelic
					end
				else
					prunePromptList(entry.PedestalPrompts, i)
				end
			end
			local bwState = (entry.BreachWindowModel and entry.BreachWindowModel.Parent)
				and tostring(entry.BreachWindowModel:GetAttribute("BreachState") or "Intact")
				or "Intact"
			for i = #entry.BreachPrompts, 1, -1 do
				local pr = entry.BreachPrompts[i]
				if pr.Parent then
					if ownerId == 0 or bwState ~= "Intact" then
						pr.Enabled = false
					elseif isMine then
						pr.ActionText = "Quick Exit (2F)"
						pr.ObjectText = "2F Pressure Window"
						pr.Enabled = true
					else
						pr.ActionText = "Shatter Window"
						pr.ObjectText = "2F Breach Escape"
						pr.Enabled = not isProtected
					end
				else
					prunePromptList(entry.BreachPrompts, i)
				end
			end
		end
	end
end)

-- === LOCAL 60FPS TSUNAMI WAVE RENDERER (StreamingEnabled = true immune!) ===
local TIER_FOAM_COLORS: {[string]: ColorSequence} = {}
for tierId, tierDef in TsunamiConfig.Tiers do
	TIER_FOAM_COLORS[tierId] = ColorSequence.new(tierDef.CrestColor, tierDef.Color)
end
local lastTelegraphedWaveId = -1

local playerGui = player:WaitForChild("PlayerGui")
local oldOverlay = playerGui:FindFirstChild("TsunamiFeedbackOverlay")
if oldOverlay then oldOverlay:Destroy() end
local oldBannerOverlay = playerGui:FindFirstChild("TsunamiBannerOverlay")
if oldBannerOverlay then oldBannerOverlay:Destroy() end

local feedbackGui = Instance.new("ScreenGui")
feedbackGui.Name = "TsunamiFeedbackOverlay"
feedbackGui.IgnoreGuiInset = true
feedbackGui.ScreenInsets = Enum.ScreenInsets.None
feedbackGui.ResetOnSpawn = false
feedbackGui.DisplayOrder = 15
feedbackGui.Parent = playerGui

local bannerGui = Instance.new("ScreenGui")
bannerGui.Name = "TsunamiBannerOverlay"
bannerGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
bannerGui.ClipToDeviceSafeArea = true
bannerGui.ResetOnSpawn = false
bannerGui.DisplayOrder = 16
bannerGui.Parent = playerGui

local surgeTint = Instance.new("Frame")
surgeTint.Name = "SurgeTint"
surgeTint.Size = UDim2.fromScale(1, 1)
surgeTint.BackgroundColor3 = Color3.fromRGB(0, 220, 255)
surgeTint.BackgroundTransparency = 1
surgeTint.BorderSizePixel = 0
surgeTint.Active = false
surgeTint.Parent = feedbackGui

-- Lightweight edge warning glow (keeps center sightline 100% clear on mobile!)
local edgeGlow = Instance.new("Frame")
edgeGlow.Name = "TsunamiEdgeGlow"
edgeGlow.AnchorPoint = Vector2.new(0.5, 0.5)
edgeGlow.Position = UDim2.fromScale(0.5, 0.5)
edgeGlow.Size = UDim2.new(1, -12, 1, -12)
edgeGlow.BackgroundTransparency = 1
edgeGlow.BorderSizePixel = 0
edgeGlow.Active = false
edgeGlow.Parent = feedbackGui

local edgeCorner = Instance.new("UICorner")
edgeCorner.CornerRadius = UDim.new(0, 8)
edgeCorner.Parent = edgeGlow

local edgeGlowStroke = Instance.new("UIStroke")
edgeGlowStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
edgeGlowStroke.Thickness = 6
edgeGlowStroke.Color = Color3.fromRGB(0, 220, 255)
edgeGlowStroke.Transparency = 1
edgeGlowStroke.Parent = edgeGlow

local impactBanner = Instance.new("TextLabel")
impactBanner.Name = "ImpactBanner"
impactBanner.AnchorPoint = Vector2.new(0.5, 0.5)
impactBanner.Size = UDim2.fromScale(0.72, 0.11)
impactBanner.Position = UDim2.fromScale(0.5, 0.36)
impactBanner.BackgroundTransparency = 1
impactBanner.Font = Enum.Font.GothamBlack
impactBanner.Text = ""
impactBanner.TextColor3 = Color3.fromRGB(255, 255, 255)
impactBanner.TextStrokeColor3 = Color3.fromRGB(14, 18, 32)
impactBanner.TextStrokeTransparency = 0.1
impactBanner.TextScaled = true
impactBanner.Visible = false
impactBanner.Parent = bannerGui

local impactBannerSizeConstraint = Instance.new("UISizeConstraint")
impactBannerSizeConstraint.MinSize = Vector2.new(220, 34)
impactBannerSizeConstraint.MaxSize = Vector2.new(900, 74)
impactBannerSizeConstraint.Parent = impactBanner

local impactBannerScale = Instance.new("UIScale")
impactBannerScale.Scale = 1
impactBannerScale.Parent = impactBanner

local impactBannerConstraint = Instance.new("UITextSizeConstraint")
impactBannerConstraint.MinTextSize = 14
impactBannerConstraint.MaxTextSize = 38
impactBannerConstraint.Parent = impactBanner

local oldBlur = Lighting:FindFirstChild("TsunamiBlur")
if oldBlur then oldBlur:Destroy() end
local tsunamiBlur = Instance.new("BlurEffect")
tsunamiBlur.Name = "TsunamiBlur"
tsunamiBlur.Size = 0
tsunamiBlur.Parent = Lighting

local impactOverlayUntil = 0
local drownOverlayActive = false
local washToken = 0
local currentWashLV: LinearVelocity? = nil
local currentWashAtt: Attachment? = nil
local activeFovTween: Tween? = nil
local activeBannerTween: Tween? = nil
local shakeTrauma = 0
local desiredWaveRumble = 0
local lastAppliedCamOffset = Vector3.zero
local lastFoamTier = ""
local cachedHoloEgg: Model? = nil
local cachedHoloInner: BasePart? = nil
local cachedHoloOuter: BasePart? = nil
local cachedHoloBaseCF: CFrame? = nil

local function playFovTween(targetFov: number, duration: number)
	local cam = workspace.CurrentCamera
	if not cam then return end
	if activeFovTween then
		activeFovTween:Cancel()
		activeFovTween = nil
	end
	local tw = TweenService:Create(cam, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FieldOfView = targetFov,
	})
	activeFovTween = tw
	tw:Play()
end

local function addCameraTrauma(amount: number)
	shakeTrauma = math.min(1, shakeTrauma + amount)
end

local function updateCameraShake(hum: Humanoid?, now: number, dt: number)
	if shakeTrauma > 0 then
		shakeTrauma = math.max(0, shakeTrauma - dt * 1.9)
	end
	local amp = math.max(desiredWaveRumble, shakeTrauma * shakeTrauma * 0.68)
	if not hum then
		lastAppliedCamOffset = Vector3.zero
		return
	end
	if amp > 0.004 then
		-- Smooth harmonic rumble feels weighty & comfortable on mobile (no harsh white-noise jitter)
		local ox = (math.sin(now * 26) * 0.6 + math.cos(now * 41) * 0.4) * amp
		local oy = (math.cos(now * 31) * 0.65 + math.sin(now * 19) * 0.35) * amp * 0.62
		local off = Vector3.new(ox, oy, 0)
		hum.CameraOffset = off
		lastAppliedCamOffset = off
	elseif lastAppliedCamOffset ~= Vector3.zero then
		hum.CameraOffset = Vector3.zero
		lastAppliedCamOffset = Vector3.zero
	end
end

local function clearWashConstraints()
	if currentWashLV and currentWashLV.Parent then currentWashLV:Destroy() end
	if currentWashAtt and currentWashAtt.Parent then currentWashAtt:Destroy() end
	currentWashLV = nil
	currentWashAtt = nil
end

local cachedOmegaCore: Model? = nil
local cachedOmegaInner: BasePart? = nil
local cachedOmegaOuter: BasePart? = nil
local cachedOmegaBaseCF: CFrame? = nil
local HOLO_CULL_DIST_SQ = 250 * 250
local lastHoloLookupAt = -10
local lastOmegaLookupAt = -10

local function updateHoloEgg(now: number)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or nil

	if not cachedHoloEgg or not cachedHoloEgg.Parent then
		if (now - lastHoloLookupAt) >= 1.0 then
			lastHoloLookupAt = now
			local world = workspace:FindFirstChild("World")
			local z6 = world and world:FindFirstChild("Zone6_SingularityVault")
			local egg = z6 and z6:FindFirstChild("Zone6GiantHoloEgg")
			if egg and egg:IsA("Model") and egg.PrimaryPart then
				cachedHoloEgg = egg
				cachedHoloInner = egg:FindFirstChild("InnerRing") :: BasePart?
				cachedHoloOuter = egg:FindFirstChild("OuterRing") :: BasePart?
				cachedHoloBaseCF = egg.PrimaryPart.CFrame
			end
		end
	end
	if cachedHoloEgg and cachedHoloBaseCF and cachedHoloEgg.PrimaryPart then
		local delta = camPos and (cachedHoloBaseCF.Position - camPos) or nil
		if not delta or (delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z) <= HOLO_CULL_DIST_SQ then
			local bobY = math.sin(now * 1.4) * 3.5
			local centerCF = CFrame.new(cachedHoloBaseCF.Position + Vector3.new(0, bobY, 0))
			cachedHoloEgg.PrimaryPart.CFrame = centerCF * CFrame.Angles(0, now * 0.65, 0)
			if cachedHoloInner and cachedHoloInner.Parent then
				cachedHoloInner.CFrame = centerCF * CFrame.Angles(math.rad(28), now * 1.35, 0)
			end
			if cachedHoloOuter and cachedHoloOuter.Parent then
				cachedHoloOuter.CFrame = centerCF * CFrame.Angles(math.rad(-24), -now * 0.95, math.rad(18))
			end
		end
	end

	-- Animate Zone 16 Grand Summit Omega Core
	if not cachedOmegaCore or not cachedOmegaCore.Parent then
		if (now - lastOmegaLookupAt) >= 1.0 then
			lastOmegaLookupAt = now
			local world = workspace:FindFirstChild("World")
			local z16 = world and world:FindFirstChild("Zone16_OmegaApex")
			local oc = z16 and z16:FindFirstChild("Zone16OmegaCore")
			if oc and oc:IsA("Model") and oc.PrimaryPart then
				cachedOmegaCore = oc
				cachedOmegaInner = oc:FindFirstChild("InnerRing") :: BasePart?
				cachedOmegaOuter = oc:FindFirstChild("OuterRing") :: BasePart?
				cachedOmegaBaseCF = oc.PrimaryPart.CFrame
			end
		end
	end
	if cachedOmegaCore and cachedOmegaBaseCF and cachedOmegaCore.PrimaryPart then
		local delta = camPos and (cachedOmegaBaseCF.Position - camPos) or nil
		if not delta or (delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z) <= HOLO_CULL_DIST_SQ then
			local bobY = math.sin(now * 1.6) * 4.0
			local centerCF = CFrame.new(cachedOmegaBaseCF.Position + Vector3.new(0, bobY, 0))
			cachedOmegaCore.PrimaryPart.CFrame = centerCF * CFrame.Angles(0, now * 0.85, 0)
			if cachedOmegaInner and cachedOmegaInner.Parent then
				cachedOmegaInner.CFrame = centerCF * CFrame.Angles(math.rad(28), now * 1.6, math.rad(90))
			end
			if cachedOmegaOuter and cachedOmegaOuter.Parent then
				cachedOmegaOuter.CFrame = centerCF * CFrame.Angles(math.rad(-24), -now * 1.15, math.rad(90))
			end
		end
	end
end

local function resetWaveFeedbackVisuals()
	local hadWash = (currentWashLV ~= nil) or drownOverlayActive
	washToken += 1
	drownOverlayActive = false
	impactOverlayUntil = 0
	shakeTrauma = 0
	desiredWaveRumble = 0
	guideHidden = true
	currentGuidePos = nil
	currentGuideRingY = 0.18
	if activeFovTween then
		activeFovTween:Cancel()
		activeFovTween = nil
	end
	if activeBannerTween then
		activeBannerTween:Cancel()
		activeBannerTween = nil
	end
	surgeTint.BackgroundTransparency = 1
	edgeGlowStroke.Transparency = 1
	impactBanner.Visible = false
	impactBannerScale.Scale = 1
	tsunamiBlur.Size = 0
	clearWashConstraints()
	if hadWash then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 and hum.PlatformStand then
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
	if lastAppliedCamOffset ~= Vector3.zero then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then hum.CameraOffset = Vector3.zero end
		lastAppliedCamOffset = Vector3.zero
	end
	local cam = workspace.CurrentCamera
	if cam then
		cam.FieldOfView = baseFieldOfView
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and (cam.CameraType == Enum.CameraType.Scriptable or cam.CameraType == Enum.CameraType.Fixed) then
			cam.CameraType = Enum.CameraType.Custom
			cam.CameraSubject = hum
		end
	end
end

player.CharacterAdded:Connect(function()
	resetWaveFeedbackVisuals()
end)

local function showImpactBanner(text: string, color: Color3, duration: number)
	impactBanner.Text = text
	impactBanner.TextColor3 = color
	impactBanner.TextTransparency = 0
	impactBanner.TextStrokeTransparency = 0.1
	impactBanner.Visible = true
	if activeBannerTween then
		activeBannerTween:Cancel()
		activeBannerTween = nil
	end
	impactBannerScale.Scale = 1.22
	local tw = TweenService:Create(impactBannerScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	})
	activeBannerTween = tw
	tw:Play()
	impactOverlayUntil = math.max(impactOverlayUntil, os.clock() + duration)
end

local function applyClientWashBack(tier: any, info: any)
	local mode = (typeof(info) == "table" and info.Mode) or "WashBack"
	local pushX = (typeof(info) == "table" and tonumber(info.PushX)) or 0
	local pushY = (typeof(info) == "table" and tonumber(info.PushY)) or tier.KnockbackY
	local pushZ = (typeof(info) == "table" and tonumber(info.PushZ)) or tier.KnockbackZ
	local tumble = (typeof(info) == "table" and tonumber(info.Tumble)) or tier.TumbleSeconds or 1.15
	local carry = (typeof(info) == "table" and tonumber(info.Carry)) or tier.CarrySeconds or 0.9

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?

	washToken += 1
	local myToken = washToken

	if mode == "DrownKO" then
		drownOverlayActive = true
		surgeTint.BackgroundColor3 = Color3.fromRGB(28, 6, 10)
		surgeTint.BackgroundTransparency = 0.28
		edgeGlowStroke.Color = tier.Color
		edgeGlowStroke.Transparency = 0.06
		tsunamiBlur.Size = 18
		addCameraTrauma(0.95)
		showImpactBanner("PURGED BY OVERDRIVE SCAN!", tier.CrestColor, 2.5)
		playFovTween(60, 0.22)
		-- Failsafe: guarantee blackout overlay/FOV can never stay stuck if respawn is delayed
		task.delay(4.0, function()
			if washToken == myToken and drownOverlayActive then
				resetWaveFeedbackVisuals()
			end
		end)
		return
	end

	-- WashBack (EMP SWEEP) or HeavySlam (BLACKOUT PURGE)
	surgeTint.BackgroundColor3 = tier.ShellColor:Lerp(tier.Color, 0.34)
	surgeTint.BackgroundTransparency = (mode == "HeavySlam") and 0.44 or 0.52
	edgeGlowStroke.Color = tier.CrestColor
	edgeGlowStroke.Transparency = 0.08
	tsunamiBlur.Size = (mode == "HeavySlam") and 12 or 8
	addCameraTrauma((mode == "HeavySlam") and 0.85 or 0.65)
	showImpactBanner(
		(mode == "HeavySlam") and "HIT BY BLACKOUT PURGE!" or "SWEPT BY EMP SWEEP!",
		tier.CrestColor,
		tumble + 0.35
	)

	playFovTween((mode == "HeavySlam") and 85 or 81, 0.14)
	task.delay(0.42, function()
		if washToken == myToken then
			playFovTween(baseFieldOfView, (mode == "HeavySlam") and 0.55 or 0.48)
		end
	end)

	if not hum or not root or hum.Health <= 0 then return end

	clearWashConstraints()
	hum.PlatformStand = true

	-- Crisp EMP static spark burst (capped to shared mobile particle budget)
	if activeParticlePops < MAX_PARTICLE_POPS then
		activeParticlePops += 1
		local splash = Instance.new("ParticleEmitter")
		splash.Name = "EMPHitSparks"
		splash.Color = TIER_FOAM_COLORS[tier.Id] or ColorSequence.new(tier.CrestColor, tier.Color)
		splash.LightEmission = 0.55
		splash.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0)})
		splash.Rate = 20
		splash.Speed = NumberRange.new(12, 26)
		splash.Lifetime = NumberRange.new(0.20, 0.42)
		splash.SpreadAngle = Vector2.new(180, 180)
		splash.Parent = root
		splash:Emit(20)
		task.delay(math.max(0.25, carry * 0.85), function()
			if splash.Parent then splash.Enabled = false end
		end)
		local splashLife = tumble + 0.2
		Debris:AddItem(splash, splashLife)
		task.delay(splashLife, function()
			activeParticlePops = math.max(0, activeParticlePops - 1)
		end)
	end

	local att = Instance.new("Attachment")
	att.Name = "TsunamiWashAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "TsunamiWashLV"
	lv.Attachment0 = att
	lv.MaxForce = 5e4
	lv.VectorVelocity = Vector3.new(pushX, pushY, pushZ)
	lv.Parent = root
	currentWashAtt = att
	currentWashLV = lv

	root.AssemblyAngularVelocity = Vector3.new(10, (math.random() - 0.5) * 8, (math.random() - 0.5) * 10)

	-- Phase 2: skimming hydraulic surf current down the track
	task.delay(0.24, function()
		if washToken ~= myToken then return end
		if lv and lv.Parent then
			lv.VectorVelocity = Vector3.new(pushX * 0.45, -8, pushZ * 0.92)
		end
	end)

	-- Release velocity push after carry duration
	task.delay(math.max(0.3, carry), function()
		if washToken ~= myToken then return end
		clearWashConstraints()
	end)

	-- Recover upright control after tumble
	task.delay(math.max(0.4, tumble), function()
		if washToken ~= myToken then return end
		clearWashConstraints()
		local cHum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local cRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if cRoot then cRoot.AssemblyAngularVelocity = Vector3.zero end
		if cHum and cHum.Health > 0 then
			cHum.PlatformStand = false
			cHum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

local waveModel: Model? = nil
local waveCore: Part? = nil
local waveShell: Part? = nil
local waveCrest: Part? = nil
local waveBaseFoam: Part? = nil
local waveTrailCrest: Part? = nil
local waveTrailBase: Part? = nil
local waveEmitterZone: Part? = nil
local waveScanLines: {Part} = {}
local waveFoamEmitter: ParticleEmitter? = nil
local safeLinePulse: Part? = nil

local function makeWavePart(name: string, parent: Instance, mat: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	if shape then p.Shape = shape end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = mat
	p.Transparency = 1
	p.Parent = parent
	return p
end

local function ensureClientWaveRig()
	local cam = workspace.CurrentCamera
	if not cam then return end
	if waveModel and waveModel.Parent == cam then return end
	if waveModel then waveModel:Destroy() end

	local m = Instance.new("Model")
	m.Name = "ClientEMPSweepWall"
	m.Parent = cam
	waveModel = m

	local track = TsunamiConfig.Track
	local w = track.HalfWidth * 2 + 12
	local defaultFront, defaultBack = TsunamiConfig.GetWaveHalfExtents("Aqua")
	local defaultTotal = defaultFront + defaultBack

	-- 90/8/2 EMP Scanner Wall: dark obsidian matte containment core + ForceField laser grid + sharp neon front/back scan rails
	waveCore = makeWavePart("ContainmentCore", m, Enum.Material.SmoothPlastic)
	waveCore.Size = Vector3.new(w, track.WaveHeight, math.max(4, defaultTotal - 2.0))

	waveShell = makeWavePart("EnergyGridShell", m, Enum.Material.ForceField)
	waveShell.Size = Vector3.new(w + 2, track.WaveHeight + 2, defaultTotal)

	waveCrest = makeWavePart("TopScanRail", m, Enum.Material.Neon, Enum.PartType.Block)
	waveCrest.Size = Vector3.new(w + 4, 2.2, 2.4)

	waveBaseFoam = makeWavePart("GroundScanEdge", m, Enum.Material.Neon)
	waveBaseFoam.Size = Vector3.new(w + 6, 1.4, 2.6)

	waveTrailCrest = makeWavePart("TrailTopRail", m, Enum.Material.Neon, Enum.PartType.Block)
	waveTrailCrest.Size = Vector3.new(w + 4, 2.2, 2.4)

	waveTrailBase = makeWavePart("TrailGroundEdge", m, Enum.Material.Neon)
	waveTrailBase.Size = Vector3.new(w + 6, 1.4, 2.6)

	waveEmitterZone = makeWavePart("EMPStaticZone", m, Enum.Material.SmoothPlastic)
	waveEmitterZone.Size = Vector3.new(w, 14, defaultTotal)

	table.clear(waveScanLines)
	for i = 1, 3 do
		local bar = makeWavePart("ScanLine_" .. i, m, Enum.Material.Neon)
		bar.Size = Vector3.new(w + 5, 1.15, 1.4)
		table.insert(waveScanLines, bar)
	end

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "EMPStatic"
	pe.Enabled = false
	pe.Rate = 42
	pe.LightEmission = 0.55
	pe.Speed = NumberRange.new(14, 28)
	pe.Lifetime = NumberRange.new(0.20, 0.42)
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0)})
	pe.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 1)})
	pe.SpreadAngle = Vector2.new(40, 40)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.Parent = waveEmitterZone
	waveFoamEmitter = pe
	lastFoamTier = ""

	safeLinePulse = makeWavePart("SafeLinePulse", m, Enum.Material.Neon)
	safeLinePulse.Size = Vector3.new(track.HalfWidth * 2, 1.0, 2.6)
	safeLinePulse.CFrame = CFrame.new(track.CenterX, 0.7, track.EndZ)
end

local function hideClientWave()
	if waveCore then waveCore.Transparency = 1 end
	if waveShell then waveShell.Transparency = 1 end
	if waveCrest then waveCrest.Transparency = 1 end
	if waveBaseFoam then waveBaseFoam.Transparency = 1 end
	if waveTrailCrest then waveTrailCrest.Transparency = 1 end
	if waveTrailBase then waveTrailBase.Transparency = 1 end
	for _, bar in waveScanLines do
		bar.Transparency = 1
	end
	if safeLinePulse then safeLinePulse.Transparency = 1 end
	if waveFoamEmitter and waveFoamEmitter.Enabled then waveFoamEmitter.Enabled = false end
	desiredWaveRumble = 0
end

local function decayWaveOverlays(dt: number)
	if not drownOverlayActive and os.clock() >= impactOverlayUntil then
		if surgeTint.BackgroundTransparency < 0.995 then
			surgeTint.BackgroundTransparency = math.min(1, surgeTint.BackgroundTransparency + dt * 2.4)
		end
		if tsunamiBlur.Size > 0.05 then
			tsunamiBlur.Size = math.max(0, tsunamiBlur.Size - dt * 32)
		end
		if impactBanner.Visible then
			impactBanner.TextTransparency = math.min(1, impactBanner.TextTransparency + dt * 5.0)
			impactBanner.TextStrokeTransparency = math.min(1, impactBanner.TextStrokeTransparency + dt * 5.0)
			if impactBanner.TextTransparency >= 0.98 then
				impactBanner.Visible = false
			end
		end
	end
end

local function updateClientWave(root: BasePart?, hum: Humanoid?, dt: number)
	local st = tsunamiState
	if not st then
		hideClientWave()
		if not drownOverlayActive and edgeGlowStroke.Transparency < 0.995 then
			edgeGlowStroke.Transparency = math.min(1, edgeGlowStroke.Transparency + dt * 3.0)
		end
		decayWaveOverlays(dt)
		return
	end

	ensureClientWaveRig()
	local wc, ws, wcr, wbf = waveCore, waveShell, waveCrest, waveBaseFoam
	local wtr, wte, wez, slp = waveTrailCrest, waveTrailBase, waveEmitterZone, safeLinePulse
	if not wc or not ws or not wcr or not wbf or not wtr or not wte or not wez or not slp then return end

	local tier = TsunamiConfig.Tiers[st.WaveType] or TsunamiConfig.Tiers.Aqua
	local track = TsunamiConfig.Track
	local halfFront, halfBack = TsunamiConfig.GetWaveHalfExtents(st.WaveType)
	local totalZ = halfFront + halfBack
	local now = workspace:GetServerTimeNow()
	local w = track.HalfWidth * 2 + 12
	local playerZ = root and root.Position.Z or 0
	local curShelter = root and TsunamiConfig.FindContainingShelter(root.Position) or nil
	local inShelter = (curShelter ~= nil) and not isDomeCurrentlyDisabled(curShelter.Id)
	local wantEdgeGlowTrans = 1
	local wantEdgeGlowColor = tier.Color

	if st.Phase == "Telegraph" then
		local elapsed = math.max(0, now - (st.TelegraphStartTime or now))
		local alpha = math.clamp(elapsed / track.TelegraphSeconds, 0, 1)
		local easedRise = 1 - (1 - alpha) * (1 - alpha)
		local pulseRate = (alpha > 0.7) and 18 or 10
		local pulse = 0.5 + 0.5 * math.sin(now * pulseRate)
		local h = 18 + (track.WaveHeight - 18) * easedRise
		local z = st.StartZ or track.StartZ
		local frontZ = z + halfFront
		local backZ = z - halfBack
		local centerZ = z + (halfFront - halfBack) * 0.5
		local fyFront = TsunamiConfig.GetFloorYAtZ(frontZ)
		local fyBack = TsunamiConfig.GetFloorYAtZ(backZ)
		local fy = math.min(fyFront, fyBack)
		local emitH = math.min(h, 14)

		wc.Color = tier.ShellColor
		wc.Size = Vector3.new(w, h, math.max(4, totalZ - 2.0))
		wc.CFrame = CFrame.new(track.CenterX, fy + h * 0.5, centerZ)
		wc.Transparency = 0.34 + (1 - easedRise) * 0.28

		ws.Color = tier.Color
		ws.Size = Vector3.new(w + 2, h + 2, totalZ)
		ws.CFrame = CFrame.new(track.CenterX, fy + h * 0.5, centerZ)
		ws.Transparency = 0.50

		wcr.Color = tier.CrestColor
		wcr.Size = Vector3.new(w + 4, 2.2, 2.4)
		wcr.CFrame = CFrame.new(track.CenterX, fy + h, frontZ - 1.2)
		wcr.Transparency = 0.14 + pulse * 0.18

		wbf.Color = tier.Color
		wbf.Size = Vector3.new(w + 6, 1.4, 2.6)
		wbf.CFrame = CFrame.new(track.CenterX, fyFront + 0.9, frontZ - 1.3)
		wbf.Transparency = 0.16 + pulse * 0.20

		wtr.Color = tier.CrestColor
		wtr.Size = Vector3.new(w + 4, 2.2, 2.4)
		wtr.CFrame = CFrame.new(track.CenterX, fy + h, backZ + 1.2)
		wtr.Transparency = 0.18 + pulse * 0.18

		wte.Color = tier.CrestColor
		wte.Size = Vector3.new(w + 6, 1.4, 2.6)
		wte.CFrame = CFrame.new(track.CenterX, fyBack + 0.9, backZ + 1.3)
		wte.Transparency = 0.16 + pulse * 0.18

		wez.Size = Vector3.new(w, emitH, totalZ)
		wez.CFrame = CFrame.new(track.CenterX, fy + emitH * 0.5, centerZ)

		local barSpan = math.max(6, h - 6)
		for i, bar in waveScanLines do
			local frac = (now * 0.55 + (i - 1) / #waveScanLines) % 1
			local barZ = (i == 1) and (frontZ - 0.7) or ((i == 2) and centerZ or (backZ + 0.7))
			bar.Color = (i == 2) and tier.Color or tier.CrestColor
			bar.CFrame = CFrame.new(track.CenterX, fy + 3 + frac * barSpan, barZ)
			bar.Transparency = 0.22 + (1 - easedRise) * 0.35
		end

		slp.Color = tier.Color
		slp.CFrame = CFrame.new(track.CenterX, 0.7, track.EndZ)
		slp.Transparency = (alpha > 0.7) and (0.14 + pulse * 0.52) or (0.28 + pulse * 0.42)

		if waveFoamEmitter then
			if lastFoamTier ~= tier.Id then
				lastFoamTier = tier.Id
				waveFoamEmitter.Color = TIER_FOAM_COLORS[tier.Id] or ColorSequence.new(tier.CrestColor, tier.Color)
			end
			local nearWave = math.abs(playerZ - frontZ) <= 550
			if waveFoamEmitter.Enabled ~= nearWave then
				waveFoamEmitter.Enabled = nearWave
			end
		end

		if root and playerZ < -120 then
			if inShelter then
				wantEdgeGlowColor = Color3.fromRGB(64, 255, 178)
				wantEdgeGlowTrans = 0.72
				desiredWaveRumble = 0
			else
				wantEdgeGlowTrans = 0.52 + pulse * 0.32
				desiredWaveRumble = (alpha > 0.65) and 0.06 or 0
			end
		else
			desiredWaveRumble = 0
		end
		decayWaveOverlays(dt)

	elseif st.Phase == "Active" then
		local waveZ = TsunamiConfig.ComputeWaveZ(st.StartZ or track.StartZ, st.StartTime or now, st.Speed or tier.Speed, now)
		local fadeStartZ = track.EndZ + halfBack - 16
		local fadeEndZ = track.EndZ + halfBack + 16
		if waveZ > fadeEndZ then
			hideClientWave()
			if not drownOverlayActive and edgeGlowStroke.Transparency < 0.995 then
				edgeGlowStroke.Transparency = math.min(1, edgeGlowStroke.Transparency + dt * 3.0)
			end
			decayWaveOverlays(dt)
			return
		end

		local frontZ = waveZ + halfFront
		local backZ = waveZ - halfBack
		local centerZ = waveZ + (halfFront - halfBack) * 0.5
		local elapsedActive = math.max(0, now - (st.StartTime or now))
		local launchSwell = (elapsedActive < 0.6) and (math.sin((elapsedActive / 0.6) * math.pi) * 0.1) or 0
		local fade = 0
		if waveZ > fadeStartZ then
			fade = math.clamp((waveZ - fadeStartZ) / (fadeEndZ - fadeStartZ), 0, 1)
		end
		local h = track.WaveHeight * (1 - fade * 0.75) * (1 + launchSwell)
		local fyFront = TsunamiConfig.GetFloorYAtZ(frontZ)
		local fyBack = TsunamiConfig.GetFloorYAtZ(backZ)
		local fy = math.min(fyFront, fyBack)
		local emitH = math.min(h, 14)
		local scanRate = (tier.Id == "Gold") and 1.85 or ((tier.Id == "Void") and 1.25 or 0.85)
		local scanPulse = 0.5 + 0.5 * math.sin(now * ((tier.Id == "Gold") and 18 or 11))

		wc.Color = tier.ShellColor
		wc.Size = Vector3.new(w, h, math.max(4, totalZ - 2.0))
		wc.CFrame = CFrame.new(track.CenterX, fy + h * 0.5, centerZ)
		wc.Transparency = math.clamp(0.30 + fade * 0.70, 0, 1)

		ws.Color = tier.Color
		ws.Size = Vector3.new(w + 2, h + 2, totalZ)
		ws.CFrame = CFrame.new(track.CenterX, fy + h * 0.5, centerZ)
		ws.Transparency = math.clamp(0.50 + fade * 0.50, 0, 1)

		wcr.Color = tier.CrestColor
		wcr.Size = Vector3.new(w + 4, 2.2, 2.4)
		wcr.CFrame = CFrame.new(track.CenterX, fy + h * 0.99, frontZ - 1.2)
		wcr.Transparency = math.clamp(0.10 + scanPulse * 0.14 + fade * 0.76, 0, 1)

		wbf.Color = tier.Color
		wbf.Size = Vector3.new(w + 6, 1.4, 2.6)
		wbf.CFrame = CFrame.new(track.CenterX, fyFront + 0.9, frontZ - 1.3)
		wbf.Transparency = math.clamp(0.14 + scanPulse * 0.16 + fade * 0.70, 0, 1)

		wtr.Color = tier.CrestColor
		wtr.Size = Vector3.new(w + 4, 2.2, 2.4)
		wtr.CFrame = CFrame.new(track.CenterX, fy + h * 0.99, backZ + 1.2)
		wtr.Transparency = math.clamp(0.12 + scanPulse * 0.14 + fade * 0.74, 0, 1)

		wte.Color = tier.CrestColor
		wte.Size = Vector3.new(w + 6, 1.4, 2.6)
		wte.CFrame = CFrame.new(track.CenterX, fyBack + 0.9, backZ + 1.3)
		wte.Transparency = math.clamp(0.10 + scanPulse * 0.14 + fade * 0.76, 0, 1)

		wez.Size = Vector3.new(w, emitH, totalZ)
		wez.CFrame = CFrame.new(track.CenterX, fy + emitH * 0.5, centerZ)

		local barSpan = math.max(6, h - 6)
		for i, bar in waveScanLines do
			local frac = (now * scanRate + (i - 1) / #waveScanLines) % 1
			local barZ = (i == 1) and (frontZ - 0.7) or ((i == 2) and centerZ or (backZ + 0.7))
			bar.Color = (i == 2) and tier.Color or tier.CrestColor
			bar.CFrame = CFrame.new(track.CenterX, fy + 3 + frac * barSpan, barZ)
			bar.Transparency = math.clamp(0.18 + fade * 0.82, 0, 1)
		end

		slp.Color = tier.Color
		slp.CFrame = CFrame.new(track.CenterX, 0.7, track.EndZ)
		slp.Transparency = math.clamp(0.35 + fade * 0.65, 0, 1)

		if waveFoamEmitter then
			if lastFoamTier ~= tier.Id then
				lastFoamTier = tier.Id
				waveFoamEmitter.Color = TIER_FOAM_COLORS[tier.Id] or ColorSequence.new(tier.CrestColor, tier.Color)
			end
			local wallDist = math.max(0, backZ - playerZ, playerZ - frontZ)
			local wantFoam = (fade < 0.72) and (wallDist <= 550)
			if waveFoamEmitter.Enabled ~= wantFoam then
				waveFoamEmitter.Enabled = wantFoam
			end
		end

		local isSubmerged = false
		desiredWaveRumble = 0
		if hum and root and hum.Health > 0 then
			isSubmerged = TsunamiConfig.IsInTrackHitBounds(root.Position)
				and root.Position.Z >= backZ
				and root.Position.Z <= frontZ
				and root.Position.Y <= (TsunamiConfig.GetFloorYAtZ(root.Position.Z) + track.WaveHeight)
				and (not inShelter)
				and fade < 0.8

			if isSubmerged and not drownOverlayActive then
				local waveSpd = st.Speed or tier.Speed
				local curV = root.AssemblyLinearVelocity
				if curV.Z < waveSpd * 1.1 then
					root.AssemblyLinearVelocity = Vector3.new(curV.X, math.max(curV.Y, 6), waveSpd * 1.15)
				end
				surgeTint.BackgroundColor3 = tier.ShellColor:Lerp(tier.Color, 0.34)
				surgeTint.BackgroundTransparency = math.min(surgeTint.BackgroundTransparency, 0.56)
				tsunamiBlur.Size = math.max(tsunamiBlur.Size, 8)
				wantEdgeGlowTrans = 0.14
			end

			local dist = math.max(0, backZ - root.Position.Z, root.Position.Z - frontZ)
			if dist < 150 and fade < 0.9 then
				local atten = (1 - dist / 150) * (1 - fade)
				if inShelter then
					atten *= 0.25
					wantEdgeGlowColor = Color3.fromRGB(64, 255, 178)
					wantEdgeGlowTrans = 0.62
				elseif isSubmerged then
					atten = math.max(atten, 0.95)
				else
					wantEdgeGlowTrans = math.min(wantEdgeGlowTrans, 0.24 + (1 - atten) * 0.62)
				end
				desiredWaveRumble = atten * 0.46
			elseif inShelter and playerZ < track.EndZ + 4 and waveZ <= playerZ + halfBack + 4 then
				wantEdgeGlowColor = Color3.fromRGB(64, 255, 178)
				wantEdgeGlowTrans = 0.72
			end
		end

		if not isSubmerged then
			decayWaveOverlays(dt)
		end
	else
		hideClientWave()
		decayWaveOverlays(dt)
	end

	-- Smoothly blend edge glow border without snapping
	if not drownOverlayActive then
		if wantEdgeGlowTrans < 1 then
			edgeGlowStroke.Color = wantEdgeGlowColor
		end
		local glowAlpha = 1 - math.exp(-10 * dt)
		edgeGlowStroke.Transparency = edgeGlowStroke.Transparency + (wantEdgeGlowTrans - edgeGlowStroke.Transparency) * glowAlpha
		if edgeGlowStroke.Transparency > 0.992 and wantEdgeGlowTrans >= 0.999 then
			edgeGlowStroke.Transparency = 1
		end
	end
end

TsunamiSync.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then return end
	if payload.Phase ~= nil and typeof(payload.Phase) ~= "string" then return end
	if payload.WaveType ~= nil and typeof(payload.WaveType) ~= "string" then return end
	if payload.WaveId ~= nil and typeof(payload.WaveId) ~= "number" then return end
	if payload.StartZ ~= nil and typeof(payload.StartZ) ~= "number" then return end
	if payload.StartTime ~= nil and typeof(payload.StartTime) ~= "number" then return end
	if payload.TelegraphStartTime ~= nil and typeof(payload.TelegraphStartTime) ~= "number" then return end
	if payload.Speed ~= nil and typeof(payload.Speed) ~= "number" then return end
	local prevPhase = tsunamiState and tsunamiState.Phase or "Idle"
	tsunamiState = payload
	if payload.Phase == "Telegraph" and (payload.WaveId ~= lastTelegraphedWaveId or prevPhase ~= "Telegraph") then
		lastTelegraphedWaveId = payload.WaveId or -1
		clientBus:Fire("PlaySFX", payload.WaveType == "Gold" and "TsunamiGoldAlert" or "TsunamiTelegraph")
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			addCameraTrauma(payload.WaveType == "Gold" and 0.28 or 0.16)
		end
	end
end)

ShelterStateSync.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then return end
	shelterStates = payload
end)

local updateBossRigs: (number, number) -> ()

-- Update guide beam, tsunami wave, holo egg, shake & boss rigs each frame!
RunService.RenderStepped:Connect(function(rawDt: number)
	local dt = math.min(rawDt, 0.1)
	local now = os.clock()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?

	updateClientWave(root, hum, dt)
	updateCameraShake(hum, now, dt)
	updateHoloEgg(now)
	updateGuideBeam(root, hum, now, dt)
	if updateBossRigs then
		updateBossRigs(now, dt)
	end
end)

-- === FLOATING +$ CASH POPUP ===
local function spawnFloatingText(pos: Vector3, text: string, color: Color3?)
	if activeFloatingTexts >= MAX_FLOATING_TEXTS then return end
	activeFloatingTexts += 1

	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.5, 0.5, 0.5)
	p.Position = pos
	p.Parent = workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(5.5, 0, 1.8, 0)
	bb.AlwaysOnTop = true
	bb.Parent = p

	local lbl = Instance.new("TextLabel")
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.fromScale(0.5, 0.5)
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = text
	lbl.TextColor3 = color or Color3.fromRGB(60, 255, 145)
	lbl.TextStrokeTransparency = 0.15
	lbl.TextScaled = true
	lbl.Parent = bb

	local popScale = Instance.new("UIScale")
	popScale.Scale = 0.65
	popScale.Parent = lbl

	TweenService:Create(popScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	TweenService:Create(p, TweenInfo.new(1.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = pos + Vector3.new(0, 5.2, 0),
	}):Play()
	TweenService:Create(lbl, TweenInfo.new(1.05, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(p, 1.15)
	task.delay(1.15, function()
		activeFloatingTexts = math.max(0, activeFloatingTexts - 1)
	end)
end

FloatingCash.OnClientEvent:Connect(function(pos: Vector3, text: string)
	spawnFloatingText(pos, text, Color3.fromRGB(60, 255, 145))
end)

-- === BEAM HELPER ===
local function spawnQuickBeam(p1: Vector3, p2: Vector3, color: Color3, duration: number, thickness: number?)
	local dist = (p2 - p1).Magnitude
	if dist < 0.2 then return end
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.new(thickness or 0.5, thickness or 0.5, dist)
	part.CFrame = CFrame.lookAt((p1 + p2) * 0.5, p2)
	part.Parent = workspace
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Transparency = 1}):Play()
	Debris:AddItem(part, duration + 0.05)
end

-- === SHOCKWAVE RING HELPER ===
local function spawnBurstRing(center: Vector3, maxRadius: number, color: Color3, dur: number, easingStyle: Enum.EasingStyle?)
	if activeBurstRings >= MAX_BURST_RINGS then return end
	activeBurstRings += 1

	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.25
	ring.Size = Vector3.new(0.48, 3.6, 3.6)
	ring.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(dur, easingStyle or Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.28, maxRadius * 2, maxRadius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, dur + 0.05)
	task.delay(dur + 0.05, function()
		activeBurstRings = math.max(0, activeBurstRings - 1)
	end)
end

-- === METEOR STRIKE VFX ===
local function playMeteorStrike(impactPos: Vector3)
	if activeMeteorVfx >= MAX_METEOR_VFX then return end
	activeMeteorVfx += 1
	local released = false
	local function releaseMeteorBudget()
		if released then return end
		released = true
		activeMeteorVfx = math.max(0, activeMeteorVfx - 1)
	end

	local meteor = Instance.new("Part")
	meteor.Shape = Enum.PartType.Ball
	meteor.Anchored = true
	meteor.CanCollide = false
	meteor.CanQuery = false
	meteor.CanTouch = false
	meteor.CastShadow = false
	meteor.Material = Enum.Material.Neon
	meteor.Color = Color3.fromRGB(255, 168, 72)
	meteor.Size = Vector3.new(16, 16, 16)
	meteor.Position = impactPos + Vector3.new(130, 280, -110)
	meteor.Parent = workspace
	Debris:AddItem(meteor, 2.5)
	task.delay(2.55, releaseMeteorBudget)

	if activeParticlePops < MAX_PARTICLE_POPS then
		activeParticlePops += 1
		local trail = Instance.new("ParticleEmitter")
		trail.Color = ColorSequence.new(Color3.fromRGB(255, 220, 72), Color3.fromRGB(255, 58, 204))
		trail.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 10), NumberSequenceKeypoint.new(1, 0)})
		trail.Rate = 45
		trail.Lifetime = NumberRange.new(0.4, 0.75)
		trail.Parent = meteor
		task.delay(2.55, function()
			activeParticlePops = math.max(0, activeParticlePops - 1)
		end)
	end

	-- Brief sky flash beacon showing players across the whole map where the meteor is about to hit
	local telegraph = Instance.new("Part")
	telegraph.Shape = Enum.PartType.Cylinder
	telegraph.Anchored = true
	telegraph.CanCollide = false
	telegraph.CanQuery = false
	telegraph.CanTouch = false
	telegraph.CastShadow = false
	telegraph.Material = Enum.Material.Neon
	telegraph.Color = Color3.fromRGB(255, 80, 210)
	telegraph.Transparency = 0.65
	telegraph.Size = Vector3.new(280, 4.5, 4.5)
	telegraph.CFrame = CFrame.new(impactPos + Vector3.new(0, 140, 0)) * CFrame.Angles(0, 0, math.rad(90))
	telegraph.Parent = workspace
	local telegraphFading = false
	TweenService:Create(telegraph, TweenInfo.new(1.75), {Transparency = 0.25}):Play()
	task.delay(2.6, function()
		if not telegraphFading and telegraph.Parent then
			telegraph:Destroy()
		end
	end)

	local tw = TweenService:Create(meteor, TweenInfo.new(1.75, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = impactPos + Vector3.new(0, 4, 0),
	})
	tw:Play()
	tw.Completed:Connect(function()
		spawnBurstRing(impactPos + Vector3.new(0, 0.8, 0), 72, Color3.fromRGB(255, 85, 220), 1.2)
		spawnBurstRing(impactPos + Vector3.new(0, 1.5, 0), 46, Color3.fromRGB(255, 220, 60), 0.9)
		spawnParticlePop(impactPos + Vector3.new(0, 4, 0), Color3.fromRGB(255, 230, 95), Color3.fromRGB(255, 70, 200), 18, 42, 0.75)
		local pRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if pRoot then
			local d = (pRoot.Position - impactPos).Magnitude
			if d < 220 then
				addCameraTrauma((1 - d / 220) * 0.45)
			end
		end
		if telegraph.Parent then
			telegraphFading = true
			TweenService:Create(telegraph, TweenInfo.new(0.65), {Transparency = 1, Size = Vector3.new(280, 12, 12)}):Play()
			Debris:AddItem(telegraph, 0.7)
		end
		if meteor.Parent then meteor:Destroy() end
		releaseMeteorBudget()
	end)
end

-- === SECRET NEBULA AURORA SKY EVENT ===
local skyBurstToken = 0
local function playSecretSkyBurst()
	skyBurstToken += 1
	local myToken = skyBurstToken
	TweenService:Create(Lighting, TweenInfo.new(1.0), {
		Ambient = Color3.fromRGB(70, 200, 230),
		OutdoorAmbient = Color3.fromRGB(210, 90, 255),
	}):Play()
	task.delay(6.0, function()
		if skyBurstToken ~= myToken then return end
		-- Restore ambient matching synced Day/Night state (avoiding mid-tween ClockTime guessing)
		local target = currentIsNight and GameConfig.Lighting.Night or GameConfig.Lighting.Day
		TweenService:Create(Lighting, TweenInfo.new(1.5), {
			Ambient = target.Ambient,
			OutdoorAmbient = target.OutdoorAmbient,
		}):Play()
	end)
end

local function getPlayerPos(): Vector3?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position or nil
end

-- Forward-step onboarding pop cadence (triggers only on progression after initial join sync)
OnboardingSync.OnClientEvent:Connect(function(step: number, baseIdx: number)
	local prevStep = currentStep
	currentStep = step
	if baseIdx and baseIdx > 0 then
		myBaseIndex = baseIdx
	end
	if not onboardingInitialized then
		onboardingInitialized = true
		return
	end
	if step > prevStep then
		local pos = getPlayerPos()
		if pos then
			if step == 2 then
				if (os.clock() - lastRelicPickupAt) > 0.45 then
					spawnBurstRing(pos - Vector3.new(0, 1.5, 0), 10, Color3.fromRGB(72, 224, 255), 0.5)
					spawnParticlePop(pos, Color3.fromRGB(255, 224, 88), Color3.fromRGB(72, 224, 255), 10, 14, 0.45)
				end
			elseif step == 3 or step == 5 or step == 6 then
				spawnBurstRing(pos - Vector3.new(0, 1.5, 0), 12, Color3.fromRGB(60, 255, 145), 0.55)
				spawnParticlePop(pos, Color3.fromRGB(255, 228, 92), Color3.fromRGB(60, 255, 145), 12, 16, 0.5)
			elseif step == 7 then
				spawnBurstRing(pos - Vector3.new(0, 1.5, 0), 18, Color3.fromRGB(255, 220, 65), 0.8)
				spawnBurstRing(pos - Vector3.new(0, 1.0, 0), 11, Color3.fromRGB(60, 255, 145), 0.55)
				spawnParticlePop(pos, Color3.fromRGB(255, 238, 120), Color3.fromRGB(60, 255, 145), 16, 20, 0.65)
				spawnFloatingText(pos + Vector3.new(0, 4.5, 0), "READY TO EXPLORE!", Color3.fromRGB(255, 224, 78))
			end
		end
	end
end)

local MAX_RAID_HIGHLIGHTS = 6
local activeRaidCleanups: {() -> ()} = {}
local raidCleanupByThief: {[number]: () -> ()} = {}

local function showRaidTrackerOnThief(thiefUserId: number)
	local existingCleanup = raidCleanupByThief[thiefUserId]
	if existingCleanup then
		existingCleanup()
	end
	while #activeRaidCleanups >= MAX_RAID_HIGHLIGHTS do
		local oldest = table.remove(activeRaidCleanups, 1)
		if oldest then oldest() end
	end

	local thief = Players:GetPlayerByUserId(thiefUserId)
	local myRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local tChar = thief and thief.Character
	local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not tChar or not tRoot then return end

	local oldHl = tChar:FindFirstChild("RaidAlertHighlight")
	if oldHl then oldHl:Destroy() end
	local hl = Instance.new("Highlight")
	hl.Name = "RaidAlertHighlight"
	hl.FillColor = Color3.fromRGB(255, 45, 75)
	hl.FillTransparency = 0.45
	hl.OutlineColor = Color3.fromRGB(255, 220, 60)
	hl.OutlineTransparency = 0
	hl.Parent = tChar

	local beam: Beam? = nil
	local a0: Attachment? = nil
	local a1: Attachment? = nil
	if myRoot then
		a0 = Instance.new("Attachment")
		a0.Name = "RaidTrackStart"
		a0.Parent = myRoot
		a1 = Instance.new("Attachment")
		a1.Name = "RaidTrackEnd"
		a1.Parent = tRoot
		beam = Instance.new("Beam")
		beam.Name = "RaidAlertBeam"
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Width0 = 0.7
		beam.Width1 = 1.0
		beam.Segments = 4
		beam.FaceCamera = true
		beam.LightInfluence = 0
		beam.LightEmission = 0.55
		beam.TextureSpeed = 3.0
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 55, 85), Color3.fromRGB(255, 215, 65))
		beam.Parent = tChar
	end

	local cleaned = false
	local attrConn: RBXScriptConnection? = nil
	local thiefDestroyConn: RBXScriptConnection? = nil
	local myCharRemovingConn: RBXScriptConnection? = nil
	local function cleanup()
		if cleaned then return end
		cleaned = true
		if attrConn then attrConn:Disconnect(); attrConn = nil end
		if thiefDestroyConn then thiefDestroyConn:Disconnect(); thiefDestroyConn = nil end
		if myCharRemovingConn then myCharRemovingConn:Disconnect(); myCharRemovingConn = nil end
		if raidCleanupByThief[thiefUserId] == cleanup then
			raidCleanupByThief[thiefUserId] = nil
		end
		local idx = table.find(activeRaidCleanups, cleanup)
		if idx then table.remove(activeRaidCleanups, idx) end
		if hl.Parent then hl:Destroy() end
		if beam and beam.Parent then beam:Destroy() end
		if a0 and a0.Parent then a0:Destroy() end
		if a1 and a1.Parent then a1:Destroy() end
	end

	raidCleanupByThief[thiefUserId] = cleanup
	table.insert(activeRaidCleanups, cleanup)

	attrConn = tRoot:GetAttributeChangedSignal("CarryingStolen"):Connect(function()
		if tRoot:GetAttribute("CarryingStolen") ~= true then
			cleanup()
		end
	end)
	thiefDestroyConn = tChar.Destroying:Connect(cleanup)
	myCharRemovingConn = player.CharacterRemoving:Connect(function()
		if beam and beam.Parent then beam:Destroy(); beam = nil end
		if a0 and a0.Parent then a0:Destroy(); a0 = nil end
	end)

	task.delay(15, cleanup)
end

local empShoveToken = 0

-- === VFX EVENT DISPATCHER ===
VFXEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any)
	if kind == "OpenPanel" and clientBus then
		clientBus:Fire("OpenPanel", arg1)
	elseif kind == "RelicPickup" then
		local popPos = (typeof(arg1) == "Vector3" and arg1) or getPlayerPos()
		if popPos then
			local rarity = (typeof(arg2) == "string" and arg2) or "Common"
			local style = RELIC_PICKUP_STYLES[rarity] or RELIC_PICKUP_STYLES.Common
			lastRelicPickupAt = os.clock()
			spawnBurstRing(popPos + Vector3.new(0, 0.9, 0), style.Radius, style.Main, style.RingDur, Enum.EasingStyle.Exponential)
			spawnParticlePop(popPos + Vector3.new(0, 1.2, 0), style.Spark, style.Main, style.Count, style.ParticleSpeed, style.ParticleLife)
			addCameraTrauma(style.Trauma)
		end
	elseif kind == "DeRustStart" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 9.5, Color3.fromRGB(0, 255, 225), 0.65)
		spawnBurstRing(arg1 + Vector3.new(0, 2.2, 0), 5.5, Color3.fromRGB(220, 255, 255), 0.38)
		spawnParticlePop(arg1 + Vector3.new(0, 2.0, 0), Color3.fromRGB(0, 255, 225), Color3.fromRGB(220, 255, 255), 10, 14, 0.45)
	elseif kind == "DeRustComplete" and typeof(arg1) == "table" then
		if typeof(arg1.Position) == "Vector3" then
			local dp = arg1.Position
			spawnBurstRing(dp + Vector3.new(0, 2, 0), 16, Color3.fromRGB(255, 215, 65), 0.78)
			spawnBurstRing(dp + Vector3.new(0, 2.4, 0), 9, Color3.fromRGB(255, 250, 200), 0.38)
			spawnParticlePop(dp + Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 240, 120), Color3.fromRGB(255, 195, 45), 18, 22, 0.62)
			local myPos = getPlayerPos()
			if myPos and (myPos - dp).Magnitude < 40 then
				addCameraTrauma(0.16)
			end
		end
		if clientBus then
			clientBus:Fire("DeRustReveal", arg1)
		end
	elseif kind == "SecretSkyBurst" then
		playSecretSkyBurst()
	elseif kind == "MeteorStrike" and typeof(arg1) == "Vector3" then
		playMeteorStrike(arg1)
	elseif kind == "BossTelegraph" and typeof(arg1) == "Vector3" then
		local rad = tonumber(arg2) or 24
		local dur = tonumber(arg3) or 1.25
		spawnBurstRing(arg1 + Vector3.new(0, 0.45, 0), rad, Color3.fromRGB(255, 72, 64), math.min(dur, 1.35), Enum.EasingStyle.Quad)
	elseif kind == "GuardAlert" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 14, Color3.fromRGB(255, 55, 65), 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 6.5, 0), "! SPOTTED !", Color3.fromRGB(255, 75, 75))
	elseif kind == "BossShockwave" and typeof(arg1) == "Vector3" then
		local rad = tonumber(arg2) or 24
		spawnBurstRing(arg1 + Vector3.new(0, 0.65, 0), rad, Color3.fromRGB(255, 90, 35), 0.55, Enum.EasingStyle.Exponential)
		spawnBurstRing(arg1 + Vector3.new(0, 0.9, 0), rad * 0.55, Color3.fromRGB(255, 220, 75), 0.35, Enum.EasingStyle.Exponential)
		spawnParticlePop(arg1 + Vector3.new(0, 1.0, 0), Color3.fromRGB(255, 95, 45), Color3.fromRGB(255, 224, 84), 10, 22, 0.45)
		local myPos = getPlayerPos()
		if myPos then
			local d = (myPos - arg1).Magnitude
			if d < 55 then addCameraTrauma((1 - d / 55) * 0.35) end
		end
	elseif kind == "HazardHit" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1, 0), 11, Color3.fromRGB(255, 65, 85), 0.45)
	elseif kind == "StunSwing" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 9, Color3.fromRGB(0, 240, 255), 0.35)
		local swinger = (typeof(arg2) == "number" and Players:GetPlayerByUserId(arg2)) or Players.LocalPlayer
		local sChar = swinger and swinger.Character
		if sChar then
			local rUpper = sChar:FindFirstChild("RightUpperArm") or sChar:FindFirstChild("Right Arm")
			local rHand = (sChar:FindFirstChild("RightHand") or rUpper) :: BasePart?
			if rHand then
				local oldBaton = sChar:FindFirstChild("_StunBatonFX")
				if oldBaton then oldBaton:Destroy() end
				local gAssets = RS:FindFirstChild("AssetModels") and RS.AssetModels:FindFirstChild("Gadgets")
				local batonTpl = gAssets and gAssets:FindFirstChild("CyberStunBaton")
				local batonTargetCF = rHand.CFrame * CFrame.new(0, -1.25, -0.3) * CFrame.Angles(math.rad(90), 0, 0)
				if batonTpl then
					local batonModel = batonTpl:Clone() :: Model
					batonModel.Name = "_StunBatonFX"
					batonModel:PivotTo(batonTargetCF)
					local anchorPart: BasePart? = nil
					for _, d in batonModel:GetDescendants() do
						if d:IsA("BasePart") then
							d.Anchored = false
							d.CanCollide = false
							d.CanTouch = false
							d.CanQuery = false
							d.CastShadow = false
							d.Massless = true
							local weld = Instance.new("WeldConstraint")
							weld.Part0 = rHand
							weld.Part1 = d
							weld.Parent = d
							if not anchorPart then anchorPart = d end
						end
					end
					if anchorPart then
						local sparks = Instance.new("ParticleEmitter")
						sparks.Texture = "rbxassetid://241685484"
						sparks.Color = ColorSequence.new(Color3.fromRGB(180, 252, 255), Color3.fromRGB(0, 220, 255))
						sparks.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0)})
						sparks.LightEmission = 0.95
						sparks.Rate = 45
						sparks.Lifetime = NumberRange.new(0.12, 0.25)
						sparks.Speed = NumberRange.new(4, 10)
						sparks.SpreadAngle = Vector2.new(180, 180)
						sparks.Parent = anchorPart
					end
					batonModel.Parent = sChar
					Debris:AddItem(batonModel, 0.38)
				end
			end
		end
	elseif kind == "StunHit" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 12, Color3.fromRGB(255, 235, 60), 0.5)
		spawnParticlePop(arg1 + Vector3.new(0, 1.5, 0), Color3.fromRGB(0, 245, 255), Color3.fromRGB(255, 235, 60), 10, 16, 0.38)
		spawnFloatingText(arg1 + Vector3.new(0, 4, 0), "ZAPPED!", Color3.fromRGB(0, 245, 255))
	elseif kind == "GrappleZip" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
		spawnQuickBeam(arg1, arg2, Color3.fromRGB(0, 255, 235), 0.45, 0.45)
	elseif kind == "RaidAlert" and typeof(arg1) == "number" then
		showRaidTrackerOnThief(arg1)
	elseif kind == "StolenRelicReturned" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
		spawnQuickBeam(arg1, arg2, Color3.fromRGB(255, 215, 65), 0.7, 0.9)
		spawnBurstRing(arg2 + Vector3.new(0, 1.5, 0), 14, Color3.fromRGB(60, 255, 145), 0.7)
		spawnParticlePop(arg2 + Vector3.new(0, 2.0, 0), Color3.fromRGB(255, 224, 72), Color3.fromRGB(60, 255, 145), 12, 18, 0.52)
		spawnFloatingText(arg1 + Vector3.new(0, 4.5, 0), "LOOT RETURNED!", Color3.fromRGB(255, 215, 65))
	elseif kind == "ShieldLocked" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 14, Color3.fromRGB(45, 255, 145), 0.6)
		spawnParticlePop(arg1 + Vector3.new(0, 1.5, 0), Color3.fromRGB(45, 255, 145), Color3.fromRGB(190, 255, 220), 10, 16, 0.45)
	elseif kind == "JumpPadBoost" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 12, Color3.fromRGB(0, 255, 215), 0.5)
		spawnParticlePop(arg1 + Vector3.new(0, 1.0, 0), Color3.fromRGB(0, 255, 215), Color3.fromRGB(215, 255, 245), 8, 16, 0.4)
	elseif kind == "OverdriveBoost" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 22, Color3.fromRGB(255, 218, 72), 0.75)
		spawnBurstRing(arg1 + Vector3.new(0, 2.5, 0), 14, Color3.fromRGB(64, 226, 255), 0.6)
		spawnParticlePop(arg1 + Vector3.new(0, 2.0, 0), Color3.fromRGB(255, 224, 84), Color3.fromRGB(64, 226, 255), 14, 20, 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 5.5, 0), "OVERDRIVE +35% SPEED!", Color3.fromRGB(255, 224, 84))
	elseif kind == "UpgradeBought" then
		local pos = getPlayerPos()
		if pos then
			spawnBurstRing(pos, 11, Color3.fromRGB(45, 235, 120), 0.55)
			spawnParticlePop(pos + Vector3.new(0, 1.0, 0), Color3.fromRGB(60, 255, 145), Color3.fromRGB(255, 228, 92), 10, 16, 0.48)
			spawnFloatingText(pos + Vector3.new(0, 4, 0), "UPGRADED!", Color3.fromRGB(60, 255, 145))
		end
	elseif kind == "FusionComplete" then
		local pos = getPlayerPos()
		if pos then
			spawnBurstRing(pos, 16, Color3.fromRGB(185, 85, 255), 0.8)
			spawnBurstRing(pos + Vector3.new(0, 0.8, 0), 9.5, Color3.fromRGB(255, 225, 255), 0.42)
			spawnParticlePop(pos + Vector3.new(0, 1.5, 0), Color3.fromRGB(215, 115, 255), Color3.fromRGB(255, 230, 110), 14, 20, 0.58)
			spawnFloatingText(pos + Vector3.new(0, 4.5, 0), "FUSED!", Color3.fromRGB(215, 115, 255))
		end
	elseif kind == "SpinResult" then
		local pos = getPlayerPos()
		if pos then
			spawnBurstRing(pos, 15, Color3.fromRGB(255, 210, 55), 0.8)
			spawnParticlePop(pos + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 230, 80), Color3.fromRGB(255, 255, 220), 12, 18, 0.52)
			spawnFloatingText(pos + Vector3.new(0, 4.5, 0), "WIN: " .. tostring(arg1), Color3.fromRGB(255, 220, 65))
		end
	elseif kind == "RebirthBurst" then
		local pos = getPlayerPos()
		if pos then
			spawnBurstRing(pos, 26, Color3.fromRGB(255, 215, 55), 1.1)
			spawnBurstRing(pos + Vector3.new(0, 1.0, 0), 14, Color3.fromRGB(255, 248, 200), 0.55)
			spawnParticlePop(pos + Vector3.new(0, 2.0, 0), Color3.fromRGB(255, 240, 120), Color3.fromRGB(190, 95, 255), 20, 26, 0.72)
			addCameraTrauma(0.25)
		end
	elseif kind == "TsunamiHit" and typeof(arg1) == "Vector3" then
		local tier = typeof(arg2) == "string" and TsunamiConfig.Tiers[arg2] or TsunamiConfig.Tiers.Aqua
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 26, tier.Color, 0.75)
		spawnBurstRing(arg1 + Vector3.new(0, 2.5, 0), 16, tier.CrestColor, 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 5.5, 0), tier.HitMode == "DrownKO" and "PURGED!" or "EMP KNOCKBACK!", tier.CrestColor)
		applyClientWashBack(tier, arg3)
	elseif kind == "BountyClaimed" and typeof(arg1) == "Vector3" then
		local amt = tonumber(arg2)
		local label = amt and FormatUtil.Cash(amt) or tostring(arg2 or "")
		spawnBurstRing(arg1 + Vector3.new(0, 2.0, 0), 22, Color3.fromRGB(255, 218, 55), 0.75)
		spawnParticlePop(arg1 + Vector3.new(0, 2.2, 0), Color3.fromRGB(255, 224, 72), Color3.fromRGB(255, 250, 200), 12, 18, 0.5)
		spawnFloatingText(arg1 + Vector3.new(0, 6.0, 0), "BOUNTY +" .. label, Color3.fromRGB(255, 224, 72))
	elseif kind == "BountyLaunder" and typeof(arg1) == "Vector3" then
		local amt = tonumber(arg2)
		local label = amt and FormatUtil.Cash(amt) or tostring(arg2 or "")
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 20, Color3.fromRGB(60, 255, 145), 0.75)
		spawnBurstRing(arg1 + Vector3.new(0, 2.6, 0), 13, Color3.fromRGB(255, 218, 55), 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 5.5, 0), "LAUNDERED +" .. label, Color3.fromRGB(60, 255, 145))
	elseif kind == "BountyDroneHit" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.8, 0), 16, Color3.fromRGB(255, 58, 92), 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 5.2, 0), "ENFORCER ZAP! -20%", Color3.fromRGB(255, 88, 108))
	elseif kind == "BountyLaserTelegraph" and typeof(arg1) == "Vector3" then
		if activeLaserVfx < MAX_LASER_VFX then
			activeLaserVfx += 1
			local rad = tonumber(arg2) or 11
			local dur = tonumber(arg3) or 1.6
			local ring = Instance.new("Part")
			ring.Shape = Enum.PartType.Cylinder
			ring.Anchored = true
			ring.CanCollide = false
			ring.CanQuery = false
			ring.CanTouch = false
			ring.CastShadow = false
			ring.Material = Enum.Material.Neon
			ring.Color = Color3.fromRGB(255, 52, 92)
			ring.Transparency = 0.45
			ring.Size = Vector3.new(0.4, 3, 3)
			ring.CFrame = CFrame.new(arg1 + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
			ring.Parent = workspace
			TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.45, rad * 2, rad * 2),
				Transparency = 0.12,
				Color = Color3.fromRGB(255, 218, 55),
			}):Play()
			Debris:AddItem(ring, dur + 0.08)

			local lockLine = Instance.new("Part")
			lockLine.Shape = Enum.PartType.Cylinder
			lockLine.Anchored = true
			lockLine.CanCollide = false
			lockLine.CanQuery = false
			lockLine.CanTouch = false
			lockLine.CastShadow = false
			lockLine.Material = Enum.Material.Neon
			lockLine.Color = Color3.fromRGB(255, 52, 92)
			lockLine.Transparency = 0.65
			lockLine.Size = Vector3.new(180, 0.8, 0.8)
			lockLine.CFrame = CFrame.new(arg1 + Vector3.new(0, 90, 0)) * CFrame.Angles(0, 0, math.rad(90))
			lockLine.Parent = workspace
			Debris:AddItem(lockLine, dur + 0.05)
			task.delay(dur + 0.08, function()
				activeLaserVfx = math.max(0, activeLaserVfx - 1)
			end)
		end
	elseif kind == "BountyLaserStrike" and typeof(arg1) == "Vector3" then
		local rad = tonumber(arg2) or 11
		if activeLaserVfx < MAX_LASER_VFX then
			activeLaserVfx += 1
			local pillar = Instance.new("Part")
			pillar.Shape = Enum.PartType.Cylinder
			pillar.Anchored = true
			pillar.CanCollide = false
			pillar.CanQuery = false
			pillar.CanTouch = false
			pillar.CastShadow = false
			pillar.Material = Enum.Material.Neon
			pillar.Color = Color3.fromRGB(255, 42, 72)
			pillar.Transparency = 0.15
			pillar.Size = Vector3.new(220, rad * 1.1, rad * 1.1)
			pillar.CFrame = CFrame.new(arg1 + Vector3.new(0, 110, 0)) * CFrame.Angles(0, 0, math.rad(90))
			pillar.Parent = workspace
			TweenService:Create(pillar, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Transparency = 1,
				Size = Vector3.new(220, rad * 1.9, rad * 1.9),
			}):Play()
			Debris:AddItem(pillar, 0.5)
			task.delay(0.5, function()
				activeLaserVfx = math.max(0, activeLaserVfx - 1)
			end)
		end
		spawnBurstRing(arg1 + Vector3.new(0, 0.8, 0), rad * 1.5, Color3.fromRGB(255, 65, 85), 0.55)
		spawnBurstRing(arg1 + Vector3.new(0, 1.8, 0), rad * 0.95, Color3.fromRGB(255, 224, 72), 0.45)
		local myPos = getPlayerPos()
		if myPos then
			local d = (myPos - arg1).Magnitude
			if d < 50 then addCameraTrauma((1 - d / 50) * 0.3) end
		end
	elseif kind == "TsunamiDeal" and typeof(arg1) == "number" then
		local seg = TsunamiConfig.Segments[arg1]
		local tier = typeof(arg2) == "string" and TsunamiConfig.Tiers[arg2] or TsunamiConfig.Tiers.Aqua
		if seg then
			spawnBurstRing(Vector3.new(TsunamiConfig.Track.CenterX, seg.FloorY + 0.6, (seg.MinZ + seg.MaxZ) * 0.5), 56, tier.Color, 0.7)
		end
	elseif kind == "EMPShove" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 0.4, 0), 10, Color3.fromRGB(0, 225, 255), 0.32, Enum.EasingStyle.Exponential)
		local myPos = getPlayerPos()
		if myPos and (myPos - arg1).Magnitude < 28 then
			addCameraTrauma(0.14)
		end
	elseif kind == "EMPShoveVictim" and typeof(arg1) == "Vector3" then
		local speed = tonumber(arg2) or TsunamiConfig.Shove.KnockbackSpeed
		local upY = tonumber(arg3) or TsunamiConfig.Shove.KnockbackY
		local dir = Vector3.new(arg1.X, 0, arg1.Z)
		if dir.Magnitude > 0.05 then
			dir = dir.Unit
			empShoveToken += 1
			local myToken = empShoveToken
			local origChar = player.Character
			if origChar then
				local startT = os.clock()
				local conn: RBXScriptConnection? = nil
				local appliedUp = false
				conn = RunService.Heartbeat:Connect(function()
					local elapsed = os.clock() - startT
					if empShoveToken ~= myToken or player.Character ~= origChar or elapsed >= 0.26 then
						if conn then conn:Disconnect() end
						return
					end
					local root = origChar:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not root or not root.Parent then
						if conn then conn:Disconnect() end
						return
					end
					local curVel = root.AssemblyLinearVelocity
					local yVel = appliedUp and curVel.Y or upY
					appliedUp = true
					root.AssemblyLinearVelocity = Vector3.new(dir.X * speed, yVel, dir.Z * speed)
				end)
			end
		end
		addCameraTrauma(0.20)
	elseif kind == "EMPShoveCooldown" then
		if clientBus then
			clientBus:Fire("EMPShoveCooldown", tonumber(arg1) or TsunamiConfig.Shove.CasterCooldown)
		end
	elseif kind == "ShelterOverloadBreak" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 0.8, 0), 14, Color3.fromRGB(255, 48, 62), 0.5)
		local myPos = getPlayerPos()
		if myPos and (myPos - arg1).Magnitude < 32 then
			addCameraTrauma(0.22)
		end
	elseif kind == "BreachWindowShatter" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 10.5, Color3.fromRGB(255, 198, 42), 0.34, Enum.EasingStyle.Exponential)
		spawnParticlePop(arg1, Color3.fromRGB(255, 224, 110), Color3.fromRGB(190, 238, 255), 10, 22, 0.42)
		spawnFloatingText(arg1 + Vector3.new(0, 2.5, 0), "BREACH!", Color3.fromRGB(255, 198, 42))
		local myPos = getPlayerPos()
		if myPos and (myPos - arg1).Magnitude < 45 then
			addCameraTrauma(0.18)
		end
	elseif kind == "BreachWindowOwnerPass" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 7.5, Color3.fromRGB(0, 230, 255), 0.25, Enum.EasingStyle.Exponential)
	elseif kind == "BreachWindowRestore" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 8.0, Color3.fromRGB(255, 204, 64), 0.32, Enum.EasingStyle.Quad)
	end
end)

-- === PROCEDURAL BOSS RIG ANIMATOR (Zero AnimationId, BulkMoveTo, Galaxy A06 budgeted) ===
local BOSS_MODEL_NAME = "SingularityOverlordBoss"
local BOSS_CULL_DIST = 280
local BOSS_ALERT_RED = Color3.fromRGB(255, 42, 58)
local BOSS_STRIKE_FLASH = Color3.fromRGB(255, 182, 56)

-- Verified Torso-local pivots (template Torso rest=(0,1.5,0), facing -Z)
local BOSS_SHOULDER_L = Vector3.new(-4.2, 1.2, 0)
local BOSS_SHOULDER_R = Vector3.new(4.2, 1.2, 0)
local BOSS_ELBOW_L = Vector3.new(-5.2, -1.7, -0.35)
local BOSS_ELBOW_R = Vector3.new(5.2, -1.7, -0.35)
local BOSS_NECK_PIVOT = Vector3.new(0, 3.0, 0)
local BOSS_ORBIT_CYAN_CENTER = Vector3.new(0, 5.10, 0)
local BOSS_ORBIT_PINK_CENTER = Vector3.new(0, 5.30, 0)
local BOSS_PLANETS_CENTER = Vector3.new(0, 5.20, 0)
local BOSS_VORTEX_CENTER = Vector3.new(0, -11.30, 0)

-- Group IDs:
-- 0=TorsoCore, 1=Head, 2=UpperArmL, 3=ForeArmL, 4=PauldronL,
-- 5=UpperArmR, 6=ForeArmR, 7=PauldronR, 8=OrbitCyan, 9=OrbitPink,
-- 10=Planets, 11=VortexOuter, 12=VortexMid
type BossTemplateEntry = {Offset: CFrame, BaseColor: Color3}
type BossGlowEntry = {Part: BasePart, BaseColor: Color3}
type BossRig = {
	Model: Model,
	RootPart: BasePart,
	Parts: {BasePart},
	Groups: {number},
	Offsets: {CFrame},
	CFrames: {CFrame},
	AuraGlowParts: {BossGlowEntry},
	SmoothedRootCF: CFrame,
	WasCulled: boolean,
	OrbitAngle: number,
	VortexAngle: number,
	BobY: number,
	TorsoPitch: number,
	TorsoRoll: number,
	HeadPitch: number,
	ArmPitchL: number,
	ArmPitchR: number,
	ArmFlare: number,
	ElbowBendL: number,
	ElbowBendR: number,
	OrbitSpeed: number,
	AlertAlpha: number,
	LastColorAlpha: number,
	LastColorWasStrike: boolean,
}

local bossTemplateCache: {[string]: BossTemplateEntry}? = nil
local bossRigs: {BossRig} = {}
local bossRigPending: {[Model]: boolean} = setmetatable({}, { __mode = "k" }) :: any

local function getRelativePartKey(root: Instance, inst: Instance): string
	local parts: {string} = {inst.Name}
	local cur = inst.Parent
	while cur and cur ~= root do
		table.insert(parts, 1, cur.Name)
		cur = cur.Parent
	end
	return table.concat(parts, "/")
end

local function ensureBossTemplateCache(): {[string]: BossTemplateEntry}?
	if bossTemplateCache then return bossTemplateCache end
	local assetModels = RS:FindFirstChild("AssetModels")
	local enemies = assetModels and assetModels:FindFirstChild("Enemies")
	local tpl = enemies and enemies:FindFirstChild("Boss_SingularityOverlord")
	if not tpl then return nil end
	local torso = tpl:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then return nil end
	local restTorsoCF = torso.CFrame
	local cache: {[string]: BossTemplateEntry} = {}
	for _, d in tpl:GetDescendants() do
		if d:IsA("BasePart") then
			cache[getRelativePartKey(tpl, d)] = {
				Offset = restTorsoCF:ToObjectSpace(d.CFrame),
				BaseColor = d.Color,
			}
		end
	end
	bossTemplateCache = cache
	return cache
end

local function classifyBossPartGroup(name: string): number
	if name == "UpArm_-1" or name == "Elbow_-1" then return 2 end
	if name == "ForeArm_-1" or name == "Hand_-1" or string.sub(name, 1, 8) == "Cuff_-1_" then return 3 end
	if name == "Pauldron_-1" or name == "PauldronGem_-1" or string.sub(name, 1, 14) == "PauldronRim_-1" then return 4 end
	if name == "UpArm_1" or name == "Elbow_1" then return 5 end
	if name == "ForeArm_1" or name == "Hand_1" or string.sub(name, 1, 7) == "Cuff_1_" then return 6 end
	if name == "Pauldron_1" or name == "PauldronGem_1" or string.sub(name, 1, 13) == "PauldronRim_1" then return 7 end
	if string.sub(name, 1, 10) == "OrbitCyan_" then return 8 end
	if string.sub(name, 1, 10) == "OrbitPink_" then return 9 end
	if name == "Planet1" or name == "Planet2" or name == "Planet3" or name == "Planet1_Ring" or name == "Planet2_Ring" then return 10 end
	if string.sub(name, 1, 12) == "VortexOuter_" then return 11 end
	if string.sub(name, 1, 10) == "VortexMid_" or name == "VortexCore" then return 12 end
	if name == "VoidFace" or name == "HoodBack" or name == "HoodPeak"
		or name == "EyeL" or name == "EyeR" or name == "CrownBase" or name == "CrownGem"
		or string.sub(name, 1, 9) == "HoodTrim_"
		or string.sub(name, 1, 11) == "CrownSpire_"
		or string.sub(name, 1, 4) == "Mask"
	then
		return 1
	end
	return 0
end

local function isBossGlowPart(name: string): boolean
	return string.sub(name, 1, 10) == "OrbitCyan_"
		or string.sub(name, 1, 10) == "OrbitPink_"
		or string.sub(name, 1, 8) == "RibGlow_"
		or string.sub(name, 1, 12) == "PauldronGem_"
		or name == "EyeL" or name == "EyeR"
		or name == "ChestGem" or name == "CrownGem"
		or name == "VortexCore"
end

local function registerBossModel(inst: Instance)
	if not inst:IsA("Model") then return end
	if inst.Name ~= BOSS_MODEL_NAME then return end
	if bossRigPending[inst] then return end
	for _, rig in bossRigs do
		if rig.Model == inst then return end
	end
	bossRigPending[inst] = true
	task.spawn(function()
		local bossRoot = inst:WaitForChild("BossRoot", 10)
		local cache = ensureBossTemplateCache()
		bossRigPending[inst] = nil
		if not inst.Parent or not bossRoot or not bossRoot:IsA("BasePart") or not cache then return end
		for _, rig in bossRigs do
			if rig.Model == inst then return end
		end

		local parts: {BasePart} = {}
		local groups: {number} = {}
		local offsets: {CFrame} = {}
		local cframes: {CFrame} = {}
		local glowParts: {BossGlowEntry} = {}

		for _, d in inst:GetDescendants() do
			if d:IsA("BasePart") and d ~= bossRoot then
				local key = getRelativePartKey(inst, d)
				local tplEntry = cache[key]
				if tplEntry then
					table.insert(parts, d)
					table.insert(groups, classifyBossPartGroup(d.Name))
					table.insert(offsets, tplEntry.Offset)
					table.insert(cframes, bossRoot.CFrame * tplEntry.Offset)
					if isBossGlowPart(d.Name) then
						table.insert(glowParts, {Part = d, BaseColor = tplEntry.BaseColor})
					end
				end
			end
		end

		if #parts == 0 then return end
		table.insert(bossRigs, {
			Model = inst,
			RootPart = bossRoot,
			Parts = parts,
			Groups = groups,
			Offsets = offsets,
			CFrames = cframes,
			AuraGlowParts = glowParts,
			SmoothedRootCF = bossRoot.CFrame,
			WasCulled = true,
			OrbitAngle = 0,
			VortexAngle = 0,
			BobY = 0,
			TorsoPitch = 0,
			TorsoRoll = 0,
			HeadPitch = 0,
			ArmPitchL = math.rad(16),
			ArmPitchR = math.rad(16),
			ArmFlare = math.rad(12),
			ElbowBendL = math.rad(22),
			ElbowBendR = math.rad(22),
			OrbitSpeed = 1.1,
			AlertAlpha = 0,
			LastColorAlpha = -1,
			LastColorWasStrike = false,
		})
	end)
end

updateBossRigs = function(now: number, dt: number)
	if #bossRigs == 0 then return end
	local cam = workspace.CurrentCamera
	local refPos = cam and cam.CFrame.Position or getPlayerPos()
	local serverNow = workspace:GetServerTimeNow()

	for i = #bossRigs, 1, -1 do
		local rig = bossRigs[i]
		if not rig.Model.Parent or not rig.RootPart.Parent or #rig.Parts == 0 then
			table.remove(bossRigs, i)
			continue
		end

		local targetRootCF = rig.RootPart.CFrame
		local dist = refPos and (refPos - targetRootCF.Position).Magnitude or 0
		if dist > BOSS_CULL_DIST then
			rig.WasCulled = true
			continue
		end

		if rig.WasCulled or dist > 40 then
			rig.SmoothedRootCF = targetRootCF
			rig.WasCulled = false
		else
			rig.SmoothedRootCF = rig.SmoothedRootCF:Lerp(targetRootCF, 1 - math.exp(-16 * dt))
		end

		local state = tostring(rig.Model:GetAttribute("BossState") or "PATROL")
		local stateStart = tonumber(rig.Model:GetAttribute("BossStateStart")) or serverNow
		local stateDur = tonumber(rig.Model:GetAttribute("BossStateDuration")) or 0
		local elapsed = math.max(0, serverNow - stateStart)
		local u = (stateDur > 0.01) and math.clamp(elapsed / stateDur, 0, 1) or 0

		local tBobY = 0
		local tTorsoPitch = 0
		local tTorsoRoll = 0
		local tHeadPitch = 0
		local tArmPitchL = math.rad(16)
		local tArmPitchR = math.rad(16)
		local tArmFlare = math.rad(12)
		local tElbowBendL = math.rad(22)
		local tElbowBendR = math.rad(22)
		local tOrbitSpeed = 1.1
		local tAlert = 0
		local blendRate = 11
		local isStrike = false

		if state == "CHASE" then
			local swing = math.sin(now * 5.2)
			tBobY = math.sin(now * 5.2) * 0.85 - 0.35
			tTorsoPitch = math.rad(-14)
			tTorsoRoll = math.sin(now * 2.6) * math.rad(4)
			tHeadPitch = math.rad(10)
			tArmPitchL = math.rad(28 + swing * 38)
			tArmPitchR = math.rad(28 - swing * 38)
			tArmFlare = math.rad(16)
			tElbowBendL = math.rad(43 + math.sin(now * 5.2 + 0.6) * 9)
			tElbowBendR = math.rad(43 - math.sin(now * 5.2 + 0.6) * 9)
			tOrbitSpeed = 2.4
			tAlert = 0.25
		elseif state == "WINDUP" then
			local e = 1 - (1 - u) * (1 - u) * (1 - u)
			tBobY = 0.4 + 2.2 * e
			tTorsoPitch = math.rad(14 * e)
			tTorsoRoll = math.sin(now * 28) * math.rad(2.2 * e)
			tHeadPitch = math.rad(-8 * e)
			local lift = math.rad(35 + 115 * e)
			tArmPitchL = lift
			tArmPitchR = lift
			tArmFlare = math.rad(18 + 16 * e)
			tElbowBendL = math.rad(14 + 10 * (1 - e))
			tElbowBendR = tElbowBendL
			tOrbitSpeed = 3.5 + 8.5 * e
			tAlert = math.clamp(0.55 + 0.45 * e + math.sin(now * 20) * 0.12, 0.45, 1.0)
			blendRate = 14
		elseif state == "STRIKE" then
			local e = 1 - math.pow(2, -10 * u)
			tBobY = 2.6 - 4.4 * e
			tTorsoPitch = math.rad(14 - 42 * e)
			tHeadPitch = math.rad(12 * e)
			local slam = math.rad(150 - 115 * e)
			tArmPitchL = slam
			tArmPitchR = slam
			tArmFlare = math.rad(34 - 24 * e)
			tElbowBendL = math.rad(14 + 28 * e)
			tElbowBendR = tElbowBendL
			tOrbitSpeed = 10.0 - 4.0 * e
			tAlert = 1.0
			blendRate = 26
			isStrike = true
		elseif state == "RECOVER" then
			local e = 1 - (1 - u) * (1 - u)
			tBobY = -1.8 * (1 - e)
			tTorsoPitch = math.rad(-28 * (1 - e))
			tHeadPitch = math.rad(8 * (1 - e))
			local lower = math.rad(35 * (1 - e) + 16 * e)
			tArmPitchL = lower
			tArmPitchR = lower
			tArmFlare = math.rad(10 + 2 * e)
			tElbowBendL = math.rad(42 - 20 * e)
			tElbowBendR = tElbowBendL
			tOrbitSpeed = 4.5 - 3.4 * e
			tAlert = 1 - e
			blendRate = 10
		else -- PATROL
			local swing = math.sin(now * 2.4)
			tBobY = swing * 1.1
			tTorsoPitch = math.rad(-5)
			tTorsoRoll = math.sin(now * 1.2) * math.rad(2.2)
			tArmPitchL = math.rad(16 + swing * 22)
			tArmPitchR = math.rad(16 - swing * 22)
			tArmFlare = math.rad(12)
			tElbowBendL = math.rad(27 + math.sin(now * 2.4 + 0.5) * 7)
			tElbowBendR = math.rad(27 - math.sin(now * 2.4 + 0.5) * 7)
			tOrbitSpeed = 1.1
			tAlert = 0
		end

		local damp = 1 - math.exp(-blendRate * dt)
		rig.BobY += (tBobY - rig.BobY) * damp
		rig.TorsoPitch += (tTorsoPitch - rig.TorsoPitch) * damp
		rig.TorsoRoll += (tTorsoRoll - rig.TorsoRoll) * damp
		rig.HeadPitch += (tHeadPitch - rig.HeadPitch) * damp
		rig.ArmPitchL += (tArmPitchL - rig.ArmPitchL) * damp
		rig.ArmPitchR += (tArmPitchR - rig.ArmPitchR) * damp
		rig.ArmFlare += (tArmFlare - rig.ArmFlare) * damp
		rig.ElbowBendL += (tElbowBendL - rig.ElbowBendL) * damp
		rig.ElbowBendR += (tElbowBendR - rig.ElbowBendR) * damp
		rig.OrbitSpeed += (tOrbitSpeed - rig.OrbitSpeed) * damp
		rig.AlertAlpha += (tAlert - rig.AlertAlpha) * damp

		rig.OrbitAngle = (rig.OrbitAngle + rig.OrbitSpeed * dt) % (math.pi * 2)
		rig.VortexAngle = (rig.VortexAngle + (0.9 + rig.OrbitSpeed * 0.45) * dt) % (math.pi * 2)

		local torsoCF = rig.SmoothedRootCF * CFrame.new(0, rig.BobY, 0) * CFrame.Angles(rig.TorsoPitch, 0, rig.TorsoRoll)
		local headCF = torsoCF * CFrame.new(BOSS_NECK_PIVOT) * CFrame.Angles(rig.HeadPitch, 0, 0) * CFrame.new(-BOSS_NECK_PIVOT)
		local shoulderLCF = torsoCF * CFrame.new(BOSS_SHOULDER_L) * CFrame.Angles(rig.ArmPitchL, 0, -rig.ArmFlare) * CFrame.new(-BOSS_SHOULDER_L)
		local elbowLCF = shoulderLCF * CFrame.new(BOSS_ELBOW_L) * CFrame.Angles(rig.ElbowBendL, 0, 0) * CFrame.new(-BOSS_ELBOW_L)
		local pauldronLCF = torsoCF * CFrame.new(BOSS_SHOULDER_L) * CFrame.Angles(rig.ArmPitchL * 0.35, 0, -rig.ArmFlare * 0.45) * CFrame.new(-BOSS_SHOULDER_L)
		local shoulderRCF = torsoCF * CFrame.new(BOSS_SHOULDER_R) * CFrame.Angles(rig.ArmPitchR, 0, rig.ArmFlare) * CFrame.new(-BOSS_SHOULDER_R)
		local elbowRCF = shoulderRCF * CFrame.new(BOSS_ELBOW_R) * CFrame.Angles(rig.ElbowBendR, 0, 0) * CFrame.new(-BOSS_ELBOW_R)
		local pauldronRCF = torsoCF * CFrame.new(BOSS_SHOULDER_R) * CFrame.Angles(rig.ArmPitchR * 0.35, 0, rig.ArmFlare * 0.45) * CFrame.new(-BOSS_SHOULDER_R)
		local orbitCyanCF = torsoCF * CFrame.new(BOSS_ORBIT_CYAN_CENTER) * CFrame.Angles(0, rig.OrbitAngle, 0) * CFrame.new(-BOSS_ORBIT_CYAN_CENTER)
		local orbitPinkCF = torsoCF * CFrame.new(BOSS_ORBIT_PINK_CENTER) * CFrame.Angles(0, -rig.OrbitAngle * 1.25, 0) * CFrame.new(-BOSS_ORBIT_PINK_CENTER)
		local planetsCF = torsoCF * CFrame.new(BOSS_PLANETS_CENTER) * CFrame.Angles(0, rig.OrbitAngle * 0.8, 0) * CFrame.new(-BOSS_PLANETS_CENTER)
		local vortexOuterCF = torsoCF * CFrame.new(BOSS_VORTEX_CENTER) * CFrame.Angles(0, rig.VortexAngle, 0) * CFrame.new(-BOSS_VORTEX_CENTER)
		local vortexMidCF = torsoCF * CFrame.new(BOSS_VORTEX_CENTER) * CFrame.Angles(0, -rig.VortexAngle * 1.6, 0) * CFrame.new(-BOSS_VORTEX_CENTER)

		local cframes = rig.CFrames
		local groups = rig.Groups
		local offsets = rig.Offsets
		for idx = 1, #rig.Parts do
			local grp = groups[idx]
			local baseCF = torsoCF
			if grp == 1 then
				baseCF = headCF
			elseif grp == 2 then
				baseCF = shoulderLCF
			elseif grp == 3 then
				baseCF = elbowLCF
			elseif grp == 4 then
				baseCF = pauldronLCF
			elseif grp == 5 then
				baseCF = shoulderRCF
			elseif grp == 6 then
				baseCF = elbowRCF
			elseif grp == 7 then
				baseCF = pauldronRCF
			elseif grp == 8 then
				baseCF = orbitCyanCF
			elseif grp == 9 then
				baseCF = orbitPinkCF
			elseif grp == 10 then
				baseCF = planetsCF
			elseif grp == 11 then
				baseCF = vortexOuterCF
			elseif grp == 12 then
				baseCF = vortexMidCF
			end
			cframes[idx] = baseCF * offsets[idx]
		end

		workspace:BulkMoveTo(rig.Parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

		if isStrike ~= rig.LastColorWasStrike or math.abs(rig.AlertAlpha - rig.LastColorAlpha) >= 0.03 then
			rig.LastColorAlpha = rig.AlertAlpha
			rig.LastColorWasStrike = isStrike
			local alertCol = isStrike and BOSS_STRIKE_FLASH or BOSS_ALERT_RED
			local a = math.clamp(rig.AlertAlpha, 0, 1)
			for _, gEntry in rig.AuraGlowParts do
				if gEntry.Part.Parent then
					gEntry.Part.Color = gEntry.BaseColor:Lerp(alertCol, a)
				end
			end
		end
	end
end

task.spawn(function()
	local world = workspace:WaitForChild("World", 15)
	local hazards = world and world:WaitForChild("RuntimeHazards", 15)
	if not hazards then return end
	for _, child in hazards:GetChildren() do
		registerBossModel(child)
	end
	hazards.ChildAdded:Connect(registerBossModel)
	hazards.ChildRemoved:Connect(function(child)
		for i = #bossRigs, 1, -1 do
			if bossRigs[i].Model == child then
				table.remove(bossRigs, i)
			end
		end
	end)
end)

-- === LOW-ANGLE & MOBILE (800x360) SHELTER SIGNAGE POLISH (90/8/2 Abyss Neon, Tag-first / zero World path hardcoding) ===
local SHELTER_SIGN_TAG = "ShelterSign"
local SHELTER_SIGN_SIZE = UDim2.new(16, 0, 4.6, 0)
local SHELTER_SIGN_OFFSET = Vector3.new(0, 5.2, 0)
local SHELTER_SIGN_MAX_DISTANCE = 140
local SHELTER_SIGN_BG = Color3.fromRGB(10, 14, 24)
local SHELTER_SIGN_STROKE = Color3.fromRGB(52, 255, 178)
local SHELTER_SIGN_TITLE = Color3.fromRGB(76, 255, 192)
local SHELTER_SIGN_SUB = Color3.fromRGB(230, 245, 240)
local SHELTER_SIGN_TEXT_STROKE = Color3.fromRGB(4, 8, 16)

local styledShelterSigns: {[BillboardGui]: boolean} = setmetatable({}, { __mode = "k" }) :: any
local shelterSignRecords: {{Gui: BillboardGui, Sub: TextLabel?, BaseSub: string, ShelterId: string?}} = {}
local statusRingRecords: {{Model: Instance, Parts: {BasePart}, ShelterId: string?, DescConn: RBXScriptConnection?}} = {}

local RING_COLOR_SAFE = Color3.fromRGB(0, 215, 255)
local RING_COLOR_CONTESTED = Color3.fromRGB(255, 178, 42)
local RING_COLOR_OVERLOAD_A = Color3.fromRGB(255, 48, 62)
local RING_COLOR_OVERLOAD_B = Color3.fromRGB(115, 16, 24)
local RING_COLOR_DISABLED = Color3.fromRGB(84, 18, 26)

local function resolveNearestShelterId(pos: Vector3, maxDist: number): string?
	local bestId: string? = nil
	local bestDistSq = maxDist * maxDist
	for _, s in TsunamiConfig.Shelters do
		local dx = pos.X - s.Center.X
		local dz = pos.Z - s.Center.Z
		local dSq = dx * dx + dz * dz
		if dSq <= bestDistSq then
			bestDistSq = dSq
			bestId = s.Id
		end
	end
	return bestId
end

local function registerStatusRing(inst: Instance)
	if inst.Name ~= "StatusRing" or (not inst:IsA("Model") and not inst:IsA("Folder")) then return end
	for _, rec in statusRingRecords do
		if rec.Model == inst then return end
	end
	local parts: {BasePart} = {}
	local samplePos: Vector3? = nil
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			if not samplePos then samplePos = d.Position end
		end
	end
	local attrId = inst:GetAttribute("ShelterId")
	local sId: string? = (typeof(attrId) == "string" and attrId) or (samplePos and resolveNearestShelterId(samplePos, 45)) or nil
	local rec = {Model = inst, Parts = parts, ShelterId = sId, DescConn = nil :: RBXScriptConnection?}
	rec.DescConn = inst.DescendantAdded:Connect(function(d: Instance)
		if d:IsA("BasePart") then
			table.insert(rec.Parts, d)
			if not rec.ShelterId then
				rec.ShelterId = resolveNearestShelterId(d.Position, 45)
			end
		end
	end)
	table.insert(statusRingRecords, rec)
end

local function styleShelterSignDescendants(gui: BillboardGui)
	local subLbl: TextLabel? = nil
	for _, desc in gui:GetDescendants() do
		if desc:IsA("Frame") then
			desc.BackgroundColor3 = SHELTER_SIGN_BG
			desc.BackgroundTransparency = 0.06
		elseif desc:IsA("UIStroke") then
			desc.Color = SHELTER_SIGN_STROKE
			desc.Thickness = 2.4
			desc.Transparency = 0.05
		elseif desc:IsA("TextLabel") then
			desc.TextStrokeColor3 = SHELTER_SIGN_TEXT_STROKE
			desc.TextStrokeTransparency = 0.25
			if desc.LayoutOrder == 1 or desc.Size.Y.Scale >= 0.45 then
				desc.TextColor3 = SHELTER_SIGN_TITLE
			else
				desc.TextColor3 = SHELTER_SIGN_SUB
				subLbl = desc
			end
		end
	end
	if subLbl then
		local adornee = gui.Parent
		local pos = (adornee and adornee:IsA("BasePart")) and adornee.Position or nil
		local attrId = gui:GetAttribute("ShelterId")
		local sId: string? = (typeof(attrId) == "string" and attrId) or (pos and resolveNearestShelterId(pos, 32)) or nil
		table.insert(shelterSignRecords, {Gui = gui, Sub = subLbl, BaseSub = subLbl.Text, ShelterId = sId})
	end
end

local function applyShelterSignStyle(inst: Instance)
	if not inst:IsA("BillboardGui") or styledShelterSigns[inst] then
		return
	end
	styledShelterSigns[inst] = true

	inst.Size = SHELTER_SIGN_SIZE
	inst.StudsOffset = SHELTER_SIGN_OFFSET
	inst.MaxDistance = SHELTER_SIGN_MAX_DISTANCE
	inst.AlwaysOnTop = false
	inst.LightInfluence = 0

	if #inst:GetChildren() > 0 then
		styleShelterSignDescendants(inst)
	else
		task.defer(function()
			if inst.Parent then
				styleShelterSignDescendants(inst)
			end
		end)
	end
end

for _, tagged in CollectionService:GetTagged(SHELTER_SIGN_TAG) do
	applyShelterSignStyle(tagged)
end
CollectionService:GetInstanceAddedSignal(SHELTER_SIGN_TAG):Connect(applyShelterSignStyle)

-- Scope fallback scan/listener to Workspace.World (avoids global workspace.DescendantAdded churn on VFX/accessories)
task.spawn(function()
	local world = workspace:WaitForChild("World", 15)
	if not world then return end
	for _, desc in world:GetDescendants() do
		if desc.Name == SHELTER_SIGN_TAG and desc:IsA("BillboardGui") then
			applyShelterSignStyle(desc)
		elseif desc.Name == "StatusRing" then
			registerStatusRing(desc)
		end
	end
	world.DescendantAdded:Connect(function(desc: Instance)
		if desc.Name == SHELTER_SIGN_TAG and desc:IsA("BillboardGui") then
			applyShelterSignStyle(desc)
		elseif desc.Name == "StatusRing" then
			task.defer(registerStatusRing, desc)
		end
	end)
end)

-- Drive StatusRing 3-state visuals & ShelterSign capacity labels (10Hz, lightweight)
task.spawn(function()
	while true do
		task.wait(0.1)
		local st = tsunamiState
		local inWave = (st ~= nil and (st.Phase == "Telegraph" or st.Phase == "Active"))
		local flashOn = (math.floor(os.clock() * 10) % 2) == 0
		local waveMaxSafe = (st and tonumber(st.MaxSafe)) or TsunamiConfig.Tiers.Aqua.MaxSafe

		for i = #statusRingRecords, 1, -1 do
			local rec = statusRingRecords[i]
			if not rec.Model.Parent then
				if rec.DescConn then
					rec.DescConn:Disconnect()
					rec.DescConn = nil
				end
				table.remove(statusRingRecords, i)
				continue
			end
			local sRec = rec.ShelterId and shelterStates[rec.ShelterId] or nil
			local stName = (inWave and sRec and sRec.State) or "SAFE"
			local col = RING_COLOR_SAFE
			if stName == "CONTESTED" then
				col = RING_COLOR_CONTESTED
			elseif stName == "OVERLOAD" then
				col = flashOn and RING_COLOR_OVERLOAD_A or RING_COLOR_OVERLOAD_B
			elseif stName == "DISABLED" then
				col = RING_COLOR_DISABLED
			end
			if rec.Model:GetAttribute("State") ~= stName then
				rec.Model:SetAttribute("State", stName)
			end
			for _, p in rec.Parts do
				if p.Parent and p.Color ~= col then
					p.Color = col
				end
			end
		end

		for i = #shelterSignRecords, 1, -1 do
			local rec = shelterSignRecords[i]
			if not rec.Gui.Parent or not rec.Sub or not rec.Sub.Parent then
				table.remove(shelterSignRecords, i)
				continue
			end
			if not inWave then
				if rec.Sub.Text ~= rec.BaseSub then
					rec.Sub.Text = rec.BaseSub
					rec.Sub.TextColor3 = SHELTER_SIGN_SUB
				end
			else
				local sRec = rec.ShelterId and shelterStates[rec.ShelterId] or nil
				local count = (sRec and tonumber(sRec.Count)) or 0
				local maxSafe = (sRec and tonumber(sRec.MaxSafe)) or waveMaxSafe
				local domeCap = TsunamiConfig.FormatCapLabel(maxSafe)
				local stName = (sRec and sRec.State) or "SAFE"
				if stName == "DISABLED" then
					rec.Sub.Text = string.format("SHIELD DOWN (%.1fs)", math.max(0, (sRec and tonumber(sRec.DisabledRemaining)) or 0))
					rec.Sub.TextColor3 = RING_COLOR_OVERLOAD_A
				elseif stName == "OVERLOAD" then
					rec.Sub.Text = string.format("OVERLOAD %.1fs (%d/%d)", math.max(0, (sRec and tonumber(sRec.OverloadRemaining)) or 0), count, maxSafe)
					rec.Sub.TextColor3 = flashOn and RING_COLOR_OVERLOAD_A or RING_COLOR_CONTESTED
				elseif stName == "CONTESTED" then
					rec.Sub.Text = string.format("%s · %d/%d CONTESTED", domeCap, count, maxSafe)
					rec.Sub.TextColor3 = RING_COLOR_CONTESTED
				else
					rec.Sub.Text = string.format("%s · %d/%d SAFE", domeCap, count, maxSafe)
					rec.Sub.TextColor3 = SHELTER_SIGN_TITLE
				end
			end
		end
	end
end)