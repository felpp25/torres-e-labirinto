--!strict
-- Monta os MODELOS dos mobs e NPCs com textura própria em ServerStorage.PersonagensModelos.<nome>. NÃO faz parte do
-- jogo: rode no datamodel Edit (MCP execute_luau). Os chefões ficam em scripts/chefoes-modelos.luau.
--
-- Origem: as malhas do Tripo (lobby1-claude-code/Tripo/{mobs,NPC's}/, já com esqueleto) ganharam UV nova e os 5 mapas
-- no Blender (scripts/blender/texturas.py; Guia de Designer, seção 9). Cada modelo é uma MeshPart com os ossos (Bones)
-- dentro e um SurfaceAppearance. Ids: o da MALHA é o asset Model; os dos mapas são das IMAGENS (o Open Cloud devolve
-- o Decal; o id da imagem sai do InsertService:LoadAsset(decal) em Decal.Texture).
--
-- Coordenadas: origem no chão, no centro, frente = -z (o importador do Roblox gira a malha 180° em Y: com a rotação
-- zero a frente do glTF fica em -z). O centro da malha no glTF (o export devolve) vira (-x, y, -z).
--
-- No Roblox, cor final = (luz + máscara × EmissiveStrength × EmissiveTint) × ColorMap: a cor do brilho vem da
-- ColorMap e o tint fica branco. O jogo pode subir o EmissiveStrength na hora (ex.: aviso da Cabeçada da Lasca-Viva).

local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

type Spec = {
	name: string,
	asset: number,
	mesh: string,
	center: Vector3,
	color: string,
	normal: string,
	roughness: string,
	metalness: string,
	emissive: string,
	emissiveStrength: number,
}

-- mapa de metal todo preto (sem metal), 1024: o mesmo para todos que não têm metal
local SEM_METAL = "rbxassetid://118398041449776"

local SPECS: { Spec } = {
	-- Lasca-Viva (mob comum da Torre 1; guia, seção 6): 5,5 studs, casca de basalto, bocarra acesa por dentro
	{
		name = "LascaViva",
		asset = 135667028903229,
		mesh = "LascaViva",
		center = Vector3.new(0, 2.75, 0),
		color = "rbxassetid://117113236817426",
		normal = "rbxassetid://128861379863034",
		roughness = "rbxassetid://79265174296100",
		metalness = SEM_METAL,
		emissive = "rbxassetid://73392430707146",
		emissiveStrength = 1.2,
	},
	-- Esqueleto de metal (mob da Torre 2; nome a definir): 5,5 studs, ossos Gunmetal, pinos de Áuren, olhos roxos
	-- (zere o EmissiveStrength na morte: o brilho apaga antes de desmontar)
	{
		name = "EsqueletoMetal",
		asset = 115747502479376,
		mesh = "Esqueleto",
		center = Vector3.new(0, 2.75, 0),
		color = "rbxassetid://86734965488545",
		normal = "rbxassetid://73500893703863",
		roughness = "rbxassetid://84893779216911",
		metalness = "rbxassetid://78067875755770",
		emissive = "rbxassetid://125044815268387",
		emissiveStrength = 2.5,
	},
	-- NPCs (cores e detalhes da arte de cada um, lobby1-claude-code/Tripo/NPC's/*.png): Ariadne 5,5 studs (rosto
	-- pintado, o fio dourado brilha no carretel e em X na braçadeira), Brokk 3,8 (olhos atrás das lentes de cristal,
	-- lascas de cristal, rachaduras e contas de brasa), Tanu 4 (rosto de tanuki, haori aberto com moedas; sem brilho;
	-- a lanterna de papel não veio na malha)
	{
		name = "Ariadne",
		asset = 122241478180364,
		mesh = "Ariadne",
		center = Vector3.new(0, 2.75, 0),
		color = "rbxassetid://106148613999162",
		normal = "rbxassetid://99260855827689",
		roughness = "rbxassetid://140017207430568",
		metalness = "rbxassetid://102466550977961",
		emissive = "rbxassetid://104942464784926",
		emissiveStrength = 1.5,
	},
	{
		name = "Brokk",
		asset = 111576062875745,
		mesh = "Brokk",
		center = Vector3.new(0, 1.9, 0),
		color = "rbxassetid://89271953347400",
		normal = "rbxassetid://83895799820701",
		roughness = "rbxassetid://87292753878597",
		metalness = "rbxassetid://98036773767843",
		emissive = "rbxassetid://114815097581412",
		emissiveStrength = 1.5,
	},
	{
		name = "Tanu",
		asset = 127488889488871,
		mesh = "Tanu",
		center = Vector3.new(0, 2.0, 0),
		color = "rbxassetid://106398723832173",
		normal = "rbxassetid://127033231974756",
		roughness = "rbxassetid://124414297658818",
		metalness = "rbxassetid://71688171775168",
		emissive = "rbxassetid://120136812881541",
		emissiveStrength = 1.0,
	},
}

local root = ServerStorage:FindFirstChild("PersonagensModelos")
if not root then
	root = Instance.new("Folder")
	root.Name = "PersonagensModelos"
	root.Parent = ServerStorage
end
assert(root, "sem ServerStorage.PersonagensModelos")

local done: { string } = {}
for _, spec in SPECS do
	local source = InsertService:LoadAsset(spec.asset)
	local found: Instance? = nil
	for _, d in source:GetDescendants() do
		if d:IsA("MeshPart") and d.Name == spec.mesh then
			found = d
			break
		end
	end
	assert(found and found:IsA("MeshPart"), `falta a malha {spec.mesh} no asset {spec.asset}`)
	local part = found:Clone()
	source:Destroy()
	part.Name = "Corpo"
	part.CFrame = CFrame.new(-spec.center.X, spec.center.Y, -spec.center.Z)
	part.Anchored = true
	part.TextureID = ""
	for _, old in part:GetChildren() do
		if old:IsA("SurfaceAppearance") then
			old:Destroy()
		end
	end
	local look = Instance.new("SurfaceAppearance")
	look.ColorMap = spec.color
	look.NormalMap = spec.normal
	look.RoughnessMap = spec.roughness
	look.MetalnessMap = spec.metalness
	look.EmissiveMaskContent = Content.fromUri(spec.emissive)
	look.EmissiveStrength = spec.emissiveStrength
	look.EmissiveTint = Color3.new(1, 1, 1)
	look.Parent = part

	local model = Instance.new("Model")
	model.Name = spec.name
	part.Parent = model
	model.PrimaryPart = part
	part.PivotOffset = part.CFrame:Inverse() -- pivô no chão, no centro
	local old = root:FindFirstChild(spec.name)
	if old then
		old:Destroy()
	end
	model.Parent = root
	table.insert(done, spec.name)
end

return "Prontos em ServerStorage.PersonagensModelos: " .. table.concat(done, ", ")
