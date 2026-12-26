--!strict
-- 90/8/2 Sci-Fi Black Market HUD Shell (Mobile-First, Zero Left-Thumbstick Obstruction, Single Wave Banner, Touch/PC Adaptive)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")

local GameConfig = require(RS:WaitForChild("Config"):WaitForChild("GameConfig"))
local UpgradeConfig = require(RS.Config:WaitForChild("UpgradeConfig"))
local TsunamiConfig = require(RS.Config:WaitForChild("TsunamiConfig"))
local BountyConfig = require(RS.Config:WaitForChild("BountyConfig"))
local FormatUtil = require(RS:WaitForChild("Shared"):WaitForChild("FormatUtil"))

local HUDFolder = script.Parent:WaitForChild("HUD")
local UIKit = require(HUDFolder:WaitForChild("UIKit"))
local Panels = require(HUDFolder:WaitForChild("Panels"))

local C = UIKit.Colors
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Remotes = RS:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local VFXEvent = Remotes:WaitForChild("VFXEvent") :: RemoteEvent
local MarketSync = Remotes:WaitForChild("MarketSync") :: RemoteEvent
local GlobalEventSync = Remotes:WaitForChild("GlobalEventSync") :: RemoteEvent
local DayNightSync = Remotes:WaitForChild("DayNightSync") :: RemoteEvent
local TsunamiSync = Remotes:WaitForChild("TsunamiSync") :: RemoteEvent
local ShelterStateSync = Remotes:WaitForChild("ShelterStateSync") :: RemoteEvent
local BountySync = Remotes:WaitForChild("BountySync") :: RemoteEvent
local SaveLootPrompt = Remotes:WaitForChild("SaveLootPrompt") :: RemoteEvent
local ShopAction = Remotes:WaitForChild("ShopAction") :: RemoteEvent
local ActionRequest = Remotes:WaitForChild("ActionRequest") :: RemoteEvent
local UseGadget = Remotes:WaitForChild("UseGadget") :: RemoteEvent
local GetInitialState = Remotes:WaitForChild("GetInitialState") :: RemoteFunction
local GetMarketSnapshot = Remotes:WaitForChild("GetMarketSnapshot") :: RemoteFunction

local clientBus = UIKit.GetClientBus()

local state: any = {
	Coins = 0, IncomePerSec = 0, RebirthLevel = 0,
	SpeedTrainXP = 0, SpeedTrainRequired = 10,
	OnboardingStep = 1, Upgrades = {}, Pedestals = {}, Inventory = {}, Index = {}, IndexCount = 0,
	UnlockedRelics = {}, CollectionMilestones = {}, CollectionPercent = 0, CollectionIncomeBonus = 0, CollectionSpeciesCount = 0,
	OwnedPasses = {}, LuckBoostRemaining = 0, DailyStreak = 0, CanClaimDaily = true,
	SessionPlaySeconds = 0, FreeSpins = 1, BaseIndex = 0, FriendCount = 0,
	ShieldRemaining = 0, NewbieRemaining = 180, PolicyRestrictedRandom = false, IsPrivateServer = false, IsStudio = false,
}
local marketState: any = {HotList = {}, RefreshAt = 0, RefreshRemaining = 900, SmugglerSellMult = 1, GlobalCashMult = 1}
local eventState: any = {ServerLuck = 1, GoldBoostEndsAt = 0, GlobalCashMult = 1, GlobalCashEndsAt = 0, GlobalCashSponsor = "", Smuggler = nil}
local smugglerState: any = nil
local dayNightState: any = {IsNight = false, DayNumber = 1, Remaining = 180}
local tsunamiState: any = nil
local shelterStates: {[string]: any} = {}
local shoveCooldownUntil = 0
local shoveCooldownDuration = TsunamiConfig.Shove.CasterCooldown
local bountyState: any = {Bounty = 0, Tag = "", StreetCut = 0, LaunderPayout = 0, CloakJammed = false, ActiveDrones = 0, IsTopTarget = false}
local lastTsunamiHudUpdate = 0
local preferredInputMode = "Keyboard"
local activePanelName: string? = nil
local activeBaseHubTab = "Upgrades"
local activeUpgradeCategory = "Mobility"
local activeIndexFilter = "All"
local activeShopTab = "Passes"
local gadgetCooldownUntil: {[string]: number} = {}
local isCarryingStolen = false
local newbieEndsAtClient = 0
local shieldEndsAtClient = 0
local lastShieldHudTick = 0
local harborAlertToken = 0
local lastHarborAlertAt = 0
local lastHarborAlertBySig: {[string]: number} = {}
local lastOwnerBreachBannerAt = 0
local rescueToken = 0
local collectionToastToken = 0
local smugglerPillVisible = false
local zoneBadgeVisible = false
local zoneBadgeHideAt = 0
local lastZoneKey = ""
local lastShelterBadgeKey = ""
local applyInputAdaptiveLayout: (() -> ())? = nil
local updateTopCenterStackLayout: (() -> ())? = nil

local oldGui = playerGui:FindFirstChild("AbyssStealHUD")
if oldGui then oldGui:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "AbyssStealHUD"
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.ClipToDeviceSafeArea = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local hudRoot = Instance.new("Frame")
hudRoot.Name = "HudRoot"
hudRoot.BackgroundTransparency = 1
hudRoot.BorderSizePixel = 0
hudRoot.Size = UDim2.fromScale(1, 1)
hudRoot.Parent = gui

local hudScale = Instance.new("UIScale")
hudScale.Name = "ResponsiveScale"
hudScale.Scale = 1
hudScale.Parent = hudRoot

local BASE_W, BASE_H = 1280, 720
local MIN_SCALE, MAX_SCALE = 0.56, 1.20
local COMPACT_SAFE_HEIGHT = 460
local isCompactLayout = false
local applyResponsiveLayout: ((number, number) -> ())? = nil

local function getSafeViewportSize(): Vector2
	local abs = gui.AbsoluteSize
	if abs.X > 1 and abs.Y > 1 then
		return abs
	end
	local cam = workspace.CurrentCamera
	if cam and cam.ViewportSize.X > 1 and cam.ViewportSize.Y > 1 then
		return cam.ViewportSize
	end
	return Vector2.new(BASE_W, BASE_H)
end

local function updateHudScale()
	local safe = getSafeViewportSize()
	local s = math.clamp(math.min(safe.X / BASE_W, safe.Y / BASE_H), MIN_SCALE, MAX_SCALE)
	hudScale.Scale = s
	hudRoot.Size = UDim2.fromScale(1 / s, 1 / s)
	isCompactLayout = safe.Y < COMPACT_SAFE_HEIGHT
	if applyResponsiveLayout then
		applyResponsiveLayout(safe.X, safe.Y)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateHudScale)
local vpConn: RBXScriptConnection? = nil
local function bindViewportScale()
	if vpConn then vpConn:Disconnect(); vpConn = nil end
	local cam = workspace.CurrentCamera
	if cam then
		vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateHudScale)
		if applyResponsiveLayout then
			updateHudScale()
		end
	end
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindViewportScale)
bindViewportScale()

local function isTouchHudMode(): boolean
	if preferredInputMode == "Touch" then
		return true
	end
	if UIS.TouchEnabled and not UIS.KeyboardEnabled then
		return true
	end
	if UIS.TouchEnabled and isCompactLayout then
		return true
	end
	return false
end

local function resolveZoneDisplay(posZ: number): (string, string)
	if posZ >= TsunamiConfig.Track.EndZ then
		return "SafeHarbor", "SAFE HARBOR"
	end
	for _, z in GameConfig.Zones do
		if posZ >= z.MinZ and posZ <= z.MaxZ then
			return z.Id, string.upper(z.Name)
		end
	end
	return "DeepAbyss", "ABYSS CORRIDOR"
end

-- ============================================================
-- 1. TOP HUD BAR, COMPACT MENU HUB & TOP-RIGHT SFX ICON
-- ============================================================
local topLeftGroup = Instance.new("Frame")
topLeftGroup.Name = "TopLeftGroup"
topLeftGroup.AnchorPoint = Vector2.new(0, 0)
topLeftGroup.Position = UDim2.fromScale(0.012, 0.014)
topLeftGroup.Size = UDim2.fromScale(0.24, 0.142)
topLeftGroup.BackgroundTransparency = 1
topLeftGroup.Parent = hudRoot
local topLeftConstraint = Instance.new("UISizeConstraint")
topLeftConstraint.MinSize = Vector2.new(214, 72)
topLeftConstraint.MaxSize = Vector2.new(316, 94)
topLeftConstraint.Parent = topLeftGroup

local currencyPill = Instance.new("Frame")
currencyPill.Name = "CurrencyPill"
currencyPill.Size = UDim2.fromScale(0.98, 0.54)
currencyPill.Position = UDim2.fromScale(0, 0)
currencyPill.BackgroundColor3 = C.DARK_BG
currencyPill.BackgroundTransparency = 0.16
currencyPill.Parent = topLeftGroup
UIKit.StyleCard(currencyPill, C.CYAN, 12, 1.5)

local cashLbl = UIKit.MakeLabel(currencyPill, "$0", UDim2.fromScale(0.58, 0.56), UDim2.fromScale(0.04, 0.06), C.EMERALD, {AlignLeft = true, MaxTextSize = 24})
local incomeLbl = UIKit.MakeLabel(currencyPill, "+$0/s", UDim2.fromScale(0.58, 0.36), UDim2.fromScale(0.04, 0.60), C.CYAN, {AlignLeft = true, Bold = false, MaxTextSize = 16})
local friendLbl = UIKit.MakeLabel(currencyPill, "SPD 0 | R0", UDim2.fromScale(0.36, 0.54), UDim2.fromScale(0.62, 0.22), C.GOLD, {MaxTextSize = 16})

local rightPill = Instance.new("Frame")
rightPill.Name = "ShieldStatusPill"
rightPill.Size = UDim2.fromScale(0.73, 0.39)
rightPill.Position = UDim2.fromScale(0, 0.60)
rightPill.BackgroundColor3 = C.DARK_BG
rightPill.BackgroundTransparency = 0.16
rightPill.Parent = topLeftGroup
UIKit.StyleCard(rightPill, C.OUTLINE, 10, 1.5)
local rightPillStroke = rightPill:FindFirstChildOfClass("UIStroke")

local shieldStatusLbl = UIKit.MakeLabel(rightPill, "NEWBIE: 3:00", UDim2.fromScale(0.65, 0.78), UDim2.fromScale(0.04, 0.11), C.CYAN, {AlignLeft = true, MaxTextSize = 15})
local homeBtn = UIKit.MakeButton(rightPill, "BASE", UDim2.fromScale(0.28, 0.78), UDim2.fromScale(0.69, 0.11), Color3.fromRGB(16, 46, 66), C.CYAN, C.CYAN)
homeBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	ActionRequest:FireServer("TeleportHome")
end)

local openBaseHub: (() -> ())? = nil
local menuHubBtn = UIKit.MakeButton(topLeftGroup, "MENU", UDim2.fromScale(0.23, 0.39), UDim2.fromScale(0.98, 0.60), Color3.fromRGB(18, 36, 58), C.CYAN, C.CYAN)
menuHubBtn.Name = "BaseMenuBtn"
menuHubBtn.AnchorPoint = Vector2.new(1, 0)
menuHubBtn.BackgroundTransparency = 0.14
menuHubBtn.MouseButton1Click:Connect(function()
	if openBaseHub then
		openBaseHub()
	end
end)

-- Compact top-right SFX toggle icon (freed from top-left cluster)
local audioMuteBtn = UIKit.MakeButton(hudRoot, "SFX", UDim2.fromScale(0.046, 0.052), UDim2.fromScale(0.988, 0.014), C.DARK_BG, C.EMERALD, C.EMERALD, 18)
audioMuteBtn.Name = "AudioMuteBtn"
audioMuteBtn.AnchorPoint = Vector2.new(1, 0)
audioMuteBtn.BackgroundTransparency = 0.16
local audioConstraint = Instance.new("UISizeConstraint")
audioConstraint.MinSize = Vector2.new(44, 30)
audioConstraint.MaxSize = Vector2.new(58, 38)
audioConstraint.Parent = audioMuteBtn
local audioStroke = audioMuteBtn:FindFirstChildOfClass("UIStroke")
audioMuteBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("ToggleMute")
end)

