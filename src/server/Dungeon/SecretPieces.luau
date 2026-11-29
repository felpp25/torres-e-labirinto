--!strict
-- Peças dos segredos da caverna (Guia de Designer, seção 5 > Segredos; Balance/Caverns > secret). Só aparência e
-- colisão; quem decide quando abrem é o SecretService. Toda boca oculta tem duas pistas (guia): uma visual e uma de
-- partícula.
-- - Parede Rachada: rachaduras roxas que brilham na rocha lisa (visual) e pó caindo do alto (partícula). Os golpes
--   acertam a caixa invisível na frente dela (Keys.Tags.Breakable).
-- - Toca de Raiz: cortina de raízes grossas na frente de um buraco com luz verde (visual) e esporos saindo
--   (partícula); cada raiz é cortada a golpes; uma parede invisível segura a passagem até a última cair.
-- - Cristal Adormecido: uma drusa apagada, cinza, ao pé da parede (visual), soltando faíscas roxas fracas (partícula);
--   um golpe nela acende o cristal.
-- - Cortina d'Água: uma cascata na parede (visual) com névoa e respingos no chão (partícula); atravessa-se andando.
-- - Tábua dos Poceiros (pedra com a escrita acesa) e Baú do Poceiro (madeira e metal de Áuren; a tampa abre).
-- Malhas: ServerStorage.Torre1Modelos.Pecas (Tabua, Bau, Raiz_n) e .Ambientes (Rachadura_n, Drusa_n); sem elas, blocos.

local CollectionService: CollectionService = game:GetService("CollectionService")
local Debris: Debris = game:GetService("Debris")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")
local TweenService: TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local Caverns = require(Shared.Balance.Caverns)

local CavernBuilder = require(script.Parent.CavernBuilder)

type Mouth = CavernBuilder.Mouth

export type Wall = { hitbox: Part, hit: (strength: number) -> (), crumble: () -> () }
export type Roots = { hitboxes: { Part }, cut: (hitbox: Part) -> (), blocker: Part }
export type Crystal = { hitbox: Part, wake: () -> () }
export type Chest = { model: Model, prompt: ProximityPrompt, open: () -> () }
export type Tablet = { model: Model, prompt: ProximityPrompt }

local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPLASH_TEXTURE = "rbxassetid://9833214445" -- anel de respingo do pacote BONES (waterparticles)
local STONE = Color3.fromRGB(200, 192, 218) -- pedra lavrada (a do Portal da Dobra)
local WRITING = Color3.fromRGB(200, 96, 34) -- a escrita da Tábua, em brasa (230, 140, 60 estourava em amarelo)
local WOOD = Color3.fromRGB(104, 74, 52)
local AUREN_METAL = Color3.fromRGB(140, 122, 78)
local DUST = Color3.fromRGB(176, 168, 160)
local BAU_ALTURA, BAU_FUNDO = 2.2, 2.8 -- igual ao scripts/torre1-pecas.py (a dobradiça da tampa)

local SecretPieces = {}

local function template(folderName: string, name: string): Model?
	local root = ServerStorage:FindFirstChild("Torre1Modelos")
	local folder = root and root:FindFirstChild(folderName)
	local item = folder and folder:FindFirstChild(name)
	return if item and item:IsA("Model") then item else nil
end

local function settle(part: BasePart, collide: boolean)
	part.Anchored = true
	part.CanCollide = collide
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- Põe a ORIGEM do modelo (a base, no .py) em `cframe`. Os modelos guardados têm o pivô no centro da peça principal
-- (com PrimaryPart, o Roblox ignora o WorldPivot que o script de cache tenta pôr na origem): compensa aqui, e continua
-- certo se o cache um dia vier com o pivô na origem.
local function clone(model: Model, cframe: CFrame, scale: number, parent: Instance): Model
	local copy = model:Clone()
	local pivot = model:GetPivot() -- no espaço da origem (o modelo guardado fica na origem)
	if scale ~= 1 then
		copy:ScaleTo(scale) -- em volta do pivô
	end
	copy:PivotTo(cframe * CFrame.new(pivot.Position * scale) * pivot.Rotation)
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			settle(d, false)
		end
	end
	copy.Parent = parent
	return copy
