--!strict
-- Layout de um andar em CAVERNA (Torre 1 nova; Balance/Caverns, Guia de Designer, seção 5). Só dados, sem peças:
-- a mesma semente dá sempre o mesmo andar (o wipe refaz o andar igual).
-- Grade de células (7 × 7). Caminho principal = Entrada + N grutas de combate, a última é a Gruta do Portal (passeio
-- aleatório sem repetir célula, com retrocesso). Ramos = uma gruta de combate presa a uma gruta do meio do caminho.
-- Cada ligação vira uma boca no meio da parede das duas grutas e uma garganta entre elas (CavernBuilder).

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)

-- "N" (-z), "S" (+z), "E" (+x), "W" (-x). Declarado como string: o laço sobre a lista alarga o tipo literal.
export type Dir = string
export type Role = "Entrada" | "Caminho" | "Ramo" | "Portal"

export type GrutaPlan = {
	index: number,
	kind: Caverns.GrutaKind,
	role: Role,
	pathIndex: number?, -- posição no caminho (1 = primeira gruta de combate); nil na Entrada e nos ramos
	x: number, -- célula
	y: number,
	longAxis: "X" | "Z", -- eixo do comprimento (`z` do tamanho): o da ligação de chegada (só muda algo na Longa)
	links: { [Dir]: boolean },
}

export type CavernPlan = {
	seed: number,
	floorNumber: number,
	grutas: { GrutaPlan },
	pathCount: number, -- grutas de combate no caminho (com a do Portal)
}

local DIRS: { Dir } = { "N", "S", "E", "W" }
local STEP: { [Dir]: { number } } = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }
local OPPOSITE: { [Dir]: Dir } = { N = "S", S = "N", E = "W", W = "E" }
-- Ordem fixa do sorteio dos tamanhos (a ordem de um dicionário não é garantida: mesma semente, mesmo andar)
local KIND_ORDER: { Caverns.GrutaKind } = { "P", "M", "Longa", "G" }

local CavernGenerator = {}

local function key(x: number, y: number): string
	return `{x},{y}`
end

local function inside(x: number, y: number): boolean
	return x >= 0 and y >= 0 and x < Caverns.gridSize and y < Caverns.gridSize
end

local function shuffled(rng: Random): { Dir }
	local list = table.clone(DIRS)
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

local function pickKind(rng: Random, weights: { [Caverns.GrutaKind]: number }): Caverns.GrutaKind
	local total = 0
	for _, kind: Caverns.GrutaKind in KIND_ORDER do
		total += weights[kind] or 0
	end
	local roll = rng:NextNumber() * total
	for _, kind: Caverns.GrutaKind in KIND_ORDER do
		roll -= weights[kind] or 0
		if roll < 0 then
			return kind
		end
	end
	return "P"
end

