--!strict
-- Global Cyber-Neon HUD Controller (English, Responsive PC / Mobile / Gamepad)
-- Includes Top Bar, Event Banner, Left Quick Nav, 7 Modals (Upgrades, Black Market/Auction, Forge, Index, Rebirth, Rewards, Shop),
-- Bottom Gadget Hotbar + Jetpack Bar, 3s De-Rust Reveal Popup, & Dramatic Save-My-Loot Rescue Modal!

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local RelicConfig = require(RS:WaitForChild("Config"):WaitForChild("RelicConfig"))
local MutationConfig = require(RS.Config:WaitForChild("MutationConfig"))
local UpgradeConfig = require(RS.Config:WaitForChild("UpgradeConfig"))
local GameConfig = require(RS.Config:WaitForChild("GameConfig"))
local FormatUtil = require(RS:WaitForChild("Shared"):WaitForChild("FormatUtil"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Remotes = RS:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local MarketSync = Remotes:WaitForChild("MarketSync") :: RemoteEvent
local GlobalEventSync = Remotes:WaitForChild("GlobalEventSync") :: RemoteEvent
local DayNightSync = Remotes:WaitForChild("DayNightSync") :: RemoteEvent
local SaveLootPrompt = Remotes:WaitForChild("SaveLootPrompt") :: RemoteEvent
local ShopAction = Remotes:WaitForChild("ShopAction") :: RemoteEvent
local ActionRequest = Remotes:WaitForChild("ActionRequest") :: RemoteEvent
local UseGadget = Remotes:WaitForChild("UseGadget") :: RemoteEvent
local GetInitialState = Remotes:WaitForChild("GetInitialState") :: RemoteFunction
local GetMarketSnapshot = Remotes:WaitForChild("GetMarketSnapshot") :: RemoteFunction

local existingBus = player:FindFirstChild("ClientBus")
if not existingBus then
	existingBus = Instance.new("BindableEvent")
	existingBus.Name = "ClientBus"
	existingBus.Parent = player
end
local clientBus = existingBus :: BindableEvent

-- State caches
local state: any = {
	Coins = 0, Scrap = 0, IncomePerSec = 0, RebirthLevel = 0, FusionPity = 0,
	SpeedTrainXP = 0, SpeedTrainRequired = 10,
	OnboardingStep = 1, Upgrades = {}, Pedestals = {}, Inventory = {}, Index = {}, IndexCount = 0,
	OwnedPasses = {}, LuckBoostRemaining = 0, DailyStreak = 0, CanClaimDaily = true,
	SessionPlaySeconds = 0, FreeSpins = 1, BaseIndex = 0, FriendCount = 0,
	ShieldRemaining = 0, NewbieRemaining = 300, PolicyRestrictedRandom = false, IsStudio = false,
}
local marketState: any = {HotList = {}, RefreshRemaining = 900, Frenzy2x = false, Auction = nil}
local eventState: any = {ActiveId = nil, ActiveName = nil, ActiveRemaining = 0, NextIn = 240, ServerLuck = 1}
local dayNightState: any = {IsNight = false, DayNumber = 1, Remaining = 120}
local preferredInputMode = "Keyboard"
local activePanelName: string? = nil
local activeUpgradeCategory = "Mobility"

-- Destroy any previous HUD on reload
local oldGui = playerGui:FindFirstChild("AbyssStealHUD")
if oldGui then oldGui:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "AbyssStealHUD"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

-- === BRIGHT CARTOON "STEAL AN EGG" UI THEME PALETTE (Easy on the eyes, zero dark neon glare!) ===
local DARK_BG = Color3.fromRGB(252, 249, 240)       -- Warm creamy cartoon panel surface
local CARD_BG = Color3.fromRGB(238, 244, 255)       -- Soft sky-tinted card inner fill
local OUTLINE = Color3.fromRGB(36, 48, 76)          -- Crisp dark-navy cartoon ink border!
local CYAN = Color3.fromRGB(36, 148, 245)           -- Cheerful cartoon royal sky-blue
local MAGENTA = Color3.fromRGB(162, 86, 232)        -- Playful cartoon purple
local GOLD = Color3.fromRGB(238, 158, 18)           -- Warm sunny cartoon gold
local EMERALD = Color3.fromRGB(40, 188, 92)         -- Vibrant cartoon grass-mint green
local CRIMSON = Color3.fromRGB(232, 72, 86)         -- Friendly cartoon coral-red
local WHITE = Color3.fromRGB(38, 48, 74)            -- Crisp dark-navy body ink for bright cards!
local PURE_WHITE = Color3.fromRGB(255, 255, 255)    -- Pure white text on solid colorful buttons

local function styleCard(frame: GuiObject, strokeColor: Color3?, radius: number?)
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, radius or 14)
	cr.Parent = frame
	local st = Instance.new("UIStroke")
	st.Color = strokeColor or OUTLINE
	st.Thickness = 3
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = frame
end

local function makeLabel(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3?, bold: boolean?): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.Font = (bold == false) and Enum.Font.GothamMedium or Enum.Font.GothamBlack
	l.Text = text
	l.TextColor3 = color or WHITE
	l.TextScaled = true
	l.Parent = parent
	return l
end

local function makeButton(parent: Instance, text: string, size: UDim2, pos: UDim2, bgColor: Color3, textColor: Color3?, strokeColor: Color3?): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = bgColor
	b.Font = Enum.Font.GothamBlack
	b.Text = text
	b.TextColor3 = textColor or PURE_WHITE
	b.TextScaled = true
	b.AutoButtonColor = true
	b.Parent = parent
	styleCard(b, strokeColor or OUTLINE, 12)
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 10
	tc.MaxTextSize = 17
	tc.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 5)
	pad.Parent = b
	return b
end

-- ============================================================
-- 1. TOP HUD BAR (Cash, Income/s, Scrap, Event Pill, Shield Pill, Home)
-- ============================================================
local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Size = UDim2.new(0.96, 0, 0, 56)
topBar.Position = UDim2.new(0.02, 0, 0, 10)
topBar.BackgroundTransparency = 1
topBar.Parent = gui

-- Left Currency Pill
local currencyPill = Instance.new("Frame")
currencyPill.Size = UDim2.new(0, 360, 1, 0)
currencyPill.BackgroundColor3 = DARK_BG
currencyPill.BackgroundTransparency = 0.04
currencyPill.Parent = topBar
styleCard(currencyPill, OUTLINE, 16)

local cashLbl = makeLabel(currencyPill, "$0", UDim2.new(0.38, 0, 0.56, 0), UDim2.new(0.03, 0, 0.06, 0), EMERALD)
cashLbl.TextXAlignment = Enum.TextXAlignment.Left
local incomeLbl = makeLabel(currencyPill, "+$0/s", UDim2.new(0.38, 0, 0.36, 0), UDim2.new(0.03, 0, 0.60, 0), CYAN, false)
incomeLbl.TextXAlignment = Enum.TextXAlignment.Left

local scrapLbl = makeLabel(currencyPill, "SCRAP: 0", UDim2.new(0.32, 0, 0.54, 0), UDim2.new(0.42, 0, 0.22, 0), MAGENTA)
local friendLbl = makeLabel(currencyPill, "SPD 0 • R0", UDim2.new(0.24, 0, 0.54, 0), UDim2.new(0.75, 0, 0.22, 0), GOLD)

