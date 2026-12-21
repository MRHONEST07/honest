--!strict
-- Global Cartoon HUD Shell (Top Bar, Shield Pill, Left Nav, Hotbar + Cooldowns, Toasts, Reveal/Rescue Modals)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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
local MarketSync = Remotes:WaitForChild("MarketSync") :: RemoteEvent
local GlobalEventSync = Remotes:WaitForChild("GlobalEventSync") :: RemoteEvent
local DayNightSync = Remotes:WaitForChild("DayNightSync") :: RemoteEvent
local TsunamiSync = Remotes:WaitForChild("TsunamiSync") :: RemoteEvent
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
	OwnedPasses = {}, LuckBoostRemaining = 0, DailyStreak = 0, CanClaimDaily = true,
	SessionPlaySeconds = 0, FreeSpins = 1, BaseIndex = 0, FriendCount = 0,
	ShieldRemaining = 0, NewbieRemaining = 300, PolicyRestrictedRandom = false, IsStudio = false,
}
local marketState: any = {HotList = {}, RefreshAt = 0, RefreshRemaining = 900}
local eventState: any = {ActiveId = nil, ActiveName = nil, EndsAt = 0, NextEventAt = 0, ServerLuck = 1}
local dayNightState: any = {IsNight = false, DayNumber = 1, Remaining = 240}
local tsunamiState: any = nil
local bountyState: any = {Bounty = 0, Tag = "", StreetCut = 0, LaunderPayout = 0, CloakJammed = false, ActiveDrones = 0, IsTopTarget = false}
local lastTsunamiHudUpdate = 0
local preferredInputMode = "Keyboard"
local activePanelName: string? = nil
local activeUpgradeCategory = "Mobility"
local gadgetCooldownUntil: {[string]: number} = {}
local isCarryingStolen = false

local oldGui = playerGui:FindFirstChild("AbyssStealHUD")
if oldGui then oldGui:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "AbyssStealHUD"
gui.ResetOnSpawn = false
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

local function updateHudScale()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local vp = cam.ViewportSize
	if vp.X <= 1 or vp.Y <= 1 then return end
	local s = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.46, 1.0)
	hudScale.Scale = s
	hudRoot.Size = UDim2.fromScale(1 / s, 1 / s)
end
local vpConn: RBXScriptConnection? = nil
local function bindViewportScale()
	if vpConn then vpConn:Disconnect(); vpConn = nil end
	local cam = workspace.CurrentCamera
	if cam then
		vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateHudScale)
		updateHudScale()
	end
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindViewportScale)
bindViewportScale()

-- ============================================================
-- 1. TOP HUD BAR & SHIELD PILL
-- ============================================================
local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Size = UDim2.new(0.96, 0, 0, 56)
topBar.Position = UDim2.new(0.02, 0, 0, 10)
topBar.BackgroundTransparency = 1
topBar.Parent = hudRoot

local currencyPill = Instance.new("Frame")
currencyPill.Size = UDim2.new(0, 290, 1, 0)
currencyPill.BackgroundColor3 = C.DARK_BG
currencyPill.BackgroundTransparency = 0.04
currencyPill.Parent = topBar
UIKit.StyleCard(currencyPill, C.OUTLINE, 16)

local cashLbl = UIKit.MakeLabel(currencyPill, "$0", UDim2.new(0.58, 0, 0.56, 0), UDim2.new(0.04, 0, 0.06, 0), C.EMERALD, {AlignLeft = true})
local incomeLbl = UIKit.MakeLabel(currencyPill, "+$0/s", UDim2.new(0.58, 0, 0.36, 0), UDim2.new(0.04, 0, 0.60, 0), C.CYAN, {AlignLeft = true, Bold = false})
local friendLbl = UIKit.MakeLabel(currencyPill, "SPD 0 | R0", UDim2.new(0.36, 0, 0.54, 0), UDim2.new(0.62, 0, 0.22, 0), C.GOLD)

local centerPill = Instance.new("Frame")
centerPill.AnchorPoint = Vector2.new(0.5, 0)
centerPill.Size = UDim2.new(0, 336, 1, 0)
centerPill.Position = UDim2.new(0.5, 0, 0, 0)
centerPill.BackgroundColor3 = C.DARK_BG
centerPill.BackgroundTransparency = 0.04
centerPill.Visible = false
centerPill.Parent = topBar
UIKit.StyleCard(centerPill, C.OUTLINE, 16)

local eventTitleLbl = UIKit.MakeLabel(centerPill, "NEXT EVENT: 4:00", UDim2.new(0.94, 0, 0.52, 0), UDim2.new(0.03, 0, 0.05, 0), C.GOLD)
local guideSubLbl = UIKit.MakeLabel(centerPill, "GRAB YOUR FIRST EGG & OUTRUN ROOKIE GUARDS!", UDim2.new(0.94, 0, 0.38, 0), UDim2.new(0.03, 0, 0.57, 0), C.CYAN, {Bold = false})

