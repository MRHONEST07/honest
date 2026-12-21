--!strict
-- 0-30s Dynamic 3D Guide Beam, Floating Cash Popups, Meteor Strike, Secret Nebula Aurora Sky & Gadget/Raid VFX

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local GameConfig = require(RS:WaitForChild("Config"):WaitForChild("GameConfig"))
local TsunamiConfig = require(RS:WaitForChild("Config"):WaitForChild("TsunamiConfig"))
local UIKit = require(script.Parent:WaitForChild("HUD"):WaitForChild("UIKit"))
local Remotes = RS:WaitForChild("Remotes")
local VFXEvent = Remotes:WaitForChild("VFXEvent") :: RemoteEvent
local FloatingCash = Remotes:WaitForChild("FloatingCash") :: RemoteEvent
local OnboardingSync = Remotes:WaitForChild("OnboardingSync") :: RemoteEvent
local TsunamiSync = Remotes:WaitForChild("TsunamiSync") :: RemoteEvent

local clientBus = UIKit.GetClientBus()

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
	-- Show a crisp live scenic view of Safe Avenue & Sunny Starter Park while avatar finishes spawning!
	task.spawn(function()
		local cam = workspace.CurrentCamera
		if cam and not player.Character then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(Vector3.new(0, 28, 65), Vector3.new(0, 4, -85))
		end
	end)
end

-- === 3D ONBOARDING GUIDE BEAM (0-30s Zero-Text Intuition!) ===
local currentStep = 1
local myBaseIndex = 0
local guideBeam: Beam? = nil
local guideTargetPart: Part? = nil
local guideAtt0: Attachment? = nil
local guideAtt1: Attachment? = nil

local function ensureGuideBeam()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	if not guideTargetPart or not guideTargetPart.Parent then
		local tp = Instance.new("Part")
		tp.Name = "OnboardingGuideAnchor"
		tp.Anchored = true
		tp.CanCollide = false
		tp.Transparency = 1
		tp.Size = Vector3.new(1, 1, 1)
		tp.Parent = workspace
		guideTargetPart = tp
		guideAtt1 = Instance.new("Attachment")
		guideAtt1.Parent = tp
	end

	if not guideAtt0 or guideAtt0.Parent ~= root then
		guideAtt0 = Instance.new("Attachment")
		guideAtt0.Name = "GuideStartAtt"
		guideAtt0.Parent = root
	end

	if not guideBeam or not guideBeam.Parent then
		local b = Instance.new("Beam")
		b.Name = "Onboarding3DBeam"
		b.Width0 = 0.85
		b.Width1 = 1.25
		b.FaceCamera = true
		b.LightEmission = 0.25
		b.TextureSpeed = 2.0
		b.Color = ColorSequence.new(Color3.fromRGB(58, 178, 255), Color3.fromRGB(255, 212, 64))
		b.Transparency = NumberSequence.new(0.22)
		b.Parent = workspace
		guideBeam = b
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

local function computeGuideTarget(): (Vector3?, string?)
	if myBaseIndex <= 0 or currentStep >= 7 then
		return nil, nil
	end
	local bases = getBasesFolder()
	local base = bases and bases:FindFirstChild("Base_" .. myBaseIndex)
	if not base then return nil, nil end
	local baseX = -297 + (myBaseIndex - 1) * 54

	if currentStep == 1 then
		-- Point straight to nearest Starter Relic (25 studs past Z=0 frontier!)
		return Vector3.new(baseX, 2.5, -25), "GRAB STARTER RELIC"
	elseif currentStep == 2 then
		-- Carrying relic -> point straight to own 3s Laser De-Rust Station!
		return Vector3.new(baseX, 3.0, 62.5), "RUN TO 3s DE-RUST STATION"
	elseif currentStep == 3 or currentStep == 4 then
		-- Point to Pedestal #1 Green Collect Pad!
		return Vector3.new(baseX - 15, 1.5, 69.6), "STEP ON GREEN COLLECT PAD"
	elseif currentStep == 5 then
		-- Point straight to player's Base Speed Treadmill (jog for FREE or tap E to buy Speed Lv.1!)
		return Vector3.new(baseX - 9.2, 3.0, 62.5), "RUN ON TREADMILL FOR SPEED LV.1!"
	elseif currentStep == 6 then
		-- Point into Zone 2 Sunset Candy Canyon across the Z = -380 ramp!
		return Vector3.new(0, 8.0, -415), "EXPLORE CANDY CANYON OR RAID RIVALS!"
	end
	return nil, nil
end

OnboardingSync.OnClientEvent:Connect(function(step: number, baseIdx: number)
	currentStep = step
	if baseIdx and baseIdx > 0 then
		myBaseIndex = baseIdx
	end
end)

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
}
local baseCache: {[number]: BaseCacheEntry} = {}

local function registerPromptInEntry(entry: BaseCacheEntry, inst: Instance)
	if not inst:IsA("ProximityPrompt") then return end
	if OWNER_ONLY_PROMPTS[inst.Name] then
		table.insert(entry.OwnerPrompts, inst)
	elseif inst.Name == "PedestalPrompt" then
		table.insert(entry.PedestalPrompts, inst)
	end
end

