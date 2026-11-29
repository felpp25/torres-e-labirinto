--!strict
-- Andares em CAVERNA (Torre 1 nova, Caverna das Profundezas: Guia de Designer, seção 5; GDD > Andares).
-- Grutas grandes ligadas por bocas e gargantas numa grade de células, sorteada por semente. Os números com "guia" vêm
-- do Guia; os outros são valores iniciais para o playtest (o guia pede tudo em tabela de configuração).
-- Rocha de Terrain (CavernTerrain) e decoração por ambiente (CavernDecor); `terrain.enabled = false` volta ao greybox.

-- Esquecida = a Gruta Esquecida dos segredos (fora do caminho; o tamanho de cada uma é sorteado em `secret.size`)
export type GrutaKind = "Entrada" | "P" | "M" | "Longa" | "G" | "Portal" | "Esquecida"

export type GrutaSize = {
	x: number, -- largura (studs), perpendicular à boca de entrada no caso da Longa
	z: number, -- comprimento, ao longo da boca de entrada na Longa
	mobs: { number }, -- {mínimo, máximo} com 4 jogadores (guia)
}

export type FloorRule = {
	path: { number }, -- {mín, máx} grutas de combate no caminho principal, a última é a Gruta do Portal (guia)
	branches: { number }, -- {mín, máx} ramos: uma gruta de combate fora do caminho cada (guia)
	weights: { [GrutaKind]: number }, -- sorteio do tamanho das grutas de combate (inicial: rasos menores)
	secret: number, -- chance de o andar ter um segredo (Vereda Oculta + Gruta Esquecida; guia)
}

local SIZES: { [GrutaKind]: GrutaSize } = {
	Entrada = { x = 80, z = 80, mobs = { 0, 0 } }, -- guia: 80 × 80, sem mobs
	P = { x = 120, z = 120, mobs = { 3, 5 } }, -- guia
	M = { x = 160, z = 160, mobs = { 5, 7 } }, -- guia
	-- guia: 120 × 240; 200 para caber numa célula de 224 (a de 240 ocuparia duas células)
	Longa = { x = 120, z = 200, mobs = { 6, 8 } },
	G = { x = 220, z = 220, mobs = { 8, 10 } }, -- guia (sem a elite por enquanto: o Caldeirão não tem malha)
	Portal = { x = 160, z = 160, mobs = { 5, 7 } }, -- guia
	Esquecida = { x = 90, z = 90, mobs = { 0, 3 } }, -- guia: 80-100 (o lado sai de `secret.size`), 0-3 guardas
}

-- Andares 1 a 4 (o 5 é fixo: Antecâmara + arena do chefão). Guia: grutas no caminho 4-5, 5-6, 6-7, 7-8, ramos 1,
-- 1-2, 2, 2-3 e segredo 25%, 40%, 55%, 70%. A elite entra numa próxima fase.
local FLOORS: { FloorRule } = {
	{ path = { 4, 5 }, branches = { 1, 1 }, weights = { P = 3, M = 2 }, secret = 0.25 },
	{ path = { 5, 6 }, branches = { 1, 2 }, weights = { P = 2, M = 3, Longa = 1 }, secret = 0.4 },
	{ path = { 6, 7 }, branches = { 2, 2 }, weights = { P = 1, M = 3, Longa = 2, G = 1 }, secret = 0.55 },
	{ path = { 7, 8 }, branches = { 2, 3 }, weights = { M = 2, Longa = 2, G = 2 }, secret = 0.7 },
}

-- Boca oculta da Vereda (guia, seção 5 > Segredos; o MVP usa as 4 dos ambientes que existem):
-- - Rachada: Parede Rachada (todos os ambientes): rachaduras que brilham e pó caindo; alguns golpes a derrubam;
-- - Raiz: Toca de Raiz (Musgo-Lume): cortina de raízes grossas e esporos saindo; cortar as raízes;
-- - Cristal: Cristal Adormecido (Veios da Fenda): um cristal apagado que pulsa; um golpe nele abre a parede;
-- - Cascata: Cortina d'Água (Cisternas): uma cascata na parede com névoa; atravessar.
export type SecretMouth = "Rachada" | "Raiz" | "Cristal" | "Cascata"