-- Single Compact Top-Center Wave Banner (zero duplicate telegraph strip)
local topCenterGroup = Instance.new("Frame")
topCenterGroup.Name = "TopCenterGroup"
topCenterGroup.AnchorPoint = Vector2.new(0.5, 0)
topCenterGroup.Position = UDim2.fromScale(0.5, 0.014)
topCenterGroup.Size = UDim2.fromScale(0.32, 0.090)
topCenterGroup.BackgroundTransparency = 1
topCenterGroup.Parent = hudRoot
local topCenterConstraint = Instance.new("UISizeConstraint")
topCenterConstraint.MinSize = Vector2.new(272, 48)
topCenterConstraint.MaxSize = Vector2.new(400, 62)
topCenterConstraint.Parent = topCenterGroup

local tsunamiPill = Instance.new("Frame")
tsunamiPill.Name = "TsunamiWavePill"
tsunamiPill.AnchorPoint = Vector2.new(0.5, 0)
tsunamiPill.Size = UDim2.fromScale(1, 1)
tsunamiPill.Position = UDim2.fromScale(0.5, 0)
tsunamiPill.BackgroundColor3 = C.DARK_BG
tsunamiPill.BackgroundTransparency = 0.14
tsunamiPill.Visible = true
tsunamiPill.Parent = topCenterGroup
UIKit.StyleCard(tsunamiPill, C.CYAN, 13, 1.8)
local tsunamiStroke = tsunamiPill:FindFirstChildOfClass("UIStroke") :: UIStroke
local tsunamiTitleLbl = UIKit.MakeLabel(tsunamiPill, "NEXT: EMP SWEEP · 18s", UDim2.fromScale(0.94, 0.52), UDim2.fromScale(0.03, 0.08), C.CYAN, {MaxTextSize = 20})
local tsunamiSubLbl = UIKit.MakeLabel(tsunamiPill, "3-SAFE · ENTER DOME", UDim2.fromScale(0.94, 0.34), UDim2.fromScale(0.03, 0.58), C.WHITE, {Bold = false, MaxTextSize = 14})

-- Transient Zone / Shelter Badge (auto-hides after 2.5s when calm; persistent only during wave inside dome or exposed)
local shelterStatusPill = Instance.new("Frame")
shelterStatusPill.Name = "ShelterStatusPill"
shelterStatusPill.AnchorPoint = Vector2.new(0.5, 0)
shelterStatusPill.Size = UDim2.fromScale(0.25, 0.038)
shelterStatusPill.Position = UDim2.fromScale(0.5, 0.114)
shelterStatusPill.BackgroundColor3 = C.DARK_BG
shelterStatusPill.BackgroundTransparency = 0.16
shelterStatusPill.Visible = false
shelterStatusPill.ZIndex = 17
shelterStatusPill.Parent = hudRoot
local shelterConstraint = Instance.new("UISizeConstraint")
shelterConstraint.MinSize = Vector2.new(200, 24)
shelterConstraint.MaxSize = Vector2.new(340, 30)
shelterConstraint.Parent = shelterStatusPill
UIKit.StyleCard(shelterStatusPill, C.EMERALD, 10, 1.5)
local shelterStroke = shelterStatusPill:FindFirstChildOfClass("UIStroke") :: UIStroke
local shelterStatusLbl = UIKit.MakeLabel(shelterStatusPill, "SAFE HARBOR", UDim2.fromScale(0.94, 0.84), UDim2.fromScale(0.03, 0.08), C.CYAN, {ZIndex = 18, MinTextSize = 7, MaxTextSize = 14})

local protoTunerBar: Frame? = nil
if RunService:IsStudio() then
	local tuner = Instance.new("Frame")
	tuner.Name = "ProtoTunerBar"
	tuner.AnchorPoint = Vector2.new(1, 0.5)
	tuner.Size = UDim2.fromScale(0.20, 0.23)
	tuner.Position = UDim2.fromScale(0.985, 0.44)
	tuner.BackgroundColor3 = C.DARK_BG
	tuner.BackgroundTransparency = 0.14
	tuner.Visible = true
	tuner.Parent = hudRoot
	UIKit.StyleCard(tuner, C.GOLD, 12, 1.6)
	local tunerConstraint = Instance.new("UISizeConstraint")
	tunerConstraint.MinSize = Vector2.new(210, 124)
	tunerConstraint.MaxSize = Vector2.new(276, 158)
	tunerConstraint.Parent = tuner

	UIKit.MakeLabel(tuner, "STUDIO SCAN TUNER", UDim2.fromScale(0.92, 0.14), UDim2.fromScale(0.04, 0.04), C.GOLD, {MaxTextSize = 15})

	local bAqua = UIKit.MakeButton(tuner, "EMP 48", UDim2.fromScale(0.29, 0.22), UDim2.fromScale(0.04, 0.21), Color3.fromRGB(10, 56, 78), C.CYAN, C.CYAN, 10)
	local bVoid = UIKit.MakeButton(tuner, "PURGE 74", UDim2.fromScale(0.29, 0.22), UDim2.fromScale(0.355, 0.21), Color3.fromRGB(48, 22, 74), C.MAGENTA, C.MAGENTA, 10)
	local bGold = UIKit.MakeButton(tuner, "OVER 102", UDim2.fromScale(0.29, 0.22), UDim2.fromScale(0.67, 0.21), Color3.fromRGB(72, 20, 28), C.CRIMSON, C.CRIMSON, 10)

	bAqua.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoTriggerWave", "Aqua") end)
	bVoid.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoTriggerWave", "Void") end)
	bGold.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoTriggerWave", "Gold") end)

	local speedCycle: {number?} = {nil, 0, 5, 10, 25}
	local speedLabels = {"SPD: REAL", "SPD: Lv0", "SPD: Lv5", "SPD: Lv10", "SPD: Lv25"}
	local speedIdx = 1
	local bSpd = UIKit.MakeButton(tuner, speedLabels[1], UDim2.fromScale(0.58, 0.22), UDim2.fromScale(0.04, 0.47), C.SURFACE_ALT, C.CYAN, C.OUTLINE, 10)
	bSpd.MouseButton1Click:Connect(function()
		speedIdx = (speedIdx % #speedCycle) + 1
		bSpd.Text = speedLabels[speedIdx]
		ActionRequest:FireServer("ProtoSetSpeed", speedCycle[speedIdx])
	end)

	local tpZones = {6, 11, 16}
	local tpLabels = {"TP: Z6", "TP: Z11", "TP: Z16"}
	local tpIdx = 0
	local bZ6 = UIKit.MakeButton(tuner, "TP: Z6/11/16", UDim2.fromScale(0.32, 0.22), UDim2.fromScale(0.64, 0.47), Color3.fromRGB(16, 52, 36), C.EMERALD, C.EMERALD, 10)
	bZ6.MouseButton1Click:Connect(function()
		tpIdx = (tpIdx % #tpZones) + 1
		bZ6.Text = tpLabels[tpIdx]
		ActionRequest:FireServer("ProtoTpZone6", tpZones[tpIdx])
	end)

	local bHeat = UIKit.MakeButton(tuner, "BOUNTY +$", UDim2.fromScale(0.45, 0.20), UDim2.fromScale(0.04, 0.74), Color3.fromRGB(68, 18, 34), C.CRIMSON, C.CRIMSON, 10)
	bHeat.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoBumpBounty") end)

	local bSmug = UIKit.MakeButton(tuner, "SMUGGLER 5s", UDim2.fromScale(0.45, 0.20), UDim2.fromScale(0.51, 0.74), Color3.fromRGB(62, 48, 14), C.GOLD, C.GOLD, 10)
	bSmug.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoTriggerSmuggler", 5) end)
	protoTunerBar = tuner
end

-- Compact Top-Center Smuggler Overload Countdown Pill (positioned by updateTopCenterStackLayout)
local smugglerPill = Instance.new("Frame")
smugglerPill.Name = "SmugglerEventPill"
smugglerPill.AnchorPoint = Vector2.new(0.5, 0)
smugglerPill.Position = UDim2.fromScale(0.5, 0.114)
smugglerPill.Size = UDim2.fromScale(0.36, 0.044)
smugglerPill.BackgroundColor3 = C.DARK_BG
smugglerPill.BackgroundTransparency = 0.14
smugglerPill.Visible = false
smugglerPill.ZIndex = 18
smugglerPill.Parent = hudRoot
local smugglerConstraint = Instance.new("UISizeConstraint")
smugglerConstraint.MinSize = Vector2.new(270, 26)
smugglerConstraint.MaxSize = Vector2.new(440, 32)
smugglerConstraint.Parent = smugglerPill
UIKit.StyleCard(smugglerPill, C.GOLD, 10, 1.6)
local smugglerStroke = smugglerPill:FindFirstChildOfClass("UIStroke") :: UIStroke
local smugglerLbl = UIKit.MakeLabel(
	smugglerPill,
	"★ SMUGGLER OVERLOAD",
	UDim2.fromScale(0.94, 0.72),
	UDim2.fromScale(0.03, 0.06),
	C.GOLD,
	{ZIndex = 19, MinTextSize = 7, MaxTextSize = 14}
)
local smugglerBarBg = Instance.new("Frame")
smugglerBarBg.Size = UDim2.fromScale(0.94, 0.14)
smugglerBarBg.Position = UDim2.fromScale(0.03, 0.80)
smugglerBarBg.BackgroundColor3 = C.SURFACE_ALT
smugglerBarBg.BorderSizePixel = 0
smugglerBarBg.ZIndex = 19
smugglerBarBg.Parent = smugglerPill
Instance.new("UICorner", smugglerBarBg).CornerRadius = UDim.new(1, 0)
local smugglerProgressFill = Instance.new("Frame")
smugglerProgressFill.Name = "SmugglerProgressFill"
smugglerProgressFill.Size = UDim2.fromScale(1, 1)
smugglerProgressFill.BackgroundColor3 = C.GOLD
smugglerProgressFill.BorderSizePixel = 0
smugglerProgressFill.ZIndex = 20
smugglerProgressFill.Parent = smugglerBarBg
Instance.new("UICorner", smugglerProgressFill).CornerRadius = UDim.new(1, 0)

-- Top-right Electronic Black Market Bounty Price Tag (below compact SFX icon)
local bountyCard = Instance.new("Frame")
bountyCard.Name = "BountyTagCard"
bountyCard.AnchorPoint = Vector2.new(1, 0)
bountyCard.Size = UDim2.fromScale(0.22, 0.138)
bountyCard.Position = UDim2.fromScale(0.988, 0.080)
bountyCard.BackgroundColor3 = C.DARK_BG
bountyCard.BackgroundTransparency = 0.14
bountyCard.Visible = false
bountyCard.Parent = hudRoot
local bountyConstraint = Instance.new("UISizeConstraint")
bountyConstraint.MinSize = Vector2.new(204, 74)
bountyConstraint.MaxSize = Vector2.new(296, 98)
bountyConstraint.Parent = bountyCard
UIKit.StyleCard(bountyCard, C.CYAN, 12, 1.8)
local bountyStroke = bountyCard:FindFirstChildOfClass("UIStroke") :: UIStroke

local bountyTagLbl = UIKit.MakeLabel(bountyCard, "HOT BOUNTY", UDim2.fromScale(0.56, 0.24), UDim2.fromScale(0.04, 0.06), C.CYAN, {AlignLeft = true, MaxTextSize = 17})
local bountyRightStatusLbl = UIKit.MakeLabel(bountyCard, "TRACKED", UDim2.fromScale(0.36, 0.24), UDim2.fromScale(0.96, 0.06), C.GOLD, {MaxTextSize = 14})
bountyRightStatusLbl.AnchorPoint = Vector2.new(1, 0)
local bountyAmtLbl = UIKit.MakeLabel(bountyCard, "$2,000", UDim2.fromScale(0.56, 0.33), UDim2.fromScale(0.04, 0.31), C.GOLD, {AlignLeft = true, MaxTextSize = 25})

local bountyCutPill = Instance.new("Frame")
bountyCutPill.Name = "StreetCutPill"
bountyCutPill.AnchorPoint = Vector2.new(1, 0)
bountyCutPill.Size = UDim2.fromScale(0.36, 0.28)
bountyCutPill.Position = UDim2.fromScale(0.96, 0.33)
bountyCutPill.BackgroundColor3 = Color3.fromRGB(16, 48, 34)
bountyCutPill.Parent = bountyCard
UIKit.StyleCard(bountyCutPill, C.EMERALD, 8, 1.4)
local bountyCutLbl = UIKit.MakeLabel(bountyCutPill, "+12% BM CUT", UDim2.fromScale(0.94, 0.86), UDim2.fromScale(0.03, 0.07), C.EMERALD, {MaxTextSize = 13})

local launderBtn = UIKit.MakeButton(bountyCard, "LAUNDER 40% (+$800)", UDim2.fromScale(0.92, 0.27), UDim2.fromScale(0.04, 0.67), C.EMERALD, C.TEXT_DARK, C.EMERALD, 8)
launderBtn.Name = "LaunderBountyBtn"
launderBtn.Visible = false
launderBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	ActionRequest:FireServer("LaunderBounty")
end)

local bountyHintLbl = UIKit.MakeLabel(bountyCard, "SURVIVE SCANS +25% · SAFE TO LAUNDER", UDim2.fromScale(0.92, 0.25), UDim2.fromScale(0.04, 0.68), C.TEXT_MUTED, {Bold = false, MaxTextSize = 12})

-- ============================================================
-- 2. UPPER-LEFT 3-ENTRY RAIL (CLEARS THUMBSTICK) & INTEGRATED MENU HUB
-- ============================================================
local leftRail = Instance.new("Frame")
leftRail.Name = "LeftNavRail"
leftRail.AnchorPoint = Vector2.new(0, 0)
leftRail.Position = UDim2.fromScale(0.012, 0.172)
leftRail.Size = UDim2.fromScale(0.105, 0.195)
leftRail.BackgroundTransparency = 1
leftRail.Parent = hudRoot
local leftRailConstraint = Instance.new("UISizeConstraint")
leftRailConstraint.MinSize = Vector2.new(104, 96)
leftRailConstraint.MaxSize = Vector2.new(134, 122)
leftRailConstraint.Parent = leftRail
local railLayout = Instance.new("UIGridLayout")
railLayout.SortOrder = Enum.SortOrder.LayoutOrder
railLayout.FillDirection = Enum.FillDirection.Horizontal
railLayout.FillDirectionMaxCells = 1
railLayout.CellSize = UDim2.fromScale(1, 0.305)
railLayout.CellPadding = UDim2.fromScale(0, 0.042)
railLayout.Parent = leftRail

local NAV_ITEMS = {
	{Id = "Shop", Label = "SHOP", Color = C.GOLD},
	{Id = "Index", Label = "INDEX", Color = C.CYAN},
	{Id = "Rewards", Label = "REWARDS", Color = C.EMERALD},
}

local BASE_HUB_TABS = {
	{Id = "Upgrades", Label = "UPGRADES", Color = C.CYAN},
	{Id = "BlackMarket", Label = "MARKET", Color = C.GOLD},
	{Id = "Forge", Label = "FORGE", Color = C.MAGENTA},
	{Id = "Rebirth", Label = "REBIRTH", Color = Color3.fromRGB(255, 148, 56)},
}

local IS_BASE_HUB_PANEL: {[string]: boolean} = {
	Upgrades = true,
	BlackMarket = true,
	Forge = true,
	Rebirth = true,
}

local modalBackdrop = Instance.new("Frame")
modalBackdrop.Name = "ModalFrame"
modalBackdrop.AnchorPoint = Vector2.new(0.5, 0.5)
modalBackdrop.Size = UDim2.fromScale(0.66, 0.64)
modalBackdrop.Position = UDim2.fromScale(0.50, 0.51)
modalBackdrop.BackgroundColor3 = C.DARK_BG
modalBackdrop.BackgroundTransparency = 0.10
modalBackdrop.Visible = false
modalBackdrop.ZIndex = 10
modalBackdrop.Parent = hudRoot
UIKit.StyleCard(modalBackdrop, C.CYAN, 16, 1.8)

local modalSizeConstraint = Instance.new("UISizeConstraint")
modalSizeConstraint.MinSize = Vector2.new(360, 260)
modalSizeConstraint.MaxSize = Vector2.new(840, 540)
modalSizeConstraint.Parent = modalBackdrop

local modalHeader = Instance.new("Frame")
modalHeader.Size = UDim2.fromScale(1, 0.115)
modalHeader.BackgroundColor3 = C.CARD_BG
modalHeader.BackgroundTransparency = 0.06
modalHeader.ZIndex = 11
modalHeader.Parent = modalBackdrop
UIKit.StyleCard(modalHeader, C.OUTLINE, 14, 1.4)
local modalHeaderConstraint = Instance.new("UISizeConstraint")
modalHeaderConstraint.MinSize = Vector2.new(0, 36)
modalHeaderConstraint.MaxSize = Vector2.new(9999, 54)
modalHeaderConstraint.Parent = modalHeader

local modalTitleLbl = UIKit.MakeLabel(modalHeader, "PANEL", UDim2.fromScale(0.82, 0.72), UDim2.fromScale(0.03, 0.14), C.CYAN, {AlignLeft = true, ZIndex = 12, MaxTextSize = 22})
local closeBtn = UIKit.MakeButton(modalHeader, "X", UDim2.fromScale(0.08, 0.74), UDim2.fromScale(0.975, 0.5), Color3.fromRGB(68, 20, 30), C.CRIMSON, C.CRIMSON, 12)
closeBtn.AnchorPoint = Vector2.new(1, 0.5)
local closeAspect = Instance.new("UIAspectRatioConstraint")
closeAspect.AspectRatio = 1.15
closeAspect.Parent = closeBtn
closeBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	activePanelName = nil
	modalBackdrop.Visible = false
end)

