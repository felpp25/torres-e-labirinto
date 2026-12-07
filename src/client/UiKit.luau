--!strict
-- Peças prontas da interface (tema em UiTheme): textos, barras, quadros, janelas, compartimentos e botões de menu, todas
-- com a mesma arte. Cada ScreenGui ganha uma TELA VIRTUAL (`canvas`): tudo dentro dela usa pixels de uma tela de ~1400 ×
-- 760 e encolhe ou cresce junto com a tela de verdade (celular a PC), sem cada janela refazer a conta.

local TweenService: TweenService = game:GetService("TweenService")

local UiTheme = require(script.Parent:WaitForChild("UiTheme"))

local BASE_WIDTH, BASE_HEIGHT = 1400, 760
local MIN_SCALE, MAX_SCALE = 0.6, 1.25
local HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FLASH = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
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
export type ItemSlot = {
	button: ImageButton,
	border: ImageLabel, -- brilho atrás do ícone, na cor da raridade
	iconScale: number, -- tamanho do ícone em relação ao compartimento (o miolo muda com a moldura)
	plain: boolean, -- célula da grade da mochila (13_celula_mochila, sem moldura de gemas)
	icon: ImageLabel,
	badge: TextLabel, -- "+N" (ou "Nv1" das pilhas), em cima à direita
	count: TextLabel, -- quantidade, embaixo à direita
	gem: ImageLabel, -- gema encaixada, embaixo à esquerda
	gemLevel: TextLabel,
}
export type Button = { button: ImageButton, label: TextLabel }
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

-- 1222 -> "1.222"
function UiKit.thousands(value: number): string
	local text = tostring(math.floor(value))
	local count = 1
	while count > 0 do
		text, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1.%2")
	end
	return text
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

local KIT = UiTheme.kit
local WINDOW_SCALE = 0.75 -- moldura da janela grande (cantos de ~84 px, friso a ~32 px da borda)
local TAB_SCALE = 0.72

-- Fundo de pedra (12_textura_pedra) por trás de uma moldura vazada: ocupa a área de conteúdo + 4 px
local function stoneBack(parent: Instance, scale: number): ImageLabel
	local inset = KIT.window.inset
	local back = Instance.new("ImageLabel")
	back.Name = "Back"
	back.BackgroundColor3 = UiTheme.colors.panel
	back.BorderSizePixel = 0
	back.Position = UDim2.fromOffset(inset.Min.X * scale - 4, inset.Min.Y * scale - 4)
	back.Size = UDim2.new(1, -(inset.Min.X + inset.Max.X) * scale + 8, 1, -(inset.Min.Y + inset.Max.Y) * scale + 8)
	back.Image = UiTheme.images.background
	back.ScaleType = Enum.ScaleType.Crop -- não deforma as rachaduras da pedra
	back.ZIndex = 0
	back.Parent = parent
	return back
end

-- ------------------------------------------------------------------ quadros e janelas

