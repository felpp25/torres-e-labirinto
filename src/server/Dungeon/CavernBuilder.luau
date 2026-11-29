--!strict
-- Constrói um andar em CAVERNA (CavernGenerator): a geometria de cada gruta (retângulo útil e bocas no meio das paredes
-- onde há ligação), as gargantas entre as bocas e, no andar 5 (fixo), a Antecâmara e a arena redonda do chefão (Guia de
-- Designer, seção 5). Com `Caverns.terrain.enabled`, as paredes, o chão e o teto são rocha de Terrain (CavernTerrain) e
-- aqui só ficam as pastas e a geometria; sem ele, o greybox de Parts (piso e paredes retas).
-- Coordenadas: célula (x, y) -> origem + (x, 0, y) × cellSize; o topo do piso fica na altura da origem.
-- Segredo (CavernGenerator): a Gruta Esquecida é uma gruta como as outras (role "Segredo", com a boca da Vereda); a
-- gruta vizinha guarda a boca oculta em `secretMouth` (não está em `mouths`: não é passagem conhecida) e o andar
-- guarda o conjunto em `secret`.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)
local CavernGenerator = require(script.Parent.CavernGenerator)
local RoomBuilder = require(script.Parent.RoomBuilder)

export type Mouth = {
	dir: CavernGenerator.Dir,
	position: Vector3, -- meio da boca, no chão, no plano da parede (borda do retângulo útil)
	outward: Vector3, -- para fora da gruta
	-- meio da garganta na fronteira entre as duas células: só a garganta passa ali (as paredes irregulares de cada gruta
	-- ficam dentro da própria célula), então um Véu nesse ponto fecha a passagem inteira
	gate: Vector3,
}

-- Rocha, estalagmite ou outro obstáculo no chão (círculo): os mobs não nascem em cima
export type Obstacle = { position: Vector3, radius: number }

-- Poça (água nas Cisternas, lava nos Poços de Calor): o Terrain afunda o chão num círculo irregular de raio `radius`
export type Pool = { position: Vector3, radius: number, kind: "Water" | "Lava" }

-- Rio de parede a parede, no meio da gruta, perpendicular ao caminho. Lava (Poços de Calor): fundo, queima, a Ponte
-- dos Poceiros passa por cima. Água (Cisternas): o canal raso com correnteza (`flow` = +1 ou -1 ao longo do eixo).
-- `alongX` = o rio corre em X; `halfLength` vai até dentro das paredes; `depth` = fundo do leito abaixo do chão.
export type River = {
	center: Vector3,
	alongX: boolean,
	halfWidth: number,
	halfLength: number,
	kind: "Lava" | "Water",
	depth: number,
	flow: number,
}

-- Perigo do ambiente no chão de uma gruta (CavernDecor.plan; o HazardService monta e dispara)
export type Hazard = { kind: Caverns.HazardKind, position: Vector3, radius: number }

-- Plataforma da arena (abrigo da ultimate): `top` = meio do topo, olhando para o centro da arena; `size` = lado
export type Platform = { top: CFrame, size: number }

export type Gruta = {
	index: number,
	kind: Caverns.GrutaKind,
	role: CavernGenerator.Role,
	pathIndex: number?,
	center: Vector3, -- centro do piso, na altura do topo do piso
	halfX: number, -- retângulo útil (o chão plano onde se luta)
	halfZ: number,
	mouths: { Mouth },
	folder: Folder,
	obstacles: { Obstacle }, -- preenchido pela decoração (CavernDecor)
	pools: { Pool }, -- planejadas pela decoração antes do Terrain (CavernDecor.plan)
	river: River?, -- idem
	hazards: { Hazard }, -- idem
	secretMouth: Mouth?, -- boca oculta da Vereda nesta parede (a decoração deixa livre, como uma boca)
}

-- Garganta reta entre duas bocas (pontos no chão, na borda de cada retângulo útil)
export type Garganta = { from: Vector3, to: Vector3 }

-- Segredo do andar: a Vereda Oculta vai da boca oculta da gruta `anchor` (`mouth`) até a boca da Gruta Esquecida
-- (`gruta`, `entrance`). `kind` e `open` são decididos antes do Terrain (DungeonService): com a boca fechada (Parede
-- Rachada, Cristal Adormecido), a rocha tapa a Vereda até o SecretService abrir.
export type Secret = {
	anchor: Gruta,
	gruta: Gruta,
	mouth: Mouth,
	entrance: Mouth,
	vereda: Garganta, -- de `mouth.position` até `entrance.position`
	kind: Caverns.SecretMouth,
	open: boolean,
}

