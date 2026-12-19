--!strict
-- 10-Minute Server Global Meteor Event: Zone 6 Singularity Vault Mythic/Secret Drops + Server-Wide Cosmic/DarkMatter Scan Boost
-- Event-driven state sync (broadcasts on transition/join only - zero 1Hz server spam!)

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local DayNightService = require(script.Parent.DayNightService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)

local GlobalEventService = {}

local activeEventId: string? = nil
local activeEventEndsAt = 0
local nextEventAt = 0

local function buildEventPayload()
	local evDef = activeEventId and GameConfig.GlobalEvents.Events[activeEventId] or nil
	return {
		ActiveId = activeEventId,
		ActiveName = evDef and evDef.Name or nil,
		EndsAt = activeEventEndsAt,
		NextEventAt = nextEventAt,
		ServerLuck = RelicSpawnerService.GetServerLuckMultiplier(),
	}
end

function GlobalEventService.BroadcastState()
	local re = RS.Remotes:FindFirstChild("GlobalEventSync") :: RemoteEvent?
	if re then
		re:FireAllClients(buildEventPayload())
	end
end

local function endCurrentEvent()
	if not activeEventId then return end
	activeEventId = nil
	activeEventEndsAt = 0
	RelicSpawnerService.SetMeteorBoost(false, 0)
	DayNightService.ApplyCurrentLighting(1.5)
	GlobalEventService.BroadcastState()
end

function GlobalEventService.TriggerEvent(eventId: string, triggeredBy: string?)
	local def = GameConfig.GlobalEvents.Events[eventId]
	if not def then return end

	endCurrentEvent()
	local now = workspace:GetServerTimeNow()
	activeEventId = eventId
	activeEventEndsAt = now + def.Duration

	local prefix = triggeredBy and (triggeredBy .. " SUMMONED: ") or "GLOBAL EVENT: "
	DataProfileService.Broadcast(prefix .. def.Name .. " - " .. def.Description, "Banner", 6.5)

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if eventId == "MeteorSecret" then
		RelicSpawnerService.SetMeteorBoost(true, def.Duration)
		Lighting.ClockTime = 16.5
		Lighting.Ambient = Color3.fromRGB(165, 140, 195)
		Lighting.OutdoorAmbient = Color3.fromRGB(190, 160, 220)
		if vfx then vfx:FireAllClients("MeteorStrike", Vector3.new(0, 26, -3120)) end
		task.delay(1.8, function()
			RelicSpawnerService.SpawnMeteorDrops()
		end)
	end

	GlobalEventService.BroadcastState()
end

function GlobalEventService.Start()
	nextEventAt = workspace:GetServerTimeNow() + GameConfig.GlobalEvents.FirstEventDelay

	Players.PlayerAdded:Connect(function(player)
		task.delay(1.5, function()
			local re = RS.Remotes:FindFirstChild("GlobalEventSync") :: RemoteEvent?
			if re and player.Parent then
				re:FireClient(player, buildEventPayload())
			end
		end)
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			local now = workspace:GetServerTimeNow()
			if activeEventId and now >= activeEventEndsAt then
				endCurrentEvent()
			end
			if not activeEventId and now >= nextEventAt then
				nextEventAt = now + GameConfig.GlobalEvents.IntervalSeconds
				GlobalEventService.TriggerEvent("MeteorSecret")
			end
		end
	end)
end

return GlobalEventService
