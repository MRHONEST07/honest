--!native
--!strict
-- Hybrid PvE Patrol Guards (18 total + 3 Bosses) & 3 Unified Overlap Hazard Classes (Pulse / Sweeper / Rotator)
-- Empty-handed players see pure time-function Lerp + pingpong patrols; carrying thieves trigger leashed pursuit!
-- 20Hz server tick; static/dynamic local-space overlap checks; chase/turnaround flash telegraph; 25% Cash Insurance on drop.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local GameConfig = require(RS.Config.GameConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local FormatUtil = require(RS.Shared.FormatUtil)
local DataProfileService = require(script.Parent.DataProfileService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local WorldCycleService = require(script.Parent.WorldCycleService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local BountyService = require(script.Parent.BountyService)
local Analytics = require(game:GetService("ServerScriptService"):WaitForChild("Analytics"))

local PvEGuardService = {}

local TICK_INTERVAL = 0.05
local TURN_WARN_WINDOW = 0.5
local COLOR_WARN_RED = Color3.fromRGB(255, 55, 65)
local COLOR_WARN_AMBER = Color3.fromRGB(255, 190, 45)

type HazardDamage = {Lethal: boolean, PushForce: number, SlowDuration: number, CanDropRelic: boolean, Reason: string}
type PlayerSnapshot = {Player: Player, Pos: Vector3, FeetOffset: number, HeadOffset: number, Cloaked: boolean, NewbieProtected: boolean, Carrying: boolean}
type FlashPart = {Part: BasePart, BaseColor: Color3}
type GuardSpec = {Name: string, Rookie: boolean, A: Vector3, B: Vector3, Speed: number, ChaseSpeed: number, DetectRadius: number, MinX: number, MaxX: number, MinZ: number, MaxZ: number, Phase: number, HoverY: number, Radius: number, VertTol: number, Label: string}
type GuardAgent = {Model: Model, PointA: Vector3, PointB: Vector3, DirAB: Vector3, LegTime: number, Phase: number, HoverY: number, CurrentPos: Vector3, ChaseSpeed: number, DetectRadiusSq: number, MinX: number, MaxX: number, MinZ: number, MaxZ: number, ContactRadiusSq: number, VerticalTolerance: number, UseWaddle: boolean, IsZone1Rookie: boolean, ZoneLabel: string, FlashParts: {FlashPart}, WarnState: number, IsChasing: boolean, PursuitTargetUserId: number?, BurstUntil: number, AlertGui: BillboardGui?, AlertLabel: TextLabel?, HideGuiWhenIdle: boolean, IdleLabel: string, IdleColor: Color3}
type BossEntity = {Name: string, Model: Model, HomePos: Vector3, OrbitRadius: number, AttackRadius: number, NextAttackAt: number, AttackInterval: number}
type PulseStyle = {Cycle: number, WarnAt: number, ActiveAt: number, OffColor: Color3, OffTrans: number, WarnColor: Color3, WarnTrans: number, ActiveColor: Color3, ActiveTrans: number}
type PulseHazard = {Part: BasePart, Half: Vector3, IsCylinder: boolean, HalfX: number, RadiusSq: number, CycleOffset: number, Style: PulseStyle?, LastPhase: number, Damage: HazardDamage, VisualBars: {BasePart}?}
type SweeperHazard = {Part: BasePart, Half: Vector3, BaseX: number, BaseY: number, BaseZ: number, Phase: number, YAmp: number, YFreq: number, ZAmp: number, ZFreq: number, Damage: HazardDamage}
type RotatorHazard = {Part: BasePart, Half: Vector3, CenterPos: Vector3, SpinSpeed: number, Phase: number, Damage: HazardDamage}

local DMG_STARTER: HazardDamage = {Lethal = false, PushForce = 38, SlowDuration = 1.0, CanDropRelic = false, Reason = "Warning Laser"}
local DMG_SWEEP: HazardDamage   = {Lethal = false, PushForce = 52, SlowDuration = 1.8, CanDropRelic = true,  Reason = "Radiation Sweeper Laser"}
local DMG_SPINNER: HazardDamage = {Lethal = false, PushForce = 64, SlowDuration = 2.0, CanDropRelic = true,  Reason = "Canyon Spinner Bar"}
local DMG_PULSE: HazardDamage   = {Lethal = true,  PushForce = 0,  SlowDuration = 0,   CanDropRelic = false, Reason = "Abyss Pulse Laser"}
local DMG_GEYSER: HazardDamage  = {Lethal = true,  PushForce = 0,  SlowDuration = 0,   CanDropRelic = false, Reason = "Temple Crystal Geyser"}
local DMG_ROTATOR: HazardDamage = {Lethal = true,  PushForce = 0,  SlowDuration = 0,   CanDropRelic = false, Reason = "Temple Rune Sweep"}

local STYLE_PULSE_LASER: PulseStyle = {Cycle = 4.4, WarnAt = 1.6, ActiveAt = 2.2, OffColor = Color3.fromRGB(140, 80, 200), OffTrans = 0.92, WarnColor = Color3.fromRGB(255, 220, 45), WarnTrans = 0.45, ActiveColor = Color3.fromRGB(255, 40, 100), ActiveTrans = 0.10}
local STYLE_GEYSER: PulseStyle = {Cycle = 4.4, WarnAt = 1.5, ActiveAt = 2.6, OffColor = Color3.fromRGB(168, 122, 235), OffTrans = 0.94, WarnColor = Color3.fromRGB(255, 214, 62), WarnTrans = 0.55, ActiveColor = Color3.fromRGB(255, 72, 168), ActiveTrans = 0.15}

local GUARD_SPECS: {GuardSpec} = {
	{Name = "StarterRookie_1", Rookie = true,  A = Vector3.new(-255, 3.6, -135),    B = Vector3.new(255, 3.6, -135),    Speed = 16.5, ChaseSpeed = 21.5, DetectRadius = 140, MinX = -280, MaxX = 280,   MinZ = -378,  MaxZ = -6,    Phase = 0.00, HoverY = 3.6,  Radius = 5.5, VertTol = 10, Label = "Rookie Guard"},
	{Name = "StarterRookie_2", Rookie = true,  A = Vector3.new(255, 3.6, -265),     B = Vector3.new(-255, 3.6, -265),   Speed = 16.5, ChaseSpeed = 21.5, DetectRadius = 140, MinX = -280, MaxX = 280,   MinZ = -378,  MaxZ = -6,    Phase = 0.00, HoverY = 3.6,  Radius = 5.5, VertTol = 10, Label = "Rookie Guard"},
	{Name = "CanyonGuard_1",   Rookie = false, A = Vector3.new(-66, 4.5, -420),     B = Vector3.new(-66, 4.5, -920),    Speed = 24.0, ChaseSpeed = 28.0, DetectRadius = 190, MinX = -280, MaxX = 280,   MinZ = -955,  MaxZ = -340,  Phase = 0.00, HoverY = 4.5,  Radius = 6.8, VertTol = 12, Label = "Canyon Guard"},
	{Name = "CanyonGuard_2",   Rookie = false, A = Vector3.new(66, 4.5, -920),      B = Vector3.new(66, 4.5, -420),     Speed = 24.0, ChaseSpeed = 28.0, DetectRadius = 190, MinX = -280, MaxX = 280,   MinZ = -955,  MaxZ = -340,  Phase = 0.00, HoverY = 4.5,  Radius = 6.8, VertTol = 12, Label = "Canyon Guard"},
	{Name = "CanyonGuard_3",   Rookie = false, A = Vector3.new(-240, 4.5, -580),    B = Vector3.new(240, 4.5, -580),    Speed = 22.0, ChaseSpeed = 28.0, DetectRadius = 190, MinX = -280, MaxX = 280,   MinZ = -955,  MaxZ = -340,  Phase = 0.25, HoverY = 4.5,  Radius = 6.8, VertTol = 12, Label = "Canyon Guard"},
	{Name = "CanyonGuard_4",   Rookie = false, A = Vector3.new(240, 4.5, -760),     B = Vector3.new(-240, 4.5, -760),   Speed = 22.0, ChaseSpeed = 28.0, DetectRadius = 190, MinX = -280, MaxX = 280,   MinZ = -955,  MaxZ = -340,  Phase = 0.75, HoverY = 4.5,  Radius = 6.8, VertTol = 12, Label = "Canyon Guard"},
	{Name = "BridgeGuard_1",   Rookie = false, A = Vector3.new(-124, 17.5, -1084),  B = Vector3.new(-96, 17.5, -1084),  Speed = 12.5, ChaseSpeed = 29.0, DetectRadius = 150, MinX = -125, MaxX = -95,   MinZ = -1515, MaxZ = -1005, Phase = 0.00, HoverY = 17.5, Radius = 3.8, VertTol = 8,  Label = "Bridge Sentry"},
	{Name = "BridgeGuard_2",   Rookie = false, A = Vector3.new(124, 17.5, -1260),   B = Vector3.new(96, 17.5, -1260),   Speed = 12.5, ChaseSpeed = 29.0, DetectRadius = 150, MinX = 95,   MaxX = 125,   MinZ = -1515, MaxZ = -1005, Phase = 0.50, HoverY = 17.5, Radius = 3.8, VertTol = 8,  Label = "Bridge Sentry"},
	{Name = "BridgeGuard_3",   Rookie = false, A = Vector3.new(-124, 17.5, -1436),  B = Vector3.new(-96, 17.5, -1436),  Speed = 12.5, ChaseSpeed = 29.0, DetectRadius = 150, MinX = -125, MaxX = -95,   MinZ = -1515, MaxZ = -1005, Phase = 0.25, HoverY = 17.5, Radius = 3.8, VertTol = 8,  Label = "Bridge Sentry"},
	{Name = "TempleGuard_1",   Rookie = false, A = Vector3.new(-180, 4.2, -1720),   B = Vector3.new(180, 4.2, -1720),   Speed = 24.0, ChaseSpeed = 32.0, DetectRadius = 210, MinX = -260, MaxX = 260,   MinZ = -2120, MaxZ = -1600, Phase = 0.00, HoverY = 4.2,  Radius = 7.4, VertTol = 12, Label = "Temple Guard"},
	{Name = "TempleGuard_2",   Rookie = false, A = Vector3.new(180, 4.2, -2000),    B = Vector3.new(-180, 4.2, -2000),  Speed = 24.0, ChaseSpeed = 32.0, DetectRadius = 210, MinX = -260, MaxX = 260,   MinZ = -2120, MaxZ = -1600, Phase = 0.50, HoverY = 4.2,  Radius = 7.4, VertTol = 12, Label = "Temple Guard"},
	{Name = "TempleGuard_3",   Rookie = false, A = Vector3.new(-165, 4.2, -1660),   B = Vector3.new(-165, 4.2, -2060),  Speed = 24.0, ChaseSpeed = 32.0, DetectRadius = 210, MinX = -260, MaxX = 260,   MinZ = -2120, MaxZ = -1600, Phase = 0.25, HoverY = 4.2,  Radius = 7.4, VertTol = 12, Label = "Temple Guard"},
	{Name = "TempleGuard_4",   Rookie = false, A = Vector3.new(165, 4.2, -2060),    B = Vector3.new(165, 4.2, -1660),   Speed = 24.0, ChaseSpeed = 32.0, DetectRadius = 210, MinX = -260, MaxX = 260,   MinZ = -2120, MaxZ = -1600, Phase = 0.75, HoverY = 4.2,  Radius = 7.4, VertTol = 12, Label = "Temple Guard"},
	{Name = "VoidGuard_1",     Rookie = false, A = Vector3.new(-165, 14.5, -2410),  B = Vector3.new(-155, 14.5, -2615), Speed = 26.0, ChaseSpeed = 34.0, DetectRadius = 210, MinX = -220, MaxX = -100,  MinZ = -2750, MaxZ = -2200, Phase = 0.00, HoverY = 14.5, Radius = 7.2, VertTol = 12, Label = "Void Guard"},
	{Name = "VoidGuard_2",     Rookie = false, A = Vector3.new(165, 14.5, -2615),   B = Vector3.new(155, 14.5, -2410),  Speed = 26.0, ChaseSpeed = 34.0, DetectRadius = 210, MinX = 100,  MaxX = 220,   MinZ = -2750, MaxZ = -2200, Phase = 0.50, HoverY = 14.5, Radius = 7.2, VertTol = 12, Label = "Void Guard"},
	{Name = "VoidGuard_3",     Rookie = false, A = Vector3.new(0, 14.5, -2290),     B = Vector3.new(0, 14.5, -2710),    Speed = 27.0, ChaseSpeed = 35.0, DetectRadius = 220, MinX = -210, MaxX = 210,   MinZ = -2750, MaxZ = -2200, Phase = 0.25, HoverY = 14.5, Radius = 7.2, VertTol = 12, Label = "Void Guard"},
	{Name = "VaultGuard_1",    Rookie = false, A = Vector3.new(-150, 26.5, -3010),  B = Vector3.new(150, 26.5, -3010),  Speed = 28.0, ChaseSpeed = 36.0, DetectRadius = 220, MinX = -195, MaxX = 195,   MinZ = -3325, MaxZ = -2915, Phase = 0.00, HoverY = 26.5, Radius = 7.6, VertTol = 14, Label = "Vault Sentinel"},
	{Name = "VaultGuard_2",    Rookie = false, A = Vector3.new(150, 26.5, -3230),   B = Vector3.new(-150, 26.5, -3230), Speed = 28.0, ChaseSpeed = 36.0, DetectRadius = 220, MinX = -195, MaxX = 195,   MinZ = -3325, MaxZ = -2915, Phase = 0.50, HoverY = 26.5, Radius = 7.6, VertTol = 14, Label = "Vault Sentinel"},
}

local hitCooldown: {[number]: number} = {}
local lastAlertNotify: {[number]: number} = {}
local hitWaveIdByUser: {[number]: number} = {}
local dealtSegments: {[number]: boolean} = {}
local lastWaveId = -1
local guards: {GuardAgent} = {}
local bosses: {BossEntity} = {}
local pulseHazards: {PulseHazard} = {}
local sweeperHazards: {SweeperHazard} = {}
local rotatorHazards: {RotatorHazard} = {}
local hazardsFolder: Folder

local function pingpong(t: number): (number, boolean, number)
	local u = t % 2
	if u < 1 then return u, true, 1 - u end
	return 2 - u, false, 2 - u
end

local function grantSingleEntryCashInsurance(player: Player, entry: CarryAndHatchService.CarriedEntry)
	if entry.StolenFromUserId ~= nil or entry.InsurancePaid then return end
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	entry.InsurancePaid = true
	local cashGain = math.max(15, math.floor(FormatUtil.GetRelicMarketValue(entry.RelicId, entry.Mutations) * GameConfig.CashInsuranceRate))
	prof.Coins += cashGain
	prof.TotalEarned += cashGain
	Analytics.LogSource(player, "Coins", cashGain, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PvECashInsurance")
	DataProfileService.Notify(player, string.format("25%% Cash Insurance! +%s credited!", FormatUtil.Cash(cashGain)), "Info", 4)
end

local function grantCashInsurance(player: Player)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local cashGain = 0
	for _, entry in CarryAndHatchService.GetCarried(player) do
		if entry.StolenFromUserId ~= nil or entry.InsurancePaid then continue end
		entry.InsurancePaid = true
		cashGain += math.max(15, math.floor(FormatUtil.GetRelicMarketValue(entry.RelicId, entry.Mutations) * GameConfig.CashInsuranceRate))
	end
	if cashGain > 0 then
		prof.Coins += cashGain
		prof.TotalEarned += cashGain
		Analytics.LogSource(player, "Coins", cashGain, prof.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PvECashInsurance")
		DataProfileService.Notify(player, string.format("25%% Cash Insurance! +%s credited!", FormatUtil.Cash(cashGain)), "Info", 4)
	end
end

local function handleRelicDrop(player: Player, origin: Vector3, dropReason: string?)
	if dropReason and #CarryAndHatchService.GetCarried(player) > 0 then
		grantCashInsurance(player)
		CarryAndHatchService.DropCarriedRelics(player, dropReason, true)
	end
	DataProfileService.FireVFX(player, "HazardHit", origin)
end

local function killPlayerByNpc(player: Player, origin: Vector3, npcName: string)
	local now = workspace:GetServerTimeNow()
	if (now - (hitCooldown[player.UserId] or 0)) < 1.2 then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or not char:FindFirstChild("HumanoidRootPart") then return end
	hitCooldown[player.UserId] = now
	handleRelicDrop(player, origin, "Eliminated by " .. npcName)
	DataProfileService.Notify(player, "CAUGHT by " .. npcName .. "! Train Speed on the Treadmill to outrun them!", "Warning", 3.5)
	hum.Health = 0
end

local function hitPlayerNonLethal(player: Player, origin: Vector3, pushForce: number, slowDuration: number, canDropRelic: boolean, reason: string)
	local now = workspace:GetServerTimeNow()
	if (now - (hitCooldown[player.UserId] or 0)) < 1.6 then return end
	hitCooldown[player.UserId] = now
	local meta = DataProfileService.GetMeta(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not meta or not root then return end

	local dir = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
	dir = (dir.Magnitude < 0.5) and Vector3.new(0, 0, 1) or dir.Unit
	root.AssemblyLinearVelocity = dir * pushForce + Vector3.new(0, 34, 0)
	meta.SlowedUntil = math.max(meta.SlowedUntil, now + slowDuration)

	local isNewbieProtected = now < meta.NewbieEndTime and root.Position.Z > -380
	local shouldDrop = canDropRelic and not isNewbieProtected and #CarryAndHatchService.GetCarried(player) > 0
	handleRelicDrop(player, origin, shouldDrop and reason or nil)
	if not shouldDrop then DataProfileService.Notify(player, "Knocked back by " .. reason .. "!", "Warning", 2.2) end
end

local function applyHazardDamage(snap: PlayerSnapshot, origin: Vector3, dmg: HazardDamage)
	if dmg.Lethal then
		killPlayerByNpc(snap.Player, origin, dmg.Reason)
	else
		hitPlayerNonLethal(snap.Player, origin, dmg.PushForce, dmg.SlowDuration, dmg.CanDropRelic, dmg.Reason)
	end
end

local function isOverlappingHazard(snap: PlayerSnapshot, part: BasePart, half: Vector3, isCyl: boolean, halfX: number, radiusSq: number): boolean
	local lp = part.CFrame:PointToObjectSpace(snap.Pos)
	if isCyl then
		return math.abs(lp.X) <= halfX + 2.2 and (lp.Y * lp.Y + lp.Z * lp.Z) <= radiusSq
	end
	if math.abs(lp.X) > half.X + 1.1 or math.abs(lp.Z) > half.Z + 1.1 then return false end
	return (lp.Y - snap.FeetOffset) <= half.Y and (lp.Y + snap.HeadOffset) >= -half.Y
end

local function spawnTelegraphedBossShockwave(boss: BossEntity, center: Vector3)
	local ring = Instance.new("Part")
	ring.Name, ring.Shape = "BossWarningRing", Enum.PartType.Cylinder
	ring.Anchored, ring.CanCollide, ring.CastShadow = true, false, false
	ring.Material, ring.Color, ring.Transparency = Enum.Material.SmoothPlastic, Color3.fromRGB(255, 84, 84), 0.45
	ring.Size = Vector3.new(0.45, 6, 6)
	ring.CFrame = CFrame.new(center.X, center.Y + 0.35, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = hazardsFolder

	DataProfileService.FireVFX(nil, "BossTelegraph", center, boss.AttackRadius)

	task.spawn(function()
		local steps, maxDia = 14, boss.AttackRadius * 2
		for s = 1, steps do
			if not ring.Parent then return end
			local alpha = s / steps
			local dia = 6 + (maxDia - 6) * alpha
			ring.Size = Vector3.new(0.45, dia, dia)
			ring.Transparency = 0.55 - alpha * 0.35
			task.wait(1.40 / steps)
		end
		if ring.Parent then
			ring.Color, ring.Transparency = Color3.fromRGB(255, 220, 70), 0.05
			Debris:AddItem(ring, 0.35)
		end
		DataProfileService.FireVFX(nil, "BossShockwave", center, boss.AttackRadius)
		for _, player in Players:GetPlayers() do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z).Magnitude <= boss.AttackRadius and math.abs(root.Position.Y - center.Y) <= 12 then
				killPlayerByNpc(player, center, boss.Name)
			end
		end
	end)
end

local function createHoverChaseTag(model: Model): (BillboardGui?, TextLabel?)
	local adornee = (model:FindFirstChild("Chassis") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")) :: BasePart?
	if not adornee then return nil, nil end
	local bb = Instance.new("BillboardGui")
	bb.Name = "ChaseAlertTag"
	bb.Size = UDim2.new(7.5, 0, 2.0, 0)
	bb.StudsOffset = Vector3.new(0, 4.8, 0)
	bb.MaxDistance = 200
	bb.Enabled = false
	bb.Parent = adornee

	local fr = Instance.new("Frame")
	fr.Size = UDim2.fromScale(1, 1)
	fr.BackgroundColor3 = Color3.fromRGB(130, 18, 28)
	fr.BackgroundTransparency = 0.12
	fr.Parent = bb
	Instance.new("UICorner", fr).CornerRadius = UDim.new(0.25, 0)
	local st = Instance.new("UIStroke", fr)
	st.Color = Color3.fromRGB(255, 210, 65)
	st.Thickness = 2

	local lbl = Instance.new("TextLabel")
	lbl.Name = "StatusText"
	lbl.Size = UDim2.fromScale(0.94, 0.84)
	lbl.Position = UDim2.fromScale(0.03, 0.08)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = "! CHASING THIEF !"
	lbl.TextColor3 = Color3.fromRGB(255, 235, 85)
	lbl.TextScaled = true
	lbl.Parent = fr
	return bb, lbl
end

local function spawnEnemies()
	table.clear(guards)
	table.clear(bosses)
	local templates = RS:WaitForChild("AssetModels"):WaitForChild("Enemies")
	local guardTpl = templates:WaitForChild("Guard_HoverMech")
	local rookieTpl = templates:FindFirstChild("Guard_StarterRookie") or guardTpl

	for _, sp in GUARD_SPECS do
		local m = (sp.Rookie and rookieTpl or guardTpl):Clone() :: Model
		m.Name = sp.Name
		m:SetAttribute("TurnWarning", false)
		m:SetAttribute("Chasing", false)
		m:PivotTo(CFrame.new(sp.A))
		m.Parent = hazardsFolder
		local flashParts: {FlashPart} = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then table.insert(flashParts, {Part = d, BaseColor = d.Color}) end
		end

		local alertGui: BillboardGui? = nil
		local alertLabel: TextLabel? = nil
		local hideWhenIdle = true
		local idleLabel = ""
		local idleColor = Color3.fromRGB(255, 235, 85)
		if sp.Rookie then
			local torso = m:FindFirstChild("Torso")
			local rTag = torso and torso:FindFirstChild("RookieTag") :: BillboardGui?
			local rLbl = rTag and rTag:FindFirstChild("StatusText", true) :: TextLabel?
			if rTag and rLbl then
				alertGui = rTag
				alertLabel = rLbl
				hideWhenIdle = false
				idleLabel = rLbl.Text
				idleColor = rLbl.TextColor3
			end
		end
		if not alertGui then
			alertGui, alertLabel = createHoverChaseTag(m)
		end

		local delta = sp.B - sp.A
		local horiz = Vector3.new(delta.X, 0, delta.Z)
		table.insert(guards, {
			Model = m, PointA = sp.A, PointB = sp.B,
			DirAB = horiz.Magnitude > 0.01 and horiz.Unit or Vector3.new(1, 0, 0),
			LegTime = math.max(1, delta.Magnitude) / sp.Speed, Phase = sp.Phase, HoverY = sp.HoverY,
			CurrentPos = sp.A, ChaseSpeed = sp.ChaseSpeed, DetectRadiusSq = sp.DetectRadius * sp.DetectRadius,
			MinX = sp.MinX, MaxX = sp.MaxX, MinZ = sp.MinZ, MaxZ = sp.MaxZ,
			ContactRadiusSq = sp.Radius * sp.Radius, VerticalTolerance = sp.VertTol,
			UseWaddle = sp.Rookie, IsZone1Rookie = sp.Rookie, ZoneLabel = sp.Label,
			FlashParts = flashParts, WarnState = 0, IsChasing = false,
			PursuitTargetUserId = nil, BurstUntil = 0,
			AlertGui = alertGui, AlertLabel = alertLabel, HideGuiWhenIdle = hideWhenIdle, IdleLabel = idleLabel, IdleColor = idleColor,
		})
	end

	local now = workspace:GetServerTimeNow()
	local midBoss = templates:WaitForChild("Boss_ValkyrieSentinel"):Clone() :: Model
	midBoss.Name = "ValkyrieSentinelBoss"
	midBoss:PivotTo(CFrame.new(0, 6.2, -670))
	midBoss.Parent = hazardsFolder
	table.insert(bosses, {Name = "Valkyrie Sentinel", Model = midBoss, HomePos = Vector3.new(0, 1.0, -670), OrbitRadius = 30, AttackRadius = 36, NextAttackAt = now + 3.0, AttackInterval = 4.0})

	local abyssBoss = templates:WaitForChild("Boss_AbyssColossus"):Clone() :: Model
	abyssBoss.Name = "AbyssColossusBoss"
	abyssBoss:PivotTo(CFrame.new(0, 10.5, -1860))
	abyssBoss.Parent = hazardsFolder
	table.insert(bosses, {Name = "Abyss Colossus", Model = abyssBoss, HomePos = Vector3.new(0, 2.0, -1860), OrbitRadius = 62, AttackRadius = 38, NextAttackAt = now + 2.5, AttackInterval = 3.4})

	local overlordTpl = templates:FindFirstChild("Boss_SingularityOverlord")
	if overlordTpl then
		local vaultBoss = overlordTpl:Clone() :: Model
		vaultBoss.Name = "SingularityOverlordBoss"
		vaultBoss:PivotTo(CFrame.new(0, 34.5, -3120))
		vaultBoss.Parent = hazardsFolder
		table.insert(bosses, {Name = "Singularity Overlord", Model = vaultBoss, HomePos = Vector3.new(0, 22.0, -3120), OrbitRadius = 74, AttackRadius = 46, NextAttackAt = now + 3.0, AttackInterval = 3.2})
	end
end

local function collectHazards(world: Instance)
	table.clear(pulseHazards)
	table.clear(sweeperHazards)
	table.clear(rotatorHazards)

	local function layoutOf(zoneName: string): Instance?
		local z = world:FindFirstChild(zoneName)
		return z and z:FindFirstChild("Layout")
	end
	local z1, z2, z3, z4 = layoutOf("Zone1_OuterRuins"), layoutOf("Zone2_MidWreck"), layoutOf("Zone3_AbyssBridges"), layoutOf("Zone4_SunkenTemple")
	local z5, z6 = layoutOf("Zone5_VoidRift"), layoutOf("Zone6_SingularityVault")

	local function eachPart(folder: Instance?, fn: (BasePart) -> ())
		if not folder then return end
		for _, p in folder:GetChildren() do
			if p:IsA("BasePart") then fn(p) end
		end
	end

	eachPart(z1 and z1:FindFirstChild("StarterLasers"), function(p)
		if p:GetAttribute("HazardType") == "StarterLaser" then
			p:SetAttribute("Active", true)
			table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = false, HalfX = 0, RadiusSq = 0, CycleOffset = 0, Style = nil, LastPhase = 2, Damage = DMG_STARTER})
		end
	end)
	eachPart(z3 and z3:FindFirstChild("BridgePulseLasers"), function(p)
		local bars: {BasePart} = {}
		for _, child in p:GetChildren() do
			if child:IsA("BasePart") then table.insert(bars, child) end
		end
		if #bars > 0 then
			p.Transparency = 1
		end
		table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = false, HalfX = 0, RadiusSq = 0, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_PULSE_LASER, LastPhase = -1, Damage = DMG_PULSE, VisualBars = #bars > 0 and bars or nil})
	end)
	eachPart(z4 and z4:FindFirstChild("TempleObstacles"), function(p)
		if p.Name:find("TempleGeyser_") then
			local r = math.min(p.Size.Y, p.Size.Z) * 0.5 + 1.0
			table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = true, HalfX = p.Size.X * 0.5, RadiusSq = r * r, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_GEYSER, LastPhase = -1, Damage = DMG_GEYSER})
		elseif p.Name:find("TempleRotator_") then
			local cp = p:GetAttribute("CenterPos")
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(cp) == "Vector3" and cp or Vector3.new(0, 3.2, -1860), SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 0.68, Phase = tonumber(p:GetAttribute("Phase")) or 0, Damage = DMG_ROTATOR})
		end
	end)
	eachPart(z5 and z5:FindFirstChild("VoidPulseLasers"), function(p)
		table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = false, HalfX = 0, RadiusSq = 0, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_PULSE_LASER, LastPhase = -1, Damage = DMG_PULSE})
	end)
	eachPart(z5 and z5:FindFirstChild("VoidSweepers"), function(p)
		table.insert(sweeperHazards, {Part = p, Half = p.Size * 0.5, BaseX = tonumber(p:GetAttribute("BaseX")) or p.Position.X, BaseY = tonumber(p:GetAttribute("BaseY")) or 12.8, BaseZ = tonumber(p:GetAttribute("BaseZ")) or p.Position.Z, Phase = tonumber(p:GetAttribute("PhaseOffset")) or 0, YAmp = 1.6, YFreq = 2.8, ZAmp = 28, ZFreq = 1.85, Damage = DMG_SWEEP})
	end)
	eachPart(z6 and z6:FindFirstChild("VaultObstacles"), function(p)
		if p.Name:find("VaultGeyser_") then
			local r = math.min(p.Size.Y, p.Size.Z) * 0.5 + 1.0
			table.insert(pulseHazards, {Part = p, Half = p.Size * 0.5, IsCylinder = true, HalfX = p.Size.X * 0.5, RadiusSq = r * r, CycleOffset = tonumber(p:GetAttribute("CycleOffset")) or 0, Style = STYLE_GEYSER, LastPhase = -1, Damage = DMG_GEYSER})
		elseif p.Name:find("VaultRotator_") then
			local cp = p:GetAttribute("CenterPos")
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(cp) == "Vector3" and cp or Vector3.new(0, 24.4, -3120), SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 0.78, Phase = tonumber(p:GetAttribute("Phase")) or 0, Damage = DMG_ROTATOR})
		end
	end)
	eachPart(z2 and z2:FindFirstChild("SweepingLasers"), function(p)
		table.insert(sweeperHazards, {Part = p, Half = p.Size * 0.5, BaseX = tonumber(p:GetAttribute("BaseX")) or p.Position.X, BaseY = 2.8, BaseZ = tonumber(p:GetAttribute("BaseZ")) or -380, Phase = tonumber(p:GetAttribute("PhaseOffset")) or 0, YAmp = 1.6, YFreq = 2.8, ZAmp = 28, ZFreq = 1.75, Damage = DMG_SWEEP})
	end)
	eachPart(z2 and z2:FindFirstChild("CanyonSpinners"), function(p)
		if p.Name:find("SpinnerBar_") then
			local c = p:GetAttribute("CenterPos")
			table.insert(rotatorHazards, {Part = p, Half = p.Size * 0.5, CenterPos = typeof(c) == "Vector3" and c or p.Position, SpinSpeed = tonumber(p:GetAttribute("SpinSpeed")) or 1.35, Phase = 0, Damage = DMG_SPINNER})
		end
	end)
