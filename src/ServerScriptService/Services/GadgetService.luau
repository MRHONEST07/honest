--!strict
-- 3 Core Heist & Counter Gadgets: Stun Baton, Optical Stealth Cloak, Quantum Grapple
-- Enforces stolen-loot gadget lock, safe-zone anti-griefing, one-hit stolen return, and non-stacking stealth!

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local UpgradeConfig = require(RS.Config.UpgradeConfig)
local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local CarryAndHatchService = require(script.Parent.CarryAndHatchService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local Analytics = require(SSS:WaitForChild("Analytics"))

local GadgetService = {}

local VALID_GADGETS: {[string]: boolean} = {
	StunBaton = true,
	OpticalCloak = true,
	QuantumGrapple = true,
}

local cooldowns: {[number]: {[string]: number}} = {}
local stealthTokenByUser: {[number]: number} = {}
local stealthSavedByUser: {[number]: {{Part: BasePart, Trans: number}}} = {}

local function getCooldownRemaining(player: Player, gadgetId: string): number
	local map = cooldowns[player.UserId]
	if not map then return 0 end
	return math.max(0, (map[gadgetId] or 0) - workspace:GetServerTimeNow())
end

local function setCooldown(player: Player, gadgetId: string, level: number)
	local map = cooldowns[player.UserId]
	if not map then
		map = {}
		cooldowns[player.UserId] = map
	end
	local cd = UpgradeConfig.GetGadgetCooldown(gadgetId, level)
	map[gadgetId] = workspace:GetServerTimeNow() + cd
end

function GadgetService.CancelStealth(player: Player)
	local uid = player.UserId
	stealthTokenByUser[uid] = (stealthTokenByUser[uid] or 0) + 1
	local meta = DataProfileService.GetMeta(player)
	if meta then
		meta.CloakedUntil = 0
	end
	local saved = stealthSavedByUser[uid]
	stealthSavedByUser[uid] = nil
	if saved then
		for _, rec in saved do
			if rec.Part and rec.Part.Parent then
				rec.Part.Transparency = rec.Trans
			end
		end
	end
end

local function setCharacterStealth(player: Player, stealthAlpha: number, duration: number)
	local uid = player.UserId
	local meta = DataProfileService.GetMeta(player)
	local char = player.Character
	if not meta or not char then return end

	-- Restore any previous cloak transparency before snapshotting originals so repeated cloaks never stick
	local prevSaved = stealthSavedByUser[uid]
	if prevSaved then
		for _, rec in prevSaved do
			if rec.Part and rec.Part.Parent then
				rec.Part.Transparency = rec.Trans
			end
		end
	end

	local token = (stealthTokenByUser[uid] or 0) + 1
	stealthTokenByUser[uid] = token
	meta.CloakedUntil = workspace:GetServerTimeNow() + duration

	local saved: {{Part: BasePart, Trans: number}} = {}
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			table.insert(saved, {Part = d, Trans = d.Transparency})
			d.Transparency = math.max(d.Transparency, stealthAlpha)
		end
	end
	stealthSavedByUser[uid] = saved

	task.delay(duration, function()
		if stealthTokenByUser[uid] ~= token then return end
		GadgetService.CancelStealth(player)
	end)
end

-- 1. NEON STUN BATON: 2s shock + one-hit instant return for stolen relics / drop for wild relics!
local function useStunBaton(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then
		vfx:FireAllClients("StunSwing", root.Position + root.CFrame.LookVector * 5)
	end

	local myBaseIdx = BaseService.GetPlayerBaseIndex(player)
	local bestTarget: Player? = nil
	local bestDist = 17
	local blockedBySafeZone = false

	for _, other in Players:GetPlayers() do
		if other == player then continue end
		local oChar = other.Character
		local oRoot = oChar and oChar:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not oRoot then continue end
		local d = (oRoot.Position - root.Position).Magnitude
		if d < bestDist then
			local isThief = CarryAndHatchService.IsCarryingStolen(other)
			local inMyBase = myBaseIdx > 0 and BaseService.IsPointInsideBase(myBaseIdx, oRoot.Position)
			if oRoot.Position.Z >= -2 and not isThief and not inMyBase then
				blockedBySafeZone = true
				continue
			end
			bestDist = d
			bestTarget = other
		end
	end

	if bestTarget then
		local tMeta = DataProfileService.GetMeta(bestTarget)
		local tRoot = bestTarget.Character and bestTarget.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if tMeta and tRoot then
			GadgetService.CancelStealth(bestTarget)
			tMeta.StunnedUntil = workspace:GetServerTimeNow() + 2.0
			local delta = tRoot.Position - root.Position
			local pushDir = (delta.Magnitude > 0.1) and delta.Unit or root.CFrame.LookVector
			if pushDir.Magnitude < 0.1 then
				pushDir = Vector3.new(0, 0, -1)
			end
			tRoot.AssemblyLinearVelocity = pushDir * 32 + Vector3.new(0, 22, 0)

			local returned = CarryAndHatchService.ReturnStolenRelics(bestTarget, player.DisplayName)
			local dropped = CarryAndHatchService.DropCarriedRelics(bestTarget, "Zapped by " .. player.DisplayName, true)
			if vfx then vfx:FireAllClients("StunHit", tRoot.Position) end

			if returned > 0 then
				DataProfileService.Notify(player, "INTERCEPTED! Sent " .. bestTarget.DisplayName .. "'s stolen loot right back to its pedestal!", "Success", 3.5)
			elseif dropped > 0 then
				DataProfileService.Notify(player, "ZAPPED " .. bestTarget.DisplayName .. "! They dropped their loot!", "Success", 3)
			else
				DataProfileService.Notify(player, "Zapped " .. bestTarget.DisplayName .. " for 2s!", "Success", 3)
			end
			DataProfileService.Notify(bestTarget, "ZAPPED by " .. player.DisplayName .. "'s Neon Stun Baton!", "Warning", 3)
		end
	elseif blockedBySafeZone then
		DataProfileService.Notify(player, "Safe Zone! You can only stun rivals in loot zones or intercept base thieves!", "Info", 2.5)
	else
		DataProfileService.Notify(player, "Zapped the air - get closer to a rival to stun them!", "Info", 2)
	end
end

-- 2. OPTICAL STEALTH CLOAK: 5s translucent stealth
local function useOpticalCloak(player: Player)
	setCharacterStealth(player, 0.88, 5.0)
	DataProfileService.Notify(player, "OPTICAL CLOAK active for 5s! Guards & rivals can barely see you!", "Success", 3)
end

-- 3. QUANTUM GRAPPLE: Zip swiftly forward across gaps/bridges!
local function useQuantumGrapple(player: Player, aimDirection: Vector3?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	local validAim = typeof(aimDirection) == "Vector3"
		and aimDirection.X == aimDirection.X
		and aimDirection.Y == aimDirection.Y
		and aimDirection.Z == aimDirection.Z
		and aimDirection.Magnitude > 0.1
	local dir = validAim and (aimDirection :: Vector3).Unit or root.CFrame.LookVector
	local targetPos = root.Position + dir * 48 + Vector3.new(0, 8, 0)
	MovementAuthorityService.GrantLaunchGrace(player, 1.4)
	root.AssemblyLinearVelocity = dir * 92 + Vector3.new(0, 32, 0)

	local vfx = RS.Remotes:FindFirstChild("VFXEvent") :: RemoteEvent?
	if vfx then vfx:FireAllClients("GrappleZip", root.Position, targetPos) end
	DataProfileService.Notify(player, "QUANTUM GRAPPLE!", "Info", 1.8)
end

function GadgetService.Start()
	CarryAndHatchService.SetStolenCarryHandler(GadgetService.CancelStealth)

	local useRe = RS.Remotes:WaitForChild("UseGadget") :: RemoteEvent
	useRe.OnServerEvent:Connect(function(player: Player, gadgetId: any, aimDir: any)
		if typeof(gadgetId) ~= "string" or not VALID_GADGETS[gadgetId] then
			return
		end
		local prof = DataProfileService.GetProfile(player)
		local meta = DataProfileService.GetMeta(player)
		if not prof or not meta then return end

		if CarryAndHatchService.IsCarryingStolen(player) then
			DataProfileService.Notify(player, "GADGETS LOCKED while carrying stolen loot! Sprint back to your Base!", "Warning", 2.2)
			return
		end

		if workspace:GetServerTimeNow() < meta.StunnedUntil then
			DataProfileService.Notify(player, "Stunned! Can't use gadgets right now!", "Warning", 1.8)
			return
		end

		local lv = prof.Upgrades[gadgetId] or 0
		if lv < 1 then
			local def = UpgradeConfig.Upgrades[gadgetId]
			DataProfileService.Notify(player, "Unlock " .. (def and def.Name or gadgetId) .. " in the Upgrades Shop first!", "Info", 2.8)
			return
		end

		local rem = getCooldownRemaining(player, gadgetId)
		if rem > 0.1 then
			DataProfileService.Notify(player, string.format("Cooldown: %.1fs", rem), "Info", 1.5)
			return
		end

		setCooldown(player, gadgetId, lv)
		Analytics.LogCustom(player, "GadgetUsed", 1, "Gadget - " .. gadgetId)

		if gadgetId == "StunBaton" then
			useStunBaton(player)
		elseif gadgetId == "OpticalCloak" then
			useOpticalCloak(player)
		elseif gadgetId == "QuantumGrapple" then
			useQuantumGrapple(player, typeof(aimDir) == "Vector3" and aimDir or nil)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player.UserId] = nil
		stealthTokenByUser[player.UserId] = nil
		stealthSavedByUser[player.UserId] = nil
	end)
end

return GadgetService