-- Center Event / Onboarding Guidance Pill
local centerPill = Instance.new("Frame")
centerPill.AnchorPoint = Vector2.new(0.5, 0)
centerPill.Size = UDim2.new(0, 336, 1, 0)
centerPill.Position = UDim2.new(0.5, 0, 0, 0)
centerPill.BackgroundColor3 = DARK_BG
centerPill.BackgroundTransparency = 0.04
centerPill.Parent = topBar
styleCard(centerPill, OUTLINE, 16)

local eventTitleLbl = makeLabel(centerPill, "NEXT EVENT: 4:00", UDim2.new(0.94, 0, 0.52, 0), UDim2.new(0.03, 0, 0.05, 0), GOLD)
local guideSubLbl = makeLabel(centerPill, "GRAB YOUR FIRST EGG & OUTRUN ROOKIE GUARDS!", UDim2.new(0.94, 0, 0.38, 0), UDim2.new(0.03, 0, 0.57, 0), CYAN, false)

-- Shield + Home Teleport Pill (cleanly tucked below Top-Left Cash Pill so Top-Right PlayerList is 100% unobstructed!)
local rightPill = Instance.new("Frame")
rightPill.Name = "ShieldStatusPill"
rightPill.AnchorPoint = Vector2.new(0, 0)
rightPill.Size = UDim2.new(0, 295, 0, 38)
rightPill.Position = UDim2.new(0.02, 0, 0, 72)
rightPill.BackgroundColor3 = DARK_BG
rightPill.BackgroundTransparency = 0.04
rightPill.Parent = gui
styleCard(rightPill, OUTLINE, 14)

local shieldStatusLbl = makeLabel(rightPill, "NEWBIE SHIELD: 5:00", UDim2.new(0.66, 0, 0.78, 0), UDim2.new(0.04, 0, 0.11, 0), CYAN)
shieldStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
local homeBtn = makeButton(rightPill, "BASE", UDim2.new(0.25, 0, 0.76, 0), UDim2.new(0.72, 0, 0.12, 0), CYAN, PURE_WHITE, OUTLINE)
homeBtn.MouseButton1Click:Connect(function()
	ActionRequest:FireServer("TeleportHome")
end)

-- ============================================================
-- 2. LEFT VERTICAL NAVIGATION RAIL (7 Clean One-Tap Buttons)
-- ============================================================
local leftRail = Instance.new("Frame")
leftRail.Name = "LeftNavRail"
leftRail.Size = UDim2.new(0, 128, 0, 360)
leftRail.Position = UDim2.new(0, 14, 0, 122)
leftRail.BackgroundTransparency = 1
leftRail.Parent = gui

local railLayout = Instance.new("UIListLayout")
railLayout.Padding = UDim.new(0, 6)
railLayout.Parent = leftRail

local navButtons: {[string]: TextButton} = {}
local NAV_ITEMS = {
	{Id = "Upgrades", Label = "UPGRADES", Color = CYAN},
	{Id = "BlackMarket", Label = "BLACK MARKET", Color = GOLD},
	{Id = "Forge", Label = "FUSION FORGE", Color = MAGENTA},
	{Id = "Index", Label = "INDEX", Color = Color3.fromRGB(90, 210, 255)},
	{Id = "Rebirth", Label = "REBIRTH", Color = Color3.fromRGB(255, 155, 45)},
	{Id = "Rewards", Label = "REWARDS", Color = EMERALD},
	{Id = "Shop", Label = "ROBUX SHOP", Color = Color3.fromRGB(255, 95, 175)},
}

-- Forward declare modal open/render
local renderActiveModal: () -> ()

local modalBackdrop = Instance.new("Frame")
modalBackdrop.Name = "ModalFrame"
modalBackdrop.AnchorPoint = Vector2.new(0.5, 0.5)
modalBackdrop.Size = UDim2.new(0.66, 0, 0.64, 0)
modalBackdrop.Position = UDim2.new(0.52, 0, 0.52, 0)
modalBackdrop.BackgroundColor3 = DARK_BG
modalBackdrop.BackgroundTransparency = 0.06
modalBackdrop.Visible = false
modalBackdrop.ZIndex = 10
modalBackdrop.Parent = gui
styleCard(modalBackdrop, CYAN, 18)

local modalSizeConstraint = Instance.new("UISizeConstraint")
modalSizeConstraint.MinSize = Vector2.new(440, 320)
modalSizeConstraint.MaxSize = Vector2.new(820, 520)
modalSizeConstraint.Parent = modalBackdrop

local modalHeader = Instance.new("Frame")
modalHeader.Size = UDim2.new(1, 0, 0, 52)
modalHeader.BackgroundColor3 = CARD_BG
modalHeader.ZIndex = 11
modalHeader.Parent = modalBackdrop
styleCard(modalHeader, nil, 16)

local modalTitleLbl = makeLabel(modalHeader, "PANEL", UDim2.new(0.75, 0, 0.72, 0), UDim2.new(0.03, 0, 0.14, 0), CYAN)
modalTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
modalTitleLbl.ZIndex = 12

local closeBtn = makeButton(modalHeader, "X", UDim2.new(0, 42, 0, 36), UDim2.new(1, -52, 0.5, -18), CRIMSON, PURE_WHITE)
closeBtn.ZIndex = 12
closeBtn.MouseButton1Click:Connect(function()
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

local function openPanel(panelId: string)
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
	local btn = makeButton(leftRail, item.Label, UDim2.new(1, 0, 0, 42), UDim2.new(), item.Color, PURE_WHITE, OUTLINE)
	btn.BackgroundTransparency = 0.02
	btn.MouseButton1Click:Connect(function()
		openPanel(item.Id)
	end)
	navButtons[item.Id] = btn
end

-- ============================================================
-- 3. BOTTOM GADGET HOTBAR + SHIELD LOCK + DROP + JETPACK FUEL
-- ============================================================
local bottomBar = Instance.new("Frame")
bottomBar.Name = "BottomHotbar"
bottomBar.AnchorPoint = Vector2.new(0.5, 1)
bottomBar.Size = UDim2.new(0, 680, 0, 74)
bottomBar.Position = UDim2.new(0.5, 0, 1, -12)
bottomBar.BackgroundTransparency = 1
bottomBar.Parent = gui

local hotLayout = Instance.new("UIListLayout")
hotLayout.FillDirection = Enum.FillDirection.Horizontal
hotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
hotLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
hotLayout.Padding = UDim.new(0, 7)
hotLayout.Parent = bottomBar

local HOTBAR_GADGETS = {
	{Id = "StunBaton", Key = "1", Label = "STUN", Color = CYAN},
	{Id = "TripwireTrap", Key = "2", Label = "TRAP", Color = MAGENTA},
	{Id = "HoloDecoy", Key = "3", Label = "DECOY", Color = Color3.fromRGB(115, 225, 255)},
	{Id = "RecallBeacon", Key = "4", Label = "RECALL", Color = EMERALD},
	{Id = "OpticalCloak", Key = "5", Label = "CLOAK", Color = Color3.fromRGB(185, 120, 255)},
	{Id = "QuantumGrapple", Key = "6", Label = "GRAPPLE", Color = GOLD},
}

local gadgetCards: {[string]: {Btn: TextButton, Sub: TextLabel, KeyBadge: TextLabel}} = {}
for _, g in HOTBAR_GADGETS do
	local b = makeButton(bottomBar, "", UDim2.new(0, 82, 0, 64), UDim2.new(), DARK_BG, WHITE, OUTLINE)
	b.BackgroundTransparency = 0.02
	local keyBadge = makeLabel(b, "[" .. g.Key .. "]", UDim2.new(0.45, 0, 0.34, 0), UDim2.new(0.04, 0, 0.04, 0), g.Color)
	keyBadge.TextXAlignment = Enum.TextXAlignment.Left
	makeLabel(b, g.Label, UDim2.new(0.94, 0, 0.36, 0), UDim2.new(0.03, 0, 0.34, 0), WHITE)
	local sub = makeLabel(b, "LOCKED", UDim2.new(0.94, 0, 0.26, 0), UDim2.new(0.03, 0, 0.72, 0), Color3.fromRGB(115, 128, 152), false)

	b.MouseButton1Click:Connect(function()
		local cam = workspace.CurrentCamera
		UseGadget:FireServer(g.Id, cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1))
	end)
	gadgetCards[g.Id] = {Btn = b, Sub = sub, KeyBadge = keyBadge}
