--!strict
-- Unified Day/Night Heist & Restock Cycle (240s/10s) + Permanent 3.5-Min Global Meteor Egg Drop Event
-- Event-driven global event sync (broadcasts on transition/join only).

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)

local WorldCycleService = {}

local DAY_DURATION = GameConfig.DayDuration or 240
local NIGHT_DURATION = GameConfig.NightDuration or 10

local isNight = false
local dayNumber = 1
local phaseEndsAt = 0
local warned15s = false
local lockdownWall: BasePart? = nil
local nightBanner: BillboardGui? = nil
local lastBounceWarn: {[number]: number} = {}

local activeEventId: string? = nil
local activeEventEndsAt = 0
local nextEventAt = 0

function WorldCycleService.IsNight(): boolean
	return isNight
end

function WorldCycleService.ApplyCurrentLighting(duration: number?)
	local props = isNight and GameConfig.Lighting.Night or GameConfig.Lighting.Day
	TweenService:Create(Lighting, TweenInfo.new(duration or 2.0), props):Play()
end

function WorldCycleService.GetDayNightState()
	return {
		IsNight = isNight,
		DayNumber = dayNumber,
		Remaining = math.max(0, phaseEndsAt - workspace:GetServerTimeNow()),
	}
end

local function buildEventPayload()
	local evDef = activeEventId and GameConfig.GlobalEvents.Events[activeEventId] or nil
	return {
		ActiveId = activeEventId,
		ActiveName = evDef and evDef.Name or nil,
		EndsAt = activeEventEndsAt,
		NextEventAt = nextEventAt,
		ServerLuck = RelicSpawnerService.GetServerLuckMultiplier(),
		DropCount = 4,
	}
end

local function broadcastDayNight()
	local re = RS.Remotes:FindFirstChild("DayNightSync") :: RemoteEvent?
	if re then
		re:FireAllClients(WorldCycleService.GetDayNightState())
	end
end

function WorldCycleService.BroadcastEventState()
	local re = RS.Remotes:FindFirstChild("GlobalEventSync") :: RemoteEvent?
	if re then
		re:FireAllClients(buildEventPayload())
	end
end

local function pushOutIfInLootZones(notify: boolean)
	local now = workspace:GetServerTimeNow()
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or root.Position.Z >= -0.2 then continue end
		local safePos = Vector3.new(math.clamp(root.Position.X, -295, 295), 3.5, 14)
		MovementAuthorityService.AllowTeleport(p, safePos)
		root.CFrame = CFrame.new(safePos)
		root.AssemblyLinearVelocity = Vector3.zero
		if notify and (now - (lastBounceWarn[p.UserId] or 0)) > 2.5 then
			lastBounceWarn[p.UserId] = now
			DataProfileService.Notify(p, "NIGHTTIME LOCKDOWN! Cannot enter steal zones - zones are restocking!", "Info", 3.5)
		end
	end
end

function WorldCycleService.SetNight(enterNight: boolean)
	local now = workspace:GetServerTimeNow()
	isNight = enterNight
	warned15s = false

	if isNight then
		phaseEndsAt = now + NIGHT_DURATION
		if lockdownWall then
			lockdownWall.CanCollide = true
			lockdownWall.Transparency = 0.42
		end
		if nightBanner then nightBanner.Enabled = true end
		WorldCycleService.ApplyCurrentLighting(1.5)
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
		if nightBanner then nightBanner.Enabled = false end
		WorldCycleService.ApplyCurrentLighting(1.5)
		DataProfileService.Broadcast(string.format("DAY #%d DAWN! All zones RESTOCKED with fresh eggs & items - GO STEAL!", dayNumber), "Success", 5.5)
	end

	broadcastDayNight()
end

local function endCurrentEvent()
	if not activeEventId then return end
	activeEventId = nil
	activeEventEndsAt = 0
	nextEventAt = workspace:GetServerTimeNow() + GameConfig.GlobalEvents.IntervalSeconds
	RelicSpawnerService.SetMeteorBoost(false, 0)
	WorldCycleService.ApplyCurrentLighting(1.5)
	WorldCycleService.BroadcastEventState()
