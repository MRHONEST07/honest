--!strict
-- Lightweight Base Roof Status Neon Strips (0 Lights, 0 Particles, Galaxy A06 60 FPS safe)
-- Dynamically attaches 1 Neon rim strip loop around every base roof in Workspace.World.Bases
-- Driven by server-authoritative Base Model Attribute "HarborVisualState".

local STRIP_FOLDER_NAME = "RoofStatusStrip"
local STRIP_THICK = 0.65
local STRIP_HEIGHT = 0.45
local OVERHANG = 0.15
local ALERT_BLINK_INTERVAL = 0.22

local COLOR_AVAILABLE = Color3.fromRGB(112, 124, 142)
local COLOR_UNLOCKED = Color3.fromRGB(0, 232, 255)
local COLOR_SHIELDED = Color3.fromRGB(255, 156, 28)
local COLOR_ALERT_RED = Color3.fromRGB(255, 38, 62)
local COLOR_ALERT_BLUE = Color3.fromRGB(32, 130, 255)

type StripEntry = {
	Base: Model,
	Folder: Folder?,
	Parts: {Part},
	State: string,
	UsingFallback: boolean,
	RefitQueued: boolean,
	CenterPos: Vector3?,
	Conns: {RBXScriptConnection},
}

local ALERT_CULL_DIST_SQ = 520 * 520

local entries: {[Model]: StripEntry} = {}
local alertEntries: {[Model]: StripEntry} = {}
local blinkRunning = false
local alertRedPhase = true

local function applyPartsVisual(entry: StripEntry, color: Color3, transparency: number)
	for _, part in entry.Parts do
		if part.Parent then
			if part.Color ~= color then
				part.Color = color
			end
			if part.Transparency ~= transparency then
				part.Transparency = transparency
			end
		end
	end
end

local function ensureBlinkLoop()
	if blinkRunning then return end
	blinkRunning = true
	task.spawn(function()
		while next(alertEntries) ~= nil do
			alertRedPhase = not alertRedPhase
			local col = alertRedPhase and COLOR_ALERT_RED or COLOR_ALERT_BLUE
			local cam = workspace.CurrentCamera
			local camPos = cam and cam.CFrame.Position or nil
			for base, entry in alertEntries do
				if not base.Parent or entry.State ~= "ALERT" then
					alertEntries[base] = nil
				elseif not camPos or not entry.CenterPos then
					applyPartsVisual(entry, col, 0)
				else
					local d = entry.CenterPos - camPos
					if (d.X * d.X + d.Y * d.Y + d.Z * d.Z) <= ALERT_CULL_DIST_SQ then
						applyPartsVisual(entry, col, 0)
					end
				end
			end
			task.wait(ALERT_BLINK_INTERVAL)
		end
		blinkRunning = false
	end)
end

local function resolveBaseState(base: Model): string
	local attr = base:GetAttribute("HarborVisualState")
	if attr == "AVAILABLE" or attr == "UNLOCKED" or attr == "SHIELDED" or attr == "ALERT" then
		return attr
	end
	if (tonumber(base:GetAttribute("OwnerUserId")) or 0) == 0 then
		return "AVAILABLE"
	elseif base:GetAttribute("ShieldProtected") == true then
		return "SHIELDED"
	end
	return "UNLOCKED"
end

local function applyEntryState(entry: StripEntry)
	local st = resolveBaseState(entry.Base)
	entry.State = st
	if st == "ALERT" then
		alertEntries[entry.Base] = entry
		applyPartsVisual(entry, alertRedPhase and COLOR_ALERT_RED or COLOR_ALERT_BLUE, 0)
		ensureBlinkLoop()
	else
		alertEntries[entry.Base] = nil
		if st == "AVAILABLE" then
			applyPartsVisual(entry, COLOR_AVAILABLE, 0.30)
		elseif st == "SHIELDED" then
			applyPartsVisual(entry, COLOR_SHIELDED, 0)
		else
			applyPartsVisual(entry, COLOR_UNLOCKED, 0)
		end
	end
end

local function computeRoofFrame(base: Model): (CFrame?, number, number, number, boolean)
	local roofSlab = base:FindFirstChild("Roof_Slab", true)
	if roofSlab and roofSlab:IsA("BasePart") then
		local refCF = roofSlab.CFrame
		local w = roofSlab.Size.X
		local d = roofSlab.Size.Z
		local parapet = base:FindFirstChild("Parapet_Front", true)
		local localY: number
		local usingFallback = false
		if parapet and parapet:IsA("BasePart") then
			local parapetTopY = (refCF:Inverse() * parapet.CFrame).Position.Y + parapet.Size.Y * 0.5
			localY = parapetTopY + STRIP_HEIGHT * 0.5 + 0.02
		else
			localY = roofSlab.Size.Y * 0.5 + STRIP_HEIGHT * 0.5 + 0.02
			usingFallback = true
		end
		return refCF, w, d, localY, usingFallback
	end

	local floor1 = base:FindFirstChild("Floor1")
	if floor1 and floor1:IsA("BasePart") then
		local ok, bbCF, bbSize = pcall(function()
			return base:GetBoundingBox()
		end)
		local fallbackTop = 47.0
		if ok and bbSize.Y > 4 then
			local relTop = (floor1.CFrame:Inverse() * bbCF).Position.Y + bbSize.Y * 0.5
			fallbackTop = math.clamp(relTop, 8.0, 96.0)
		end
		return floor1.CFrame, floor1.Size.X, floor1.Size.Z, fallbackTop + STRIP_HEIGHT * 0.5 + 0.02, true
	end

	return nil, 0, 0, 0, true
