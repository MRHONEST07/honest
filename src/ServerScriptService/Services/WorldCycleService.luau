--!strict
-- Unified Tsunami Wave Director + Pure Day/Night Lighting Ambiance Cycle
-- Event-driven sync (broadcasts on transition/join only).

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local FormatUtil = require(RS.Shared.FormatUtil)
local DataProfileService = require(script.Parent.DataProfileService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)

local WorldCycleService = {}

local DAY_DURATION = GameConfig.DayDuration or 180
local NIGHT_DURATION = GameConfig.NightDuration or 90
local SMUGGLER_INTERVAL = GameConfig.SmugglerEvent.IntervalSeconds
local SMUGGLER_WARNING = GameConfig.SmugglerEvent.WarningSeconds
local SMUGGLER_DURATION = GameConfig.SmugglerEvent.DurationSeconds

local isNight = false
local dayNumber = 1
local phaseEndsAt = 0

-- 6-minute Smuggler Overload / Harbor Barge periodic event state
local smugglerCycleId = 0
local smugglerPhase = "Idle" -- "Idle" | "Warning" | "Active" | "Disabled"
local smugglerNextStartAt = 0
local smugglerEndsAt = 0
local smugglerManifest: {string} = {}

-- Server-wide deterministic Global 2x Cash boost state (DevProduct)
local globalCashMult = 1.0
local globalCashEndsAt = 0
local globalCashSponsor = ""

-- v2.0 Tsunami-Dealer Director state (pure-math wave schedule; no server 3D wave)
local waveId = 0
local wavePhase = "Idle" -- "Idle" | "Telegraph" | "Active"
local waveType = "Aqua"
local nextWaveType = "Aqua"
local waveSpeed = TsunamiConfig.Tiers.Aqua.Speed
local waveStartTime = 0
local waveTelegraphStartTime = 0
local waveEndTime = 0
local nextWaveAt = 0
local wavesSinceGold = 0
local nextGoldThreshold = TsunamiConfig.Track.GoldWaveMinGap
local upcomingWaveNumber = 1

local function pickWaveType(num: number): string
	if num == 1 then
		wavesSinceGold = 1
		return "Aqua"
	elseif num == 2 then
		wavesSinceGold = 2
		return "Void"
	elseif num == 3 then
		wavesSinceGold = 3
		return "Aqua"
	elseif num == 4 then
		wavesSinceGold = 4
		return "Void"
	elseif num == 5 then
		wavesSinceGold = 0
		nextGoldThreshold = math.random(TsunamiConfig.Track.GoldWaveMinGap, TsunamiConfig.Track.GoldWaveMaxGap)
		return "Gold"
	end
	wavesSinceGold += 1
	if wavesSinceGold >= nextGoldThreshold then
		wavesSinceGold = 0
		nextGoldThreshold = math.random(TsunamiConfig.Track.GoldWaveMinGap, TsunamiConfig.Track.GoldWaveMaxGap)
		return "Gold"
	end
	return (math.random() < 0.55) and "Aqua" or "Void"
end

export type DomeRuntimeState = {
	Id: string,
	State: string, -- "SAFE" | "CONTESTED" | "OVERLOAD" | "DISABLED"
	Count: number,
	MaxSafe: number,
	OverloadRatio: number,
	OverloadRemaining: number,
	DisabledRemaining: number,
	DisabledUntil: number,
}

local domeStatesById: {[string]: DomeRuntimeState} = {}
for _, s in TsunamiConfig.Shelters do
	domeStatesById[s.Id] = {
		Id = s.Id,
		State = "SAFE",
		Count = 0,
		MaxSafe = TsunamiConfig.Tiers.Aqua.MaxSafe,
		OverloadRatio = 0,
		OverloadRemaining = 0,
		DisabledRemaining = 0,
		DisabledUntil = 0,
	}
end

function WorldCycleService.SetDomeStateSnapshot(id: string, state: string, count: number, maxSafe: number, overloadRatio: number, overloadRemaining: number, disabledRemaining: number, disabledUntil: number)
	local rec = domeStatesById[id]
	if not rec then return end
	rec.State = state
	rec.Count = count
	rec.MaxSafe = maxSafe
	rec.OverloadRatio = overloadRatio
	rec.OverloadRemaining = overloadRemaining
	rec.DisabledRemaining = disabledRemaining
	rec.DisabledUntil = disabledUntil
end

function WorldCycleService.GetDomeStates(): {[string]: DomeRuntimeState}
	return domeStatesById
end