-- Perigo de cada ambiente (guia, seção 5 > Ambientes; números em `hazards`): Faisca = cristal que pulsa e solta faísca
-- numa área marcada (Veios da Fenda); Geiser = gêiser com aviso (Poços de Calor). O Musgo-Lume não tem (andar de
-- aprender); a correnteza das Cisternas é o canal (`waterChannel`).
export type HazardKind = "Faisca" | "Geiser"

-- Ambientes (guia, seção 5 > Ambientes; MVP: dois rasos e dois fundos). Cada andar sorteia um da sua lista
-- (`environmentsByFloor`), sem repetir o do andar anterior quando dá. Os números "por 10k" são por 10.000 studs² de
-- chão; "por gruta" é um máximo por gruta. Por enquanto só o visual: os perigos de cada ambiente (faísca dos cristais,
-- gêiseres, correnteza) entram numa fase própria.
export type EnvironmentId = "MusgoLume" | "VeiosDaFenda" | "PocosDeCalor" | "CisternasAfogadas"

export type Environment = {
	name: string, -- no HUD, junto do número do andar
	-- materiais de Terrain {principal, secundário}: o secundário aparece em manchas (ruído)
	wall: { Enum.Material },
	ceiling: { Enum.Material },
	floor: { Enum.Material },
	floorSecondary: number, -- quanto do chão é do material secundário (0 a 1, aproximado)
	mossWalls: number, -- musgo (LeafyGrass) na base das paredes e no teto (0 a 1)
	grassChance: number, -- chance de uma gruta ter manchas de grama (Grass: o Terrain põe o mato)
	grassCover: number, -- quanto do chão dessas grutas vira grama (0 a 1, aproximado)
	rockColor: { Color3 }, -- estalactites, estalagmites e pedras (malhas)
	gotas: number, -- Gotas da Fenda por 10k (no mínimo 1 por gruta se > 0)
	gotaColor: Color3,
	cracks: number, -- rachaduras de lava no chão por 10k
	crackLights: number, -- quantas rachaduras de cada gruta ganham luz
	lavaPools: number, -- poças de lava por gruta (máximo)
	waterPools: number, -- poças de água por gruta (máximo)
	drusas: number, -- grupos de cristais por 10k (no chão e na base das paredes)
	drusaLights: number, -- por gruta
	errantes: number, -- Cristais Errantes flutuando, por gruta
	veins: number, -- Veios roxos nas paredes, por gruta
	tufos: number, -- tufos de musgo por 10k
	brotos: number, -- Musgo-Lume (brotos que brilham) por 10k
	brotoLights: number, -- por gruta
	plants: number, -- grupos de plantas (pacote BONES) por 10k
	roots: number, -- raízes penduradas do teto por 10k
	lavaRiver: boolean, -- uma gruta do caminho com rio de lava e a Ponte dos Poceiros (Poços de Calor)
	-- partículas próprias do ambiente, além dos brilhos brancos e roxos de todos os andares 1 a 4 (o vapor das poças de
	-- lava não entra aqui: sai de cada poça)
	particles: "Esporos"?,
	secretMouths: { SecretMouth }, -- bocas ocultas possíveis no ambiente (sorteio igual entre elas)
	hazard: HazardKind?, -- perigo nas grutas de combate (nil = nenhum)
	waterChannel: boolean, -- uma gruta do caminho com um canal de água rasa e correnteza (Cisternas)
}

local ROCK_LAVENDER = { Color3.fromRGB(215, 208, 232), Color3.fromRGB(190, 182, 210), Color3.fromRGB(228, 222, 240) }
local PURPLE = Color3.fromRGB(138, 60, 255) -- o roxo das Gotas e das luzes de cristal do lobby