local function ensureBaseCache(idx: number, base: Model): BaseCacheEntry
	local existing = baseCache[idx]
	if existing and existing.Base == base then
		return existing
	end
	local entry: BaseCacheEntry = {
		Base = base,
		ShieldWall = base:FindFirstChild("ShieldWall") :: BasePart?,
		OwnerPrompts = {},
		PedestalPrompts = {},
	}
	for _, desc in base:GetDescendants() do
		registerPromptInEntry(entry, desc)
	end
	base.DescendantAdded:Connect(function(desc)
		if desc.Name == "ShieldWall" and desc:IsA("BasePart") then
			entry.ShieldWall = desc
		else
			registerPromptInEntry(entry, desc)
		end
	end)
	baseCache[idx] = entry
	return entry
end

task.spawn(function()
	while true do
		task.wait(0.25)
		local world = workspace:FindFirstChild("World")
		local bases = world and world:FindFirstChild("Bases")
		if not bases then continue end
		for i = 1, 12 do
			local base = bases:FindFirstChild("Base_" .. i)
			if not base or not base:IsA("Model") then continue end
			local entry = ensureBaseCache(i, base)
			local ownerId = tonumber(base:GetAttribute("OwnerUserId")) or 0
			local isMine = (ownerId == player.UserId)
			local isProtected = base:GetAttribute("ShieldProtected") == true

			local wall = entry.ShieldWall
			if wall then
				wall.CanCollide = (not isMine) and isProtected
			end

			for _, pr in entry.OwnerPrompts do
				if pr.Parent then pr.Enabled = isMine end
			end
			for _, pr in entry.PedestalPrompts do
				if pr.Parent then
					if isMine then
						pr.Enabled = true
					else
						local ped = pr.Parent.Parent
						local hasRelic = ped and ped:FindFirstChild("DisplayedRelic") ~= nil
						pr.Enabled = (ownerId ~= 0) and (not isProtected) and hasRelic
					end
				end
			end
		end
	end
end)

-- === LOCAL 60FPS TSUNAMI WAVE RENDERER (StreamingEnabled = true immune!) ===
local tsunamiState: any = nil
local lastTelegraphedWaveId = -1

local playerGui = player:WaitForChild("PlayerGui")
local oldOverlay = playerGui:FindFirstChild("TsunamiFeedbackOverlay")
if oldOverlay then oldOverlay:Destroy() end

local feedbackGui = Instance.new("ScreenGui")
feedbackGui.Name = "TsunamiFeedbackOverlay"
feedbackGui.IgnoreGuiInset = true
feedbackGui.ResetOnSpawn = false
feedbackGui.DisplayOrder = 15
feedbackGui.Parent = playerGui

local surgeTint = Instance.new("Frame")
surgeTint.Name = "SurgeTint"
surgeTint.Size = UDim2.fromScale(1, 1)
surgeTint.BackgroundColor3 = Color3.fromRGB(0, 220, 255)
surgeTint.BackgroundTransparency = 1
surgeTint.BorderSizePixel = 0
surgeTint.Active = false
surgeTint.Parent = feedbackGui

local impactBanner = Instance.new("TextLabel")
impactBanner.Name = "ImpactBanner"
impactBanner.AnchorPoint = Vector2.new(0.5, 0.5)
impactBanner.Size = UDim2.new(0.75, 0, 0, 66)
impactBanner.Position = UDim2.new(0.5, 0, 0.36, 0)
impactBanner.BackgroundTransparency = 1
impactBanner.Font = Enum.Font.GothamBlack
impactBanner.Text = ""
impactBanner.TextColor3 = Color3.fromRGB(255, 255, 255)
impactBanner.TextStrokeColor3 = Color3.fromRGB(14, 18, 32)
impactBanner.TextStrokeTransparency = 0.1
impactBanner.TextScaled = true
impactBanner.Visible = false
impactBanner.Parent = feedbackGui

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
local chuteActive = false
local chuteLV: LinearVelocity? = nil
local chuteAtt: Attachment? = nil
local chuteTrail: ParticleEmitter? = nil
local cachedHoloEgg: Model? = nil
local cachedHoloInner: BasePart? = nil
local cachedHoloOuter: BasePart? = nil
local cachedHoloBaseCF: CFrame? = nil

local function clearWashConstraints()
	if currentWashLV and currentWashLV.Parent then currentWashLV:Destroy() end
	if currentWashAtt and currentWashAtt.Parent then currentWashAtt:Destroy() end
	currentWashLV = nil
	currentWashAtt = nil
end

local function stopChuteRide(dismountHop: boolean)
	if chuteLV and chuteLV.Parent then chuteLV:Destroy() end
	if chuteAtt and chuteAtt.Parent then chuteAtt:Destroy() end
	if chuteTrail and chuteTrail.Parent then chuteTrail:Destroy() end
	chuteLV = nil
	chuteAtt = nil
	chuteTrail = nil
	if not chuteActive then return end
	chuteActive = false
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if dismountHop and root then
		local lp = TsunamiConfig.Chute.LandingPos
		root.CFrame = CFrame.lookAt(Vector3.new(lp.X, 2.5, lp.Z), Vector3.new(lp.X, 2.5, 0))
		root.AssemblyLinearVelocity = Vector3.new(0, 12, 22)
	end
	if hum and hum.Health > 0 then
		hum.PlatformStand = false
	end
	local cam = workspace.CurrentCamera
	if cam then
		TweenService:Create(cam, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {FieldOfView = 70}):Play()
	end
end

