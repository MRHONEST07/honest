--!strict
-- Day / Night Heist & Restock Cycle
-- DAYTIME (240s): Loot zones OPEN; every egg/item can only be stolen ONCE per day!
-- NIGHTTIME (10s): Frontier Lockdown at Z=0 (players cannot enter steal zones), safe escort back to Safe Avenue,
-- and FULL RESTOCK of all eggs & items across all zones before Dawn!

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)

local DayNightService = {}

local DAY_DURATION = GameConfig.DayDuration or 240
local NIGHT_DURATION = GameConfig.NightDuration or 10

local isNight = false
local dayNumber = 1
local phaseEndsAt = 0
local warned15s = false
local lockdownWall: BasePart? = nil
local nightBanner: BillboardGui? = nil
local lastBounceWarn: {[number]: number} = {}

function DayNightService.IsNight(): boolean
	return isNight
end

function DayNightService.ApplyCurrentLighting(duration: number?)
	local props = isNight and {
		ClockTime = 20.5,
		Brightness = 1.6,
		Ambient = Color3.fromRGB(108, 124, 178),
		OutdoorAmbient = Color3.fromRGB(115, 132, 192),
	} or {
		ClockTime = 14.0,
		Brightness = 2.6,
		Ambient = Color3.fromRGB(145, 162, 188),
		OutdoorAmbient = Color3.fromRGB(165, 185, 215),
	}
	TweenService:Create(Lighting, TweenInfo.new(duration or 2.0), props):Play()
end

function DayNightService.GetState()
	return {
		IsNight = isNight,
		DayNumber = dayNumber,
		Remaining = math.max(0, phaseEndsAt - workspace:GetServerTimeNow()),
	}
end

local function broadcastState()
	local re = RS.Remotes:FindFirstChild("DayNightSync") :: RemoteEvent?
	if re then
		re:FireAllClients(DayNightService.GetState())
	end
end

local function pushOutIfInLootZones(notify: boolean)
	local now = workspace:GetServerTimeNow()
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then continue end
		if root.Position.Z < -0.2 then
			local safeX = math.clamp(root.Position.X, -295, 295)
			local safePos = Vector3.new(safeX, 3.5, 14)
			MovementAuthorityService.AllowTeleport(p, safePos)
			root.CFrame = CFrame.new(safePos)
			root.AssemblyLinearVelocity = Vector3.zero
			if notify and (now - (lastBounceWarn[p.UserId] or 0)) > 2.5 then
				lastBounceWarn[p.UserId] = now
				DataProfileService.Notify(p, "NIGHTTIME LOCKDOWN! Cannot enter steal zones - zones are restocking!", "Info", 3.5)
			end
		end
	end
end

function DayNightService.SetNight(enterNight: boolean)
	local now = workspace:GetServerTimeNow()
	isNight = enterNight
	warned15s = false

	if isNight then
		phaseEndsAt = now + NIGHT_DURATION

		if lockdownWall then
			lockdownWall.CanCollide = true
			lockdownWall.Transparency = 0.42
		end
		if nightBanner then
			nightBanner.Enabled = true
		end

		DayNightService.ApplyCurrentLighting(1.5)

		pushOutIfInLootZones(false)
		DataProfileService.Broadcast(string.format("NIGHTFALL! Steal zones LOCKED for %ds - Restocking fresh eggs & treasures! Train, sell & upgrade at base!", NIGHT_DURATION), "Banner", 4.5)

		task.delay(2.0, function()
			if isNight then
				RelicSpawnerService.RestockAllZonesForNewDay()
			end
		end)
	else
		dayNumber += 1
		phaseEndsAt = now + DAY_DURATION

		if lockdownWall then
			lockdownWall.CanCollide = false
			lockdownWall.Transparency = 1
		end
		if nightBanner then
			nightBanner.Enabled = false
		end

		DayNightService.ApplyCurrentLighting(1.5)

		DataProfileService.Broadcast(string.format("DAY #%d DAWN! All zones RESTOCKED with fresh eggs & items - GO STEAL!", dayNumber), "Success", 5.5)
	end

	broadcastState()
end

function DayNightService.Start()
	local world = workspace:WaitForChild("World")
	local safe = world:WaitForChild("SafeAvenue")
	lockdownWall = safe:FindFirstChild("NightLockdownWall") :: BasePart?
	nightBanner = lockdownWall and lockdownWall:FindFirstChild("NightBanner") :: BillboardGui?

	isNight = false
	dayNumber = 1
	phaseEndsAt = workspace:GetServerTimeNow() + DAY_DURATION
	if lockdownWall then
		lockdownWall.CanCollide = false
		lockdownWall.Transparency = 1
	end
	if nightBanner then
		nightBanner.Enabled = false
	end

	task.spawn(function()
		while true do
			task.wait(0.25)
			if isNight then
				pushOutIfInLootZones(true)
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			local now = workspace:GetServerTimeNow()
			local rem = phaseEndsAt - now
			if not isNight and rem <= 15 and rem > 0 and not warned15s then
				warned15s = true
				DataProfileService.Broadcast("NIGHT FALLING IN 15s! Return to Safe Zone before Lockdown!", "Warning", 4.5)
			end
			if rem <= 0 then
				DayNightService.SetNight(not isNight)
			else
				broadcastState()
			end
		end
	end)

	Players.PlayerAdded:Connect(function(p)
		task.delay(1.5, function()
			local re = RS.Remotes:FindFirstChild("DayNightSync") :: RemoteEvent?
			if re and p.Parent then
				re:FireClient(p, DayNightService.GetState())
			end
		end)
	end)
end

return DayNightService
