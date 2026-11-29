--!strict
-- Decoração da caverna de um andar (Torre 1; Balance/Caverns > decor e environments). Tudo sai da semente do andar.
-- Duas etapas:
-- 1) `plan` (ANTES do Terrain): as poças de cada gruta (água nas Cisternas, lava nos Poços de Calor e na arena). O
--    Terrain afunda o chão nelas; ficam em `gruta.obstacles` (os mobs não nascem dentro).
-- 2) `place` (DEPOIS do Terrain), com as peças de rocha do Lobby 1 (ServerStorage.Lobby1Modelos.Formacoes) e as dos
--    ambientes (ServerStorage.Torre1Modelos.Ambientes, scripts/torre1-ambientes.luau):
--    - Presas do Teto (estalactites; a ponta sempre acima de `stalactiteClearance` do chão) e Gotas da Fenda (com luz,
--      na cor do ambiente).
--    - Obstáculos no chão (rochedos de Terrain, Agulhas de Pedra, drusas): no máximo `obstacleMaxShare` do chão, longe
--      das bocas, do meio da gruta e (na Gruta do Portal) do Portal e das placas. A Entrada não tem.
--    - Pedras na base das paredes (escondem a emenda do chão com a parede).
--    - Rachaduras de lava no chão (designer, 28/11), com crosta de CrackedLava pintada no Terrain em volta; poças de
--      lava com luz e vapor. Só visual (sem dano).
--    - Cristais: drusas na base das paredes, Cristais Errantes flutuando, Veios roxos nas paredes.
--    - Musgo: tufos e Musgo-Lume (brotos que brilham) na base das paredes, plantas do pacote BONES, manchas de grama
--      (Terrain Grass: o próprio Terrain põe o mato) em algumas grutas.
--    - Partículas no ar: brilhos brancos e roxos nos andares 1 a 4, esporos no Musgo-Lume, brasas vermelhas no andar
--      do chefão (também saindo das poças de lava da arena, que queimam: DungeonService).
--    As paredes são achadas pela função de distância da caverna (CavernTerrain.wallHit), sem raycast.
-- Sem os modelos no place (ex.: place do `rojo build`), essas peças ficam de fora.

