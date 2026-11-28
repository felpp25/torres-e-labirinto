--!strict
-- Materiais de Terrain só da Torre 1 (ambientes da caverna: Balance/Caverns > environments). NÃO faz parte do jogo:
-- rode no datamodel Edit (MCP execute_luau). Pode rodar de novo (refaz as variantes).
--
-- O lobby usa Rock, Basalt, Slate, Ground, Mud, Grass, LeafyGrass e Water no Terrain. Os ambientes da torre precisam de
-- rochas de outras cores (avermelhada nos Poços de Calor, fria nas Cisternas, esverdeada no Musgo-Lume), e a cor de um
-- material de Terrain vale para o mundo inteiro. Então a torre usa materiais que o lobby NÃO usa (Sandstone, Salt,
-- Limestone, CrackedLava, Asphalt, Pavement), cada um com a textura estilizada do pacote BONES (a mesma rocha do
-- lobby, Ground_06; a lava é a Lava_01). As cores ficam no código (CavernTerrain aplica as de Balance/Caverns > terrainColors no servidor).

local MaterialService: MaterialService = game:GetService("MaterialService")

local function find(name: string, base: Enum.Material): MaterialVariant
	for _, v in MaterialService:GetDescendants() do
		if v:IsA("MaterialVariant") and v.Name == name and v.BaseMaterial == base then
			return v
		end
	end
	error(`falta a variante {name} ({base.Name})`)
end

local rock = find("Ground_06", Enum.Material.Rock)
local lava = find("Lava_01", Enum.Material.Plastic)

local folder = MaterialService:FindFirstChild("Torre1") or Instance.new("Folder")
folder.Name = "Torre1"
folder.Parent = MaterialService
folder:ClearAllChildren()

local VARIANTS = {
	{ name = "Torre1_RochaQuente", base = Enum.Material.Sandstone, from = rock, studs = 30 }, -- Poços de Calor
	{ name = "Torre1_RochaFria", base = Enum.Material.Salt, from = rock, studs = 30 }, -- Cisternas Afogadas
	{ name = "Torre1_RochaMusgo", base = Enum.Material.Limestone, from = rock, studs = 30 }, -- Musgo-Lume
	{ name = "Torre1_Lava", base = Enum.Material.CrackedLava, from = lava, studs = 12 }, -- crosta das rachaduras
	-- rochas escuras (o material secundário das paredes): o Basalt do lobby é lavanda e destoava no vermelho
	{ name = "Torre1_RochaQueimada", base = Enum.Material.Asphalt, from = rock, studs = 30 }, -- Poços de Calor
	{ name = "Torre1_RochaFunda", base = Enum.Material.Pavement, from = rock, studs = 30 }, -- Cisternas Afogadas
}

for _, def in VARIANTS do
	local v = def.from:Clone()
	v.Name = def.name
	v.BaseMaterial = def.base
	v.StudsPerTile = def.studs
	v.Parent = folder
	MaterialService:SetBaseMaterialOverride(def.base, def.name)
end

local names = {}
for _, def in VARIANTS do
	table.insert(names, `{def.base.Name} = {MaterialService:GetBaseMaterialOverride(def.base)}`)
end
return table.concat(names, ", ")