local meteorPill = Instance.new("Frame")
meteorPill.Name = "MeteorEventPill"
meteorPill.AnchorPoint = Vector2.new(0.5, 0)
meteorPill.Size = UDim2.new(0, 326, 0, 28)
meteorPill.Position = UDim2.new(0.5, 0, 0, 70)
meteorPill.BackgroundColor3 = C.DARK_BG
meteorPill.BackgroundTransparency = 0.08
meteorPill.Visible = false
meteorPill.Parent = hudRoot
local meteorStroke = Instance.new("UIStroke")
meteorStroke.Color = C.MAGENTA
meteorStroke.Thickness = 2
meteorStroke.Parent = meteorPill
Instance.new("UICorner", meteorPill).CornerRadius = UDim.new(0, 12)
local meteorLbl = UIKit.MakeLabel(meteorPill, "METEOR EGG DROP: 1:30", UDim2.new(0.94, 0, 0.84, 0), UDim2.new(0.03, 0, 0.08, 0), C.MAGENTA)

local rightPill = Instance.new("Frame")
rightPill.Name = "ShieldStatusPill"
rightPill.Size = UDim2.new(0, 295, 0, 38)
rightPill.Position = UDim2.new(0.02, 0, 0, 72)
rightPill.BackgroundColor3 = C.DARK_BG
rightPill.BackgroundTransparency = 0.04
rightPill.Parent = hudRoot
UIKit.StyleCard(rightPill, C.OUTLINE, 14)

local shieldStatusLbl = UIKit.MakeLabel(rightPill, "NEWBIE SHIELD: 5:00", UDim2.new(0.66, 0, 0.78, 0), UDim2.new(0.04, 0, 0.11, 0), C.CYAN, {AlignLeft = true})
local homeBtn = UIKit.MakeButton(rightPill, "BASE", UDim2.new(0.25, 0, 0.76, 0), UDim2.new(0.72, 0, 0.12, 0), C.CYAN, C.PURE_WHITE, C.OUTLINE)
homeBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	ActionRequest:FireServer("TeleportHome")
end)

local audioMuteBtn = UIKit.MakeButton(hudRoot, "SFX", UDim2.new(0, 52, 0, 38), UDim2.new(0.02, 303, 0, 72), C.DARK_BG, C.EMERALD, C.OUTLINE)
audioMuteBtn.Name = "AudioMuteBtn"
audioMuteBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("ToggleMute")
end)

-- Formal 1600-stud Tsunami-Dealer HUD (always active at top-center!)
local tsunamiPill = Instance.new("Frame")
tsunamiPill.Name = "TsunamiWavePill"
tsunamiPill.AnchorPoint = Vector2.new(0.5, 0)
tsunamiPill.Size = UDim2.new(0, 380, 0, 56)
tsunamiPill.Position = UDim2.new(0.5, 0, 0, 10)
tsunamiPill.BackgroundColor3 = C.DARK_BG
tsunamiPill.BackgroundTransparency = 0.04
tsunamiPill.Visible = true
tsunamiPill.Parent = hudRoot
local tsunamiStroke = Instance.new("UIStroke")
tsunamiStroke.Color = C.CYAN
tsunamiStroke.Thickness = 2.6
tsunamiStroke.Parent = tsunamiPill
Instance.new("UICorner", tsunamiPill).CornerRadius = UDim.new(0, 16)
local tsunamiTitleLbl = UIKit.MakeLabel(tsunamiPill, "NEXT: AQUA WAVE IN 18.0s", UDim2.new(0.94, 0, 0.54, 0), UDim2.new(0.03, 0, 0.05, 0), C.CYAN)
local tsunamiSubLbl = UIKit.MakeLabel(tsunamiPill, "48 stud/s  |  Zones 1-6 Staircase", UDim2.new(0.94, 0, 0.36, 0), UDim2.new(0.03, 0, 0.58, 0), C.WHITE, {Bold = false})

local shelterStatusPill = Instance.new("Frame")
shelterStatusPill.Name = "ShelterStatusPill"
shelterStatusPill.AnchorPoint = Vector2.new(0.5, 0)
shelterStatusPill.Size = UDim2.new(0, 320, 0, 28)
shelterStatusPill.Position = UDim2.new(0.5, 0, 0, 70)
shelterStatusPill.BackgroundColor3 = C.DARK_BG
shelterStatusPill.BackgroundTransparency = 0.08
shelterStatusPill.Visible = true
shelterStatusPill.Parent = hudRoot
local shelterStroke = Instance.new("UIStroke")
shelterStroke.Color = C.EMERALD
shelterStroke.Thickness = 2
shelterStroke.Parent = shelterStatusPill
Instance.new("UICorner", shelterStatusPill).CornerRadius = UDim.new(0, 12)
local shelterStatusLbl = UIKit.MakeLabel(shelterStatusPill, "NEWBIE SAFE ZONE (Z >= -180)", UDim2.new(0.94, 0, 0.84, 0), UDim2.new(0.03, 0, 0.08, 0), C.CYAN)

