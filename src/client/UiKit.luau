--!strict
-- Peças prontas da interface (tema em UiTheme): textos, barras, quadros, janelas, compartimentos e botões, todas com a
-- mesma arte "Cartoon Fantasy RPG" (contorno escuro grosso, cor chapada com brilho em cima e beiço embaixo). Cada
-- ScreenGui ganha uma TELA VIRTUAL (`canvas`): tudo dentro dela usa pixels de uma tela de ~1400 × 760 e encolhe ou cresce
-- junto com a tela de verdade (celular a PC), sem cada janela refazer a conta.
-- As imagens coloridas são tingidas pelo ImageColor3 (UiTheme explica); os tons ficam em UiTheme.colors.

local TweenService: TweenService = game:GetService("TweenService")

local UiTheme = require(script.Parent:WaitForChild("UiTheme"))

local BASE_WIDTH, BASE_HEIGHT = 1400, 760
local MIN_SCALE, MAX_SCALE = 0.6, 1.25
local HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FLASH = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local OPEN = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local KIT = UiTheme.kit
local IMAGES = UiTheme.images
local COLORS = UiTheme.colors
local WHITE = Color3.new(1, 1, 1)

export type Bar = { frame: Frame, fill: GuiObject, label: TextLabel }
export type SlotView = {
	frame: Frame,
	art: ImageLabel, -- o bloco (tingir = estado)
	icon: ImageLabel,
	overlay: Frame, -- cortina da recarga (altura 0 a 1)
	timer: TextLabel,
	corner: TextLabel, -- canto inferior direito (quantidade)
	key: ImageLabel, -- plaquinha da tecla
}
export type Window = { frame: Frame, body: Frame, title: TextLabel, close: ImageButton }
export type ItemSlot = {
	button: ImageButton,
	art: ImageLabel, -- o bloco, na cor da raridade
	border: ImageLabel, -- (kit antigo: brilho atrás do ícone; fica escondido)
	selection: Frame, -- contorno branco de quem está escolhido
	iconScale: number, -- tamanho do ícone em relação ao compartimento
	plain: boolean, -- célula da grade da mochila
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

-- Cor mais clara (tons para tingir: o corpo da arte é ~92% branco)
local function lighten(color: Color3, amount: number): Color3
	return color:Lerp(WHITE, amount)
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

-- ------------------------------------------------------------------ texto

-- Maiúsculas com os acentos do português (o string.upper do Luau só troca as letras sem acento: "POçO"). Com RichText,
-- só o texto muda: as marcas (<font color=...>) ficam como estão.
local ACCENTS: { [string]: string } = {
	["á"] = "Á",
	["à"] = "À",
	["â"] = "Â",
	["ã"] = "Ã",
	["é"] = "É",
	["ê"] = "Ê",
	["í"] = "Í",
	["ó"] = "Ó",
	["ô"] = "Ô",
	["õ"] = "Õ",
	["ú"] = "Ú",
	["ç"] = "Ç",
}
local function upperPlain(text: string): string
	local result = string.upper(text)
	for small, big in ACCENTS do
		result = string.gsub(result, small, big)
	end
	return result
end

function UiKit.upper(text: string): string
	if not string.find(text, "<", 1, true) then
		return upperPlain(text)
	end
	local parts: { string } = {}
	local position = 1
	while true do
		local open = string.find(text, "<", position, true)
		if not open then
			table.insert(parts, upperPlain(string.sub(text, position)))
			break
		end
		local close = string.find(text, ">", open, true) or #text
		table.insert(parts, upperPlain(string.sub(text, position, open - 1)))
		table.insert(parts, string.sub(text, open, close))
		position = close + 1
	end
	return table.concat(parts)
end

-- Texto escuro (tinta) fica sem contorno; texto claro ou colorido (sobre peça colorida ou sobre o mundo) ganha o contorno
-- escuro. Vale também quando a lógica troca a cor depois (ouro, raridade, perigo...).
local function isInk(color: Color3): boolean
	local luminance = 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
	if luminance < 0.36 then
		return true
	end
	for _, ink in { COLORS.ink, COLORS.dim } do
		if math.abs(color.R - ink.R) + math.abs(color.G - ink.G) + math.abs(color.B - ink.B) < 0.12 then
			return true
		end
	end
	return false
end

function UiKit.autoStroke(target: TextLabel | TextButton)
	local label: TextLabel = target :: any -- as duas classes têm as mesmas propriedades de texto
	local function update()
		if label:GetAttribute("Title") then
			return
		end
		label.TextStrokeColor3 = COLORS.outline
		label.TextStrokeTransparency = if isInk(label.TextColor3) then 1 else 0
	end
	label:GetPropertyChangedSignal("TextColor3"):Connect(update)
	update()
end

function UiKit.text(parent: Instance, text: string, size: UDim2, position: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.Text = text
	label.TextColor3 = COLORS.text
	label.TextSize = math.max(1, math.floor(textSize * UiTheme.textScale + 0.5))
	label.FontFace = UiTheme.font
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	UiKit.autoStroke(label)
	return label
end

local TITLE_SCALE = 0.92 -- a Luckiest Guy é mais larga que a Fredoka: os títulos encolhem um pouco mais

-- Letra de destaque (títulos, itens, missões, chefes, NPCs, botões): Luckiest Guy em maiúsculas, branca (ou na cor do
-- TextColor3 / RichText) com contorno escuro grosso.
function UiKit.title(label: TextLabel)
	label.FontFace = UiTheme.fontTitle
	label:SetAttribute("Title", true)
	label.TextStrokeTransparency = 1 -- o contorno é do UIStroke
	label.TextSize = math.max(1, math.floor(label.TextSize * TITLE_SCALE + 0.5))
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Outline"
	stroke.Color = COLORS.outline
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
	local function thickness()
		stroke.Thickness = math.clamp(label.TextSize * 0.085, 1.5, 3.5)
	end
	label:GetPropertyChangedSignal("TextSize"):Connect(thickness)
	thickness()
	-- título em tinta (cabeçalhos sobre o pergaminho) fica sem contorno: escuro sobre escuro embaçava a letra. Cor
	-- vinda do RichText (nome da peça na cor da raridade) conta como colorida.
	local function outline()
		local tinted = label.RichText and string.find(label.Text, "<font color", 1, true) ~= nil
		stroke.Enabled = tinted or not isInk(label.TextColor3)
	end
	label:GetPropertyChangedSignal("TextColor3"):Connect(outline)
	label:GetPropertyChangedSignal("Text"):Connect(outline)
	label:GetPropertyChangedSignal("RichText"):Connect(outline)
	outline()
	local function upper()
		local big = UiKit.upper(label.Text)
		if big ~= label.Text then
			label.Text = big
		end
	end
	label:GetPropertyChangedSignal("Text"):Connect(upper)
	upper()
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
	image.Image = IMAGES.icons
	image.ImageRectSize = Vector2.one * UiTheme.iconCell
	image.ImageRectOffset = UiTheme.icons[name] or Vector2.zero
	image.Parent = parent
	return image
end

-- ------------------------------------------------------------------ arte

-- Imagem de 9 partes que ocupa o pai inteiro (`scale` = tamanho dos cantos em relação à imagem)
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

-- Bloco colorido (botão, compartimento, ficha, aba) com os cantos do tamanho certo para a altura dele
local function blockScale(height: number): number
	return math.clamp(height / 160, 0.2, 0.5)
end

local function block(parent: Instance, height: number, color: Color3, flat: boolean?): ImageLabel
	local art = slice(parent, if flat then IMAGES.blockFlat else IMAGES.block, KIT.block.center, blockScale(height))
	art.ImageColor3 = color
	return art
end

-- Círculo colorido (nível, fechar, avisos, anel do avatar)
function UiKit.circle(parent: Instance, size: number, position: UDim2, color: Color3): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = "Circle"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromOffset(size, size)
	image.Position = position
	image.Image = IMAGES.circle
	image.ImageColor3 = color
	image.Parent = parent
	return image
end

-- Faixa de título (pontas dobradas) com o texto na banda. `band` = altura da banda; a imagem inteira é um pouco mais
-- alta (as pontas descem). A largura cresce com o texto.
function UiKit.ribbon(
	parent: Instance,
	text: string,
	band: number,
	minWidth: number,
	position: UDim2,
	color: Color3
): (ImageLabel, TextLabel)
	local scale = band / KIT.ribbon.band
	local tail = (KIT.ribbon.tail + 28) * scale
	local textSize = math.floor(band * 0.62)
	local width = math.max(minWidth, (utf8.len(text) or #text) * textSize * 0.62 + 2 * tail)
	local image = Instance.new("ImageLabel")
	image.Name = "Ribbon"
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0)
	image.Position = position
	image.Size = UDim2.fromOffset(width, KIT.ribbon.size.Y * scale)
	image.Image = IMAGES.ribbon
	image.ImageColor3 = color
	image.ScaleType = Enum.ScaleType.Slice
	image.SliceCenter = KIT.ribbon.center
	image.SliceScale = scale
	image.Parent = parent
	local label = UiKit.text(image, text, UDim2.new(1, -2 * tail, 0, band * 0.84), UDim2.fromOffset(tail, 0), 0)
	label.Name = "Heading"
	label.TextSize = textSize
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextColor3 = COLORS.light
	UiKit.title(label)
	label.TextSize = textSize
	return image, label
end

-- Área afundada no pergaminho (lado do personagem, grade da mochila)
function UiKit.recess(parent: Instance, size: UDim2, position: UDim2): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = "Recess"
	image.BackgroundTransparency = 1
	image.Size = size
	image.Position = position
	image.Image = IMAGES.recess
	image.ScaleType = Enum.ScaleType.Slice
	image.SliceCenter = KIT.recess.center
	image.SliceScale = 0.45
	image.ZIndex = 0
	image.Parent = parent
	return image
end

-- ------------------------------------------------------------------ quadros e janelas

-- Quadro de pergaminho (rastreador, nome do lugar, faixas, detalhes). Os cantos acompanham a altura.
function UiKit.plate(parent: Instance, size: UDim2, position: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = size
	frame.Position = position
	frame.Parent = parent
	local height = if size.Y.Scale == 0 then size.Y.Offset else 120
	slice(frame, IMAGES.paper, KIT.paper.center, math.clamp(height / 128, 0.26, 0.5)).ZIndex = 0
	return frame
end

-- Cartão colorido liso (azul bem claro por padrão): valores, detalhes da peça
function UiKit.card(parent: Instance, size: UDim2, position: UDim2, color: Color3?): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.BackgroundTransparency = 1
	frame.Size = size
	frame.Position = position
	frame.Parent = parent
	local height = if size.Y.Scale == 0 then size.Y.Offset else 120
	block(frame, math.min(height, 110), color or COLORS.card, true).ZIndex = 0
	return frame
end

local WINDOW_SCALE = 0.62 -- pergaminho da janela grande (contorno de ~6 px, cantos de ~30 px)
local RIBBON_BAND = 50

-- Janela grande: pergaminho, faixa rosa com o título no meio do topo (meio para fora), botão de fechar redondo no
-- canto e `body` (a área útil). Começa fechada; abrir e fechar por UiKit.showWindow.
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
		fit.Scale = math.clamp(math.min((virtual.Y - 40) / size.Y, (virtual.X - 12) / size.X), 0.5, 1)
	end
	canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
	slice(frame, IMAGES.paper, KIT.paper.center, WINDOW_SCALE).ZIndex = 1

	local ribbon, heading =
		UiKit.ribbon(frame, title, RIBBON_BAND, 300, UDim2.new(0.5, 0, 0, -RIBBON_BAND * 0.62), COLORS.accent)
	ribbon.ZIndex = 4
	heading.ZIndex = 5

	local close = Instance.new("ImageButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -16, 0, 12)
	close.Size = UDim2.fromOffset(50, 50)
	close.BackgroundTransparency = 1
	close.Image = IMAGES.circle
	close.ImageColor3 = COLORS.danger
	close.ZIndex = 5
	close.Parent = frame
	local x = UiKit.text(close, "X", UDim2.fromScale(1, 0.92), UDim2.new(), 0)
	x.TextSize = 26
	x.TextXAlignment = Enum.TextXAlignment.Center
	x.TextColor3 = COLORS.light
	x.ZIndex = 6
	UiKit.title(x)
	x.TextSize = 26

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(30, 44) -- margem para o contorno e a faixa do título
	body.Size = UDim2.new(1, -60, 1, -80)
	body.ZIndex = 2
	body.Parent = frame
	return { frame = frame, body = body, title = heading, close = close }
end

-- Mostra um painel centralizado (AnchorPoint 0,5) subindo um pouco até o lugar
function UiKit.popIn(frame: GuiObject)
	frame.Visible = true
	frame.Position = UDim2.new(0.5, 0, 0.5, 14)
	TweenService:Create(frame, OPEN, { Position = UDim2.fromScale(0.5, 0.5) }):Play()
end

-- Abre ou fecha uma janela com um leve crescer
function UiKit.showWindow(window: Window, open: boolean)
	local frame = window.frame
	if open and not frame.Visible then
		UiKit.popIn(frame)
	elseif not open then
		frame.Visible = false
	end
end

-- ------------------------------------------------------------------ barras

-- Barra: o fundo escuro com contorno e o enchimento colorido dentro dele. `fill` muda de largura (0 a 1).
local function kitBar(frame: Frame, height: number, color: Color3): (GuiObject, TextLabel)
	local scale = height / KIT.barTrack.size.Y
	slice(frame, IMAGES.barTrack, KIT.barTrack.center, scale).ZIndex = 1
	local inset = math.max(1, KIT.barTrack.outline * scale)
	local groove = Instance.new("Frame")
	groove.Name = "Groove"
	groove.BackgroundTransparency = 1
	groove.Position = UDim2.fromOffset(inset, inset)
	groove.Size = UDim2.new(1, -2 * inset, 1, -2 * inset)
	groove.ZIndex = 2
	groove.Parent = frame
	local fill = Instance.new("ImageLabel")
	fill.Name = "Fill"
	fill.BackgroundTransparency = 1
	fill.Size = UDim2.fromScale(1, 1)
	fill.Image = IMAGES.barFill
	fill.ImageColor3 = color
	fill.ScaleType = Enum.ScaleType.Slice
	fill.SliceCenter = KIT.barFill.center
	fill.SliceScale = (height - 2 * inset) / KIT.barFill.size.Y
	fill.ZIndex = 2
	fill.Parent = groove
	local label = UiKit.text(frame, "", UDim2.fromScale(1, 1), UDim2.new(), 0)
	label.TextSize = math.floor(height * 0.52)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextColor3 = COLORS.light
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

-- Barra do chefe: a mesma, mais alta; a largura pode mudar depois
function UiKit.bossBar(parent: Instance, height: number, position: UDim2): Bar
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.Position = position
	frame.Parent = parent
	local fill, label = kitBar(frame, height, COLORS.health)
	label.TextSize = math.floor(height * 0.42)
	return { frame = frame, fill = fill, label = label }
end

-- Barra fina (EXP): a mesma arte, baixa e sem número
function UiKit.thinBar(parent: Instance, size: Vector2, position: UDim2, color: Color3): Bar
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size.X, math.max(size.Y, 10))
	frame.Position = position
	frame.Parent = parent
	local fill, label = kitBar(frame, math.max(size.Y, 10), color)
	label.Visible = false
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
	bar.fill.Visible = ratio > 0.005
	bar.label.Text = `{math.floor(current)} / {math.floor(max)}`
end

-- ------------------------------------------------------------------ compartimentos

-- Miolo do bloco (sem o contorno e o beiço), em fração do compartimento: onde ficam o ícone e a cortina da recarga
local SLOT_INNER_WIDTH, SLOT_INNER_HEIGHT, SLOT_INNER_BOTTOM = 0.88, 0.8, 0.9

-- Compartimento da barra de ações: bloco azul, ícone, cortina da recarga, quantidade e a plaquinha dourada da tecla
function UiKit.slot(parent: Instance, size: number, position: UDim2, iconName: string, key: string): SlotView
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size, size)
	frame.Position = position
	frame.Parent = parent
	local art = block(frame, size, COLORS.blue)
	local icon = UiKit.icon(frame, iconName, size, UDim2.fromScale(0.5, 0.47))
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.64, 0.64)
	icon.ZIndex = 2
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.BackgroundColor3 = COLORS.outline
	overlay.BackgroundTransparency = 0.35
	overlay.BorderSizePixel = 0
	overlay.AnchorPoint = Vector2.new(0.5, 1)
	overlay.Position = UDim2.fromScale(0.5, SLOT_INNER_BOTTOM)
	overlay.Size = UDim2.fromScale(SLOT_INNER_WIDTH, 0)
	overlay.ZIndex = 3
	overlay.Parent = frame
	corner(overlay, math.floor(size * 0.18))
	local timer = UiKit.text(frame, "", UDim2.fromScale(1, 0.94), UDim2.new(), 0)
	timer.TextSize = math.floor(size * 0.32)
	timer.TextXAlignment = Enum.TextXAlignment.Center
	timer.TextColor3 = COLORS.light
	timer.ZIndex = 4
	local count = UiKit.text(frame, "", UDim2.fromScale(0.84, 0.3), UDim2.fromScale(0.04, 0.6), 0)
	count.TextSize = math.floor(size * 0.24)
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextColor3 = COLORS.light
	count.ZIndex = 4
	local plate = Instance.new("ImageLabel")
	plate.Name = "Key"
	plate.BackgroundTransparency = 1
	plate.Image = IMAGES.block
	plate.ImageColor3 = COLORS.gold
	plate.ScaleType = Enum.ScaleType.Slice
	plate.SliceCenter = KIT.block.center
	plate.SliceScale = 0.2
	plate.Position = UDim2.fromScale(-0.09, -0.11)
	plate.Size = UDim2.fromScale(0.4, 0.37)
	plate.ZIndex = 5
	plate.Parent = frame
	local letter = UiKit.text(plate, key, UDim2.fromScale(1, 0.9), UDim2.new(), 0)
	letter.TextSize = math.floor(size * 0.24)
	letter.TextXAlignment = Enum.TextXAlignment.Center
	letter.FontFace = UiTheme.fontTitle
	letter.TextColor3 = COLORS.outline
	letter.ZIndex = 6
	return { frame = frame, art = art, icon = icon, overlay = overlay, timer = timer, corner = count, key = plate }
end

-- Recarga de um compartimento: fração que falta (0 a 1) e o texto
function UiKit.setCooldown(view: SlotView, share: number, text: string)
	view.overlay.Size = UDim2.fromScale(SLOT_INNER_WIDTH, SLOT_INNER_HEIGHT * math.clamp(share, 0, 1))
	view.overlay.Visible = share > 0.001
	view.timer.Text = text
end

-- ------------------------------------------------------------------ botão de menu

local MENU_IDLE = COLORS.paper

function UiKit.menuButton(parent: Instance, size: Vector2, position: UDim2, iconName: string, text: string): MenuButton
	local button = Instance.new("ImageButton")
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromOffset(size.X, size.Y)
	button.Position = position
	button.Image = IMAGES.block
	button.ImageColor3 = MENU_IDLE
	button.ScaleType = Enum.ScaleType.Slice
	button.SliceCenter = KIT.block.center
	button.SliceScale = blockScale(size.Y)
	button.AutoButtonColor = false
	button:SetAttribute("Base", MENU_IDLE)
	button.Parent = parent
	local icon = UiKit.icon(button, iconName, math.floor(size.Y * 0.72), UDim2.new(0, 8, 0.46, 0))
	icon.AnchorPoint = Vector2.new(0, 0.5)
	local left = math.floor(size.Y * 0.72) + 14
	-- altura de UMA linha: com o TextScaled, uma caixa alta deixava "Personagem (+6)" quebrar em duas linhas
	local lineHeight = math.floor(size.Y * 0.5)
	local label = UiKit.text(button, text, UDim2.new(1, -left - 10, 0, lineHeight), UDim2.new(0, left, 0.46, 0), 0)
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.TextSize = 22
	label.TextColor3 = COLORS.light
	UiKit.title(label)
	local constraint = Instance.new("UITextSizeConstraint") -- "Personagem (+12)" encolhe em vez de cortar
	constraint.MaxTextSize = 21
	constraint.MinTextSize = 10
	constraint.Parent = label
	label.TextScaled = true
	button.MouseEnter:Connect(function()
		local base = button:GetAttribute("Base")
		if typeof(base) == "Color3" then
			TweenService:Create(button, HOVER, { ImageColor3 = lighten(base, 0.35) }):Play()
		end
	end)
	button.MouseLeave:Connect(function()
		local base = button:GetAttribute("Base")
		if typeof(base) == "Color3" then
			TweenService:Create(button, HOVER, { ImageColor3 = base }):Play()
		end
	end)
	return { button = button, label = label, icon = icon }
end

-- Janela aberta = botão verde-menta
function UiKit.setMenuActive(menu: MenuButton, active: boolean)
	local base = if active then COLORS.mint else MENU_IDLE
	menu.button:SetAttribute("Base", base)
	menu.button.ImageColor3 = base
end

-- ------------------------------------------------------------------ itens e botões

-- Compartimento de item (equipamento e mochila): bloco na cor da raridade (vazio = bege), ícone, "+N", gema e
-- quantidade. `plain` = célula da grade da mochila (um pouco menor por dentro: as células encostam).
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
	button.Image = ""
	button.AutoButtonColor = false
	button.Parent = parent
	local gap = if plain then 2 else 0 -- células encostadas: o bloco fica 2 px para dentro
	local art = block(button, size - 2 * gap, COLORS.slotEmpty)
	art.Size = UDim2.new(1, -2 * gap, 1, -2 * gap)
	art.Position = UDim2.fromOffset(gap, gap)
	local selection = Instance.new("Frame")
	selection.Name = "Selection"
	selection.BackgroundTransparency = 1
	selection.Position = UDim2.fromOffset(gap - 2, gap - 2)
	selection.Size = UDim2.new(1, 4 - 2 * gap, 1, 4 - 2 * gap)
	selection.Visible = false
	selection.ZIndex = 4
	selection.Parent = button
	corner(selection, math.floor(size * 0.26))
	local ring = Instance.new("UIStroke")
	ring.Color = WHITE
	ring.Thickness = 3
	ring.Parent = selection
	local iconScale = if plain then 0.66 else 0.62
	local border = Instance.new("ImageLabel") -- (kit antigo) fica escondido
	border.Name = "Border"
	border.BackgroundTransparency = 1
	border.Size = UDim2.fromScale(1, 1)
	border.Image = IMAGES.glow
	border.Visible = false
	border.Parent = button
	local icon = UiKit.icon(button, iconName or "", size, UDim2.fromScale(0.5, 0.46))
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Size = UDim2.fromScale(iconScale, iconScale)
	icon.Visible = iconName ~= nil
	icon.ZIndex = 2
	local badge = UiKit.text(button, "", UDim2.fromScale(0.86, 0.3), UDim2.fromScale(0.06, 0.06), 0)
	badge.TextSize = math.floor(size * 0.24)
	badge.TextXAlignment = Enum.TextXAlignment.Right
	badge.TextColor3 = COLORS.enhance
	badge.ZIndex = 3
	local count = UiKit.text(button, "", UDim2.fromScale(0.84, 0.28), UDim2.fromScale(0.06, 0.6), 0)
	count.TextSize = math.floor(size * 0.24)
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextColor3 = COLORS.light
	count.ZIndex = 3
	local gem = UiKit.icon(button, "Gema", size, UDim2.fromScale(0.08, 0.9))
	gem.Name = "Gem"
	gem.AnchorPoint = Vector2.new(0, 1)
	gem.Size = UDim2.fromScale(0.34, 0.34)
	gem.Visible = false
	gem.ZIndex = 3
	local gemLevel = UiKit.text(gem, "", UDim2.fromScale(1, 0.9), UDim2.new(), 0)
	gemLevel.TextSize = math.floor(size * 0.2)
	gemLevel.TextXAlignment = Enum.TextXAlignment.Center
	gemLevel.TextColor3 = COLORS.light
	gemLevel.ZIndex = 4
	return {
		button = button,
		art = art,
		border = border,
		selection = selection,
		iconScale = iconScale,
		plain = plain == true,
		icon = icon,
		badge = badge,
		count = count,
		gem = gem,
		gemLevel = gemLevel,
	}
end

-- Cor do compartimento (a da raridade; nil = vazio, bege) e o contorno branco de quem está escolhido
function UiKit.setItemBorder(slot: ItemSlot, color: Color3?, selected: boolean)
	slot.art.ImageColor3 = if color then lighten(color, 0.12) else COLORS.slotEmpty
	slot.selection.Visible = selected
end

-- Piscada (a peça do compartimento mudou): o ícone cresce e volta
function UiKit.flashItem(slot: ItemSlot)
	slot.icon.Size = UDim2.fromScale(slot.iconScale * 1.3, slot.iconScale * 1.3)
	TweenService:Create(slot.icon, FLASH, { Size = UDim2.fromScale(slot.iconScale, slot.iconScale) }):Play()
end

local BUTTON_STYLES: { [string]: { image: Color3, text: Color3 } } = {
	normal = { image = COLORS.blue, text = COLORS.light },
	primary = { image = Color3.fromRGB(104, 218, 142), text = COLORS.light },
	danger = { image = Color3.fromRGB(246, 112, 132), text = COLORS.light },
	gold = { image = Color3.fromRGB(255, 208, 100), text = COLORS.light },
	disabled = { image = Color3.fromRGB(222, 212, 192), text = Color3.fromRGB(246, 242, 234) },
}

-- Botão de ação com texto no meio
function UiKit.button(parent: Instance, name: string, text: string, size: Vector2, position: UDim2): Button
	local button = Instance.new("ImageButton")
	button.Name = name
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromOffset(size.X, size.Y)
	button.Position = position
	button.Image = IMAGES.block
	button.ImageColor3 = BUTTON_STYLES.normal.image
	button.ScaleType = Enum.ScaleType.Slice
	button.SliceCenter = KIT.block.center
	button.SliceScale = blockScale(size.Y)
	button.Parent = parent
	local label = UiKit.text(button, text, UDim2.new(1, -16, 0.86, 0), UDim2.fromOffset(8, 0), 0)
	label.TextSize = math.floor(size.Y * 0.5)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextColor3 = COLORS.light
	UiKit.title(label)
	label.TextSize = math.floor(size.Y * 0.5)
	return { button = button, label = label }
end

function UiKit.styleButton(button: Button, style: string)
	local look = BUTTON_STYLES[style] or BUTTON_STYLES.normal
	button.button.ImageColor3 = look.image
	button.label.TextColor3 = look.text
	button.label.TextTransparency = if style == "disabled" then 0.15 else 0
end

-- Linha divisória fina
function UiKit.divider(parent: Instance, size: UDim2, position: UDim2): Frame
	local line = Instance.new("Frame")
	line.Name = "Divider"
	line.BackgroundColor3 = COLORS.lead
	line.BorderSizePixel = 0
	line.Size = size
	line.Position = position
	line.Parent = parent
	corner(line, 2)
	return line
end

-- Divisor entre as duas metades de uma janela, deitado ou em pé. `center` = o meio dele.
function UiKit.ornateDivider(parent: Instance, length: number, center: UDim2, vertical: boolean): Frame
	local holder = Instance.new("Frame")
	holder.Name = "OrnateDivider"
	holder.BackgroundColor3 = COLORS.lead
	holder.BorderSizePixel = 0
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = center
	holder.Size = if vertical then UDim2.fromOffset(4, length) else UDim2.fromOffset(length, 4)
	holder.Parent = parent
	corner(holder, 2)
	return holder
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

local PANEL_PAD = 12 -- o pergaminho fica esta margem para fora do frame

-- Painel grande: o pergaminho fica POR FORA do frame (o conteúdo continua onde estava)
function UiKit.skinPanel(frame: GuiObject, scale: number?)
	dropRounding(frame, true)
	frame.BackgroundTransparency = 1
	local holder = Instance.new("Frame")
	holder.Name = "Skin"
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(-PANEL_PAD, -PANEL_PAD)
	holder.Size = UDim2.new(1, 2 * PANEL_PAD, 1, 2 * PANEL_PAD)
	holder.ZIndex = 0
	holder.Parent = frame
	slice(holder, IMAGES.paper, KIT.paper.center, scale or 0.5).ZIndex = 0
end

-- Faixa rosa de título de um painel com skinPanel: no meio do topo, meio para fora do pergaminho (como na janela
-- grande). Troca a faixa anterior: o título pode mudar a cada abertura (Tábua N, nome da inscrição).
function UiKit.panelRibbon(frame: GuiObject, text: string, band: number): TextLabel
	local old = frame:FindFirstChild("Ribbon")
	if old then
		old:Destroy()
	end
	local position = UDim2.new(0.5, 0, 0, -PANEL_PAD - band * 0.45)
	local ribbon, heading = UiKit.ribbon(frame, text, band, band * 5, position, COLORS.accent)
	ribbon.ZIndex = 3
	heading.ZIndex = 4
	return heading
end

-- Cartão colorido que cresce com o conteúdo (bilhetes do Quadro de Avisos). O conteúdo vai em `content`, que tem a
-- margem: com o UIPadding no cartão, a arte também encolheria.
function UiKit.noteCard(parent: Instance, color: Color3, padding: number): (Frame, Frame)
	local card = UiKit.card(parent, UDim2.fromScale(1, 0), UDim2.new(), color)
	card.AutomaticSize = Enum.AutomaticSize.Y
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.Parent = card
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, padding)
	pad.PaddingBottom = UDim.new(0, padding + 2) -- o beiço de baixo do bloco
	pad.PaddingLeft = UDim.new(0, padding + 4)
	pad.PaddingRight = UDim.new(0, padding + 4)
	pad.Parent = content
	return card, content
end

-- Quadro por dentro do frame (linhas de lista, seções): cartão azul bem claro. (`_scale` vinha do kit antigo.)
function UiKit.skinPlate(frame: GuiObject, _scale: number?)
	dropRounding(frame, true)
	frame.BackgroundTransparency = 1
	local art = block(frame, math.min(sizeY(frame, 60), 80), COLORS.card, true)
	art.ZIndex = 0
end

-- Botão do kit num TextButton. A cor de fundo que a lógica escolhe (comprar, bloqueado, perigo, aba ativa) vira o tom
-- do bloco: cinza = apagado; com cor = o tom pastel daquela cor.
function UiKit.skinButton(button: TextButton)
	dropRounding(button, true)
	local height = sizeY(button, 40)
	local art = block(button, height, COLORS.blue)
	art.ZIndex = 0
	local label = UiKit.text(button, button.Text, UDim2.new(1, -12, 0.86, 0), UDim2.fromOffset(6, 0), 0)
	label.Name = "Label"
	label.TextXAlignment = button.TextXAlignment
	label.TextColor3 = COLORS.light
	-- encolhe em vez de vazar ("Confirmar?", "Resetar (1.000)"). Medido: TextWrapped = false depois do TextScaled
	-- desliga o TextScaled (a letra caía para 1).
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = math.floor(button.TextSize * UiTheme.legacyTextScale + 0.5)
	limit.MinTextSize = 8
	limit.Parent = label
	label.TextSize = limit.MaxTextSize
	UiKit.title(label)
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
			art.ImageColor3 = BUTTON_STYLES.disabled.image
			label.TextTransparency = 0.15
		else
			art.ImageColor3 = Color3.fromHSV(hue, saturation * 0.55, 1)
			label.TextTransparency = 0
		end
	end
	button:GetPropertyChangedSignal("BackgroundColor3"):Connect(paint)
	paint()
end

-- Botão de fechar ("X") vira o círculo vermelho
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
	art.Size = UDim2.fromScale(1.35, 1.35)
	art.Image = IMAGES.circle
	art.ImageColor3 = COLORS.danger
	art.ScaleType = Enum.ScaleType.Fit
	art.Parent = button
	local x = UiKit.text(art, "X", UDim2.fromScale(1, 0.92), UDim2.new(), 0)
	x.TextSize = math.floor(sizeY(button, 32) * 0.62)
	x.TextXAlignment = Enum.TextXAlignment.Center
	x.TextColor3 = COLORS.light
	UiKit.title(x)
	x.TextSize = math.floor(sizeY(button, 32) * 0.62)
end

-- Célula de grade (peças e gemas da Forja): bloco bege por trás; a borda (UIStroke) da raridade fica, arredondada
function UiKit.skinCell(cell: GuiObject)
	dropRounding(cell, false)
	cell.BackgroundTransparency = 1
	corner(cell, 10)
	local art = block(cell, sizeY(cell, 60), COLORS.slotEmpty)
	art.ZIndex = 0
end

-- Texto comum de uma tela montada à mão: a letra do tema, o tamanho medido com a Gotham e o contorno automático
function UiKit.skinText(target: TextLabel | TextButton, gothamSize: number)
	local label: TextLabel = target :: any
	label.FontFace = UiTheme.font
	label.TextSize = math.max(1, math.floor(gothamSize * UiTheme.legacyTextScale + 0.5))
	UiKit.autoStroke(label)
end

return UiKit
