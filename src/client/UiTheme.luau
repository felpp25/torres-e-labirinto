--!strict
-- Tema da interface (docs/# Ascending Labyrinths RPG — HUD.md: MMORPG clássico / dark fantasy): cores, letra e imagens num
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
	images = table.freeze({
		icons = "rbxassetid://84672864868663",
		window = "rbxassetid://130556606643028",
		plate = "rbxassetid://95684360138964",
		button = "rbxassetid://137812693236338",
		buttonActive = "rbxassetid://72363741345512",
		bar = "rbxassetid://76537855321302",
		barFill = "rbxassetid://94216893482919",
		boss = "rbxassetid://82575458924896",
		bossFill = "rbxassetid://88721896444355",
		medallion = "rbxassetid://89639589608034",
		slot = "rbxassetid://105079048962273",
		key = "rbxassetid://83967549406232",
		background = "rbxassetid://114215439554425",
	}),
	colors = table.freeze({
		panel = Color3.fromRGB(24, 23, 25), -- preto metálico
		lead = Color3.fromRGB(52, 50, 54), -- cinza-chumbo (linhas e divisórias)
		bronze = Color3.fromRGB(122, 92, 60),
		title = Color3.fromRGB(222, 196, 152), -- bronze claro dos títulos
		text = Color3.fromRGB(236, 230, 220),
		dim = Color3.fromRGB(160, 152, 142),
		outline = Color3.fromRGB(10, 8, 8),
		gold = Color3.fromRGB(255, 200, 92),
		metal = Color3.fromRGB(255, 218, 146), -- ouro velho dos títulos (o degradê do UiKit.title escurece)
		hover = Color3.fromRGB(255, 226, 180),
		barBack = Color3.fromRGB(34, 31, 33),
		health = Color3.fromRGB(176, 34, 34),
		stamina = Color3.fromRGB(206, 152, 44),
		mana = Color3.fromRGB(48, 92, 190),
		xp = Color3.fromRGB(128, 78, 176),
		danger = Color3.fromRGB(232, 84, 76),
		buff = Color3.fromRGB(160, 196, 240),
		resonance = Color3.fromRGB(200, 160, 255),
		resonanceNone = Color3.fromRGB(170, 164, 176),
		unavailable = Color3.fromRGB(120, 84, 84), -- ícone sem recurso para usar
		empty = Color3.fromRGB(96, 92, 92), -- ícone sem nenhuma unidade
	}),
})