local modalHubBar = Instance.new("Frame")
modalHubBar.Name = "BaseHubTabBar"
modalHubBar.Size = UDim2.fromScale(0.95, 0.082)
modalHubBar.Position = UDim2.fromScale(0.025, 0.128)
modalHubBar.BackgroundTransparency = 1
modalHubBar.Visible = false
modalHubBar.ZIndex = 12
modalHubBar.Parent = modalBackdrop
local modalHubLayout = Instance.new("UIListLayout")
modalHubLayout.FillDirection = Enum.FillDirection.Horizontal
modalHubLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
modalHubLayout.Padding = UDim.new(0.016, 0)
modalHubLayout.Parent = modalHubBar

local modalBody = Instance.new("ScrollingFrame")
modalBody.Name = "ModalBody"
modalBody.Size = UDim2.fromScale(0.95, 0.83)
modalBody.Position = UDim2.fromScale(0.025, 0.14)
modalBody.BackgroundTransparency = 1
modalBody.BorderSizePixel = 0
modalBody.ScrollBarThickness = 5
modalBody.ScrollBarImageColor3 = C.CYAN
modalBody.CanvasSize = UDim2.new(0, 0, 0, 0)
modalBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
modalBody.ZIndex = 11
modalBody.Parent = modalBackdrop

-- Responsive tuning keeps bottom-left thumbstick 100% unobstructed on all phones (incl. Galaxy A06)
applyResponsiveLayout = function(_safeW: number, _safeH: number)
	if isCompactLayout then
		leftRail.Position = UDim2.fromScale(0.012, 0.172)
		leftRail.Size = UDim2.fromScale(0.112, 0.210)
		leftRailConstraint.MinSize = Vector2.new(100, 94)
		leftRailConstraint.MaxSize = Vector2.new(128, 118)
		railLayout.FillDirectionMaxCells = 1
		railLayout.CellSize = UDim2.fromScale(1, 0.305)
		railLayout.CellPadding = UDim2.fromScale(0, 0.042)

		modalBackdrop.Position = UDim2.fromScale(0.535, 0.505)
		modalBackdrop.Size = UDim2.fromScale(0.68, 0.64)
		modalSizeConstraint.MinSize = Vector2.new(360, 250)
		modalSizeConstraint.MaxSize = Vector2.new(820, 520)
	else
		leftRail.Position = UDim2.fromScale(0.012, 0.172)
		leftRail.Size = UDim2.fromScale(0.105, 0.195)
		leftRailConstraint.MinSize = Vector2.new(104, 96)
		leftRailConstraint.MaxSize = Vector2.new(134, 122)
		railLayout.FillDirectionMaxCells = 1
		railLayout.CellSize = UDim2.fromScale(1, 0.305)
		railLayout.CellPadding = UDim2.fromScale(0, 0.042)

		modalBackdrop.Position = UDim2.fromScale(0.50, 0.51)
		modalBackdrop.Size = UDim2.fromScale(0.66, 0.64)
		modalSizeConstraint.MinSize = Vector2.new(420, 300)
		modalSizeConstraint.MaxSize = Vector2.new(840, 540)
	end
	if applyInputAdaptiveLayout then
		applyInputAdaptiveLayout()
	end
end

local PANEL_RENDERERS: {[string]: (any) -> ()} = {
	Upgrades = Panels.RenderUpgrades,
	BlackMarket = Panels.RenderBlackMarket,
	Forge = Panels.RenderForge,
	Index = Panels.RenderIndex,
	Rebirth = Panels.RenderRebirth,
	Rewards = Panels.RenderRewards,
	Shop = Panels.RenderShop,
}

local hubTabButtons: {[string]: TextButton} = {}
local function updateHubTabVisuals()
	local showHub = IS_BASE_HUB_PANEL[activePanelName or ""] == true
	modalHubBar.Visible = showHub
	if showHub then
		modalBody.Position = UDim2.fromScale(0.025, 0.222)
		modalBody.Size = UDim2.fromScale(0.95, 0.748)
		for _, t in BASE_HUB_TABS do
			local tb = hubTabButtons[t.Id]
			if tb then
				local active = (activePanelName == t.Id)
				tb.BackgroundColor3 = active and t.Color or C.SURFACE_ALT
				tb.TextColor3 = active and C.TEXT_DARK or C.WHITE
				local st = tb:FindFirstChildOfClass("UIStroke")
				if st then
					st.Color = active and t.Color or C.OUTLINE
				end
			end
		end
	else
		modalBody.Position = UDim2.fromScale(0.025, 0.14)
		modalBody.Size = UDim2.fromScale(0.95, 0.83)
	end
end

local function renderActiveModal()
	if not activePanelName or not modalBackdrop.Visible then return end
	updateHubTabVisuals()
	local fn = PANEL_RENDERERS[activePanelName]
	if not fn then return end
	fn({
		ModalBody = modalBody,
		ModalTitleLbl = modalTitleLbl,
		State = state,
		MarketState = marketState,
		SmugglerSellMult = (smugglerState and smugglerState.Phase == "Active" and (tonumber(smugglerState.MarketMult) or 1)) or tonumber(marketState.SmugglerSellMult) or 1,
		SmugglerPhase = (smugglerState and tostring(smugglerState.Phase or "Idle")) or (state.IsPrivateServer and "Disabled" or "Idle"),
		GlobalCashMult = tonumber(eventState.GlobalCashMult) or tonumber(marketState.GlobalCashMult) or 1,
		GlobalCashEndsAt = tonumber(eventState.GlobalCashEndsAt) or 0,
		ActiveUpgradeCategory = activeUpgradeCategory,
		SetUpgradeCategory = function(cat: string) activeUpgradeCategory = cat end,
		ActiveIndexFilter = activeIndexFilter,
		SetIndexFilter = function(flt: string) activeIndexFilter = flt end,
		ActiveShopTab = activeShopTab,
		SetShopTab = function(tab: string) activeShopTab = tab end,
		RenderActiveModal = renderActiveModal,
		ShopAction = ShopAction,
		ActionRequest = ActionRequest,
	})
end

local function openPanel(panelId: string)
	clientBus:Fire("PlaySFX", "UIClick")
	if panelId == "BaseHub" or panelId == "Menu" then
		if modalBackdrop.Visible and IS_BASE_HUB_PANEL[activePanelName or ""] then
			activePanelName = nil
			modalBackdrop.Visible = false
			return
		end
		panelId = activeBaseHubTab
	end
	if activePanelName == panelId and modalBackdrop.Visible then
		activePanelName = nil
		modalBackdrop.Visible = false
		return
	end
	if IS_BASE_HUB_PANEL[panelId] then
		activeBaseHubTab = panelId
	end
	activePanelName = panelId
	modalBackdrop.Visible = true
	renderActiveModal()
