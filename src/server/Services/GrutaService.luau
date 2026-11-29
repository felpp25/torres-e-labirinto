--!strict
-- Fluxo das grutas nos andares em caverna (Torre 1; GDD > Andares; Guia de Designer, seção 5, com a mudança do
-- designer de 28/11/2026: as grutas NÃO fecham, os túneis ficam sempre abertos):
-- 1. A gruta acorda quando alguém passa `wakeDepth` studs da borda para dentro: os mobs nascem (já acordados) longe
--    das bocas. Quantos mobs cada gruta terá é sorteado no começo do andar (pela semente e pelo tamanho do grupo),
--    para a meta da passagem existir desde a entrada.
-- 2. A ÚNICA passagem fechada: o Véu de Cristal na boca da penúltima gruta do caminho que dá para a Gruta do Portal.
--    Ele abre quando o grupo derrota `gateKillShare` (80%) dos mobs do andar fora da Gruta do Portal (os mobs dela
--    ficam atrás do Véu e não contam). Assim ninguém atravessa o andar até o puzzle sem lutar.
-- 3. Na Gruta do Portal, limpar faz as placas aparecerem (decisão do designer); com todas ativas, o Portal da Dobra
--    acende.
-- 4. O Portal leva o grupo quando todos os vivos estão nele, ou `portalGroupWait` s depois do primeiro: é o
--    checkpoint (o DungeonService decide o resto, sem dependência circular).
-- 5. A Gruta Esquecida (segredo) acorda como as outras, com 0 a 3 guardas que não contam para a passagem (o segredo é
--    opcional). A boca oculta, a Tábua e o Baú ficam com o SecretService.
-- Um andar por run; o servidor verifica as posições e conta os mobs (o cliente não decide nada).

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local Formulas = require(Shared.Formulas)
local Caverns = require(Shared.Balance.Caverns)
local Dungeon = require(Shared.Balance.Dungeon)
local Mobs = require(Shared.Balance.Mobs)
local Towers = require(Shared.Balance.Towers)

local CavernBuilder = require(script.Parent.Parent.Dungeon.CavernBuilder)
local CavernPieces = require(script.Parent.Parent.Dungeon.CavernPieces)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local EnemyService = require(script.Parent.EnemyService)
local PuzzleService = require(script.Parent.PuzzleService)

local SPAWN_HEIGHT = 4
local PACK_SPREAD = 5 -- studs do centro do bando até cada mob
local HEIGHT_TOLERANCE = 25 -- quem está acima ou abaixo disso do piso não conta como dentro da gruta

type GrutaState = {
	gruta: CavernBuilder.Gruta,
	phase: "Dormindo" | "Luta" | "Limpa",
	planned: number, -- mobs sorteados para a gruta (no começo do andar)
	alive: number,
}

type PortalState = {
	piece: CavernPieces.Portal,
	lit: boolean,
	waiting: boolean, -- alguém no Portal (coluna de luz)
	firstAt: number?,
	used: boolean,
}

type GateState = {
	veil: CavernPieces.Veil?, -- nil depois de aberto
	open: boolean,
}

type FloorState = {
	run: RunRegistry.Run,
	built: CavernBuilder.BuiltCavern,
	floorNumber: number,
	seed: number,
	tower: Towers.TowerDef,
	grutas: { GrutaState },
	mobsFolder: Folder,
	portal: PortalState?,
	gate: GateState,
	killed: number, -- mobs derrotados fora da Gruta do Portal
	needed: number, -- quantos abrem a passagem
}

local GrutaService = {}

local floors: { [RunRegistry.Run]: FloorState } = {}
local onPortal: (run: RunRegistry.Run) -> () = function(_: RunRegistry.Run) end

local function aliveRoots(run: RunRegistry.Run): { [Player]: BasePart }
	local result: { [Player]: BasePart } = {}
	for _, player in run.members do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			result[player] = root
		end
	end
	return result
end

-- Dentro da gruta, a pelo menos `margin` studs das paredes.
local function insideGruta(gruta: CavernBuilder.Gruta, position: Vector3, margin: number): boolean
	local offset = position - gruta.center
	return math.abs(offset.X) <= gruta.halfX - margin
		and math.abs(offset.Z) <= gruta.halfZ - margin
		and math.abs(offset.Y) <= HEIGHT_TOLERANCE
end

