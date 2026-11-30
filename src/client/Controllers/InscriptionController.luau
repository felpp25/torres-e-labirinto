--!strict
-- Inscrições na pedra do lobby (Story/Inscriptions; a Parede dos Nomes do Túnel dos Ecos). Tudo é do cliente, porque o
-- texto é fixo e nada é salvo:
-- - escreve os nomes NA PEDRA (SurfaceGui na peça com a tag Keys.Tags.Inscription; com o streaming ela chega depois);
-- - abre a janela de leitura quando o PRÓPRIO jogador aciona o prompt "Ler" (o RoleplayService marca o prompt com
--   Keys.InscriptionAttr). Fecha com o botão, Enter, o botão B ou ao se afastar. Proporcional à tela (celular).

local CollectionService: CollectionService = game:GetService("CollectionService")
local Players: Players = game:GetService("Players")
local ProximityPromptService: ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService: TweenService = game:GetService("TweenService")
local UserInputService: UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local PlaceLabel = require(Shared:WaitForChild("PlaceLabel"))
local Inscriptions = require(Shared:WaitForChild("Story"):WaitForChild("Inscriptions"))

local localPlayer = Players.LocalPlayer

local WIDTH, HEIGHT = 560, 360
local CLOSE_DISTANCE = 16 -- studs da pedra: longe disso a janela fecha
local CARVED = Color3.fromRGB(38, 32, 48) -- o risco na pedra (escuro; a luz do lugar dá o resto)
local COLORS = {
	stone = Color3.fromRGB(46, 42, 61), -- #2E2A3D
	edge = Color3.fromRGB(192, 140, 255), -- #C08CFF
	text = Color3.fromRGB(226, 220, 236),
	faded = Color3.fromRGB(168, 160, 186),
	button = Color3.fromRGB(70, 62, 92),
}

local InscriptionController = {}

local panel: Frame? = nil
local source: BasePart? = nil

local function label(parent: Instance, text: string, size: number, color: Color3, font: Enum.Font): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.Font = font
	l.TextWrapped = true
	l.Parent = parent
	return l
end

-- ------------------------------------------------------------------ na pedra

-- Os nomes riscados na face da frente da peça (a peça é uma placa invisível colada na laje: o .luau do mundo põe)
local function carve(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("Riscos") then
		return
	end
	local id = part:GetAttribute(Keys.InscriptionAttr)
	local inscription = if typeof(id) == "string" then Inscriptions[id] else nil
	if not inscription then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Riscos"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 1 -- risco na pedra: só aparece com luz
	gui.MaxDistance = 60
	local box = Instance.new("Frame")
	box.BackgroundTransparency = 1
	box.Size = UDim2.fromScale(1, 1)
	box.Parent = gui
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.05, 0)
	pad.PaddingBottom = UDim.new(0.04, 0)
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.Parent = box
	-- duas colunas de nomes e a frase embaixo
	local names = inscription.names
	local half = math.ceil(#names / 2)
	for column = 0, 1 do
		local col = Instance.new("Frame")
		col.BackgroundTransparency = 1
		col.Position = UDim2.fromScale(column * 0.5, 0)
		col.Size = UDim2.fromScale(0.5, 0.8)
		col.Parent = box
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.VerticalAlignment = Enum.VerticalAlignment.Top
		layout.Padding = UDim.new(0, 4)
		layout.Parent = col
		for i = column * half + 1, math.min(#names, (column + 1) * half) do
			local l = label(col, names[i], 19, CARVED, PlaceLabel.FONT)
			l.TextXAlignment = Enum.TextXAlignment.Center
			l.LayoutOrder = i
			-- os mais antigos já quase sumiram; o último (o mais fundo na tabela) está nítido
			l.TextTransparency = 0.45 * (1 - i / #names)
		end
	end
	local closing = label(box, inscription.closing, 19, CARVED, PlaceLabel.FONT)
	closing.AnchorPoint = Vector2.new(0, 1)
	closing.Position = UDim2.fromScale(0, 1)
	closing.TextXAlignment = Enum.TextXAlignment.Center
	gui.Adornee = part
	gui.Parent = part
end

-- ------------------------------------------------------------------ janela

local function close()
	local frame = panel
	if frame then
		frame.Visible = false
	end
	source = nil
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "InscriptionGui"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 7
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = localPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.85, 0.84)
	frame.BackgroundColor3 = COLORS.stone
	frame.BackgroundTransparency = 0.05
	frame.Visible = false
	frame.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.edge
	stroke.Thickness = 2
	stroke.Transparency = 0.4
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
	head.TextSize = 30
	head.TextColor3 = COLORS.edge
	head.TextXAlignment = Enum.TextXAlignment.Left
	head.Parent = frame

	local body = Instance.new("ScrollingFrame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.Position = UDim2.fromOffset(16, 46)
	body.Size = UDim2.new(1, -32, 1, -98)
	body.CanvasSize = UDim2.new()
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.ScrollBarThickness = 6
	body.ScrollBarImageColor3 = COLORS.edge
	body.ScrollingDirection = Enum.ScrollingDirection.Y
	body.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = body
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = body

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

local function open(prompt: ProximityPrompt, id: string)
	local frame = panel
	local inscription = Inscriptions[id]
	if not frame or not inscription then
		return
	end
	local parent = prompt.Parent
	source = if parent and parent:IsA("BasePart") then parent else nil
	local head = frame:FindFirstChild("Title") :: TextLabel
	head.Text = inscription.title
	local body = frame:FindFirstChild("Body") :: ScrollingFrame
	for _, child in body:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local intro = label(body, inscription.intro, 16, COLORS.faded, Enum.Font.Merriweather)
	intro.TextXAlignment = Enum.TextXAlignment.Left
	intro.LayoutOrder = 1
	-- um rótulo por nome: com todos num texto só, a caixa automática ficava baixa para a fonte gótica (medido: 242 de
	-- 286 px, a lista cortada embaixo)
	for i, name in inscription.names do
		local line = label(body, name, 22, COLORS.text, PlaceLabel.FONT)
		line.TextXAlignment = Enum.TextXAlignment.Center
		line.LayoutOrder = 1 + i
	end
	local closing = label(body, `“{inscription.closing}”`, 17, COLORS.edge, Enum.Font.Merriweather)
	closing.TextXAlignment = Enum.TextXAlignment.Center
	closing.LayoutOrder = 2 + #inscription.names
	body.CanvasPosition = Vector2.zero
	frame.Visible = true
	frame.BackgroundTransparency = 1
	TweenService:Create(frame, TweenInfo.new(0.3), { BackgroundTransparency = 0.05 }):Play()
end

function InscriptionController.init() end

function InscriptionController.start()
	build()
	for _, part in CollectionService:GetTagged(Keys.Tags.Inscription) do
		carve(part)
	end
	CollectionService:GetInstanceAddedSignal(Keys.Tags.Inscription):Connect(carve)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local id = prompt:GetAttribute(Keys.InscriptionAttr)
		if player == localPlayer and typeof(id) == "string" then
			open(prompt, id)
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
	-- fecha ao se afastar (checa 4 vezes por segundo só com a janela aberta)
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

return InscriptionController
