--!strict
-- Caverna em Terrain de um andar (Torre 1; Guia de Designer, seção 5, fase 4 da Torre 1; Balance/Caverns > terrain).
-- Cada gruta, garganta e a arena são uma forma de AR; a rocha é só uma casca de `shell` studs em volta delas (o resto do
-- mundo continua vazio: menos voxels para gerar, guardar e mandar para os clientes). Chão plano no retângulo útil,
-- paredes irregulares (para fora na base, avançando para dentro só acima de 10 studs) e teto em cúpula com ruído.
-- Tudo sai da semente do andar: o wipe refaz a mesma caverna. `clear` apaga a caverna quando o andar acaba.
-- Materiais do ambiente do andar (Balance/Caverns > environments): rocha, musgo na base das paredes e no teto, manchas
-- no chão. Poças planejadas pela decoração (gruta.pools) afundam o chão; as de água ficam cheias até rente ao chão.
-- A decoração acha paredes e chão pela MESMA função de distância (`wallHit`), sem raycast: exata e sem esperar a
-- física do Terrain atualizar.
-- Segredo (built.secret): a parede da gruta vizinha fica reta em volta da boca oculta e a Vereda Oculta é um túnel
-- estreito até a Gruta Esquecida. Fechada (Parede Rachada, Cristal Adormecido), a Vereda começa `secret.plug` studs
-- dentro da rocha; `openSecret` reescreve só aquele pedaço com ela aberta.
--
-- Regra medida no Studio (scripts/lobby1-terreno.luau): na rocha, a superfície fica em centro da célula + ocupação × 4,
-- então ocupação = distância para dentro da rocha ÷ 4. Regiões precisam estar na grade de 4 studs (fora dela o
-- WriteVoxels não grava e não dá erro).

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)
local CavernBuilder = require(script.Parent.CavernBuilder)

local RES = 4
local Terrain = workspace.Terrain
local noise, abs, min, max, clamp, sqrt = math.noise, math.abs, math.min, math.max, math.clamp, math.sqrt
local AIR, WATER, MOSS = Enum.Material.Air, Enum.Material.Water, Enum.Material.LeafyGrass
-- Medido em Play (28/11, raycast no chão de uma gruta): com a ocupação = distância ÷ 4, a superfície da rocha fica no
-- zero da função de distância (o chão plano de uma gruta em floorY fica em floorY, 50,00). No modo Edit o raycast logo
-- depois de escrever deu 48,9: não confie nele.
local SURFACE = 0
local WATER_BELOW_FLOOR = 0.25 -- a água das poças fica um pouco abaixo do chão em volta (rente, sem degrau)

-- de onde veio a margem que decidiu a célula (escolhe o material)
local FLOOR, WALL, CEILING = 1, 2, 3

type MarginFn = (x: number, y: number, z: number) -> (number, number)
export type Feature = { lo: Vector3, hi: Vector3, margin: MarginFn }

-- Contexto da geração: ambiente e altura do chão do andar (todas as grutas do andar ficam na mesma altura)
type Context = { env: Caverns.Environment, floorY: number, seed: number }

export type Handle = { regions: { Region3 }, features: { Feature }, ctx: Context }

local CavernTerrain = {}

CavernTerrain.FLOOR_SURFACE = SURFACE -- altura do chão (rocha) em relação ao floorY das grutas
CavernTerrain.WATER_LEVEL = -WATER_BELOW_FLOOR -- altura da água das poças em relação ao floorY

-- Cores dos materiais que só a torre usa (valem para o mundo inteiro; o lobby não usa estes). Chamado uma vez pelo
-- servidor; a cor replica para os clientes.
function CavernTerrain.applyColors()
	for material, color in Caverns.terrainColors do
		Terrain:SetMaterialColor(material, color)
	end
end