local CollectionService: CollectionService = game:GetService("CollectionService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)
local Keys = require(ReplicatedStorage.Shared.Keys)
local CavernBuilder = require(script.Parent.CavernBuilder)
local CavernTerrain = require(script.Parent.CavernTerrain)
local CavernPieces = require(script.Parent.CavernPieces)

type Env = Caverns.Environment
type Gruta = CavernBuilder.Gruta

type Kit = {
	presas: { MeshPart },
	agulhas: { MeshPart },
	rochedos: { MeshPart },
	gotas: { Model },
	drusas: { Model },
	errantes: { Model },
	rachaduras: { Model },
	pocas: { Model },
	tufos: { Model },
	brotos: { Model },
	plants: { MeshPart },
	roots: { Model },
	stones: { MeshPart },
}

-- Crosta de lava em volta de uma rachadura ou poça: elipse no chão (no espaço da peça)
type Crust = { cframe: CFrame, rx: number, rz: number }

local WALL_BAND = 8 -- guia: faixa lisa junto às paredes
local GAP = 6 -- espaço entre dois obstáculos
local PLANT_ATLAS = "rbxassetid://17750471621" -- textura das MeshParts "Plant" do pacote BONES (vêm sem)
local STEM_COLOR = Color3.fromRGB(38, 62, 34)
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local CRACKED_LAVA = Enum.Material.CrackedLava

local CavernDecor = {}

-- ------------------------------------------------------------------ modelos

local function lobbyMeshes(prefix: string): { MeshPart }
	local root = ServerStorage:FindFirstChild("Lobby1Modelos")
	local folder = root and root:FindFirstChild("Formacoes")
	local list: { MeshPart } = {}
	if folder then
		for i = 1, 9 do
			local item = folder:FindFirstChild(`{prefix}_{i}`)
			if item and item:IsA("MeshPart") then
				table.insert(list, item)
			end
		end
	end
	return list
end

local function modelsIn(folder: Instance?, prefix: string): { Model }
	local list: { Model } = {}
	if folder then
		for i = 1, 9 do
			local item = folder:FindFirstChild(`{prefix}_{i}`)
			if item and item:IsA("Model") and item.PrimaryPart then
				table.insert(list, item)
			end
		end
	end
	return list
end

local function bonesPlants(): { MeshPart }
	local pack = ServerStorage:FindFirstChild("BonesStylizedPackAssets")
	local list: { MeshPart } = {}
	if pack then
		for _, child in pack:GetChildren() do
			-- fora os planos finos (folhas soltas de 0,001 de espessura), como no lobby
			if
				child:IsA("MeshPart")
				and child.Name == "Plant"
				and child.Size.Y > 0.5
				and math.min(child.Size.X, child.Size.Z) > 0.2
			then
				table.insert(list, child)
			end
		end
	end
	return list
end

local function bonesStones(): { MeshPart }
	local pack = ServerStorage:FindFirstChild("BonesStylizedPackAssets")
	local list: { MeshPart } = {}
	if pack then
		for _, child in pack:GetChildren() do
			if child:IsA("MeshPart") and string.match(child.Name, "^Stone_%d") then
				table.insert(list, child)
			end
		end
	end
	return list
end

local function kit(): Kit
	local lobby = ServerStorage:FindFirstChild("Lobby1Modelos")
	local tower = ServerStorage:FindFirstChild("Torre1Modelos")
	local ambientes = tower and tower:FindFirstChild("Ambientes")
	return {
		presas = lobbyMeshes("PresaDoTeto"),
		agulhas = lobbyMeshes("AgulhaDePedra"),
		rochedos = lobbyMeshes("RochedoCaido"),
		gotas = modelsIn(lobby and lobby:FindFirstChild("Formacoes"), "GotaDaFenda"),
		drusas = modelsIn(ambientes, "Drusa"),
		errantes = modelsIn(ambientes, "Errante"),
		rachaduras = modelsIn(ambientes, "Rachadura"),
		pocas = modelsIn(ambientes, "PocaLava"),
		tufos = modelsIn(ambientes, "TufoMusgo"),
		brotos = modelsIn(ambientes, "Broto"),
		plants = bonesPlants(),
		roots = modelsIn(tower and tower:FindFirstChild("Pecas"), "Raiz"),
		stones = bonesStones(),
	}
end

local function pick<T>(list: { T }, rng: Random): T
	return list[rng:NextInteger(1, #list)]
end

local function between(range: { number }, rng: Random): number
	return rng:NextNumber(range[1], range[2])
end

local function perArea(area: number, density: number): number
	return math.round(area / 10000 * density)
end

-- Peças de decoração: presas, sem colisão nem consulta (a não ser obstáculos), sem sombra (celular)
local function settle(part: BasePart, collide: boolean)
	part.Anchored = true
	part.CanCollide = collide
	part.CanQuery = collide
	part.CanTouch = false
	part.CastShadow = collide
end

local function placeMesh(
	template: MeshPart,
	parent: Instance,
	position: Vector3,
	scale: number,
	rng: Random,
	tilt: number,
	collide: boolean,
	colors: { Color3 }
): MeshPart
	local p = template:Clone()
	p.Size = template.Size * scale
	settle(p, collide)
	p.Material = Enum.Material.Rock
	p.Color = pick(colors, rng)
	p.CFrame = CFrame.new(position)
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		* CFrame.Angles(math.rad(rng:NextNumber(-tilt, tilt)), 0, math.rad(rng:NextNumber(-tilt, tilt)))
	p.Parent = parent
	return p
end

-- Clona um modelo dos ambientes em `cframe` (a base da peça), na escala `scale`.
-- Os modelos guardados da Torre 1 (ServerStorage.Torre1Modelos, montados na origem do .py) têm o pivô no CENTRO da
-- peça principal: com PrimaryPart, o Roblox ignora o WorldPivot que o script de cache põe na origem. Compensa aqui
-- para a ORIGEM (a base) ir para `cframe`; sem compensar, drusas e Portal ficavam meio enterrados e as raízes, dentro
-- do teto. Os de outros caches (Gotas do lobby) continuam pelo pivô.
local function placeModel(template: Model, parent: Instance, cframe: CFrame, scale: number, collide: boolean): Model
	local model = template:Clone()
	local target = cframe
	local tower = ServerStorage:FindFirstChild("Torre1Modelos")
	if tower and template:IsDescendantOf(tower) then
		local pivot = template:GetPivot()
		target = cframe * CFrame.new(pivot.Position * scale) * pivot.Rotation
	end
	if scale ~= 1 then
		model:ScaleTo(scale) -- em volta do pivô
	end
	model:PivotTo(target)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			settle(d, collide)
		end
	end
	model.Parent = parent
	return model
end

local function light(parent: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false -- celular: sombra só nas fontes principais (guia)
	l.Parent = parent
end

-- Cristal em três tons (como o Coração do Abismo): claras e médias Neon, escuras sem brilho
local function paintCrystal(model: Model): BasePart?
	local tones = Caverns.decor.crystalTones
	local bright: BasePart? = nil
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			if p.Name == "Claro" then
				p.Material, p.Color = Enum.Material.Neon, tones[1]
				bright = p
			elseif p.Name == "Medio" then
				p.Material, p.Color = Enum.Material.Neon, tones[2]
			else
				p.Material, p.Color = Enum.Material.SmoothPlastic, tones[3]
				p.Reflectance = 0.25
			end
		end
	end
	return bright
end

-- Gota da Fenda: estalactite com uma gota de cristal que ilumina em volta (guia: a luz vem das fontes do mundo).
-- A rocha fica 2 studs dentro do teto (`ceiling` = altura do teto acima de `floorY`); a ponta do cristal, acima de
-- `stalactiteClearance`.
local function placeGota(
	template: Model,
	parent: Instance,
	x: number,
	z: number,
	floorY: number,
	ceiling: number,
	rng: Random,
	env: Env
): boolean
	local decor = Caverns.decor
	local rock = template.PrimaryPart
	local crystal = template:FindFirstChild("Cristal")
	if not rock or not crystal or not crystal:IsA("BasePart") then
		return false
	end
	-- do topo da rocha até a ponta do cristal, em escala 1
	local length = rock.Size.Y / 2 + (rock.Position.Y - crystal.Position.Y) + crystal.Size.Y / 2
	local scale = math.min(rng:NextNumber(1.2, 2.0), (ceiling + 2 - decor.stalactiteClearance) / length)
	if scale < 0.5 then
		return false
	end
	local gota = template:Clone()
	gota:ScaleTo(scale)
	local pivotY = floorY + ceiling + 2 - rock.Size.Y * scale / 2
	gota:PivotTo(CFrame.new(x, pivotY, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	for _, p in gota:GetChildren() do
		if p:IsA("BasePart") then
			settle(p, false)
			if p.Name == "Cristal" then
				p.Material = Enum.Material.Neon
				p.Color = env.gotaColor
				light(p, env.gotaColor, decor.gotaLightRange, decor.gotaLightBrightness)
			else
				p.Material = Enum.Material.Rock
				p.Color = pick(env.rockColor, rng)
			end
		end
	end
	gota.Parent = parent
	return true
end

local function footprint(template: MeshPart, scale: number): number
	return math.max(template.Size.X, template.Size.Z) / 2 * scale
end

-- ------------------------------------------------------------------ lugares

-- Bocas da gruta mais a boca oculta da Vereda (segredo): a decoração deixa as duas livres
local function allMouths(gruta: Gruta): { CavernBuilder.Mouth }
	local hidden = gruta.secretMouth
	if not hidden then
		return gruta.mouths
	end
	local list = table.clone(gruta.mouths)
	table.insert(list, hidden)
	return list
end

-- Ponto do chão livre para algo de raio `r` (nil se não achou). `band`: distância mínima até a borda do retângulo útil
-- (a faixa lisa de 8 studs para obstáculos; negativa = pode avançar sob a parede, como as poças de água).
local function floorSpot(gruta: Gruta, r: number, rng: Random, band: number?): Vector3?
	local decor = Caverns.decor
	local edge = band or WALL_BAND
	local mx = gruta.halfX - edge - r
	local mz = gruta.halfZ - edge - r
	if mx <= 0 or mz <= 0 then
		return nil
	end
	local clear = if gruta.role == "Portal" then decor.portalClearance else decor.centerClearance
	for _ = 1, 25 do
		local p = gruta.center + Vector3.new(rng:NextNumber(-mx, mx), 0, rng:NextNumber(-mz, mz))
		local ok = (p - gruta.center).Magnitude >= clear + r
		for _, mouth in allMouths(gruta) do
			ok = ok and (p - mouth.position).Magnitude >= decor.mouthClearance + r
		end
		for _, o in gruta.obstacles do
			ok = ok and (p - o.position).Magnitude >= o.radius + r + GAP
		end
		if ok then
			return p
		end
	end
	return nil
end

local OUTWARD: { [string]: Vector3 } = {
	N = Vector3.new(0, 0, -1),
	S = Vector3.new(0, 0, 1),
	E = Vector3.new(1, 0, 0),
	W = Vector3.new(-1, 0, 0),
}
local SIDES = { "N", "S", "E", "W" }

-- Ponto na parede da gruta a `height` do chão (fora das bocas e dos cantos): ponto da superfície e normal.
local function wallSpot(gruta: Gruta, terrain: CavernTerrain.Handle, rng: Random, height: number): (Vector3?, Vector3?)
	local side = pick(SIDES, rng)
	local outward = OUTWARD[side]
	local alongX = side == "N" or side == "S"
	local halfAlong = if alongX then gruta.halfX else gruta.halfZ
	local half = if alongX then gruta.halfZ else gruta.halfX
	local along = if alongX then Vector3.xAxis else Vector3.zAxis
	local t = rng:NextNumber(-halfAlong + 12, halfAlong - 12)
	for _, mouth in allMouths(gruta) do
		if mouth.dir == side and math.abs(t) < Caverns.mouthWidth / 2 + 8 then
			return nil, nil
		end
	end
	local origin = gruta.center + along * t + outward * (half - 12) + Vector3.new(0, height, 0)
	return CavernTerrain.wallHit(terrain, origin, outward, 40)
end

-- Base de uma peça encostada na parede: no chão, sob o ponto da parede, entrando `inset` studs nela
local function wallFoot(hit: Vector3, normal: Vector3, floorY: number, inset: number): Vector3
	local flat = Vector3.new(normal.X, 0, normal.Z)
	local n = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zero
	return Vector3.new(hit.X, floorY + CavernTerrain.FLOOR_SURFACE, hit.Z) - n * inset
end

local function nearMouth(gruta: Gruta, p: Vector3, extra: number): boolean
	for _, mouth in allMouths(gruta) do
		if (p - mouth.position).Magnitude < Caverns.decor.mouthClearance + extra then
			return true
		end
	end
	return false
end

-- ------------------------------------------------------------------ 1) plano (antes do Terrain)

local function planPools(gruta: Gruta, env: Env, rng: Random)
	if gruta.role == "Entrada" then
		return
	end
	local decor = Caverns.decor
	local function add(kind: "Water" | "Lava", count: number, range: { number }, band: number)
		for _ = 1, count do
			local radius = between(range, rng)
			local spot = floorSpot(gruta, radius, rng, band)
			if spot then
				table.insert(gruta.pools, { position = spot, radius = radius, kind = kind })
				table.insert(gruta.obstacles, { position = spot, radius = radius * 1.2 })
			end
		end
	end
	if env.waterPools > 0 then
		-- água encostada nas paredes também (a parede "entra" na poça)
		add("Water", rng:NextInteger(math.ceil(env.waterPools / 2), env.waterPools), decor.waterPoolRadius, -4)
	end
	if env.lavaPools > 0 then
		add("Lava", rng:NextInteger(1, env.lavaPools), decor.lavaPoolRadius, WALL_BAND)
	end
end

-- Rio de lava com a Ponte dos Poceiros (Poços de Calor) ou o canal com correnteza (Cisternas): numa gruta de combate
-- com duas bocas de frente uma para a outra; o rio corre de parede a parede, cortando a linha entre elas (a Ponte fica
-- nessa linha; o canal se atravessa andando). Se a gruta tem outras bocas (nos lados), o rio sai do meio
-- (`riverOffset`) para não engolir a boca do lado. Os mobs e os obstáculos ficam fora dele.
local function planRiver(built: CavernBuilder.BuiltCavern, env: Env, rng: Random)
	if not env.lavaRiver and not env.waterChannel then
		return
	end
	local water = not env.lavaRiver
	local cfg = Caverns.pieces
	local width = if water then Caverns.hazards.channelWidth else cfg.riverWidth
	type Candidate = { gruta: Gruta, pathAlongZ: boolean }
	local candidates: { Candidate } = {}
	for _, gruta in built.grutas do
		-- (a gruta com a boca oculta da Vereda fica sem rio: ele iria de parede a parede, por cima da boca)
		if (gruta.role == "Caminho" or gruta.role == "Ramo") and not gruta.secretMouth then
			local dirs: { [string]: boolean } = {}
			for _, mouth in gruta.mouths do
				dirs[mouth.dir] = true
			end
			local half = math.min(gruta.halfX, gruta.halfZ)
			-- com boca do lado, o rio sai do meio: precisa caber entre o meio e a parede
			local fits = #gruta.mouths == 2 or half >= cfg.riverOffset + width / 2 + 12
			if fits and dirs.N and dirs.S then
				table.insert(candidates, { gruta = gruta, pathAlongZ = true })
			elseif fits and dirs.E and dirs.W then
				table.insert(candidates, { gruta = gruta, pathAlongZ = false })
			end
		end
	end
	if #candidates == 0 then
		return
	end
	local chosen = candidates[rng:NextInteger(1, #candidates)]
	local gruta = chosen.gruta
	local alongX = chosen.pathAlongZ -- o rio corta a linha das bocas
	local pathAxis = if chosen.pathAlongZ then Vector3.zAxis else Vector3.xAxis
	local offset = if #gruta.mouths == 2 then 0 else cfg.riverOffset * (if rng:NextNumber() < 0.5 then -1 else 1)
	local half = if alongX then gruta.halfX else gruta.halfZ
	local center = gruta.center + pathAxis * offset
	gruta.river = {
		center = center,
		alongX = alongX,
		halfWidth = width / 2,
		halfLength = half + Caverns.terrain.wallOut + 6,
		kind = if water then "Water" else "Lava",
		depth = if water then Caverns.hazards.channelDepth else cfg.riverDepth,
		-- sentido da correnteza (o sorteio só existe no canal: o rio de lava continua igual com a mesma semente)
		flow = if water and rng:NextNumber() < 0.5 then -1 else 1,
	}
	local axis = if alongX then Vector3.xAxis else Vector3.zAxis
	for t = -half, half, 10 do
		table.insert(gruta.obstacles, { position = center + axis * t, radius = width / 2 + 4 })
	end
end

-- Perigos do ambiente (Balance/Caverns > hazards) no chão das grutas de combate: cristais que soltam faísca (Veios da
-- Fenda) ou gêiseres (Poços de Calor). Gerador próprio: não muda o resto do andar.
local function planHazards(built: CavernBuilder.BuiltCavern, env: Env, seed: number)
	local hazardKind: Caverns.HazardKind? = env.hazard
	if not hazardKind then
		return
	end
	local kind: Caverns.HazardKind = hazardKind
	local cfg = Caverns.hazards
	local rng = Random.new(seed + 47)
	local range = if kind == "Faisca" then cfg.sparkCrystals else cfg.geysers
	local radius = if kind == "Faisca" then cfg.sparkRadius else cfg.geyserRadius
	for _, gruta in built.grutas do
		if gruta.role == "Caminho" or gruta.role == "Ramo" or gruta.role == "Portal" then
			for _ = 1, rng:NextInteger(range[1], range[2]) do
				-- a área marcada inteira cabe no chão útil, longe das bocas, do meio e das poças
				local spot = floorSpot(gruta, radius, rng)
				if spot then
					table.insert(gruta.hazards, { kind = kind, position = spot, radius = radius })
					table.insert(gruta.obstacles, { position = spot, radius = radius })
				end
			end
		end
	end
end

-- Poças e rio de lava de um andar: o Terrain afunda o chão neles. Chamar antes de CavernTerrain.build.
function CavernDecor.plan(built: CavernBuilder.BuiltCavern, env: Env, seed: number)
	local rng = Random.new(seed + 31)
	planRiver(built, env, rng)
	for _, gruta in built.grutas do
		planPools(gruta, env, rng)
	end
	planHazards(built, env, seed)
	local arena = built.arena
	if arena then
		-- Plataformas dos Poceiros (abrigo da ultimate do chefão), olhando para o centro
		local cfg = Caverns.pieces
		for _, fraction in cfg.platformAngles do
			local angle = math.pi * fraction
			local dir = Vector3.new(math.sin(angle), 0, math.cos(angle))
			local up = Vector3.new(0, cfg.platformHeight, 0)
			local base = arena.center + dir * cfg.platformDistance
			table.insert(built.arenaPlatforms, {
				top = CFrame.lookAt(base + up, arena.center + up),
				size = cfg.platformSize,
			})
		end
	end
	if arena and env.lavaPools > 0 then
		-- O Último Poço: lava no anel de fora da arena (o meio fica para a luta), longe da boca (sul, +Z)
		local decor = Caverns.decor
		local count = decor.arenaLavaPools
		for i = 1, count do
			-- ângulos de 0,2π a 1,8π a partir do sul: o arco do norte, sem a boca
			local angle = math.pi * (0.35 + 1.3 * (i - 0.5) / count) + rng:NextNumber(-0.1, 0.1)
			local dir = Vector3.new(math.sin(angle), 0, math.cos(angle))
			local radius = between(decor.lavaPoolRadius, rng) * 1.3
			table.insert(built.arenaPools, {
				position = arena.center + dir * (arena.halfX - radius - 10),
				radius = radius,
				kind = "Lava",
			})
		end
	end
end

-- ------------------------------------------------------------------ 2) peças (depois do Terrain)

-- Rachadura de lava deitada no chão em `position` (y do chão); devolve a crosta para pintar em volta.
local function placeCrack(k: Kit, parent: Instance, position: Vector3, rng: Random, withLight: boolean): Crust?
	if #k.rachaduras == 0 then
		return nil
	end
	local decor = Caverns.decor
	local model = placeModel(
		pick(k.rachaduras, rng),
		parent,
		CFrame.new(position + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
		between(decor.crackScale, rng),
		false
	)
	local core = model.PrimaryPart
	if not core then
		return nil
	end
	core.Material = Enum.Material.Neon
	core.Color = decor.crackColor
	if withLight then
		light(core, decor.lavaLight, decor.crackLightRange, decor.crackLightBrightness)
	end
	return { cframe = core.CFrame, rx = core.Size.X * decor.crackCrust, rz = core.Size.Z * decor.crackCrust }
end

local function vapor(parent: BasePart, rate: number)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Vapor"
	e.Texture = SMOKE_TEXTURE
	e.Color = ColorSequence.new(Color3.fromRGB(255, 170, 130), Color3.fromRGB(120, 110, 120))
	e.LightEmission = 0.25
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 7) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(4, 6)
	e.Rate = rate
	e.Speed = NumberRange.new(2, 4)
	e.SpreadAngle = Vector2.new(12, 12)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-15, 15)
	e.Parent = parent
end

-- Poça de lava (planejada no `plan`): a malha Neon no fundo do chão afundado, com luz e vapor.
local function placeLavaPool(k: Kit, parent: Instance, pool: CavernBuilder.Pool, rng: Random): Crust?
	if #k.pocas == 0 then
		return nil
	end
	local decor = Caverns.decor
	local template = pick(k.pocas, rng)
	local core = template.PrimaryPart :: BasePart
	local scale = pool.radius * 2 / math.max(core.Size.X, core.Size.Z) * 1.05
	local y = pool.position.Y + CavernTerrain.FLOOR_SURFACE + decor.lavaPoolLevel
	local model = placeModel(
		template,
		parent,
		CFrame.new(pool.position.X, y, pool.position.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
		scale,
		false
	)
	local part = model.PrimaryPart
	if not part then
		return nil
	end
	part.Material = Enum.Material.Neon
	part.Color = decor.crackColor
	light(part, decor.lavaLight, decor.lavaPoolLightRange, decor.lavaPoolLightBrightness)
	vapor(part, 1.5)
	part:SetAttribute("Lava", true)
	return { cframe = part.CFrame, rx = pool.radius + 3, rz = pool.radius + 3 }
end

-- Drusa (grupo de cristais) com a base em `base`, inclinada `tilt` na direção `lean` (horizontal)
local function placeDrusa(
	k: Kit,
	parent: Instance,
	base: Vector3,
	lean: Vector3?,
	tilt: number,
	scale: number,
	rng: Random,
	collide: boolean
): BasePart?
	local spin = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local cframe = CFrame.new(base)
	if lean then
		local flat = Vector3.new(lean.X, 0, lean.Z)
		if flat.Magnitude > 1e-3 then
			cframe *= CFrame.fromAxisAngle(Vector3.new(0, 1, 0):Cross(flat.Unit), tilt)
		end
	end
	local model = placeModel(pick(k.drusas, rng), parent, cframe * spin, scale, collide)
	return paintCrystal(model)
end

-- Partículas no ar de uma área (caixa sobre o chão):
-- - Esporos: verdes, lentos (Musgo-Lume);
-- - Brilhos: pontinhos brancos e roxos flutuando, poucos (andares 1 a 4; designer, 28/11: "atmosfera fantasiosa");
-- - Brasas: faíscas vermelhas subindo (andar do chefão).
type ParticleKind = "Esporos" | "Brilhos" | "Brasas"

local function emitter(box: BasePart, rate: number, color: Color3)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK_TEXTURE
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.LightEmission = 1
	e.Rate = rate
	e.Color = ColorSequence.new(color)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Parent = box
	return e
end

local function particles(parent: Instance, center: Vector3, halfX: number, halfZ: number, kind: ParticleKind)
	local decor = Caverns.decor
	local area = halfX * halfZ * 4
	local box = Instance.new("Part")
	box.Name = kind
	box.Transparency = 1
	box.Size = Vector3.new(math.max(halfX * 2 - 12, 4), 14, math.max(halfZ * 2 - 12, 4))
	box.CFrame = CFrame.new(center + Vector3.new(0, 9, 0))
	settle(box, false)
	local fade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	if kind == "Esporos" then
		local e = emitter(box, math.max(2, area / 10000 * decor.particleRate), decor.brotoLight)
		e.Transparency = fade
		e.Size = NumberSequence.new(0.25)
		e.Lifetime = NumberRange.new(6, 10)
		e.Speed = NumberRange.new(0.3, 1)
		e.Acceleration = Vector3.new(0, 0.25, 0)
	elseif kind == "Brilhos" then
		-- 60% brancos, 40% roxos; sobem e descem devagar, piscando
		local rate = math.max(1.5, area / 10000 * decor.motesRate)
		local motes: { { share: number, color: Color3 } } = {
			{ share = 0.6, color = Color3.fromRGB(235, 230, 255) },
			{ share = 0.4, color = Color3.fromRGB(176, 120, 255) },
		}
		for _, def in motes do
			local e = emitter(box, rate * def.share, def.color)
			e.Transparency = fade
			e.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.12),
				NumberSequenceKeypoint.new(0.5, 0.35),
				NumberSequenceKeypoint.new(1, 0.12),
			})
			e.Lifetime = NumberRange.new(5, 9)
			e.Speed = NumberRange.new(0.2, 0.8)
			e.Acceleration = Vector3.new(0, 0.08, 0)
			e.Drag = 0.5
			e.RotSpeed = NumberRange.new(-40, 40)
		end
	else
		-- brasas: nascem perto do chão e sobem, do laranja ao vermelho escuro, apagando no fim
		box.Size = Vector3.new(box.Size.X, 4, box.Size.Z)
		box.CFrame = CFrame.new(center + Vector3.new(0, 2, 0))
		local e = emitter(box, math.max(3, area / 10000 * decor.embersRate), Color3.fromRGB(255, 90, 30))
		e.Color = ColorSequence.new(Color3.fromRGB(255, 150, 60), Color3.fromRGB(200, 30, 10))
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.7, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0.06) })
		e.Lifetime = NumberRange.new(3, 6)
		e.Speed = NumberRange.new(1.5, 4)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(30, 30)
		e.Acceleration = Vector3.new(0, 1.5, 0)
		e.Drag = 0.4
	end
	box.Parent = parent
