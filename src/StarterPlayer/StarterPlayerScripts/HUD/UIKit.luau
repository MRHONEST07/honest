--!strict
-- 90/8/2 Sci-Fi Black Market HUD Theme Palette & Shared UI Builders (0 lights, 0 particles, 0 Glass)

local Players = game:GetService("Players")

local UIKit = {}

function UIKit.GetClientBus(): BindableEvent
	local player = Players.LocalPlayer
	local bus = player:FindFirstChild("ClientBus")
	if not bus then
		bus = Instance.new("BindableEvent")
		bus.Name = "ClientBus"
		bus.Parent = player
	end
	return bus :: BindableEvent
end

UIKit.Colors = {
	-- 90% Deep translucent obsidian/indigo matte base
	DARK_BG = Color3.fromRGB(11, 15, 26),
	CARD_BG = Color3.fromRGB(18, 24, 40),
	SURFACE_ALT = Color3.fromRGB(26, 34, 56),
	OUTLINE = Color3.fromRGB(52, 72, 108),
	-- 8% Functional neon edge accents
	CYAN = Color3.fromRGB(0, 224, 255),
	MAGENTA = Color3.fromRGB(196, 86, 255),
	EMERALD = Color3.fromRGB(36, 224, 134),
	CRIMSON = Color3.fromRGB(255, 68, 92),
	-- 2% High-contrast focal gold & readable text
	GOLD = Color3.fromRGB(255, 206, 56),
	WHITE = Color3.fromRGB(224, 234, 248),
	PURE_WHITE = Color3.fromRGB(255, 255, 255),
	TEXT_DARK = Color3.fromRGB(10, 14, 24),
	TEXT_MUTED = Color3.fromRGB(134, 150, 178),
	MUTED = Color3.fromRGB(34, 42, 62),
}

export type LabelOpts = {
	Bold: boolean?,
	AlignLeft: boolean?,
	ZIndex: number?,
	Wrapped: boolean?,
	MinTextSize: number?,
	MaxTextSize: number?,
}

function UIKit.MakeDebouncer(defaultSec: number?): (string, number?) -> boolean
	local fallback = defaultSec or 0.20
	local lastAt: {[string]: number} = {}
	return function(key: string, sec: number?): boolean
		local now = os.clock()
		local cd = sec or fallback
		if (now - (lastAt[key] or -math.huge)) < cd then
			return false
		end
		lastAt[key] = now
		return true
	end
end

function UIKit.StyleCard(frame: GuiObject, strokeColor: Color3?, radius: number?, thickness: number?)
	local cr = frame:FindFirstChildOfClass("UICorner")
	if not cr then
		cr = Instance.new("UICorner")
		cr.Parent = frame
	end
	cr.CornerRadius = UDim.new(0, radius or 12)
	local st = frame:FindFirstChildOfClass("UIStroke")
	if not st then
		st = Instance.new("UIStroke")
		st.Parent = frame
	end
	st.Color = strokeColor or UIKit.Colors.OUTLINE
	st.Thickness = thickness or 1.6
	st.Transparency = 0.10
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
end

function UIKit.MakeLabel(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3?, opts: LabelOpts?): TextLabel
	local o = opts or {}
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.Font = (o.Bold == false) and Enum.Font.GothamMedium or Enum.Font.GothamBlack
	l.Text = text
	l.RichText = false
	l.TextColor3 = color or UIKit.Colors.WHITE
	l.TextScaled = true
	if o.AlignLeft then l.TextXAlignment = Enum.TextXAlignment.Left end
	if o.Wrapped then l.TextWrapped = true end
	if o.ZIndex then l.ZIndex = o.ZIndex end
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = o.MinTextSize or 9
	tc.MaxTextSize = o.MaxTextSize or 28
	tc.Parent = l
	l.Parent = parent
	return l
end

function UIKit.MakeButton(parent: Instance, text: string, size: UDim2, pos: UDim2, bgColor: Color3, textColor: Color3?, strokeColor: Color3?, zIndex: number?): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = bgColor
	b.Font = Enum.Font.GothamBlack
	b.Text = text
	b.RichText = false
	b.TextColor3 = textColor or UIKit.Colors.PURE_WHITE
	b.TextScaled = true
	b.AutoButtonColor = true
	if zIndex then b.ZIndex = zIndex end
	b.Parent = parent
	UIKit.StyleCard(b, strokeColor or UIKit.Colors.OUTLINE, 10, 1.6)
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 8
	tc.MaxTextSize = 20
	tc.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.05, 0)
	pad.PaddingRight = UDim.new(0.05, 0)
	pad.PaddingTop = UDim.new(0.06, 0)
	pad.PaddingBottom = UDim.new(0.06, 0)
	pad.Parent = b
	return b
end

function UIKit.ClearModalBody(modalBody: ScrollingFrame): () -> number
	local order = 0
	local pad = modalBody:FindFirstChildOfClass("UIPadding")
	local list = modalBody:FindFirstChildOfClass("UIListLayout")
	for _, c in modalBody:GetChildren() do
		if c ~= pad and c ~= list then
			c:Destroy()
		end
	end
	if not pad then
		pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 4)
		pad.PaddingLeft = UDim.new(0, 4)
		pad.PaddingRight = UDim.new(0, 4)
		pad.PaddingBottom = UDim.new(0, 8)
		pad.Parent = modalBody
	end
	if not list then
		list = Instance.new("UIListLayout")
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Padding = UDim.new(0, 8)
		list.Parent = modalBody
	end
	return function()
		order += 1
		return order
	end
end

function UIKit.MakeRowCard(modalBody: ScrollingFrame, nextOrder: () -> number, height: number, strokeCol: Color3?): Frame
	local f = Instance.new("Frame")
	f.LayoutOrder = nextOrder()
	f.Size = UDim2.new(0.98, 0, 0, height)
	f.BackgroundColor3 = UIKit.Colors.CARD_BG
	f.BackgroundTransparency = 0.10
	f.ZIndex = 12
	f.Parent = modalBody
	UIKit.StyleCard(f, strokeCol or UIKit.Colors.OUTLINE, 11, 1.5)
	return f
end

return UIKit