local function publish(floor: FloorState)
	local run = floor.run
	RunRegistry.setState(run, Keys.RunAttr.MobsDefeated, math.min(floor.killed, floor.needed))
	RunRegistry.setState(run, Keys.RunAttr.MobsNeeded, floor.needed)
	RunRegistry.setState(run, Keys.RunAttr.GateOpen, floor.gate.open)
	local portal = floor.portal
	RunRegistry.setState(run, Keys.RunAttr.PortalOpen, portal ~= nil and portal.lit)
end

-- Quantos mobs: o sorteio do guia (para 4 jogadores) escalado pelo grupo, nunca menos que o mínimo. Os guardas da
-- Gruta Esquecida (0 a 3) não têm mínimo: às vezes ela está vazia.
local function mobCount(gruta: CavernBuilder.Gruta, rng: Random, players: number): number
	local range = if gruta.role == "Segredo" then Caverns.secret.guards else Caverns.sizes[gruta.kind].mobs
	local base = rng:NextInteger(range[1], range[2])
	local scale = Caverns.mobScaleBase + Caverns.mobScalePerPlayer * math.clamp(players, 1, 4)
	if gruta.role == "Segredo" then
		return math.round(base * scale)
	end
	return math.max(Caverns.minMobsPerGruta, math.round(base * scale))
end

-- Mobs desta gruta contam para abrir a passagem? (os da Gruta do Portal ficam atrás do Véu; os guardas do segredo
-- são opcionais)
local function countsForGate(gruta: CavernBuilder.Gruta): boolean
	return gruta.role ~= "Portal" and gruta.role ~= "Segredo"
end

-- Ponto livre no piso: longe das paredes e de todas as bocas (sorteio com algumas tentativas).
local function spawnPoint(gruta: CavernBuilder.Gruta, rng: Random): Vector3
	local mx = math.max(gruta.halfX - Caverns.spawnWallMargin, 1)
	local mz = math.max(gruta.halfZ - Caverns.spawnWallMargin, 1)
	local best = gruta.center
	local bestDistance = -1
	for _ = 1, 30 do
		local point = gruta.center + Vector3.new(rng:NextNumber(-mx, mx), 0, rng:NextNumber(-mz, mz))
		local nearest = math.huge
		for _, mouth in gruta.mouths do
			nearest = math.min(nearest, (point - mouth.position).Magnitude)
		end
		local free = true
		for _, obstacle in gruta.obstacles do
			free = free and (point - obstacle.position).Magnitude >= obstacle.radius + 3
		end
		if not free then
			continue -- em cima de uma rocha ou estalagmite (CavernDecor)
		end
		if nearest >= Caverns.spawnMinDistance then
			return point
		end
		if nearest > bestDistance then
			best, bestDistance = point, nearest
		end
	end
	return best
end

local function openGate(floor: FloorState)
	local gate = floor.gate
	if gate.open then
		return
	end
	gate.open = true
	local veil = gate.veil
	if veil then
		veil.shatter() -- estilhaça (guia) e some
		gate.veil = nil
	end
	print(`[Gruta] run {floor.run.id}: {floor.killed}/{floor.needed} mobs derrotados, a passagem para o Portal abriu`)
	publish(floor)
end

local function lightPortal(floor: FloorState)
	local portal = floor.portal
	if not portal or portal.lit then
		return
	end
	portal.lit = true
	portal.piece.setState("Lit")
	print(`[Gruta] run {floor.run.id}: Portal da Dobra aceso`)
	publish(floor)
end

local function clearGruta(floor: FloorState, state: GrutaState)
	state.phase = "Limpa"
	local gruta = state.gruta
	print(`[Gruta] run {floor.run.id}: gruta {gruta.index} limpa`)
	if gruta.role == "Portal" then
		PuzzleService.setup(floor.run, gruta.center, gruta.folder, Random.new(floor.seed + 2), {
			cornerOffset = Caverns.plateOffset,
			runic = true,
			onSolved = function()
				if floors[floor.run] == floor then
					lightPortal(floor)
				end
			end,
		})
	end
	publish(floor)
end

local function onMobDied(floor: FloorState, state: GrutaState)
	if floors[floor.run] ~= floor then
		return -- andar trocado ou recomeçado
	end
	state.alive -= 1
	if countsForGate(state.gruta) then
		floor.killed += 1
		if floor.killed >= floor.needed then
			openGate(floor)
		end
	end
	if state.alive <= 0 and state.phase == "Luta" then
		clearGruta(floor, state)
	else
		publish(floor)
	end