end

-- Shield Lock Quick Button [L] & Drop Relic Button [G]
local lockQuickBtn = makeButton(bottomBar, "[L]\nLOCK", UDim2.new(0, 74, 0, 64), UDim2.new(), EMERALD, PURE_WHITE, OUTLINE)
lockQuickBtn.MouseButton1Click:Connect(function()
	ActionRequest:FireServer("LockShield")
end)

local dropQuickBtn = makeButton(bottomBar, "[G]\nDROP", UDim2.new(0, 68, 0, 64), UDim2.new(), CRIMSON, PURE_WHITE, OUTLINE)
dropQuickBtn.Visible = false
dropQuickBtn.MouseButton1Click:Connect(function()
	ActionRequest:FireServer("DropRelic")
end)

-- Jetpack Fuel Bar (appears cleanly above hotbar when Jetpack Lv.1+ is unlocked)
local fuelFrame = Instance.new("Frame")
fuelFrame.AnchorPoint = Vector2.new(0.5, 1)
fuelFrame.Size = UDim2.new(0, 220, 0, 14)
fuelFrame.Position = UDim2.new(0.5, 0, 1, -84)
fuelFrame.BackgroundColor3 = DARK_BG
fuelFrame.Visible = false
fuelFrame.Parent = gui
styleCard(fuelFrame, CYAN, 7)
local fuelFill = Instance.new("Frame")
fuelFill.Size = UDim2.fromScale(1, 1)
fuelFill.BackgroundColor3 = CYAN
fuelFill.Parent = fuelFrame
styleCard(fuelFill, nil, 7)

-- ============================================================
-- 4. TOAST STACK, SECRET BANNER, DE-RUST REVEAL & SAVE-MY-LOOT MODAL
-- ============================================================
local toastStack = Instance.new("Frame")
toastStack.AnchorPoint = Vector2.new(0.5, 0)
toastStack.Size = UDim2.new(0, 520, 0, 190)
toastStack.Position = UDim2.new(0.5, 0, 0, 74)
toastStack.BackgroundTransparency = 1
toastStack.ZIndex = 20
toastStack.Parent = gui
local toastLayout = Instance.new("UIListLayout")
toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
toastLayout.Padding = UDim.new(0, 6)
toastLayout.Parent = toastStack

local function pushToast(msg: string, kind: string?, duration: number?)
	local col = CYAN
	if kind == "Success" then col = EMERALD
	elseif kind == "Warning" then col = CRIMSON
	elseif kind == "Banner" then col = GOLD
	elseif kind == "Secret" then col = MAGENTA end

	local pill = Instance.new("Frame")
	pill.Size = UDim2.new(1, 0, 0, kind == "Secret" and 48 or 36)
	pill.BackgroundColor3 = DARK_BG
	pill.BackgroundTransparency = 0.08
	pill.ZIndex = 21
	pill.Parent = toastStack
	styleCard(pill, col, 12)

	local lbl = makeLabel(pill, msg, UDim2.new(0.94, 0, 0.84, 0), UDim2.new(0.03, 0, 0.08, 0), col)
	lbl.ZIndex = 22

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

-- Dramatic 3s De-Rust Reveal Popup Card
local revealCard = Instance.new("Frame")
revealCard.AnchorPoint = Vector2.new(0.5, 0.5)
revealCard.Size = UDim2.new(0, 380, 0, 180)
revealCard.Position = UDim2.new(0.5, 0, 0.34, 0)
revealCard.BackgroundColor3 = DARK_BG
revealCard.Visible = false
revealCard.ZIndex = 30
revealCard.Parent = gui
styleCard(revealCard, GOLD, 18)

local revHeader = makeLabel(revealCard, "DE-RUST COMPLETE!", UDim2.new(0.92, 0, 0.22, 0), UDim2.new(0.04, 0, 0.06, 0), CYAN)
revHeader.ZIndex = 31
local revName = makeLabel(revealCard, "Cyber Pulse Egg", UDim2.new(0.92, 0, 0.30, 0), UDim2.new(0.04, 0, 0.28, 0), GOLD)
revName.ZIndex = 31
local revMut = makeLabel(revealCard, "[Neon]  •  +$15/s", UDim2.new(0.92, 0, 0.22, 0), UDim2.new(0.04, 0, 0.58, 0), EMERALD)
revMut.ZIndex = 31
local revFooter = makeLabel(revealCard, "Auto-placed on Pedestal #1! Step on the green pad!", UDim2.new(0.92, 0, 0.16, 0), UDim2.new(0.04, 0, 0.80, 0), WHITE, false)
revFooter.ZIndex = 31

-- Dramatic 3.5s "Save My Loot!" Rescue Modal when knocked down carrying loot
local rescueCard = Instance.new("Frame")
rescueCard.AnchorPoint = Vector2.new(0.5, 0.5)
rescueCard.Size = UDim2.new(0, 380, 0, 170)
rescueCard.Position = UDim2.new(0.5, 0, 0.62, 0)
rescueCard.BackgroundColor3 = Color3.fromRGB(255, 240, 242)
rescueCard.Visible = false
rescueCard.ZIndex = 35
rescueCard.Parent = gui
styleCard(rescueCard, CRIMSON, 16)

local resTitle = makeLabel(rescueCard, "LOOT DROPPED! SAVE IT NOW!", UDim2.new(0.92, 0, 0.26, 0), UDim2.new(0.04, 0, 0.06, 0), CRIMSON)
resTitle.ZIndex = 36
local resInfo = makeLabel(rescueCard, "Rescue Relic & Teleport Home (29 R$)", UDim2.new(0.92, 0, 0.24, 0), UDim2.new(0.04, 0, 0.34, 0), WHITE, false)
resInfo.ZIndex = 36
local resBtn = makeButton(rescueCard, "SAVE MY LOOT (29 R$)", UDim2.new(0.56, 0, 0.32, 0), UDim2.new(0.04, 0, 0.62, 0), EMERALD, PURE_WHITE)
resBtn.ZIndex = 36
local resSkip = makeButton(rescueCard, "SKIP", UDim2.new(0.32, 0, 0.32, 0), UDim2.new(0.64, 0, 0.62, 0), CARD_BG, WHITE)
resSkip.ZIndex = 36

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
-- 5. MODAL CONTENT RENDERERS (ALL 7 GAME PANELS!)
-- ============================================================
local modalOrderCounter = 0
local function clearModalBody()
	modalOrderCounter = 0
	for _, c in modalBody:GetChildren() do
		c:Destroy()
	end
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = modalBody
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 8)
	list.Parent = modalBody