local ENVIRONMENTS: { [EnvironmentId]: Environment } = {
	-- Raso, de aprender: musgo que brilha, raízes, esporos; verde
	MusgoLume = {
		name = "Galerias de Musgo-Lume",
		wall = { Enum.Material.Limestone, Enum.Material.Rock },
		ceiling = { Enum.Material.Limestone, Enum.Material.Basalt },
		floor = { Enum.Material.Ground, Enum.Material.Mud },
		floorSecondary = 0.3,
		mossWalls = 0.5,
		grassChance = 0.75,
		grassCover = 0.35,
		rockColor = { Color3.fromRGB(196, 212, 192), Color3.fromRGB(176, 192, 172), Color3.fromRGB(210, 222, 204) },
		gotas = 0.25,
		gotaColor = PURPLE,
		cracks = 0.25,
		crackLights = 1,
		lavaPools = 0,
		waterPools = 0,
		drusas = 0.25,
		drusaLights = 0,
		errantes = 0,
		veins = 0,
		tufos = 2.2,
		brotos = 1.4,
		brotoLights = 3,
		plants = 1.6,
		roots = 1.2,
		lavaRiver = false,
		particles = "Esporos",
		secretMouths = { "Rachada", "Raiz" },
		hazard = nil, -- andar de aprender (guia)
		waterChannel = false,
	},
	-- Raso: veios roxos nas paredes, cristais e Cristais Errantes flutuando; roxo
	VeiosDaFenda = {
		name = "Veios da Fenda",
		wall = { Enum.Material.Rock, Enum.Material.Basalt },
		ceiling = { Enum.Material.Basalt, Enum.Material.Rock },
		floor = { Enum.Material.Ground, Enum.Material.Mud },
		floorSecondary = 0.3,
		mossWalls = 0,
		grassChance = 0.3,
		grassCover = 0.15,
		rockColor = ROCK_LAVENDER,
		gotas = 0.7,
		gotaColor = PURPLE,
		cracks = 0.35,
		crackLights = 1,
		lavaPools = 0,
		waterPools = 0,
		drusas = 1.3,
		drusaLights = 2,
		errantes = 2,
		veins = 6,
		tufos = 0.3,
		brotos = 0,
		brotoLights = 0,
		plants = 0.3,
		roots = 0,
		lavaRiver = false,
		particles = nil,
		secretMouths = { "Rachada", "Cristal" },
		hazard = "Faisca",
		waterChannel = false,
	},
	-- Fundo: rocha avermelhada, lava, vapor; laranja
	PocosDeCalor = {
		name = "Poços de Calor",
		wall = { Enum.Material.Sandstone, Enum.Material.Asphalt },
		ceiling = { Enum.Material.Asphalt, Enum.Material.Sandstone },
		floor = { Enum.Material.Ground, Enum.Material.CrackedLava },
		floorSecondary = 0.12,
		mossWalls = 0,
		grassChance = 0,
		grassCover = 0,
		rockColor = { Color3.fromRGB(222, 176, 160), Color3.fromRGB(200, 150, 136), Color3.fromRGB(184, 128, 116) },
		gotas = 0.25,
		gotaColor = PURPLE,
		cracks = 1.6,
		crackLights = 3,
		lavaPools = 2,
		waterPools = 0,
		drusas = 0.15,
		drusaLights = 0,
		errantes = 0,
		veins = 0,
		tufos = 0,
		brotos = 0,
		brotoLights = 0,
		plants = 0,
		roots = 0,
		lavaRiver = true,
		particles = nil,
		secretMouths = { "Rachada" },
		hazard = "Geiser",
		waterChannel = false,
	},
	-- Fundo: água rasa, rocha fria, musgo e plantas na beira; ciano
	CisternasAfogadas = {
		name = "Cisternas Afogadas",
		wall = { Enum.Material.Salt, Enum.Material.Pavement },
		ceiling = { Enum.Material.Salt, Enum.Material.Pavement },
		floor = { Enum.Material.Mud, Enum.Material.Ground },
		floorSecondary = 0.35,
		mossWalls = 0.3,
		grassChance = 0.4,
		grassCover = 0.15,
		rockColor = { Color3.fromRGB(184, 200, 216), Color3.fromRGB(164, 180, 198), Color3.fromRGB(200, 214, 226) },
		gotas = 0.6,
		gotaColor = Color3.fromRGB(40, 180, 200),
		cracks = 0.15,
		crackLights = 1,
		lavaPools = 0,
		waterPools = 3,
		drusas = 0.3,
		drusaLights = 0,
		errantes = 0,
		veins = 0,
		tufos = 0.8,
		brotos = 0.3,
		brotoLights = 1,
		plants = 0.9,
		roots = 0.4,
		lavaRiver = false,
		particles = nil,
		secretMouths = { "Rachada", "Cascata" },
		hazard = nil,
		waterChannel = true,
	},
}

