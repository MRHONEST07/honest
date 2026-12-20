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
local UIKit = require(script.Parent:WaitForChild("HUD"):WaitForChild("UIKit"))
local Remotes = RS:WaitForChild("Remotes")
local VFXEvent = Remotes:WaitForChild("VFXEvent") :: RemoteEvent
local FloatingCash = Remotes:WaitForChild("FloatingCash") :: RemoteEvent
local OnboardingSync = Remotes:WaitForChild("OnboardingSync") :: RemoteEvent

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
		-- Point into Zone 2 Pillar Canyon across the Z = -380 arch!
		return Vector3.new(0, 4.0, -400), "EXPLORE CANYON OR RAID RIVALS!"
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

-- Update guide beam target & self-heal camera immediately whenever Character exists!
RunService.RenderStepped:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local cam = workspace.CurrentCamera
	if hum and cam and (cam.CameraType == Enum.CameraType.Scriptable or cam.CameraType == Enum.CameraType.Fixed) then
		cam.CameraType = Enum.CameraType.Custom
		cam.CameraSubject = hum
	end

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
VFXEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any)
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
	end
end)
