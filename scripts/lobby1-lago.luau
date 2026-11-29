--!strict
-- Monta o LAGO ESPELHADO (Lobby 1, nordeste; BRIEFING-LOBBY1, fase 6) em Workspace/Lobby1/Roleplay/Lago Espelhado,
-- trocando o blockout. NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau), DEPOIS do Terrain do lago
-- (scripts/lobby1-terreno.luau com ONLY_LAKE = true: contorno orgânico, prainha, ilhotas e a boca da cascata).
-- Refaz a pasta inteira (os rótulos dos lugares são guardados e voltam em âncoras invisíveis) e tira do revestimento
-- as plantas e pedras que ficaram dentro d'água ou na frente da queda.
--
-- Decisões do designer de 29/11 ("cachoeira bem realista e o lago também; ficam no lobby, têm de ser bonitos"):
-- - Cascata do Abismo: a água sai da boca no paredão e cai no poço fundo. Lâmina de Beams em camadas (fios largos e
--   lentos atrás, fios finos e rápidos na frente, bordas rasgadas), com a textura própria CascataFaixas rolando e
--   arqueando para fora na borda; espuma e gotas na borda; no pé, névoa, borrifos, espuma boiando e anéis na água;
--   um filete fino ao lado. Texturas do scripts/lobby1-lago-texturas.py (Decals na conta do Filipe).
-- - Água com brilho vindo do fundo: drusas de cristal ciano submersas e luzes debaixo d'água (a cor, transparência,
--   reflexo e ondas da água ficam no client/LightingPresets: o cliente troca por lugar).
-- - Beira: pedras e um tronco para sentar (os do Acampamento), plantas que brilham (BrotoLume, CogumeloLume) e
--   vaga-lumes sobre a água. Poço de Calor só visual (lava, crosta, bolhas, vapor), sem dano.
-- Peças: scripts/blender/lago.py -> asset ASSET_ID -> cache ServerStorage.Lobby1Modelos.Lago.

