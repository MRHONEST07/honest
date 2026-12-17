--!strict
-- Modern Roblox Input Action System (ExploreContext / CarryContext / BaseContext) + PreferredInput Adaptive Controls

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local UseGadget = Remotes:WaitForChild("UseGadget") :: RemoteEvent
local ActionRequest = Remotes:WaitForChild("ActionRequest") :: RemoteEvent

-- Clone InputContexts locally under LocalPlayer so each player owns independent state
local templateContexts = RS:WaitForChild("InputContexts")
local myContexts = Instance.new("Folder")
myContexts.Name = "ActiveInputContexts"
myContexts.Parent = player

local exploreCtx = templateContexts:WaitForChild("ExploreContext"):Clone() :: InputContext
exploreCtx.Parent = myContexts
local carryCtx = templateContexts:WaitForChild("CarryContext"):Clone() :: InputContext
carryCtx.Parent = myContexts
local baseCtx = templateContexts:WaitForChild("BaseContext"):Clone() :: InputContext
baseCtx.Parent = myContexts

-- Bindable event to talk cleanly with HUDController
local clientBus = player:FindFirstChild("ClientBus")
if not clientBus then
	clientBus = Instance.new("BindableEvent")
	clientBus.Name = "ClientBus"
	clientBus.Parent = player
end
local bus = clientBus :: BindableEvent

local function getCameraLook(): Vector3
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
end

-- Wire ExploreContext InputActions
local sprintAct = exploreCtx:WaitForChild("Sprint") :: InputAction
sprintAct.StateChanged:Connect(function()
	local pressed = sprintAct:GetState() == true
	ActionRequest:FireServer("SetSprint", pressed)
end)

local jetpackAct = exploreCtx:WaitForChild("Jetpack") :: InputAction
local canDoubleJump = true
local hasDoubleJumped = false
local isJetpackHeld = false

jetpackAct.Pressed:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then return end
	local state = hum:GetState()
	local airborne = (state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping)
	if airborne and canDoubleJump and not hasDoubleJumped then
		hasDoubleJumped = true
		local vel = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(vel.X, 56, vel.Z)
	end
	if airborne then
		isJetpackHeld = true
		ActionRequest:FireServer("SetJetpack", true)
	end
end)

jetpackAct.Released:Connect(function()
	if isJetpackHeld then
		isJetpackHeld = false
		ActionRequest:FireServer("SetJetpack", false)
	end
end)

local gadgetMap = {
	Gadget1 = "StunBaton",
	Gadget2 = "TripwireTrap",
	Gadget3 = "HoloDecoy",
	Gadget4 = "RecallBeacon",
	Gadget5 = "OpticalCloak",
	Gadget6 = "QuantumGrapple",
}
local boundNative: {[string]: boolean} = {}
for actName, gadgetId in gadgetMap do
	local act = exploreCtx:FindFirstChild(actName)
	if act and act:IsA("InputAction") then
		boundNative[gadgetId] = true
		act.Pressed:Connect(function()
			UseGadget:FireServer(gadgetId, getCameraLook())
		end)
	end
end

-- Fallback keybindings for [5] OpticalCloak & [6] QuantumGrapple until Gadget5/6 InputActions exist in Studio
local keyFallback: {[Enum.KeyCode]: string} = {
	[Enum.KeyCode.Five] = "OpticalCloak",
	[Enum.KeyCode.Six] = "QuantumGrapple",
}
UIS.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	local gadgetId = keyFallback[input.KeyCode]
	if gadgetId and not boundNative[gadgetId] then
		UseGadget:FireServer(gadgetId, getCameraLook())
	end
end)

local panelToggles = {
	ToggleUpgrades = "Upgrades",
	ToggleMarket = "BlackMarket",
	ToggleIndex = "Index",
}
for actName, panelId in panelToggles do
	local act = exploreCtx:WaitForChild(actName) :: InputAction
	act.Pressed:Connect(function()
		bus:Fire("TogglePanel", panelId)
	end)
end

-- Wire CarryContext InputActions (active whenever carrying >= 1 relic!)
local dropRelicAct = carryCtx:WaitForChild("DropRelic") :: InputAction
dropRelicAct.Pressed:Connect(function()
	ActionRequest:FireServer("DropRelic")
end)

local recallAct = carryCtx:WaitForChild("RecallBeacon") :: InputAction
recallAct.Pressed:Connect(function()
	UseGadget:FireServer("RecallBeacon", getCameraLook())
end)

-- Wire BaseContext InputActions
local quickLockAct = baseCtx:WaitForChild("QuickLockShield") :: InputAction
quickLockAct.Pressed:Connect(function()
	ActionRequest:FireServer("LockShield")
end)

-- Reset Double Jump on landing & sync CarryContext automatically
local function bindCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid", 8) :: Humanoid?
	local root = char:WaitForChild("HumanoidRootPart", 8) :: BasePart?
	if hum then
		hum.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Landed or newState == Enum.HumanoidStateType.Running then
				hasDoubleJumped = false
				if isJetpackHeld then
					isJetpackHeld = false
					ActionRequest:FireServer("SetJetpack", false)
				end
			end
		end)
	end
	if root then
		local function updateCarryContext()
			local count = tonumber(root:GetAttribute("CarriedCount")) or 0
			carryCtx.Enabled = count > 0
			bus:Fire("CarriedCountChanged", count)
		end
		root:GetAttributeChangedSignal("CarriedCount"):Connect(updateCarryContext)
		updateCarryContext()
	end
end

player.CharacterAdded:Connect(bindCharacter)
if player.Character then
	task.spawn(bindCharacter, player.Character)
end

-- PreferredInput reactive notifications (2026 Roblox Best Practice!)
local function emitPreferredInput()
	local ok, pref = pcall(function() return UIS.PreferredInput end)
	local mode = "Keyboard"
	if ok and pref then
		if pref == Enum.PreferredInput.Touch then
			mode = "Touch"
		elseif pref == Enum.PreferredInput.Gamepad then
			mode = "Gamepad"
		else
			mode = "Keyboard"
		end
	end
	bus:Fire("PreferredInputChanged", mode)
end

pcall(function()
	UIS:GetPropertyChangedSignal("PreferredInput"):Connect(emitPreferredInput)
end)
task.defer(emitPreferredInput)
