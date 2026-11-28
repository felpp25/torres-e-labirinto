--!strict
-- Bosses. Cada torre tem o seu, com tema e moveset próprios (GDD). Os números são na escala da Torre 1: a torre
-- multiplica vida e dano (Balance/Towers, statMultiplier) e o XP e o Gold (rewardMultiplier).
-- A IA (BossService) é genérica: executa a lista de ataques de cada boss.

local Types = require(script.Parent.Parent.Types)

-- Fornax, o Coração do Último Poço (chefão da Torre 1; Guia de Designer, seção 6; antes Golem de Obsidiana e Magma e,
-- antes ainda, Guardião da Torre, daí o id "TowerGuardian"). A aparência é o modelo do Tripo
-- (ServerStorage.ChefoesModelos), escalado para ~40 studs (guia: 35-45).
-- Golpes do guia (designer, 28/11: "Fornax completo"), com os MESMOS danos aprovados no playtest de 28/11 (60/44/48,
-- pausa 0,6 s): só muda a forma.
-- - Punho de Basalto: esmaga o chão num cone à frente; fase 2+: dois socos (o segundo mira de novo).
-- - Veios Despertos: pisão; linhas de magma em raios a partir dele (fique entre elas ou pule por cima); fase 2+ as
--   linhas ficam acesas queimando por alguns segundos.
-- - Pedra do Poço: arranca um bloco e arremessa no jogador mais longe; o lugar vira poça de magma por um tempo.
-- - Ultimate Erupção do Último Poço: a cada troca de fase (66% e 33% da vida) o chão inteiro vira magma; quem não
--   subir nas Plataformas dos Poceiros queima. Depois ele ajoelha e o Coração de Brasa fica exposto (dano ×2).
-- - Fase 3 (fúria): olhos e núcleo roxos, emenda dois golpes seguidos.
-- Antes (playtest de 28/11): golpe pesado à frente, pisão em volta e Fissura de Magma em linha, com 10 studs de altura.
local GUARDIAN_ATTACKS: { Types.BossAttackDef } = {
	{
		id = "BasaltFist", -- Punho de Basalto
		shape = "Cone",
		telegraphTime = 0.9,
		damage = 60,
		range = 40, -- do centro dele (o corpo tem ~8 de meia profundidade): ~32 à frente
		width = 0,
		angle = 70,
		triggerRange = 34,
		recovery = 0.6,
		phaseRepeats = { 1, 2, 2 },
		repeatTelegraph = 0.6,
	},
	{
		id = "AwakenedVeins", -- Veios Despertos
		shape = "Rays",
		telegraphTime = 1.1,
		damage = 44,
		range = 60,
		width = 5,
		rays = 6,
		triggerRange = 26, -- quem está perto (embaixo dele)
		recovery = 0.7,
		phaseLinger = { 0, 2.5, 3.5 },
		lingerDamage = 15,
	},
	{
		id = "WellStone", -- Pedra do Poço: no jogador mais longe (qualquer distância)
		shape = "Throw",
		telegraphTime = 1.4,
		damage = 48,
		range = 8, -- raio do círculo onde a pedra cai
		width = 0,
		triggerRange = math.huge,
		recovery = 0.8,
		-- teste de 28/11: sem recarga própria, com o jogador longe ele só arremessava (a cada ~3 s, poças somando) e
		-- nunca chegava perto; com ela, entre um arremesso e outro ele anda até o grupo
		cooldown = 7,
		poolRadius = 7,
		poolDuration = 8,
		poolDamage = 10,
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
	size = Vector3.new(22, 36, 16), -- a caixa (colisão e alvo) do modelo de ~40 studs (era 8 × 10 × 8)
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
		modelHeight = 40, -- guia: 35-45 studs
		sleeps = true, -- guia: dorme encaixado na parede e acorda quando o grupo cruza o centro
		phases = { 0.66, 0.33 },
		ultimate = {
			id = "Eruption", -- Erupção do Último Poço
			telegraphTime = 3.5, -- rugido, tremor e o chão avermelhando
			duration = 5,
			damagePerSecond = 20, -- 100 em 5 s: subir nas plataformas é obrigatório
		},
		exposed = { duration = 6, damageTaken = 2 }, -- Coração de Brasa exposto
		comboFromPhase = 3,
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
