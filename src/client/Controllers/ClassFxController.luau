--!strict
-- Efeitos e sons das habilidades do Guerreiro, do Mago e do Arqueiro, em TODOS os clientes. Refeitos em 13/12 (pedido
-- do designer: "efeitos mais atuais, mais bem feitos") com a biblioteca client/Vfx: malhas de efeito do Blender
-- tingidas (lua de corte em camadas, ondas de choque, paredes e pilares de luz, tornado, espiral, anel sônico,
-- espinhos, cratera de pedras, esfera e domo de energia, asas e arco de Ícaro, flecha e elos), raios por Beam,
-- partículas de anime com flipbook (fumaça, fogo, impacto, faísca elétrica), tremor de câmera e "impact frame".
-- Quatro fontes, como antes:
-- * marcadores das animações (scripts/animacoes-classes.py): "Corte", "Carga", "Aura", "Invoca", "Disparo", "Solta";
-- * Remote SkillFx (servidor): tudo o que tem posição (projéteis, feixe, correntes, áreas, espada colossal, flechas de
--   Ícaro). O campo `at` (relógio do servidor) acerta o tempo dos impactos pelo atraso da rede;
-- * Attributes do jogador: Aura/AuraUntil (Bastião = aura dourada; Veloz = aura verde, com rastro), DamageBonusUntil
--   (Foco Interior do Lutador = aura azul; os golpes do Lutador ficam no FighterFxController) e
--   Shield/ShieldMax/ShieldUntil (bolha de colmeia da Proteção Mágica, que se estilhaça quando o escudo acaba);
-- * Attribute StunUntil dos mobs (Correntes de Mana e Juízo do Dragão): estrelinhas de atordoado.
-- Sons: client/AttackSounds (Pro Sound Effects). Espada colossal: ReplicatedStorage.ClasseFxModelos.EspadaColossal.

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
local Vfx = require(script.Parent.Parent:WaitForChild("Vfx"))

local kit = AttackFxController.kit
type MeshFx = Vfx.MeshFx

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
local DUST = Color3.fromRGB(214, 196, 168)
local UP = Vector3.yAxis
local VISUAL_NAME = "EquipamentoVisual" -- peça no corpo (GearVisualService)
local GRIP = Vector3.new(0.04, -0.25, -0.12) -- meio da mão fechada a partir do pulso (scripts/animacoes-classes.py)
local FLIP_Y = CFrame.Angles(0, math.pi, 0)

type Palette = { main: Color3, accent: Color3 }
-- Golpes de espada: cores do corte (dominante, destaque).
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

-- Lua de corte de cada forma: giro do plano em volta da frente (0 = deitado), sentido da varredura (+1 = para a direita
-- do personagem no plano girado) e altura do centro do arco. Formas do scripts/animacoes-classes.py.
type CutShape = { roll: number, dir: number, height: number }
local CUT_SHAPES: { [string]: CutShape } = {
	h = { roll = 0, dir = -1, height = 0.4 }, -- da direita para a esquerda
	d = { roll = -math.rad(38), dir = 1, height = 0.6 }, -- de cima à esquerda para baixo à direita
	r = { roll = -math.rad(38), dir = -1, height = 0.6 }, -- de baixo à direita para cima à esquerda
	v = { roll = math.rad(90), dir = -1, height = 0.9 }, -- de cima para baixo
}
local CROSS_SECOND: CutShape = { roll = math.rad(38), dir = -1, height = 0.6 } -- 2º corte do "x"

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

-- Peça solta, ancorada e sem colisão, que some sozinha (para o que não tem malha).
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

local function floorOf(character: Model?, fallback: Vector3): Vector3
	local root = if character then partOf(character, "HumanoidRootPart") else nil
	if character and root then
		return kit.floorBelow(character, root)
	end
	return fallback - Vector3.new(0, 3, 0)
end

-- O efeito é do próprio jogador ou está perto da câmera dele (tremor, FOV, "impact frame").
local function feels(caster: Player, position: Vector3, distance: number): boolean
	return caster == localPlayer or Vfx.near(position, distance)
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
	trail.Lifetime = 0.2
	trail.MinLength = 0.05
	trail.FaceCamera = false
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Brightness = 2.5
	trail.Texture = Vfx.TEX.Vento
	trail.TextureMode = Enum.TextureMode.Stretch
	trail.Transparency = kit.seq({ { 0, 0 }, { 0.5, 0.45 }, { 1, 1 } })
	trail.WidthScale = kit.seq({ { 0, 1 }, { 1, 0.5 } })
	trail.Enabled = false
	trail.Parent = hand
	bladeTrails[character] = { trail = trail }
	return trail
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
		texture = Vfx.PART.Faisca,
		size = kit.seq({ { 0, 0 }, { 0.2, 0.6 }, { 0.8, 0.6 }, { 1, 0 } }),
		transparency = kit.seq({ { 0, 0 }, { 1, 0.2 } }),
		life = NumberRange.new(0.5, 0.7),
		speed = NumberRange.new(0),
		color = ColorSequence.new(COLORS.Amarelo),
		spin = NumberRange.new(-180, 180),
		light = 0.8,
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

-- Rastro de vento (textura VfxVento) entre dois pontos de `part` (±half no Y dela).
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
	trail.Brightness = 2.5
	trail.Texture = Vfx.TEX.Vento
	trail.TextureMode = Enum.TextureMode.Stretch
	trail.Color = colors
	trail.Transparency = kit.seq({ { 0, 0 }, { 1, 1 } })
	trail.WidthScale = kit.seq({ { 0, width or 1 }, { 1, 0.15 } })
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

-- Peça invisível que leva emissores, rastro e luz junto de um projétil.
local function carrier(life: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.4, 0.4, 0.4)
	part.Parent = kit.folder()
	Debris:AddItem(part, life)
	return part
end

-- Flecha de malha (haste de madeira, ponta e penas brilhando; o -Z aponta para onde ela vai). Sem as malhas, de peças.
type Arrow = {
	set: (cframe: CFrame) -> (),
	fade: (amount: number) -> (),
	destroy: () -> (),
	body: BasePart, -- leva rastro, emissores e luz
	tip: BasePart,
}

local function arrowModel(scale: number, head: Color3, glow: Color3, life: number): Arrow
	type PartSpec = { fx: MeshFx?, part: BasePart, color: Color3, base: number }
	local specs: { PartSpec } = {}
	local function add(name: string, color: Color3, base: number, material: Enum.Material?): PartSpec?
		local fx = Vfx.mesh(name, life, "")
		if not fx then
			return nil
		end
		fx.part.Material = material or Enum.Material.Neon
		local spec: PartSpec = { fx = fx, part = fx.part, color = color, base = base }
		table.insert(specs, spec)
		return spec
	end
	local shaft = add("Flecha_Haste", Color3.fromRGB(122, 84, 52), 0, Enum.Material.Wood)
	local tipSpec = add("Flecha_Ponta", head, 0)
	add("Flecha_Penas", glow, 0.1)
	if not shaft or not tipSpec then
		for _, spec in specs do
			spec.part:Destroy()
		end
		table.clear(specs)
		local fallbackShaft: BasePart =
			piece(Vector3.new(0.12, 0.12, 2.6) * scale, CFrame.new(), Color3.fromRGB(122, 84, 52), 0, life)
		fallbackShaft.Material = Enum.Material.Wood
		local fallbackTip: BasePart = piece(Vector3.new(0.34, 0.34, 0.5) * scale, CFrame.new(), head, 0, life)
		table.insert(specs, { fx = nil, part = fallbackShaft, color = fallbackShaft.Color, base = 0 })
		table.insert(specs, { fx = nil, part = fallbackTip, color = head, base = 0 })
	end
	local body = carrier(life)
	local tipPart = specs[2].part
	local arrow: Arrow
	arrow = {
		body = body,
		tip = tipPart,
		set = function(cframe: CFrame)
			for index, spec in specs do
				local fx = spec.fx
				if fx then
					Vfx.place(fx, cframe, Vector3.new(scale, scale, scale))
				elseif index == 1 then
					spec.part.CFrame = cframe
				else
					spec.part.CFrame = cframe * CFrame.new(0, 0, -1.45 * scale)
				end
			end
			body.CFrame = cframe
		end,
		fade = function(amount: number)
			for _, spec in specs do
				spec.part.Transparency = spec.base + (1 - spec.base) * amount
			end
		end,
		destroy = function()
			for _, spec in specs do
				spec.part:Destroy()
			end
			body:Destroy()
		end,
	}
	for _, spec in specs do
		spec.part.Color = spec.color
		spec.part.Transparency = spec.base
	end
	-- brilho em volta da ponta
	local glowEmitter = Vfx.emitter(body, "brilho", glow, { scale = 0.35 * scale })
	glowEmitter.LockedToPart = true
	glowEmitter.Lifetime = NumberRange.new(0.08)
	glowEmitter.Rate = 40
	glowEmitter.Enabled = true
	return arrow
end

