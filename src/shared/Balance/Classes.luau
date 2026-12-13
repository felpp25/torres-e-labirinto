--!strict
-- Classes jogáveis (GDD > As 4 classes do lançamento): Lutador (evolui para Monge depois), Guerreiro, Mago e Arqueiro.
-- O designer pediu as três novas juntas em 13/12 (antes era uma por vez).

local Types = require(script.Parent.Parent.Types)

-- Cartão de uma classe na tela de personagem. Só os textos: a classe é jogável quando tem ClassDef em `byId`; sem ele,
-- o cartão aparece apagado com "Em breve".
export type ClassCard = {
	id: string,
	displayName: string,
	role: string, -- papel no grupo
	blurb: string, -- uma frase sobre o estilo
	weapon: string, -- arma inicial
}

local ROSTER: { ClassCard } = {
	{
		id = "Fighter",
		displayName = "Lutador",
		role = "Dano corpo a corpo",
		blurb = "Socos, chutes e o Foco Interior na linha de frente.",
		weapon = "Luvas",
	},
	{
		id = "Warrior",
		displayName = "Guerreiro",
		role = "Tank",
		blurb = "Espada e armadura: segura os mobs e protege o grupo.",
		weapon = "Espada Média",
	},
	{
		id = "Mage",
		displayName = "Mago",
		role = "Dano mágico à distância",
		blurb = "Feixes, correntes e explosões de mana, de longe.",
		weapon = "Orbe",
	},
	{
		id = "Archer",
		displayName = "Arqueiro",
		role = "Dano físico à distância",
		blurb = "Flechas de longe, com Força e Destreza.",
		weapon = "Arco",
	},
}
for _, card in ROSTER do
	table.freeze(card)
end

-- Declarados com tipo explícito: literais como "Strength" precisam virar AttributeName, não string.
local FIGHTER_SCALING: { Types.AttributeName } = { "Strength", "Vitality" }

local FIGHTER_COMBO: { Types.ComboHitDef } = {
	{ baseDamage = 10, range = 6, width = 5, recovery = 0.3, knockback = 0, isFinisher = false },
	{ baseDamage = 10, range = 6, width = 5, recovery = 0.3, knockback = 0, isFinisher = false },
	{ baseDamage = 16, range = 7, width = 6, recovery = 0.55, knockback = 25, isFinisher = true },
}

local FIGHTER: Types.ClassDef = {
	id = "Fighter",
	displayName = "Lutador",
	scalingAttributes = FIGHTER_SCALING,
	baseHealth = 100,
	healthPerLevel = 0, -- a vida cresce pela Vitalidade ★
	baseDefense = 0,
	damageTaken = 1,
	baseMana = 100, -- igual à stamina (decisão do designer); a Sabedoria soma a partir daqui
	baseStamina = 100,
	walkSpeed = 18,
	comboDamageType = "Physical",
	combo = FIGHTER_COMBO,
	-- 3 habilidades + 1 ultimate (GDD > Classes). Atalhos na mesma ordem: 1 / Y, 2 / R1, 3 / L2; ultimate 4 / L1
	-- (client/Hotkeys).
	abilities = { "IronPalm", "InnerFocus", "SpinKick" },
	ultimate = "HundredFists",
}

-- ===== Classes novas (13/12; kits do designer, números meus: GDD > As 4 classes do lançamento > Números) =====
-- Referência = o Lutador. Com os pontos no recomendado: Guerreiro dano ×0,84 e vida efetiva ×1,9; Mago dano ×1,11 e
-- vida efetiva ×0,7; Arqueiro dano ×1,15 e vida efetiva ×0,75. A vida por nível dos três novos faz o papel da
-- Vitalidade ★ do Lutador (eles põem os pontos em outros atributos e continuam aguentando as torres de cima).

-- Guerreiro: Força ★ (o dano cresce como o do Lutador) e Defesa ★ (o atributo do tank). Armadura da classe: 10 de Defesa.
local WARRIOR_SCALING: { Types.AttributeName } = { "Strength", "Defense" }
local WARRIOR_COMBO: { Types.ComboHitDef } = {
	{ baseDamage = 9, range = 7, width = 7, recovery = 0.35, knockback = 0, isFinisher = false },
	{ baseDamage = 9, range = 7, width = 7, recovery = 0.35, knockback = 0, isFinisher = false },
	{ baseDamage = 15, range = 8, width = 9, recovery = 0.6, knockback = 30, isFinisher = true },
}
local WARRIOR: Types.ClassDef = {
	id = "Warrior",
	displayName = "Guerreiro",
	scalingAttributes = WARRIOR_SCALING,
	baseHealth = 130,
	healthPerLevel = 12,
	baseDefense = 10,
	damageTaken = 1,
	baseMana = 100,
	baseStamina = 100,
	walkSpeed = 17,
	comboDamageType = "Physical",
	combo = WARRIOR_COMBO,
	abilities = { "BladeStorm", "GoldenBastion", "CrimsonRush" },
	ultimate = "DragonVerdict",
}