end

local function stepHazards(now: number, snaps: {PlayerSnapshot})
	for _, h in pulseHazards do
		local style = h.Style
		local isActive = (style == nil)
		if style then
			local t = (now + h.CycleOffset) % style.Cycle
			local phase = t < style.WarnAt and 0 or (t < style.ActiveAt and 1 or 2)
			if phase ~= h.LastPhase then
				h.LastPhase = phase
				h.Part:SetAttribute("Active", phase == 2)
				local trans = phase == 0 and style.OffTrans or (phase == 1 and style.WarnTrans or style.ActiveTrans)
				local col = phase == 0 and style.OffColor or (phase == 1 and style.WarnColor or style.ActiveColor)
				local bars = h.VisualBars
				if bars then
					h.Part.Transparency = 1
					for _, bp in bars do
						bp.Transparency = bp.Name == "LaserFloorStrip" and (phase == 2 and 0.15 or (phase == 1 and 0.35 or 0.7)) or trans
						bp.Color = col
					end
				else
					h.Part.Transparency = trans
					h.Part.Color = col
				end
			end
			isActive = (phase == 2)
		end
		if isActive then
			for _, snap in snaps do
				if isOverlappingHazard(snap, h.Part, h.Half, h.IsCylinder, h.HalfX, h.RadiusSq) then
					applyHazardDamage(snap, h.Part.Position, h.Damage)
				end
			end
		end
	end
	for _, h in sweeperHazards do
		local pos = Vector3.new(h.BaseX, h.BaseY + math.sin(now * h.YFreq + h.Phase) * h.YAmp, h.BaseZ + math.sin(now * h.ZFreq + h.Phase) * h.ZAmp)
		h.Part.Position = pos
		for _, snap in snaps do
			if isOverlappingHazard(snap, h.Part, h.Half, false, 0, 0) then applyHazardDamage(snap, pos, h.Damage) end
		end
	end
	for _, h in rotatorHazards do
		h.Part.CFrame = CFrame.new(h.CenterPos) * CFrame.Angles(0, now * h.SpinSpeed + h.Phase, 0)
		for _, snap in snaps do
			if isOverlappingHazard(snap, h.Part, h.Half, false, 0, 0) then applyHazardDamage(snap, h.CenterPos, h.Damage) end
		end
	end