end

-- Faíscas subindo de uma poça de lava da arena
local function embersFrom(part: BasePart)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Brasas"
	e.Texture = SPARK_TEXTURE
	e.LightEmission = 1
	e.Rate = Caverns.decor.embersPerLavaPool
	e.Color = ColorSequence.new(Color3.fromRGB(255, 160, 70), Color3.fromRGB(210, 30, 10))
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0.06) })
	e.Lifetime = NumberRange.new(2, 4)
	e.Speed = NumberRange.new(3, 7)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(25, 25)
	e.Acceleration = Vector3.new(0, 2, 0)
	e.Parent = part
end

-- Musgo, Musgo-Lume e plantas na base das paredes
local function placeGreens(
	gruta: Gruta,
	env: Env,
	k: Kit,
	terrain: CavernTerrain.Handle,
	rng: Random,
	folder: Instance,
	area: number
): number
	local decor = Caverns.decor
	local floorY = gruta.center.Y
	local placed = 0
	if #k.tufos > 0 then
		for _ = 1, perArea(area, env.tufos) do
			local hit, normal = wallSpot(gruta, terrain, rng, 1.5)
			if hit and normal then
				local base = wallFoot(hit, normal, floorY, 0.8)
				local model = placeModel(
					pick(k.tufos, rng),
					folder,
					CFrame.new(base) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
					between(decor.tufoScale, rng),
					false
				)
				local part = model.PrimaryPart
				if part then
					part.Material = Enum.Material.Grass
					part.Color = decor.mossColor
				end
				placed += 1
			end
		end
	end
	if #k.brotos > 0 then
		local lights = 0
		for _ = 1, perArea(area, env.brotos) do
			local hit, normal = wallSpot(gruta, terrain, rng, 1.5)
			if hit and normal then
				local base = wallFoot(hit, normal, floorY, -0.5)
				local model = placeModel(
					pick(k.brotos, rng),
					folder,
					CFrame.new(base) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
					between(decor.brotoScale, rng),
					false
				)
				for _, p in model:GetChildren() do
					if p:IsA("BasePart") then
						if p.Name == "Bulbo" then
							p.Material, p.Color = Enum.Material.Neon, decor.brotoGlow
							if lights < env.brotoLights then
								light(p, decor.brotoLight, decor.brotoLightRange, decor.brotoLightBrightness)
								lights += 1
							end
						else
							p.Material, p.Color = Enum.Material.SmoothPlastic, STEM_COLOR
						end
					end
				end
				placed += 1
			end
		end
	end
	if #k.plants > 0 then
		for _ = 1, perArea(area, env.plants) do
			local hit, normal = wallSpot(gruta, terrain, rng, 1.5)
			if hit and normal then
				local base = wallFoot(hit, normal, floorY, -1.5)
				local flat = Vector3.new(normal.X, 0, normal.Z)
				for _ = 1, rng:NextInteger(3, 6) do
					local source = pick(k.plants, rng)
					local size = source.Size * between(decor.plantScale, rng)
					local offset = Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
					if flat.Magnitude > 1e-3 then
						offset += flat.Unit * rng:NextNumber(0, 2)
					end
					local p = source:Clone()
					p.TextureID = PLANT_ATLAS
					p.Size = size
					settle(p, false)
					p.CFrame = CFrame.new(base + offset + Vector3.new(0, size.Y / 2 - 0.15, 0))
						* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
					p.Parent = folder
				end
				placed += 1
			end
		end
	end
	return placed