end

function WorldCycleService.TriggerEvent(eventId: string)
	local def = GameConfig.GlobalEvents.Events[eventId]
	if not def then return end

	if activeEventId then
		activeEventId = nil
		activeEventEndsAt = 0
	end
	local now = workspace:GetServerTimeNow()
	activeEventId = eventId
	activeEventEndsAt = now + def.Duration
	nextEventAt = activeEventEndsAt + GameConfig.GlobalEvents.IntervalSeconds

	if eventId == "MeteorSecret" then
		RelicSpawnerService.SetMeteorBoost(true, def.Duration)
		local ml = GameConfig.Lighting.Meteor
		TweenService:Create(Lighting, TweenInfo.new(1.5), {
			ClockTime = ml.ClockTime,
			Ambient = ml.Ambient,
			OutdoorAmbient = ml.OutdoorAmbient,
		}):Play()
		local count, labels = RelicSpawnerService.SpawnMeteorDrops(function(pos: Vector3)
			DataProfileService.FireVFX(nil, "MeteorStrike", pos)
		end)
		DataProfileService.Broadcast(
			string.format("☄ %d METEOR EGGS LANDED in %s! Race to grab them (+Cosmic/DM scan boost for %ds)!", count, table.concat(labels, ", "), def.Duration),
			"Banner",
			6.5
		)
	else
		DataProfileService.Broadcast("GLOBAL EVENT: " .. def.Name .. " - " .. def.Description, "Banner", 6.5)
	end

	WorldCycleService.BroadcastEventState()
end

function WorldCycleService.Start()
	local world = workspace:WaitForChild("World")
	local safe = world:WaitForChild("SafeAvenue")
	lockdownWall = safe:FindFirstChild("NightLockdownWall") :: BasePart?
	nightBanner = lockdownWall and lockdownWall:FindFirstChild("NightBanner") :: BillboardGui?

	local now = workspace:GetServerTimeNow()
	isNight = false
	dayNumber = 1
	phaseEndsAt = now + DAY_DURATION
	nextEventAt = now + GameConfig.GlobalEvents.FirstEventDelay
	if lockdownWall then
		lockdownWall.CanCollide = false
		lockdownWall.Transparency = 1
	end
	if nightBanner then nightBanner.Enabled = false end

	Players.PlayerAdded:Connect(function(player)
		task.delay(1.5, function()
			if not player.Parent then return end
			local dnRe = RS.Remotes:FindFirstChild("DayNightSync") :: RemoteEvent?
			if dnRe then dnRe:FireClient(player, WorldCycleService.GetDayNightState()) end
			local evRe = RS.Remotes:FindFirstChild("GlobalEventSync") :: RemoteEvent?
			if evRe then evRe:FireClient(player, buildEventPayload()) end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastBounceWarn[player.UserId] = nil
	end)

	-- Lockdown enforcement loop while night is active
	task.spawn(function()
		while true do
			task.wait(0.25)
			if isNight then
				pushOutIfInLootZones(true)
			end
		end
	end)

	-- Unified 1Hz cycle loop (Day/Night + Global Meteor Event)
	task.spawn(function()
		while true do
			task.wait(1)
			local t = workspace:GetServerTimeNow()
			local rem = phaseEndsAt - t
			if not isNight and rem <= 15 and rem > 0 and not warned15s then
				warned15s = true
				DataProfileService.Broadcast("NIGHT FALLING IN 15s! Return to Safe Zone before Lockdown!", "Warning", 4.5)
			end
			if rem <= 0 then
				WorldCycleService.SetNight(not isNight)
			else
				broadcastDayNight()
			end

			if activeEventId and t >= activeEventEndsAt then
				endCurrentEvent()
			end
			if not activeEventId and t >= nextEventAt then
				if isNight then
					-- Defer meteor wave until daytime resumes + 5s grace
					nextEventAt = math.max(nextEventAt, phaseEndsAt + 5)
					WorldCycleService.BroadcastEventState()
				else
					WorldCycleService.TriggerEvent("MeteorSecret")
				end
			end
		end
	end)
end

return WorldCycleService