end

local function isSnapInGuardBounds(g: GuardAgent, snap: PlayerSnapshot): boolean
	if not snap.Carrying or snap.Cloaked then return false end
	if math.abs(snap.Pos.Y - g.HoverY) > g.VerticalTolerance + 8 then return false end
	return snap.Pos.X >= g.MinX - 18 and snap.Pos.X <= g.MaxX + 18 and snap.Pos.Z >= g.MinZ and snap.Pos.Z <= g.MaxZ
end

local function countPursuersForUser(userId: number): number
	local cnt = 0
	for _, g in guards do
		if g.PursuitTargetUserId == userId then
			cnt += 1
		end
	end
	return cnt
end

local function engageGuardOnPlayer(g: GuardAgent, player: Player, now: number, burstDuration: number)
	local wasChasingThis = (g.PursuitTargetUserId == player.UserId) and g.IsChasing
	g.PursuitTargetUserId = player.UserId
	g.BurstUntil = math.max(g.BurstUntil, now + burstDuration)
	g.IsChasing = true
	g.Model:SetAttribute("Chasing", true)

	if g.AlertGui and g.AlertLabel then
		g.AlertLabel.Text = "! CHASING THIEF !"
		g.AlertLabel.TextColor3 = Color3.fromRGB(255, 75, 75)
		g.AlertGui.Enabled = true
	end

	if not wasChasingThis then
		DataProfileService.FireVFX(player, "GuardAlert", g.CurrentPos)
		local uid = player.UserId
		if (now - (lastAlertNotify[uid] or 0)) >= 1.0 then
			lastAlertNotify[uid] = now
			local n = countPursuersForUser(uid)
			if n >= 2 then
				DataProfileService.Notify(player, string.format("ALERT! %d GUARDS CHASING YOU! Sprint or use [2] Cloak!", n), "Warning", 2.8)
			else
				DataProfileService.Notify(player, "SPOTTED! " .. g.ZoneLabel .. " is chasing you - RUN!", "Warning", 2.5)
			end
		end
	end