end

local function invisible(name: string, size: Vector3, cframe: CFrame, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	settle(p, false)
	p.Parent = parent
	return p
end

-- Caixa que os golpes acertam (sem colisão)
local function hitbox(size: Vector3, cframe: CFrame, parent: Instance): Part
	local p = invisible("Golpe", size, cframe, parent)
	p.CanQuery = true
	CollectionService:AddTag(p, Keys.Tags.Breakable)
	return p
end

local function light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
	return l
end

-- Referencial da boca: origem no meio dela, no chão, na superfície da parede; x ao longo da parede, y para cima,
-- -z para dentro da gruta (o lado de onde se olha a boca), +z para dentro da Vereda
local function mouthFrame(mouth: Mouth): CFrame
	return CFrame.lookAt(mouth.position, mouth.position - mouth.outward)
end

local function dust(parent: Instance): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Po"
	e.Texture = SMOKE_TEXTURE
	e.Color = ColorSequence.new(DUST)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1.4) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(2, 3.5)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.Acceleration = Vector3.new(0, -5, 0)
	e.SpreadAngle = Vector2.new(25, 25)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Parent = parent
	return e
end

local function sparks(parent: Instance, color: Color3, rate: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Faiscas"
	e.Texture = SPARK_TEXTURE
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Speed = NumberRange.new(1, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = rate
	e.Parent = parent
	return e
end

-- Pedrinhas que saltam da parede quando ela cai (física de verdade, somem sozinhas)
local function rubble(parent: Instance, cframe: CFrame, width: number, height: number)
	local pack = ServerStorage:FindFirstChild("BonesStylizedPackAssets")
	local stones: { MeshPart } = {}
	if pack then
		for _, child in pack:GetChildren() do
			if child:IsA("MeshPart") and string.find(child.Name, "Stone") then
				table.insert(stones, child)
			end
		end
	end
	local rng = Random.new()
	for _ = 1, 10 do
		local offset = Vector3.new(rng:NextNumber(-width / 2, width / 2), rng:NextNumber(1, height), -0.5)
		local part: BasePart
		if #stones > 0 then
			local mesh = stones[rng:NextInteger(1, #stones)]:Clone()
			mesh.Size = mesh.Size.Unit * rng:NextNumber(1.2, 2.4)
			part = mesh
		else
			local p = Instance.new("Part")
			p.Size = Vector3.one * rng:NextNumber(1, 2)
			part = p
		end
		part.Color = STONE:Lerp(Color3.new(0, 0, 0), 0.4)
		part.CFrame = cframe * CFrame.new(offset) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		part.Anchored = false
		part.CanCollide = true
		part.CanQuery = false
		part.CanTouch = false
		part.CollisionGroup = "Default"
		part.Parent = parent
		part.AssemblyLinearVelocity =
			cframe:VectorToWorldSpace(Vector3.new(rng:NextNumber(-6, 6), rng:NextNumber(2, 8), -rng:NextNumber(8, 16)))
		Debris:AddItem(part, 6)
	end
end

-- ------------------------------------------------------------------ Parede Rachada

function SecretPieces.crackedWall(parent: Instance, mouth: Mouth): Wall
	local cfg = Caverns.secret
	local frame = mouthFrame(mouth)
	local model = Instance.new("Model")
	model.Name = "ParedeRachada"
	model.Parent = parent
	local w, h = cfg.veredaWidth, cfg.veredaHeight
	local rng = Random.new(math.floor(mouth.position.X * 7 + mouth.position.Z * 13))
	local cracks: { BasePart } = {}
	-- rachaduras de pé na parede (as fitas do chão giradas: a face de cima olha para a gruta)
	for i = 1, 4 do
		local name = `Rachadura_{rng:NextInteger(1, 4)}`
		local source = template("Ambientes", name)
		local angle = rng:NextNumber(-1.2, 1.2) + (if i % 2 == 0 then math.pi / 2 else 0)
		local at = frame
			-- uma em cada quadrante da boca (juntas no meio, pareciam um símbolo)
			* CFrame.new(
				(((i - 1) % 2) - 0.5) * w * 0.5 + rng:NextNumber(-1, 1),
				h * (0.28 + 0.42 * ((i - 1) // 2)) + rng:NextNumber(-1, 1),
				-0.12
			)
			* CFrame.Angles(-math.pi / 2, 0, 0) -- a face de cima (+y) passa a olhar para -z (a gruta)
			* CFrame.Angles(0, angle, 0)
		if source then
			local copy = clone(source, at, rng:NextNumber(0.3, 0.45), model)
			for _, d in copy:GetDescendants() do
				if d:IsA("BasePart") then
					d.Material = Enum.Material.Neon
					d.Color = cfg.crackColor
					table.insert(cracks, d)
				end
			end
		else
			local p = invisible("Rachadura", Vector3.new(6, 0.05, 0.4), at, model)
			p.Transparency = 0
			p.Material = Enum.Material.Neon
			p.Color = cfg.crackColor
			table.insert(cracks, p)
		end
	end
	-- a luz fraca das rachaduras
	local glow = invisible("Brilho", Vector3.one, frame * CFrame.new(0, h / 2, -2), model)
	local lamp = light(glow, cfg.crackColor, 16, 0.8)
	-- pó caindo do alto da boca
	local top = invisible("Po", Vector3.new(w - 2, 0.5, 1), frame * CFrame.new(0, h - 0.5, -0.8), model)
	local emitter = dust(top)
	emitter.Rate = 3
	local box = hitbox(Vector3.new(w, h, 4), frame * CFrame.new(0, h / 2, 0), model)

	local strength = 0
	return {
		hitbox = box,
		-- `level` de 0 a 1: quanto falta para cair (as rachaduras acendem mais a cada golpe)
		hit = function(level: number)
			strength = level
			emitter:Emit(25)
			lamp.Brightness = 0.8 + 2.2 * strength
			for _, p in cracks do
				p.Color = cfg.crackColor:Lerp(Color3.fromRGB(220, 190, 255), strength * 0.6)
			end
		end,
		crumble = function()
			emitter.Rate = 0
			emitter:Emit(120)
			rubble(parent, frame, w, h)
			box:Destroy()
			for _, p in cracks do
				TweenService:Create(p, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			end
			TweenService:Create(lamp, TweenInfo.new(1.5), { Brightness = 0 }):Play()
			Debris:AddItem(model, 8)
		end,
	}
end

-- ------------------------------------------------------------------ Toca de Raiz

function SecretPieces.rootCurtain(parent: Instance, mouth: Mouth): Roots
	local cfg = Caverns.secret
	local decor = Caverns.decor
	local frame = mouthFrame(mouth)
	local model = Instance.new("Model")
	model.Name = "TocaDeRaiz"
	model.Parent = parent
	local w, h = cfg.veredaWidth, cfg.veredaHeight
	local rng = Random.new(math.floor(mouth.position.X * 11 + mouth.position.Z * 3))
	local hitboxes: { Part } = {}
	local visuals: { [Part]: Model } = {}
	for i = 1, cfg.roots do
		local x = -w / 2 + (i - 0.5) * w / cfg.roots + rng:NextNumber(-0.6, 0.6)
		local topAt = frame * CFrame.new(x, h + 1, -0.6 - rng:NextNumber(0, 1.2))
		local source = template("Pecas", `Raiz_{rng:NextInteger(1, 3)}`)
		local box = hitbox(Vector3.new(3, h, 3), topAt * CFrame.new(0, -(h + 1) / 2, 0), model)
		box:SetAttribute("Golpes", 0)
		table.insert(hitboxes, box)
		if source then
			local length = source:GetExtentsSize().Y
			local copy = clone(source, topAt * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), (h + 1) / length, model)
			for _, p in copy:GetDescendants() do
				if p:IsA("BasePart") then
					p.Material, p.Color = Enum.Material.Wood, decor.rootColor
					-- a malha é uma peça só (galhos juntos): engrossar muito abria os galhos em garras pretas
					p.Size *= Vector3.new(1.4, 1, 1.4)
				end
			end
			visuals[box] = copy
		end
	end
	-- o buraco: luz verde lá dentro e esporos saindo
	local inside = invisible("Toca", Vector3.new(w - 2, h - 4, 2), frame * CFrame.new(0, h / 2, 3), model)
	light(inside, decor.brotoLight, 16, 1.2)
	-- luz fraca do lado da gruta: só com a de dentro, as raízes eram silhuetas pretas
	local front = invisible("Frente", Vector3.one, frame * CFrame.new(0, h * 0.6, -6), model)
	light(front, decor.brotoLight, 14, 0.6)
	local spores = sparks(inside, decor.brotoGlow, 4)
	spores.Name = "Esporos"
	spores.Speed = NumberRange.new(1, 2.5)
	spores.Lifetime = NumberRange.new(3, 5)
	spores.EmissionDirection = Enum.NormalId.Front -- -z do referencial: para a gruta
	spores.SpreadAngle = Vector2.new(35, 35)
	spores.Shape = Enum.ParticleEmitterShape.Box
	-- a passagem fica fechada até a última raiz cair
	local blocker = invisible("Fechada", Vector3.new(w + 2, h + 2, 1), frame * CFrame.new(0, h / 2, 0.5), model)
	blocker.CanCollide = true

	return {
		hitboxes = hitboxes,
		blocker = blocker,
		-- a raiz cai: solta, despenca e some
		cut = function(box: Part)
			local visual = visuals[box]
			box:Destroy()
			spores:Emit(12)
			if visual then
				for _, p in visual:GetDescendants() do
					if p:IsA("BasePart") then
						p.Anchored = false
						p.CanCollide = false
						TweenService:Create(p, TweenInfo.new(1.6), { Transparency = 1 }):Play()
					end
				end
				Debris:AddItem(visual, 2)
			end
		end,
	}
end

-- ------------------------------------------------------------------ Cristal Adormecido

function SecretPieces.sleepingCrystal(parent: Instance, mouth: Mouth): Crystal
	local cfg = Caverns.secret
	local frame = mouthFrame(mouth)
	local model = Instance.new("Model")
	model.Name = "CristalAdormecido"
	model.Parent = parent
	local base = frame * CFrame.new(0, 0, -2.5)
	local parts: { BasePart } = {}
	local source = template("Ambientes", "Drusa_1")
	if source then
		local copy = clone(source, base, 0.9, model)
		for _, p in copy:GetDescendants() do
			if p:IsA("BasePart") then
				p.Material = Enum.Material.SmoothPlastic
				p.Color = cfg.sleepingCrystal
				p.Reflectance = 0.1
				table.insert(parts, p)
			end
		end
	else
		local p = invisible("Cristal", Vector3.new(2, 6, 2), base * CFrame.new(0, 3, 0), model)
		p.Transparency = 0
		p.Color = cfg.sleepingCrystal
		table.insert(parts, p)
	end
	local core = invisible("Nucleo", Vector3.one, base * CFrame.new(0, 3, 0), model)
	local glow = light(core, Color3.fromRGB(138, 60, 255), 10, 0.25)
	local faint = sparks(core, Color3.fromRGB(150, 110, 230), 1.2) -- faíscas fracas: o cristal "respira"
	local box = hitbox(Vector3.new(6, 8, 6), base * CFrame.new(0, 4, 0), model)

	return {
		hitbox = box,
		wake = function()
			box:Destroy()
			local tones = Caverns.decor.crystalTones
			for i, p in parts do
				p.Material = if i % 3 == 0 then Enum.Material.SmoothPlastic else Enum.Material.Neon
				p.Color = tones[(i - 1) % 3 + 1]
			end
			faint.Rate = 0
			faint:Emit(60)
			TweenService:Create(glow, TweenInfo.new(0.5), { Brightness = 3, Range = 24 }):Play()
		end,
	}
end

-- ------------------------------------------------------------------ Cortina d'Água

function SecretPieces.waterfall(parent: Instance, mouth: Mouth)
	local cfg = Caverns.secret
	local frame = mouthFrame(mouth)
	local model = Instance.new("Model")
	model.Name = "CortinaDagua"
	model.Parent = parent
	local w, h = cfg.veredaWidth, cfg.veredaHeight
	-- a cortina: faixas (Beam) com a textura de fumaça rolando para baixo, lado a lado e um pouco tortas (uma lâmina
	-- de vidro lisa parecia um retângulo azul, fora do padrão "nada geométrico perfeito")
	local rng = Random.new(math.floor(mouth.position.X * 5 + mouth.position.Z * 17))
	local holder = invisible("Agua", Vector3.one, frame * CFrame.new(0, h / 2, 0), model)
	local strips = 6
	for i = 1, strips do
		local x = -w / 2 + (i - 0.5) * w / strips + rng:NextNumber(-0.4, 0.4)
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(x, h / 2 + 0.5, -0.2 - rng:NextNumber(0, 0.4))
		a0.Parent = holder
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(x + rng:NextNumber(-0.5, 0.5), -h / 2, -0.8 - rng:NextNumber(0, 0.6))
		a1.Parent = holder
		local beam = Instance.new("Beam")
		beam.Name = "Faixa"
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Texture = SMOKE_TEXTURE
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = 5
		beam.TextureSpeed = -1.6 - rng:NextNumber(0, 0.6) -- negativo: a textura desce
		beam.Width0, beam.Width1 = w / strips * 1.6, w / strips * 1.9
		beam.Color = ColorSequence.new(cfg.waterfallColor:Lerp(Color3.new(1, 1, 1), 0.5))
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(0.85, 0.2),
			NumberSequenceKeypoint.new(1, 0.6),
		})
		beam.LightEmission = 0.25
		beam.FaceCamera = true
		beam.Segments = 4
		beam.Parent = holder
	end
	-- gotas caindo na frente da cortina
	local top = invisible("Queda", Vector3.new(w, 0.4, 0.8), frame * CFrame.new(0, h + 0.5, -0.6), model)
	local fall = Instance.new("ParticleEmitter")
	fall.Name = "Queda"
	fall.Texture = SMOKE_TEXTURE
	fall.Color = ColorSequence.new(Color3.fromRGB(220, 245, 250))
	fall.LightEmission = 0.3
	fall.Size = NumberSequence.new(1.2)
	fall.Orientation = Enum.ParticleOrientation.VelocityParallel
	fall.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0.85) })
	fall.Lifetime = NumberRange.new(0.75, 0.85)
	fall.Speed = NumberRange.new(14, 16)
	fall.Acceleration = Vector3.new(0, -18, 0)
	fall.EmissionDirection = Enum.NormalId.Bottom
	fall.Shape = Enum.ParticleEmitterShape.Box
	fall.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	fall.Rate = 25
	fall.Parent = top
	-- névoa e respingos no pé da cascata
	local foot = invisible("Nevoa", Vector3.new(w, 0.5, 3), frame * CFrame.new(0, 0.3, -1.8), model)
	local mist = dust(foot)
	mist.Name = "Nevoa"
	mist.Color = ColorSequence.new(Color3.fromRGB(210, 235, 240))
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 5) })
	mist.Acceleration = Vector3.new(0, 0.6, 0)
	mist.EmissionDirection = Enum.NormalId.Top
	mist.Rate = 6
	local splash = Instance.new("ParticleEmitter")
	splash.Name = "Respingos"
	splash.Texture = SPLASH_TEXTURE
	splash.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	splash.Color = ColorSequence.new(Color3.fromRGB(220, 245, 250))
	splash.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 3) })
	splash.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	splash.Lifetime = NumberRange.new(1)
	splash.Speed = NumberRange.new(0.01)
	splash.EmissionDirection = Enum.NormalId.Top
	splash.Shape = Enum.ParticleEmitterShape.Box
	splash.Rate = 3
	splash.Parent = foot
	light(foot, Caverns.decor.waterLight, 18, 1.2)
