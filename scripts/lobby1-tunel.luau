--!strict
-- Monta o TÚNEL DOS ECOS (Lobby 1; BRIEFING-LOBBY1, fase 6): a passagem secreta de trás da Cascata do Abismo (Lago
-- Espelhado, nordeste) até o Arquivo Soterrado (noroeste), por dentro da rocha atrás do altar. NÃO faz parte do jogo:
-- rode no datamodel Edit (MCP execute_luau), DEPOIS do lobby1-terreno (que reescreve o Terrain e apagaria o túnel),
-- do lobby1-lago e do lobby1-arquivo. Refaz a pasta Workspace/Lobby1/Roleplay/Túnel dos Ecos inteira.
--
-- Decisões do designer de 29/11: Parede dos Nomes no meio (texto em Story/Inscriptions; o cliente escreve na pedra),
-- saída no Arquivo por uma estante de pedra que gira (porta do RoleplayService que fecha sozinha), cristais que acendem
-- quando alguém passa (tag CristalEco: client/Controllers/EchoCrystalController), Musgo-Lume e gotas, restos dos
-- poceiros (escoras, trilhos, carrinho tombado, picareta) e pedras para pular até atrás da queda.
--
-- 1) Terrain: escava o túnel pela função de distância do caminho (PATH: cada ponto com o chão, a meia-largura e a
--    altura; corte em "arco quadrado", superelipse de grau 4) e aplaina o paredão em volta da porta do Arquivo. Nunca
--    mexe em células de água (o poço da cascata fica como está).
-- 2) Peças: scripts/blender/tunel.py -> asset ASSET_ID -> cache ServerStorage.Lobby1Modelos.Tunel; cristais (Drusas
--    do Lago), velas e livros (Arquivo), picareta, caixa e barril (Acampamento) vêm dos outros caches. As paredes são
--    achadas pela MESMA função de distância (sem raycast: logo depois de gravar, o Terrain do modo Edit responde velho).

local CollectionService: CollectionService = game:GetService("CollectionService")
local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

-- true = refaz só as peças (o Terrain já escavado fica; regravar o Terrain às vezes faz o Studio parar de desenhar)
local ONLY_PIECES = false

local Terrain = workspace.Terrain
local ASSET_ID = 87750414193767 -- TunelLobby1 (scripts/blender/tunel.py)
local RES = 4
local TEX_GOTA = "rbxassetid://112821217854243" -- gota d'água (scripts/lobby1-lago-texturas.py)
local ROCK, BASALT, GROUND, MUD, SLATE =
	Enum.Material.Rock, Enum.Material.Basalt, Enum.Material.Ground, Enum.Material.Mud, Enum.Material.Slate
local AIR, WATER = Enum.Material.Air, Enum.Material.Water

-- Caminho: x, z, chão (y), meia-largura e altura. Começa atrás da lâmina da cascata (x 160, paredão em z ≈ -245),
-- contorna por trás a reentrância do altar (aberta até z ≈ -308; a caverna acaba em z = -344) e sai no paredão
-- atrás da Estante dos Poceiros (x -140, z ≈ -240). Medido no Terrain em 29/11 (rocha maciça em y 0..16 a partir de
-- z = -312 em toda a largura).
local PATH: { { number } } = {
	{ 156, -243, 0.6, 5.0, 9.0 },
	{ 160, -254, 0.6, 6.5, 11.5 }, -- a gruta atrás da queda
	{ 158, -282, 0.4, 5.0, 10.5 },
	{ 146, -310, 0.0, 5.0, 10.5 },
	{ 116, -325, -0.4, 5.0, 11.0 },
	{ 60, -329, -0.8, 5.2, 11.0 },
	{ 0, -329, -1.0, 7.0, 12.5 }, -- o alargamento da Parede dos Nomes (na parede norte)
	{ -60, -329, -0.8, 5.2, 11.0 },
	{ -110, -324, -0.4, 5.0, 11.0 },
	{ -138, -306, 0.0, 5.0, 10.5 },
	{ -146, -280, 0.2, 5.0, 10.5 },
	{ -142, -256, 0.1, 5.0, 10.0 },
	{ -140, -244, 0.0, 5.0, 9.4 }, -- a porta: 10 de largura (a estante, na escala 1,3, tem 10,4 × 9,1)
	{ -140, -232, 0.0, 5.0, 9.4 },
}
local NAMES_VERTEX = 7 -- o ponto do PATH onde fica a Parede dos Nomes
local DOOR_X, DOOR_FACE = -140, -239 -- a porta do Arquivo: o paredão é aplainado em z = DOOR_FACE em volta dela
local FRAME_HALF, FRAME_TOP = 14, 16
local SHELF_SCALE = 1.3 -- a mesma das estantes do Arquivo
local REGION_LO, REGION_HI = Vector3.new(-156, -8, -344), Vector3.new(176, 20, -228)

