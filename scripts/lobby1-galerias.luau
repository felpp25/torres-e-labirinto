--!strict
-- Monta as GALERIAS ALTAS (Lobby 1, nas saliências de rocha a 36 de altura; BRIEFING-LOBBY1, fase 6) em
-- Workspace/Lobby1/Roleplay/Galerias Altas, trocando o blockout. NÃO faz parte do jogo: rode no datamodel Edit (MCP
-- execute_luau). Refaz a pasta inteira (os rótulos dos lugares voltam em âncoras invisíveis), troca os dois Braseiros
-- de Áuren provisórios da pasta Luzes e tira do revestimento as plantas e pedras que ficaram dentro das casas.
--
-- Decisões do designer de 29/11: casas partidas de Áuren nos lugares do blockout, 4 inteiras com interior (cama,
-- mesa, banquinhos, lanterna que acende, caixas) e porta que qualquer um abre (RoleplayService), as outras em ruína
-- (uma porta entupida de entulho); as casas 2 e 6 (com o rótulo) numa plataforma de pedra mais alta, com escada de
-- madeira; ponte de corda entre as saliências do norte; Braseiros de Áuren que acendem; mirantes com banco na beira.
-- Peças: scripts/blender/galerias.py -> asset ASSET_ID -> cache ServerStorage.Lobby1Modelos.Galerias. Interior com
-- peças de outras áreas: LanternaDeAuren e Pote (Arquivo), Caixa e Saco (Acampamento), Banco de pedra (Arquivo).

local CollectionService: CollectionService = game:GetService("CollectionService")
local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 85407186064825 -- GaleriasLobby1
local LEDGE_Y = 36 -- topo das saliências (lobby1-terreno)
local CASA_HD, WALL_T, DOOR_W = 5, 1, 3 -- igual ao galerias.py (meia-profundidade, parede, porta)
local PLATAFORMA_H, ESCADA_RUN = 8, 10 -- igual ao galerias.py (altura da plataforma, comprimento da escada)
local PONTE_L, PONTE_SAG, PONTE_W = 164, 6, 4
local PONTE_Z = -260 -- a ponte cruza o vão entre as saliências do norte (x de -82 a 82)
local AUREN = Color3.fromRGB(255, 184, 92) -- luz de Áuren
local FIRE = Color3.fromRGB(255, 154, 60)

-- centro da caixa de cada malha (GaleriasLobby1.json, coordenadas do glTF)
local CENTERS: { [string]: Vector3 } = {
	Banquinho_Madeira = Vector3.new(0.003, 0.769, -0.007),
	Braseiro_Brasa = Vector3.new(-0.097, 3.15, -0.03),
	Braseiro_Metal = Vector3.new(-0.006, 2.85, -0.004),
	Braseiro_Pedra = Vector3.new(-0.004, 1.145, 0.002),
	Cama_Madeira = Vector3.new(0.001, 0.982, 0.013),
	Cama_Manta = Vector3.new(0.006, 1.343, -0.715),
	Cama_Palha = Vector3.new(-0.022, 1.069, -0.014),
	Casa_Madeira = Vector3.new(0, 8.895, 0),
	Casa_Pedra = Vector3.new(-0.009, 5.113, -0.029),
	Casa_Porta = Vector3.new(0.026, 2.429, -4.556),
	Casa_Telha = Vector3.new(0.382, 9.052, -0.005),
	CasaRuinaA_Entulho = Vector3.new(-1.125, 0.502, 1.568),
	CasaRuinaA_Madeira = Vector3.new(0.4, 0.618, -0.755),
	CasaRuinaA_Pedra = Vector3.new(-0.001, 3.481, 0.003),
	CasaRuinaB_Entulho = Vector3.new(0.487, 0.593, -1.497),
	CasaRuinaB_Madeira = Vector3.new(-0.368, 1.279, 0.904),
	CasaRuinaB_Pedra = Vector3.new(0.003, 3.406, 0.006),
	Escada_Corda = Vector3.new(0.006, 7.1, -5.001),
	Escada_Madeira = Vector3.new(0.001, 5.36, -5.012),
	Mesa_Madeira = Vector3.new(-0.008, 1.491, -0.001),
	Plataforma_Pedra = Vector3.new(0.004, 3.02, 0.068),
	Ponte_Corda = Vector3.new(0, -1.275, 0.007),
	Ponte_Madeira = Vector3.new(-0.019, -0.987, -0.001),
}
-- papel (ou <Modelo>_<Papel>) -> material, cor e se colide
type Look = { material: Enum.Material, color: Color3, collide: boolean }
local function look(material: Enum.Material, r: number, g: number, b: number, collide: boolean): Look
	return { material = material, color = Color3.fromRGB(r, g, b), collide = collide }
