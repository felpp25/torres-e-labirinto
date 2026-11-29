--!strict
-- Monta o ACAMPAMENTO DOS EXPLORADORES (Lobby 1, sudoeste; BRIEFING-LOBBY1, fase 6) em Workspace/Lobby1/Roleplay/
-- Acampamento dos Exploradores, trocando o blockout. NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau).
-- Refaz a pasta inteira (o rótulo do lugar é guardado e volta numa âncora invisível).
--
-- Decisões do designer de 29/11: fogueira com bancos (troncos e pedras), tendas de lona com assento, mesa de mapas e
-- caixas, quadro de avisos com bilhetes fixos da história (Story/Notices; a leitura é do RoleplayService e do
-- client/Controllers/NoticeBoardController); sem braseiros e sem sons por enquanto.
--
-- Peças: scripts/blender/acampamento.py (tenda, fogueira, assentos, quadro e mesa feitos no Blender; enchimento CC0 da
-- Poly Pizza: caixa, mochila, panela e saco do Quaternius, barril e picareta do Kenney) -> um GLB só (asset ASSET_ID)
-- -> cache em ServerStorage.Lobby1Modelos.Acampamento, um Model por peça, com o pivô na origem do Blender (a base).
-- As malhas se chamam <Modelo>_<Papel>; o papel dá o material e a cor (ROLES).
--
-- Funções (lidas pelo src/server/Services/RoleplayService): a fogueira tem o Attribute "Lanterna" (acende e apaga
-- para todos; a brasa é a peça "Luz", com a luz e as partículas do fogo; a luz tem a tag "Tremula", que o cliente faz
-- oscilar). O fogo é de PARTÍCULAS (chamas, miolo, fumaça e brasas): a chama de malha Neon parecia um cone de plástico
-- (designer, 29/11: "ficou bem feio");
-- o quadro tem o Attribute "QuadroDeAvisos". Assentos: Seats invisíveis em cima dos troncos, das pedras e na entrada
-- das tendas (a lona não colide; duas paredes invisíveis inclinadas fecham os lados de cada tenda).

local CollectionService: CollectionService = game:GetService("CollectionService")
local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 130726490818840 -- AcampamentoLobby1
local FIRE = Vector3.new(-140, 0, 155) -- centro da fogueira (o do blockout)
-- a luz da fogueira (a do blockout, uma das 13 do lobby). Alcance 48 (era 34): com 34 as tendas, a ~35 da fogueira,
-- ficavam pretas
local LIGHT_RANGE, LIGHT_BRIGHTNESS = 48, 2.2
local FIRE_COLOR = Color3.fromRGB(255, 154, 60)
local TENDA_W, TENDA_H, TENDA_L = 7.0, 5.6, 8.0 -- igual ao acampamento.py

-- centro da caixa de cada malha (AcampamentoLobby1.json, coordenadas do glTF)
local CENTERS: { [string]: Vector3 } = {
	Barril_Aro = Vector3.new(0, 2.062, 0),
	Barril_Madeira = Vector3.new(0, 1.5, 0),
	Caixa_Madeira = Vector3.new(0, 1.1, 0),
	Caixa_Tampa = Vector3.new(0, 1.1, 0),
	Fogueira_Brasa = Vector3.new(0.105, 0.16, -0.006),
	Fogueira_Lenha = Vector3.new(-0.005, 0.968, 0.237),
	Fogueira_Pedra = Vector3.new(-0.043, 0.378, 0.029),
	MesaMapas_Madeira = Vector3.new(-0.013, 1.432, -0.001),
	MesaMapas_Mapa = Vector3.new(0.134, 3.187, 0.05),
	Mochila_Bolsa = Vector3.new(-0.004, 0.933, 0),
	Mochila_Couro = Vector3.new(0, 1.6, -0.168),
	Mochila_Fivela = Vector3.new(-0.004, 0.683, 0.147),
	Mochila_Tecido = Vector3.new(-0.004, 0.902, -0.003),
	Panela_Ferro = Vector3.new(0, 0.334, 0),
	PedraAssento_Pedra = Vector3.new(-0.027, 0.567, 0.002),
	Picareta_Cabo = Vector3.new(0, 1.333, 0),
	Picareta_Ferro = Vector3.new(0, 2.665, 0),
	Quadro_Bilhetes = Vector3.new(-0.006, 3.669, -0.063),
	Quadro_Madeira = Vector3.new(-0.013, 3.539, 0.063),
	Saco_Saco = Vector3.new(0, 0.342, 0),
	Tenda_Corda = Vector3.new(0, 3.251, 0),
	Tenda_Lona = Vector3.new(0, 2.858, 0.128),
	Tenda_Madeira = Vector3.new(0, 3.008, -0.002),
	Tenda_Saco = Vector3.new(0, 0.429, 1.484),
	Tronco_Casca = Vector3.new(-0.001, 0.58, -0.127),
	Tronco_Cerne = Vector3.new(-0.001, 0.58, -0.14),
}