end

local function wake(floor: FloorState, state: GrutaState)
	state.phase = "Luta"
	local gruta = state.gruta
	-- posições sorteadas por um gerador próprio da gruta, derivado da semente: o wipe refaz as mesmas
	local rng = Random.new(floor.seed + 2000 + gruta.index)
	local tower = floor.tower
	local multiplier = Formulas.floorStatMultiplier(floor.floorNumber, Dungeon.mobStatGrowthPerFloor)
		* tower.statMultiplier
	local count = state.planned
	if count <= 0 then
		print(`[Gruta] run {floor.run.id}: gruta {gruta.index} ({gruta.kind}) acordou vazia`)
		return
	end
	local support = if tower.supportMob and count >= 2 then math.round(count * tower.supportShare) else 0
	-- bandos (ex.: Lasca-Viva, guia: 3-4): os mobs de um bando nascem em volta do mesmo ponto
	local packLeft, packCenter, packIndex = 0, gruta.center, 0
	for slot = 1, count do
		local mobId: string = if tower.supportMob and slot > count - support
			then tower.supportMob
			else tower.mobPool[rng:NextInteger(1, #tower.mobPool)]
		local def = Mobs[mobId]
		assert(def, `mob desconhecido na {tower.displayName}: {mobId}`)
		local point: Vector3
		local pack = def.pack
		if pack then
			if packLeft <= 0 then
				packLeft = rng:NextInteger(pack[1], pack[2])
				packCenter = spawnPoint(gruta, rng)
				packIndex = 0
			end
			packLeft -= 1
			packIndex += 1
			local angle = packIndex / 4 * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			point = packCenter + Vector3.new(math.cos(angle), 0, math.sin(angle)) * PACK_SPREAD
		else
			point = spawnPoint(gruta, rng)
		end
		local position = point + Vector3.new(0, SPAWN_HEIGHT, 0)
		local model =
			EnemyService.spawn(def, CFrame.new(position), multiplier, floor.mobsFolder, tower.rewardMultiplier, {
				awake = true,
				damageScale = tower.mobDamageMultiplier,
				xpScale = tower.xpMultiplier,
			})
		model:SetAttribute("Room", gruta.index) -- diagnóstico (DevService): de que gruta é o mob
		state.alive += 1
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Died:Once(function()
				onMobDied(floor, state)
			end)
		end
	end
	print(`[Gruta] run {floor.run.id}: gruta {gruta.index} ({gruta.kind}) acordou com {count} mobs`)
end

local function checkPortal(floor: FloorState, roots: { [Player]: BasePart })
	local portal = floor.portal
	if not portal or not portal.lit or portal.used then
		return
	end
	local center = portal.piece.center
	local inside, needed = 0, 0
	for _, root in roots do
		needed += 1
		local flat = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z)
		if flat.Magnitude <= Caverns.portalRadius and math.abs(root.Position.Y - center.Y) <= 10 then
			inside += 1
		end
	end
	RunRegistry.setState(floor.run, Keys.RunAttr.PortalCount, inside)
	RunRegistry.setState(floor.run, Keys.RunAttr.PortalNeeded, needed)
	local waiting = inside > 0
	if waiting ~= portal.waiting then
		portal.waiting = waiting
		portal.piece.setState(if waiting then "Waiting" else "Lit")
	end
	if inside > 0 and not portal.firstAt then
		portal.firstAt = os.clock()
	end
	local firstAt = portal.firstAt
	if needed > 0 and (inside >= needed or (firstAt and os.clock() - firstAt >= Caverns.portalGroupWait)) then
		portal.used = true
		onPortal(floor.run)
	end
end

local function step(floor: FloorState)
	local roots = aliveRoots(floor.run)
	if next(roots) == nil then
		return
	end
	for _, state in floor.grutas do
		if state.phase == "Dormindo" then
			for _, root in roots do
				if insideGruta(state.gruta, root.Position, Caverns.wakeDepth) then
					wake(floor, state)
					break
				end
			end
		end
	end
	checkPortal(floor, roots)
end

-- Véu de Cristal na boca da penúltima gruta do caminho que dá para a Gruta do Portal.
local function buildGate(built: CavernBuilder.BuiltCavern): CavernPieces.Veil?
	local portalGruta = built.portal
	if not portalGruta then
		return nil
	end
	local before: CavernBuilder.Gruta? = nil
	for _, gruta in built.grutas do
		if gruta.role == "Caminho" and gruta.pathIndex == built.pathCount - 1 then
			before = gruta
		end
	end
	if not before then
		return nil
	end
	local mouth: CavernBuilder.Mouth? = nil
	local bestDistance = math.huge
	for _, candidate in before.mouths do
		local distance = (candidate.position - portalGruta.center).Magnitude
		if distance < bestDistance then
			mouth, bestDistance = candidate, distance
		end
	end
	if not mouth then
		return nil
	end
	-- no meio da garganta, na fronteira das células (só a garganta passa ali); mais largo e alto que ela, porque as
	-- paredes e o teto de rocha da garganta são irregulares
	local w, h = Caverns.gargantaWidth + 10, Caverns.terrain.gargantaHeight + 6
	local alongX = mouth.dir == "N" or mouth.dir == "S"
	return CavernPieces.veil(before.folder, mouth.gate, alongX, w, h)
end

-- Prepara o fluxo do andar em caverna recém-construído (andares 1 a 4). A Entrada não tem mobs.
function GrutaService.setup(
	run: RunRegistry.Run,
	built: CavernBuilder.BuiltCavern,
	floorNumber: number,
	seed: number,
	tower: Towers.TowerDef
)
	local mobsFolder = Instance.new("Folder")
	mobsFolder.Name = "Mobs"
	mobsFolder.Parent = built.folder
	-- tamanho do grupo no começo do andar: fixa quantos mobs cada gruta terá (e a meta da passagem)
	local players = math.max(#run.members, 1)
	local grutas: { GrutaState } = {}
	local total = 0
	for _, gruta in built.grutas do
		if gruta.role ~= "Entrada" then
			local planned = mobCount(gruta, Random.new(seed + 1000 + gruta.index), players)
			table.insert(grutas, { gruta = gruta, phase = "Dormindo", planned = planned, alive = 0 })
			if countsForGate(gruta) then
				total += planned
			end
		end
	end
	local portal: PortalState? = nil
	local portalGruta = built.portal
	if portalGruta then
		local piece = CavernPieces.portal(portalGruta.folder, portalGruta.center)
		portal = { piece = piece, lit = false, waiting = false, firstAt = nil, used = false }
	end
	local veil = buildGate(built)
	local floor: FloorState = {
		run = run,
		built = built,
		floorNumber = floorNumber,
		seed = seed,
		tower = tower,
		grutas = grutas,
		mobsFolder = mobsFolder,
		portal = portal,
		gate = { veil = veil, open = veil == nil },
		killed = 0,
		needed = math.max(1, math.ceil(total * Caverns.gateKillShare)),
	}
	floors[run] = floor
	PuzzleService.clear(run)
	RunRegistry.setState(run, Keys.RunAttr.PortalCount, 0)
	RunRegistry.setState(run, Keys.RunAttr.PortalNeeded, 0)
	print(`[Gruta] run {run.id}: {total} mobs fora da Gruta do Portal; a passagem abre com {floor.needed}`)
	publish(floor)
end

-- Andar sem grutas (labirinto, andar do chefão) ou run encerrada.
function GrutaService.clear(run: RunRegistry.Run)
	floors[run] = nil
	RunRegistry.setState(run, Keys.RunAttr.MobsDefeated, 0)
	RunRegistry.setState(run, Keys.RunAttr.MobsNeeded, 0)
	RunRegistry.setState(run, Keys.RunAttr.GateOpen, false)
	RunRegistry.setState(run, Keys.RunAttr.PortalOpen, false)
	RunRegistry.setState(run, Keys.RunAttr.PortalCount, 0)
	RunRegistry.setState(run, Keys.RunAttr.PortalNeeded, 0)
end

-- O DungeonService decide o que o Portal faz (o checkpoint).
function GrutaService.setPortalHandler(handler: (run: RunRegistry.Run) -> ())
	onPortal = handler
end

function GrutaService.init() end

function GrutaService.start()
	while true do
		task.wait(Caverns.checkInterval)
		for run, floor in floors do
			if run.active and floor.built.folder.Parent then
				step(floor)
			end
		end
	end
end

return GrutaService