local function startChuteRide()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.Health <= 0 then return end
	stopChuteRide(false)
	clearWashConstraints()
	chuteActive = true
	hum.PlatformStand = false
	local ch = TsunamiConfig.Chute
	local startZ = math.clamp(root.Position.Z, ch.EntryZ + 6, -1448)
	root.CFrame = CFrame.lookAt(Vector3.new(ch.CenterX, ch.EntryY + 3.5, startZ), Vector3.new(ch.CenterX, ch.EntryY + 3.5, startZ + 100))
	root.AssemblyLinearVelocity = Vector3.new(0, 0, ch.RideSpeed)

	local att = Instance.new("Attachment")
	att.Name = "ReturnChuteAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "ReturnChuteLV"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 1e6
	lv.VectorVelocity = Vector3.new(0, -3, TsunamiConfig.Chute.RideSpeed)
	lv.Parent = root
	chuteAtt = att
	chuteLV = lv

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "ChuteSpeedTrail"
	pe.Color = ColorSequence.new(Color3.fromRGB(0, 240, 255), Color3.fromRGB(255, 212, 60))
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 0)})
	pe.Rate = 65
	pe.Speed = NumberRange.new(2, 8)
	pe.Lifetime = NumberRange.new(0.25, 0.5)
	pe.Parent = root
	chuteTrail = pe

	local cam = workspace.CurrentCamera
	if cam then
		TweenService:Create(cam, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {FieldOfView = 88}):Play()
	end
end

local function stepChuteRide()
	if not chuteActive then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.Health <= 0 then
		stopChuteRide(false)
		return
	end
	local ch = TsunamiConfig.Chute
	local z = root.Position.Z
	if z >= -52 then
		stopChuteRide(true)
		return
	end
	local targetY = TsunamiConfig.GetChuteYAtZ(z) + 3.2
	local dx = (ch.CenterX - root.Position.X) * 14
	local dy = (targetY - root.Position.Y) * 16
	if chuteLV and chuteLV.Parent then
		chuteLV.VectorVelocity = Vector3.new(math.clamp(dx, -65, 65), math.clamp(dy, -55, 45), ch.RideSpeed)
	end
end

local function updateHoloEgg(now: number)
	if not cachedHoloEgg or not cachedHoloEgg.Parent then
		local world = workspace:FindFirstChild("World")
		local z6 = world and world:FindFirstChild("Zone6_SingularityVault")
		local egg = z6 and z6:FindFirstChild("Zone6GiantHoloEgg")
		if egg and egg:IsA("Model") and egg.PrimaryPart then
			cachedHoloEgg = egg
			cachedHoloInner = egg:FindFirstChild("InnerRing") :: BasePart?
			cachedHoloOuter = egg:FindFirstChild("OuterRing") :: BasePart?
			cachedHoloBaseCF = egg.PrimaryPart.CFrame
		else
			return
		end
	end
	local egg = cachedHoloEgg
	local baseCF = cachedHoloBaseCF
	if not egg or not baseCF or not egg.PrimaryPart then return end
	local bobY = math.sin(now * 1.4) * 3.5
	local centerCF = CFrame.new(baseCF.Position + Vector3.new(0, bobY, 0))
	egg.PrimaryPart.CFrame = centerCF * CFrame.Angles(0, now * 0.65, 0)
	if cachedHoloInner and cachedHoloInner.Parent then
		cachedHoloInner.CFrame = centerCF * CFrame.Angles(math.rad(28), now * 1.35, 0)
	end
	if cachedHoloOuter and cachedHoloOuter.Parent then
		cachedHoloOuter.CFrame = centerCF * CFrame.Angles(math.rad(-24), -now * 0.95, math.rad(18))
	end
end

local function resetWaveFeedbackVisuals()
	washToken += 1
	drownOverlayActive = false
	impactOverlayUntil = 0
	surgeTint.BackgroundTransparency = 1
	impactBanner.Visible = false
	tsunamiBlur.Size = 0
	clearWashConstraints()
	local cam = workspace.CurrentCamera
	if cam then cam.FieldOfView = 70 end
end

player.CharacterAdded:Connect(function()
	stopChuteRide(false)
	resetWaveFeedbackVisuals()
end)