-- Quadro (rastreador, nome do lugar, faixas e detalhes): a moldura do painel em escala pequena com a pedra por trás.
-- A escala acompanha a altura (os cantos de cima e de baixo precisam caber).
function UiKit.plate(parent: Instance, size: UDim2, position: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = size
	frame.Position = position
	frame.Parent = parent
	-- a mais grossa que couber: os dois cantos (112 px da imagem cada) somam menos que a altura
	local scale = math.clamp(size.Y.Offset / 240, 0.12, 0.4)
	stoneBack(frame, scale)
	slice(frame, UiTheme.images.window, KIT.window.center, scale)
	return frame
end

-- Janela grande: moldura dourada com a pedra por trás, ornamentos no meio do topo e da base, aba do título por cima
-- do friso de cima, botão de fechar no canto e `body` (a área útil). Começa fechada; abrir e fechar por
-- UiKit.showWindow. (O ícone não aparece: a aba já tem a estrela.)
function UiKit.window(canvas: Frame, name: string, size: Vector2, title: string, _iconName: string): Window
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
	stoneBack(frame, WINDOW_SCALE)
	local art = slice(frame, UiTheme.images.window, KIT.window.center, WINDOW_SCALE)
	art.ZIndex = 1

	-- losangos do meio de cada lado (fora da moldura, que estica): a borda da imagem fica rente à da moldura
	local function ornament(image: string, anchor: Vector2, position: UDim2, art: Vector2)
		local label = Instance.new("ImageLabel")
		label.Name = "Ornament"
		label.BackgroundTransparency = 1
		label.AnchorPoint = anchor
		label.Position = position
		label.Size = UDim2.fromOffset(art.X * WINDOW_SCALE, art.Y * WINDOW_SCALE)
		label.Image = image
		label.ScaleType = Enum.ScaleType.Fit
		label.ZIndex = 3
		label.Parent = frame
	end

	-- aba do título: estica na largura conforme o texto (a estrela fica à esquerda)
	local tab = Instance.new("ImageLabel")
	tab.Name = "TitleTab"
	tab.BackgroundTransparency = 1
	local tabHeight = KIT.titleTab.size.Y * TAB_SCALE
	local textLeft = KIT.titleTab.textLeft * TAB_SCALE
	local tabWidth = math.max(KIT.titleTab.size.X * TAB_SCALE, textLeft + (utf8.len(title) or #title) * 21 + 46)
	tab.Size = UDim2.fromOffset(tabWidth, tabHeight)
	tab.Position = UDim2.fromOffset(8, 32 - tabHeight / 2) -- o meio da aba em cima do friso de cima
	tab.Image = UiTheme.images.titleTab
	tab.ScaleType = Enum.ScaleType.Slice
	tab.SliceCenter = KIT.titleTab.center
	tab.SliceScale = TAB_SCALE
	tab.ZIndex = 4
	tab.Parent = frame
	if 8 + tabWidth < size.X / 2 - KIT.ornamentTop.X * WINDOW_SCALE / 2 - 8 then
		ornament(UiTheme.images.windowTop, Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0), KIT.ornamentTop)
	end
	ornament(UiTheme.images.windowBottom, Vector2.new(0.5, 1), UDim2.fromScale(0.5, 1), KIT.ornamentTop)
	ornament(UiTheme.images.windowLeft, Vector2.new(0, 0.5), UDim2.fromScale(0, 0.5), KIT.ornamentSide)
	ornament(UiTheme.images.windowRight, Vector2.new(1, 0.5), UDim2.fromScale(1, 0.5), KIT.ornamentSide)
	local heading =
		UiKit.text(tab, title, UDim2.new(1, -textLeft - 26, 0, 46), UDim2.fromOffset(textLeft, tabHeight / 2 - 24), 42)
	heading.TextColor3 = UiTheme.colors.metal
	heading.ZIndex = 5
	UiKit.title(heading)

	local close = Instance.new("ImageButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -30, 0, 32)
	close.Size = UDim2.fromOffset(48, 48)
	close.BackgroundTransparency = 1
	close.Image = UiTheme.images.close
	close.ZIndex = 5
	close.Parent = frame

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(38, 80) -- margem para os frisos e os cantos da moldura
	body.Size = UDim2.new(1, -76, 1, -122)
	body.ZIndex = 2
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

-- Barra do kit: a moldura (06_barra_moldura, com o sulco escuro) e o enchimento POR CIMA dela, no sulco, com degradê e o
-- reflexo (22_reflexo_barra). `fill` é o enchimento: o UiKit.setBar muda a largura dele (0 a 1).
local function kitBar(frame: Frame, height: number, color: Color3): (Frame, TextLabel)
	local scale = height / KIT.bar.size.Y
	local art = slice(frame, UiTheme.images.bar, KIT.bar.center, scale)
	art.ZIndex = 1
	local inset = KIT.bar.inset
	local groove = Instance.new("Frame")
	groove.Name = "Groove"
	groove.BackgroundTransparency = 1
	groove.Position = UDim2.fromOffset(inset.Min.X * scale, inset.Min.Y * scale)
	groove.Size = UDim2.new(1, -(inset.Min.X + inset.Max.X) * scale, 1, -(inset.Min.Y + inset.Max.Y) * scale)
	groove.ZIndex = 2
	groove.Parent = frame
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.ZIndex = 2
	fill.Parent = groove
	local gradient = Instance.new("UIGradient") -- claro em cima, escuro embaixo
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(225, 225, 225)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 120, 120)),
	})
	gradient.Parent = fill
	local shine = Instance.new("ImageLabel")
	shine.Name = "Shine"
	shine.BackgroundTransparency = 1
	shine.Size = UDim2.fromScale(1, 1)
	shine.Image = UiTheme.images.barShine
	shine.ScaleType = Enum.ScaleType.Stretch
	shine.ImageTransparency = 0.55
	shine.ZIndex = 3
	shine.Parent = fill
	local label = UiKit.text(frame, "", UDim2.fromScale(1, 1), UDim2.new(), math.floor(height * 0.5))
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.1
	label.ZIndex = 4
	return fill, label
