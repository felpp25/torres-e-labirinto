--!strict
-- Efeitos e sons das habilidades do Guerreiro, do Mago e do Arqueiro (pedido do designer em 13/12), em TODOS os
-- clientes. Quatro fontes:
-- * marcadores das animações (scripts/animacoes-classes.py): "Corte" (lua crescente de aura no arco da lâmina),
--   "Carga", "Aura", "Invoca", "Disparo" (orbe) e "Solta" (flecha);
-- * Remote SkillFx (servidor): tudo o que tem posição (projéteis, feixe, correntes, áreas, espada colossal, flechas de
--   Ícaro). O campo `at` (relógio do servidor) acerta o tempo dos impactos pelo atraso da rede;
-- * Attributes do jogador: Aura/AuraUntil (Bastião = chama amarela translúcida; Veloz = chamas verde e azul em volta)
--   e Shield/ShieldMax/ShieldUntil (bolha da Proteção Mágica, que estoura quando o escudo acaba);
-- * Attribute StunUntil dos mobs (Correntes de Mana e Juízo do Dragão): estrelinhas de atordoado.
-- As peças de efeito (anéis, estrela, riscos, onda no chão, emissores) são as do AttackFxController.kit; as texturas
-- novas saem de scripts/classes-texturas.py. Sons: client/AttackSounds (Pro Sound Effects).
-- Peças grandes das ultimates (espada colossal, asas, arco espiritual): ReplicatedStorage.ClasseFxModelos quando
-- existir o modelo; senão, montadas aqui com peças simples (mesmo tamanho e mesma origem).

local ContentProvider: ContentProvider = game:GetService("ContentProvider")
local Debris: Debris = game:GetService("Debris")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local AttackAnimationController = require(script.Parent.AttackAnimationController)
local AttackFxController = require(script.Parent.AttackFxController)
local AttackSounds = require(script.Parent.Parent:WaitForChild("AttackSounds"))

local kit = AttackFxController.kit
type Palette = AttackFxController.Palette

local IMAGES = {
	Lua = "rbxassetid://138531057074945", -- corte em lua crescente (simétrica)
	Runa = "rbxassetid://137658482106772", -- círculo mágico
	Pena = "rbxassetid://87871542892257",
	Chama = "rbxassetid://115427814400646", -- língua de fogo (auras)
}

-- Paleta da ART BIBLE (a mesma do Lutador) e os tons próprios de cada classe.
local COLORS = {
	Azul = Color3.fromHex("42A9F5"),
	Rosa = Color3.fromHex("FF6FAE"),
	Amarelo = Color3.fromHex("FFD54A"),
	Branco = Color3.fromHex("FFFFFF"),
	Lilas = Color3.fromHex("B79AFF"),
	Menta = Color3.fromHex("5CF2B0"),
	Vermelho = Color3.fromHex("FF2E3B"),
	Brasa = Color3.fromHex("FF7A2E"),
	Ouro = Color3.fromHex("FFC23A"),
	Mana = Color3.fromHex("9B6BFF"),
	Ciano = Color3.fromHex("5BE6FF"),
	Verde = Color3.fromHex("4DFF8F"),
	Indigo = Color3.fromHex("6A5BFF"),
}
local WHITE = COLORS.Branco
local VISUAL_NAME = "EquipamentoVisual" -- peça no corpo (GearVisualService)
local GRIP = Vector3.new(0.04, -0.25, -0.12) -- meio da mão fechada a partir do pulso (scripts/animacoes-classes.py)

-- Golpes de espada: cores do corte (dominante, destaque) e se o golpe deixa rastro na lâmina.
local SWORD_MOVES: { [string]: Palette } = {
	Espada1 = { main = COLORS.Azul, accent = COLORS.Rosa },
	Espada2 = { main = COLORS.Rosa, accent = COLORS.Azul },
	Espada3 = { main = COLORS.Amarelo, accent = COLORS.Azul },
	TempestadeDeLaminas = { main = COLORS.Azul, accent = COLORS.Rosa }, -- cada corte troca (TEMPEST_CYCLE)
	BastiaoDourado = { main = COLORS.Ouro, accent = COLORS.Amarelo },
	InvestidaRubra = { main = COLORS.Vermelho, accent = COLORS.Brasa },
	JuizoDoDragao = { main = COLORS.Ouro, accent = COLORS.Rosa },
}
local TEMPEST_CYCLE: { Color3 } = { COLORS.Azul, COLORS.Rosa, COLORS.Amarelo, COLORS.Menta, COLORS.Lilas }
-- Todos os golpes das três classes (o resto do Animator é do Lutador ou do Roblox).
local CLASS_MOVES: { [string]: boolean } = {
	Espada1 = true,
	Espada2 = true,
	Espada3 = true,
	TempestadeDeLaminas = true,
	BastiaoDourado = true,
	InvestidaRubra = true,
	JuizoDoDragao = true,
	Orbe1 = true,
	Orbe2 = true,
	Orbe3 = true,
	FeixeDeMana = true,
	CorrentesDeMana = true,
	ProtecaoMagica = true,
	ExplosaoEterea = true,
	Tiro1 = true,
	Tiro2 = true,
	Tiro3 = true,
	FlechaPerfurante = true,
	ChuvaDeFlechas = true,
	FlechaVeloz = true,
	FlechaDeIcaro = true,
}
local SWING_SOUNDS: { [string]: string } = {
	Espada1 = "Swing",
	Espada2 = "Swing",
	Espada3 = "SwingPesado",
	InvestidaRubra = "Avanco",
}

-- Lua crescente de cada forma de corte: giro do plano em volta da frente (0 = deitado) e o sentido da varredura
-- (+1 = para a direita do personagem no plano girado). Formas do scripts/animacoes-classes.py.
type CutShape = { roll: number, dir: number, height: number }
local CUT_SHAPES: { [string]: CutShape } = {
	h = { roll = 0, dir = -1, height = 0.4 }, -- da direita para a esquerda
	d = { roll = -math.rad(38), dir = 1, height = 0.6 }, -- de cima à esquerda para baixo à direita
	r = { roll = -math.rad(38), dir = -1, height = 0.6 }, -- de baixo à direita para cima à esquerda
	v = { roll = math.rad(90), dir = -1, height = 0.9 }, -- de cima para baixo
}

