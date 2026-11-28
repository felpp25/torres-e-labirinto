--!strict
-- Caverna em Terrain de um andar (Torre 1; Guia de Designer, seção 5, fase 4 da Torre 1; Balance/Caverns > terrain).
-- Cada gruta, garganta e a arena são uma forma de AR; a rocha é só uma casca de `shell` studs em volta delas (o resto do
-- mundo continua vazio: menos voxels para gerar, guardar e mandar para os clientes). Chão plano no retângulo útil,
-- paredes irregulares (para fora na base, avançando para dentro só acima de 10 studs) e teto em cúpula com ruído.
-- Tudo sai da semente do andar: o wipe refaz a mesma caverna. `clear` apaga a caverna quando o andar acaba.
--
-- Regra medida no Studio (scripts/lobby1-terreno.luau): na rocha, a superfície fica em centro da célula + ocupação × 4,
-- então ocupação = distância para dentro da rocha ÷ 4. Regiões precisam estar na grade de 4 studs (fora dela o
-- WriteVoxels não grava e não dá erro).

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)
local CavernBuilder = require(script.Parent.CavernBuilder)

export type Handle = { regions: { Region3 } }

local RES = 4
local Terrain = workspace.Terrain
local noise, abs, min, max, clamp, sqrt = math.noise, math.abs, math.min, math.max, math.clamp, math.sqrt
local ROCK, BASALT, GROUND, MUD, AIR =
	Enum.Material.Rock, Enum.Material.Basalt, Enum.Material.Ground, Enum.Material.Mud, Enum.Material.Air

-- de onde veio a margem que decidiu a célula (escolhe o material)
local FLOOR, WALL, CEILING = 1, 2, 3

type MarginFn = (x: number, y: number, z: number) -> (number, number)
type Feature = { lo: Vector3, hi: Vector3, margin: MarginFn }

local CavernTerrain = {}

local function smin(a: number, b: number, k: number): number
	local h = max(k - abs(a - b), 0) / k
	return min(a, b) - h * h * k * 0.25
end

-- Deslocamento da parede (positivo = para fora do retângulo útil) ao longo dela (`t`) e na altura `h` do chão.
local function wallOffset(t: number, h: number, s: number, outMax: number): number
	local T = Caverns.terrain
	local base = clamp(noise(t / 17 + s, s * 1.7, 0.31) + 0.5, 0, 1)
	local off = -T.wallIn + (max(outMax, 0) + T.wallIn) * base
	if h > 3 then
		off += noise(t / 6 + s, h / 6, s + 2.9) * 1.5
	end
	if h > T.overhangFrom then
		local k = clamp((h - T.overhangFrom) / 20, 0, 1)
		off -= T.overhang * k * clamp(noise(t / 9 - s, h / 9, s + 5.3) + 0.6, 0, 1)
	end
	return off
end

-- Altura do teto (acima do chão) da gruta em (x, z): cúpula mais alta no meio, mais baixa na borda, com ruído.
function CavernTerrain.ceilingAt(gruta: CavernBuilder.Gruta, x: number, z: number, seed: number): number
	local ceil = Caverns.terrain.ceilings[gruta.kind]
	local s = (seed % 997) * 0.173 + gruta.index * 3.1
	local rel = min(max(abs(x - gruta.center.X) / gruta.halfX, abs(z - gruta.center.Z) / gruta.halfZ), 1)
	return ceil[2] - (ceil[2] - ceil[1]) * rel * rel + noise(x / 28 + s, z / 28, s) * Caverns.terrain.ceilingNoise
end

-- Teto da arena (o mesmo desenho, em volta do centro)
function CavernTerrain.arenaCeilingAt(center: Vector3, radius: number, x: number, z: number, seed: number): number
	local ceil = Caverns.terrain.arenaCeiling
	local s = (seed % 991) * 0.211
	local rel = min(Vector2.new(x - center.X, z - center.Z).Magnitude / radius, 1)
	return ceil[2] - (ceil[2] - ceil[1]) * rel * rel + noise(x / 30 + s, z / 30, s) * Caverns.terrain.ceilingNoise
end

local function snapLo(v: Vector3): Vector3
	return Vector3.new(math.floor(v.X / RES) * RES, math.floor(v.Y / RES) * RES, math.floor(v.Z / RES) * RES)
end

local function snapHi(v: Vector3): Vector3
	return Vector3.new(math.ceil(v.X / RES) * RES, math.ceil(v.Y / RES) * RES, math.ceil(v.Z / RES) * RES)
end