-- Profundidade do chão no rio (lava da Ponte dos Poceiros ou o canal das Cisternas) em (x, z): margens em rampa de
-- `riverBank` studs.
local function riverDepth(river: CavernBuilder.River, x: number, z: number): number
	local cfg = Caverns.pieces
	local cross = if river.alongX then z - river.center.Z else x - river.center.X
	local along = if river.alongX then x else z
	-- margens irregulares (com a borda reta, a lava parecia um retângulo)
	local wobble = noise(along / 9, river.center.X * 0.01, river.center.Z * 0.01) * 3
	return river.depth * clamp((river.halfWidth + wobble - abs(cross)) / cfg.riverBank, 0, 1)
end

-- Profundidade do chão afundado pelas poças em (x, z): 0 fora delas; a borda desce em 3 studs (círculo irregular).
local function poolDepth(pools: { CavernBuilder.Pool }, x: number, z: number, s: number): number
	local best = 0
	for _, pool in pools do
		local dx, dz = x - pool.position.X, z - pool.position.Z
		local d = sqrt(dx * dx + dz * dz)
		local r = pool.radius * (1 + noise(dx / 7 + s, dz / 7, s + 0.5) * 0.3)
		if d < r then
			local full = if pool.kind == "Water" then Caverns.decor.waterPoolDepth else Caverns.decor.lavaPoolDepth
			best = max(best, full * clamp((r - d) / 3, 0, 1))
		end
	end
	return best
end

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
	local pools = gruta.pools
	local river = gruta.river
	-- boca oculta da Vereda: a parede fica reta (sem ruído) em volta dela, para a rocha que a tapa ser lisa e plana
	local hidden = gruta.secretMouth
	local flatWall = Caverns.secret.flatWall
	local hiddenDir = if hidden then hidden.dir else ""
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
		if hidden then
			if (hiddenDir == "E" and dx >= 0) or (hiddenDir == "W" and dx < 0) then
				offX *= clamp((abs(dz) - flatWall) / 8, 0, 1)
			elseif (hiddenDir == "S" and dz >= 0) or (hiddenDir == "N" and dz < 0) then
				offZ *= clamp((abs(dx) - flatWall) / 8, 0, 1)
			end
		end
		local walls = smin(hx + offX - adx, hz + offZ - adz, 10)
		local rel = min(max(adx / hx, adz / hz), 1)
		local ceilingH = ceil[2] - (ceil[2] - ceil[1]) * rel * rel + noise(x / 28 + s, z / 28, s) * T.ceilingNoise
		local top = ceilingH - h
		local m, part = h, FLOOR
		if #pools > 0 then
			m += poolDepth(pools, x, z, s)
		end
		if river then
			m += riverDepth(river, x, z)
		end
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

-- Vereda Oculta: túnel estreito e reto da boca oculta (na parede da gruta vizinha) até a boca da Gruta Esquecida.
-- Lê `secret.open` a cada chamada: fechada, começa `plug` studs dentro da rocha (a parede continua inteira).
local function veredaFeature(secret: CavernBuilder.Secret, seed: number): Feature
	local T = Caverns.terrain
	local cfg = Caverns.secret
	local p0 = secret.mouth.position
	local d = secret.mouth.outward
	local length = (secret.entrance.position - p0):Dot(d)
	local floorY = p0.Y
	local alongX = abs(d.X) > 0.5
	local halfW = cfg.veredaWidth / 2
	local height = cfg.veredaHeight
	local ext = 8
	local s = (seed % 971) * 0.157 + p0.X * 0.011 + p0.Z * 0.007
	local margin = function(x: number, y: number, z: number): (number, number)
		local rel = Vector3.new(x - p0.X, 0, z - p0.Z)
		local t = rel:Dot(d)
		local l = if alongX then z - p0.Z else x - p0.X
		local h = y - floorY
		local startAt = if secret.open then -ext else cfg.plug
		local ends = min(t - startAt, (length + ext) - t)
		local side = halfW + 0.4 + noise(t / 7 + s, h / 7, s) * 1.2 - abs(l)
		local top = height + noise(t / 9, s, l / 9) * 1.5 - h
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
	local a = p0 - d * (ext + T.shell)
	local b = p0 + d * (length + ext + T.shell)
	local pad = halfW + T.shell + 4
	local side = if alongX then Vector3.zAxis else Vector3.xAxis
	local lo = Vector3.new(min(a.X, b.X), floorY - T.shell - 2, min(a.Z, b.Z)) - side * pad
	local hi = Vector3.new(max(a.X, b.X), floorY + height + T.shell + 4, max(a.Z, b.Z)) + side * pad
	return { lo = snapLo(lo), hi = snapHi(hi), margin = margin }