end

openBaseHub = function()
	openPanel("BaseHub")
end

for _, tabDef in BASE_HUB_TABS do
	local tb = UIKit.MakeButton(modalHubBar, tabDef.Label, UDim2.new(0.238, 0, 1, 0), UDim2.new(), C.SURFACE_ALT, C.WHITE, C.OUTLINE, 12)
	tb.MouseButton1Click:Connect(function()
		if activePanelName ~= tabDef.Id then
			clientBus:Fire("PlaySFX", "UIClick")
			activeBaseHubTab = tabDef.Id
			activePanelName = tabDef.Id
			renderActiveModal()
		end
	end)
	hubTabButtons[tabDef.Id] = tb
end

local indexNavBtn: TextButton? = nil
for idx, item in NAV_ITEMS do
	local btn = UIKit.MakeButton(leftRail, item.Label, UDim2.fromScale(1, 1), UDim2.new(), C.DARK_BG, item.Color, item.Color)
	btn.LayoutOrder = idx
	btn.BackgroundTransparency = 0.16
	btn.MouseButton1Click:Connect(function()
		openPanel(item.Id)
	end)
	if item.Id == "Index" then
		indexNavBtn = btn
	end
end

-- ============================================================
-- 3. BOTTOM GADGET HOTBAR + RIGHT-THUMB MOBILE LOCK / SHOVE
-- ============================================================
local bottomBar = Instance.new("Frame")
bottomBar.Name = "BottomHotbar"
bottomBar.AnchorPoint = Vector2.new(0.5, 1)
bottomBar.Size = UDim2.fromScale(0.36, 0.112)
bottomBar.Position = UDim2.fromScale(0.5, 0.982)
bottomBar.BackgroundTransparency = 1
bottomBar.Parent = hudRoot
local bottomConstraint = Instance.new("UISizeConstraint")
bottomConstraint.MinSize = Vector2.new(300, 52)
bottomConstraint.MaxSize = Vector2.new(448, 72)
bottomConstraint.Parent = bottomBar

local hotLayout = Instance.new("UIListLayout")
hotLayout.FillDirection = Enum.FillDirection.Horizontal
hotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
hotLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
hotLayout.Padding = UDim.new(0.016, 0)
hotLayout.Parent = bottomBar

local HOTBAR_GADGETS = {
	{Id = "StunBaton", Key = "1", Label = "STUN", Color = C.CYAN},
	{Id = "OpticalCloak", Key = "2", Label = "CLOAK", Color = C.MAGENTA},
	{Id = "QuantumGrapple", Key = "3", Label = "GRAPPLE", Color = C.GOLD},
}

local gadgetCards: {[string]: {Btn: TextButton, Title: TextLabel, Sub: TextLabel, KeyBadge: TextLabel, Accent: Color3}} = {}
for _, g in HOTBAR_GADGETS do
	local b = UIKit.MakeButton(bottomBar, "", UDim2.fromScale(0.19, 0.92), UDim2.new(), C.DARK_BG, C.WHITE, C.OUTLINE)
	b.BackgroundTransparency = 0.16
	local keyBadge = UIKit.MakeLabel(b, "[" .. g.Key .. "]", UDim2.fromScale(0.45, 0.32), UDim2.fromScale(0.04, 0.04), g.Color, {AlignLeft = true, MinTextSize = 6, MaxTextSize = 13})
	local titleLbl = UIKit.MakeLabel(b, g.Label, UDim2.fromScale(0.94, 0.36), UDim2.fromScale(0.03, 0.34), C.WHITE, {MinTextSize = 6, MaxTextSize = 15})
	local sub = UIKit.MakeLabel(b, "LOCKED", UDim2.fromScale(0.94, 0.24), UDim2.fromScale(0.03, 0.72), C.TEXT_MUTED, {Bold = false, MinTextSize = 6, MaxTextSize = 11})

	b.MouseButton1Click:Connect(function()
		local cam = workspace.CurrentCamera
		UseGadget:FireServer(g.Id, cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1))
		local lv = (state.Upgrades and state.Upgrades[g.Id]) or 0
		if not isCarryingStolen and lv >= 1 and os.clock() >= (gadgetCooldownUntil[g.Id] or 0) then
			gadgetCooldownUntil[g.Id] = os.clock() + UpgradeConfig.GetEffectiveGadgetCooldown(g.Id, lv, state.OwnedPasses)
		end
	end)
	gadgetCards[g.Id] = {Btn = b, Title = titleLbl, Sub = sub, KeyBadge = keyBadge, Accent = g.Color}
end

local lockQuickBtn = UIKit.MakeButton(bottomBar, "[L]\nLOCK", UDim2.fromScale(0.175, 0.92), UDim2.new(), Color3.fromRGB(16, 48, 34), C.EMERALD, C.EMERALD)
lockQuickBtn.BackgroundTransparency = 0.14
lockQuickBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	ActionRequest:FireServer("LockShield")
end)

local dropQuickBtn = UIKit.MakeButton(bottomBar, "[G]\nDROP", UDim2.fromScale(0.165, 0.92), UDim2.new(), Color3.fromRGB(68, 20, 30), C.CRIMSON, C.CRIMSON)
dropQuickBtn.BackgroundTransparency = 0.14
dropQuickBtn.Visible = false
dropQuickBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	ActionRequest:FireServer("DropRelic")
end)

-- Right-thumb dedicated LOCK button for mobile touch screens (clears Jump button on far bottom-right)
local mobileLockBtn = UIKit.MakeButton(hudRoot, "LOCK", UDim2.fromScale(0.105, 0.132), UDim2.fromScale(0.825, 0.955), Color3.fromRGB(16, 48, 34), C.EMERALD, C.EMERALD, 16)
mobileLockBtn.Name = "MobileLockShieldBtn"
mobileLockBtn.AnchorPoint = Vector2.new(1, 1)
mobileLockBtn.BackgroundTransparency = 0.14
mobileLockBtn.Visible = false
local mobileLockConstraint = Instance.new("UISizeConstraint")
mobileLockConstraint.MinSize = Vector2.new(66, 52)
mobileLockConstraint.MaxSize = Vector2.new(92, 72)
mobileLockConstraint.Parent = mobileLockBtn
mobileLockBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	ActionRequest:FireServer("LockShield")
end)

-- Dedicated Dome EMP Shove / Thief Intercept button (right-thumb zone above Jump button on mobile)
local shoveBtn = UIKit.MakeButton(hudRoot, "", UDim2.fromScale(0.115, 0.142), UDim2.fromScale(0.975, 0.71), C.DARK_BG, C.CYAN, C.CYAN, 16)
shoveBtn.Name = "EMPShoveButton"
shoveBtn.AnchorPoint = Vector2.new(1, 1)
shoveBtn.BackgroundTransparency = 0.14
shoveBtn.Visible = false
local shoveConstraint = Instance.new("UISizeConstraint")
shoveConstraint.MinSize = Vector2.new(74, 58)
shoveConstraint.MaxSize = Vector2.new(108, 84)
shoveConstraint.Parent = shoveBtn
local shoveStroke = shoveBtn:FindFirstChildOfClass("UIStroke")
local shoveKeyLbl = UIKit.MakeLabel(shoveBtn, "[F]", UDim2.fromScale(0.86, 0.26), UDim2.fromScale(0.07, 0.06), C.CYAN, {MaxTextSize = 13})
local shoveTitleLbl = UIKit.MakeLabel(shoveBtn, "SHOVE", UDim2.fromScale(0.90, 0.36), UDim2.fromScale(0.05, 0.32), C.PURE_WHITE, {MaxTextSize = 18})
local shoveSubLbl = UIKit.MakeLabel(shoveBtn, "READY", UDim2.fromScale(0.90, 0.26), UDim2.fromScale(0.05, 0.68), C.EMERALD, {Bold = false, MaxTextSize = 12})

applyInputAdaptiveLayout = function()
	local touch = isTouchHudMode()
	for _, g in HOTBAR_GADGETS do
		local card = gadgetCards[g.Id]
		if card then
			if touch then
				card.KeyBadge.Visible = false
				card.Title.Position = UDim2.fromScale(0.04, 0.12)
				card.Title.Size = UDim2.fromScale(0.92, 0.44)
				card.Sub.Position = UDim2.fromScale(0.04, 0.60)
				card.Sub.Size = UDim2.fromScale(0.92, 0.30)
				card.Btn.Size = UDim2.fromScale(0.28, 0.94)
			else
				card.KeyBadge.Visible = true
				card.KeyBadge.Text = "[" .. g.Key .. "]"
				card.Title.Position = UDim2.fromScale(0.03, 0.34)
				card.Title.Size = UDim2.fromScale(0.94, 0.36)
				card.Sub.Position = UDim2.fromScale(0.03, 0.72)
				card.Sub.Size = UDim2.fromScale(0.94, 0.24)
				card.Btn.Size = UDim2.fromScale(0.19, 0.92)
			end
		end
	end
	lockQuickBtn.Visible = not touch
	mobileLockBtn.Visible = touch
	dropQuickBtn.Text = touch and "DROP" or "[G]\nDROP"
	dropQuickBtn.Size = touch and UDim2.fromScale(0.18, 0.94) or UDim2.fromScale(0.165, 0.92)
	if touch then
		shoveBtn.Position = UDim2.fromScale(0.975, 0.675)
		shoveKeyLbl.Visible = false
		shoveTitleLbl.Position = UDim2.fromScale(0.05, 0.16)
		shoveTitleLbl.Size = UDim2.fromScale(0.90, 0.44)
		shoveSubLbl.Position = UDim2.fromScale(0.05, 0.62)
		shoveSubLbl.Size = UDim2.fromScale(0.90, 0.28)
	else
		shoveBtn.Position = UDim2.fromScale(0.975, 0.71)
		shoveKeyLbl.Visible = true
		shoveKeyLbl.Text = "[F]"
		shoveTitleLbl.Position = UDim2.fromScale(0.05, 0.32)
		shoveTitleLbl.Size = UDim2.fromScale(0.90, 0.36)
		shoveSubLbl.Position = UDim2.fromScale(0.05, 0.68)
		shoveSubLbl.Size = UDim2.fromScale(0.90, 0.26)
	end
end
updateHudScale()

local function findNearestStolenThiefDist(myPos: Vector3): number
	local best = math.huge
	for _, other in Players:GetPlayers() do
		if other == player then continue end
		local oRoot = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if oRoot and oRoot:GetAttribute("CarryingStolen") == true then
			local d = (oRoot.Position - myPos).Magnitude
			if d < best then
				best = d
			end
		end
	end
	return best
end

local function tryTriggerEMPShove()
	if isCarryingStolen then return end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	local st = tsunamiState
	local inWave = st ~= nil and (st.Phase == "Telegraph" or st.Phase == "Active")
	local nearDome = inWave and (TsunamiConfig.FindNearestDomeWithin(root.Position, TsunamiConfig.Shove.UseRadius) ~= nil)
	local thiefDist = findNearestStolenThiefDist(root.Position)
	local hasRaidUtil = (state.OwnedPasses and state.OwnedPasses.RaidUtility == true)
	local maxInterceptDist = hasRaidUtil and 15.0 or 12.5
	if not nearDome and thiefDist > maxInterceptDist then return end
	if os.clock() < shoveCooldownUntil then return end
	shoveCooldownDuration = hasRaidUtil and (TsunamiConfig.Shove.CasterCooldown * 0.75) or TsunamiConfig.Shove.CasterCooldown
	shoveCooldownUntil = os.clock() + shoveCooldownDuration
	clientBus:Fire("PlaySFX", "UIClick")
	ActionRequest:FireServer("RequestEMPShove")
end

shoveBtn.MouseButton1Click:Connect(tryTriggerEMPShove)