-- Estilhaços de cristal saindo de um ponto (escudo que quebra, impacto mágico).
local function shatter(position: Vector3, radius: number, color: Color3, count: number, life: number)
	for _ = 1, count do
		local fx = Vfx.mesh("Espinho", life + 0.1, "")
		if not fx then
			return
		end
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 1), rng:NextNumber(-1, 1))
		dir = if dir.Magnitude > 0.05 then dir.Unit else UP
		local size = rng:NextNumber(0.5, 1.1)
		local speed = rng:NextNumber(10, 22)
		local spin = rng:NextNumber(4, 12)
		local axis = dir:Cross(UP)
		axis = if axis.Magnitude > 0.05 then axis.Unit else Vector3.xAxis
		local start = position + dir * radius * 0.8
		Vfx.run(life, function(t: number, alpha: number)
			local p = start + dir * speed * t * (1 - alpha * 0.5) + Vector3.new(0, -20 * t * t, 0)
			Vfx.place(
				fx,
				CFrame.lookAt(p, p + dir) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.fromAxisAngle(axis, spin * t),
				Vector3.new(size * 0.45, size, size * 0.45)
			)
			Vfx.paint(fx, color, 0.1 + 0.9 * Vfx.ramp(alpha, 0.4, 1))
		end)
	end
end

-- Raios rasteiros: `count` raios saem de `origin` pelo chão, em leque, um logo depois do outro (o "anel" de choque das
-- habilidades com aura elétrica, no lugar dos anéis entalhados que pareciam redemoinho).
local function groundBolts(origin: Vector3, count: number, near: number, far: number, color: Color3, width: number)
	local turn = rng:NextNumber(0, math.pi * 2)
	for k = 1, count do
		local angle = turn + (k / count + rng:NextNumber(-0.04, 0.04)) * math.pi * 2
		local reach = rng:NextNumber(near, far)
		local tip = origin + Vector3.new(math.cos(angle) * reach, 0.3, math.sin(angle) * reach)
		task.delay(0.02 + k * 0.02, function()
			Vfx.lightning(origin + Vector3.new(0, 0.3, 0), tip, color, width, 0.32)
		end)
	end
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
	local radius = if move == "JuizoDoDragao" then 8.5 elseif heavy then 6.8 elseif strength == "rubro" then 6.2 else 5.4
	local life = if heavy then 0.44 else 0.34
	local function cut(shape: CutShape, a: Color3, b: Color3)
		local frame = CFrame.new(root.Position + Vector3.new(0, shape.height, 0))
			* root.CFrame.Rotation
			* CFrame.Angles(0, 0, shape.roll)
		Vfx.slash(frame, radius, a, b, {
			life = life,
			mirror = shape.dir < 0,
			heavy = heavy or move == "TempestadeDeLaminas",
			thick = if heavy then 1.5 else 1,
		})
	end
	if shapeText == "x" then
		cut(CUT_SHAPES.d, main, accent)
		cut(CROSS_SECOND, accent, main)
	else
		local shape = CUT_SHAPES[shapeText]
		if not shape then
			return
		end
		cut(shape, main, accent)
	end
	local forward = root.CFrame.LookVector
	local hitPoint = root.Position + forward * (radius * 0.85) + Vector3.new(0, 0.3, 0)
	AttackSounds.play("EspadaCorte", hitPoint, rng:NextNumber(0.95, 1.08))
	Vfx.burst(kit.towards(hitPoint, forward), "faisca", if heavy then 16 else 8, main, { scale = 0.8, spread = 70 })
	Vfx.burst(kit.towards(hitPoint, forward), "risco", if heavy then 10 else 5, accent, { spread = 35 })
	if strength == "rubro" then
		AttackSounds.play("Raio", hitPoint, rng:NextNumber(1, 1.15))
		Vfx.burst(CFrame.new(hitPoint), "eletrico", 3, COLORS.Vermelho, { scale = 1.4 })
	end
	if heavy then
		AttackSounds.play("EspadaFinal", hitPoint)
		AttackSounds.play("HitPesado", hitPoint, 0.9)
		Vfx.burst(CFrame.new(hitPoint), "impacto", 1, main, { scale = 1.3 })
		local floor = kit.floorBelow(character, root)
		local slam = floor + forward * radius * 0.55
		-- raios rasteiros no lugar dos anéis entalhados (espiral: liam como redemoinho)
		groundBolts(slam, 7, radius * 0.7, radius * 1.2, main, 0.15)
		Vfx.burst(CFrame.new(slam + Vector3.new(0, 0.4, 0)), "eletrico", 4, accent, { scale = 1.1 })
		Vfx.crater(slam, 2.2, 7, 1.1, 4)
		Vfx.burst(kit.towards(slam, UP), "fumaca", 5, DUST, { spread = 70, scale = 0.7 })
		Vfx.flash(hitPoint, main, 16, 4, 0.3)
		if isLocal then
			kit.screenLines()
			kit.fovKick()
			kit.hitstop(track)
			Vfx.shake(1.1, 0.25)
		end
	end
end