local Caverns = {
	environments = ENVIRONMENTS,
	-- andar -> ambientes possíveis (guia: andares 1-2 rasos, 3-4 fundos; o 5, O Último Poço, é lava)
	environmentsByFloor = {
		{ "MusgoLume", "VeiosDaFenda" },
		{ "MusgoLume", "VeiosDaFenda" },
		{ "PocosDeCalor", "CisternasAfogadas" },
		{ "PocosDeCalor", "CisternasAfogadas" },
		{ "PocosDeCalor" },
	} :: { { EnvironmentId } },
	-- Cores dos materiais de Terrain que só a torre usa (a cor de um material vale para o mundo inteiro; o lobby não usa
	-- estes). Texturas: variantes Torre1_* no MaterialService (scripts/torre1-materiais.luau).
	terrainColors = {
		[Enum.Material.Sandstone] = Color3.fromRGB(214, 150, 128), -- rocha avermelhada dos Poços de Calor
		[Enum.Material.Salt] = Color3.fromRGB(172, 192, 214), -- rocha fria das Cisternas
		[Enum.Material.Limestone] = Color3.fromRGB(184, 204, 176), -- rocha esverdeada do Musgo-Lume
		[Enum.Material.CrackedLava] = Color3.fromRGB(255, 255, 255), -- a textura de lava com as cores dela
		[Enum.Material.Asphalt] = Color3.fromRGB(128, 92, 86), -- rocha queimada dos Poços (o escuro do vermelho)
		[Enum.Material.Pavement] = Color3.fromRGB(116, 132, 150), -- rocha funda das Cisternas
	} :: { [Enum.Material]: Color3 },

	-- Peças principais (CavernPieces; malhas do scripts/torre1-pecas.py) e o rio de lava da Ponte dos Poceiros
	pieces = {
		portalTop = 1.2, -- altura da plataforma do Portal da Dobra (dois degraus de 0,6)
		portalLightRange = 34,
		portalLightBrightness = 2,
		columnHeight = 40, -- coluna de luz enquanto alguém espera no Portal (guia)
		columnTransparency = 0.85,
		crystalHeight = 8, -- três Cristais Errantes girando acima do Portal (guia: "cristais girando")
		crystalRadius = 7.5,
		crystalScale = 1.8, -- com 1,3 pareciam pequenos perto da plataforma
		crystalSpin = 25, -- graus por segundo
		plateScale = 1,
		veilSheetTransparency = 0.75,
		veilCrystals = 9,
		veilShards = 60, -- faíscas quando o Véu estilhaça
		veilShatterTime = 0.5, -- guia: o Véu quebra em lascas
		bridgeLength = 44, -- igual à malha (torre1-pecas.py)
		bridgeWidth = 11,
		-- Rio de lava (Poços de Calor): atravessa uma gruta do caminho de parede a parede, entre a boca de entrada e a
		-- de saída; só a Ponte passa por cima. Cair queima (lavaDamage) e dá para sair pela margem (rampa).
		riverWidth = 22,
		riverDepth = 6,
		riverBank = 4, -- a margem desce em 4 studs (rampa que dá para subir andando)
		riverLavaLevel = -3, -- a superfície da lava, abaixo do chão
		riverLights = 3,
		riverOffset = 26, -- gruta com boca do lado: o rio fica a esta distância do meio (a boca do lado fica livre)
		-- Plataformas dos Poceiros na borda da arena (guia: abrigo da ultimate do Fornax). Ângulos a partir da boca
		-- (sul), em frações de π: longe da boca e entre as poças de lava (que ficam no arco norte).
		platformAngles = { 0.3, 0.78, 1.22, 1.7 },
		platformDistance = 100, -- do centro da arena
		platformSize = 18, -- lado (cabe o grupo de 4)
		platformHeight = 6, -- acima da ultimate (o chão em magma)
		platformSteps = 4, -- degraus do lado de dentro (sobe pulando ou andando)
		riverColor = Color3.fromRGB(205, 58, 10), -- mais escura que a das rachaduras: a superfície grande estourava amarela
	},

	-- Segredos (guia, seção 5 > Segredos; decisões do designer de 28/11): no máximo 1 por andar (a chance é do
	-- andar, em `floors`), nunca no caminho principal nem no andar 5. A Vereda Oculta sai do meio de uma parede SEM boca
	-- de uma gruta de combate (caminho ou ramo) e leva à Gruta Esquecida, numa célula livre ao lado.
	secret = {
		size = { 80, 100 }, -- guia: lado da Gruta Esquecida (quadrada)
		veredaWidth = 14, -- guia: Vereda Oculta de 14 × 16
		veredaHeight = 16,
		plug = 6, -- rocha que fecha a boca (Parede Rachada e Cristal Adormecido) até abrir
		flatWall = 12, -- a parede fica reta (sem o ruído) até esta distância do meio da boca, dos dois lados
		guards = { 0, 3 }, -- guia: Lascas-Vivas de guarda (com 4 jogadores; escala com o grupo como as outras grutas)
		crackHits = 3, -- golpes para derrubar a Parede Rachada (guia: "alguns golpes")
		rootHits = 2, -- golpes em cada raiz da Toca de Raiz
		roots = 5, -- raízes na cortina
		-- Baú do Poceiro (designer: "Gold + chance de peça"): cada jogador abre o seu (loot individual, uma vez por andar
		-- da run: o wipe refaz o andar, mas o baú não paga de novo)
		chestGold = { 40, 60 },
		chestGearChance = 0.25, -- peça da torre: Comum, ou Rara com a mesma chance do chefão (aumentada pela Sorte)
		interactDistance = 10, -- studs do baú e da Tábua para o pedido valer (o servidor confere)
		crackColor = Color3.fromRGB(150, 96, 255), -- o roxo das rachaduras da Parede Rachada (as do chão são laranja)
		sleepingCrystal = Color3.fromRGB(96, 90, 112), -- o Cristal Adormecido apagado (os outros brilham)
		waterfallColor = Color3.fromRGB(150, 215, 228),
	},

	-- Perigos dos ambientes (guia, seção 5; decisões do designer de 28/11: dano "médio", fixo como a lava (sem
	-- Defesa), SÓ nos jogadores, "poucos e lentos"). Nas grutas de combate (caminho, ramos e a do Portal), sempre
	-- ativos. O aviso é movimento (guia: luz que pulsa, faísca, tremor) mais o círculo vermelho no chão.
	hazards = {
		-- Veios da Fenda: o cristal pulsa e solta faísca em volta (≈ um golpe da Lasca no andar 1)
		sparkCrystals = { 1, 2 }, -- por gruta
		sparkPeriod = 7, -- s entre duas faíscas do mesmo cristal
		sparkTelegraph = 1.2,
		sparkRadius = 8,
		sparkDamage = 16,
		-- Poços de Calor: o gêiser treme e solta vapor, depois sobe uma coluna que joga para cima (≈ um golpe no andar 3)
		geysers = { 2, 3 }, -- por gruta
		geyserPeriod = { 6, 9 }, -- s entre duas erupções do mesmo gêiser (sorteado a cada vez)
		geyserTelegraph = 1,
		geyserRadius = 5,
		geyserDamage = 26,
		geyserLaunch = 55, -- studs/s para cima (o arremesso)
		-- Cisternas Afogadas: canal de água rasa de parede a parede numa gruta do caminho (como o rio de lava dos
		-- Poços), com correnteza ao longo dele; sem dano. Atravessar a 16 studs/s leva ~1,1 s e arrasta ~9 studs.
		channelWidth = 18,
		channelDepth = 2.5, -- fundo do leito abaixo do chão das margens
		-- nível da água abaixo do chão das margens: com -0,25 (o das poças) o personagem NADAVA no canal (medido)
		channelWaterLevel = -1.2,
		channelSpeed = 8, -- studs/s da correnteza (o jogador anda a 16: contra ela, sobe a 8)
		channelColor = Color3.fromRGB(70, 200, 215),
	},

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
	-- As poças de lava queimam (designer, 28/11): dano fixo por segundo em quem fica em cima (sem Defesa). Primeiro as
	-- da arena; depois da run inteira jogada, as dos Poços de Calor também. As rachaduras do chão são só enfeite.
	lavaDamage = 5,
	lavaReach = 0.85, -- fração do raio da poça que queima (a borda da cova é rocha)
	arenaDiameter = 280,
	arenaWallSegments = 28, -- a parede redonda vira um polígono de N lados
	arenaGarganta = 48, -- comprimento da garganta entre a Antecâmara e a arena
	-- o chefão dorme a esta distância do centro, do lado oposto à entrada (guia: encaixado na parede; era 70)
	bossSpawnOffset = 88,
	bossCameraMaxZoom = 75, -- zoom máximo no andar do chefão (o Fornax tem ~40 studs; com 45 ele não cabia na tela)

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
			Esquecida = { 40, 50 }, -- guia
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
		gotasMax = 3, -- por gruta (a quantidade por 10k é de cada ambiente)
		arenaGotas = 5,
		gotaLightRange = 60, -- o máximo do Roblox: com 45 a luz, lá no alto, mal chegava ao chão
		gotaLightBrightness = 1.8,
		wallRockSpacing = 34, -- pedras encostadas na base das paredes (fora do chão útil), uma a cada N studs
		obstacleMaxShare = 0.15, -- guia: obstáculos em no máximo 15% do chão
		mouthClearance = 16, -- guia: longe das bocas
		centerClearance = 18, -- livre no meio de cada gruta
		portalClearance = 50, -- na Gruta do Portal: o Portal (12) e as placas (a 40)

		-- Peças dos ambientes (malhas do scripts/torre1-ambientes.py em ServerStorage.Torre1Modelos.Ambientes)
		-- Rachaduras de lava no chão (designer, 28/11: "algo muito perto do manto"): fita Neon + crosta de CrackedLava
		-- no Terrain em volta. Só visual (sem dano).
		crackScale = { 0.7, 1.3 },
		crackColor = Color3.fromRGB(235, 82, 18), -- Neon: cor mais escura que a lava do guia (#FF5A1F estoura no Bloom)
		crackCrust = 0.55, -- a crosta cobre esta fração da caixa da rachadura
		lavaLight = Color3.fromRGB(255, 110, 40),
		crackLightRange = 18,
		crackLightBrightness = 1.6,
		lavaPoolRadius = { 5, 7.5 },
		-- o chão afunda (o Terrain suaviza: com 1,2 a cova saiu com 0,85 e a lava ficou rente ao chão, quase sumida) e a
		-- lava fica abaixo do chão em volta; a borda da cova esconde as pontas da malha
		lavaPoolDepth = 2.5,
		lavaPoolLevel = -0.6,
		lavaPoolLightRange = 28,
		lavaPoolLightBrightness = 2,
		waterPoolRadius = { 9, 16 },
		waterPoolDepth = 2.2, -- água rasa (a superfície fica rente ao chão)
		-- a água das Cisternas brilha um pouco (o destaque ciano do guia): sem luz, no escuro, as poças eram só manchas
		waterLight = Color3.fromRGB(70, 200, 215),
		waterLightRange = 26,
		waterLightBrightness = 1.2,
		-- Cristais (três tons, como o Coração do Abismo: claras e médias Neon, escuras sem brilho)
		crystalTones = { Color3.fromRGB(100, 78, 232), Color3.fromRGB(78, 36, 200), Color3.fromRGB(58, 26, 130) },
		drusaScale = { 0.6, 1.3 },
		drusaLightRange = 30,
		drusaLightBrightness = 1.4,
		errantHeight = { 14, 26 }, -- acima do chão
		errantScale = { 1.0, 1.8 },
		veinScale = { 0.45, 0.75 },
		veinHeight = { 6, 22 },
		-- Musgo
		mossColor = Color3.fromRGB(70, 108, 58), -- Moss Deep (#2E4A2A) clareado: no escuro da caverna ele sumia
		tufoScale = { 0.8, 1.7 },
		brotoScale = { 1.0, 1.9 },
		brotoGlow = Color3.fromRGB(70, 175, 60), -- Neon do Musgo-Lume (#7BD66A estoura em branco no Bloom)
		brotoLight = Color3.fromRGB(123, 214, 106), -- #7BD66A
		brotoLightRange = 22,
		brotoLightBrightness = 0.9, -- com 1,3 o verde tingia a gruta inteira
		plantScale = { 1.1, 2.1 }, -- plantas do pacote BONES (com menos de 1 sumiam perto do avatar, medido no lobby)
		-- Arena do chefão (O Último Poço): lava em volta da luta
		arenaCracks = 10,
		arenaLavaPools = 3,
		-- Partículas no ar (designer, 28/11): poucas, só para o clima. Por segundo, por 10k de chão.
		rubble = 1.4, -- entulho: grupos de pedrinhas (pacote BONES) na base das paredes, por 10k
		rootColor = Color3.fromRGB(122, 100, 70), -- com 78, 64, 46 a raiz sumia no escuro
		rootThickness = 2.2, -- engrossa a malha (mesmo comprimento): fina, ela parecia um fio a 30 studs
		particleRate = 3, -- esporos do Musgo-Lume
		-- (primeira versão: 2,5 brilhos, 6 brasas e 5 por poça, menores: quase invisíveis na captura)
		motesRate = 4, -- andares 1 a 4: pontinhos brancos e roxos flutuando ("atmosfera fantasiosa")
		embersRate = 10, -- andar do chefão: faíscas vermelhas subindo
		embersPerLavaPool = 8, -- e mais faíscas saindo de cada poça de lava da arena
	},
}

for index, rule in FLOORS do
	assert(rule.path[1] >= 2 and rule.path[1] <= rule.path[2], `Caverns: caminho inválido no andar {index}`)
	assert(rule.branches[1] <= rule.branches[2], `Caverns: ramos inválidos no andar {index}`)
	assert(rule.secret >= 0 and rule.secret <= 1, `Caverns: chance de segredo inválida no andar {index}`)
	for kind: GrutaKind in rule.weights do
		assert(
			SIZES[kind] and kind ~= "Entrada" and kind ~= "Portal" and kind ~= "Esquecida",
			`Caverns: tamanho inválido no andar {index}`
		)
	end
end
for kind, size in SIZES do
	assert(math.max(size.x, size.z) <= Caverns.cellSize, `Caverns: a gruta {kind} não cabe na célula`)
end

return table.freeze(Caverns)
