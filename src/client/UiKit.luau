--!strict
-- Peças prontas da interface (tema em UiTheme): textos, barras, quadros, janelas, compartimentos e botões de menu, todas
-- com a mesma arte. Cada ScreenGui ganha uma TELA VIRTUAL (`canvas`): tudo dentro dela usa pixels de uma tela de ~1400 ×
-- 760 e encolhe ou cresce junto com a tela de verdade (celular a PC), sem cada janela refazer a conta.

local TweenService: TweenService = game:GetService("TweenService")

local UiTheme = require(script.Parent:WaitForChild("UiTheme"))

local BASE_WIDTH, BASE_HEIGHT = 1400, 760
local MIN_SCALE, MAX_SCALE = 0.6, 1.25
local HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local OPEN = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

export type Bar = { frame: Frame, fill: Frame, label: TextLabel }
export type SlotView = {
	frame: Frame,
	art: ImageLabel, -- a moldura (tingir = estado)
	icon: ImageLabel,
	overlay: Frame, -- cortina da recarga (altura 0 a 1)
	timer: TextLabel,
	corner: TextLabel, -- canto inferior direito (quantidade)
	key: ImageLabel, -- plaquinha da tecla
}
export type Window = { frame: Frame, body: Frame, title: TextLabel, close: ImageButton }
export type MenuButton = { button: ImageButton, label: TextLabel, icon: ImageLabel }

local UiKit = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

-- ------------------------------------------------------------------ tela virtual

-- A tela virtual de um ScreenGui: um Frame do tamanho da tela com UIScale (posições e tamanhos dentro dele em px
-- virtuais; `canvas.Size` já desconta a escala).
function UiKit.canvas(gui: ScreenGui): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Canvas"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function update()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local value = math.clamp(math.min(size.X / BASE_WIDTH, size.Y / BASE_HEIGHT), MIN_SCALE, MAX_SCALE)
		scale.Scale = value
		frame.Size = UDim2.fromScale(1 / value, 1 / value)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
	return frame
end

-- Tamanho da tela virtual (px virtuais)
function UiKit.canvasSize(canvas: Frame): Vector2
	local scale = canvas:FindFirstChildOfClass("UIScale")
	local value = if scale then scale.Scale else 1
	return canvas.AbsoluteSize / value
end

-- ------------------------------------------------------------------ texto e imagem

function UiKit.text(parent: Instance, text: string, size: UDim2, position: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.Text = text
	label.TextColor3 = UiTheme.colors.text
	label.TextStrokeColor3 = UiTheme.colors.outline
	label.TextStrokeTransparency = 0.35
	label.TextSize = textSize
	label.FontFace = UiTheme.font
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

-- Degradê de metal dos títulos: multiplica a cor do texto (ouro, prata ou a da raridade), com a linha escura no meio
local METAL = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(240, 234, 226)),
	ColorSequenceKeypoint.new(0.56, Color3.fromRGB(206, 196, 182)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(250, 246, 240)),
})

-- Letra de destaque (títulos, itens, missões, chefes, NPCs): gótica em negrito com degradê de metal e contorno escuro. A
-- cor continua sendo a do TextColor3 (ou do RichText). Essa letra sai pequena no Roblox: use ~1,4× o tamanho (medido).
function UiKit.title(label: TextLabel)
	label.FontFace = UiTheme.fontTitle
	label.TextStrokeTransparency = 1 -- o contorno é do UIStroke
	local gradient = Instance.new("UIGradient")
	gradient.Color = METAL
	gradient.Rotation = 90
	gradient.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Outline"
	stroke.Color = UiTheme.colors.outline
	stroke.Thickness = if label.TextSize < 28 then 1 else 1.5 -- no texto pequeno o contorno grosso come a letra
	stroke.Parent = label
end

function UiKit.icon(parent: Instance, name: string, size: number, position: UDim2): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = "Icon"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromOffset(size, size)
	image.Position = position
	image.Image = UiTheme.images.icons
	image.ImageRectSize = Vector2.one * UiTheme.iconCell
	image.ImageRectOffset = UiTheme.icons[name] or Vector2.zero
	image.Parent = parent
	return image