end

-- Cristais: drusas na base das paredes (e algumas no chão, como obstáculo), Cristais Errantes e Veios
local function placeCrystals(
	gruta: Gruta,
	env: Env,
	k: Kit,
	terrain: CavernTerrain.Handle,
	rng: Random,
	folder: Instance,
	area: number,
	seed: number,
	fits: (r: number) -> boolean,
	use: (p: Vector3, r: number) -> ()
): number
	local decor = Caverns.decor
	local floorY = gruta.center.Y
	local placed = 0
	local lights = 0
	if #k.drusas > 0 then
		for i = 1, perArea(area, env.drusas) do
			local scale = between(decor.drusaScale, rng)
			local bright: BasePart? = nil
			-- uma em cada três vai para o chão (obstáculo), o resto na base das paredes
			if i % 3 == 0 and gruta.role ~= "Entrada" then
				local r = 3.5 * scale
				local spot = if fits(r) then floorSpot(gruta, r, rng) else nil
				if spot then
					local base = spot + Vector3.new(0, CavernTerrain.FLOOR_SURFACE, 0)
					bright = placeDrusa(k, folder, base, nil, 0, scale, rng, true)
					use(spot, r)
				end
			else
				local hit, normal = wallSpot(gruta, terrain, rng, 2)
				if hit and normal then
					local base = wallFoot(hit, normal, floorY, 1)
					bright = placeDrusa(k, folder, base, normal, math.rad(rng:NextNumber(15, 35)), scale, rng, false)
				end
			end
			if bright then
				if lights < env.drusaLights then
					light(bright, decor.crystalTones[1], decor.drusaLightRange, decor.drusaLightBrightness)
					lights += 1
				end
				placed += 1
			end
		end
	end
	if #k.errantes > 0 then
		for _ = 1, env.errantes do
			local x = gruta.center.X + rng:NextNumber(-gruta.halfX * 0.6, gruta.halfX * 0.6)
			local z = gruta.center.Z + rng:NextNumber(-gruta.halfZ * 0.6, gruta.halfZ * 0.6)
			local height = between(decor.errantHeight, rng)
			local ceiling = CavernTerrain.ceilingAt(gruta, x, z, seed)
			if height < ceiling - 8 then
				local tilt =
					CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.4, 0.4))
				local model = placeModel(
					pick(k.errantes, rng),
					folder,
					CFrame.new(x, floorY + height, z) * tilt,
					between(decor.errantScale, rng),
					false
				)
				model:SetAttribute("CristalErrante", true)
				CavernPieces.spin(model, rng:NextNumber(10, 25) * (if rng:NextNumber() < 0.5 then -1 else 1), 0.7)
				local bright = paintCrystal(model)
				if bright and lights < env.drusaLights + 1 then
					light(bright, decor.crystalTones[1], decor.drusaLightRange, decor.drusaLightBrightness)
					lights += 1
				end
				placed += 1
			end
		end
	end
	if #k.rachaduras > 0 then
		-- Veios: as mesmas fitas das rachaduras, de pé nas paredes, em roxo
		for _ = 1, env.veins do
			local hit, normal = wallSpot(gruta, terrain, rng, between(decor.veinHeight, rng))
			if hit and normal then
				local side = normal:Cross(Vector3.yAxis)
				if side.Magnitude > 0.2 then
					local right = side.Unit
					local back = right:Cross(normal).Unit
					local frame = CFrame.fromMatrix(hit + normal * 0.35, right, normal, back)
						* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
					local model =
						placeModel(pick(k.rachaduras, rng), folder, frame, between(decor.veinScale, rng), false)
					local part = model.PrimaryPart
					if part then
						part.Material = Enum.Material.Neon
						part.Color = decor.crystalTones[2]
					end
					placed += 1
				end
			end
		end
	end
	return placed