end

local function onRelicGrabbed(player: Player, grabPos: Vector3)
	if grabPos.Z >= 0 then return end
	local now = workspace:GetServerTimeNow()
	local meta = DataProfileService.GetMeta(player)
	if meta and now < meta.CloakedUntil then return end

	local bestFresh: GuardAgent? = nil
	local bestFreshDistSq = math.huge
	local bestAny: GuardAgent? = nil
	local bestAnyDistSq = math.huge

	for _, g in guards do
		if not g.Model.Parent then continue end
		if grabPos.Z < g.MinZ or grabPos.Z > g.MaxZ then continue end
		if grabPos.X < g.MinX - 18 or grabPos.X > g.MaxX + 18 then continue end
		if math.abs(grabPos.Y - g.HoverY) > g.VerticalTolerance + 14 then continue end
		local dx, dz = grabPos.X - g.CurrentPos.X, grabPos.Z - g.CurrentPos.Z
		local dSq = dx * dx + dz * dz
		if dSq < bestAnyDistSq then
			bestAnyDistSq = dSq
			bestAny = g
		end
		if g.PursuitTargetUserId ~= player.UserId and dSq < bestFreshDistSq then
			bestFreshDistSq = dSq
			bestFresh = g
		end
	end

	local chosen = bestFresh or bestAny
	if chosen then
		engageGuardOnPlayer(chosen, player, now, 3.0)
	end