end

local function arenaFeature(center: Vector3, radius: number, seed: number, pools: { CavernBuilder.Pool }): Feature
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
		if #pools > 0 then
			m += poolDepth(pools, x, z, s)
		end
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

local function materialFor(part: number, x: number, y: number, z: number, ctx: Context): Enum.Material
	local env = ctx.env
	local m = noise(x / 22, y / 22, z / 22)
	if part == FLOOR then
		-- manchas do material secundário (manchas de rocha no chão pareciam poças roxas no playtest de 28/11: o chão é
		-- sempre terra, lama ou crosta de lava)
		return if m > 0.6 - env.floorSecondary * 1.1 then env.floor[2] else env.floor[1]
	end
	if env.mossWalls > 0 then
		local moss = noise(x / 14 + 5.3, y / 14, z / 14 - 2.1)
		local h = y - ctx.floorY
		if part == WALL and h < 10 + m * 4 and moss > 0.35 - env.mossWalls * 0.6 then
			return MOSS
		elseif part == CEILING and moss > 0.45 - env.mossWalls * 0.5 then
			return MOSS
		end
	end
	if part == CEILING then
		return if m > -0.1 then env.ceiling[2] else env.ceiling[1]
	end
	return if m > 0.2 then env.wall[2] else env.wall[1]
end

-- Escreve uma região (fatias de 16 células em X) com a casca de todas as formas que a tocam.
local function writeRegion(
	lo: Vector3,
	hi: Vector3,
	features: { Feature },
	ctx: Context,
	budget: { last: number, yield: boolean }
)
	local shell = Caverns.terrain.shell
	local nearby: { MarginFn } = {}
	for _, f in features do
		if overlaps(f, lo, hi) then
			table.insert(nearby, f.margin)
		end
	end
	local nx, ny, nz = (hi.X - lo.X) // RES, (hi.Y - lo.Y) // RES, (hi.Z - lo.Z) // RES
	-- fatias de colunas em X; aos poucos, fatias menores (uma fatia de 16 numa gruta G passava de 100 ms)
	local slice = if budget.yield then 6 else 16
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
						my[k], oy[k] = materialFor(part, x, y, z, ctx), clamp(depth / RES, 0, 1)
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
		if budget.yield and os.clock() - budget.last > 0.02 then
			task.wait()
			budget.last = os.clock()
		end
	end
end

-- Enche de água a parte afundada de cada poça de água (só células de ar; a superfície fica em floorY − 0,9).
local function fillWater(pools: { CavernBuilder.Pool }, floorY: number, s: number)
	local level = floorY - WATER_BELOW_FLOOR
	for _, pool in pools do
		if pool.kind ~= "Water" then
			continue
		end
		local r = pool.radius * 1.35 + 4
		local p = pool.position
		local lo = snapLo(Vector3.new(p.X - r, floorY - 8, p.Z - r))
		local hi = snapHi(Vector3.new(p.X + r, floorY + 2, p.Z + r))
		local region = Region3.new(lo, hi)
		local materials, occupancies = Terrain:ReadVoxels(region, RES)
		local size = materials.Size
		local only = { pool }
		for i = 1, size.X do
			local x = lo.X + (i - 1) * RES + RES / 2
			for k = 1, size.Z do
				local z = lo.Z + (k - 1) * RES + RES / 2
				if poolDepth(only, x, z, s) > 0.3 then
					for j = 1, size.Y do
						local bottom = lo.Y + (j - 1) * RES
						if materials[i][j][k] == AIR and bottom < level then
							materials[i][j][k] = WATER
							occupancies[i][j][k] = clamp((level - bottom) / RES, 0, 1)
						end
					end
				end
			end
		end
		Terrain:WriteVoxels(region, RES, materials, occupancies)
	end