end

local function makeRowCard(height: number, strokeCol: Color3?): Frame
	modalOrderCounter += 1
	local f = Instance.new("Frame")
	f.LayoutOrder = modalOrderCounter
	f.Size = UDim2.new(0.98, 0, 0, height)
	f.BackgroundColor3 = CARD_BG
	f.ZIndex = 12
	f.Parent = modalBody
	styleCard(f, strokeCol or Color3.fromRGB(50, 62, 95), 12)
	return f
end

local function renderUpgradesPanel()
	modalTitleLbl.Text = "UPGRADES SHOP  —  4 CORE TRACKS"
	clearModalBody()

	-- Category tab row
	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(0.98, 0, 0, 38)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 12
	tabBar.Parent = modalBody
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.Padding = UDim.new(0, 8)
	tl.Parent = tabBar

	for _, cat in UpgradeConfig.Categories do
		local isSel = (cat == activeUpgradeCategory)
		local tb = makeButton(tabBar, cat:upper(), UDim2.new(0.235, 0, 1, 0), UDim2.new(), isSel and CYAN or CARD_BG, isSel and PURE_WHITE or WHITE, OUTLINE)
		tb.ZIndex = 13
		tb.MouseButton1Click:Connect(function()
			activeUpgradeCategory = cat
			renderActiveModal()
		end)
	end

	-- Live Treadmill Training Progress Banner inside Upgrades -> Mobility!
	if activeUpgradeCategory == "Mobility" then
		local tmRow = makeRowCard(56, EMERALD)
		local xp = state.SpeedTrainXP or 0
		local req = state.SpeedTrainRequired or 10
		local tLbl = makeLabel(tmRow, string.format("FREE SPEED TREADMILL:  %d / %d XP  —  Jog on your Base or Plaza Treadmill to level up Speed for FREE!", xp, req), UDim2.new(0.96, 0, 0.78, 0), UDim2.new(0.02, 0, 0.11, 0), EMERALD)
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.ZIndex = 13
	end

	for _, upgId in UpgradeConfig.OrderedIds do
		local def = UpgradeConfig.Upgrades[upgId]
		if not def or def.Category ~= activeUpgradeCategory then continue end
		local lv = (state.Upgrades and state.Upgrades[upgId]) or 0
		local isMax = lv >= def.MaxLevel
		local cost = UpgradeConfig.GetCost(upgId, lv)
		local canAfford = (not isMax) and ((state.Coins or 0) >= cost)

		local row = makeRowCard(76, canAfford and EMERALD or CYAN)
		local nameLbl = makeLabel(row, string.format("%s  (Lv.%d / %d)", def.Name, lv, def.MaxLevel), UDim2.new(0.68, 0, 0.42, 0), UDim2.new(0.02, 0, 0.08, 0), CYAN)
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.ZIndex = 13
		local descLbl = makeLabel(row, def.Description, UDim2.new(0.68, 0, 0.42, 0), UDim2.new(0.02, 0, 0.52, 0), WHITE, false)
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.ZIndex = 13

		local btnText = isMax and "MAXED" or ("BUY " .. FormatUtil.Cash(cost))
		local buyBtn = makeButton(row, btnText, UDim2.new(0.26, 0, 0.68, 0), UDim2.new(0.72, 0, 0.16, 0), isMax and Color3.fromRGB(168, 178, 198) or (canAfford and EMERALD or Color3.fromRGB(198, 206, 222)), canAfford and PURE_WHITE or WHITE)
		buyBtn.ZIndex = 13
		if not isMax then
			buyBtn.MouseButton1Click:Connect(function()
				ShopAction:FireServer("BuyUpgrade", upgId)
			end)
		end
	end
end