export type BuiltCavern = {
	folder: Folder,
	grutas: { Gruta },
	gargantas: { Garganta },
	entrance: Gruta,
	portal: Gruta?, -- andares 1 a 4
	arena: RoomBuilder.Arena?, -- andar 5 (centro e raio: halfX)
	arenaPools: { Pool }, -- poças de lava na borda da arena (CavernDecor.plan)
	arenaPlatforms: { Platform }, -- Plataformas dos Poceiros (CavernDecor.plan; montadas no place)
	pathCount: number,
	secret: Secret?,
}

local OUTWARD: { [string]: Vector3 } = {
	N = Vector3.new(0, 0, -1),
	S = Vector3.new(0, 0, 1),
	E = Vector3.new(1, 0, 0),
	W = Vector3.new(-1, 0, 0),
}
local OPPOSITE: { [string]: string } = { N = "S", S = "N", E = "W", W = "E" }
local COLORS: { [string]: Color3 } = {
	Entrada = Color3.fromRGB(80, 120, 85),
	Caminho = Color3.fromRGB(92, 88, 104),
	Ramo = Color3.fromRGB(110, 92, 80),
	Portal = Color3.fromRGB(70, 92, 140),
	Segredo = Color3.fromRGB(120, 80, 140),
	Arena = Color3.fromRGB(110, 55, 50),
	Garganta = Color3.fromRGB(78, 74, 88),
}
local WALL_COLOR = Color3.fromRGB(55, 50, 64)

local CavernBuilder = {}

-- Greybox de Parts só sem o Terrain (com ele, as pastas ficam vazias até a decoração e o fluxo das grutas)
local function solid(): boolean
	return not Caverns.terrain.enabled
end

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Parede reta de comprimento `length`, centrada em `center` (no chão), ao longo de X ou de Z; com boca, vira dois
-- pedaços e uma verga acima da boca.
local function wall(center: Vector3, alongX: boolean, length: number, mouth: boolean, parent: Instance)
	local h, t = Caverns.wallHeight, Caverns.wallThickness
	local function piece(name: string, segLength: number, shift: number, height: number, baseY: number)
		local size = if alongX then Vector3.new(segLength, height, t) else Vector3.new(t, height, segLength)
		local offset = if alongX
			then Vector3.new(shift, baseY + height / 2, 0)
			else Vector3.new(0, baseY + height / 2, shift)
		makePart(name, size, CFrame.new(center + offset), WALL_COLOR, parent)
	end
	if mouth then
		local w = Caverns.mouthWidth
		local seg = (length - w) / 2
		piece("Wall", seg, -(w / 2 + seg / 2), h, 0)
		piece("Wall", seg, w / 2 + seg / 2, h, 0)
		piece("Lintel", w, 0, h - Caverns.mouthHeight, Caverns.mouthHeight)
	else
		piece("Wall", length, 0, h, 0)
	end
end

local function floorSlab(name: string, center: Vector3, sizeX: number, sizeZ: number, color: Color3, parent: Instance)
	local ft = Caverns.floorThickness
	makePart(name, Vector3.new(sizeX, ft, sizeZ), CFrame.new(center - Vector3.new(0, ft / 2, 0)), color, parent)
end

-- Gruta retangular: piso, 4 paredes (com boca nos lados de `links`). `gateDistance` = do centro até a fronteira da
-- célula (onde fica o ponto `gate` de cada boca).
local function buildGruta(
	index: number,
	kind: Caverns.GrutaKind,
	role: CavernGenerator.Role,
	pathIndex: number?,
	center: Vector3,
	halfX: number,
	halfZ: number,
	links: { [string]: boolean },
	gateDistance: number,
	parent: Instance
): Gruta
	local folder = Instance.new("Folder")
	folder.Name = `Gruta_{index}_{role}_{kind}`
	folder.Parent = parent
	if solid() then
		floorSlab("Floor", center, halfX * 2, halfZ * 2, COLORS[role], folder)
	end
	local t = Caverns.wallThickness
	local mouths: { Mouth } = {}
	for dir, outward in OUTWARD do
		local alongX = dir == "N" or dir == "S"
		local half = if alongX then halfZ else halfX
		local length = (if alongX then halfX else halfZ) * 2 + t * 2 -- fecha os cantos
		local hasMouth = links[dir] == true
		if solid() then
			wall(center + outward * (half + t / 2), alongX, length, hasMouth, folder)
		end
		if hasMouth then
			table.insert(mouths, {
				dir = dir,
				position = center + outward * half,
				outward = outward,
				gate = center + outward * math.max(gateDistance, half),
			})
		end
	end
	return {
		index = index,
		kind = kind,
		role = role,
		pathIndex = pathIndex,
		center = center,
		halfX = halfX,
		halfZ = halfZ,
		mouths = mouths,
		folder = folder,
		obstacles = {},
		pools = {},
		river = nil,
		hazards = {},
		secretMouth = nil,
	}
