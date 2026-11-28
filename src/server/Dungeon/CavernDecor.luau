--!strict
-- Decoração da caverna de um andar (Torre 1; Balance/Caverns > decor): as formações de rocha do Lobby 1 (malhas low
-- poly em ServerStorage.Lobby1Modelos.Formacoes, as mesmas do lobby: padrão visual do jogo).
-- - Presas do Teto (estalactites) penduradas no teto de cada gruta; a ponta fica sempre acima de `stalactiteClearance`
--   do chão (guia: pontas de rocha só acima de 10 studs). Sem colisão.
-- - Agulhas de Pedra (estalagmites) e Rochedos Caídos no chão: obstáculos e cobertura, no máximo `obstacleMaxShare` do
--   chão, longe das bocas, do meio da gruta (e, na Gruta do Portal, do Portal e das placas) e fora da faixa de 8 studs
--   junto às paredes. Ficam em `gruta.obstacles` (os mobs não nascem em cima). A Entrada não tem obstáculos.
-- - Pedras encostadas na base das paredes, quase todas dentro da rocha (escondem a emenda do chão com a parede).
-- Sem os modelos no place (ex.: place do `rojo build`), não decora. Tudo sai da semente do andar.

local ServerStorage: ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)
local CavernBuilder = require(script.Parent.CavernBuilder)
local CavernTerrain = require(script.Parent.CavernTerrain)

local ROCK_COLORS = { Color3.fromRGB(215, 208, 232), Color3.fromRGB(190, 182, 210), Color3.fromRGB(228, 222, 240) }
local GOTA_COLOR = Color3.fromRGB(138, 60, 255) -- o roxo das Gotas e das luzes de cristal do lobby
local WALL_BAND = 8 -- guia: faixa lisa junto às paredes
local GAP = 6 -- espaço entre dois obstáculos

local CavernDecor = {}

local function templates(prefix: string): { MeshPart }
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

local function modelTemplates(prefix: string): { Model }
	local root = ServerStorage:FindFirstChild("Lobby1Modelos")
	local folder = root and root:FindFirstChild("Formacoes")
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

local function place(
	template: MeshPart,
	parent: Instance,
	position: Vector3,
	scale: number,
	rng: Random,
	tilt: number,
	collide: boolean
): MeshPart
	local p = template:Clone()
	p.Size = template.Size * scale
	p.Anchored = true
	p.Material = Enum.Material.Rock
	p.Color = ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)]
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = false
	p.CastShadow = collide
	p.CFrame = CFrame.new(position)
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		* CFrame.Angles(math.rad(rng:NextNumber(-tilt, tilt)), 0, math.rad(rng:NextNumber(-tilt, tilt)))
	p.Parent = parent
	return p
end

-- Gota da Fenda: estalactite com uma gota de cristal roxo que ilumina em volta (guia: a luz vem das fontes do mundo).
-- A rocha fica 2 studs dentro do teto (`ceiling` = altura do teto acima de `floorY`); a ponta do cristal, acima de
-- `stalactiteClearance`.
local function placeGota(
	template: Model,
	parent: Instance,
	x: number,
	z: number,
	floorY: number,
	ceiling: number,
	rng: Random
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
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			if p.Name == "Cristal" then
				p.Material = Enum.Material.Neon
				p.Color = GOTA_COLOR
				local light = Instance.new("PointLight")
				light.Color = GOTA_COLOR
				light.Range = decor.gotaLightRange
				light.Brightness = decor.gotaLightBrightness
				light.Shadows = false -- celular: sombra só nas fontes principais (guia)
				light.Parent = p
			else
				p.Material = Enum.Material.Rock
				p.Color = ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)]
			end
		end
	end
	gota.Parent = parent
	return true
end

local function footprint(template: MeshPart, scale: number): number
	return math.max(template.Size.X, template.Size.Z) / 2 * scale
end

-- Ponto do chão livre para um obstáculo de raio `r` (nil se não achou).
local function floorSpot(gruta: CavernBuilder.Gruta, r: number, rng: Random): Vector3?
	local decor = Caverns.decor
	local mx = gruta.halfX - WALL_BAND - r
	local mz = gruta.halfZ - WALL_BAND - r
	if mx <= 0 or mz <= 0 then
		return nil
	end
	local clear = if gruta.role == "Portal" then decor.portalClearance else decor.centerClearance
	for _ = 1, 25 do
		local p = gruta.center + Vector3.new(rng:NextNumber(-mx, mx), 0, rng:NextNumber(-mz, mz))
		local ok = (p - gruta.center).Magnitude >= clear + r
		for _, mouth in gruta.mouths do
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