-- papel (ou <Modelo>_<Papel>, que vale antes) -> material, cor e se colide
type Look = { material: Enum.Material, color: Color3, collide: boolean }
local function look(material: Enum.Material, r: number, g: number, b: number, collide: boolean): Look
	return { material = material, color = Color3.fromRGB(r, g, b), collide = collide }
end
local ROLES: { [string]: Look } = {
	Lona = look(Enum.Material.Fabric, 196, 178, 142, false),
	Madeira = look(Enum.Material.Wood, 120, 84, 58, true),
	Tenda_Madeira = look(Enum.Material.Wood, 120, 84, 58, false), -- postes, cumeeira e estacas: a caixa seria a tenda inteira
	Corda = look(Enum.Material.Fabric, 168, 140, 96, false),
	Saco = look(Enum.Material.Fabric, 120, 58, 50, false), -- o saco de dormir da tenda
	Saco_Saco = look(Enum.Material.Fabric, 150, 120, 80, false), -- o saco de mantimentos
	Pedra = look(Enum.Material.Rock, 150, 140, 168, true),
	Lenha = look(Enum.Material.Wood, 46, 34, 30, false), -- queimada (escura: o fogo de partículas fica na frente)
	Brasa = look(Enum.Material.Neon, 190, 70, 20, false), -- cor funda: Neon claro estoura em amarelo com o Bloom
	Casca = look(Enum.Material.Wood, 92, 64, 46, true),
	Cerne = look(Enum.Material.Wood, 190, 150, 104, true),
	Bilhetes = look(Enum.Material.SmoothPlastic, 214, 196, 160, false),
	Mapa = look(Enum.Material.SmoothPlastic, 214, 196, 160, false),
	Tampa = look(Enum.Material.Wood, 150, 104, 60, true),
	Aro = look(Enum.Material.Metal, 70, 66, 74, true),
	Couro = look(Enum.Material.Fabric, 96, 60, 40, false),
	Fivela = look(Enum.Material.Metal, 190, 150, 70, false),
	Tecido = look(Enum.Material.Fabric, 70, 84, 60, false),
	Bolsa = look(Enum.Material.Fabric, 92, 104, 70, false),
	Cabo = look(Enum.Material.Wood, 110, 76, 52, false),
	Ferro = look(Enum.Material.Metal, 70, 66, 74, false),
}

-- ------------------------------------------------------------------ cache

local function buildCache(): Folder
	local source = InsertService:LoadAsset(ASSET_ID)
	local root = ServerStorage:FindFirstChild("Lobby1Modelos") :: Folder
	local old = root:FindFirstChild("Acampamento")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Acampamento"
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
			part.CastShadow = lk.material ~= Enum.Material.Neon
			part.CFrame = CFrame.new(CENTERS[d.Name]) * CFrame.Angles(0, math.pi, 0)
			part.Parent = model
		end
	end
	for _, child in folder:GetChildren() do
		local m = child :: Model
		local primary = m:FindFirstChildWhichIsA("MeshPart") :: MeshPart
		m.PrimaryPart = primary
		primary.PivotOffset = primary.CFrame:Inverse() -- pivô na origem do Blender (a base da peça)
	end
	folder.Parent = root
	source:Destroy()
	return folder