local fuelFrame = Instance.new("Frame")
fuelFrame.AnchorPoint = Vector2.new(0.5, 1)
fuelFrame.Size = UDim2.fromScale(0.18, 0.024)
fuelFrame.Position = UDim2.fromScale(0.5, 0.85)
fuelFrame.BackgroundColor3 = C.DARK_BG
fuelFrame.Visible = false
fuelFrame.Parent = hudRoot
local fuelConstraint = Instance.new("UISizeConstraint")
fuelConstraint.MinSize = Vector2.new(160, 10)
fuelConstraint.MaxSize = Vector2.new(240, 16)
fuelConstraint.Parent = fuelFrame
UIKit.StyleCard(fuelFrame, C.CYAN, 7)
local fuelFill = Instance.new("Frame")
fuelFill.Size = UDim2.fromScale(1, 1)
fuelFill.BackgroundColor3 = C.CYAN
fuelFill.Parent = fuelFrame
UIKit.StyleCard(fuelFill, nil, 7)

-- ============================================================
-- 4. TOASTS, DE-RUST REVEAL & SAVE-MY-LOOT RESCUE MODAL
-- ============================================================
local toastStack = Instance.new("Frame")
toastStack.Name = "ToastStack"
toastStack.AnchorPoint = Vector2.new(0.5, 0)
toastStack.Size = UDim2.fromScale(0.42, 0.25)
toastStack.Position = UDim2.fromScale(0.5, 0.172)
toastStack.BackgroundTransparency = 1
toastStack.ZIndex = 20
toastStack.Parent = hudRoot
local toastConstraint = Instance.new("UISizeConstraint")
toastConstraint.MinSize = Vector2.new(300, 120)
toastConstraint.MaxSize = Vector2.new(540, 195)
toastConstraint.Parent = toastStack
local toastLayout = Instance.new("UIListLayout")
toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
toastLayout.Padding = UDim.new(0.03, 0)
toastLayout.Parent = toastStack