-- pedras de pisar (x, z, modelo): da margem seca (x < 140) até a gruta atrás da queda, encostadas no paredão
local STONES = { { 143.2, -242.4, "PedraChata1" }, { 147.6, -243.6, "PedraChata2" }, { 151.6, -245.2, "PedraChata3" } }
local STONE_TOP = 1.0 -- 1,5 acima da água do Lago (y = -0,5)
local PEDRA_TOPO = 1.8 -- o topo da pedra no .py

local function n3(a: number, b: number, c: number, f: number): number
	return math.noise(a * f + 7.3, b * f - 3.1, c * f + 1.9)
end

-- ------------------------------------------------------------------ o caminho

type Sample = { x: number, z: number, floor: number, hw: number, h: number, dx: number, dz: number, s: number }

local segLength: { number } = {}
local startS: { number } = {}
local total = 0
for i = 1, #PATH - 1 do
	local a, b = PATH[i], PATH[i + 1]
	startS[i] = total
	segLength[i] = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
	total += segLength[i]
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- ponto do caminho a `s` studs do começo
local function at(s: number): Sample
	s = math.clamp(s, 0, total)
	for i = 1, #PATH - 1 do
		if s <= startS[i] + segLength[i] or i == #PATH - 1 then
			local a, b = PATH[i], PATH[i + 1]
			local t = math.clamp((s - startS[i]) / segLength[i], 0, 1)
			local dx, dz = (b[1] - a[1]) / segLength[i], (b[2] - a[2]) / segLength[i]
			return {
				x = lerp(a[1], b[1], t),
				z = lerp(a[2], b[2], t),
				floor = lerp(a[3], b[3], t),
				hw = lerp(a[4], b[4], t),
				h = lerp(a[5], b[5], t),
				dx = dx,
				dz = dz,
				s = s,
			}
		end
	end
	error("at")
end

-- distância horizontal até o caminho e o ponto mais perto
local function nearest(x: number, z: number): (number, Sample)
	local bestD, bestS = math.huge, 0
	for i = 1, #PATH - 1 do
		local a, b = PATH[i], PATH[i + 1]
		local ex, ez = b[1] - a[1], b[2] - a[2]
		local t = math.clamp(((x - a[1]) * ex + (z - a[2]) * ez) / (ex * ex + ez * ez), 0, 1)
		local px, pz = a[1] + ex * t, a[2] + ez * t
		local d = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
		if d < bestD then
			bestD, bestS = d, startS[i] + t * segLength[i]
		end
	end
	return bestD, at(bestS)
end

local function floorAt(x: number, z: number): number
	local _, p = nearest(x, z)
	return p.floor + n3(x, 0, z, 1 / 20) * 0.25
end

-- "Quanto dentro do túnel" (positivo = ar do túnel; negativo = rocha), com o ruído das paredes e do teto
local function inside(x: number, y: number, z: number): number
	local dist, p = nearest(x, z)
	local hw = p.hw + n3(x, y, z, 1 / 9) * 1.1 + n3(x, y, z, 1 / 3.5) * 0.35
	local h = p.h + n3(x, 0, z, 1 / 14) * 1.5
	local yf = p.floor + n3(x, 0, z, 1 / 20) * 0.25
	local u = math.clamp((y - yf) / h, 0, 1)
	local hwY = hw * (1 - u ^ 4) ^ 0.25
	return math.min(hwY - dist, y - yf)
end

-- O paredão aplainado em volta da porta do Arquivo (positivo = rocha)
local function frame(x: number, y: number, z: number): number
	local ax = math.abs(x - DOOR_X)
	if ax < FRAME_HALF and z < DOOR_FACE + 1 and z > DOOR_FACE - 12 and y < FRAME_TOP and y > -8 then
		return math.min(DOOR_FACE - z + n3(x, y, z, 1 / 3) * 0.3, FRAME_HALF - ax, FRAME_TOP - y, y + 8)
	end
	return -math.huge
