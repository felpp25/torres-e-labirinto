--!strict
-- Habilidades. Cada uma declara o próprio recurso pela NATUREZA dela (GDD > Atributos > Recursos):
-- golpes, armas e movimento gastam stamina; Chi, sagrado, elemental e cura gastam mana.
-- Cada habilidade é declarada com o tipo exato (Strike/SelfBuff/...) e só depois entra na tabela geral: o verificador
-- de tipos não aceita o table.freeze direto de uma tabela com tipos diferentes da união.
-- Recargas e danos das classes novas (Guerreiro, Mago, Arqueiro): decisão minha a pedido do designer (13/12), comparadas
-- ao Lutador no GDD (> As 4 classes do lançamento > Números).

local Types = require(script.Parent.Parent.Types)

local IRON_PALM: Types.StrikeAbilityDef = {
	kind = "Strike",
	id = "IronPalm",
	displayName = "Palma de Ferro",
	shortName = "Palma",
	resource = "Stamina",
	cost = 30,
	cooldown = 6,
	recovery = 0.45,
	damageType = "Physical",
	baseDamage = 30,
	shape = "Front",
	range = 8,
	width = 6,
	knockback = 60,
}

-- Para quando o Lutador está cercado: acerta todos em volta e abre espaço.
local SPIN_KICK: Types.StrikeAbilityDef = {
	kind = "Strike",
	id = "SpinKick",
	displayName = "Chute Giratório",
	shortName = "Chute",
	resource = "Stamina",
	cost = 35,
	cooldown = 8,
	recovery = 0.4,
	damageType = "Physical",
	baseDamage = 22,
	shape = "Circle",
	range = 7, -- raio
	width = 0,
	knockback = 30,
}

-- Ultimate do Lutador: dano alto num alvo à frente (ex.: o boss). Gasta a barra de ultimate inteira.
-- Total: 7 × 10 + 20 = 90 de dano base (3× a Palma), em 1,6 s com o Lutador parado (risco em troca do dano).
local HUNDRED_FISTS: Types.BarrageAbilityDef = {
	kind = "Barrage",
	id = "HundredFists",
	displayName = "Rajada de Cem Punhos",
	shortName = "Rajada",
	resource = "Ultimate",
	cost = 100, -- barra cheia
	cooldown = 2,
	recovery = 0.2,
	damageType = "Physical",
	hits = 8,
	hitInterval = 0.2,
	baseDamage = 10,
	finalDamage = 20,
	range = 7,
	width = 6,
	finalKnockback = 50,
}

-- Habilidade de mana do Lutador: dá uso à Sabedoria desde a classe inicial.
-- A MANA é o limite, não a recarga: no ritmo máximo (1 uso a cada 10 s) a regeneração (3/s) repõe 30 dos 50,
-- então cada uso consome 20 da reserva. Com 100 de mana são 3 usos seguidos no ritmo máximo; cada +20 de mana
-- (4 pontos de Sabedoria) dá mais 1.
local INNER_FOCUS: Types.SelfBuffAbilityDef = {
	kind = "SelfBuff",
	id = "InnerFocus",
	displayName = "Foco Interior",
	shortName = "Foco",
	resource = "Mana",
	cost = 50,
	cooldown = 10,
	recovery = 0.3,
	healFraction = 0.12,
	damageBonus = 0.12,
	duration = 6,
	aura = "Foco",
}

-- ===== Guerreiro (tank; GDD > Guerreiro, kit do designer em 13/12; números meus) =====
-- Dano ~0,84 do Lutador num alvo e ~1,26 em grupo (cortes largos); vida efetiva ~1,9×.

-- 1: rajada de cortes à frente (parado, como a Rajada do Lutador): 4 × 6 + 14 = 38, numa área larga.
local BLADE_STORM: Types.BarrageAbilityDef = {
	kind = "Barrage",
	id = "BladeStorm",
	displayName = "Tempestade de Lâminas",
	shortName = "Lâminas",
	resource = "Stamina",
	cost = 30,
	cooldown = 7,
	recovery = 0.2,
	damageType = "Physical",
	hits = 5,
	hitInterval = 0.15,
	baseDamage = 6,
	finalDamage = 14,
	range = 9,
	width = 9,
	finalKnockback = 40,
}