local function showImpactBanner(text: string, color: Color3, duration: number)
	impactBanner.Text = text
	impactBanner.TextColor3 = color
	impactBanner.TextTransparency = 0
	impactBanner.TextStrokeTransparency = 0.1
	impactBanner.Visible = true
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
	local cam = workspace.CurrentCamera

	washToken += 1
	local myToken = washToken

	if mode == "DrownKO" then
		drownOverlayActive = true
		surgeTint.BackgroundColor3 = Color3.fromRGB(28, 16, 4)
		surgeTint.BackgroundTransparency = 0.18
		tsunamiBlur.Size = 22
		showImpactBanner("ENGULFED BY GOLD METEOR WAVE!", Color3.fromRGB(255, 212, 65), 2.5)
		if cam then
			TweenService:Create(cam, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {FieldOfView = 58}):Play()
		end
		return
	end

	-- WashBack (Aqua) or HeavySlam (Void)
	surgeTint.BackgroundColor3 = tier.Color
	surgeTint.BackgroundTransparency = (mode == "HeavySlam") and 0.34 or 0.42
	tsunamiBlur.Size = (mode == "HeavySlam") and 14 or 9
	showImpactBanner(
		(mode == "HeavySlam") and "SLAMMED BY VOID WAVE!" or "SWEPT BACK BY AQUA WAVE!",
		tier.CrestColor,
		tumble + 0.35
	)

	if cam then
		TweenService:Create(cam, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {FieldOfView = (mode == "HeavySlam") and 90 or 85}):Play()
		task.delay(0.45, function()
			if washToken == myToken and workspace.CurrentCamera then
				TweenService:Create(workspace.CurrentCamera, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {FieldOfView = 70}):Play()
			end
		end)
	end

	if not hum or not root or hum.Health <= 0 then return end

	clearWashConstraints()
	hum.PlatformStand = true

	-- Splash particles directly on character
	local splash = Instance.new("ParticleEmitter")
	splash.Name = "TsunamiHitSplash"
	splash.Color = ColorSequence.new(tier.CrestColor, tier.Color)
	splash.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 3.2), NumberSequenceKeypoint.new(1, 0)})
	splash.Rate = 85
	splash.Speed = NumberRange.new(8, 22)
	splash.Lifetime = NumberRange.new(0.35, 0.7)
	splash.SpreadAngle = Vector2.new(180, 180)
	splash.Parent = root
	Debris:AddItem(splash, tumble + 0.2)

	local att = Instance.new("Attachment")
	att.Name = "TsunamiWashAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "TsunamiWashLV"
	lv.Attachment0 = att
	lv.MaxForce = 1e6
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
local waveFoamEmitter: ParticleEmitter? = nil
local safeLinePulse: Part? = nil
local lastAppliedCamOffset = Vector3.zero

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
	m.Name = "ClientTsunamiWave"
	m.Parent = cam
	waveModel = m

	local track = TsunamiConfig.Track
	local w = track.HalfWidth * 2 + 12

	waveCore = makeWavePart("CoreWall", m, Enum.Material.Neon)
	waveCore.Size = Vector3.new(w, track.WaveHeight, 10)

	waveShell = makeWavePart("OuterShell", m, Enum.Material.ForceField)
	waveShell.Size = Vector3.new(w + 6, track.WaveHeight + 4, 24)

	waveCrest = makeWavePart("CrestRoll", m, Enum.Material.Neon, Enum.PartType.Cylinder)
	waveCrest.Size = Vector3.new(w + 4, 20, 20)

	waveBaseFoam = makeWavePart("BaseFoam", m, Enum.Material.Neon)
	waveBaseFoam.Size = Vector3.new(w + 6, 6, 20)

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "TsunamiFoam"
	pe.Enabled = false
	pe.Rate = 55
	pe.Speed = NumberRange.new(12, 26)
	pe.Lifetime = NumberRange.new(0.45, 0.9)
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 5.5), NumberSequenceKeypoint.new(1, 0)})
	pe.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1)})
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.Parent = waveBaseFoam
	waveFoamEmitter = pe

	safeLinePulse = makeWavePart("SafeLinePulse", m, Enum.Material.Neon)
	safeLinePulse.Size = Vector3.new(track.HalfWidth * 2, 1.2, 4.0)
	safeLinePulse.CFrame = CFrame.new(track.CenterX, 0.7, track.EndZ)
end

local function hideClientWave()
	if waveCore then waveCore.Transparency = 1 end
	if waveShell then waveShell.Transparency = 1 end
	if waveCrest then waveCrest.Transparency = 1 end
	if waveBaseFoam then waveBaseFoam.Transparency = 1 end
	if safeLinePulse then safeLinePulse.Transparency = 1 end
	if waveFoamEmitter then waveFoamEmitter.Enabled = false end
	if lastAppliedCamOffset ~= Vector3.zero then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.CameraOffset = Vector3.zero
		end
		lastAppliedCamOffset = Vector3.zero
	end
end

