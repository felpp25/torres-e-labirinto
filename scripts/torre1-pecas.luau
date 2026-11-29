--!strict
-- Cache das peças principais da Torre 1 (malhas do scripts/torre1-pecas.py) em ServerStorage.Torre1Modelos.Pecas.
-- NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau); refaz a pasta. O jogo
-- (server/Dungeon/CavernPieces) clona daqui e pinta; sem a pasta, usa peças simples (Parts).
--
-- Cada peça vira um Model com o pivô na origem local do .py (a base no chão; o tabuleiro da ponte em y = 0; o topo
-- das raízes):
--   Portal: Base, Runas (no topo da base)  ·  Placa: Base, Runa  ·  Ponte: Madeira, Metal  ·  Raiz_n: Peca
--   Tabua: Pedra, Escrita  ·  Bau: Corpo, Tampa, MetalCorpo, MetalTampa (a tampa gira na dobradiça de trás)
--   Picareta: Cabo, Ferro (a ponta de baixo do cabo na origem; troféu do Fornax)
--
-- Malha nova: rode o .py, suba o GLB como nova versão do asset (PATCH /assets/v1/assets/{id}), copie os centros do
-- json para CENTERS e rode este script. O importador gira a malha 180° em Y (ver lobby1-pedras).

local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 76250478564731
local PORTAL_TOP = 1.2 -- igual ao .py
local PLATE_TOP = 0.5
local LIFT = 0.04 -- as runas ficam um fio acima da pedra

-- centro da caixa de cada malha no glTF (PecasTorre1.json)
local CENTERS: { [string]: Vector3 } = {
	PortalBase_1 = Vector3.new(0.093, 0.6, 0.069),
	PortalRunas_1 = Vector3.new(0.0, 0.0, 0.0),
	Placa_1 = Vector3.new(-0.023, 0.25, -0.041),
	PlacaRuna_1 = Vector3.new(0.0, 0.0, 0.0),
	PonteMadeira_1 = Vector3.new(0.003, -0.703, -0.008),
	PonteMetal_1 = Vector3.new(0.001, 1.592, 0.001),
	Raiz_1 = Vector3.new(0.289, -6.37, 0.811),
	Raiz_2 = Vector3.new(-2.493, -7.139, 1.408),
	Raiz_3 = Vector3.new(2.214, -9.576, -0.135),
	Tabua_1 = Vector3.new(0.012, 2.469, 0.138),
	TabuaEscrita_1 = Vector3.new(0.008, 2.949, -0.46),
	BauCorpo_1 = Vector3.new(-0.012, 1.108, -0.024),
	BauTampa_1 = Vector3.new(-0.02, 2.664, 0.001),
	BauMetalCorpo_1 = Vector3.new(-0.008, 1.096, -0.02),
	BauMetalTampa_1 = Vector3.new(-0.005, 2.69, -0.001),
	PicaretaCabo_1 = Vector3.new(-0.002, 2.975, 0.023),
	PicaretaFerro_1 = Vector3.new(-0.001, 5.475, 0.014),
}

-- modelo -> { nome da peça, malha, deslocamento em Y }
local MODELS: { [string]: { { any } } } = {
	Portal = { { "Base", "PortalBase_1", 0 }, { "Runas", "PortalRunas_1", PORTAL_TOP + LIFT } },
	Placa = { { "Base", "Placa_1", 0 }, { "Runa", "PlacaRuna_1", PLATE_TOP + LIFT } },
	Ponte = { { "Madeira", "PonteMadeira_1", 0 }, { "Metal", "PonteMetal_1", 0 } },
	Tabua = { { "Pedra", "Tabua_1", 0 }, { "Escrita", "TabuaEscrita_1", 0 } },
	Bau = {
		{ "Corpo", "BauCorpo_1", 0 },
		{ "Tampa", "BauTampa_1", 0 },
		{ "MetalCorpo", "BauMetalCorpo_1", 0 },
		{ "MetalTampa", "BauMetalTampa_1", 0 },
	},
	Picareta = { { "Cabo", "PicaretaCabo_1", 0 }, { "Ferro", "PicaretaFerro_1", 0 } },
}
for i = 1, 3 do
	MODELS[`Raiz_{i}`] = { { "Peca", `Raiz_{i}`, 0 } }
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
local old = root:FindFirstChild("Pecas")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "Pecas"

local count = 0
for modelName, parts in MODELS do
	local model = Instance.new("Model")
	model.Name = modelName
	for _, entry in parts do
		local meshName = entry[2] :: string
		local mesh = meshes[meshName]
		assert(mesh, `falta a malha {meshName}`)
		local part = mesh:Clone()
		part.Name = entry[1] :: string
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.CFrame = CFrame.new(CENTERS[meshName] + Vector3.new(0, entry[3] :: number, 0))
			* CFrame.Angles(0, math.pi, 0)
		part.Parent = model
	end
	model.PrimaryPart = model:FindFirstChildWhichIsA("MeshPart")
	model.WorldPivot = CFrame.new()
	model.Parent = folder
	count += 1
end
folder.Parent = root
source:Destroy()
return `{count} modelos em ServerStorage.Torre1Modelos.Pecas`