local function roomFeature(gruta: CavernBuilder.Gruta, seed: number): Feature
	local T = Caverns.terrain
	local cx, cz, floorY = gruta.center.X, gruta.center.Z, gruta.center.Y
	local hx, hz = gruta.halfX, gruta.halfZ
	-- quanto cada parede pode ir para fora: até a célula menos 4 (nunca encosta na gruta vizinha)
	local cellHalf = Caverns.cellSize / 2
	local outX = min(T.wallOut, cellHalf - hx - 4)
	local outZ = min(T.wallOut, cellHalf - hz - 4)
	if gruta.role == "Entrada" and #gruta.mouths == 1 and gruta.mouths[1].gate == gruta.mouths[1].position then
		outX, outZ = T.wallOut, T.wallOut -- Antecâmara do andar 5 (fora da grade)
	end
	local s = (seed % 997) * 0.173 + gruta.index * 3.1
	local sides = { s + 1.1, s + 2.3, s + 3.7, s + 4.9 } -- E, W, S, N
	local ceil = T.ceilings[gruta.kind]
	local lowCeiling = ceil[1] - T.overhang - T.ceilingNoise - 6
	local reach = max(outX, outZ) + T.shell + 2
	local margin = function(x: number, y: number, z: number): (number, number)
		local dx, dz = x - cx, z - cz
		local h = y - floorY
		local adx, adz = abs(dx), abs(dz)
		-- miolo da gruta: ar sem precisar de ruído
		if adx < hx - 14 and adz < hz - 14 and h > 6 and h < lowCeiling then
			return 6, WALL
		end
		local offX = wallOffset(z, h, if dx >= 0 then sides[1] else sides[2], outX)
		local offZ = wallOffset(x, h, if dz >= 0 then sides[3] else sides[4], outZ)
		local walls = smin(hx + offX - adx, hz + offZ - adz, 10)
		local rel = min(max(adx / hx, adz / hz), 1)
		local ceilingH = ceil[2] - (ceil[2] - ceil[1]) * rel * rel + noise(x / 28 + s, z / 28, s) * T.ceilingNoise
		local top = ceilingH - h
		local m, part = h, FLOOR
		if walls < m then
			m, part = walls, WALL
		end
		if top < m then
			m, part = top, CEILING
		end
		return m, part
	end
	local hiY = floorY + ceil[2] + T.ceilingNoise + T.shell + 2
	return {
		lo = snapLo(Vector3.new(cx - hx - reach, floorY - T.shell - 2, cz - hz - reach)),
		hi = snapHi(Vector3.new(cx + hx + reach, hiY, cz + hz + reach)),
		margin = margin,
	}
end

local function corridorFeature(g: CavernBuilder.Garganta, seed: number): Feature
	local T = Caverns.terrain
	local from, to = g.from, g.to
	local floorY = from.Y
	local alongX = abs(to.X - from.X) > abs(to.Z - from.Z)
	local a0 = if alongX then min(from.X, to.X) else min(from.Z, to.Z)
	local b0 = if alongX then max(from.X, to.X) else max(from.Z, to.Z)
	local lateral = if alongX then from.Z else from.X
	local ext = 8 -- entra um pouco nas grutas para emendar sem fresta
	local halfW = Caverns.gargantaWidth / 2
	local height = T.gargantaHeight
	local s = (seed % 983) * 0.191 + a0 * 0.013
	local margin = function(x: number, y: number, z: number): (number, number)
		local t = if alongX then x else z
		local l = if alongX then z else x
		local h = y - floorY
		local ends = min(t - (a0 - ext), (b0 + ext) - t)
		local side = halfW + 0.6 + noise(t / 8 + s, h / 8, s) * 1.6 - abs(l - lateral)
		local top = height + noise(t / 10, s, l / 10) * 2.5 - h
		local m, part = h, FLOOR
		if side < m then
			m, part = side, WALL
		end
		if top < m then
			m, part = top, CEILING
		end
		if ends < m then
			m, part = ends, WALL
		end
		return m, part
	end
	local pad = halfW + T.shell + 4
	local lo = if alongX
		then Vector3.new(a0 - ext - T.shell, floorY - T.shell - 2, lateral - pad)
		else Vector3.new(lateral - pad, floorY - T.shell - 2, a0 - ext - T.shell)
	local hi = if alongX
		then Vector3.new(b0 + ext + T.shell, floorY + height + T.shell + 4, lateral + pad)
		else Vector3.new(lateral + pad, floorY + height + T.shell + 4, b0 + ext + T.shell)
	return { lo = snapLo(lo), hi = snapHi(hi), margin = margin }
end

local function arenaFeature(center: Vector3, radius: number, seed: number): Feature
	local T = Caverns.terrain
	local cx, cz, floorY = center.X, center.Z, center.Y
	local s = (seed % 991) * 0.211
	local ceil = T.arenaCeiling
	local lowCeiling = ceil[1] - T.overhang - T.ceilingNoise - 6
	local margin = function(x: number, y: number, z: number): (number, number)
		local dx, dz = x - cx, z - cz
		local h = y - floorY
		local r = sqrt(dx * dx + dz * dz)
		if r < radius - 16 and h > 6 and h < lowCeiling then
			return 6, WALL
		end
		local angle = math.atan2(dz, dx)
		local walls = radius + wallOffset(angle * radius, h, s + 0.7, T.wallOut) - r
		local rel = min(r / radius, 1)
		local top = ceil[2] - (ceil[2] - ceil[1]) * rel * rel + noise(x / 30 + s, z / 30, s) * T.ceilingNoise - h
		local m, part = h, FLOOR
		if walls < m then
			m, part = walls, WALL
		end
		if top < m then
			m, part = top, CEILING
		end
		return m, part
	end
	local reach = radius + T.wallOut + T.shell + 2
	return {
		lo = snapLo(Vector3.new(cx - reach, floorY - T.shell - 2, cz - reach)),
		hi = snapHi(Vector3.new(cx + reach, floorY + ceil[2] + T.ceilingNoise + T.shell + 2, cz + reach)),
		margin = margin,
	}