local function renderBlackMarketPanel()
	modalTitleLbl.Text = "NEON BLACK MARKET  &  ANONYMOUS AUCTION"
	clearModalBody()

	-- Section A: 15-Minute Hot Demand Board
	local hotCard = makeRowCard(92, GOLD)
	local hotHeader = makeLabel(hotCard, string.format("15-MIN HOT DEMAND (Refreshes in %s)%s", FormatUtil.Time(marketState.RefreshRemaining or 0), marketState.Frenzy2x and "  •  2x FRENZY ACTIVE!" or ""), UDim2.new(0.96, 0, 0.34, 0), UDim2.new(0.02, 0, 0.06, 0), GOLD)
	hotHeader.TextXAlignment = Enum.TextXAlignment.Left
	hotHeader.ZIndex = 13

	local hotTexts = {}
	for _, h in (marketState.HotList or {}) do
		table.insert(hotTexts, string.format("%s: %.1fx", h.Label, h.Multiplier))
	end
	local hotBody = makeLabel(hotCard, #hotTexts > 0 and table.concat(hotTexts, "   |   ") or "Loading market trends...", UDim2.new(0.96, 0, 0.48, 0), UDim2.new(0.02, 0, 0.46, 0), WHITE)
	hotBody.TextXAlignment = Enum.TextXAlignment.Left
	hotBody.ZIndex = 13

	-- Section B: Live 60s Anonymous Auction House (with AI Floor Bidder!)
	local aucCard = makeRowCard(104, MAGENTA)
	local auc = marketState.Auction
	if auc then
		local t1 = makeLabel(aucCard, string.format("LIVE AUCTION (%ds): %s (%s) %s", math.ceil(auc.Remaining or 0), auc.RelicName, auc.Rarity, FormatUtil.FormatMutations(auc.Mutations)), UDim2.new(0.70, 0, 0.40, 0), UDim2.new(0.02, 0, 0.08, 0), MAGENTA)
		t1.TextXAlignment = Enum.TextXAlignment.Left
		t1.ZIndex = 13
		local t2 = makeLabel(aucCard, string.format("Current Bid: %s  |  Leader: %s  |  Cap: %s (5-12%% tax)", FormatUtil.Cash(auc.CurrentBid), auc.HighBidderAlias, FormatUtil.Cash(auc.MaxBid)), UDim2.new(0.70, 0, 0.40, 0), UDim2.new(0.02, 0, 0.52, 0), WHITE, false)
		t2.TextXAlignment = Enum.TextXAlignment.Left
		t2.ZIndex = 13

		local nextBid = auc.HighBidderAlias == "Opening Reserve" and auc.CurrentBid or math.floor(auc.CurrentBid * 1.08 + 1)
		local bidBtn = makeButton(aucCard, "BID " .. FormatUtil.Cash(math.min(nextBid, auc.MaxBid)), UDim2.new(0.24, 0, 0.64, 0), UDim2.new(0.74, 0, 0.18, 0), GOLD, PURE_WHITE)
		bidBtn.ZIndex = 13
		bidBtn.MouseButton1Click:Connect(function()
			ShopAction:FireServer("PlaceBid", math.min(nextBid, auc.MaxBid))
		end)
	else
		local t1 = makeLabel(aucCard, "ANONYMOUS AUCTION HOUSE — OPEN FOR LISTINGS!", UDim2.new(0.96, 0, 0.42, 0), UDim2.new(0.02, 0, 0.12, 0), MAGENTA)
		t1.TextXAlignment = Enum.TextXAlignment.Left
		t1.ZIndex = 13
		local t2 = makeLabel(aucCard, "List any Epic+ relic from your Inventory below for a 60s auction! Smart AI Floor Brokers guarantee fair liquidity (85%-115%).", UDim2.new(0.96, 0, 0.40, 0), UDim2.new(0.02, 0, 0.54, 0), WHITE, false)
		t2.TextXAlignment = Enum.TextXAlignment.Left
		t2.ZIndex = 13
	end

	-- Section C: Player Inventory (Instant Sell / List Auction / Vault Lock)
	modalOrderCounter += 1
	local invHeader = makeLabel(modalBody, "YOUR INVENTORY RELICS (Pick up from pedestals to sell, auction, or Vault-Lock for Rebirth):", UDim2.new(0.98, 0, 0, 26), UDim2.new(), CYAN)
	invHeader.LayoutOrder = modalOrderCounter
	invHeader.TextXAlignment = Enum.TextXAlignment.Left
	invHeader.ZIndex = 12

	local inv = state.Inventory or {}
	if #inv == 0 then
		local empty = makeRowCard(56)
		local el = makeLabel(empty, "Inventory empty! De-rust relics or pick one up from a pedestal to sell/auction.", UDim2.new(0.94, 0, 0.7, 0), UDim2.new(0.03, 0, 0.15, 0), Color3.fromRGB(175, 185, 210), false)
		el.ZIndex = 13
		return
	end

	for _, item in inv do
		local def = RelicConfig.ById[item.RelicId]
		if not def then continue end
		local rCol = GameConfig.RarityColors[def.Rarity] or CYAN
		local baseVal = FormatUtil.GetRelicMarketValue(item.RelicId, item.Mutations)
		local hotMult = 1.0
		for _, h in (marketState.HotList or {}) do
			if h.Kind == "Series" and h.Key == def.Series then hotMult = math.max(hotMult, h.Multiplier) end
			if h.Kind == "Mutation" then
				for _, m in (item.Mutations or {}) do
					if m == h.Key then hotMult = math.max(hotMult, h.Multiplier) end
				end
			end
		end
		if marketState.Frenzy2x then hotMult *= 2.0 end
		local sellPrice = math.floor(baseVal * hotMult + 0.5)

		local row = makeRowCard(68, rCol)
		local title = makeLabel(row, string.format("%s (%s) %s %s", def.Name, def.Rarity, FormatUtil.FormatMutations(item.Mutations), item.Locked and "[LOCKED]" or ""), UDim2.new(0.50, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), rCol)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.ZIndex = 13
		local sub = makeLabel(row, string.format("Series: %s  |  Instant Payout: %s (%.1fx)", def.Series, FormatUtil.Cash(sellPrice), hotMult), UDim2.new(0.50, 0, 0.38, 0), UDim2.new(0.02, 0, 0.56, 0), WHITE, false)
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.ZIndex = 13

		local lockBtn = makeButton(row, item.Locked and "UNLOCK" or "LOCK", UDim2.new(0.12, 0, 0.66, 0), UDim2.new(0.53, 0, 0.17, 0), item.Locked and GOLD or Color3.fromRGB(198, 206, 222), item.Locked and PURE_WHITE or WHITE)
		lockBtn.ZIndex = 13
		lockBtn.MouseButton1Click:Connect(function()
			ShopAction:FireServer("ToggleLock", item.Uid)
		end)

		local sellBtn = makeButton(row, "SELL " .. FormatUtil.Cash(sellPrice), UDim2.new(0.16, 0, 0.66, 0), UDim2.new(0.66, 0, 0.17, 0), EMERALD, PURE_WHITE)
		sellBtn.ZIndex = 13
		sellBtn.MouseButton1Click:Connect(function()
			ShopAction:FireServer("InstantSell", item.Uid)
		end)

		local isAucEligible = (GameConfig.RarityRank[def.Rarity] or 1) >= GameConfig.BlackMarket.MinAuctionRarityRank
		local aucBtn = makeButton(row, isAucEligible and "AUCTION" or "EPIC+", UDim2.new(0.15, 0, 0.66, 0), UDim2.new(0.83, 0, 0.17, 0), isAucEligible and MAGENTA or Color3.fromRGB(198, 206, 222), isAucEligible and PURE_WHITE or WHITE)
		aucBtn.ZIndex = 13
		if isAucEligible then
			aucBtn.MouseButton1Click:Connect(function()
				ShopAction:FireServer("ListAuction", item.Uid)
			end)
		end
	end
end

local function renderForgePanel()
	modalTitleLbl.Text = "ABYSS FUSION FORGE  —  3-TO-1 SYNTHESIS & 10-PITY"
	clearModalBody()

	-- Pity Bar Card
	local pity = state.FusionPity or 0
	local pCard = makeRowCard(84, MAGENTA)
	local pLbl = makeLabel(pCard, string.format("HIGH-MUTATION PITY PROGRESS:  %d / 10  (10th Fusion GUARANTEES Dark Matter / Glitch / Cosmic!)", pity), UDim2.new(0.96, 0, 0.40, 0), UDim2.new(0.02, 0, 0.08, 0), MAGENTA)
	pLbl.TextXAlignment = Enum.TextXAlignment.Left
	pLbl.ZIndex = 13

	local barBg = Instance.new("Frame")
	barBg.Size = UDim2.new(0.96, 0, 0.28, 0)
	barBg.Position = UDim2.new(0.02, 0, 0.58, 0)
	barBg.BackgroundColor3 = DARK_BG
	barBg.ZIndex = 13
	barBg.Parent = pCard
	styleCard(barBg, MAGENTA, 8)
	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(math.clamp(pity / 10, 0.03, 1), 1)
	barFill.BackgroundColor3 = MAGENTA
	barFill.ZIndex = 14
	barFill.Parent = barBg
	styleCard(barFill, nil, 8)

	-- Count unlocked inventory relics by rarity
	local counts: {[string]: number} = {Common = 0, Rare = 0, Epic = 0, Legendary = 0, Mythic = 0}
	for _, item in (state.Inventory or {}) do
		if not item.Locked then
			local def = RelicConfig.ById[item.RelicId]
			if def and counts[def.Rarity] ~= nil then
				counts[def.Rarity] += 1
			end
		end
	end

	local pairsList = {
		{In = "Common", Out = "Rare"},
		{In = "Rare", Out = "Epic"},
		{In = "Epic", Out = "Legendary"},
		{In = "Legendary", Out = "Mythic"},
		{In = "Mythic", Out = "Secret (35% on Pity) / High Mythic"},
	}
	for _, pr in pairsList do
		local have = counts[pr.In] or 0
		local ready = have >= 3
		local rCol = GameConfig.RarityColors[pr.In] or CYAN
		local row = makeRowCard(66, ready and EMERALD or rCol)
		local t1 = makeLabel(row, string.format("Fuse 3x %s  ->  1x %s", pr.In, pr.Out), UDim2.new(0.68, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), rCol)
		t1.TextXAlignment = Enum.TextXAlignment.Left
		t1.ZIndex = 13
		local t2 = makeLabel(row, string.format("Unlocked in Inventory: %d / 3", have), UDim2.new(0.68, 0, 0.38, 0), UDim2.new(0.02, 0, 0.56, 0), WHITE, false)
		t2.TextXAlignment = Enum.TextXAlignment.Left
		t2.ZIndex = 13

		local fBtn = makeButton(row, ready and "FUSE 3 -> 1" or "NEED 3", UDim2.new(0.24, 0, 0.66, 0), UDim2.new(0.74, 0, 0.17, 0), ready and MAGENTA or Color3.fromRGB(198, 206, 222), ready and PURE_WHITE or WHITE)
		fBtn.ZIndex = 13
		if ready then
			fBtn.MouseButton1Click:Connect(function()
				ShopAction:FireServer("FuseRelics", pr.In)
			end)
		end
	end

	-- Abyss Scrap Craft (converts 25% Raid/Boss Scrap Insurance into guaranteed Mutated Relics!)
	local scRow = makeRowCard(74, GOLD)
	local sHave = state.Scrap or 0
	local sCost = GameConfig.Fusion.ScrapCraftCost
	local t1 = makeLabel(scRow, "ABYSS SCRAP SYNTHESIS (Guaranteed Mutated Rare / Epic / Legendary!)", UDim2.new(0.68, 0, 0.46, 0), UDim2.new(0.02, 0, 0.08, 0), GOLD)
	t1.TextXAlignment = Enum.TextXAlignment.Left
	t1.ZIndex = 13
	local t2 = makeLabel(scRow, string.format("Your Abyss Scrap: %d  |  Cost: %d Scrap (Earn 25%% Scrap on any Raid/Boss drop!)", sHave, sCost), UDim2.new(0.68, 0, 0.40, 0), UDim2.new(0.02, 0, 0.54, 0), WHITE, false)
	t2.TextXAlignment = Enum.TextXAlignment.Left
	t2.ZIndex = 13
	local sBtn = makeButton(scRow, "CRAFT (" .. sCost .. ")", UDim2.new(0.24, 0, 0.66, 0), UDim2.new(0.74, 0, 0.17, 0), sHave >= sCost and GOLD or Color3.fromRGB(198, 206, 222), sHave >= sCost and PURE_WHITE or WHITE)
	sBtn.ZIndex = 13
	sBtn.MouseButton1Click:Connect(function()
		ShopAction:FireServer("ScrapCraft")
	end)
end

local function renderIndexPanel()
	local idxCount = state.IndexCount or 0
	local incBonus, luckBonus = FormatUtil.GetIndexBonuses(idxCount)
	modalTitleLbl.Text = string.format("RELIC INDEX (%d DISCOVERED)  •  +%d%% CASH  •  +%d%% LUCK", idxCount, math.floor(incBonus * 100), math.floor(luckBonus * 100))
	clearModalBody()

	-- Milestones strip
	local msCard = makeRowCard(72, CYAN)
	local parts = {}
	for _, ms in GameConfig.IndexMilestones do
		local done = idxCount >= ms.Count
		table.insert(parts, string.format("%s%d (+%d%% Cash/+%d%% Luck)", done and "[OK] " or "", ms.Count, math.floor(ms.IncomeBonus * 100), math.floor(ms.LuckBonus * 100)))
	end
	local ml = makeLabel(msCard, table.concat(parts, "  |  "), UDim2.new(0.96, 0, 0.84, 0), UDim2.new(0.02, 0, 0.08, 0), WHITE, false)
	ml.TextWrapped = true
	ml.ZIndex = 13

	-- All 30 Relics Discovery List
	for _, def in RelicConfig.Relics do
		local discovered = state.Index and state.Index[def.Id] == true
		local rCol = GameConfig.RarityColors[def.Rarity] or CYAN
		local row = makeRowCard(48, discovered and rCol or Color3.fromRGB(45, 50, 68))
		local t1 = makeLabel(row, string.format("%s  [%s • %s]", discovered and def.Name or "??? (Undiscovered)", def.Rarity, def.Series), UDim2.new(0.68, 0, 0.72, 0), UDim2.new(0.02, 0, 0.14, 0), discovered and rCol or Color3.fromRGB(130, 140, 165))
		t1.TextXAlignment = Enum.TextXAlignment.Left
		t1.ZIndex = 13
		local t2 = makeLabel(row, discovered and ("Base: " .. FormatUtil.Cash(def.BaseIncome) .. "/s") or "LOCKED", UDim2.new(0.26, 0, 0.72, 0), UDim2.new(0.72, 0, 0.14, 0), discovered and EMERALD or Color3.fromRGB(110, 118, 140))
		t2.ZIndex = 13
	end
end

local function renderRebirthPanel()
	local curR = state.RebirthLevel or 0
	modalTitleLbl.Text = string.format("REBIRTH ASCENSION  (CURRENT: R%d • %.1fx INCOME)", curR, FormatUtil.GetRebirthMultiplier(curR))
	clearModalBody()

	local nextTier = GameConfig.RebirthTiers[curR + 1]
	if not nextTier then
		local maxCard = makeRowCard(96, GOLD)
		local l = makeLabel(maxCard, "MAX REBIRTH TIER REACHED! You are the Neon Singularity (10.0x Permanent Cash)!", UDim2.new(0.94, 0, 0.8, 0), UDim2.new(0.03, 0, 0.1, 0), GOLD)
		l.ZIndex = 13
		return
	end

	local reqCard = makeRowCard(120, GOLD)
	local t1 = makeLabel(reqCard, string.format("NEXT TIER: REBIRTH %d  —  [%s]", nextTier.Level, nextTier.Title), UDim2.new(0.96, 0, 0.30, 0), UDim2.new(0.02, 0, 0.06, 0), nextTier.TitleColor)
	t1.TextXAlignment = Enum.TextXAlignment.Left
	t1.ZIndex = 13
	local t2 = makeLabel(reqCard, string.format("REWARDS: %.1fx Permanent Cash  •  +%ds Base Shield  •  Unlocks Base Floor %d  •  Glowing Title", nextTier.IncomeMult, nextTier.ShieldBonus, nextTier.FloorUnlock), UDim2.new(0.96, 0, 0.28, 0), UDim2.new(0.02, 0, 0.38, 0), EMERALD, false)
	t2.TextXAlignment = Enum.TextXAlignment.Left
	t2.ZIndex = 13
	local t3 = makeLabel(reqCard, string.format("REQUIREMENTS: %s Cash  +  Own any %s+ Relic (Placed or Inventory)", FormatUtil.Cash(nextTier.CostCoins), nextTier.RequiredRarity), UDim2.new(0.96, 0, 0.26, 0), UDim2.new(0.02, 0, 0.68, 0), WHITE, false)
	t3.TextXAlignment = Enum.TextXAlignment.Left
	t3.ZIndex = 13

	local fairCard = makeRowCard(76, CYAN)
	local fl = makeLabel(fairCard, "FAIR REBIRTH RULES: Resets ordinary Cash, basic upgrades & unlocked relics. YOU KEEP: Full Relic Index, All Game Passes, Abyss Scrap, All 6 Gadgets, and up to 4 VAULT-LOCKED Relics!", UDim2.new(0.96, 0, 0.84, 0), UDim2.new(0.02, 0, 0.08, 0), CYAN, false)
	fl.TextWrapped = true
	fl.ZIndex = 13

	modalOrderCounter += 1
	local canCash = (state.Coins or 0) >= nextTier.CostCoins
	local rebBtn = makeButton(modalBody, canCash and ("ASCEND TO REBIRTH " .. nextTier.Level) or ("NEED " .. FormatUtil.Cash(nextTier.CostCoins)), UDim2.new(0.98, 0, 0, 56), UDim2.new(), canCash and GOLD or Color3.fromRGB(198, 206, 222), canCash and PURE_WHITE or WHITE, OUTLINE)
	rebBtn.LayoutOrder = modalOrderCounter
	rebBtn.ZIndex = 13
	rebBtn.MouseButton1Click:Connect(function()
		ShopAction:FireServer("DoRebirth")
	end)
end

local function renderRewardsPanel()
	modalTitleLbl.Text = "DAILY 7-DAY STREAK  &  ONLINE SPIN WHEEL"
	clearModalBody()

	-- 7-Day Login Streak Card
	local dCard = makeRowCard(120, EMERALD)
	local dTitle = makeLabel(dCard, string.format("7-DAY LOGIN STREAK (Day %d / 7)  —  Day 7: Neon Mythic Relic!", state.DailyStreak or 0), UDim2.new(0.68, 0, 0.34, 0), UDim2.new(0.02, 0, 0.08, 0), EMERALD)
	dTitle.TextXAlignment = Enum.TextXAlignment.Left
	dTitle.ZIndex = 13

	local dayStrs = {}
	for _, r in GameConfig.DailyRewards do
		table.insert(dayStrs, string.format("D%d: %s", r.Day, r.Label))
	end
	local dList = makeLabel(dCard, table.concat(dayStrs, "  |  "), UDim2.new(0.68, 0, 0.48, 0), UDim2.new(0.02, 0, 0.46, 0), WHITE, false)
	dList.TextWrapped = true
	dList.TextXAlignment = Enum.TextXAlignment.Left
	dList.ZIndex = 13

	local claimBtn = makeButton(dCard, state.CanClaimDaily and "CLAIM DAILY!" or "CLAIMED", UDim2.new(0.25, 0, 0.58, 0), UDim2.new(0.73, 0, 0.21, 0), state.CanClaimDaily and EMERALD or Color3.fromRGB(198, 206, 222), state.CanClaimDaily and PURE_WHITE or WHITE)
	claimBtn.ZIndex = 13
	if state.CanClaimDaily then
		claimBtn.MouseButton1Click:Connect(function()
			ActionRequest:FireServer("ClaimDaily")
		end)
	end

	-- 10 / 20 / 30 Min Online Spin Wheel (100% transparent odds!)
	local wCard = makeRowCard(142, GOLD)
	local spins = state.FreeSpins or 0
	local playMin = math.floor((state.SessionPlaySeconds or 0) / 60)
	local wTitle = makeLabel(wCard, string.format("FREE ONLINE SPIN WHEEL  —  %d Spin(s) Ready  (Played: %dm | Free spins at 10m / 20m / 30m!)", spins, playMin), UDim2.new(0.70, 0, 0.28, 0), UDim2.new(0.02, 0, 0.06, 0), GOLD)
	wTitle.TextXAlignment = Enum.TextXAlignment.Left
	wTitle.ZIndex = 13

	local oddsParts = {}
	for _, pr in GameConfig.SpinWheelPrizes do
		table.insert(oddsParts, string.format("%s (%d%%)", pr.Label, pr.Percent))
	end
	local wOdds = makeLabel(wCard, "EXACT ODDS (Total 100%): " .. table.concat(oddsParts, "  •  "), UDim2.new(0.70, 0, 0.56, 0), UDim2.new(0.02, 0, 0.38, 0), WHITE, false)
	wOdds.TextWrapped = true
	wOdds.TextXAlignment = Enum.TextXAlignment.Left
	wOdds.ZIndex = 13

	local spinBtn = makeButton(wCard, spins > 0 and ("SPIN (" .. spins .. ")") or "PLAY TO EARN", UDim2.new(0.24, 0, 0.56, 0), UDim2.new(0.74, 0, 0.22, 0), spins > 0 and GOLD or Color3.fromRGB(198, 206, 222), spins > 0 and PURE_WHITE or WHITE)
	spinBtn.ZIndex = 13
	if spins > 0 then
		spinBtn.MouseButton1Click:Connect(function()
			ActionRequest:FireServer("SpinWheel")
		end)
	end

	-- Friend Aura Banner
	local fCard = makeRowCard(56, CYAN)
	local fl = makeLabel(fCard, string.format("PLAY WITH FRIENDS AURA: +%d%% Active (%d Friend(s) in Server — +10%% per friend up to +50%%!)", math.min(5, state.FriendCount or 0) * 10, state.FriendCount or 0), UDim2.new(0.96, 0, 0.76, 0), UDim2.new(0.02, 0, 0.12, 0), CYAN)
	fl.ZIndex = 13
end

local function renderShopPanel()
	modalTitleLbl.Text = "ROBUX SHOP  —  FAIR PERKS & SERVER BOOSTS" .. (state.IsStudio and " (STUDIO SANDBOX)" or "")
	clearModalBody()

	-- PolicyService Paid Random Item Transparency Odds Card!
	local oddsCard = makeRowCard(68, CYAN)
	local oddsList = MutationConfig.GetDisplayedOdds(2.0)
	local oStr = {}
	for _, o in oddsList do table.insert(oStr, string.format("%s: %.1f%%", o.Name, o.Percent)) end
	local ol = makeLabel(oddsCard, "2x LUCK MUTATION ODDS (100% Transparent): " .. table.concat(oStr, " | "), UDim2.new(0.96, 0, 0.84, 0), UDim2.new(0.02, 0, 0.08, 0), CYAN, false)
	ol.TextWrapped = true
	ol.ZIndex = 13

	-- Game Passes
	for _, passKey in {"StarterPack", "AutoCollect", "ExtraCarry", "LuckScanner", "DoubleCash", "VIP"} do
		local def = GameConfig.GamePasses[passKey]
		if not def then continue end
		if def.IsRandomItem and state.PolicyRestrictedRandom then continue end -- PolicyService Compliance!
		local owned = state.OwnedPasses and state.OwnedPasses[passKey] == true
		local row = makeRowCard(66, owned and EMERALD or GOLD)
		local t1 = makeLabel(row, def.Name .. "  (Permanent Pass)", UDim2.new(0.68, 0, 0.44, 0), UDim2.new(0.02, 0, 0.08, 0), GOLD)
		t1.TextXAlignment = Enum.TextXAlignment.Left
		t1.ZIndex = 13
		local t2 = makeLabel(row, def.Description, UDim2.new(0.68, 0, 0.40, 0), UDim2.new(0.02, 0, 0.54, 0), WHITE, false)
		t2.TextXAlignment = Enum.TextXAlignment.Left
		t2.ZIndex = 13

		local b = makeButton(row, owned and "OWNED" or (def.PriceRobux .. " R$"), UDim2.new(0.24, 0, 0.66, 0), UDim2.new(0.74, 0, 0.17, 0), owned and EMERALD or GOLD, PURE_WHITE)
		b.ZIndex = 13
		if not owned then
			b.MouseButton1Click:Connect(function()
				ShopAction:FireServer("BuyPass", passKey)
			end)
		end
	end

	-- Developer Products
	for _, prodKey in {"ShieldExtend", "ServerLuck2x", "SummonMeteor", "ShieldBreaker"} do
		local def = GameConfig.DevProducts[prodKey]
		if not def then continue end
		if def.IsRandomItem and state.PolicyRestrictedRandom then continue end -- PolicyService Compliance!
		local row = makeRowCard(66, MAGENTA)
		local t1 = makeLabel(row, def.Name .. "  (Instant Boost)", UDim2.new(0.68, 0, 0.44, 0), UDim2.new(0.02, 0, 0.08, 0), MAGENTA)
		t1.TextXAlignment = Enum.TextXAlignment.Left
		t1.ZIndex = 13
		local t2 = makeLabel(row, def.Description, UDim2.new(0.68, 0, 0.40, 0), UDim2.new(0.02, 0, 0.54, 0), WHITE, false)
		t2.TextXAlignment = Enum.TextXAlignment.Left
		t2.ZIndex = 13

		local b = makeButton(row, def.PriceRobux .. " R$", UDim2.new(0.24, 0, 0.66, 0), UDim2.new(0.74, 0, 0.17, 0), MAGENTA, PURE_WHITE)
		b.ZIndex = 13
		b.MouseButton1Click:Connect(function()
			ShopAction:FireServer("BuyProduct", prodKey)
		end)
	end
end

renderActiveModal = function()
	if not activePanelName or not modalBackdrop.Visible then return end
	if activePanelName == "Upgrades" then renderUpgradesPanel()
	elseif activePanelName == "BlackMarket" then renderBlackMarketPanel()
	elseif activePanelName == "Forge" then renderForgePanel()
	elseif activePanelName == "Index" then renderIndexPanel()
	elseif activePanelName == "Rebirth" then renderRebirthPanel()
	elseif activePanelName == "Rewards" then renderRewardsPanel()
	elseif activePanelName == "Shop" then renderShopPanel()
	end
end

-- ============================================================
-- 6. STATE SYNC & REAL-TIME HUD UPDATES
-- ============================================================
local function refreshHUD()
	cashLbl.Text = FormatUtil.Cash(state.Coins or 0)
	incomeLbl.Text = "+" .. FormatUtil.Cash(state.IncomePerSec or 0) .. "/s"
	scrapLbl.Text = "SCRAP: " .. FormatUtil.Number(state.Scrap or 0)
	local spdLv = (state.Upgrades and state.Upgrades.Speed) or 0
	friendLbl.Text = string.format("SPD %d • R%d", spdLv, state.RebirthLevel or 0)

	if (state.NewbieRemaining or 0) > 0 then
		shieldStatusLbl.Text = "NEWBIE: " .. FormatUtil.Time(state.NewbieRemaining)
		shieldStatusLbl.TextColor3 = CYAN
	elseif (state.ShieldRemaining or 0) > 0 then
		shieldStatusLbl.Text = "SHIELD: " .. math.ceil(state.ShieldRemaining) .. "s"
		shieldStatusLbl.TextColor3 = EMERALD
	else
		shieldStatusLbl.Text = "BASE UNLOCKED!"
		shieldStatusLbl.TextColor3 = CRIMSON
	end

	-- Update Gadget hotbar lock status & PreferredInput labels
	for _, g in HOTBAR_GADGETS do
		local card = gadgetCards[g.Id]
		if card then
			local lv = (state.Upgrades and state.Upgrades[g.Id]) or 0
			card.Sub.Text = lv >= 1 and ("LV." .. lv .. " READY") or "LOCKED"
			card.Sub.TextColor3 = lv >= 1 and EMERALD or Color3.fromRGB(150, 160, 185)
			card.KeyBadge.Text = preferredInputMode == "Touch" and "TAP" or ("[" .. g.Key .. "]")
		end
	end

	-- Show Jetpack fuel bar when unlocked
	fuelFrame.Visible = ((state.Upgrades and state.Upgrades.Jetpack) or 0) >= 1

	-- Update Onboarding guide subtitle
	local stepHints = {
		[1] = "FOLLOW BEAM: Grab Starter Egg 25 studs ahead (dodge slow Rookie Guard)!",
		[2] = "CARRYING EGG: Run back to your Base 3s Scanner!",
		[3] = "SCANNED! Place on Pedestal #1 & collect Cash!",
		[4] = "STEP ON THE GREEN PAD in front of Pedestal #1!",
		[5] = "JOG ON YOUR SPEED TREADMILL (FREE!) or Buy Speed Lv.1!",
		[6] = "VENTURE NORTH into the Desert Canyon or Raid Rivals!",
	}
	guideSubLbl.Text = stepHints[state.OnboardingStep or 1] or "RAID, AUCTION, FUSE & ASCEND!"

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
			renderBlackMarketPanel()
		end
	end
end)