local localPlayer = Players.LocalPlayer
local rng = Random.new()
local wired: { [AnimationTrack]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local tempestStep: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local ClassFxController = {}

-- ===== Utilitários =====

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

-- Quanto do efeito já passou quando ele chegou (atraso da rede), em segundos.
local function lagOf(payload: Remotes.SkillFxPayload): number
	local at = payload.at
	if not at then
		return 0
	end
	return math.clamp(serverNow() - at, 0, 0.6)
end

local function partOf(model: Model, name: string): BasePart?
	local part = model:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

local function numberAttr(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- Peça solta, ancorada e sem colisão, que some sozinha.
local function piece(
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	life: number,
	shape: Enum.PartType?,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material or Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.Parent = kit.folder()
	Debris:AddItem(part, life)
	return part
end

-- Luz que pisca no ponto e some.
local function flash(position: Vector3, color: Color3, range: number, brightness: number, life: number)
	local attachment = kit.attachmentAt(CFrame.new(position), life + 0.05)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = attachment
	kit.animate(life, function(alpha: number)
		light.Brightness = brightness * (1 - alpha) ^ 2
	end)
end

-- Peças que seguem uma peça do corpo (ou um mob) por um tempo; o CFrame é refeito a cada quadro.
type Follower = { part: BasePart, target: BasePart, offset: CFrame, untilTime: number }
local followers: { Follower } = {}

local function follow(part: BasePart, target: BasePart, offset: CFrame, life: number)
	table.insert(followers, { part = part, target = target, offset = offset, untilTime = os.clock() + life })
	part.CFrame = target.CFrame * offset
end

local function updateFollowers()
	local t = os.clock()
	for i = #followers, 1, -1 do
		local item = followers[i]
		if t > item.untilTime or not item.part.Parent or not item.target.Parent then
			table.remove(followers, i)
		else
			item.part.CFrame = item.target.CFrame * item.offset
		end
	end
end

-- Mão (e ponta da arma) do personagem. A arma é a peça "Empunhada" do GearVisualService; com os Attachments "Ponta" e
-- "Base" (scripts/equipamentos-modelos.luau), o efeito sai deles; sem a arma, de um ponto à frente da mão fechada.
local function weaponOf(character: Model): Model?
	for _, child in character:GetChildren() do
		if child.Name == VISUAL_NAME and child:IsA("Model") and child:GetAttribute("Categoria") == "Empunhada" then
			return child
		end
	end
	return nil
end

local function handOf(character: Model, side: string): BasePart?
	return partOf(character, if side == "E" then "LeftHand" else "RightHand")
end

-- Ponto da mão fechada (onde o cabo passa), em coordenadas do mundo.
local function gripOf(hand: BasePart): Vector3
	local wrist =
		hand:FindFirstChild(if hand.Name == "LeftHand" then "LeftWristRigAttachment" else "RightWristRigAttachment")
	local wristPosition = if wrist and wrist:IsA("Attachment") then wrist.Position else Vector3.new(0, 0.12, 0)
	return hand.CFrame:PointToWorldSpace(wristPosition + GRIP)
end

-- Ponta da arma (ou `reach` studs à frente da mão, para onde a arma aponta: o -Z da mão).
local function weaponTip(character: Model, side: string, reach: number): Vector3?
	local weapon = weaponOf(character)
	if weapon then
		local tip = weapon:FindFirstChild("Ponta", true)
		if tip and tip:IsA("Attachment") then
			return tip.WorldPosition
		end
	end
	local hand = handOf(character, side)
	if not hand then
		return nil
	end
	return gripOf(hand) + hand.CFrame.LookVector * reach
end

-- ===== Placas com imagem que brilha =====
-- SurfaceGui sem luz numa placa invisível. Medido em 13/12: na face de cima, a direita da imagem fica no -Z da peça e o
-- alto da imagem no -X. Duas placas costas com costas (a de trás girada meia volta no X: a imagem aparece certa dos
-- dois lados; só a varredura troca de sentido).

-- Numa base com frente = -Z, normal = +Y e direita = +X: o alto da imagem aponta para a frente e a direita para +X.
local PLATE_ROT = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, 1), Vector3.new(0, 1, 0), Vector3.new(-1, 0, 0))
local FLIP = CFrame.Angles(math.pi, 0, 0)
-- Varredura (UIGradient): metade opaca, metade transparente; o Offset anda de -0,6 a 0,6 (ou o contrário).
local REVEAL_TO_RIGHT = kit.seq({ { 0, 0 }, { 0.42, 0 }, { 0.58, 1 }, { 1, 1 } })
local REVEAL_TO_LEFT = kit.seq({ { 0, 1 }, { 0.42, 1 }, { 0.58, 0 }, { 1, 0 } })

type Plate = { parts: { Part }, labels: { ImageLabel }, gradients: { UIGradient }, dirs: { number } }

local function plate(
	cframe: CFrame,
	width: number,
	height: number,
	image: string,
	color: Color3,
	brightness: number,
	life: number,
	sweep: number?
): Plate
	local result: Plate = { parts = {}, labels = {}, gradients = {}, dirs = {} }
	for side = 1, 2 do
		local part = Instance.new("Part")
		part.Name = "Placa"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(height, 0.05, width)
		part.CFrame = if side == 1 then cframe else cframe * FLIP
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Top
		gui.LightInfluence = 0
		gui.Brightness = brightness
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(512, math.max(512 * height / width, 8))
		gui.Parent = part
		local label = Instance.new("ImageLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Image = image
		label.ImageColor3 = color
		label.Parent = gui
		if sweep then
			local dir = if side == 1 then sweep else -sweep
			local gradient = Instance.new("UIGradient")
			gradient.Transparency = if dir > 0 then REVEAL_TO_RIGHT else REVEAL_TO_LEFT
			gradient.Offset = Vector2.new(-0.6 * dir, 0)
			gradient.Parent = label
			table.insert(result.gradients, gradient)
			table.insert(result.dirs, dir)
		end
		part.Parent = kit.folder()
		Debris:AddItem(part, life)
		table.insert(result.parts, part)
		table.insert(result.labels, label)
	end
	return result
end

local function placePlate(item: Plate, cframe: CFrame, width: number, height: number)
	for index, part in item.parts do
		part.Size = Vector3.new(height, 0.05, width)
		part.CFrame = if index == 1 then cframe else cframe * FLIP
	end
end

local function fadePlate(item: Plate, transparency: number)
	for _, label in item.labels do
		label.ImageTransparency = transparency
	end
end

local function revealPlate(item: Plate, amount: number)
	for index, gradient in item.gradients do
		gradient.Offset = Vector2.new(item.dirs[index] * (-0.6 + 1.2 * amount), 0)
	end
end

-- Placa deitada no chão (círculo mágico): o alto da imagem gira com `spin`.
local function groundCFrame(position: Vector3, spin: number): CFrame
	return CFrame.new(position) * CFrame.Angles(0, spin, 0)
end

-- Círculo mágico no chão que aparece, gira e some. Devolve a placa (para quem quiser mexer mais).
local function runeCircle(
	position: Vector3,
	radius: number,
	color: Color3,
	life: number,
	spinSpeed: number,
	brightness: number?
): Plate
	local base = position + Vector3.new(0, 0.12, 0)
	local start = rng:NextNumber(0, math.pi * 2)
	local circle = plate(groundCFrame(base, start), radius * 2, radius * 2, IMAGES.Runa, color, brightness or 1.6, life)
	kit.animate(life, function(alpha: number)
		local t = alpha * life
		local grow = math.min(t / 0.2, 1)
		local size = radius * 2 * (0.6 + 0.4 * grow)
		placePlate(circle, groundCFrame(base, start + spinSpeed * t), size, size)
		local fadeIn = 1 - grow
		local fadeOut = math.clamp((alpha - 0.8) / 0.2, 0, 1)
		fadePlate(circle, math.max(fadeIn * 0.8, fadeOut))
	end)
	return circle
end

-- ===== Corte em lua crescente =====

-- Lua crescente no plano do corte, centrada no peito do personagem: aparece varrendo no sentido do golpe, cresce um
-- pouco e some. `colors`: a 1ª é o fio (forte); as outras, a aura por fora (maiores e mais transparentes).
local function crescent(root: BasePart, shape: CutShape, radius: number, colors: { Color3 }, life: number)
	local frame = root.CFrame.Rotation * CFrame.Angles(0, 0, shape.roll)
	local forward = root.CFrame.LookVector
	local pivot = root.Position + Vector3.new(0, shape.height, 0)
	for layer, color in colors do
		local outer = radius * (1 + (layer - 1) * 0.16)
		local unit = outer / 0.9825 -- raio de fora da lua = 0,9825 da largura/2 (scripts/classes-texturas.py)
		local delay = (layer - 1) * 0.035
		-- brilho baixo de propósito: acima de ~2 o Bloom estoura a cor em branco (a lua some como cor)
		local base = if layer == 1 then 0 else 0.28
		local item = plate(
			CFrame.new(pivot + forward * (0.5225 * unit)) * frame * PLATE_ROT,
			2 * unit,
			unit,
			IMAGES.Lua,
			color,
			if layer == 1 then 1.6 else 1.25,
			life + 0.1,
			shape.dir
		)
		fadePlate(item, base)
		kit.animate(life, function(alpha: number)
			local t = alpha * life
			local fade = math.clamp((t - 0.1) / math.max(life - 0.1, 0.01), 0, 1)
			local grow = 1 + 0.2 * fade
			local u = unit * grow
			local center = pivot + forward * (0.5225 * u + 0.9 * fade)
			placePlate(item, CFrame.new(center) * frame * PLATE_ROT, 2 * u, u)
			revealPlate(item, math.clamp((t - delay) / 0.07, 0, 1))
			fadePlate(item, base + (1 - base) * fade ^ 1.2)
		end)
	end
end

-- ===== Rastro na lâmina =====

type BladeTrail = { trail: Trail }
local bladeTrails: { [Model]: BladeTrail } = setmetatable({}, { __mode = "k" }) :: any

local function bladeTrailOf(character: Model): Trail?
	local cached = bladeTrails[character]
	if cached and cached.trail.Parent then
		return cached.trail
	end
	local hand = handOf(character, "D")
	if not hand then
		return nil
	end
	-- pontos da lâmina no espaço da mão (a arma é soldada na mão: a posição relativa não muda)
	local baseWorld: Vector3
	local tipWorld: Vector3
	local weapon = weaponOf(character)
	local tipAttachment = if weapon then weapon:FindFirstChild("Ponta", true) else nil
	local baseAttachment = if weapon then weapon:FindFirstChild("Base", true) else nil
	if tipAttachment and tipAttachment:IsA("Attachment") and baseAttachment and baseAttachment:IsA("Attachment") then
		baseWorld = baseAttachment.WorldPosition
		tipWorld = tipAttachment.WorldPosition
	else
		local grip = gripOf(hand)
		baseWorld = grip + hand.CFrame.LookVector * 0.8
		tipWorld = grip + hand.CFrame.LookVector * 3.6
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "RastroLaminaA"
	a0.Position = hand.CFrame:PointToObjectSpace(baseWorld)
	a0.Parent = hand
	local a1 = Instance.new("Attachment")
	a1.Name = "RastroLaminaB"
	a1.Position = hand.CFrame:PointToObjectSpace(tipWorld)
	a1.Parent = hand
	local trail = Instance.new("Trail")
	trail.Name = "RastroDaLamina"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.17
	trail.MinLength = 0.05
	trail.FaceCamera = false
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Transparency = kit.seq({ { 0, 0.1 }, { 0.6, 0.55 }, { 1, 1 } })
	trail.WidthScale = kit.seq({ { 0, 1 }, { 1, 0.6 } })
	trail.Enabled = false
	trail.Parent = hand
	bladeTrails[character] = { trail = trail }
	return trail
end

-- ===== Raio (Investida Rubra) =====

-- Raio em zigue-zague de `a` até `b`: peças Neon finas, que piscam e somem.
local function bolt(a: Vector3, b: Vector3, color: Color3, width: number, jitter: number, life: number)
	local delta = b - a
	local length = delta.Magnitude
	if length < 0.2 then
		return
	end
	local dir = delta.Unit
	local side = dir:Cross(Vector3.yAxis)
	if side.Magnitude < 0.1 then
		side = dir:Cross(Vector3.xAxis)
	end
	side = side.Unit
	local up = side:Cross(dir).Unit
	local count = math.max(math.floor(length / 1.5), 2)
	local points: { Vector3 } = { a }
	for i = 1, count - 1 do
		local offset = side * rng:NextNumber(-jitter, jitter) + up * rng:NextNumber(-jitter, jitter) * 0.7
		table.insert(points, a + delta * (i / count) + offset)
	end
	table.insert(points, b)
	local segments: { Part } = {}
	for i = 1, #points - 1 do
		local p0, p1 = points[i], points[i + 1]
		local segment = piece(
			Vector3.new(width, width, (p1 - p0).Magnitude + width),
			CFrame.lookAt((p0 + p1) / 2, p1),
			color,
			0,
			life + 0.05
		)
		table.insert(segments, segment)
	end
	kit.animate(life, function(alpha: number)
		local flicker = if rng:NextNumber() < 0.22 then 0.55 else 0
		for _, segment in segments do
			segment.Transparency = math.min(alpha ^ 1.4 + flicker, 1)
		end
	end)
end

-- ===== Emissores prontos =====

local function sparks(parent: Instance, color: Color3, size: number, speed: number): ParticleEmitter
	return kit.emitter(parent, {
		texture = kit.images.Faisca,
		size = kit.seq({ { 0, size }, { 1, 0 } }),
		transparency = kit.seq({ { 0, 0 }, { 1, 0.4 } }),
		life = NumberRange.new(0.35, 0.7),
		speed = NumberRange.new(speed * 0.5, speed),
		color = kit.fade(color),
		spread = Vector2.new(180, 180),
		drag = 3,
		spin = NumberRange.new(-200, 200),
		light = 0.8,
	})
end

local function flameEmitter(
	parent: Instance,
	color: Color3,
	rate: number,
	size: number,
	transparency: number
): ParticleEmitter
	local e = kit.emitter(parent, {
		texture = IMAGES.Chama,
		orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
		size = kit.seq({ { 0, size * 0.45 }, { 0.35, size }, { 1, size * 0.25 } }),
		transparency = kit.seq({
			{ 0, 1 },
			{ 0.15, transparency },
			{ 0.7, math.min(transparency + 0.15, 1) },
			{ 1, 1 },
		}),
		life = NumberRange.new(0.45, 0.75),
		speed = NumberRange.new(1.5, 3.5),
		-- pouco branco e LightEmission < 1: muitas chamas somadas estouravam em branco (a aura tem de ser translúcida)
		color = ColorSequence.new(color:Lerp(WHITE, 0.12), color),
		spread = Vector2.new(12, 12),
		rotation = NumberRange.new(-12, 12),
		acceleration = Vector3.new(0, 7, 0),
		light = 0.65,
		lightInfluence = 0,
	})
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = rate
	e.Enabled = true
	return e
end

-- ===== Estrelinhas de atordoado nos mobs =====

local stunned: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function markStun(model: Model)
	local untilTime = numberAttr(model, Keys.StunUntilAttr)
	local remaining = untilTime - serverNow()
	if remaining <= 0.05 or (stunned[model] or 0) >= untilTime then
		return
	end
	stunned[model] = untilTime
	local primary = model.PrimaryPart
	if not primary then
		return
	end
	local _, size = model:GetBoundingBox()
	local ring = Instance.new("Part")
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Transparency = 1
	ring.Size = Vector3.new(2.6, 0.2, 2.6)
	ring.Parent = kit.folder()
	Debris:AddItem(ring, remaining + 0.6)
	follow(ring, primary, CFrame.new(0, size.Y / 2 + 0.6, 0), remaining)
	local e = kit.emitter(ring, {
		texture = kit.images.Faisca,
		size = kit.seq({ { 0, 0 }, { 0.2, 0.55 }, { 0.8, 0.55 }, { 1, 0 } }),
		transparency = kit.seq({ { 0, 0 }, { 1, 0.2 } }),
		life = NumberRange.new(0.5, 0.7),
		speed = NumberRange.new(0),
		color = ColorSequence.new(COLORS.Amarelo),
		spin = NumberRange.new(-180, 180),
		light = 0.7,
	})
	e.Shape = Enum.ParticleEmitterShape.Cylinder
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	e.Rate = 14
	e.Enabled = true
	task.delay(remaining, function()
		e.Enabled = false
	end)
end

-- Mobs perto de um ponto (modelos com o Attribute MobId).
local function mobsNear(position: Vector3, radius: number): { Model }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { kit.folder() }
	local found: { [Model]: boolean } = {}
	local result: { Model } = {}
	for _, part in workspace:GetPartBoundsInRadius(position, radius, params) do
		local model = part:FindFirstAncestorWhichIsA("Model")
		while model and model:GetAttribute("MobId") == nil do
			model = model:FindFirstAncestorWhichIsA("Model")
		end
		if model and not found[model] then
			found[model] = true
			table.insert(result, model)
		end
	end
	return result
end

local function stunCheck(position: Vector3, radius: number, delay: number)
	task.delay(delay, function()
		for _, model in mobsNear(position, radius) do
			markStun(model)
		end
	end)
end

-- ===== Projéteis =====

-- Move `move(position, direction)` de `origin` até `target` na velocidade dada (descontando o atraso) e chama `hit`.
local function fly(
	origin: Vector3,
	target: Vector3,
	speed: number,
	lag: number,
	move: (position: Vector3, direction: Vector3) -> (),
	hit: (position: Vector3, direction: Vector3) -> ()
)
	local delta = target - origin
	local distance = delta.Magnitude
	local direction = if distance > 1e-3 then delta.Unit else Vector3.zAxis
	local travel = distance / math.max(speed, 1)
	local start = math.clamp(lag / math.max(travel, 1e-3), 0, 0.9)
	local remaining = math.max(travel * (1 - start), 0.02)
	local done = false
	kit.animate(remaining, function(alpha: number)
		local a = start + (1 - start) * alpha
		move(origin + delta * a, direction)
		if alpha >= 1 and not done then
			done = true
			hit(target, direction)
		end
	end)
end

local function addTrail(part: BasePart, half: number, colors: ColorSequence, life: number, width: number?): Trail
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, half, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -half, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = life
	trail.MinLength = 0.05
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Color = colors
	trail.Transparency = kit.seq({ { 0, 0.1 }, { 1, 1 } })
	trail.WidthScale = kit.seq({ { 0, width or 1 }, { 1, 0.1 } })
	trail.Parent = part
	return trail
end

-- Desliga um rastro e apaga ele e os Attachments depois que o resto do rastro some.
local function dropTrail(trail: Trail, after: number)
	trail.Enabled = false
	for _, attachment in { trail.Attachment0, trail.Attachment1 } do
		if attachment then
			Debris:AddItem(attachment, after)
		end
	end
	Debris:AddItem(trail, after)
end

-- Flecha simples (haste, ponta brilhando, penas). O -Z aponta para onde ela vai.
local function arrowModel(scale: number, head: Color3, glow: Color3, life: number): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "Flecha"
	local function part(
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		transparency: number
	): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = material
		p.Color = color
		p.Transparency = transparency
		p.Size = size * scale
		p.CFrame = offset
		p.Parent = model
		return p
	end
	local shaft = part(Vector3.new(0.12, 0.12, 2.6), CFrame.new(), Color3.fromRGB(122, 84, 52), Enum.Material.Wood, 0)
	shaft.Name = "Haste"
	local tip = part(
		Vector3.new(0.34, 0.34, 0.34),
		CFrame.new(0, 0, -1.4 * scale) * CFrame.Angles(0, 0, math.rad(45)) * CFrame.Angles(math.rad(45), 0, 0),
		head,
		Enum.Material.Neon,
		0
	)
	tip.Name = "Ponta"
	for _, angle in { 0, 90 } do
		local fletch = part(
			Vector3.new(0.04, 0.32, 0.6),
			CFrame.new(0, 0, 1.05 * scale) * CFrame.Angles(0, 0, math.rad(angle)),
			glow,
			Enum.Material.Neon,
			0.15
		)
		fletch.Name = "Pena"
	end
	local core = part(Vector3.new(0.3, 0.3, 2.4), CFrame.new(), glow, Enum.Material.Neon, 0.7)
	core.Name = "Brilho"
	model.PrimaryPart = shaft
	model.Parent = kit.folder()
	Debris:AddItem(model, life)
	return model, tip
end

-- ===== Guerreiro =====

local function onCut(character: Model, track: AnimationTrack, move: string, value: string, isLocal: boolean)
	local root = partOf(character, "HumanoidRootPart")
	if not root then
		return
	end
	local shapeText, strength = string.match(value, "^(%a):(%a+)$")
	if not shapeText or not strength then
		return
	end
	local palette = SWORD_MOVES[move] or SWORD_MOVES.Espada1
	local main, accent = palette.main, palette.accent
	if move == "TempestadeDeLaminas" then
		local step = (tempestStep[character] or 0) + 1
		tempestStep[character] = step
		main = TEMPEST_CYCLE[(step - 1) % #TEMPEST_CYCLE + 1]
		accent = TEMPEST_CYCLE[step % #TEMPEST_CYCLE + 1]
	end
	local heavy = strength == "final"
	local radius = if move == "JuizoDoDragao" then 8.5 elseif heavy then 6.6 elseif strength == "rubro" then 6 else 5.3
	local life = if heavy then 0.36 else 0.27
	local colors = { main, accent, WHITE }
	if not heavy then
		-- a Tempestade ganha uma 3ª camada de aura (mais larga) em cada corte
		colors = if move == "TempestadeDeLaminas" then { main, accent, main } else { main, accent }
	end
	if shapeText == "x" then
		crescent(root, CUT_SHAPES.d, radius, colors, life)
		crescent(root, { roll = math.rad(38), dir = -1, height = 0.6 }, radius, { accent, main, WHITE }, life)
	else
		local shape = CUT_SHAPES[shapeText]
		if not shape then
			return
		end
		crescent(root, shape, radius, colors, life)
	end
	local forward = root.CFrame.LookVector
	local hitPoint = root.Position + forward * (radius * 0.8) + Vector3.new(0, 0.3, 0)
	AttackSounds.play("EspadaCorte", hitPoint, rng:NextNumber(0.95, 1.08))
	kit.streaks(kit.towards(hitPoint, forward), accent, if heavy then 14 else 6, 30)
	if strength == "rubro" then
		AttackSounds.play("Raio", hitPoint, rng:NextNumber(1, 1.15))
	end
	if heavy then
		AttackSounds.play("EspadaFinal", hitPoint)
		AttackSounds.play("HitPesado", hitPoint, 0.9)
		kit.star(hitPoint, main, 6)
		kit.groundWave(kit.floorBelow(character, root), { main = main, accent = accent }, radius * 1.8, 16)
		flash(hitPoint, main, 16, 4, 0.3)
		if isLocal then
			kit.screenLines()
			kit.fovKick()
			kit.hitstop(track)
		end
	end
end

local function onSwordCharge(character: Model, value: string)
	local tip = weaponTip(character, "D", 3)
	local root = partOf(character, "HumanoidRootPart")
	if not tip or not root then
		return
	end
	if value == "D" then
		AttackSounds.play("Carga", tip)
		kit.star(tip, COLORS.Amarelo, 2.5)
	elseif value == "bastiao" then
		AttackSounds.play("Brilho", tip)
		local attachment = kit.attachmentAt(kit.towards(tip, Vector3.yAxis), 1.2)
		sparks(attachment, COLORS.Ouro, 0.7, 10):Emit(14)
		flash(tip, COLORS.Ouro, 12, 3, 0.5)
	elseif value == "rubro" then
		local attachment = kit.attachmentAt(CFrame.new(tip), 1)
		sparks(attachment, COLORS.Vermelho, 0.6, 14):Emit(12)
		bolt(tip, tip + Vector3.new(rng:NextNumber(-2, 2), 2.5, rng:NextNumber(-2, 2)), COLORS.Vermelho, 0.12, 0.5, 0.2)
	end
end

-- Bastião: a espada finca no chão (aura que sobe do chão; a chama em volta do corpo vem do Attribute Aura).
local function onBastionPlant(character: Model)
	local root = partOf(character, "HumanoidRootPart")
	if not root then
		return
	end
	local floor = kit.floorBelow(character, root)
	AttackSounds.play("Bastiao", floor)
	kit.groundWave(floor, { main = COLORS.Ouro, accent = COLORS.Amarelo }, 14, 14)
	kit.rings(
		kit.towards(floor + Vector3.new(0, 0.5, 0), Vector3.yAxis),
		{ COLORS.Ouro, COLORS.Amarelo },
		3,
		10,
		2,
		0.45
	)
	runeCircle(floor, 5.5, COLORS.Ouro, 1.2, 1.5, 1.4)
	flash(root.Position, COLORS.Ouro, 18, 4, 0.6)
end

-- Juízo do Dragão: a espada sobe e chama a colossal (raio de luz para o céu).
local function onInvoke(character: Model)
	local tip = weaponTip(character, "D", 3.5)
	if not tip then
		return
	end
	AttackSounds.play("Invoca", tip)
	local beam = piece(Vector3.new(0.5, 60, 0.5), CFrame.new(tip + Vector3.new(0, 30, 0)), COLORS.Ouro, 0.2, 0.7)
	kit.animate(0.6, function(alpha: number)
		beam.Transparency = 0.2 + 0.8 * alpha
		beam.Size = Vector3.new(0.5 + 1.5 * alpha, 60, 0.5 + 1.5 * alpha)
	end)
	kit.star(tip, COLORS.Ouro, 4)
end

-- Espada colossal: modelo do ReplicatedStorage.ClasseFxModelos.EspadaColossal (origem na ponta, lâmina para +Y) ou
-- montada aqui com peças simples (mesmo tamanho: 34 studs).
local function colossalSword(): Model
	local folder = ReplicatedStorage:FindFirstChild("ClasseFxModelos")
	local template = if folder then folder:FindFirstChild("EspadaColossal") else nil
	if template and template:IsA("Model") then
		local copy = template:Clone()
		for _, item in copy:GetDescendants() do
			if item:IsA("BasePart") then
				item.Anchored = true
				item.CanCollide = false
				item.CanQuery = false
				item.CanTouch = false
			end
		end
		return copy
	end
	local model = Instance.new("Model")
	model.Name = "EspadaColossal"
	local function part(size: Vector3, offset: CFrame, color: Color3, transparency: number, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Transparency = transparency
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = offset
		p.Parent = model
		return p
	end
	-- ponta em losango, lâmina com aura, sulco dourado, guarda com asas, cabo e pomo
	local tip =
		part(Vector3.new(0.7, 3.2, 3.2), CFrame.new(0, 2.3, 0) * CFrame.Angles(math.rad(45), 0, 0), COLORS.Azul, 0.25)
	tip.Name = "PontaDaLamina"
	part(Vector3.new(0.7, 20, 4.4), CFrame.new(0, 14, 0), COLORS.Azul, 0.3).Name = "Lamina"
	part(Vector3.new(1.2, 21, 5.6), CFrame.new(0, 14, 0), COLORS.Rosa, 0.7).Name = "Aura"
	part(Vector3.new(0.9, 18, 0.7), CFrame.new(0, 14.5, 0), COLORS.Amarelo, 0.15).Name = "Sulco"
	part(Vector3.new(1.6, 1.4, 12), CFrame.new(0, 24.6, 0), COLORS.Ouro, 0.1).Name = "Guarda"
	for _, side in { -1, 1 } do
		part(
			Vector3.new(0.8, 1.2, 5.5),
			CFrame.new(0, 26.2, side * 6.2) * CFrame.Angles(math.rad(side * 35), 0, 0),
			COLORS.Lilas,
			0.2
		).Name =
			"Asa"
	end
	part(Vector3.new(2, 2, 2), CFrame.new(0, 24.6, 0), COLORS.Vermelho, 0, Enum.PartType.Ball).Name = "Gema"
	part(Vector3.new(1.3, 6, 1.3), CFrame.new(0, 28.4, 0), COLORS.Mana, 0.2).Name = "Cabo"
	part(Vector3.new(2.4, 2.4, 2.4), CFrame.new(0, 32.4, 0), COLORS.Ouro, 0.1, Enum.PartType.Ball).Name = "Pomo"
	model.WorldPivot = CFrame.new() -- origem na ponta, lâmina para +Y
	return model
end

local function onDragonVerdict(payload: Remotes.SkillFxPayload, lag: number)
	local target = payload.target
	if not target then
		return
	end
	local delay = math.max((payload.value or 0.9) - lag, 0.15)
	local radius = payload.radius or 13
	local sinkDepth = 6 -- quanto da lâmina entra no chão
	local planted = CFrame.new(target - Vector3.new(0, sinkDepth, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	local sky = planted + Vector3.new(0, 70, 0)
	local sword = colossalSword()
	local parts: { BasePart } = {}
	local baseTransparency: { [BasePart]: number } = {}
	for _, item in sword:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(parts, item)
			baseTransparency[item] = item.Transparency
		end
	end
	sword:PivotTo(sky)
	sword.Parent = kit.folder()
	local stay = 1.6
	local fadeTime = 0.6
	Debris:AddItem(sword, delay + stay + fadeTime + 0.2)
	-- aviso no chão: círculo rúnico dourado do tamanho da área
	runeCircle(target, radius, COLORS.Ouro, delay + 0.5, 0.8, 1.8)
	AttackSounds.play("Avanco", target + Vector3.new(0, 20, 0), 0.7)
	local appear = math.min(0.3, delay * 0.4)
	local impacted = false
	local function setFade(amount: number)
		for _, item in parts do
			item.Transparency = baseTransparency[item] + (1 - baseTransparency[item]) * amount
		end
	end
	setFade(1)
	local total = delay + stay + fadeTime
	kit.animate(total, function(alpha: number)
		local t = alpha * total
		if t < delay then
			-- aparece no céu e cai acelerando
			setFade(1 - math.clamp(t / appear, 0, 1))
			local fall = math.clamp((t - appear) / math.max(delay - appear, 0.05), 0, 1)
			sword:PivotTo(sky:Lerp(planted, fall ^ 2.3))
		elseif t < delay + stay then
			sword:PivotTo(planted)
			setFade(0)
		else
			local out = math.clamp((t - delay - stay) / fadeTime, 0, 1)
			sword:PivotTo(planted - Vector3.new(0, 3 * out, 0))
			setFade(out)
		end
		if t >= delay and not impacted then
			impacted = true
			AttackSounds.play("ImpactoMetal", target)
			AttackSounds.play("ImpactoMagico", target)
			AttackSounds.play("Estrondo", target)
			local palette: Palette = { main = COLORS.Ouro, accent = COLORS.Rosa }
			kit.groundWave(target, palette, radius * 2.2, 30)
			kit.groundWave(target, { main = COLORS.Azul, accent = COLORS.Menta }, radius * 1.4, 0)
			kit.rings(
				kit.towards(target + Vector3.new(0, 1, 0), Vector3.yAxis),
				{ COLORS.Ouro, COLORS.Rosa, COLORS.Azul, COLORS.Menta },
				4,
				radius * 2,
				1.5,
				0.5
			)
			kit.star(target + Vector3.new(0, 3, 0), COLORS.Ouro, 14)
			kit.streaks(kit.towards(target + Vector3.new(0, 1, 0), Vector3.yAxis), COLORS.Amarelo, 26, 60)
			flash(target + Vector3.new(0, 4, 0), COLORS.Ouro, 40, 6, 0.8)
			local burst = kit.attachmentAt(kit.towards(target + Vector3.new(0, 2, 0), Vector3.yAxis), 1.5)
			sparks(burst, COLORS.Rosa, 1.1, 30):Emit(24)
			sparks(burst, COLORS.Azul, 1.1, 30):Emit(24)
			stunCheck(target, radius, 0.25)
			local camera = workspace.CurrentCamera
			if camera and (camera.CFrame.Position - target).Magnitude < 60 then
				kit.fovKick()
				if payload.caster == localPlayer then
					kit.screenLines()
				end
			end
		end
	end)
end

local function onCrimsonRush(payload: Remotes.SkillFxPayload, _lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	AttackSounds.play("Raio", origin)
	AttackSounds.play("Avanco", origin, 1.15)
	local low = Vector3.new(0, -0.6, 0)
	bolt(origin + low, target + low, COLORS.Vermelho, 0.22, 0.9, 0.45)
	bolt(origin, target, COLORS.Brasa, 0.14, 1.1, 0.4)
	bolt(origin + Vector3.new(0, 0.6, 0), target + Vector3.new(0, 0.6, 0), WHITE, 0.07, 0.6, 0.3)
	for _, point in { origin, target } do
		local attachment = kit.attachmentAt(CFrame.new(point), 1)
		sparks(attachment, COLORS.Vermelho, 0.7, 18):Emit(14)
	end
	flash(origin, COLORS.Vermelho, 14, 3, 0.35)
	-- rastro vermelho no corpo durante o avanço
	local caster = payload.caster
	local character = caster.Character
	local root = if character then partOf(character, "HumanoidRootPart") else nil
	if root then
		local trail = addTrail(root, 1.6, ColorSequence.new(COLORS.Vermelho, COLORS.Brasa), 0.3, 1)
		task.delay((payload.duration or 0.2) + 0.15, function()
			dropTrail(trail, 0.4)
		end)
	end
end

-- ===== Mago =====

local function onOrb(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	local final = payload.index == 3
	local size = if final then 1.7 else 1.05
	local colors = if final then { COLORS.Rosa, COLORS.Mana } else { COLORS.Mana, COLORS.Ciano }
	AttackSounds.play("Orbe", origin, if final then 0.85 else rng:NextNumber(0.98, 1.1))
	local orb = piece(Vector3.one * size, CFrame.new(origin), colors[1], 0.15, 5, Enum.PartType.Ball)
	local core = piece(Vector3.one * size * 0.55, CFrame.new(origin), WHITE, 0, 5, Enum.PartType.Ball)
	addTrail(orb, size * 0.4, ColorSequence.new(colors[1], colors[2]), 0.22)
	local glitter = sparks(orb, colors[2], 0.35, 2)
	glitter.Rate = 30
	glitter.Enabled = true
	local light = Instance.new("PointLight")
	light.Color = colors[1]
	light.Range = 8
	light.Brightness = 2
	light.Parent = orb
	fly(origin, target, payload.value or 110, lag, function(position: Vector3)
		orb.CFrame = CFrame.new(position)
		core.CFrame = CFrame.new(position)
	end, function(position: Vector3, direction: Vector3)
		orb:Destroy()
		core:Destroy()
		AttackSounds.play("OrbeAcerta", position, rng:NextNumber(0.95, 1.1))
		kit.star(position, colors[2], if final then 5 else 3)
		kit.rings(kit.towards(position, -direction), colors, if final then 3 else 2, if final then 7 else 4, 6, 0.25)
		if final then
			kit.rings(kit.towards(position, Vector3.yAxis), colors, 2, 9, 2, 0.35)
			flash(position, colors[1], 14, 3, 0.3)
		end
	end)
end

local function onManaBeam(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	local duration = math.max((payload.duration or 1.5) - lag, 0.2)
	local life = duration + 0.25
	local direction = (target - origin).Unit
	AttackSounds.play("Feixe", origin)
	local a0 = kit.attachmentAt(CFrame.new(origin), life)
	local a1 = kit.attachmentAt(CFrame.new(target), life)
	local function beam(width: number, color: ColorSequence, transparency: number): Beam
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.Width0 = width
		b.Width1 = width
		b.Color = color
		b.Transparency = NumberSequence.new(transparency)
		b.LightEmission = 1
		b.LightInfluence = 0
		b.FaceCamera = true
		b.Segments = 1
		b.Parent = a0
		return b
	end
	local outer = beam(3.4, ColorSequence.new(COLORS.Mana, COLORS.Ciano), 0.45)
	local core = beam(1.1, ColorSequence.new(WHITE, COLORS.Ciano), 0.05)
	-- círculo mágico na frente das mãos, de frente para o feixe, e outro menor no fim
	local front = CFrame.lookAt(origin, origin + direction) * CFrame.Angles(-math.pi / 2, 0, 0)
	local circle = plate(front, 4.4, 4.4, IMAGES.Runa, COLORS.Mana, 1.8, life)
	local back = CFrame.lookAt(target, target + direction) * CFrame.Angles(-math.pi / 2, 0, 0)
	local endCircle = plate(back, 3, 3, IMAGES.Runa, COLORS.Ciano, 1.6, life)
	local impact = kit.attachmentAt(kit.towards(target, -direction), life)
	local spray = sparks(impact, COLORS.Ciano, 0.6, 16)
	spray.Rate = 40
	spray.Enabled = true
	local pulses = 0
	kit.animate(life, function(alpha: number)
		local t = alpha * life
		local on = math.clamp(t / 0.08, 0, 1)
		local off = math.clamp((t - duration) / 0.2, 0, 1)
		local wave = 1 + 0.18 * math.sin(t * 30)
		outer.Width0 = 3.4 * on * wave * (1 - off)
		outer.Width1 = outer.Width0
		core.Width0 = 1.1 * on * (1 - off)
		core.Width1 = core.Width0
		placePlate(circle, front * CFrame.Angles(0, t * 4, 0), 4.4, 4.4)
		placePlate(endCircle, back * CFrame.Angles(0, -t * 5, 0), 3, 3)
		fadePlate(circle, off)
		fadePlate(endCircle, off)
		if t >= duration then
			spray.Enabled = false
		end
		local due = math.floor(t / 0.25)
		if due > pulses and t < duration then
			pulses = due
			kit.rings(kit.towards(target, -direction), { COLORS.Mana, COLORS.Ciano }, 1, 4.5, 5, 0.22)
			kit.star(target, COLORS.Ciano, 2.2)
		end
	end)
end

local function chainLinks(from: Vector3, to: Vector3, life: number, grow: number): { Part }
	local delta = to - from
	local length = delta.Magnitude
	local links: { Part } = {}
	if length < 0.5 then
		return links
	end
	local count = math.floor(length / 0.62)
	local look = CFrame.lookAt(from, to)
	for i = 0, count do
		local link = piece(
			Vector3.new(0.18, 0.42, 0.7),
			look * CFrame.new(0, 0, -i * 0.62) * CFrame.Angles(0, 0, if i % 2 == 0 then 0 else math.pi / 2),
			if i % 2 == 0 then COLORS.Mana else COLORS.Lilas,
			1,
			life
		)
		table.insert(links, link)
	end
	-- os elos aparecem do começo para o fim (a corrente "voa"), seguram e somem
	kit.animate(life, function(alpha: number)
		local t = alpha * life
		local shown = math.clamp(t / grow, 0, 1) * #links
		local out = math.clamp((t - (life - 0.25)) / 0.25, 0, 1)
		for index, link in links do
			link.Transparency = if index <= shown then 0.1 + 0.9 * out else 1
		end
	end)
	return links
end

local function shackles(model: Model, duration: number)
	local primary = model.PrimaryPart
	if not primary then
		return
	end
	local _, size = model:GetBoundingBox()
	local radius = math.max(size.X, size.Z) * 0.6 + 0.4
	for index, height in { -0.15, 0.2 } do
		local ring = Instance.new("Part")
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Transparency = 1
		ring.Size = Vector3.new(radius * 2, 0.2, radius * 2)
		ring.Parent = kit.folder()
		Debris:AddItem(ring, duration + 0.3)
		local spin = if index == 1 then 3 else -4
		local offset = CFrame.new(0, size.Y * height, 0)
		follow(ring, primary, offset, duration)
		local e = kit.emitter(ring, {
			texture = kit.images.Anel,
			orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			size = NumberSequence.new(radius * 2),
			transparency = kit.seq({ { 0, 0.15 }, { 1, 0.35 } }),
			life = NumberRange.new(0.12),
			speed = NumberRange.new(0.01),
			color = ColorSequence.new(if index == 1 then COLORS.Mana else COLORS.Ciano),
			light = 0.8,
			locked = true,
		})
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = 12
		e.Enabled = true
		e.RotSpeed = NumberRange.new(spin * 40)
		task.delay(duration, function()
			e.Enabled = false
		end)
	end
	local floor = primary.Position - Vector3.new(0, size.Y / 2 - 0.1, 0)
	runeCircle(floor, radius + 1.2, COLORS.Mana, duration, 1.2, 1.4)
end

local function onManaChains(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin then
		return
	end
	AttackSounds.play("Correntes", origin)
	local caster = payload.caster.Character
	local from = (if caster then weaponTip(caster, "D", 1.2) else nil) or origin
	local duration = math.max((payload.duration or 2) - lag, 0.3)
	local targets: { Model } = payload.targets or {}
	if #targets == 0 then
		if target then
			chainLinks(from, target, 0.55, 0.12)
		end
		return
	end
	for _, model in targets do
		local primary = model.PrimaryPart
		if primary then
			chainLinks(from, primary.Position, 0.7, 0.12)
			shackles(model, duration)
			stunned[model] = math.max(stunned[model] or 0, serverNow() + duration) -- as algemas já mostram o atordoado
			task.delay(0.12, function()
				if primary.Parent then
					kit.star(primary.Position, COLORS.Lilas, 3)
				end
			end)
		end
	end
	task.delay(0.12, function()
		AttackSounds.play("Correntes", target or origin, 1.2)
	end)
end

local function onArcaneWard(payload: Remotes.SkillFxPayload, _lag: number)
	local origin = payload.origin
	if not origin then
		return
	end
	local radius = payload.radius or 16
	local caster = payload.caster.Character
	local root = if caster then partOf(caster, "HumanoidRootPart") else nil
	local floor = if caster and root then kit.floorBelow(caster, root) else origin - Vector3.new(0, 3, 0)
	AttackSounds.play("Protecao", origin)
	local circle = runeCircle(floor, radius, COLORS.Mana, 1.1, 1, 1.4)
	kit.animate(0.35, function(alpha: number)
		local size = radius * 2 * (0.15 + 0.85 * alpha)
		placePlate(circle, groundCFrame(floor + Vector3.new(0, 0.12, 0), alpha), size, size)
	end)
	kit.rings(
		kit.towards(floor + Vector3.new(0, 0.5, 0), Vector3.yAxis),
		{ COLORS.Mana, COLORS.Ciano },
		3,
		radius * 2,
		1,
		0.5
	)
	flash(origin, COLORS.Ciano, 20, 3, 0.5)
	local targets: { Model } = payload.targets or {}
	for _, model in targets do
		local primary = model.PrimaryPart
		if primary then
			kit.rings(kit.towards(primary.Position, Vector3.yAxis), { COLORS.Ciano, COLORS.Mana }, 2, 7, 1, 0.4)
		end
	end
end

local function onEtherealBlast(payload: Remotes.SkillFxPayload, lag: number)
	local target = payload.target
	if not target then
		return
	end
	local delay = math.max((payload.value or 1) - lag, 0.15)
	local radius = payload.radius or 15
	runeCircle(target, radius, COLORS.Mana, delay + 0.4, 0.9, 1.8)
	runeCircle(target, radius * 0.55, COLORS.Ciano, delay + 0.4, -1.6, 1.8)
	-- brilhos subindo da área enquanto ela carrega
	local area = kit.shapePart(
		CFrame.new(target + Vector3.new(0, 0.3, 0)),
		Vector3.new(radius * 1.6, 0.3, radius * 1.6),
		delay + 1
	)
	local motes = sparks(area, COLORS.Lilas, 0.6, 6)
	motes.Shape = Enum.ParticleEmitterShape.Cylinder
	motes.EmissionDirection = Enum.NormalId.Top
	motes.SpreadAngle = Vector2.new(10, 10)
	motes.Acceleration = Vector3.new(0, 8, 0)
	motes.Rate = 40
	motes.Enabled = true
	task.delay(delay, function()
		motes.Enabled = false
		AttackSounds.play("EtereoImpacto", target)
		AttackSounds.play("Estrondo", target)
		local center = target + Vector3.new(0, 1, 0)
		-- esfera de energia que cresce até a área e some
		local sphere =
			piece(Vector3.one, CFrame.new(center), COLORS.Mana, 0.2, 1.2, Enum.PartType.Ball, Enum.Material.ForceField)
		local glow = piece(Vector3.one, CFrame.new(center), WHITE, 0, 1.2, Enum.PartType.Ball)
		local pillar = piece(
			Vector3.new(40, 6, 6),
			CFrame.new(target + Vector3.new(0, 20, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			COLORS.Ciano,
			0.2,
			1.2,
			Enum.PartType.Cylinder
		)
		kit.animate(0.9, function(alpha: number)
			local grow = 1 - (1 - math.min(alpha / 0.45, 1)) ^ 3
			sphere.Size = Vector3.one * (radius * 2 * grow + 1)
			sphere.Transparency = 0.2 + 0.8 * alpha
			glow.Size = Vector3.one * (radius * 0.9 * grow + 1)
			glow.Transparency = math.min(alpha * 1.6, 1)
			pillar.Size = Vector3.new(40, 6 * (1 - alpha) + 0.5, 6 * (1 - alpha) + 0.5)
			pillar.Transparency = 0.2 + 0.8 * alpha
		end)
		kit.rings(
			kit.towards(center, Vector3.yAxis),
			{ COLORS.Mana, COLORS.Ciano, COLORS.Rosa },
			4,
			radius * 2.2,
			1.2,
			0.55
		)
		kit.groundWave(target, { main = COLORS.Mana, accent = COLORS.Ciano }, radius * 2.2, 24)
		kit.star(center + Vector3.new(0, 2, 0), COLORS.Ciano, 12)
		kit.streaks(kit.towards(center, Vector3.yAxis), COLORS.Lilas, 24, 70)
		flash(center, COLORS.Mana, 40, 6, 0.8)
		local camera = workspace.CurrentCamera
		if camera and (camera.CFrame.Position - target).Magnitude < 60 then
			kit.fovKick()
			if payload.caster == localPlayer then
				kit.screenLines()
			end
		end
	end)
end

local function onMageMarker(character: Model, name: string, value: string)
	local tip = weaponTip(character, "D", 1.6)
	if not tip then
		return
	end
	if name == "Disparo" then
		if value == "etereo" then
			local beam = piece(
				Vector3.new(60, 0.8, 0.8),
				CFrame.new(tip + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.pi / 2),
				COLORS.Mana,
				0.15,
				0.6,
				Enum.PartType.Cylinder
			)
			kit.animate(0.5, function(alpha: number)
				beam.Transparency = 0.15 + 0.85 * alpha
			end)
			kit.star(tip, COLORS.Ciano, 5)
		else
			kit.star(tip, if value == "final" then COLORS.Rosa else COLORS.Ciano, if value == "final" then 3 else 1.8)
		end
	elseif name == "Carga" then
		if value == "etereo" then
			AttackSounds.play("EtereoCarga", tip)
			local ball = kit.shapePart(CFrame.new(tip), Vector3.one * 5, 1)
			local gather = sparks(ball, COLORS.Lilas, 0.5, 6)
			gather.Shape = Enum.ParticleEmitterShape.Sphere
			gather.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
			gather.Speed = NumberRange.new(6, 9)
			gather.Lifetime = NumberRange.new(0.35, 0.5)
			gather:Emit(30)
		elseif value == "puxa" then
			kit.star(tip, COLORS.Lilas, 2)
		end
	elseif name == "Aura" and value == "protecao" then
		kit.star(tip, COLORS.Ciano, 3)
	end
end

-- ===== Arqueiro =====

local function isSwift(player: Player): boolean
	return player:GetAttribute(Keys.PlayerAttr.Aura) == "Veloz"
		and numberAttr(player, Keys.PlayerAttr.AuraUntil) > serverNow()
end

local function onArrow(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	local final = payload.index == 3
	local swift = isSwift(payload.caster)
	local head = if swift then COLORS.Verde elseif final then COLORS.Amarelo else COLORS.Menta
	local glow = if swift then COLORS.Azul else COLORS.Menta
	AttackSounds.play("Flecha", origin, rng:NextNumber(0.95, 1.1))
	local model, tip = arrowModel(if final then 1.3 else 1, head, glow, 5)
	local primary = model.PrimaryPart
	if primary then
		addTrail(primary, 0.18, ColorSequence.new(head, glow), 0.18, 0.8)
	end
	fly(origin, target, payload.value or 160, lag, function(position: Vector3, direction: Vector3)
		model:PivotTo(CFrame.lookAt(position, position + direction))
	end, function(position: Vector3, direction: Vector3)
		AttackSounds.play("FlechaAcerta", position, rng:NextNumber(0.95, 1.1))
		kit.star(position, head, if final then 3.5 else 2)
		kit.streaks(kit.towards(position, -direction), glow, if final then 8 else 4, 35)
		-- a flecha fica um instante cravada e some
		model:PivotTo(CFrame.lookAt(position - direction * 0.6, position + direction))
		kit.animate(0.4, function(alpha: number)
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") and item ~= tip then
					item.Transparency = math.max(item.Transparency, alpha)
				end
			end
			tip.Transparency = alpha
			if alpha >= 1 then
				model:Destroy()
			end
		end)
	end)
end

local function onPiercingArrow(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	AttackSounds.play("Flecha", origin, 0.9)
	AttackSounds.play("Fogo", origin)
	local model, tip = arrowModel(1.5, COLORS.Brasa, COLORS.Amarelo, 5)
	local primary = model.PrimaryPart
	if primary then
		addTrail(primary, 0.5, ColorSequence.new(COLORS.Amarelo, COLORS.Vermelho), 0.35, 1.2)
		local fire = flameEmitter(primary, COLORS.Brasa, 70, 2.2, 0.2)
		fire.LockedToPart = false
		fire.Speed = NumberRange.new(0.5, 2)
		local embers = sparks(primary, COLORS.Amarelo, 0.4, 4)
		embers.Rate = 40
		embers.Enabled = true
		local light = Instance.new("PointLight")
		light.Color = COLORS.Brasa
		light.Range = 14
		light.Brightness = 3
		light.Parent = tip
	end
	fly(origin, target, payload.value or 150, lag, function(position: Vector3, direction: Vector3)
		model:PivotTo(CFrame.lookAt(position, position + direction))
	end, function(position: Vector3, direction: Vector3)
		model:Destroy()
		AttackSounds.play("FlechaAcerta", position, 0.85)
		kit.star(position, COLORS.Brasa, 5)
		kit.rings(kit.towards(position, -direction), { COLORS.Brasa, COLORS.Amarelo }, 3, 6, 6, 0.3)
		local burst = kit.attachmentAt(kit.towards(position, -direction), 1.2)
		local fire = flameEmitter(burst, COLORS.Brasa, 0, 3, 0.15)
		fire.Speed = NumberRange.new(6, 12)
		fire.SpreadAngle = Vector2.new(60, 60)
		fire:Emit(18)
		flash(position, COLORS.Brasa, 16, 4, 0.4)
	end)
end

-- Chuva de Flechas: círculo verde no chão, anéis que puxam para dentro (gravidade) e flechas caindo do céu.
local function onArrowRain(payload: Remotes.SkillFxPayload, lag: number)
	local target = payload.target
	if not target then
		return
	end
	local delay = math.max((payload.value or 0.5) - lag, 0.05)
	local duration = payload.duration or 1.5
	local radius = payload.radius or 9
	local life = delay + duration + 0.5
	runeCircle(target, radius, COLORS.Menta, life, 0.7, 1.6)
	local flat = kit.attachmentAt(kit.towards(target + Vector3.new(0, 0.3, 0), Vector3.yAxis), life)
	local well = kit.emitter(flat, {
		texture = kit.images.Anel,
		orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		size = kit.seq({ { 0, radius * 2 }, { 1, 0.5 } }),
		transparency = kit.seq({ { 0, 1 }, { 0.2, 0.35 }, { 1, 0.9 } }),
		life = NumberRange.new(0.5),
		speed = NumberRange.new(0.01),
		color = ColorSequence.new(COLORS.Indigo, COLORS.Menta),
		light = 0.6,
	})
	well.Rate = 4
	well.Enabled = true
	task.delay(delay + duration, function()
		well.Enabled = false
	end)
	local count = 22
	for i = 1, count do
		local at = delay + (i - 1) / count * duration + rng:NextNumber(-0.05, 0.05)
		task.delay(math.max(at - 0.22, 0), function()
			local angle = rng:NextNumber(0, math.pi * 2)
			local distance = radius * math.sqrt(rng:NextNumber())
			local ground = target + Vector3.new(math.cos(angle) * distance, 0.2, math.sin(angle) * distance)
			local from = ground + Vector3.new(rng:NextNumber(-3, 3), 32, rng:NextNumber(-3, 3))
			local model = arrowModel(1.2, COLORS.Indigo, COLORS.Menta, 2)
			local primary = model.PrimaryPart
			if primary then
				addTrail(primary, 0.2, ColorSequence.new(COLORS.Menta, COLORS.Indigo), 0.15)
			end
			if i % 4 == 1 then
				AttackSounds.play("Flecha", from, rng:NextNumber(1.05, 1.25))
			end
			fly(from, ground, 150, 0, function(position: Vector3, direction: Vector3)
				model:PivotTo(CFrame.lookAt(position, position + direction))
			end, function(position: Vector3, direction: Vector3)
				if i % 3 == 0 then
					AttackSounds.play("FlechaAcerta", position, rng:NextNumber(1, 1.2))
				end
				kit.star(position, COLORS.Menta, 1.6)
				kit.rings(kit.towards(position, Vector3.yAxis), { COLORS.Indigo, COLORS.Menta }, 1, 2.4, 1, 0.2)
				model:PivotTo(CFrame.lookAt(position - direction * 0.8, position + direction))
				task.delay(0.5, function()
					model:Destroy()
				end)
			end)
		end)
	end
end

-- Ícaro: asas de penas nas costas e um arco espiritual gigante à frente, enquanto ele paira e atira.
local WING_FEATHERS: { { angle: number, length: number } } = {
	{ angle = 12, length = 3 },
	{ angle = 26, length = 3.8 },
	{ angle = 40, length = 4.4 },
	{ angle = 54, length = 4.7 },
	{ angle = 68, length = 4.4 },
	{ angle = 82, length = 3.7 },
	{ angle = 96, length = 2.8 },
}

type Feather = { plate: Plate, side: number, angle: number, length: number }

local function icarusWings(character: Model, life: number)
	local torso = partOf(character, "UpperTorso")
	if not torso then
		return
	end
	local feathers: { Feather } = {}
	for _, side in { -1, 1 } do
		for index, spec in WING_FEATHERS do
			local color = COLORS.Ouro:Lerp(COLORS.Ciano, (index - 1) / (#WING_FEATHERS - 1))
			local item = plate(CFrame.new(), spec.length * 0.45, spec.length, IMAGES.Pena, color, 1.8, life + 0.1)
			table.insert(feathers, { plate = item, side = side, angle = spec.angle, length = spec.length })
		end
	end
	local drift = kit.shapePart(torso.CFrame, Vector3.new(6, 2, 1), life + 1)
	follow(drift, torso, CFrame.new(0, 1.2, 1.2), life)
	local falling = kit.emitter(drift, {
		texture = IMAGES.Pena,
		size = kit.seq({ { 0, 0.5 }, { 1, 0.35 } }),
		transparency = kit.seq({ { 0, 0.1 }, { 1, 1 } }),
		life = NumberRange.new(0.9, 1.4),
		speed = NumberRange.new(0.5, 1.5),
		color = ColorSequence.new(COLORS.Amarelo, COLORS.Ciano),
		spin = NumberRange.new(-90, 90),
		acceleration = Vector3.new(0, -3, 0),
		light = 0.8,
	})
	falling.Rate = 10
	falling.Enabled = true
	kit.animate(life, function(alpha: number)
		if not torso.Parent then
			return
		end
		local t = alpha * life
		local open = 1 - (1 - math.min(t / 0.3, 1)) ^ 3
		local close = math.clamp((t - (life - 0.3)) / 0.3, 0, 1)
		local flap = math.sin(t * 7) * 10
		for _, feather in feathers do
			local angle = math.rad((feather.angle + flap) * open)
			local tip = Vector3.new(feather.side * math.cos(angle), math.sin(angle), 0.25).Unit
			local normal = (Vector3.zAxis - tip * tip:Dot(Vector3.zAxis)).Unit
			local length = feather.length * (0.3 + 0.7 * open)
			local base = Vector3.new(feather.side * 0.35, 0.35, 0.55)
			local center = base + tip * (length / 2 + 0.2)
			local localFrame = CFrame.fromMatrix(center, -tip, normal, (-tip):Cross(normal))
			placePlate(feather.plate, torso.CFrame * localFrame, length * 0.45, length)
			fadePlate(feather.plate, close)
		end
		if close > 0 then
			falling.Enabled = false
		end
	end)
end

local function spiritBow(character: Model, life: number)
	local root = partOf(character, "HumanoidRootPart")
	if not root then
		return
	end
	local height = 10
	local maxAngle = math.rad(70)
	local radius = (height / 2) / math.sin(maxAngle)
	local center = Vector3.new(-0.4, 1.3, -2.4) -- à frente e um pouco à esquerda (mão do arco)
	local count = 12
	local pieces: { Part } = {}
	local function point(theta: number): Vector3
		return center + Vector3.new(0, radius * math.sin(theta), -radius * (math.cos(theta) - math.cos(maxAngle)))
	end
	for i = 0, count - 1 do
		local a = -maxAngle + (i / count) * 2 * maxAngle
		local b = -maxAngle + ((i + 1) / count) * 2 * maxAngle
		local p0, p1 = point(a), point(b)
		local mid = (p0 + p1) / 2
		local thickness = 0.5 - 0.25 * math.abs((a + b) / 2) / maxAngle
		for layer = 1, 2 do
			local width = if layer == 1 then thickness else thickness * 2.4
			local part = piece(
				Vector3.new(width, width, (p1 - p0).Magnitude + 0.1),
				root.CFrame,
				if layer == 1 then COLORS.Ouro else COLORS.Ciano,
				1,
				life + 0.2
			)
			follow(part, root, CFrame.lookAt(mid, p1), life)
			part:SetAttribute("Base", if layer == 1 then 0.05 else 0.55)
			table.insert(pieces, part)
		end
	end
	local top, bottom = point(maxAngle), point(-maxAngle)
	local bowString = piece(Vector3.new(0.08, 0.08, height), root.CFrame, WHITE, 1, life + 0.2)
	follow(bowString, root, CFrame.lookAt((top + bottom) / 2, top), life)
	bowString:SetAttribute("Base", 0.1)
	table.insert(pieces, bowString)
	kit.animate(life, function(alpha: number)
		local t = alpha * life
		local show = math.clamp(t / 0.25, 0, 1)
		local hide = math.clamp((t - (life - 0.3)) / 0.3, 0, 1)
		for _, part in pieces do
			local base = numberAttr(part, "Base")
			part.Transparency = base + (1 - base) * math.max(1 - show, hide)
		end
	end)
end

local function onIcarus(payload: Remotes.SkillFxPayload, lag: number)
	local character = payload.caster.Character
	if not character then
		return
	end
	local life = math.max((payload.duration or 2.8) - lag, 0.5)
	AttackSounds.play("Asas", payload.origin or Vector3.zero)
	icarusWings(character, life)
	spiritBow(character, life)
	local root = partOf(character, "HumanoidRootPart")
	if root then
		local floor = kit.floorBelow(character, root)
		kit.rings(
			kit.towards(floor + Vector3.new(0, 0.4, 0), Vector3.yAxis),
			{ COLORS.Ouro, COLORS.Ciano },
			3,
			14,
			1,
			0.5
		)
		kit.groundWave(floor, { main = COLORS.Ouro, accent = COLORS.Ciano }, 12, 14)
		flash(root.Position, COLORS.Ouro, 20, 4, 0.6)
	end
end

local function onIcarusShot(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	AttackSounds.play("IcaroTiro", origin, rng:NextNumber(0.95, 1.05))
	AttackSounds.play("Flecha", origin, 0.8)
	local model = arrowModel(3, COLORS.Ciano, COLORS.Ouro, 5)
	local primary = model.PrimaryPart
	if primary then
		addTrail(primary, 1.1, ColorSequence.new(COLORS.Ouro, COLORS.Ciano), 0.4, 1.4)
	end
	-- feixe de luz do arco até a flecha (fica para trás e some)
	local ray = piece(Vector3.new(0.6, 0.6, 1), CFrame.new(origin), COLORS.Ciano, 0.3, 1.5)
	local rayCore = piece(Vector3.new(0.2, 0.2, 1), CFrame.new(origin), WHITE, 0.1, 1.5)
	local final = payload.index == 5
	fly(origin, target, payload.value or 220, lag, function(position: Vector3, direction: Vector3)
		model:PivotTo(CFrame.lookAt(position, position + direction))
		local length = (position - origin).Magnitude
		local look = CFrame.lookAt((origin + position) / 2, position)
		ray.Size = Vector3.new(0.6, 0.6, math.max(length, 0.1))
		ray.CFrame = look
		rayCore.Size = Vector3.new(0.2, 0.2, math.max(length, 0.1))
		rayCore.CFrame = look
	end, function(position: Vector3, direction: Vector3)
		model:Destroy()
		kit.animate(0.4, function(alpha: number)
			ray.Transparency = 0.3 + 0.7 * alpha
			rayCore.Transparency = 0.1 + 0.9 * alpha
		end)
		AttackSounds.play("IcaroAcerta", position, rng:NextNumber(0.95, 1.05))
		AttackSounds.play("FlechaAcerta", position, 0.8)
		local pillar = piece(
			Vector3.new(28, 3, 3),
			CFrame.new(position + Vector3.new(0, 14, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			COLORS.Ciano,
			0.2,
			0.8,
			Enum.PartType.Cylinder
		)
		kit.animate(0.6, function(alpha: number)
			pillar.Transparency = 0.2 + 0.8 * alpha
			pillar.Size = Vector3.new(28, 3 * (1 - alpha) + 0.3, 3 * (1 - alpha) + 0.3)
		end)
		kit.star(position + Vector3.new(0, 1.5, 0), COLORS.Ouro, if final then 9 else 6)
		kit.rings(
			kit.towards(position + Vector3.new(0, 0.6, 0), Vector3.yAxis),
			{ COLORS.Ouro, COLORS.Ciano },
			3,
			10,
			1,
			0.4
		)
		kit.groundWave(position, { main = COLORS.Ouro, accent = COLORS.Ciano }, 12, 16)
		kit.streaks(kit.towards(position, -direction), COLORS.Amarelo, 10, 40)
		flash(position, COLORS.Ciano, 22, 4, 0.5)
		if payload.caster == localPlayer then
			kit.fovKick()
			if final then
				kit.screenLines()
			end
		end
	end)
end

local function onArcherMarker(character: Model, name: string, value: string)
	local bow = weaponTip(character, "E", 0.2)
	if not bow then
		return
	end
	if name == "Solta" then
		if value == "ceu" then
			-- flecha brilhando subindo para o céu (a chuva cai depois, pelo SkillFx)
			AttackSounds.play("Flecha", bow, 1.2)
			local model = arrowModel(1.3, COLORS.Menta, COLORS.Indigo, 1)
			local primary = model.PrimaryPart
			if primary then
				addTrail(primary, 0.25, ColorSequence.new(COLORS.Menta, COLORS.Indigo), 0.3)
			end
			fly(bow, bow + Vector3.new(0, 45, 0), 140, 0, function(position: Vector3, direction: Vector3)
				model:PivotTo(CFrame.lookAt(position, position + direction))
			end, function()
				model:Destroy()
			end)
		elseif value == "fogo" then
			kit.star(bow, COLORS.Brasa, 3)
		else
			kit.star(
				bow,
				if value == "final" then COLORS.Amarelo else COLORS.Menta,
				if value == "icaro" then 4 else 1.4
			)
		end
	elseif name == "Carga" then
		if value == "fogo" then
			AttackSounds.play("Fogo", bow, 1.1)
			local attachment = kit.attachmentAt(CFrame.new(bow), 1)
			local fire = flameEmitter(attachment, COLORS.Brasa, 0, 1.6, 0.2)
			fire:Emit(10)
		elseif value == "icaro" then
			AttackSounds.play("Invoca", bow)
			kit.star(bow, COLORS.Ouro, 4)
		end
	elseif name == "Aura" and value == "veloz" then
		local root = partOf(character, "HumanoidRootPart")
		if root then
			AttackSounds.play("Brilho", root.Position)
			AttackSounds.play("Fogo", root.Position, 1.3)
			local floor = kit.floorBelow(character, root)
			kit.rings(
				kit.towards(floor + Vector3.new(0, 0.4, 0), Vector3.yAxis),
				{ COLORS.Verde, COLORS.Azul },
				3,
				9,
				1,
				0.4
			)
			kit.streaks(kit.towards(root.Position, Vector3.yAxis), COLORS.Verde, 16, 50)
			flash(root.Position, COLORS.Verde, 16, 3, 0.5)
		end
	end
end

-- ===== Auras e escudo (Attributes do jogador) =====

type AuraFx = { kind: string, items: { Instance } }
local auras: { [Player]: AuraFx } = {}
local auraToken: { [Player]: number } = {}

local function clearAura(player: Player)
	local current = auras[player]
	auras[player] = nil
	if not current then
		return
	end
	for _, item in current.items do
		if item:IsA("ParticleEmitter") then
			item.Enabled = false
			Debris:AddItem(item, 1)
		elseif item:IsA("Trail") then
			dropTrail(item, 0.6)
		else
			item:Destroy()
		end
	end
end

local function refreshAura(player: Player)
	local kind = player:GetAttribute(Keys.PlayerAttr.Aura)
	local untilTime = numberAttr(player, Keys.PlayerAttr.AuraUntil)
	local remaining = untilTime - serverNow()
	local character = player.Character
	local root = if character then partOf(character, "HumanoidRootPart") else nil
	local wanted = if (kind == "Bastiao" or kind == "Veloz") and remaining > 0 and root then kind else nil
	local current = auras[player]
	-- a mesma aura renovada continua (só o prazo muda); senão, troca
	local first: Instance? = if current then current.items[1] else nil
	local same = current ~= nil and current.kind == wanted and first ~= nil and first.Parent ~= nil
	if not same then
		clearAura(player)
		if wanted and root and character then
			local items: { Instance } = {}
			if wanted == "Bastiao" then
				table.insert(items, flameEmitter(root, COLORS.Amarelo, 22, 3.4, 0.68))
				table.insert(items, flameEmitter(root, COLORS.Ouro, 10, 2.4, 0.58))
				local embers = sparks(root, COLORS.Amarelo, 0.35, 3)
				embers.Acceleration = Vector3.new(0, 6, 0)
				embers.Rate = 8
				embers.Enabled = true
				table.insert(items, embers)
				local light = Instance.new("PointLight")
				light.Color = COLORS.Ouro
				light.Range = 11
				light.Brightness = 1.4
				light.Parent = root
				table.insert(items, light)
			else
				table.insert(items, flameEmitter(root, COLORS.Verde, 16, 2.8, 0.64))
				table.insert(items, flameEmitter(root, COLORS.Azul, 14, 2.8, 0.64))
				local torso = partOf(character, "UpperTorso")
				if torso then
					local trail = addTrail(torso, 0.9, ColorSequence.new(COLORS.Verde, COLORS.Azul), 0.35, 1)
					trail.Transparency = kit.seq({ { 0, 0.45 }, { 1, 1 } })
					table.insert(items, trail)
				end
				local light = Instance.new("PointLight")
				light.Color = COLORS.Verde
				light.Range = 9
				light.Brightness = 1.2
				light.Parent = root
				table.insert(items, light)
			end
			auras[player] = { kind = wanted, items = items }
		end
	end
	if wanted then
		local token = (auraToken[player] or 0) + 1
		auraToken[player] = token
		task.delay(remaining + 0.05, function()
			if auraToken[player] == token then
				refreshAura(player)
			end
		end)
	end
end

local shields: { [Player]: Part } = {}
local shieldToken: { [Player]: number } = {}
local BUBBLE_SIZE = 7

local function refreshShield(player: Player)
	local shield = numberAttr(player, Keys.PlayerAttr.Shield)
	local maxShield = math.max(numberAttr(player, Keys.PlayerAttr.ShieldMax), 1)
	local untilTime = numberAttr(player, Keys.PlayerAttr.ShieldUntil)
	local remaining = untilTime - serverNow()
	local character = player.Character
	local root = if character then partOf(character, "HumanoidRootPart") else nil
	local bubble = shields[player]
	if shield > 0 and remaining > 0 and root then
		if not bubble or not bubble.Parent then
			local made =
				piece(Vector3.one, root.CFrame, COLORS.Ciano, 0.2, 3600, Enum.PartType.Ball, Enum.Material.ForceField)
			made.Name = "BolhaDeProtecao"
			follow(made, root, CFrame.new(0, 0.3, 0), 3600)
			kit.animate(0.2, function(alpha: number)
				made.Size = Vector3.one * BUBBLE_SIZE * (0.3 + 0.7 * alpha)
			end)
			shields[player] = made
			bubble = made
		end
		if bubble then
			bubble.Transparency = 0.15 + 0.55 * (1 - math.clamp(shield / maxShield, 0, 1))
		end
		local token = (shieldToken[player] or 0) + 1
		shieldToken[player] = token
		task.delay(remaining + 0.05, function()
			if shieldToken[player] == token then
				refreshShield(player)
			end
		end)
	elseif bubble then
		shields[player] = nil
		local broke = shield <= 0 and remaining > 0
		local position = bubble.Position
		if broke then
			AttackSounds.play("OrbeAcerta", position, 1.25)
			kit.star(position, COLORS.Ciano, 4)
			local attachment = kit.attachmentAt(CFrame.new(position), 1)
			sparks(attachment, COLORS.Ciano, 0.6, 16):Emit(20)
		end
		local start = bubble.Transparency
		kit.animate(0.25, function(alpha: number)
			if broke then
				bubble.Size = Vector3.one * BUBBLE_SIZE * (1 + 0.3 * alpha)
			end
			bubble.Transparency = start + (1 - start) * alpha
			if alpha >= 1 then
				bubble:Destroy()
			end
		end)
	end
end

-- ===== Ligação com as animações =====

local function onTrackPlayed(character: Model, track: AnimationTrack, isLocal: boolean)
	local animation = track.Animation
	local move = if animation then AttackAnimationController.moveFromAnimationId(animation.AnimationId) else nil
	if not move or not CLASS_MOVES[move] then
		return
	end
	if not wired[track] then
		wired[track] = true
		track:GetMarkerReachedSignal("Corte"):Connect(function(value: string)
			onCut(character, track, move, value, isLocal)
		end)
		track:GetMarkerReachedSignal("Carga"):Connect(function(value: string)
			if value == "D" or value == "bastiao" or value == "rubro" then
				onSwordCharge(character, value)
			elseif value == "fogo" or value == "icaro" then
				onArcherMarker(character, "Carga", value)
			else
				onMageMarker(character, "Carga", value)
			end
		end)
		track:GetMarkerReachedSignal("Aura"):Connect(function(value: string)
			if value == "bastiao" then
				onBastionPlant(character)
			elseif value == "veloz" then
				onArcherMarker(character, "Aura", value)
			else
				onMageMarker(character, "Aura", value)
			end
		end)
		track:GetMarkerReachedSignal("Invoca"):Connect(function()
			onInvoke(character)
		end)
		track:GetMarkerReachedSignal("Disparo"):Connect(function(value: string)
			onMageMarker(character, "Disparo", value)
		end)
		track:GetMarkerReachedSignal("Solta"):Connect(function(value: string)
			onArcherMarker(character, "Solta", value)
		end)
	end
	if move == "TempestadeDeLaminas" then
		tempestStep[character] = 0
	end
	local root = partOf(character, "HumanoidRootPart")
	local swing = SWING_SOUNDS[move]
	if swing and root then
		AttackSounds.play(swing, root.Position, rng:NextNumber(0.94, 1.08))
	end
	if (move == "Tiro1" or move == "Tiro2" or move == "Tiro3" or move == "FlechaPerfurante") and root then
		AttackSounds.play("Arco", root.Position, rng:NextNumber(1.1, 1.3))
	end
	-- rastro na lâmina durante os golpes de espada
	local palette = SWORD_MOVES[move]
	if palette and move ~= "BastiaoDourado" then
		local trail = bladeTrailOf(character)
		if trail then
			trail.Color = ColorSequence.new(palette.main:Lerp(WHITE, 0.3), palette.accent)
			trail.Enabled = true
			local length = if track.Length > 0 then track.Length else 0.6
			local function stop()
				trail.Enabled = false
			end
			track.Stopped:Once(stop)
			task.delay(length + 0.05, function()
				if not track.IsPlaying then
					stop()
				end
			end)
		end
	end
end

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local animator = humanoid:WaitForChild("Animator", 10)
	if not animator or not animator:IsA("Animator") then
		return
	end
	local isLocal = player == localPlayer
	animator.AnimationPlayed:Connect(function(track: AnimationTrack)
		onTrackPlayed(character, track, isLocal)
	end)
	character:WaitForChild("HumanoidRootPart", 10)
	refreshAura(player)
	refreshShield(player)
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		watchCharacter(player, character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	end
	for _, name in { Keys.PlayerAttr.Aura, Keys.PlayerAttr.AuraUntil } do
		player:GetAttributeChangedSignal(name):Connect(function()
			refreshAura(player)
		end)
	end
	for _, name in { Keys.PlayerAttr.Shield, Keys.PlayerAttr.ShieldMax, Keys.PlayerAttr.ShieldUntil } do
		player:GetAttributeChangedSignal(name):Connect(function()
			refreshShield(player)
		end)
	end
end

local HANDLERS: { [string]: (payload: Remotes.SkillFxPayload, lag: number) -> () } = {
	Orbe = onOrb,
	Flecha = onArrow,
	ManaBeam = onManaBeam,
	ManaChains = onManaChains,
	ArcaneWard = onArcaneWard,
	EtherealBlast = onEtherealBlast,
	DragonVerdict = onDragonVerdict,
	CrimsonRush = onCrimsonRush,
	PiercingArrow = onPiercingArrow,
	ArrowRain = onArrowRain,
	IcarusArrow = onIcarus,
	IcarusArrowTiro = onIcarusShot,
}

function ClassFxController.init() end

function ClassFxController.start()
	task.spawn(function()
		local decals: { Instance } = {}
		for _, image in IMAGES :: { [string]: string } do
			local decal = Instance.new("Decal")
			decal.Texture = image
			table.insert(decals, decal)
		end
		pcall(function()
			ContentProvider:PreloadAsync(decals)
		end)
	end)
	RunService.PreRender:Connect(updateFollowers)
	Remotes.get("SkillFx").OnClientEvent:Connect(function(payload: Remotes.SkillFxPayload)
		local handler = HANDLERS[payload.fx]
		if handler then
			handler(payload, lagOf(payload))
		end
	end)
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		clearAura(player)
		local bubble = shields[player]
		if bubble then
			bubble:Destroy()
			shields[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return ClassFxController
