--!native
--!strict
-- PvE Patrol Mech Guards, Sweeping/Pulse Lasers, Mid-Zone Valkyrie Sentinel & Crater Abyss Colossus Bosses
-- Fair & readable: Telegraphed red shockwave rings + non-lethal knockback/slow + 25% Abyss Scrap compensation!

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local Debris = game:GetService("Debris")

local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local CurrencyAnalytics = require(SSS.Analytics.Currency)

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

local function killPlayerByNpc(player: Player, origin: Vector3, npcName: string)
	local now = workspace:GetServerTimeNow()
	if (now - (hitCooldown[player.UserId] or 0)) < 1.2 then return end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then return end
	hitCooldown[player.UserId] = now

	if recallInterruptCallback then
		recallInterruptCallback(player)
	end

	local carried = CarryAndHatchService.GetCarried(player)
	if #carried > 0 then
		grantScrapCompensation(player)
		CarryAndHatchService.DropCarriedRelics(player, "Eliminated by " .. npcName, true)
	end

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then
		vfx:FireClient(player, "HazardHit", origin)
	end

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

	if recallInterruptCallback then
		recallInterruptCallback(player)
	end

	-- Calculate knockback pushing player AWAY from hazard (fair & readable, never instant kill!)
	local dir = (root.Position - origin)
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.5 then
		dir = Vector3.new(0, 0, 1)
	else
		dir = dir.Unit
	end
	root.AssemblyLinearVelocity = dir * pushForce + Vector3.new(0, 34, 0)
	meta.SlowedUntil = math.max(meta.SlowedUntil, now + slowDuration)

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then
		vfx:FireClient(player, "HazardHit", origin)
	end

	-- Newbie 5-min protection shields players from dropping relics in Zone 1!
	local isNewbieProtected = now < meta.NewbieEndTime and root.Position.Z > -245
	if canDropRelic and not isNewbieProtected then
		local carried = CarryAndHatchService.GetCarried(player)
		if #carried > 0 then
			grantScrapCompensation(player)
			CarryAndHatchService.DropCarriedRelics(player, reason, true)
		end
	else
		DataProfileService.Notify(player, "Knocked back by " .. reason .. "!", "Warning", 2.2)
	end
end