local function updateClientWave()
	local st = tsunamiState
	if not st then
		hideClientWave()
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	ensureClientWaveRig()
	local wc, ws, wcr, wbf, slp = waveCore, waveShell, waveCrest, waveBaseFoam, safeLinePulse
	if not wc or not ws or not wcr or not wbf or not slp then return end

	local tier = TsunamiConfig.Tiers[st.WaveType] or TsunamiConfig.Tiers.Aqua
	local track = TsunamiConfig.Track
	local now = workspace:GetServerTimeNow()
	local w = track.HalfWidth * 2 + 12

	if st.Phase == "Telegraph" then
		local elapsed = math.max(0, now - (st.TelegraphStartTime or now))
		local alpha = math.clamp(elapsed / track.TelegraphSeconds, 0, 1)
		local pulse = 0.5 + 0.5 * math.sin(now * 14)
		local h = 18 + (track.WaveHeight - 18) * alpha
		local z = st.StartZ or track.StartZ
		local fy = TsunamiConfig.GetFloorYAtZ(z)

		wc.Color = tier.Color
		wc.Size = Vector3.new(w, h, 10)
		wc.CFrame = CFrame.new(track.CenterX, fy + h * 0.5, z)
		wc.Transparency = 0.35 + (1 - alpha) * 0.35

		ws.Color = tier.ShellColor
		ws.Size = Vector3.new(w + 6, h + 4, 22)
		ws.CFrame = CFrame.new(track.CenterX, fy + h * 0.5, z)
		ws.Transparency = 0.45

		wcr.Color = tier.CrestColor
		wcr.Size = Vector3.new(w + 4, 10 + 10 * alpha, 10 + 10 * alpha)
		wcr.CFrame = CFrame.new(track.CenterX, fy + h, z + 3) * CFrame.Angles(now * 2.0, 0, 0)
		wcr.Transparency = 0.28

		wbf.Color = tier.CrestColor
		wbf.CFrame = CFrame.new(track.CenterX, fy + 2.5, z + 8)
		wbf.Transparency = 0.35

		slp.Color = tier.Color
		slp.CFrame = CFrame.new(track.CenterX, 0.7, track.EndZ)
		slp.Transparency = 0.25 + pulse * 0.45

		if waveFoamEmitter then
			waveFoamEmitter.Color = ColorSequence.new(tier.CrestColor, tier.Color)
			waveFoamEmitter.Enabled = true
		end
		if hum and lastAppliedCamOffset ~= Vector3.zero then
			hum.CameraOffset = Vector3.zero
			lastAppliedCamOffset = Vector3.zero
		end

	elseif st.Phase == "Active" then
		local waveZ = TsunamiConfig.ComputeWaveZ(st.StartZ or track.StartZ, st.StartTime or now, st.Speed or tier.Speed, now)
		if waveZ > track.DissipateTailZ then
			hideClientWave()
			return
		end

		local fade = 0
		if waveZ > -235 then
			fade = math.clamp((waveZ - (-235)) / (track.DissipateTailZ - (-235)), 0, 1)
		end
		local h = track.WaveHeight * (1 - fade * 0.75)
		local fy = TsunamiConfig.GetFloorYAtZ(waveZ)
		local rollAng = now * (st.Speed or tier.Speed) * 0.14

		wc.Color = tier.Color
		wc.Size = Vector3.new(w, h, 10)
		wc.CFrame = CFrame.new(track.CenterX, fy + h * 0.5, waveZ)
		wc.Transparency = math.clamp(0.32 + fade * 0.68, 0, 1)

		ws.Color = tier.ShellColor
		ws.Size = Vector3.new(w + 6, h + 4, 24)
		ws.CFrame = CFrame.new(track.CenterX, fy + h * 0.5, waveZ)
		ws.Transparency = math.clamp(0.48 + fade * 0.52, 0, 1)

		wcr.Color = tier.CrestColor
		wcr.Size = Vector3.new(w + 4, 20 * (1 - fade * 0.5), 20 * (1 - fade * 0.5))
		wcr.CFrame = CFrame.new(track.CenterX, fy + h * 0.96, waveZ + 6) * CFrame.Angles(rollAng, 0, 0)
		wcr.Transparency = math.clamp(0.18 + fade * 0.82, 0, 1)

		wbf.Color = tier.CrestColor
		wbf.CFrame = CFrame.new(track.CenterX, fy + 2.8, waveZ + 11)
		wbf.Transparency = math.clamp(0.22 + fade * 0.78, 0, 1)

		slp.Color = tier.Color
		slp.CFrame = CFrame.new(track.CenterX, 0.7, track.EndZ)
		slp.Transparency = math.clamp(0.35 + fade * 0.65, 0, 1)

		if waveFoamEmitter then
			waveFoamEmitter.Color = ColorSequence.new(tier.CrestColor, tier.Color)
			waveFoamEmitter.Enabled = fade < 0.75
		end

		local isSubmerged = false
		if hum and root and hum.Health > 0 then
			isSubmerged = TsunamiConfig.IsInTrackHitBounds(root.Position)
				and root.Position.Z >= waveZ - 14
				and root.Position.Z <= waveZ + 12
				and TsunamiConfig.FindContainingShelter(root.Position) == nil
				and fade < 0.8

			if isSubmerged and not drownOverlayActive then
				local waveSpd = st.Speed or tier.Speed
				local curV = root.AssemblyLinearVelocity
				if curV.Z < waveSpd * 1.1 then
					root.AssemblyLinearVelocity = Vector3.new(curV.X, math.max(curV.Y, 6), waveSpd * 1.15)
				end
				surgeTint.BackgroundColor3 = tier.Color
				surgeTint.BackgroundTransparency = math.min(surgeTint.BackgroundTransparency, 0.55)
				tsunamiBlur.Size = math.max(tsunamiBlur.Size, 10)
			end

			local dist = math.abs(root.Position.Z - waveZ)
			if dist < 140 and fade < 0.9 then
				local atten = (1 - dist / 140) * (1 - fade)
				if TsunamiConfig.FindContainingShelter(root.Position) ~= nil then
					atten *= 0.25
				elseif isSubmerged then
					atten = math.max(atten, 1.15)
				end
				local amp = atten * 0.95
				local off = Vector3.new((math.random() * 2 - 1) * amp, (math.random() * 2 - 1) * amp * 0.65, 0)
				hum.CameraOffset = off
				lastAppliedCamOffset = off
			elseif lastAppliedCamOffset ~= Vector3.zero then
				hum.CameraOffset = Vector3.zero
				lastAppliedCamOffset = Vector3.zero
			end
		end

		if not isSubmerged and not drownOverlayActive and os.clock() >= impactOverlayUntil then
			if surgeTint.BackgroundTransparency < 0.99 then
				surgeTint.BackgroundTransparency = math.min(1, surgeTint.BackgroundTransparency + 0.04)
			end
			if tsunamiBlur.Size > 0.1 then
				tsunamiBlur.Size = math.max(0, tsunamiBlur.Size - 0.6)
			end
			if impactBanner.Visible then
				impactBanner.Visible = false
			end
		end
	else
		hideClientWave()
		if not drownOverlayActive and os.clock() >= impactOverlayUntil then
			if surgeTint.BackgroundTransparency < 0.99 then
				surgeTint.BackgroundTransparency = math.min(1, surgeTint.BackgroundTransparency + 0.05)
			end
			if tsunamiBlur.Size > 0.1 then
				tsunamiBlur.Size = math.max(0, tsunamiBlur.Size - 0.8)
			end
			if impactBanner.Visible then
				impactBanner.Visible = false
			end
		end
	end
