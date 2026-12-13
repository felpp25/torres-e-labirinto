--!strict
-- Peças grandes dos efeitos das classes em ReplicatedStorage.ClasseFxModelos (o client/Controllers/ClassFxController
-- clona; sem o modelo, ele monta uma versão de blocos do mesmo tamanho).
-- NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau). Refaz só os modelos desta lista.
--
-- EspadaColossal (Juízo do Dragão): malhas de scripts/blender/espada_colossal.py (uma por PAPEL, "EspadaColossal_<papel>")
-- -> asset ASSET_ID. Origem na PONTA, lâmina para +Y (o controller usa o WorldPivot). Cada papel vira Neon com a cor e a
-- transparência de ROLES (translúcida, várias cores: pedido do designer). Malha nova: `blender -b --factory-startup
-- --python scripts/blender/espada_colossal.py -- --glb`, suba o GLB como nova versão do asset (PATCH
-- /assets/v1/assets/{id}) e copie os centros do EspadaColossal.json para CENTERS. O importador gira a malha 180° em Y
-- (ver lobby1-pedras): cada malha leva CFrame.Angles(0, π, 0).

local InsertService: InsertService = game:GetService("InsertService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local ASSET_ID = 140156013124438
local FOLDER = "ClasseFxModelos"
local NAME = "EspadaColossal"

-- centro da caixa de cada malha no glTF (EspadaColossal.json)
local CENTERS: { [string]: Vector3 } = {
	Asas = Vector3.new(0, 25.45, 0),
	Aura = Vector3.new(0, 11, 0),
	Cabo = Vector3.new(0, 27.75, 0),
	Chifres = Vector3.new(0, 28.5, 0),
	Escamas = Vector3.new(0, 12.865, 0),
	Faixa = Vector3.new(0, 27.9, 0),
	Fio = Vector3.new(0, 11.35, 0),
	Gema = Vector3.new(0, 28.451, 0),
	Guarda = Vector3.new(0, 24.563, 0),
	Lamina = Vector3.new(0, 11.575, 0),
	Olhos = Vector3.new(0, 22.45, 0),
	Pomo = Vector3.new(0.023, 32.2, 0),
	Runa = Vector3.new(0, 12.4, 0),
}

-- papel -> cor (tons FUNDOS: Neon claro estoura em branco com o Bloom) e transparência
local ROLES: { [string]: { color: Color3, transparency: number } } = {
	Lamina = { color = Color3.fromHex("3FA9FF"), transparency = 0.35 }, -- cristal azul
	Fio = { color = Color3.fromHex("FF3D8E"), transparency = 0.2 }, -- fio rosa
	Runa = { color = Color3.fromHex("FFB21F"), transparency = 0.05 }, -- sulco dourado
	Escamas = { color = Color3.fromHex("2FE0B0"), transparency = 0.15 }, -- losangos e barbatanas menta
	Guarda = { color = Color3.fromHex("F09A1A"), transparency = 0.1 }, -- cabeça do dragão e ossos das asas
	Asas = { color = Color3.fromHex("8A4DFF"), transparency = 0.35 }, -- membranas lilás
	Chifres = { color = Color3.fromHex("2FE0B0"), transparency = 0.15 },
	Olhos = { color = Color3.fromHex("FF2A2A"), transparency = 0 },
	Gema = { color = Color3.fromHex("FF2A55"), transparency = 0 },
	Cabo = { color = Color3.fromHex("5A2BE0"), transparency = 0.15 },
	Faixa = { color = Color3.fromHex("FFB21F"), transparency = 0.05 },
	Pomo = { color = Color3.fromHex("F09A1A"), transparency = 0.1 },
	Aura = { color = Color3.fromHex("FF6FD0"), transparency = 0.82 }, -- véu em volta da lâmina
}

local source = InsertService:LoadAsset(ASSET_ID)
local meshes: { [string]: MeshPart } = {}
for _, d in source:GetDescendants() do
	if d:IsA("MeshPart") then
		meshes[d.Name] = d
	end
end

local model = Instance.new("Model")
model.Name = NAME
local missing: { string } = {}
for role, look in ROLES do
	local mesh = meshes[`{NAME}_{role}`]
	if not mesh then
		table.insert(missing, role)
		continue
	end
	local part = mesh:Clone()
	part.Name = role
	part.CFrame = CFrame.new(CENTERS[role]) * CFrame.Angles(0, math.pi, 0)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.Neon
	part.Color = look.color
	part.Transparency = look.transparency
	part.Parent = model
end
source:Destroy()
if #missing > 0 then
	model:Destroy()
	return "NÃO GRAVOU: faltam " .. table.concat(missing, ", ")
end
model.WorldPivot = CFrame.identity -- origem na ponta, lâmina para +Y

local folder = ReplicatedStorage:FindFirstChild(FOLDER)
if not folder then
	folder = Instance.new("Folder")
	folder.Name = FOLDER
	folder.Parent = ReplicatedStorage
end
local old = (folder :: Instance):FindFirstChild(NAME)
if old then
	old:Destroy()
end
model.Parent = folder
return `{NAME}: {#model:GetChildren()} malhas em ReplicatedStorage.{FOLDER}`
