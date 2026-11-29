--!strict
-- Peças principais da caverna da Torre 1 (Guia de Designer, fases 8 e 9; malhas do scripts/torre1-pecas.py em
-- ServerStorage.Torre1Modelos.Pecas e cristais de ServerStorage.Torre1Modelos.Ambientes):
-- - Portal da Dobra: plataforma redonda de pedra com um círculo de runas, três Cristais Errantes girando em cima
--   (o cliente gira: tag "Gira") e uma coluna de luz enquanto alguém espera nele.
-- - Placas rúnicas (as placas que acendem o Portal): pedra hexagonal com uma runa que acende.
-- - Véu de Cristal: parede de cristais na garganta da Gruta do Portal; estilhaça quando a passagem abre.
-- - Ponte dos Poceiros: tábuas e corrimãos de metal de Áuren sobre o rio de lava (Poços de Calor).
-- Sem os modelos no place (ex.: `rojo build`), cada peça vira um bloco simples (o jogo continua funcionando).
-- Números em Balance/Caverns > pieces.

local CollectionService: CollectionService = game:GetService("CollectionService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")
local TweenService: TweenService = game:GetService("TweenService")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)

export type PortalState = "Idle" | "Lit" | "Waiting"
export type Portal = { model: Model, center: Vector3, setState: (state: PortalState) -> () }
export type Veil = { collider: Part, shatter: () -> () }