end
local ROLES: { [string]: Look } = {
	Pedra = look(Enum.Material.Rock, 205, 196, 222, true), -- a pedra clara do lobby (textura do pacote)
	Entulho = look(Enum.Material.Rock, 185, 176, 200, true),
	Telha = look(Enum.Material.Slate, 95, 90, 110, true),
	Madeira = look(Enum.Material.Wood, 110, 76, 52, true),
	Casa_Madeira = look(Enum.Material.Wood, 110, 76, 52, false), -- caibros e cumeeira (no alto, não precisa colidir)
	Ponte_Madeira = look(Enum.Material.Wood, 110, 76, 52, false), -- o piso da ponte são Parts invisíveis
	Escada_Madeira = look(Enum.Material.Wood, 110, 76, 52, false), -- idem (degraus invisíveis)
	Porta = look(Enum.Material.Wood, 95, 64, 44, true),
	Corda = look(Enum.Material.Fabric, 168, 140, 96, false),
	Palha = look(Enum.Material.Fabric, 190, 160, 90, false),
	Manta = look(Enum.Material.Fabric, 120, 58, 50, false),
	Metal = look(Enum.Material.Metal, 70, 64, 70, true),
	Brasa = look(Enum.Material.Neon, 190, 70, 20, false),
}

-- ------------------------------------------------------------------ cache

local function buildCache(): Folder
	local source = InsertService:LoadAsset(ASSET_ID)
	local root = ServerStorage:FindFirstChild("Lobby1Modelos") :: Folder
	local old = root:FindFirstChild("Galerias")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Galerias"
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
			part.Name = if role == "Brasa" then "Luz" else role -- a brasa é a "Luz" que o RoleplayService acende
			local lk = ROLES[d.Name] or ROLES[role]
			assert(lk, "sem cor para " .. d.Name)
			part.Material = lk.material
			part.Color = lk.color
			part.Anchored = true
			part.CanCollide = lk.collide
			part.CanQuery = lk.collide
			part.CanTouch = false
			-- paredes com vãos (porta e janelas): a colisão padrão fecharia a porta da casa
			if lk.collide then
				part.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
			end
			part.CFrame = CFrame.new(CENTERS[d.Name]) * CFrame.Angles(0, math.pi, 0)
			part.Parent = model
		end
	end
	for _, child in folder:GetChildren() do
		local m = child :: Model
		local primary = (m:FindFirstChild("Pedra") or m:FindFirstChildWhichIsA("MeshPart")) :: MeshPart
		m.PrimaryPart = primary
		primary.PivotOffset = primary.CFrame:Inverse() -- pivô na origem do Blender (a base)
	end
	folder.Parent = root
	source:Destroy()
	return folder
end

local cache = buildCache()
local models = ServerStorage:FindFirstChild("Lobby1Modelos") :: Folder
local arquivo = models:FindFirstChild("Arquivo") :: Folder
local arquivoFill = models:FindFirstChild("ArquivoEnchimento") :: Folder
local acampamento = models:FindFirstChild("Acampamento") :: Folder
local area = workspace.Lobby1.Roleplay["Galerias Altas"]

-- ------------------------------------------------------------------ limpeza

local labels: { Instance } = {}
for _, d in area:GetDescendants() do
	if d:IsA("BillboardGui") and d.Name == "Rotulo" then
		table.insert(labels, d)
	end
end
for _, gui in labels do
	gui.Parent = nil
end
for _, child in area:GetChildren() do
	child:Destroy() -- o blockout e a montagem anterior
end
-- os dois braseiros provisórios (greybox) da pasta Luzes: os novos ficam aqui, nos mesmos lugares
local auren = workspace.Lobby1.Luzes:FindFirstChild("Áuren")
for _, name in { "Braseiro de Áuren (Galerias L)", "Braseiro de Áuren (Galerias O)" } do
	local old = auren and auren:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end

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