-- 2: corta 40% do dano recebido por 6 s (aura de fogo amarelo translúcido). Energia do corpo = mana (como o Foco).
local GOLDEN_BASTION: Types.SelfBuffAbilityDef = {
	kind = "SelfBuff",
	id = "GoldenBastion",
	displayName = "Bastião Dourado",
	shortName = "Bastião",
	resource = "Mana",
	cost = 40,
	cooldown = 15,
	recovery = 0.3,
	healFraction = 0,
	damageBonus = 0,
	duration = 6,
	damageReduction = 0.4,
	aura = "Bastiao",
}

-- 3: avanço com a espada, até 3 seguidos (rastro de raios vermelhos); 14 em quem estiver no caminho.
local CRIMSON_RUSH: Types.DashAbilityDef = {
	kind = "Dash",
	id = "CrimsonRush",
	displayName = "Investida Rubra",
	shortName = "Investida",
	resource = "Stamina",
	cost = 15,
	cooldown = 9,
	recovery = 0.25,
	damageType = "Physical",
	baseDamage = 14,
	distance = 16,
	duration = 0.2,
	width = 6,
	charges = 3,
	chainWindow = 4,
	chainGap = 0.35,
}

-- Ultimate: espada colossal que cai do céu e se crava no chão.
local DRAGON_VERDICT: Types.SkyStrikeAbilityDef = {
	kind = "SkyStrike",
	id = "DragonVerdict",
	displayName = "Juízo do Dragão",
	shortName = "Juízo",
	resource = "Ultimate",
	cost = 100,
	cooldown = 2,
	recovery = 0.6,
	damageType = "Physical",
	baseDamage = 110,
	targetRange = 24,
	fallback = 12,
	delay = 0.9,
	radius = 13,
	knockback = 60,
	stun = 1.5,
	root = 0.9,
}

-- ===== Mago (dano mágico à distância; kit do Orbe do Ideias.md) =====
-- Dano ~1,11 do Lutador num alvo e ~1,21 em grupo; vida efetiva ~0,7×. A mana é o limite (regenera 5/s no Mago).

-- 1: feixe contínuo que atravessa: 6 pulsos de 12 em 1,5 s.
local MANA_BEAM: Types.BeamAbilityDef = {
	kind = "Beam",
	id = "ManaBeam",
	displayName = "Feixe de Mana",
	shortName = "Feixe",
	resource = "Mana",
	cost = 25,
	cooldown = 6,
	recovery = 0.2,
	damageType = "Magical",
	tickDamage = 12,
	ticks = 6,
	tickInterval = 0.25,
	length = 30,
	width = 3.5,
}

-- 2: correntes num leque à frente: dano leve e atordoa (chefões não ficam atordoados).
local MANA_CHAINS: Types.StrikeAbilityDef = {
	kind = "Strike",
	id = "ManaChains",
	displayName = "Correntes de Mana",
	shortName = "Correntes",
	resource = "Mana",
	cost = 20,
	cooldown = 10,
	recovery = 0.35,
	damageType = "Magical",
	baseDamage = 14,
	shape = "Cone",
	range = 22,
	width = 0,
	knockback = 0,
	angle = 50,
	stun = 2,
	maxTargets = 5,
	aimed = true,
}

-- 3: escudo em si mesmo e nos aliados a até 16 studs: absorve 10 + 20% da vida máxima de cada um por 8 s.
local ARCANE_WARD: Types.WardAbilityDef = {
	kind = "Ward",
	id = "ArcaneWard",
	displayName = "Proteção Mágica",
	shortName = "Proteção",
	resource = "Mana",
	cost = 35,
	cooldown = 14,
	recovery = 0.3,
	radius = 16,
	shieldFlat = 10,
	shieldFraction = 0.2,
	duration = 8,
}

-- Ultimate: explosão gigante no inimigo mais perto da mira.
local ETHEREAL_BLAST: Types.SkyStrikeAbilityDef = {
	kind = "SkyStrike",
	id = "EtherealBlast",
	displayName = "Explosão Etérea",
	shortName = "Explosão",
	resource = "Ultimate",
	cost = 100,
	cooldown = 2,
	recovery = 0.6,
	damageType = "Magical",
	baseDamage = 130,
	targetRange = 30,
	fallback = 14,
	delay = 1,
	radius = 15,
	knockback = 50,
	root = 1,
}

