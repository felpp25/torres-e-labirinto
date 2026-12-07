--!strict
-- Tema da interface (docs/# Ascending Labyrinths RPG — HUD.md; desde 30/11 "Modern Dark Fantasy": metal negro e ouro vivo): cores, letra e imagens num
-- lugar só. As imagens são renderizadas no Blender (scripts/blender/hud.py; enchimentos e fundo em scripts/hud-*.py),
-- sobem como Decal e aqui entra o id da IMAGEM (InsertService:LoadAsset(decal) -> Decal.Texture). Duas letras (designer,
-- 30/11): a gótica dos nomes dos lugares (Shared/PlaceLabel) com acabamento de metal nos títulos, itens, missões, chefes e
-- NPCs (UiKit.title), e a FONT daqui no resto (descrições, objetivos, números).

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlaceLabel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlaceLabel"))

local FONT = Enum.Font.Garamond

local family = Font.fromEnum(FONT).Family

-- Ícones do atlas (1024 × 1024, células de 128), na ordem de lobby1-claude-code/hud/Icones.json
local ICON_NAMES: { string } = {
	"Vida",
	"Stamina",
	"Mana",
	"Gold",
	"Personagem",
	"Missoes",
	"Aviso",
	"Objetivo",
	"Feito",
	"Vidas",
	"Esquiva",
	"Palma",
	"Foco",
	"Chute",
	"Rajada",
	"PocaoVida",
	"PocaoMana",
	"PocaoStamina",
	"Ataque",
	"Arma",
	"Capacete",
	"Armadura",
	"Calcas",
	"Botas",
	"Pulseira",
	"Colar",
	"Gema",
	"Removedor",
	"Dano",
	"Defesa",
	"Critico",
}
local ICONS: { [string]: Vector2 } = {}
for index, name in ICON_NAMES do
	ICONS[name] = Vector2.new((index - 1) % 8 * 128, math.floor((index - 1) / 8) * 128)
end

return table.freeze({
	fontEnum = FONT,
	font = Font.new(family, Enum.FontWeight.Bold),
	fontTitle = PlaceLabel.TITLE_FACE,
	iconCell = 128,
	icons = table.freeze(ICONS),
	-- Kit "Dark Metal Minimalist" (escolha do designer, 05/12): recortado da folha em lobby1-claude-code/ideias de
	-- Interface por scripts/hud-dark-metal.py (-> lobby1-claude-code/hud/kit-dark-metal). Os ícones vêm do kit-icones-hud
	-- (atlas do scripts/hud-kit.py); a célula da mochila, o brilho e o reflexo das barras são do kit dourado anterior; o
	-- pedestal e a plaquinha da tecla, do scripts/blender/hud.py.
	images = table.freeze({
		icons = "rbxassetid://140580104853257",
		window = "rbxassetid://134057839616150", -- 01_moldura_painel (vazada, sem os losangos do meio)
		windowTop = "rbxassetid://123774538000991", -- 01b..01e: os losangos do meio de cada lado
		windowBottom = "rbxassetid://135079231138622",
		windowLeft = "rbxassetid://104862255598022",
		windowRight = "rbxassetid://85300995855794",
		titleTab = "rbxassetid://80110541550806", -- 02_aba_titulo
		slot = "rbxassetid://101119410450525", -- 03_compartimento (equipamento, detalhes e barra de ações)
		slotSmall = "rbxassetid://101119410450525",
		button = "rbxassetid://123732993016951", -- 04_botao (também é a moldura das barras)
		buttonActive = "rbxassetid://106865669101417", -- 05_botao_aceso (pontas brilhando)
		bar = "rbxassetid://123732993016951",
		medallion = "rbxassetid://74510951610655", -- 07_circulo_nivel
		circle = "rbxassetid://84141706457373", -- 08_circulo_avatar (anel atrás do avatar)
		close = "rbxassetid://93386183162138", -- 10_fechar
		divider = "rbxassetid://90720820032900", -- 11_divisor
		dividerGem = "rbxassetid://70572036556309", -- 11b_divisor_gema
		background = "rbxassetid://79364547157459", -- 12_fundo_pedra (o miolo da moldura da folha)
		gridCell = "rbxassetid://139717773340087", -- 13_celula_mochila (ferro escuro; kit-hud-dourado)
		glow = "rbxassetid://80518924452066", -- 20_brilho_radial (branco: tinge)
		barShine = "rbxassetid://75292462733787", -- 22_reflexo_barra (branco)
		key = "rbxassetid://119321117697589",
		pedestal = "rbxassetid://102511607109119",
	}),
	-- Ícone de cada tipo de peça (painel Personagem e Forja)
	slotIcons = table.freeze({
		Weapon = "Arma",
		Helmet = "Capacete",
		Armor = "Armadura",
		Pants = "Calcas",
		Boots = "Botas",
		Bracelet = "Pulseira",
		Necklace = "Colar",
	}),
	-- Medidas das peças do kit, em px da imagem (scripts/hud-dark-metal.py imprime os tamanhos)
	kit = table.freeze({
		window = {
			size = Vector2.new(546, 554),
			center = Rect.new(112, 112, 434, 442),
			inset = Rect.new(60, 60, 60, 60),
		},
		titleTab = { size = Vector2.new(520, 78), center = Rect.new(64, 30, 456, 48), textLeft = 62 },
		button = { size = Vector2.new(377, 76), center = Rect.new(56, 36, 321, 40), capWidth = 56 },
		buttonActive = { size = Vector2.new(377, 75), center = Rect.new(56, 36, 321, 39) },
		bar = { size = Vector2.new(377, 76), center = Rect.new(56, 36, 321, 40), inset = Rect.new(52, 19, 52, 20) },
		divider = { size = Vector2.new(530, 76), center = Rect.new(64, 36, 466, 40) },
		dividerGem = Vector2.new(70, 76),
		ornamentTop = Vector2.new(120, 80), -- topo e base
		ornamentSide = Vector2.new(80, 110), -- esquerda e direita
		medallion = Vector2.new(176, 180),
	}),
	colors = table.freeze({
		panel = Color3.fromRGB(24, 23, 25), -- preto metálico
		lead = Color3.fromRGB(52, 50, 54), -- cinza-chumbo (linhas e divisórias)
		bronze = Color3.fromRGB(128, 122, 124), -- aço (linhas e divisórias)
		title = Color3.fromRGB(216, 204, 188), -- rótulos (aço claro, puxando para o cobre do kit)
		text = Color3.fromRGB(236, 230, 220),
		dim = Color3.fromRGB(160, 152, 142),
		outline = Color3.fromRGB(10, 8, 8),
		gold = Color3.fromRGB(255, 196, 64),
		metal = Color3.fromRGB(230, 200, 156), -- títulos em champanhe (o cobre dos brilhos do kit Dark Metal)
		hover = Color3.fromRGB(255, 226, 180),
		barBack = Color3.fromRGB(34, 31, 33),
		health = Color3.fromRGB(176, 34, 34),
		stamina = Color3.fromRGB(206, 152, 44),
		mana = Color3.fromRGB(48, 92, 190),
		xp = Color3.fromRGB(224, 158, 46), -- EXP em ouro (referência de 30/11)
		enhance = Color3.fromRGB(255, 176, 92), -- "+5" da peça fortalecida
		bonus = Color3.fromRGB(140, 214, 130), -- pontos do equipamento
		magic = Color3.fromRGB(150, 140, 170), -- brilho frio atrás do avatar
		danger = Color3.fromRGB(232, 84, 76),
		buff = Color3.fromRGB(160, 196, 240),
		resonance = Color3.fromRGB(200, 160, 255),
		resonanceNone = Color3.fromRGB(170, 164, 176),
		unavailable = Color3.fromRGB(120, 84, 84), -- ícone sem recurso para usar
		empty = Color3.fromRGB(96, 92, 92), -- ícone sem nenhuma unidade
	}),
})