end

local function makeStripPart(parent: Folder, name: string): Part
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Part") then
		existing.Anchored = true
		existing.CanCollide = false
		existing.CanQuery = false
		existing.CanTouch = false
		existing.CastShadow = false
		existing.Material = Enum.Material.Neon
		existing.TopSurface = Enum.SurfaceType.Smooth
		existing.BottomSurface = Enum.SurfaceType.Smooth
		return existing
	end
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = COLOR_AVAILABLE
	p.Transparency = 0.30
	p.Parent = parent
	return p
end

local function mountOrRefitStrip(entry: StripEntry)
	local refCF, w, d, localY, usingFallback = computeRoofFrame(entry.Base)
	if not refCF then
		return
	end
	entry.UsingFallback = usingFallback
	entry.CenterPos = (refCF * CFrame.new(0, localY, 0)).Position

	local folder = entry.Folder
	if not folder or not folder.Parent then
		local existing = entry.Base:FindFirstChild(STRIP_FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			folder = existing
		else
			folder = Instance.new("Folder")
			folder.Name = STRIP_FOLDER_NAME
			folder.Parent = entry.Base
		end
		entry.Folder = folder
	end

	local front = makeStripPart(folder, "Front")
	local back = makeStripPart(folder, "Back")
	local left = makeStripPart(folder, "Left")
	local right = makeStripPart(folder, "Right")
	entry.Parts = {front, back, left, right}

	local outW = w + OVERHANG * 2
	local outD = d + OVERHANG * 2
	local sideLen = math.max(0.5, outD - STRIP_THICK * 2)

	front.Size = Vector3.new(outW, STRIP_HEIGHT, STRIP_THICK)
	front.CFrame = refCF * CFrame.new(0, localY, -(outD - STRIP_THICK) * 0.5)

	back.Size = Vector3.new(outW, STRIP_HEIGHT, STRIP_THICK)
	back.CFrame = refCF * CFrame.new(0, localY, (outD - STRIP_THICK) * 0.5)

	left.Size = Vector3.new(STRIP_THICK, STRIP_HEIGHT, sideLen)
	left.CFrame = refCF * CFrame.new(-(outW - STRIP_THICK) * 0.5, localY, 0)

	right.Size = Vector3.new(STRIP_THICK, STRIP_HEIGHT, sideLen)
	right.CFrame = refCF * CFrame.new((outW - STRIP_THICK) * 0.5, localY, 0)

	applyEntryState(entry)
end

local function cleanupBase(base: Model)
	local entry = entries[base]
	if not entry then return end
	entries[base] = nil
	alertEntries[base] = nil
	for _, conn in entry.Conns do
		conn:Disconnect()
	end
	table.clear(entry.Conns)
	if entry.Folder and entry.Folder.Parent then
		entry.Folder:Destroy()
	end
	entry.Folder = nil
	table.clear(entry.Parts)
end

local function hasMissingStripParts(entry: StripEntry): boolean
	if #entry.Parts < 4 then
		return true
	end
	for _, p in entry.Parts do
		if not p.Parent then
			return true
		end
	end
	return false
end

local function queueRefit(entry: StripEntry)
	if entry.RefitQueued then return end
	entry.RefitQueued = true
	task.defer(function()
		entry.RefitQueued = false
		if entries[entry.Base] and entry.Base.Parent then
			mountOrRefitStrip(entry)
		end
	end)
end

local function registerBase(inst: Instance)
	if not inst:IsA("Model") or entries[inst] then
		return
	end
	local entry: StripEntry = {
		Base = inst,
		Folder = nil,
		Parts = {},
		State = "AVAILABLE",
		UsingFallback = true,
		RefitQueued = false,
		CenterPos = nil,
		Conns = {},
	}
	entries[inst] = entry

	local function onStateChanged()
		if entries[inst] then
			if hasMissingStripParts(entry) then
				queueRefit(entry)
			else
				applyEntryState(entry)
			end
		end
	end

	table.insert(entry.Conns, inst:GetAttributeChangedSignal("HarborVisualState"):Connect(onStateChanged))
	table.insert(entry.Conns, inst:GetAttributeChangedSignal("OwnerUserId"):Connect(onStateChanged))
	table.insert(entry.Conns, inst:GetAttributeChangedSignal("ShieldProtected"):Connect(onStateChanged))
	table.insert(entry.Conns, inst.DescendantAdded:Connect(function(desc: Instance)
		if (desc.Name == "Roof_Slab" or desc.Name == "Parapet_Front" or desc.Name == "Floor1") and desc:IsA("BasePart") then
			if hasMissingStripParts(entry) or entry.UsingFallback then
				queueRefit(entry)
			end
		end
	end))
	table.insert(entry.Conns, inst.DescendantRemoving:Connect(function(desc: Instance)
		if desc.Parent == entry.Folder then
			queueRefit(entry)
		end
	end))
	table.insert(entry.Conns, inst.Destroying:Connect(function()
		cleanupBase(inst)
	end))

	mountOrRefitStrip(entry)
end

task.spawn(function()
	local world = workspace:WaitForChild("World", 15)
	local basesFolder = world and world:WaitForChild("Bases", 15)
	if not basesFolder then
		warn("[HarborRoofStripController] Workspace.World.Bases not found within 15s; roof strips disabled.")
		return
	end
	for _, child in basesFolder:GetChildren() do
		registerBase(child)
	end
	basesFolder.ChildAdded:Connect(registerBase)
	basesFolder.ChildRemoved:Connect(function(child: Instance)
		if child:IsA("Model") then
			cleanupBase(child)
		end
	end)
end)