end

TsunamiSync.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then return end
	local prevPhase = tsunamiState and tsunamiState.Phase or "Idle"
	tsunamiState = payload
	if payload.Phase == "Telegraph" and (payload.WaveId ~= lastTelegraphedWaveId or prevPhase ~= "Telegraph") then
		lastTelegraphedWaveId = payload.WaveId or -1
		clientBus:Fire("PlaySFX", payload.WaveType == "Gold" and "TsunamiGoldAlert" or "TsunamiTelegraph")
	end
end)

-- Update guide beam target & self-heal camera immediately whenever Character exists!
RunService.RenderStepped:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local cam = workspace.CurrentCamera
	if hum and cam and (cam.CameraType == Enum.CameraType.Scriptable or cam.CameraType == Enum.CameraType.Fixed) then
		cam.CameraType = Enum.CameraType.Custom
		cam.CameraSubject = hum
	end

	updateClientWave()
	stepChuteRide()
	updateHoloEgg(os.clock())

	local target, _ = computeGuideTarget()
	if not target then
		if guideBeam then guideBeam.Enabled = false end
		return
	end
	ensureGuideBeam()
	if guideBeam and guideTargetPart then
		guideBeam.Enabled = true
		guideTargetPart.Position = target
	end
end)

-- === FLOATING +$ CASH POPUP ===
local function spawnFloatingText(pos: Vector3, text: string, color: Color3?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.Transparency = 1
	p.Size = Vector3.new(0.5, 0.5, 0.5)
	p.Position = pos
	p.Parent = workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(5.5, 0, 1.8, 0)
	bb.AlwaysOnTop = true
	bb.Parent = p

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = text
	lbl.TextColor3 = color or Color3.fromRGB(60, 255, 145)
	lbl.TextStrokeTransparency = 0.15
	lbl.TextScaled = true
	lbl.Parent = bb

	TweenService:Create(p, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = pos + Vector3.new(0, 5.5, 0),
	}):Play()
	TweenService:Create(lbl, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(p, 1.2)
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
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = Vector3.new(thickness or 0.55, thickness or 0.55, dist)
	part.CFrame = CFrame.lookAt((p1 + p2) * 0.5, p2)
	part.Parent = workspace
	TweenService:Create(part, TweenInfo.new(duration), {Transparency = 1}):Play()
	Debris:AddItem(part, duration + 0.05)
end

-- === SHOCKWAVE RING HELPER ===
local function spawnBurstRing(center: Vector3, maxRadius: number, color: Color3, dur: number)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CastShadow = false
	ring.Material = Enum.Material.SmoothPlastic
	ring.Color = color
	ring.Transparency = 0.25
	ring.Size = Vector3.new(0.6, 4, 4)
	ring.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.4, maxRadius * 2, maxRadius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, dur + 0.05)
end

-- === METEOR STRIKE VFX ===
local function playMeteorStrike(impactPos: Vector3)
	local meteor = Instance.new("Part")
	meteor.Shape = Enum.PartType.Ball
	meteor.Anchored = true
	meteor.CanCollide = false
	meteor.Material = Enum.Material.Neon
	meteor.Color = Color3.fromRGB(255, 168, 72)
	meteor.Size = Vector3.new(16, 16, 16)
	meteor.Position = impactPos + Vector3.new(130, 280, -110)
	meteor.Parent = workspace

	local trail = Instance.new("ParticleEmitter")
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 220, 72), Color3.fromRGB(255, 58, 204))
	trail.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 12), NumberSequenceKeypoint.new(1, 0)})
	trail.Rate = 95
	trail.Lifetime = NumberRange.new(0.45, 0.85)
	trail.Parent = meteor

	-- Brief sky flash beacon showing players across the whole map where the meteor is about to hit
	local telegraph = Instance.new("Part")
	telegraph.Shape = Enum.PartType.Cylinder
	telegraph.Anchored = true
	telegraph.CanCollide = false
	telegraph.CastShadow = false
	telegraph.Material = Enum.Material.Neon
	telegraph.Color = Color3.fromRGB(255, 80, 210)
	telegraph.Transparency = 0.65
	telegraph.Size = Vector3.new(280, 4.5, 4.5)
	telegraph.CFrame = CFrame.new(impactPos + Vector3.new(0, 140, 0)) * CFrame.Angles(0, 0, math.rad(90))
	telegraph.Parent = workspace
	TweenService:Create(telegraph, TweenInfo.new(1.75), {Transparency = 0.25}):Play()

	local tw = TweenService:Create(meteor, TweenInfo.new(1.75, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = impactPos + Vector3.new(0, 4, 0),
	})
	tw:Play()
	tw.Completed:Connect(function()
		spawnBurstRing(impactPos + Vector3.new(0, 0.8, 0), 72, Color3.fromRGB(255, 85, 220), 1.3)
		spawnBurstRing(impactPos + Vector3.new(0, 1.5, 0), 46, Color3.fromRGB(255, 220, 60), 0.95)
		TweenService:Create(telegraph, TweenInfo.new(0.65), {Transparency = 1, Size = Vector3.new(280, 12, 12)}):Play()
		Debris:AddItem(telegraph, 0.7)
		meteor:Destroy()
	end)