end

-- Crosta: a célula (x, z) está dentro de alguma elipse (com a borda irregular)?
local function inCrust(crusts: { Crust }, x: number, z: number, s: number): boolean
	for _, c in crusts do
		local l = c.cframe:PointToObjectSpace(Vector3.new(x, c.cframe.Y, z))
		if (l.X / c.rx) ^ 2 + (l.Z / c.rz) ^ 2 < 1 + math.noise(x / 5, z / 5, s) * 0.5 then
			return true
		end
	end
	return false
end

-- Raízes penduradas do teto (Musgo-Lume) e entulho (pedrinhas) na base das paredes
local function placeRootsAndRubble(
	gruta: Gruta,
	env: Env,
	k: Kit,
	terrain: CavernTerrain.Handle,
	rng: Random,
	folder: Instance,
	area: number,
	seed: number
): number
	local decor = Caverns.decor
	local floorY = gruta.center.Y
	local placed = 0
	if #k.roots > 0 then
		for _ = 1, perArea(area, env.roots) do
			local x = gruta.center.X + rng:NextNumber(-gruta.halfX * 0.9, gruta.halfX * 0.9)
			local z = gruta.center.Z + rng:NextNumber(-gruta.halfZ * 0.9, gruta.halfZ * 0.9)
			local ceiling = CavernTerrain.ceilingAt(gruta, x, z, seed)
			local template = pick(k.roots, rng)
			local length = template:GetExtentsSize().Y
			local scale = math.min(rng:NextNumber(0.8, 1.5), (ceiling - decor.stalactiteClearance) / length)
			if scale >= 0.4 then
				-- o topo da raiz (a origem da malha no .py) fica 1,5 dentro do teto (placeModel põe a origem lá)
				local top = CFrame.new(x, floorY + ceiling + 1.5, z)
					* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
				local model = placeModel(template, folder, top, scale, false)
				for _, p in model:GetDescendants() do
					if p:IsA("BasePart") then
						p.Material, p.Color = Enum.Material.Wood, decor.rootColor
						local thick = decor.rootThickness
						p.Size *= Vector3.new(thick, 1, thick)
						-- o centro da caixa sai do eixo de cima junto: afasta na mesma proporção do topo
						local offset = top:PointToObjectSpace(p.Position)
						p.Position = top:PointToWorldSpace(offset * Vector3.new(thick, 1, thick))
					end
				end
				placed += 1
			end
		end
	end
	if #k.stones > 0 then
		for _ = 1, perArea(area, decor.rubble) do
			local hit, normal = wallSpot(gruta, terrain, rng, 1.5)
			if hit and normal then
				local base = wallFoot(hit, normal, floorY, -1)
				for _ = 1, rng:NextInteger(3, 6) do
					local source = pick(k.stones, rng)
					local size = source.Size
						* (rng:NextNumber(1.2, 3.2) / math.max(source.Size.X, source.Size.Y, source.Size.Z))
					local offset = Vector3.new(rng:NextNumber(-3.5, 3.5), 0, rng:NextNumber(-3.5, 3.5))
					local p = source:Clone()
					p.Size = size
					settle(p, false)
					p.Material = Enum.Material.Rock
					p.Color = pick(env.rockColor, rng)
					p.CFrame = CFrame.new(base + offset + Vector3.new(0, size.Y * 0.3, 0))
						* CFrame.Angles(
							rng:NextNumber(-0.4, 0.4),
							rng:NextNumber(0, math.pi * 2),
							rng:NextNumber(-0.4, 0.4)
						)
					p.Parent = folder
				end
				placed += 1
			end
		end
	end
	return placed