end

-- ------------------------------------------------------------------ montagem

local cache = buildCache()
local area = workspace.Lobby1.Roleplay["Acampamento dos Exploradores"]

-- o rótulo do lugar (BillboardGui "Rotulo", estilizado pelo PlaceLabelController) sai do blockout antes de apagar
local label: Instance? = nil
for _, d in area:GetDescendants() do
	if d:IsA("BillboardGui") and d.Name == "Rotulo" then
		label = d
		d.Parent = nil
		break
	end
end
for _, child in area:GetChildren() do
	child:Destroy() -- o blockout e a montagem anterior
end

local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = area
	return f
end

local function put(name: string, cframe: CFrame, parent: Instance, newName: string?): Model
	local model = (cache:FindFirstChild(name) :: Model):Clone()
	model:PivotTo(cframe)
	model.Name = newName or name
	model.Parent = parent
	return model
end

-- no chão em (x, z), olhando para `target` (a frente das peças é -z)
local function facing(x: number, z: number, target: Vector3, yaw: number?): CFrame
	local pos = Vector3.new(x, 0, z)
	return CFrame.lookAt(pos, Vector3.new(target.X, 0, target.Z)) * CFrame.Angles(0, yaw or 0, 0)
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

local function wall(cframe: CFrame, size: Vector3, parent: Instance)
	local p = Instance.new("Part")
	p.Name = "Parede"
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	p.Anchored = true
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
end

-- âncora do rótulo, no meio do acampamento
if label then
	local anchor = Instance.new("Part")
	anchor.Name = "Rotulo"
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(FIRE + Vector3.new(0, 0.5, -5))
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Parent = area
	label.Parent = anchor
end

