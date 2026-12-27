--!strict
-- Main Authoritative Server Bootstrap for ABYSS STEAL: NEON BLACK MARKET

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

Players.CharacterAutoLoads = false

-- Self-bootstrap ReplicatedStorage.Remotes so the place boots cleanly from git/Rojo alone
local function ensureRemotes()
	local remotes = RS:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = RS
	end
	local eventNames = {
		"StateSync", "Notify", "VFXEvent", "FloatingCash", "OnboardingSync",
		"MarketSync", "GlobalEventSync", "SaveLootPrompt", "UseGadget",
		"ActionRequest", "ShopAction", "DayNightSync", "TsunamiSync", "BountySync", "ShelterStateSync",
	}
	for _, name in eventNames do
		if not remotes:FindFirstChild(name) then
			local re = Instance.new("RemoteEvent")
			re.Name = name
			re.Parent = remotes
		end
	end
	for _, name in {"GetInitialState", "GetMarketSnapshot"} do
		if not remotes:FindFirstChild(name) then
			local rf = Instance.new("RemoteFunction")
			rf.Name = name
			rf.Parent = remotes
		end
	end
end
ensureRemotes()

-- Paint clean cartoon outfit colors on default local character so it looks great immediately with 0 CDN calls!
local function applyInstantCartoonColors(char: Model)
	local bc = char:FindFirstChildOfClass("BodyColors")
	if not bc then
		bc = Instance.new("BodyColors")
		bc.Parent = char
	end
	bc.HeadColor3 = Color3.fromRGB(255, 218, 172)
	bc.TorsoColor3 = Color3.fromRGB(58, 152, 255)
	bc.LeftArmColor3 = Color3.fromRGB(255, 218, 172)
	bc.RightArmColor3 = Color3.fromRGB(255, 218, 172)
	bc.LeftLegColor3 = Color3.fromRGB(54, 72, 118)
	bc.RightLegColor3 = Color3.fromRGB(54, 72, 118)
end

-- Instant zero-hang character spawn (LoadCharacterAppearance=false ensures <0.1s spawn even offline/slow CDN!)
-- On live published servers, asynchronously applies each player's real Roblox Avatar in the background!
local function spawnPlayerInstant(player: Player, attempt: number?)
	if not player.Parent then return end
	local tryIdx = attempt or 1
	local okLoad, loadErr = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not okLoad then
		if tryIdx < 3 and player.Parent then
			task.delay(1.5 * tryIdx, function()
				spawnPlayerInstant(player, tryIdx + 1)
			end)
		else
			warn("[AbyssSteal] LoadCharacterAsync failed for", player.Name, loadErr)
		end
		return
	end
	local targetChar = player.Character
	if targetChar then
		applyInstantCartoonColors(targetChar)
	end
	if not RunService:IsStudio() and player.UserId > 0 and targetChar then
		task.spawn(function()
			local okDesc, realDesc = pcall(function()
				return Players:GetHumanoidDescriptionFromUserIdAsync(player.UserId)
			end)
			if okDesc and realDesc and player.Parent and player.Character == targetChar then
				local hum = targetChar:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					pcall(function()
						hum:ApplyDescriptionAsync(realDesc)
					end)
				end
			end
		end)
	end
end

local Services = SSS:WaitForChild("Services")
local DataProfileService = require(Services:WaitForChild("DataProfileService"))
local MovementAuthorityService = require(Services:WaitForChild("MovementAuthorityService"))
local BaseService = require(Services:WaitForChild("BaseService"))
local BountyService = require(Services:WaitForChild("BountyService"))
local RelicSpawnerService = require(Services:WaitForChild("RelicSpawnerService"))
local CarryAndHatchService = require(Services:WaitForChild("CarryAndHatchService"))
local BaseIncomeService = require(Services:WaitForChild("BaseIncomeService"))
local PvEGuardService = require(Services:WaitForChild("PvEGuardService"))
local RaidAndGadgetService = require(Services:WaitForChild("RaidAndGadgetService"))
local BlackMarketService = require(Services:WaitForChild("BlackMarketService"))
local ProgressionService = require(Services:WaitForChild("ProgressionService"))
local WorldCycleService = require(Services:WaitForChild("WorldCycleService"))
local MonetizationAndRewardsService = require(Services:WaitForChild("MonetizationAndRewardsService"))
local GameConfig = require(RS:WaitForChild("Config"):WaitForChild("GameConfig"))
local TsunamiConfig = require(RS:WaitForChild("Config"):WaitForChild("TsunamiConfig"))
local UpgradeConfig = require(RS:WaitForChild("Config"):WaitForChild("UpgradeConfig"))
local FormatUtil = require(RS:WaitForChild("Shared"):WaitForChild("FormatUtil"))
local Analytics = require(SSS:WaitForChild("Analytics"))

