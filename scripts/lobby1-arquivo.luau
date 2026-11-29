--!strict
-- Monta o ARQUIVO SOTERRADO (Lobby 1, noroeste; BRIEFING-LOBBY1, fase 6) em Workspace/Lobby1/Roleplay/Arquivo
-- Soterrado, trocando o blockout (Parts com Attribute Blockout). NÃO faz parte do jogo: rode no datamodel Edit (MCP
-- execute_luau). Refaz a pasta inteira (o enchimento da Poly Pizza fica em "Enchimento" e é preservado).
--
-- Peças: malhas do scripts/lobby1-arquivo.py (asset ASSET_ID), guardadas em ServerStorage.Lobby1Modelos.Arquivo com
-- o pivô na ORIGEM do .py (a base; ver CLAUDE.md > pivô dos modelos guardados). O que tem função (as Tábuas nos
-- nichos, as lanternas que acendem) é do jogo: server/Services/RoleplayService lê o que este script deixa:
-- - Estante dos Poceiros: Model "EstanteDosPoceiros" com Attachments "Nicho_1".."Nicho_8" (piso de cada nicho, frente
--   para a gruta);
-- - lanternas: Models com o Attribute "Lanterna" = true, a peça "Luz" (o miolo) e a PointLight dentro dela;
-- - bancos: Seat invisível por cima de cada banco (sentar não precisa de script).
-- Layout (chão do Terrain em y = 0; frente das peças = sul, para quem chega da nave): a Estante dos Poceiros no fundo,
-- estantes de pergaminhos dos dois lados acompanhando a parede, três mesas de leitura com bancos no meio, um trecho
-- do Piso de Áuren quebrado embaixo, e quatro Lanternas de Áuren.