type PatrolGuard = {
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

type StarterRookie = {
	Model: Model,
	Waypoints: {Vector3},
	CurrentIdx: number,
	Speed: number,
	ChaseSpeed: number,
	DetectRadius: number,
	AttackCooldownUntil: number,
	StatusLabel: TextLabel?,
}

local guards: {PatrolGuard} = {}
local starterRookies: {StarterRookie} = {}
local bosses: {BossEntity} = {}
local hazardsFolder: Folder

local function spawnTelegraphedBossShockwave(boss: BossEntity, center: Vector3)
	-- Visible glowing RED warning ring expanding for 1.75s so players can ALWAYS react & dodge!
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

		-- Detonate Shockwave!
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
			local dy = math.abs(root.Position.Y - center.Y)
			if horiz <= boss.AttackRadius and dy <= 12 then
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

local function spawnEnemies()
	table.clear(starterRookies)
	table.clear(guards)
	table.clear(bosses)

	local enemyTemplates = RS:WaitForChild("AssetModels"):WaitForChild("Enemies")
	local rookieTpl = enemyTemplates:FindFirstChild("Guard_StarterRookie")
	local guardTpl = enemyTemplates:WaitForChild("Guard_HoverMech")
	local midBossTpl = enemyTemplates:WaitForChild("Boss_ValkyrieSentinel")
	local craterBossTpl = enemyTemplates:WaitForChild("Boss_AbyssColossus")

	-- =====================================================================
	-- ZONE 1 (STARTER MEADOW: X=-310..+310, Z=-12..-238) — 7 ROOKIE GUARDS!
	-- Wide multi-lane patrol routes + FULL Zone 1 chase jurisdiction!
	-- =====================================================================
	if rookieTpl then
		local rookieRoutes = {
			{Vector3.new(-265, 3.6, -48), Vector3.new(-265, 3.6, -210), Vector3.new(-145, 3.6, -210), Vector3.new(-145, 3.6, -48)},
			{Vector3.new(-145, 3.6, -190), Vector3.new(-25, 3.6, -65), Vector3.new(-145, 3.6, -65), Vector3.new(-260, 3.6, -155)},
			{Vector3.new(0, 3.6, -55), Vector3.new(-80, 3.6, -135), Vector3.new(0, 3.6, -215), Vector3.new(80, 3.6, -135)},
			{Vector3.new(145, 3.6, -65), Vector3.new(25, 3.6, -185), Vector3.new(145, 3.6, -210), Vector3.new(255, 3.6, -125)},
			{Vector3.new(265, 3.6, -48), Vector3.new(150, 3.6, -48), Vector3.new(150, 3.6, -210), Vector3.new(265, 3.6, -210)},
			-- 3 Cross-Zone Horizontal Sweepers covering ALL 3 lanes east-to-west!
			{Vector3.new(-285, 3.6, -92), Vector3.new(0, 3.6, -92), Vector3.new(285, 3.6, -92), Vector3.new(0, 3.6, -135)},
			{Vector3.new(285, 3.6, -175), Vector3.new(0, 3.6, -175), Vector3.new(-285, 3.6, -175), Vector3.new(0, 3.6, -218)},
			{Vector3.new(-220, 3.6, -52), Vector3.new(220, 3.6, -52), Vector3.new(220, 3.6, -155), Vector3.new(-220, 3.6, -155)},
		}
		for i, wps in rookieRoutes do
			local m = rookieTpl:Clone() :: Model
			m.Name = "StarterRookie_" .. i
			m:PivotTo(CFrame.new(wps[1]))
			m.Parent = hazardsFolder
			local tag = m.PrimaryPart and m.PrimaryPart:FindFirstChild("RookieTag")
			local bg = tag and tag:FindFirstChildOfClass("Frame")
			local lbl = bg and bg:FindFirstChild("StatusText") :: TextLabel?
			table.insert(starterRookies, {
				Model = m,
				Waypoints = wps,
				CurrentIdx = 2,
				Speed = 16.5,
				ChaseSpeed = 19.5,
				DetectRadius = 88,
				AttackCooldownUntil = 0,
				StatusLabel = lbl,
			})
		end
	end

	-- =====================================================================
	-- ZONE 2 (DESERT CANYON: X=-310..+310, Z=-242..-596) — 10 CANYON MECH GUARDS!
	-- Wide cross-canyon patrol routes + FULL Zone 2 active chase!
	-- =====================================================================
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
		local m = guardTpl:Clone() :: Model
		m.Name = "CanyonGuard_" .. i
		m:PivotTo(CFrame.new(wps[1]))
		m.Parent = hazardsFolder
		table.insert(guards, {
			Model = m,
			Waypoints = wps,
			CurrentIdx = 2,
			Speed = 20.5,
			ChaseSpeed = 24.0,
			DetectRadius = 85,
			ContactRadius = 7.2,
			MinX = -312,
			MaxX = 312,
			MinZ = -596,
			MaxZ = -242,
			HoverY = 4.5,
			ZoneLabel = "CANYON GUARD",
			AttackCooldownUntil = 0,
			StatusLabel = attachGuardTag(m, "CANYON GUARD"),
		})
	end

	-- =====================================================================
	-- ZONE 3 (DUAL ELEVATED BRIDGES Y=+14, Z=-645..-895) — 6 BRIDGE GUARDS!
	-- 3 covering full West Bridge (X=-110) + 3 covering full East Bridge (X=+110)!
	-- =====================================================================
	local z3Specs = {
		{Wps = {Vector3.new(-110, 17.5, -650), Vector3.new(-110, 17.5, -740)}, MinX = -124, MaxX = -96, MinZ = -744, MaxZ = -645},
		{Wps = {Vector3.new(-110, 17.5, -738), Vector3.new(-118, 17.5, -695), Vector3.new(-102, 17.5, -652)}, MinX = -124, MaxX = -96, MinZ = -744, MaxZ = -645},
		{Wps = {Vector3.new(-110, 17.5, -798), Vector3.new(-110, 17.5, -892)}, MinX = -124, MaxX = -96, MinZ = -895, MaxZ = -795},
		{Wps = {Vector3.new(110, 17.5, -650), Vector3.new(110, 17.5, -740)}, MinX = 96, MaxX = 124, MinZ = -744, MaxZ = -645},
		{Wps = {Vector3.new(110, 17.5, -798), Vector3.new(110, 17.5, -892)}, MinX = 96, MaxX = 124, MinZ = -895, MaxZ = -795},
		{Wps = {Vector3.new(118, 17.5, -888), Vector3.new(102, 17.5, -845), Vector3.new(110, 17.5, -800)}, MinX = 96, MaxX = 124, MinZ = -895, MaxZ = -795},
	}
	for i, sp in z3Specs do
		local m = guardTpl:Clone() :: Model
		m.Name = "BridgeGuard_" .. i
		m:PivotTo(CFrame.new(sp.Wps[1]))
		m.Parent = hazardsFolder
		table.insert(guards, {
			Model = m,
			Waypoints = sp.Wps,
			CurrentIdx = 2,
			Speed = 22.0,
			ChaseSpeed = 26.5,
			DetectRadius = 82,
			ContactRadius = 7.2,
			MinX = sp.MinX,
			MaxX = sp.MaxX,
			MinZ = sp.MinZ,
			MaxZ = sp.MaxZ,
			HoverY = 17.5,
			ZoneLabel = "BRIDGE GUARD",
			AttackCooldownUntil = 0,
			StatusLabel = attachGuardTag(m, "BRIDGE GUARD"),
		})
	end

	-- =====================================================================
	-- ZONE 4 (SUNKEN METEOR CRATER: X=-195..+195, Z=-968..-1172, Y=-10) — 6 CRATER GUARDS!
	-- Patrol & chase across the ENTIRE 400x210 crater floor alongside Abyss Colossus!
	-- =====================================================================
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
		local m = guardTpl:Clone() :: Model
		m.Name = "CraterGuard_" .. i
		m:PivotTo(CFrame.new(wps[1]))
		m.Parent = hazardsFolder
		table.insert(guards, {
			Model = m,
			Waypoints = wps,
			CurrentIdx = 2,
			Speed = 24.0,
			ChaseSpeed = 28.5,
			DetectRadius = 105,
			ContactRadius = 7.8,
			MinX = -195,
			MaxX = 195,
			MinZ = -1172,
			MaxZ = -968,
			HoverY = -5.8,
			ZoneLabel = "CRATER GUARD",
			AttackCooldownUntil = 0,
			StatusLabel = attachGuardTag(m, "CRATER GUARD"),
		})
	end

	-- Mid-Zone Valkyrie Sentinel Boss (Zone 2 Arena: 0, 0, -430)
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

	-- Crater Abyss Colossus Boss (Zone 4 Meteor Crater: 0, -10, -1070)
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

function PvEGuardService.Start()
	local world = workspace:WaitForChild("World")
	hazardsFolder = world:WaitForChild("RuntimeHazards") :: Folder
	hazardsFolder:ClearAllChildren()

	spawnEnemies()

	-- Wire Zone 1 Starter Warning Lasers
	local z1Lasers = world.Zone1_OuterRuins.Layout:FindFirstChild("StarterLasers")
	if z1Lasers then
		for _, p in z1Lasers:GetChildren() do
			if p:IsA("BasePart") and p:GetAttribute("HazardType") == "StarterLaser" then
				p.Touched:Connect(function(hit)
					local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
					if player then
						hitPlayerNonLethal(player, p.Position, 38, 1.0, false, "Warning Laser")
					end
				end)
			end
		end
	end

	-- Collect Zone 2 Sweeping Lasers & Zone 3 Bridge Pulse Lasers
	local sweepLasers: {BasePart} = {}
	local z2Sweep = world.Zone2_MidWreck.Layout:FindFirstChild("SweepingLasers")
	if z2Sweep then
		for _, p in z2Sweep:GetChildren() do
			if p:IsA("BasePart") then
				table.insert(sweepLasers, p)
				p.Touched:Connect(function(hit)
					local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
					if player then
						hitPlayerNonLethal(player, p.Position, 52, 1.8, true, "Radiation Sweeper Laser")
					end
				end)
			end
		end
	end

	local pulseLasers: {BasePart} = {}
	local z3Pulse = world.Zone3_AbyssBridges.Layout:FindFirstChild("BridgePulseLasers")
	if z3Pulse then
		for _, p in z3Pulse:GetChildren() do
			if p:IsA("BasePart") then
				table.insert(pulseLasers, p)
				p.Touched:Connect(function(hit)
					if p:GetAttribute("Active") ~= true then return end
					local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
					if player then
						-- Zone 3 escalating obstacle: active Bridge Pulse Lasers are LETHAL!
						killPlayerByNpc(player, p.Position, "Abyss Pulse Laser")
					end
				end)
			end
		end
	end

	-- Zone 2 NEW Obstacle: 4 Spinning Cartoon Hazard Bars (knockback + drops loot!)
	local canyonSpinners: {BasePart} = {}
	local z2Spin = world.Zone2_MidWreck.Layout:FindFirstChild("CanyonSpinners")
	if z2Spin then
		for _, p in z2Spin:GetChildren() do
			if p:IsA("BasePart") and p.Name:find("SpinnerBar_") then
				table.insert(canyonSpinners, p)
				p.Touched:Connect(function(hit)
					local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
					if player then
						hitPlayerNonLethal(player, p.Position, 64, 2.0, true, "Canyon Spinner Bar")
					end
				end)
			end
		end
	end

	-- Zone 3 NEW Obstacle: 4 Moving Bridge Sweeper Bars (LETHAL!)
	local bridgeSweepers: {BasePart} = {}
	local z3Sweep = world.Zone3_AbyssBridges.Layout:FindFirstChild("BridgeSweepers")
	if z3Sweep then
		for _, p in z3Sweep:GetChildren() do
			if p:IsA("BasePart") and p.Name:find("BridgeSweeper_") then
				table.insert(bridgeSweepers, p)
				p.Touched:Connect(function(hit)
					local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
					if player then
						killPlayerByNpc(player, p.Position, "Bridge Sweeper Bar")
					end
				end)
			end
		end
	end

	-- Zone 4 NEW Obstacles: 2 Giant Rotating Crater Sweep Arms + 6 Erupting Crystal Geysers (LETHAL!)
	local craterRotators: {BasePart} = {}
	local craterGeysers: {BasePart} = {}
	local z4Obs = world.Zone4_MeteorCrater.Layout:FindFirstChild("CraterObstacles")
	if z4Obs then
		for _, p in z4Obs:GetChildren() do
			if p:IsA("BasePart") and p.Name:find("CraterRotator_") then
				table.insert(craterRotators, p)
				p.Touched:Connect(function(hit)
					local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
					if player then
						killPlayerByNpc(player, p.Position, "Crater Energy Sweep")
					end
				end)
			elseif p:IsA("BasePart") and p.Name:find("CraterGeyser_") then
				table.insert(craterGeysers, p)
				p.Touched:Connect(function(hit)
					if p:GetAttribute("Active") ~= true then return end
					local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
					if player then
						killPlayerByNpc(player, p.Position, "Crystal Crater Geyser")
					end
				end)
			end
		end
	end

	-- Main Native-Accelerated PvE Simulation Heartbeat
	RunService.Heartbeat:Connect(function(dt: number)
		local now = workspace:GetServerTimeNow()
		local players = Players:GetPlayers()

		-- 1. Animate Zone 2 Sweeping Lasers (faster & harder!)
		for i = 1, #sweepLasers do
			local beam = sweepLasers[i]
			local bx = tonumber(beam:GetAttribute("BaseX")) or 0
			local bz = tonumber(beam:GetAttribute("BaseZ")) or -380
			local phase = tonumber(beam:GetAttribute("PhaseOffset")) or 0
			local offsetZ = math.sin(now * 1.75 + phase) * 28
			local y = 2.8 + math.sin(now * 2.8 + phase) * 1.6
			beam.Position = Vector3.new(bx, y, bz + offsetZ)
		end

		-- 2. Cycle Zone 3 Bridge Pulse Lasers (1.6s OFF -> 0.6s YELLOW WARN -> 2.2s LETHAL ACTIVE)
		for i = 1, #pulseLasers do
			local beam = pulseLasers[i]
			local off = tonumber(beam:GetAttribute("CycleOffset")) or 0
			local t = (now + off) % 4.4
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

		-- 2a. Animate Escalating Obstacles: Zone 2 Spinners, Zone 3 Bridge Sweepers, Zone 4 Rotators & Geysers!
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
			local off = tonumber(g:GetAttribute("CycleOffset")) or 0
			local t = (now + off) % 4.4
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

		-- 2b. Update 7 Starter Rookie Guards handling the WHOLE Zone 1 (X=-315..+315, Z=-12..-238)!
		for i = 1, #starterRookies do
			local rk = starterRookies[i]
			local prim = rk.Model.PrimaryPart
			if not prim then continue end
			local cur = prim.Position

			local chasePlayer: Player? = nil
			local chaseRoot: BasePart? = nil
			local bestDist = rk.DetectRadius
			for pIdx = 1, #players do
				local player = players[pIdx]
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local meta = DataProfileService.GetMeta(player)
				if not root or not hum or hum.Health <= 0 or not meta or now < meta.CloakedUntil then continue end
				-- Full Zone 1 coverage (strictly North of Z=-12 Safe Line, down to Z=-238!)
				if root.Position.Z > -12 or root.Position.Z < -238 then continue end
				local d = Vector3.new(root.Position.X - cur.X, 0, root.Position.Z - cur.Z).Magnitude
				if d < bestDist then
					bestDist = d
					chasePlayer = player
					chaseRoot = root
				end
			end

			local targetPos: Vector3
			local moveSpeed: number
			if chasePlayer and chaseRoot then
				targetPos = Vector3.new(math.clamp(chaseRoot.Position.X, -312, 312), 3.6, math.clamp(chaseRoot.Position.Z, -236, -14))
				moveSpeed = rk.ChaseSpeed
				if rk.StatusLabel then
					rk.StatusLabel.Text = "HEY! COME BACK!"
					rk.StatusLabel.TextColor3 = Color3.fromRGB(235, 62, 74)
				end
				if bestDist <= 5.5 and now >= rk.AttackCooldownUntil then
					rk.AttackCooldownUntil = now + 1.8
					killPlayerByNpc(chasePlayer, cur, "Rookie Guard")
				end
			else
				targetPos = rk.Waypoints[rk.CurrentIdx]
				moveSpeed = rk.Speed
				if rk.StatusLabel then
					rk.StatusLabel.Text = "ROOKIE GUARD"
					rk.StatusLabel.TextColor3 = Color3.fromRGB(48, 128, 235)
				end
				if Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z).Magnitude < 3.5 then
					rk.CurrentIdx = (rk.CurrentIdx % #rk.Waypoints) + 1
				end
			end

			local delta = Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z)
			local dist = delta.Magnitude
			if dist > 0.4 then
				local step = cur + delta.Unit * math.min(dist, moveSpeed * dt)
				local waddleY = 3.6 + math.abs(math.sin(now * (chasePlayer and 9.5 or 5.5) + i)) * 0.45
				local waddleRoll = math.sin(now * (chasePlayer and 9.5 or 5.5) + i) * math.rad(7)
				rk.Model:PivotTo(CFrame.lookAt(Vector3.new(step.X, waddleY, step.Z), Vector3.new(targetPos.X, waddleY, targetPos.Z)) * CFrame.Angles(0, 0, waddleRoll))
			end
		end

		-- 3. Update 22 Zone-Wide Hover Mech Guards (10 Canyon + 6 Bridge + 6 Crater) with Full-Area Chasing!
		for i = 1, #guards do
			local g = guards[i]
			local prim = g.Model.PrimaryPart
			if not prim then continue end
			local cur = prim.Position

			local chasePlayer: Player? = nil
			local chaseRoot: BasePart? = nil
			local bestDist = g.DetectRadius
			for pIdx = 1, #players do
				local player = players[pIdx]
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local meta = DataProfileService.GetMeta(player)
				if not root or not hum or hum.Health <= 0 or not meta or now < meta.CloakedUntil then continue end
				-- Check if player is anywhere inside this guard's full assigned zone bounds!
				local pPos = root.Position
				if pPos.X < g.MinX or pPos.X > g.MaxX or pPos.Z < g.MinZ or pPos.Z > g.MaxZ then continue end
				if math.abs(pPos.Y - g.HoverY) > 14 then continue end
				local d = Vector3.new(pPos.X - cur.X, 0, pPos.Z - cur.Z).Magnitude
				if d < bestDist then
					bestDist = d
					chasePlayer = player
					chaseRoot = root
				end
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
					g.StatusLabel.Text = "TARGET LOCKED!"
					g.StatusLabel.TextColor3 = Color3.fromRGB(235, 58, 72)
				end
				if bestDist <= g.ContactRadius and now >= g.AttackCooldownUntil then
					g.AttackCooldownUntil = now + 1.8
					killPlayerByNpc(chasePlayer, cur, g.ZoneLabel)
				end
			else
				targetPos = g.Waypoints[g.CurrentIdx]
				moveSpeed = g.Speed
				if g.StatusLabel then
					g.StatusLabel.Text = g.ZoneLabel
					g.StatusLabel.TextColor3 = Color3.fromRGB(48, 128, 235)
				end
				if Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z).Magnitude < 3.5 then
					g.CurrentIdx = (g.CurrentIdx % #g.Waypoints) + 1
				end
			end

			local delta = Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z)
			local dist = delta.Magnitude
			if dist > 0.4 then
				local stepPos = cur + delta.Unit * math.min(dist, moveSpeed * dt)
				local bobY = g.HoverY + math.sin(now * 3.5 + i) * 0.7
				g.Model:PivotTo(CFrame.lookAt(Vector3.new(stepPos.X, bobY, stepPos.Z), Vector3.new(targetPos.X, bobY, targetPos.Z)))
			end
		end

		-- 4. Update Mid-Zone & Crater Bosses
		for i = 1, #bosses do
			local b = bosses[i]
			local ang = now * (i == 1 and 0.78 or 0.65) + i * 2
			local bx = b.HomePos.X + math.cos(ang) * b.OrbitRadius
			local bz = b.HomePos.Z + math.sin(ang) * b.OrbitRadius
			local hoverY = b.HomePos.Y + (i == 1 and 5.2 or 7.5) + math.sin(now * 2.2) * 1.2
			local lookTarget = Vector3.new(b.HomePos.X + math.cos(ang + 0.3) * b.OrbitRadius, hoverY, b.HomePos.Z + math.sin(ang + 0.3) * b.OrbitRadius)
			b.Model:PivotTo(CFrame.lookAt(Vector3.new(bx, hoverY, bz), lookTarget))

			if now >= b.NextAttackAt then
				-- Check if any uncloaked player is near the boss arena!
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
