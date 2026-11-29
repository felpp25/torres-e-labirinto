--!strict
-- Caminho da Bússola num andar em caverna (Balance/Shop > tools > Compass): para onde a seta aponta.
-- O andar é um grafo de grutas ligadas por bocas (CavernBuilder). `build` faz uma busca a partir do destino (a Gruta
-- do Portal; no andar 5, a arena) e guarda, para cada gruta, quantas grutas faltam e por qual boca sair. `guide`
-- recebe a posição do jogador e devolve o ponto para onde apontar:
-- - dentro de uma gruta: a boca de saída para a próxima gruta do caminho (na Gruta do Portal, o meio dela);
-- - numa garganta: a ponta dela que fica mais perto do destino (a seta não vira para trás no meio da passagem);
-- - num recanto da parede (fora do retângulo útil): conta a gruta mais próxima.
-- Na arena do chefão não aponta nada. Não leva a segredos nem a ramos; de dentro da Gruta Esquecida (ou da Vereda),
-- aponta a saída pela Vereda.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)
local CavernBuilder = require(script.Parent.CavernBuilder)

type Gruta = CavernBuilder.Gruta
type Mouth = CavernBuilder.Mouth

-- Garganta com as grutas das pontas (nil = a ponta é a arena)
type Link = { a: Gruta?, b: Gruta?, pa: Vector3, pb: Vector3 }

export type Guide = {
	grutas: { Gruta },
	goal: Gruta?, -- Gruta do Portal (andares 1 a 4)
	arenaCenter: Vector3?, -- andar 5
	arenaRadius: number,
	dist: { [Gruta]: number }, -- grutas até o destino (0 = é o destino; na Antecâmara, 1 = a arena é a próxima)
	exit: { [Gruta]: Mouth }, -- boca por onde sair rumo ao destino
	links: { Link },
}

export type Goal = "Portal" | "Arena"

local GARGANTA_REACH = 14 -- studs do eixo da garganta que ainda contam como "dentro" dela

local CavernPath = {}

local function key(p: Vector3): string
	return `{math.round(p.X)},{math.round(p.Z)}`
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Distância (no plano) até o retângulo útil da gruta; 0 dentro dele.
local function rectDistance(g: Gruta, p: Vector3): number
	local dx = math.max(math.abs(p.X - g.center.X) - g.halfX, 0)
	local dz = math.max(math.abs(p.Z - g.center.Z) - g.halfZ, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- Distância (no plano) do ponto ao segmento a-b
local function segmentDistance(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector2.new(b.X - a.X, b.Z - a.Z)
	local ap = Vector2.new(p.X - a.X, p.Z - a.Z)
	local length2 = ab:Dot(ab)
	local t = if length2 > 0 then math.clamp(ap:Dot(ab) / length2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

-- Gruta dona da boca neste ponto (a ponta de uma garganta), ou nil
local function grutaAt(grutas: { Gruta }, point: Vector3): Gruta?
	for _, g in grutas do
		for _, mouth in g.mouths do
			if flatDistance(mouth.position, point) < 2 then
				return g
			end
		end
	end
	return nil
end

function CavernPath.build(built: CavernBuilder.BuiltCavern): Guide
	local byCell: { [string]: Gruta } = {}
	for _, g in built.grutas do
		byCell[key(g.center)] = g
	end
	-- vizinho do outro lado de uma boca (as grutas ficam no meio das células)
	local function neighbor(g: Gruta, mouth: Mouth): Gruta?
		return byCell[key(g.center + mouth.outward * Caverns.cellSize)]
	end
	local function mouthToward(g: Gruta, other: Gruta): Mouth?
		for _, mouth in g.mouths do
			if neighbor(g, mouth) == other then
				return mouth
			end
		end
		return nil
	end

	local arena = built.arena
	local guide: Guide = {
		grutas = built.grutas,
		goal = built.portal,
		arenaCenter = if arena then arena.center else nil,
		arenaRadius = if arena then arena.halfX else 0,
		dist = {},
		exit = {},
		links = {},
	}
	local queue: { Gruta } = {}
	if built.portal then
		guide.dist[built.portal] = 0
		table.insert(queue, built.portal)
	elseif arena then
		-- andar 5: as grutas com boca sem vizinho (a da Antecâmara, para a garganta da arena) estão a 1 do destino
		for _, g in built.grutas do
			for _, mouth in g.mouths do
				if not neighbor(g, mouth) then
					guide.dist[g] = 1
					guide.exit[g] = mouth
					table.insert(queue, g)
				end
			end
		end
	end
	local head = 1
	while head <= #queue do
		local g = queue[head]
		head += 1
		for _, mouth in g.mouths do
			local other = neighbor(g, mouth)
			if other and guide.dist[other] == nil then
				guide.dist[other] = guide.dist[g] + 1
				local back = mouthToward(other, g)
				if back then
					guide.exit[other] = back
				end
				table.insert(queue, other)
			end
		end
	end
	for _, garganta in built.gargantas do
		table.insert(guide.links, {
			a = grutaAt(built.grutas, garganta.from),
			b = grutaAt(built.grutas, garganta.to),
			pa = garganta.from,
			pb = garganta.to,
		})
	end
	-- Segredo: a Gruta Esquecida fica uma gruta além da vizinha (sai pela Vereda); a Vereda conta como garganta
	local secret = built.secret
	if secret then
		local anchorDist = guide.dist[secret.anchor]
		if anchorDist then
			guide.dist[secret.gruta] = anchorDist + 1
			guide.exit[secret.gruta] = secret.entrance
		end
		table.insert(guide.links, {
			a = secret.anchor,
			b = secret.gruta,
			pa = secret.mouth.position,
			pb = secret.entrance.position,
		})
	end
	return guide
end

-- Para onde a Bússola aponta a partir de `position`: o ponto, quantas grutas faltam e o destino. nil = nada (na
-- arena, ou fora do caminho conhecido).
function CavernPath.guide(guide: Guide, position: Vector3): (Vector3?, number?, Goal?)
	local goalName: Goal = if guide.goal then "Portal" else "Arena"
	local arenaCenter = guide.arenaCenter
	if arenaCenter and flatDistance(position, arenaCenter) < guide.arenaRadius + 4 then
		return nil, nil, nil
	end
	local inside: Gruta? = nil
	for _, g in guide.grutas do
		if rectDistance(g, position) == 0 then
			inside = g
			break
		end
	end
	if not inside then
		-- numa garganta: a ponta do lado mais perto do destino (a arena conta como 0)
		for _, link in guide.links do
			if segmentDistance(position, link.pa, link.pb) <= GARGANTA_REACH then
				local da = if link.a then guide.dist[link.a] else 0
				local db = if link.b then guide.dist[link.b] else 0
				if da ~= nil and db ~= nil then
					if da <= db then
						return link.pa, da, goalName
					end
					return link.pb, db, goalName
				end
			end
		end
		-- recanto de parede: a gruta mais próxima
		local best = math.huge
		for _, g in guide.grutas do
			local d = rectDistance(g, position)
			if d < best then
				best, inside = d, g
			end
		end
	end
	if not inside then
		return nil, nil, nil
	end
	local steps = guide.dist[inside]
	if steps == nil then
		return nil, nil, nil
	end
	if steps == 0 then
		return inside.center, 0, goalName
	end
	local exit = guide.exit[inside]
	if not exit then
		return nil, nil, nil
	end
	return exit.position, steps, goalName
end

return table.freeze(CavernPath)