local protoTunerBar: Frame? = nil
if RunService:IsStudio() then
	local tuner = Instance.new("Frame")
	tuner.Name = "ProtoTunerBar"
	tuner.AnchorPoint = Vector2.new(1, 0.5)
	tuner.Size = UDim2.new(0, 260, 0, 142)
	tuner.Position = UDim2.new(1, -14, 0.5, 0)
	tuner.BackgroundColor3 = C.DARK_BG
	tuner.BackgroundTransparency = 0.06
	tuner.Visible = true
	tuner.Parent = hudRoot
	UIKit.StyleCard(tuner, C.GOLD, 14)

	UIKit.MakeLabel(tuner, "STUDIO WAVE TUNER", UDim2.new(0.92, 0, 0, 20), UDim2.new(0.04, 0, 0, 6), C.GOLD)

	local bAqua = UIKit.MakeButton(tuner, "AQUA 48", UDim2.new(0.30, 0, 0, 32), UDim2.new(0.04, 0, 0, 30), Color3.fromRGB(0, 185, 225), C.PURE_WHITE, C.OUTLINE, 10)
	local bVoid = UIKit.MakeButton(tuner, "VOID 74", UDim2.new(0.30, 0, 0, 32), UDim2.new(0.35, 0, 0, 30), Color3.fromRGB(165, 65, 240), C.PURE_WHITE, C.OUTLINE, 10)
	local bGold = UIKit.MakeButton(tuner, "GOLD 102", UDim2.new(0.30, 0, 0, 32), UDim2.new(0.66, 0, 0, 30), Color3.fromRGB(235, 175, 25), C.PURE_WHITE, C.OUTLINE, 10)

	bAqua.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoTriggerWave", "Aqua") end)
	bVoid.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoTriggerWave", "Void") end)
	bGold.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoTriggerWave", "Gold") end)

	local speedCycle: {number?} = {nil, 0, 5, 10, 25}
	local speedLabels = {"SPD: REAL", "SPD: Lv0", "SPD: Lv5", "SPD: Lv10", "SPD: Lv25"}
	local speedIdx = 1
	local bSpd = UIKit.MakeButton(tuner, speedLabels[1], UDim2.new(0.58, 0, 0, 32), UDim2.new(0.04, 0, 0, 68), C.CARD_BG, C.CYAN, C.OUTLINE, 10)
	bSpd.MouseButton1Click:Connect(function()
		speedIdx = (speedIdx % #speedCycle) + 1
		bSpd.Text = speedLabels[speedIdx]
		ActionRequest:FireServer("ProtoSetSpeed", speedCycle[speedIdx])
	end)

	local bZ6 = UIKit.MakeButton(tuner, "Z6 CHUTE", UDim2.new(0.32, 0, 0, 32), UDim2.new(0.64, 0, 0, 68), C.EMERALD, C.PURE_WHITE, C.OUTLINE, 10)
	bZ6.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoTpZone6") end)

	local bHeat = UIKit.MakeButton(tuner, "BOUNTY +$ (CYCLE / DRONES)", UDim2.new(0.92, 0, 0, 28), UDim2.new(0.04, 0, 0, 106), Color3.fromRGB(235, 58, 92), C.PURE_WHITE, C.OUTLINE, 10)
	bHeat.MouseButton1Click:Connect(function() ActionRequest:FireServer("ProtoBumpBounty") end)
	protoTunerBar = tuner
end

-- Top-right Original Electronic Black Market Bounty Price Tag (NO stars, NO 1-5 pips!)
local bountyCard = Instance.new("Frame")
bountyCard.Name = "BountyTagCard"
bountyCard.AnchorPoint = Vector2.new(1, 0)
bountyCard.Size = UDim2.new(0, 294, 0, 88)
bountyCard.Position = UDim2.new(1, -14, 0, 10)
bountyCard.BackgroundColor3 = C.DARK_BG
bountyCard.BackgroundTransparency = 0.04
bountyCard.Visible = false
bountyCard.Parent = hudRoot
local bountyStroke = Instance.new("UIStroke")
bountyStroke.Color = C.CYAN
bountyStroke.Thickness = 2.6
bountyStroke.Parent = bountyCard
Instance.new("UICorner", bountyCard).CornerRadius = UDim.new(0, 14)

local bountyTagLbl = UIKit.MakeLabel(bountyCard, "HOT BOUNTY", UDim2.new(0, 162, 0, 20), UDim2.new(0, 12, 0, 6), C.CYAN, {AlignLeft = true})
local bountyRightStatusLbl = UIKit.MakeLabel(bountyCard, "TRACKED", UDim2.new(0, 112, 0, 20), UDim2.new(1, -122, 0, 6), C.GOLD)
local bountyAmtLbl = UIKit.MakeLabel(bountyCard, "$2,000", UDim2.new(0, 166, 0, 32), UDim2.new(0, 12, 0, 24), Color3.fromRGB(224, 138, 0), {AlignLeft = true})

local bountyCutPill = Instance.new("Frame")
bountyCutPill.Name = "StreetCutPill"
bountyCutPill.Size = UDim2.new(0, 104, 0, 24)
bountyCutPill.Position = UDim2.new(1, -114, 0, 28)
bountyCutPill.BackgroundColor3 = Color3.fromRGB(20, 48, 38)
bountyCutPill.Parent = bountyCard
UIKit.StyleCard(bountyCutPill, C.EMERALD, 8)
local bountyCutLbl = UIKit.MakeLabel(bountyCutPill, "+12% BM CUT", UDim2.fromScale(0.94, 0.86), UDim2.fromScale(0.03, 0.07), C.EMERALD)

local launderBtn = UIKit.MakeButton(bountyCard, "LAUNDER 40% (+$800)", UDim2.new(1, -20, 0, 24), UDim2.new(0, 10, 0, 58), C.EMERALD, C.PURE_WHITE, C.OUTLINE, 8)
launderBtn.Name = "LaunderBountyBtn"
launderBtn.Visible = false
launderBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	ActionRequest:FireServer("LaunderBounty")
end)