end

-- === SECRET NEBULA AURORA SKY EVENT ===
local function playSecretSkyBurst()
	TweenService:Create(Lighting, TweenInfo.new(1.0), {
		Ambient = Color3.fromRGB(70, 200, 230),
		OutdoorAmbient = Color3.fromRGB(210, 90, 255),
	}):Play()
	task.delay(6.0, function()
		-- Restore ambient matching current Day/Night state instead of stale pre-transition snapshot
		local isNight = Lighting.ClockTime >= 18.5 or Lighting.ClockTime < 6.0
		local target = isNight and GameConfig.Lighting.Night or GameConfig.Lighting.Day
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

local function showRaidTrackerOnThief(thiefUserId: number)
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
		beam.Width0 = 0.75
		beam.Width1 = 1.1
		beam.FaceCamera = true
		beam.TextureSpeed = 3.0
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 55, 85), Color3.fromRGB(255, 215, 65))
		beam.Parent = tChar
	end

	local cleaned = false
	local function cleanup()
		if cleaned then return end
		cleaned = true
		if hl.Parent then hl:Destroy() end
		if beam and beam.Parent then beam:Destroy() end
		if a0 and a0.Parent then a0:Destroy() end
		if a1 and a1.Parent then a1:Destroy() end
	end

	local attrConn: RBXScriptConnection?
	attrConn = tRoot:GetAttributeChangedSignal("CarryingStolen"):Connect(function()
		if tRoot:GetAttribute("CarryingStolen") ~= true then
			if attrConn then attrConn:Disconnect() end
			cleanup()
		end
	end)

	task.delay(15, function()
		if attrConn and attrConn.Connected then attrConn:Disconnect() end
		cleanup()
	end)
end