end

-- Canal das Cisternas: a água é Terrain (CavernTerrain); aqui a caixa da correnteza (tag Keys.Tags.Current: o cliente
-- empurra o próprio personagem, o HazardService empurra os mobs), espuma correndo na superfície e luz ciano.
local function placeChannel(gruta: Gruta, river: CavernBuilder.River, folder: Instance)
	local cfg = Caverns.hazards
	local axis = if river.alongX then Vector3.xAxis else Vector3.zAxis
	local length = (if river.alongX then gruta.halfX else gruta.halfZ) * 2
	local box = Instance.new("Part")
	box.Name = "Correnteza"
	box.Size = if river.alongX
		then Vector3.new(length, river.depth + 4, river.halfWidth * 2)
		else Vector3.new(river.halfWidth * 2, river.depth + 4, length)
	box.CFrame = CFrame.new(river.center + Vector3.new(0, 2 - river.depth / 2, 0))
	box.Transparency = 1
	settle(box, false)
	box:SetAttribute("Direcao", axis * river.flow)
	box:SetAttribute("Velocidade", cfg.channelSpeed)
	CollectionService:AddTag(box, Keys.Tags.Current)
	box.Parent = folder
	-- espuma: pontinhos brancos que descem o canal na velocidade da correnteza (mostra para onde ela leva)
	local foam = Instance.new("Part")
	foam.Name = "Espuma"
	foam.Size = if river.alongX
		then Vector3.new(2, 0.2, river.halfWidth * 1.6)
		else Vector3.new(river.halfWidth * 1.6, 0.2, 2)
	foam.CFrame = CFrame.new(
		river.center - axis * river.flow * (length / 2 - 4) + Vector3.new(0, cfg.channelWaterLevel + 0.15, 0)
	)
	foam.Transparency = 1
	settle(foam, false)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE_TEXTURE
	e.Color = ColorSequence.new(Color3.fromRGB(225, 245, 248))
	e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.4) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(length / cfg.channelSpeed * 0.8, length / cfg.channelSpeed)
	e.Speed = NumberRange.new(cfg.channelSpeed)
	e.EmissionDirection = if river.alongX
		then (if river.flow > 0 then Enum.NormalId.Right else Enum.NormalId.Left)
		else (if river.flow > 0 then Enum.NormalId.Back else Enum.NormalId.Front)
	e.SpreadAngle = Vector2.new(0, 0)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Rate = 10
	e.Parent = foam
	foam.Parent = folder
	for i = 1, 2 do
		local holder = Instance.new("Part")
		holder.Name = "LuzDoCanal"
		holder.Transparency = 1
		holder.Size = Vector3.one
		holder.CFrame = CFrame.new(river.center + axis * (i - 1.5) * length * 0.5 + Vector3.new(0, 2, 0))
		settle(holder, false)
		light(holder, cfg.channelColor, 30, 1.2)
		holder.Parent = folder
	end
end

-- Rio de lava (superfície Neon abaixo do chão, luz e vapor) e a Ponte dos Poceiros por cima, no caminho
local function placeRiver(gruta: Gruta, river: CavernBuilder.River, folder: Instance)
	if river.kind == "Water" then
		placeChannel(gruta, river, folder)
		return
	end
	local cfg = Caverns.pieces
	local decor = Caverns.decor
	local lava = Instance.new("Part")
	lava.Name = "RioDeLava"
	lava.Size = if river.alongX
		then Vector3.new(river.halfLength * 2, 0.6, river.halfWidth * 2 + 8)
		else Vector3.new(river.halfWidth * 2 + 8, 0.6, river.halfLength * 2)
	lava.CFrame = CFrame.new(river.center + Vector3.new(0, cfg.riverLavaLevel, 0))
	lava.Material = Enum.Material.Neon
	lava.Color = cfg.riverColor
	settle(lava, false)
	lava:SetAttribute("Lava", true)
	vapor(lava, 6)
	lava.Parent = folder
	local axis = if river.alongX then Vector3.xAxis else Vector3.zAxis
	local span = (if river.alongX then gruta.halfX else gruta.halfZ) * 2 - 20
	for i = 1, cfg.riverLights do
		local holder = Instance.new("Part")
		holder.Name = "LuzDoRio"
		holder.Transparency = 1
		holder.Size = Vector3.one
		holder.CFrame = CFrame.new(
			river.center + axis * ((i - 0.5) / cfg.riverLights - 0.5) * span + Vector3.new(0, cfg.riverLavaLevel + 2, 0)
		)
		settle(holder, false)
		light(holder, decor.lavaLight, 32, 2)
		holder.Parent = folder
	end
	-- a ponte segue o caminho (perpendicular ao rio); o tabuleiro fica um pouco acima do chão das margens
	local turn = if river.alongX then CFrame.Angles(0, math.pi / 2, 0) else CFrame.identity
	CavernPieces.bridge(folder, CFrame.new(river.center + Vector3.new(0, 0.3, 0)) * turn)