-- Start all 13 services in clean dependency order
DataProfileService.Start()
MovementAuthorityService.Start()
BaseService.Start()
BountyService.Start()
RelicSpawnerService.Start()
CarryAndHatchService.Start()
BaseIncomeService.Start()
PvEGuardService.Start()
RaidAndGadgetService.Start()
BlackMarketService.Start()
ProgressionService.Start()
WorldCycleService.Start()
MonetizationAndRewardsService.Start()

-- Cross-service wiring (avoids circular requires between services)
BaseService.SetBaseReleasedHandler(RaidAndGadgetService.RestoreBreachWindowForBase)
BountyService.SetStolenCarryChecker(CarryAndHatchService.IsCarryingStolen)

-- Ensure mid-hatch relics & stolen rival loot are flushed before BindToClose persists profiles
DataProfileService.RegisterPreShutdownHook(function(player: Player)
	CarryAndHatchService.ReturnStolenRelics(player, "Server shutdown")
	CarryAndHatchService.FlushPendingHatchOnLeave(player)
end)

-- Pre-publish sanity check: warn loudly on live servers if any Robux ID is still a 0 placeholder
if not RunService:IsStudio() then
	for key, def in GameConfig.GamePasses do
		if typeof(def.Id) ~= "number" or def.Id <= 0 then
			warn("[AbyssSteal] GamePass placeholder Id == 0 on live server:", key)
		end
	end
	for key, def in GameConfig.DevProducts do
		if typeof(def.Id) ~= "number" or def.Id <= 0 then
			warn("[AbyssSteal] DevProduct placeholder Id == 0 on live server:", key)
		end
	end
end

local SHOP_DEBOUNCE_SECONDS = 0.15
local ACTION_DEBOUNCE_SECONDS = 0.15
local MAX_FINITE_NUMBER = 1e9
local MOVE_BUCKET_CAPACITY = 12
local MOVE_BUCKET_REFILL_PER_SEC = 10

local lastShopActionAt: {[number]: {[string]: number}} = {}
local lastActionRequestAt: {[number]: {[string]: number}} = {}
local moveBuckets: {[number]: {Tokens: number, UpdatedAt: number}} = {}

local function isFiniteNumber(v: any): boolean
	return FormatUtil.IsFiniteNumber(v) and math.abs(v) < MAX_FINITE_NUMBER
end

local function isValidShortString(v: any): boolean
	return typeof(v) == "string" and #v > 0 and #v <= 64
end

local function checkPerActionDebounce(store: {[number]: {[string]: number}}, userId: number, action: string, minGap: number): boolean
	local now = os.clock()
	local map = store[userId]
	if not map then
		map = {}
		store[userId] = map
	end
	if (now - (map[action] or 0)) < minGap then
		return false
	end
	map[action] = now
	return true
end

local function consumeMoveToggleToken(userId: number): boolean
	local now = os.clock()
	local bucket = moveBuckets[userId]
	if not bucket then
		bucket = {Tokens = MOVE_BUCKET_CAPACITY, UpdatedAt = now}
		moveBuckets[userId] = bucket
	end
	local elapsed = math.max(0, now - bucket.UpdatedAt)
	bucket.UpdatedAt = now
	bucket.Tokens = math.min(MOVE_BUCKET_CAPACITY, bucket.Tokens + elapsed * MOVE_BUCKET_REFILL_PER_SEC)
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

-- Central Shop & Progression RemoteEvent Router
local shopHandlers: {[string]: (Player, any, any) -> ()} = {
	BuyUpgrade = function(p, a1)
		if isValidShortString(a1) then ProgressionService.HandleBuyUpgrade(p, a1) end
	end,
	InstantSell = function(p, a1)
		if isValidShortString(a1) then BlackMarketService.HandleInstantSell(p, a1) end
	end,
	FuseRelics = function(p, a1, a2)
		if not isValidShortString(a1) then return end
		local uidCsv: string? = nil
		if typeof(a2) == "string" and #a2 > 0 then
			if #a2 > 200 then return end
			uidCsv = a2
		elseif a2 ~= nil and a2 ~= "" then
			return
		end
		ProgressionService.HandleFuseRelics(p, a1, uidCsv)
	end,
	DoRebirth = function(p) ProgressionService.HandleRebirth(p) end,
	ToggleLock = function(p, a1)
		if isValidShortString(a1) then ProgressionService.HandleToggleLock(p, a1) end
	end,
	BuyPass = function(p, a1)
		if isValidShortString(a1) then MonetizationAndRewardsService.HandlePurchaseRequest(p, "GamePass", a1) end
	end,
	BuyProduct = function(p, a1)
		if isValidShortString(a1) then MonetizationAndRewardsService.HandlePurchaseRequest(p, "DevProduct", a1) end
	end,
}

