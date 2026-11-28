--!strict
-- Andares em CAVERNA (Torre 1 nova, Caverna das Profundezas: Guia de Designer, seção 5; GDD > Andares).
-- Grutas grandes ligadas por bocas e gargantas numa grade de células, sorteada por semente. Os números com "guia" vêm
-- do Guia; os outros são valores iniciais para o playtest (o guia pede tudo em tabela de configuração).
-- Fase atual: greybox em Parts (sem Terrain): paredes retas na borda de cada gruta.

export type GrutaKind = "Entrada" | "P" | "M" | "Longa" | "G" | "Portal"

export type GrutaSize = {
	x: number, -- largura (studs), perpendicular à boca de entrada no caso da Longa
	z: number, -- comprimento, ao longo da boca de entrada na Longa
	mobs: { number }, -- {mínimo, máximo} com 4 jogadores (guia)
}

export type FloorRule = {
	path: { number }, -- {mín, máx} grutas de combate no caminho principal, a última é a Gruta do Portal (guia)
	branches: { number }, -- {mín, máx} ramos: uma gruta de combate fora do caminho cada (guia)
	weights: { [GrutaKind]: number }, -- sorteio do tamanho das grutas de combate (inicial: rasos menores)
}

local SIZES: { [GrutaKind]: GrutaSize } = {
	Entrada = { x = 80, z = 80, mobs = { 0, 0 } }, -- guia: 80 × 80, sem mobs
	P = { x = 120, z = 120, mobs = { 3, 5 } }, -- guia
	M = { x = 160, z = 160, mobs = { 5, 7 } }, -- guia
	-- guia: 120 × 240; 200 para caber numa célula de 224 (a de 240 ocuparia duas células)
	Longa = { x = 120, z = 200, mobs = { 6, 8 } },
	G = { x = 220, z = 220, mobs = { 8, 10 } }, -- guia (sem a elite por enquanto: o Caldeirão não tem malha)
	Portal = { x = 160, z = 160, mobs = { 5, 7 } }, -- guia
}

-- Andares 1 a 4 (o 5 é fixo: Antecâmara + arena do chefão). Guia: grutas no caminho 4-5, 5-6, 6-7, 7-8 e ramos 1,
-- 1-2, 2, 2-3. O segredo (25% a 70%) e a elite entram nas próximas fases.
local FLOORS: { FloorRule } = {
	{ path = { 4, 5 }, branches = { 1, 1 }, weights = { P = 3, M = 2 } },
	{ path = { 5, 6 }, branches = { 1, 2 }, weights = { P = 2, M = 3, Longa = 1 } },
	{ path = { 6, 7 }, branches = { 2, 2 }, weights = { P = 1, M = 3, Longa = 2, G = 1 } },
	{ path = { 7, 8 }, branches = { 2, 3 }, weights = { M = 2, Longa = 2, G = 2 } },
}