end

-- Barra de vida, stamina ou mana
function UiKit.bar(parent: Instance, size: Vector2, position: UDim2, color: Color3): Bar
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	frame.Position = position
	frame.Parent = parent
	local fill, label = kitBar(frame, size.Y, color)
	return { frame = frame, fill = fill, label = label }
end

-- Barra do chefe: a mesma moldura, mais alta; a largura pode mudar depois
function UiKit.bossBar(parent: Instance, height: number, position: UDim2): Bar
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.Position = position
	frame.Parent = parent
	local fill, label = kitBar(frame, height, UiTheme.colors.health)
	label.TextSize = math.floor(height * 0.34)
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
	art.Image = UiTheme.images.slotSmall
	art.Parent = frame
	local icon = UiKit.icon(frame, iconName, size, UDim2.fromScale(0.5, 0.5))
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.6, 0.6) -- o miolo do 09_slot_hotbar tem ~62% do compartimento
	icon.ZIndex = 2
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.3
	overlay.BorderSizePixel = 0
	overlay.AnchorPoint = Vector2.new(0.5, 1)
	overlay.Position = UDim2.fromScale(0.5, 0.8)
	overlay.Size = UDim2.fromScale(0.64, 0)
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
	view.overlay.Size = UDim2.fromScale(0.64, 0.6 * math.clamp(share, 0, 1))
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
	button.SliceCenter = KIT.button.center
	button.SliceScale = size.Y / KIT.button.size.Y
	button.Parent = parent
	local cap = math.floor(KIT.button.capWidth * size.Y / KIT.button.size.Y) -- a ponta com a gema
	local icon = UiKit.icon(button, iconName, math.floor(size.Y * 0.66), UDim2.new(0, cap, 0.5, 0))
	icon.AnchorPoint = Vector2.new(0, 0.5)
	local left = cap + math.floor(size.Y * 0.74)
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

-- Janela aberta = botão aceso (05_botao_aceso: as pontas brilham)
function UiKit.setMenuActive(menu: MenuButton, active: boolean)
	menu.button.Image = if active then UiTheme.images.buttonActive else UiTheme.images.button
	menu.button.SliceCenter = if active then KIT.buttonActive.center else KIT.button.center
end

-- ------------------------------------------------------------------ itens e botões