end

-- Garganta reta de `from` até `to` (pontos no chão, alinhados em X ou Z): piso e duas paredes no greybox.
local function garganta(from: Vector3, to: Vector3, parent: Instance, list: { Garganta })
	local length = (to - from).Magnitude
	table.insert(list, { from = from, to = to })
	if length < 0.5 or not solid() then
		return
	end
	local mid = (from + to) / 2
	local alongX = math.abs(to.X - from.X) > math.abs(to.Z - from.Z)
	local w, t = Caverns.gargantaWidth, Caverns.wallThickness
	floorSlab("GargantaFloor", mid, if alongX then length else w, if alongX then w else length, COLORS.Garganta, parent)
	local side = if alongX then Vector3.new(0, 0, 1) else Vector3.new(1, 0, 0)
	for _, sign in { -1, 1 } do
		wall(mid + side * sign * (w / 2 + t / 2), alongX, length, false, parent)
	end
end

local function halfSizes(kind: Caverns.GrutaKind, longAxis: "X" | "Z", side: number?): (number, number)
	if side then
		return side / 2, side / 2
	end
	local size = Caverns.sizes[kind]
	if longAxis == "X" then
		return size.z / 2, size.x / 2
	end
	return size.x / 2, size.z / 2
end

function CavernBuilder.build(plan: CavernGenerator.CavernPlan, origin: Vector3, parent: Instance): BuiltCavern
	local folder = Instance.new("Folder")
	folder.Name = `Floor_{plan.floorNumber}`
	local grutas: { Gruta } = {}
	local byCell: { [string]: Gruta } = {}
	local entrance: Gruta? = nil
	local portal: Gruta? = nil
	for _, gp in plan.grutas do
		local center = origin + Vector3.new(gp.x, 0, gp.y) * Caverns.cellSize
		local halfX, halfZ = halfSizes(gp.kind, gp.longAxis, gp.side)
		-- a Gruta Esquecida tem a boca da Vereda (para o lado da gruta dona do segredo), sem garganta
		local links: { [string]: boolean } = gp.links
		local secretPlan = plan.secret
		if secretPlan and secretPlan.gruta == gp.index then
			links = { [OPPOSITE[secretPlan.dir]] = true }
		end
		local gruta = buildGruta(
			gp.index,
			gp.kind,
			gp.role,
			gp.pathIndex,
			center,
			halfX,
			halfZ,
			links,
			Caverns.cellSize / 2,
			folder
		)
		table.insert(grutas, gruta)
		byCell[`{gp.x},{gp.y}`] = gruta
		if gp.role == "Entrada" then
			entrance = gruta
		elseif gp.role == "Portal" then
			portal = gruta
		end
	end
	-- Gargantas: uma por ligação, criada pela gruta do lado Leste/Sul da dupla
	local gargantasFolder = Instance.new("Folder")
	gargantasFolder.Name = "Gargantas"
	gargantasFolder.Parent = folder
	local gargantas: { Garganta } = {}
	for _, gp in plan.grutas do
		local a = byCell[`{gp.x},{gp.y}`]
		for _, dir in { "E", "S" } do
			if gp.links[dir] then
				local step = OUTWARD[dir]
				local b = byCell[`{gp.x + step.X},{gp.y + step.Z}`]
				local halfA = if dir == "E" then a.halfX else a.halfZ
				local halfB = if dir == "E" then b.halfX else b.halfZ
				garganta(a.center + step * halfA, b.center - step * halfB, gargantasFolder, gargantas)
			end
		end
	end
	assert(entrance and portal, "andar em caverna sem Entrada ou sem Portal")
	-- Segredo: a boca oculta no meio da parede da gruta vizinha e a Vereda até a boca da Gruta Esquecida
	local secret: Secret? = nil
	local secretPlan = plan.secret
	if secretPlan then
		local anchor, forgotten = grutas[secretPlan.anchor], grutas[secretPlan.gruta]
		local outward = OUTWARD[secretPlan.dir]
		local half = if secretPlan.dir == "E" or secretPlan.dir == "W" then anchor.halfX else anchor.halfZ
		local mouth: Mouth = {
			dir = secretPlan.dir,
			position = anchor.center + outward * half,
			outward = outward,
			gate = anchor.center + outward * Caverns.cellSize / 2,
		}
		anchor.secretMouth = mouth
		local entranceMouth = forgotten.mouths[1]
		assert(entranceMouth, "Gruta Esquecida sem a boca da Vereda")
		secret = {
			anchor = anchor,
			gruta = forgotten,
			mouth = mouth,
			entrance = entranceMouth,
			vereda = { from = mouth.position, to = entranceMouth.position },
			kind = "Rachada", -- o DungeonService escolhe pelo ambiente antes do Terrain
			open = false,
		}
	end
	folder.Parent = parent
	return {
		folder = folder,
		grutas = grutas,
		gargantas = gargantas,
		entrance = entrance,
		portal = portal,
		arena = nil,
		arenaPools = {},
		arenaPlatforms = {},
		pathCount = plan.pathCount,
		secret = secret,
	}