end

local function stepGuardsAndBosses(now: number, snaps: {PlayerSnapshot})
	local snapByUserId: {[number]: PlayerSnapshot} = {}
	for _, snap in snaps do
		snapByUserId[snap.Player.UserId] = snap
	end

	for i, g in guards do
		if not g.Model.Parent then continue end
		local alpha, forward, remFrac = pingpong(now / g.LegTime + g.Phase)
		local patrolPos = g.PointA:Lerp(g.PointB, alpha)
		local patrolDir = forward and g.DirAB or -g.DirAB

		-- 1. Sticky lock on existing thief while inside guard's zone bounds (no distance drop-off!)
		local targetSnap: PlayerSnapshot? = nil
		if g.PursuitTargetUserId then
			local lockedSnap = snapByUserId[g.PursuitTargetUserId]
			if lockedSnap and isSnapInGuardBounds(g, lockedSnap) then
				targetSnap = lockedSnap
			else
				g.PursuitTargetUserId = nil
			end
		end

		-- 2. Otherwise acquire any carrying thief entering DetectRadius (stacks 2nd/3rd guards!)
		if not targetSnap then
			local bestDistSq = g.DetectRadiusSq
			for _, snap in snaps do
				if not isSnapInGuardBounds(g, snap) then continue end
				local dx, dz = snap.Pos.X - g.CurrentPos.X, snap.Pos.Z - g.CurrentPos.Z
				local dSq = dx * dx + dz * dz
				if dSq <= bestDistSq then
					bestDistSq = dSq
					targetSnap = snap
				end
			end
			if targetSnap then
				engageGuardOnPlayer(g, targetSnap.Player, now, 2.0)
			end
		end

		local chasing = targetSnap ~= nil
		local pos: Vector3
		local lookDir: Vector3
		if targetSnap then
			local aimX, aimZ = targetSnap.Pos.X, targetSnap.Pos.Z
			local dxRaw, dzRaw = aimX - g.CurrentPos.X, aimZ - g.CurrentPos.Z
			local rawDist = math.sqrt(dxRaw * dxRaw + dzRaw * dzRaw)
			if rawDist > 10 then
				local ang = i * 1.7
				aimX += math.cos(ang) * 4.5
				aimZ += math.sin(ang) * 4.5
			end
			local dx, dz = aimX - g.CurrentPos.X, aimZ - g.CurrentPos.Z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > 0.2 then
				local spd = (now < g.BurstUntil) and (g.ChaseSpeed * 1.35) or g.ChaseSpeed
				local stepDist = math.min(dist, spd * TICK_INTERVAL)
				local nx = math.clamp(g.CurrentPos.X + (dx / dist) * stepDist, g.MinX, g.MaxX)
				local nz = math.clamp(g.CurrentPos.Z + (dz / dist) * stepDist, g.MinZ, g.MaxZ)
				pos = Vector3.new(nx, g.HoverY, nz)
				lookDir = Vector3.new(dx / dist, 0, dz / dist)
			else
				pos = g.CurrentPos
				lookDir = patrolDir
			end
		else
			if g.IsChasing then
				g.IsChasing = false
				g.PursuitTargetUserId = nil
				g.Model:SetAttribute("Chasing", false)
				if g.AlertGui and g.AlertLabel then
					if g.HideGuiWhenIdle then
						g.AlertGui.Enabled = false
					else
						g.AlertLabel.Text = g.IdleLabel
						g.AlertLabel.TextColor3 = g.IdleColor
					end
				end
			end
			local dx, dz = patrolPos.X - g.CurrentPos.X, patrolPos.Z - g.CurrentPos.Z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > 1.5 then
				local stepDist = math.min(dist, g.ChaseSpeed * 1.1 * TICK_INTERVAL)
				pos = Vector3.new(g.CurrentPos.X + (dx / dist) * stepDist, g.HoverY, g.CurrentPos.Z + (dz / dist) * stepDist)
				lookDir = Vector3.new(dx / dist, 0, dz / dist)
			else
				pos = patrolPos
				lookDir = patrolDir
			end
		end
		g.CurrentPos = pos

		local y = g.HoverY + (g.UseWaddle and (math.abs(math.sin(now * 5.5 + i)) * 0.45) or (math.sin(now * 3.5 + i) * 0.7))
		local cf = CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(pos.X + lookDir.X, y, pos.Z + lookDir.Z))
		g.Model:PivotTo(g.UseWaddle and (cf * CFrame.Angles(0, 0, math.sin(now * 5.5 + i) * math.rad(7))) or cf)

		local shouldFlash = chasing or (remFrac * g.LegTime <= TURN_WARN_WINDOW)
		local targetWarn = shouldFlash and ((math.floor(now * 10) % 2 == 0) and 1 or 2) or 0
		if targetWarn ~= g.WarnState then
			g.WarnState = targetWarn
			g.Model:SetAttribute("TurnWarning", targetWarn ~= 0)
			for _, fp in g.FlashParts do
				if fp.Part.Parent then
					fp.Part.Color = targetWarn == 0 and fp.BaseColor or (targetWarn == 1 and COLOR_WARN_RED or COLOR_WARN_AMBER)
				end
			end
		end

		for _, snap in snaps do
			if snap.Cloaked or math.abs(snap.Pos.Y - g.HoverY) > g.VerticalTolerance then continue end
			local dx, dz = snap.Pos.X - pos.X, snap.Pos.Z - pos.Z
			if (dx * dx + dz * dz) <= g.ContactRadiusSq then
				if g.IsZone1Rookie and snap.NewbieProtected then
					hitPlayerNonLethal(snap.Player, pos, 32, 0.8, false, g.ZoneLabel)
				else
					killPlayerByNpc(snap.Player, pos, g.ZoneLabel)
				end
			end
		end
	end

	for i, b in bosses do
		local ang = now * (i == 1 and 0.78 or 0.65) + i * 2
		local bx, bz = b.HomePos.X + math.cos(ang) * b.OrbitRadius, b.HomePos.Z + math.sin(ang) * b.OrbitRadius
		local hoverY = b.HomePos.Y + (i == 1 and 5.2 or (i == 2 and 8.5 or 12.5)) + math.sin(now * 2.2) * 1.4
		b.Model:PivotTo(CFrame.lookAt(Vector3.new(bx, hoverY, bz), Vector3.new(b.HomePos.X + math.cos(ang + 0.3) * b.OrbitRadius, hoverY, b.HomePos.Z + math.sin(ang + 0.3) * b.OrbitRadius)))
		if now >= b.NextAttackAt then
			local closestPos: Vector3? = nil
			local bestDist = b.AttackRadius * 2.2
			local thiefPos: Vector3? = nil
			local bestThiefDist = b.AttackRadius * 3.0
			local bossOrigin = Vector3.new(bx, b.HomePos.Y, bz)
			for _, snap in snaps do
				if snap.Cloaked then continue end
				local d = (snap.Pos - bossOrigin).Magnitude
				if snap.Carrying and d < bestThiefDist then
					bestThiefDist, thiefPos = d, snap.Pos
				elseif d < bestDist then
					bestDist, closestPos = d, snap.Pos
				end
			end
			local targetPos = thiefPos or closestPos
			if targetPos then
				b.NextAttackAt = now + (thiefPos and (b.AttackInterval * 0.8) or b.AttackInterval)
				spawnTelegraphedBossShockwave(b, Vector3.new(targetPos.X, b.HomePos.Y, targetPos.Z))
			else
				b.NextAttackAt = now + 1.5
			end
		end
	end
