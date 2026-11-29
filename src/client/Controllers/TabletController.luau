--!strict
-- Janela de leitura da Tábua dos Poceiros (segredos da caverna; Story/Tablets). O servidor decide qual Tábua o
-- jogador achou (Remote SecretNotice, kind "Tablet") e já guardou na conta; aqui só a tela: laje de pedra com o texto,
-- "Tábua N de 8" e quantas a conta já tem. Fecha com o botão, Enter ou o botão B (o E é o do prompt). O personagem não fica parado (a
-- Gruta Esquecida pode ter guardas): a janela é pequena e não esconde o centro da tela.
-- A mesma janela abre no Arquivo Soterrado do lobby, quando o jogador relê uma Tábua na Estante dos Poceiros.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players: Players = game:GetService("Players")
local TweenService: TweenService = game:GetService("TweenService")
local UserInputService: UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local PlaceLabel = require(Shared:WaitForChild("PlaceLabel"))
local Tablets = require(Shared:WaitForChild("Story"):WaitForChild("Tablets"))

local TextFit = require(script.Parent.Parent:WaitForChild("TextFit"))

local localPlayer = Players.LocalPlayer

local WIDTH, HEIGHT = 480, 250
local COLORS = {
	stone = Color3.fromRGB(46, 42, 56),
	edge = Color3.fromRGB(230, 140, 60), -- a escrita em brasa da Tábua
	text = Color3.fromRGB(236, 228, 214),
	dim = Color3.fromRGB(170, 160, 150),
	button = Color3.fromRGB(70, 60, 74),
}

local TabletController = {}

local panel: Frame? = nil
local title: TextLabel? = nil
local body: TextLabel? = nil
local counter: TextLabel? = nil

local function label(parent: Instance, name: string, size: UDim2, position: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = position
	l.TextSize = textSize
	l.TextColor3 = COLORS.text
	l.TextWrapped = true
	l.Font = Enum.Font.Merriweather
	l.Parent = parent
	return l
end

local function close()
	local frame = panel
	if frame and frame.Visible then
		frame.Visible = false
	end
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "TabletGui"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 7
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = localPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	-- proporcional à tela, até WIDTH × HEIGHT: no celular pequeno (Galaxy A06, 705 × 338) o tamanho fixo passava da
	-- borda de baixo e escondia o botão Fechar
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.9, 0.78)
	frame.BackgroundColor3 = COLORS.stone
	frame.BackgroundTransparency = 0.08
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
	local scale = Instance.new("UIAspectRatioConstraint")
	scale.AspectRatio = WIDTH / HEIGHT
	scale.Parent = frame

	local head = label(frame, "Title", UDim2.new(1, -40, 0, 34), UDim2.fromOffset(20, 14), 26)
	head.Font = PlaceLabel.FONT
	head.TextColor3 = COLORS.edge
	head.TextWrapped = false
	local text = label(frame, "Text", UDim2.new(1, -48, 1, -110), UDim2.fromOffset(24, 56), 19)
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.LineHeight = 1.15
	text.TextScaled = true -- encolhe na janela menor (celular), até 19
	local maxText = Instance.new("UITextSizeConstraint")
	maxText.MaxTextSize = 19
	maxText.MinTextSize = 10
	maxText.Parent = text
	local count = label(frame, "Counter", UDim2.new(0.6, -24, 0, 22), UDim2.new(0, 24, 1, -44), 14)
	count.TextColor3 = COLORS.dim
	count.TextXAlignment = Enum.TextXAlignment.Left
	count.Font = Enum.Font.Gotham

	local button = Instance.new("TextButton")
	button.Name = "Close"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -18, 1, -14)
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

	panel, title, body, counter = frame, head, text, count
end

local function show(tabletId: number, found: number)
	local tablet = Tablets.byId[tabletId]
	local frame, head, text, count = panel, title, body, counter
	if not tablet or not frame or not head or not text or not count then
		return
	end
	head.Text = `{Tablets.title} {tabletId}`
	TextFit.shrinkToFit(head, 16)
	text.Text = `“{tablet.text}”`
	count.Text = `Você já achou {found} de {Tablets.count}`
	frame.Visible = true
	frame.BackgroundTransparency = 1
	TweenService:Create(frame, TweenInfo.new(0.35), { BackgroundTransparency = 0.08 }):Play()
end

local function onNotice(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	local tabletId, found = data.tablet, data.found
	if data.kind == "Tablet" and typeof(tabletId) == "number" and typeof(found) == "number" then
		show(tabletId, found)
	end
end

function TabletController.init() end

function TabletController.start()
	build()
	Remotes.get("SecretNotice").OnClientEvent:Connect(onNotice)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local frame = panel
		if processed or not frame or not frame.Visible then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonB then
			close()
		end
	end)
end

return TabletController
