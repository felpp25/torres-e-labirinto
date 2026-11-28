--!strict
-- Cache dos modelos dos ambientes da Torre 1 (malhas do scripts/torre1-ambientes.py) em
-- ServerStorage.Torre1Modelos.Ambientes. NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau); refaz a
-- pasta. O jogo (server/Dungeon/CavernDecor) clona daqui e pinta cada peça com as cores do ambiente; sem a pasta, a
-- caverna sai sem essas peças.
--
-- Cada peça vira um Model com o pivô na origem local do .py (a base da peça no chão; o meio do Cristal Errante):
--   Drusa_n / Errante_n: Claro, Medio, Escuro (os três tons de face)
--   Broto_n: Haste, Bulbo
--   Rachadura_n, PocaLava_n, TufoMusgo_n: uma peça só ("Peca")
--
-- Malha nova: rode o .py, suba o GLB como nova versão do asset (PATCH /assets/v1/assets/{id}), copie os centros do
-- json para CENTERS e rode este script. O importador gira a malha 180° em Y (ver lobby1-pedras).

local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 136087355879405

-- centro da caixa de cada malha no glTF (AmbientesTorre1.json)
local CENTERS: { [string]: Vector3 } = {
	DrusaClaro_1 = Vector3.new(-0.184, 3.129, 0.095),
	DrusaMedio_1 = Vector3.new(-0.087, 3.129, 0.095),
	DrusaEscuro_1 = Vector3.new(-0.184, 3.136, 0.095),
	DrusaClaro_2 = Vector3.new(-0.554, 3.991, 0.22),
	DrusaMedio_2 = Vector3.new(-0.554, 3.959, 0.22),
	DrusaEscuro_2 = Vector3.new(-0.554, 3.959, 0.19),
	DrusaClaro_3 = Vector3.new(0.378, 4.077, -0.255),
	DrusaMedio_3 = Vector3.new(0.497, 4.077, -0.255),
	DrusaEscuro_3 = Vector3.new(0.378, 4.077, -0.106),
	DrusaClaro_4 = Vector3.new(0.484, 3.74, 0.653),
	DrusaMedio_4 = Vector3.new(0.381, 3.74, 0.641),
	DrusaEscuro_4 = Vector3.new(0.381, 3.74, 0.641),
	ErranteClaro_1 = Vector3.new(0.025, 0.579, -0.047),
	ErranteMedio_1 = Vector3.new(-0.117, 0.579, 0.021),
	ErranteEscuro_1 = Vector3.new(0.028, 0.579, 0.021),
	ErranteClaro_2 = Vector3.new(0.01, 0.581, -0.03),
	ErranteMedio_2 = Vector3.new(0.086, 0.581, -0.071),
	ErranteEscuro_2 = Vector3.new(0.01, 0.581, -0.071),
	Rachadura_1 = Vector3.new(-3.136, 0.0, 2.654),
	Rachadura_2 = Vector3.new(0.589, 0.0, -1.633),
	Rachadura_3 = Vector3.new(3.237, 0.0, -0.73),
	Rachadura_4 = Vector3.new(0.881, 0.0, 1.088),
	PocaLava_1 = Vector3.new(-0.37, 0.0, 0.027),
	PocaLava_2 = Vector3.new(-0.009, 0.0, 0.329),
	TufoMusgo_1 = Vector3.new(-0.338, 0.498, 0.032),
	TufoMusgo_2 = Vector3.new(0.193, 0.324, -0.05),
	TufoMusgo_3 = Vector3.new(-0.112, 0.325, 0.106),
	BrotoHaste_1 = Vector3.new(0.085, 0.882, -0.147),
	BrotoBulbo_1 = Vector3.new(0.107, 1.513, -0.124),
	BrotoHaste_2 = Vector3.new(-0.063, 0.943, 0.597),
	BrotoBulbo_2 = Vector3.new(-0.087, 1.76, 0.56),
	BrotoHaste_3 = Vector3.new(-0.032, 0.908, 0.267),
	BrotoBulbo_3 = Vector3.new(-0.041, 1.547, 0.283),
}

-- modelo -> {nome da peça no modelo, malha}
local MODELS: { [string]: { { string } } } = {}
for i = 1, 4 do
	MODELS[`Drusa_{i}`] = { { "Claro", `DrusaClaro_{i}` }, { "Medio", `DrusaMedio_{i}` }, { "Escuro", `DrusaEscuro_{i}` } }
	MODELS[`Rachadura_{i}`] = { { "Peca", `Rachadura_{i}` } }
end
for i = 1, 2 do
	MODELS[`Errante_{i}`] =
		{ { "Claro", `ErranteClaro_{i}` }, { "Medio", `ErranteMedio_{i}` }, { "Escuro", `ErranteEscuro_{i}` } }
	MODELS[`PocaLava_{i}`] = { { "Peca", `PocaLava_{i}` } }
end
for i = 1, 3 do
	MODELS[`TufoMusgo_{i}`] = { { "Peca", `TufoMusgo_{i}` } }
	MODELS[`Broto_{i}`] = { { "Haste", `BrotoHaste_{i}` }, { "Bulbo", `BrotoBulbo_{i}` } }
end

local source = InsertService:LoadAsset(ASSET_ID)
local meshes: { [string]: MeshPart } = {}
for _, d in source:GetDescendants() do
	if d:IsA("MeshPart") then
		meshes[d.Name] = d
	end
end

local root = ServerStorage:FindFirstChild("Torre1Modelos") or Instance.new("Folder")
root.Name = "Torre1Modelos"
root.Parent = ServerStorage
local old = root:FindFirstChild("Ambientes")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "Ambientes"

local count = 0
for modelName, parts in MODELS do
	local model = Instance.new("Model")
	model.Name = modelName
	for _, entry in parts do
		local mesh = meshes[entry[2]]
		assert(mesh, `falta a malha {entry[2]}`)
		local part = mesh:Clone()
		part.Name = entry[1]
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.CFrame = CFrame.new(CENTERS[entry[2]]) * CFrame.Angles(0, math.pi, 0)
		part.Parent = model
	end
	model.PrimaryPart = model:FindFirstChildWhichIsA("MeshPart")
	model.WorldPivot = CFrame.new()
	model.Parent = folder
	count += 1
end
folder.Parent = root
source:Destroy()
return `{count} modelos em ServerStorage.Torre1Modelos.Ambientes`
