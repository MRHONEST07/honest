--!strict
-- Manages Expandable 3-Floor Bases (Dynamic Count, 180-deg Harbor Rotation-Safe), Owner Collision Groups, Pedestal Unlocking & VIP/Rebirth Visuals

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local RS = game:GetService("ReplicatedStorage")

local GameConfig = require(RS.Config.GameConfig)
local FormatUtil = require(RS.Shared.FormatUtil)
local DataProfileService = require(script.Parent.DataProfileService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)

local BaseService = {}

local DEFAULT_ALERT_DURATION = 9.0

local baseOwners: {[number]: number} = {} -- BaseIndex -> UserId
local userToBase: {[number]: number} = {} -- UserId -> BaseIndex
local baseModels: {[number]: Model} = {}
local baseIndices: {number} = {}
local assignOrder: {number} = {}
local alertUntilByBase: {[number]: number} = {}
local defaultLintelColors: {[number]: Color3} = {}
local defaultOwnerLabelColors: {[number]: Color3} = {}
local defaultHeaderStrokeColors: {[number]: Color3} = {}
local baseReleasedHandler: ((baseIndex: number) -> ())? = nil

function BaseService.SetBaseReleasedHandler(fn: (baseIndex: number) -> ())
	baseReleasedHandler = fn
end

local function getHeaderFrameStroke(base: Model): UIStroke?
	local lintel = base:FindFirstChild("DoorLintel") or base:FindFirstChild("DoorLintel", true)
	local sg = lintel and lintel:FindFirstChild("BaseHeaderSign")
	local fr = sg and sg:FindFirstChildOfClass("Frame")
	return fr and fr:FindFirstChildOfClass("UIStroke") or nil
end

local function findPart(base: Model, name: string): BasePart?
	local inst = base:FindFirstChild(name) or base:FindFirstChild(name, true)
	return (inst and inst:IsA("BasePart")) and inst or nil
end

local function parseBaseIndex(model: Model): number?
	local attr = tonumber(model:GetAttribute("BaseIndex"))
	if attr and attr > 0 then
		return math.floor(attr)
	end
	local fromName = tonumber(string.match(model.Name, "^Base_(%d+)$"))
	if fromName and fromName > 0 then
		return math.floor(fromName)
	end
	return nil
end

local function buildAssignOrder(indices: {number}): {number}
	local sorted = table.clone(indices)
	table.sort(sorted)
	local n = #sorted
	if n == 0 then
		return {}
	end
	local center = (n + 1) * 0.5
	local ranked: {{Idx: number, Dist: number}} = {}
	for rank, idx in sorted do
		table.insert(ranked, {Idx = idx, Dist = math.abs(rank - center)})
	end
	table.sort(ranked, function(a, b)
		if math.abs(a.Dist - b.Dist) > 1e-4 then
			return a.Dist < b.Dist
		end
		return a.Idx < b.Idx
	end)
	local order: {number} = {}
	for _, r in ranked do
		table.insert(order, r.Idx)
	end
	return order
end

local function discoverBases()
	table.clear(baseModels)
	table.clear(baseIndices)
	local world = workspace:WaitForChild("World")
	local basesFolder = world:WaitForChild("Bases")
	for _, child in basesFolder:GetChildren() do
		if not child:IsA("Model") then continue end
		local idx = parseBaseIndex(child)
		if idx and not baseModels[idx] then
			baseModels[idx] = child
			baseOwners[idx] = baseOwners[idx] or 0
			table.insert(baseIndices, idx)
		end
	end
	table.sort(baseIndices)
	assignOrder = buildAssignOrder(baseIndices)
end