end

-- Enche de água o leito do canal das Cisternas (só células de ar abaixo do nível da água, como nas poças).
local function fillChannel(gruta: CavernBuilder.Gruta, river: CavernBuilder.River)
	local level = gruta.center.Y + Caverns.hazards.channelWaterLevel
	local c = river.center
	local half = Vector3.new(
		if river.alongX then river.halfLength else river.halfWidth + 4,
		0,
		if river.alongX then river.halfWidth + 4 else river.halfLength
	)
	local lo = snapLo(Vector3.new(c.X - half.X, level - river.depth - 6, c.Z - half.Z))
	local hi = snapHi(Vector3.new(c.X + half.X, level + 2, c.Z + half.Z))
	local region = Region3.new(lo, hi)
	local materials, occupancies = Terrain:ReadVoxels(region, RES)
	local size = materials.Size
	for i = 1, size.X do
		local x = lo.X + (i - 1) * RES + RES / 2
		for k = 1, size.Z do
			local z = lo.Z + (k - 1) * RES + RES / 2
			if riverDepth(river, x, z) > 0.3 then
				for j = 1, size.Y do
					local bottom = lo.Y + (j - 1) * RES
					if materials[i][j][k] == AIR and bottom < level then
						materials[i][j][k] = WATER
						occupancies[i][j][k] = clamp((level - bottom) / RES, 0, 1)
					end
				end
			end
		end
	end
	Terrain:WriteVoxels(region, RES, materials, occupancies)
end

-- Gera a caverna do andar já construído (CavernBuilder), com os materiais do ambiente `env`. `yield`: cede o thread a
-- cada ~30 ms (o chamador precisa segurar os jogadores, o chão aparece aos poucos). Devolve o que `clear` apaga depois
-- e o que a decoração usa para achar paredes (`wallHit`).
function CavernTerrain.build(
	built: CavernBuilder.BuiltCavern,
	seed: number,
	env: Caverns.Environment,
	yield: boolean?
): Handle
	local features: { Feature } = {}
	for _, gruta in built.grutas do
		table.insert(features, roomFeature(gruta, seed))
	end
	for _, g in built.gargantas do
		table.insert(features, corridorFeature(g, seed))
	end
	local arena = built.arena
	if arena then
		table.insert(features, arenaFeature(arena.center, arena.halfX, seed, built.arenaPools))
	end
	local secret = built.secret
	if secret then
		table.insert(features, veredaFeature(secret, seed))
	end
	local ctx: Context = { env = env, floorY = built.entrance.center.Y, seed = seed }
	local budget = { last = os.clock(), yield = yield == true }
	local regions: { Region3 } = {}
	for _, f in features do
		writeRegion(f.lo, f.hi, features, ctx, budget)
		table.insert(regions, Region3.new(f.lo, f.hi))
	end
	for _, gruta in built.grutas do
		if #gruta.pools > 0 then
			fillWater(gruta.pools, gruta.center.Y, (seed % 997) * 0.173 + gruta.index * 3.1)
		end
		local river = gruta.river
		if river and river.kind == "Water" then
			fillChannel(gruta, river)
		end
	end
	return { regions = regions, features = features, ctx = ctx }
end

-- Abre a boca oculta (Parede Rachada, Cristal Adormecido): marca a Vereda como aberta e reescreve só a rocha que a
-- tapava (a mesma conta do build, então a parede em volta não muda).
function CavernTerrain.openSecret(handle: Handle, secret: CavernBuilder.Secret)
	if secret.open then
		return
	end
	secret.open = true
	local T = Caverns.terrain
	local cfg = Caverns.secret
	local p0 = secret.mouth.position
	local d = secret.mouth.outward
	local alongX = abs(d.X) > 0.5
	local side = if alongX then Vector3.zAxis else Vector3.xAxis
	local pad = cfg.veredaWidth / 2 + T.shell + 4
	local a = p0 - d * 14
	local b = p0 + d * (cfg.plug + 10)
	local lo = Vector3.new(min(a.X, b.X), p0.Y - T.shell - 2, min(a.Z, b.Z)) - side * pad
	local hi = Vector3.new(max(a.X, b.X), p0.Y + cfg.veredaHeight + T.shell + 4, max(a.Z, b.Z)) + side * pad
	writeRegion(snapLo(lo), snapHi(hi), handle.features, handle.ctx, { last = os.clock(), yield = false })