local bountyHintLbl = UIKit.MakeLabel(bountyCard, "SURVIVE WAVES +25% · SAFE TO LAUNDER", UDim2.new(1, -20, 0, 22), UDim2.new(0, 10, 0, 59), Color3.fromRGB(68, 82, 114), {Bold = false})

-- ============================================================
-- 2. LEFT NAV RAIL & MODAL SHELL
-- ============================================================
local leftRail = Instance.new("Frame")
leftRail.Name = "LeftNavRail"
leftRail.Size = UDim2.new(0, 128, 0, 360)
leftRail.Position = UDim2.new(0, 14, 0, 122)
leftRail.BackgroundTransparency = 1
leftRail.Parent = hudRoot
local railLayout = Instance.new("UIListLayout")
railLayout.Padding = UDim.new(0, 6)
railLayout.Parent = leftRail

local NAV_ITEMS = {
	{Id = "Upgrades", Label = "UPGRADES", Color = C.CYAN},
	{Id = "BlackMarket", Label = "BLACK MARKET", Color = C.GOLD},
	{Id = "Forge", Label = "FUSION FORGE", Color = C.MAGENTA},
	{Id = "Index", Label = "INDEX", Color = Color3.fromRGB(90, 210, 255)},
	{Id = "Rebirth", Label = "REBIRTH", Color = Color3.fromRGB(255, 155, 45)},
	{Id = "Rewards", Label = "REWARDS", Color = C.EMERALD},
	{Id = "Shop", Label = "ROBUX SHOP", Color = Color3.fromRGB(255, 95, 175)},
}

local modalBackdrop = Instance.new("Frame")
modalBackdrop.Name = "ModalFrame"
modalBackdrop.AnchorPoint = Vector2.new(0.5, 0.5)
modalBackdrop.Size = UDim2.new(0.66, 0, 0.64, 0)
modalBackdrop.Position = UDim2.new(0.52, 0, 0.52, 0)
modalBackdrop.BackgroundColor3 = C.DARK_BG
modalBackdrop.BackgroundTransparency = 0.06
modalBackdrop.Visible = false
modalBackdrop.ZIndex = 10
modalBackdrop.Parent = hudRoot
UIKit.StyleCard(modalBackdrop, C.CYAN, 18)

local modalSizeConstraint = Instance.new("UISizeConstraint")
modalSizeConstraint.MinSize = Vector2.new(440, 320)
modalSizeConstraint.MaxSize = Vector2.new(820, 520)
modalSizeConstraint.Parent = modalBackdrop

local modalHeader = Instance.new("Frame")
modalHeader.Size = UDim2.new(1, 0, 0, 52)
modalHeader.BackgroundColor3 = C.CARD_BG
modalHeader.ZIndex = 11
modalHeader.Parent = modalBackdrop
UIKit.StyleCard(modalHeader, nil, 16)

local modalTitleLbl = UIKit.MakeLabel(modalHeader, "PANEL", UDim2.new(0.75, 0, 0.72, 0), UDim2.new(0.03, 0, 0.14, 0), C.CYAN, {AlignLeft = true, ZIndex = 12})
local closeBtn = UIKit.MakeButton(modalHeader, "X", UDim2.new(0, 42, 0, 36), UDim2.new(1, -52, 0.5, -18), C.CRIMSON, C.PURE_WHITE, nil, 12)
closeBtn.MouseButton1Click:Connect(function()
	clientBus:Fire("PlaySFX", "UIClick")
	activePanelName = nil
	modalBackdrop.Visible = false
end)

local modalBody = Instance.new("ScrollingFrame")
modalBody.Name = "ModalBody"
modalBody.Size = UDim2.new(0.95, 0, 1, -66)
modalBody.Position = UDim2.new(0.025, 0, 0, 58)
modalBody.BackgroundTransparency = 1
modalBody.BorderSizePixel = 0
modalBody.ScrollBarThickness = 6
modalBody.CanvasSize = UDim2.new(0, 0, 0, 0)
modalBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
modalBody.ZIndex = 11
modalBody.Parent = modalBackdrop

local PANEL_RENDERERS: {[string]: (any) -> ()} = {
	Upgrades = Panels.RenderUpgrades,
	BlackMarket = Panels.RenderBlackMarket,
	Forge = Panels.RenderForge,
	Index = Panels.RenderIndex,
	Rebirth = Panels.RenderRebirth,
	Rewards = Panels.RenderRewards,
	Shop = Panels.RenderShop,
}