local CollectionService: CollectionService = game:GetService("CollectionService")
local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 92269587520613 -- LagoLobby1
local TEX_FAIXAS = "rbxassetid://129487516723438" -- CascataFaixas (decal 104989874904039)
local TEX_ESPUMA = "rbxassetid://97587870815814" -- CascataEspuma (decal 82532374639428)
local TEX_GOTA = "rbxassetid://112821217854243" -- CascataGota (decal 74170586838442)
local TEX_ANEL = "rbxassetid://9833214445" -- anel de respingo do pacote BONES (o mesmo da Cortina d'Água)
local TEX_FAISCA = "rbxasset://textures/particles/sparkles_main.dds"
local TEX_FUMACA = "rbxasset://textures/particles/smoke_main.dds"

-- iguais ao scripts/lobby1-terreno.luau
local LAKE_X, LAKE_Z, LAKE_RX, LAKE_RZ = 150, -185, 50, 52
local WATER_LEVEL = -0.5
local FALL_X, FALL_LIP, FALL_Z = 160, 24, -236
local BEACH_ANGLE = math.atan2(45, -50)
local ISLETS = { Vector3.new(134, 0, -170), Vector3.new(172, 0, -196) }

local POCO = Vector3.new(98, 0, -112) -- Poço de Calor (o lugar do blockout)
local WATER_TINT = Color3.fromRGB(215, 240, 245) -- a água que cai (clara, um pouco ciano)
local GLOW = Color3.fromRGB(80, 220, 230) -- a luz que vem do fundo do lago

-- centro da caixa de cada malha (LagoLobby1.json, coordenadas do glTF)
local CENTERS: { [string]: Vector3 } = {
	BrotoLume_Bulbo = Vector3.new(-0.155, 1.637, 0.191),
	BrotoLume_Haste = Vector3.new(-0.15, 1.032, 0.162),
	CogumeloLume_Chapeu = Vector3.new(-0.074, 0.932, 0.015),
	CogumeloLume_Pe = Vector3.new(-0.2, 0.497, -0.002),
	Drusa1_Clara = Vector3.new(0.018, 1.158, -0.323),
	Drusa1_Escura = Vector3.new(0.018, 1.172, -0.323),
	Drusa1_Media = Vector3.new(0.018, 1.158, -0.323),
	Drusa2_Clara = Vector3.new(-0.121, 1.747, 0.047),
	Drusa2_Escura = Vector3.new(-0.107, 1.744, 0.047),
	Drusa2_Media = Vector3.new(-0.112, 1.744, -0.176),
	Drusa3_Clara = Vector3.new(-0.115, 0.816, 0.005),
	Drusa3_Escura = Vector3.new(-0.115, 0.818, 0.005),
	Drusa3_Media = Vector3.new(-0.115, 0.816, 0.005),
	PocoDeCalor_Crosta = Vector3.new(1.357, 0.306, -0.692),
	PocoDeCalor_Lava = Vector3.new(-0.027, 0.283, 0.111),
	PocoDeCalor_Pedra = Vector3.new(-0.133, 0.802, -0.05),
}
-- papel -> material e cor. Neon de cor clara estoura em branco com o Bloom: tons médios (como nos cristais do lobby)
local ROLES: { [string]: { any } } = {
	Clara = { Enum.Material.Neon, Color3.fromRGB(60, 190, 200) },
	Media = { Enum.Material.Neon, Color3.fromRGB(28, 130, 150) },
	Escura = { Enum.Material.SmoothPlastic, Color3.fromRGB(20, 60, 75) },
	Haste = { Enum.Material.SmoothPlastic, Color3.fromRGB(50, 90, 75) },
	Bulbo = { Enum.Material.Neon, Color3.fromRGB(60, 200, 185) },
	Pe = { Enum.Material.SmoothPlastic, Color3.fromRGB(170, 180, 185) },
	Chapeu = { Enum.Material.Neon, Color3.fromRGB(50, 165, 200) },
	Pedra = { Enum.Material.Basalt, Color3.fromRGB(110, 100, 120) },
	-- lava: CrackedLava (crosta escura com brilho nas rachaduras). Neon liso parecia um disco de plástico laranja
	Lava = { Enum.Material.CrackedLava, Color3.fromRGB(255, 150, 70) },
	Crosta = { Enum.Material.Basalt, Color3.fromRGB(45, 34, 32) },
}

-- ------------------------------------------------------------------ formas do lago (iguais ao lobby1-terreno)

local function lakeShape(x: number, z: number): (number, number)
	local dx, dz = (x - LAKE_X) / LAKE_RX, (z - LAKE_Z) / LAKE_RZ
	local a = math.atan2(dz, dx)
	local ca, sa = math.cos(a), math.sin(a)
	local wobble = 1
		+ 0.32 * math.noise(ca * 1.4 + 3.1, sa * 1.4 - 1.7, 0.37)
		+ 0.14 * math.noise(ca * 3.3 - 2.2, sa * 3.3 + 4.4, 0.71)
	local fall = math.sqrt((x - FALL_X) ^ 2 + (z - FALL_Z) ^ 2)
	local e = math.sqrt(dx * dx + dz * dz) / wobble - 0.45 * math.exp(-(fall / 16) ^ 2)
	local diff = math.abs(((a - BEACH_ANGLE + math.pi) % (2 * math.pi)) - math.pi)
	return e, math.clamp(1 - diff / 0.5, 0, 1)
end

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true

-- chão (sem a água) em (x, z)
local function ground(x: number, z: number, from: number?): number
	local hit = workspace:Raycast(Vector3.new(x, from or 20, z), Vector3.new(0, -60, 0), terrainOnly)
	return if hit then hit.Position.Y else 0
end

-- ------------------------------------------------------------------ cache

local function buildCache(): Folder
	assert(ASSET_ID ~= 0, "preencha ASSET_ID")
	local source = InsertService:LoadAsset(ASSET_ID)
	local root = ServerStorage:FindFirstChild("Lobby1Modelos") :: Folder
	local old = root:FindFirstChild("Lago")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Lago"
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
			part.Name = role
			local look = ROLES[role]
			assert(look, "sem cor para " .. d.Name)
			part.Material = look[1]
			part.Color = look[2]
			part.Anchored = true
			part.CanCollide = role == "Pedra"
			part.CanQuery = role == "Pedra"
			part.CanTouch = false
			part.CastShadow = look[1] ~= Enum.Material.Neon and role ~= "Lava"
			part.CFrame = CFrame.new(CENTERS[d.Name]) * CFrame.Angles(0, math.pi, 0)
			part.Parent = model
		end
	end
	for _, child in folder:GetChildren() do
		local m = child :: Model
		local primary = m:FindFirstChildWhichIsA("MeshPart") :: MeshPart
		m.PrimaryPart = primary
		primary.PivotOffset = primary.CFrame:Inverse() -- pivô na origem do Blender (a base)
	end
	folder.Parent = root
	source:Destroy()
	return folder
end

local cache = buildCache()
local camp = ServerStorage.Lobby1Modelos:FindFirstChild("Acampamento") :: Folder -- pedra e tronco de sentar
local pack = ServerStorage:FindFirstChild("BonesStylizedPackAssets") :: Folder -- pedras do pacote do vídeo
local area = workspace.Lobby1.Roleplay["Lago Espelhado"]

-- ------------------------------------------------------------------ limpeza

-- rótulos dos lugares (BillboardGui "Rotulo": Lago Espelhado, Cascata do Abismo, Poço de Calor) saem antes de apagar
local labels: { [string]: Instance } = {}
for _, d in area:GetDescendants() do
	if d:IsA("BillboardGui") and d.Name == "Rotulo" then
		local text = d:FindFirstChildWhichIsA("TextLabel", true)
		labels[if text then text.Text else d:GetFullName()] = d
	end
end
for _, gui in labels do
	gui.Parent = nil
end
for _, child in area:GetChildren() do
	child:Destroy() -- o blockout e a montagem anterior
end

-- plantas e pedras do revestimento que ficaram na água, na prainha ou na frente da queda
local removed = 0
local function inTheWay(p: Vector3, radius: number): boolean
	local e, beach = lakeShape(p.X, p.Z)
	local nearFall = Vector2.new(p.X - FALL_X, p.Z + 240).Magnitude < 13 + radius and p.Y < FALL_LIP + 12
	return e < 1.08 or (beach > 0.3 and e < 1.3) or nearFall
end
for _, folderPath in { { "Terreno", "Plantas" }, { "Formacoes", "Pedras das Paredes" } } do
	local holder = workspace.Lobby1:FindFirstChild(folderPath[1])
	local f = holder and holder:FindFirstChild(folderPath[2])
	if f then
		for _, p in f:GetChildren() do
			if p:IsA("BasePart") and inTheWay(p.Position, math.max(p.Size.X, p.Size.Z) / 2) then
				p:Destroy()
				removed += 1
			end
		end
	end
end

-- ------------------------------------------------------------------ peças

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

-- Part invisível que segura efeitos (partículas, luzes, attachments)
local function holder(name: string, cframe: CFrame, size: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
	return p
end

local NS, NK = NumberSequence.new, NumberSequenceKeypoint.new
local function emitter(parent: Instance, name: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

local function light(parent: Instance, color: Color3, range: number, brightness: number, flicker: boolean?)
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

local function anchorLabel(text: string, position: Vector3)
	local gui = labels[text]
	if not gui then
		return
	end
	local anchor = holder("Rotulo", CFrame.new(position), Vector3.one, area)
	gui.Parent = anchor
end

-- ------------------------------------------------------------------ Cascata do Abismo

local cascade = folder("Cascata do Abismo")
-- frente do paredão logo abaixo da borda (a água arqueia daqui para fora)
local faceHit = workspace:Raycast(Vector3.new(FALL_X, FALL_LIP - 2, -200), Vector3.new(0, 0, -80), terrainOnly)
local faceZ = if faceHit then faceHit.Position.Z else -241
local lipY = FALL_LIP + 1.1 -- a lâmina d'água em cima da borda
local landZ = faceZ + 5 -- onde ela bate no lago
local lip = holder("Borda", CFrame.new(FALL_X, lipY, faceZ - 0.6), Vector3.new(12, 0.4, 1.6), cascade)

local rng = Random.new(2911)
-- uma faixa da lâmina: do alto da borda (arqueando para fora) até a água
local function strand(x: number, width0: number, width1: number, speed: number, transparency: number, layer: string)
	local a0 = Instance.new("Attachment")
	a0.Parent = lip -- o pai ANTES da posição (sem pai, WorldPosition vira posição local)
	-- começa dentro da boca e em alturas diferentes: com todas na mesma altura, o alto da queda era uma linha reta
	a0.WorldPosition = Vector3.new(x, lipY + rng:NextNumber(0, 0.9), faceZ - 2 - rng:NextNumber(0, 1.2))
	a0.Axis = Vector3.new(0, 0, 1) -- sai da boca para fora (+z)...
	local a1 = Instance.new("Attachment")
	a1.Parent = lip
	a1.WorldPosition = Vector3.new(x + rng:NextNumber(-0.8, 0.8), WATER_LEVEL - 0.3, landZ + rng:NextNumber(-1, 1))
	a1.Axis = Vector3.new(0, -1, 0) -- ...e chega caindo reto
	local beam = Instance.new("Beam")
	beam.Name = layer
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.CurveSize0 = 3.5 + rng:NextNumber(-0.5, 0.5)
	beam.CurveSize1 = 8
	beam.Segments = 14
	beam.Texture = TEX_FAIXAS
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = 7 + rng:NextNumber(-1, 1)
	beam.TextureSpeed = -speed -- negativo: a textura desce (a0 em cima)
	beam.Width0, beam.Width1 = width0, width1
	beam.Color = ColorSequence.new(WATER_TINT)
	beam.Transparency = NS({ NK(0, 0.9), NK(0.06, transparency), NK(0.85, transparency), NK(1, 0.7) })
	beam.LightEmission = 0.15
	beam.LightInfluence = 0.8
	beam.FaceCamera = true
	beam.ZOffset = if layer == "Fios" then 0.3 else 0
	beam.Parent = lip
end
for i = -2, 2 do -- lâmina de trás: larga e mais lenta
	strand(FALL_X + i * 2.4 + rng:NextNumber(-0.4, 0.4), 3.2, 4.4, rng:NextNumber(1.6, 2.0), 0.35, "Lamina")
end
for _ = 1, 5 do -- fios da frente: finos, rápidos e mais opacos
	strand(FALL_X + rng:NextNumber(-5, 5), rng:NextNumber(0.9, 1.6), rng:NextNumber(1.4, 2.2), 2.6, 0.18, "Fios")
end
for _, side in { -1, 1 } do -- bordas rasgadas
	strand(FALL_X + side * 6.4, 0.8, 1.6, 2.1, 0.45, "Borda")
end
-- espuma e gotas saindo da borda
emitter(lip, "Espuma", {
	Texture = TEX_ESPUMA,
	Color = ColorSequence.new(WATER_TINT),
	Size = NS({ NK(0, 2), NK(1, 4) }),
	Transparency = NS({ NK(0, 0.25), NK(1, 1) }),
	Lifetime = NumberRange.new(0.5, 0.8),
	Rate = 40,
	Speed = NumberRange.new(1.5, 2.5),
	EmissionDirection = Enum.NormalId.Back, -- +z: para fora da boca
	SpreadAngle = Vector2.new(25, 5),
	Acceleration = Vector3.new(0, -25, 0),
	Shape = Enum.ParticleEmitterShape.Box,
	Rotation = NumberRange.new(-180, 180),
	RotSpeed = NumberRange.new(-30, 30),
	LightEmission = 0.1,
	LightInfluence = 0.8,
})
emitter(lip, "Gotas", {
	Texture = TEX_GOTA,
	Color = ColorSequence.new(WATER_TINT),
	Orientation = Enum.ParticleOrientation.VelocityParallel,
	Size = NS({ NK(0, 0.35), NK(1, 0.55) }),
	Transparency = NS({ NK(0, 0.3), NK(1, 0.9) }),
	Lifetime = NumberRange.new(1.2, 1.5),
	Rate = 25,
	Speed = NumberRange.new(3, 6),
	EmissionDirection = Enum.NormalId.Back,
	SpreadAngle = Vector2.new(15, 15),
	Acceleration = Vector3.new(0, -35, 0),
	Shape = Enum.ParticleEmitterShape.Box,
	LightEmission = 0.2,
	LightInfluence = 0.7,
})

-- o pé da queda: névoa, borrifos, espuma boiando e anéis na água
local foot = holder("Pe", CFrame.new(FALL_X, WATER_LEVEL + 0.15, landZ), Vector3.new(12, 0.2, 7), cascade)
emitter(foot, "Nevoa", {
	Texture = TEX_ESPUMA,
	Color = ColorSequence.new(Color3.fromRGB(220, 240, 245)),
	Size = NS({ NK(0, 4), NK(1, 12) }),
	Transparency = NS({ NK(0, 0.6), NK(0.3, 0.55), NK(1, 1) }),
	Lifetime = NumberRange.new(3, 4.5),
	Rate = 14,
	Speed = NumberRange.new(3, 6),
	EmissionDirection = Enum.NormalId.Top,
	SpreadAngle = Vector2.new(50, 50),
	Acceleration = Vector3.new(0, 1, 2),
	Drag = 1,
	Shape = Enum.ParticleEmitterShape.Box,
	Rotation = NumberRange.new(-180, 180),
	RotSpeed = NumberRange.new(-15, 15),
	LightEmission = 0.1,
	LightInfluence = 0.7,
})
emitter(foot, "Borrifos", {
	Texture = TEX_GOTA,
	Color = ColorSequence.new(WATER_TINT),
	Orientation = Enum.ParticleOrientation.VelocityParallel,
	Size = NS({ NK(0, 0.3), NK(1, 0.45) }),
	Transparency = NS({ NK(0, 0.3), NK(1, 1) }),
	Lifetime = NumberRange.new(0.8, 1.2),
	Rate = 30,
	Speed = NumberRange.new(8, 14),
	EmissionDirection = Enum.NormalId.Top,
	SpreadAngle = Vector2.new(40, 40),
	Acceleration = Vector3.new(0, -30, 0),
	Shape = Enum.ParticleEmitterShape.Box,
	LightEmission = 0.2,
	LightInfluence = 0.7,
})
emitter(foot, "EspumaBoiando", { -- deitada na água (perpendicular à velocidade, que aponta para cima)
	Texture = TEX_ESPUMA,
	Color = ColorSequence.new(Color3.fromRGB(235, 248, 250)),
	Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
	Size = NS({ NK(0, 3), NK(1, 9) }),
	Transparency = NS({ NK(0, 0.45), NK(1, 1) }),
	Lifetime = NumberRange.new(3, 5),
	Rate = 8,
	Speed = NumberRange.new(0.01),
	EmissionDirection = Enum.NormalId.Top,
	Shape = Enum.ParticleEmitterShape.Box,
	Rotation = NumberRange.new(-180, 180),
	RotSpeed = NumberRange.new(-8, 8),
	LightInfluence = 0.7,
})
emitter(foot, "Aneis", {
	Texture = TEX_ANEL,
	Color = ColorSequence.new(WATER_TINT),
	Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
	Size = NS({ NK(0, 0), NK(1, 7) }),
	Transparency = NS({ NK(0, 0.3), NK(1, 1) }),
	Lifetime = NumberRange.new(1.5),
	Rate = 4,
	Speed = NumberRange.new(0.01),
	EmissionDirection = Enum.NormalId.Top,
	Shape = Enum.ParticleEmitterShape.Box,
	LightInfluence = 0.7,
})
light(holder("Luz", CFrame.new(FALL_X, 4, landZ), Vector3.one, cascade), Color3.fromRGB(170, 235, 240), 28, 1.2)

-- filete fino ao lado, saindo de uma fresta mais alta do paredão
local trickleX = FALL_X + 17
local trickleHit = workspace:Raycast(Vector3.new(trickleX, 30, -200), Vector3.new(0, 0, -80), terrainOnly)
local trickleZ = if trickleHit then trickleHit.Position.Z else -241
local trickle = holder("Filete", CFrame.new(trickleX, 30, trickleZ), Vector3.one, cascade)
for i, w in { 0.9, 0.55 } do
	local a0 = Instance.new("Attachment")
	a0.Parent = trickle
	a0.WorldPosition = Vector3.new(trickleX + (i - 1.5) * 0.4, 30, trickleZ - 0.2)
	a0.Axis = Vector3.new(0, 0, 1)
	local a1 = Instance.new("Attachment")
	a1.Parent = trickle
	a1.WorldPosition = Vector3.new(trickleX + (i - 1.5) * 0.8, WATER_LEVEL - 0.2, trickleZ + 2.6)
	a1.Axis = Vector3.new(0, -1, 0)
	local beam = Instance.new("Beam")
	beam.Name = "Fio"
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.CurveSize0, beam.CurveSize1 = 1.2, 6
	beam.Segments = 12
	beam.Texture = TEX_FAIXAS
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = 5
	beam.TextureSpeed = -2.4
	beam.Width0, beam.Width1 = w, w * 1.6
	beam.Color = ColorSequence.new(WATER_TINT)
	beam.Transparency = NS({ NK(0, 0.35), NK(0.9, 0.3), NK(1, 0.75) })
	beam.LightEmission = 0.15
	beam.LightInfluence = 0.8
	beam.FaceCamera = true
	beam.Parent = trickle
end
local trickleFoot =
	holder("PeDoFilete", CFrame.new(trickleX, WATER_LEVEL + 0.15, trickleZ + 2.6), Vector3.new(2, 0.2, 2), cascade)
emitter(trickleFoot, "Nevoa", {
	Texture = TEX_ESPUMA,
	Color = ColorSequence.new(Color3.fromRGB(220, 240, 245)),
	Size = NS({ NK(0, 1.5), NK(1, 4) }),
	Transparency = NS({ NK(0, 0.65), NK(1, 1) }),
	Lifetime = NumberRange.new(2, 3),
	Rate = 4,
	Speed = NumberRange.new(1, 2),
	EmissionDirection = Enum.NormalId.Top,
	SpreadAngle = Vector2.new(40, 40),
	Rotation = NumberRange.new(-180, 180),
	LightInfluence = 0.7,
})

-- pedras molhadas do pacote do vídeo no pé da queda, meio afundadas (mais escuras: molhadas)
local stones: { MeshPart } = {}
for _, child in pack:GetChildren() do
	if child:IsA("MeshPart") and string.match(child.Name, "^Stone_%d") then
		table.insert(stones, child)
	end
end
for i, spot in { { -9, -2, 6 }, { 9.5, -1, 7 }, { 7, 4, 4.5 }, { -6.5, 5, 4 } } do
	local source = stones[(i % #stones) + 1]
	local s = source:Clone()
	local k = spot[3] / math.max(s.Size.X, s.Size.Y, s.Size.Z)
	s.Size = s.Size * k
	s.CFrame = CFrame.new(FALL_X + spot[1], WATER_LEVEL + s.Size.Y * 0.15, faceZ + 2 + spot[2])
		* CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6.28), rng:NextNumber(-0.3, 0.3))
	s.Anchored = true
	local look = s:FindFirstChildOfClass("SurfaceAppearance")
	if look then
		look.Color = Color3.fromRGB(150, 145, 172)
	end
	s.Parent = cascade
end

-- ------------------------------------------------------------------ o lago: brilho do fundo, ondas e vaga-lumes

local lake = folder("Lago")
local glow = folder("Brilho do Fundo", lake)
local DRUSAS = {
	{ "Drusa2", 142, -196, 0.3 },
	{ "Drusa1", 163, -208, 1.9 },
	{ "Drusa3", 128, -180, 2.5 },
	{ "Drusa1", 176, -182, 4.1 },
	{ "Drusa3", 152, -168, 0.9 },
	{ "Drusa1", 138, -214, 3.3 },
	{ "Drusa2", 154, -226, 5.2 },
	{ "Drusa3", 186, -200, 1.4 },
}
for _, d in DRUSAS do
	local x, z = d[2] :: number, d[3] :: number
	put(cache, d[1] :: string, CFrame.new(x, ground(x, z, WATER_LEVEL), z) * CFrame.Angles(0, d[4] :: number, 0), glow)
end
for _, p in { Vector3.new(145, -6, -195), Vector3.new(165, -6, -212), Vector3.new(132, -4, -174) } do
	light(holder("LuzDoFundo", CFrame.new(p), Vector3.one, glow), GLOW, 34, 1.4)
end
-- ondulações na água (anéis que se abrem devagar) e vaga-lumes sobre ela
for _, b in { { 148, -196, 30, 24 }, { 160, -176, 24, 18 }, { 134, -178, 16, 18 } } do
	local box = holder("Ondas", CFrame.new(b[1], WATER_LEVEL + 0.1, b[2]), Vector3.new(b[3], 0.2, b[4]), lake)
	emitter(box, "Aneis", {
		Texture = TEX_ANEL,
		Color = ColorSequence.new(Color3.fromRGB(190, 240, 245)),
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Size = NS({ NK(0, 0), NK(1, 5) }),
		Transparency = NS({ NK(0, 0.6), NK(1, 1) }),
		Lifetime = NumberRange.new(3),
		Rate = 1.5,
		Speed = NumberRange.new(0.01),
		EmissionDirection = Enum.NormalId.Top,
		Shape = Enum.ParticleEmitterShape.Box,
		LightInfluence = 0.6,
	})
end
for _, b in { { 150, -190, 56, 52 }, { 118, -150, 30, 26 } } do
	local box = holder("VagaLumes", CFrame.new(b[1], 4, b[2]), Vector3.new(b[3], 6, b[4]), lake)
	emitter(box, "VagaLumes", {
		Texture = TEX_FAISCA,
		Color = ColorSequence.new(Color3.fromRGB(190, 255, 150)),
		Size = NS(0.22),
		Transparency = NS({ NK(0, 1), NK(0.2, 0.15), NK(0.45, 0.7), NK(0.7, 0.15), NK(1, 1) }),
		Lifetime = NumberRange.new(6, 10),
		Rate = 5,
		Speed = NumberRange.new(0.3, 0.8),
		SpreadAngle = Vector2.new(180, 180),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rotation = NumberRange.new(-180, 180),
		LightEmission = 1,
		LightInfluence = 0,
	})
end

-- ------------------------------------------------------------------ a beira: assentos e plantas que brilham

local shore = folder("Beira")
-- assentos na prainha, olhando para a cascata
local view = Vector3.new(FALL_X, 0, faceZ)
local function seatOn(model: Model, height: number, offsets: { number })
	local pivot = model:GetPivot()
	for _, dx in offsets do
		local s = Instance.new("Seat")
		s.Name = "Assento"
		s.Size = Vector3.new(2, 0.2, 2)
		s.CFrame = pivot * CFrame.new(dx, height, 0)
		s.Transparency = 1
		s.Anchored = true
		s.CanCollide = false
		s.Parent = model
	end
end
for _, s in { { "PedraAssento", 121, -153 }, { "PedraAssento", 128, -146 }, { "Tronco", 113, -160 } } do
	local x, z = s[2] :: number, s[3] :: number
	local pos = Vector3.new(x, ground(x, z), z)
	local model = put(camp, s[1] :: string, CFrame.lookAt(pos, Vector3.new(view.X, pos.Y, view.Z)), shore)
	if s[1] == "Tronco" then
		seatOn(model, 1.12, { -1.1, 1.1 })
	else
		seatOn(model, 1.15, { 0 })
	end
end
-- plantas que brilham em volta da água (fora da prainha), nas ilhotas e ao lado da queda
local plantsRng = Random.new(1129)
local glowing = { "BrotoLume", "CogumeloLume" }
local placedPlants = 0
for i = 0, 23 do
	local a = i / 24 * math.pi * 2 + plantsRng:NextNumber(-0.08, 0.08)
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	local x, z = LAKE_X, LAKE_Z
	for r = 10, 90, 1 do -- anda do centro para fora até sair da água
		x, z = LAKE_X + dir.X * r, LAKE_Z + dir.Z * r
		if lakeShape(x, z) > 1.1 then
			break
		end
	end
	local _, beach = lakeShape(x, z)
	local nearFall = Vector2.new(x - FALL_X, z - faceZ).Magnitude < 12
	if beach < 0.2 and not nearFall and z > faceZ + 2 and plantsRng:NextNumber() < 0.7 then
		local name = glowing[plantsRng:NextInteger(1, 2)]
		local scale = plantsRng:NextNumber(0.8, 1.5)
		put(
			cache,
			name,
			CFrame.new(x, ground(x, z), z) * CFrame.Angles(0, plantsRng:NextNumber(0, 6.28), 0),
			shore,
			scale
		)
		placedPlants += 1
	end
end
for _, islet in ISLETS do
	for k = 1, 2 do
		local a = plantsRng:NextNumber(0, 6.28)
		local x, z = islet.X + math.cos(a) * 1.2 * k, islet.Z + math.sin(a) * 1.2 * k
		put(cache, glowing[k], CFrame.new(x, ground(x, z), z) * CFrame.Angles(0, a, 0), shore, 0.9)
		placedPlants += 1
	end
end
for _, side in { -1, 1 } do -- dos dois lados da queda, em cima das pedras molhadas
	local x, z = FALL_X + side * 10.5, faceZ + 3
	put(cache, "CogumeloLume", CFrame.new(x, ground(x, z, 12), z) * CFrame.Angles(0, side, 0), shore, 1.2)
	placedPlants += 1
end

-- ------------------------------------------------------------------ Poço de Calor (só visual, sem dano)

local poco = folder("Poço de Calor")
local pocoY = ground(POCO.X, POCO.Z)
local pool = put(cache, "PocoDeCalor", CFrame.new(POCO.X, pocoY, POCO.Z), poco)
local lava = pool:FindFirstChild("Lava") :: BasePart
local surface = holder("Superficie", CFrame.new(POCO.X, pocoY + 0.4, POCO.Z), Vector3.new(6, 0.2, 6), poco)
emitter(surface, "Bolhas", {
	Texture = TEX_ESPUMA,
	Color = ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(255, 90, 20)),
	Size = NS({ NK(0, 0.2), NK(0.8, 0.9), NK(1, 1.2) }),
	Transparency = NS({ NK(0, 0.2), NK(0.8, 0.3), NK(1, 1) }),
	Lifetime = NumberRange.new(0.5, 0.8),
	Rate = 6,
	Speed = NumberRange.new(0.3, 0.6),
	EmissionDirection = Enum.NormalId.Top,
	Shape = Enum.ParticleEmitterShape.Box,
	LightEmission = 1,
	LightInfluence = 0,
})
emitter(surface, "Vapor", {
	Texture = TEX_FUMACA,
	Color = ColorSequence.new(Color3.fromRGB(200, 150, 130), Color3.fromRGB(120, 110, 120)),
	Size = NS({ NK(0, 2), NK(1, 7) }),
	Transparency = NS({ NK(0, 1), NK(0.2, 0.7), NK(1, 1) }),
	Lifetime = NumberRange.new(3, 5),
	Rate = 4,
	Speed = NumberRange.new(2, 3),
	EmissionDirection = Enum.NormalId.Top,
	SpreadAngle = Vector2.new(15, 15),
	Shape = Enum.ParticleEmitterShape.Box,
	Rotation = NumberRange.new(-180, 180),
	RotSpeed = NumberRange.new(-15, 15),
	LightInfluence = 0.5,
})
emitter(surface, "Fagulhas", {
	Texture = TEX_FAISCA,
	Color = ColorSequence.new(Color3.fromRGB(255, 150, 60)),
	Size = NS({ NK(0, 0.15), NK(1, 0) }),
	Transparency = NS(0, 1),
	Lifetime = NumberRange.new(1, 2),
	Rate = 3,
	Speed = NumberRange.new(3, 6),
	EmissionDirection = Enum.NormalId.Top,
	SpreadAngle = Vector2.new(20, 20),
	LightEmission = 1,
	LightInfluence = 0,
})
light(lava, Color3.fromRGB(255, 120, 50), 16, 1, true)

-- ------------------------------------------------------------------ rótulos

anchorLabel("Lago Espelhado", Vector3.new(140, 1, -150))
anchorLabel("Cascata do Abismo", Vector3.new(FALL_X, 12, faceZ + 4))
anchorLabel("Poço de Calor", Vector3.new(POCO.X, pocoY + 3, POCO.Z))

return `Lago: paredão em z {math.floor(faceZ * 10) / 10}; {removed} plantas/pedras tiradas; {placedPlants} plantas que brilham`
