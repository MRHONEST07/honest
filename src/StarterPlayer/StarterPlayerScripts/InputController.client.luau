--!strict
-- Modern Roblox Input Action System (ExploreContext / CarryContext / BaseContext) + PreferredInput Adaptive Controls

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local UIKit = require(script.Parent:WaitForChild("HUD"):WaitForChild("UIKit"))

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
local bus = UIKit.GetClientBus()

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
	if root:GetAttribute("CarryingStolen") == true then return end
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
	Gadget2 = "OpticalCloak",
	Gadget3 = "QuantumGrapple",
}
for actName, gadgetId in gadgetMap do
	local act = exploreCtx:FindFirstChild(actName)
	if act and act:IsA("InputAction") then
		act.Pressed:Connect(function()
			UseGadget:FireServer(gadgetId, getCameraLook())
		end)
	end
end

local panelToggles = {
	ToggleUpgrades = "Upgrades",
	ToggleMarket = "BlackMarket",
	ToggleIndex = "Index",
}
for actName, panelId in panelToggles do
	local act = exploreCtx:FindFirstChild(actName)
	if act and act:IsA("InputAction") then
		act.Pressed:Connect(function()
			bus:Fire("TogglePanel", panelId)
		end)
	end
end

-- Wire CarryContext InputActions (active whenever carrying >= 1 relic!)
local dropRelicAct = carryCtx:WaitForChild("DropRelic", 5)
if dropRelicAct and dropRelicAct:IsA("InputAction") then
	dropRelicAct.Pressed:Connect(function()
		ActionRequest:FireServer("DropRelic")
	end)
end

-- Wire BaseContext InputActions
local quickLockAct = baseCtx:WaitForChild("QuickLockShield", 5)
if quickLockAct and quickLockAct:IsA("InputAction") then
	quickLockAct.Pressed:Connect(function()
		ActionRequest:FireServer("LockShield")
	end)
end

-- Dome EMP Shove binding: F key (conflict-free with WASD/E/1-3/U/B/I/G/L/Shift/Space)
local empShoveAct = exploreCtx:FindFirstChild("EMPShove")
if empShoveAct and empShoveAct:IsA("InputAction") then
	empShoveAct.Pressed:Connect(function()
		bus:Fire("TriggerEMPShove")
	end)
else
	UIS.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		if input.KeyCode == Enum.KeyCode.F then
			bus:Fire("TriggerEMPShove")
		end
	end)
end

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
		local function updateStolenCarry()
			bus:Fire("CarryingStolenChanged", root:GetAttribute("CarryingStolen") == true)
		end
		root:GetAttributeChangedSignal("CarriedCount"):Connect(updateCarryContext)
		root:GetAttributeChangedSignal("CarryingStolen"):Connect(updateStolenCarry)
		updateCarryContext()
		updateStolenCarry()
	end
end

player.CharacterAdded:Connect(bindCharacter)
if player.Character then
	task.spawn(bindCharacter, player.Character)
end

-- PreferredInput reactive notifications (2026 Roblox Best Practice + TouchEnabled fallback)
local function detectInputMode(): string
	local ok, pref = pcall(function() return UIS.PreferredInput end)
	if ok and pref then
		if pref == Enum.PreferredInput.Touch then
			return "Touch"
		elseif pref == Enum.PreferredInput.Gamepad then
			return "Gamepad"
		elseif pref == Enum.PreferredInput.KeyboardAndMouse then
			if UIS.TouchEnabled and not UIS.KeyboardEnabled then
				return "Touch"
			end
			return "Keyboard"
		end
	end
	if UIS.TouchEnabled and not UIS.KeyboardEnabled then
		return "Touch"
	end
	return "Keyboard"
end

local function emitPreferredInput()
	bus:Fire("PreferredInputChanged", detectInputMode())
end

pcall(function()
	UIS:GetPropertyChangedSignal("PreferredInput"):Connect(emitPreferredInput)
end)
task.defer(emitPreferredInput)