local shopRe = RS.Remotes:WaitForChild("ShopAction") :: RemoteEvent
shopRe.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any)
	if typeof(action) ~= "string" then return end
	local fn = shopHandlers[action]
	if not fn then return end
	if typeof(arg1) == "number" and not isFiniteNumber(arg1) then return end
	if typeof(arg2) == "number" and not isFiniteNumber(arg2) then return end

	if not checkPerActionDebounce(lastShopActionAt, player.UserId, action, SHOP_DEBOUNCE_SECONDS) then
		return
	end
	fn(player, arg1, arg2)
end)

local actionHandlers: {[string]: (Player) -> ()} = {
	ClaimDaily = MonetizationAndRewardsService.HandleClaimDaily,
	SpinWheel = MonetizationAndRewardsService.HandleSpinWheel,
	TeleportHome = function(player: Player)
		if #CarryAndHatchService.GetCarried(player) > 0 then
			DataProfileService.Notify(player, "Run back to your Base while carrying relics!", "Info", 3)
		else
			BaseService.TeleportToOwnBase(player)
		end
	end,
	DropRelic = function(player: Player)
		CarryAndHatchService.DropCarriedRelics(player, "Dropped", false)
	end,
	LockShield = RaidAndGadgetService.HandleQuickLockShield,
	LaunderBounty = function(player: Player)
		BountyService.HandleLaunderRequest(player)
	end,
	RequestEMPShove = RaidAndGadgetService.HandleEMPShove,
}


local actionRe = RS.Remotes:WaitForChild("ActionRequest") :: RemoteEvent
actionRe.OnServerEvent:Connect(function(player: Player, action: any, payload: any)
	if typeof(action) ~= "string" then return end
	-- Movement toggles use a lightweight token bucket so hold/release never drops under normal play
	if action == "SetSprint" then
		if consumeMoveToggleToken(player.UserId) then
			MovementAuthorityService.SetSprint(player, payload == true)
		end
		return
	elseif action == "SetJetpack" then
		if consumeMoveToggleToken(player.UserId) then
			MovementAuthorityService.SetJetpack(player, payload == true)
		end
		return
	elseif action == "ProtoTriggerWave" then
		if RunService:IsStudio() and typeof(payload) == "string" and TsunamiConfig.Tiers[payload] then
			WorldCycleService.ForceTriggerTsunami(payload)
		end
		return
	elseif action == "ProtoSetSpeed" then
		if RunService:IsStudio() then
			if payload == nil then
				MovementAuthorityService.SetPrototypeSpeedOverride(player, nil)
				local speed = MovementAuthorityService.ComputeAuthorizedSpeed(player)
				DataProfileService.Notify(player, string.format("Studio Speed: REAL (WalkSpeed %.1f)", speed), "Info", 2.5)
			elseif isFiniteNumber(payload) then
				local lv = math.clamp(math.floor(payload), 0, 40)
				MovementAuthorityService.SetPrototypeSpeedOverride(player, lv)
				local sprintSpd = UpgradeConfig.GetBaseWalkSpeed(lv, true)
				DataProfileService.Notify(player, string.format("Studio Speed: Lv.%d (Sprint %.1f stud/s)", lv, sprintSpd), "Info", 2.5)
			end
		end
		return
	elseif action == "ProtoTpZone6" then
		if RunService:IsStudio() then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local dest = Vector3.new(45, 46, -1465)
				local msg = "Teleported to Zone 6 Summit!"
				if payload == 11 then
					dest = Vector3.new(0, 86, -2640)
					msg = "Teleported to Zone 11 Solar Dune Citadel!"
				elseif payload == 16 then
					dest = Vector3.new(45, 128, -3850)
					msg = "Teleported to Zone 16 Omega Chronos Nexus!"
				end
				MovementAuthorityService.AllowTeleport(player, dest)
				root.CFrame = CFrame.lookAt(dest, dest + Vector3.new(0, 0, -80))
				root.AssemblyLinearVelocity = Vector3.zero
				DataProfileService.Notify(player, msg, "Info", 3.0)
			end
		end
		return
	elseif action == "ProtoBumpBounty" then
		if RunService:IsStudio() then
			BountyService.StudioCycleBounty(player)
		end
		return
	elseif action == "ProtoToggleNight" then
		if RunService:IsStudio() then
			WorldCycleService.SetNight(not WorldCycleService.IsNight())
		end
		return
	elseif action == "ProtoTriggerSmuggler" then
		if RunService:IsStudio() then
			WorldCycleService.ForceTriggerSmugglerEvent(isFiniteNumber(payload) and payload or 5)
		end
		return
	end
	local fn = actionHandlers[action]
	if not fn then return end
	if not checkPerActionDebounce(lastActionRequestAt, player.UserId, action, ACTION_DEBOUNCE_SECONDS) then
		return
	end
	fn(player)
end)

