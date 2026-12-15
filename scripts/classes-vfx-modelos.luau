--!strict
-- Malhas dos efeitos de habilidade em ReplicatedStorage.ClasseFxModelos.Vfx (o src/client/Vfx.luau clona; sem a pasta,
-- os efeitos de malha não aparecem e o resto do efeito continua).
-- NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau). Refaz só a pasta Vfx.
--
-- Malhas de scripts/blender/vfx.py ("Vfx_<nome>", uma por peça) -> asset ASSET_ID. Cada peça vira uma MeshPart solta,
-- branca, sem colisão, com:
--   * a textura (scripts/vfx-texturas.py, brancas com alfa) numa SurfaceAppearance (AlphaMode Transparency, ColorMap e
--     máscara de brilho = a textura, EmissiveStrength 3). MEDIDO (13/12): TextureID na MeshPart cobre a cor da peça
--     (sai tudo branco) e SpecialMesh tinge mas ignora o alfa; só a SurfaceAppearance recorta pelo alfa E tinge
--     (`Color`). Os mapas só se gravam no Edit (PluginSecurity): o jogo CLONA a SurfaceAppearance e muda só `Color`,
--     `EmissiveStrength`/`EmissiveTint` e a Transparency da peça. A cor da peça não conta com ela (Transparency mode).
--     Malha sem textura fica Neon liso;
--   * pasta `Texturas`: uma SurfaceAppearance por textura (o Vfx.luau troca a da malha por outra);
--   * Attribute "Textura" = chave da textura da malha (TEX);
--   * DoubleSided nas malhas abertas (o corte, a onda e as asas aparecem dos dois lados);
--   * Attribute "Centro" = centro da caixa no espaço da malha (origem do .py) no tamanho base. O Vfx.luau põe a ORIGEM
--     do .py no CFrame pedido: CFrame * CFrame.new(Centro * escala) * CFrame.Angles(0, π, 0) (o importador gira 180°
--     em Y, ver lobby1-pedras).
-- Malha nova: `blender -b --factory-startup --python scripts/blender/vfx.py -- --glb`, suba o GLB como nova versão do
-- asset (PATCH /assets/v1/assets/{id}) e copie os centros do Vfx.json para MESHES. As malhas "anime" (entalhadas por
-- ruído, a técnica dos tutoriais) saem de scripts/blender/vfx_anime.py (`-- --glb`, VfxAnime.json -> ANIME).

