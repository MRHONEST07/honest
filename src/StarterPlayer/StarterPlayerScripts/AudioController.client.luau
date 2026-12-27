--!strict
-- Modern Roblox Audio API Client Controller (AudioPlayer + Wire + AudioDeviceOutput)

local RS = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local AudioConfig = require(RS:WaitForChild("Config"):WaitForChild("AudioConfig"))
local UIKit = require(script.Parent:WaitForChild("HUD"):WaitForChild("UIKit"))

local Remotes = RS:WaitForChild("Remotes")
local VFXEvent = Remotes:WaitForChild("VFXEvent") :: RemoteEvent
local FloatingCash = Remotes:WaitForChild("FloatingCash") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local DayNightSync = Remotes:WaitForChild("DayNightSync") :: RemoteEvent

local clientBus = UIKit.GetClientBus()

local gameAudio = SoundService:FindFirstChild("GameAudio")
if not gameAudio then
	gameAudio = Instance.new("Folder")
	gameAudio.Name = "GameAudio"
	gameAudio.Parent = SoundService
end

local mainOut = gameAudio:FindFirstChild("MainOutput") :: AudioDeviceOutput?
if not mainOut then
	mainOut = Instance.new("AudioDeviceOutput")
	mainOut.Name = "MainOutput"
	mainOut.Parent = gameAudio
end

local function ensureWire(src: Instance, target: Instance, wireName: string): Wire
	local existing = src:FindFirstChild(wireName)
	local wire: Wire
	if existing and existing:IsA("Wire") then
		wire = existing
	else
		wire = Instance.new("Wire")
		wire.Name = wireName
		wire.Parent = src
	end
	wire.SourceInstance = src
	wire.TargetInstance = target
	return wire
end

local function ensureBus(name: string): AudioFader
	local existing = gameAudio:FindFirstChild(name)
	if existing and existing:IsA("AudioFader") then
		return existing
	end
	local fader = Instance.new("AudioFader")
	fader.Name = name
	fader.Volume = 1
	fader.Parent = gameAudio
	return fader
end

-- Master limiter prevents digital clipping when peak cues overlap on mobile speakers
local masterTarget: Instance = mainOut
local okComp, compOrErr = pcall(function()
	local existing = gameAudio:FindFirstChild("MasterLimiter")
	local comp: AudioCompressor
	if existing and existing:IsA("AudioCompressor") then
		comp = existing
	else
		comp = Instance.new("AudioCompressor")
		comp.Name = "MasterLimiter"
		comp.Parent = gameAudio
	end
	comp.Threshold = -3
	comp.Ratio = 20
	comp.Attack = 0.002
	comp.Release = 0.08
	comp.MakeupGain = 0
	ensureWire(comp, mainOut, "OutWire")
	return comp
end)
if okComp and compOrErr then
	masterTarget = compOrErr :: Instance
end

local musicBus = ensureBus("MusicBus")
local sfxBus = ensureBus("SFXBus")
ensureWire(musicBus, masterTarget, "OutWire")
ensureWire(sfxBus, masterTarget, "OutWire")

local SFX_POOL_SIZE = 3

local voicePools: {[string]: {AudioPlayer}} = {}
local nextVoiceIdx: {[string]: number} = {}

local function getOrCreateVoice(cueName: string, spec: AudioConfig.AudioCueSpec, voiceIdx: number, targetBus: Instance): AudioPlayer
	local instName = (voiceIdx == 1) and cueName or string.format("%s_%d", cueName, voiceIdx)
	local existing = gameAudio:FindFirstChild(instName)
	local ap: AudioPlayer
	if existing and existing:IsA("AudioPlayer") then
		ap = existing
	else
		ap = Instance.new("AudioPlayer")
		ap.Name = instName
		ap.Parent = gameAudio
	end
	ap.AutoLoad = true
	ap.AutoPlay = false
	ap.Looping = spec.Looping
	ap.Volume = spec.Volume
	ap.PlaybackSpeed = spec.PlaybackSpeed
	if ap.Asset ~= spec.Asset then
		ap.Asset = spec.Asset
	end
	ensureWire(ap, targetBus, "OutWire")
	return ap
end

for cueName, spec in AudioConfig.Cues do
	local poolSize = if spec.Looping then 1 else SFX_POOL_SIZE
	local targetBus: Instance = spec.Looping and musicBus or sfxBus
	local pool: {AudioPlayer} = table.create(poolSize)
	for i = 1, poolSize do
		pool[i] = getOrCreateVoice(cueName, spec, i, targetBus)
	end
	voicePools[cueName] = pool
	nextVoiceIdx[cueName] = 1
