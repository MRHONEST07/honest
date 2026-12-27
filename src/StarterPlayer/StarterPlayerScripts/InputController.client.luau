--!strict
-- Modern Roblox Input Action System (ExploreContext / CarryContext / BaseContext) + PreferredInput Adaptive Controls

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local UIKit = require(script.Parent:WaitForChild("HUD"):WaitForChild("UIKit"))

local player = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local UseGadget = Remotes:WaitForChild("UseGadget") :: RemoteEvent
local ActionRequest = Remotes:WaitForChild("ActionRequest") :: RemoteEvent

-- Bindable event to talk cleanly with HUDController
local bus = UIKit.GetClientBus()

local GADGET_FIRE_DEBOUNCE = 0.20
local lastGadgetFireAt: {[string]: number} = {}
local hasDoubleJumped = false
local isJetpackHeld = false
local isSprintHeld = false
local carryCtx: InputContext? = nil
local charConns: {RBXScriptConnection} = {}

local function getCameraLook(): Vector3
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
end

local function isTypingInTextBox(): boolean
	return UIS:GetFocusedTextBox() ~= nil
end

local function clearCharConns()
	for _, conn in charConns do
		conn:Disconnect()
	end
	table.clear(charConns)
end

local function resetAirborneMovement(sendJetpackOff: boolean)
	hasDoubleJumped = false
	if isJetpackHeld then
		isJetpackHeld = false
		if sendJetpackOff then
			ActionRequest:FireServer("SetJetpack", false)
		end
	end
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
	local mode = detectInputMode()
	player:SetAttribute("PreferredInputMode", mode)
	bus:Fire("PreferredInputChanged", mode)
end

local okPref, prefErr = pcall(function()
	UIS:GetPropertyChangedSignal("PreferredInput"):Connect(emitPreferredInput)
end)
if not okPref and RunService:IsStudio() then
	warn("[InputController] Failed to bind PreferredInput signal:", prefErr)
end
task.defer(emitPreferredInput)

-- Reset Double Jump on landing/respawn & sync CarryContext automatically
local function bindCharacter(char: Model)
	clearCharConns()
	resetAirborneMovement(true)
	if isSprintHeld then
		isSprintHeld = false
		ActionRequest:FireServer("SetSprint", false)
	end

	local deadline = os.clock() + 8
	local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", math.max(0.1, deadline - os.clock())) :: Humanoid?
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root and os.clock() < deadline then
		root = char:WaitForChild("HumanoidRootPart", math.max(0.1, deadline - os.clock())) :: BasePart?
	end
	if player.Character ~= char then return end

	if hum then
		table.insert(charConns, hum.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Landed
				or newState == Enum.HumanoidStateType.Running
				or newState == Enum.HumanoidStateType.Swimming
				or newState == Enum.HumanoidStateType.Climbing
				or newState == Enum.HumanoidStateType.Seated
				or newState == Enum.HumanoidStateType.PlatformStand
			then
				resetAirborneMovement(true)
			end
		end))
	end
	if root then
		local function updateCarryContext()
			local count = tonumber(root:GetAttribute("CarriedCount")) or 0
			if carryCtx then
				carryCtx.Enabled = count > 0
			end
			bus:Fire("CarriedCountChanged", count)
		end
		local function updateStolenCarry()
			local carryingStolen = root:GetAttribute("CarryingStolen") == true
			if carryingStolen and isJetpackHeld then
				isJetpackHeld = false
				ActionRequest:FireServer("SetJetpack", false)
			end
			bus:Fire("CarryingStolenChanged", carryingStolen)
		end
		table.insert(charConns, root:GetAttributeChangedSignal("CarriedCount"):Connect(updateCarryContext))
		table.insert(charConns, root:GetAttributeChangedSignal("CarryingStolen"):Connect(updateStolenCarry))
		updateCarryContext()
		updateStolenCarry()
	end
end

player.CharacterAdded:Connect(bindCharacter)
player.CharacterRemoving:Connect(function()
	clearCharConns()
	resetAirborneMovement(true)
end)
if player.Character then
	task.spawn(bindCharacter, player.Character)
end

UIS.WindowFocusReleased:Connect(function()
	if isJetpackHeld then
		isJetpackHeld = false
		ActionRequest:FireServer("SetJetpack", false)
	end
	if isSprintHeld then
		isSprintHeld = false
		ActionRequest:FireServer("SetSprint", false)
	end
end)