local InsertService: InsertService = game:GetService("InsertService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local ASSET_ID = 71145320118353
local PARENT = "ClasseFxModelos"
local FOLDER = "Vfx"

local GLOW = 3 -- EmissiveStrength (medido: 3 com tinta branca dá o brilho de efeito sem estourar a cor)
local TEX: { [string]: string } = {
	Corte = "rbxassetid://91801835259021",
	CorteFio = "rbxassetid://133299943015777",
	Onda = "rbxassetid://116444683236244",
	Parede = "rbxassetid://71038675542127",
	Vento = "rbxassetid://124316406979344",
	Energia = "rbxassetid://128475874358623",
	Hex = "rbxassetid://118952678002569",
	Runa = "rbxassetid://137658482106772",
	Pena = "rbxassetid://87871542892257",
}

-- nome -> centro e tamanho da caixa (Vfx.json), textura e se é aberta (DoubleSided)
type Spec = { center: Vector3, size: Vector3, texture: string?, open: boolean? }
local MESHES: { [string]: Spec } = {
	Arco = { center = Vector3.new(0.0, 0.0, 0.932), size = Vector3.new(0.638, 10.182, 2.802) },
	ArcoLaminas = { center = Vector3.new(0.0, 0.0, 0.676), size = Vector3.new(0.12, 9.8, 2.904), open = true },
	AsaD = {
		center = Vector3.new(2.696, 2.464, 0.765),
		size = Vector3.new(5.629, 5.601, 1.53),
		texture = "Pena",
		open = true,
	},
	AsaE = {
		center = Vector3.new(-2.696, 2.464, 0.765),
		size = Vector3.new(5.629, 5.601, 1.53),
		texture = "Pena",
		open = true,
	},
	Corte = {
		center = Vector3.new(0.0, -0.06, -0.289),
		size = Vector3.new(2.0, 0.12, 1.423),
		texture = "Corte",
		open = true,
	},
	Domo = { center = Vector3.new(0.0, 0.5, 0.0), size = Vector3.new(2, 1, 2), texture = "Hex", open = true },
	Elo = { center = Vector3.new(0.0, 0.0, 0.0), size = Vector3.new(0.42, 0.14, 0.689) },
	Esfera = { center = Vector3.new(0.0, 0.0, 0.0), size = Vector3.new(2, 2, 2), texture = "Energia" },
	Espinho = { center = Vector3.new(0.0, 0.5, 0.0), size = Vector3.new(0.589, 1, 0.68) },
	Espiral = {
		center = Vector3.new(0.0, 0.0, -0.5),
		size = Vector3.new(2.12, 2.12, 1.022),
		texture = "Vento",
		open = true,
	},
	Flecha_Haste = { center = Vector3.new(0.0, 0.0, 0.0), size = Vector3.new(0.12, 0.104, 2.6) },
	Flecha_Penas = { center = Vector3.new(0.0, 0.068, 1.01), size = Vector3.new(0.468, 0.405, 0.58), open = true },
	Flecha_Ponta = { center = Vector3.new(0.0, 0.0, -1.555), size = Vector3.new(0.42, 0.42, 0.59) },
	Onda = { center = Vector3.new(0.0, -0.02, 0.0), size = Vector3.new(2, 0.04, 2), texture = "Onda", open = true },
	Parede = {
		center = Vector3.new(0.0, 0.5, 0.0),
		size = Vector3.new(2.36, 1, 2.36),
		texture = "Parede",
		open = true,
	},
	Pedra = { center = Vector3.new(0.013, 0.003, 0.007), size = Vector3.new(0.986, 0.936, 0.657) },
	Placa = { center = Vector3.new(0.0, 0.005, 0.0), size = Vector3.new(1.0, 0.01, 1.0), texture = "Runa", open = true },
	Sino = { center = Vector3.new(0.0, 0.0, 0.3), size = Vector3.new(2, 2, 0.6), texture = "Parede", open = true },
	Tornado = {
		center = Vector3.new(-0.037, 0.5, 0.052),
		size = Vector3.new(2.027, 1, 2.014),
		texture = "Vento",
		open = true,
	},
}

-- Malhas "anime" entalhadas por ruído (scripts/blender/vfx_anime.py -> ANIME_ASSET_ID): todas abertas, Neon e sem
-- textura (o jogo pinta cada camada; a escura vira SmoothPlastic preta no Vfx.luau). Nome no cache: "Anime_<nome>".
local ANIME_ASSET_ID = 87819124324262
local ANIME: { [string]: { center: Vector3, size: Vector3 } } = {
	Anel = { center = Vector3.new(-0.0, -0.015, 0.0), size = Vector3.new(1.997, 0.208, 1.997) },
	Aura1 = { center = Vector3.new(0.001, 0.422, -0.0), size = Vector3.new(1.981, 0.794, 1.984) },
	Aura2 = { center = Vector3.new(-0.01, 0.369, 0.003), size = Vector3.new(1.96, 0.687, 1.986) },
	Aura3 = { center = Vector3.new(0.001, 0.438, 0.0), size = Vector3.new(1.977, 0.824, 1.982) },
	Aura4 = { center = Vector3.new(-0.011, 0.379, -0.006), size = Vector3.new(1.956, 0.715, 1.974) },
	Casca1 = { center = Vector3.new(0.002, -0.008, -0.003), size = Vector3.new(1.972, 1.972, 1.971) },
	Casca2 = { center = Vector3.new(0.007, 0.004, 0.003), size = Vector3.new(2.122, 2.111, 2.137) },
	Coluna = { center = Vector3.new(-0.003, 0.429, 0.001), size = Vector3.new(1.993, 0.838, 1.998) },
	CorteFora = { center = Vector3.new(-0.005, -0.047, -0.43), size = Vector3.new(1.963, 0.093, 1.213) },
	CorteMeio = { center = Vector3.new(0.059, -0.051, -0.466), size = Vector3.new(1.894, 0.097, 1.076) },
	CorteNucleo = { center = Vector3.new(0.061, -0.036, -0.448), size = Vector3.new(1.862, 0.07, 1.089) },
	Onda = { center = Vector3.new(-0.001, 0.02, 0.009), size = Vector3.new(1.963, 0.04, 1.975) },
	-- punho gigante da Rajada (14/12): 3 tons de face (claro, meio, escuro) e a casca de fora; origem no meio do punho
	PunhoCasca = { center = Vector3.new(0.001, 0.062, 1.276), size = Vector3.new(1.335, 1.058, 3.63) },
	PunhoClaro = { center = Vector3.new(-0.002, 0.123, 1.277), size = Vector3.new(1.263, 0.876, 3.535) },
	PunhoEscuro = { center = Vector3.new(-0.002, 0.07, 1.285), size = Vector3.new(1.263, 0.981, 3.519) },
	PunhoMeio = { center = Vector3.new(-0.009, 0.087, 1.257), size = Vector3.new(1.248, 0.923, 3.495) },
	Raio1 = { center = Vector3.new(-0.053, 0.024, -0.501), size = Vector3.new(0.223, 0.133, 1.006) },
	Raio2 = { center = Vector3.new(-0.008, 0.022, -0.5), size = Vector3.new(0.103, 0.098, 1.006) },
	Raio3 = { center = Vector3.new(-0.019, 0.0, -0.5), size = Vector3.new(0.22, 0.125, 1.005) },
	Raio4 = { center = Vector3.new(0.035, -0.012, -0.5), size = Vector3.new(0.232, 0.22, 1.008) },
	Raio1Brilho = { center = Vector3.new(-0.05, 0.02, -0.503), size = Vector3.new(0.236, 0.144, 1.013) },
	Raio2Brilho = { center = Vector3.new(-0.008, 0.019, -0.5), size = Vector3.new(0.122, 0.112, 1.013) },
	Raio3Brilho = { center = Vector3.new(-0.019, 0.0, -0.501), size = Vector3.new(0.222, 0.145, 1.011) },
	Raio4Brilho = { center = Vector3.new(0.034, -0.012, -0.5), size = Vector3.new(0.238, 0.224, 1.017) },
	Remoinho = { center = Vector3.new(-0.007, 0.02, 0.048), size = Vector3.new(1.966, 0.04, 1.846) },
	Tornado1 = { center = Vector3.new(-0.002, 0.499, 0.003), size = Vector3.new(2.473, 0.989, 2.48) },
	Tornado2 = { center = Vector3.new(-0.04, 0.504, 0.016), size = Vector3.new(2.642, 0.99, 2.704) },
	TornadoEscuro = { center = Vector3.new(0.076, 0.5, 0.024), size = Vector3.new(2.39, 0.998, 2.561) },
}

local source = InsertService:LoadAsset(ASSET_ID)
local found: { [string]: MeshPart } = {}
for _, d in source:GetDescendants() do
	if d:IsA("MeshPart") then
		found[d.Name] = d
	end
end

local function surface(key: string): SurfaceAppearance
	local sa = Instance.new("SurfaceAppearance")
	sa.Name = key
	sa.AlphaMode = Enum.AlphaMode.Transparency
	sa.ColorMap = TEX[key]
	sa.EmissiveMaskContent = Content.fromUri(TEX[key])
	sa.EmissiveStrength = GLOW
	sa.EmissiveTint = Color3.new(1, 1, 1)
	sa.Color = Color3.new(1, 1, 1)
	return sa
end

local folder = Instance.new("Folder")
folder.Name = FOLDER
local textures = Instance.new("Folder")
textures.Name = "Texturas"
for key in TEX do
	surface(key).Parent = textures
end
textures.Parent = folder
local missing: { string } = {}
local report: { string } = {}
for name, spec in MESHES do
	local mesh = found["Vfx_" .. name]
	if not mesh then
		table.insert(missing, name)
		continue
	end
	local part = mesh:Clone()
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Color = Color3.new(1, 1, 1)
	part.TextureID = ""
	local key = spec.texture
	if key then
		part.Material = Enum.Material.SmoothPlastic
		surface(key).Parent = part
		part:SetAttribute("Textura", key)
	else
		part.Material = Enum.Material.Neon
	end
	part.DoubleSided = spec.open == true
	part.CFrame = CFrame.new(spec.center) * CFrame.Angles(0, math.pi, 0)
	part:SetAttribute("Centro", spec.center)
	part.Parent = folder
	local diff = (part.Size - spec.size).Magnitude
	if diff > 0.05 then
		table.insert(report, `{name}: Size {part.Size} (esperado {spec.size})`)
	end
end
source:Destroy()
local anime = InsertService:LoadAsset(ANIME_ASSET_ID)
local animeFound: { [string]: MeshPart } = {}
for _, d in anime:GetDescendants() do
	if d:IsA("MeshPart") then
		animeFound[d.Name] = d
	end
end
for name, spec in ANIME do
	local mesh = animeFound["Anime_" .. name]
	if not mesh then
		table.insert(missing, "Anime_" .. name)
		continue
	end
	local part = mesh:Clone()
	part.Name = "Anime_" .. name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Color = Color3.new(1, 1, 1)
	part.TextureID = ""
	part.Material = Enum.Material.Neon
	part.DoubleSided = true
	part.CFrame = CFrame.new(spec.center) * CFrame.Angles(0, math.pi, 0)
	part:SetAttribute("Centro", spec.center)
	part.Parent = folder
	local diff = (part.Size - spec.size).Magnitude
	if diff > 0.05 then
		table.insert(report, `Anime_{name}: Size {part.Size} (esperado {spec.size})`)
	end
end
anime:Destroy()
if #missing > 0 then
	folder:Destroy()
	return "NÃO GRAVOU: faltam " .. table.concat(missing, ", ")
end

local parent = ReplicatedStorage:FindFirstChild(PARENT)
if not parent then
	parent = Instance.new("Folder")
	parent.Name = PARENT
	parent.Parent = ReplicatedStorage
end
local old = (parent :: Instance):FindFirstChild(FOLDER)
if old then
	old:Destroy()
end
folder.Parent = parent
return `{FOLDER}: {#folder:GetChildren() - 1} malhas e {#textures:GetChildren()} texturas em ReplicatedStorage.{PARENT}.{FOLDER}`
	.. (if #report > 0 then "; tamanhos diferentes: " .. table.concat(report, "; ") else "")
