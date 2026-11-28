--!strict
-- Bosses. Cada torre tem o seu, com tema e moveset próprios (GDD). Os números são na escala da Torre 1: a torre
-- multiplica vida e dano (Balance/Towers, statMultiplier) e o XP e o Gold (rewardMultiplier).
-- A IA (BossService) é genérica: executa a lista de ataques de cada boss.

local Types = require(script.Parent.Parent.Types)

-- Fornax, o Coração do Último Poço (chefão da Torre 1; Guia de Designer, seção 6; antes Golem de Obsidiana e Magma e,
-- antes ainda, Guardião da Torre, daí o id "TowerGuardian"): grande; três ataques com aviso no chão. A aparência é o
-- modelo do Tripo (ServerStorage.ChefoesModelos, BossService).
-- Playtest da torre nova (designer, 28/11/2026): "travadão" e fácil. Dano ×2 (era 30 / 22 / 24), aviso 15% mais curto
-- (ainda dá para desviar), recuperação ~40% menor e pausa entre golpes 1,0 -> 0,6 s; anda 9 -> 11 (o jogador anda 18).
-- Golpe pesado em sequência: ~10,7 -> ~31 de dano/s se acertar tudo; 3 golpes pesados derrubam 150 de vida.
local GUARDIAN_ATTACKS: { Types.BossAttackDef } = {
	{
		id = "HeavySlam", -- golpe pesado à frente
		shape = "Front",
		telegraphTime = 0.85,
		damage = 60,
		range = 14,
		width = 10,
		triggerRange = 12,
		recovery = 0.5,
	},
	{
		id = "Stomp", -- pisão: área circular ao redor dele (pune quem fica colado)
		shape = "Circle",
		telegraphTime = 1.0,
		damage = 44,
		range = 14,
		width = 0,
		triggerRange = 9,
		recovery = 0.6,
	},
	{
		-- Fissura de Magma (decisão do designer, 26/11/2026): soca o chão e uma rachadura de lava corre em linha reta
		-- até longe. É o golpe de longe do Golem (sem ele, quem se afastava nunca era atacado): só sai com o alvo a
		-- 10+ studs; de perto ficam o golpe pesado e o pisão. Faixa de 26 x 5 (até ~30 studs do centro dele).
		id = "MagmaFissure",
		shape = "Front",
		telegraphTime = 1.1,
		damage = 48,
		range = 26,
		width = 5,
		triggerRange = 28,
		minRange = 10,
		recovery = 0.85,
		effect = "MagmaFissure",
	},
}

local GUARDIAN_BODY: Types.MobDef = {
	id = "TowerGuardian",
	displayName = "Fornax",
	health = 1200, -- vida base com 1 jogador
	damage = 0, -- (os danos estão nos ataques)
	defense = 10,
	walkSpeed = 11, -- era 9 (playtest de 28/11/2026)
	aggroRange = 0, -- (não usado: o boss ataca quem entra na arena)
	attackRange = 0,
	hitRange = 0,
	hitWidth = 0,
	telegraphTime = 0,
	attackCooldown = 0,
	xp = 0, -- (a recompensa do boss está em BossDef)
	goldMin = 0,
	goldMax = 0,
	size = Vector3.new(8, 10, 8),
	color = Color3.fromRGB(90, 70, 130),
}

-- Kokuryū, o dragão (chefão da Torre 2; id antigo "Geomancer": os golpes ainda são os do Geomante das Rochas, GDD >
-- Torre 2 > Conteúdo; golpes de dragão ficam para depois). A aparência é o modelo do Tripo. Danos na
-- escala da Torre 1 (com o ×2,25 da Torre 2: 51,75 / 49,5 / 58,5). Pausas escolhidas para a MESMA pressão do Guardião
-- de antes do playtest de 28/11/2026 (8,7 de dano/s base se acertar tudo), o que mantém o índice de dificuldade do GDD;
-- parado 35% do tempo (janelas para bater). O Fornax ficou mais forte depois; a Torre 2 ainda não foi revista.
local GEOMANCER_ATTACKS: { Types.BossAttackDef } = {
	{
		id = "RockRain", -- Chuva de Rochas: um círculo embaixo de cada jogador, 3 ondas; cada onda mira de novo
		shape = "AtPlayers",
		telegraphTime = 1.2,
		damage = 23,
		range = 6,
		width = 0,
		waves = 3,
		triggerRange = math.huge, -- a qualquer distância (dentro da arena)
		recovery = 2.0,
	},
	{
		id = "SeismicWave", -- Onda Sísmica: área circular em volta dele (pune quem cola)
		shape = "Circle",
		telegraphTime = 1.2,
		damage = 22,
		range = 12,
		width = 0,
		triggerRange = 9,
		recovery = 1.4,
	},
	{
		id = "StoneBlast", -- Rajada de Pedra: faixa longa à frente
		shape = "Front",
		telegraphTime = 1.0,
		damage = 26,
		range = 24,
		width = 6,
		triggerRange = 20,
		recovery = 1.3,
	},
}

local GEOMANCER_BODY: Types.MobDef = {
	id = "Geomancer",
	displayName = "Kokuryū",
	health = 1200, -- vida base com 1 jogador (igual ao Guardião; a Torre 2 multiplica: 2.700)
	damage = 0, -- (os danos estão nos ataques)
	defense = 10,
	walkSpeed = 8,
	aggroRange = 0, -- (não usado: o boss ataca quem entra na arena)
	attackRange = 0,
	hitRange = 0,
	hitWidth = 0,
	telegraphTime = 0,
	attackCooldown = 0,
	xp = 0, -- (a recompensa do boss está em BossDef)
	goldMin = 0,
	goldMax = 0,
	size = Vector3.new(7, 11, 7),
	color = Color3.fromRGB(115, 90, 65), -- terra e pedra
}

local Bosses: { [string]: Types.BossDef } = {
	TowerGuardian = {
		id = "TowerGuardian",
		displayName = "Fornax",
		body = GUARDIAN_BODY,
		healthPerExtraPlayer = 0.5, -- 2 jogadores: 1800 de vida; 4 jogadores: 3000
		attacks = GUARDIAN_ATTACKS,
		attackCooldown = 0.6, -- era 1,0 (playtest de 28/11/2026)
		-- O boss dá o grosso da recompensa da torre (~70%; mobs ~30%): GDD > Progressão global e torres. A Torre 1 dá
		-- 1/4 do XP (Balance/Towers > xpMultiplier): 375.
		xp = 1500,
		gold = 300,
	},
	Geomancer = {
		id = "Geomancer",
		displayName = "Kokuryū",
		body = GEOMANCER_BODY,
		healthPerExtraPlayer = 0.5,
		attacks = GEOMANCER_ATTACKS,
		attackCooldown = 1.0,
		xp = 1500, -- ×2 na Torre 2: 3.000 XP e 600 Gold
		gold = 300,
	},
}

-- O chefão de cada torre fica em Balance/Towers (bossId).
return table.freeze({
	byId = table.freeze(Bosses),
})
