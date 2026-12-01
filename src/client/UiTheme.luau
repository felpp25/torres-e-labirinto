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
	-- Kit dourado do designer (lobby1-claude-code/hud/kit-hud-dourado e kit-icones-hud, 30/11; medidas no LEIA-ME de
	-- cada pasta). Os ícones viram um atlas só em scripts/hud-kit.py. Círculo, pedestal e plaquinha da tecla são nossos
	-- (scripts/blender/hud.py).
	images = table.freeze({
		icons = "rbxassetid://140580104853257",
		window = "rbxassetid://82568387262242", -- 01_moldura_painel (miolo vazado)
		windowTop = "rbxassetid://74818299287577", -- 01b_ornamento_topo
		windowBottom = "rbxassetid://86952155930062", -- 01c_ornamento_base
		titleTab = "rbxassetid://140393332401575", -- 02_aba_titulo
		slot = "rbxassetid://126123741419943", -- 03_slot_inventario (equipamento)
		button = "rbxassetid://111740718956083", -- 04_botao_menu (também é a placa baixa)
		buttonActive = "rbxassetid://82583224858732", -- 05_botao_menu_selecionado
		bar = "rbxassetid://110579106775565", -- 06_barra_moldura (o enchimento vai POR CIMA)
		medallion = "rbxassetid://139546959943929", -- 07_losango_nivel
		slotSmall = "rbxassetid://117625883684616", -- 09_slot_hotbar (barra de ações e mochila)
		close = "rbxassetid://96166120049373", -- 10_botao_fechar
		divider = "rbxassetid://76756486049555", -- 11_divisor
		dividerGem = "rbxassetid://128709263947791", -- 11b_divisor_gema
		background = "rbxassetid://71690562141261", -- 12_textura_pedra
		glow = "rbxassetid://80518924452066", -- 20_brilho_radial (branco: tinge)
		barShine = "rbxassetid://75292462733787", -- 22_reflexo_barra (branco)
		gridCell = "rbxassetid://139717773340087", -- 13_celula_mochila (ferro escuro; a dourada é 132059352884080)
		key = "rbxassetid://119321117697589",
		circle = "rbxassetid://78875036556350",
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
	-- Medidas das peças do kit, em px da imagem original (LEIA-ME do kit-hud-dourado)
	kit = table.freeze({
		window = {
			size = Vector2.new(500, 631),
			center = Rect.new(135, 160, 365, 471),
			inset = Rect.new(47, 75, 47, 62),
		},
		titleTab = { size = Vector2.new(452, 165), center = Rect.new(165, 55, 395, 110), textLeft = 174 },
		button = { size = Vector2.new(432, 124), center = Rect.new(85, 45, 347, 79), capWidth = 85 },
		buttonActive = { size = Vector2.new(432, 123), center = Rect.new(85, 45, 347, 78) },
		bar = { size = Vector2.new(741, 108), center = Rect.new(80, 40, 661, 68), inset = Rect.new(53, 26, 61, 29) },
		divider = { size = Vector2.new(261, 68), center = Rect.new(62, 26, 199, 42) },
		dividerGem = Vector2.new(92, 68),
		ornament = Vector2.new(240, 100),
		medallion = Vector2.new(310, 349),
	}),
	colors = table.freeze({
		panel = Color3.fromRGB(24, 23, 25), -- preto metálico
		lead = Color3.fromRGB(52, 50, 54), -- cinza-chumbo (linhas e divisórias)
		bronze = Color3.fromRGB(176, 124, 46), -- friso de ouro velho (linhas e divisórias)
		title = Color3.fromRGB(240, 210, 150), -- ouro claro dos rótulos
		text = Color3.fromRGB(236, 230, 220),
		dim = Color3.fromRGB(160, 152, 142),
		outline = Color3.fromRGB(10, 8, 8),
		gold = Color3.fromRGB(255, 196, 64),
		metal = Color3.fromRGB(255, 206, 110), -- ouro vivo dos títulos (o degradê do UiKit.title escurece)
		hover = Color3.fromRGB(255, 226, 180),
		barBack = Color3.fromRGB(34, 31, 33),
		health = Color3.fromRGB(176, 34, 34),
		stamina = Color3.fromRGB(206, 152, 44),
		mana = Color3.fromRGB(48, 92, 190),
		xp = Color3.fromRGB(224, 158, 46), -- EXP em ouro (referência de 30/11)
		enhance = Color3.fromRGB(255, 176, 92), -- "+5" da peça fortalecida
		bonus = Color3.fromRGB(140, 214, 130), -- pontos do equipamento
		magic = Color3.fromRGB(255, 146, 40), -- energia dourada do círculo mágico
		danger = Color3.fromRGB(232, 84, 76),
		buff = Color3.fromRGB(160, 196, 240),
		resonance = Color3.fromRGB(200, 160, 255),
		resonanceNone = Color3.fromRGB(170, 164, 176),
		unavailable = Color3.fromRGB(120, 84, 84), -- ícone sem recurso para usar
		empty = Color3.fromRGB(96, 92, 92), -- ícone sem nenhuma unidade
	}),
})