local function invisible(name: string, cframe: CFrame, size: Vector3, parent: Instance, collide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = collide
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
	return p
end

local function seat(cframe: CFrame, parent: Instance)
	local s = Instance.new("Seat")
	s.Name = "Assento"
	s.Size = Vector3.new(2, 0.2, 2)
	s.CFrame = cframe
	s.Transparency = 1
	s.Anchored = true
	s.CanCollide = false
	s.Parent = parent
end

local function light(parent: Instance, color: Color3, range: number, brightness: number, flicker: boolean)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
	if flicker then
		CollectionService:AddTag(l, "Tremula") -- o FlameController faz oscilar (Keys.Tags.FlameLight)
	end
end

-- no chão em (x, z) olhando para o ponto `target` (a frente das peças é -z)
local function facing(x: number, y: number, z: number, target: Vector3, yaw: number?): CFrame
	return CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(target.X, y, target.Z)) * CFrame.Angles(0, yaw or 0, 0)
end

-- ------------------------------------------------------------------ casas

-- (blockout, tipo, plataforma?) ; olham para a nave (oeste -> +x, leste -> -x, norte -> +z)
type House = { pos: Vector3, kind: string, raised: boolean, label: boolean }
local HOUSES: { House } = {
	{ pos = Vector3.new(-274, 0, -150), kind = "CasaRuinaA", raised = false, label = false },
	{ pos = Vector3.new(-274, 0, -60), kind = "Casa", raised = true, label = true },
	{ pos = Vector3.new(-274, 0, 60), kind = "CasaRuinaB", raised = false, label = false },
	{ pos = Vector3.new(-274, 0, 170), kind = "Casa", raised = false, label = false },
	{ pos = Vector3.new(274, 0, -150), kind = "CasaRuinaB", raised = false, label = false },
	{ pos = Vector3.new(274, 0, -60), kind = "Casa", raised = true, label = true },
	{ pos = Vector3.new(274, 0, 60), kind = "CasaRuinaA", raised = false, label = false },
	{ pos = Vector3.new(274, 0, 170), kind = "CasaRuinaB", raised = false, label = false },
	{ pos = Vector3.new(-180, 0, -274), kind = "Casa", raised = false, label = false },
	{ pos = Vector3.new(180, 0, -274), kind = "CasaRuinaA", raised = false, label = false },
}

local houses = folder("Casas")
local rng = Random.new(3611)
local footprints: { { pos: Vector3, radius: number } } = {}

local function furnish(houseCf: CFrame, parent: Instance)
	local inside = folder("Interior", parent)
	local function at(x: number, z: number, yaw: number): CFrame
		return houseCf * CFrame.new(x, 0.16, z) * CFrame.Angles(0, math.rad(yaw), 0)
	end
	local bed = put(cache, "Cama", at(3.1, 1.2, 0), inside)
	seat(bed:GetPivot() * CFrame.new(0, 1.45, -1.2) * CFrame.Angles(0, math.rad(90), 0), bed)
	put(cache, "Mesa", at(-2.6, 1.6, 0), inside)
	for _, s in { { -2.6, -0.3, 0 }, { -0.4, 1.6, 90 } } do
		local stool = put(cache, "Banquinho", at(s[1], s[2], s[3]), inside)
		seat(stool:GetPivot() * CFrame.new(0, 1.62, 0) * CFrame.Angles(0, math.rad(180 + s[3]), 0), stool)
	end
	-- em cima da mesa: um pote e velas do Arquivo
	put(arquivoFill, "Pote", at(-3.1, 1.9, 20) * CFrame.new(0, 2.96, 0), inside)
	put(arquivoFill, "Velas", at(-2.0, 1.2, 0) * CFrame.new(0, 2.96, 0), inside)
	-- caixas e um saco no canto
	put(acampamento, "Caixa", at(-3.9, -2.9, 10), inside, 0.8)
	put(acampamento, "Saco", at(-4.0, -1.2, -15), inside, 0.8) -- fora do arco da porta (que abre para dentro)
	-- Lanterna de Áuren no canto do fundo (acende e apaga pelo prompt: RoleplayService)
	local lantern = put(arquivo, "LanternaDeAuren", at(4.1, 3.6, 0), inside, 0.6)
	lantern:SetAttribute("Lanterna", true)
	local core = lantern:FindFirstChild("Luz") :: BasePart
	core.CanCollide = false
	light(core, AUREN, 16, 1.1, false)
end