local function renderActiveModal()
	if not activePanelName or not modalBackdrop.Visible then return end
	local fn = PANEL_RENDERERS[activePanelName]
	if not fn then return end
	fn({
		ModalBody = modalBody,
		ModalTitleLbl = modalTitleLbl,
		State = state,
		MarketState = marketState,
		ActiveUpgradeCategory = activeUpgradeCategory,
		SetUpgradeCategory = function(cat: string) activeUpgradeCategory = cat end,
		RenderActiveModal = renderActiveModal,
		ShopAction = ShopAction,
		ActionRequest = ActionRequest,
	})
end

local function openPanel(panelId: string)
	clientBus:Fire("PlaySFX", "UIClick")
	if activePanelName == panelId and modalBackdrop.Visible then
		activePanelName = nil
		modalBackdrop.Visible = false
		return
	end
	activePanelName = panelId
	modalBackdrop.Visible = true
	renderActiveModal()
end

for _, item in NAV_ITEMS do
	local btn = UIKit.MakeButton(leftRail, item.Label, UDim2.new(1, 0, 0, 42), UDim2.new(), item.Color, C.PURE_WHITE, C.OUTLINE)
	btn.BackgroundTransparency = 0.02
	btn.MouseButton1Click:Connect(function()
		openPanel(item.Id)
	end)
end

-- ============================================================
-- 3. BOTTOM GADGET HOTBAR + JETPACK FUEL
-- ============================================================
local bottomBar = Instance.new("Frame")
bottomBar.Name = "BottomHotbar"
bottomBar.AnchorPoint = Vector2.new(0.5, 1)
bottomBar.Size = UDim2.new(0, 430, 0, 74)
bottomBar.Position = UDim2.new(0.5, 0, 1, -12)
bottomBar.BackgroundTransparency = 1
bottomBar.Parent = hudRoot

local hotLayout = Instance.new("UIListLayout")
hotLayout.FillDirection = Enum.FillDirection.Horizontal
hotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
hotLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
hotLayout.Padding = UDim.new(0, 7)
hotLayout.Parent = bottomBar

local HOTBAR_GADGETS = {
	{Id = "StunBaton", Key = "1", Label = "STUN", Color = C.CYAN},
	{Id = "OpticalCloak", Key = "2", Label = "CLOAK", Color = Color3.fromRGB(185, 120, 255)},
	{Id = "QuantumGrapple", Key = "3", Label = "GRAPPLE", Color = C.GOLD},
}

local gadgetCards: {[string]: {Btn: TextButton, Sub: TextLabel, KeyBadge: TextLabel}} = {}
for _, g in HOTBAR_GADGETS do
	local b = UIKit.MakeButton(bottomBar, "", UDim2.new(0, 82, 0, 64), UDim2.new(), C.DARK_BG, C.WHITE, C.OUTLINE)
	b.BackgroundTransparency = 0.02
	local keyBadge = UIKit.MakeLabel(b, "[" .. g.Key .. "]", UDim2.new(0.45, 0, 0.34, 0), UDim2.new(0.04, 0, 0.04, 0), g.Color, {AlignLeft = true})
	UIKit.MakeLabel(b, g.Label, UDim2.new(0.94, 0, 0.36, 0), UDim2.new(0.03, 0, 0.34, 0), C.WHITE)
	local sub = UIKit.MakeLabel(b, "LOCKED", UDim2.new(0.94, 0, 0.26, 0), UDim2.new(0.03, 0, 0.72, 0), Color3.fromRGB(115, 128, 152), {Bold = false})

	b.MouseButton1Click:Connect(function()
		local cam = workspace.CurrentCamera
		UseGadget:FireServer(g.Id, cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1))
		local lv = (state.Upgrades and state.Upgrades[g.Id]) or 0
		if not isCarryingStolen and lv >= 1 and os.clock() >= (gadgetCooldownUntil[g.Id] or 0) then
			gadgetCooldownUntil[g.Id] = os.clock() + UpgradeConfig.GetGadgetCooldown(g.Id, lv)
		end
	end)
	gadgetCards[g.Id] = {Btn = b, Sub = sub, KeyBadge = keyBadge}
end

local lockQuickBtn = UIKit.MakeButton(bottomBar, "[L]\nLOCK", UDim2.new(0, 74, 0, 64), UDim2.new(), C.EMERALD, C.PURE_WHITE, C.OUTLINE)
lockQuickBtn.MouseButton1Click:Connect(function()
	ActionRequest:FireServer("LockShield")
end)

local dropQuickBtn = UIKit.MakeButton(bottomBar, "[G]\nDROP", UDim2.new(0, 68, 0, 64), UDim2.new(), C.CRIMSON, C.PURE_WHITE, C.OUTLINE)
dropQuickBtn.Visible = false
dropQuickBtn.MouseButton1Click:Connect(function()
	ActionRequest:FireServer("DropRelic")
end)

