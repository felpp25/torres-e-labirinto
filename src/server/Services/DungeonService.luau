--!strict
-- Andares das runs, em dois formatos (Balance/Towers > layout):
-- - "Labirinto": gera o layout (MazeGenerator), constrói (RoomBuilder) no ponto da run no mapa, coloca os mobs e o
--   puzzle de placas (a saída é o checkpoint).
-- - "Cavernas" (Torre 1 nova): grutas em grade (CavernGenerator + CavernBuilder); o GrutaService cria os mobs quando
--   cada gruta acorda e acende o Portal da Dobra (o checkpoint). O andar 5 é fixo (Antecâmara + arena).
-- TUDO do andar (layout, mobs, placas) sai da seed: a mesma seed refaz o mesmo andar. Um andar por run (várias runs
-- por servidor). Os participantes vão para a entrada. O que fazer quando todos morrem (vidas, game over) é decidido
-- pelo RunSessionService.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Formulas = require(Shared.Formulas)
local Keys = require(Shared.Keys)
local Dungeon = require(Shared.Balance.Dungeon)
local Mobs = require(Shared.Balance.Mobs)
local Bosses = require(Shared.Balance.Bosses)
local Towers = require(Shared.Balance.Towers)

local MazeGenerator = require(script.Parent.Parent.Dungeon.MazeGenerator)
local RoomBuilder = require(script.Parent.Parent.Dungeon.RoomBuilder)
local CavernGenerator = require(script.Parent.Parent.Dungeon.CavernGenerator)
local CavernBuilder = require(script.Parent.Parent.Dungeon.CavernBuilder)
local CavernTerrain = require(script.Parent.Parent.Dungeon.CavernTerrain)
local CavernDecor = require(script.Parent.Parent.Dungeon.CavernDecor)
local CavernPath = require(script.Parent.Parent.Dungeon.CavernPath)
local Caverns = require(Shared.Balance.Caverns)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local CombatService = require(script.Parent.CombatService)
local EnemyService = require(script.Parent.EnemyService)
local LifeService = require(script.Parent.LifeService)
local ProgressionService = require(script.Parent.ProgressionService)
local PuzzleService = require(script.Parent.PuzzleService)
local GrutaService = require(script.Parent.GrutaService)
local SecretService = require(script.Parent.SecretService)
local HazardService = require(script.Parent.HazardService)
local BossService = require(script.Parent.BossService)
local ToolService = require(script.Parent.ToolService)

local SPAWN_HEIGHT = 4 -- studs acima do piso
local PLAYER_SPAWN_SPACING = 4
local SAFETY_NET_DEPTH = 30 -- studs abaixo do chão do andar: quem passar disso volta para a entrada
local SAFETY_NET_INTERVAL = 0.25
local LAVA_TICK = 1 -- s entre dois danos da lava (o dano por segundo vem inteiro, um número por segundo na tela)

type FloorState = {
	number: number,
	seed: number,
	folder: Folder,
	entrance: Vector3, -- centro do piso da entrada (sala ou gruta), na altura do topo do piso
	-- metade do lado da entrada em X e Z (zona segura para ACORDAR mobs no labirinto)
	entranceHalfX: number,
	entranceHalfZ: number,
	-- de frente para onde os jogadores nascem (a boca da gruta de entrada); nil = sem giro
	facing: Vector3?,
	terrain: CavernTerrain.Handle?, -- caverna em Terrain do andar (apagada quando ele acaba)
	environment: Caverns.EnvironmentId?, -- ambiente do andar em caverna (o recomeço do andar mantém o mesmo)
	lava: { CavernBuilder.Pool }?, -- poças de lava que queimam (Poços de Calor e arena do chefão)
	rivers: { CavernBuilder.River }?, -- rios de lava (Ponte dos Poceiros): queimam quem cai neles
	guide: CavernPath.Guide?, -- caminho da Bússola (andar em caverna)
}