end

-- ------------------------------------------------------------------ 1) Terrain

if not ONLY_PIECES then
	local region = Region3.new(REGION_LO, REGION_HI)
	local mats, occs = Terrain:ReadVoxels(region, RES)
	local size = mats.Size
	local changed = 0
	for i = 1, size.X do
		local x = REGION_LO.X + (i - 1) * RES + RES / 2
		for j = 1, size.Y do
			local y = REGION_LO.Y + (j - 1) * RES + RES / 2
			for k = 1, size.Z do
				local z = REGION_LO.Z + (k - 1) * RES + RES / 2
				local oldM, oldO = mats[i][j][k], occs[i][j][k]
				if oldM == WATER then
					continue -- o poço da cascata fica como está
				end
				local q = inside(x, y, z)
				local f = frame(x, y, z)
				if q < -6 and f == -math.huge then
					continue -- longe de tudo
				end
				local d = math.min(math.max(oldO * RES, f), -q)
				local occ = math.clamp(d / RES, 0, 1)
				local m = oldM
				if occ > 0 then
					local _, p = nearest(x, z)
					if y < p.floor + 0.5 and q > -RES * 1.5 and -q < RES * 2 then
						-- chão do túnel: pedra molhada na gruta da cascata, lama no começo, terra no resto
						m = if p.s < 14 then SLATE elseif p.s < 40 or n3(x, 0, z, 1 / 16) > 0.25 then MUD else GROUND
					elseif oldM == AIR or oldO < 0.5 or (q > -RES * 2 and oldM ~= ROCK and oldM ~= BASALT) then
						m = if n3(x, y, z, 1 / 18) > 0.15 then BASALT else ROCK -- parede nova (sem musgo nem terra)
					end
				else
					m = AIR
				end
				if occ ~= oldO or m ~= oldM then
					mats[i][j][k], occs[i][j][k] = m, occ
					changed += 1
				end
			end
		end
	end
	Terrain:WriteVoxels(region, RES, mats, occs)
	print(`Túnel: {changed} células, caminho de {math.floor(total)} studs`)
	-- pilares de pedra debaixo das pedras de pisar (a pedra lavrada fica por cima)
	for _, st in STONES do
		Terrain:FillCylinder(CFrame.new(st[1] :: number, -7, st[2] :: number), 12, 2.4, BASALT)
	end
end

-- ------------------------------------------------------------------ 2) cache das peças

local CENTERS: { [string]: Vector3 } = {
	Carrinho_Madeira = Vector3.new(-0.001, 1.333, 0.005),
	Carrinho_Metal = Vector3.new(0.006, 1.134, -0.003),
	Escora_Madeira = Vector3.new(-0.027, 4.504, -0.015),
	MusgoLume_Musgo = Vector3.new(-0.027, 0.174, -0.053),
	MusgoLume_Pontos = Vector3.new(0.014, 0.417, -0.118),
	ParedeDosNomes_Pedra = Vector3.new(0.003, 3.731, -0.193),
	PedraChata1_Pedra = Vector3.new(0.145, 0.524, -0.036),
	PedraChata2_Pedra = Vector3.new(-0.134, 0.522, 0.113),
	PedraChata3_Pedra = Vector3.new(-0.105, 0.525, 0.168),
	Trilho_Madeira = Vector3.new(0.003, 0.083, -0.048),
	Trilho_Metal = Vector3.new(0.003, 0.32, 0.001),
}
type Look = { material: Enum.Material, color: Color3, collide: boolean }
local function look(material: Enum.Material, r: number, g: number, b: number, collide: boolean): Look
	return { material = material, color = Color3.fromRGB(r, g, b), collide = collide }
end
local ROLES: { [string]: Look } = {
	Madeira = look(Enum.Material.Wood, 92, 64, 46, true), -- madeira velha e úmida
	Metal = look(Enum.Material.CorrodedMetal, 96, 80, 72, true),
	Trilho_Madeira = look(Enum.Material.Wood, 84, 60, 44, false), -- trilho no chão: não tropeça
	Trilho_Metal = look(Enum.Material.CorrodedMetal, 96, 80, 72, false),
	Pedra = look(Enum.Material.Rock, 205, 196, 222, true), -- a pedra clara do lobby (textura do pacote)
	Musgo = look(Enum.Material.Grass, 58, 92, 62, false),
	Pontos = look(Enum.Material.Neon, 60, 170, 92, false), -- Musgo-Lume: verde fundo (claro estoura com o Bloom)
}