end

local isMuted = false
local isNight = false
local lastVfxSfxAt = 0
local lastPlayedAt: {[string]: number} = {}

local function getTargetVolume(cueName: string): number
	if isMuted then
		return 0
	end
	local spec = AudioConfig.Cues[cueName]
	if not spec then
		return 0
	end
	if cueName == "DayBGM" and isNight then
		return spec.Volume * 0.55
	end
	return spec.Volume
end

local function applyAllVolumes()
	musicBus.Volume = isMuted and 0 or 1
	sfxBus.Volume = isMuted and 0 or 1
	for cueName, pool in voicePools do
		local vol = getTargetVolume(cueName)
		for _, ap in pool do
			ap.Volume = vol
		end
	end
end

local function pickVoice(cueName: string, pool: {AudioPlayer}): AudioPlayer?
	-- Prefer an idle ready voice so active tails are never hard-cut
	for _, ap in pool do
		if ap.IsReady and not ap.IsPlaying then
			return ap
		end
	end
	-- Fallback: round-robin among ready voices
	local startIdx = nextVoiceIdx[cueName] or 1
	for offset = 0, #pool - 1 do
		local idx = ((startIdx - 1 + offset) % #pool) + 1
		local candidate = pool[idx]
		if candidate.IsReady then
			nextVoiceIdx[cueName] = (idx % #pool) + 1
			return candidate
		end
	end
	return nil
end

local function playCue(cueName: string)
	if isMuted then return end
	local pool = voicePools[cueName]
	local spec = AudioConfig.Cues[cueName]
	if not pool or not spec then return end

	if not spec.Looping and spec.Cooldown and spec.Cooldown > 0 then
		local now = os.clock()
		local last = lastPlayedAt[cueName]
		if last and (now - last) < spec.Cooldown then
			return
		end
	end

	local ap = pickVoice(cueName, pool)
	if not ap then return end

	if not spec.Looping and spec.Cooldown and spec.Cooldown > 0 then
		lastPlayedAt[cueName] = os.clock()
	end

	if spec.PitchJitter and spec.PitchJitter > 0 then
		ap.PlaybackSpeed = spec.PlaybackSpeed + (math.random() * 2 - 1) * spec.PitchJitter
	else
		ap.PlaybackSpeed = spec.PlaybackSpeed
	end
	ap.Volume = getTargetVolume(cueName)
	ap.TimePosition = 0
	ap:Play()
end

-- Start DayBGM non-blockingly as soon as the asset finishes loading
do
	local bgmPool = voicePools.DayBGM
	local bgm = bgmPool and bgmPool[1]
	if bgm then
		local function tryStartBgm()
			if not bgm.Parent or not bgm.IsReady then return end
			applyAllVolumes()
			if not bgm.IsPlaying then
				bgm:Play()
			end
		end
		if bgm.IsReady then
			task.defer(tryStartBgm)
		else
			bgm:GetPropertyChangedSignal("IsReady"):Connect(tryStartBgm)
		end
	end
end

FloatingCash.OnClientEvent:Connect(function()
	playCue("CashCollect")
end)

VFXEvent.OnClientEvent:Connect(function(kind: any)
	if typeof(kind) ~= "string" then return end
	local cue = AudioConfig.VFXToCue[kind]
	if cue then
		lastVfxSfxAt = os.clock()
		playCue(cue)
	end
end)

Notify.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then return end
	if (os.clock() - lastVfxSfxAt) < 0.25 then return end
	if payload.Kind == "Secret" or payload.Kind == "Banner" then
		playCue("RewardChime")
	elseif payload.Kind == "Warning" then
		playCue("ImpactHit")
	end
end)

DayNightSync.OnClientEvent:Connect(function(dn: any)
	if typeof(dn) ~= "table" then return end
	isNight = dn.IsNight == true
	applyAllVolumes()
end)

clientBus.Event:Connect(function(cmd: string, arg: any)
	if cmd == "PlaySFX" and typeof(arg) == "string" then
		if arg ~= "UIClick" and arg ~= "CashCollect" then
			lastVfxSfxAt = os.clock()
		end
		playCue(arg)
	elseif cmd == "ToggleMute" then
		isMuted = not isMuted
		applyAllVolumes()
		clientBus:Fire("AudioMuteChanged", isMuted)
	end
end)