for i, h in HOUSES do
	local nave = Vector3.new(0, 0, 0)
	if h.pos.Z < -260 then
		nave = Vector3.new(h.pos.X, 0, 0) -- as do norte olham para o sul
	end
	local yaw = math.rad(rng:NextNumber(-6, 6))
	local base = facing(h.pos.X, LEDGE_Y, h.pos.Z, nave, yaw)
	local holder = folder(`Casa_{i}`, houses)
	local houseCf = base
	if h.raised then
		put(cache, "Plataforma", base, holder)
		houseCf = base * CFrame.new(0, PLATAFORMA_H, 0)
		-- a escada sobe da saliência até a frente da plataforma (7,5 da origem)
		local stairs =
			put(cache, "Escada", base * CFrame.new(0, 0, -7.5 - ESCADA_RUN) * CFrame.Angles(0, math.pi, 0), holder)
		-- degraus invisíveis (a malha não colide): uma rampa inclinada
		local slope = math.atan2(PLATAFORMA_H, ESCADA_RUN)
		local length = math.sqrt(PLATAFORMA_H ^ 2 + ESCADA_RUN ^ 2)
		invisible(
			"Rampa",
			base * CFrame.new(0, PLATAFORMA_H / 2 - 0.2, -7.5 - ESCADA_RUN / 2) * CFrame.Angles(-slope, 0, 0),
			Vector3.new(3.4, 0.4, length + 0.4),
			stairs,
			true
		)
		table.insert(footprints, { pos = (base * CFrame.new(0, 0, -12)).Position, radius = 8 })
	end
	local house = put(cache, h.kind, houseCf, holder)
	house.Name = h.kind
	table.insert(footprints, { pos = base.Position, radius = 10 })
	-- porta: vira um Model próprio com o pivô na dobradiça (o RoleplayService abre e fecha)
	local leaf = house:FindFirstChild("Porta")
	if leaf and leaf:IsA("BasePart") then
		local door = Instance.new("Model")
		door.Name = "Porta"
		leaf.Parent = door
		door.PrimaryPart = leaf
		local hinge = houseCf * CFrame.new(-DOOR_W / 2, 0, -CASA_HD + WALL_T / 2)
		leaf.PivotOffset = leaf.CFrame:ToObjectSpace(hinge)
		door:SetAttribute("Porta", true)
		door:SetAttribute("AnguloAberta", -100)
		door.Parent = holder
		furnish(houseCf, holder)
	end
	if h.label then
		local gui = table.remove(labels)
		if gui then
			gui.Parent = invisible("Rotulo", houseCf * CFrame.new(0, 13, 0), Vector3.one, holder, false)
		end
	end
end

-- ------------------------------------------------------------------ ponte de corda

local bridge = folder("Ponte")
local bridgeCf = CFrame.new(0, LEDGE_Y, PONTE_Z)
put(cache, "Ponte", bridgeCf, bridge)
-- piso e guarda-corpos invisíveis seguindo a barriga da ponte (a malha não colide)
local segments = 24
local function yAt(x: number): number
	return -PONTE_SAG * (1 - (2 * x / PONTE_L) ^ 2)
end
for k = 0, segments - 1 do
	local x0 = -PONTE_L / 2 + k * PONTE_L / segments
	local x1 = x0 + PONTE_L / segments
	local p0 = Vector3.new(x0, LEDGE_Y + yAt(x0), PONTE_Z)
	local p1 = Vector3.new(x1, LEDGE_Y + yAt(x1), PONTE_Z)
	local mid = (p0 + p1) / 2
	local cf = CFrame.lookAt(mid, p1) * CFrame.Angles(0, math.rad(90), 0) -- x local ao longo da ponte
	local len = (p1 - p0).Magnitude + 0.3
	invisible("Piso", cf * CFrame.new(0, -0.2, 0), Vector3.new(len, 0.4, PONTE_W + 0.4), bridge, true)
	for _, side in { -1, 1 } do
		invisible(
			"Grade",
			cf * CFrame.new(0, 1.8, side * (PONTE_W / 2 + 0.3)),
			Vector3.new(len, 3.6, 0.3),
			bridge,
			true
		)
	end
end
table.insert(footprints, { pos = Vector3.new(-PONTE_L / 2, LEDGE_Y, PONTE_Z), radius = 5 })
table.insert(footprints, { pos = Vector3.new(PONTE_L / 2, LEDGE_Y, PONTE_Z), radius = 5 })

-- ------------------------------------------------------------------ Braseiros de Áuren