-- fogueira: acende e apaga (RoleplayService liga e desliga a luz e as partículas), a luz treme (cliente)
local fire = put("Fogueira", CFrame.new(FIRE) * CFrame.Angles(0, math.rad(20), 0), area)
fire:SetAttribute("Lanterna", true)
fire:SetAttribute("NomeLuz", "Fogueira")
local core = fire:FindFirstChild("Luz") :: BasePart
core:SetAttribute("CorAcesa", core.Color)
local light = Instance.new("PointLight")
light.Range = LIGHT_RANGE
light.Brightness = LIGHT_BRIGHTNESS
light.Color = FIRE_COLOR
light.Shadows = false
CollectionService:AddTag(light, "Tremula") -- o brilho oscila no cliente (FlameController; Keys.Tags.FlameLight)
light.Parent = core
-- o fogo: partículas num Attachment 0,5 acima do chão (texturas do próprio Roblox). Números do teste no Play de 29/11
local fireAt = Instance.new("Attachment")
fireAt.Name = "Fogo"
fireAt.Parent = core -- o pai antes da posição: sem pai, WorldPosition vira posição local (foi parar a 100 studs)
fireAt.WorldPosition = Vector3.new(FIRE.X, 0.5, FIRE.Z)
local NS, NK = NumberSequence.new, NumberSequenceKeypoint.new
local CS, CK = ColorSequence.new, ColorSequenceKeypoint.new
local function emitter(name: string, props: { [string]: any })
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = fireAt
end
emitter("Chamas", { -- as labaredas: sobem girando, de amarelo-claro a vermelho
	Texture = "rbxasset://textures/particles/fire_main.dds",
	Rate = 55,
	Lifetime = NumberRange.new(0.55, 1.0),
	Speed = NumberRange.new(3, 5.5),
	SpreadAngle = Vector2.new(8, 8),
	Acceleration = Vector3.new(0, 2, 0),
	Size = NS({ NK(0, 2.0), NK(0.35, 1.9), NK(1, 0.4) }),
	Transparency = NS({ NK(0, 0.5), NK(0.2, 0.15), NK(0.7, 0.45), NK(1, 1) }),
	Color = CS({
		CK(0, Color3.fromRGB(255, 220, 140)),
		CK(0.35, Color3.fromRGB(255, 140, 40)),
		CK(1, Color3.fromRGB(180, 40, 10)),
	}),
	LightEmission = 1,
	LightInfluence = 0,
	Rotation = NumberRange.new(-180, 180),
	RotSpeed = NumberRange.new(-60, 60),
	ZOffset = 0.5,
})
emitter("Miolo", { -- o miolo claro e baixo, entre a lenha
	Texture = "rbxasset://textures/particles/fire_main.dds",
	Rate = 30,
	Lifetime = NumberRange.new(0.3, 0.5),
	Speed = NumberRange.new(1, 2),
	SpreadAngle = Vector2.new(15, 15),
	Size = NS({ NK(0, 1.5), NK(1, 0.5) }),
	Transparency = NS({ NK(0, 0.3), NK(1, 1) }),
	Color = CS(Color3.fromRGB(255, 236, 180), Color3.fromRGB(255, 170, 60)),
	LightEmission = 1,
	LightInfluence = 0,
	Rotation = NumberRange.new(-180, 180),
	RotSpeed = NumberRange.new(-90, 90),
	ZOffset = 0.8,
})
emitter("Fumaca", { -- fumaça leve que sobe e se abre
	Texture = "rbxasset://textures/particles/smoke_main.dds",
	Rate = 5,
	Lifetime = NumberRange.new(3, 5),
	Speed = NumberRange.new(2, 3),
	SpreadAngle = Vector2.new(12, 12),
	Acceleration = Vector3.new(0.4, 0.6, 0),
	Size = NS({ NK(0, 1.2), NK(1, 5) }),
	Transparency = NS({ NK(0, 1), NK(0.15, 0.65), NK(1, 1) }),
	Color = CS(Color3.fromRGB(70, 62, 66)),
	LightEmission = 0,
	LightInfluence = 0.6,
	Rotation = NumberRange.new(-180, 180),
	RotSpeed = NumberRange.new(-20, 20),
})
emitter("Brasas", { -- fagulhas que sobem e apagam
	Texture = "rbxasset://textures/particles/sparkles_main.dds",
	Rate = 8,
	Lifetime = NumberRange.new(1.2, 2.4),
	Speed = NumberRange.new(3, 7),
	SpreadAngle = Vector2.new(25, 25),
	Acceleration = Vector3.new(0, 1, 0),
	Size = NS({ NK(0, 0.12), NK(1, 0) }),
	Transparency = NS(0, 1),
	Color = CS(Color3.fromRGB(255, 160, 60)),
	LightEmission = 1,
	LightInfluence = 0,
})

-- assentos em volta: troncos e pedras olhando para o fogo (ângulo, distância, peça)
local seats = folder("Assentos")
for _, s in
	{ { -90, 6.6, "Tronco" }, { -18, 6.2, "PedraAssento" }, { 42, 6.4, "PedraAssento" }, { 140, 6.6, "Tronco" } }
do
	local a = math.rad(s[1] :: number)
	local r = s[2] :: number
	local x, z = FIRE.X + math.cos(a) * r, FIRE.Z + math.sin(a) * r
	local cf = facing(x, z, FIRE)
	local model = put(s[3] :: string, cf, seats)
	if s[3] == "Tronco" then
		seat(cf * CFrame.new(-1.1, 1.12, 0), model)
		seat(cf * CFrame.new(1.1, 1.12, 0), model)
	else
		seat(cf * CFrame.new(0, 1.15, 0), model)
	end
end

-- tendas nos lugares do blockout, com a entrada virada para a fogueira
local tents = folder("Tendas")
local panel = math.sqrt((TENDA_W / 2) ^ 2 + (TENDA_H - 0.25) ^ 2)
local tilt = math.atan2(TENDA_W / 2, TENDA_H - 0.25)
local TENT_SPOTS =
	{ Vector3.new(-108, 0, 128), Vector3.new(-172, 0, 122), Vector3.new(-118, 0, 188), Vector3.new(-178, 0, 182) }
