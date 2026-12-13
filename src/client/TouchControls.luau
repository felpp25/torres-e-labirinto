--!strict
-- Botões de toque das ações (celular e tablet), em volta do botão de pulo do Roblox. Substituem os do
-- ContextActionService, que cria no MÁXIMO 7 (o jogo tem 9 ações: ficavam sem botão o ataque e a Poção de Stamina) e usa
-- posições relativas a uma área dele, não à tela (medido em 30/11: botões fora da tela no Galaxy A06).
-- Cada ação junta duas coisas, em qualquer ordem: o compartimento (arte, recarga e quantidade; HudController e
-- PotionController) e a função que a tecla já chama (InputController e PotionController). Sem toque, nada acontece e o
-- compartimento fica na barra de ações.

local Players: Players = game:GetService("Players")
local UserInputService: UserInputService = game:GetService("UserInputService")

local UiKit = require(script.Parent:WaitForChild("UiKit"))

type Spot = { x: number, y: number, size: number } -- centro, a partir do canto inferior direito da tela
export type Handler = (action: string, state: Enum.UserInputState, input: InputObject) -> Enum.ContextActionResult

-- O botão de pulo pequeno tem 70 px, com o centro em (-60, -55); o grande (tela com mais de 500 px) é 120: tudo cresce junto
local SMALL_SCREEN = 500
local LARGE_FACTOR = 1.6
local LARGE_SHIFT = Vector2.new(-14, -68) -- o pulo grande também fica mais longe do canto
local SPOTS: { [string]: Spot } = {
	Attack = { x = -140, y = -52, size = 66 },
	Dodge = { x = -58, y = -118, size = 54 },
	Ability1 = { x = -118, y = -118, size = 54 },
	Ability2 = { x = -178, y = -118, size = 54 },
	Ability3 = { x = -238, y = -118, size = 54 },
	Ultimate = { x = -298, y = -118, size = 54 },
	Potion1 = { x = -204, y = -44, size = 44 },
	Potion2 = { x = -252, y = -44, size = 44 },
	Potion3 = { x = -300, y = -44, size = 44 },
}

local TouchControls = {}

local views: { [string]: UiKit.SlotView } = {}
local handlers: { [string]: Handler } = {}
local area: Frame? = nil

local function getArea(): Frame
	local existing = area
	if existing then
		return existing
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "TouchControlsGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.Name = "Area"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(1, 1)
	frame.Position = UDim2.fromScale(1, 1)
	frame.Size = UDim2.fromOffset(340, 160)
	frame.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function update()
		local size = gui.AbsoluteSize
		local large = math.min(size.X, size.Y) > SMALL_SCREEN
		scale.Scale = if large then LARGE_FACTOR else 1
		frame.Position = if large then UDim2.new(1, LARGE_SHIFT.X, 1, LARGE_SHIFT.Y) else UDim2.fromScale(1, 1)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
	area = frame
	return frame
end

-- Põe o compartimento no lugar dele e cria o botão de toque UMA vez por compartimento. A função é buscada na hora do
-- toque: trocar de classe troca a função (setHandler de novo) e o compartimento (setView de novo) sem botões repetidos.
local function place(spotName: string)
	local view, handler, spot = views[spotName], handlers[spotName], SPOTS[spotName]
	if not view or not handler or not spot then
		return
	end
	if view.frame:FindFirstChild("Touch") then
		return
	end
	view.key.Visible = false
	view.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	view.frame.Position = UDim2.new(1, spot.x, 1, spot.y)
	view.frame.Size = UDim2.fromOffset(spot.size, spot.size)
	view.frame.Parent = getArea()
	local button = Instance.new("TextButton")
	button.Name = "Touch"
	button.BackgroundTransparency = 1
	button.Text = ""
	button.Size = UDim2.fromScale(1, 1)
	button.ZIndex = 10
	button.Parent = view.frame
	button.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		local current = handlers[spotName]
		if current and (kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1) then
			current(spotName, Enum.UserInputState.Begin, input)
		end
	end)
end

function TouchControls.setView(spotName: string, view: UiKit.SlotView)
	if UserInputService.TouchEnabled then
		views[spotName] = view
		place(spotName)
	end
end

function TouchControls.setHandler(spotName: string, handler: Handler)
	if UserInputService.TouchEnabled then
		handlers[spotName] = handler
		place(spotName)
	end
end

return TouchControls