local function buildCache(): Folder
	local source = InsertService:LoadAsset(ASSET_ID)
	local root = ServerStorage:FindFirstChild("Lobby1Modelos") :: Folder
	local old = root:FindFirstChild("Tunel")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Tunel"
	for _, d in source:GetDescendants() do
		if d:IsA("MeshPart") and CENTERS[d.Name] then
			local modelName, role = string.match(d.Name, "^([^_]+)_(.+)$")
			assert(modelName and role, d.Name)
			local model = folder:FindFirstChild(modelName) :: Model?
			if not model then
				local m = Instance.new("Model")
				m.Name = modelName
				m.Parent = folder
				model = m
			end
			assert(model, "modelo do cache")
			local part = d:Clone()
			part.Name = role
			local lk = ROLES[d.Name] or ROLES[role]
			assert(lk, "sem cor para " .. d.Name)
			part.Material = lk.material
			part.Color = lk.color
			part.Anchored = true
			part.CanCollide = lk.collide
			part.CanQuery = lk.collide
			part.CanTouch = false
			part.CFrame = CFrame.new(CENTERS[d.Name]) * CFrame.Angles(0, math.pi, 0)
			part.Parent = model
		end
	end
	for _, child in folder:GetChildren() do
		local m = child :: Model
		local primary = (m:FindFirstChild("Pedra") or m:FindFirstChild("Madeira") or m:FindFirstChildWhichIsA("MeshPart")) :: MeshPart
		m.PrimaryPart = primary
		primary.PivotOffset = primary.CFrame:Inverse() -- pivô na origem do Blender (a base)
	end
	folder.Parent = root
	source:Destroy()
	return folder
end

local cache = buildCache()
local models = ServerStorage:FindFirstChild("Lobby1Modelos") :: Folder
local lago = models:FindFirstChild("Lago") :: Folder
local arquivo = models:FindFirstChild("Arquivo") :: Folder
local arquivoFill = models:FindFirstChild("ArquivoEnchimento") :: Folder
local acampamento = models:FindFirstChild("Acampamento") :: Folder

local roleplay = workspace.Lobby1.Roleplay
local oldArea = roleplay:FindFirstChild("Túnel dos Ecos")
if oldArea then
	oldArea:Destroy()
end
local area = Instance.new("Model")
area.Name = "Túnel dos Ecos"
area.ModelStreamingMode = Enum.ModelStreamingMode.Default
area.Parent = roleplay

-- ------------------------------------------------------------------ ajudantes

local function folder(name: string, parent: Instance?): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent or area
	return f
end

local function put(source: Folder, name: string, cframe: CFrame, parent: Instance, scale: number?): Model
	local model = (source:FindFirstChild(name) :: Model):Clone()
	if scale and scale ~= 1 then
		model:ScaleTo(scale)
	end
	model:PivotTo(cframe)
	model.Parent = parent
	return model
end