local fuelFrame = Instance.new("Frame")
fuelFrame.AnchorPoint = Vector2.new(0.5, 1)
fuelFrame.Size = UDim2.new(0, 220, 0, 14)
fuelFrame.Position = UDim2.new(0.5, 0, 1, -84)
fuelFrame.BackgroundColor3 = C.DARK_BG
fuelFrame.Visible = false
fuelFrame.Parent = hudRoot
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
toastStack.AnchorPoint = Vector2.new(0.5, 0)
toastStack.Size = UDim2.new(0, 520, 0, 190)
toastStack.Position = UDim2.new(0.5, 0, 0, 106)
toastStack.BackgroundTransparency = 1
toastStack.ZIndex = 20
toastStack.Parent = hudRoot
local toastLayout = Instance.new("UIListLayout")
toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
toastLayout.Padding = UDim.new(0, 6)
toastLayout.Parent = toastStack

local TOAST_COLORS = {Success = C.EMERALD, Warning = C.CRIMSON, Banner = C.GOLD, Secret = C.MAGENTA}
local function pushToast(msg: string, kind: string?, duration: number?)
	local col = (kind and TOAST_COLORS[kind]) or C.CYAN
	local pill = Instance.new("Frame")
	pill.Size = UDim2.new(1, 0, 0, kind == "Secret" and 48 or 36)
	pill.BackgroundColor3 = C.DARK_BG
	pill.BackgroundTransparency = 0.08
	pill.ZIndex = 21
	pill.Parent = toastStack
	UIKit.StyleCard(pill, col, 12)
	local lbl = UIKit.MakeLabel(pill, msg, UDim2.new(0.94, 0, 0.84, 0), UDim2.new(0.03, 0, 0.08, 0), col, {ZIndex = 22})

	task.delay(duration or 3.5, function()
		if pill and pill.Parent then
			TweenService:Create(pill, TweenInfo.new(0.35), {BackgroundTransparency = 1}):Play()
			TweenService:Create(lbl, TweenInfo.new(0.35), {TextTransparency = 1}):Play()
			task.wait(0.38)
			if pill then pill:Destroy() end
		end
	end)
end

Notify.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) == "table" and payload.Text then
		pushToast(payload.Text, payload.Kind, payload.Duration)
	end
end)

local revealCard = Instance.new("Frame")
revealCard.AnchorPoint = Vector2.new(0.5, 0.5)
revealCard.Size = UDim2.new(0, 380, 0, 180)
revealCard.Position = UDim2.new(0.5, 0, 0.34, 0)
revealCard.BackgroundColor3 = C.DARK_BG
revealCard.Visible = false
revealCard.ZIndex = 30
revealCard.Parent = hudRoot
UIKit.StyleCard(revealCard, C.GOLD, 18)

UIKit.MakeLabel(revealCard, "DE-RUST COMPLETE!", UDim2.new(0.92, 0, 0.22, 0), UDim2.new(0.04, 0, 0.06, 0), C.CYAN, {ZIndex = 31})
local revName = UIKit.MakeLabel(revealCard, "Cyber Pulse Egg", UDim2.new(0.92, 0, 0.30, 0), UDim2.new(0.04, 0, 0.28, 0), C.GOLD, {ZIndex = 31})
local revMut = UIKit.MakeLabel(revealCard, "[Neon]  |  +$15/s", UDim2.new(0.92, 0, 0.22, 0), UDim2.new(0.04, 0, 0.58, 0), C.EMERALD, {ZIndex = 31})
local revFooter = UIKit.MakeLabel(revealCard, "Auto-placed on Pedestal #1! Step on the green pad!", UDim2.new(0.92, 0, 0.16, 0), UDim2.new(0.04, 0, 0.80, 0), C.WHITE, {Bold = false, ZIndex = 31})

local rescueCard = Instance.new("Frame")
rescueCard.AnchorPoint = Vector2.new(0.5, 0.5)
rescueCard.Size = UDim2.new(0, 380, 0, 170)
rescueCard.Position = UDim2.new(0.5, 0, 0.62, 0)
rescueCard.BackgroundColor3 = Color3.fromRGB(255, 240, 242)
rescueCard.Visible = false
rescueCard.ZIndex = 35
rescueCard.Parent = hudRoot
UIKit.StyleCard(rescueCard, C.CRIMSON, 16)

UIKit.MakeLabel(rescueCard, "LOOT DROPPED! SAVE IT NOW!", UDim2.new(0.92, 0, 0.26, 0), UDim2.new(0.04, 0, 0.06, 0), C.CRIMSON, {ZIndex = 36})
local resInfo = UIKit.MakeLabel(rescueCard, "Rescue Relic & Teleport Home (29 R$)", UDim2.new(0.92, 0, 0.24, 0), UDim2.new(0.04, 0, 0.34, 0), C.WHITE, {Bold = false, ZIndex = 36})
local resBtn = UIKit.MakeButton(rescueCard, "SAVE MY LOOT (29 R$)", UDim2.new(0.56, 0, 0.32, 0), UDim2.new(0.04, 0, 0.62, 0), C.EMERALD, C.PURE_WHITE, nil, 36)
local resSkip = UIKit.MakeButton(rescueCard, "SKIP", UDim2.new(0.32, 0, 0.32, 0), UDim2.new(0.64, 0, 0.62, 0), C.CARD_BG, C.WHITE, nil, 36)