function WorldCycleService.IsShelterDisabled(shelterId: string): boolean
	local rec = domeStatesById[shelterId]
	return rec ~= nil and workspace:GetServerTimeNow() < rec.DisabledUntil
end

function WorldCycleService.IsPositionShielded(pos: Vector3): boolean
	local s = TsunamiConfig.FindContainingShelter(pos)
	if not s then return false end
	return not WorldCycleService.IsShelterDisabled(s.Id)
end

function WorldCycleService.BroadcastShelterStates()
	local re = RS.Remotes:FindFirstChild("ShelterStateSync") :: RemoteEvent?
	if re then
		re:FireAllClients(domeStatesById)
	end
end

function WorldCycleService.GetTsunamiState()
	local track = TsunamiConfig.Track
	local maxSafe, overloadGrace = TsunamiConfig.GetWaveMaxSafe(waveType)
	local nextMaxSafe = TsunamiConfig.GetWaveMaxSafe(nextWaveType)
	return {
		WaveId = waveId,
		Phase = wavePhase,
		WaveType = waveType,
		NextWaveType = nextWaveType,
		Speed = waveSpeed,
		MaxSafe = maxSafe,
		OverloadGrace = overloadGrace,
		NextMaxSafe = nextMaxSafe,
		StartTime = waveStartTime,
		TelegraphStartTime = waveTelegraphStartTime,
		EndTime = waveEndTime,
		NextWaveAt = nextWaveAt,
		StartZ = track.StartZ,
		EndZ = track.EndZ,
		DissipateTailZ = track.DissipateTailZ,
		CenterX = track.CenterX,
		HalfWidth = track.HalfWidth,
	}
end

function WorldCycleService.BroadcastTsunamiState()
	local re = RS.Remotes:FindFirstChild("TsunamiSync") :: RemoteEvent?
	if re then
		re:FireAllClients(WorldCycleService.GetTsunamiState())
	end
end

local function beginTelegraph(chosenTier: string)
	local tier = TsunamiConfig.Tiers[chosenTier] or TsunamiConfig.Tiers.Aqua
	local now = workspace:GetServerTimeNow()
	local track = TsunamiConfig.Track
	local _, halfBack = TsunamiConfig.GetWaveHalfExtents(tier.Id)
	waveId += 1
	wavePhase = "Telegraph"
	waveType = tier.Id
	waveSpeed = tier.Speed
	waveTelegraphStartTime = now
	waveStartTime = now + track.TelegraphSeconds
	waveEndTime = waveStartTime + ((track.EndZ + halfBack - track.StartZ) / tier.Speed)
	nextWaveAt = waveStartTime
	WorldCycleService.BroadcastTsunamiState()

	if tier.Id == "Gold" then
		DataProfileService.Broadcast("OVERDRIVE SCAN (102/s) IN 5s! HIGH-TIER CONTRABAND + 60s SCAN BOOST!", "Secret", 4.5)
	elseif tier.Id == "Void" then
		DataProfileService.Broadcast("BLACKOUT PURGE (74/s) IN 5s! ENTER SIGNAL SHIELD!", "Warning", 3.5)
	else
		DataProfileService.Broadcast("EMP SWEEP (48/s) IN 5s! CONTRABAND DROPPING!", "Info", 3.5)
	end
end

function WorldCycleService.ForceTriggerTsunami(tier: string): boolean
	if not TsunamiConfig.Tiers[tier] then
		return false
	end
	upcomingWaveNumber = math.max(upcomingWaveNumber + 1, 6)
	beginTelegraph(tier)
	return true
end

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
		PhaseEndsAt = phaseEndsAt,
		Remaining = math.max(0, phaseEndsAt - workspace:GetServerTimeNow()),
	}
end

function WorldCycleService.IsPrivateServer(): boolean
	return game.PrivateServerId ~= ""
end

function WorldCycleService.ActivateGlobalDoubleCash(sponsorName: string, durationSec: number?): number
	local now = workspace:GetServerTimeNow()
	local addSec = durationSec or GameConfig.GlobalDoubleCashDuration
	globalCashEndsAt = math.max(now, globalCashEndsAt) + addSec
	globalCashMult = 2.0
	globalCashSponsor = sponsorName
	WorldCycleService.BroadcastEventState()
	return math.max(0, globalCashEndsAt - now)
end

function WorldCycleService.GetGlobalCashMultiplier(): number
	if workspace:GetServerTimeNow() < globalCashEndsAt then
		return globalCashMult
	end
	return 1.0
end

function WorldCycleService.GetGlobalCashEndsAt(): number
	return globalCashEndsAt
end