end

-- Valor da função de distância da caverna em `p` (> 0 = ar, < 0 = rocha; a superfície fica em FLOOR_SURFACE).
-- Fora de todas as formas: rocha funda.
function CavernTerrain.margin(handle: Handle, p: Vector3): number
	local best = -math.huge
	for _, f in handle.features do
		if p.X >= f.lo.X and p.X <= f.hi.X and p.Y >= f.lo.Y and p.Y <= f.hi.Y and p.Z >= f.lo.Z and p.Z <= f.hi.Z then
			local m = f.margin(p.X, p.Y, p.Z)
			if m > best then
				best = m
			end
		end
	end
	return best
end

-- "Raio" pela função de distância: de `from` (no ar) na direção `dir` (unitária), até `maxDist`. Devolve o ponto da
-- superfície da rocha e a normal (para o lado do ar), ou nil se não bateu.
function CavernTerrain.wallHit(handle: Handle, from: Vector3, dir: Vector3, maxDist: number): (Vector3?, Vector3?)
	local margin = CavernTerrain.margin
	local prev = margin(handle, from)
	if prev <= SURFACE then
		return nil, nil
	end
	local step = 1
	local t = 0
	while t < maxDist do
		t += step
		local p = from + dir * t
		local m = margin(handle, p)
		if m <= SURFACE then
			local f = (prev - SURFACE) / max(prev - m, 1e-3)
			local hit = from + dir * (t - step + f * step)
			local gradient = Vector3.new(
				margin(handle, hit + Vector3.xAxis) - margin(handle, hit - Vector3.xAxis),
				margin(handle, hit + Vector3.yAxis) - margin(handle, hit - Vector3.yAxis),
				margin(handle, hit + Vector3.zAxis) - margin(handle, hit - Vector3.zAxis)
			)
			local normal = if gradient.Magnitude > 1e-3 then gradient.Unit else -dir
			return hit, normal
		end
		prev = m
	end
	return nil, nil
end

-- Troca o material das células do CHÃO (as de rocha logo abaixo de `center.Y`) num retângulo: `pick` recebe x, z e o
-- material atual e devolve o novo (nil = não muda). Grama, crosta de lava em volta das rachaduras.
function CavernTerrain.paintFloor(
	center: Vector3,
	halfX: number,
	halfZ: number,
	pick: (x: number, z: number, current: Enum.Material) -> Enum.Material?
)
	local lo = snapLo(Vector3.new(center.X - halfX, center.Y - 9, center.Z - halfZ))
	local hi = snapHi(Vector3.new(center.X + halfX, center.Y + 1, center.Z + halfZ))
	local region = Region3.new(lo, hi)
	local materials, occupancies = Terrain:ReadVoxels(region, RES)
	local size = materials.Size
	local changed = false
	for i = 1, size.X do
		local x = lo.X + (i - 1) * RES + RES / 2
		for k = 1, size.Z do
			local z = lo.Z + (k - 1) * RES + RES / 2
			for j = 1, size.Y do
				local current = materials[i][j][k]
				if current ~= AIR and current ~= WATER and occupancies[i][j][k] > 0 then
					local new = pick(x, z, current)
					if new and new ~= current then
						materials[i][j][k] = new
						changed = true
					end
				end
			end
		end
	end
	if changed then
		Terrain:WriteVoxels(region, RES, materials, occupancies)
	end
end

-- Apaga a caverna do andar (as mesmas regiões que o build escreveu). `yield`: cede o thread entre as regiões.
function CavernTerrain.clear(handle: Handle, yield: boolean?)
	for _, region in handle.regions do
		Terrain:FillBlock(region.CFrame, region.Size, AIR)
		if yield then
			task.wait()
		end
	end
end

return table.freeze(CavernTerrain)