resBtn.MouseButton1Click:Connect(function()
	rescueCard.Visible = false
	ShopAction:FireServer("BuyProduct", "SaveMyLoot")
end)
resSkip.MouseButton1Click:Connect(function()
	rescueCard.Visible = false
end)

SaveLootPrompt.OnClientEvent:Connect(function(info: any)
	if typeof(info) ~= "table" then return end
	resInfo.Text = string.format("Rescue %s (%s) & warp to Base!", tostring(info.RelicName), tostring(info.Rarity))
	rescueCard.Visible = true
	task.delay(info.Duration or 4.0, function()
		rescueCard.Visible = false
	end)
end)

-- ============================================================
-- 5. STATE SYNC & REAL-TIME HUD UPDATES
-- ============================================================
local STEP_HINTS = {
	[1] = "FOLLOW BEAM: Grab Starter Egg 25 studs ahead (dodge slow Rookie Guard)!",
	[2] = "CARRYING EGG: Run back to your Base 3s Scanner!",
	[3] = "SCANNED! Place on Pedestal #1 & collect Cash!",
	[4] = "STEP ON THE GREEN PAD in front of Pedestal #1!",
	[5] = "JOG ON YOUR SPEED TREADMILL (FREE!) or Buy Speed Lv.1!",
	[6] = "VENTURE NORTH into Candy Canyon or Raid Rivals!",
}

local function refreshHUD()
	cashLbl.Text = FormatUtil.Cash(state.Coins or 0)
	incomeLbl.Text = "+" .. FormatUtil.Cash(state.IncomePerSec or 0) .. "/s"
	local spdLv = (state.Upgrades and state.Upgrades.Speed) or 0
	friendLbl.Text = string.format("SPD %d | R%d", spdLv, state.RebirthLevel or 0)

	if (state.NewbieRemaining or 0) > 0 then
		shieldStatusLbl.Text = "NEWBIE: " .. FormatUtil.Time(state.NewbieRemaining)
		shieldStatusLbl.TextColor3 = C.CYAN
	elseif (state.ShieldRemaining or 0) > 0 then
		shieldStatusLbl.Text = "SHIELD: " .. math.ceil(state.ShieldRemaining) .. "s"
		shieldStatusLbl.TextColor3 = C.EMERALD
	else
		shieldStatusLbl.Text = "BASE UNLOCKED!"
		shieldStatusLbl.TextColor3 = C.CRIMSON
	end

	for _, g in HOTBAR_GADGETS do
		local card = gadgetCards[g.Id]
		if card then
			local lv = (state.Upgrades and state.Upgrades[g.Id]) or 0
			if isCarryingStolen then
				card.Sub.Text = "HEIST LOCK"
				card.Sub.TextColor3 = C.CRIMSON
			else
				card.Sub.Text = lv >= 1 and ("LV." .. lv .. " READY") or "LOCKED"
				card.Sub.TextColor3 = lv >= 1 and C.EMERALD or Color3.fromRGB(150, 160, 185)
			end
			card.KeyBadge.Text = preferredInputMode == "Touch" and "TAP" or ("[" .. g.Key .. "]")
		end
	end

	fuelFrame.Visible = ((state.Upgrades and state.Upgrades.Jetpack) or 0) >= 1
	guideSubLbl.Text = STEP_HINTS[state.OnboardingStep or 1] or "RAID, FUSE, SELL HOT & ASCEND!"
	renderActiveModal()
end