-- Compartimento de item (equipamento e mochila): moldura, ícone, borda na cor da raridade, "+N", gema e quantidade
-- `plain` = célula da grade da mochila (13_celula_mochila: encostadas, as bordas douradas viram as divisórias)
function UiKit.itemSlot(
	parent: Instance,
	name: string,
	size: number,
	position: UDim2,
	iconName: string?,
	plain: boolean?
): ItemSlot
	local button = Instance.new("ImageButton")
	button.Name = name
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.Size = UDim2.fromOffset(size, size)
	button.Position = position
	-- equipamento e detalhes no 03_compartimento; mochila sem moldura (a célula de ferro)
	local big = size >= 70
	button.Image = if plain
		then UiTheme.images.gridCell
		elseif big then UiTheme.images.slot
		else UiTheme.images.slotSmall
	button.Parent = parent
	local iconScale = if plain then 0.72 else 0.6 -- o miolo do compartimento tem ~67% (losangos em cima e embaixo)
	local border = Instance.new("ImageLabel") -- brilho de raridade atrás do ícone (LEIA-ME dos ícones)
	border.Name = "Border"
	border.BackgroundTransparency = 1
	border.AnchorPoint = Vector2.new(0.5, 0.5)
	border.Position = UDim2.fromScale(0.5, 0.5)
	border.Size = UDim2.fromScale(0.9, 0.9)
	border.Image = UiTheme.images.glow
	border.ImageTransparency = 0.25
	border.Visible = false
	border.Parent = button
	local icon = UiKit.icon(button, iconName or "", size, UDim2.fromScale(0.5, 0.5))
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Size = UDim2.fromScale(iconScale, iconScale)
	icon.Visible = iconName ~= nil
	icon.ZIndex = 2
	local badge =
		UiKit.text(button, "", UDim2.fromScale(0.86, 0.3), UDim2.fromScale(0.04, 0.07), math.floor(size * 0.25))
	badge.TextXAlignment = Enum.TextXAlignment.Right
	badge.TextColor3 = UiTheme.colors.enhance
	badge.TextStrokeTransparency = 0
	badge.ZIndex = 3
	local count =
		UiKit.text(button, "", UDim2.fromScale(0.86, 0.28), UDim2.fromScale(0.04, 0.66), math.floor(size * 0.24))
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextStrokeTransparency = 0
	count.ZIndex = 3
	local gem = UiKit.icon(button, "Gema", size, UDim2.fromScale(0.1, 0.9))
	gem.Name = "Gem"
	gem.AnchorPoint = Vector2.new(0, 1)
	gem.Size = UDim2.fromScale(0.32, 0.32)
	gem.Visible = false
	gem.ZIndex = 3
	local gemLevel = UiKit.text(gem, "", UDim2.fromScale(1, 0.9), UDim2.new(), math.floor(size * 0.2))
	gemLevel.TextXAlignment = Enum.TextXAlignment.Center
	gemLevel.TextStrokeTransparency = 0
	gemLevel.ZIndex = 4
	return {
		button = button,
		border = border,
		iconScale = iconScale,
		plain = plain == true,
		icon = icon,
		badge = badge,
		count = count,
		gem = gem,
		gemLevel = gemLevel,
	}
end

-- Borda do compartimento (nil = sem borda) e a moldura dourada de quem está escolhido
function UiKit.setItemBorder(slot: ItemSlot, color: Color3?, selected: boolean)
	slot.border.Visible = color ~= nil or selected
	slot.border.ImageColor3 = if selected then UiTheme.colors.gold else color or Color3.new(1, 1, 1)
	-- célula da mochila: a escolhida fica só com o brilho dourado (a imagem já é dourada; tingir só escurece)
	if not slot.plain then
		slot.button.ImageColor3 = if selected then Color3.fromRGB(255, 222, 160) else Color3.new(1, 1, 1)
	end
end

-- Piscada dourada (a peça do compartimento mudou)
function UiKit.flashItem(slot: ItemSlot)
	slot.border.Visible = true
	slot.border.ImageColor3 = Color3.new(1, 1, 1)
	slot.icon.Size = UDim2.fromScale(slot.iconScale * 1.3, slot.iconScale * 1.3)
	TweenService:Create(slot.icon, FLASH, { Size = UDim2.fromScale(slot.iconScale, slot.iconScale) }):Play()
end

local BUTTON_STYLES: { [string]: { image: Color3, text: Color3 } } = {
	normal = { image = Color3.new(1, 1, 1), text = UiTheme.colors.title },
	primary = { image = Color3.fromRGB(150, 235, 150), text = Color3.fromRGB(176, 236, 160) },
	danger = { image = Color3.fromRGB(255, 130, 120), text = Color3.fromRGB(255, 150, 138) },
	gold = { image = Color3.fromRGB(255, 226, 150), text = UiTheme.colors.gold },
	disabled = { image = Color3.fromRGB(120, 116, 116), text = UiTheme.colors.dim },
}

