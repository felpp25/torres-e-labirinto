--!strict
-- Bússola (Balance/Shop > tools > Compass; comprada na loja): faixa de direções no alto da tela, numa run em caverna.
-- A faixa desliza conforme a câmera (N, NE, L, SE, S, SO, O, NO; norte = −Z) e tem um marcador ◆ na direção da próxima
-- boca do caminho até o Portal da Dobra (no andar 5, até a arena), com "Portal · N grutas" embaixo. Fora da faixa, o
-- marcador fica preso na ponta com uma setinha. O servidor decide para onde apontar (Attributes Keys.Compass*); aqui
-- só desenha. Primeira versão (um mostrador redondo com seta) foi achada feia pelo designer.
-- Liga e desliga com B (teclado), Select (controle) ou tocando na faixa (celular); desligada, fica só um botão pequeno.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")
local ContextActionService: ContextActionService = game:GetService("ContextActionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local Hotkeys = require(script.Parent.Parent:WaitForChild("Hotkeys"))
local UiKit = require(script.Parent.Parent:WaitForChild("UiKit"))
local UiTheme = require(script.Parent.Parent:WaitForChild("UiTheme"))

local localPlayer = Players.LocalPlayer

local ACTION_NAME = "ToggleCompass"
local WIDTH = 440
local HEIGHT = 30
local SPAN = 180 -- graus visíveis na faixa (90 para cada lado do centro)
local PX_PER_DEGREE = WIDTH / SPAN
local TOP = 8
local BELOW_BOSS_BAR = 100 -- a barra do chefão fica no topo (4 + 92 de altura)
local COLORS = {
	panel = UiTheme.colors.panel,
	cardinal = UiTheme.colors.title,
	minor = UiTheme.colors.dim,
	tick = UiTheme.colors.dim,
	marker = UiTheme.colors.gold,
	text = UiTheme.colors.text,
	dim = UiTheme.colors.dim,
}
local DIRECTIONS: { { degrees: number, text: string } } = {
	{ degrees = 0, text = "N" },
	{ degrees = 45, text = "NE" },
	{ degrees = 90, text = "L" },
	{ degrees = 135, text = "SE" },
	{ degrees = 180, text = "S" },
	{ degrees = 225, text = "SO" },
	{ degrees = 270, text = "O" },
	{ degrees = 315, text = "NO" },
}

type Mark = { degrees: number, gui: GuiObject }

local CompassController = {}

local enabled = true
local root: Frame? = nil
local strip: TextButton? = nil
local marker: TextLabel? = nil
local edgeArrow: TextLabel? = nil
local label: TextLabel? = nil
local collapsed: TextButton? = nil
local marks: { Mark } = {}

local function toggle()
	enabled = not enabled
end

-- Diferença entre dois ângulos, em -180..180
local function wrap(degrees: number): number
	return (degrees + 180) % 360 - 180
end

-- Rumo no plano, em graus: 0 = norte (−Z), 90 = leste (+X)
local function bearing(x: number, z: number): number
	return math.deg(math.atan2(x, -z))
end

local function makeLabel(parent: Instance, text: string, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = UDim2.fromOffset(40, HEIGHT)
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.5
	l.FontFace = UiTheme.font
	l.Parent = parent
	return l
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CompassGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Name = "Compass"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, TOP)
	frame.Size = UDim2.fromOffset(WIDTH, HEIGHT + 24)
	frame.Visible = false
	frame.Parent = UiKit.canvas(gui)
	root = frame

	-- a faixa: fundo escuro que some nas pontas, recorta o que sai dela
	local bar = Instance.new("TextButton")
	bar.Name = "Strip"
	bar.Text = ""
	bar.AutoButtonColor = false
	bar.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	bar.BackgroundColor3 = COLORS.panel
	bar.BackgroundTransparency = 0.3
	bar.ClipsDescendants = true
	bar.Parent = frame
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0),
		NumberSequenceKeypoint.new(0.85, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = bar
	bar.Activated:Connect(toggle)
	strip = bar

	for _, d in DIRECTIONS do
		local cardinal = d.degrees % 90 == 0
		local l =
			makeLabel(bar, d.text, if cardinal then 17 else 12, if cardinal then COLORS.cardinal else COLORS.minor)
		local mark: Mark = { degrees = d.degrees, gui = l :: GuiObject }
		table.insert(marks, mark)
	end
	for degrees = 15, 345, 15 do
		if degrees % 45 ~= 0 then
			local t = Instance.new("Frame")
			t.BorderSizePixel = 0
			t.BackgroundColor3 = COLORS.tick
			t.BackgroundTransparency = 0.3
			t.AnchorPoint = Vector2.new(0.5, 1)
			t.Size = UDim2.fromOffset(2, 7)
			t.Parent = bar
			local mark: Mark = { degrees = degrees, gui = t :: GuiObject }
			table.insert(marks, mark)
		end
	end

	-- traço do centro (para onde a câmera olha)
	local center = Instance.new("Frame")
	center.Name = "Center"
	center.BorderSizePixel = 0
	center.BackgroundColor3 = COLORS.text
	center.AnchorPoint = Vector2.new(0.5, 0)
	center.Position = UDim2.fromScale(0.5, 0)
	center.Size = UDim2.fromOffset(2, 6)
	center.Parent = bar

	local m = makeLabel(bar, "◆", 18, COLORS.marker)
	m.Name = "Marker"
	m.TextStrokeTransparency = 0.2
	marker = m

	local edge = makeLabel(bar, "", 16, COLORS.marker)
	edge.Name = "EdgeArrow"
	edgeArrow = edge

	local text = Instance.new("TextLabel")
	text.Name = "Steps"
	text.BackgroundTransparency = 1
	text.AnchorPoint = Vector2.new(0.5, 0)
	text.Position = UDim2.new(0.5, 0, 0, HEIGHT + 2)
	text.Size = UDim2.fromOffset(240, 18)
	text.TextSize = 13
	text.TextColor3 = UiTheme.colors.light -- embaixo da faixa, sobre o mundo
	text.TextStrokeTransparency = 0.3
	text.FontFace = UiTheme.font
	text.Text = ""
	text.Parent = frame
	label = text

	local small = Instance.new("TextButton")
	small.Name = "Collapsed"
	small.AnchorPoint = Vector2.new(0.5, 0)
	small.Position = UDim2.fromScale(0.5, 0)
	small.Size = UDim2.fromOffset(110, 24)
	small.BackgroundColor3 = COLORS.panel
	small.BackgroundTransparency = 0.35
	small.Text = `Bússola ({Hotkeys.compass.label})`
	small.TextSize = 12
	small.TextColor3 = COLORS.dim
	small.FontFace = UiTheme.font
	small.Visible = false
	small.Parent = frame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = small
	small.Activated:Connect(toggle)
	collapsed = small
end

local function stepsText(steps: number, goal: string): string
	if goal == "Arena" then
		return "◆ Arena do chefão"
	elseif steps <= 0 then
		return "◆ Portal da Dobra: nesta gruta"
	elseif steps == 1 then
		return "◆ Portal · 1 gruta"
	end
	return `◆ Portal · {steps} grutas`
end

local function update()
	local frame, bar, m, edge, text, small = root, strip, marker, edgeArrow, label, collapsed
	if not frame or not bar or not m or not edge or not text or not small then
		return
	end
	local target = localPlayer:GetAttribute(Keys.CompassTargetAttr)
	local steps = localPlayer:GetAttribute(Keys.CompassStepsAttr)
	local goal = localPlayer:GetAttribute(Keys.CompassGoalAttr)
	local character = localPlayer.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if
		localPlayer:GetAttribute(Keys.InRunAttr) ~= true
		or typeof(target) ~= "Vector3"
		or typeof(steps) ~= "number"
		or not hrp
		or not hrp:IsA("BasePart")
	then
		frame.Visible = false
		return
	end
	frame.Visible = true
	local bossMax = localPlayer:GetAttribute(Keys.RunAttr.BossMaxHealth)
	local below = typeof(bossMax) == "number" and bossMax > 0
	frame.Position = UDim2.new(0.5, 0, 0, if below then BELOW_BOSS_BAR else TOP)
	bar.Visible = enabled
	text.Visible = enabled
	small.Visible = not enabled
	if not enabled then
		return
	end

	local look = workspace.CurrentCamera.CFrame.LookVector
	local heading = bearing(look.X, look.Z)
	for _, mark in marks do
		local rel = wrap(mark.degrees - heading)
		mark.gui.Visible = math.abs(rel) <= SPAN / 2
		local y = if mark.gui:IsA("TextLabel") then HEIGHT / 2 else HEIGHT
		mark.gui.Position = UDim2.fromOffset(WIDTH / 2 + rel * PX_PER_DEGREE, y)
	end

	-- marcador do caminho: preso na ponta (com setinha) quando sai da faixa
	local rel = wrap(bearing(target.X - hrp.Position.X, target.Z - hrp.Position.Z) - heading)
	local limit = SPAN / 2 - 8
	local clamped = math.clamp(rel, -limit, limit)
	m.Position = UDim2.fromOffset(WIDTH / 2 + clamped * PX_PER_DEGREE, HEIGHT / 2)
	edge.Visible = math.abs(rel) > limit
	if edge.Visible then
		edge.Text = if rel < 0 then "◀" else "▶"
		edge.Position =
			UDim2.fromOffset(WIDTH / 2 + clamped * PX_PER_DEGREE + (if rel < 0 then 16 else -16), HEIGHT / 2)
	end
	text.Text = stepsText(steps, if typeof(goal) == "string" then goal else "Portal")
end

function CompassController.init()
	build()
end

function CompassController.start()
	ContextActionService:BindAction(ACTION_NAME, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Hotkeys.compass.key, Hotkeys.compass.pad)
	RunService.RenderStepped:Connect(update)
end

return CompassController