-- === VFX EVENT DISPATCHER ===
VFXEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any)
	if kind == "OpenPanel" and clientBus then
		clientBus:Fire("OpenPanel", arg1)
	elseif kind == "DeRustStart" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 8, Color3.fromRGB(0, 255, 225), 0.7)
	elseif kind == "DeRustComplete" and typeof(arg1) == "table" then
		if typeof(arg1.Position) == "Vector3" then
			spawnBurstRing(arg1.Position + Vector3.new(0, 2, 0), 14, Color3.fromRGB(255, 215, 65), 0.85)
		end
		if clientBus then
			clientBus:Fire("DeRustReveal", arg1)
		end
	elseif kind == "SecretSkyBurst" then
		playSecretSkyBurst()
	elseif kind == "MeteorStrike" and typeof(arg1) == "Vector3" then
		playMeteorStrike(arg1)
	elseif kind == "BossTelegraph" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 0.8, 0), (tonumber(arg2) or 32) * 0.65, Color3.fromRGB(255, 185, 50), 0.9)
	elseif kind == "GuardAlert" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 14, Color3.fromRGB(255, 55, 65), 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 6.5, 0), "! SPOTTED !", Color3.fromRGB(255, 75, 75))
	elseif kind == "BossShockwave" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1, 0), tonumber(arg2) or 32, Color3.fromRGB(255, 90, 35), 0.6)
	elseif kind == "HazardHit" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1, 0), 11, Color3.fromRGB(255, 65, 85), 0.45)
	elseif kind == "StunSwing" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 9, Color3.fromRGB(0, 240, 255), 0.35)
	elseif kind == "StunHit" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 12, Color3.fromRGB(255, 235, 60), 0.5)
		spawnFloatingText(arg1 + Vector3.new(0, 4, 0), "ZAPPED!", Color3.fromRGB(0, 245, 255))
	elseif kind == "GrappleZip" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
		spawnQuickBeam(arg1, arg2, Color3.fromRGB(0, 255, 235), 0.45, 0.45)
	elseif kind == "RaidAlert" and typeof(arg1) == "number" then
		showRaidTrackerOnThief(arg1)
	elseif kind == "StolenRelicReturned" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
		spawnQuickBeam(arg1, arg2, Color3.fromRGB(255, 215, 65), 0.7, 0.9)
		spawnBurstRing(arg2 + Vector3.new(0, 1.5, 0), 14, Color3.fromRGB(60, 255, 145), 0.7)
		spawnFloatingText(arg1 + Vector3.new(0, 4.5, 0), "LOOT RETURNED!", Color3.fromRGB(255, 215, 65))
	elseif kind == "ShieldLocked" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 14, Color3.fromRGB(45, 255, 145), 0.6)
	elseif kind == "JumpPadBoost" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1, 12, Color3.fromRGB(0, 255, 215), 0.5)
	elseif kind == "OverdriveBoost" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 22, Color3.fromRGB(255, 218, 72), 0.75)
		spawnBurstRing(arg1 + Vector3.new(0, 2.5, 0), 14, Color3.fromRGB(64, 226, 255), 0.6)
		spawnFloatingText(arg1 + Vector3.new(0, 5.5, 0), "OVERDRIVE +35% SPEED!", Color3.fromRGB(255, 224, 84))
	elseif kind == "UpgradeBought" then
		local pos = getPlayerPos()
		if pos then
			spawnBurstRing(pos, 11, Color3.fromRGB(45, 235, 120), 0.55)
			spawnFloatingText(pos + Vector3.new(0, 4, 0), "UPGRADED!", Color3.fromRGB(60, 255, 145))
		end
	elseif kind == "FusionComplete" then
		local pos = getPlayerPos()
		if pos then
			spawnBurstRing(pos, 16, Color3.fromRGB(185, 85, 255), 0.8)
			spawnFloatingText(pos + Vector3.new(0, 4.5, 0), "FUSED!", Color3.fromRGB(215, 115, 255))
		end
	elseif kind == "SpinResult" then
		local pos = getPlayerPos()
		if pos then
			spawnBurstRing(pos, 15, Color3.fromRGB(255, 210, 55), 0.8)
			spawnFloatingText(pos + Vector3.new(0, 4.5, 0), "WIN: " .. tostring(arg1), Color3.fromRGB(255, 220, 65))
		end
	elseif kind == "RebirthBurst" then
		local pos = getPlayerPos()
		if pos then
			spawnBurstRing(pos, 26, Color3.fromRGB(255, 215, 55), 1.1)
		end
	elseif kind == "TsunamiHit" and typeof(arg1) == "Vector3" then
		local tier = typeof(arg2) == "string" and TsunamiConfig.Tiers[arg2] or TsunamiConfig.Tiers.Aqua
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 26, tier.Color, 0.75)
		spawnBurstRing(arg1 + Vector3.new(0, 2.5, 0), 16, tier.CrestColor, 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 5.5, 0), tier.HitMode == "DrownKO" and "DROWNED!" or "SWEPT BACK!", tier.Color)
		applyClientWashBack(tier, arg3)
	elseif kind == "BountyClaimed" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 2.0, 0), 22, Color3.fromRGB(255, 218, 55), 0.75)
		spawnFloatingText(arg1 + Vector3.new(0, 6.0, 0), "BOUNTY +$" .. tostring(arg2 or ""), Color3.fromRGB(255, 224, 72))
	elseif kind == "BountyLaunder" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.5, 0), 20, Color3.fromRGB(60, 255, 145), 0.75)
		spawnBurstRing(arg1 + Vector3.new(0, 2.6, 0), 13, Color3.fromRGB(255, 218, 55), 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 5.5, 0), "LAUNDERED +$" .. tostring(arg2 or ""), Color3.fromRGB(60, 255, 145))
	elseif kind == "BountyDroneHit" and typeof(arg1) == "Vector3" then
		spawnBurstRing(arg1 + Vector3.new(0, 1.8, 0), 16, Color3.fromRGB(255, 58, 92), 0.55)
		spawnFloatingText(arg1 + Vector3.new(0, 5.2, 0), "ENFORCER ZAP! -20%", Color3.fromRGB(255, 88, 108))
	elseif kind == "BountyLaserTelegraph" and typeof(arg1) == "Vector3" then
		local rad = tonumber(arg2) or 11
		local dur = tonumber(arg3) or 1.6
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.CanCollide = false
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
		lockLine.CastShadow = false
		lockLine.Material = Enum.Material.Neon
		lockLine.Color = Color3.fromRGB(255, 52, 92)
		lockLine.Transparency = 0.65
		lockLine.Size = Vector3.new(180, 0.8, 0.8)
		lockLine.CFrame = CFrame.new(arg1 + Vector3.new(0, 90, 0)) * CFrame.Angles(0, 0, math.rad(90))
		lockLine.Parent = workspace
		Debris:AddItem(lockLine, dur + 0.05)
	elseif kind == "BountyLaserStrike" and typeof(arg1) == "Vector3" then
		local rad = tonumber(arg2) or 11
		local pillar = Instance.new("Part")
		pillar.Shape = Enum.PartType.Cylinder
		pillar.Anchored = true
		pillar.CanCollide = false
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
		spawnBurstRing(arg1 + Vector3.new(0, 0.8, 0), rad * 1.5, Color3.fromRGB(255, 65, 85), 0.55)
		spawnBurstRing(arg1 + Vector3.new(0, 1.8, 0), rad * 0.95, Color3.fromRGB(255, 224, 72), 0.45)
	elseif kind == "ReturnChuteStart" then
		startChuteRide()
		local pos = typeof(arg1) == "Vector3" and arg1 or getPlayerPos()
		if pos then
			spawnFloatingText(pos + Vector3.new(0, 5, 0), "EXPRESS RETURN!", Color3.fromRGB(0, 245, 255))
		end
	elseif kind == "TsunamiDeal" and typeof(arg1) == "number" then
		local seg = TsunamiConfig.Segments[arg1]
		local tier = typeof(arg2) == "string" and TsunamiConfig.Tiers[arg2] or TsunamiConfig.Tiers.Aqua
		if seg then
			spawnBurstRing(Vector3.new(TsunamiConfig.Track.CenterX, seg.FloorY + 0.6, (seg.MinZ + seg.MaxZ) * 0.5), 56, tier.Color, 0.7)
		end
	end
end)