local function decorateGruta(
	gruta: CavernBuilder.Gruta,
	seed: number,
	rng: Random,
	presas: { MeshPart },
	agulhas: { MeshPart },
	rochedos: { MeshPart },
	gotas: { Model }
): number
	local decor = Caverns.decor
	local folder = Instance.new("Folder")
	folder.Name = "Decoracao"
	folder.Parent = gruta.folder
	local floorY = gruta.center.Y
	local area = gruta.halfX * gruta.halfZ * 4
	local placed = 0

	-- Presas do Teto
	if #presas > 0 then
		for _ = 1, math.round(area / 10000 * decor.stalactites) do
			local x = gruta.center.X + rng:NextNumber(-gruta.halfX + 6, gruta.halfX - 6)
			local z = gruta.center.Z + rng:NextNumber(-gruta.halfZ + 6, gruta.halfZ - 6)
			local template = presas[rng:NextInteger(1, #presas)]
			local ceiling = CavernTerrain.ceilingAt(gruta, x, z, seed)
			local maxLength = ceiling + 2 - decor.stalactiteClearance
			local scale = math.min(rng:NextNumber(0.7, 1.6), maxLength / template.Size.Y)
			if scale >= 0.35 then
				local half = template.Size.Y * scale / 2
				place(template, folder, Vector3.new(x, floorY + ceiling + 2 - half, z), scale, rng, 6, false)
				placed += 1
			end
		end
	end

	-- Gotas da Fenda (com luz)
	if #gotas > 0 then
		local count = math.clamp(math.round(area / 10000 * decor.gotas), 1, decor.gotasMax)
		for _ = 1, count do
			local x = gruta.center.X + rng:NextNumber(-gruta.halfX * 0.8, gruta.halfX * 0.8)
			local z = gruta.center.Z + rng:NextNumber(-gruta.halfZ * 0.8, gruta.halfZ * 0.8)
			local template = gotas[rng:NextInteger(1, #gotas)]
			if placeGota(template, folder, x, z, floorY, CavernTerrain.ceilingAt(gruta, x, z, seed), rng) then
				placed += 1
			end
		end
	end

	-- Obstáculos no chão (não na Entrada: é onde o grupo nasce)
	if gruta.role ~= "Entrada" then
		local used = 0
		local function fits(r: number): boolean
			return used + math.pi * r * r <= area * decor.obstacleMaxShare
		end
		-- rochedos de Terrain (domos de rocha irregulares, como os do lobby): servem de cobertura
		for _ = 1, math.round(area / 10000 * decor.boulders) do
			local radius = rng:NextNumber(decor.boulderRadius[1], decor.boulderRadius[2])
			local r = radius * 1.15
			local spot = if fits(r) then floorSpot(gruta, r, rng) else nil
			if spot then
				local material = if rng:NextNumber() < 0.5 then Enum.Material.Basalt else Enum.Material.Rock
				workspace.Terrain:FillBall(spot - Vector3.new(0, radius * 0.35, 0), radius, material)
				for _ = 1, 2 do
					local angle = rng:NextNumber(0, math.pi * 2)
					local small = radius * rng:NextNumber(0.45, 0.65)
					local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * rng:NextNumber(0.5, 0.75)
					workspace.Terrain:FillBall(spot + offset - Vector3.new(0, small * 0.3, 0), small, material)
				end
				table.insert(gruta.obstacles, { position = spot, radius = r })
				used += math.pi * r * r
				placed += 1
			end
		end
		-- Agulhas de Pedra (estalagmites)
		if #agulhas > 0 then
			for _ = 1, math.round(area / 10000 * decor.stalagmites) do
				local template = agulhas[rng:NextInteger(1, #agulhas)]
				local scale = rng:NextNumber(0.8, 1.6)
				local r = footprint(template, scale)
				local spot = if fits(r) then floorSpot(gruta, r, rng) else nil
				if spot then
					local half = template.Size.Y * scale / 2
					place(template, folder, spot + Vector3.new(0, half - 0.5, 0), scale, rng, 8, true)
					table.insert(gruta.obstacles, { position = spot, radius = r })
					used += math.pi * r * r
					placed += 1
				end
			end
		end
	end

	-- Pedras na base das paredes (fora das bocas), quase todas dentro da rocha
	if #rochedos > 0 then
		for _, side in { "N", "S", "E", "W" } do
			local alongX = side == "N" or side == "S"
			local length = (if alongX then gruta.halfX else gruta.halfZ) * 2
			local half = if alongX then gruta.halfZ else gruta.halfX
			local outward = if side == "N"
				then Vector3.new(0, 0, -1)
				elseif side == "S" then Vector3.new(0, 0, 1)
				elseif side == "E" then Vector3.new(1, 0, 0)
				else Vector3.new(-1, 0, 0)
			local along = if alongX then Vector3.new(1, 0, 0) else Vector3.new(0, 0, 1)
			local mouthHere = false
			for _, mouth in gruta.mouths do
				mouthHere = mouthHere or mouth.dir == side
			end
			local n = math.max(1, math.floor(length / decor.wallRockSpacing))
			for i = 1, n do
				local t = -length / 2 + (i - 0.5) * length / n + rng:NextNumber(-6, 6)
				if not (mouthHere and math.abs(t) < Caverns.mouthWidth / 2 + 10) then
					local template = rochedos[rng:NextInteger(1, #rochedos)]
					local scale = rng:NextNumber(1.2, 2.2)
					local r = footprint(template, scale)
					-- o centro fica fora do chão útil: no máximo 3 studs da pedra entram nele
					local p = gruta.center + outward * (half + r - 3) + along * t
					local h = template.Size.Y * scale / 2
					place(template, folder, p + Vector3.new(0, h * 0.6, 0), scale, rng, 12, true)
					placed += 1
				end
			end
		end
	end
	return placed
end

-- Arena do chefão: só o teto e a borda (sem obstáculos no chão da luta)
local function decorateArena(
	center: Vector3,
	radius: number,
	seed: number,
	rng: Random,
	parent: Instance,
	presas: { MeshPart },
	rochedos: { MeshPart },
	gotas: { Model }
): number
	local decor = Caverns.decor
	local placed = 0
	if #gotas > 0 then
		for i = 1, decor.arenaGotas do
			local angle = (i / decor.arenaGotas) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			local dist = radius * rng:NextNumber(0.35, 0.75)
			local x, z = center.X + math.cos(angle) * dist, center.Z + math.sin(angle) * dist
			local template = gotas[rng:NextInteger(1, #gotas)]
			if
				placeGota(
					template,
					parent,
					x,
					z,
					center.Y,
					CavernTerrain.arenaCeilingAt(center, radius, x, z, seed),
					rng
				)
			then
				placed += 1
			end
		end
	end
	if #presas > 0 then
		local count = math.round(math.pi * radius * radius / 10000 * decor.stalactites)
		for _ = 1, count do
			local angle = rng:NextNumber(0, math.pi * 2)
			local dist = radius * math.sqrt(rng:NextNumber(0, 0.9))
			local x, z = center.X + math.cos(angle) * dist, center.Z + math.sin(angle) * dist
			local template = presas[rng:NextInteger(1, #presas)]
			local ceiling = CavernTerrain.arenaCeilingAt(center, radius, x, z, seed)
			local scale =
				math.min(rng:NextNumber(1.0, 2.2), (ceiling + 2 - decor.stalactiteClearance) / template.Size.Y)
			local half = template.Size.Y * scale / 2
			place(template, parent, Vector3.new(x, center.Y + ceiling + 2 - half, z), scale, rng, 6, false)
			placed += 1
		end
	end
	if #rochedos > 0 then
		local n = math.floor(2 * math.pi * radius / decor.wallRockSpacing)
		for i = 1, n do
			local angle = (i - 0.5) / n * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
			local dir = Vector3.new(math.sin(angle), 0, math.cos(angle))
			if dir.Z < 0.97 then -- não na boca (sul)
				local template = rochedos[rng:NextInteger(1, #rochedos)]
				local scale = rng:NextNumber(1.4, 2.6)
				local r = footprint(template, scale)
				local h = template.Size.Y * scale / 2
				place(
					template,
					parent,
					center + dir * (radius + r - 3) + Vector3.new(0, h * 0.6, 0),
					scale,
					rng,
					12,
					true
				)
				placed += 1
			end
		end
	end
	return placed
end

-- Decora o andar construído. Devolve quantas peças foram colocadas (0 sem os modelos no place).
function CavernDecor.place(built: CavernBuilder.BuiltCavern, seed: number): number
	local presas = templates("PresaDoTeto")
	local agulhas = templates("AgulhaDePedra")
	local rochedos = templates("RochedoCaido")
	local gotas = modelTemplates("GotaDaFenda")
	local rng = Random.new(seed + 77)
	local placed = 0
	for _, gruta in built.grutas do
		placed += decorateGruta(gruta, seed, rng, presas, agulhas, rochedos, gotas)
	end
	local arena = built.arena
	if arena then
		local folder = Instance.new("Folder")
		folder.Name = "DecoracaoArena"
		folder.Parent = built.folder
		placed += decorateArena(arena.center, arena.halfX, seed, rng, folder, presas, rochedos, gotas)
	end
	return placed
end

return table.freeze(CavernDecor)
