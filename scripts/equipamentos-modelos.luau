--!strict
-- Cache dos equipamentos (malhas do scripts/blender/equipamentos.py) em ServerStorage.EquipamentosModelos.
-- NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau); refaz a pasta. O jogo
-- (server/Services/GearVisualService) clona daqui, pinta pelo tema da torre e pela raridade (shared/GearVisuals) e
-- prende nas mãos do personagem.
--
-- Cada forma vira um Model com o pivô na origem do .py (o meio da peça; dedos para +Y, frente para +Z) e uma MeshPart
-- por PAPEL (Luva, Nos, Placa, Punho, Faixa, Pedra, PedraRaro / Metal, Pedra, PedraRaro, Cabo, Tiras, Hastes).
-- Luvas: _E = mão esquerda (polegar em +X), _D = direita (espelhada). Soco inglês: um só para as duas mãos.
--
-- Malha nova: rode `blender -b --factory-startup --python scripts/blender/equipamentos.py -- --glb`, suba o GLB como
-- nova versão do asset (PATCH /assets/v1/assets/{id}), copie os centros do Equipamentos.json para CENTERS e rode este
-- script. O importador gira a malha 180° em Y (ver lobby1-pedras): cada peça leva CFrame.Angles(0, π, 0).

local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 74872521249804

-- centro da caixa de cada malha no glTF (Equipamentos.json)
local CENTERS: { [string]: Vector3 } = {
	Luvas_Cristal_D_Faixa = Vector3.new(0.0, -0.56, 0.0),
	Luvas_Cristal_D_Luva = Vector3.new(-0.168, 0.285, 0.0),
	Luvas_Cristal_D_Nos = Vector3.new(0.0, 0.46, 0.31),
	Luvas_Cristal_D_Pedra = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Cristal_D_PedraRaro = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Cristal_D_Placa = Vector3.new(0.0, 0.1, 0.25),
	Luvas_Cristal_D_Punho = Vector3.new(0.0, -0.72, 0.0),
	Luvas_Cristal_E_Faixa = Vector3.new(0.0, -0.56, 0.0),
	Luvas_Cristal_E_Luva = Vector3.new(0.168, 0.285, 0.0),
	Luvas_Cristal_E_Nos = Vector3.new(0.0, 0.46, 0.31),
	Luvas_Cristal_E_Pedra = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Cristal_E_PedraRaro = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Cristal_E_Placa = Vector3.new(0.0, 0.1, 0.25),
	Luvas_Cristal_E_Punho = Vector3.new(0.0, -0.72, 0.0),
	Luvas_Osso_D_Faixa = Vector3.new(0.0, -0.56, 0.0),
	Luvas_Osso_D_Luva = Vector3.new(-0.168, 0.285, 0.0),
	Luvas_Osso_D_Nos = Vector3.new(0.0, 0.42, 0.27),
	Luvas_Osso_D_Pedra = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Osso_D_PedraRaro = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Osso_D_Placa = Vector3.new(0.0, 0.1, 0.25),
	Luvas_Osso_D_Punho = Vector3.new(0.0, -0.72, 0.0),
	Luvas_Osso_E_Faixa = Vector3.new(0.0, -0.56, 0.0),
	Luvas_Osso_E_Luva = Vector3.new(0.168, 0.285, 0.0),
	Luvas_Osso_E_Nos = Vector3.new(0.0, 0.42, 0.27),
	Luvas_Osso_E_Pedra = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Osso_E_PedraRaro = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Osso_E_Placa = Vector3.new(0.0, 0.1, 0.25),
	Luvas_Osso_E_Punho = Vector3.new(0.0, -0.72, 0.0),
	Soco_Cristal_Cabo = Vector3.new(0.0, -0.62, 0.0),
	Soco_Cristal_Hastes = Vector3.new(0.0, -0.15, -0.06),
	Soco_Cristal_Metal = Vector3.new(0.0, 0.059, 0.0),
	Soco_Cristal_Pedra = Vector3.new(0.0, 0.56, 0.04),
	Soco_Cristal_PedraRaro = Vector3.new(0.0, 0.56, 0.04),
	Soco_Cristal_Tiras = Vector3.new(0.0, -0.62, 0.0),
	Soco_Osso_Cabo = Vector3.new(0.0, -0.62, 0.0),
	Soco_Osso_Hastes = Vector3.new(0.0, -0.15, -0.06),
	Soco_Osso_Metal = Vector3.new(0.0, 0.059, 0.0),
	Soco_Osso_Pedra = Vector3.new(0.0, 0.42, 0.12),
	Soco_Osso_PedraRaro = Vector3.new(0.0, 0.42, 0.12),
	Soco_Osso_Tiras = Vector3.new(0.0, -0.62, 0.0),
}

local source = InsertService:LoadAsset(ASSET_ID)
local meshes: { [string]: MeshPart } = {}
for _, d in source:GetDescendants() do
	if d:IsA("MeshPart") then
		meshes[d.Name] = d
	end
end

local old = ServerStorage:FindFirstChild("EquipamentosModelos")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "EquipamentosModelos"

local models: { [string]: Model } = {}
local count = 0
for meshName, center in CENTERS do
	local mesh = meshes[meshName]
	assert(mesh, `falta a malha {meshName}`)
	-- "Luvas_Osso_E_Luva" -> forma "Luvas_Osso_E", papel "Luva"
	local shape, role = string.match(meshName, "^(.+)_([^_]+)$")
	assert(shape and role, `nome inesperado: {meshName}`)
	local model = models[shape]
	if not model then
		model = Instance.new("Model")
		model.Name = shape
		model.WorldPivot = CFrame.new()
		model.Parent = folder
		models[shape] = model
	end
	local part = mesh:Clone()
	part.Name = role
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.CFrame = CFrame.new(center) * CFrame.Angles(0, math.pi, 0)
	part.Parent = model
	count += 1
end
folder.Parent = ServerStorage
source:Destroy()
local shapes = 0
for _ in models do
	shapes += 1
end
return `{shapes} formas ({count} malhas) em ServerStorage.EquipamentosModelos`