StateSync.OnClientEvent:Connect(function(newState: any)
	if typeof(newState) == "table" then
		state = newState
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

local function refreshTopCenterBanner()
	local now = workspace:GetServerTimeNow()
	local meteorRem = math.max(0, (eventState.EndsAt or 0) - now)
	local nextRem = math.max(0, (eventState.NextEventAt or 0) - now)

	if dayNightState.IsNight then
		eventTitleLbl.Text = string.format("NIGHT LOCKDOWN (RESTOCKING) - %s", FormatUtil.Time(dayNightState.Remaining or 0))
		eventTitleLbl.TextColor3 = Color3.fromRGB(64, 98, 224)
	else
		local luckTag = (eventState.ServerLuck and eventState.ServerLuck > 1) and " | 2x LUCK" or ""
		eventTitleLbl.Text = string.format("DAY #%d STEAL OPEN - %s%s", dayNightState.DayNumber or 1, FormatUtil.Time(dayNightState.Remaining or 0), luckTag)
		eventTitleLbl.TextColor3 = C.GOLD
	end

	if eventState.ActiveName and meteorRem > 0 then
		meteorLbl.Text = string.format("METEOR EGG DROP LIVE! %d EGGS - %s", eventState.DropCount or 4, FormatUtil.Time(meteorRem))
		meteorLbl.TextColor3 = C.GOLD
		meteorStroke.Color = C.GOLD
		meteorPill.BackgroundColor3 = Color3.fromRGB(48, 16, 56)
	elseif nextRem > 0 and nextRem <= 15 then
		meteorLbl.Text = string.format("METEOR EGGS INCOMING: %s!", FormatUtil.Time(nextRem))
		meteorLbl.TextColor3 = C.GOLD
		meteorStroke.Color = C.MAGENTA
		meteorPill.BackgroundColor3 = C.DARK_BG
	elseif nextRem > 0 then
		meteorLbl.Text = string.format("NEXT METEOR EGG DROP: %s", FormatUtil.Time(nextRem))
		meteorLbl.TextColor3 = C.CYAN
		meteorStroke.Color = C.MAGENTA
		meteorPill.BackgroundColor3 = C.DARK_BG
	else
		meteorLbl.Text = "METEOR EGG DROP: READY"
		meteorLbl.TextColor3 = C.MAGENTA
		meteorStroke.Color = C.MAGENTA
		meteorPill.BackgroundColor3 = C.DARK_BG
	end
end

task.spawn(function()
	while true do
		task.wait(1)
		refreshTopCenterBanner()
	end
end)

GlobalEventSync.OnClientEvent:Connect(function(ev: any)
	if typeof(ev) ~= "table" then return end
	eventState = ev
	refreshTopCenterBanner()
end)

DayNightSync.OnClientEvent:Connect(function(dn: any)
	if typeof(dn) ~= "table" then return end
	dayNightState = dn
	refreshTopCenterBanner()
end)

TsunamiSync.OnClientEvent:Connect(function(ts: any)
	if typeof(ts) ~= "table" then return end
	tsunamiState = ts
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
		refreshHUD()
	elseif cmd == "AudioMuteChanged" then
		local muted = (a == true)
		audioMuteBtn.Text = muted and "MUTE" or "SFX"
		audioMuteBtn.TextColor3 = muted and C.CRIMSON or C.EMERALD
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

	if root and (now - lastTsunamiHudUpdate) >= 0.1 then
		lastTsunamiHudUpdate = now
		local st = tsunamiState
		local sNow = workspace:GetServerTimeNow()
		if st then
			local displayTierId = (st.Phase == "Idle") and (st.NextWaveType or "Aqua") or (st.WaveType or "Aqua")
			local tier = TsunamiConfig.Tiers[displayTierId] or TsunamiConfig.Tiers.Aqua
			tsunamiStroke.Color = tier.Color
			tsunamiTitleLbl.TextColor3 = tier.Color

			if st.Phase == "Telegraph" then
				local rem = math.max(0, (st.StartTime or sNow) - sNow)
				tsunamiTitleLbl.Text = string.format("INCOMING %s! %.1fs", tier.Name, rem)
				tsunamiSubLbl.Text = string.format("%d stud/s  |  DIVE INTO GLOWING SHELTERS!", tier.Speed)
			elseif st.Phase == "Active" then
				local waveZ = TsunamiConfig.ComputeWaveZ(st.StartZ or TsunamiConfig.Track.StartZ, st.StartTime or sNow, st.Speed or tier.Speed, sNow)
				local dist = root.Position.Z - waveZ
				if waveZ > (st.EndZ or TsunamiConfig.Track.EndZ) then
					tsunamiTitleLbl.Text = string.format("%s DISSIPATING", tier.Name)
					tsunamiSubLbl.Text = "Fresh eggs dealt across all 6 zones!"
				elseif dist >= 0 then
					tsunamiTitleLbl.Text = string.format("%s ACTIVE! %.0fm AWAY", tier.Name, dist)
					tsunamiSubLbl.Text = string.format("%d stud/s  |  Sweeping & Dealing Eggs!", tier.Speed)
				else
					tsunamiTitleLbl.Text = string.format("%s PASSED!", tier.Name)
					tsunamiSubLbl.Text = "Fresh eggs spawned behind the wave!"
				end
			else
				local rem = math.max(0, (st.NextWaveAt or sNow) - sNow)
				tsunamiTitleLbl.Text = string.format("NEXT: %s IN %.1fs", tier.Name, rem)
				local step = state.OnboardingStep or 1
				if step < 7 and STEP_HINTS[step] then
					tsunamiSubLbl.Text = STEP_HINTS[step]
				else
					tsunamiSubLbl.Text = string.format("%d stud/s  |  Zones 1-6 Staircase", tier.Speed)
				end
			end
		end

		local shelter = TsunamiConfig.FindContainingShelter(root.Position)
		if root:GetAttribute("InReturnChute") == true then
			shelterStatusLbl.Text = ">>> EXPRESS RETURN CHUTE >>>"
			shelterStatusLbl.TextColor3 = C.GOLD
			shelterStroke.Color = C.GOLD
		elseif shelter then
			shelterStatusLbl.Text = "✓ " .. shelter.Label .. " (+3.5m)"
			shelterStatusLbl.TextColor3 = C.EMERALD
			shelterStroke.Color = C.EMERALD
		elseif root.Position.Z >= TsunamiConfig.Track.EndZ then
			shelterStatusLbl.Text = "NEWBIE SAFE ZONE (Z >= -180)"
			shelterStatusLbl.TextColor3 = C.CYAN
			shelterStroke.Color = C.CYAN
		else
			shelterStatusLbl.Text = "! EXPOSED — TAKE COVER !"
			shelterStatusLbl.TextColor3 = C.CRIMSON
			shelterStroke.Color = C.CRIMSON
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