local braziers = folder("Braseiros")
local function brazier(x: number, z: number, index: number)
	local b = put(cache, "Braseiro", CFrame.new(x, LEDGE_Y, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), braziers)
	b.Name = `Braseiro_{index}`
	b:SetAttribute("Lanterna", true)
	b:SetAttribute("NomeLuz", "Braseiro de Áuren")
	local core = b:FindFirstChild("Luz") :: BasePart
	core:SetAttribute("CorAcesa", core.Color)
	light(core, FIRE, 26, 1.6, true)
	local fireAt = Instance.new("Attachment")
	fireAt.Name = "Fogo"
	fireAt.Parent = core -- o pai antes da posição
	fireAt.WorldPosition = core.Position + Vector3.new(0, 0.3, 0)
	local NS, NK = NumberSequence.new, NumberSequenceKeypoint.new
	local flames = Instance.new("ParticleEmitter") -- o mesmo fogo de partículas da fogueira, menor
	flames.Name = "Chamas"
	flames.Texture = "rbxasset://textures/particles/fire_main.dds"
	flames.Rate = 40
	flames.Lifetime = NumberRange.new(0.45, 0.8)
	flames.Speed = NumberRange.new(2.5, 4.5)
	flames.SpreadAngle = Vector2.new(8, 8)
	flames.Acceleration = Vector3.new(0, 2, 0)
	flames.Size = NS({ NK(0, 1.5), NK(0.35, 1.4), NK(1, 0.3) })
	flames.Transparency = NS({ NK(0, 0.5), NK(0.2, 0.15), NK(0.7, 0.45), NK(1, 1) })
	flames.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 140)),
		ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 140, 40)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 40, 10)),
	})
	flames.LightEmission = 1
	flames.LightInfluence = 0
	flames.Rotation = NumberRange.new(-180, 180)
	flames.RotSpeed = NumberRange.new(-60, 60)
	flames.ZOffset = 0.5
	flames.Parent = fireAt
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Brasas"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Rate = 5
	sparks.Lifetime = NumberRange.new(1.2, 2.2)
	sparks.Speed = NumberRange.new(3, 6)
	sparks.SpreadAngle = Vector2.new(25, 25)
	sparks.Acceleration = Vector3.new(0, 1, 0)
	sparks.Size = NS({ NK(0, 0.12), NK(1, 0) })
	sparks.Transparency = NS(0, 1)
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 160, 60))
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Parent = fireAt
	table.insert(footprints, { pos = Vector3.new(x, LEDGE_Y, z), radius = 3 })
end
-- nas pontas das rampas (os lugares dos provisórios), nas cabeceiras da ponte e ao lado dos mirantes do meio (sem
-- estes dois, o meio das saliências ficava escuro: só a luz das casas pela janela)
for i, p in { { -252, 232 }, { 252, 232 }, { -92, -250 }, { 92, -250 }, { -246, 10 }, { 246, 10 } } do
	brazier(p[1], p[2], i)
end

-- ------------------------------------------------------------------ mirantes

local lookouts = folder("Mirantes")
for _, m in { { -244, 0, 1, 0 }, { 244, 0, -1, 0 }, { -130, -244, 0, 1 }, { 130, -244, 0, 1 } } do
	local x, z = m[1], m[2]
	local cf = facing(x, LEDGE_Y, z, Vector3.new(x + m[3] * 10, 0, z + m[4] * 10))
	local bench = put(arquivo, "Banco", cf, lookouts)
	seat(cf * CFrame.new(-1.1, 1.75, 0), bench)
	seat(cf * CFrame.new(1.1, 1.75, 0), bench)
	table.insert(footprints, { pos = cf.Position, radius = 4 })
end

-- ------------------------------------------------------------------ revestimento dentro das peças

local removed = 0
for _, path in { { "Terreno", "Plantas" }, { "Formacoes", "Pedras das Paredes" } } do
	local holderFolder = workspace.Lobby1:FindFirstChild(path[1])
	local f = holderFolder and holderFolder:FindFirstChild(path[2])
	if f then
		for _, p in f:GetChildren() do
			if p:IsA("BasePart") and p.Position.Y > LEDGE_Y - 4 then
				for _, fp in footprints do
					local flat = Vector2.new(p.Position.X - fp.pos.X, p.Position.Z - fp.pos.Z).Magnitude
					if flat < fp.radius + math.max(p.Size.X, p.Size.Z) / 2 then
						p:Destroy()
						removed += 1
						break
					end
				end
			end
		end
	end
end

return `Galerias: {#HOUSES} casas, {removed} plantas/pedras tiradas, {#labels} rótulos sobrando`