local function holder(name: string, cframe: CFrame, size: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
	return p
end

local function light(parent: Instance, color: Color3, range: number, brightness: number, flicker: boolean): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
	if flicker then
		CollectionService:AddTag(l, "Tremula") -- o FlameController faz oscilar (Keys.Tags.FlameLight)
	end
	return l
end

-- base no chão do túnel em `s`, olhando para a frente do caminho (frente das peças = -z)
local function onPath(s: number, side: number?): (CFrame, Sample)
	local p = at(s)
	local x, z = p.x + (side or 0) * -p.dz, p.z + (side or 0) * p.dx
	local pos = Vector3.new(x, floorAt(x, z), z)
	return CFrame.lookAt(pos, pos + Vector3.new(p.dx, 0, p.dz)), p
end

-- a parede do túnel em `s`, do lado `side` (+1 = esquerda de quem anda pelo caminho), na altura `up` acima do chão:
-- devolve o ponto na rocha e a normal (para dentro do túnel)
local function wallAt(s: number, side: number, up: number): (Vector3, Vector3)
	local p = at(s)
	local nx, nz = -p.dz * side, p.dx * side
	local y = p.floor + up
	local r = 0
	while r < 14 and inside(p.x + nx * r, y, p.z + nz * r) > 0 do
		r += 0.2
	end
	return Vector3.new(p.x + nx * r, y, p.z + nz * r), Vector3.new(-nx, 0, -nz)
end

-- CFrame com o "para cima" do modelo apontando para `up` (peças coladas na parede)
local function upAlong(pos: Vector3, up: Vector3, spin: number): CFrame
	local ref = if math.abs(up.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	local right = ref:Cross(up).Unit
	return CFrame.fromMatrix(pos, right, up) * CFrame.Angles(0, spin, 0)
end

local rng = Random.new(4421)
local namesS = startS[NAMES_VERTEX]

-- ------------------------------------------------------------------ pedras de pisar

local stones = folder("Pedras de Pisar")
for _, st in STONES do
	put(
		cache,
		st[3] :: string,
		CFrame.new(st[1] :: number, STONE_TOP - PEDRA_TOPO, st[2] :: number) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0),
		stones
	)
end

-- ------------------------------------------------------------------ restos dos poceiros

local remains = folder("Restos dos Poceiros")
-- escoras: um quadro a cada ~30 studs (fora da Parede dos Nomes e da porta)
local s = 22
while s < total - 22 do
	if math.abs(s - namesS) > 16 then
		local cf, p = onPath(s)
		local scale = math.clamp((2 * p.hw - 1.4) / 8.7, 0.85, 1.05)
		local frameModel =
			put(cache, "Escora", cf * CFrame.Angles(0, math.rad(rng:NextNumber(-4, 4)), 0), remains, scale)
		frameModel.Name = "Escora"
	end
	s += rng:NextNumber(26, 34)
end
-- trilhos: um trecho do lado do Lago e outro do lado do Arquivo; o carrinho tombado onde o primeiro acaba
local function rails(s0: number, s1: number)
	local k = s0
	while k + 8 <= s1 do
		local a, b = at(k), at(k + 8)
		local mid = Vector3.new((a.x + b.x) / 2, 0, (a.z + b.z) / 2)
		local pos = Vector3.new(mid.X, floorAt(mid.X, mid.Z) - 0.05, mid.Z)
		put(cache, "Trilho", CFrame.lookAt(pos, pos + Vector3.new(b.x - a.x, 0, b.z - a.z)), remains)
		k += 8
	end
end
rails(30, 118)
rails(total - 150, total - 70)
do
	local cf = onPath(124, 1.6)
	-- de lado: gira 90° em z na origem (as rodas para a parede); sobe metade da largura da caçamba
	put(cache, "Carrinho", cf * CFrame.new(0, 1.3, 0) * CFrame.Angles(0.15, 0.3, math.rad(92)), remains)
	put(acampamento, "Picareta", onPath(128, -2.4) * CFrame.Angles(math.rad(86), math.rad(40), 0), remains)
	put(acampamento, "Caixa", onPath(total - 64, -2.6) * CFrame.Angles(0, 0.4, 0), remains, 0.9)
	put(acampamento, "Barril", onPath(total - 59, -3.0) * CFrame.Angles(0, 1.1, math.rad(4)), remains)
end

-- ------------------------------------------------------------------ Parede dos Nomes

local names = folder("Parede dos Nomes")
do
	local p = at(namesS)
	-- na parede norte (side +1 = (-dz, dx): andando para -x, o normal aponta para -z): a laje de costas para a rocha
	local wallPoint = wallAt(namesS, 1, 3)
	-- 3 studs à frente da parede calculada: ao pé dela o Terrain real faz uma rampa (medido: até 3,7 studs de altura), que
	-- enterrava o degrau, as velas e metade dos nomes
	local base = Vector3.new(p.x, floorAt(p.x, wallPoint.Z + 3), wallPoint.Z + 3)
	local slabCf = CFrame.lookAt(base, base + Vector3.new(0, 0, 1)) -- a frente (-z local) para o túnel (+z)
	local slab = put(cache, "ParedeDosNomes", slabCf, names)
	slab.Name = "ParedeDosNomes"
	local back = put(cache, "ParedeDosNomes", slabCf * CFrame.new(0, -0.15, 1.2), names) -- fecha o vão até a rocha
	back.Name = "Fundo"
	-- a placa invisível onde o cliente escreve os nomes (face da frente da laje) e o prompt "Ler"
	local plate = holder("Inscricao", slabCf * CFrame.new(0, 0.3 + 3.25, -0.36), Vector3.new(8.4, 6.0, 0.1), slab)
	plate:SetAttribute("Inscricao", "ParedeDosNomes") -- Keys.InscriptionAttr
	CollectionService:AddTag(plate, "Inscricao") -- Keys.Tags.Inscription
	-- velas que alguém ainda acende no degrau, e a picareta encostada
	for _, v in { { "VelaDerretida", -3.1, -0.8 }, { "VelaDerretida", -2.3, -0.5 }, { "Velas", 2.6, -0.7 }, { "VelaDerretida", 3.4, -0.95 } } do
		put(arquivoFill, v[1] :: string, slabCf * CFrame.new(v[2] :: number, 0.6, v[3] :: number) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), names)
	end
	put(acampamento, "Picareta", slabCf * CFrame.new(5.6, 0, -1.1) * CFrame.Angles(0, math.rad(15), math.rad(-12)), names)
	light(holder("Luz das Velas", slabCf * CFrame.new(0, 1.6, -1.8), Vector3.one, names), Color3.fromRGB(255, 170, 96), 16, 0.9, true)