local function setupCollisionGroups()
	for _, idx in baseIndices do
		local pGroup = "BaseOwner_" .. idx
		local wGroup = "BaseShield_" .. idx
		local okP, errP = pcall(function() PhysicsService:RegisterCollisionGroup(pGroup) end)
		if not okP then warn("[BaseService] RegisterCollisionGroup failed for " .. pGroup .. ": " .. tostring(errP)) end
		local okW, errW = pcall(function() PhysicsService:RegisterCollisionGroup(wGroup) end)
		if not okW then warn("[BaseService] RegisterCollisionGroup failed for " .. wGroup .. ": " .. tostring(errW)) end
	end
	if #baseIndices > 15 then
		warn(string.format("[BaseService] %d bases exceed Roblox's 31 custom collision group budget!", #baseIndices))
	end
	for _, idx in baseIndices do
		-- Owner passes right through their own shield wall & owner-pass window; everyone else collides!
		local ok, err = pcall(function()
			PhysicsService:CollisionGroupSetCollidable("BaseOwner_" .. idx, "BaseShield_" .. idx, false)
		end)
		if not ok then
			warn(string.format("[BaseService] CollisionGroupSetCollidable failed for Base_%d: %s", idx, tostring(err)))
		end
	end
end

function BaseService.GetAllBaseIndices(): {number}
	return baseIndices
end

function BaseService.GetAllBaseModels(): {Model}
	local list: {Model} = {}
	for _, idx in baseIndices do
		local m = baseModels[idx]
		if m and m.Parent then
			table.insert(list, m)
		end
	end
	return list
end

function BaseService.GetBaseCount(): number
	return #baseIndices
end

function BaseService.GetBaseFloor(base: Model): BasePart?
	return findPart(base, "Floor1")
end

function BaseService.GetBaseSpawnPad(base: Model): BasePart?
	local direct = base:FindFirstChild("SpawnPad")
	if direct and direct:IsA("BasePart") then return direct end
	local slot = base:FindFirstChild("SpawnPad_Slot", true)
	if slot and slot:IsA("BasePart") then return slot end
	return findPart(base, "SpawnPad")
end

function BaseService.GetBaseShieldWall(base: Model): BasePart?
	return findPart(base, "ShieldWall")
end

function BaseService.GetBaseOutwardDir(base: Model): Vector3
	local ref = BaseService.GetBaseFloor(base) or BaseService.GetBaseSpawnPad(base)
	local rawLook = ref and ref.CFrame.LookVector or base:GetPivot().LookVector
	local flat = Vector3.new(rawLook.X, 0, rawLook.Z)
	if flat.Magnitude > 0.01 then
		return flat.Unit
	end
	return Vector3.new(0, 0, -1)
end

function BaseService.GetBreachWindow(base: Model): (Model?, BasePart?)
	local bw = base:FindFirstChild("BreachWindow_2F") or base:FindFirstChild("BreachWindow_2F", true)
	if not bw or not bw:IsA("Model") then
		return nil, nil
	end
	local paneInst = bw:FindFirstChild("GlassPane") or bw.PrimaryPart or bw:FindFirstChildWhichIsA("BasePart")
	local pane = (paneInst and paneInst:IsA("BasePart")) and paneInst or nil
	return bw, pane
end

function BaseService.GetBaseModel(baseIndex: number): Model?
	return baseModels[baseIndex]
end

function BaseService.GetPlayerBaseIndex(player: Player): number
	return userToBase[player.UserId] or 0
end

function BaseService.GetPlayerBaseModel(player: Player): Model?
	local idx = userToBase[player.UserId]
	return idx and baseModels[idx] or nil
end

function BaseService.FindOwningBase(inst: Instance): Model?
	local cur: Instance? = inst
	while cur and cur ~= workspace do
		if cur:IsA("Model") and (cur:GetAttribute("BaseIndex") ~= nil or string.sub(cur.Name, 1, 5) == "Base_") then
			return cur
		end
		cur = cur.Parent
	end
	return nil
end

function BaseService.EnsureOwnBase(inst: Instance, player: Player, denyMsg: string, allowShared: boolean?): (boolean, Model?)
	local base = BaseService.FindOwningBase(inst)
	if not base then
		if allowShared == false then
			DataProfileService.Notify(player, denyMsg, "Warning", 2.5)
			return false, nil
		end
		return true, nil
	end
	if base:GetAttribute("OwnerUserId") ~= player.UserId then
		DataProfileService.Notify(player, denyMsg, "Warning", 2.5)
		return false, base
	end
	return true, base
end

function BaseService.GetHeaderLabels(base: Model): (TextLabel?, TextLabel?)
	local lintel = base:FindFirstChild("DoorLintel") or base:FindFirstChild("DoorLintel", true)
	local sg = lintel and lintel:FindFirstChild("BaseHeaderSign")
	local fr = sg and sg:FindFirstChildOfClass("Frame")
	if not fr then return nil, nil end
	return fr:FindFirstChild("OwnerLabel") :: TextLabel?, fr:FindFirstChild("ShieldLabel") :: TextLabel?
end

function BaseService.GetPedestalLabels(ped: Instance): (TextLabel?, TextLabel?, TextLabel?, UIStroke?)
	local plinth = ped:FindFirstChild("Plinth")
	local bb = plinth and plinth:FindFirstChild("PedestalInfo")
	local bg = bb and bb:FindFirstChildOfClass("Frame")
	if not bg then return nil, nil, nil, nil end
	return bg:FindFirstChild("TitleLabel") :: TextLabel?,
		bg:FindFirstChild("RateLabel") :: TextLabel?,
		bg:FindFirstChild("BankLabel") :: TextLabel?,
		bg:FindFirstChild("BorderStroke") :: UIStroke?
end

function BaseService.GetBaseOwnerUserId(baseIndex: number): number
	return baseOwners[baseIndex] or 0
end

function BaseService.SyncHarborVisualState(baseIndex: number, protected: boolean?): string
	local base = baseModels[baseIndex]
	if not base then
		return "AVAILABLE"
	end
	local nextState: string
	if (baseOwners[baseIndex] or 0) == 0 then
		nextState = "AVAILABLE"
	elseif workspace:GetServerTimeNow() < (alertUntilByBase[baseIndex] or 0) then
		nextState = "ALERT"
	else
		local isProt = if protected ~= nil then protected else (base:GetAttribute("ShieldProtected") == true)
		nextState = isProt and "SHIELDED" or "UNLOCKED"
	end
	if base:GetAttribute("HarborVisualState") ~= nextState then
		base:SetAttribute("HarborVisualState", nextState)
	end
	return nextState
end

function BaseService.TriggerBaseAlert(baseIndex: number, durationSec: number?)
	if (baseOwners[baseIndex] or 0) == 0 then return end
	local dur = math.clamp(durationSec or DEFAULT_ALERT_DURATION, 1.0, 30.0)
	local targetUntil = workspace:GetServerTimeNow() + dur
	alertUntilByBase[baseIndex] = math.max(alertUntilByBase[baseIndex] or 0, targetUntil)
	BaseService.SyncHarborVisualState(baseIndex)
end

function BaseService.ClearBaseAlert(baseIndex: number)
	alertUntilByBase[baseIndex] = 0
	BaseService.SyncHarborVisualState(baseIndex)
end

function BaseService.GetUnlockedSlotCount(prof: DataProfileService.PlayerProfile): number
	local reb = prof.RebirthLevel or 0
	local maxFloorSlots = reb >= 2 and 24 or (reb >= 1 and 16 or 8)
	local baseUnlocked = 4 + (prof.Upgrades.PedestalSlots or 0) * 2
	return math.min(maxFloorSlots, baseUnlocked)
end

local charDescConns: {[number]: RBXScriptConnection} = {}

function BaseService.SetCharacterCollisionGroup(player: Player, baseIndex: number)
	local char = player.Character
	if not char or baseIndex <= 0 then return end
	local groupName = "BaseOwner_" .. baseIndex
	for _, desc in char:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CollisionGroup = groupName
		end
	end
	-- Keep applying owner CollisionGroup when ApplyDescriptionAsync adds new avatar limbs/accessories!
	if charDescConns[player.UserId] then
		charDescConns[player.UserId]:Disconnect()
	end
	charDescConns[player.UserId] = char.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			desc.CollisionGroup = groupName
		end
	end)
end

function BaseService.UpdateCharacterTitle(player: Player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	local prof = DataProfileService.GetProfile(player)
	if not head or not prof then return end

	local old = head:FindFirstChild("TitleBillboard")
	if old then old:Destroy() end

	local titleText = ""
	local titleColor = Color3.fromRGB(0, 245, 255)
	if prof.RebirthLevel > 0 then
		local tier = GameConfig.RebirthTiers[math.min(prof.RebirthLevel, #GameConfig.RebirthTiers)]
		if tier then
			titleText = string.format("[%s | R%d]", tier.Title, prof.RebirthLevel)
			titleColor = tier.TitleColor
		end
	end
	if prof.OwnedPasses.VIP then
		titleText = (titleText ~= "") and ("[VIP] " .. titleText) or "[VIP]"
		if prof.RebirthLevel == 0 then
			titleColor = Color3.fromRGB(255, 215, 65)
		end
	end
	if titleText == "" then return end

	local bb = Instance.new("BillboardGui")
	bb.Name = "TitleBillboard"
	bb.Size = UDim2.new(8, 0, 1.8, 0)
	bb.StudsOffset = Vector3.new(0, 2.6, 0)
	bb.MaxDistance = 120
	bb.Parent = head

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = titleText
	lbl.TextColor3 = titleColor
	lbl.TextStrokeTransparency = 0.2
	lbl.TextScaled = true
	lbl.Parent = bb
end

function BaseService.RefreshBaseVisuals(player: Player)
	local idx = userToBase[player.UserId]
	local base = idx and baseModels[idx]
	local prof = DataProfileService.GetProfile(player)
	if not base or not prof then return end

	base:SetAttribute("OwnerUserId", player.UserId)
	base:SetAttribute("OwnerName", player.DisplayName)
	base:SetAttribute("RebirthLevel", prof.RebirthLevel)

	-- Header sign
	local ownerLbl = BaseService.GetHeaderLabels(base)
	if ownerLbl then
		local vipPrefix = prof.OwnedPasses.VIP and "[VIP] " or ""
		ownerLbl.Text = string.format("BASE #%d  |  %s%s (R%d)", idx, vipPrefix, player.DisplayName, prof.RebirthLevel)
		if prof.OwnedPasses.VIP then
			ownerLbl.TextColor3 = Color3.fromRGB(255, 215, 65)
		elseif defaultOwnerLabelColors[idx] then
			ownerLbl.TextColor3 = defaultOwnerLabelColors[idx]
		end
	end

	-- VIP Gold Trim (0 new lights, 0 new particles, 0 Glass)
	local ltrim = findPart(base, "LintelTrim")
	if ltrim then
		if prof.OwnedPasses.VIP then
			ltrim.Color = Color3.fromRGB(255, 210, 50)
		elseif defaultLintelColors[idx] then
			ltrim.Color = defaultLintelColors[idx]
		end
	end
	local hStroke = getHeaderFrameStroke(base)
	if hStroke then
		if prof.OwnedPasses.VIP then
			hStroke.Color = Color3.fromRGB(255, 210, 50)
		elseif defaultHeaderStrokeColors[idx] then
			hStroke.Color = defaultHeaderStrokeColors[idx]
		end
	end

	-- Floor 2 & 3 Rebirth Expansion Gates
	local f2 = base:FindFirstChild("Floor2Expansion")
	local f2Gate = (f2 and f2:FindFirstChild("Floor2LockGate") or findPart(base, "Floor2LockGate")) :: BasePart?
	if f2Gate then
		local unlocked = prof.RebirthLevel >= 1
		f2Gate.CanCollide = not unlocked
		f2Gate.Transparency = unlocked and 1 or 0.45
	end
	local f3 = base:FindFirstChild("Floor3Expansion")
	local f3Gate = (f3 and f3:FindFirstChild("Floor3LockGate") or findPart(base, "Floor3LockGate")) :: BasePart?
	if f3Gate then
		local unlocked = prof.RebirthLevel >= 2
		f3Gate.CanCollide = not unlocked
		f3Gate.Transparency = unlocked and 1 or 0.45
	end

	-- Unlocked Pedestals
	local unlockedCount = BaseService.GetUnlockedSlotCount(prof)
	local peds = base:FindFirstChild("Pedestals") or base:FindFirstChild("Pedestals", true)
	if peds then
		for _, ped in peds:GetChildren() do
			local slot = tonumber(ped:GetAttribute("SlotIndex")) or tonumber(string.match(ped.Name, "^Pedestal_(%d+)$"))
			if not slot then continue end
			local isUnlocked = slot <= unlockedCount
			ped:SetAttribute("Unlocked", isUnlocked)
			local trim = ped:FindFirstChild("PlinthTrim") :: BasePart?
			local title, rate = BaseService.GetPedestalLabels(ped)
			local data = prof.Pedestals[tostring(slot)]
			if not data or not data.Item then
				if trim then
					trim.Color = isUnlocked and Color3.fromRGB(0, 240, 255) or Color3.fromRGB(70, 75, 95)
				end
				if title then
					title.Text = isUnlocked and ("SLOT #" .. slot .. " (EMPTY)") or ("SLOT #" .. slot .. " (LOCKED)")
				end
				if rate then
					if isUnlocked then
						rate.Text = "Place Relic Here"
					elseif slot > 16 then
						rate.Text = "Requires Rebirth 2 + Expand"
					elseif slot > 8 then
						rate.Text = "Requires Rebirth 1 + Expand"
					else
						rate.Text = "Buy Expand Pedestals"
					end
				end
			end
		end
	end

	BaseService.UpdateCharacterTitle(player)
end

function BaseService.TeleportToOwnBase(player: Player)
	local base = BaseService.GetPlayerBaseModel(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not base or not root then return end
	local spawnPad = BaseService.GetBaseSpawnPad(base)
	local outDir = BaseService.GetBaseOutwardDir(base)
	local spawnPos: Vector3
	if spawnPad then
		local padLook = Vector3.new(spawnPad.CFrame.LookVector.X, 0, spawnPad.CFrame.LookVector.Z)
		if padLook.Magnitude > 0.01 then
			outDir = padLook.Unit
		end
		spawnPos = spawnPad.Position + Vector3.new(0, 3.6, 0)
	else
		local floor = BaseService.GetBaseFloor(base)
		if not floor then return end
		spawnPos = Vector3.new(floor.Position.X, floor.Position.Y + floor.Size.Y * 0.5, floor.Position.Z)
			+ outDir * (floor.Size.Z * 0.5 + 6)
			+ Vector3.new(0, 3.6, 0)
	end
	local targetCF = CFrame.lookAt(spawnPos, spawnPos + outDir * 20)
	MovementAuthorityService.AllowTeleport(player, targetCF.Position)
	root.CFrame = targetCF
	root.AssemblyLinearVelocity = Vector3.zero
end

local function persistNewbieShieldRemaining(player: Player)
	local prof = DataProfileService.GetProfile(player)
	local meta = DataProfileService.GetMeta(player)
	if not prof or not meta then return end
	if meta.NewbieEndTime > 0 then
		local rem = meta.NewbieEndTime - workspace:GetServerTimeNow()
		if rem ~= rem or math.abs(rem) == math.huge then
			rem = 0
		end
		prof.NewbieShieldRemaining = math.clamp(rem, 0, GameConfig.NewbieShieldSeconds)
	elseif prof.FirstDeRustDone then
		prof.NewbieShieldRemaining = 0
	elseif prof.NewbieShieldRemaining == nil then
		prof.NewbieShieldRemaining = 0
	end
end

function BaseService.AssignBase(player: Player): number
	if userToBase[player.UserId] then
		return userToBase[player.UserId]
	end
	local chosen = 0
	-- Prefer arc-center bases first for best sightlines on small servers (dynamically computed for 10/12/N bases)
	for _, idx in assignOrder do
		if not baseOwners[idx] or baseOwners[idx] == 0 then
			chosen = idx
			break
		end
	end
	if chosen == 0 then
		warn(string.format("[BaseService] No available base plots for %s (%d)", player.Name, player.UserId))
		DataProfileService.Notify(player, "All harbor bases are currently occupied!", "Warning", 4.0)
		return 0
	end

	baseOwners[chosen] = player.UserId
	userToBase[player.UserId] = chosen

	local meta = DataProfileService.GetMeta(player)
	if meta then
		meta.BaseIndex = chosen
	end

	local prof = DataProfileService.GetProfile(player)
	local newbieActivated = false
	local newbieDur = 0
	if meta and prof then
		local rem = prof.NewbieShieldRemaining
		if rem == nil then
			rem = (not prof.FirstDeRustDone) and GameConfig.NewbieShieldSeconds or 0
		end
		if typeof(rem) ~= "number" or rem ~= rem or math.abs(rem) == math.huge then
			rem = 0
		end
		if prof.FirstDeRustDone then
			rem = 0
		end
		rem = math.clamp(rem, 0, GameConfig.NewbieShieldSeconds)
		prof.NewbieShieldRemaining = rem
		if rem > 0 then
			local now = workspace:GetServerTimeNow()
			meta.NewbieEndTime = now + rem
			meta.ShieldManualOff = false
			newbieActivated = true
			newbieDur = rem
		else
			meta.NewbieEndTime = 0
		end
	end

	BaseService.RefreshBaseVisuals(player)
	BaseService.SetCharacterCollisionGroup(player, chosen)

	local base = baseModels[chosen]
	if base then
		if newbieActivated and meta then
			base:SetAttribute("NewbieEndTime", meta.NewbieEndTime)
			base:SetAttribute("ShieldProtected", true)
			local wall = BaseService.GetBaseShieldWall(base)
			if wall then
				wall.CanCollide = true
				wall.Color = Color3.fromRGB(72, 196, 255)
				wall.Transparency = 0.45
			end
			local _, shieldLbl = BaseService.GetHeaderLabels(base)
			if shieldLbl then
				shieldLbl.Text = "NEWBIE: " .. FormatUtil.Time(newbieDur)
				shieldLbl.TextColor3 = Color3.fromRGB(70, 225, 255)
			end
			DataProfileService.Notify(player, string.format("NEWBIE SHIELD ACTIVE (%s)! Your base is protected while you start out!", FormatUtil.Time(newbieDur)), "Success", 4.5)
		else
			base:SetAttribute("NewbieEndTime", 0)
			base:SetAttribute("ShieldProtected", false)
		end
		BaseService.SyncHarborVisualState(chosen, newbieActivated)
	end
	return chosen
end

function BaseService.ReleaseBase(player: Player)
	persistNewbieShieldRemaining(player)
	if charDescConns[player.UserId] then
		charDescConns[player.UserId]:Disconnect()
		charDescConns[player.UserId] = nil
	end
	local idx = userToBase[player.UserId]
	if not idx then return end
	baseOwners[idx] = 0
	userToBase[player.UserId] = nil
	alertUntilByBase[idx] = 0

	local base = baseModels[idx]
	if baseReleasedHandler then
		baseReleasedHandler(idx)
	end
	if not base then return end
	base:SetAttribute("OwnerUserId", 0)
	base:SetAttribute("OwnerName", "")
	base:SetAttribute("RebirthLevel", 0)
	base:SetAttribute("ShieldEndTime", 0)
	base:SetAttribute("NewbieEndTime", 0)
	base:SetAttribute("ShieldProtected", false)
	base:SetAttribute("HarborVisualState", "AVAILABLE")

	local ltrim = findPart(base, "LintelTrim")
	if ltrim and defaultLintelColors[idx] then
		ltrim.Color = defaultLintelColors[idx]
	end
	local hStroke = getHeaderFrameStroke(base)
	if hStroke and defaultHeaderStrokeColors[idx] then
		hStroke.Color = defaultHeaderStrokeColors[idx]
	end
	local shieldWall = BaseService.GetBaseShieldWall(base)
	if shieldWall then
		shieldWall.CanCollide = false
		shieldWall.Transparency = 0.92
	end
	local ol, sl = BaseService.GetHeaderLabels(base)
	if ol then
		ol.Text = "BASE #" .. idx .. "  |  AVAILABLE"
		if defaultOwnerLabelColors[idx] then
			ol.TextColor3 = defaultOwnerLabelColors[idx]
		end
	end
	if sl then sl.Text = "OPEN" end

	-- Reset 2F & 3F Rebirth expansion gates
	local f2 = base:FindFirstChild("Floor2Expansion")
	local f2Gate = (f2 and f2:FindFirstChild("Floor2LockGate") or findPart(base, "Floor2LockGate")) :: BasePart?
	if f2Gate then
		f2Gate.CanCollide = true
		f2Gate.Transparency = 0.45
	end
	local f3 = base:FindFirstChild("Floor3Expansion")
	local f3Gate = (f3 and f3:FindFirstChild("Floor3LockGate") or findPart(base, "Floor3LockGate")) :: BasePart?
	if f3Gate then
		f3Gate.CanCollide = true
		f3Gate.Transparency = 0.45
	end

	-- Clear displayed relic models & reset pedestal visuals/prompts
	local peds = base:FindFirstChild("Pedestals") or base:FindFirstChild("Pedestals", true)
	if peds then
		for _, ped in peds:GetChildren() do
			local disp = ped:FindFirstChild("DisplayedRelic")
			if disp then disp:Destroy() end
			local slot = tonumber(ped:GetAttribute("SlotIndex")) or tonumber(string.match(ped.Name, "^Pedestal_(%d+)$")) or 1
			local isUnlocked = slot <= 4
			ped:SetAttribute("Unlocked", isUnlocked)
			local trim = ped:FindFirstChild("PlinthTrim") :: BasePart?
			if trim then
				trim.Color = isUnlocked and Color3.fromRGB(0, 240, 255) or Color3.fromRGB(70, 75, 95)
			end
			local plinth = ped:FindFirstChild("Plinth") :: BasePart?
			local prompt = plinth and plinth:FindFirstChild("PedestalPrompt") :: ProximityPrompt?
			if prompt then
				prompt.ActionText = "Place Relic"
				prompt.ObjectText = "Pedestal #" .. tostring(slot)
			end
			local tl, rl, bl, st = BaseService.GetPedestalLabels(ped)
			if st then
				st.Color = isUnlocked and Color3.fromRGB(0, 240, 255) or Color3.fromRGB(70, 75, 95)
			end
			if tl then
				tl.Text = isUnlocked and ("SLOT #" .. tostring(slot) .. " (EMPTY)") or ("SLOT #" .. tostring(slot) .. " (LOCKED)")
				tl.TextColor3 = isUnlocked and Color3.fromRGB(235, 244, 255) or Color3.fromRGB(150, 160, 185)
			end
			if rl then
				if isUnlocked then
					rl.Text = "Place Relic Here"
				elseif slot > 16 then
					rl.Text = "Requires Rebirth 2 + Expand"
				elseif slot > 8 then
					rl.Text = "Requires Rebirth 1 + Expand"
				else
					rl.Text = "Buy Expand Pedestals"
				end
			end
			if bl then bl.Text = "$0" end
		end
	end
end

function BaseService.IsPointInsideBase(baseIndex: number, pos: Vector3): boolean
	local base = baseModels[baseIndex]
	local floor = base and BaseService.GetBaseFloor(base)
	if not base or not floor then return false end
	local lp = floor.CFrame:PointToObjectSpace(pos)
	local halfX = floor.Size.X * 0.5 - 0.5
	local halfZ = floor.Size.Z * 0.5
	local maxH = tonumber(base:GetAttribute("TotalHeight")) or 52
	return math.abs(lp.X) <= halfX
		and lp.Z >= -(halfZ - 0.2)
		and lp.Z <= (halfZ + 1.0)
		and lp.Y >= -2.0
		and lp.Y <= maxH
end

function BaseService.Start()
	discoverBases()
	setupCollisionGroups()

	for _, idx in baseIndices do
		local b = baseModels[idx]
		if b then
			alertUntilByBase[idx] = 0
			b:SetAttribute("ShieldProtected", false)
			b:SetAttribute("NewbieEndTime", 0)
			b:SetAttribute("HarborVisualState", "AVAILABLE")
			local wall = BaseService.GetBaseShieldWall(b)
			if wall then
				wall.CollisionGroup = "BaseShield_" .. idx
			end
			local ltrim = findPart(b, "LintelTrim")
			if ltrim then
				defaultLintelColors[idx] = ltrim.Color
			end
			local ol = BaseService.GetHeaderLabels(b)
			if ol then
				defaultOwnerLabelColors[idx] = ol.TextColor3
			end
			local hStroke = getHeaderFrameStroke(b)
			if hStroke then
				defaultHeaderStrokeColors[idx] = hStroke.Color
			end
		end
	end

	if DataProfileService.RegisterPreShutdownHook then
		DataProfileService.RegisterPreShutdownHook(persistNewbieShieldRemaining)
	end

	MovementAuthorityService.SetSafeRescueProvider(function(player: Player): Vector3?
		local base = BaseService.GetPlayerBaseModel(player)
		if not base then return nil end
		local spawnPad = BaseService.GetBaseSpawnPad(base)
		if spawnPad then
			return spawnPad.Position + Vector3.new(0, 4, 0)
		end
		local floor = BaseService.GetBaseFloor(base)
		if floor then
			local outDir = BaseService.GetBaseOutwardDir(base)
			return Vector3.new(floor.Position.X, floor.Position.Y + floor.Size.Y * 0.5, floor.Position.Z)
				+ outDir * (floor.Size.Z * 0.5 + 6)
				+ Vector3.new(0, 4, 0)
		end
		return nil
	end)
end

return BaseService