-- Bússola (Balance/Shop > tools): só para quem comprou. Attributes do jogador; nil = nada a mostrar.
local function setCompass(player: Player, target: Vector3?, steps: number?, goal: string?)
	player:SetAttribute(Keys.CompassTargetAttr, target)
	player:SetAttribute(Keys.CompassStepsAttr, steps)
	player:SetAttribute(Keys.CompassGoalAttr, goal)
end

-- Destrói o andar: as peças (mobs, chefão, puzzle juntos) e a rocha de Terrain, se houver. `yield`: apaga a rocha
-- aos poucos (troca de andar, com os jogadores na tela de passagem).
local function destroyFloor(floor: FloorState, yield: boolean?)
	floor.folder:Destroy()
	local terrain = floor.terrain
	if terrain then
		CavernTerrain.clear(terrain, yield)
	end
end

-- Cronômetro da run (console): quanto tempo cada andar levou (do começo dele até a passagem, wipes incluídos) e a
-- run inteira. Serve para medir a duração real da torre (GDD > Andares: o fator da recompensa sai desse tempo).
type Timing = {
	runStart: number,
	floorStart: number,
	floorNumber: number,
	wipes: number,
	lines: { string }, -- um resumo por andar concluído
	done: boolean,
}

local DungeonService = {}

local seedRng = Random.new() -- só sorteia a seed de cada andar novo
local forcedEnvironment: Caverns.EnvironmentId? = nil -- teste (DevService): ambiente do próximo andar novo
-- teste (DevService): o próximo andar novo em caverna tem segredo, com esta boca ("" = a do sorteio)
local forcedSecret: string? = nil
local floors: { [RunRegistry.Run]: FloorState } = {}
local timings: { [RunRegistry.Run]: Timing } = {}

