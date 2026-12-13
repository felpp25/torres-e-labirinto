--!strict
-- Tema da interface: cores, letras e imagens num lugar só. Direção "Cartoon Fantasy RPG" (ART BIBLE de 07/12, em
-- lobby1-claude-code/art-direction; escolha do designer: pergaminho com rosa, azul e menta pastel). As peças são
-- desenhadas por código em scripts/hud-cartoon.py (-> lobby1-claude-code/hud/kit-cartoon) e sobem como Decal; aqui entra
-- o id da IMAGEM (InsertService:LoadAsset(decal) -> Decal.Texture). As coloridas vêm em tons de cinza e são TINGIDAS
-- pelo ImageColor3 (o Roblox multiplica: o contorno continua escuro com qualquer cor).
-- Duas letras nativas do Roblox: Luckiest Guy nos títulos (UiKit.title, sempre em maiúsculas) e Fredoka One no resto.

local FONT = Enum.Font.FredokaOne

-- Ícones do atlas (1024 × 1024, células de 128), na ordem de scripts/hud-icones.py: modelados no Blender
-- (scripts/blender/icones.py, cel shading facetado) e com o contorno escuro do kit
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
	-- classes (13/12): habilidades do Guerreiro, do Mago e do Arqueiro e as armas (ícone da peça pela forma)
	"Laminas",
	"Bastiao",
	"Investida",
	"Juizo",
	"Feixe",
	"Correntes",
	"Protecao",
	"Explosao",
	"Perfurante",
	"Chuva",
	"Veloz",
	"Icaro",
	"Espada",
	"EspadaLonga",
	"Orbe",
	"Cajado",
	"Arco",
	"Besta",
	-- silhuetas brancas das peças (compartimento vazio; o jogo tinge)
	"ArmaVazio",
	"CapaceteVazio",
	"ArmaduraVazio",
	"CalcasVazio",
	"BotasVazio",
	"PulseiraVazio",
	"ColarVazio",
}
local ICONS: { [string]: Vector2 } = {}
for index, name in ICON_NAMES do
	ICONS[name] = Vector2.new((index - 1) % 8 * 128, math.floor((index - 1) / 8) * 128)
end

-- Ícone de cada tipo de peça (painel Personagem e Forja)
local SLOT_ICONS: { [string]: string } = table.freeze({
	Weapon = "Arma",
	Helmet = "Capacete",
	Armor = "Armadura",
	Pants = "Calcas",
	Boots = "Botas",
	Bracelet = "Pulseira",
	Necklace = "Colar",
})

-- Ícone de uma peça: o da FORMA quando o atlas tem um (armas das classes: "Espada", "Orbe", "Arco"...), senão o do
-- tipo de peça (as Luvas e o Soco do Lutador usam o punho de "Arma").
local function gearIcon(slot: string, shape: string?): string
	if shape and ICONS[shape] then
		return shape
	end
	return SLOT_ICONS[slot]
end

local INK = Color3.fromRGB(74, 60, 58) -- tinta sobre o pergaminho