local tentFrames: { CFrame } = {}
for i, p in TENT_SPOTS do
	local cf = facing(p.X, p.Z, FIRE)
	tentFrames[i] = cf
	local model = put("Tenda", cf, tents, `Tenda_{i}`)
	seat(cf * CFrame.new(0, 0.86, -0.4), model) -- no saco de dormir enrolado, na entrada
	for _, side in { -1, 1 } do
		wall(
			cf * CFrame.new(side * TENDA_W / 4, (TENDA_H + 0.25) / 2, 0) * CFrame.Angles(0, 0, side * tilt),
			Vector3.new(0.3, panel, TENDA_L),
			model
		)
	end
end

-- mesa de mapas entre a fogueira e as tendas do leste, com um pergaminho e uma vela do Arquivo
local props = folder("Enchimento")
local tableCf = facing(-121, 166, FIRE, math.rad(90))
put("MesaMapas", tableCf, area)
local archive = ServerStorage.Lobby1Modelos:FindFirstChild("ArquivoEnchimento")
if archive then
	local top = tableCf * CFrame.new(0, 3.1, 0)
	local scroll = (archive:FindFirstChild("Pergaminho") :: Model):Clone()
	scroll:PivotTo(top * CFrame.new(1.8, 0, 0.55) * CFrame.Angles(0, 0.5, 0))
	scroll.Parent = props
	local candle = (archive:FindFirstChild("VelaDerretida") :: Model):Clone()
	candle:PivotTo(top * CFrame.new(-2.3, 0, -0.6))
	candle.Parent = props
end

-- quadro de avisos na ponta nordeste, de frente para quem vem da avenida
local board = put("Quadro", facing(-88, 108, Vector3.new(-40, 0, 100)), area)
board:SetAttribute("QuadroDeAvisos", true)

-- enchimento: (peça, CFrame) perto das tendas, da mesa e do quadro
local function near(tent: number, x: number, z: number, yaw: number): CFrame
	return tentFrames[tent] * CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yaw), 0)
end
local lying = CFrame.new(0, 0.26, 0) * CFrame.Angles(0, 0, math.rad(90)) -- picareta deitada (o cabo no chão)
local FILL: { { any } } = {
	{ "Caixa", near(1, 5.4, 1.2, 12) },
	{ "Saco", near(1, 5.2, -1.4, 40) },
	{ "Mochila", near(1, -2.6, -4.6, -25) },
	{ "Barril", near(2, -5.4, 1.5, 0) },
	{ "Saco", near(2, -5.0, -1.3, -20) },
	{ "Caixa", near(3, 5.3, 1.8, -8) },
	{ "Caixa", near(3, 5.3, 1.8, 30) * CFrame.new(0, 2.2, 0) },
	{ "Picareta", near(3, 4.2, -0.6, 70) * CFrame.Angles(0, 0, math.rad(-18)) },
	{ "Mochila", near(4, 2.6, -4.6, 20) },
	{ "Barril", near(4, -5.2, 0.8, 0) },
	{ "Caixa", tableCf * CFrame.new(4.2, 0, 0.6) * CFrame.Angles(0, 0.3, 0) },
	{ "Picareta", tableCf * CFrame.new(4.0, 2.2, 0.4) * CFrame.Angles(0, 1.2, 0) * lying },
	{ "Barril", tableCf * CFrame.new(-4.3, 0, -0.8) },
	{ "Panela", CFrame.new(FIRE) * CFrame.new(3.6, 0, 1.4) * CFrame.Angles(0, 0.6, 0) },
	{ "Saco", facing(-92, 112, FIRE, 0.4) },
}
for _, f in FILL do
	put(f[1] :: string, f[2] :: CFrame, props)
end

local count = 0
for _, d in area:GetDescendants() do
	if d:IsA("Seat") then
		count += 1
	end
end
return `Acampamento: {#area:GetChildren()} itens, {count} assentos, rótulo {label ~= nil}`