local TOAST_COLORS = {Success = C.EMERALD, Warning = C.CRIMSON, Banner = C.GOLD, Secret = C.MAGENTA}
local function pushToast(msg: string, kind: string?, duration: number?)
	local col = (kind and TOAST_COLORS[kind]) or C.CYAN
	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromScale(1, kind == "Secret" and 0.26 or 0.19)
	pill.BackgroundColor3 = C.DARK_BG
	pill.BackgroundTransparency = 0.14
	pill.ZIndex = 21
	pill.Parent = toastStack
	local pillConstraint = Instance.new("UISizeConstraint")
	pillConstraint.MinSize = Vector2.new(0, kind == "Secret" and 34 or 28)
	pillConstraint.MaxSize = Vector2.new(9999, kind == "Secret" and 48 or 38)
	pillConstraint.Parent = pill
	UIKit.StyleCard(pill, col, 10, 1.6)
	local lbl = UIKit.MakeLabel(pill, msg, UDim2.fromScale(0.94, 0.84), UDim2.fromScale(0.03, 0.08), col, {Wrapped = true, ZIndex = 22, MaxTextSize = 16})

	task.delay(duration or 3.5, function()
		if pill and pill.Parent then
			TweenService:Create(pill, TweenInfo.new(0.30, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {BackgroundTransparency = 1}):Play()
			TweenService:Create(lbl, TweenInfo.new(0.30, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {TextTransparency = 1}):Play()
			task.wait(0.34)
			if pill then pill:Destroy() end
		end
	end)
end

-- Coordinated top-center vertical stack: WavePill -> ZoneBadge -> SmugglerPill -> HarborAlertBanner -> ToastStack
local harborAlertBanner = Instance.new("Frame")
harborAlertBanner.Name = "HarborAlertBanner"
harborAlertBanner.AnchorPoint = Vector2.new(0.5, 0)
harborAlertBanner.Size = UDim2.fromScale(0.46, 0.072)
harborAlertBanner.Position = UDim2.fromScale(0.5, 0.092)
harborAlertBanner.BackgroundColor3 = C.DARK_BG
harborAlertBanner.BackgroundTransparency = 0.10
harborAlertBanner.Visible = false
harborAlertBanner.ZIndex = 26
harborAlertBanner.Parent = hudRoot
local harborAlertConstraint = Instance.new("UISizeConstraint")
harborAlertConstraint.MinSize = Vector2.new(310, 40)
harborAlertConstraint.MaxSize = Vector2.new(580, 56)
harborAlertConstraint.Parent = harborAlertBanner
UIKit.StyleCard(harborAlertBanner, C.CRIMSON, 12, 1.8)
local harborAlertStroke = harborAlertBanner:FindFirstChildOfClass("UIStroke") :: UIStroke
local harborAlertBar = Instance.new("Frame")
harborAlertBar.Size = UDim2.fromScale(0.014, 0.72)
harborAlertBar.Position = UDim2.fromScale(0.016, 0.14)
harborAlertBar.BackgroundColor3 = C.CRIMSON
harborAlertBar.BorderSizePixel = 0
harborAlertBar.ZIndex = 27
harborAlertBar.Parent = harborAlertBanner
local harborAlertBarCorner = Instance.new("UICorner")
harborAlertBarCorner.CornerRadius = UDim.new(0, 4)
harborAlertBarCorner.Parent = harborAlertBar
local harborAlertLbl = UIKit.MakeLabel(
	harborAlertBanner,
	"",
	UDim2.fromScale(0.93, 0.84),
	UDim2.fromScale(0.045, 0.08),
	C.PURE_WHITE,
	{Wrapped = true, ZIndex = 27, MinTextSize = 10, MaxTextSize = 20}
)

local emergencyShieldQuickBtn = UIKit.MakeButton(
	harborAlertBanner,
	"LOCK SHIELD\n39 R$",
	UDim2.fromScale(0.255, 0.78),
	UDim2.fromScale(0.73, 0.11),
	C.EMERALD,
	C.TEXT_DARK,
	C.EMERALD,
	28
)
emergencyShieldQuickBtn.Name = "EmergencyShieldQuickBtn"
emergencyShieldQuickBtn.Visible = false
emergencyShieldQuickBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	emergencyShieldQuickBtn.Visible = false
	ShopAction:FireServer("BuyProduct", "EmergencyShield")
end)

local bannerTargetShowY = 0.114
local bannerTargetHideY = 0.082

updateTopCenterStackLayout = function()
	local cursorY = 0.114
	if zoneBadgeVisible then
		shelterStatusPill.Position = UDim2.fromScale(0.5, cursorY)
		cursorY += 0.045
	end
	if smugglerPillVisible then
		smugglerPill.Position = UDim2.fromScale(0.5, cursorY)
		cursorY += 0.052
	end
	bannerTargetShowY = cursorY
	bannerTargetHideY = math.max(0.08, cursorY - 0.032)
	if harborAlertBanner.Visible then
		harborAlertBanner.Position = UDim2.fromScale(0.5, bannerTargetShowY)
		cursorY += 0.082
	end
	toastStack.Position = UDim2.fromScale(0.5, cursorY)
end
updateTopCenterStackLayout()

local function getBannerShowPos(): UDim2
	return UDim2.fromScale(0.5, bannerTargetShowY)
end

local function getBannerHidePos(): UDim2
	return UDim2.fromScale(0.5, bannerTargetHideY)
end

local function showHarborAlertBanner(payload: any)
	if typeof(payload) ~= "table" then return end
	local kind = tostring(payload.Kind or "")
	local actor = tostring(payload.Actor or "Raider")
	local baseIdx = math.floor(tonumber(payload.BaseIndex) or 0)
	local rarity = tostring(payload.Rarity or "Legendary")
	local isOwnerAlert = (kind == "OwnerRaidAlert" or kind == "OwnerBreachAlert")
	local now = os.clock()

	-- Prevent generic BreachWindow broadcast from overwriting owner's EmergencyShield alert
	if kind == "BreachWindow" and baseIdx > 0 and baseIdx == tonumber(state.BaseIndex) and (now - lastOwnerBreachBannerAt) < 4.5 then
		return
	end

	local text = ""
	local accent = C.CRIMSON
	local sfxCue = "WindowBreach"
	if kind == "OwnerRaidAlert" then
		local rName = tostring(payload.RelicName or "Relic")
		text = isTouchHudMode()
			and string.format("🚨 VAULT RAID! %s STOLE %s! INTERCEPT OR LOCK!", actor, rName)
			or string.format("🚨 VAULT RAID! %s STOLE %s! HIT [1]/[F] OR LOCK!", actor, rName)
		accent = Color3.fromRGB(255, 42, 68)
		sfxCue = "ImpactHit"
	elseif kind == "OwnerBreachAlert" then
		text = string.format("🚨 2F BREACH! %s SHATTERED YOUR WINDOW! LOCK SHIELD!", actor)
		accent = Color3.fromRGB(255, 42, 68)
		sfxCue = "WindowBreach"
		lastOwnerBreachBannerAt = now
	elseif kind == "BreachWindow" then
		text = string.format("🚨 %s SHATTERED BASE #%d 2F WINDOW!", actor, baseIdx)
		accent = Color3.fromRGB(255, 58, 78)
		sfxCue = "WindowBreach"
	elseif kind == "HighValueSteal" then
		text = string.format("💎 %s STOLE A %s FROM BASE #%d!", actor, string.upper(rarity), baseIdx)
		accent = GameConfig.RarityColors[rarity] or C.GOLD
		sfxCue = "BountyAlert"
	else
		return
	end

	local sig = kind .. ":" .. actor .. ":" .. tostring(baseIdx)
	if (now - (lastHarborAlertBySig[sig] or 0)) < 3.5 then
		return
	end
	if not isOwnerAlert and rarity ~= "Secret" and (now - lastHarborAlertAt) < 1.2 then
		return
	end
	lastHarborAlertBySig[sig] = now
	lastHarborAlertAt = now

	harborAlertToken += 1
	local tok = harborAlertToken

	if isOwnerAlert then
		harborAlertBanner.Size = UDim2.fromScale(0.54, 0.076)
		harborAlertConstraint.MinSize = Vector2.new(330, 44)
		harborAlertConstraint.MaxSize = Vector2.new(640, 58)
		harborAlertLbl.Size = UDim2.fromScale(0.67, 0.84)
		emergencyShieldQuickBtn.Visible = true
	else
		harborAlertBanner.Size = UDim2.fromScale(0.46, 0.072)
		harborAlertConstraint.MinSize = Vector2.new(310, 40)
		harborAlertConstraint.MaxSize = Vector2.new(580, 56)
		harborAlertLbl.Size = UDim2.fromScale(0.93, 0.84)
		emergencyShieldQuickBtn.Visible = false
	end

	harborAlertLbl.Text = text
	harborAlertLbl.TextColor3 = C.PURE_WHITE
	harborAlertStroke.Color = accent
	harborAlertBar.BackgroundColor3 = accent
	harborAlertBanner.Position = getBannerHidePos()
	harborAlertBanner.Visible = true
	if updateTopCenterStackLayout then updateTopCenterStackLayout() end

	TweenService:Create(
		harborAlertBanner,
		TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{Position = getBannerShowPos()}
	):Play()
	clientBus:Fire("PlaySFX", sfxCue)

	local dur = isOwnerAlert
		and math.clamp(tonumber(payload.Duration) or 5.0, 4.5, 5.5)
		or math.clamp(tonumber(payload.Duration) or 3.8, 3.5, 4.0)
	task.delay(dur, function()
		if harborAlertToken ~= tok then return end
		local outTween = TweenService:Create(
			harborAlertBanner,
			TweenInfo.new(0.20, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
			{Position = getBannerHidePos()}
		)
		outTween:Play()
		task.wait(0.22)
		if harborAlertToken == tok then
			harborAlertBanner.Visible = false
			emergencyShieldQuickBtn.Visible = false
			if updateTopCenterStackLayout then updateTopCenterStackLayout() end
		end
	end)
end

-- Lightweight Collection Index Unlock Toast (right side below SFX/Bounty, click to open Index)
local function getCollectionToastY(): number
	return bountyCard.Visible and 0.238 or 0.080
end

local colToastBtn = Instance.new("TextButton")
colToastBtn.Name = "CollectionUnlockToast"
colToastBtn.AnchorPoint = Vector2.new(1, 0)
colToastBtn.Size = UDim2.fromScale(0.23, 0.086)
colToastBtn.Position = UDim2.fromScale(1.24, 0.080)
colToastBtn.BackgroundColor3 = C.DARK_BG
colToastBtn.BackgroundTransparency = 0.10
colToastBtn.Text = ""
colToastBtn.AutoButtonColor = true
colToastBtn.Visible = false
colToastBtn.ZIndex = 28
colToastBtn.Parent = hudRoot
local colToastConstraint = Instance.new("UISizeConstraint")
colToastConstraint.MinSize = Vector2.new(204, 48)
colToastConstraint.MaxSize = Vector2.new(296, 64)
colToastConstraint.Parent = colToastBtn
UIKit.StyleCard(colToastBtn, C.CYAN, 12, 1.8)
local colToastStroke = colToastBtn:FindFirstChildOfClass("UIStroke") :: UIStroke
local colToastHeader = UIKit.MakeLabel(colToastBtn, "INDEX UNLOCKED!", UDim2.fromScale(0.92, 0.30), UDim2.fromScale(0.04, 0.08), C.CYAN, {AlignLeft = true, ZIndex = 29, MinTextSize = 7, MaxTextSize = 13})
local colToastTitle = UIKit.MakeLabel(colToastBtn, "", UDim2.fromScale(0.92, 0.34), UDim2.fromScale(0.04, 0.34), C.PURE_WHITE, {AlignLeft = true, ZIndex = 29, MinTextSize = 8, MaxTextSize = 16})
local colToastSub = UIKit.MakeLabel(colToastBtn, "", UDim2.fromScale(0.92, 0.26), UDim2.fromScale(0.04, 0.68), C.EMERALD, {AlignLeft = true, Bold = false, ZIndex = 29, MinTextSize = 7, MaxTextSize = 13})

colToastBtn.MouseButton1Click:Connect(function()
	colToastBtn.Visible = false
	if activePanelName ~= "Index" or not modalBackdrop.Visible then
		openPanel("Index")
	end
end)

local function showCollectionUnlockToast(info: any)
	if typeof(info) ~= "table" then return end
	local rCol = GameConfig.RarityColors[tostring(info.Rarity or "Common")] or C.CYAN
	local msText = info.MilestoneLabel and (" · " .. tostring(info.MilestoneLabel)) or ""
	colToastStroke.Color = rCol
	colToastHeader.Text = string.format("★ INDEX UNLOCKED · %d%%", math.floor(tonumber(info.Percent) or 0))
	colToastHeader.TextColor3 = info.MilestoneLabel and C.GOLD or rCol
	colToastTitle.Text = string.format("%s [%s]", tostring(info.RelicName or "Relic"), tostring(info.VariantLabel or "Standard"))
	colToastSub.Text = string.format("(%d/%d) +%.2fx Cash%s", math.floor(tonumber(info.UnlockedCount) or 0), math.floor(tonumber(info.TargetEntries) or 100), tonumber(info.IncomeBonus) or 0, msText)

	collectionToastToken += 1
	local tok = collectionToastToken
	local y = getCollectionToastY()
	colToastBtn.Position = UDim2.fromScale(1.24, y)
	colToastBtn.Visible = true
	TweenService:Create(
		colToastBtn,
		TweenInfo.new(0.20, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{Position = UDim2.fromScale(0.988, y)}
	):Play()

	task.delay(3.4, function()
		if collectionToastToken ~= tok then return end
		TweenService:Create(
			colToastBtn,
			TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
			{Position = UDim2.fromScale(1.24, getCollectionToastY())}
		):Play()
		task.wait(0.20)
		if collectionToastToken == tok then
			colToastBtn.Visible = false
		end
	end)
end

VFXEvent.OnClientEvent:Connect(function(kind: string, arg1: any)
	if kind == "HarborAlertBanner" and typeof(arg1) == "table" then
		showHarborAlertBanner(arg1)
	elseif kind == "CollectionUnlock" and typeof(arg1) == "table" then
		showCollectionUnlockToast(arg1)
	end
end)

local function isDuplicateWaveTelegraphToast(msg: string): boolean
	return (string.find(msg, "EMP SWEEP (", 1, true) ~= nil
		or string.find(msg, "BLACKOUT PURGE (", 1, true) ~= nil
		or string.find(msg, "OVERDRIVE SCAN (", 1, true) ~= nil)
		and string.find(msg, "IN 5s!", 1, true) ~= nil
end

Notify.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) == "table" and payload.Text then
		local txt = tostring(payload.Text)
		-- Suppress duplicate wave telegraph broadcast (merged into top TsunamiWavePill)
		if isDuplicateWaveTelegraphToast(txt) then
			return
		end
		pushToast(txt, payload.Kind, payload.Duration)
	end
end)

local revealCard = Instance.new("Frame")
revealCard.Name = "RevealCard"
revealCard.AnchorPoint = Vector2.new(0.5, 0.5)
revealCard.Size = UDim2.fromScale(0.32, 0.26)
revealCard.Position = UDim2.fromScale(0.5, 0.36)
revealCard.BackgroundColor3 = C.DARK_BG
revealCard.BackgroundTransparency = 0.10
revealCard.Visible = false
revealCard.ZIndex = 30
revealCard.Parent = hudRoot
local revealConstraint = Instance.new("UISizeConstraint")
revealConstraint.MinSize = Vector2.new(280, 136)
revealConstraint.MaxSize = Vector2.new(410, 190)
revealConstraint.Parent = revealCard
UIKit.StyleCard(revealCard, C.GOLD, 16, 1.8)

UIKit.MakeLabel(revealCard, "DE-RUST COMPLETE!", UDim2.fromScale(0.92, 0.22), UDim2.fromScale(0.04, 0.06), C.CYAN, {ZIndex = 31, MaxTextSize = 22})
local revName = UIKit.MakeLabel(revealCard, "Cyber Pulse Relic", UDim2.fromScale(0.92, 0.30), UDim2.fromScale(0.04, 0.28), C.GOLD, {ZIndex = 31, MaxTextSize = 26})
local revMut = UIKit.MakeLabel(revealCard, "[Neon]  |  +$15/s", UDim2.fromScale(0.92, 0.22), UDim2.fromScale(0.04, 0.58), C.EMERALD, {ZIndex = 31, MaxTextSize = 20})
local revFooter = UIKit.MakeLabel(revealCard, "Auto-placed on Pedestal #1! Step on the green pad!", UDim2.fromScale(0.92, 0.16), UDim2.fromScale(0.04, 0.80), C.WHITE, {Bold = false, Wrapped = true, ZIndex = 31, MaxTextSize = 15})

local rescueCard = Instance.new("Frame")
rescueCard.Name = "RescueCard"
rescueCard.AnchorPoint = Vector2.new(0.5, 0.5)
rescueCard.Size = UDim2.fromScale(0.32, 0.25)
rescueCard.Position = UDim2.fromScale(0.5, 0.62)
rescueCard.BackgroundColor3 = Color3.fromRGB(24, 12, 20)
rescueCard.BackgroundTransparency = 0.08
rescueCard.Visible = false
rescueCard.ZIndex = 35
rescueCard.Parent = hudRoot
local rescueConstraint = Instance.new("UISizeConstraint")
rescueConstraint.MinSize = Vector2.new(280, 132)
rescueConstraint.MaxSize = Vector2.new(410, 184)
rescueConstraint.Parent = rescueCard
UIKit.StyleCard(rescueCard, C.CRIMSON, 16, 1.8)

UIKit.MakeLabel(rescueCard, "HIGH-RARITY LOOT DROPPED!", UDim2.fromScale(0.92, 0.22), UDim2.fromScale(0.04, 0.06), C.CRIMSON, {ZIndex = 36, MaxTextSize = 21})
local resInfo = UIKit.MakeLabel(rescueCard, "Keep Relics & warp to Harbor (49 R$)", UDim2.fromScale(0.92, 0.22), UDim2.fromScale(0.04, 0.30), C.WHITE, {Bold = false, Wrapped = true, ZIndex = 36, MaxTextSize = 16})
local rescueBarBg = Instance.new("Frame")
rescueBarBg.Name = "RescueCountdownTrack"
rescueBarBg.Size = UDim2.fromScale(0.92, 0.065)
rescueBarBg.Position = UDim2.fromScale(0.04, 0.54)
rescueBarBg.BackgroundColor3 = Color3.fromRGB(48, 24, 34)
rescueBarBg.BorderSizePixel = 0
rescueBarBg.ZIndex = 36
rescueBarBg.Parent = rescueCard
Instance.new("UICorner", rescueBarBg).CornerRadius = UDim.new(1, 0)
local rescueBarFill = Instance.new("Frame")
rescueBarFill.Name = "RescueCountdownFill"
rescueBarFill.Size = UDim2.fromScale(1, 1)
rescueBarFill.BackgroundColor3 = C.CRIMSON
rescueBarFill.BorderSizePixel = 0
rescueBarFill.ZIndex = 37
rescueBarFill.Parent = rescueBarBg
Instance.new("UICorner", rescueBarFill).CornerRadius = UDim.new(1, 0)

local resBtn = UIKit.MakeButton(rescueCard, "KEEP RELICS (49 R$) · 5s", UDim2.fromScale(0.60, 0.29), UDim2.fromScale(0.04, 0.64), C.EMERALD, C.TEXT_DARK, C.EMERALD, 36)
local resSkip = UIKit.MakeButton(rescueCard, "SKIP", UDim2.fromScale(0.28, 0.29), UDim2.fromScale(0.68, 0.64), C.SURFACE_ALT, C.WHITE, C.OUTLINE, 36)

resBtn.MouseButton1Click:Connect(function()
	rescueToken += 1
	rescueCard.Visible = false
	ShopAction:FireServer("BuyProduct", "KeepRelics")
end)
resSkip.MouseButton1Click:Connect(function()
	rescueToken += 1
	rescueCard.Visible = false
end)

SaveLootPrompt.OnClientEvent:Connect(function(info: any)
	if typeof(info) ~= "table" then return end
	local dur = math.max(1.0, tonumber(info.Duration) or GameConfig.KeepRelicsWindowSeconds)
	local price = math.floor(tonumber(info.PriceRobux) or GameConfig.DevProducts.KeepRelics.PriceRobux)
	local count = math.max(1, math.floor(tonumber(info.Count) or 1))
	local rarity = tostring(info.Rarity or "Epic")
	local rName = tostring(info.RelicName or "Relic")
	if count > 1 then
		resInfo.Text = string.format("Keep %d relics (incl. %s %s) & warp to Harbor!", count, rarity, rName)
	else
		resInfo.Text = string.format("Keep %s (%s) & warp to Harbor!", rName, rarity)
	end

	rescueToken += 1
	local tok = rescueToken
	local deadline = os.clock() + dur
	rescueBarFill.Size = UDim2.fromScale(1, 1)
	resBtn.Text = string.format("KEEP RELICS (%d R$) · %ds", price, math.ceil(dur))
	rescueCard.Visible = true

	task.spawn(function()
		while rescueToken == tok do
			local rem = deadline - os.clock()
			if rem <= 0 then
				rescueCard.Visible = false
				break
			end
			rescueBarFill.Size = UDim2.fromScale(math.clamp(rem / dur, 0, 1), 1)
			resBtn.Text = string.format("KEEP RELICS (%d R$) · %ds", price, math.max(1, math.ceil(rem)))
			task.wait(0.1)
		end
	end)
end)

-- ============================================================
-- 5. STATE SYNC & REAL-TIME HUD UPDATES
-- ============================================================
local STEP_HINTS = {
	[1] = "FOLLOW BEAM: Grab Starter Relic 25 studs ahead (dodge Patrol Guard)!",
	[2] = "CARRYING CONTRABAND: Run back to your Base 3s Scanner!",
	[3] = "SCANNED! Place on Pedestal #1 & collect Cash!",
	[4] = "STEP ON THE GREEN PAD in front of Pedestal #1!",
	[5] = "JOG ON YOUR SPEED TREADMILL (FREE!) or Buy Speed Lv.1!",
	[6] = "VENTURE NORTH into Sector 2 or Raid Rivals!",
}

local function updateShieldPillDisplay(now: number)
	local nRem = math.max(0, newbieEndsAtClient - now)
	local sRem = math.max(0, shieldEndsAtClient - now)
	local lockStrokeDesktop = lockQuickBtn:FindFirstChildOfClass("UIStroke")
	local lockStrokeMobile = mobileLockBtn:FindFirstChildOfClass("UIStroke")
	if nRem > 0 then
		if nRem <= 30 then
			local flash = (math.floor(now * 4) % 2) == 0
			shieldStatusLbl.Text = "NEWBIE: " .. FormatUtil.Time(nRem)
			shieldStatusLbl.TextColor3 = flash and C.CRIMSON or C.GOLD
			if rightPillStroke then rightPillStroke.Color = flash and C.CRIMSON or C.GOLD end
		else
			shieldStatusLbl.Text = "NEWBIE: " .. FormatUtil.Time(nRem)
			shieldStatusLbl.TextColor3 = C.CYAN
			if rightPillStroke then rightPillStroke.Color = C.CYAN end
		end
		lockQuickBtn.BackgroundColor3 = Color3.fromRGB(16, 42, 62)
		lockQuickBtn.TextColor3 = C.CYAN
		if lockStrokeDesktop then lockStrokeDesktop.Color = C.CYAN end
		mobileLockBtn.BackgroundColor3 = Color3.fromRGB(16, 42, 62)
		mobileLockBtn.TextColor3 = C.CYAN
		if lockStrokeMobile then lockStrokeMobile.Color = C.CYAN end
	elseif sRem > 0 then
		shieldStatusLbl.Text = "SHIELD: " .. math.ceil(sRem) .. "s"
		shieldStatusLbl.TextColor3 = C.EMERALD
		if rightPillStroke then rightPillStroke.Color = C.EMERALD end
		lockQuickBtn.BackgroundColor3 = Color3.fromRGB(16, 48, 34)
		lockQuickBtn.TextColor3 = C.EMERALD
		if lockStrokeDesktop then lockStrokeDesktop.Color = C.EMERALD end
		mobileLockBtn.BackgroundColor3 = Color3.fromRGB(16, 48, 34)
		mobileLockBtn.TextColor3 = C.EMERALD
		if lockStrokeMobile then lockStrokeMobile.Color = C.EMERALD end
	else
		shieldStatusLbl.Text = "UNLOCKED"
		shieldStatusLbl.TextColor3 = C.CRIMSON
		if rightPillStroke then rightPillStroke.Color = C.CRIMSON end
		lockQuickBtn.BackgroundColor3 = Color3.fromRGB(68, 20, 30)
		lockQuickBtn.TextColor3 = C.CRIMSON
		if lockStrokeDesktop then lockStrokeDesktop.Color = C.CRIMSON end
		mobileLockBtn.BackgroundColor3 = Color3.fromRGB(68, 20, 30)
		mobileLockBtn.TextColor3 = C.CRIMSON
		if lockStrokeMobile then lockStrokeMobile.Color = C.CRIMSON end
	end
end

local function refreshHUD()
	cashLbl.Text = FormatUtil.Cash(state.Coins or 0)
	incomeLbl.Text = "+" .. FormatUtil.Cash(state.IncomePerSec or 0) .. "/s"
	local spdLv = (state.Upgrades and state.Upgrades.Speed) or 0
	friendLbl.Text = string.format("SPD %d | R%d", spdLv, state.RebirthLevel or 0)

	updateShieldPillDisplay(os.clock())

	for _, g in HOTBAR_GADGETS do
		local card = gadgetCards[g.Id]
		if card then
			local lv = (state.Upgrades and state.Upgrades[g.Id]) or 0
			local bStroke = card.Btn:FindFirstChildOfClass("UIStroke")
			if isCarryingStolen then
				card.Sub.Text = "HEIST LOCK"
				card.Sub.TextColor3 = C.CRIMSON
				if bStroke then bStroke.Color = C.CRIMSON end
			elseif lv >= 1 then
				card.Sub.Text = "LV." .. lv .. " READY"
				card.Sub.TextColor3 = C.EMERALD
				if bStroke then bStroke.Color = card.Accent end
			else
				card.Sub.Text = "LOCKED"
				card.Sub.TextColor3 = C.TEXT_MUTED
				if bStroke then bStroke.Color = C.OUTLINE end
			end
		end
	end

	if applyInputAdaptiveLayout then
		applyInputAdaptiveLayout()
	end
	fuelFrame.Visible = ((state.Upgrades and state.Upgrades.Jetpack) or 0) >= 1
	if indexNavBtn then
		local pct = math.floor(tonumber(state.CollectionPercent) or 0)
		indexNavBtn.Text = (pct > 0) and string.format("INDEX %d%%", pct) or "INDEX"
	end
	renderActiveModal()
end

StateSync.OnClientEvent:Connect(function(newState: any)
	if typeof(newState) == "table" then
		state = newState
		local now = os.clock()
		newbieEndsAtClient = now + (tonumber(state.NewbieRemaining) or 0)
		shieldEndsAtClient = now + (tonumber(state.ShieldRemaining) or 0)
		refreshHUD()
	end
end)

MarketSync.OnClientEvent:Connect(function(snap: any)
	if typeof(snap) == "table" then
		marketState = snap
		if activePanelName == "BlackMarket" and modalBackdrop.Visible then
			renderActiveModal()
		end
	end
end)

GlobalEventSync.OnClientEvent:Connect(function(ev: any)
	if typeof(ev) ~= "table" then return end
	eventState = ev
	if typeof(ev.Smuggler) == "table" then
		smugglerState = ev.Smuggler
	end
	if (activePanelName == "BlackMarket" or activePanelName == "Shop") and modalBackdrop.Visible then
		renderActiveModal()
	end
end)

DayNightSync.OnClientEvent:Connect(function(dn: any)
	if typeof(dn) ~= "table" then return end
	dayNightState = dn
end)

TsunamiSync.OnClientEvent:Connect(function(ts: any)
	if typeof(ts) ~= "table" then return end
	tsunamiState = ts
end)

ShelterStateSync.OnClientEvent:Connect(function(map: any)
	if typeof(map) ~= "table" then return end
	shelterStates = map
end)

BountySync.OnClientEvent:Connect(function(bs: any)
	if typeof(bs) ~= "table" then return end
	bountyState = bs
end)

clientBus.Event:Connect(function(cmd: string, a: any)
	if cmd == "OpenPanel" or cmd == "TogglePanel" then
		if typeof(a) == "string" then openPanel(a) end
	elseif cmd == "CarriedCountChanged" then
		dropQuickBtn.Visible = (tonumber(a) or 0) > 0
	elseif cmd == "CarryingStolenChanged" then
		isCarryingStolen = (a == true)
		refreshHUD()
	elseif cmd == "PreferredInputChanged" then
		preferredInputMode = tostring(a)
		if applyInputAdaptiveLayout then
			applyInputAdaptiveLayout()
		end
		refreshHUD()
	elseif cmd == "TriggerEMPShove" then
		tryTriggerEMPShove()
	elseif cmd == "EMPShoveCooldown" then
		local sec = tonumber(a) or TsunamiConfig.Shove.CasterCooldown
		shoveCooldownDuration = sec
		shoveCooldownUntil = os.clock() + sec
	elseif cmd == "AudioMuteChanged" then
		local muted = (a == true)
		audioMuteBtn.Text = muted and "MUTE" or "SFX"
		audioMuteBtn.TextColor3 = muted and C.CRIMSON or C.EMERALD
		if audioStroke then
			audioStroke.Color = muted and C.CRIMSON or C.EMERALD
		end
	elseif cmd == "DeRustReveal" and typeof(a) == "table" then
		local rCol = GameConfig.RarityColors[a.Rarity] or C.CYAN
		revName.Text = tostring(a.RelicName) .. " (" .. tostring(a.Rarity) .. ")"
		revName.TextColor3 = rCol
		revMut.Text = string.format("%s  |  +%s/s", tostring(a.Mutations or ""), FormatUtil.Cash(tonumber(a.Income) or 0))
		revFooter.Text = (tonumber(a.AutoPlacedSlot) or 0) > 0
			and ("Auto-placed on Pedestal #" .. tostring(a.AutoPlacedSlot) .. "! Step on the green pad!")
			or "Added to Inventory! Open Black Market or place on a Pedestal!"
		revealCard.Visible = true
		task.delay(4.0, function()
			revealCard.Visible = false
		end)
	end
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	if (now - lastShieldHudTick) >= 0.25 then
		lastShieldHudTick = now
		updateShieldPillDisplay(now)
	end
	for _, g in HOTBAR_GADGETS do
		local card = gadgetCards[g.Id]
		local lv = (state.Upgrades and state.Upgrades[g.Id]) or 0
		if card and lv >= 1 then
			if isCarryingStolen then
				if card.Sub.Text ~= "HEIST LOCK" then
					card.Sub.Text = "HEIST LOCK"
					card.Sub.TextColor3 = C.CRIMSON
				end
			else
				local rem = (gadgetCooldownUntil[g.Id] or 0) - now
				if rem > 0.05 then
					card.Sub.Text = string.format("CD %.1fs", rem)
					card.Sub.TextColor3 = C.GOLD
				elseif card.Sub.Text ~= ("LV." .. lv .. " READY") then
					card.Sub.Text = "LV." .. lv .. " READY"
					card.Sub.TextColor3 = C.EMERALD
				end
			end
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?

	-- Animate Electronic Black Market Bounty Price Tag across the entire formal map
	local bountyAmt = tonumber(bountyState.Bounty) or 0
	bountyCard.Visible = bountyAmt > 0
	if bountyAmt > 0 then
		local tier = BountyConfig.GetTierForBounty(bountyAmt)
		if tier then
			local pulseOn = (math.floor(now * (bountyAmt >= 15000 and 8 or 4)) % 2) == 0
			local activeCol = pulseOn and tier.Color or tier.Accent
			bountyStroke.Color = activeCol
			bountyTagLbl.Text = (bountyState.IsTopTarget and "#1 " or "") .. tier.Tag
			bountyTagLbl.TextColor3 = tier.Color
			bountyAmtLbl.Text = FormatUtil.Cash(bountyAmt)
			bountyCutLbl.Text = string.format("+%d%% BM CUT", math.floor(tier.StreetCut * 100 + 0.5))

			local inSafe = root ~= nil and root.Position.Z >= -2
			launderBtn.Visible = inSafe
			bountyHintLbl.Visible = not inSafe
			if inSafe then
				local washVal = tonumber(bountyState.LaunderPayout) or math.max(50, math.floor(bountyAmt * BountyConfig.LaunderRate))
				launderBtn.Text = "LAUNDER 40% (+" .. FormatUtil.Cash(washVal) .. ")"
				bountyRightStatusLbl.Text = "SAFE ZONE"
				bountyRightStatusLbl.TextColor3 = C.EMERALD
			elseif bountyState.CloakJammed then
				bountyRightStatusLbl.Text = "CLOAK JAM"
				bountyRightStatusLbl.TextColor3 = C.CYAN
			elseif (tonumber(bountyState.ActiveDrones) or 0) > 0 then
				bountyRightStatusLbl.Text = tostring(bountyState.ActiveDrones) .. (bountyState.ActiveDrones == 1 and " DRONE" or " DRONES")
				bountyRightStatusLbl.TextColor3 = C.CRIMSON
			else
				bountyRightStatusLbl.Text = "TRACKED"
				bountyRightStatusLbl.TextColor3 = C.GOLD
			end
		end
	end

	local inWave = (tsunamiState ~= nil and (tsunamiState.Phase == "Telegraph" or tsunamiState.Phase == "Active"))
	local nearDome = (root ~= nil and TsunamiConfig.FindNearestDomeWithin(root.Position, TsunamiConfig.Shove.UseRadius) ~= nil)
	local thiefDist = (root ~= nil and not isCarryingStolen) and findNearestStolenThiefDist(root.Position) or math.huge
	local nearThief = (not isCarryingStolen) and (thiefDist <= 24)
	local shoveCdRem = math.max(0, shoveCooldownUntil - now)
	local showShove = (not isCarryingStolen) and ((inWave and (nearDome or shoveCdRem > 0.05)) or nearThief)
	shoveBtn.Visible = showShove
	if showShove then
		if shoveCdRem > 0.05 then
			shoveBtn.BackgroundColor3 = C.CARD_BG
			if shoveStroke then shoveStroke.Color = C.GOLD end
			shoveTitleLbl.Text = nearThief and "INTERCEPT" or "SHOVE"
			shoveTitleLbl.TextColor3 = Color3.fromRGB(190, 200, 220)
			shoveSubLbl.Text = string.format("CD %.1fs", shoveCdRem)
			shoveSubLbl.TextColor3 = C.GOLD
		elseif nearThief and not nearDome then
			local hitRange = (state.OwnedPasses and state.OwnedPasses.RaidUtility == true) and 13.5 or 11.0
			local inHitRange = thiefDist <= hitRange
			shoveBtn.BackgroundColor3 = inHitRange and Color3.fromRGB(72, 18, 28) or Color3.fromRGB(36, 20, 32)
			if shoveStroke then shoveStroke.Color = inHitRange and C.GOLD or C.CRIMSON end
			shoveTitleLbl.Text = "INTERCEPT"
			shoveTitleLbl.TextColor3 = C.PURE_WHITE
			shoveSubLbl.Text = inHitRange and "HIT!" or "CLOSE IN"
			shoveSubLbl.TextColor3 = inHitRange and C.GOLD or C.CRIMSON
		elseif nearDome then
			shoveBtn.BackgroundColor3 = Color3.fromRGB(12, 48, 64)
			if shoveStroke then shoveStroke.Color = C.CYAN end
			shoveTitleLbl.Text = "SHOVE"
			shoveTitleLbl.TextColor3 = C.PURE_WHITE
			shoveSubLbl.Text = "READY"
			shoveSubLbl.TextColor3 = C.EMERALD
		else
			shoveBtn.BackgroundColor3 = C.DARK_BG
			if shoveStroke then shoveStroke.Color = Color3.fromRGB(90, 108, 130) end
			shoveTitleLbl.Text = "SHOVE"
			shoveTitleLbl.TextColor3 = Color3.fromRGB(150, 165, 185)
			shoveSubLbl.Text = "EDGE"
			shoveSubLbl.TextColor3 = Color3.fromRGB(150, 165, 185)
		end
	end

	if root and (now - lastTsunamiHudUpdate) >= 0.1 then
		lastTsunamiHudUpdate = now
		local st = tsunamiState
		local sNow = workspace:GetServerTimeNow()

		-- 6-minute Smuggler Overload countdown bar (0 lights / 0 particles)
		local nextSmugglerVisible = false
		if smugglerState then
			if smugglerState.Phase == "Warning" then
				local rem = math.max(0, (tonumber(smugglerState.NextStartAt) or sNow) - sNow)
				local flash = (math.floor(now * 6) % 2) == 0
				nextSmugglerVisible = true
				smugglerStroke.Color = flash and C.GOLD or C.CRIMSON
				smugglerLbl.TextColor3 = flash and C.GOLD or C.PURE_WHITE
				smugglerLbl.Text = string.format("⚡ SMUGGLER BARGE IN %ds · %.1fx CASH + GUARANTEED LOOT", math.ceil(rem), tonumber(smugglerState.IncomeMult) or 2.0)
				smugglerProgressFill.Size = UDim2.fromScale(1, 1)
				smugglerProgressFill.BackgroundColor3 = flash and C.GOLD or C.CRIMSON
			elseif smugglerState.Phase == "Active" then
				local rem = math.max(0, (tonumber(smugglerState.EndsAt) or sNow) - sNow)
				local dur = math.max(1, tonumber(smugglerState.DurationSeconds) or 90)
				nextSmugglerVisible = true
				smugglerStroke.Color = C.GOLD
				smugglerLbl.TextColor3 = C.GOLD
				smugglerLbl.Text = string.format("★ SMUGGLER OVERLOAD %s · %.1fx CASH · %.1fx SELL · HIGH LOOT", FormatUtil.Time(rem), tonumber(smugglerState.IncomeMult) or 2.0, tonumber(smugglerState.MarketMult) or 1.5)
				smugglerProgressFill.Size = UDim2.fromScale(math.clamp(rem / dur, 0, 1), 1)
				smugglerProgressFill.BackgroundColor3 = C.GOLD
			end
		end
		if nextSmugglerVisible ~= smugglerPillVisible then
			smugglerPillVisible = nextSmugglerVisible
			smugglerPill.Visible = smugglerPillVisible
			if updateTopCenterStackLayout then updateTopCenterStackLayout() end
		end

		if st then
			local displayTierId = (st.Phase == "Idle") and (st.NextWaveType or "Aqua") or (st.WaveType or "Aqua")
			local tier = TsunamiConfig.Tiers[displayTierId] or TsunamiConfig.Tiers.Aqua
			local capLabel = TsunamiConfig.FormatCapLabel(tonumber(st.MaxSafe) or tier.MaxSafe)
			tsunamiStroke.Color = tier.Color
			tsunamiTitleLbl.TextColor3 = tier.Color

			if st.Phase == "Telegraph" then
				local rem = math.max(0, (st.StartTime or sNow) - sNow)
				tsunamiTitleLbl.Text = string.format("%s IN %.1fs · %d/s", tier.Name, rem, tier.Speed)
				local bonusNote = (tier.Id == "Gold") and " · +60s BOOST" or ""
				tsunamiSubLbl.Text = string.format("ENTER DOME · %s%s", capLabel, bonusNote)
			elseif st.Phase == "Active" then
				local waveZ = TsunamiConfig.ComputeWaveZ(st.StartZ or TsunamiConfig.Track.StartZ, st.StartTime or sNow, st.Speed or tier.Speed, sNow)
				local dist = root.Position.Z - waveZ
				if waveZ > (st.EndZ or TsunamiConfig.Track.EndZ) then
					tsunamiTitleLbl.Text = string.format("%s · CLEARING", tier.Name)
					tsunamiSubLbl.Text = string.format("CONTRABAND DROPPED · %s", capLabel)
				elseif dist >= 0 then
					tsunamiTitleLbl.Text = string.format("%s · %.0fm AWAY", tier.Name, dist)
					tsunamiSubLbl.Text = string.format("HOLD YOUR DOME · %s", capLabel)
				else
					tsunamiTitleLbl.Text = string.format("%s · PASSED", tier.Name)
					tsunamiSubLbl.Text = "Fresh contraband dropped!"
				end
			else
				local rem = math.max(0, (st.NextWaveAt or sNow) - sNow)
				local nextCapLabel = TsunamiConfig.FormatCapLabel(tonumber(st.NextMaxSafe) or tier.MaxSafe)
				tsunamiTitleLbl.Text = string.format("NEXT: %s · %.0fs", tier.Name, rem)
				local step = state.OnboardingStep or 1
				if step < 7 and STEP_HINTS[step] then
					tsunamiSubLbl.Text = STEP_HINTS[step]
				else
					local boostTag = ""
					local gCashEnds = tonumber(eventState.GlobalCashEndsAt) or 0
					if (tonumber(eventState.GlobalCashMult) or 1) > 1 and gCashEnds > sNow then
						boostTag = " · 2x CASH " .. FormatUtil.Time(gCashEnds - sNow)
					elseif (eventState.GoldBoostEndsAt or 0) > sNow then
						boostTag = " · OVERDRIVE"
					end
					if smugglerState and smugglerState.Phase == "Idle" and (tonumber(smugglerState.NextStartAt) or 0) > sNow then
						boostTag ..= " · BARGE " .. FormatUtil.Time(smugglerState.NextStartAt - sNow)
					end
					tsunamiSubLbl.Text = string.format("%s%s", nextCapLabel, boostTag)
				end
			end
		end

		-- Transient zone / shelter status badge (no programmer coordinates; auto-hides after 2.5s when calm)
		local shelter = TsunamiConfig.FindContainingShelter(root.Position)
		local zoneKey, zoneName = resolveZoneDisplay(root.Position.Z)
		local nextBadgeVisible = false
		local stackDirty = false

		if shelter then
			local dRec = shelterStates[shelter.Id]
			local maxSafe = (dRec and tonumber(dRec.MaxSafe)) or (st and tonumber(st.MaxSafe)) or TsunamiConfig.Tiers.Aqua.MaxSafe
			local count = (dRec and tonumber(dRec.Count)) or 1
			local dState = (inWave and dRec and dRec.State) or "SAFE"
			local capShort = TsunamiConfig.FormatCapLabel(maxSafe)
			if not inWave then
				if lastShelterBadgeKey ~= shelter.Id then
					lastShelterBadgeKey = shelter.Id
					zoneBadgeHideAt = now + 2.5
				end
				if now < zoneBadgeHideAt then
					nextBadgeVisible = true
					shelterStatusLbl.Text = string.format("✓ %s · STANDBY", shelter.Label)
					shelterStatusLbl.TextColor3 = C.CYAN
					shelterStroke.Color = C.CYAN
				end
			elseif dState == "DISABLED" then
				nextBadgeVisible = true
				local rem = math.max(0, (dRec and tonumber(dRec.DisabledRemaining)) or 0)
				shelterStatusLbl.Text = string.format("! SHIELD DOWN %.1fs — EXPOSED !", rem)
				shelterStatusLbl.TextColor3 = C.CRIMSON
				shelterStroke.Color = C.CRIMSON
			elseif dState == "OVERLOAD" then
				nextBadgeVisible = true
				local rem = math.max(0, (dRec and tonumber(dRec.OverloadRemaining)) or 0)
				local flash = (math.floor(now * 10) % 2) == 0
				local shoveHint = isTouchHudMode() and "SHOVE!" or "SHOVE [F]!"
				shelterStatusLbl.Text = string.format("! OVERLOAD %.1fs (%d/%d) — %s", rem, count, maxSafe, shoveHint)
				shelterStatusLbl.TextColor3 = flash and C.CRIMSON or C.GOLD
				shelterStroke.Color = flash and C.CRIMSON or Color3.fromRGB(160, 24, 34)
			elseif dState == "CONTESTED" then
				nextBadgeVisible = true
				shelterStatusLbl.Text = string.format("⚠ %s (%d/%d · CONTESTED)", shelter.Label, count, maxSafe)
				shelterStatusLbl.TextColor3 = C.GOLD
				shelterStroke.Color = C.GOLD
			else
				nextBadgeVisible = true
				shelterStatusLbl.Text = string.format("✓ %s (%d/%d · %s)", shelter.Label, count, maxSafe, capShort)
				shelterStatusLbl.TextColor3 = C.EMERALD
				shelterStroke.Color = C.EMERALD
			end
		else
			lastShelterBadgeKey = ""
			if zoneKey ~= lastZoneKey then
				lastZoneKey = zoneKey
				zoneBadgeHideAt = now + 2.5
			end
			if inWave and zoneKey ~= "SafeHarbor" then
				nextBadgeVisible = true
				shelterStatusLbl.Text = "! EXPOSED · SEEK DOME !"
				shelterStatusLbl.TextColor3 = C.CRIMSON
				shelterStroke.Color = C.CRIMSON
			elseif now < zoneBadgeHideAt then
				nextBadgeVisible = true
				if zoneKey == "SafeHarbor" then
					shelterStatusLbl.Text = "✓ SAFE HARBOR"
					shelterStatusLbl.TextColor3 = C.CYAN
					shelterStroke.Color = C.CYAN
				else
					shelterStatusLbl.Text = "✦ " .. zoneName
					shelterStatusLbl.TextColor3 = C.GOLD
					shelterStroke.Color = C.GOLD
				end
			end
		end

		if nextBadgeVisible ~= zoneBadgeVisible then
			zoneBadgeVisible = nextBadgeVisible
			shelterStatusPill.Visible = zoneBadgeVisible
			stackDirty = true
		end
		if stackDirty and updateTopCenterStackLayout then
			updateTopCenterStackLayout()
		end
	end

	if not fuelFrame.Visible then return end
	if root then
		local f = tonumber(root:GetAttribute("JetpackFuel")) or 0
		local m = tonumber(root:GetAttribute("JetpackMaxFuel")) or 1
		fuelFill.Size = UDim2.fromScale(math.clamp(f / math.max(0.1, m), 0, 1), 1)
	end
end)

task.spawn(function()
	pcall(function() GetInitialState:InvokeServer() end)
	local ok, mSnap = pcall(function() return GetMarketSnapshot:InvokeServer() end)
	if ok and typeof(mSnap) == "table" then
		marketState = mSnap
	end
	refreshHUD()
end)