end

-- Moldura de 9 partes em volta do pai (`scale` = tamanho dos cantos em relação à imagem)
local function slice(parent: Instance, image: string, center: Rect, scale: number): ImageLabel
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromScale(1, 1)
	art.Image = image
	art.ScaleType = Enum.ScaleType.Slice
	art.SliceCenter = center
	art.SliceScale = scale
	art.Parent = parent
	return art
end

-- Fundo de ferro escuro (ladrilho sem emenda) com uma margem por dentro da moldura
local function backdrop(parent: Instance, inset: number, transparency: number)
	local back = Instance.new("ImageLabel")
	back.Name = "Back"
	back.BackgroundColor3 = UiTheme.colors.panel
	back.BackgroundTransparency = transparency
	back.BorderSizePixel = 0
	back.Position = UDim2.fromOffset(inset, inset)
	back.Size = UDim2.new(1, -inset * 2, 1, -inset * 2)
	back.Image = UiTheme.images.background
	back.ImageTransparency = transparency
	back.ScaleType = Enum.ScaleType.Tile
	back.TileSize = UDim2.fromOffset(192, 192)
	back.Parent = parent
end

-- ------------------------------------------------------------------ quadros e janelas

-- Quadro pequeno (rastreador, nome do lugar, avisos fixos)
function UiKit.plate(parent: Instance, size: UDim2, position: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = size
	frame.Position = position
	frame.Parent = parent
	slice(frame, UiTheme.images.plate, Rect.new(56, 56, 328, 136), 0.5)
	return frame
end

-- Janela grande: moldura, título com ícone, botão de fechar e `body` (a área útil). Começa fechada; abrir e fechar por
-- UiKit.showWindow.
function UiKit.window(canvas: Frame, name: string, size: Vector2, title: string, iconName: string): Window
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.Active = true -- não deixa o clique passar para o jogo
	frame.Parent = canvas
	local fit = Instance.new("UIScale") -- tela baixa: a janela encolhe para caber (além da escala da tela virtual)
	fit.Parent = frame
	local function update()
		local virtual = UiKit.canvasSize(canvas)
		fit.Scale = math.clamp(math.min((virtual.Y - 12) / size.Y, (virtual.X - 12) / size.X), 0.5, 1)
	end
	canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
	backdrop(frame, 14, 0.04)
	slice(frame, UiTheme.images.window, Rect.new(192, 192, 576, 576), 0.4)

	UiKit.icon(frame, iconName, 40, UDim2.fromOffset(34, 22))
	local heading = UiKit.text(frame, title, UDim2.new(1, -150, 0, 50), UDim2.fromOffset(84, 16), 46)
	heading.TextColor3 = UiTheme.colors.metal
	UiKit.title(heading)
	local line = Instance.new("Frame")
	line.Name = "Line"
	line.BackgroundColor3 = UiTheme.colors.bronze
	line.BackgroundTransparency = 0.3
	line.BorderSizePixel = 0
	line.Position = UDim2.fromOffset(34, 68)
	line.Size = UDim2.new(1, -68, 0, 2)
	line.Parent = frame

	local close = Instance.new("ImageButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -30, 0, 24)
	close.Size = UDim2.fromOffset(36, 36)
	close.BackgroundTransparency = 1
	close.Image = UiTheme.images.key
	close.Parent = frame
	local x = UiKit.text(close, "X", UDim2.fromScale(1, 1), UDim2.new(), 20)
	x.TextXAlignment = Enum.TextXAlignment.Center

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(34, 80)
	body.Size = UDim2.new(1, -68, 1, -112)
	body.Parent = frame
	return { frame = frame, body = body, title = heading, close = close }
end

-- Abre ou fecha uma janela com um leve crescer
function UiKit.showWindow(window: Window, open: boolean)
	local frame = window.frame
	if open and not frame.Visible then
		frame.Visible = true
		frame.Position = UDim2.new(0.5, 0, 0.5, 14)
		TweenService:Create(frame, OPEN, { Position = UDim2.fromScale(0.5, 0.5) }):Play()
	elseif not open then
		frame.Visible = false
	end
end

-- ------------------------------------------------------------------ barras

-- Barra com ponta à direita: fundo, enchimento recortado na largura e moldura por cima
function UiKit.bar(parent: Instance, size: Vector2, position: UDim2, color: Color3): Bar
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	frame.Position = position
	frame.Parent = parent
	local scale = size.Y / 96 -- a imagem tem 96 px de altura: a fatia do meio só estica na largura
	local center = Rect.new(40, 47, 700, 49)
	local back = slice(frame, UiTheme.images.barFill, center, scale)
	back.ImageColor3 = UiTheme.colors.barBack
	back.ImageTransparency = 0.1
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundTransparency = 1
	fill.ClipsDescendants = true
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = frame
	local full = slice(fill, UiTheme.images.barFill, center, scale)
	full.Size = UDim2.fromOffset(size.X, size.Y)
	full.ImageColor3 = color
	local art = slice(frame, UiTheme.images.bar, center, scale)
	art.ZIndex = 2
	local label = UiKit.text(frame, "", UDim2.new(1, -56, 1, 0), UDim2.fromOffset(46, 0), math.floor(size.Y * 0.58))
	label.ZIndex = 3
	label.TextStrokeTransparency = 0.1
	return { frame = frame, fill = fill, label = label }
end

-- Barra do chefe: pontas dos dois lados; a largura pode mudar depois (o enchimento acompanha)
function UiKit.bossBar(parent: Instance, height: number, position: UDim2): Bar
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.Position = position
	frame.Parent = parent
	local scale = height / 160
	local center = Rect.new(160, 79, 864, 81)
	local back = slice(frame, UiTheme.images.bossFill, center, scale)
	back.ImageColor3 = UiTheme.colors.barBack
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundTransparency = 1
	fill.ClipsDescendants = true
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = frame
	local full = slice(fill, UiTheme.images.bossFill, center, scale)
	full.ImageColor3 = UiTheme.colors.health
	local function follow()
		full.Size = UDim2.fromOffset(UiKit.virtualWidth(frame), height)
	end
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(follow)
	follow()
	local art = slice(frame, UiTheme.images.boss, center, scale)
	art.ZIndex = 2
	local label = UiKit.text(frame, "", UDim2.fromScale(1, 1), UDim2.new(), math.floor(height * 0.28))
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.1
	label.ZIndex = 3
	return { frame = frame, fill = fill, label = label }
end

-- Largura em px virtuais (o AbsoluteSize vem multiplicado pelas escalas dos pais)
function UiKit.virtualWidth(gui: GuiObject): number
	local factor = 1
	local parent: Instance? = gui
	while parent and parent:IsA("GuiObject") do
		local scale = parent:FindFirstChildOfClass("UIScale")
		if scale then
			factor *= scale.Scale
		end
		parent = parent.Parent
	end
	return gui.AbsoluteSize.X / factor
end

function UiKit.setBar(bar: Bar, current: number, max: number)
	local ratio = if max > 0 then math.clamp(current / max, 0, 1) else 0
	bar.fill.Size = UDim2.fromScale(ratio, 1)
	bar.label.Text = `{math.floor(current)} / {math.floor(max)}`
end

-- ------------------------------------------------------------------ compartimentos

-- Compartimento da barra de ações: moldura, ícone, cortina da recarga, quantidade e a plaquinha da tecla
function UiKit.slot(parent: Instance, size: number, position: UDim2, iconName: string, key: string): SlotView
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size, size)
	frame.Position = position
	frame.Parent = parent
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromScale(1, 1)
	art.Image = UiTheme.images.slot
	art.Parent = frame
	local icon = UiKit.icon(frame, iconName, size, UDim2.fromScale(0.5, 0.5))
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.72, 0.72)
	icon.ZIndex = 2
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.3
	overlay.BorderSizePixel = 0
	overlay.AnchorPoint = Vector2.new(0.5, 1)
	overlay.Position = UDim2.fromScale(0.5, 0.91)
	overlay.Size = UDim2.fromScale(0.82, 0)
	overlay.ZIndex = 3
	overlay.Parent = frame
	local timer = UiKit.text(frame, "", UDim2.fromScale(1, 1), UDim2.new(), math.floor(size * 0.3))
	timer.TextXAlignment = Enum.TextXAlignment.Center
	timer.TextStrokeTransparency = 0
	timer.ZIndex = 4
	local count =
		UiKit.text(frame, "", UDim2.fromScale(0.86, 0.3), UDim2.fromScale(0.04, 0.64), math.floor(size * 0.23))
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextStrokeTransparency = 0
	count.ZIndex = 4
	local plate = Instance.new("ImageLabel")
	plate.Name = "Key"
	plate.BackgroundTransparency = 1
	plate.Image = UiTheme.images.key
	plate.Position = UDim2.fromScale(-0.07, -0.07)
	plate.Size = UDim2.fromScale(0.38, 0.38)
	plate.ZIndex = 5
	plate.Parent = frame
	local letter = UiKit.text(plate, key, UDim2.fromScale(1, 1), UDim2.new(), math.floor(size * 0.23))
	letter.TextXAlignment = Enum.TextXAlignment.Center
	letter.ZIndex = 6
	return { frame = frame, art = art, icon = icon, overlay = overlay, timer = timer, corner = count, key = plate }
