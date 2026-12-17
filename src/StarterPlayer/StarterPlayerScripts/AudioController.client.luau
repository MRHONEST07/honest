--!strict
-- Modern Roblox Audio API Client Controller (AudioPlayer + Wire + AudioDeviceOutput)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local AudioConfig = require(RS:WaitForChild("Config"):WaitForChild("AudioConfig"))

local player = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local VFXEvent = Remotes:WaitForChild("VFXEvent") :: RemoteEvent
local FloatingCash = Remotes:WaitForChild("FloatingCash") :: RemoteEvent
local BaseTurretBeam = Remotes:WaitForChild("BaseTurretBeam") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local DayNightSync = Remotes:WaitForChild("DayNightSync") :: RemoteEvent

local existingBus = player:FindFirstChild("ClientBus")
if not existingBus then
	existingBus = Instance.new("BindableEvent")
	existingBus.Name = "ClientBus"
	existingBus.Parent = player
end
local clientBus = existingBus :: BindableEvent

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

local playersByCue: {[string]: AudioPlayer} = {}
for cueName, spec in AudioConfig.Cues do
	local existing = gameAudio:FindFirstChild(cueName)
	local ap: AudioPlayer
	if existing and existing:IsA("AudioPlayer") then
		ap = existing
	else
		ap = Instance.new("AudioPlayer")
		ap.Name = cueName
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

	local wire = ap:FindFirstChildOfClass("Wire")
	if not wire then
		wire = Instance.new("Wire")
		wire.Name = "OutWire"
		wire.Parent = ap
	end
	wire.SourceInstance = ap
	wire.TargetInstance = mainOut

	playersByCue[cueName] = ap
end

local isMuted = false
local isNight = false
local lastCashAt = 0
local lastTurretAt = 0
local lastVfxSfxAt = 0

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
	for cueName, ap in playersByCue do
		ap.Volume = getTargetVolume(cueName)
	end
end

local function playCue(cueName: string)
	if isMuted then return end
	local ap = playersByCue[cueName]
	local spec = AudioConfig.Cues[cueName]
	if not ap or not spec then return end

	if spec.PitchJitter and spec.PitchJitter > 0 then
		ap.PlaybackSpeed = spec.PlaybackSpeed + (math.random() * 2 - 1) * spec.PitchJitter
	else
		ap.PlaybackSpeed = spec.PlaybackSpeed
	end
	ap.Volume = getTargetVolume(cueName)
	ap.TimePosition = 0
	ap:Play()
end

-- Start DayBGM non-blockingly once ready
task.spawn(function()
	local bgm = playersByCue.DayBGM
	if not bgm then return end
	local deadline = os.clock() + 5.0
	while not bgm.IsReady and os.clock() < deadline do
		task.wait(0.1)
	end
	applyAllVolumes()
	if not bgm.IsPlaying then
		bgm:Play()
	end
end)

FloatingCash.OnClientEvent:Connect(function()
	local now = os.clock()
	if (now - lastCashAt) < 0.08 then return end
	lastCashAt = now
	playCue("CashCollect")
end)

VFXEvent.OnClientEvent:Connect(function(kind: string)
	local cue = AudioConfig.VFXToCue[kind]
	if cue then
		lastVfxSfxAt = os.clock()
		playCue(cue)
	end
end)

BaseTurretBeam.OnClientEvent:Connect(function()
	local now = os.clock()
	if (now - lastTurretAt) < 0.15 then return end
	lastTurretAt = now
	playCue("SwishAction")
end)

Notify.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then return end
	if (os.clock() - lastVfxSfxAt) < 0.15 then return end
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
		playCue(arg)
	elseif cmd == "ToggleMute" then
		isMuted = not isMuted
		applyAllVolumes()
		clientBus:Fire("AudioMuteChanged", isMuted)
	end
end)