return table.freeze({
	fontEnum = FONT,
	font = Font.fromEnum(FONT),
	fontTitle = Font.fromEnum(Enum.Font.LuckiestGuy),
	-- A Fredoka One é mais larga que a Garamond de antes: os tamanhos das telas, medidos com a Garamond, encolhem
	-- por este fator no UiKit.text (as telas montadas à mão, medidas com a Gotham, usam `legacyTextScale`).
	textScale = 0.86,
	legacyTextScale = 0.94,
	iconCell = 128,
	icons = table.freeze(ICONS),
	images = table.freeze({
		icons = "rbxassetid://107516314975345", -- atlas do kit-icones-cartoon (Image; 13/12: com as classes)
		glow = "rbxassetid://80518924452066", -- brilho radial branco (tinge)
		paper = "rbxassetid://132864355040957", -- 01_papel: janelas e quadros (marfim, sem tingir)
		recess = "rbxassetid://82415701370521", -- 02_afundado: área afundada no pergaminho
		block = "rbxassetid://131614699232988", -- 03_bloco: botões, compartimentos, fichas, abas (tingir)
		blockFlat = "rbxassetid://128652437856702", -- 04_bloco_liso: cartões (tingir)
		ribbon = "rbxassetid://133055532295447", -- 05_faixa: faixa de título com pontas dobradas (tingir)
		circle = "rbxassetid://74580858501617", -- 06_circulo: nível, fechar, avisos, anel do avatar (tingir)
		barTrack = "rbxassetid://82806885840348", -- 07_barra_fundo
		barFill = "rbxassetid://83122531556175", -- 08_barra_cheia (tingir)
	}),
	-- Bilhetes do Quadro de Avisos: cartões claros, um tom por bilhete (azul, rosa, menta, amarelo)
	noteColors = table.freeze({
		Color3.fromRGB(232, 245, 255),
		Color3.fromRGB(255, 228, 238),
		Color3.fromRGB(222, 248, 234),
		Color3.fromRGB(255, 244, 212),
	}),
	slotIcons = SLOT_ICONS,
	gearIcon = gearIcon,
	-- Medidas das peças em px da imagem (scripts/hud-cartoon.py imprime e grava em kit-cartoon/medidas.json).
	-- Desenhadas no dobro: SliceScale 0,5 = o tamanho da prévia aprovada.
	kit = table.freeze({
		paper = { size = Vector2.new(192, 192), center = Rect.new(60, 60, 132, 116), outline = 10 },
		recess = { size = Vector2.new(192, 192), center = Rect.new(56, 56, 136, 132) },
		block = { size = Vector2.new(160, 160), center = Rect.new(52, 52, 108, 100) },
		ribbon = { size = Vector2.new(528, 138), center = Rect.new(200, 40, 328, 92), band = 112, tail = 84 },
		barTrack = { size = Vector2.new(256, 64), center = Rect.new(34, 30, 222, 34), outline = 8 },
		barFill = { size = Vector2.new(256, 48), center = Rect.new(26, 22, 230, 26) },
	}),
	colors = table.freeze({
		-- texto
		ink = INK,
		text = INK, -- texto comum (sobre o pergaminho)
		dim = Color3.fromRGB(150, 126, 104), -- texto secundário
		quote = Color3.fromRGB(104, 70, 170), -- frase em destaque sobre o pergaminho (tinta roxa, sem contorno)
		title = INK, -- rótulos
		light = Color3.fromRGB(255, 255, 255), -- texto sobre peça colorida ou sobre o mundo (com contorno)
		metal = Color3.fromRGB(255, 255, 255), -- títulos (branco com contorno grosso)
		outline = Color3.fromRGB(46, 38, 44), -- contorno de tudo
		gold = Color3.fromRGB(245, 196, 81),
		hover = Color3.fromRGB(255, 255, 255),
		-- peças (tons para tingir as imagens; um pouco mais claros que a cor final, porque o corpo da arte é ~92%)
		paper = Color3.fromRGB(255, 250, 238),
		panel = Color3.fromRGB(255, 250, 238), -- fundo liso onde não há arte (bússola)
		accent = Color3.fromRGB(255, 168, 200), -- rosa pastel: faixas de título
		blue = Color3.fromRGB(190, 226, 252), -- azul pastel: fichas, abas, compartimentos da barra de ações
		card = Color3.fromRGB(232, 245, 255), -- azul bem claro: cartões
		ring = Color3.fromRGB(140, 204, 250), -- azul do anel do avatar e do minimapa
		mint = Color3.fromRGB(146, 232, 196), -- verde-menta: o que está selecionado (menu, aba)
		slotEmpty = Color3.fromRGB(226, 208, 172), -- compartimento vazio
		silhouette = Color3.fromRGB(176, 152, 114), -- ícone apagado do compartimento vazio
		tan = Color3.fromRGB(240, 226, 196), -- fichas neutras (Gold, contador da mochila, poções)
		lead = Color3.fromRGB(214, 196, 160), -- linhas e divisórias
		bronze = Color3.fromRGB(196, 172, 132), -- barras de rolagem
		-- fundo dos botões das telas montadas à mão: o UiKit.skinButton clareia o tom (sai menta e azul pastel)
		tabActive = Color3.fromHSV(0.43, 0.67, 0.8),
		tabIdle = Color3.fromHSV(0.57, 0.45, 0.8),
		-- barras
		barBack = Color3.fromRGB(85, 72, 76),
		health = Color3.fromRGB(255, 104, 124),
		stamina = Color3.fromRGB(255, 208, 92),
		mana = Color3.fromRGB(76, 182, 255),
		xp = Color3.fromRGB(196, 168, 255),
		-- estados
		enhance = Color3.fromRGB(255, 176, 92), -- "+5" da peça fortalecida
		bonus = Color3.fromRGB(84, 200, 120), -- pontos do equipamento
		magic = Color3.fromRGB(255, 255, 255), -- brilho atrás do avatar
		danger = Color3.fromRGB(233, 92, 112),
		buff = Color3.fromRGB(160, 214, 255),
		resonance = Color3.fromRGB(200, 160, 255),
		resonanceNone = Color3.fromRGB(220, 214, 226),
		unavailable = Color3.fromRGB(150, 120, 120), -- ícone sem recurso para usar
		empty = Color3.fromRGB(150, 140, 130), -- ícone sem nenhuma unidade
	}),
})
