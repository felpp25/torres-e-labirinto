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