-- Mago: Inteligência ★ (dano mágico) e Sabedoria ★ (mana: todas as habilidades gastam mana). Frágil: +15% de dano
-- recebido. Mana 130 e 5/s (as outras classes: 100 e 3/s).
local MAGE_SCALING: { Types.AttributeName } = { "Intelligence", "Wisdom" }
local MAGE_COMBO: { Types.ComboHitDef } = {
	{ baseDamage = 14, range = 36, width = 2, recovery = 0.38, knockback = 0, isFinisher = false },
	{ baseDamage = 14, range = 36, width = 2, recovery = 0.38, knockback = 0, isFinisher = false },
	{ baseDamage = 22, range = 36, width = 2.6, recovery = 0.62, knockback = 20, isFinisher = true, splashRadius = 4 },
}
local MAGE_RANGED: Types.RangedDef = { projectileSpeed = 110, aimAngle = 20, fx = "Orbe" }
local MAGE: Types.ClassDef = {
	id = "Mage",
	displayName = "Mago",
	scalingAttributes = MAGE_SCALING,
	baseHealth = 80,
	healthPerLevel = 12,
	baseDefense = 0,
	damageTaken = 1.15,
	baseMana = 130,
	baseStamina = 100,
	manaRegen = 5,
	walkSpeed = 18,
	comboDamageType = "Magical",
	ranged = MAGE_RANGED,
	combo = MAGE_COMBO,
	abilities = { "ManaBeam", "ManaChains", "ArcaneWard" },
	ultimate = "EtherealBlast",
}

-- Arqueiro: Força ★ (dano físico) e Destreza ★ (stamina: os tiros especiais gastam stamina). Stamina 130. Frágil: +10%
-- de dano recebido.
local ARCHER_SCALING: { Types.AttributeName } = { "Strength", "Dexterity" }
local ARCHER_COMBO: { Types.ComboHitDef } = {
	{ baseDamage = 12, range = 40, width = 1.6, recovery = 0.36, knockback = 0, isFinisher = false },
	{ baseDamage = 12, range = 40, width = 1.6, recovery = 0.36, knockback = 0, isFinisher = false },
	{ baseDamage = 19, range = 40, width = 2, recovery = 0.6, knockback = 25, isFinisher = true },
}
local ARCHER_RANGED: Types.RangedDef = { projectileSpeed = 160, aimAngle = 18, fx = "Flecha" }
local ARCHER: Types.ClassDef = {
	id = "Archer",
	displayName = "Arqueiro",
	scalingAttributes = ARCHER_SCALING,
	baseHealth = 85,
	healthPerLevel = 12,
	baseDefense = 0,
	damageTaken = 1.1,
	baseMana = 100,
	baseStamina = 130,
	walkSpeed = 18,
	comboDamageType = "Physical",
	ranged = ARCHER_RANGED,
	combo = ARCHER_COMBO,
	abilities = { "PiercingArrow", "ArrowRain", "SwiftArrow" },
	ultimate = "IcarusArrow",
}

local Classes: { [string]: Types.ClassDef } = {
	Fighter = FIGHTER,
	Warrior = WARRIOR,
	Mage = MAGE,
	Archer = ARCHER,
}

local cardById: { [string]: ClassCard } = {}
for _, card in ROSTER do
	assert(cardById[card.id] == nil, `Classes: cartão repetido ({card.id})`)
	cardById[card.id] = card
end
for id, classDef in Classes do
	assert(cardById[id] ~= nil, `Classes: a classe {id} não tem cartão na tela de personagem`)
	assert(#classDef.combo > 0 and #classDef.abilities == 3, `Classes: {id} precisa de combo e 3 habilidades`)
	table.freeze(classDef.combo)
	for _, hit in classDef.combo do
		table.freeze(hit)
	end
	table.freeze(classDef.scalingAttributes)
	table.freeze(classDef.abilities)
	if classDef.ranged then
		table.freeze(classDef.ranged)
	end
	table.freeze(classDef)
end

return table.freeze({
	byId = table.freeze(Classes),
	-- Classe de um personagem novo antes da escolha (e de dados velhos sem classe).
	defaultClassId = "Fighter",
	-- Tela de personagem (GDD > Tela de personagem): os cartões na ordem da tela e as vagas por conta.
	roster = table.freeze(ROSTER),
	cardById = table.freeze(cardById),
	maxCharacters = 4,
})
