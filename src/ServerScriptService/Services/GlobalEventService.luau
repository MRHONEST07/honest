--!strict
-- 10-Minute Server Global Events: Meteor Secret Drop, Black Market 2x Frenzy, Neon Blackout + MessagingService Sync

local MessagingService = game:GetService("MessagingService")
local Lighting = game:GetService("Lighting")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local BlackMarketService = require(script.Parent.BlackMarketService)
local ShieldAndRaidService = require(script.Parent.ShieldAndRaidService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)

local GlobalEventService = {}

local EVENT_CYCLE = {"MeteorSecret", "MarketFrenzy", "NeonBlackout"}
local cycleIndex = 0
local activeEventId: string? = nil
local activeEventEndsAt = 0
local nextEventAt = 0

local DEFAULT_AMBIENT = Color3.fromRGB(145, 162, 188)
local DEFAULT_OUTDOOR = Color3.fromRGB(165, 185, 215)
local DEFAULT_CLOCK = 14.0

local function broadcastEventState()
	local re = RS.Remotes:FindFirstChild("GlobalEventSync") :: RemoteEvent?
	if not re then return end
	local now = workspace:GetServerTimeNow()
	local evDef = activeEventId and GameConfig.GlobalEvents.Events[activeEventId] or nil
	re:FireAllClients({
		ActiveId = activeEventId,
		ActiveName = evDef and evDef.Name or nil,
		ActiveRemaining = activeEventId and math.max(0, activeEventEndsAt - now) or 0,
		NextIn = math.max(0, nextEventAt - now),
		ServerLuck = RelicSpawnerService.GetServerLuckMultiplier(),
	})
end

local function restoreNormalLighting()
	Lighting.ClockTime = DEFAULT_CLOCK
	Lighting.Ambient = DEFAULT_AMBIENT
	Lighting.OutdoorAmbient = DEFAULT_OUTDOOR
end

local function endCurrentEvent()
	if not activeEventId then return end
	local ended = activeEventId
	activeEventId = nil
	activeEventEndsAt = 0

	if ended == "MarketFrenzy" then
		BlackMarketService.SetFrenzy2x(false)
	elseif ended == "NeonBlackout" then
		MovementAuthorityService.SetBlackoutAura(false)
	end
	restoreNormalLighting()
	broadcastEventState()
end

function GlobalEventService.TriggerEvent(eventId: string, triggeredBy: string?)
	local def = GameConfig.GlobalEvents.Events[eventId]
	if not def then return end

	endCurrentEvent()
	local now = workspace:GetServerTimeNow()
	activeEventId = eventId
	activeEventEndsAt = now + def.Duration

	local prefix = triggeredBy and (triggeredBy .. " SUMMONED: ") or "GLOBAL EVENT: "
	DataProfileService.Broadcast(prefix .. def.Name .. " — " .. def.Description, "Banner", 6.5)

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?

	if eventId == "MeteorSecret" then
		Lighting.ClockTime = 16.5
		Lighting.Ambient = Color3.fromRGB(165, 140, 195)
		Lighting.OutdoorAmbient = Color3.fromRGB(190, 160, 220)
		if vfx then vfx:FireAllClients("MeteorStrike", Vector3.new(0, -10, -1070)) end
		task.delay(1.8, function()
			RelicSpawnerService.SpawnMeteorDrops()
		end)
	elseif eventId == "MarketFrenzy" then
		Lighting.Ambient = Color3.fromRGB(178, 168, 138)
		BlackMarketService.SetFrenzy2x(true)
	elseif eventId == "NeonBlackout" then
		Lighting.ClockTime = 17.2
		Lighting.Ambient = Color3.fromRGB(185, 132, 142)
		Lighting.OutdoorAmbient = Color3.fromRGB(205, 148, 158)
		ShieldAndRaidService.ApplyBlackoutShieldCut()
		MovementAuthorityService.SetBlackoutAura(true)
	end

	broadcastEventState()
end

function GlobalEventService.Start()
	nextEventAt = workspace:GetServerTimeNow() + GameConfig.GlobalEvents.FirstEventDelay

	-- Cross-server MessagingService subscription (active on published places)
	if game.PlaceId > 0 then
		task.spawn(function()
			pcall(function()
				MessagingService:SubscribeAsync("AbyssGlobalEvents_v1", function(msg)
					if typeof(msg.Data) == "table" and msg.Data.Notice then
						DataProfileService.Broadcast("[GLOBAL] " .. tostring(msg.Data.Notice), "Secret", 6)
					end
				end)
			end)
		end)
	end

	task.spawn(function()
		while true do
			task.wait(1)
			local now = workspace:GetServerTimeNow()
			if activeEventId and now >= activeEventEndsAt then
				endCurrentEvent()
			end
			if not activeEventId and now >= nextEventAt then
				cycleIndex = (cycleIndex % #EVENT_CYCLE) + 1
				nextEventAt = now + GameConfig.GlobalEvents.IntervalSeconds
				GlobalEventService.TriggerEvent(EVENT_CYCLE[cycleIndex])
			end
			broadcastEventState()
		end
	end)
end

return GlobalEventService
