--!strict
-- Bright Cartoon HUD Theme Palette & Shared UI Builders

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
	DARK_BG = Color3.fromRGB(252, 249, 240),
	CARD_BG = Color3.fromRGB(238, 244, 255),
	OUTLINE = Color3.fromRGB(36, 48, 76),
	CYAN = Color3.fromRGB(36, 148, 245),
	MAGENTA = Color3.fromRGB(162, 86, 232),
	GOLD = Color3.fromRGB(238, 158, 18),
	EMERALD = Color3.fromRGB(40, 188, 92),
	CRIMSON = Color3.fromRGB(232, 72, 86),
	WHITE = Color3.fromRGB(38, 48, 74),
	PURE_WHITE = Color3.fromRGB(255, 255, 255),
	MUTED = Color3.fromRGB(198, 206, 222),
}

export type LabelOpts = {
	Bold: boolean?,
	AlignLeft: boolean?,
	ZIndex: number?,
	Wrapped: boolean?,
	MinTextSize: number?,
	MaxTextSize: number?,
}

function UIKit.StyleCard(frame: GuiObject, strokeColor: Color3?, radius: number?)
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, radius or 14)
	cr.Parent = frame
	local st = Instance.new("UIStroke")
	st.Color = strokeColor or UIKit.Colors.OUTLINE
	st.Thickness = 3
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = frame
end

function UIKit.MakeLabel(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3?, opts: LabelOpts?): TextLabel
	local o = opts or {}
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.Font = (o.Bold == false) and Enum.Font.GothamMedium or Enum.Font.GothamBlack
	l.Text = text
	l.TextColor3 = color or UIKit.Colors.WHITE
	l.TextScaled = true
	if o.AlignLeft then l.TextXAlignment = Enum.TextXAlignment.Left end
	if o.Wrapped then l.TextWrapped = true end
	if o.ZIndex then l.ZIndex = o.ZIndex end
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = o.MinTextSize or 8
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
	b.TextColor3 = textColor or UIKit.Colors.PURE_WHITE
	b.TextScaled = true
	b.AutoButtonColor = true
	if zIndex then b.ZIndex = zIndex end
	b.Parent = parent
	UIKit.StyleCard(b, strokeColor or UIKit.Colors.OUTLINE, 12)
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 7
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
	f.ZIndex = 12
	f.Parent = modalBody
	UIKit.StyleCard(f, strokeCol or Color3.fromRGB(50, 62, 95), 12)
	return f
end

return UIKit