local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 91827708659863 -- ArquivoLobby1 (scripts/lobby1-arquivo.py)
local STONE = Color3.fromRGB(215, 208, 232) -- a pedra clara do lobby (a textura do pacote dá a cor)
local GOLD = Color3.fromRGB(201, 162, 74) -- metal de Áuren
local LIGHT = Color3.fromRGB(255, 184, 92) -- luz de Áuren (#FFB85C)
local FLOOR_Y = 0
-- escala das peças grandes: no tamanho do .py, a 1ª montagem ficou pequena para a clareira de 140 studs (mesas e
-- bancos ficam na escala do personagem)
local ESTANTE_SCALE = 1.5
local SHELF_SCALE = 1.3

-- centro da caixa de cada malha no glTF (ArquivoLobby1.json)
local CENTERS: { [string]: Vector3 } = {
	EstanteNichos_1 = Vector3.new(-0.071, 5.292, -0.695),
	EstantePedra_1 = Vector3.new(-0.01, 3.495, -0.012),
	EstantePedraQuebrada_1 = Vector3.new(0.913, 3.431, 0.024),
	MesaLeitura_1 = Vector3.new(0.024, 1.711, -0.02),
	Banco_1 = Vector3.new(0.009, 0.809, -0.0),
	LanternaPoste_1 = Vector3.new(0.052, 2.991, 0.021),
	LanternaGaiola_1 = Vector3.new(-0.012, 7.174, -0.006),
	LanternaLuz_1 = Vector3.new(-0.016, 6.945, -0.001),
}
-- piso de cada nicho da Estante dos Poceiros (NICHOS do .py), em ordem de leitura
local NICHOS: { Vector3 } = {
	Vector3.new(-5.7, 5.4, -0.7),
	Vector3.new(-1.9, 5.4, -0.7),
	Vector3.new(1.9, 5.4, -0.7),
	Vector3.new(5.7, 5.4, -0.7),
	Vector3.new(-5.7, 1.2, -0.7),
	Vector3.new(-1.9, 1.2, -0.7),
	Vector3.new(1.9, 1.2, -0.7),
	Vector3.new(5.7, 1.2, -0.7),
}

-- modelo -> { nome da peça, malha, material, cor }
local MODELS: { [string]: { { any } } } = {
	EstanteDosPoceiros = { { "Pedra", "EstanteNichos_1", Enum.Material.Rock, STONE } },
	EstantePedra = { { "Pedra", "EstantePedra_1", Enum.Material.Rock, STONE } },
	EstantePedraQuebrada = { { "Pedra", "EstantePedraQuebrada_1", Enum.Material.Rock, STONE } },
	MesaLeitura = { { "Pedra", "MesaLeitura_1", Enum.Material.Rock, STONE } },
	Banco = { { "Pedra", "Banco_1", Enum.Material.Rock, STONE } },
	LanternaDeAuren = {
		{ "Poste", "LanternaPoste_1", Enum.Material.Rock, STONE },
		{ "Gaiola", "LanternaGaiola_1", Enum.Material.Metal, GOLD },
		{ "Luz", "LanternaLuz_1", Enum.Material.Neon, LIGHT },
	},
}

-- ------------------------------------------------------------------ cache dos modelos

local function buildCache(): Folder
	assert(ASSET_ID ~= 0, "preencha ASSET_ID")
	local source = InsertService:LoadAsset(ASSET_ID)
	local meshes: { [string]: MeshPart } = {}
	for _, d in source:GetDescendants() do
		if d:IsA("MeshPart") then
			meshes[d.Name] = d
		end
	end
	local root = ServerStorage:FindFirstChild("Lobby1Modelos") :: Folder
	local old = root:FindFirstChild("Arquivo")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Arquivo"
	for modelName, parts in MODELS do
		local model = Instance.new("Model")
		model.Name = modelName
		for _, entry in parts do
			local mesh = meshes[entry[2] :: string]
			assert(mesh, `falta a malha {entry[2]}`)
			local part = mesh:Clone()
			part.Name = entry[1] :: string
			part.Anchored = true
			part.Material = entry[3] :: Enum.Material
			part.Color = entry[4] :: Color3
			part.CastShadow = entry[3] ~= Enum.Material.Neon
			part.CFrame = CFrame.new(CENTERS[entry[2] :: string]) * CFrame.Angles(0, math.pi, 0)
			part.Parent = model
		end
		local primary = model:FindFirstChildWhichIsA("MeshPart") :: MeshPart
		model.PrimaryPart = primary
		primary.PivotOffset = primary.CFrame:Inverse() -- pivô na origem do .py (com PrimaryPart o WorldPivot é ignorado)
		model.Parent = folder
	end
	folder.Parent = root
	source:Destroy()
	return folder
end

-- ------------------------------------------------------------------ montagem

local cache = buildCache()
local area = workspace.Lobby1.Roleplay["Arquivo Soterrado"] :: Model
-- ficam: o enchimento (scripts/lobby1-arquivo-enchimento.luau) e a âncora do rótulo do lugar (Part "Rotulo" com o
-- BillboardGui que o PlaceLabelController estiliza; o do blockout se perdeu na primeira montagem e foi refeito)
local KEEP = { Enchimento = true, Rotulo = true }
for _, child in area:GetChildren() do
	if not KEEP[child.Name] then
		child:Destroy() -- o blockout e a montagem anterior
	end
end

local function at(x: number, z: number, facing: number?): CFrame
	-- frente da peça (-z local) olhando para `facing` graus a partir do sul (+z do mundo)
	return CFrame.new(x, FLOOR_Y, z) * CFrame.Angles(0, math.rad(180 + (facing or 0)), 0)
end

local function place(name: string, cframe: CFrame, parent: Instance, collide: boolean, scale: number?): Model
	local model = (cache:FindFirstChild(name) :: Model):Clone()
	if scale and scale ~= 1 then
		model:ScaleTo(scale) -- em volta do pivô, que está na base
	end
	model:PivotTo(cframe)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = collide
			d.CanQuery = collide
			d.CanTouch = false
		end
	end
	model.Parent = parent
	return model
end

local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = area
	return f
end

-- Estante dos Poceiros (no fundo, frente para o sul) com os nichos marcados
local estante = place("EstanteDosPoceiros", at(-140, -199), area, true, ESTANTE_SCALE)
estante.Name = "EstanteDosPoceiros"
local base = estante.PrimaryPart :: BasePart
for i, p in NICHOS do
	local a = Instance.new("Attachment")
	a.Name = `Nicho_{i}`
	-- no espaço da peça: a origem do .py vale estante:GetPivot(); a frente (-z do .py) olha para o sul
	a.WorldCFrame = estante:GetPivot() * CFrame.new(p * ESTANTE_SCALE)
	a.Parent = base
end

-- estantes de pergaminhos acompanhando a parede (um pouco viradas para o meio)
local estantes = folder("Estantes")
-- { modelo, x, z, para onde olha (graus a partir do sul) }: duas fileiras na parede, dois corredores de estantes
-- viradas para o meio (perpendiculares à parede) e uma tombada no chão (o "soterrado")
local shelves = {
	{ "EstantePedra", -164, -197, 6 },
	{ "EstantePedraQuebrada", -177, -193, 14 },
	{ "EstantePedra", -190, -186, 24 },
	{ "EstantePedra", -116, -197, -6 },
	{ "EstantePedra", -103, -193, -14 },
	{ "EstantePedraQuebrada", -90, -186, -24 },
	{ "EstantePedra", -176, -174, 90 },
	{ "EstantePedra", -104, -174, -90 },
}
for _, s in shelves do
	place(s[1], at(s[2], s[3], s[4]), estantes, true, SHELF_SCALE)
end
local tombada = place(
	"EstantePedraQuebrada",
	CFrame.new(-186, FLOOR_Y + 1.4, -160) * CFrame.Angles(0, math.rad(-35), 0) * CFrame.Angles(math.rad(-84), 0, 0),
	estantes,
	true,
	SHELF_SCALE
)
tombada.Name = "EstanteTombada"

-- mesas de leitura no meio, cada uma com dois bancos (um de cada lado, olhando para a mesa)
local mesas = folder("Mesas")
for i, x in { -160, -140, -120 } do
	local z = -165 + (if i == 2 then -4 else 0)
	local mesa = place("MesaLeitura", at(x, z), mesas, true)
	mesa.Name = `Mesa_{i}`
	for side = -1, 1, 2 do
		local bz = z + side * 3.4
		local banco = place("Banco", at(x, bz, if side > 0 then 180 else 0), mesas, false)
		banco.Name = `Banco_{i}_{if side > 0 then "S" else "N"}`
		local seat = Instance.new("Seat")
		seat.Name = "Assento"
		seat.Size = Vector3.new(4.4, 0.4, 1.3)
		-- o assento olha para a mesa
		seat.CFrame = CFrame.lookAt(Vector3.new(x, FLOOR_Y + 1.55, bz), Vector3.new(x, FLOOR_Y + 1.55, z))
		seat.Transparency = 1
		seat.Anchored = true
		seat.CanCollide = true
		seat.Parent = banco
	end
end

-- trecho do Piso de Áuren quebrado: lajes da avenida em volta das mesas e na frente da estante, algumas faltando
local piso = folder("PisoDeAuren")
local laje = workspace.Lobby1.Nave["Avenida das Colunas"]:FindFirstChild("Laje") :: BasePart
local rng = Random.new(2911)
for gx = -2, 2 do
	for gz = -3, 1 do
		if rng:NextNumber() < 0.78 and not (math.abs(gx) == 2 and (gz == -3 or gz == 1)) then
			local copy = laje:Clone()
			copy.Size = Vector3.new(12.6, 1, 12.6)
			local x = -140 + gx * 13 + rng:NextNumber(-0.4, 0.4)
			local z = -172 + gz * 13 + rng:NextNumber(-0.4, 0.4)
			copy.CFrame = CFrame.new(x, FLOOR_Y - 0.1 - rng:NextNumber(0, 0.35), z)
				* CFrame.Angles(
					math.rad(rng:NextNumber(-1.5, 1.5)),
					math.rad(rng:NextNumber(-3, 3)),
					math.rad(rng:NextNumber(-1.5, 1.5))
				)
			copy.Parent = piso
		end
	end
end

-- Lanternas de Áuren: duas ao lado da estante e duas nas pontas das mesas (o jogo acende e apaga)
local lanternas = folder("Lanternas")
for i, p in { { -155, -193 }, { -125, -193 }, { -172, -162 }, { -108, -162 } } do
	local lanterna = place("LanternaDeAuren", at(p[1], p[2]), lanternas, true)
	lanterna.Name = `Lanterna_{i}`
	lanterna:SetAttribute("Lanterna", true)
	local luz = lanterna:FindFirstChild("Luz") :: BasePart
	luz.CanCollide = false
	local light = Instance.new("PointLight")
	light.Color = LIGHT
	light.Range = 22
	light.Brightness = 1.3
	light.Shadows = false
	light.Parent = luz
end

return `Arquivo montado: {#area:GetDescendants()} instâncias`