-- Passeio aleatório de `length` células sem repetir, com retrocesso (nil se não couber a partir de `start`).
local function walk(rng: Random, start: { number }, length: number): { { number } }?
	local path = { start }
	local used = { [key(start[1], start[2])] = true }
	local budget = 2000 -- passos de retrocesso: na grade 7 × 7 um caminho de até 9 sempre cabe bem antes disso
	local function extend(): boolean
		if #path == length then
			return true
		end
		budget -= 1
		if budget <= 0 then
			return false
		end
		local last = path[#path]
		for _, dir in shuffled(rng) do
			local nx, ny = last[1] + STEP[dir][1], last[2] + STEP[dir][2]
			local k = key(nx, ny)
			if inside(nx, ny) and not used[k] then
				used[k] = true
				table.insert(path, { nx, ny })
				if extend() then
					return true
				end
				table.remove(path)
				used[k] = nil
			end
		end
		return false
	end
	return if extend() then path else nil
end

local function dirBetween(a: { number }, b: { number }): Dir
	for _, dir in DIRS do
		if a[1] + STEP[dir][1] == b[1] and a[2] + STEP[dir][2] == b[2] then
			return dir
		end
	end
	error("células não vizinhas")
end

local function axisOf(dir: Dir): "X" | "Z"
	return if dir == "N" or dir == "S" then "Z" else "X"
end

local function tryGenerate(rng: Random, seed: number, floorNumber: number): CavernPlan?
	local rule = Caverns.floors[math.clamp(floorNumber, 1, #Caverns.floors)]
	local combat = rng:NextInteger(rule.path[1], rule.path[2])
	local start = { rng:NextInteger(0, Caverns.gridSize - 1), rng:NextInteger(0, Caverns.gridSize - 1) }
	local cells = walk(rng, start, combat + 1)
	if not cells then
		return nil
	end

	local grutas: { GrutaPlan } = {}
	local byCell: { [string]: GrutaPlan } = {}
	local function add(cell: { number }, kind: Caverns.GrutaKind, role: Role, pathIndex: number?, fromDir: Dir?)
		local gruta: GrutaPlan = {
			index = #grutas + 1,
			kind = kind,
			role = role,
			pathIndex = pathIndex,
			x = cell[1],
			y = cell[2],
			longAxis = if fromDir then axisOf(fromDir) else "Z",
			links = {},
		}
		table.insert(grutas, gruta)
		byCell[key(cell[1], cell[2])] = gruta
		return gruta
	end
	local function link(a: GrutaPlan, b: GrutaPlan, dir: Dir)
		a.links[dir] = true
		b.links[OPPOSITE[dir]] = true
	end

	local previous = add(cells[1], "Entrada", "Entrada", nil, nil)
	for i = 2, #cells do
		local dir = dirBetween(cells[i - 1], cells[i])
		local isPortal = i == #cells
		local kind: Caverns.GrutaKind = if isPortal then "Portal" else pickKind(rng, rule.weights)
		local gruta = add(cells[i], kind, if isPortal then "Portal" else "Caminho", i - 1, dir)
		link(previous, gruta, dir)
		previous = gruta
	end

	-- Ramos: presos a grutas do meio do caminho (nem a Entrada nem a do Portal), em células livres vizinhas
	local branches = rng:NextInteger(rule.branches[1], rule.branches[2])
	local anchors: { GrutaPlan } = {}
	for _, gruta in grutas do
		if gruta.role == "Caminho" then
			table.insert(anchors, gruta)
		end
	end
	for _ = 1, branches do
		local placed = false
		for _ = 1, 20 do
			local anchor = anchors[rng:NextInteger(1, #anchors)]
			for _, dir in shuffled(rng) do
				local nx, ny = anchor.x + STEP[dir][1], anchor.y + STEP[dir][2]
				if inside(nx, ny) and not byCell[key(nx, ny)] then
					local branch = add({ nx, ny }, pickKind(rng, rule.weights), "Ramo", nil, dir)
					link(anchor, branch, dir)
					placed = true
					break
				end
			end
			if placed then
				break
			end
		end
		if not placed then
			return nil
		end
	end

	return { seed = seed, floorNumber = floorNumber, grutas = grutas, pathCount = combat }
end

-- Andar `floorNumber` (1 a 4) a partir da semente.
function CavernGenerator.generate(seed: number, floorNumber: number): CavernPlan
	local rng = Random.new(seed)
	for _ = 1, Caverns.maxAttempts do
		local plan = tryGenerate(rng, seed, floorNumber)
		if plan then
			return plan
		end
	end
	error(`CavernGenerator: semente {seed} não gerou um andar em {Caverns.maxAttempts} tentativas`)
end

-- Confere as regras do guia: quantidades, uma gruta por célula, ligações nos dois lados e tudo alcançável a partir
-- da Entrada. Devolve (ok, problemas).
function CavernGenerator.validate(plan: CavernPlan): (boolean, { string })
	local problems: { string } = {}
	local rule = Caverns.floors[math.clamp(plan.floorNumber, 1, #Caverns.floors)]
	local byCell: { [string]: GrutaPlan } = {}
	local entrances, portals, path, branches = 0, 0, 0, 0
	for _, gruta in plan.grutas do
		local k = key(gruta.x, gruta.y)
		if byCell[k] then
			table.insert(problems, `duas grutas na célula {k}`)
		end
		byCell[k] = gruta
		if not inside(gruta.x, gruta.y) then
			table.insert(problems, `gruta fora da grade em {k}`)
		end
		if gruta.role == "Entrada" then
			entrances += 1
		elseif gruta.role == "Portal" then
			portals += 1
			path += 1
		elseif gruta.role == "Caminho" then
			path += 1
		else
			branches += 1
		end
	end
	if entrances ~= 1 or portals ~= 1 then
		table.insert(problems, `entradas {entrances}, portais {portals}`)
	end
	if path < rule.path[1] or path > rule.path[2] or path ~= plan.pathCount then
		table.insert(problems, `{path} grutas no caminho (regra {rule.path[1]}-{rule.path[2]})`)
	end
	if branches < rule.branches[1] or branches > rule.branches[2] then
		table.insert(problems, `{branches} ramos (regra {rule.branches[1]}-{rule.branches[2]})`)
	end
	for _, gruta in plan.grutas do
		for dir in gruta.links do
			local other = byCell[key(gruta.x + STEP[dir][1], gruta.y + STEP[dir][2])]
			if not other or not other.links[OPPOSITE[dir]] then
				table.insert(problems, `ligação sem par em {gruta.x},{gruta.y} {dir}`)
			end
		end
	end
	-- alcance a partir da Entrada
	local start: GrutaPlan? = nil
	for _, gruta in plan.grutas do
		if gruta.role == "Entrada" then
			start = gruta
		end
	end
	if start then
		local seen = { [start] = true }
		local queue = { start }
		while #queue > 0 do
			local gruta = table.remove(queue, 1) :: GrutaPlan
			for dir in gruta.links do
				local other = byCell[key(gruta.x + STEP[dir][1], gruta.y + STEP[dir][2])]
				if other and not seen[other] then
					seen[other] = true
					table.insert(queue, other)
				end
			end
		end
		for _, gruta in plan.grutas do
			if not seen[gruta] then
				table.insert(problems, `gruta {gruta.index} inalcançável`)
			end
		end
	end
	return #problems == 0, problems
end

-- Mapa em texto para o Output (debug do guia): E = Entrada, P = Portal, número = posição no caminho, r = ramo.
function CavernGenerator.debugMap(plan: CavernPlan): string
	local byCell: { [string]: GrutaPlan } = {}
	for _, gruta in plan.grutas do
		byCell[key(gruta.x, gruta.y)] = gruta
	end
	local lines: { string } = {}
	for y = 0, Caverns.gridSize - 1 do
		local row: { string } = {}
		for x = 0, Caverns.gridSize - 1 do
			local gruta = byCell[key(x, y)]
			local mark = if not gruta
				then "."
				elseif gruta.role == "Entrada" then "E"
				elseif gruta.role == "Portal" then "P"
				elseif gruta.role == "Ramo" then "r"
				else tostring(gruta.pathIndex)
			local size = if gruta
					and gruta.role ~= "Entrada"
					and gruta.role ~= "Portal"
				then string.sub(gruta.kind, 1, 1)
				else " "
			table.insert(row, mark .. size)
		end
		table.insert(lines, table.concat(row, " "))
	end
	return table.concat(lines, "\n")
end

return table.freeze(CavernGenerator)