end

-- ------------------------------------------------------------------ cristais que acendem

local crystals = folder("Cristais")
local DIM = {
	Clara = Color3.fromRGB(62, 50, 86),
	Media = Color3.fromRGB(48, 38, 70),
	Escura = Color3.fromRGB(30, 24, 44),
}
local function crystal(cf: CFrame, scale: number)
	local m = put(lago, `Drusa{rng:NextInteger(1, 3)}`, cf, crystals, scale)
	m.Name = "CristalEco"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- chega inteiro no cliente (peças e luz juntas)
	for _, part in m:GetChildren() do
		if part:IsA("BasePart") then
			part.Material = Enum.Material.SmoothPlastic -- apagado (o cliente acende)
			part.Color = DIM[part.Name] or DIM.Media
			part.CanCollide = false
			part.CanQuery = false
		end
	end
	local core = (m:FindFirstChild("Clara") or m.PrimaryPart) :: BasePart
	local l = light(core, Color3.fromRGB(150, 80, 255), 12, 0, false)
	l.Enabled = false
	CollectionService:AddTag(m, "CristalEco") -- Keys.Tags.EchoCrystal
end
local side = 1
s = 8
while s < total - 10 do
	if math.abs(s - namesS) > 7 then
		-- no pé da parede, inclinado para o meio do túnel
		local wallPoint, normal = wallAt(s, side, 1)
		local pos = wallPoint + normal * 0.9
		pos = Vector3.new(pos.X, floorAt(pos.X, pos.Z) - 0.25, pos.Z)
		local up = (Vector3.yAxis + normal * 0.35).Unit
		crystal(upAlong(pos, up, rng:NextNumber(0, 6.28)), rng:NextNumber(0.8, 1.25))
		-- de vez em quando, outro tufo saindo da parede, mais alto
		if rng:NextNumber() < 0.35 then
			local hi, n2 = wallAt(s + 3, side, rng:NextNumber(3.5, 5.5))
			crystal(upAlong(hi + n2 * 0.2, (n2 + Vector3.yAxis * 0.4).Unit, rng:NextNumber(0, 6.28)), rng:NextNumber(0.55, 0.8))
		end
	end
	side = -side
	s += rng:NextNumber(12, 17)
end

-- ------------------------------------------------------------------ Musgo-Lume e gotas

local moss = folder("Musgo-Lume")
s = 4
while s < total - 6 do
	local sd = if rng:NextNumber() < 0.5 then 1 else -1
	local wallPoint, normal = wallAt(s, sd, 0.6)
	local pos = wallPoint + normal * 0.7
	put(cache, "MusgoLume", CFrame.new(pos.X, floorAt(pos.X, pos.Z), pos.Z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), moss, rng:NextNumber(0.8, 1.5))
	if rng:NextNumber() < 0.3 then -- na parede
		local hi, n2 = wallAt(s + 2, -sd, rng:NextNumber(2, 6))
		put(cache, "MusgoLume", upAlong(hi + n2 * 0.1, n2, rng:NextNumber(0, 6.28)), moss, rng:NextNumber(0.7, 1.1))
	end
	s += rng:NextNumber(6, 11)
end