function WorldCycleService.GetGlobalCashSponsor(): string
	return (workspace:GetServerTimeNow() < globalCashEndsAt) and globalCashSponsor or ""
end

function WorldCycleService.IsSmugglerOverloadActive(): boolean
	if WorldCycleService.IsPrivateServer() then
		return false
	end
	return smugglerPhase == "Active" and workspace:GetServerTimeNow() < smugglerEndsAt
end

function WorldCycleService.GetSmugglerIncomeMultiplier(): number
	if WorldCycleService.IsSmugglerOverloadActive() then
		return GameConfig.SmugglerEvent.IncomeMultiplier
	end
	return 1.0
end

function WorldCycleService.GetSmugglerMarketMultiplier(): number
	if WorldCycleService.IsSmugglerOverloadActive() then
		return GameConfig.SmugglerEvent.MarketSellMultiplier
	end
	return 1.0
end

function WorldCycleService.GetSmugglerLuckMultiplier(): number
	if WorldCycleService.IsSmugglerOverloadActive() then
		return GameConfig.SmugglerEvent.LuckMultiplier
	end
	return 1.0
end

function WorldCycleService.GetSmugglerEventState()
	if WorldCycleService.IsPrivateServer() then
		return {
			Phase = "Disabled",
			CycleId = 0,
			NextStartAt = 0,
			EndsAt = 0,
			WarningSeconds = SMUGGLER_WARNING,
			DurationSeconds = SMUGGLER_DURATION,
			IncomeMult = 1.0,
			MarketMult = 1.0,
			LuckMult = 1.0,
			Manifest = {},
			DisabledPrivateServer = true,
		}
	end
	return {
		Phase = smugglerPhase,
		CycleId = smugglerCycleId,
		NextStartAt = smugglerNextStartAt,
		EndsAt = smugglerEndsAt,
		WarningSeconds = SMUGGLER_WARNING,
		DurationSeconds = SMUGGLER_DURATION,
		IncomeMult = GameConfig.SmugglerEvent.IncomeMultiplier,
		MarketMult = GameConfig.SmugglerEvent.MarketSellMultiplier,
		LuckMult = GameConfig.SmugglerEvent.LuckMultiplier,
		Manifest = smugglerManifest,
		DisabledPrivateServer = false,
	}
end

function WorldCycleService.CanSummonSmuggler(): (boolean, string?)
	if WorldCycleService.IsPrivateServer() then
		return false, "Smuggler Overload is disabled in Private Servers for balance! Join a Public Server to summon."
	end
	if smugglerPhase ~= "Idle" then
		return false, "Smuggler Overload is already incoming or active! Wait for it to finish before summoning."
	end
	return true, nil
end

