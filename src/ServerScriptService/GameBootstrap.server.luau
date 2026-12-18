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
		"ActionRequest", "ShopAction", "BaseTurretBeam", "DayNightSync",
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
local function spawnPlayerInstant(player: Player)
	if not player.Parent then return end
	pcall(function()
		player:LoadCharacterAsync()
	end)
	if player.Character then
		applyInstantCartoonColors(player.Character)
	end
	if not RunService:IsStudio() and player.UserId > 0 then
		task.spawn(function()
			local okDesc, realDesc = pcall(function()
				return Players:GetHumanoidDescriptionFromUserIdAsync(player.UserId)
			end)
			if okDesc and realDesc and player.Parent and player.Character then
				local hum = player.Character:FindFirstChildOfClass("Humanoid")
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
local RelicSpawnerService = require(Services:WaitForChild("RelicSpawnerService"))
local CarryAndHatchService = require(Services:WaitForChild("CarryAndHatchService"))
local BaseIncomeService = require(Services:WaitForChild("BaseIncomeService"))
local UpgradeShopService = require(Services:WaitForChild("UpgradeShopService"))
local PvEGuardService = require(Services:WaitForChild("PvEGuardService"))
local ShieldAndRaidService = require(Services:WaitForChild("ShieldAndRaidService"))
local GadgetService = require(Services:WaitForChild("GadgetService"))
local BlackMarketService = require(Services:WaitForChild("BlackMarketService"))
local ProgressionService = require(Services:WaitForChild("ProgressionService"))
local GlobalEventService = require(Services:WaitForChild("GlobalEventService"))
local MonetizationAndRewardsService = require(Services:WaitForChild("MonetizationAndRewardsService"))
local TreadmillService = require(Services:WaitForChild("TreadmillService"))
local DayNightService = require(Services:WaitForChild("DayNightService"))
local OnboardingAnalytics = require(SSS:WaitForChild("Analytics"):WaitForChild("Onboarding"))

-- Start all services in clean dependency order
DataProfileService.Start()
MovementAuthorityService.Start()
BaseService.Start()
RelicSpawnerService.Start()
CarryAndHatchService.Start()
BaseIncomeService.Start()
UpgradeShopService.Start()
TreadmillService.Start()
PvEGuardService.Start()
ShieldAndRaidService.Start()
GadgetService.Start()
BlackMarketService.Start()
ProgressionService.Start()
GlobalEventService.Start()
DayNightService.Start()
MonetizationAndRewardsService.Start()

local SHOP_DEBOUNCE_SECONDS = 0.15
local ACTION_DEBOUNCE_SECONDS = 0.15
local MAX_FINITE_NUMBER = 1e9

local lastShopActionAt: {[number]: number} = {}
local lastActionRequestAt: {[number]: number} = {}

local function isFiniteNumber(v: any): boolean
	return typeof(v) == "number" and v == v and math.abs(v) < MAX_FINITE_NUMBER
end

local function isValidShortString(v: any): boolean
	return typeof(v) == "string" and #v > 0 and #v <= 64
end

-- Central Shop & Progression RemoteEvent Router
local shopHandlers: {[string]: (Player, any, any) -> ()} = {
	BuyUpgrade = function(p, a1)
		if isValidShortString(a1) then UpgradeShopService.HandleBuyUpgrade(p, a1) end
	end,
	InstantSell = function(p, a1)
		if isValidShortString(a1) then BlackMarketService.HandleInstantSell(p, a1) end
	end,
	ListAuction = function(p, a1, a2)
		if isValidShortString(a1) and (a2 == nil or (isFiniteNumber(a2) and a2 >= 0)) then
			BlackMarketService.HandleListAuction(p, a1, a2)
		end
	end,
	PlaceBid = function(p, a1)
		if a1 == nil or (isFiniteNumber(a1) and a1 >= 0) then
			BlackMarketService.HandlePlaceBid(p, a1)
		end
	end,
	FuseRelics = function(p, a1)
		if isValidShortString(a1) then ProgressionService.HandleFuseRelics(p, a1) end
	end,
	ScrapCraft = function(p) ProgressionService.HandleScrapCraft(p) end,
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

	local now = os.clock()
	if (now - (lastShopActionAt[player.UserId] or 0)) < SHOP_DEBOUNCE_SECONDS then
		return
	end
	lastShopActionAt[player.UserId] = now
	fn(player, arg1, arg2)
end)

local actionRe = RS.Remotes:WaitForChild("ActionRequest") :: RemoteEvent
actionRe.OnServerEvent:Connect(function(player: Player, action: any)
	if typeof(action) ~= "string" then return end
	if action ~= "ClaimDaily" and action ~= "SpinWheel" and action ~= "TeleportHome" then
		return
	end
	local now = os.clock()
	if (now - (lastActionRequestAt[player.UserId] or 0)) < ACTION_DEBOUNCE_SECONDS then
		return
	end
	lastActionRequestAt[player.UserId] = now

	if action == "ClaimDaily" then
		MonetizationAndRewardsService.HandleClaimDaily(player)
	elseif action == "SpinWheel" then
		MonetizationAndRewardsService.HandleSpinWheel(player)
	elseif action == "TeleportHome" then
		local carried = CarryAndHatchService.GetCarried(player)
		if #carried > 0 then
			DataProfileService.Notify(player, "Run back or use [4] Recall Beacon while carrying relics!", "Info", 3)
		else
			BaseService.TeleportToOwnBase(player)
		end
	end
end)

-- Player Join Lifecycle (Respecting Player.Presence best practice!)
local function onPlayerReady(player: Player)
	if not player.Parent then return end
	local prof = DataProfileService.LoadPlayer(player)
	if not prof or not player.Parent then return end
	local baseIdx = BaseService.AssignBase(player)
	CarryAndHatchService.RestorePlayerPedestals(player)
	MonetizationAndRewardsService.CheckOwnedPassesOnJoin(player)
	task.spawn(DataProfileService.RefreshAllFriendCounts)

	local function onCharacterAdded(char: Model)
		local hum = char:WaitForChild("Humanoid", 8) :: Humanoid?
		local respawned = false
		local function handleDeathAndRespawn()
			if respawned then return end
			respawned = true
			CarryAndHatchService.DropCarriedRelics(player, "Died", true)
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
		BaseService.SetCharacterCollisionGroup(player, baseIdx)
		BaseService.UpdateCharacterTitle(player)
		BaseService.TeleportToOwnBase(player)
		CarryAndHatchService.RefreshOverheadVisuals(player)
		MovementAuthorityService.ApplyAuthorizedStats(player)
	end

	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	else
		task.spawn(spawnPlayerInstant, player)
	end

	OnboardingAnalytics.LogStep(player, 1)
	local ob = RS.Remotes:FindFirstChild("OnboardingSync") :: RemoteEvent?
	if ob then
		ob:FireClient(player, prof.OnboardingStep, baseIdx)
	end
	DataProfileService.SyncClient(player)

	-- Private Server welcome notice
	if game.PrivateServerId ~= "" and game.PrivateServerOwnerId ~= 0 then
		DataProfileService.Notify(player, "PRIVATE NEON SERVER — Safe PvE Salvage & Fusion Mode!", "Success", 5)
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
	CarryAndHatchService.FlushPendingHatchOnLeave(player)
	BaseService.ReleaseBase(player)
	DataProfileService.UnloadPlayer(player)
	OnboardingAnalytics.ClearPlayer(player.UserId)
	lastShopActionAt[player.UserId] = nil
	lastActionRequestAt[player.UserId] = nil
	task.defer(DataProfileService.RefreshAllFriendCounts)
end)

print("[AbyssSteal] Server Bootstrap Online — All 16 Services Active!")