local drips = folder("Gotas")
s = 18
while s < total - 12 do
	local p = at(s)
	local x, z = p.x + rng:NextNumber(-1.5, 1.5), p.z + rng:NextNumber(-1.5, 1.5)
	local floor = floorAt(x, z)
	local top = floor + 2
	while top < floor + 16 and inside(x, top, z) > 0 do
		top += 0.2
	end
	local fall = top - 0.4 - floor
	local spot = holder("Gota", CFrame.new(x, top - 0.4, z), Vector3.new(0.4, 0.2, 0.4), drips)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Gotas"
	e.Texture = TEX_GOTA
	e.Color = ColorSequence.new(Color3.fromRGB(190, 225, 235))
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Size = NumberSequence.new(0.22)
	e.Transparency = NumberSequence.new(0.2)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Speed = NumberRange.new(0)
	e.Acceleration = Vector3.new(0, -60, 0)
	e.Lifetime = NumberRange.new(math.sqrt(2 * fall / 60))
	e.Rate = rng:NextNumber(0.5, 1.2)
	e.LightEmission = 0.2
	e.LightInfluence = 0.8
	e.Parent = spot
	-- a mancha molhada embaixo
	local puddle = Instance.new("Part")
	puddle.Name = "Poca"
	puddle.Shape = Enum.PartType.Cylinder
	puddle.Size = Vector3.new(0.06, rng:NextNumber(1.6, 2.6), rng:NextNumber(1.6, 2.6))
	puddle.CFrame = CFrame.new(x, floor + 0.04, z) * CFrame.Angles(0, 0, math.rad(90))
	puddle.Material = Enum.Material.Glass
	puddle.Color = Color3.fromRGB(40, 48, 60)
	puddle.Transparency = 0.35
	puddle.Reflectance = 0.25
	puddle.Anchored = true
	puddle.CanCollide = false
	puddle.CanQuery = false
	puddle.CanTouch = false
	puddle.Parent = drips
	s += rng:NextNumber(30, 45)
end

-- ------------------------------------------------------------------ a estante que gira (porta do Arquivo)

local door = folder("Porta do Arquivo")
do
	local depth = 2.5 * SHELF_SCALE
	local width = 8.0 * SHELF_SCALE
	-- frente para o Arquivo (+z): o .py tem a frente em -z, então gira 180°; costas encostadas no paredão aplainado
	local shelfCf = CFrame.new(DOOR_X, 0, DOOR_FACE + depth / 2) * CFrame.Angles(0, math.pi, 0)
	local shelf = put(arquivo, "EstantePedra", shelfCf, door, SHELF_SCALE)
	local leaf = shelf:FindFirstChild("Pedra") :: BasePart
	local model = Instance.new("Model")
	model.Name = "EstanteQueGira"
	leaf.Parent = model
	-- livros e potes que giram junto (nas prateleiras, como as do Arquivo)
	for _, b in { { "LivrosA", -2.2, 0 }, { "Pergaminho", 2.0, 0 }, { "LivrosB", 1.8, 3 }, { "Pote", -2.5, 3 }, { "LivrosA", -1.0, 6 }, { "VelaDerretida", 2.6, 6 } } do
		local item = put(arquivoFill, b[1] :: string, shelfCf * CFrame.new(b[2] :: number, b[3] :: number, 0) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), model)
		for _, part in item:GetDescendants() do
			if part:IsA("BasePart") then
				part.CanCollide = false
			end
		end
	end
	shelf:Destroy()
	model.PrimaryPart = leaf
	-- dobradiça no canto de trás do lado oeste; eixos do mundo (abre girando +90°: a ponta leste entra no túnel)
	local hinge = CFrame.new(DOOR_X - width / 2, 0, DOOR_FACE)
	leaf.PivotOffset = leaf.CFrame:ToObjectSpace(hinge)
	model:SetAttribute("Porta", true)
	model:SetAttribute("AnguloAberta", 90)
	model:SetAttribute("NomePorta", "Estante de Pedra")
	model:SetAttribute("TextoAbrir", "Empurrar")
	model:SetAttribute("FechaSozinha", 15)
	model.Parent = door
	-- ao lado: uma estante quebrada e caixas, para a porta parecer só mais uma estante encostada na parede
	put(arquivo, "EstantePedraQuebrada", CFrame.new(DOOR_X + 12, 0, DOOR_FACE + 1.6) * CFrame.Angles(0, math.pi + 0.08, 0), door, SHELF_SCALE)
	put(acampamento, "Caixa", CFrame.new(DOOR_X - 9.5, 0, DOOR_FACE + 1.8) * CFrame.Angles(0, 0.3, 0), door)
	put(acampamento, "Caixa", CFrame.new(DOOR_X - 9.3, 2.2, DOOR_FACE + 1.7) * CFrame.Angles(0, -0.2, 0), door, 0.8)
	put(acampamento, "Barril", CFrame.new(DOOR_X - 12.2, 0, DOOR_FACE + 2.4), door)