-- Tempestade de Lâminas: tempestade de RAIOS em volta do Guerreiro durante a sequência de cortes (os cortes vêm do
-- marcador "Corte"). Sem redemoinho (designer, 14/12: o tornado azul e os anéis rosa daqui eram o "redemoinho" que
-- ele pediu para tirar): nada gira; os raios caem do alto em pontos sorteados em volta do corpo, um depois do outro,
-- nas cores do ciclo da Tempestade, cada um com um estalo no chão.
local function onTempestStart(character: Model, track: AnimationTrack)
	local root = partOf(character, "HumanoidRootPart")
	if not root then
		return
	end
	local length = if track.Length > 0 then track.Length else 1.2
	local floor = kit.floorBelow(character, root)
	groundBolts(floor, 6, 4, 6.5, COLORS.Azul, 0.14)
	Vfx.burst(kit.towards(floor, UP), "fumaca", 4, DUST, { spread = 80, scale = 0.6 })
	local strikes = math.max(math.floor(length / 0.13), 4)
	local turn = rng:NextNumber(0, math.pi * 2)
	for k = 1, strikes do
		task.delay((k - 1) * 0.13, function()
			local here = partOf(character, "HumanoidRootPart")
			if not here or not character.Parent then
				return
			end
			-- volta inteira em passos de ~140° (os raios não seguem um círculo: não lê como giro)
			local angle = turn + k * 2.44 + rng:NextNumber(-0.3, 0.3)
			local reach = rng:NextNumber(2.6, 5.2)
			local base = kit.floorBelow(character, here)
			local spot = base + Vector3.new(math.cos(angle) * reach, 0.1, math.sin(angle) * reach)
			local color = TEMPEST_CYCLE[(k - 1) % #TEMPEST_CYCLE + 1]
			local top = spot + Vector3.new(rng:NextNumber(-1.5, 1.5), rng:NextNumber(9, 13), rng:NextNumber(-1.5, 1.5))
			Vfx.lightning(top, spot, color, 0.2, 0.22)
			Vfx.burst(CFrame.new(spot + Vector3.new(0, 0.4, 0)), "eletrico", 2, color, { scale = 0.9 })
			Vfx.burst(kit.towards(spot, UP), "faisca", 5, color, { scale = 0.5, spread = 60 })
		end)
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
		Vfx.burst(CFrame.new(tip), "brilho", 1, COLORS.Amarelo, { scale = 0.45 })
		Vfx.burst(CFrame.new(tip), "faisca", 6, COLORS.Amarelo, { scale = 0.6, speed = 0.5 })
	elseif value == "bastiao" then
		AttackSounds.play("Brilho", tip)
		Vfx.burst(CFrame.new(tip), "brilho", 1, COLORS.Ouro, { scale = 0.8 })
		Vfx.burst(kit.towards(tip, UP), "faisca", 14, COLORS.Ouro, { scale = 0.7, spread = 50 })
		Vfx.flash(tip, COLORS.Ouro, 12, 3, 0.5)
	elseif value == "rubro" then
		Vfx.burst(CFrame.new(tip), "eletrico", 4, COLORS.Vermelho, { scale = 1.2 })
		Vfx.lightning(
			tip,
			tip + Vector3.new(rng:NextNumber(-2, 2), 3, rng:NextNumber(-2, 2)),
			COLORS.Vermelho,
			0.35,
			0.2
		)
	end
end

-- Bastião: a espada finca no chão e um raio cai do céu nela; outros raios correm pelo chão a partir da lâmina (a aura do
-- corpo é elétrica: Attribute Aura). Domo de colmeia, espinhos, círculo parado e pedras. Sem redemoinho (designer,
-- 13 e 14/12): saíram as duas paredes de luz que giravam, os anéis de choque (a malha Anime_Onda é uma espiral
-- entalhada: mesmo parada, lê como redemoinho) e o giro do círculo rúnico.
local function onBastionPlant(character: Model)
	local root = partOf(character, "HumanoidRootPart")
	if not root then
		return
	end
	local floor = kit.floorBelow(character, root)
	local look = root.CFrame.LookVector
	local flat = if math.abs(look.Y) < 0.99 then Vector3.new(look.X, 0, look.Z).Unit else Vector3.zAxis
	-- a lâmina fincada: pulso direito em (0,45; −1,4) no espaço da raiz (w_bastiao em scripts/animacoes-classes.py)
	local blade = floor + flat * 1.4 + root.CFrame.RightVector * 0.45
	AttackSounds.play("Bastiao", floor)
	Vfx.lightning(
		blade + Vector3.new(rng:NextNumber(-2, 2), 26, rng:NextNumber(-2, 2)),
		blade,
		COLORS.Ouro,
		0.4,
		0.45,
		0.35
	)
	task.delay(0.07, function()
		local from = blade + Vector3.new(rng:NextNumber(-3, 3), 20, rng:NextNumber(-3, 3))
		Vfx.lightning(from, blade, COLORS.Amarelo, 0.22, 0.3)
	end)
	groundBolts(blade, 8, 4.5, 7, COLORS.Ouro, 0.16)
	Vfx.burst(CFrame.new(blade + Vector3.new(0, 0.5, 0)), "eletrico", 8, COLORS.Amarelo, { scale = 1.2 })
	Vfx.dome(floor, 5.5, COLORS.Ouro, 0.75)
	if Players:GetPlayerFromCharacter(character) == localPlayer or Vfx.near(blade, 25) then
		Vfx.shake(1.2, 0.3)
	end
	Vfx.spikes(floor, 8, 4.4, 2.6, COLORS.Amarelo, 0.9)
	Vfx.rune(CFrame.new(floor + Vector3.new(0, 0.15, 0)), 5.5, COLORS.Ouro, 1.3, 0)
	Vfx.crater(floor + root.CFrame.LookVector * 1.5, 1.4, 5, 1.2)
	Vfx.burst(kit.towards(floor, UP), "faisca", 20, COLORS.Ouro, { spread = 40 })
	Vfx.burst(kit.towards(floor, UP), "fumaca", 5, DUST, { spread = 80, scale = 0.7 })
	Vfx.flash(root.Position, COLORS.Ouro, 18, 4, 0.6)
end

-- Juízo do Dragão: a espada sobe e chama a colossal (pilar de luz para o céu).
local function onInvoke(character: Model)
	local tip = weaponTip(character, "D", 3.5)
	if not tip then
		return
	end
	AttackSounds.play("Invoca", tip)
	Vfx.pillar(tip, 0.5, 70, COLORS.Ouro, 0.7)
	Vfx.burst(CFrame.new(tip), "brilho", 1, COLORS.Ouro, { scale = 1 })
	Vfx.burst(CFrame.new(tip), "faisca", 12, COLORS.Amarelo, { scale = 0.8 })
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
	part(Vector3.new(0.7, 3.2, 3.2), CFrame.new(0, 2.3, 0) * CFrame.Angles(math.rad(45), 0, 0), COLORS.Azul, 0.25).Name =
		"PontaDaLamina"
	part(Vector3.new(0.7, 20, 4.4), CFrame.new(0, 14, 0), COLORS.Azul, 0.3).Name = "Lamina"
	part(Vector3.new(1.6, 1.4, 12), CFrame.new(0, 24.6, 0), COLORS.Ouro, 0.1).Name = "Guarda"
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
	-- aviso: dois círculos rúnicos PARADOS, a borda da área marcada por um anel liso e um feixe do céu (sem a parede
	-- girando: "redemoinho", designer 14/12)
	Vfx.rune(CFrame.new(target + Vector3.new(0, 0.15, 0)), radius, COLORS.Ouro, delay + 0.5, 0)
	Vfx.rune(CFrame.new(target + Vector3.new(0, 0.2, 0)), radius * 0.6, COLORS.Rosa, delay + 0.5, 0)
	Vfx.ring(CFrame.new(target + Vector3.new(0, 0.3, 0)), radius * 1.15, radius, COLORS.Ouro, delay + 0.3, 1.6)
	Vfx.pillar(target, 2, 80, COLORS.Ouro, delay + 0.15)
	AttackSounds.play("Avanco", target + Vector3.new(0, 20, 0), 0.7)
	-- riscos de velocidade subindo da espada enquanto ela cai
	local streak = carrier(delay + 0.3)
	local streakEmitter = Vfx.emitter(streak, "risco", COLORS.Amarelo, { scale = 2.2, spread = 6, speed = 0.6 })
	streakEmitter.EmissionDirection = Enum.NormalId.Top
	streakEmitter.Rate = 70
	streakEmitter.Enabled = true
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
			setFade(1 - math.clamp(t / appear, 0, 1))
			local fall = math.clamp((t - appear) / math.max(delay - appear, 0.05), 0, 1)
			local at = sky:Lerp(planted, fall ^ 2.3)
			sword:PivotTo(at)
			streak.CFrame = CFrame.new(at.Position + Vector3.new(0, 10, 0))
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
			streakEmitter.Enabled = false
			AttackSounds.play("ImpactoMetal", target)
			AttackSounds.play("ImpactoMagico", target)
			AttackSounds.play("Estrondo", target)
			-- anéis LISOS em tempos diferentes (os entalhados eram espirais) e raios pelo chão e do céu no lugar da
			-- parede que girava
			Vfx.ring(CFrame.new(target + Vector3.new(0, 0.3, 0)), 2, radius * 2.3, COLORS.Ouro, 0.7, 2.6)
			task.delay(0.07, function()
				Vfx.ring(CFrame.new(target + Vector3.new(0, 0.36, 0)), 1, radius * 1.6, COLORS.Rosa, 0.55)
			end)
			task.delay(0.14, function()
				Vfx.ring(CFrame.new(target + Vector3.new(0, 0.42, 0)), 1, radius * 1.1, COLORS.Azul, 0.45)
			end)
			-- o sino abre para trás (+Z): olhando para baixo, ele sobe do chão
			Vfx.boom(CFrame.lookAt(target + Vector3.new(0, 2, 0), target), 7, COLORS.Amarelo, 0.5)
			Vfx.sphere(target, 2, radius * 1.05, COLORS.Ouro, 0.6, { hold = 0.15 })
			groundBolts(target, 10, radius * 0.6, radius * 1.15, COLORS.Ouro, 0.2)
			local strikeTurn = rng:NextNumber(0, math.pi * 2)
			local strikeColors = { COLORS.Amarelo, COLORS.Rosa, COLORS.Azul, COLORS.Ouro, COLORS.Amarelo }
			for k = 1, #strikeColors do
				local angle = strikeTurn + k * 2.51 + rng:NextNumber(-0.3, 0.3)
				local reach = rng:NextNumber(radius * 0.35, radius * 0.8)
				local spot = target + Vector3.new(math.cos(angle) * reach, 0.3, math.sin(angle) * reach)
				task.delay(0.04 + k * 0.06, function()
					local top = spot + Vector3.new(rng:NextNumber(-2, 2), rng:NextNumber(16, 22), rng:NextNumber(-2, 2))
					Vfx.lightning(top, spot, strikeColors[k], 0.26, 0.3)
					Vfx.burst(
						CFrame.new(spot + Vector3.new(0, 0.4, 0)),
						"eletrico",
						2,
						strikeColors[k],
						{ scale = 1.3 }
					)
				end)
			end
			Vfx.spikes(target, 12, radius * 0.72, 5.5, COLORS.Ouro, 1.4)
			Vfx.crater(target, radius * 0.5, 12, 2.4, 10)
			Vfx.burst(kit.towards(target, UP), "fumaca", 14, DUST, { scale = 1.4, speed = 1.6, spread = 85 })
			Vfx.burst(CFrame.new(target + Vector3.new(0, 3, 0)), "impacto", 1, COLORS.Ouro, { scale = 3 })
			Vfx.burst(kit.towards(target + UP, UP), "faisca", 30, COLORS.Rosa, { scale = 1.2, speed = 1.3 })
			Vfx.burst(kit.towards(target + UP, UP), "faisca", 30, COLORS.Azul, { scale = 1.2, speed = 1.3 })
			Vfx.burst(kit.towards(target + UP, UP), "risco", 24, COLORS.Amarelo, { spread = 80, speed = 1.4 })
			Vfx.flash(target + Vector3.new(0, 4, 0), COLORS.Ouro, 40, 6, 0.8)
			stunCheck(target, radius, 0.25)
			if feels(payload.caster, target, 70) then
				Vfx.impactFrame(COLORS.Ouro)
				Vfx.shake(2.4, 0.5)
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
	local direction = if (target - origin).Magnitude > 0.1 then (target - origin).Unit else Vector3.zAxis
	local low = Vector3.new(0, -0.7, 0)
	Vfx.lightning(origin + low, target + low, COLORS.Vermelho, 0.7, 0.45)
	Vfx.lightning(origin, target, COLORS.Brasa, 0.5, 0.4)
	Vfx.lightning(origin + Vector3.new(0, 0.7, 0), target + Vector3.new(0, 0.7, 0), COLORS.Vermelho, 0.35, 0.3)
	Vfx.boom(CFrame.lookAt(origin, origin + direction), 3.2, COLORS.Vermelho, 0.35)
	Vfx.boom(CFrame.lookAt(target, target + direction), 4.2, COLORS.Brasa, 0.4)
	for _, point in { origin, target } do
		Vfx.burst(CFrame.new(point), "eletrico", 4, COLORS.Vermelho, { scale = 1.6 })
		Vfx.burst(CFrame.new(point), "faisca", 12, COLORS.Vermelho, { scale = 0.8 })
	end
	Vfx.flash(origin, COLORS.Vermelho, 14, 3, 0.35)
	-- silhuetas vermelhas ao longo do avanço e rastro no corpo
	local caster = payload.caster
	local character = caster.Character
	local root = if character then partOf(character, "HumanoidRootPart") else nil
	if character and root then
		local duration = payload.duration or 0.2
		for k = 0, 2 do
			task.delay(duration * k / 3, function()
				if character.Parent then
					Vfx.afterimage(character, if k % 2 == 0 then COLORS.Vermelho else COLORS.Brasa, 0.35, 0.4)
				end
			end)
		end
		local trail = addTrail(root, 1.6, ColorSequence.new(COLORS.Vermelho, COLORS.Brasa), 0.3, 1)
		task.delay(duration + 0.15, function()
			dropTrail(trail, 0.4)
		end)
	end
end

-- ===== Mago =====

-- Orbe arcano (tutoriais da esfera de energia e da bola de fogo): miolo branco, duas cascas entalhadas e dois anéis
-- girando (Vfx.orb), fumaça escura atrás (o contorno que faz o brilho saltar), espiral de vento, brilho, faíscas e
-- rastro; no fim, estrela de impacto, esfera que estoura, anel e fumaça.
local function onOrb(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	local final = payload.index == 3
	local radius = if final then 1.3 else 0.85
	local colors = if final then { COLORS.Rosa, COLORS.Mana } else { COLORS.Mana, COLORS.Ciano }
	local _, _, dark = Vfx.tones(colors[1])
	AttackSounds.play("Orbe", origin, if final then 0.85 else rng:NextNumber(0.98, 1.1))
	local orb = Vfx.orb(radius, colors[1], 5)
	local body = carrier(5)
	local smoke = Vfx.emitter(body, "sombra", dark, { scale = radius * 0.8, speed = 0.4, life = 0.9 })
	smoke.Rate = 30
	smoke.Enabled = true
	local glow = Vfx.emitter(body, "brilho", colors[1], { scale = radius * 0.9 })
	glow.LockedToPart = true
	glow.Lifetime = NumberRange.new(0.1)
	glow.Rate = 40
	glow.Enabled = true
	local glitter = Vfx.emitter(body, "faisca", colors[2], { scale = 0.45, speed = 0.12, life = 1.2 })
	glitter.Rate = 40
	glitter.Enabled = true
	local trail = addTrail(body, radius * 0.8, ColorSequence.new(colors[1], colors[2]), 0.25, 1)
	trail.FaceCamera = true
	local light = Instance.new("PointLight")
	light.Color = colors[1]
	light.Range = 10
	light.Brightness = 2.5
	light.Parent = body
	local position, direction = origin, (target - origin).Unit
	local alive = true
	Vfx.spiral(function(): CFrame?
		if not alive then
			return nil
		end
		return CFrame.lookAt(position, position - direction)
	end, radius * 1.5, if final then 4.5 else 3, colors[2], 5, 16)
	local born = os.clock()
	fly(origin, target, payload.value or 110, lag, function(p: Vector3, d: Vector3)
		position, direction = p, d
		Vfx.orbAt(orb, p, os.clock() - born)
		body.CFrame = CFrame.new(p)
	end, function(p: Vector3, d: Vector3)
		alive = false
		Vfx.orbEnd(orb)
		glow.Enabled = false
		glitter.Enabled = false
		smoke.Enabled = false
		light:Destroy()
		dropTrail(trail, 0.3)
		AttackSounds.play("OrbeAcerta", p, rng:NextNumber(0.95, 1.1))
		Vfx.burst(CFrame.new(p), "impacto", 1, colors[2], { scale = if final then 1.3 else 0.75 })
		Vfx.burst(CFrame.new(p), "sombra", if final then 10 else 6, dark, { scale = if final then 1.4 else 0.9 })
		Vfx.sphere(p, radius, if final then 5.5 else 3.4, colors[1], 0.34)
		Vfx.shockwave(kit.towards(p, -d), 0.5, if final then 6 else 4, colors[2], 0.32)
		Vfx.burst(kit.towards(p, -d), "faisca", if final then 16 else 8, colors[2], { scale = 0.7, spread = 70 })
		if final then
			Vfx.shockwave(kit.towards(p, UP), 0.5, 6, colors[1], 0.4, { start = 0.2 })
			Vfx.burst(kit.towards(p, -d), "risco", 10, colors[1], { spread = 60 })
			Vfx.flash(p, colors[1], 14, 3, 0.3)
		end
	end)
end

-- Feixe de Mana (técnica do raio-laser): miolo branco e feixe largo que correm, dois raios entalhados que estalam em
-- volta (tutorial do raio), duas espirais girando no eixo do feixe, círculos rúnicos nas mãos e no alvo e anéis que
-- nascem nas mãos.
local function onManaBeam(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	local duration = math.max((payload.duration or 1.5) - lag, 0.2)
	local life = duration + 0.25
	local length = (target - origin).Magnitude
	local direction = if length > 0.1 then (target - origin).Unit else Vector3.zAxis
	local axis = CFrame.lookAt(origin, origin + direction)
	AttackSounds.play("Feixe", origin)
	local a0 = kit.attachmentAt(axis, life)
	local a1 = kit.attachmentAt(CFrame.lookAt(target, target + direction), life)
	local OUTER, CORE = 4.8, 1.8
	local outer = Vfx.beam(a0, a1, Vfx.TEX.Feixe, OUTER, COLORS.Mana, 2.5)
	local core = Vfx.beam(a0, a1, Vfx.TEX.Feixe, CORE, WHITE:Lerp(COLORS.Ciano, 0.25), 6)
	-- os raios ficam acesos enquanto o feixe dura e somem com ele
	local hold = duration / life
	Vfx.lightning(origin, target, COLORS.Ciano, 0.4, life, hold)
	local side = axis.RightVector * 0.5
	Vfx.lightning(origin + side, target - side, COLORS.Lilas, 0.3, life, hold)
	local spiralFrame = function(): CFrame?
		return axis
	end
	Vfx.spiral(spiralFrame, 1.9, length, COLORS.Ciano, life, 13)
	Vfx.spiral(spiralFrame, 1.4, length, COLORS.Lilas, life, -17)
	-- círculo mágico de frente para o feixe (a placa deita no plano normal à direção)
	local facing = CFrame.Angles(-math.pi / 2, 0, 0)
	Vfx.rune(axis * CFrame.new(0, 0, -0.6) * facing, 2.4, COLORS.Mana, life, 4)
	Vfx.rune(CFrame.lookAt(target, target + direction) * facing, 1.6, COLORS.Ciano, life, -5)
	local impact = kit.attachmentAt(kit.towards(target, -direction), life)
	local spray = Vfx.emitter(impact, "faisca", COLORS.Ciano, { scale = 0.7, spread = 70 })
	spray.Rate = 40
	spray.Enabled = true
	local crackle = Vfx.emitter(impact, "eletrico", COLORS.Ciano, { scale = 1.4 })
	crackle.Rate = 12
	crackle.Enabled = true
	local pulses = 0
	Vfx.run(life, function(t: number)
		local on = math.clamp(t / 0.08, 0, 1)
		local off = math.clamp((t - duration) / 0.2, 0, 1)
		local wave = 1 + 0.15 * math.sin(t * 30)
		outer.Width0 = OUTER * on * wave * (1 - off)
		outer.Width1 = outer.Width0 * 0.85
		core.Width0 = CORE * on * (1 - off)
		core.Width1 = core.Width0
		if t >= duration then
			spray.Enabled = false
			crackle.Enabled = false
		end
		local due = math.floor(t / 0.2)
		if due > pulses and t < duration then
			pulses = due
			local step = math.min(1.5 + (pulses % 3) * 2.5, length)
			Vfx.shockwave(kit.towards(origin + direction * step, direction), 0.6, 2.8, COLORS.Ciano, 0.28)
			Vfx.sphere(target, 0.4, 1.8, COLORS.Mana, 0.25)
		end
	end)
end

-- Correntes de elos (malha) que voam do cajado até o mob, com um brilho por baixo; seguram e se partem.
local function chainLinks(from: Vector3, to: Vector3, life: number, grow: number)
	local delta = to - from
	local length = delta.Magnitude
	if length < 0.5 then
		return
	end
	local LINK = 1.9 -- escala do elo
	local step = 0.56 * LINK * 0.8
	local count = math.floor(length / step)
	local look = CFrame.lookAt(from, to)
	local links: { MeshFx } = {}
	for i = 0, count do
		local fx = Vfx.mesh("Elo", life + 0.1, "")
		if fx then
			Vfx.place(
				fx,
				look * CFrame.new(0, 0, -i * step) * CFrame.Angles(0, 0, if i % 2 == 0 then 0 else math.pi / 2),
				Vector3.one * LINK
			)
			fx.part.Transparency = 1
			table.insert(links, fx)
		end
	end
	local a0 = kit.attachmentAt(look, life)
	local a1 = kit.attachmentAt(CFrame.lookAt(to, to + delta), life)
	local glow = Vfx.beam(a0, a1, Vfx.TEX.Feixe, 1.8, COLORS.Lilas, 4)
	Vfx.run(life, function(t: number)
		local shown = math.clamp(t / grow, 0, 1) * #links
		local out = math.clamp((t - (life - 0.25)) / 0.25, 0, 1)
		for index, fx in links do
			local color = if index % 2 == 0 then COLORS.Mana else COLORS.Lilas
			Vfx.paint(fx, color, if index <= shown then 0.05 + 0.95 * out else 1)
		end
		glow.Transparency = NumberSequence.new(0.35 + 0.65 * math.max(1 - math.clamp(t / grow, 0, 1), out))
	end)
end

-- Algemas: anéis de energia girando no mob e um círculo rúnico embaixo dele.
local function shackles(model: Model, duration: number)
	local primary = model.PrimaryPart
	if not primary then
		return
	end
	local _, size = model:GetBoundingBox()
	local radius = math.max(size.X, size.Z) * 0.6 + 0.4
	for index, height in { -0.15, 0.2 } do
		local fx = Vfx.mesh("Onda", duration + 0.2)
		if not fx then
			break
		end
		local spin = if index == 1 then 3 else -4
		local color = if index == 1 then COLORS.Mana else COLORS.Ciano
		Vfx.run(duration, function(t: number, alpha: number)
			if not primary.Parent then
				fx.part.Transparency = 1
				return
			end
			local grow = Vfx.outCubic(math.min(t / 0.15, 1))
			local r = radius * (1.6 - 0.6 * grow)
			Vfx.place(
				fx,
				primary.CFrame * CFrame.new(0, size.Y * height, 0) * CFrame.Angles(0, spin * t, 0),
				Vector3.new(r, 1, r)
			)
			Vfx.paint(fx, color, 0.1 + 0.9 * Vfx.ramp(alpha, 0.85, 1))
		end)
	end
	local floor = primary.Position - Vector3.new(0, size.Y / 2 - 0.1, 0)
	Vfx.rune(CFrame.new(floor), radius + 1.2, COLORS.Mana, duration, 1.2)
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
	Vfx.burst(CFrame.new(from), "brilho", 1, COLORS.Lilas, { scale = 0.6 })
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
					Vfx.burst(CFrame.new(primary.Position), "impacto", 1, COLORS.Lilas, { scale = 0.8 })
					Vfx.burst(CFrame.new(primary.Position), "eletrico", 3, COLORS.Mana, { scale = 1.4 })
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
	local floor = floorOf(payload.caster.Character, origin)
	AttackSounds.play("Protecao", origin)
	Vfx.dome(floor, radius * 0.55, COLORS.Ciano, 0.9)
	-- círculo PARADO, anel liso e raios pelo chão (antes: anel entalhado e parede girando = "redemoinho", 14/12)
	Vfx.rune(CFrame.new(floor + Vector3.new(0, 0.15, 0)), radius, COLORS.Mana, 1.2, 0, 0.3)
	Vfx.ring(CFrame.new(floor + Vector3.new(0, 0.25, 0)), 1, radius, COLORS.Ciano, 0.55)
	groundBolts(floor, 6, radius * 0.35, radius * 0.6, COLORS.Mana, 0.13)
	Vfx.burst(CFrame.new(floor + Vector3.new(0, 0.5, 0)), "eletrico", 4, COLORS.Ciano, { scale = 1.2 })
	Vfx.burst(kit.towards(floor, UP), "faisca", 20, COLORS.Ciano, { spread = 35 })
	Vfx.flash(origin, COLORS.Ciano, 20, 3, 0.5)
	local targets: { Model } = payload.targets or {}
	for _, model in targets do
		local primary = model.PrimaryPart
		if primary then
			Vfx.ring(kit.towards(primary.Position, UP), 1, 4, COLORS.Ciano, 0.4)
			Vfx.burst(kit.towards(primary.Position, UP), "faisca", 8, COLORS.Mana, { scale = 0.6, spread = 40 })
		end
	end
end

-- Explosão Etérea: dois círculos parados, raios da borda da área convergindo para o centro e coluna fina enquanto
-- carrega; depois esfera, domo, pilar de luz, três anéis lisos, cratera, fumaça e "impact frame". (Sem o vórtice e os
-- círculos girando: "redemoinho", designer 14/12.)
local function onEtherealBlast(payload: Remotes.SkillFxPayload, lag: number)
	local target = payload.target
	if not target then
		return
	end
	local delay = math.max((payload.value or 1) - lag, 0.15)
	local radius = payload.radius or 15
	Vfx.rune(CFrame.new(target + Vector3.new(0, 0.15, 0)), radius, COLORS.Mana, delay + 0.4, 0)
	Vfx.rune(CFrame.new(target + Vector3.new(0, 0.2, 0)), radius * 0.55, COLORS.Ciano, delay + 0.4, 0)
	Vfx.pillar(target, 0.7, 50, COLORS.Mana, delay)
	-- raios saindo da borda e indo para o centro, cada vez mais juntos até a explosão
	local convergeColors = { COLORS.Lilas, COLORS.Ciano, COLORS.Mana }
	local bolts = math.max(math.floor(delay / 0.09), 4)
	for k = 1, bolts do
		task.delay((k - 1) / bolts * delay * 0.9, function()
			local angle = rng:NextNumber(0, math.pi * 2)
			local reach = radius * rng:NextNumber(0.75, 1)
			local edge = target + Vector3.new(math.cos(angle) * reach, 0.35, math.sin(angle) * reach)
			local core = target + Vector3.new(0, rng:NextNumber(0.6, 2.4), 0)
			local color = convergeColors[(k - 1) % #convergeColors + 1]
			Vfx.lightning(edge, core, color, 0.14, 0.22)
			Vfx.burst(CFrame.new(edge), "eletrico", 1, color, { scale = 0.9 })
		end)
	end
	-- brilhos subindo da área enquanto ela carrega
	local area = kit.shapePart(
		CFrame.new(target + Vector3.new(0, 0.3, 0)),
		Vector3.new(radius * 1.6, 0.3, radius * 1.6),
		delay + 1
	)
	local motes = Vfx.emitter(area, "faisca", COLORS.Lilas, { scale = 0.6, speed = 0.2 })
	motes.Shape = Enum.ParticleEmitterShape.Cylinder
	motes.EmissionDirection = Enum.NormalId.Top
	motes.SpreadAngle = Vector2.new(10, 10)
	motes.Acceleration = Vector3.new(0, 8, 0)
	motes.Lifetime = NumberRange.new(0.6, 1)
	motes.Rate = 40
	motes.Enabled = true
	task.delay(delay, function()
		motes.Enabled = false
		AttackSounds.play("EtereoImpacto", target)
		AttackSounds.play("Estrondo", target)
		local center = target + Vector3.new(0, 1, 0)
		Vfx.sphere(center, 1, radius * 1.05, COLORS.Mana, 0.8, { hold = 0.2 })
		Vfx.sphere(center, 0.5, radius * 0.5, WHITE:Lerp(COLORS.Ciano, 0.3), 0.45, { texture = "", start = 0.15 })
		Vfx.dome(target, radius * 1.1, COLORS.Ciano, 0.8)
		Vfx.pillar(target, radius * 0.3, 60, COLORS.Ciano, 0.8)
		Vfx.ring(CFrame.new(target + Vector3.new(0, 0.3, 0)), 2, radius * 2.2, COLORS.Mana, 0.7, 2.6)
		task.delay(0.07, function()
			Vfx.ring(CFrame.new(target + Vector3.new(0, 0.36, 0)), 1, radius * 1.5, COLORS.Ciano, 0.55)
		end)
		task.delay(0.14, function()
			Vfx.ring(CFrame.new(target + Vector3.new(0, 0.42, 0)), 1, radius * 1.05, COLORS.Rosa, 0.45)
		end)
		groundBolts(target, 8, radius * 0.55, radius * 1.05, COLORS.Lilas, 0.17)
		Vfx.crater(target, radius * 0.45, 10, 2, 8)
		Vfx.burst(CFrame.new(center + Vector3.new(0, 2, 0)), "impacto", 1, COLORS.Ciano, { scale = 3 })
		Vfx.burst(kit.towards(center, UP), "faisca", 40, COLORS.Lilas, { scale = 1.2, speed = 1.4 })
		Vfx.burst(kit.towards(center, UP), "risco", 24, COLORS.Ciano, { spread = 85, speed = 1.4 })
		Vfx.burst(kit.towards(target, UP), "fumaca", 10, COLORS.Lilas:Lerp(DUST, 0.5), { scale = 1.3, spread = 85 })
		Vfx.flash(center, COLORS.Mana, 40, 6, 0.8)
		if feels(payload.caster, target, 70) then
			Vfx.impactFrame(COLORS.Mana)
			Vfx.shake(2.2, 0.45)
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
			Vfx.pillar(tip, 0.4, 60, COLORS.Mana, 0.5)
			Vfx.burst(CFrame.new(tip), "brilho", 1, COLORS.Ciano, { scale = 1 })
		else
			local color = if value == "final" then COLORS.Rosa else COLORS.Ciano
			Vfx.burst(CFrame.new(tip), "brilho", 1, color, { scale = if value == "final" then 0.7 else 0.45 })
			Vfx.burst(CFrame.new(tip), "faisca", 5, color, { scale = 0.5, speed = 0.4 })
		end
	elseif name == "Carga" then
		if value == "etereo" then
			AttackSounds.play("EtereoCarga", tip)
			Vfx.sphere(tip, 2.6, 0.3, COLORS.Lilas, 0.6, { hold = 0.9, start = 0.3 })
			local ball = kit.shapePart(CFrame.new(tip), Vector3.one * 5, 1)
			local gather = Vfx.emitter(ball, "faisca", COLORS.Lilas, { scale = 0.5 })
			gather.Shape = Enum.ParticleEmitterShape.Sphere
			gather.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
			gather.Speed = NumberRange.new(6, 9)
			gather.Lifetime = NumberRange.new(0.35, 0.5)
			gather:Emit(30)
		elseif value == "puxa" then
			Vfx.burst(CFrame.new(tip), "brilho", 1, COLORS.Lilas, { scale = 0.6 })
		end
	elseif name == "Aura" and value == "protecao" then
		Vfx.burst(CFrame.new(tip), "brilho", 1, COLORS.Ciano, { scale = 0.8 })
		Vfx.shockwave(kit.towards(tip, UP), 0.5, 2.5, COLORS.Ciano, 0.3)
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
	local direction = if (target - origin).Magnitude > 0.1 then (target - origin).Unit else Vector3.zAxis
	Vfx.boom(CFrame.lookAt(origin, origin + direction), if final then 2.2 else 1.6, glow, 0.28)
	local arrow = arrowModel(if final then 1.9 else 1.5, head, glow, 5)
	local trail = addTrail(arrow.body, 0.35, ColorSequence.new(head, glow), 0.22, 1)
	fly(origin, target, payload.value or 160, lag, function(position: Vector3, d: Vector3)
		arrow.set(CFrame.lookAt(position, position + d))
	end, function(position: Vector3, d: Vector3)
		AttackSounds.play("FlechaAcerta", position, rng:NextNumber(0.95, 1.1))
		Vfx.burst(CFrame.new(position), "impacto", 1, head, { scale = if final then 1.1 else 0.75 })
		Vfx.burst(kit.towards(position, -d), "faisca", if final then 14 else 8, glow, { scale = 0.75, spread = 60 })
		Vfx.shockwave(kit.towards(position, -d), 0.4, if final then 3.6 else 2.4, glow, 0.3)
		dropTrail(trail, 0.25)
		-- a flecha fica um instante cravada e some
		arrow.set(CFrame.lookAt(position - d * 0.6, position + d))
		Vfx.run(0.4, function(_t: number, alpha: number)
			arrow.fade(alpha)
			if alpha >= 1 then
				arrow.destroy()
			end
		end)
	end)
end

-- Flecha Perfurante: flecha envolta numa AURA (o designer, 13/12: aparência flamejante, mas aura, não labaredas; v2
-- pelas referências dele): um cometa de línguas afiadas (PAuraLinguas) que saem para trás da flecha e ficam no
-- caminho, brilho na ponta, rastro e luz; no fim, um leque de línguas espirrando do alvo, brilho, pontinhos e lascas.
local function onPiercingArrow(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	AttackSounds.play("Flecha", origin, 0.9)
	AttackSounds.play("Brilho", origin, 0.8)
	local direction = if (target - origin).Magnitude > 0.1 then (target - origin).Unit else Vector3.zAxis
	Vfx.boom(CFrame.lookAt(origin, origin + direction), 2, COLORS.Brasa, 0.3)
	Vfx.boom(CFrame.lookAt(origin + direction, origin + direction * 2), 2.8, COLORS.Amarelo, 0.35)
	local arrow = arrowModel(2.2, COLORS.Brasa, COLORS.Amarelo, 5)
	local trail = addTrail(arrow.body, 0.8, ColorSequence.new(COLORS.Amarelo, COLORS.Vermelho), 0.35, 1.2)
	local embers = Vfx.emitter(arrow.body, "faisca", COLORS.Amarelo, { scale = 0.4, speed = 0.15 })
	embers.Rate = 30
	embers.Enabled = true
	local light = Instance.new("PointLight")
	light.Color = COLORS.Brasa
	light.Range = 14
	light.Brightness = 3
	light.Parent = arrow.body
	-- cometa: as línguas saem pela face de trás (+Z: a flecha olha para -Z) e ficam no mundo; a flecha cruza 20 studs
	-- em ~0,13 s, então só o que fica no caminho aparece
	local comet = Vfx.emitter(
		arrow.body,
		"linguas",
		COLORS.Brasa,
		{ scale = 1.1, speed = 2.4, spread = 10, life = 0.7, color2 = COLORS.Rosa }
	)
	comet.EmissionDirection = Enum.NormalId.Back
	comet.Acceleration = Vector3.zero
	comet.Rate = 120
	comet.Enabled = true
	local glow = Vfx.emitter(arrow.body, "auraBrilho", WHITE:Lerp(COLORS.Amarelo, 0.4), { scale = 0.45, life = 0.3 })
	glow.ZOffset = 0
	glow.Rate = 25
	glow.Enabled = true
	fly(origin, target, payload.value or 150, lag, function(p: Vector3, d: Vector3)
		arrow.set(CFrame.lookAt(p, p + d))
	end, function(p: Vector3, d: Vector3)
		comet.Enabled = false
		glow.Enabled = false
		embers.Enabled = false
		light:Destroy()
		dropTrail(trail, 0.4)
		arrow.fade(1)
		task.delay(0.5, arrow.destroy)
		AttackSounds.play("FlechaAcerta", p, 0.85)
		Vfx.burst(CFrame.new(p), "impacto", 1, COLORS.Brasa, { scale = 1.4 })
		Vfx.burst(
			kit.towards(p, -d),
			"linguas",
			9,
			COLORS.Brasa,
			{ scale = 1.3, speed = 2.2, spread = 75, color2 = COLORS.Rosa }
		)
		Vfx.burst(CFrame.new(p), "auraBrilho", 1, WHITE:Lerp(COLORS.Amarelo, 0.4), { scale = 0.8, life = 0.5 })
		Vfx.burst(kit.towards(p, UP), "pontos", 6, COLORS.Amarelo, { scale = 1.1, spread = 70 })
		Vfx.burst(kit.towards(p, UP), "lasca", 8, COLORS.Rosa, { scale = 1.2, spread = 80, color2 = COLORS.Brasa })
		Vfx.burst(kit.towards(p, -d), "faisca", 14, COLORS.Amarelo, { scale = 0.7, spread = 70 })
		Vfx.burst(CFrame.new(p), "brilho", 1, COLORS.Amarelo, { scale = 1.1 })
		Vfx.flash(p, COLORS.Brasa, 16, 4, 0.4)
	end)
end

-- Chuva de Flechas: círculo verde parado no chão, anéis lisos que se fecham (gravidade) e flechas caindo do céu.
-- (Sem a borda que girava nem os anéis entalhados: "redemoinho", designer 14/12.)
local function onArrowRain(payload: Remotes.SkillFxPayload, lag: number)
	local target = payload.target
	if not target then
		return
	end
	local delay = math.max((payload.value or 0.5) - lag, 0.05)
	local duration = payload.duration or 1.5
	local radius = payload.radius or 9
	local life = delay + duration + 0.5
	local ground = CFrame.new(target + Vector3.new(0, 0.2, 0))
	Vfx.rune(ground, radius, COLORS.Menta, life, 0)
	for k = 0, math.floor((delay + duration) / 0.35) do
		task.delay(k * 0.35, function()
			Vfx.ring(
				CFrame.new(target + Vector3.new(0, 0.3 + (k % 2) * 0.05, 0)),
				radius,
				1.5,
				if k % 2 == 0 then COLORS.Indigo else COLORS.Menta,
				0.45
			)
		end)
	end
	local count = 22
	for i = 1, count do
		local at = delay + (i - 1) / count * duration + rng:NextNumber(-0.05, 0.05)
		task.delay(math.max(at - 0.22, 0), function()
			local angle = rng:NextNumber(0, math.pi * 2)
			local distance = radius * math.sqrt(rng:NextNumber())
			local spot = target + Vector3.new(math.cos(angle) * distance, 0.2, math.sin(angle) * distance)
			local from = spot + Vector3.new(rng:NextNumber(-3, 3), 32, rng:NextNumber(-3, 3))
			local arrow = arrowModel(1.8, COLORS.Indigo, COLORS.Menta, 2.5)
			local trail = addTrail(arrow.body, 0.3, ColorSequence.new(COLORS.Menta, COLORS.Indigo), 0.18)
			if i % 4 == 1 then
				AttackSounds.play("Flecha", from, rng:NextNumber(1.05, 1.25))
			end
			fly(from, spot, 150, 0, function(position: Vector3, direction: Vector3)
				arrow.set(CFrame.lookAt(position, position + direction))
			end, function(position: Vector3, direction: Vector3)
				if i % 3 == 0 then
					AttackSounds.play("FlechaAcerta", position, rng:NextNumber(1, 1.2))
				end
				dropTrail(trail, 0.2)
				Vfx.burst(kit.towards(position, UP), "faisca", 5, COLORS.Menta, { scale = 0.6, spread = 50 })
				Vfx.shockwave(kit.towards(position, UP), 0.4, 2.6, COLORS.Menta, 0.3)
				if i % 2 == 0 then
					Vfx.burst(kit.towards(position, UP), "fumaca", 2, DUST, { scale = 0.45, spread = 60 })
				end
				arrow.set(CFrame.lookAt(position - direction * 0.8, position + direction))
				task.delay(0.5, function()
					Vfx.run(0.25, function(_t: number, alpha: number)
						arrow.fade(alpha)
						if alpha >= 1 then
							arrow.destroy()
						end
					end)
				end)
			end)
		end)
	end
end

-- Ícaro: asas de penas (malha) nas costas batendo, arco espiritual dourado à frente com a corda de luz e penas caindo.
local function icarusWings(character: Model, life: number)
	local torso = partOf(character, "UpperTorso")
	if not torso then
		return
	end
	type Wing = { fx: MeshFx, side: number }
	local wings: { Wing } = {}
	for _, side in { 1, -1 } do
		local fx = Vfx.mesh(if side > 0 then "AsaD" else "AsaE", life + 0.2)
		if fx then
			table.insert(wings, { fx = fx, side = side })
		end
	end
	local drift = kit.shapePart(torso.CFrame, Vector3.new(6, 2, 1), life + 1.5)
	follow(drift, torso, CFrame.new(0, 1.2, 1.2), life)
	local falling = Vfx.emitter(drift, "pena", COLORS.Amarelo, { color2 = COLORS.Ciano })
	falling.Rate = 12
	falling.Enabled = true
	Vfx.run(life, function(t: number)
		if not torso.Parent then
			return
		end
		local open = Vfx.outCubic(math.min(t / 0.3, 1))
		local close = math.clamp((t - (life - 0.3)) / 0.3, 0, 1)
		local flap = math.sin(t * 7) * math.rad(14)
		for _, wing in wings do
			local scale = 0.25 + 0.75 * open * (1 - 0.6 * close)
			local frame = torso.CFrame
				* CFrame.new(wing.side * 0.3, 0.35, 0.55)
				* CFrame.Angles(0, -wing.side * math.rad(18), wing.side * (flap - math.rad(10) * (1 - open)))
			Vfx.place(wing.fx, frame, Vector3.one * scale)
			Vfx.paint(wing.fx, COLORS.Ouro:Lerp(COLORS.Amarelo, 0.4), 0.05 + 0.95 * close)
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
	local bow = Vfx.mesh("Arco", life + 0.2, "")
	local blades = Vfx.mesh("ArcoLaminas", life + 0.2, "")
	if not bow then
		return
	end
	-- corda de luz entre as pontas (Attachments presos na própria malha do arco: pontas em (0, ±5, 2,2) da origem)
	local stringAttachments: { Attachment } = {}
	for _, y in { 5, -5 } do
		local attachment = Instance.new("Attachment")
		attachment.Position = FLIP_Y:PointToObjectSpace(Vector3.new(0, y, 2.2) - bow.center)
		attachment.Parent = bow.part
		table.insert(stringAttachments, attachment)
	end
	local cord = Vfx.beam(stringAttachments[1], stringAttachments[2], Vfx.TEX.Feixe, 0.25, WHITE, 0)
	cord.Segments = 1
	local offset = CFrame.new(-0.6, 1.4, -3.4)
	Vfx.run(life, function(t: number)
		if not root.Parent then
			return
		end
		local show = math.clamp(t / 0.25, 0, 1)
		local hide = math.clamp((t - (life - 0.3)) / 0.3, 0, 1)
		local fade = math.max(1 - show, hide)
		local frame = root.CFrame * offset
		Vfx.place(bow, frame, Vector3.one * (0.7 + 0.3 * show))
		Vfx.paint(bow, COLORS.Ouro, 0.05 + 0.95 * fade)
		if blades then
			Vfx.place(blades, frame, Vector3.one * (0.7 + 0.3 * show))
			Vfx.paint(blades, COLORS.Ciano, 0.25 + 0.75 * fade)
		end
		cord.Transparency = NumberSequence.new(0.1 + 0.9 * fade)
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
		-- anéis lisos e raios pelo chão (antes: anéis entalhados e tornado = "redemoinho", designer 14/12)
		Vfx.ring(CFrame.new(floor + Vector3.new(0, 0.3, 0)), 1, 14, COLORS.Ouro, 0.55)
		task.delay(0.1, function()
			Vfx.ring(CFrame.new(floor + Vector3.new(0, 0.36, 0)), 1, 9, COLORS.Ciano, 0.45)
		end)
		groundBolts(floor, 6, 3.5, 6, COLORS.Ouro, 0.14)
		Vfx.burst(CFrame.new(floor + Vector3.new(0, 0.5, 0)), "eletrico", 4, COLORS.Ciano, { scale = 1.1 })
		Vfx.burst(kit.towards(floor, UP), "fumaca", 6, DUST, { spread = 80, scale = 0.7 })
		Vfx.burst(kit.towards(root.Position, UP), "pena", 18, COLORS.Amarelo, { speed = 4, color2 = COLORS.Ciano })
		Vfx.flash(root.Position, COLORS.Ouro, 20, 4, 0.6)
	end
end

local function onIcarusShot(payload: Remotes.SkillFxPayload, lag: number)
	local origin, target = payload.origin, payload.target
	if not origin or not target then
		return
	end
	AttackSounds.play("IcaroTiro", origin, rng:NextNumber(0.95, 1.05))
	AttackSounds.play("Flecha", origin, 0.8)
	local final = payload.index == 5
	local direction = if (target - origin).Magnitude > 0.1 then (target - origin).Unit else Vector3.zAxis
	Vfx.boom(CFrame.lookAt(origin, origin + direction), 3, COLORS.Ouro, 0.35)
	local arrow = arrowModel(3, COLORS.Ciano, COLORS.Ouro, 5)
	local trail = addTrail(arrow.body, 1.1, ColorSequence.new(COLORS.Ouro, COLORS.Ciano), 0.4, 1.4)
	-- feixe de luz do arco até a flecha (fica para trás e some)
	local from = kit.attachmentAt(CFrame.new(origin), 1.6)
	local to = Instance.new("Attachment")
	to.Parent = arrow.body
	local ray = Vfx.beam(from, to, Vfx.TEX.Feixe, 1.4, COLORS.Ciano, 4)
	-- (a espiral que girava atrás da flecha saiu: "redemoinho", designer 14/12)
	fly(origin, target, payload.value or 220, lag, function(p: Vector3, d: Vector3)
		arrow.set(CFrame.lookAt(p, p + d))
	end, function(p: Vector3, d: Vector3)
		dropTrail(trail, 0.4)
		arrow.fade(1)
		to.Parent = kit.folder():FindFirstChild("Ancora") or arrow.body
		to.WorldPosition = p
		Debris:AddItem(to, 0.6)
		task.delay(0.6, arrow.destroy)
		Vfx.run(0.4, function(_t: number, alpha: number)
			ray.Transparency = NumberSequence.new(0.2 + 0.8 * alpha)
		end)
		AttackSounds.play("IcaroAcerta", p, rng:NextNumber(0.95, 1.05))
		AttackSounds.play("FlechaAcerta", p, 0.8)
		local ground = p - Vector3.new(0, 0.5, 0)
		Vfx.pillar(ground, 1.8, 40, COLORS.Ciano, 0.7)
		Vfx.ring(CFrame.new(ground + Vector3.new(0, 0.6, 0)), 1, 10, COLORS.Ouro, 0.5)
		task.delay(0.08, function()
			Vfx.ring(CFrame.new(ground + Vector3.new(0, 0.66, 0)), 1, 6.5, COLORS.Ciano, 0.4)
		end)
		groundBolts(ground, 4, 2.5, 4.5, COLORS.Ouro, 0.12)
		Vfx.spikes(ground, 8, 3, 3.5, COLORS.Ouro, 0.9)
		Vfx.crater(ground, 2.4, 8, 1.3, 5)
		Vfx.burst(
			CFrame.new(p + Vector3.new(0, 1.5, 0)),
			"impacto",
			1,
			COLORS.Ouro,
			{ scale = if final then 2.2 else 1.5 }
		)
		Vfx.burst(kit.towards(p, UP), "faisca", 18, COLORS.Ouro, { scale = 0.9 })
		Vfx.burst(kit.towards(p, -d), "risco", 10, COLORS.Amarelo, { spread = 60 })
		Vfx.burst(kit.towards(p, UP), "fumaca", 8, DUST, { scale = 1.1, spread = 80 })
		Vfx.flash(p, COLORS.Ciano, 22, 4, 0.5)
		if feels(payload.caster, p, 50) then
			Vfx.shake(if final then 1.8 else 1, 0.3)
			if payload.caster == localPlayer then
				kit.fovKick()
			end
			if final then
				Vfx.impactFrame(COLORS.Ouro)
				if payload.caster == localPlayer then
					kit.screenLines()
				end
			end
		end
	end)
end

local function onArcherMarker(character: Model, name: string, value: string)
	local bow = weaponTip(character, "E", 0.2)
	if not bow then
		return
	end
	local root = partOf(character, "HumanoidRootPart")
	local facing = if root then root.CFrame.LookVector else Vector3.zAxis
	if name == "Solta" then
		if value == "ceu" then
			-- flecha brilhando subindo para o céu (a chuva cai depois, pelo SkillFx)
			AttackSounds.play("Flecha", bow, 1.2)
			Vfx.boom(CFrame.lookAt(bow, bow + UP), 1.8, COLORS.Menta, 0.3)
			local arrow = arrowModel(2, COLORS.Menta, COLORS.Indigo, 1.2)
			addTrail(arrow.body, 0.4, ColorSequence.new(COLORS.Menta, COLORS.Indigo), 0.3)
			fly(bow, bow + Vector3.new(0, 45, 0), 140, 0, function(position: Vector3, direction: Vector3)
				arrow.set(CFrame.lookAt(position, position + direction))
			end, function()
				arrow.destroy()
			end)
		elseif value == "fogo" then
			Vfx.burst(CFrame.new(bow), "brilho", 1, COLORS.Amarelo, { scale = 0.7 })
			Vfx.burst(kit.towards(bow, facing), "faisca", 8, COLORS.Brasa, { scale = 0.6, speed = 1.5, spread = 40 })
		else
			local color = if value == "final"
				then COLORS.Amarelo
				elseif value == "icaro" then COLORS.Ouro
				else COLORS.Menta
			Vfx.burst(CFrame.new(bow), "brilho", 1, color, { scale = if value == "icaro" then 0.9 else 0.4 })
			Vfx.burst(kit.towards(bow, facing), "faisca", 4, color, { scale = 0.5, spread = 40 })
		end
	elseif name == "Carga" then
		if value == "fogo" then
			-- a carga da Flecha Perfurante: línguas de aura sobem do arco
			AttackSounds.play("Brilho", bow, 0.9)
			Vfx.burst(
				kit.towards(bow, UP),
				"linguas",
				6,
				COLORS.Brasa,
				{ scale = 0.7, spread = 35, color2 = COLORS.Rosa }
			)
			Vfx.burst(kit.towards(bow, UP), "pontos", 3, COLORS.Amarelo, { scale = 0.7, spread = 40 })
			Vfx.burst(CFrame.new(bow), "brilho", 1, COLORS.Brasa, { scale = 0.6 })
		elseif value == "icaro" then
			AttackSounds.play("Invoca", bow)
			Vfx.burst(CFrame.new(bow), "brilho", 1, COLORS.Ouro, { scale = 1 })
			Vfx.burst(CFrame.new(bow), "faisca", 12, COLORS.Ouro, { scale = 0.7 })
		end
	elseif name == "Aura" and value == "veloz" and root then
		-- a aura acende: raios sobem do chão em volta do corpo e correm pelo chão (sem o tornado e sem os anéis
		-- entalhados, que pareciam redemoinho: designer, 14/12)
		AttackSounds.play("Brilho", root.Position)
		local floor = kit.floorBelow(character, root)
		local turn = rng:NextNumber(0, math.pi * 2)
		for k = 1, 4 do
			local angle = turn + k / 4 * math.pi * 2
			local foot = floor + Vector3.new(math.cos(angle) * 1.3, 0.2, math.sin(angle) * 1.3)
			local top = root.Position
				+ Vector3.new(math.cos(angle) * 0.6, rng:NextNumber(2.2, 3.4), math.sin(angle) * 0.6)
			task.delay(k * 0.03, function()
				Vfx.lightning(foot, top, if k % 2 == 0 then COLORS.Azul else COLORS.Verde, 0.18, 0.35)
			end)
		end
		groundBolts(floor, 6, 3.5, 5.5, COLORS.Verde, 0.13)
		Vfx.burst(CFrame.new(root.Position), "eletrico", 6, COLORS.Verde, { scale = 1 })
		Vfx.burst(kit.towards(root.Position, UP), "risco", 16, COLORS.Verde, { spread = 30 })
		Vfx.flash(root.Position, COLORS.Verde, 16, 3, 0.5)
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
			if item:GetAttribute("Persistente") then
				Vfx.fadeEmitter(item, 0.35) -- a partícula vive a aura inteira (o círculo do chão): some aos poucos
			else
				item.Enabled = false
			end
			Debris:AddItem(item, 3.4) -- as partículas da aura vivem até 3,2 s: terminam o próprio fade
		elseif item:IsA("Attachment") or item:IsA("BasePart") then
			Debris:AddItem(item, 3.5) -- os emissores dentro dele terminam as partículas antes
		elseif item:IsA("Trail") then
			dropTrail(item, 0.6)
		else
			item:Destroy()
		end
	end
end

-- Aura do corpo (Bastião, Veloz e, desde a v3 do Lutador, o Foco Interior), pelo tutorial do Twist VFX (13/12): as
-- camadas de partícula de Vfx.auraBody (do tamanho do corpo: a conta usa a altura do quadril, um avatar maior ganha uma
-- aura maior) e um contorno (Highlight) claro na cor, quase sem preenchimento (como no tutorial). Sem `outline` (Foco),
-- o contorno é o do servidor. Devolve as peças, a 1ª sempre presa ao corpo (some com ele: renascer refaz a aura).
local function bodyAura(character: Model, root: BasePart, main: Color3, outline: boolean): { Instance }
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local drop = root.Size.Y / 2 + (if humanoid then humanoid.HipHeight else 2)
	local items: { Instance } = {}
	if outline then
		local highlight = Instance.new("Highlight")
		highlight.Name = "AuraContorno"
		highlight.FillColor = main
		highlight.FillTransparency = 0.9
		highlight.OutlineColor = WHITE:Lerp(main, 0.4)
		highlight.OutlineTransparency = 0.2
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Adornee = character
		highlight.Parent = character
		table.insert(items, highlight)
	else
		local mark = Instance.new("Folder") -- marca vazia no corpo: o refreshAura vê pela 1ª peça se o corpo é o mesmo
		mark.Name = "AuraMarca"
		mark.Parent = character
		table.insert(items, mark)
	end
	local hands: { BasePart } = {}
	for _, name in { "LeftHand", "RightHand", "Left Arm", "Right Arm" } do
		local hand = partOf(character, name)
		if hand then
			table.insert(hands, hand)
		end
	end
	for _, item in Vfx.auraBody(root, main, math.clamp(drop / 3, 0.6, 2.5), drop, hands) do
		table.insert(items, item)
	end
	return items
end

local function refreshAura(player: Player)
	local kind = player:GetAttribute(Keys.PlayerAttr.Aura)
	local untilTime = numberAttr(player, Keys.PlayerAttr.AuraUntil)
	local remaining = untilTime - serverNow()
	if not (kind == "Bastiao" or kind == "Veloz") or remaining <= 0 then
		-- Foco Interior (Lutador; o único bônus de dano): aura azul pelo prazo do bônus (GDD: "aura azul visível para o
		-- grupo"). O contorno continua o Highlight do servidor (DamageBonusAura).
		local focusLeft = numberAttr(player, Keys.PlayerAttr.DamageBonusUntil) - serverNow()
		if focusLeft > 0 then
			kind, remaining = "Foco", focusLeft
		end
	end
	local character = player.Character
	local root = if character then partOf(character, "HumanoidRootPart") else nil
	local wanted = if (kind == "Bastiao" or kind == "Veloz" or kind == "Foco")
			and remaining > 0
			and root
		then kind
		else nil
	local current = auras[player]
	-- a mesma aura renovada continua (só o prazo muda); senão, troca
	local first: Instance? = if current then current.items[1] else nil
	local same = current ~= nil and current.kind == wanted and first ~= nil and first.Parent ~= nil
	if not same then
		clearAura(player)
		if wanted and root and character then
			local items = if wanted == "Bastiao"
				then bodyAura(character, root, COLORS.Ouro, true)
				elseif wanted == "Foco" then bodyAura(character, root, COLORS.Azul, false)
				else bodyAura(character, root, COLORS.Verde, true)
			if wanted == "Foco" then
				local light = Instance.new("PointLight")
				light.Color = COLORS.Azul
				light.Range = 10
				light.Brightness = 1.2
				light.Parent = root
				table.insert(items, light)
			elseif wanted == "Bastiao" then
				local light = Instance.new("PointLight")
				light.Color = COLORS.Ouro
				light.Range = 11
				light.Brightness = 1.4
				light.Parent = root
				table.insert(items, light)
			else
				local torso = partOf(character, "UpperTorso")
				if torso then
					local trail = addTrail(torso, 0.9, ColorSequence.new(COLORS.Verde, COLORS.Azul), 0.35, 1)
					trail.Transparency = kit.seq({ { 0, 0.4 }, { 1, 1 } })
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

-- Bolha de colmeia (Esfera com a textura VfxHex) que segue o jogador; estilhaça quando o escudo acaba.
local shields: { [Player]: MeshFx } = {}
local shieldToken: { [Player]: number } = {}
local BUBBLE_RADIUS = 3.5

local function refreshShield(player: Player)
	local shield = numberAttr(player, Keys.PlayerAttr.Shield)
	local maxShield = math.max(numberAttr(player, Keys.PlayerAttr.ShieldMax), 1)
	local untilTime = numberAttr(player, Keys.PlayerAttr.ShieldUntil)
	local remaining = untilTime - serverNow()
	local character = player.Character
	local root = if character then partOf(character, "HumanoidRootPart") else nil
	local bubble = shields[player]
	if shield > 0 and remaining > 0 and root then
		if not bubble or not bubble.part.Parent then
			local made = Vfx.mesh("Esfera", 3600, Vfx.TEX.Hex)
			if made then
				made.part.Name = "BolhaDeProtecao"
				Vfx.place(made, root.CFrame, Vector3.one * BUBBLE_RADIUS * 0.3)
				follow(made.part, root, CFrame.new(0, 0.3, 0) * FLIP_Y, 3600)
				kit.animate(0.2, function(alpha: number)
					made.part.Size = made.base * BUBBLE_RADIUS * (0.3 + 0.7 * Vfx.outCubic(alpha))
				end)
				Vfx.paint(made, COLORS.Ciano, 0.5)
				shields[player] = made
				bubble = made
			end
		end
		if bubble then
			bubble.part.Transparency = 0.5 + 0.35 * (1 - math.clamp(shield / maxShield, 0, 1))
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
		local position = bubble.part.Position
		if broke then
			AttackSounds.play("OrbeAcerta", position, 1.25)
			Vfx.burst(CFrame.new(position), "impacto", 1, COLORS.Ciano, { scale = 1.2 })
			shatter(position, BUBBLE_RADIUS, COLORS.Ciano, 12, 0.6)
			Vfx.burst(CFrame.new(position), "faisca", 20, COLORS.Ciano, { scale = 0.7 })
		end
		local start = bubble.part.Transparency
		local part = bubble.part
		local base = bubble.base
		kit.animate(0.25, function(alpha: number)
			if broke then
				part.Size = base * BUBBLE_RADIUS * (1 + 0.3 * alpha)
			end
			part.Transparency = start + (1 - start) * alpha
			if alpha >= 1 then
				part:Destroy()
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
		onTempestStart(character, track)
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
	for _, name in { Keys.PlayerAttr.Aura, Keys.PlayerAttr.AuraUntil, Keys.PlayerAttr.DamageBonusUntil } do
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
	Vfx.preload()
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
			bubble.part:Destroy()
			shields[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return ClassFxController