end

-- ------------------------------------------------------------------ Tábua e Baú

local function prompt(parent: BasePart, action: string, object: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0.3
	p.MaxActivationDistance = Caverns.secret.interactDistance
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.Parent = parent
	return p
end

-- Tábua dos Poceiros de pé no chão, com a escrita para -z de `cframe` (CFrame.lookAt(pé, alvo) a faz olhar o alvo)
function SecretPieces.tablet(parent: Instance, cframe: CFrame): Tablet
	local model = Instance.new("Model")
	model.Name = "TabuaDosPoceiros"
	model.Parent = parent
	local source = template("Pecas", "Tabua")
	local anchor: BasePart
	if source then
		local copy = clone(source, cframe, 1, model)
		for _, p in copy:GetDescendants() do
			if p:IsA("BasePart") then
				if p.Name == "Escrita" then
					p.Material, p.Color = Enum.Material.Neon, WRITING
				else
					p.Material, p.Color = Enum.Material.Rock, STONE
					p.CastShadow = true
					p.CanCollide = true
				end
			end
		end
	end
	anchor = invisible("Centro", Vector3.new(4, 5, 1.6), cframe * CFrame.new(0, 2.5, 0), model)
	if not source then
		anchor.Transparency = 0
		anchor.Color = STONE
		anchor.CanCollide = true
	end
	light(anchor, WRITING, 14, 1)
	return { model = model, prompt = prompt(anchor, "Ler", "Tábua dos Poceiros") }
end

-- Baú do Poceiro no chão, com a frente (fechadura) para -z de `cframe`. `open` levanta a tampa (uma vez).
function SecretPieces.chest(parent: Instance, cframe: CFrame): Chest
	local model = Instance.new("Model")
	model.Name = "BauDoPoceiro"
	model.Parent = parent
	local lid: { BasePart } = {}
	local source = template("Pecas", "Bau")
	if source then
		local copy = clone(source, cframe, 1, model)
		for _, p in copy:GetDescendants() do
			if p:IsA("BasePart") then
				local metal = string.find(p.Name, "Metal") ~= nil
				p.Material = if metal then Enum.Material.Metal else Enum.Material.WoodPlanks
				p.Color = if metal then AUREN_METAL else WOOD
				p.CastShadow = true
				p.CanCollide = p.Name == "Corpo"
				if p.Name == "Tampa" or p.Name == "MetalTampa" then
					table.insert(lid, p)
				end
			end
		end
	end
	local anchor = invisible("Centro", Vector3.new(4.4, 3.1, 2.8), cframe * CFrame.new(0, 1.55, 0), model)
	if not source then
		anchor.Transparency = 0
		anchor.Color = WOOD
		anchor.CanCollide = true
	end
	local glow = light(anchor, Color3.fromRGB(255, 200, 110), 10, 0.6)
	local opened = false
	local hinge = cframe * CFrame.new(0, BAU_ALTURA, BAU_FUNDO / 2)
	local rest: { [BasePart]: CFrame } = {}
	for _, p in lid do
		rest[p] = hinge:ToObjectSpace(p.CFrame)
	end
	return {
		model = model,
		prompt = prompt(anchor, "Abrir", "Baú do Poceiro"),
		open = function()
			if opened then
				return
			end
			opened = true
			local angle = Instance.new("NumberValue")
			angle.Changed:Connect(function(value: number)
				for p, offset in rest do
					p.CFrame = hinge * CFrame.Angles(math.rad(value), 0, 0) * offset
				end
			end)
			TweenService:Create(angle, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Value = 105,
			}):Play()
			Debris:AddItem(angle, 1)
			local burst = sparks(anchor, Color3.fromRGB(255, 210, 120), 0)
			burst:Emit(40)
			TweenService:Create(glow, TweenInfo.new(0.4), { Brightness = 2, Range = 16 }):Play()
		end,
	}
end

return table.freeze(SecretPieces)