-- Clone InputContexts locally under LocalPlayer (timed WaitForChild so Rojo-only boots never deadlock!)
local boundEMPShoveAction = false
local templateContexts = RS:WaitForChild("InputContexts", 10)
if templateContexts then
	local exploreTpl = templateContexts:WaitForChild("ExploreContext", 10)
	local carryTpl = templateContexts:WaitForChild("CarryContext", 10)
	local baseTpl = templateContexts:WaitForChild("BaseContext", 10)
	if exploreTpl and carryTpl and baseTpl then
		local myContexts = Instance.new("Folder")
		myContexts.Name = "ActiveInputContexts"
		myContexts.Parent = player

		local exploreCtx = exploreTpl:Clone() :: InputContext
		exploreCtx.Parent = myContexts
		local clonedCarryCtx = carryTpl:Clone() :: InputContext
		clonedCarryCtx.Parent = myContexts
		carryCtx = clonedCarryCtx
		local baseCtx = baseTpl:Clone() :: InputContext
		baseCtx.Parent = myContexts

		-- Sync initial carry context enabled state if character already bound
		local initRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		clonedCarryCtx.Enabled = ((initRoot and tonumber(initRoot:GetAttribute("CarriedCount"))) or 0) > 0

		-- Wire ExploreContext InputActions
		local sprintAct = exploreCtx:WaitForChild("Sprint", 10)
		if sprintAct and sprintAct:IsA("InputAction") then
			sprintAct.StateChanged:Connect(function()
				local pressed = (sprintAct:GetState() == true) and not isTypingInTextBox()
				if pressed ~= isSprintHeld then
					isSprintHeld = pressed
					ActionRequest:FireServer("SetSprint", pressed)
				end
			end)
		end

		local jetpackAct = exploreCtx:WaitForChild("Jetpack", 10)
		if jetpackAct and jetpackAct:IsA("InputAction") then
			jetpackAct.Pressed:Connect(function()
				if isTypingInTextBox() then return end
				local char = player.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not hum or not root then return end
				if root:GetAttribute("CarryingStolen") == true then return end
				local state = hum:GetState()
				local airborne = (state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping)
				if airborne and not hasDoubleJumped then
					hasDoubleJumped = true
					local vel = root.AssemblyLinearVelocity
					root.AssemblyLinearVelocity = Vector3.new(vel.X, 56, vel.Z)
				end
				if airborne and (tonumber(root:GetAttribute("JetpackMaxFuel")) or 0) > 0 then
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
		end

		local gadgetMap = {
			Gadget1 = "StunBaton",
			Gadget2 = "OpticalCloak",
			Gadget3 = "QuantumGrapple",
		}
		for actName, gadgetId in gadgetMap do
			local act = exploreCtx:FindFirstChild(actName)
			if act and act:IsA("InputAction") then
				act.Pressed:Connect(function()
					if isTypingInTextBox() then return end
					local now = os.clock()
					if (now - (lastGadgetFireAt[gadgetId] or 0)) < GADGET_FIRE_DEBOUNCE then return end
					lastGadgetFireAt[gadgetId] = now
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
					if isTypingInTextBox() then return end
					bus:Fire("TogglePanel", panelId)
				end)
			end
		end

		-- Wire CarryContext InputActions (active whenever carrying >= 1 relic!)
		local dropRelicAct = clonedCarryCtx:WaitForChild("DropRelic", 5)
		if dropRelicAct and dropRelicAct:IsA("InputAction") then
			dropRelicAct.Pressed:Connect(function()
				if isTypingInTextBox() then return end
				ActionRequest:FireServer("DropRelic")
			end)
		end

		-- Wire BaseContext InputActions
		local quickLockAct = baseCtx:WaitForChild("QuickLockShield", 5)
		if quickLockAct and quickLockAct:IsA("InputAction") then
			quickLockAct.Pressed:Connect(function()
				if isTypingInTextBox() then return end
				ActionRequest:FireServer("LockShield")
			end)
		end

		-- Dome EMP Shove binding: F key (conflict-free with WASD/E/1-3/U/B/I/G/L/Shift/Space)
		local empShoveAct = exploreCtx:FindFirstChild("EMPShove")
		if empShoveAct and empShoveAct:IsA("InputAction") then
			boundEMPShoveAction = true
			empShoveAct.Pressed:Connect(function()
				if isTypingInTextBox() then return end
				bus:Fire("TriggerEMPShove")
			end)
		end
	else
		warn("[InputController] ReplicatedStorage.InputContexts is missing ExploreContext/CarryContext/BaseContext.")
	end
else
	warn("[InputController] ReplicatedStorage.InputContexts not found within 10s; using fallback keyboard bindings.")
end

if not boundEMPShoveAction then
	UIS.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or isTypingInTextBox() then return end
		if input.KeyCode == Enum.KeyCode.F then
			bus:Fire("TriggerEMPShove")
		end
	end)
end