local Caverns = {
	gridSize = 7, -- guia: 7 × 7 células
	cellSize = 224, -- guia: 224 studs (cabe a Gruta G, de 220)
	sizes = SIZES,
	floors = FLOORS,
	maxAttempts = 50, -- sementes ruins: tenta de novo com o próximo número do mesmo gerador

	-- Peças (greybox)
	mouthWidth = 20, -- guia: boca de 20 × 22
	mouthHeight = 22,
	gargantaWidth = 20, -- guia: garganta de 20 × 24 (a altura vem com o Terrain)
	wallHeight = 30, -- greybox: só precisa segurar o jogador (o teto de 45-90 vem com o Terrain)
	wallThickness = 4,
	floorThickness = 2,

	-- Andar 5: Antecâmara (a gruta de entrada) + arena do chefão (guia: ~280 de diâmetro)
	arenaDiameter = 280,
	arenaWallSegments = 28, -- a parede redonda vira um polígono de N lados
	arenaGarganta = 48, -- comprimento da garganta entre a Antecâmara e a arena
	bossSpawnOffset = 70, -- o chefão nasce a esta distância do centro, do lado oposto à entrada

	-- Fluxo da gruta (guia, "Fluxo de uma gruta", com a mudança do designer de 28/11/2026: as grutas não fecham)
	wakeDepth = 12, -- a gruta acorda quando alguém passa 12 studs da borda para dentro
	-- A única passagem fechada (Véu de Cristal) é a da penúltima gruta para a Gruta do Portal: abre com 80% dos mobs
	-- do andar derrotados (decisão do designer; os mobs da Gruta do Portal, atrás do Véu, não contam)
	gateKillShare = 0.8,
	spawnMinDistance = 30, -- mobs nascem a pelo menos 30 studs de qualquer boca
	spawnWallMargin = 14, -- e longe das paredes
	minMobsPerGruta = 3, -- guia: com menos de 4 jogadores, nunca menos de 3 mobs
	-- Grupo menor = menos mobs: os números do guia são para 4 jogadores; com N jogadores, × (base + porJogador × N)
	-- (inicial: 1 jogador 0,55; 2: 0,70; 3: 0,85; 4: 1).
	mobScaleBase = 0.4,
	mobScalePerPlayer = 0.15,

	-- Portal da Dobra (guia: círculo de ~24 studs; o grupo espera junto ou 20 s depois do primeiro)
	portalRadius = 12,
	portalGroupWait = 20,
	plateOffset = 40, -- as placas que acendem o Portal (designer) ficam a esta distância do centro da gruta
	checkInterval = 0.15, -- s entre verificações (acordar, Véu, Portal)

	cameraMaxZoom = 45, -- guia: zoom máximo ~45 studs dentro da torre

	-- Caverna em Terrain (guia, fase 4 da Torre 1; CavernTerrain): só uma casca de rocha em volta das grutas e das
	-- gargantas, gerada quando o andar nasce e apagada quando ele acaba. O chão onde se luta é plano.
	terrain = {
		enabled = true,
		shell = 8, -- espessura da rocha em volta dos vazios
		-- paredes irregulares: na base, de 3 para dentro até 10 para fora do retângulo útil (sem passar da própria
		-- célula menos 4, para nunca encostar na gruta vizinha); acima de 10 studs avançam até 6 para dentro (guia:
		-- faixa lisa de 8 junto às paredes, pontas de rocha só acima de 10)
		wallOut = 10,
		wallIn = 3,
		overhang = 6,
		overhangFrom = 10,
		-- teto em cúpula (guia): {na borda, no meio}; arena 100+
		ceilings = {
			Entrada = { 40, 46 },
			P = { 45, 55 },
			M = { 55, 68 },
			Longa = { 55, 68 },
			G = { 70, 88 },
			Portal = { 55, 68 },
		} :: { [GrutaKind]: { number } },
		arenaCeiling = { 100, 112 },
		gargantaHeight = 24, -- guia: garganta de 20 × 24
		ceilingNoise = 6,
	},

	-- Decoração (malhas do lobby: ServerStorage.Lobby1Modelos.Formacoes; CavernDecor). Por 10.000 studs² de chão.
	decor = {
		stalactites = 3.5, -- Presas do Teto, penduradas; a ponta sempre acima de `stalactiteClearance` do chão
		stalactiteClearance = 12,
		stalagmites = 1.4, -- Agulhas de Pedra no chão (obstáculos)
		boulders = 0.8, -- rochedos de Terrain no chão (domos de rocha: obstáculos que servem de cobertura)
		boulderRadius = { 5, 9 },
		-- Gotas da Fenda (estalactite com gota de cristal roxo) com luz: as fontes de luz das grutas até a fase dos
		-- ambientes (guia: a luz vem das fontes do mundo; poucas PointLights, sem sombra, pelo celular)
		gotas = 0.7, -- P 1, M 2, G 3 (no mínimo 1 por gruta)
		gotasMax = 3,
		arenaGotas = 5,
		gotaLightRange = 60, -- o máximo do Roblox: com 45 a luz, lá no alto, mal chegava ao chão
		gotaLightBrightness = 1.8,
		wallRockSpacing = 34, -- pedras encostadas na base das paredes (fora do chão útil), uma a cada N studs
		obstacleMaxShare = 0.15, -- guia: obstáculos em no máximo 15% do chão
		mouthClearance = 16, -- guia: longe das bocas
		centerClearance = 18, -- livre no meio de cada gruta
		portalClearance = 50, -- na Gruta do Portal: o Portal (12) e as placas (a 40)
	},
}

for index, rule in FLOORS do
	assert(rule.path[1] >= 2 and rule.path[1] <= rule.path[2], `Caverns: caminho inválido no andar {index}`)
	assert(rule.branches[1] <= rule.branches[2], `Caverns: ramos inválidos no andar {index}`)
	for kind: GrutaKind in rule.weights do
		assert(SIZES[kind] and kind ~= "Entrada" and kind ~= "Portal", `Caverns: tamanho inválido no andar {index}`)
	end
end
for kind, size in SIZES do
	assert(math.max(size.x, size.z) <= Caverns.cellSize, `Caverns: a gruta {kind} não cabe na célula`)
end

return table.freeze(Caverns)
