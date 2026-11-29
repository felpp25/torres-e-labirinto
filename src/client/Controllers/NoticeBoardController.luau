--!strict
-- Janela do Quadro de Avisos do Acampamento dos Exploradores (Lobby 1). Os avisos são fixos (Story/Notices: bilhetes
-- de exploradores, em três temas), então tudo é do cliente: abre quando o PRÓPRIO jogador aciona o prompt "Ler" do
-- quadro (o RoleplayService marca o prompt com Keys.NoticeBoardAttr). Fecha com o botão, Enter, o botão B ou ao se
-- afastar do quadro. Proporcional à tela (cabe no celular em paisagem), com rolagem.

local Players: Players = game:GetService("Players")
local ProximityPromptService: ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService: TweenService = game:GetService("TweenService")
local UserInputService: UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local PlaceLabel = require(Shared:WaitForChild("PlaceLabel"))
local Notices = require(Shared:WaitForChild("Story"):WaitForChild("Notices"))

local localPlayer = Players.LocalPlayer

local WIDTH, HEIGHT = 620, 360
local CLOSE_DISTANCE = 16 -- studs do quadro: longe disso a janela fecha
local COLORS = {
	board = Color3.fromRGB(58, 44, 36), -- madeira escura
	edge = Color3.fromRGB(230, 160, 80), -- o fogo da fogueira
	paper = Color3.fromRGB(226, 210, 176),
	ink = Color3.fromRGB(52, 40, 32),
	text = Color3.fromRGB(236, 228, 214),
	button = Color3.fromRGB(88, 66, 52),
}

local NoticeBoardController = {}

local panel: Frame? = nil
local source: BasePart? = nil -- a peça do quadro (para fechar ao se afastar)

local function close()
	local frame = panel
	if frame then
		frame.Visible = false
	end
	source = nil
end

local function textLabel(parent: Instance, text: string, size: number, color: Color3, font: Enum.Font): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.Font = font
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "NoticeBoardGui"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 7
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = localPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.9, 0.84)
	frame.BackgroundColor3 = COLORS.board
	frame.BackgroundTransparency = 0.05
	frame.Visible = false
	frame.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.edge
	stroke.Thickness = 2
	stroke.Transparency = 0.3
	stroke.Parent = frame
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(WIDTH, HEIGHT)
	sizeLimit.Parent = frame
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = WIDTH / HEIGHT
	ratio.Parent = frame

	local head = Instance.new("TextLabel")
	head.Name = "Title"
	head.BackgroundTransparency = 1
	head.Position = UDim2.fromOffset(20, 10)
	head.Size = UDim2.new(1, -40, 0, 32)
	head.Font = PlaceLabel.FONT
	head.Text = Notices.title
	head.TextSize = 30 -- a fonte gótica do PlaceLabel é baixa: com 26 o título ficava menor que os temas
	head.TextColor3 = COLORS.edge
	head.TextXAlignment = Enum.TextXAlignment.Left
	head.Parent = frame

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(16, 46)
	list.Size = UDim2.new(1, -32, 1, -98)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = COLORS.edge
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = list

	local order = 0
	for _, theme in Notices.themes do
		order += 1
		local title = textLabel(list, theme.title, 18, COLORS.edge, Enum.Font.GothamBold)
		title.LayoutOrder = order
		for _, text in theme.notices do
			order += 1
			local card = Instance.new("Frame")
			card.BackgroundColor3 = COLORS.paper
			card.Size = UDim2.fromScale(1, 0)
			card.AutomaticSize = Enum.AutomaticSize.Y
			card.LayoutOrder = order
			card.Parent = list
			local cardCorner = Instance.new("UICorner")
			cardCorner.CornerRadius = UDim.new(0, 3)
			cardCorner.Parent = card
			local cardPad = Instance.new("UIPadding")
			cardPad.PaddingTop = UDim.new(0, 6)
			cardPad.PaddingBottom = UDim.new(0, 6)
			cardPad.PaddingLeft = UDim.new(0, 10)
			cardPad.PaddingRight = UDim.new(0, 10)
			cardPad.Parent = card
			textLabel(card, `“{text}”`, 15, COLORS.ink, Enum.Font.Merriweather)
		end
	end

	local button = Instance.new("TextButton")
	button.Name = "Close"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -18, 1, -12)
	button.Size = UDim2.fromOffset(110, 32)
	button.BackgroundColor3 = COLORS.button
	button.TextColor3 = COLORS.text
	button.Font = Enum.Font.GothamMedium
	button.TextSize = 15
	button.Text = "Fechar"
	button.Parent = frame
	local buttonCorner = Instance.new("UICorner")
	buttonCorner.CornerRadius = UDim.new(0, 4)
	buttonCorner.Parent = button
	button.Activated:Connect(close)

	panel = frame
end

local function open(prompt: ProximityPrompt)
	local frame = panel
	if not frame then
		return
	end
	local parent = prompt.Parent
	source = if parent and parent:IsA("BasePart") then parent else nil
	local list = frame:FindFirstChild("List")
	if list and list:IsA("ScrollingFrame") then
		list.CanvasPosition = Vector2.zero
	end
	frame.Visible = true
	frame.BackgroundTransparency = 1
	TweenService:Create(frame, TweenInfo.new(0.3), { BackgroundTransparency = 0.05 }):Play()
end

function NoticeBoardController.init() end

function NoticeBoardController.start()
	build()
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if player == localPlayer and prompt:GetAttribute(Keys.NoticeBoardAttr) == true then
			open(prompt)
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local frame = panel
		if processed or not frame or not frame.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonB then
			close()
		end
	end)
	-- fecha ao se afastar do quadro (checa 4 vezes por segundo só com a janela aberta)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local frame, part = panel, source
			local character = localPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if frame and frame.Visible and part and root and root:IsA("BasePart") then
				if (root.Position - part.Position).Magnitude > CLOSE_DISTANCE then
					close()
				end
			end
		end
	end)
end

return NoticeBoardController