-- Botão de ação com texto no meio (pontas em seta, como os do menu)
function UiKit.button(parent: Instance, name: string, text: string, size: Vector2, position: UDim2): Button
	local button = Instance.new("ImageButton")
	button.Name = name
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromOffset(size.X, size.Y)
	button.Position = position
	button.Image = UiTheme.images.button
	button.ScaleType = Enum.ScaleType.Slice
	button.SliceCenter = KIT.button.center
	button.SliceScale = size.Y / KIT.button.size.Y
	button.Parent = parent
	local cap = math.floor(KIT.button.capWidth * size.Y / KIT.button.size.Y * 0.8)
	local label =
		UiKit.text(button, text, UDim2.new(1, -2 * cap, 1, 0), UDim2.fromOffset(cap, 0), math.floor(size.Y * 0.48))
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextColor3 = UiTheme.colors.title
	return { button = button, label = label }
end

function UiKit.styleButton(button: Button, style: string)
	local look = BUTTON_STYLES[style] or BUTTON_STYLES.normal
	button.button.ImageColor3 = look.image
	button.label.TextColor3 = look.text
end

-- Linha divisória fina (bronze)
function UiKit.divider(parent: Instance, size: UDim2, position: UDim2): Frame
	local line = Instance.new("Frame")
	line.Name = "Divider"
	line.BackgroundColor3 = UiTheme.colors.bronze
	line.BackgroundTransparency = 0.5
	line.BorderSizePixel = 0
	line.Size = size
	line.Position = position
	line.Parent = parent
	return line
end

-- Divisor do kit (11_divisor + a gema do meio, 11b), deitado ou em pé (girado 90°). `center` = o meio dele.
function UiKit.ornateDivider(parent: Instance, length: number, center: UDim2, vertical: boolean): Frame
	local scale = 0.45
	local holder = Instance.new("Frame")
	holder.Name = "OrnateDivider"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = center
	holder.Size = UDim2.fromOffset(length, KIT.divider.size.Y * scale)
	holder.Rotation = if vertical then 90 else 0
	holder.Parent = parent
	slice(holder, UiTheme.images.divider, KIT.divider.center, scale)
	local gem = Instance.new("ImageLabel")
	gem.Name = "Gem"
	gem.BackgroundTransparency = 1
	gem.AnchorPoint = Vector2.new(0.5, 0.5)
	gem.Position = UDim2.fromScale(0.5, 0.5)
	gem.Size = UDim2.fromOffset(KIT.dividerGem.X * scale, KIT.dividerGem.Y * scale)
	gem.Image = UiTheme.images.dividerGem
	gem.ZIndex = 2
	gem.Parent = holder
	return holder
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

-- ------------------------------------------------------------------ peles para telas montadas à mão
-- Loja, Forja e conversas foram montadas com Frames e TextButtons próprios. Estas funções trocam só o VISUAL de um
-- elemento que já existe (o tamanho, a posição e a lógica ficam): fundo transparente, sem cantos arredondados, arte do
-- kit por trás. Os filhos com ZIndex 0 ficam atrás do conteúdo (ZIndex 1).

local function dropRounding(gui: Instance, strokes: boolean)
	for _, child in gui:GetChildren() do
		if child:IsA("UICorner") or (strokes and child:IsA("UIStroke")) then
			child:Destroy()
		end
	end
end

local function sizeY(gui: GuiObject, fallback: number): number
	return if gui.Size.Y.Scale == 0 and gui.Size.Y.Offset > 0 then gui.Size.Y.Offset else fallback
end

-- Painel grande: a moldura dourada e a pedra ficam POR FORA do frame (o conteúdo continua onde estava)
function UiKit.skinPanel(frame: GuiObject, scale: number?)
	local s = scale or 0.5
	dropRounding(frame, true)
	frame.BackgroundTransparency = 1
	local inset = KIT.window.inset
	local holder = Instance.new("Frame")
	holder.Name = "Skin"
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(-inset.Min.X * s, -inset.Min.Y * s)
	holder.Size = UDim2.new(1, (inset.Min.X + inset.Max.X) * s, 1, (inset.Min.Y + inset.Max.Y) * s)
	holder.ZIndex = 0
	holder.Parent = frame
	stoneBack(holder, s).ZIndex = 0
	slice(holder, UiTheme.images.window, KIT.window.center, s).ZIndex = 0