end

local function decorateGruta(
	gruta: Gruta,
	env: Env,
	k: Kit,
	terrain: CavernTerrain.Handle,
	seed: number,
	rng: Random,
	bossFloor: boolean
): number
	local decor = Caverns.decor
	local folder = Instance.new("Folder")
	folder.Name = "Decoracao"
	folder.Parent = gruta.folder
	local floorY = gruta.center.Y
	local area = gruta.halfX * gruta.halfZ * 4
	local placed = 0

	-- Presas do Teto
	if #k.presas > 0 then
		for _ = 1, perArea(area, decor.stalactites) do
			local x = gruta.center.X + rng:NextNumber(-gruta.halfX + 6, gruta.halfX - 6)
			local z = gruta.center.Z + rng:NextNumber(-gruta.halfZ + 6, gruta.halfZ - 6)
			local template = pick(k.presas, rng)
			local ceiling = CavernTerrain.ceilingAt(gruta, x, z, seed)
			local maxLength = ceiling + 2 - decor.stalactiteClearance
			local scale = math.min(rng:NextNumber(0.7, 1.6), maxLength / template.Size.Y)
			if scale >= 0.35 then
				local half = template.Size.Y * scale / 2
				local position = Vector3.new(x, floorY + ceiling + 2 - half, z)
				placeMesh(template, folder, position, scale, rng, 6, false, env.rockColor)
				placed += 1
			end
		end
	end

	-- Gotas da Fenda (com luz)
	if #k.gotas > 0 and env.gotas > 0 then
		local count = math.clamp(perArea(area, env.gotas), 1, decor.gotasMax)
		for _ = 1, count do
			local x = gruta.center.X + rng:NextNumber(-gruta.halfX * 0.8, gruta.halfX * 0.8)
			local z = gruta.center.Z + rng:NextNumber(-gruta.halfZ * 0.8, gruta.halfZ * 0.8)
			local template = pick(k.gotas, rng)
			if placeGota(template, folder, x, z, floorY, CavernTerrain.ceilingAt(gruta, x, z, seed), rng, env) then
				placed += 1
			end
		end
	end

	-- Obstáculos no chão (não na Entrada: é onde o grupo nasce). As poças já estão em `obstacles` (plan).
	local used = 0
	local function fits(r: number): boolean
		return used + math.pi * r * r <= area * decor.obstacleMaxShare
	end
	local function use(p: Vector3, r: number)
		table.insert(gruta.obstacles, { position = p, radius = r })
		used += math.pi * r * r
	end
	if gruta.role ~= "Entrada" then
		-- rochedos de Terrain (domos de rocha irregulares, como os do lobby): servem de cobertura
		for _ = 1, perArea(area, decor.boulders) do
			local radius = between(decor.boulderRadius, rng)
			local r = radius * 1.15
			local spot = if fits(r) then floorSpot(gruta, r, rng) else nil
			if spot then
				local material = if rng:NextNumber() < 0.5 then env.wall[1] else env.wall[2]
				workspace.Terrain:FillBall(spot - Vector3.new(0, radius * 0.35, 0), radius, material)
				for _ = 1, 2 do
					local angle = rng:NextNumber(0, math.pi * 2)
					local small = radius * rng:NextNumber(0.45, 0.65)
					local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * rng:NextNumber(0.5, 0.75)
					workspace.Terrain:FillBall(spot + offset - Vector3.new(0, small * 0.3, 0), small, material)
				end
				use(spot, r)
				placed += 1
			end
		end
		-- Agulhas de Pedra (estalagmites)
		if #k.agulhas > 0 then
			for _ = 1, perArea(area, decor.stalagmites) do
				local template = pick(k.agulhas, rng)
				local scale = rng:NextNumber(0.8, 1.6)
				local r = footprint(template, scale)
				local spot = if fits(r) then floorSpot(gruta, r, rng) else nil
				if spot then
					local half = template.Size.Y * scale / 2
					placeMesh(
						template,
						folder,
						spot + Vector3.new(0, half - 0.5, 0),
						scale,
						rng,
						8,
						true,
						env.rockColor
					)
					use(spot, r)
					placed += 1
				end
			end
		end
	end

	-- Pedras na base das paredes (fora das bocas), quase todas dentro da rocha
	if #k.rochedos > 0 then
		for _, side in SIDES do
			local alongX = side == "N" or side == "S"
			local length = (if alongX then gruta.halfX else gruta.halfZ) * 2
			local half = if alongX then gruta.halfZ else gruta.halfX
			local outward = OUTWARD[side]
			local along = if alongX then Vector3.xAxis else Vector3.zAxis
			local mouthHere = false
			for _, mouth in allMouths(gruta) do
				mouthHere = mouthHere or mouth.dir == side
			end
			local n = math.max(1, math.floor(length / decor.wallRockSpacing))
			for i = 1, n do
				local t = -length / 2 + (i - 0.5) * length / n + rng:NextNumber(-6, 6)
				if not (mouthHere and math.abs(t) < Caverns.mouthWidth / 2 + 10) then
					local template = pick(k.rochedos, rng)
					local scale = rng:NextNumber(1.2, 2.2)
					local r = footprint(template, scale)
					-- o centro fica fora do chão útil: no máximo 3 studs da pedra entram nele
					local p = gruta.center + outward * (half + r - 3) + along * t
					local h = template.Size.Y * scale / 2
					placeMesh(template, folder, p + Vector3.new(0, h * 0.6, 0), scale, rng, 12, true, env.rockColor)
					placed += 1
				end
			end
		end
	end

	placed += placeCrystals(gruta, env, k, terrain, rng, folder, area, seed, fits, use)
	placed += placeGreens(gruta, env, k, terrain, rng, folder, area)

	placed += placeRootsAndRubble(gruta, env, k, terrain, rng, folder, area, seed)

	-- Rio de lava e a Ponte dos Poceiros (planejados)
	local river = gruta.river
	if river then
		placeRiver(gruta, river, folder)
		placed += 1
	end

	-- Poças (planejadas): lava com crosta; a água ganha uma luz ciano no meio (a água que brilha das Cisternas)
	local crusts: { Crust } = {}
	for _, pool in gruta.pools do
		if pool.kind == "Lava" then
			local crust = placeLavaPool(k, folder, pool, rng)
			if crust then
				table.insert(crusts, crust)
				placed += 1
			end
		else
			local holder = Instance.new("Part")
			holder.Name = "LuzDaAgua"
			holder.Transparency = 1
			holder.Size = Vector3.one
			holder.CFrame = CFrame.new(pool.position + Vector3.new(0, 1.5, 0))
			settle(holder, false)
			light(holder, decor.waterLight, decor.waterLightRange, decor.waterLightBrightness)
			holder.Parent = folder
		end
	end
	local crackLights = 0
	for _ = 1, perArea(area, env.cracks) do
		local x = gruta.center.X + rng:NextNumber(-gruta.halfX + 6, gruta.halfX - 6)
		local z = gruta.center.Z + rng:NextNumber(-gruta.halfZ + 6, gruta.halfZ - 6)
		local p = Vector3.new(x, floorY, z)
		local ok = not nearMouth(gruta, p, 4)
		if gruta.role == "Portal" then
			ok = ok and (p - gruta.center).Magnitude > decor.portalClearance + 8
		end
		for _, o in gruta.obstacles do
			ok = ok and (p - o.position).Magnitude > o.radius + 4
		end
		if ok then
			local position = p + Vector3.new(0, CavernTerrain.FLOOR_SURFACE, 0)
			local crust = placeCrack(k, folder, position, rng, crackLights < env.crackLights)
			if crust then
				crackLights += 1
				table.insert(crusts, crust)
				placed += 1
			end
		end
	end

	-- Chão: grama em algumas grutas e a crosta da lava
	local grass = gruta.role ~= "Portal" and env.grassChance > 0 and rng:NextNumber() < env.grassChance
	if grass or #crusts > 0 or river then
		local s = (seed % 991) * 0.37 + gruta.index * 1.9
		local threshold = 0.55 - env.grassCover * 1.1
		CavernTerrain.paintFloor(gruta.center, gruta.halfX + 4, gruta.halfZ + 4, function(x, z, current)
			if inCrust(crusts, x, z, s) then
				return CRACKED_LAVA
			end
			if river then
				local cross = if river.alongX then z - river.center.Z else x - river.center.X
				if math.abs(cross) < river.halfWidth + 3 + math.noise(x / 6, z / 6, s) * 2 then
					-- o leito e as margens: crosta de lava no rio de lava, lama no canal
					return if river.kind == "Lava" then CRACKED_LAVA else Enum.Material.Mud
				end
			end
			if
				grass
				and (current == env.floor[1] or current == env.floor[2])
				and math.noise(x / 26 + s, z / 26 - s, s * 0.5) > threshold
			then
				return Enum.Material.Grass
			end
			return nil
		end)
	end

	-- no ar: brasas no andar do chefão (a Antecâmara), brilhos nos outros; e as do ambiente
	particles(folder, gruta.center, gruta.halfX, gruta.halfZ, if bossFloor then "Brasas" else "Brilhos")
	if env.particles == "Esporos" and not bossFloor then
		particles(folder, gruta.center, gruta.halfX, gruta.halfZ, "Esporos")
	end
	return placed
