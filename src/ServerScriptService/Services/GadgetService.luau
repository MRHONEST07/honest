--!strict
-- 6 Fun Counter & Heist Gadgets: Stun Baton, Laser Tripwire Trap, Holo Decoy, Emergency Recall Beacon, Optical Cloak, Quantum Grapple

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local Debris = game:GetService("Debris")

local UpgradeConfig = require(RS.Config.UpgradeConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local PvEGuardService = require(script.Parent.PvEGuardService)
local CustomAnalytics = require(SSS.Analytics.Custom)

local GadgetService = {}

local cooldowns: {[number]: {[string]: number}} = {}
local activeRecallId: {[number]: number} = {}
local activeTraps: {[number]: {Model}} = {}

local function getCooldownRemaining(player: Player, gadgetId: string): number
	local map = cooldowns[player.UserId]
	if not map then return 0 end
	return math.max(0, (map[gadgetId] or 0) - workspace:GetServerTimeNow())
end

local function setCooldown(player: Player, gadgetId: string, level: number)
	local map = cooldowns[player.UserId]
	if not map then
		map = {}
		cooldowns[player.UserId] = map
	end
	local cd = UpgradeConfig.GetGadgetCooldown(gadgetId, level)
	map[gadgetId] = workspace:GetServerTimeNow() + cd
end

function GadgetService.InterruptRecall(player: Player)
	if activeRecallId[player.UserId] then
		activeRecallId[player.UserId] = nil
		local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
		if vfx then vfx:FireClient(player, "RecallInterrupted") end
		DataProfileService.Notify(player, "RECALL INTERRUPTED! You took a hit while channeling!", "Warning", 3)
	end
end

local function setCharacterStealth(player: Player, stealthAlpha: number, duration: number)
	local meta = DataProfileService.GetMeta(player)
	local char = player.Character
	if not meta or not char then return end
	meta.CloakedUntil = workspace:GetServerTimeNow() + duration

	local saved: {{Part: BasePart, Trans: number}} = {}
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			table.insert(saved, {Part = d, Trans = d.Transparency})
			d.Transparency = math.max(d.Transparency, stealthAlpha)
		end
	end

	task.delay(duration, function()
		for _, rec in saved do
			if rec.Part and rec.Part.Parent then
				rec.Part.Transparency = rec.Trans
			end
		end
	end)
end

-- 1. NEON STUN BATON: 2s electrocution shock + forces carried relic drop!
local function useStunBaton(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then
		vfx:FireAllClients("StunSwing", root.Position + root.CFrame.LookVector * 5)
	end

	local bestTarget: Player? = nil
	local bestDist = 17
	for _, other in Players:GetPlayers() do
		if other == player then continue end
		local oChar = other.Character
		local oRoot = oChar and oChar:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not oRoot then continue end
		local d = (oRoot.Position - root.Position).Magnitude
		if d < bestDist then
			bestDist = d
			bestTarget = other
		end
	end

	if bestTarget then
		local tMeta = DataProfileService.GetMeta(bestTarget)
		local tRoot = bestTarget.Character and bestTarget.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if tMeta and tRoot then
			GadgetService.InterruptRecall(bestTarget)
			tMeta.StunnedUntil = workspace:GetServerTimeNow() + 2.0
			tRoot.AssemblyLinearVelocity = (tRoot.Position - root.Position).Unit * 32 + Vector3.new(0, 22, 0)
			local dropped = CarryAndHatchService.DropCarriedRelics(bestTarget, "Zapped by " .. player.DisplayName, true)
			if vfx then vfx:FireAllClients("StunHit", tRoot.Position) end
			DataProfileService.Notify(player, dropped > 0 and ("ZAPPED " .. bestTarget.DisplayName .. "! They dropped their loot!") or ("Zapped " .. bestTarget.DisplayName .. " for 2s!"), "Success", 3)
			DataProfileService.Notify(bestTarget, "ZAPPED by " .. player.DisplayName .. "'s Neon Stun Baton!", "Warning", 3)
		end
	else
		DataProfileService.Notify(player, "Zapped the air — get closer to a rival to stun them!", "Info", 2)
	end
end

-- 2. LASER TRIPWIRE TRAP: Placeable neon wire that launches raiders skyward with alarm!
local function useTripwireTrap(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	local list = activeTraps[player.UserId]
	if not list then
		list = {}
		activeTraps[player.UserId] = list
	end
	while #list >= 2 do
		local oldest = table.remove(list, 1)
		if oldest and oldest.Parent then oldest:Destroy() end
	end

	local trap = Instance.new("Model")
	trap.Name = "TripwireTrap_" .. player.UserId
	local pos = root.Position - Vector3.new(0, 2.6, 0)
	local cf = CFrame.new(pos) * CFrame.Angles(0, select(2, root.CFrame:ToOrientation()), 0)

	local wire = Instance.new("Part")
	wire.Name = "LaserWire"
	wire.Anchored = true
	wire.CanCollide = false
	wire.Material = Enum.Material.Neon
	wire.Color = Color3.fromRGB(255, 55, 165)
	wire.Size = Vector3.new(12, 0.45, 0.45)
	wire.CFrame = cf + Vector3.new(0, 1.0, 0)
	wire.Parent = trap

	for _, s in {-1, 1} do
		local peg = Instance.new("Part")
		peg.Anchored = true
		peg.CanCollide = false
		peg.Material = Enum.Material.Metal
		peg.Color = Color3.fromRGB(28, 32, 52)
		peg.Size = Vector3.new(0.8, 1.8, 0.8)
		peg.CFrame = cf * CFrame.new(s * 6, 0.9, 0)
		peg.Parent = trap
	end

	local triggered = false
	wire.Touched:Connect(function(hit)
		if triggered then return end
		local victim = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
		if not victim or victim == player then return end
		triggered = true
		local vRoot = victim.Character and victim.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if vRoot then
			GadgetService.InterruptRecall(victim)
			vRoot.AssemblyLinearVelocity = Vector3.new(0, 78, -32)
			CarryAndHatchService.DropCarriedRelics(victim, "Tripped " .. player.DisplayName .. "'s Laser Trap", true)
			local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
			if vfx then vfx:FireAllClients("TrapSprung", wire.Position) end
			DataProfileService.Notify(victim, "BOING! Launched by " .. player.DisplayName .. "'s Laser Tripwire!", "Warning", 3.5)
			DataProfileService.Notify(player, "HAHA! " .. victim.DisplayName .. " tripped your Laser Trap!", "Success", 3.5)
		end
		trap:Destroy()
	end)

	trap.Parent = workspace.World.RuntimeVFX
	table.insert(list, trap)
	Debris:AddItem(trap, 45)
	DataProfileService.Notify(player, "Laser Tripwire Trap armed! (45s)", "Success", 2.5)
end

-- 3. HOLO DECOY: Leaves a sprinting hologram holding a glowing fake relic + 2.5s stealth!
local function useHoloDecoy(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	setCharacterStealth(player, 0.9, 2.5)

	-- Spawn holographic runner
	local decoy = Instance.new("Model")
	decoy.Name = "HoloDecoy_" .. player.UserId
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Material = Enum.Material.ForceField
	body.Color = Color3.fromRGB(0, 245, 255)
	body.Size = Vector3.new(2.2, 4.8, 1.4)
	body.CFrame = root.CFrame
	body.Parent = decoy

	local fakeRelic = Instance.new("Part")
	fakeRelic.Shape = Enum.PartType.Ball
	fakeRelic.Anchored = true
	fakeRelic.CanCollide = false
	fakeRelic.Material = Enum.Material.Neon
	fakeRelic.Color = Color3.fromRGB(255, 210, 45)
	fakeRelic.Size = Vector3.new(2.4, 2.8, 2.4)
	fakeRelic.CFrame = root.CFrame * CFrame.new(0, 4.5, 0)
	fakeRelic.Parent = decoy

	decoy.Parent = workspace.World.RuntimeVFX
	local forward = root.CFrame.LookVector
	forward = Vector3.new(forward.X, 0, forward.Z)
	forward = (forward.Magnitude < 0.01) and Vector3.new(0, 0, -1) or forward.Unit

	task.spawn(function()
		local startTime = os.clock()
		while os.clock() - startTime < 4.5 and decoy.Parent do
			local dt = task.wait(0.04)
			body.CFrame = body.CFrame + forward * (28 * dt)
			fakeRelic.CFrame = body.CFrame * CFrame.new(0, 4.5, 0)
		end
		if decoy.Parent then decoy:Destroy() end
	end)

	DataProfileService.Notify(player, "HOLO DECOY deployed! Invisible for 2.5s!", "Success", 2.5)
end

-- 4. EMERGENCY RECALL BEACON: 2.5s interruptible channel -> teleports player + carried relics HOME!
local function useRecallBeacon(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	local myToken = math.floor(os.clock() * 10000)
	activeRecallId[player.UserId] = myToken

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then vfx:FireAllClients("RecallChannel", root.Position) end
	DataProfileService.Notify(player, "RECALL BEACON: Hold steady for 2.5s! (Hits interrupt!)", "Info", 2.5)

	task.delay(2.5, function()
		if activeRecallId[player.UserId] ~= myToken then return end
		activeRecallId[player.UserId] = nil
		if not player.Parent then return end
		BaseService.TeleportToOwnBase(player)
		if vfx then vfx:FireClient(player, "RecallComplete") end
		DataProfileService.Notify(player, "EMERGENCY RECALL COMPLETE! Safely back at base with your loot!", "Success", 3.5)
	end)
end

-- 5. OPTICAL STEALTH CLOAK: 5s translucent stealth
local function useOpticalCloak(player: Player)
	setCharacterStealth(player, 0.88, 5.0)
	DataProfileService.Notify(player, "OPTICAL CLOAK active for 5s! Guards & rivals can barely see you!", "Success", 3)
end

-- 6. QUANTUM GRAPPLE: Zip swiftly forward 55 studs across gaps/bridges!
local function useQuantumGrapple(player: Player, aimDirection: Vector3?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	local dir = (typeof(aimDirection) == "Vector3" and aimDirection.Magnitude > 0.1) and aimDirection.Unit or root.CFrame.LookVector
	local targetPos = root.Position + dir * 48 + Vector3.new(0, 8, 0)
	MovementAuthorityService.GrantLaunchGrace(player, 1.4)
	root.AssemblyLinearVelocity = dir * 92 + Vector3.new(0, 32, 0)

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then vfx:FireAllClients("GrappleZip", root.Position, targetPos) end
	DataProfileService.Notify(player, "QUANTUM GRAPPLE!", "Info", 1.8)
end

function GadgetService.Start()
	PvEGuardService.SetRecallInterruptHandler(GadgetService.InterruptRecall)

	local useRe = RS.Remotes:WaitForChild("UseGadget") :: RemoteEvent
	useRe.OnServerEvent:Connect(function(player: Player, gadgetId: string, aimDir: any)
		local prof = DataProfileService.GetProfile(player)
		local meta = DataProfileService.GetMeta(player)
		if not prof or not meta then return end
		if workspace:GetServerTimeNow() < meta.StunnedUntil then
			DataProfileService.Notify(player, "Stunned! Can't use gadgets right now!", "Warning", 1.8)
			return
		end

		local lv = prof.Upgrades[gadgetId] or 0
		if lv < 1 then
			local def = UpgradeConfig.Upgrades[gadgetId]
			DataProfileService.Notify(player, "Unlock " .. (def and def.Name or gadgetId) .. " in the Upgrades Shop first!", "Info", 2.8)
			return
		end

		local rem = getCooldownRemaining(player, gadgetId)
		if rem > 0.1 then
			DataProfileService.Notify(player, string.format("Cooldown: %.1fs", rem), "Info", 1.5)
			return
		end

		setCooldown(player, gadgetId, lv)
		CustomAnalytics.Log(player, "GadgetUsed", 1, "Gadget - " .. gadgetId)

		if gadgetId == "StunBaton" then
			useStunBaton(player)
		elseif gadgetId == "TripwireTrap" then
			useTripwireTrap(player)
		elseif gadgetId == "HoloDecoy" then
			useHoloDecoy(player)
		elseif gadgetId == "RecallBeacon" then
			useRecallBeacon(player)
		elseif gadgetId == "OpticalCloak" then
			useOpticalCloak(player)
		elseif gadgetId == "QuantumGrapple" then
			useQuantumGrapple(player, typeof(aimDir) == "Vector3" and aimDir or nil)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player.UserId] = nil
		activeRecallId[player.UserId] = nil
		local traps = activeTraps[player.UserId]
		if traps then
			for _, t in traps do
				if t and t.Parent then t:Destroy() end
			end
			activeTraps[player.UserId] = nil
		end
	end)
end

return GadgetService