end

-- Recarga de um compartimento: fração que falta (0 a 1) e o texto
function UiKit.setCooldown(view: SlotView, share: number, text: string)
	view.overlay.Size = UDim2.fromScale(0.82, 0.82 * math.clamp(share, 0, 1))
	view.timer.Text = text
end

-- ------------------------------------------------------------------ botão de menu

function UiKit.menuButton(parent: Instance, size: Vector2, position: UDim2, iconName: string, text: string): MenuButton
	local button = Instance.new("ImageButton")
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromOffset(size.X, size.Y)
	button.Position = position
	button.Image = UiTheme.images.button
	button.ScaleType = Enum.ScaleType.Slice
	button.SliceCenter = Rect.new(120, 87, 520, 89)
	button.SliceScale = size.Y / 176
	button.Parent = parent
	local icon =
		UiKit.icon(button, iconName, math.floor(size.Y * 0.72), UDim2.new(0, math.floor(size.Y * 0.42), 0.5, 0))
	icon.AnchorPoint = Vector2.new(0, 0.5)
	local left = math.floor(size.Y * 1.3)
	local label = UiKit.text(button, text, UDim2.new(1, -left - 16, 1, 0), UDim2.fromOffset(left, 0), 20)
	label.TextColor3 = UiTheme.colors.title
	local constraint = Instance.new("UITextSizeConstraint") -- "Personagem (+12)" encolhe em vez de cortar
	constraint.MaxTextSize = 20
	constraint.MinTextSize = 12
	constraint.Parent = label
	label.TextScaled = true
	label.TextWrapped = false -- o TextScaled liga a quebra de linha sozinho
	local function tint(color: Color3)
		TweenService:Create(button, HOVER, { ImageColor3 = color }):Play()
	end
	button.MouseEnter:Connect(function()
		tint(UiTheme.colors.hover)
	end)
	button.MouseLeave:Connect(function()
		tint(Color3.new(1, 1, 1))
	end)
	return { button = button, label = label, icon = icon }
end

-- Janela aberta = botão em prata com as pontas azuis
function UiKit.setMenuActive(menu: MenuButton, active: boolean)
	menu.button.Image = if active then UiTheme.images.buttonActive else UiTheme.images.button
end

-- Linha fina (barra de XP)
function UiKit.thinBar(parent: Instance, size: Vector2, position: UDim2, color: Color3): Bar
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = UiTheme.colors.barBack
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	frame.Position = position
	frame.Parent = parent
	corner(frame, 2)
	local stroke = Instance.new("UIStroke")
	stroke.Color = UiTheme.colors.bronze
	stroke.Thickness = 1.5
	stroke.Parent = frame
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = frame
	corner(fill, 2)
	local label = UiKit.text(frame, "", UDim2.fromScale(1, 1), UDim2.new(), 10)
	label.Visible = false
	return { frame = frame, fill = fill, label = label }
end

return UiKit