-- Player Join Lifecycle (Respecting Player.Presence best practice!)
local function onPlayerReady(player: Player)
	if not player.Parent then return end
	local prof = DataProfileService.LoadPlayer(player)
	if not prof or not player.Parent then return end
	local baseIdx = BaseService.AssignBase(player)
	if baseIdx <= 0 then
		warn("[AbyssSteal] All harbor bases are occupied; could not assign base for", player.Name)
		DataProfileService.Notify(player, "All harbor bases are currently full — please rejoin another server.", "Warning", 8)
	else
		CarryAndHatchService.RestorePlayerPedestals(player)
	end
	MonetizationAndRewardsService.CheckOwnedPassesOnJoin(player)
	task.spawn(DataProfileService.RefreshAllFriendCounts)

	local function onCharacterAdded(char: Model)
		local hum = char:WaitForChild("Humanoid", 8) :: Humanoid?
		local respawned = false
		local function handleDeathAndRespawn()
			if respawned then return end
			respawned = true
			MovementAuthorityService.ResetCharacterTracking(player)
			if char:GetAttribute("TsunamiDrownKO") ~= true then
				CarryAndHatchService.DropCarriedRelics(player, "Died", true)
			end
			BountyService.ClearOnKO(player, "Eliminated")
			task.delay(2.0, function()
				if player.Parent then
					spawnPlayerInstant(player)
				end
			end)
		end
		if hum then
			hum.Died:Connect(handleDeathAndRespawn)
			if hum.Health <= 0 then
				handleDeathAndRespawn()
				return
			end
		end
		local root = char:WaitForChild("HumanoidRootPart", 8)
		if not root then return end
		task.wait(0.05)
		if not char.Parent or not player.Parent then return end
		if hum and hum.Health <= 0 then return end
		if baseIdx > 0 then
			BaseService.SetCharacterCollisionGroup(player, baseIdx)
			BaseService.UpdateCharacterTitle(player)
			BaseService.TeleportToOwnBase(player)
		end
		MovementAuthorityService.ResetCharacterTracking(player)
		CarryAndHatchService.RefreshOverheadVisuals(player)
		MovementAuthorityService.ApplyAuthorizedStats(player)
	end

	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	else
		task.spawn(spawnPlayerInstant, player)
	end

	Analytics.LogOnboardingStep(player, 1)
	local ob = RS.Remotes:FindFirstChild("OnboardingSync") :: RemoteEvent?
	if ob then
		ob:FireClient(player, prof.OnboardingStep, baseIdx)
	end
	DataProfileService.SyncClient(player)

	-- Private Server balance notice
	if game.PrivateServerId ~= "" then
		DataProfileService.Notify(player, "PRIVATE SERVER — Safe Salvage Mode (Smuggler Overload disabled for balance).", "Info", 5.5)
	end
end

local function handlePlayerAdded(player: Player)
	-- Check Player.Presence cleanly (handles pre-roll ads & late client connection)
	local ok, presence = pcall(function() return player.Presence end)
	if ok and presence ~= nil and presence ~= Enum.PlayerPresence.Connected then
		local conn: RBXScriptConnection?
		conn = player:GetPropertyChangedSignal("Presence"):Connect(function()
			if player.Presence == Enum.PlayerPresence.Connected then
				if conn then conn:Disconnect() end
				onPlayerReady(player)
			end
		end)
		-- Safety timeout in Studio playtest
		task.delay(2, function()
			if conn and conn.Connected then
				conn:Disconnect()
				onPlayerReady(player)
			end
		end)
	else
		onPlayerReady(player)
	end
end

Players.PlayerAdded:Connect(handlePlayerAdded)
for _, p in Players:GetPlayers() do
	task.spawn(handlePlayerAdded, p)
end

Players.PlayerRemoving:Connect(function(player: Player)
	CarryAndHatchService.CleanupPlayer(player)
	BaseService.ReleaseBase(player)
	DataProfileService.UnloadPlayer(player)
	Analytics.ClearPlayer(player.UserId)
	lastShopActionAt[player.UserId] = nil
	lastActionRequestAt[player.UserId] = nil
	moveBuckets[player.UserId] = nil
	task.defer(DataProfileService.RefreshAllFriendCounts)
end)

print("[AbyssSteal] Server Bootstrap Online - All 13 Services Active!")
