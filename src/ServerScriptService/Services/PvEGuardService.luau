--!native
--!strict
-- PvE Patrol Guards (8 Rookie + 11 Canyon + 4 Bridge + 7 Crater), 2 Bosses & Escalating Zone 1-4 Hazards
-- Zone 1-2 lasers/spinners knockback; NPC/Boss contact & Zone 3-4 pulse/sweeper/rotator/geyser hazards eliminate + drop loot with 25% Scrap Insurance!

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local Debris = game:GetService("Debris")

local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local CurrencyAnalytics = require(SSS.Analytics.Currency)
local OnboardingAnalytics = require(SSS.Analytics.Onboarding)

local PvEGuardService = {}

local hitCooldown: {[number]: number} = {}
local recallInterruptCallback: ((Player) -> ())? = nil

function PvEGuardService.SetRecallInterruptHandler(fn: (Player) -> ())
	recallInterruptCallback = fn
end

local function grantScrapCompensation(player: Player)
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local carried = CarryAndHatchService.GetCarried(player)
	local scrapGain = 0
	for _, entry in carried do
		local val = FormatUtil.GetRelicMarketValue(entry.RelicId, entry.Mutations)
		scrapGain += math.max(8, math.floor(val * GameConfig.ScrapCompensationRate))
	end
	if scrapGain > 0 then
		prof.Scrap += scrapGain
		CurrencyAnalytics.LogSource(player, "AbyssScrap", scrapGain, prof.Scrap, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PvECompensation")
		DataProfileService.Notify(player, string.format("25%% Scrap Insurance! +%d Abyss Scrap credited!", scrapGain), "Info", 4)
	end
end

local function handleRelicDropAndInterrupt(player: Player, origin: Vector3, dropReason: string?)
	if recallInterruptCallback then
		recallInterruptCallback(player)
	end
	if dropReason then
		local carried = CarryAndHatchService.GetCarried(player)
		if #carried > 0 then
			grantScrapCompensation(player)
			CarryAndHatchService.DropCarriedRelics(player, dropReason, true)
		end
	end
	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then
		vfx:FireClient(player, "HazardHit", origin)
	end
end

local function killPlayerByNpc(player: Player, origin: Vector3, npcName: string)
	local now = workspace:GetServerTimeNow()
	if (now - (hitCooldown[player.UserId] or 0)) < 1.2 then return end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then return end
	hitCooldown[player.UserId] = now

	handleRelicDropAndInterrupt(player, origin, "Eliminated by " .. npcName)
	DataProfileService.Notify(player, "CAUGHT by " .. npcName .. "! Train Speed on the Treadmill to outrun them!", "Warning", 3.5)
	hum.Health = 0
end

local function hitPlayerNonLethal(player: Player, origin: Vector3, pushForce: number, slowDuration: number, canDropRelic: boolean, reason: string)
	local now = workspace:GetServerTimeNow()
	if (now - (hitCooldown[player.UserId] or 0)) < 1.6 then return end
	hitCooldown[player.UserId] = now

	local meta = DataProfileService.GetMeta(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not meta or not root then return end

	local dir = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
	dir = (dir.Magnitude < 0.5) and Vector3.new(0, 0, 1) or dir.Unit
	root.AssemblyLinearVelocity = dir * pushForce + Vector3.new(0, 34, 0)
	meta.SlowedUntil = math.max(meta.SlowedUntil, now + slowDuration)

	-- Newbie 5-min protection shields players from dropping relics in Zone 1
	local isNewbieProtected = now < meta.NewbieEndTime and root.Position.Z > -245
	local shouldDrop = canDropRelic and not isNewbieProtected and #CarryAndHatchService.GetCarried(player) > 0
	handleRelicDropAndInterrupt(player, origin, shouldDrop and reason or nil)
	if not shouldDrop then
		DataProfileService.Notify(player, "Knocked back by " .. reason .. "!", "Warning", 2.2)
	end
end

type GuardAgent = {
	Model: Model,
	Waypoints: {Vector3},
	CurrentIdx: number,
	Speed: number,
	ChaseSpeed: number,
	DetectRadius: number,
	ContactRadius: number,
	MinX: number,
	MaxX: number,
	MinZ: number,
	MaxZ: number,
	HoverY: number,
	VerticalTolerance: number?,
	UseWaddle: boolean,
	NoChase: boolean?,
	IdleLabel: string,
	ChaseLabel: string,
	ZoneLabel: string,
	AttackCooldownUntil: number,
	StatusLabel: TextLabel?,
}

type BossEntity = {
	Name: string,
	Model: Model,
	HomePos: Vector3,
	OrbitRadius: number,
	AttackRadius: number,
	NextAttackAt: number,
	AttackInterval: number,
	Color: Color3,
}

local guards: {GuardAgent} = {}
local bosses: {BossEntity} = {}
local hazardsFolder: Folder

local function spawnTelegraphedBossShockwave(boss: BossEntity, center: Vector3)
	local ring = Instance.new("Part")
	ring.Name = "BossWarningRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CastShadow = false
	ring.Material = Enum.Material.SmoothPlastic
	ring.Color = Color3.fromRGB(255, 84, 84)
	ring.Transparency = 0.45
	ring.Size = Vector3.new(0.45, 6, 6)
	ring.CFrame = CFrame.new(center.X, center.Y + 0.35, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = hazardsFolder

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then
		vfx:FireAllClients("BossTelegraph", center, boss.AttackRadius)
	end

	task.spawn(function()
		local steps = 14
		local maxDia = boss.AttackRadius * 2
		for s = 1, steps do
			if not ring.Parent then return end
			local alpha = s / steps
			local dia = 6 + (maxDia - 6) * alpha
			ring.Size = Vector3.new(0.45, dia, dia)
			ring.Transparency = 0.55 - alpha * 0.35
			task.wait(1.40 / steps)
		end

		if ring.Parent then
			ring.Color = Color3.fromRGB(255, 220, 70)
			ring.Transparency = 0.05
			Debris:AddItem(ring, 0.35)
		end
		if vfx then
			vfx:FireAllClients("BossShockwave", center, boss.AttackRadius)
		end

		for _, player in Players:GetPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then continue end
			local horiz = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z).Magnitude
			if horiz <= boss.AttackRadius and math.abs(root.Position.Y - center.Y) <= 12 then
				killPlayerByNpc(player, center, boss.Name)
			end
		end
	end)
end

local function attachGuardTag(model: Model, title: string): TextLabel?
	local prim = model.PrimaryPart
	if not prim then return nil end
	local existing = prim:FindFirstChild("GuardTag")
	if existing then existing:Destroy() end

	local bb = Instance.new("BillboardGui")
	bb.Name = "GuardTag"
	bb.Size = UDim2.new(8.5, 0, 2.2, 0)
	bb.StudsOffset = Vector3.new(0, 4.6, 0)
	bb.MaxDistance = 135
	bb.Parent = prim

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(255, 252, 240)
	bg.Parent = bb
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0.28, 0)
	local st = Instance.new("UIStroke", bg)
	st.Color = Color3.fromRGB(38, 52, 82)
	st.Thickness = 2.5

	local lbl = Instance.new("TextLabel")
	lbl.Name = "StatusText"
	lbl.Size = UDim2.fromScale(0.94, 0.84)
	lbl.Position = UDim2.fromScale(0.03, 0.08)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = title
	lbl.TextColor3 = Color3.fromRGB(46, 128, 235)
	lbl.TextScaled = true
	lbl.Parent = bg
	return lbl
end

local function addGuard(template: Instance, name: string, wps: {Vector3}, cfg: {
	Speed: number,
	ChaseSpeed: number,
	DetectRadius: number,
	ContactRadius: number,
	MinX: number,
	MaxX: number,
	MinZ: number,
	MaxZ: number,
	HoverY: number,
	VerticalTolerance: number?,
	UseWaddle: boolean,
	NoChase: boolean?,
	IdleLabel: string,
	ChaseLabel: string,
	ZoneLabel: string,
})
	local m = template:Clone() :: Model
	m.Name = name
	m:PivotTo(CFrame.new(wps[1]))
	m.Parent = hazardsFolder

	local statusLbl: TextLabel? = nil
	if cfg.UseWaddle then
		local tag = m.PrimaryPart and m.PrimaryPart:FindFirstChild("RookieTag")
		local bg = tag and tag:FindFirstChildOfClass("Frame")
		statusLbl = bg and bg:FindFirstChild("StatusText") :: TextLabel?
	else
		statusLbl = attachGuardTag(m, cfg.IdleLabel)
	end

	table.insert(guards, {
		Model = m,
		Waypoints = wps,
		CurrentIdx = 2,
		Speed = cfg.Speed,
		ChaseSpeed = cfg.ChaseSpeed,
		DetectRadius = cfg.DetectRadius,
		ContactRadius = cfg.ContactRadius,
		MinX = cfg.MinX,
		MaxX = cfg.MaxX,
		MinZ = cfg.MinZ,
		MaxZ = cfg.MaxZ,
		HoverY = cfg.HoverY,
		VerticalTolerance = cfg.VerticalTolerance,
		UseWaddle = cfg.UseWaddle,
		NoChase = cfg.NoChase,
		IdleLabel = cfg.IdleLabel,
		ChaseLabel = cfg.ChaseLabel,
		ZoneLabel = cfg.ZoneLabel,
		AttackCooldownUntil = 0,
		StatusLabel = statusLbl,
	})
end

local function spawnEnemies()
	table.clear(guards)
	table.clear(bosses)

	local enemyTemplates = RS:WaitForChild("AssetModels"):WaitForChild("Enemies")
	local rookieTpl = enemyTemplates:FindFirstChild("Guard_StarterRookie")
	local guardTpl = enemyTemplates:WaitForChild("Guard_HoverMech")
	local midBossTpl = enemyTemplates:WaitForChild("Boss_ValkyrieSentinel")
	local craterBossTpl = enemyTemplates:WaitForChild("Boss_AbyssColossus")

	-- ZONE 1 (Starter Meadow): 8 Rookie Guards
	if rookieTpl then
		local rookieRoutes = {
			{Vector3.new(-265, 3.6, -48), Vector3.new(-265, 3.6, -210), Vector3.new(-145, 3.6, -210), Vector3.new(-145, 3.6, -48)},
			{Vector3.new(-145, 3.6, -190), Vector3.new(-25, 3.6, -65), Vector3.new(-145, 3.6, -65), Vector3.new(-260, 3.6, -155)},
			{Vector3.new(0, 3.6, -55), Vector3.new(-80, 3.6, -135), Vector3.new(0, 3.6, -215), Vector3.new(80, 3.6, -135)},
			{Vector3.new(145, 3.6, -65), Vector3.new(25, 3.6, -185), Vector3.new(145, 3.6, -210), Vector3.new(255, 3.6, -125)},
			{Vector3.new(265, 3.6, -48), Vector3.new(150, 3.6, -48), Vector3.new(150, 3.6, -210), Vector3.new(265, 3.6, -210)},
			{Vector3.new(-285, 3.6, -92), Vector3.new(0, 3.6, -92), Vector3.new(285, 3.6, -92), Vector3.new(0, 3.6, -135)},
			{Vector3.new(285, 3.6, -175), Vector3.new(0, 3.6, -175), Vector3.new(-285, 3.6, -175), Vector3.new(0, 3.6, -218)},
			{Vector3.new(-220, 3.6, -52), Vector3.new(220, 3.6, -52), Vector3.new(220, 3.6, -155), Vector3.new(-220, 3.6, -155)},
		}
		for i, wps in rookieRoutes do
			addGuard(rookieTpl, "StarterRookie_" .. i, wps, {
				Speed = 16.5, ChaseSpeed = 19.5, DetectRadius = 88, ContactRadius = 5.5,
				MinX = -312, MaxX = 312, MinZ = -238, MaxZ = -12, HoverY = 3.6,
				UseWaddle = true, IdleLabel = "ROOKIE GUARD", ChaseLabel = "HEY! COME BACK!", ZoneLabel = "Rookie Guard",
			})
		end
	end

	-- ZONE 2 (Desert Canyon): 11 Canyon Mech Guards
	local z2Routes = {
		{Vector3.new(-275, 4.5, -265), Vector3.new(-275, 4.5, -420), Vector3.new(-110, 4.5, -420), Vector3.new(-110, 4.5, -265)},
		{Vector3.new(275, 4.5, -265), Vector3.new(110, 4.5, -265), Vector3.new(110, 4.5, -420), Vector3.new(275, 4.5, -420)},
		{Vector3.new(-275, 4.5, -445), Vector3.new(-275, 4.5, -580), Vector3.new(-95, 4.5, -580), Vector3.new(-95, 4.5, -445)},
		{Vector3.new(275, 4.5, -445), Vector3.new(95, 4.5, -445), Vector3.new(95, 4.5, -580), Vector3.new(275, 4.5, -580)},
		{Vector3.new(-260, 4.5, -310), Vector3.new(0, 4.5, -285), Vector3.new(260, 4.5, -310), Vector3.new(0, 4.5, -355)},
		{Vector3.new(260, 4.5, -385), Vector3.new(0, 4.5, -365), Vector3.new(-260, 4.5, -385), Vector3.new(0, 4.5, -495)},
		{Vector3.new(-250, 4.5, -525), Vector3.new(0, 4.5, -505), Vector3.new(250, 4.5, -525), Vector3.new(0, 4.5, -575)},
		{Vector3.new(-165, 4.5, -260), Vector3.new(-165, 4.5, -580)},
		{Vector3.new(165, 4.5, -580), Vector3.new(165, 4.5, -260)},
		{Vector3.new(-80, 4.5, -320), Vector3.new(80, 4.5, -320), Vector3.new(80, 4.5, -540), Vector3.new(-80, 4.5, -540)},
		{Vector3.new(-290, 4.5, -430), Vector3.new(290, 4.5, -430), Vector3.new(0, 4.5, -275)},
	}
	for i, wps in z2Routes do
		addGuard(guardTpl, "CanyonGuard_" .. i, wps, {
			Speed = 20.5, ChaseSpeed = 24.0, DetectRadius = 85, ContactRadius = 7.2,
			MinX = -312, MaxX = 312, MinZ = -596, MaxZ = -242, HoverY = 4.5, VerticalTolerance = 14,
			UseWaddle = false, IdleLabel = "CANYON GUARD", ChaseLabel = "TARGET LOCKED!", ZoneLabel = "CANYON GUARD",
		})
	end

	-- ZONE 3 (Dual Elevated Bridges Y=+14): 4 Lateral-Patrol Bridge Sentries (No homing chase — clear straight-line lanes!)
	local z3Specs = {
		{Wps = {Vector3.new(-123.5, 17.5, -672), Vector3.new(-96.5, 17.5, -672)}, MinX = -124, MaxX = -96, MinZ = -744, MaxZ = -645},
		{Wps = {Vector3.new(-96.5, 17.5, -822), Vector3.new(-123.5, 17.5, -822)}, MinX = -124, MaxX = -96, MinZ = -895, MaxZ = -795},
		{Wps = {Vector3.new(96.5, 17.5, -672), Vector3.new(123.5, 17.5, -672)}, MinX = 96, MaxX = 124, MinZ = -744, MaxZ = -645},
		{Wps = {Vector3.new(123.5, 17.5, -822), Vector3.new(96.5, 17.5, -822)}, MinX = 96, MaxX = 124, MinZ = -895, MaxZ = -795},
	}
	for i, sp in z3Specs do
		addGuard(guardTpl, "BridgeGuard_" .. i, sp.Wps, {
			Speed = 12.5, ChaseSpeed = 12.5, DetectRadius = 0, ContactRadius = 3.4,
			MinX = sp.MinX, MaxX = sp.MaxX, MinZ = sp.MinZ, MaxZ = sp.MaxZ, HoverY = 17.5, VerticalTolerance = 8,
			UseWaddle = false, NoChase = true, IdleLabel = "BRIDGE SENTRY", ChaseLabel = "BRIDGE SENTRY", ZoneLabel = "BRIDGE GUARD",
		})
	end

	-- ZONE 4 (Sunken Meteor Crater Y=-10): 7 Crater Mech Guards
	local z4Routes = {
		{Vector3.new(-175, -5.8, -985), Vector3.new(175, -5.8, -985), Vector3.new(175, -5.8, -1065), Vector3.new(-175, -5.8, -1065)},
		{Vector3.new(175, -5.8, -1155), Vector3.new(-175, -5.8, -1155), Vector3.new(-175, -5.8, -1075), Vector3.new(175, -5.8, -1075)},
		{Vector3.new(-165, -5.8, -990), Vector3.new(-165, -5.8, -1155), Vector3.new(0, -5.8, -1155), Vector3.new(0, -5.8, -990)},
		{Vector3.new(165, -5.8, -1155), Vector3.new(165, -5.8, -990), Vector3.new(0, -5.8, -990), Vector3.new(0, -5.8, -1155)},
		{Vector3.new(-140, -5.8, -1010), Vector3.new(140, -5.8, -1135)},
		{Vector3.new(140, -5.8, -1010), Vector3.new(-140, -5.8, -1135)},
		{Vector3.new(0, -5.8, -980), Vector3.new(0, -5.8, -1165)},
	}
	for i, wps in z4Routes do
		addGuard(guardTpl, "CraterGuard_" .. i, wps, {
			Speed = 24.0, ChaseSpeed = 28.5, DetectRadius = 105, ContactRadius = 7.8,
			MinX = -195, MaxX = 195, MinZ = -1172, MaxZ = -968, HoverY = -5.8, VerticalTolerance = 14,
			UseWaddle = false, IdleLabel = "CRATER GUARD", ChaseLabel = "TARGET LOCKED!", ZoneLabel = "CRATER GUARD",
		})
	end

	-- 2 Bosses: Valkyrie Sentinel (Zone 2) & Abyss Colossus (Zone 4)
	local midBoss = midBossTpl:Clone() :: Model
	midBoss.Name = "ValkyrieSentinelBoss"
	midBoss:PivotTo(CFrame.new(0, 6.2, -430))
	midBoss.Parent = hazardsFolder
	table.insert(bosses, {
		Name = "Valkyrie Sentinel",
		Model = midBoss,
		HomePos = Vector3.new(0, 1.0, -430),
		OrbitRadius = 28,
		AttackRadius = 34,
		NextAttackAt = workspace:GetServerTimeNow() + 3,
		AttackInterval = 4.0,
		Color = Color3.fromRGB(255, 130, 30),
	})

	local abyssBoss = craterBossTpl:Clone() :: Model
	abyssBoss.Name = "AbyssColossusBoss"
	abyssBoss:PivotTo(CFrame.new(0, -1.5, -1070))
	abyssBoss.Parent = hazardsFolder
	table.insert(bosses, {
		Name = "Abyss Colossus",
		Model = abyssBoss,
		HomePos = Vector3.new(0, -9.6, -1070),
		OrbitRadius = 46,
		AttackRadius = 42,
		NextAttackAt = workspace:GetServerTimeNow() + 2.5,
		AttackInterval = 3.4,
		Color = Color3.fromRGB(210, 65, 255),
	})
end

local function wireTouchHazards(folder: Instance?, matchFn: (BasePart) -> boolean, onHit: (Player, BasePart) -> ()): {BasePart}
	local parts: {BasePart} = {}
	if not folder then return parts end
	for _, p in folder:GetChildren() do
		if p:IsA("BasePart") and matchFn(p) then
			table.insert(parts, p)
			p.Touched:Connect(function(hit)
				local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
				if player then
					onHit(player, p)
				end
			end)
		end
	end
	return parts
end

function PvEGuardService.Start()
	local world = workspace:WaitForChild("World")
	hazardsFolder = world:WaitForChild("RuntimeHazards") :: Folder
	hazardsFolder:ClearAllChildren()
	spawnEnemies()

	wireTouchHazards(world.Zone1_OuterRuins.Layout:FindFirstChild("StarterLasers"), function(p)
		return p:GetAttribute("HazardType") == "StarterLaser"
	end, function(player, p)
		hitPlayerNonLethal(player, p.Position, 38, 1.0, false, "Warning Laser")
	end)

	local sweepLasers = wireTouchHazards(world.Zone2_MidWreck.Layout:FindFirstChild("SweepingLasers"), function()
		return true
	end, function(player, p)
		hitPlayerNonLethal(player, p.Position, 52, 1.8, true, "Radiation Sweeper Laser")
	end)

	local pulseLasers = wireTouchHazards(world.Zone3_AbyssBridges.Layout:FindFirstChild("BridgePulseLasers"), function()
		return true
	end, function(player, p)
		if p:GetAttribute("Active") == true then
			killPlayerByNpc(player, p.Position, "Abyss Pulse Laser")
		end
	end)

	local canyonSpinners = wireTouchHazards(world.Zone2_MidWreck.Layout:FindFirstChild("CanyonSpinners"), function(p)
		return p.Name:find("SpinnerBar_") ~= nil
	end, function(player, p)
		hitPlayerNonLethal(player, p.Position, 64, 2.0, true, "Canyon Spinner Bar")
	end)

	local bridgeSweepers = wireTouchHazards(world.Zone3_AbyssBridges.Layout:FindFirstChild("BridgeSweepers"), function(p)
		return p.Name:find("BridgeSweeper_") ~= nil
	end, function(player, p)
		killPlayerByNpc(player, p.Position, "Bridge Sweeper Bar")
	end)

	local z4Obs = world.Zone4_MeteorCrater.Layout:FindFirstChild("CraterObstacles")
	local craterRotators = wireTouchHazards(z4Obs, function(p)
		return p.Name:find("CraterRotator_") ~= nil
	end, function(player, p)
		killPlayerByNpc(player, p.Position, "Crater Energy Sweep")
	end)
	local craterGeysers = wireTouchHazards(z4Obs, function(p)
		return p.Name:find("CraterGeyser_") ~= nil
	end, function(player, p)
		if p:GetAttribute("Active") == true then
			killPlayerByNpc(player, p.Position, "Crystal Crater Geyser")
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		local now = workspace:GetServerTimeNow()
		local players = Players:GetPlayers()

		-- Complete solo onboarding Step 6 -> 7 when crossing into Desert Canyon (Z < -245)
		for pIdx = 1, #players do
			local p = players[pIdx]
			local prof = DataProfileService.GetProfile(p)
			if prof and prof.OnboardingStep == 6 then
				local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and root.Position.Z < -245 then
					prof.OnboardingStep = 7
					OnboardingAnalytics.LogStep(p, 7)
					local ob = RS.Remotes:FindFirstChild("OnboardingSync") :: RemoteEvent?
					if ob then ob:FireClient(p, 7, BaseService.GetPlayerBaseIndex(p)) end
					DataProfileService.SyncClient(p)
				end
			end
		end

		-- Animate Zone 2-4 Obstacles
		for i = 1, #sweepLasers do
			local beam = sweepLasers[i]
			local bx = tonumber(beam:GetAttribute("BaseX")) or 0
			local bz = tonumber(beam:GetAttribute("BaseZ")) or -380
			local phase = tonumber(beam:GetAttribute("PhaseOffset")) or 0
			beam.Position = Vector3.new(bx, 2.8 + math.sin(now * 2.8 + phase) * 1.6, bz + math.sin(now * 1.75 + phase) * 28)
		end

		for i = 1, #pulseLasers do
			local beam = pulseLasers[i]
			local t = (now + (tonumber(beam:GetAttribute("CycleOffset")) or 0)) % 4.4
			if t < 1.6 then
				beam:SetAttribute("Active", false)
				beam.Transparency = 0.92
				beam.Color = Color3.fromRGB(140, 80, 200)
			elseif t < 2.2 then
				beam:SetAttribute("Active", false)
				beam.Transparency = 0.45
				beam.Color = Color3.fromRGB(255, 220, 45)
			else
				beam:SetAttribute("Active", true)
				beam.Transparency = 0.1
				beam.Color = Color3.fromRGB(255, 40, 100)
			end
		end

		for i = 1, #canyonSpinners do
			local bar = canyonSpinners[i]
			local center = bar:GetAttribute("CenterPos")
			local spd = tonumber(bar:GetAttribute("SpinSpeed")) or 1.35
			if typeof(center) == "Vector3" then
				bar.CFrame = CFrame.new(center) * CFrame.Angles(0, now * spd, 0)
			end
		end

		for i = 1, #bridgeSweepers do
			local bar = bridgeSweepers[i]
			local bx = tonumber(bar:GetAttribute("BaseX")) or 0
			local bz = tonumber(bar:GetAttribute("BaseZ")) or -695
			local span = tonumber(bar:GetAttribute("Span")) or 38
			local ph = tonumber(bar:GetAttribute("Phase")) or 0
			bar.Position = Vector3.new(bx, 15.2, bz + math.sin(now * 1.55 + ph) * span)
		end

		for i = 1, #craterRotators do
			local arm = craterRotators[i]
			local ph = tonumber(arm:GetAttribute("Phase")) or 0
			local spd = tonumber(arm:GetAttribute("SpinSpeed")) or 0.72
			arm.CFrame = CFrame.new(0, -7.6, -1070) * CFrame.Angles(0, now * spd + ph, 0)
		end

		for i = 1, #craterGeysers do
			local g = craterGeysers[i]
			local t = (now + (tonumber(g:GetAttribute("CycleOffset")) or 0)) % 4.4
			if t < 1.5 then
				g:SetAttribute("Active", false)
				g.Transparency = 0.94
				g.Color = Color3.fromRGB(168, 122, 235)
			elseif t < 2.6 then
				g:SetAttribute("Active", false)
				g.Transparency = 0.55
				g.Color = Color3.fromRGB(255, 214, 62)
			else
				g:SetAttribute("Active", true)
				g.Transparency = 0.15
				g.Color = Color3.fromRGB(255, 72, 168)
			end
		end

		-- Unified Patrol/Chase Loop for all 30 Zone Guards (8 Rookie + 11 Canyon + 4 Bridge + 7 Crater)
		for i = 1, #guards do
			local g = guards[i]
			local prim = g.Model.PrimaryPart
			if not prim then continue end
			local cur = prim.Position

			local chasePlayer: Player? = nil
			local chaseRoot: BasePart? = nil
			local bestDist = g.DetectRadius
			local contactPlayer: Player? = nil
			local bestContactDist = g.ContactRadius
			for pIdx = 1, #players do
				local player = players[pIdx]
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local meta = DataProfileService.GetMeta(player)
				if not root or not hum or hum.Health <= 0 or not meta or now < meta.CloakedUntil then continue end
				local pPos = root.Position
				if pPos.X < g.MinX or pPos.X > g.MaxX or pPos.Z < g.MinZ or pPos.Z > g.MaxZ then continue end
				if g.VerticalTolerance and math.abs(pPos.Y - g.HoverY) > g.VerticalTolerance then continue end
				local d = Vector3.new(pPos.X - cur.X, 0, pPos.Z - cur.Z).Magnitude
				if d <= bestContactDist then
					bestContactDist = d
					contactPlayer = player
				end
				if not g.NoChase and d < bestDist then
					bestDist = d
					chasePlayer = player
					chaseRoot = root
				end
			end

			if contactPlayer and now >= g.AttackCooldownUntil then
				g.AttackCooldownUntil = now + 1.8
				killPlayerByNpc(contactPlayer, cur, g.ZoneLabel)
			end

			local targetPos: Vector3
			local moveSpeed: number
			if chasePlayer and chaseRoot then
				targetPos = Vector3.new(
					math.clamp(chaseRoot.Position.X, g.MinX, g.MaxX),
					g.HoverY,
					math.clamp(chaseRoot.Position.Z, g.MinZ, g.MaxZ)
				)
				moveSpeed = g.ChaseSpeed
				if g.StatusLabel then
					g.StatusLabel.Text = g.ChaseLabel
					g.StatusLabel.TextColor3 = Color3.fromRGB(235, 58, 72)
				end
			else
				targetPos = g.Waypoints[g.CurrentIdx]
				moveSpeed = g.Speed
				if g.StatusLabel then
					g.StatusLabel.Text = g.IdleLabel
					g.StatusLabel.TextColor3 = Color3.fromRGB(48, 128, 235)
				end
				if Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z).Magnitude < 3.5 then
					g.CurrentIdx = (g.CurrentIdx % #g.Waypoints) + 1
				end
			end

			local delta = Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z)
			local dist = delta.Magnitude
			if dist > 0.4 then
				local stepPos = cur + delta.Unit * math.min(dist, moveSpeed * math.min(dt, 0.1))
				local lookDir = Vector3.new(targetPos.X - stepPos.X, 0, targetPos.Z - stepPos.Z)
				local lookPt = lookDir.Magnitude > 0.05 and targetPos or (stepPos + delta.Unit)
				if g.UseWaddle then
					local freq = chasePlayer and 9.5 or 5.5
					local waddleY = g.HoverY + math.abs(math.sin(now * freq + i)) * 0.45
					local waddleRoll = math.sin(now * freq + i) * math.rad(7)
					g.Model:PivotTo(CFrame.lookAt(Vector3.new(stepPos.X, waddleY, stepPos.Z), Vector3.new(lookPt.X, waddleY, lookPt.Z)) * CFrame.Angles(0, 0, waddleRoll))
				else
					local bobY = g.HoverY + math.sin(now * 3.5 + i) * 0.7
					g.Model:PivotTo(CFrame.lookAt(Vector3.new(stepPos.X, bobY, stepPos.Z), Vector3.new(lookPt.X, bobY, lookPt.Z)))
				end
			end
		end

		-- Update 2 Bosses
		for i = 1, #bosses do
			local b = bosses[i]
			local ang = now * (i == 1 and 0.78 or 0.65) + i * 2
			local bx = b.HomePos.X + math.cos(ang) * b.OrbitRadius
			local bz = b.HomePos.Z + math.sin(ang) * b.OrbitRadius
			local hoverY = b.HomePos.Y + (i == 1 and 5.2 or 7.5) + math.sin(now * 2.2) * 1.2
			local lookTarget = Vector3.new(b.HomePos.X + math.cos(ang + 0.3) * b.OrbitRadius, hoverY, b.HomePos.Z + math.sin(ang + 0.3) * b.OrbitRadius)
			b.Model:PivotTo(CFrame.lookAt(Vector3.new(bx, hoverY, bz), lookTarget))

			if now >= b.NextAttackAt then
				local closestRoot: BasePart? = nil
				local bestDist = b.AttackRadius * 2.2
				for pIdx = 1, #players do
					local player = players[pIdx]
					local char = player.Character
					local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
					local meta = DataProfileService.GetMeta(player)
					if not root or not meta or now < meta.CloakedUntil then continue end
					local d = (root.Position - Vector3.new(bx, b.HomePos.Y, bz)).Magnitude
					if d < bestDist then
						bestDist = d
						closestRoot = root
					end
				end
				if closestRoot then
					b.NextAttackAt = now + b.AttackInterval
					spawnTelegraphedBossShockwave(b, Vector3.new(closestRoot.Position.X, b.HomePos.Y, closestRoot.Position.Z))
				else
					b.NextAttackAt = now + 1.5
				end
			end
		end
	end)
end

return PvEGuardService