local SPIN_TAG = "Gira" -- client/Controllers/CaveFxController: gira (e faz flutuar) o modelo em volta do pivô
local STONE = Color3.fromRGB(200, 192, 218) -- pedra lavrada do lobby (a do pedestal do Coração do Abismo)
local RUNE_IDLE = Color3.fromRGB(70, 56, 104)
local RUNE_LIT = Color3.fromRGB(150, 96, 255)
local WOOD = Color3.fromRGB(104, 74, 52)
local AUREN_METAL = Color3.fromRGB(140, 122, 78) -- Áuren envelhecido (#8C7A4E)

local CavernPieces = {}

local function template(folderName: string, name: string): Model?
	local root = ServerStorage:FindFirstChild("Torre1Modelos")
	local folder = root and root:FindFirstChild(folderName)
	local item = folder and folder:FindFirstChild(name)
	return if item and item:IsA("Model") then item else nil
end

local function settle(part: BasePart, collide: boolean)
	part.Anchored = true
	part.CanCollide = collide
	part.CanQuery = collide
	part.CanTouch = false
	part.CastShadow = false
end

local function block(name: string, size: Vector3, cframe: CFrame, parent: Instance, collide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	settle(p, collide)
	p.Parent = parent
	return p
end

-- Os modelos guardados da Torre 1 (ServerStorage.Torre1Modelos, montados na origem do .py) têm o pivô no CENTRO da
-- peça principal: com PrimaryPart, o Roblox ignora o WorldPivot que o script de cache põe na origem. Compensa aqui
-- para a ORIGEM (a base) ir para `cframe`; sem compensar, drusas e Portal ficavam meio enterrados e as raízes, dentro
-- do teto. Os de outros caches (Gotas do lobby) continuam pelo pivô.
local function clone(model: Model, cframe: CFrame, scale: number, parent: Instance): Model
	local copy = model:Clone()
	local target = cframe
	local tower = ServerStorage:FindFirstChild("Torre1Modelos")
	if tower and model:IsDescendantOf(tower) then
		local pivot = model:GetPivot()
		target = cframe * CFrame.new(pivot.Position * scale) * pivot.Rotation
	end
	if scale ~= 1 then
		copy:ScaleTo(scale) -- em volta do pivô
	end
	copy:PivotTo(target)
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			settle(d, false)
		end
	end
	copy.Parent = parent
	return copy
end

-- Cristal em três tons (como o Coração do Abismo): claras e médias Neon, escuras sem brilho
local function paintCrystal(model: Model)
	local tones = Caverns.decor.crystalTones
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			if p.Name == "Claro" then
				p.Material, p.Color = Enum.Material.Neon, tones[1]
			elseif p.Name == "Medio" then
				p.Material, p.Color = Enum.Material.Neon, tones[2]
			else
				p.Material, p.Color = Enum.Material.SmoothPlastic, tones[3]
				p.Reflectance = 0.25
			end
		end
	end
end

-- Modelo que o cliente gira em volta do pivô (graus por segundo) e faz flutuar (studs, sobe e desce)
function CavernPieces.spin(model: Model, degreesPerSecond: number, bob: number?)
	model:SetAttribute("GiraGrausPorSegundo", degreesPerSecond)
	model:SetAttribute("Flutua", bob or 0)
	model:SetAttribute("PivoBase", model:GetPivot())
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- chega inteiro (gira sem peças fora do lugar)
	CollectionService:AddTag(model, SPIN_TAG)
end

-- ------------------------------------------------------------------ Portal da Dobra

function CavernPieces.portal(parent: Instance, center: Vector3): Portal
	local cfg = Caverns.pieces
	local model = Instance.new("Model")
	model.Name = "PortalDaDobra"
	local top = cfg.portalTop
	local runes: { BasePart } = {}
	local base = template("Pecas", "Portal")
	if base then
		local copy = clone(base, CFrame.new(center), 1, model)
		for _, p in copy:GetChildren() do
			if p:IsA("BasePart") then
				if p.Name == "Runas" then
					p.Material, p.Color = Enum.Material.SmoothPlastic, RUNE_IDLE
					table.insert(runes, p)
				else
					p.Material, p.Color = Enum.Material.Rock, STONE
					p.CastShadow = true
				end
			end
		end
	else
		local disc =
			block("Disco", Vector3.new(top, 26, 26), CFrame.new(center + Vector3.new(0, top / 2, 0)), model, false)
		disc.Shape = Enum.PartType.Cylinder
		disc.CFrame *= CFrame.Angles(0, 0, math.rad(90))
		disc.Transparency = 0
		disc.Color = RUNE_IDLE
		table.insert(runes, disc)
	end
	-- colisão em dois degraus (a malha não colide): sobe como uma escada baixa
	for _, step in { { 28, top / 2 }, { 24.4, top } } do
		local c = block(
			"Degrau",
			Vector3.new(step[2], step[1], step[1]),
			CFrame.new(center + Vector3.new(0, step[2] / 2, 0)),
			model,
			true
		)
		c.Shape = Enum.PartType.Cylinder
		c.CFrame *= CFrame.Angles(0, 0, math.rad(90))
	end
	-- luz e coluna de luz (escondidas até o Portal acender)
	local glow = block("Luz", Vector3.one, CFrame.new(center + Vector3.new(0, top + 3, 0)), model, false)
	local light = Instance.new("PointLight")
	light.Color = RUNE_LIT
	light.Range = cfg.portalLightRange
	light.Brightness = cfg.portalLightBrightness
	light.Shadows = false
	light.Enabled = false
	light.Parent = glow
	local column = block(
		"ColunaDeLuz",
		Vector3.new(cfg.columnHeight, Caverns.portalRadius * 1.9, Caverns.portalRadius * 1.9),
		CFrame.new(center + Vector3.new(0, top + cfg.columnHeight / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		model,
		false
	)
	column.Shape = Enum.PartType.Cylinder
	column.Material = Enum.Material.Neon
	column.Color = RUNE_LIT
	-- cristais girando em cima (três Cristais Errantes em volta do eixo)
	local errante = template("Ambientes", "Errante_1") or template("Ambientes", "Errante_2")
	if errante then
		local ring = Instance.new("Model")
		ring.Name = "Cristais"
		local h = top + cfg.crystalHeight
		for i = 1, 3 do
			local a = i / 3 * math.pi * 2
			local position = center + Vector3.new(math.cos(a) * cfg.crystalRadius, h, math.sin(a) * cfg.crystalRadius)
			local crystal = clone(errante, CFrame.new(position) * CFrame.Angles(0.25, a, 0.15), cfg.crystalScale, ring)
			paintCrystal(crystal)
		end
		ring.WorldPivot = CFrame.new(center + Vector3.new(0, h, 0))
		ring.Parent = model
		CavernPieces.spin(ring, cfg.crystalSpin, 0.8)
	end
	model.WorldPivot = CFrame.new(center)
	model.Parent = parent

	local function setState(state: PortalState)
		local lit = state ~= "Idle"
		for _, p in runes do
			p.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			p.Color = if lit then RUNE_LIT else RUNE_IDLE
		end
		light.Enabled = lit
		column.Transparency = if state == "Waiting" then cfg.columnTransparency else 1
	end
	setState("Idle")
	return { model = model, center = center, setState = setState }
end

-- ------------------------------------------------------------------ placas rúnicas

-- A placa de detecção (Part do PuzzleService) fica invisível; por cima, a pedra hexagonal com a runa.
function CavernPieces.plate(part: Part)
	part.Transparency = 1
	part.CanCollide = false
	local model = template("Pecas", "Placa")
	if not model then
		part.Transparency = 0
		return
	end
	local floor = part.Position - Vector3.new(0, part.Size.Y / 2, 0)
	local copy = clone(model, CFrame.new(floor) * CFrame.Angles(0, math.rad(30), 0), Caverns.pieces.plateScale, part)
	copy.Name = "PlacaRunica"
	for _, p in copy:GetChildren() do
		if p:IsA("BasePart") then
			if p.Name == "Runa" then
				p.Material, p.Color = Enum.Material.SmoothPlastic, RUNE_IDLE
			else
				p.Material, p.Color = Enum.Material.Rock, STONE
			end
		end
	end
end

function CavernPieces.lightPlate(part: Part)
	local visual = part:FindFirstChild("PlacaRunica")
	local rune = visual and visual:FindFirstChild("Runa")
	if rune and rune:IsA("BasePart") then
		rune.Material, rune.Color = Enum.Material.Neon, RUNE_LIT
		local l = Instance.new("PointLight")
		l.Color = RUNE_LIT
		l.Range = 14
		l.Brightness = 1.2
		l.Shadows = false
		l.Parent = rune
	else
		part.Transparency = 0
		part.Color = RUNE_LIT
		part.Material = Enum.Material.Neon
	end
end

-- ------------------------------------------------------------------ Véu de Cristal

-- Parede de cristais na garganta: `position` no chão, no meio da passagem; `alongX` = a parede se estende em X.
function CavernPieces.veil(parent: Instance, position: Vector3, alongX: boolean, width: number, height: number): Veil
	local cfg = Caverns.pieces
	local model = Instance.new("Model")
	model.Name = "VeuDeCristal"
	local size = if alongX then Vector3.new(width, height, 1.5) else Vector3.new(1.5, height, width)
	local collider = block("Barreira", size, CFrame.new(position + Vector3.new(0, height / 2, 0)), model, true)
	collider.CanQuery = false
	-- lâmina de luz roxa no meio
	local sheet = block(
		"Lamina",
		size * Vector3.new(if alongX then 1 else 0.3, 1, if alongX then 0.3 else 1),
		collider.CFrame,
		model,
		false
	)
	sheet.Transparency = cfg.veilSheetTransparency
	sheet.Material = Enum.Material.Neon
	sheet.Color = Caverns.decor.crystalTones[2]
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	burst.Color = ColorSequence.new(Caverns.decor.crystalTones[1])
	burst.LightEmission = 1
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	burst.Lifetime = NumberRange.new(0.6, 1.4)
	burst.Speed = NumberRange.new(10, 24)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Rate = 0
	burst.Parent = sheet
	-- cristais: grupos nascendo do chão e pendurados do teto da passagem, ao longo da largura
	local drusas: { Model } = {}
	for i = 1, 4 do
		local t = template("Ambientes", `Drusa_{i}`)
		if t then
			table.insert(drusas, t)
		end
	end
	local crystals: { BasePart } = {}
	if #drusas > 0 then
		local rng = Random.new(math.floor(position.X * 7 + position.Z * 13))
		local axis = if alongX then Vector3.xAxis else Vector3.zAxis
		local n = cfg.veilCrystals
		for i = 1, n do
			local offset = axis * ((i - 0.5) / n - 0.5) * (width - 4)
			local up = i % 3 ~= 0
			local cframe = if up
				then CFrame.new(position + offset) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
				else CFrame.new(position + offset + Vector3.new(0, height - 2, 0)) * CFrame.Angles(
					math.pi,
					rng:NextNumber(0, math.pi * 2),
					0
				)
			local crystal = clone(drusas[rng:NextInteger(1, #drusas)], cframe, rng:NextNumber(1.1, 1.7), model)
			paintCrystal(crystal)
			for _, p in crystal:GetDescendants() do
				if p:IsA("BasePart") then
					table.insert(crystals, p)
				end
			end
		end
	end
	local glowPart = block("Luz", Vector3.one, collider.CFrame, model, false)
	local light = Instance.new("PointLight")
	light.Color = Caverns.decor.crystalTones[1]
	light.Range = 24
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = glowPart
	model.Parent = parent

	local function shatter()
		if not model.Parent then
			return
		end
		collider.CanCollide = false
		burst:Emit(cfg.veilShards)
		local info = TweenInfo.new(cfg.veilShatterTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		for _, p in crystals do
			TweenService:Create(p, info, { Transparency = 1, Size = p.Size * 0.2 }):Play()
		end
		TweenService:Create(sheet, info, { Transparency = 1 }):Play()
		TweenService:Create(light, info, { Brightness = 0 }):Play()
		task.delay(cfg.veilShatterTime + 1.5, function()
			model:Destroy()
		end)
	end
	return { collider = collider, shatter = shatter }
end

-- ------------------------------------------------------------------ Plataformas dos Poceiros

-- Plataforma da arena (abrigo da ultimate): bloco de pedra com tábuas em cima, postes de metal de Áuren nos cantos, um
-- braseiro e degraus do lado de dentro (`top` olha para o centro da arena). Peças simples (forma geométrica = Parts).
function CavernPieces.platform(parent: Instance, top: CFrame, size: number): Model
	local cfg = Caverns.pieces
	local model = Instance.new("Model")
	model.Name = "PlataformaDosPoceiros"
	local height = cfg.platformHeight
	local function solid(name: string, s: Vector3, cf: CFrame, material: Enum.Material, color: Color3): Part
		local p = block(name, s, cf, model, true)
		p.Transparency = 0
		p.Material = material
		p.Color = color
		p.CastShadow = true
		return p
	end
	solid(
		"Base",
		Vector3.new(size, height - 0.4, size),
		top * CFrame.new(0, -(height + 0.4) / 2, 0),
		Enum.Material.Rock,
		STONE
	)
	solid(
		"Tabuas",
		Vector3.new(size - 0.6, 0.4, size - 0.6),
		top * CFrame.new(0, -0.2, 0),
		Enum.Material.WoodPlanks,
		WOOD
	)
	-- degraus à frente (para o centro da arena)
	local steps = cfg.platformSteps
	local rise = height / steps
	for i = 1, steps - 1 do
		local h = height - rise * i
		solid(
			`Degrau_{i}`,
			Vector3.new(size * 0.5, h, 3),
			top * CFrame.new(0, -height + h / 2, -(size / 2 + 3 * i - 1.5)),
			Enum.Material.Rock,
			STONE
		)
	end
	-- postes nos cantos e um braseiro
	for _, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
		local offset = corner * (size / 2 - 0.6)
		solid(
			"Poste",
			Vector3.new(0.6, 4, 0.6),
			top * CFrame.new(offset + Vector3.new(0, 2, 0)),
			Enum.Material.Metal,
			AUREN_METAL
		)
	end
	local brazier = solid(
		"Braseiro",
		Vector3.new(1.4, 1.4, 1.4),
		top * CFrame.new(size / 2 - 0.6, 4.7, size / 2 - 0.6),
		Enum.Material.Neon,
		Caverns.decor.crackColor
	)
	brazier.CanCollide = false
	local l = Instance.new("PointLight")
	l.Color = Caverns.decor.lavaLight
	l.Range = 24
	l.Brightness = 1.6
	l.Shadows = false
	l.Parent = brazier
	model.WorldPivot = top
	model.Parent = parent
	return model
end

-- ------------------------------------------------------------------ Ponte dos Poceiros

-- `cframe`: meio do tabuleiro, no topo dele; o eixo X do cframe é o comprimento da ponte.
function CavernPieces.bridge(parent: Instance, cframe: CFrame): Model
	local cfg = Caverns.pieces
	local model = Instance.new("Model")
	model.Name = "PonteDosPoceiros"
	local length, width = cfg.bridgeLength, cfg.bridgeWidth
	local visual = template("Pecas", "Ponte")
	if visual then
		local copy = clone(visual, cframe, 1, model)
		for _, p in copy:GetChildren() do
			if p:IsA("BasePart") then
				if p.Name == "Metal" then
					p.Material, p.Color = Enum.Material.Metal, AUREN_METAL
				else
					p.Material, p.Color = Enum.Material.Wood, WOOD
				end
				p.CastShadow = true
			end
		end
	end
	-- colisão: tabuleiro e corrimãos (a malha não colide)
	local deck = block("Tabuleiro", Vector3.new(length, 1, width), cframe * CFrame.new(0, -0.5, 0), model, true)
	if not visual then
		deck.Transparency = 0
		deck.Color = WOOD
		deck.Material = Enum.Material.WoodPlanks
	end
	for _, side in { -1, 1 } do
		block(
			"Corrimao",
			Vector3.new(length, 3.5, 0.6),
			cframe * CFrame.new(0, 1.75, side * (width / 2 - 0.35)),
			model,
			true
		)
	end
	model.WorldPivot = cframe
	model.Parent = parent
	return model
end

return table.freeze(CavernPieces)
