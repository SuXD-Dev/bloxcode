--!strict
-- In-game GUI for BloxCode (executor environments).
local Players = game:GetService("Players")

local UI = {}
UI.__index = UI

local function container(): Instance
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then
			return hui
		end
	end
	local ok, core = pcall(function()
		return game:GetService("CoreGui")
	end)
	if ok and core then
		return core
	end
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

local COLORS = {
	bg = Color3.fromRGB(18, 18, 22),
	panel = Color3.fromRGB(26, 26, 32),
	accent = Color3.fromRGB(0, 130, 255),
	user = Color3.fromRGB(120, 200, 255),
	assistant = Color3.fromRGB(220, 220, 230),
	tool = Color3.fromRGB(150, 220, 150),
	error = Color3.fromRGB(255, 120, 120),
	dim = Color3.fromRGB(140, 140, 150),
}

function UI.new(onSend: (string) -> (), onCommand: ((string) -> ())?)
	local self = setmetatable({}, UI)

	local gui = Instance.new("ScreenGui")
	gui.Name = "BloxCodeUI"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = container()

	local frame = Instance.new("Frame")
	frame.Name = "Main"
	frame.Size = UDim2.fromOffset(500, 300)
	frame.Position = UDim2.new(0, 24, 0, 90)
	frame.BackgroundColor3 = COLORS.bg
	frame.BackgroundTransparency = 0.05
	frame.BorderSizePixel = 0
	frame.Active = true
	frame.Draggable = true
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -80, 0, 28)
	title.Position = UDim2.fromOffset(10, 4)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 15
	title.TextColor3 = COLORS.assistant
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "BloxCode"
	title.Parent = frame

	local status = Instance.new("TextLabel")
	status.Size = UDim2.new(1, -80, 0, 18)
	status.Position = UDim2.fromOffset(10, 28)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.Gotham
	status.TextSize = 11
	status.TextColor3 = COLORS.dim
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.Text = "ready"
	status.Parent = frame

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(24, 24)
	close.Position = UDim2.new(1, -34, 0, 6)
	close.BackgroundColor3 = COLORS.panel
	close.Text = "×"
	close.TextSize = 16
	close.TextColor3 = COLORS.assistant
	close.Font = Enum.Font.GothamBold
	close.Parent = frame
	close.MouseButton1Click:Connect(function()
		frame.Visible = false
	end)

	local transcript = Instance.new("ScrollingFrame")
	transcript.Size = UDim2.new(1, -16, 1, -120)
	transcript.Position = UDim2.fromOffset(8, 50)
	transcript.BackgroundColor3 = COLORS.panel
	transcript.BorderSizePixel = 0
	transcript.ScrollBarThickness = 4
	transcript.CanvasSize = UDim2.new()
	transcript.AutomaticCanvasSize = Enum.AutomaticSize.Y
	transcript.Parent = frame
	local tCorner = Instance.new("UICorner")
	tCorner.CornerRadius = UDim.new(0, 6)
	tCorner.Parent = transcript
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = transcript

	local input = Instance.new("TextBox")
	input.Size = UDim2.new(1, -80, 0, 34)
	input.Position = UDim2.new(0, 8, 1, -42)
	input.BackgroundColor3 = COLORS.panel
	input.BorderSizePixel = 0
	input.ClearTextOnFocus = false
	input.PlaceholderText = "Ask BloxCode... (/reset /save /load /remember ...)"
	input.Text = ""
	input.TextColor3 = COLORS.assistant
	input.PlaceholderColor3 = COLORS.dim
	input.Font = Enum.Font.Code
	input.TextSize = 13
	input.Parent = frame

	local send = Instance.new("TextButton")
	send.Size = UDim2.fromOffset(64, 34)
	send.Position = UDim2.new(1, -72, 1, -42)
	send.BackgroundColor3 = COLORS.accent
	send.BorderSizePixel = 0
	send.Font = Enum.Font.GothamBold
	send.TextSize = 13
	send.TextColor3 = Color3.new(1, 1, 1)
	send.Text = "Send"
	send.Parent = frame

	self.gui = gui
	self.frame = frame
	self.transcript = transcript
	self.input = input
	self.status = status
	self.order = 0

	local function submit()
		local text = input.Text
		if text == nil or text == "" then
			return
		end
		input.Text = ""
		if string.sub(text, 1, 1) == "/" then
			if onCommand then
				onCommand(text)
			end
			return
		end
		onSend(text)
	end

	send.MouseButton1Click:Connect(submit)
	input.FocusLost:Connect(function(enter)
		if enter then
			submit()
		end
	end)

	return self
end

function UI:append(role: string, text: string)
	local color = COLORS.assistant
	if role == "user" then
		color = COLORS.user
	elseif role == "tool" then
		color = COLORS.tool
	elseif role == "error" then
		color = COLORS.error
	end
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -8, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Code
	label.TextSize = 12
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextColor3 = color
	label.Text = (role == "user" and "> " or "") .. text
	label.LayoutOrder = self.order
	self.order += 1
	label.Parent = self.transcript
	self.transcript.CanvasPosition = Vector2.new(0, self.transcript.AbsoluteCanvasSize.Y)
end

function UI:setStatus(text: string)
	self.status.Text = text
end

function UI:destroy()
	self.gui:Destroy()
end

return UI