end

-- Andar 5 (fixo): a Antecâmara ao sul, uma garganta e a arena redonda no meio da grade.
function CavernBuilder.buildBossFloor(floorNumber: number, origin: Vector3, parent: Instance): BuiltCavern
	local folder = Instance.new("Folder")
	folder.Name = `Floor_{floorNumber}`
	local middle = (Caverns.gridSize - 1) / 2 * Caverns.cellSize
	local center = origin + Vector3.new(middle, 0, middle)
	local radius = Caverns.arenaDiameter / 2
	local t = Caverns.wallThickness

	local arenaFolder = Instance.new("Folder")
	arenaFolder.Name = "Arena"
	arenaFolder.Parent = folder
	if solid() then
		local ft = Caverns.floorThickness
		local disc = makePart(
			"Floor",
			Vector3.new(ft, Caverns.arenaDiameter + t * 2, Caverns.arenaDiameter + t * 2),
			CFrame.new(center - Vector3.new(0, ft / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			COLORS.Arena,
			arenaFolder
		)
		disc.Shape = Enum.PartType.Cylinder
		-- Parede redonda: polígono de N lados; o lado voltado para o sul (+z) fica aberto (boca para a garganta)
		local n = Caverns.arenaWallSegments
		local chord = 2 * (radius + t) * math.sin(math.pi / n) + 0.5
		for k = 1, n - 1 do
			local angle = 2 * math.pi * k / n
			local dir = Vector3.new(math.sin(angle), 0, math.cos(angle))
			local position = center + dir * (radius + t / 2) + Vector3.new(0, Caverns.wallHeight / 2, 0)
			makePart(
				"Wall",
				Vector3.new(chord, Caverns.wallHeight, t),
				CFrame.lookAt(position, position + dir),
				WALL_COLOR,
				arenaFolder
			)
		end
		-- o lado sul: parede reta com uma boca do tamanho da garganta (o lado do polígono é mais largo que ela)
		wall(center + Vector3.new(0, 0, radius + t / 2), true, chord, true, arenaFolder)
	end

	local entradaKind: Caverns.GrutaKind = "Entrada"
	local antHalf = Caverns.sizes[entradaKind].x / 2
	local antCenter = center + Vector3.new(0, 0, radius + Caverns.arenaGarganta + antHalf)
	local entrance = buildGruta(1, "Entrada", "Entrada", nil, antCenter, antHalf, antHalf, { N = true }, 0, folder)
	local gargantas: { Garganta } = {}
	garganta(center + Vector3.new(0, 0, radius), antCenter - Vector3.new(0, 0, antHalf), folder, gargantas)

	folder.Parent = parent
	return {
		folder = folder,
		grutas = { entrance },
		gargantas = gargantas,
		entrance = entrance,
		portal = nil,
		arena = {
			center = center,
			halfX = radius,
			halfZ = radius,
			bossSpawn = center - Vector3.new(0, 0, Caverns.bossSpawnOffset),
		},
		arenaPools = {},
		arenaPlatforms = {},
		pathCount = 0,
		secret = nil,
	}
end

return table.freeze(CavernBuilder)