end

local function overlaps(a: Feature, lo: Vector3, hi: Vector3): boolean
	return a.lo.X < hi.X and a.hi.X > lo.X and a.lo.Y < hi.Y and a.hi.Y > lo.Y and a.lo.Z < hi.Z and a.hi.Z > lo.Z
end

local function materialFor(part: number, x: number, y: number, z: number): Enum.Material
	local m = noise(x / 22, y / 22, z / 22)
	if part == FLOOR then
		-- terra com manchas de lama (manchas de rocha no chão pareciam poças roxas no playtest de 28/11)
		return if m > 0.28 then MUD else GROUND
	elseif part == CEILING then
		return if m > -0.1 then BASALT else ROCK
	end
	return if m > 0.2 then BASALT else ROCK
end

-- Escreve uma região (fatias de 16 células em X) com a casca de todas as formas que a tocam.
local function writeRegion(lo: Vector3, hi: Vector3, features: { Feature }, budget: { last: number, yield: boolean })
	local shell = Caverns.terrain.shell
	local nearby: { MarginFn } = {}
	for _, f in features do
		if overlaps(f, lo, hi) then
			table.insert(nearby, f.margin)
		end
	end
	local nx, ny, nz = (hi.X - lo.X) // RES, (hi.Y - lo.Y) // RES, (hi.Z - lo.Z) // RES
	local slice = 16
	for x0 = 0, nx - 1, slice do
		local count = min(slice, nx - x0)
		local materials: { { { Enum.Material } } } = table.create(count)
		local occupancies: { { { number } } } = table.create(count)
		for i = 1, count do
			local x = lo.X + (x0 + i - 1) * RES + RES / 2
			local mx: { { Enum.Material } } = table.create(ny)
			local ox: { { number } } = table.create(ny)
			for j = 1, ny do
				local y = lo.Y + (j - 1) * RES + RES / 2
				local my: { Enum.Material } = table.create(nz)
				local oy: { number } = table.create(nz)
				for k = 1, nz do
					local z = lo.Z + (k - 1) * RES + RES / 2
					local best, part = -math.huge, WALL
					for _, fn in nearby do
						local m, p = fn(x, y, z)
						if m > best then
							best, part = m, p
						end
						if best > 0 then
							break
						end
					end
					local depth = -best
					if depth > 0 and depth < shell then
						my[k], oy[k] = materialFor(part, x, y, z), clamp(depth / RES, 0, 1)
					else
						my[k], oy[k] = AIR, 0
					end
				end
				mx[j], ox[j] = my, oy
			end
			materials[i], occupancies[i] = mx, ox
		end
		local region =
			Region3.new(Vector3.new(lo.X + x0 * RES, lo.Y, lo.Z), Vector3.new(lo.X + (x0 + count) * RES, hi.Y, hi.Z))
		Terrain:WriteVoxels(region, RES, materials, occupancies)
		if budget.yield and os.clock() - budget.last > 0.03 then
			task.wait()
			budget.last = os.clock()
		end
	end
end

-- Gera a caverna do andar já construído (CavernBuilder). `yield`: cede o thread a cada ~30 ms (o chamador precisa
-- segurar os jogadores, o chão aparece aos poucos). Devolve o que `clear` apaga depois.
function CavernTerrain.build(built: CavernBuilder.BuiltCavern, seed: number, yield: boolean?): Handle
	local features: { Feature } = {}
	for _, gruta in built.grutas do
		table.insert(features, roomFeature(gruta, seed))
	end
	for _, g in built.gargantas do
		table.insert(features, corridorFeature(g, seed))
	end
	local arena = built.arena
	if arena then
		table.insert(features, arenaFeature(arena.center, arena.halfX, seed))
	end
	local budget = { last = os.clock(), yield = yield == true }
	local regions: { Region3 } = {}
	for _, f in features do
		writeRegion(f.lo, f.hi, features, budget)
		table.insert(regions, Region3.new(f.lo, f.hi))
	end
	return { regions = regions }
end

-- Apaga a caverna do andar (as mesmas regiões que o build escreveu).
function CavernTerrain.clear(handle: Handle)
	for _, region in handle.regions do
		Terrain:FillBlock(region.CFrame, region.Size, AIR)
	end
end

return table.freeze(CavernTerrain)