function WorldCycleService.SummonSmugglerEventNow(sponsorName: string, allowExtendOnRace: boolean?): (boolean, boolean)
	if WorldCycleService.IsPrivateServer() then
		return false, false
	end
	local t = workspace:GetServerTimeNow()
	if smugglerPhase == "Active" then
		if not allowExtendOnRace then
			return false, false
		end
		smugglerEndsAt = math.max(t, smugglerEndsAt) + SMUGGLER_DURATION
		local remDur = math.max(SMUGGLER_DURATION, smugglerEndsAt - t)
		RelicSpawnerService.SetSmugglerBoost(true, remDur)
		RelicSpawnerService.ClearSmugglerDrops()
		smugglerManifest = RelicSpawnerService.SpawnSmugglerCargoDrops(remDur)
		DataProfileService.Broadcast(
			string.format("★ SMUGGLER OVERLOAD EXTENDED BY %s! (+%s · Fresh Guaranteed High-Tier Cargo!)", sponsorName, FormatUtil.Time(SMUGGLER_DURATION)),
			"Secret",
			6.5
		)
		DataProfileService.FireVFX(nil, "SmugglerArrival", smugglerManifest)
		WorldCycleService.BroadcastEventState()
		return true, true
	elseif smugglerPhase == "Warning" and not allowExtendOnRace then
		return false, false
	end

	smugglerCycleId += 1
	smugglerPhase = "Active"
	smugglerEndsAt = t + SMUGGLER_DURATION
	RelicSpawnerService.SetSmugglerBoost(true, SMUGGLER_DURATION)
	smugglerManifest = RelicSpawnerService.SpawnSmugglerCargoDrops(SMUGGLER_DURATION)
	DataProfileService.Broadcast(
		string.format("★ SMUGGLER BARGE SUMMONED BY %s! (%s) %.1fx Cash · %.1fx Sell · %d Guaranteed Cargo!", sponsorName, FormatUtil.Time(SMUGGLER_DURATION), GameConfig.SmugglerEvent.IncomeMultiplier, GameConfig.SmugglerEvent.MarketSellMultiplier, #smugglerManifest),
		"Secret",
		6.5
	)
	DataProfileService.FireVFX(nil, "SmugglerArrival", smugglerManifest)
	WorldCycleService.BroadcastEventState()
	return true, false
end

function WorldCycleService.ForceTriggerSmugglerEvent(warningSec: number?)
	if WorldCycleService.IsPrivateServer() then
		return
	end
	local now = workspace:GetServerTimeNow()
	local delaySec = math.clamp(warningSec or 5, 1, SMUGGLER_WARNING)
	smugglerPhase = "Idle"
	smugglerEndsAt = 0
	smugglerManifest = {}
	RelicSpawnerService.SetSmugglerBoost(false)
	RelicSpawnerService.ClearSmugglerDrops()
	smugglerNextStartAt = now + delaySec
	WorldCycleService.BroadcastEventState()
end

local function buildEventPayload()
	return {
		ServerLuck = RelicSpawnerService.GetServerLuckMultiplier(),
		GoldBoostEndsAt = RelicSpawnerService.GetMeteorBoostEndsAt(),
		GlobalCashMult = WorldCycleService.GetGlobalCashMultiplier(),
		GlobalCashEndsAt = WorldCycleService.GetGlobalCashEndsAt(),
		GlobalCashSponsor = WorldCycleService.GetGlobalCashSponsor(),
		Smuggler = WorldCycleService.GetSmugglerEventState(),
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

function WorldCycleService.SetNight(enterNight: boolean)
	local now = workspace:GetServerTimeNow()
	isNight = enterNight

	if isNight then
		phaseEndsAt = now + NIGHT_DURATION
		WorldCycleService.ApplyCurrentLighting(4.0)
		DataProfileService.Broadcast("NEON NIGHTFALL — Enjoy the glowing skyline!", "Info", 3.0)
	else
		dayNumber += 1
		phaseEndsAt = now + DAY_DURATION
		WorldCycleService.ApplyCurrentLighting(4.0)
		DataProfileService.Broadcast(string.format("DAY #%d DAWN — Sunny Neon skies!", dayNumber), "Info", 3.0)
	end

	broadcastDayNight()
end

function WorldCycleService.Start()
	local now = workspace:GetServerTimeNow()
	isNight = false
	dayNumber = 1
	phaseEndsAt = now + DAY_DURATION
	WorldCycleService.ApplyCurrentLighting(0.5)

	-- Initialize 6-minute Smuggler Overload / Harbor Barge periodic event schedule (disabled on Private Servers)
	smugglerCycleId = 0
	smugglerEndsAt = 0
	smugglerManifest = {}
	if WorldCycleService.IsPrivateServer() then
		smugglerPhase = "Disabled"
		smugglerNextStartAt = 0
		RelicSpawnerService.SetSmugglerBoost(false)
		RelicSpawnerService.ClearSmugglerDrops()
	else
		smugglerPhase = "Idle"
		smugglerNextStartAt = now + SMUGGLER_INTERVAL
	end

	-- Wire single source of truth for Smuggler luck into RelicSpawnerService (zero circular require!)
	RelicSpawnerService.SetSmugglerLuckProvider(WorldCycleService.GetSmugglerLuckMultiplier)

	-- Initialize formal 1600-stud Tsunami Wave Director schedule
	waveId = 0
	wavePhase = "Idle"
	upcomingWaveNumber = 1
	nextWaveType = pickWaveType(upcomingWaveNumber)
	waveType = nextWaveType
	waveSpeed = TsunamiConfig.Tiers[waveType].Speed
	nextWaveAt = now + TsunamiConfig.Track.FirstWaveDelay

	Players.PlayerAdded:Connect(function(player)
		task.delay(1.5, function()
			if not player.Parent then return end
			local dnRe = RS.Remotes:FindFirstChild("DayNightSync") :: RemoteEvent?
			if dnRe then dnRe:FireClient(player, WorldCycleService.GetDayNightState()) end
			local evRe = RS.Remotes:FindFirstChild("GlobalEventSync") :: RemoteEvent?
			if evRe then evRe:FireClient(player, buildEventPayload()) end
			local tsRe = RS.Remotes:FindFirstChild("TsunamiSync") :: RemoteEvent?
			if tsRe then tsRe:FireClient(player, WorldCycleService.GetTsunamiState()) end
			local shRe = RS.Remotes:FindFirstChild("ShelterStateSync") :: RemoteEvent?
			if shRe then shRe:FireClient(player, domeStatesById) end
		end)
	end)

	-- Lightweight 10Hz Tsunami Wave Director loop (transitions Telegraph -> Active -> Idle on server time)
	task.spawn(function()
		while true do
			task.wait(0.1)
			local t = workspace:GetServerTimeNow()
			if wavePhase == "Idle" then
				if t >= nextWaveAt then
					local tierToLaunch = nextWaveType
					upcomingWaveNumber += 1
					nextWaveType = pickWaveType(upcomingWaveNumber)
					beginTelegraph(tierToLaunch)
				end
			elseif wavePhase == "Telegraph" then
				if t >= waveStartTime then
					wavePhase = "Active"
					WorldCycleService.BroadcastTsunamiState()
					if waveType == "Gold" then
						RelicSpawnerService.SetMeteorBoost(true, TsunamiConfig.Track.GoldScanBoostSeconds)
						WorldCycleService.BroadcastEventState()
					end
				end
			elseif wavePhase == "Active" then
				if t >= waveEndTime + 0.8 then
					wavePhase = "Idle"
					nextWaveAt = t + math.random(TsunamiConfig.Track.CadenceMin, TsunamiConfig.Track.CadenceMax)
					WorldCycleService.BroadcastTsunamiState()
				end
			end
		end
	end)

	-- Pure Day/Night lighting ambiance loop + 6-minute Smuggler Overload director (1Hz; 0 extra lights/particles)
	task.spawn(function()
		while true do
			task.wait(1)
			local t = workspace:GetServerTimeNow()
			if phaseEndsAt - t <= 0 then
				WorldCycleService.SetNight(not isNight)
			end

			if globalCashMult > 1.0 and t >= globalCashEndsAt then
				globalCashMult = 1.0
				globalCashSponsor = ""
				WorldCycleService.BroadcastEventState()
			end

			if not WorldCycleService.IsPrivateServer() then
				if smugglerPhase == "Idle" then
					if t >= smugglerNextStartAt - SMUGGLER_WARNING then
						smugglerPhase = "Warning"
						local warnSec = math.max(1, math.ceil(smugglerNextStartAt - t))
						DataProfileService.Broadcast(
							string.format("SMUGGLER BARGE IN %ds! Guaranteed high-tier relics + %.1fx Cash / %.1fx Sell!", warnSec, GameConfig.SmugglerEvent.IncomeMultiplier, GameConfig.SmugglerEvent.MarketSellMultiplier),
							"Banner",
							5.0
						)
						DataProfileService.FireVFX(nil, "SmugglerWarning", warnSec)
						WorldCycleService.BroadcastEventState()
					end
				elseif smugglerPhase == "Warning" then
					if t >= smugglerNextStartAt then
						smugglerCycleId += 1
						smugglerPhase = "Active"
						smugglerEndsAt = t + SMUGGLER_DURATION
						RelicSpawnerService.SetSmugglerBoost(true, SMUGGLER_DURATION)
						smugglerManifest = RelicSpawnerService.SpawnSmugglerCargoDrops(SMUGGLER_DURATION)
						DataProfileService.Broadcast(
							string.format("★ SMUGGLER OVERLOAD (%s)! %.1fx Income · %.1fx Sell · %d Guaranteed High-Tier Cargo Dropped!", FormatUtil.Time(SMUGGLER_DURATION), GameConfig.SmugglerEvent.IncomeMultiplier, GameConfig.SmugglerEvent.MarketSellMultiplier, #smugglerManifest),
							"Secret",
							6.0
						)
						DataProfileService.FireVFX(nil, "SmugglerArrival", smugglerManifest)
						WorldCycleService.BroadcastEventState()
					end
				elseif smugglerPhase == "Active" then
					if t >= smugglerEndsAt then
						smugglerPhase = "Idle"
						smugglerNextStartAt = math.max(t + (SMUGGLER_INTERVAL - SMUGGLER_DURATION), smugglerNextStartAt + SMUGGLER_INTERVAL)
						smugglerEndsAt = 0
						smugglerManifest = {}
						RelicSpawnerService.SetSmugglerBoost(false)
						RelicSpawnerService.ClearSmugglerDrops()
						DataProfileService.Broadcast("SMUGGLER BARGE DEPARTED — Next overload in " .. FormatUtil.Time(smugglerNextStartAt - t) .. "!", "Info", 4.0)
						WorldCycleService.BroadcastEventState()
					end
				end
			end
		end
	end)
end

return WorldCycleService