end

local function stepTsunamiWave(now: number, snaps: {PlayerSnapshot})
	local w = WorldCycleService.GetTsunamiState()
	if not w or w.Phase ~= "Active" then
		return
	end
	if w.WaveId ~= lastWaveId then
		lastWaveId = w.WaveId
		table.clear(dealtSegments)
	end

	local track = TsunamiConfig.Track
	local waveZ = TsunamiConfig.ComputeWaveZ(w.StartZ, w.StartTime, w.Speed, now)
	local tier = TsunamiConfig.Tiers[w.WaveType] or TsunamiConfig.Tiers.Aqua

	-- Wave-dealt per-segment relic refresh (zero single-frame spike!)
	for _, seg in TsunamiConfig.Segments do
		if not dealtSegments[seg.Index] and waveZ >= seg.TriggerZ then
			dealtSegments[seg.Index] = true
			RelicSpawnerService.DealWhiteboxSegment(seg.Index, w.WaveType, function(pos: Vector3)
				DataProfileService.FireVFX(nil, "MeteorStrike", pos)
			end)
			DataProfileService.FireVFX(nil, "TsunamiDeal", seg.Index, w.WaveType)
		end
	end

	if waveZ > w.EndZ + track.WaveHitHalfBack then
		return
	end

	local minWaveZ = waveZ - track.WaveHitHalfBack
	local maxWaveZ = waveZ + track.WaveHitHalfFront

	for _, snap in snaps do
		local uid = snap.Player.UserId
		local pos = snap.Pos
		if not TsunamiConfig.IsInTrackHitBounds(pos) then continue end

		-- Reward Bounty holders who successfully sheltered through an active wave!
		if hitWaveIdByUser[uid] ~= w.WaveId
			and waveZ > pos.Z + 18
			and TsunamiConfig.FindContainingShelter(pos) ~= nil
		then
			BountyService.AwardTsunamiSurvivalBonus(snap.Player, w.WaveId)
		end

		if hitWaveIdByUser[uid] == w.WaveId then continue end
		if pos.Z < minWaveZ or pos.Z > maxWaveZ then continue end
		if pos.Y > TsunamiConfig.GetFloorYAtZ(pos.Z) + track.WaveHeight then continue end

		-- Forgiving shelter AABB priority check (+3.5 XZ / +4.0 Y-up buffer)
		if TsunamiConfig.FindContainingShelter(pos) ~= nil then
			continue
		end

		hitWaveIdByUser[uid] = w.WaveId
		local char = snap.Player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local meta = DataProfileService.GetMeta(snap.Player)
		local pushX = math.clamp((pos.X - w.CenterX) * 0.14, -18, 18)

		MovementAuthorityService.GrantLaunchGrace(snap.Player, 3.0)

		-- Always drop 1 relic + 25% Cash Insurance + SaveMyLoot across all 3 wave tiers
		if #CarryAndHatchService.GetCarried(snap.Player) > 0 then
			CarryAndHatchService.DropOneCarriedRelic(snap.Player, tier.Name, true, function(entry)
				grantSingleEntryCashInsurance(snap.Player, entry)
			end)
		end

		if tier.HitMode == "DrownKO" then
			DataProfileService.FireVFX(snap.Player, "TsunamiHit", pos, w.WaveType, {
				Mode = "DrownKO",
				PushX = pushX,
				PushY = tier.KnockbackY,
				PushZ = tier.KnockbackZ,
				Tumble = tier.TumbleSeconds,
				Carry = 0,
				WaveSpeed = w.Speed,
			})
			DataProfileService.Notify(snap.Player, "ENGULFED BY GOLD METEOR WAVE! Drowned — 1 relic dropped & 25% Insurance paid!", "Warning", 4.0)
			if char then
				char:SetAttribute("TsunamiDrownKO", true)
			end
			snap.Player:SetAttribute("RespawnInWhitebox", TsunamiConfig.IsInWhiteboxX(pos))
			BountyService.ClearOnKO(snap.Player, "Engulfed by Gold Wave")
			if hum and hum.Health > 0 then
				hum.Health = 0
			end
		else
			if root then
				root.AssemblyLinearVelocity = Vector3.new(pushX, tier.KnockbackY, tier.KnockbackZ)
			end
			if meta then
				meta.SlowedUntil = math.max(meta.SlowedUntil, now + tier.SlowSeconds)
			end
			if #CarryAndHatchService.GetCarried(snap.Player) == 0 then
				if tier.HitMode == "HeavySlam" then
					DataProfileService.Notify(snap.Player, "SLAMMED BACK BY VOID WAVE! Take cover inside glowing shelters!", "Warning", 3.2)
				else
					DataProfileService.Notify(snap.Player, "WASHED BACK BY AQUA WAVE! Dive into glowing shelters!", "Warning", 2.8)
				end
			end
			DataProfileService.FireVFX(snap.Player, "TsunamiHit", pos, w.WaveType, {
				Mode = tier.HitMode,
				PushX = pushX,
				PushY = tier.KnockbackY,
				PushZ = tier.KnockbackZ,
				Tumble = tier.TumbleSeconds,
				Carry = tier.CarrySeconds,
				WaveSpeed = w.Speed,
			})
		end
	end