local function clockText(seconds: number): string
	local total = math.floor(seconds + 0.5)
	return string.format("%d:%02d", total // 60, total % 60)
end

-- Fecha o andar atual no cronômetro (passou de andar ou a run acabou).
local function closeFloorTiming(run: RunRegistry.Run, outcome: string)
	local timing = timings[run]
	if not timing or timing.done or timing.floorNumber == 0 then
		return
	end
	local now = os.clock()
	local wipes = if timing.wipes > 0 then `, {timing.wipes} wipe(s)` else ""
	local line = `andar {timing.floorNumber}: {clockText(now - timing.floorStart)} ({outcome}{wipes})`
	table.insert(timing.lines, line)
	print(`[Tempo] run {run.id}: {line}; run até agora {clockText(now - timing.runStart)}`)
	timing.floorNumber = 0
end

-- Ponto de nascimento na entrada, com um pequeno espaçamento por jogador para não nascerem uns dentro dos outros.
local function entranceCFrame(floor: FloorState, index: number): CFrame
	local offset = Vector3.new(((index - 1) % 4 - 1.5) * PLAYER_SPAWN_SPACING, SPAWN_HEIGHT, 0)
	local position = floor.entrance + offset
	local facing = floor.facing
	if facing then
		return CFrame.lookAt(position, position + facing)
	end
	return CFrame.new(position)
end

local function memberIndex(run: RunRegistry.Run, player: Player): number
	return table.find(run.members, player) or 1
end

-- Salas que recebem o mob de apoio da torre (ex.: o Arremessador): `share` dos mobs do andar, no máximo 1 por sala e
-- só em sala com 2+ mobs (sempre sobra alguém da linha de frente). Sorteadas pela seed do andar: refazer o andar dá
-- as mesmas salas. Andares com 3 mobs por sala e share 1/3: exatamente 1 por sala.
local function pickSupportRooms(counts: { number }, share: number, rng: Random): { [number]: boolean }
	local chosen: { [number]: boolean } = {}
	local total = 0
	local eligible: { number } = {}
	for index, count in counts do
		total += count
		if count >= 2 then
			table.insert(eligible, index)
		end
	end
	local wanted = math.min(math.round(total * share), #eligible)
	for i = 1, wanted do -- embaralha só o começo da lista (Fisher-Yates parcial)
		local j = rng:NextInteger(i, #eligible)
		eligible[i], eligible[j] = eligible[j], eligible[i]
		chosen[eligible[i]] = true
	end
	return chosen
end

local function spawnMobs(
	tower: Towers.TowerDef,
	built: RoomBuilder.BuiltFloor,
	layout: Types.FloorLayout,
	floorNumber: number,
	rng: Random,
	isBossFloor: boolean
): number
	local mobsFolder = Instance.new("Folder")
	mobsFolder.Name = "Mobs"
	mobsFolder.Parent = built.folder

	local mobRooms: { Types.Room } = {}
	for _, room in layout.rooms do
		if room.kind == "Combat" or room.kind == "DeadEnd" then
			table.insert(mobRooms, room)
		end
	end
	local perRoom =
		Formulas.mobsPerRoom(floorNumber, Dungeon.mobsPerCombatRoom, Dungeon.extraMobsPerStep, Dungeon.floorsPerMobStep)
	-- No andar do boss há um teto de mobs no andar inteiro (o desafio principal é o boss).
	local counts = Formulas.mobDistribution(#mobRooms, perRoom, if isBossFloor then Dungeon.bossFloorMaxMobs else nil)
	-- Rampa do andar (+15% por andar) vezes a força da torre.
	local multiplier = Formulas.floorStatMultiplier(floorNumber, Dungeon.mobStatGrowthPerFloor) * tower.statMultiplier
	local spread = Dungeon.roomSize * Dungeon.mobSpawnSpread
	local supportMob = tower.supportMob
	local supportRooms = if supportMob then pickSupportRooms(counts, tower.supportShare, rng) else {}
	local total = 0
	for index, room in mobRooms do
		local center = built.roomCenters[room]
		for slot = 1, counts[index] do
			-- O último mob de uma sala escolhida é o de apoio; os outros, da linha de frente.
			local mobId: string = if supportMob
					and supportRooms[index]
					and slot == counts[index]
				then supportMob
				else tower.mobPool[rng:NextInteger(1, #tower.mobPool)]
			local def = Mobs[mobId]
			assert(def, `mob desconhecido na {tower.displayName}: {mobId}`)
			local offset = Vector3.new(rng:NextNumber(-spread, spread), SPAWN_HEIGHT, rng:NextNumber(-spread, spread))
			local model =
				EnemyService.spawn(def, CFrame.new(center + offset), multiplier, mobsFolder, tower.rewardMultiplier, {
					damageScale = tower.mobDamageMultiplier,
					xpScale = tower.xpMultiplier,
				})
			model:SetAttribute("Room", index) -- diagnóstico (DevService): de que sala é o mob
			total += 1
		end
	end
	return total
end

-- Constrói o andar `floorNumber` da run (o anterior é destruído, com os mobs dele) e leva os participantes vivos
-- para a entrada. Sem `seed`: andar novo (seed sorteada). Com `seed`: refaz exatamente aquele andar.
local function spawnBoss(
	run: RunRegistry.Run,
	tower: Towers.TowerDef,
	arena: RoomBuilder.Arena,
	folder: Folder,
	platforms: { BossService.ArenaPlatform }?
)
	local bossDef = Bosses.byId[tower.bossId]
	assert(bossDef, `boss desconhecido na {tower.displayName}: {tower.bossId}`)
	BossService.spawn(run, bossDef, {
		center = arena.center,
		halfX = arena.halfX,
		halfZ = arena.halfZ,
		bossSpawn = arena.bossSpawn,
		platforms = platforms, -- Plataformas dos Poceiros (caverna): abrigo da ultimate
	}, arena.center.Y, folder, tower.statMultiplier, tower.rewardMultiplier, tower.xpMultiplier)
end

-- Labirinto (Torre 2): salas pequenas, mobs dormindo nas salas e o puzzle de placas na sala final.
local function buildLabyrinth(
	run: RunRegistry.Run,
	tower: Towers.TowerDef,
	floorNumber: number,
	floorSeed: number,
	isBossFloor: boolean
): (FloorState, string)
	local layout = MazeGenerator.generate(floorSeed, floorNumber, Dungeon, isBossFloor)
	local ok, problems = MazeGenerator.validate(layout, Dungeon)
	if not ok then
		warn(`[Andar] seed {floorSeed} violou regras: {table.concat(problems, "; ")}`)
	end
	local built = RoomBuilder.build(layout, run.origin, run.folder)
	local half = Dungeon.roomSize / 2
	local floor: FloorState = {
		number = floorNumber,
		seed = floorSeed,
		folder = built.folder,
		entrance = built.roomCenters[built.entrance],
		entranceHalfX = half,
		entranceHalfZ = half,
		facing = nil,
		terrain = nil,
	}
	-- Gerador próprio do conteúdo, derivado da seed (separado do do layout): mesmos mobs e placas ao refazer.
	local contentRng = Random.new(floorSeed + 1)
	local mobCount = spawnMobs(tower, built, layout, floorNumber, contentRng, isBossFloor)
	GrutaService.clear(run)
	SecretService.clear(run)
	HazardService.clear(run)
	local arena = built.arena
	if isBossFloor and arena then
		PuzzleService.clear(run)
		spawnBoss(run, tower, arena, built.folder)
	else
		BossService.clear(run)
		PuzzleService.setup(run, built.roomCenters[built.goal], built.folder, contentRng)
	end
	local deadEnds = 0
	for _, room in layout.rooms do
		if room.kind == "DeadEnd" then
			deadEnds += 1
		end
	end
	return floor, `{#layout.rooms} salas, {deadEnds} becos, {mobCount} mobs`
end

-- Poças de lava do andar (das grutas e da arena): queimam quem fica em cima. nil = nenhuma.
local function lavaPools(built: CavernBuilder.BuiltCavern): { CavernBuilder.Pool }?
	local list: { CavernBuilder.Pool } = table.clone(built.arenaPools)
	for _, gruta in built.grutas do
		for _, pool in gruta.pools do
			if pool.kind == "Lava" then
				table.insert(list, pool)
			end
		end
	end
	return if #list > 0 then list else nil
end

-- Rios de lava do andar (Ponte dos Poceiros; o canal de água das Cisternas não queima). nil = nenhum.
local function lavaRivers(built: CavernBuilder.BuiltCavern): { CavernBuilder.River }?
	local list: { CavernBuilder.River } = {}
	for _, gruta in built.grutas do
		local river = gruta.river
		if river and river.kind == "Lava" then
			table.insert(list, river)
		end
	end
	return if #list > 0 then list else nil
end

-- Ambiente do andar em caverna: sorteado pela seed na lista do andar, sem repetir o do andar anterior quando dá.
local function chooseEnvironment(
	floorNumber: number,
	floorSeed: number,
	previous: Caverns.EnvironmentId?
): Caverns.EnvironmentId
	local lists = Caverns.environmentsByFloor
	local list = lists[math.clamp(floorNumber, 1, #lists)]
	local options: { Caverns.EnvironmentId } = {}
	for _, id in list do
		if id ~= previous then
			table.insert(options, id)
		end
	end
	if #options == 0 then
		options = list
	end
	return options[Random.new(floorSeed + 5):NextInteger(1, #options)]
end

-- Caverna (Torre 1): grutas em grade; os mobs nascem quando cada gruta acorda (GrutaService). Andar 5 fixo.
local function buildCavern(
	run: RunRegistry.Run,
	tower: Towers.TowerDef,
	floorNumber: number,
	floorSeed: number,
	isBossFloor: boolean,
	environment: Caverns.EnvironmentId
): (FloorState, string)
	local built: CavernBuilder.BuiltCavern
	local summary: string
	if isBossFloor then
		built = CavernBuilder.buildBossFloor(floorNumber, run.origin, run.folder)
		summary = "Antecâmara + arena"
	else
		local plan = CavernGenerator.generate(floorSeed, floorNumber, forcedSecret ~= nil)
		local ok, problems = CavernGenerator.validate(plan)
		if not ok then
			warn(`[Andar] seed {floorSeed} violou regras: {table.concat(problems, "; ")}`)
		end
		built = CavernBuilder.build(plan, run.origin, run.folder)
		summary = `{#plan.grutas} grutas, {plan.pathCount} no caminho\n{CavernGenerator.debugMap(plan)}`
	end
	-- rocha de Terrain (paredes irregulares, teto em cúpula) no ambiente do andar, e a decoração dele
	local env = Caverns.environments[environment]
	-- segredo: a boca oculta sai do ambiente (pela semente) antes do Terrain, que deixa a Vereda fechada ou aberta
	local secret = built.secret
	if secret then
		local options = env.secretMouths
		local kind: Caverns.SecretMouth = options[Random.new(floorSeed + 9):NextInteger(1, #options)]
		local forced = forcedSecret
		if forced and forced ~= "" then
			kind = forced :: Caverns.SecretMouth
		end
		secret.kind = kind
		secret.open = kind == "Raiz" or kind == "Cascata"
		summary ..= `\n  Segredo: {kind} (gruta {secret.anchor.index} -> {secret.gruta.index})`
	end
	forcedSecret = nil
	local terrain: CavernTerrain.Handle? = nil
	summary ..= `\n  Ambiente: {env.name}`
	if Caverns.terrain.enabled then
		-- aos poucos (cede o servidor a cada ~30 ms): os jogadores esperam parados na tela de passagem (startFloor)
		local t0 = os.clock()
		CavernDecor.plan(built, env, floorSeed)
		local handle = CavernTerrain.build(built, floorSeed, env, true)
		terrain = handle
		local t1 = os.clock()
		local pieces = CavernDecor.place(built, env, floorSeed, handle, true)
		summary ..= string.format(
			", Terrain em %.0f ms, decoração (%d peças) em %.0f ms (montado aos poucos)",
			(t1 - t0) * 1000,
			pieces,
			(os.clock() - t1) * 1000
		)
	end
	local entrance = built.entrance
	local mouth = entrance.mouths[1]
	local floor: FloorState = {
		number = floorNumber,
		seed = floorSeed,
		folder = built.folder,
		entrance = entrance.center,
		entranceHalfX = entrance.halfX,
		entranceHalfZ = entrance.halfZ,
		facing = if mouth then mouth.outward else nil,
		terrain = terrain,
		environment = environment,
		lava = lavaPools(built),
		rivers = lavaRivers(built),
		guide = CavernPath.build(built),
	}
	local arena = built.arena
	if isBossFloor and arena then
		GrutaService.clear(run)
		SecretService.clear(run)
		HazardService.clear(run)
		PuzzleService.clear(run)
		spawnBoss(run, tower, arena, built.folder, built.arenaPlatforms)
	else
		BossService.clear(run)
		GrutaService.setup(run, built, floorNumber, floorSeed, tower)
		SecretService.setup(run, built, terrain, floorNumber, floorSeed)
		HazardService.setup(run, built, floorSeed)
	end
	return floor, summary
end

-- Andar sendo montado: uma montagem por run de cada vez
local building: { [RunRegistry.Run]: boolean } = {}

-- Segura (ou solta) os participantes vivos no lugar enquanto o andar é montado: o andar velho já foi apagado e o
-- novo ainda não existe embaixo deles.
local function holdMembers(run: RunRegistry.Run, hold: boolean)
	for _, player in run.members do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.Anchored = hold
			if hold then
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
end

-- Monta o andar `floorNumber` e leva os participantes vivos para a entrada. Sem `seed`: andar novo (seed sorteada).
-- Com `seed`: refaz exatamente aquele andar. A caverna é montada AOS POUCOS (o servidor não para ~1 s numa troca de
-- andar): a função espera a montagem acabar; enquanto isso os participantes ficam parados e o cliente mostra a tela de
-- passagem (Keys.RunAttr.FloorLoading).
local startFloorNow: (run: RunRegistry.Run, floorNumber: number, seed: number?) -> ()

function DungeonService.startFloor(run: RunRegistry.Run, floorNumber: number, seed: number?)
	while building[run] do
		task.wait()
	end
	if not run.active then
		return
	end
	building[run] = true
	RunRegistry.setState(run, Keys.RunAttr.FloorLoading, true)
	holdMembers(run, true)
	local failure: string? = nil
	local ok = xpcall(startFloorNow, function(e: unknown)
		failure = debug.traceback(tostring(e), 2)
	end, run, floorNumber, seed)
	-- solta os jogadores e tira a tela de passagem mesmo se a montagem falhar
	holdMembers(run, false)
	RunRegistry.setState(run, Keys.RunAttr.FloorLoading, false)
	building[run] = nil
	if not ok then
		error(failure or "falha ao montar o andar", 0)
	end
end

startFloorNow = function(run: RunRegistry.Run, floorNumber: number, seed: number?)
	local previous = floors[run]
	if previous then
		floors[run] = nil
		destroyFloor(previous, true)
	end
	-- nada do andar velho roda enquanto o novo é montado (o chefão, as grutas e as placas dele já sumiram)
	BossService.clear(run)
	GrutaService.clear(run)
	SecretService.clear(run)
	HazardService.clear(run)
	PuzzleService.clear(run)
	-- recomeço do mesmo andar (mesma seed): o mesmo ambiente; andar novo: outro, se der
	local previousEnvironment: Caverns.EnvironmentId? = if previous then previous.environment else nil
	local restart = seed ~= nil and previous ~= nil and previous.number == floorNumber

	local floorSeed = seed or seedRng:NextInteger(1, 2 ^ 31 - 2)
	local isBossFloor = floorNumber >= Dungeon.floorsPerTower
	local tower = Towers.byId[run.towerId]
	assert(tower, `torre desconhecida: {run.towerId}`)
	-- IsBossFloor antes de FloorNumber: o HUD lê os dois quando o andar muda.
	RunRegistry.setState(run, Keys.RunAttr.IsBossFloor, isBossFloor)
	local floor, summary
	if tower.layout == "Cavernas" then
		local environment: Caverns.EnvironmentId = if restart and previousEnvironment
			then previousEnvironment
			else forcedEnvironment or chooseEnvironment(floorNumber, floorSeed, previousEnvironment)
		if not restart then
			forcedEnvironment = nil
		end
		-- antes do FloorNumber: o cliente troca a luz e o HUD mostra o nome quando o andar muda
		RunRegistry.setState(run, Keys.RunAttr.CaveEnvironment, environment)
		floor, summary = buildCavern(run, tower, floorNumber, floorSeed, isBossFloor, environment)
	else
		floor, summary = buildLabyrinth(run, tower, floorNumber, floorSeed, isBossFloor)
	end
	if not run.active then
		-- a run acabou durante a montagem (todos saíram): o andar novo não fica para trás
		destroyFloor(floor)
		BossService.clear(run)
		GrutaService.clear(run)
		SecretService.clear(run, true)
		HazardService.clear(run)
		PuzzleService.clear(run)
		return
	end
	floors[run] = floor
	RunRegistry.setState(run, Keys.RunAttr.FloorNumber, floorNumber)
	local timing = timings[run]
	if not timing then
		timing = { runStart = os.clock(), floorStart = 0, floorNumber = 0, wipes = 0, lines = {}, done = false }
		timings[run] = timing
	end
	if seed and timing.floorNumber == floorNumber then
		timing.wipes += 1 -- recomeço do mesmo andar: o relógio dele continua
	else
		timing.floorStart = os.clock()
		timing.floorNumber = floorNumber
		timing.wipes = 0
	end
	local action = if seed then "recomeçado" else "gerado"
	print(`[Andar] run {run.id}: andar {floorNumber} {action} (seed {floorSeed}, {summary})`)

	-- Só os participantes vivos vão para a entrada (os mortos renascem lá pelo spawn provider).
	for _, player in run.members do
		if LifeService.isAlive(player) and player.Character then
			player.Character:PivotTo(entranceCFrame(floor, memberIndex(run, player)))
		end
	end
end

-- Teste (DevService, só no Studio): o próximo andar NOVO em caverna usa este ambiente (uma vez).
function DungeonService.debugForceEnvironment(environment: Caverns.EnvironmentId)
	assert(Caverns.environments[environment], `ambiente desconhecido: {environment}`)
	forcedEnvironment = environment
end

-- Teste (DevService, só no Studio): o próximo andar NOVO em caverna tem segredo (se couber), com a boca `kind`
-- ("Rachada", "Raiz", "Cristal", "Cascata"; nil = a do sorteio do ambiente).
function DungeonService.debugForceSecret(kind: string?)
	forcedSecret = kind or ""
end

-- Ponto de nascimento na entrada do andar atual da run para este jogador. nil = a run ainda não tem andar.
function DungeonService.entranceCFrameFor(run: RunRegistry.Run, player: Player): CFrame?
	local floor = floors[run]
	if not floor then
		return nil
	end
	return entranceCFrame(floor, memberIndex(run, player))
end

-- Fim da run no cronômetro: fecha o andar atual e imprime o resumo (uma vez só; a vitória chama na hora em que o
-- chefão cai, antes da volta ao lobby). `outcome`: "torre concluída", "game over", "todos saíram"...
function DungeonService.finishTiming(run: RunRegistry.Run, outcome: string)
	local timing = timings[run]
	if not timing or timing.done then
		return
	end
	closeFloorTiming(run, outcome)
	timing.done = true
	print(
		`[Tempo] run {run.id} ({outcome}): total {clockText(os.clock() - timing.runStart)}\n  {table.concat(
			timing.lines,
			"\n  "
		)}`
	)
end

-- Fim da run: destrói o andar (mobs, boss e puzzle junto) e limpa o estado que o HUD lê.
function DungeonService.clear(run: RunRegistry.Run)
	timings[run] = nil
	local floor = floors[run]
	if floor then
		destroyFloor(floor)
		floors[run] = nil
	end
	BossService.clear(run)
	PuzzleService.clear(run)
	GrutaService.clear(run)
	SecretService.clear(run, true)
	HazardService.clear(run)
	RunRegistry.setState(run, Keys.RunAttr.IsBossFloor, false)
	RunRegistry.setState(run, Keys.RunAttr.FloorNumber, nil)
	RunRegistry.setState(run, Keys.RunAttr.CaveEnvironment, nil)
	for _, player in run.members do
		setCompass(player, nil, nil, nil)
	end
end

-- Andar atual da run (0 = nenhum).
function DungeonService.getCurrentFloor(run: RunRegistry.Run): number
	local floor = floors[run]
	return if floor then floor.number else 0
end

-- Vai para o andar `floorNumber` (novo): os mortos do grupo renascem na entrada e todos ficam com vida, mana e
-- stamina cheias. Usado no checkpoint.
function DungeonService.advanceTo(run: RunRegistry.Run, floorNumber: number)
	closeFloorTiming(run, "concluído")
	DungeonService.startFloor(run, floorNumber)
	LifeService.reviveDead(run.members) -- nascem pelo spawn provider: entrada do andar novo
	for _, member in run.members do
		if LifeService.isAlive(member) then
			ProgressionService.restoreHealth(member)
			CombatService.restoreResources(member)
		end
	end
end

-- Checkpoint (GDD > Morte e checkpoint): um participante vivo passou pela saída aberta -> próximo andar.
local function onCheckpoint(run: RunRegistry.Run, player: Player)
	local floorNumber = DungeonService.getCurrentFloor(run)
	print(`[Andar] run {run.id}: andar {floorNumber} concluído por {player.Name}`)
	task.spawn(DungeonService.advanceTo, run, floorNumber + 1) -- a montagem espera: não trava o laço das placas
end

-- Está dentro da sala de Entrada do andar de alguma run? (zona segura para ACORDAR mobs)
local function isInEntrance(position: Vector3): boolean
	for _, floor in floors do
		local center = floor.entrance
		if
			math.abs(position.X - center.X) <= floor.entranceHalfX
			and math.abs(position.Z - center.Z) <= floor.entranceHalfZ
		then
			return true
		end
	end
	return false
end

-- Portal da Dobra (caverna): o grupo é levado junto para o próximo andar; é o mesmo checkpoint da saída.
local function onPortal(run: RunRegistry.Run)
	local floorNumber = DungeonService.getCurrentFloor(run)
	print(`[Andar] run {run.id}: andar {floorNumber} concluído pelo Portal da Dobra`)
	task.spawn(DungeonService.advanceTo, run, floorNumber + 1) -- a montagem espera: não trava o laço das grutas
end

function DungeonService.init()
	CavernTerrain.applyColors()
	PuzzleService.setExitHandler(onCheckpoint)
	GrutaService.setPortalHandler(onPortal)
	EnemyService.setWakeSafeZone(isInEntrance)
end

-- Rede de segurança: quem atravessa o chão (a rocha de Terrain da caverna é só uma casca, com vazio embaixo; medido:
-- personagem colocado dentro de um rochedo foi empurrado para baixo e caiu até morrer) volta para a entrada do andar,
-- sem dano. O andar 1 é criado quando um grupo entra pelo portal (RunSessionService).
-- Na lava? Poça: em cima dela (a raiz do personagem fica ~3 studs acima dos pés). Rio: dentro do leito, abaixo do
-- chão (quem está na Ponte, acima do chão, não queima).
local NO_POOLS: { CavernBuilder.Pool } = {}
local NO_RIVERS: { CavernBuilder.River } = {}

local function onLava(floor: FloorState, position: Vector3): boolean
	local pools: { CavernBuilder.Pool } = floor.lava or NO_POOLS
	local rivers: { CavernBuilder.River } = floor.rivers or NO_RIVERS
	for _, pool in pools do
		local flat = Vector3.new(position.X - pool.position.X, 0, position.Z - pool.position.Z)
		if flat.Magnitude < pool.radius * Caverns.lavaReach and position.Y < pool.position.Y + 4.5 then
			return true
		end
	end
	for _, river in rivers do
		local offset = position - river.center
		local cross = if river.alongX then offset.Z else offset.X
		local along = if river.alongX then offset.X else offset.Z
		if math.abs(cross) < river.halfWidth - 1.5 and math.abs(along) < river.halfLength and offset.Y < 1 then
			return true
		end
	end
	return false
end

local nextLavaTick: { [Player]: number } = {}

local function updateCompass(player: Player, floor: FloorState, position: Vector3)
	local guide = floor.guide
	if guide and ToolService.has(player, "Compass") then
		setCompass(player, CavernPath.guide(guide, position))
	elseif player:GetAttribute(Keys.CompassTargetAttr) ~= nil then
		setCompass(player, nil, nil, nil)
	end
end

function DungeonService.start()
	Players.PlayerRemoving:Connect(function(player)
		nextLavaTick[player] = nil
	end)
	while true do
		task.wait(SAFETY_NET_INTERVAL)
		local now = os.clock()
		for run, floor in floors do
			if not run.active then
				continue
			end
			for _, player in run.members do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if not character or not root or not root:IsA("BasePart") or not LifeService.isAlive(player) then
					continue
				end
				if root.Position.Y < floor.entrance.Y - SAFETY_NET_DEPTH then
					character:PivotTo(entranceCFrame(floor, memberIndex(run, player)))
					root.AssemblyLinearVelocity = Vector3.zero
					print(`[Andar] run {run.id}: {player.Name} caiu do andar e voltou para a entrada`)
					continue
				end
				updateCompass(player, floor, root.Position)
				-- lava: o primeiro dano vem ao pisar, depois um por segundo
				if
					(floor.lava or floor.rivers)
					and onLava(floor, root.Position)
					and now >= (nextLavaTick[player] or 0)
				then
					nextLavaTick[player] = now + LAVA_TICK
					CombatService.environmentDamage(player, Caverns.lavaDamage)
				end
			end
		end
	end
end

-- Recomeça o andar atual da run com a mesma seed (mesmo labirinto, mobs e placas no estado inicial).
function DungeonService.restartCurrentFloor(run: RunRegistry.Run)
	local floor = floors[run]
	if floor then
		DungeonService.startFloor(run, floor.number, floor.seed)
	end
end

return DungeonService
