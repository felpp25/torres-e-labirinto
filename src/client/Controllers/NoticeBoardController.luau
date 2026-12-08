--!strict
-- Janela do Quadro de Avisos do Acampamento dos Exploradores (Lobby 1). Os avisos são fixos (Story/Notices: bilhetes
-- de exploradores, em três temas), então tudo é do cliente: abre quando o PRÓPRIO jogador aciona o prompt "Ler" do
-- quadro (o RoleplayService marca o prompt com Keys.NoticeBoardAttr). Fecha com o botão, Enter, o botão B ou ao se
-- afastar do quadro. Proporcional à tela (cabe no celular em paisagem), com rolagem.
-- Visual do kit da interface (UiKit): pergaminho, faixa rosa com o título, bilhetes em cartões de cores claras.

local Players: Players = game:GetService("Players")
local ProximityPromptService: ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService: UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local Notices = require(Shared:WaitForChild("Story"):WaitForChild("Notices"))

local UiKit = require(script.Parent.Parent:WaitForChild("UiKit"))
local UiTheme = require(script.Parent.Parent:WaitForChild("UiTheme"))

local localPlayer = Players.LocalPlayer

local WIDTH, HEIGHT = 620, 360
local CLOSE_DISTANCE = 16 -- studs do quadro: longe disso a janela fecha
local RIBBON_BAND = 36
local COLORS = UiTheme.colors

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

local function textLabel(parent: Instance, text: string, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Text = text
	l.TextColor3 = color
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = parent
	UiKit.skinText(l, size)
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
	-- 0,8 da altura (era 0,84): a faixa do título sai um pouco para cima do pergaminho e não pode passar da tela
	frame.Size = UDim2.fromScale(0.9, 0.8)
	frame.Visible = false
	frame.Active = true -- não deixa o clique passar para o jogo
	frame.Parent = screen
	UiKit.skinPanel(frame)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(WIDTH, HEIGHT)
	sizeLimit.Parent = frame
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = WIDTH / HEIGHT
	ratio.Parent = frame

	UiKit.panelRibbon(frame, Notices.title, RIBBON_BAND)

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(16, 34)
	list.Size = UDim2.new(1, -32, 1, -86)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = COLORS.bronze
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 6) -- o beiço do último bilhete não encosta no fim da rolagem
	pad.Parent = list

	local order = 0
	local notes = 0
	for _, theme in Notices.themes do
		order += 1
		local title = textLabel(list, theme.title, 20, COLORS.title)
		title.LayoutOrder = order
		UiKit.title(title)
		for _, text in theme.notices do
			order += 1
			notes += 1
			local card, content = UiKit.noteCard(list, UiTheme.noteColors[(notes - 1) % #UiTheme.noteColors + 1], 7)
			card.LayoutOrder = order
			textLabel(content, `“{text}”`, 15, COLORS.text)
		end
	end

	local button = Instance.new("TextButton")
	button.Name = "Close"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -18, 1, -12)
	button.Size = UDim2.fromOffset(110, 34)
	button.BackgroundColor3 = COLORS.tabIdle
	button.TextSize = 17
	button.Text = "Fechar"
	button.Parent = frame
	UiKit.skinButton(button)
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
	UiKit.popIn(frame)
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