end

-- Arena do chefão (O Último Poço): teto, borda e lava (poças e rachaduras no anel de fora); o meio fica livre
local function decorateArena(
	built: CavernBuilder.BuiltCavern,
	env: Env,
	k: Kit,
	seed: number,
	rng: Random,
	parent: Instance
): number
	local arena = built.arena
	if not arena then
		return 0
	end
	local center, radius = arena.center, arena.halfX
	local decor = Caverns.decor
	local placed = 0
	if #k.gotas > 0 then
		for i = 1, decor.arenaGotas do
			local angle = (i / decor.arenaGotas) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			local dist = radius * rng:NextNumber(0.35, 0.75)
			local x, z = center.X + math.cos(angle) * dist, center.Z + math.sin(angle) * dist
			local template = pick(k.gotas, rng)
			local ceiling = CavernTerrain.arenaCeilingAt(center, radius, x, z, seed)
			if placeGota(template, parent, x, z, center.Y, ceiling, rng, env) then
				placed += 1
			end
		end
	end
	if #k.presas > 0 then
		for _ = 1, perArea(math.pi * radius * radius, decor.stalactites) do
			local angle = rng:NextNumber(0, math.pi * 2)
			local dist = radius * math.sqrt(rng:NextNumber(0, 0.9))
			local x, z = center.X + math.cos(angle) * dist, center.Z + math.sin(angle) * dist
			local template = pick(k.presas, rng)
			local ceiling = CavernTerrain.arenaCeilingAt(center, radius, x, z, seed)
			local scale =
				math.min(rng:NextNumber(1.0, 2.2), (ceiling + 2 - decor.stalactiteClearance) / template.Size.Y)
			local half = template.Size.Y * scale / 2
			local position = Vector3.new(x, center.Y + ceiling + 2 - half, z)
			placeMesh(template, parent, position, scale, rng, 6, false, env.rockColor)
			placed += 1
		end
	end
	if #k.rochedos > 0 then
		local n = math.floor(2 * math.pi * radius / decor.wallRockSpacing)
		for i = 1, n do
			local angle = (i - 0.5) / n * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
			local dir = Vector3.new(math.sin(angle), 0, math.cos(angle))
			if dir.Z < 0.97 then -- não na boca (sul)
				local template = pick(k.rochedos, rng)
				local scale = rng:NextNumber(1.4, 2.6)
				local r = footprint(template, scale)
				local h = template.Size.Y * scale / 2
				local position = center + dir * (radius + r - 3) + Vector3.new(0, h * 0.6, 0)
				placeMesh(template, parent, position, scale, rng, 12, true, env.rockColor)
				placed += 1
			end
		end
	end
	for _, platform in built.arenaPlatforms do
		CavernPieces.platform(parent, platform.top, platform.size)
		placed += 1
	end
	-- lava
	local crusts: { Crust } = {}
	for _, pool in built.arenaPools do
		local crust = placeLavaPool(k, parent, pool, rng)
		if crust then
			table.insert(crusts, crust)
			placed += 1
		end
	end
	for _, d in parent:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Lava") then
			embersFrom(d)
		end
	end
	-- faíscas vermelhas no ar da arena inteira (designer, 28/11)
	particles(parent, center, radius * 0.9, radius * 0.9, "Brasas")
	for i = 1, decor.arenaCracks do
		local angle = (i / decor.arenaCracks) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local dir = Vector3.new(math.sin(angle), 0, math.cos(angle))
		if dir.Z < 0.9 then
			local p = center
				+ dir * radius * rng:NextNumber(0.55, 0.85)
				+ Vector3.new(0, CavernTerrain.FLOOR_SURFACE, 0)
			local crust = placeCrack(k, parent, p, rng, i % 3 == 0)
			if crust then
				table.insert(crusts, crust)
				placed += 1
			end
		end
	end
	if #crusts > 0 then
		local s = (seed % 991) * 0.37
		CavernTerrain.paintFloor(center, radius + 4, radius + 4, function(x, z)
			return if inCrust(crusts, x, z, s) then CRACKED_LAVA else nil
		end)
	end
	return placed
end

-- Decora o andar construído (depois do CavernTerrain.build). Devolve quantas peças foram colocadas. `yield`: cede o
-- thread depois de cada gruta (montagem aos poucos; o sorteio não muda: a mesma semente dá o mesmo andar).
function CavernDecor.place(
	built: CavernBuilder.BuiltCavern,
	env: Env,
	seed: number,
	terrain: CavernTerrain.Handle,
	yield: boolean?
): number
	local k = kit()
	local rng = Random.new(seed + 77)
	local placed = 0
	for _, gruta in built.grutas do
		placed += decorateGruta(gruta, env, k, terrain, seed, rng, built.arena ~= nil)
		if yield then
			task.wait()
		end
	end
	if built.arena then
		local folder = Instance.new("Folder")
		folder.Name = "DecoracaoArena"
		folder.Parent = built.folder
		placed += decorateArena(built, env, k, seed, rng, folder)
	end
	return placed
end

return table.freeze(CavernDecor)