-- ===== Arqueiro (dano físico à distância, Força e Destreza) =====
-- Dano ~1,15 do Lutador num alvo e ~1,12 em grupo; vida efetiva ~0,75×; stamina 130.

-- 1: flecha em chamas que atravessa todos na linha.
local PIERCING_ARROW: Types.LineAbilityDef = {
	kind = "Line",
	id = "PiercingArrow",
	displayName = "Flecha Perfurante",
	shortName = "Perfurante",
	resource = "Stamina",
	cost = 30,
	cooldown = 6,
	recovery = 0.35,
	damageType = "Physical",
	baseDamage = 34,
	length = 45,
	width = 3,
	speed = 150,
	knockback = 20,
}

-- 2: chuva de flechas na área escolhida (mouse no PC; no toque e no controle, o inimigo mais perto): 6 × 7 em 1,5 s.
local ARROW_RAIN: Types.RainAbilityDef = {
	kind = "Rain",
	id = "ArrowRain",
	displayName = "Chuva de Flechas",
	shortName = "Chuva",
	resource = "Stamina",
	cost = 35,
	cooldown = 10,
	recovery = 0.2,
	damageType = "Physical",
	tickDamage = 7,
	ticks = 6,
	tickInterval = 0.25,
	delay = 0.5,
	maxRange = 40,
	radius = 9,
}

-- 3: 6 s andando 30% mais rápido e atirando 30% mais rápido (aura espiritual verde e azul).
local SWIFT_ARROW: Types.SelfBuffAbilityDef = {
	kind = "SelfBuff",
	id = "SwiftArrow",
	displayName = "Flecha Veloz",
	shortName = "Veloz",
	resource = "Mana",
	cost = 40,
	cooldown = 15,
	recovery = 0.2,
	healFraction = 0,
	damageBonus = 0,
	duration = 6,
	speedBonus = 0.3,
	attackSpeedBonus = 0.3,
	aura = "Veloz",
}

-- Ultimate: salta, para no ar com asas e atira 5 flechas gigantes (5 × 30, cada uma com área pequena).
local ICARUS_ARROW: Types.VolleyAbilityDef = {
	kind = "Volley",
	id = "IcarusArrow",
	displayName = "Flecha de Ícaro",
	shortName = "Ícaro",
	resource = "Ultimate",
	cost = 100,
	cooldown = 2,
	recovery = 0.4,
	damageType = "Physical",
	baseDamage = 30,
	shots = 5,
	firstShot = 0.55,
	shotInterval = 0.4,
	range = 60,
	splashRadius = 5,
	riseHeight = 14,
	speed = 220,
}

table.freeze(IRON_PALM)
table.freeze(INNER_FOCUS)
table.freeze(SPIN_KICK)
table.freeze(HUNDRED_FISTS)
table.freeze(BLADE_STORM)
table.freeze(GOLDEN_BASTION)
table.freeze(CRIMSON_RUSH)
table.freeze(DRAGON_VERDICT)
table.freeze(MANA_BEAM)
table.freeze(MANA_CHAINS)
table.freeze(ARCANE_WARD)
table.freeze(ETHEREAL_BLAST)
table.freeze(PIERCING_ARROW)
table.freeze(ARROW_RAIN)
table.freeze(SWIFT_ARROW)
table.freeze(ICARUS_ARROW)

local Abilities: { [string]: Types.AbilityDef } = {
	IronPalm = IRON_PALM,
	InnerFocus = INNER_FOCUS,
	SpinKick = SPIN_KICK,
	HundredFists = HUNDRED_FISTS,
	BladeStorm = BLADE_STORM,
	GoldenBastion = GOLDEN_BASTION,
	CrimsonRush = CRIMSON_RUSH,
	DragonVerdict = DRAGON_VERDICT,
	ManaBeam = MANA_BEAM,
	ManaChains = MANA_CHAINS,
	ArcaneWard = ARCANE_WARD,
	EtherealBlast = ETHEREAL_BLAST,
	PiercingArrow = PIERCING_ARROW,
	ArrowRain = ARROW_RAIN,
	SwiftArrow = SWIFT_ARROW,
	IcarusArrow = ICARUS_ARROW,
}

return table.freeze(Abilities)