end

-- Quadro por dentro do frame (linhas de lista, seções): a moldura do painel em escala pequena, com a pedra
-- (`scale` fixa a espessura: seção alta com texto colado no topo e no rodapé pede moldura fina)
function UiKit.skinPlate(frame: GuiObject, scale: number?)
	dropRounding(frame, true)
	frame.BackgroundTransparency = 1
	local s = scale or math.clamp(sizeY(frame, 60) / 480, 0.1, 0.24) -- fina: o texto das linhas vai até a borda
	stoneBack(frame, s).ZIndex = 0
	slice(frame, UiTheme.images.window, KIT.window.center, s).ZIndex = 0
end

-- Botão do kit num TextButton. A cor de fundo que a lógica escolhe (comprar, bloqueado, perigo, aba ativa) vira o tom
-- da arte e do texto: cinza = apagado; com cor = a arte puxa para aquela cor.
function UiKit.skinButton(button: TextButton)
	dropRounding(button, true)
	local height = sizeY(button, 40)
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromScale(1, 1)
	art.Image = UiTheme.images.button
	art.ScaleType = Enum.ScaleType.Slice
	art.SliceCenter = KIT.button.center
	art.SliceScale = height / KIT.button.size.Y
	art.ZIndex = 0
	art.Parent = button
	local cap = math.floor(KIT.button.capWidth * height / KIT.button.size.Y * 0.75)
	local label = UiKit.text(button, button.Text, UDim2.new(1, -2 * cap, 1, 0), UDim2.fromOffset(cap, 0), 0)
	label.Name = "Label"
	label.TextXAlignment = button.TextXAlignment
	-- encolhe em vez de vazar ("Confirmar?", "Resetar (1.000)"). Medido: TextWrapped = false depois do TextScaled
	-- desliga o TextScaled (a letra caía para 1).
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = math.floor(button.TextSize * 1.15 + 0.5)
	limit.MinTextSize = 8
	limit.Parent = label
	label.TextSize = limit.MaxTextSize
	label.TextScaled = true
	button.BackgroundTransparency = 1
	button.TextTransparency = 1
	button.AutoButtonColor = false
	button:GetPropertyChangedSignal("Text"):Connect(function()
		label.Text = button.Text
	end)
	local function paint()
		local hue, saturation, _ = button.BackgroundColor3:ToHSV()
		if saturation < 0.25 then
			art.ImageColor3 = Color3.fromRGB(140, 134, 134)
			label.TextColor3 = UiTheme.colors.dim
		else
			art.ImageColor3 = Color3.fromHSV(hue, saturation * 0.5, 1)
			label.TextColor3 = Color3.fromHSV(hue, math.min(saturation * 0.45, 0.5), 1)
		end
	end
	button:GetPropertyChangedSignal("BackgroundColor3"):Connect(paint)
	paint()
end

-- Botão de fechar ("X") vira o 10_botao_fechar
function UiKit.skinClose(button: TextButton)
	dropRounding(button, true)
	button.BackgroundTransparency = 1
	button.TextTransparency = 1
	button.AutoButtonColor = false
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.5)
	art.Size = UDim2.fromScale(1.4, 1.4)
	art.Image = UiTheme.images.close
	art.ScaleType = Enum.ScaleType.Fit
	art.Parent = button
end

-- Célula de grade (peças e gemas da Forja): a mesma célula da mochila por trás; a borda (UIStroke) da raridade fica
function UiKit.skinCell(cell: GuiObject)
	dropRounding(cell, false)
	cell.BackgroundTransparency = 1
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromScale(1, 1)
	art.Image = UiTheme.images.gridCell
	art.ZIndex = 0
	art.Parent = cell
end

return UiKit
