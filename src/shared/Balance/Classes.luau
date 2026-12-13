--!strict
-- Classes jogáveis (GDD > As 4 classes do lançamento). Hoje só o Lutador (evolui para Monge depois); Guerreiro, Mago
-- e Arqueiro entram uma por vez (cada uma ganha o seu ClassDef em `byId` na fase dela).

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
	baseMana = 100, -- igual à stamina (decisão do designer); a Sabedoria soma a partir daqui
	baseStamina = 100,
	walkSpeed = 18,
	combo = FIGHTER_COMBO,
	-- 3 habilidades + 1 ultimate (GDD > Classes). Atalhos na mesma ordem: 1 / Y, 2 / R1, 3 / L2; ultimate 4 / L1
	-- (client/Hotkeys).
	abilities = { "IronPalm", "InnerFocus", "SpinKick" },
	ultimate = "HundredFists",
}

local Classes: { [string]: Types.ClassDef } = {
	Fighter = FIGHTER,
}

local cardById: { [string]: ClassCard } = {}
for _, card in ROSTER do
	assert(cardById[card.id] == nil, `Classes: cartão repetido ({card.id})`)
	cardById[card.id] = card
end
for id in Classes do
	assert(cardById[id] ~= nil, `Classes: a classe {id} não tem cartão na tela de personagem`)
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