local function refreshTopCenterBanner()
	if eventState.ActiveName then
		eventTitleLbl.Text = string.format("%s - %s", eventState.ActiveName, FormatUtil.Time(eventState.ActiveRemaining or 0))
		eventTitleLbl.TextColor3 = MAGENTA
	elseif dayNightState.IsNight then
		eventTitleLbl.Text = string.format("NIGHT LOCKDOWN (RESTOCKING) - %s", FormatUtil.Time(dayNightState.Remaining or 0))
		eventTitleLbl.TextColor3 = Color3.fromRGB(64, 98, 224)
	else
		local luckTag = (eventState.ServerLuck and eventState.ServerLuck > 1) and " | 2x LUCK" or ""
		eventTitleLbl.Text = string.format("DAY #%d STEAL OPEN - %s%s", dayNightState.DayNumber or 1, FormatUtil.Time(dayNightState.Remaining or 0), luckTag)
		eventTitleLbl.TextColor3 = GOLD
	end
end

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

clientBus.Event:Connect(function(cmd: string, a: any, b: any)
	if cmd == "OpenPanel" or cmd == "TogglePanel" then
		if typeof(a) == "string" then openPanel(a) end
	elseif cmd == "CarriedCountChanged" then
		dropQuickBtn.Visible = (tonumber(a) or 0) > 0
	elseif cmd == "PreferredInputChanged" then
		preferredInputMode = tostring(a)
		refreshHUD()
	elseif cmd == "DeRustReveal" and typeof(a) == "table" then
		local rCol = GameConfig.RarityColors[a.Rarity] or CYAN
		revName.Text = tostring(a.RelicName) .. " (" .. tostring(a.Rarity) .. ")"
		revName.TextColor3 = rCol
		revMut.Text = string.format("%s  •  +%s/s", tostring(a.Mutations or ""), FormatUtil.Cash(tonumber(a.Income) or 0))
		revFooter.Text = (tonumber(a.AutoPlacedSlot) or 0) > 0
			and ("Auto-placed on Pedestal #" .. tostring(a.AutoPlacedSlot) .. "! Step on the green pad!")
			or "Added to Inventory! Open Black Market or place on a Pedestal!"
		revealCard.Visible = true
		task.delay(4.0, function()
			revealCard.Visible = false
		end)
	end
end)

-- Live Jetpack Fuel Bar update
RunService.RenderStepped:Connect(function()
	if not fuelFrame.Visible then return end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root then
		local f = tonumber(root:GetAttribute("JetpackFuel")) or 0
		local m = tonumber(root:GetAttribute("JetpackMaxFuel")) or 1
		fuelFill.Size = UDim2.fromScale(math.clamp(f / math.max(0.1, m), 0, 1), 1)
	end
end)

-- Initial Data Hydration
task.spawn(function()
	pcall(function() GetInitialState:InvokeServer() end)
	local ok, mSnap = pcall(function() return GetMarketSnapshot:InvokeServer() end)
	if ok and typeof(mSnap) == "table" then
		marketState = mSnap
	end
	refreshHUD()
end)