end

-- ------------------------------------------------------------------ assentar na superfície real

-- Perto das paredes o Terrain suaviza o canto (rampa de até ~3 studs), e as peças saíam enterradas ou soltas. Raio a
-- partir do meio do túnel. Logo depois de escavar o raio no modo Edit responde velho: rode a primeira vez inteiro e
-- depois outra vez com ONLY_PIECES = true
local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { Terrain }
local settled, lost = 0, 0
for _, group in { crystals, moss } do
	for _, child in group:GetChildren() do
		local m = child :: Model
		local cf = m:GetPivot()
		local _, p = nearest(cf.X, cf.Z)
		local onFloor = cf.UpVector.Y > 0.6
		local y = if onFloor then p.floor + 0.8 else math.max(cf.Y, p.floor + 1.5)
		local flat = Vector3.new(cf.X - p.x, 0, cf.Z - p.z)
		local hit = if flat.Magnitude > 0.1
			then workspace:Raycast(Vector3.new(p.x, y, p.z), flat.Unit * 14, terrainOnly)
			else nil
		if hit then
			local up = if group == crystals then (hit.Normal + Vector3.yAxis * 0.6).Unit else hit.Normal
			m:PivotTo(upAlong(hit.Position - hit.Normal * 0.12, up, rng:NextNumber(0, 6.28)))
			settled += 1
		else
			m:Destroy()
			lost += 1
		end
	end
end
for _, group in { remains, drips } do
	for _, child in group:GetChildren() do
		if child:IsA("PVInstance") and (child.Name == "Trilho" or child.Name == "Caixa" or child.Name == "Barril" or child.Name == "Poca") then
			local cf = child:GetPivot()
			local hit = workspace:Raycast(cf.Position + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), terrainOnly)
			if hit and child.Name == "Poca" and hit.Normal.Y < 0.97 then
				child:Destroy() -- poça em rampa não existe
			elseif hit then
				child:PivotTo(cf + Vector3.new(0, hit.Position.Y + (if child.Name == "Poca" then 0.04 else 0) - cf.Y, 0))
			end
		end
	end
end
print(`Túnel: {settled} cristais e musgos assentados, {lost} sem rocha (tirados)`)

-- ------------------------------------------------------------------ revestimento dentro do túnel e da porta

local removed = 0
for _, path in { { "Terreno", "Plantas" }, { "Formacoes", "Pedras das Paredes" } } do
	local holderFolder = workspace.Lobby1:FindFirstChild(path[1])
	local f = holderFolder and holderFolder:FindFirstChild(path[2])
	if f then
		for _, p in f:GetChildren() do
			if p:IsA("BasePart") then
				local pos = p.Position
				local nearDoor = math.abs(pos.X - DOOR_X) < FRAME_HALF + 2 and pos.Z > DOOR_FACE - 2 and pos.Z < DOOR_FACE + 9
				if nearDoor or inside(pos.X, pos.Y, pos.Z) > -math.max(p.Size.X, p.Size.Z) / 2 then
					p:Destroy()
					removed += 1
				end
			end
		end
	end
end
-- peças do Lago no caminho (só avisa: o lobby1-lago é quem as monta)
local lakeArea = roleplay:FindFirstChild("Lago Espelhado")
if lakeArea then
	for _, d in lakeArea:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and inside(d.Position.X, d.Position.Y, d.Position.Z) > 0 then
			warn(`Túnel: peça do Lago dentro do túnel: {d:GetFullName()}`)
		end
	end
end
print(`Túnel dos Ecos: {#remains:GetChildren()} restos, {#crystals:GetChildren()} cristais, {#moss:GetChildren()} musgos, {#drips:GetChildren()} gotas/poças, {removed} do revestimento tirados`)