end

function PvEGuardService.GetSummary(): {[string]: number}
	return {GuardCount = #guards, BossCount = #bosses, PulseCount = #pulseHazards, SweeperCount = #sweeperHazards, RotatorCount = #rotatorHazards}
end

function PvEGuardService.Start()
	local world = workspace:WaitForChild("World")
	hazardsFolder = world:WaitForChild("RuntimeHazards") :: Folder
	hazardsFolder:ClearAllChildren()
	spawnEnemies()
	collectHazards(world)
	CarryAndHatchService.SetRelicGrabbedHandler(onRelicGrabbed)
	BountyService.SetEnforcerHitHandler(function(player: Player, origin: Vector3, reason: string, pushVel: Vector3)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local meta = DataProfileService.GetMeta(player)
		if root then
			MovementAuthorityService.GrantLaunchGrace(player, 1.5)
			root.AssemblyLinearVelocity = pushVel
		end
		if meta then
			meta.SlowedUntil = math.max(meta.SlowedUntil, workspace:GetServerTimeNow() + 1.2)
		end
		if #CarryAndHatchService.GetCarried(player) > 0 then
			CarryAndHatchService.DropOneCarriedRelic(player, reason, true, function(entry)
				grantSingleEntryCashInsurance(player, entry)
			end)
		else
			DataProfileService.Notify(player, "HIT BY " .. reason .. "! -20% Bounty Fine!", "Warning", 2.8)
		end
		DataProfileService.FireVFX(player, "HazardHit", origin)
	end)
	Players.PlayerRemoving:Connect(function(player)
		hitCooldown[player.UserId] = nil
		lastAlertNotify[player.UserId] = nil
		hitWaveIdByUser[player.UserId] = nil
		for _, g in guards do
			if g.PursuitTargetUserId == player.UserId then
				g.PursuitTargetUserId = nil
			end
		end
	end)

	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < TICK_INTERVAL then return end
		accum %= TICK_INTERVAL

		local now = workspace:GetServerTimeNow()
		local snaps: {PlayerSnapshot} = {}
		for _, p in Players:GetPlayers() do
			local char = p.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local prof, meta = DataProfileService.GetProfile(p), DataProfileService.GetMeta(p)
			if not root or not hum or hum.Health <= 0 or not meta then continue end

			local pos = root.Position
			if prof and prof.OnboardingStep == 6 and pos.Z < -380 then
				if DataProfileService.AdvanceOnboarding(p, 7) then
					DataProfileService.SyncClient(p)
				end
			end
			table.insert(snaps, {
				Player = p, Pos = pos,
				FeetOffset = math.clamp((hum.HipHeight > 0.1 and hum.HipHeight or 2.0) + root.Size.Y * 0.5, 2.2, 3.6),
				HeadOffset = 1.8, Cloaked = now < meta.CloakedUntil, NewbieProtected = now < meta.NewbieEndTime,
				Carrying = #CarryAndHatchService.GetCarried(p) > 0,
			})
		end
		stepHazards(now, snaps)
		stepGuardsAndBosses(now, snaps)
		stepTsunamiWave(now, snaps)
	end)
end

return PvEGuardService
