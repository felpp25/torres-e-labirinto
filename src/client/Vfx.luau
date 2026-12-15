--!strict
-- Biblioteca de efeitos de habilidade (VFX), refeita em 13/12 a pedido do designer ("efeitos mais atuais, mais bem
-- feitos"), com as técnicas dos tutoriais de VFX de anime do canal BlenderBuilder:
-- * MALHAS de efeito feitas no Blender (scripts/blender/vfx.py -> asset -> scripts/classes-vfx-modelos.luau monta
--   ReplicatedStorage.ClasseFxModelos.Vfx): lua de corte, onda de choque, parede de luz, tornado, espiral, anel sônico,
--   esfera, domo, espinho, pedra, placa rúnica, asas, arco, flecha e elo. Cada uma tem a UV feita para a SUA textura
--   (scripts/vfx-texturas.py, brancas com alfa) numa SurfaceAppearance (a única forma, medida, que recorta pelo alfa e
--   tinge: TextureID na MeshPart sai branco); o jogo TINGE (`SurfaceAppearance.Color`), escala, gira e apaga por quadro;
-- * PARTÍCULAS de anime (faísca de 4 pontas, risco de velocidade, estrela de impacto, fumaça e fogo em flipbook, faísca
--   elétrica, brilho);
-- * RAIOS por Beam (três desenhos que se revezam), crateras de pedra da cor do chão, tremor de câmera e "impact frame"
--   (um instante de contraste alto, só para quem está perto).
-- v3 (13/12, depois de assistir aos 6 tutoriais): o desenho "rasgado" vem da GEOMETRIA, não da textura. As malhas
-- "Anime_*" (scripts/blender/vfx_anime.py) são entalhadas por ruído como nos vídeos (máscara de nuvens + suavização +
-- torção) e o jogo empilha cópias da mesma forma em tons (Vfx.tones: miolo quase branco, meio claro, fora na cor) mais
-- uma camada escura (o preto que faz a cor saltar). Neon liso, sem textura: nada a carregar. Usam essa técnica: o
-- corte, a onda de choque, a parede, a esfera e o orbe, o tornado e o raio.
-- Tudo só no cliente: cada cliente monta os seus efeitos em workspace.EfeitosDeGolpe (pasta do AttackFxController) e
-- as peças se apagam sozinhas. Sem a pasta Vfx no ReplicatedStorage, as malhas não aparecem (o resto continua).

local ContentProvider: ContentProvider = game:GetService("ContentProvider")
local Debris: Debris = game:GetService("Debris")
local Lighting: Lighting = game:GetService("Lighting")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")

local AttackFxController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("AttackFxController"))

local kit = AttackFxController.kit

local Vfx = {}

-- Texturas das malhas (scripts/vfx-texturas.py e scripts/classes-texturas.py), assetType Image.
Vfx.TEX = {
	Corte = "rbxassetid://91801835259021",
	CorteFio = "rbxassetid://133299943015777",
	Onda = "rbxassetid://116444683236244",
	Parede = "rbxassetid://71038675542127",
	Vento = "rbxassetid://124316406979344",
	Energia = "rbxassetid://128475874358623",
	Hex = "rbxassetid://118952678002569",
	Raio1 = "rbxassetid://110458487818012",
	Raio2 = "rbxassetid://89482127913645",
	Raio3 = "rbxassetid://96650596158677",
	Feixe = "rbxassetid://95331195725062",
	Runa = "rbxassetid://137658482106772",
	Pena = "rbxassetid://87871542892257",
}
-- Texturas das partículas.
Vfx.PART = {
	Faisca = "rbxassetid://119679523006439",
	Brilho = "rbxassetid://92331925290941",
	Risco = "rbxassetid://138867504216009",
	Fumaca = "rbxassetid://121643957110515", -- flipbook 4 x 4
	Fogo = "rbxassetid://89418647015280", -- flipbook 4 x 4
	Impacto = "rbxassetid://116915264476576", -- flipbook 2 x 2
	Eletrico = "rbxassetid://100062141317031", -- flipbook 2 x 2
	Pena = "rbxassetid://87871542892257",
	-- aura v4 (scripts/blender/aura_particulas.py): as camadas de partícula do tutorial do Twist VFX
	AuraPonto = "rbxassetid://115725502064736", -- ponto de luz macio
	AuraOrbita = "rbxassetid://97929353517180", -- ponto fora do centro (girando, orbita)
	AuraEstrela = "rbxassetid://109885815070401", -- estrela de 4 pontas
	AuraLente = "rbxassetid://130376848207140", -- brilho de lente
	AuraAnel = "rbxassetid://73812446330726", -- anel fino (onda no chão)
	AuraNevoa = "rbxassetid://85476305454160", -- névoa macia (deitada no chão)
	AuraLascas = "rbxassetid://77418530927315", -- lascas de cristal, flipbook 2 x 2 parado
	AuraRachadura = "rbxassetid://88402054914697", -- rachaduras (preto com halo claro)
	AuraRaios = "rbxassetid://83759268338282", -- raios verticais, flipbook 2 x 2 (troca de quadro: o raio muda)
	AuraArcos = "rbxassetid://106124801875983", -- arcos elétricos em volta do corpo (meia elipse), flipbook 2 x 2
	AuraFumaca = "rbxassetid://80734765117562", -- coluna de fumaça que oscila, flipbook 4 x 4 em laço
	-- da aura v2 (scripts/blender/aura_texturas.py), ainda no cometa da Flecha Perfurante e no arco carregando:
	-- línguas em flipbook 2 x 2 PARADO (cada partícula fica num quadro sorteado)
	AuraLinguas = "rbxassetid://111789281647800",
	AuraBrilho = "rbxassetid://94006039606611",
	AuraPontos = "rbxassetid://130408337089077",
	AuraLasca = "rbxassetid://80569219435060",
}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local TAU = math.pi * 2
local FLIP_Y = CFrame.Angles(0, math.pi, 0) -- o importador gira a malha 180° em Y (ver scripts/classes-vfx-modelos)
local RAIOS = { Vfx.TEX.Raio1, Vfx.TEX.Raio2, Vfx.TEX.Raio3 }

-- Tons de uma cor para as camadas (a técnica dos tutoriais: cópias da mesma forma entalhada, o miolo quase branco, o
-- meio claro e a de fora na cor; mais uma camada escura, que faz a cor saltar). Devolve miolo, meio e escuro.
-- MEDIDO (13/12): o Neon clareia muito; com o meio a 55% da cor, o corte e a parede saíam quase brancos.
function Vfx.tones(color: Color3): (Color3, Color3, Color3)
	return WHITE:Lerp(color, 0.25), WHITE:Lerp(color, 0.75), color:Lerp(BLACK, 0.82)
end

local rng = Random.new()
local localPlayer = Players.LocalPlayer

-- ===== Tempo e curvas =====

-- `step(t, alpha)` a cada quadro por `duration` segundos (t em segundos, alpha de 0 a 1).
function Vfx.run(duration: number, step: (t: number, alpha: number) -> ())
	kit.animate(duration, function(alpha: number)
		step(alpha * duration, alpha)
	end)
end

function Vfx.outCubic(x: number): number
	local k = 1 - math.clamp(x, 0, 1)
	return 1 - k * k * k
end

function Vfx.outQuint(x: number): number
	local k = 1 - math.clamp(x, 0, 1)
	return 1 - k * k * k * k * k
end

function Vfx.inQuad(x: number): number
	local k = math.clamp(x, 0, 1)
	return k * k
end

-- 0 -> 1 entre `a` e `b` (fora disso, preso).
function Vfx.ramp(x: number, a: number, b: number): number
	return math.clamp((x - a) / math.max(b - a, 1e-4), 0, 1)
end

local outCubic, ramp = Vfx.outCubic, Vfx.ramp

-- ===== Malhas =====

export type MeshFx = {
	part: MeshPart,
	base: Vector3, -- tamanho da malha na escala 1
	center: Vector3, -- centro da caixa no espaço do .py (Attribute "Centro")
	sa: SurfaceAppearance?, -- a textura (nil = Neon liso da cor da peça)
}

-- textura (id) -> chave da SurfaceAppearance pronta em Vfx/Texturas
local TEXTURE_KEY: { [string]: string } = {}
for key: string, id: string in Vfx.TEX :: { [string]: string } do
	TEXTURE_KEY[id] = key
end

local templates: Instance? = nil

local function template(name: string): MeshPart?
	if not templates or not templates.Parent then
		local root = ReplicatedStorage:FindFirstChild("ClasseFxModelos")
		templates = if root then root:FindFirstChild("Vfx") else nil
	end
	local folder = templates
	local found = if folder then folder:FindFirstChild(name) else nil
	return if found and found:IsA("MeshPart") then found else nil
end

-- SurfaceAppearance pronta de uma textura (os mapas só se gravam no Edit: aqui só se clona).
local function surfaceOf(texture: string): SurfaceAppearance?
	local key = TEXTURE_KEY[texture]
	local folder = templates
	local textures = if folder and key then folder:FindFirstChild("Texturas") else nil
	local found = if textures and key then textures:FindFirstChild(key) else nil
	return if found and found:IsA("SurfaceAppearance") then found else nil
end

function Vfx.has(name: string): boolean
	return template(name) ~= nil
end

-- Cópia de uma malha de efeito (invisível até o 1º `paint`). `texture` troca a textura da malha (um id de Vfx.TEX;
-- nil = a dela; "" = sem textura: Neon liso da cor).
function Vfx.mesh(name: string, life: number, texture: string?): MeshFx?
	local source = template(name)
	if not source then
		return nil
	end
	local part = source:Clone()
	local sa = part:FindFirstChildOfClass("SurfaceAppearance")
	if texture == "" then
		if sa then
			sa:Destroy()
			sa = nil
		end
		part.Material = Enum.Material.Neon
	elseif texture then
		local other = surfaceOf(texture)
		if other and (not sa or sa.Name ~= other.Name) then
			if sa then
				sa:Destroy()
			end
			local copy = other:Clone()
			copy.Parent = part
			sa = copy
			part.Material = Enum.Material.SmoothPlastic
		end
	end
	part.Transparency = 1
	local center = part:GetAttribute("Centro")
	local fx: MeshFx = {
		part = part,
		base = source.Size,
		center = if typeof(center) == "Vector3" then center else Vector3.zero,
		sa = sa,
	}
	part.Parent = kit.folder()
	Debris:AddItem(part, life)
	return fx
end

-- Põe a ORIGEM da malha (a do .py) em `cframe`, escalada por eixo.
function Vfx.place(fx: MeshFx, cframe: CFrame, scale: Vector3)
	local s = Vector3.new(math.max(scale.X, 0.002), math.max(scale.Y, 0.002), math.max(scale.Z, 0.002))
	fx.part.Size = fx.base * s
	fx.part.CFrame = cframe * CFrame.new(fx.center * s) * FLIP_Y
end

function Vfx.paint(fx: MeshFx, color: Color3, transparency: number)
	local sa = fx.sa
	if sa then
		sa.Color = color -- com a SurfaceAppearance, a cor da peça não conta
	else
		fx.part.Color = color
	end
	fx.part.Transparency = math.clamp(transparency, 0, 1)
end

-- Camada escura: sem brilho (o Neon de uma cor escura ainda acende).
function Vfx.darken(fx: MeshFx)
	fx.part.Material = Enum.Material.SmoothPlastic
end

-- Força do brilho da textura (padrão do cache: 3).
function Vfx.glow(fx: MeshFx, strength: number)
	local sa = fx.sa
	if sa then
		sa.EmissiveStrength = strength
	end
end

-- ===== Peças prontas =====

local function uniform(x: number): Vector3
	return Vector3.new(x, x, x)
end

export type SlashOpts = {
	life: number?,
	sweep: number?, -- quanto a lua gira enquanto aparece (radianos)
	thick: number?, -- escala da grossura (Y da malha)
	mirror: boolean?, -- varre para o outro lado
	heavy: boolean?, -- 4ª camada e mais brilho
	core: Color3?, -- cor do fio (padrão: branco puxado para a cor)
}

-- Lua de corte do tutorial: três cópias da MESMA forma entalhada (malhas Anime_Corte*, uma faixa larga na cor, uma
-- média clara e o fio quase branco por cima), a aura de destaque maior e atrasada e, nos pesados, uma camada escura e
-- mais uma aura. `cframe` = centro do arco; a lua fica no plano XZ dele, passando pela frente (-Z) a `radius` studs e
-- varrendo da esquerda para a direita (ou ao contrário com `mirror`).
function Vfx.slash(cframe: CFrame, radius: number, main: Color3, accent: Color3, opts: SlashOpts?)
	local o: SlashOpts = opts or {}
	local life = o.life or 0.36
	local sweep = o.sweep or math.rad(75)
	local thick = o.thick or 1
	local base = if o.mirror then cframe * CFrame.Angles(0, 0, math.pi) else cframe
	local core, mid, dark = Vfx.tones(main)
	type Layer = {
		mesh: string,
		color: Color3,
		r: number,
		t0: number,
		delay: number,
		speed: number,
		y: number, -- afasta as camadas no eixo da lua (sem isso elas piscam umas sobre as outras)
		dark: boolean?,
	}
	local layers: { Layer } = {
		{ mesh = "Anime_CorteFora", color = accent, r = 1.2, t0 = 0.35, delay = 0.04, speed = 0.9, y = -0.03 },
		{ mesh = "Anime_CorteFora", color = main, r = 1.04, t0 = 0.05, delay = 0, speed = 1, y = 0 },
		{ mesh = "Anime_CorteMeio", color = mid, r = 1, t0 = 0, delay = 0, speed = 1.08, y = 0.02 },
		{ mesh = "Anime_CorteNucleo", color = o.core or core, r = 0.98, t0 = 0, delay = 0, speed = 1.2, y = 0.04 },
	}
	if o.heavy then
		table.insert(layers, 1, {
			mesh = "Anime_CorteMeio",
			color = dark,
			r = 1.12,
			t0 = 0.3,
			delay = 0.02,
			speed = 0.95,
			y = -0.05,
			dark = true,
		})
		table.insert(layers, 1, {
			mesh = "Anime_CorteMeio",
			color = WHITE:Lerp(accent, 0.6),
			r = 1.38,
			t0 = 0.5,
			delay = 0.07,
			speed = 0.8,
			y = -0.07,
		})
	end
	for _, layer in layers do
		local fx = Vfx.mesh(layer.mesh, life + 0.15)
		if not fx then
			return
		end
		if layer.dark then
			Vfx.darken(fx)
		end
		local span = math.max(life - layer.delay, 0.05)
		Vfx.run(life, function(t: number)
			local lt = t - layer.delay
			if lt < 0 then
				return
			end
			local p = math.clamp(lt / span, 0, 1)
			local swing = outCubic(math.min(lt * layer.speed / (life * 0.4), 1))
			local r = radius * layer.r * (1 + 0.16 * outCubic(p))
			Vfx.place(
				fx,
				base * CFrame.new(0, layer.y * radius, 0) * CFrame.Angles(0, sweep * (1 - swing), 0),
				Vector3.new(r, r * thick, r)
			)
			local fade = ramp(p, 0.45, 1) ^ 1.3
			Vfx.paint(fx, layer.color, layer.t0 + (1 - layer.t0) * fade)
		end)
	end
end

export type RingOpts = {
	thick: number?, -- grossura da malha (a onda é quase chata)
	spin: number?, -- giro em radianos por segundo
	tilt: CFrame?,
	texture: string?,
	start: number?, -- transparência no começo
	mesh: string?, -- outra malha (padrão "Onda")
}

-- Onda de choque: anel entalhado (Anime_Onda) que cresce de `from` a `to` (raio) e some, com uma 2ª cópia clara por
-- dentro girando ao contrário. `cframe`: o Y é a normal do anel. Com `mesh` ou `texture`, uma camada só daquela malha.
function Vfx.shockwave(cframe: CFrame, from: number, to: number, color: Color3, life: number, opts: RingOpts?)
	local o: RingOpts = opts or {}
	local spin = o.spin or rng:NextNumber(-2, 2)
	local start = o.start or 0
	local thick = o.thick or 1
	if o.mesh or o.texture then
		local fx = Vfx.mesh(o.mesh or "Onda", life + 0.1, o.texture)
		if not fx then
			return
		end
		local turn = rng:NextNumber(0, TAU)
		Vfx.run(life, function(t: number, alpha: number)
			local r = from + (to - from) * Vfx.outQuint(alpha)
			Vfx.place(fx, cframe * CFrame.Angles(0, turn + spin * t, 0), Vector3.new(r, thick * (0.5 + r * 0.1), r))
			Vfx.paint(fx, color, start + (1 - start) * ramp(alpha, 0.25, 1) ^ 1.2)
		end)
		return
	end
	local _, mid = Vfx.tones(color)
	type Layer = { color: Color3, r: number, t0: number, w: number, y: number, fade: number }
	local layers: { Layer } = {
		{ color = color, r = 1, t0 = start, w = 1, y = 0, fade = 1 },
		{ color = mid, r = 0.84, t0 = math.max(start, 0.15), w = -1.6, y = 0.04, fade = 0.85 },
	}
	for _, layer in layers do
		local fx = Vfx.mesh("Anime_Onda", life + 0.1)
		if not fx then
			return
		end
		local turn = rng:NextNumber(0, TAU)
		Vfx.run(life, function(t: number, alpha: number)
			local r = (from + (to - from) * Vfx.outQuint(alpha)) * layer.r
			Vfx.place(
				fx,
				cframe * CFrame.new(0, layer.y, 0) * CFrame.Angles(0, turn + spin * layer.w * t, 0),
				Vector3.new(r, thick * (0.5 + r * 0.1), r)
			)
			Vfx.paint(fx, layer.color, layer.t0 + (1 - layer.t0) * ramp(alpha, 0.25 * layer.fade, layer.fade) ^ 1.2)
		end)
	end
end

-- Anel LISO: a textura AuraAnel numa partícula deitada no plano do anel (o Y de `cframe` é a normal), que cresce (ou
-- fecha, com `to` < `from`) de `from` a `to` (raio) e some, SEM girar. É o anel de choque das habilidades desde 14/12:
-- o `shockwave` entalhado (Anime_Onda) é uma espiral e lia como redemoinho para o designer, mesmo parado.
function Vfx.ring(cframe: CFrame, from: number, to: number, color: Color3, life: number, brightness: number?)
	local attachment = kit.attachmentAt(cframe, life + 0.2)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = Vfx.PART.AuraAnel
	e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	e.EmissionDirection = Enum.NormalId.Top
	e.Speed = NumberRange.new(0.01)
	e.SpreadAngle = Vector2.zero
	e.Acceleration = Vector3.zero
	e.LockedToPart = true
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = brightness or 2.2
	e.Lifetime = NumberRange.new(life)
	local d = to - from
	-- diâmetro; a curva imita o outQuint (abre rápido e assenta)
	e.Size = kit.seq({
		{ 0, 2 * from },
		{ 0.15, 2 * (from + d * 0.55) },
		{ 0.4, 2 * (from + d * 0.88) },
		{ 1, 2 * to },
	})
	e.Transparency = kit.seq({ { 0, 0 }, { 0.4, 0.15 }, { 1, 1 } })
	e.Parent = attachment
	e:Emit(1)
end

-- Parede de luz: duas colunas entalhadas (Anime_Coluna: riscos que sobem, como chama) girando em sentidos contrários,
-- a de fora na cor e a de dentro clara; sobem do chão (raio de `radius * 0.7` a `radius`, altura até `height`) e somem.
function Vfx.wall(base: CFrame, radius: number, height: number, color: Color3, life: number, spin: number?)
	local _, mid = Vfx.tones(color)
	local w = spin or rng:NextNumber(-3, 3)
	type Layer = { color: Color3, r: number, h: number, t0: number, w: number }
	local layers: { Layer } = {
		{ color = color, r = 1, h = 1, t0 = 0.05, w = 1 },
		{ color = mid, r = 0.78, h = 1.15, t0 = 0.12, w = -1.5 },
	}
	for _, layer in layers do
		local fx = Vfx.mesh("Anime_Coluna", life + 0.1)
		if not fx then
			return
		end
		local turn = rng:NextNumber(0, TAU)
		Vfx.run(life, function(t: number, alpha: number)
			local grow = outCubic(math.min(t / math.min(0.18, life * 0.5), 1))
			local r = radius * layer.r * (0.7 + 0.3 * outCubic(alpha))
			-- a coluna entalhada tem 0,85 de altura na escala 1 (o ruído come a borda de cima)
			local h = height * layer.h * grow * (1 - 0.35 * ramp(alpha, 0.6, 1)) / 0.85
			Vfx.place(fx, base * CFrame.Angles(0, turn + w * layer.w * t, 0), Vector3.new(r, h, r))
			Vfx.paint(fx, layer.color, layer.t0 + (1 - layer.t0) * ramp(alpha, 0.35, 1) ^ 1.3)
		end)
	end
end

-- Pilar de luz vertical (feixe) de `height` studs a partir de `position`, largura 2 x `radius`.
function Vfx.pillar(position: Vector3, radius: number, height: number, color: Color3, life: number)
	local a0 = kit.attachmentAt(CFrame.new(position), life + 0.1)
	local a1 = kit.attachmentAt(CFrame.new(position + Vector3.new(0, height, 0)), life + 0.1)
	local beams: { Beam } = {}
	type BeamSpec = { width: number, color: Color3, base: number }
	local specs: { BeamSpec } = {
		{ width = radius * 2.4, color = color, base = 0.35 },
		{ width = radius * 0.9, color = WHITE:Lerp(color, 0.35), base = 0.05 },
	}
	for index, spec in specs do
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Texture = Vfx.TEX.Feixe
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.TextureSpeed = if index == 1 then 1.5 else 3
		beam.Color = ColorSequence.new(spec.color)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Brightness = 3
		beam.FaceCamera = true
		beam.Segments = 2
		beam.Transparency = NumberSequence.new(1)
		beam:SetAttribute("Base", spec.base)
		beam:SetAttribute("Largura", spec.width)
		beam.Parent = a0
		table.insert(beams, beam)
	end
	Vfx.run(life, function(t: number, alpha: number)
		local open = outCubic(math.min(t / 0.1, 1))
		local close = ramp(alpha, 0.45, 1)
		for _, beam in beams do
			local width = (beam:GetAttribute("Largura") :: number) * open * (1 - 0.8 * close)
			beam.Width0 = width
			beam.Width1 = width * 0.6
			local baseT = beam:GetAttribute("Base") :: number
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, baseT + (1 - baseT) * close),
				NumberSequenceKeypoint.new(0.75, math.min(baseT + 0.2 + (1 - baseT) * close, 1)),
				NumberSequenceKeypoint.new(1, 1),
			})
		end
	end)
	-- na base, um estalo elétrico (antes, a parede de luz girando: "redemoinho", designer 14/12)
	Vfx.burst(
		CFrame.new(position + Vector3.new(0, 0.5, 0)),
		"eletrico",
		3,
		color,
		{ scale = math.max(radius, 0.6) * 1.3 }
	)
end

export type SphereOpts = { texture: string?, spin: number?, start: number?, hold: number? }

-- Esfera de energia do tutorial: miolo quase branco, duas cascas entalhadas (Anime_Casca1/2) girando em sentidos
-- contrários e um anel inclinado; cresce de `from` a `to` (raio) e some. `hold`: fração da vida em que fica cheia.
-- Com `texture` ("" = Neon liso), uma esfera só, daquela textura.
function Vfx.sphere(position: Vector3, from: number, to: number, color: Color3, life: number, opts: SphereOpts?)
	local o: SphereOpts = opts or {}
	local spin = o.spin or (rng:NextNumber(2, 4) * (if rng:NextNumber() < 0.5 then -1 else 1))
	local start = o.start or 0.05
	local hold = o.hold or 0.2
	local function radiusAt(alpha: number): number
		return from + (to - from) * Vfx.outQuint(math.min(alpha / math.max(1 - hold, 0.05), 1))
	end
	if o.texture then
		local fx = Vfx.mesh("Esfera", life + 0.1, o.texture)
		if not fx then
			return
		end
		local tilt = CFrame.Angles(rng:NextNumber(0, math.pi), rng:NextNumber(0, math.pi), 0)
		Vfx.run(life, function(t: number, alpha: number)
			Vfx.place(fx, CFrame.new(position) * tilt * CFrame.Angles(0, spin * t, 0), uniform(radiusAt(alpha)))
			Vfx.paint(fx, color, start + (1 - start) * ramp(alpha, hold, 1) ^ 1.4)
		end)
		return
	end
	local core, mid = Vfx.tones(color)
	type Layer = { mesh: string, color: Color3, r: number, w: number, fade: number, solid: boolean? }
	local layers: { Layer } = {
		{ mesh = "Esfera", color = core, r = 0.5, w = 0, fade = 0.8, solid = true },
		{ mesh = "Anime_Casca1", color = mid, r = 0.82, w = spin, fade = 1 },
		{ mesh = "Anime_Casca2", color = color, r = 1, w = -spin * 0.7, fade = 1 },
		{ mesh = "Anime_Anel", color = mid, r = 1.18, w = spin * 2.2, fade = 0.9 },
	}
	for _, layer in layers do
		local fx = Vfx.mesh(layer.mesh, life + 0.1, if layer.solid then "" else nil)
		if not fx then
			return
		end
		local tilt = CFrame.Angles(rng:NextNumber(0, math.pi), rng:NextNumber(0, math.pi), 0)
		Vfx.run(life, function(t: number, alpha: number)
			Vfx.place(
				fx,
				CFrame.new(position) * tilt * CFrame.Angles(0, layer.w * t, 0),
				uniform(radiusAt(alpha) * layer.r)
			)
			Vfx.paint(fx, layer.color, start + (1 - start) * ramp(alpha, hold * layer.fade, layer.fade) ^ 1.4)
		end)
	end
end

export type Orb = {
	radius: number,
	layers: { { fx: MeshFx, color: Color3, r: number, w: Vector3, tilt: CFrame, t0: number } },
}

-- A esfera do tutorial para SEGUIR um projétil: miolo, duas cascas entalhadas girando em eixos diferentes e dois anéis
-- inclinados. `Vfx.orbAt(orb, posição, t)` a cada quadro; `Vfx.orbEnd(orb)` no fim (some na hora).
function Vfx.orb(radius: number, color: Color3, life: number): Orb
	local core, mid = Vfx.tones(color)
	local orb: Orb = { radius = radius, layers = {} }
	type Spec = { mesh: string, color: Color3, r: number, w: Vector3, tilt: CFrame, t0: number, solid: boolean? }
	local specs: { Spec } = {
		{
			mesh = "Esfera",
			color = core,
			r = 0.5,
			w = Vector3.new(0.6, 1.1, 0),
			tilt = CFrame.identity,
			t0 = 0,
			solid = true,
		},
		{ mesh = "Anime_Casca1", color = mid, r = 0.85, w = Vector3.new(0, 7, 2), tilt = CFrame.identity, t0 = 0 },
		{ mesh = "Anime_Casca2", color = color, r = 1, w = Vector3.new(-2, -5, 0), tilt = CFrame.identity, t0 = 0.05 },
		{
			mesh = "Anime_Anel",
			color = mid,
			r = 1.35,
			w = Vector3.new(0, 11, 0),
			tilt = CFrame.Angles(0.5, 0, 0.3),
			t0 = 0.1,
		},
		{
			mesh = "Anime_Anel",
			color = color,
			r = 1.55,
			w = Vector3.new(0, -8, 0),
			tilt = CFrame.Angles(-0.4, 0, -0.6),
			t0 = 0.2,
		},
	}
	for _, spec in specs do
		local fx = Vfx.mesh(spec.mesh, life, if spec.solid then "" else nil)
		if fx then
			table.insert(
				orb.layers,
				{ fx = fx, color = spec.color, r = spec.r, w = spec.w, tilt = spec.tilt, t0 = spec.t0 }
			)
		end
	end
	return orb
end

function Vfx.orbAt(orb: Orb, position: Vector3, t: number)
	for _, layer in orb.layers do
		local w = layer.w
		local turn = layer.tilt * CFrame.Angles(w.X * t, w.Y * t, w.Z * t)
		Vfx.place(layer.fx, CFrame.new(position) * turn, uniform(orb.radius * layer.r))
		Vfx.paint(layer.fx, layer.color, layer.t0)
	end
end

function Vfx.orbEnd(orb: Orb)
	for _, layer in orb.layers do
		layer.fx.part:Destroy()
	end
	table.clear(orb.layers)
end

-- Domo (meia esfera de colmeia) que abre do chão e some.
function Vfx.dome(position: Vector3, radius: number, color: Color3, life: number, texture: string?)
	local fx = Vfx.mesh("Domo", life + 0.1, texture)
	if not fx then
		return
	end
	local turn = rng:NextNumber(0, math.pi * 2)
	Vfx.run(life, function(t: number, alpha: number)
		local r = radius * (0.25 + 0.75 * Vfx.outQuint(math.min(alpha / 0.4, 1)))
		Vfx.place(fx, CFrame.new(position) * CFrame.Angles(0, turn + t * 0.8, 0), uniform(r))
		Vfx.paint(fx, color, 0.1 + 0.9 * ramp(alpha, 0.35, 1) ^ 1.2)
	end)
end

export type TornadoOpts = { spin: number?, layers: number?, rise: number?, fade: number? }

-- Tornado do tutorial: ampulheta entalhada (saia embaixo, cintura fina, boca larga) em três cascas, uma na cor, uma
-- clara e uma ESCURA (o preto entre as faixas faz a cor saltar), girando em sentidos diferentes, e um redemoinho no
-- chão; em volta de `base` (Y para cima). `layers` = quantas cascas (a escura é a 3ª).
function Vfx.tornado(base: CFrame, radius: number, height: number, color: Color3, life: number, opts: TornadoOpts?)
	local o: TornadoOpts = opts or {}
	local spin = o.spin or 10
	local count = o.layers or 3
	local rise = o.rise or 0.2
	local fadeOut = o.fade or 0.3
	local _, mid, dark = Vfx.tones(color)
	type Layer = { mesh: string, color: Color3, r: number, w: number, t0: number, h: number, dark: boolean? }
	-- as cascas são vazadas pelo ruído: podem ser bem mais opacas que os funis de textura (0,3/0,5/0,7)
	local layers: { Layer } = {
		{ mesh = "Anime_Tornado1", color = color, r = 1, w = spin, t0 = 0.1, h = 1 },
		{ mesh = "Anime_Tornado2", color = mid, r = 1.1, w = spin * 1.3, t0 = 0.35, h = 1.08 },
		{ mesh = "Anime_TornadoEscuro", color = dark, r = 0.9, w = -spin * 0.8, t0 = 0.25, h = 0.95, dark = true },
	}
	local SIZE = 0.8 -- a boca da malha tem ~1,24 de raio na escala 1
	local function fading(t: number): (number, number)
		local up = outCubic(math.min(t / rise, 1))
		return up, math.max(1 - up, ramp(t, life - fadeOut, life))
	end
	for index = 1, math.min(count, #layers) do
		local layer = layers[index]
		local fx = Vfx.mesh(layer.mesh, life + 0.1)
		if not fx then
			return
		end
		if layer.dark then
			Vfx.darken(fx)
		end
		local turn = rng:NextNumber(0, TAU)
		Vfx.run(life, function(t: number)
			local up, gone = fading(t)
			local r = radius * SIZE * layer.r * (0.6 + 0.4 * up)
			Vfx.place(fx, base * CFrame.Angles(0, turn + layer.w * t, 0), Vector3.new(r, height * layer.h * up, r))
			Vfx.paint(fx, layer.color, layer.t0 + (1 - layer.t0) * gone)
		end)
	end
	local swirl = Vfx.mesh("Anime_Remoinho", life + 0.1)
	if swirl then
		local turn = rng:NextNumber(0, TAU)
		Vfx.run(life, function(t: number)
			local up, gone = fading(t)
			local r = radius * 1.35 * (0.5 + 0.5 * up)
			Vfx.place(
				swirl,
				base * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, turn + spin * 1.2 * t, 0),
				Vector3.new(r, 1, r)
			)
			Vfx.paint(swirl, mid, 0.3 + 0.7 * gone)
		end)
	end
end

local function flipbook(e: ParticleEmitter, layout: Enum.ParticleFlipbookLayout, mode: Enum.ParticleFlipbookMode)
	e.FlipbookLayout = layout
	e.FlipbookMode = mode
	e.FlipbookFramerate = NumberRange.new(24)
end

-- Cada partícula num quadro sorteado do flipbook, sem trocar (as variações se cruzam pelo fade).
local function frozenFrame(e: ParticleEmitter)
	flipbook(e, Enum.ParticleFlipbookLayout.Grid2x2, Enum.ParticleFlipbookMode.Loop)
	e.FlipbookFramerate = NumberRange.new(0)
	e.FlipbookStartRandom = true
end

-- ===== Aura (v4, 13/12: a técnica do tutorial do Twist VFX) =====

-- Histórico: a v1 (cascas entalhadas) saiu "fragmentada demais"; a v2 (manto parado + línguas + pontos + lascas)
-- "misturou vários"; a v3 (um manto oval fluido em flipbook) ficou "bem feia". O designer mandou o tutorial "How to
-- Learn Roblox Aura VFX in 1 Hour" (Twist VFX): a aura bonita NÃO é uma forma, é uma nuvem de MUITAS partículas
-- pequenas numa cor só (mais o branco) em volta do corpo, brilhos grandes e fracos no meio e coisas deitadas no chão.
-- As regras dele que valem aqui:
-- * toda partícula nasce e some aos poucos (curva de tamanho ou de transparência): nada aparece ou some de repente;
-- * pontinho pequeno PINTADO e forte (LightEmission 0, Brightness 3): estoura no Bloom e brilha sem virar névoa;
--   brilho grande SOMANDO luz (LightEmission 1) e fraco: a Brightness baixa deixa ele transparente;
-- * ponto fora do centro girando = luz que orbita; Speed nunca 0 (0,001: com 0 a partícula pode sumir);
-- * brilho parado sem piscar: duas partículas vivas (vida 1, Rate 2) com a transparência em "V" (1 → 0 → 1);
-- * no chão: VelocityPerpendicular com a velocidade para cima (deita), ZOffset 0 e um pouco acima do chão;
-- * ZOffset positivo traz para a frente da câmera (o brilho do meio cobre o corpo e o faz brilhar).
-- Texturas próprias (scripts/blender/aura_particulas.py), brancas: o jogo tinge.

-- Apaga um emissor de partícula longa (o círculo do chão) aos poucos: some em `dur` e limpa.
function Vfx.fadeEmitter(e: ParticleEmitter, dur: number)
	e.Enabled = false
	local from = e.Transparency.Keypoints[1].Value
	Vfx.run(dur, function(_t: number, alpha: number)
		if e.Parent then
			e.Transparency = NumberSequence.new(from + (1 - from) * alpha)
		end
	end)
	task.delay(dur + 0.05, function()
		if e.Parent then
			e:Clear()
		end
	end)
end

-- Emissor da aura: propriedades da instância direto na tabela (o resto: sem luz do ambiente, parado, desligado).
local function auraLayer(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.LightInfluence = 0
	e.LightEmission = 0
	e.Speed = NumberRange.new(0.001)
	e.Rotation = NumberRange.new(0, 360)
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- curva de tamanho que nasce em 0, cresce até `size` em `at` da vida e volta a 0 (o fade por tamanho do tutorial)
local function growShrink(size: number, at: number, finish: number?): NumberSequence
	return kit.seq({ { 0, 0 }, { at, size }, { 1, finish or 0 } })
end

-- tamanho sorteado entre `lo` e `hi` por partícula (o envelope do keypoint; Size não aceita NumberRange)
local function sizeBetween(lo: number, hi: number): NumberSequence
	local mid, spread = (lo + hi) / 2, (hi - lo) / 2
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, mid, spread), NumberSequenceKeypoint.new(1, mid, spread) })
end

-- transparência em "V": com vida 1 e Rate 2 há sempre duas vivas que somam o mesmo (brilho parado sem piscar)
local function vee(peak: number): NumberSequence
	return kit.seq({ { 0, 1 }, { 0.5, peak }, { 1, 1 } })
end

local function invisiblePart(name: string, size: Vector3, root: BasePart, offset: CFrame): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Size = size
	part.CFrame = root.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	part.Parent = root
	return part
end

-- Aura no corpo (Bastião, Veloz...): as camadas do tutorial em `root`. `scale` = 1 num avatar padrão; `drop` = da
-- raiz até o chão (as coisas deitadas ficam nos pés); `hands` = as peças das mãos (brilho nelas). Devolve as peças:
-- emissores (os com o Attribute "Persistente" saem por `Vfx.fadeEmitter`; os outros, Enabled = false e destruir
-- depois da vida das partículas), os Attachments, as peças invisíveis (volumes de onde as partículas nascem) e a luz
-- que treme com os raios.
function Vfx.auraBody(root: BasePart, main: Color3, scale: number, drop: number, hands: { BasePart }): { Instance }
	local s = scale
	local light = WHITE:Lerp(main, 0.5)
	local star = WHITE:Lerp(main, 0.25)
	local items: { Instance } = {}
	local function add(e: ParticleEmitter, rate: number): ParticleEmitter
		e.Rate = rate
		e.Enabled = true
		table.insert(items, e)
		return e
	end

	-- ===== corpo: uma caixa invisível em volta do personagem (as partículas nascem DENTRO dela)
	local body = invisiblePart("AuraVolume", Vector3.new(5, 6.5, 5) * s, root, CFrame.new(0, 0.3 * s, 0))
	-- ELETRICIDADE (designer, 13/12: "tire as faíscas e coloque elementos elétricos na aura, raios na vertical e em
	-- volta do corpo"; as faíscas da v5 saíram): partículas de vida curta cujo quadro troca sozinho (FlipbookMode
	-- Random, 20 a 30 por segundo): o raio muda de forma enquanto vive, como eletricidade. Somam luz na cor clara (o
	-- miolo estoura em branco no Bloom).
	local boltColor = ColorSequence.new(WHITE:Lerp(main, 0.7)) -- com 0,4 saíam brancos e estouravam no Bloom
	local function electric(parent: Instance, props: { [string]: any }, rate: number)
		props.Color = boltColor
		props.LightEmission = 1
		props.Transparency = kit.seq({ { 0, 0 }, { 0.6, 0.1 }, { 1, 1 } })
		props.Lifetime = props.Lifetime or NumberRange.new(0.08, 0.2)
		local e = add(auraLayer(parent, props), rate)
		flipbook(e, Enum.ParticleFlipbookLayout.Grid2x2, Enum.ParticleFlipbookMode.Random)
		e.FlipbookFramerate = NumberRange.new(20, 30)
	end
	-- raios de pé na casca de um cilindro em volta do corpo (sempre na vertical: FacingCameraWorldUp)
	local shell = invisiblePart("AuraRaiosVolume", Vector3.new(4.4, 5.5, 4.4) * s, root, CFrame.new(0, 0.2 * s, 0))
	electric(shell, {
		Texture = Vfx.PART.AuraRaios,
		Brightness = 2.5,
		Size = sizeBetween(3 * s, 4.6 * s),
		Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
		Rotation = NumberRange.new(-8, 8),
		Shape = Enum.ParticleEmitterShape.Cylinder,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		LockedToPart = true,
	}, 6)
	-- arcos em volta do corpo: o mesmo desenho na frente (a parte de baixo da elipse, ZOffset +) e atrás (girado 180°,
	-- ZOffset −): juntos parecem um anel elétrico em volta do personagem, em alturas sorteadas no eixo do corpo
	local axis = invisiblePart("AuraArcosEixo", Vector3.new(0.2, 3.6, 0.2) * s, root, CFrame.new(0, 0.3 * s, 0))
	for _, side in { { rot = 0, z = 1.6 }, { rot = 180, z = -1.6 } } do
		electric(axis, {
			Texture = Vfx.PART.AuraArcos,
			Brightness = 2.2,
			Size = sizeBetween(4.2 * s, 5.4 * s),
			Rotation = NumberRange.new(side.rot - 18, side.rot + 18),
			ZOffset = side.z,
			Shape = Enum.ParticleEmitterShape.Box,
			LockedToPart = true,
		}, 3)
	end
	-- alguns pontos de luz macios que flutuam devagar (dão fundo às faíscas)
	add(
		auraLayer(body, {
			Texture = Vfx.PART.AuraPonto,
			Color = ColorSequence.new(main),
			Brightness = 3,
			Size = growShrink(0.45 * s, 0.25),
			Lifetime = NumberRange.new(1.6, 3.2),
			Speed = NumberRange.new(0.25, 0.75),
			SpreadAngle = Vector2.new(180, 180),
		}),
		4
	)
	-- luzes que orbitam (ponto fora do centro girando)
	add(
		auraLayer(body, {
			Texture = Vfx.PART.AuraOrbita,
			Color = ColorSequence.new(light),
			Brightness = 3,
			Size = growShrink(0.9 * s, 0.25),
			Lifetime = NumberRange.new(1.6, 3.2),
			Speed = NumberRange.new(0.5, 1),
			SpreadAngle = Vector2.new(180, 180),
			RotSpeed = NumberRange.new(-90, 90),
		}),
		3
	)
	-- estrelas que cintilam
	add(
		auraLayer(body, {
			Texture = Vfx.PART.AuraEstrela,
			Color = ColorSequence.new(star),
			Brightness = 2,
			Size = growShrink(0.8 * s, 0.3),
			Lifetime = NumberRange.new(0.8, 1.6),
			Speed = NumberRange.new(0.5, 1.5),
			SpreadAngle = Vector2.new(180, 180),
			Rotation = NumberRange.new(-45, 45),
			RotSpeed = NumberRange.new(-60, 60),
		}),
		3
	)
	-- lascas de cristal subindo (cada uma num desenho do 2 x 2)
	local shards = add(
		auraLayer(body, {
			Texture = Vfx.PART.AuraLascas,
			Color = ColorSequence.new(light, main),
			Brightness = 2.5,
			Size = growShrink(0.7 * s, 0.2, 0.2 * s),
			Lifetime = NumberRange.new(1.2, 2),
			Speed = NumberRange.new(1.5, 3),
			SpreadAngle = Vector2.new(25, 25),
			RotSpeed = NumberRange.new(-120, 120),
			LockedToPart = true,
		}),
		3
	)
	frozenFrame(shards)
	-- FUMAÇA (designer, 13/12: "a fumaça está muito redonda, deixe mais alongada na vertical, com sensação de
	-- oscilação"): colunas altas e estreitas (PAuraFumaca: fios que ondulam com a onda subindo, flipbook 4 x 4 em
	-- laço), sempre de pé (FacingCameraWorldUp), nascendo na altura do quadril, atrás do corpo, somando luz fraca.
	-- (A névoa redonda e a fumaça de flipbook antigas não serviram: bolha; e mancha escura ou nuvem cinza.)
	local smokeBase = invisiblePart("AuraFumacaBase", Vector3.new(4.2, 1.2, 4.2) * s, root, CFrame.new(0, -0.6 * s, 0))
	local smoke = add(
		auraLayer(smokeBase, {
			Texture = Vfx.PART.AuraFumaca,
			Color = ColorSequence.new(main),
			LightEmission = 1,
			Brightness = 1.1,
			Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
			Rotation = NumberRange.new(-6, 6),
			Size = kit.seq({ { 0, 4.2 * s }, { 1, 5.6 * s } }),
			Transparency = kit.seq({ { 0, 1 }, { 0.3, 0.35 }, { 0.7, 0.4 }, { 1, 1 } }),
			Lifetime = NumberRange.new(1.6, 2.4),
			Speed = NumberRange.new(0.6, 1.2),
			SpreadAngle = Vector2.new(8, 8),
			ZOffset = -3, -- as da frente do corpo também ficam atrás dele (com −2, lavavam o personagem)
		}),
		3
	)
	flipbook(smoke, Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.Loop)
	smoke.FlipbookFramerate = NumberRange.new(9, 13)
	smoke.FlipbookStartRandom = true
	smoke.Rate = 4

	-- ===== meio: brilho grande e fraco NA FRENTE do corpo (o personagem brilha) e um brilho de lente
	local anchor = Instance.new("Attachment")
	anchor.Name = "AuraCorpo"
	anchor.Position = Vector3.new(0, 0.4 * s, 0)
	anchor.Parent = root
	table.insert(items, anchor)
	add(
		auraLayer(anchor, {
			Texture = Vfx.PART.AuraPonto,
			Color = ColorSequence.new(main:Lerp(WHITE, 0.3)),
			LightEmission = 1,
			Brightness = 0.35,
			Size = NumberSequence.new(7.5 * s),
			Transparency = vee(0),
			Lifetime = NumberRange.new(1),
			ZOffset = 2,
			LockedToPart = true,
		}),
		2
	)
	add(
		auraLayer(anchor, {
			Texture = Vfx.PART.AuraLente,
			Color = ColorSequence.new(light),
			LightEmission = 1,
			Brightness = 0.45,
			Size = NumberSequence.new(5.5 * s),
			Transparency = vee(0.4),
			Lifetime = NumberRange.new(1),
			Rotation = NumberRange.new(-8, 8),
			ZOffset = 3,
			LockedToPart = true,
		}),
		2
	)
	-- ===== mãos: brilho preso em cada uma
	for _, hand in hands do
		add(
			auraLayer(hand, {
				Texture = Vfx.PART.AuraPonto,
				Color = ColorSequence.new(light),
				LightEmission = 1,
				Brightness = 1,
				Size = kit.seq({ { 0, 1.4 * s }, { 1, 0.8 * s } }),
				Transparency = kit.seq({ { 0, 0.3 }, { 1, 1 } }),
				Lifetime = NumberRange.new(0.5),
				ZOffset = 1,
				LockedToPart = true,
			}),
			8
		)
	end

	-- ===== chão: um Attachment nos pés (coisas deitadas no centro) e uma placa fina (a poeira que sobe)
	local feet = Instance.new("Attachment")
	feet.Name = "AuraPes"
	feet.Position = Vector3.new(0, -drop + 0.15, 0)
	feet.Parent = root
	table.insert(items, feet)
	local function flat(props: { [string]: any }, rate: number): ParticleEmitter
		props.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		props.Speed = NumberRange.new(0.1)
		props.LockedToPart = true
		return add(auraLayer(feet, props), rate)
	end
	-- ondas: anéis que saem dos pés
	flat({
		Texture = Vfx.PART.AuraAnel,
		Color = ColorSequence.new(main),
		LightEmission = 1,
		Brightness = 1.5,
		Size = kit.seq({ { 0, 1 * s }, { 1, 9 * s } }),
		Transparency = kit.seq({ { 0, 1 }, { 0.1, 0.2 }, { 1, 1 } }),
		Lifetime = NumberRange.new(1.4),
	}, 1.4)
	-- brilho deitado e névoa girando
	flat({
		Texture = Vfx.PART.AuraPonto,
		Color = ColorSequence.new(main),
		LightEmission = 1,
		Brightness = 0.6,
		Size = NumberSequence.new(9 * s),
		Transparency = vee(0),
		Lifetime = NumberRange.new(1),
	}, 2)
	flat({
		Texture = Vfx.PART.AuraNevoa,
		Color = ColorSequence.new(main),
		LightEmission = 1,
		Brightness = 0.8,
		Size = NumberSequence.new(8 * s),
		Transparency = kit.seq({ { 0, 1 }, { 0.5, 0.3 }, { 1, 1 } }),
		Lifetime = NumberRange.new(2),
		RotSpeed = NumberRange.new(-15, 15),
	}, 1)
	-- círculo rúnico: UMA partícula viva a aura inteira, girando devagar
	local circle = auraLayer(feet, {
		Texture = Vfx.TEX.Runa,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Speed = NumberRange.new(0.1),
		LockedToPart = true,
		Color = ColorSequence.new(main:Lerp(WHITE, 0.2)),
		LightEmission = 1,
		Brightness = 0.7,
		Size = NumberSequence.new(11 * s),
		Transparency = NumberSequence.new(0.68),
		Lifetime = NumberRange.new(600),
		RotSpeed = NumberRange.new(15),
	})
	circle:SetAttribute("Persistente", true)
	circle:Emit(1)
	table.insert(items, circle)
	-- poeira de luz caindo de cima da cabeça (a "neve" do tutorial): clara, pouco brilho, cai torta
	local sky = invisiblePart(
		"AuraCeu",
		Vector3.new(7, 0.2, 7) * s,
		root,
		CFrame.new(0, 4.2 * s, 0) * CFrame.Angles(math.pi, 0, 0)
	)
	add(
		auraLayer(sky, {
			Texture = Vfx.PART.AuraEstrela,
			Color = ColorSequence.new(star),
			Brightness = 0.9,
			Size = growShrink(0.45 * s, 0.25),
			Transparency = NumberSequence.new(0.45),
			Lifetime = NumberRange.new(1.6, 2.6),
			Speed = NumberRange.new(1.5, 2.6),
			Rotation = NumberRange.new(-30, 30),
			RotSpeed = NumberRange.new(-40, 40),
			EmissionDirection = Enum.NormalId.Top,
			Shape = Enum.ParticleEmitterShape.Disc,
		}),
		2
	)
	for _, part in { body, shell, axis, smokeBase, sky } do
		table.insert(items, part)
	end

	-- luz que treme com os raios (some quando a aura apaga: o laço para quando a luz sai do jogo)
	local zap = Instance.new("PointLight")
	zap.Name = "AuraRaioLuz"
	zap.Color = WHITE:Lerp(main, 0.5)
	zap.Range = 12 * s
	zap.Brightness = 0
	zap.Parent = anchor
	table.insert(items, zap)
	task.spawn(function()
		while zap.Parent do
			zap.Brightness = if rng:NextNumber() < 0.45 then rng:NextNumber(1.2, 2.6) else 0
			task.wait(rng:NextNumber(0.04, 0.12))
		end
	end)

	-- acende: rachaduras e um anel que abre rápido
	local floor = root.Position - Vector3.new(0, drop - 0.12, 0)
	Vfx.burst(CFrame.new(floor), "rachadura", 1, main, { scale = s })
	local pop = kit.attachmentAt(CFrame.new(floor + Vector3.new(0, 0.05, 0)), 1)
	auraLayer(pop, {
		Texture = Vfx.PART.AuraAnel,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Speed = NumberRange.new(0.1),
		Color = ColorSequence.new(light),
		LightEmission = 1,
		Brightness = 2,
		Size = kit.seq({ { 0, 2 * s }, { 1, 13 * s } }),
		Transparency = kit.seq({ { 0, 0 }, { 1, 1 } }),
		Lifetime = NumberRange.new(0.45),
	}):Emit(1)
	return items
end

-- Espiral de vento que segue `frameOf()` (o -Z é o eixo; nil = acabou) girando. `length` em studs.
function Vfx.spiral(frameOf: () -> CFrame?, radius: number, length: number, color: Color3, life: number, spin: number?)
	local fx = Vfx.mesh("Espiral", life + 0.1)
	if not fx then
		return
	end
	local w = spin or 14
	local turn = rng:NextNumber(0, math.pi * 2)
	Vfx.run(life, function(t: number, alpha: number)
		local frame = frameOf()
		if not frame then
			fx.part.Transparency = 1
			return
		end
		local grow = outCubic(math.min(t / 0.12, 1))
		Vfx.place(fx, frame * CFrame.Angles(0, 0, turn + w * t), Vector3.new(radius * grow, radius * grow, length))
		Vfx.paint(fx, color, 0.1 + 0.9 * math.max(1 - grow, ramp(alpha, 0.75, 1)))
	end)
end

-- Anel sônico: sino que nasce na frente de `cframe` (-Z), abre e recua, sumindo.
function Vfx.boom(cframe: CFrame, radius: number, color: Color3, life: number, texture: string?)
	local fx = Vfx.mesh("Sino", life + 0.1, texture)
	if not fx then
		return
	end
	local turn = rng:NextNumber(0, math.pi * 2)
	Vfx.run(life, function(_t: number, alpha: number)
		local grow = Vfx.outQuint(alpha)
		local r = radius * (0.35 + 0.65 * grow)
		Vfx.place(
			fx,
			cframe * CFrame.new(0, 0, radius * 0.9 * grow) * CFrame.Angles(0, 0, turn),
			Vector3.new(r, r, r * (0.6 + 0.8 * grow))
		)
		Vfx.paint(fx, color, 0.05 + 0.95 * ramp(alpha, 0.2, 1) ^ 1.1)
	end)
end

-- Espinhos de luz em roda que saem do chão, ficam um instante e afundam.
function Vfx.spikes(position: Vector3, count: number, radius: number, height: number, color: Color3, life: number)
	local start = rng:NextNumber(0, math.pi * 2)
	for i = 1, count do
		local fx = Vfx.mesh("Espinho", life + 0.1, "")
		if not fx then
			return
		end
		local angle = start + (i - 1) / count * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local dist = radius * rng:NextNumber(0.75, 1.1)
		local h = height * rng:NextNumber(0.6, 1.15)
		local lean = math.rad(rng:NextNumber(18, 38))
		local spot = position + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
		local frame = CFrame.lookAt(spot, spot + Vector3.new(math.cos(angle), 0, math.sin(angle)))
			* CFrame.Angles(-lean, 0, 0)
		local width = h * rng:NextNumber(0.28, 0.4)
		local delay = rng:NextNumber(0, 0.06)
		Vfx.run(life, function(t: number, alpha: number)
			local up = outCubic(ramp(t, delay, delay + 0.1))
			local down = ramp(alpha, 0.65, 1)
			Vfx.place(fx, frame * CFrame.new(0, -h * (1 - up) - h * 0.6 * down, 0), Vector3.new(width, h, width))
			Vfx.paint(fx, color, if up <= 0 then 1 else 0.05 + 0.6 * down)
		end)
	end
end

-- ===== Chão: crateras e destroços =====

local function rayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { kit.folder() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	return params
end

-- Material e cor do chão embaixo de `position` (Terrain ou peça); sem chão, pedra cinza.
local function groundLook(position: Vector3): (Enum.Material, Color3, Vector3?)
	local hit = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), rayParams())
	if not hit then
		return Enum.Material.Slate, Color3.fromRGB(110, 104, 112), nil
	end
	local instance = hit.Instance
	if instance:IsA("Terrain") then
		local ok, color = pcall(function()
			return instance:GetMaterialColor(hit.Material)
		end)
		return hit.Material, if ok then color else Color3.fromRGB(110, 104, 112), hit.Position
	end
	if instance:IsA("BasePart") then
		return instance.Material, instance.Color, hit.Position
	end
	return Enum.Material.Slate, Color3.fromRGB(110, 104, 112), hit.Position
end

-- Cratera: pedras da cor do chão que saltam em roda, inclinadas para fora, e afundam no fim; `flying` pedras voam.
function Vfx.crater(position: Vector3, radius: number, count: number, life: number, flying: number?)
	local material, color, ground = groundLook(position)
	local floorY = if ground then ground.Y else position.Y
	local start = rng:NextNumber(0, math.pi * 2)
	for i = 1, count do
		local fx = Vfx.mesh("Pedra", life + 0.1, "")
		if not fx then
			return
		end
		-- pedra opaca no material do chão (o Neon da malha viraria luz)
		fx.part.Material = if material == Enum.Material.Air or material == Enum.Material.Water
			then Enum.Material.Slate
			else material
		local angle = start + (i - 1) / count * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
		local dist = radius * rng:NextNumber(0.85, 1.1)
		local size = radius * rng:NextNumber(0.22, 0.36)
		local spot = Vector3.new(position.X + math.cos(angle) * dist, floorY, position.Z + math.sin(angle) * dist)
		local frame = CFrame.lookAt(spot, spot + Vector3.new(math.cos(angle), 0, math.sin(angle)))
			* CFrame.Angles(math.rad(rng:NextNumber(35, 60)), rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.4, 0.4))
		local tint = color:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.2))
		Vfx.run(life, function(t: number, alpha: number)
			local up = outCubic(ramp(t, 0, 0.09))
			local down = ramp(alpha, 0.7, 1)
			Vfx.place(fx, frame * CFrame.new(0, -size * 0.9 * (1 - up) - size * down, 0), uniform(size * 1.6))
			Vfx.paint(fx, tint, 0)
		end)
	end
	for _ = 1, flying or 0 do
		local fx = Vfx.mesh("Pedra", 1.3, "")
		if not fx then
			return
		end
		fx.part.Material = Enum.Material.Slate
		local angle = rng:NextNumber(0, math.pi * 2)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local speed = rng:NextNumber(14, 30)
		local up = rng:NextNumber(18, 34)
		local size = rng:NextNumber(0.35, 0.8)
		local spinAxis = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1))
		local from = Vector3.new(position.X, floorY + 0.5, position.Z) + dir * radius * 0.3
		local flight = 1.2
		Vfx.run(flight, function(t: number, alpha: number)
			local p = from + dir * speed * t + Vector3.new(0, up * t - 0.5 * 70 * t * t, 0)
			if p.Y < floorY - 1 then
				p = Vector3.new(p.X, floorY - 1, p.Z)
			end
			local axis = if spinAxis.Magnitude > 0.1 then spinAxis.Unit else Vector3.xAxis
			Vfx.place(fx, CFrame.new(p) * CFrame.fromAxisAngle(axis, t * 9), uniform(size))
			Vfx.paint(fx, color, ramp(alpha, 0.75, 1))
		end)
	end
end

-- ===== Raio =====

-- Raio de `a` até `b` (tutorial do raio): tubo fino deslocado por ruído com as pontas presas (Anime_Raio1-4, com galhos),
-- miolo quase branco dentro de um halo na cor (Anime_RaioNBrilho) e um feixe macio por baixo. O tutorial anima o ruído
-- (um Empty que se mexe); aqui os 4 desenhos se revezam a cada ~50 ms, girados no eixo. `width` ~ grossura em studs;
-- `hold` = fração da vida antes de começar a sumir (padrão 0,5).
function Vfx.lightning(a: Vector3, b: Vector3, color: Color3, width: number, life: number, hold: number?)
	local length = (b - a).Magnitude
	if length < 0.1 then
		return
	end
	local fadeFrom = hold or 0.5
	local a0 = kit.attachmentAt(CFrame.new(a), life + 0.1)
	local a1 = kit.attachmentAt(CFrame.new(b), life + 0.1)
	local glow = Instance.new("Beam")
	glow.Attachment0 = a0
	glow.Attachment1 = a1
	glow.Texture = Vfx.TEX.Feixe
	glow.TextureMode = Enum.TextureMode.Stretch
	glow.Color = ColorSequence.new(color)
	glow.LightEmission = 1
	glow.LightInfluence = 0
	glow.Brightness = 2
	glow.FaceCamera = true
	glow.Width0 = width * 3
	glow.Width1 = width * 3
	glow.Transparency = NumberSequence.new(0.45)
	glow.Parent = a0
	type Shape = { core: MeshFx, halo: MeshFx }
	local shapes: { Shape } = {}
	for k = 1, 4 do
		local coreFx = Vfx.mesh("Anime_Raio" .. k, life + 0.1)
		local haloFx = Vfx.mesh("Anime_Raio" .. k .. "Brilho", life + 0.1)
		if coreFx and haloFx then
			table.insert(shapes, { core = coreFx, halo = haloFx })
		end
	end
	if #shapes == 0 then
		return
	end
	local core = WHITE:Lerp(color, 0.12)
	local frame = CFrame.lookAt(a, b)
	-- na escala 1 o tubo tem 0,024 de grossura e o ruído desvia 0,07: escala lateral presa à grossura pedida
	local side = math.clamp(length, width * 25, width * 50)
	local scale = Vector3.new(side, side, length)
	local current, roll, nextSwap = 0, 0, 0
	Vfx.run(life, function(t: number, alpha: number)
		if t >= nextSwap then
			nextSwap = t + 0.05
			local pick = rng:NextInteger(1, #shapes)
			if pick == current and #shapes > 1 then
				pick = pick % #shapes + 1
			end
			current = pick
			roll = rng:NextNumber(0, TAU)
		end
		local fade = ramp(alpha, fadeFrom, 1)
		local flicker = if rng:NextNumber() < 0.15 then 0.5 else 0
		glow.Transparency = NumberSequence.new(0.45 + 0.55 * fade)
		for index, shape in shapes do
			if index == current then
				local spot = frame * CFrame.Angles(0, 0, roll)
				Vfx.place(shape.core, spot, scale)
				Vfx.place(shape.halo, spot, scale)
				Vfx.paint(shape.core, core, math.min(flicker + fade, 1))
				Vfx.paint(shape.halo, color, math.min(0.5 + flicker + 0.5 * fade, 1))
			else
				shape.core.part.Transparency = 1
				shape.halo.part.Transparency = 1
			end
		end
	end)
end

-- Raio antigo por Beam com textura (reserva: os desenhos Raio1-3 de scripts/vfx-texturas.py).
function Vfx.lightningBeam(a: Vector3, b: Vector3, color: Color3, width: number, life: number)
	local a0 = kit.attachmentAt(CFrame.new(a), life + 0.1)
	local a1 = kit.attachmentAt(CFrame.new(b), life + 0.1)
	local beams: { Beam } = {}
	type BeamSpec = { width: number, color: Color3, base: number }
	-- o desenho do raio é uma linha fina dentro da textura: a largura do Beam precisa ser bem maior que a do raio
	local specs: { BeamSpec } = {
		{ width = width * 5, color = color, base = 0.15 },
		{ width = width * 2.4, color = WHITE:Lerp(color, 0.25), base = 0 },
	}
	-- brilho macio por baixo (o raio lê de longe)
	local glow = Instance.new("Beam")
	glow.Attachment0 = a0
	glow.Attachment1 = a1
	glow.Texture = Vfx.TEX.Feixe
	glow.TextureMode = Enum.TextureMode.Stretch
	glow.Color = ColorSequence.new(color)
	glow.LightEmission = 1
	glow.LightInfluence = 0
	glow.Brightness = 2
	glow.FaceCamera = true
	glow.Width0 = width * 2.2
	glow.Width1 = width * 2.2
	glow.Transparency = NumberSequence.new(0.35)
	glow.Parent = a0
	for index, spec in specs do
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Texture = RAIOS[rng:NextInteger(1, #RAIOS)]
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.Color = ColorSequence.new(spec.color)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Brightness = if index == 1 then 2.5 else 4
		beam.FaceCamera = true
		beam.Segments = 12
		beam.Width0 = spec.width
		beam.Width1 = spec.width
		beam:SetAttribute("Base", spec.base)
		beam.Parent = a0
		table.insert(beams, beam)
	end
	local nextSwap = 0
	local length = (b - a).Magnitude
	Vfx.run(life, function(t: number, alpha: number)
		if t >= nextSwap then
			nextSwap = t + 0.05
			local curve0 = rng:NextNumber(-1, 1) * math.min(length * 0.12, 3)
			local curve1 = rng:NextNumber(-1, 1) * math.min(length * 0.12, 3)
			for _, beam in beams do
				beam.Texture = RAIOS[rng:NextInteger(1, #RAIOS)]
				beam.CurveSize0 = curve0
				beam.CurveSize1 = curve1
			end
		end
		local flicker = if rng:NextNumber() < 0.2 then 0.4 else 0
		glow.Transparency = NumberSequence.new(0.35 + 0.65 * ramp(alpha, 0.4, 1))
		for _, beam in beams do
			local baseT = beam:GetAttribute("Base") :: number
			beam.Transparency = NumberSequence.new(math.min(baseT + flicker + (1 - baseT) * ramp(alpha, 0.5, 1), 1))
		end
	end)
end

-- Feixe contínuo de `a0` a `a1` (Attachments) com textura que corre; devolve o Beam para quem quiser animar.
function Vfx.beam(a0: Attachment, a1: Attachment, texture: string, width: number, color: Color3, speed: number): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Texture = texture
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = math.max(width * 3, 2)
	beam.TextureSpeed = speed
	beam.Color = ColorSequence.new(color)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Brightness = 3
	beam.FaceCamera = true
	beam.Segments = 8
	beam.Width0 = width
	beam.Width1 = width
	beam.Parent = a0
	return beam
end

-- ===== Partículas =====

export type BurstOpts = { scale: number?, speed: number?, life: number?, spread: number?, color2: Color3? }

-- Emissor de um tipo pronto, parado (Rate 0), no `parent`. Tipos: "faisca", "risco", "impacto", "fumaca", "sombra",
-- "fogo", "eletrico", "brilho", "pena", "rachadura" (no chão) e os da aura v2 (cometa da flecha): "linguas",
-- "auraBrilho", "pontos", "lasca".
function Vfx.emitter(parent: Instance, kind: string, color: Color3, opts: BurstOpts?): ParticleEmitter
	local o: BurstOpts = opts or {}
	local s = o.scale or 1
	local v = o.speed or 1
	local spread = o.spread or 180
	local c2 = o.color2 or color
	local e: ParticleEmitter
	if kind == "rachadura" then
		-- rachaduras deitadas no chão (VelocityPerpendicular com a velocidade para cima): abrem rápido e somem
		e = kit.emitter(parent, {
			texture = Vfx.PART.AuraRachadura,
			orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			size = kit.seq({ { 0, 3 * s }, { 0.1, 8.5 * s }, { 1, 9 * s } }),
			transparency = kit.seq({ { 0, 0 }, { 0.6, 0.1 }, { 1, 1 } }),
			life = NumberRange.new(1.8 * (o.life or 1)),
			speed = NumberRange.new(0.01),
			color = ColorSequence.new(color),
			light = 0,
		})
	elseif kind == "linguas" then
		-- leque de línguas afiadas: VelocityParallel = a ponta vai para onde a partícula anda
		e = kit.emitter(parent, {
			texture = Vfx.PART.AuraLinguas,
			orientation = Enum.ParticleOrientation.VelocityParallel,
			size = kit.seq({ { 0, 1.4 * s }, { 0.35, 3 * s }, { 1, 2.2 * s } }),
			transparency = kit.seq({ { 0, 1 }, { 0.15, 0.1 }, { 0.7, 0.3 }, { 1, 1 } }),
			life = NumberRange.new(0.35 * (o.life or 1), 0.55 * (o.life or 1)),
			speed = NumberRange.new(4 * v, 7 * v),
			color = ColorSequence.new(color, c2),
			spread = Vector2.new(spread, spread),
			drag = 2,
			acceleration = Vector3.new(0, 6, 0),
			light = 0, -- pintadas, sólidas (referência 2); somando luz viravam um pelo claro e lavado
		})
		frozenFrame(e)
	elseif kind == "auraBrilho" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.AuraBrilho,
			size = kit.seq({ { 0, 5 * s }, { 1, 5.6 * s } }),
			transparency = kit.seq({ { 0, 1 }, { 0.3, 0.45 }, { 0.7, 0.5 }, { 1, 1 } }),
			life = NumberRange.new(0.6 * (o.life or 1), 0.8 * (o.life or 1)),
			speed = NumberRange.new(0),
			color = ColorSequence.new(color),
			rotation = NumberRange.new(0),
			light = 1,
			zOffset = -1.3, -- na frente dos mantos, ainda atrás do corpo
			locked = true,
		})
	elseif kind == "pontos" then
		-- coluna de pontinhos subindo (alinhada com o movimento)
		e = kit.emitter(parent, {
			texture = Vfx.PART.AuraPontos,
			orientation = Enum.ParticleOrientation.VelocityParallel,
			size = kit.seq({ { 0, 0.9 * s }, { 1, 0.6 * s } }),
			transparency = kit.seq({ { 0, 0.1 }, { 0.75, 0.25 }, { 1, 1 } }),
			life = NumberRange.new(0.5 * (o.life or 1), 0.8 * (o.life or 1)),
			speed = NumberRange.new(5 * v, 8 * v),
			color = ColorSequence.new(WHITE, color),
			spread = Vector2.new(spread, spread),
			drag = 3,
			acceleration = Vector3.new(0, 4, 0),
			light = 1,
		})
	elseif kind == "lasca" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.AuraLasca,
			size = kit.seq({ { 0, 0.55 * s }, { 1, 0.3 * s } }),
			transparency = kit.seq({ { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } }),
			life = NumberRange.new(0.7 * (o.life or 1), 1.1 * (o.life or 1)),
			speed = NumberRange.new(4 * v, 8 * v),
			color = ColorSequence.new(color, c2),
			spread = Vector2.new(spread, spread),
			drag = 2.5,
			acceleration = Vector3.new(0, 4, 0),
			spin = NumberRange.new(-150, 150),
			light = 1,
		})
	elseif kind == "risco" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.Risco,
			orientation = Enum.ParticleOrientation.VelocityParallel,
			size = kit.seq({ { 0, 2.6 * s }, { 1, 0.3 * s } }),
			transparency = kit.seq({ { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } }),
			life = NumberRange.new(0.14 * (o.life or 1), 0.28 * (o.life or 1)),
			speed = NumberRange.new(45 * v, 80 * v),
			color = ColorSequence.new(WHITE, c2),
			spread = Vector2.new(spread, spread),
			drag = 9,
			light = 1,
		})
	elseif kind == "impacto" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.Impacto,
			size = kit.seq({ { 0, 3 * s }, { 1, 6.5 * s } }),
			transparency = kit.seq({ { 0, 0 }, { 0.8, 0.1 }, { 1, 1 } }),
			life = NumberRange.new(0.18 * (o.life or 1)),
			speed = NumberRange.new(0),
			color = ColorSequence.new(WHITE:Lerp(color, 0.35), color),
			light = 1,
			zOffset = 1,
		})
		flipbook(e, Enum.ParticleFlipbookLayout.Grid2x2, Enum.ParticleFlipbookMode.OneShot)
	elseif kind == "fumaca" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.Fumaca,
			-- leve e pequena: grande e opaca virava um algodão cobrindo o golpe
			size = kit.seq({ { 0, 1.5 * s }, { 1, 3.4 * s } }),
			transparency = kit.seq({ { 0, 0.35 }, { 0.6, 0.5 }, { 1, 1 } }),
			life = NumberRange.new(0.5 * (o.life or 1), 0.85 * (o.life or 1)),
			speed = NumberRange.new(5 * v, 14 * v),
			color = ColorSequence.new(color, c2),
			spread = Vector2.new(spread, spread),
			drag = 4,
			rotation = NumberRange.new(-30, 30),
			spin = NumberRange.new(-40, 40),
			light = 0,
			lightInfluence = 0.5,
			acceleration = Vector3.new(0, 2, 0),
		})
		flipbook(e, Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.OneShot)
	elseif kind == "sombra" then
		-- fumaça PRETA por trás do brilho (tutorial da bola de fogo: cor 0,0,0, LightEmission 0, ZOffset menor que o do
		-- fogo): o contorno escuro faz o miolo claro saltar. `color` = o tom escuro (Vfx.tones).
		e = kit.emitter(parent, {
			texture = Vfx.PART.Fumaca,
			size = kit.seq({ { 0, 1.8 * s }, { 1, 4.2 * s } }),
			transparency = kit.seq({ { 0, 0.35 }, { 0.5, 0.5 }, { 1, 1 } }),
			life = NumberRange.new(0.45 * (o.life or 1), 0.8 * (o.life or 1)),
			speed = NumberRange.new(2 * v, 7 * v),
			color = ColorSequence.new(color, c2),
			spread = Vector2.new(spread, spread),
			drag = 3,
			rotation = NumberRange.new(-180, 180),
			spin = NumberRange.new(-60, 60),
			light = 0,
			lightInfluence = 0,
			zOffset = -1,
		})
		flipbook(e, Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.OneShot)
	elseif kind == "fogo" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.Fogo,
			orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
			size = kit.seq({ { 0, 1.1 * s }, { 0.3, 1.9 * s }, { 1, 0.3 * s } }),
			transparency = kit.seq({ { 0, 0.1 }, { 0.75, 0.2 }, { 1, 1 } }),
			life = NumberRange.new(0.35 * (o.life or 1), 0.65 * (o.life or 1)),
			speed = NumberRange.new(2 * v, 6 * v),
			-- cor forte: com 60% de branco a chama virava um pingo creme
			color = ColorSequence.new(WHITE:Lerp(color, 0.75), c2),
			spread = Vector2.new(spread, spread),
			acceleration = Vector3.new(0, 9, 0),
			rotation = NumberRange.new(-10, 10),
			light = 0.85,
		})
		flipbook(e, Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.Loop)
		e.FlipbookStartRandom = true
	elseif kind == "eletrico" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.Eletrico,
			size = kit.seq({ { 0, 1.8 * s }, { 1, 2.4 * s } }),
			transparency = kit.seq({ { 0, 0 }, { 1, 0.6 } }),
			life = NumberRange.new(0.07, 0.13),
			speed = NumberRange.new(0),
			color = ColorSequence.new(WHITE:Lerp(color, 0.3), color),
			light = 1,
		})
		flipbook(e, Enum.ParticleFlipbookLayout.Grid2x2, Enum.ParticleFlipbookMode.Random)
		e.FlipbookStartRandom = true
	elseif kind == "brilho" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.Brilho,
			size = kit.seq({ { 0, 5 * s }, { 1, 8 * s } }),
			transparency = kit.seq({ { 0, 0.15 }, { 1, 1 } }),
			life = NumberRange.new(0.14 * (o.life or 1)),
			speed = NumberRange.new(0),
			color = ColorSequence.new(color),
			light = 1,
		})
	elseif kind == "pena" then
		e = kit.emitter(parent, {
			texture = Vfx.PART.Pena,
			size = kit.seq({ { 0, 0.55 * s }, { 1, 0.4 * s } }),
			transparency = kit.seq({ { 0, 0.05 }, { 0.7, 0.2 }, { 1, 1 } }),
			life = NumberRange.new(0.9, 1.5),
			speed = NumberRange.new(1 * v, 3 * v),
			color = ColorSequence.new(color, c2),
			spread = Vector2.new(spread, spread),
			spin = NumberRange.new(-90, 90),
			acceleration = Vector3.new(0, -3, 0),
			drag = 1,
			light = 0.8,
		})
	else -- "faisca"
		e = kit.emitter(parent, {
			texture = Vfx.PART.Faisca,
			size = kit.seq({ { 0, 0.9 * s }, { 1, 0 } }),
			transparency = kit.seq({ { 0, 0 }, { 1, 0.3 } }),
			life = NumberRange.new(0.25 * (o.life or 1), 0.5 * (o.life or 1)),
			speed = NumberRange.new(16 * v, 38 * v),
			color = ColorSequence.new(WHITE, c2),
			spread = Vector2.new(spread, spread),
			drag = 6,
			spin = NumberRange.new(-260, 260),
			light = 1,
		})
	end
	e.Brightness = if kind == "fumaca" or kind == "sombra"
		then 1
		elseif kind == "linguas" then 1.6
		elseif kind == "rachadura" then 1.3
		elseif kind == "auraBrilho" then 1
		else 2.2
	return e
end

-- Rajada de `count` partículas do tipo `kind` saindo do +Y de `cframe`.
function Vfx.burst(cframe: CFrame, kind: string, count: number, color: Color3, opts: BurstOpts?)
	local attachment = kit.attachmentAt(cframe, 2.2)
	Vfx.emitter(attachment, kind, color, opts):Emit(count)
end

-- ===== Luz, câmera e "impact frame" =====

function Vfx.flash(position: Vector3, color: Color3, range: number, brightness: number, life: number)
	local attachment = kit.attachmentAt(CFrame.new(position), life + 0.05)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = attachment
	Vfx.run(life, function(_t: number, alpha: number)
		light.Brightness = brightness * (1 - alpha) ^ 2
	end)
end

-- O efeito está perto da câmera deste cliente?
function Vfx.near(position: Vector3, distance: number): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude <= distance
end

local shakeUntil = 0
local shakePower = 0
local shakeBound = false

-- Tremor de câmera (só quem chama vê): `power` em graus.
function Vfx.shake(power: number, duration: number)
	local now = os.clock()
	if now + duration > shakeUntil then
		shakeUntil = now + duration
	end
	shakePower = math.max(shakePower * ramp(shakeUntil - now, 0, 0.3), power)
	if shakeBound then
		return
	end
	shakeBound = true
	RunService:BindToRenderStep("VfxTremor", Enum.RenderPriority.Camera.Value + 1, function()
		local camera = workspace.CurrentCamera
		local left = shakeUntil - os.clock()
		if left <= 0 or not camera then
			RunService:UnbindFromRenderStep("VfxTremor")
			shakeBound = false
			shakePower = 0
			return
		end
		local k = math.rad(shakePower) * math.clamp(left / 0.25, 0, 1)
		camera.CFrame = camera.CFrame
			* CFrame.Angles(rng:NextNumber(-k, k), rng:NextNumber(-k, k), rng:NextNumber(-k, k) * 0.5)
	end)
end

local frameToken = 0

-- "Impact frame" de anime: dois quadros de contraste alto e sem cor (puxado para `tint`) e volta suave.
function Vfx.impactFrame(tint: Color3?)
	frameToken += 1
	local token = frameToken
	local old = Lighting:FindFirstChild("VfxImpacto")
	if old then
		old:Destroy()
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "VfxImpacto"
	cc.Brightness = 0.25
	cc.Contrast = 1.2
	cc.Saturation = -1
	cc.TintColor = if tint then WHITE:Lerp(tint, 0.35) else WHITE
	cc.Parent = Lighting
	task.delay(0.06, function()
		if token ~= frameToken or not cc.Parent then
			return
		end
		cc.Saturation = 0.3
		cc.Contrast = 0.3
		cc.Brightness = 0.08
		cc.TintColor = WHITE
		Vfx.run(0.25, function(_t: number, alpha: number)
			if not cc.Parent then
				return
			end
			cc.Saturation = 0.3 * (1 - alpha)
			cc.Contrast = 0.3 * (1 - alpha)
			cc.Brightness = 0.08 * (1 - alpha)
			if alpha >= 1 then
				cc:Destroy()
			end
		end)
	end)
	Debris:AddItem(cc, 1)
end

-- ===== Personagem =====

-- Silhueta brilhante do personagem que fica no lugar e some (rastro de avanço).
function Vfx.afterimage(character: Model, color: Color3, life: number, startTransparency: number?)
	local start = startTransparency or 0.35
	local ghosts: { BasePart } = {}
	for _, item in character:GetChildren() do
		if item:IsA("BasePart") and item.Name ~= "HumanoidRootPart" and item.Transparency < 0.9 then
			local ghost: BasePart
			if item:IsA("MeshPart") then
				local copy = item:Clone()
				copy:ClearAllChildren()
				copy.TextureID = ""
				ghost = copy
			else
				local copy = Instance.new("Part")
				copy.Size = item.Size
				ghost = copy
			end
			ghost.Anchored = true
			ghost.CanCollide = false
			ghost.CanQuery = false
			ghost.CanTouch = false
			ghost.CastShadow = false
			ghost.Massless = true
			ghost.Material = Enum.Material.Neon
			ghost.Color = color
			ghost.Transparency = start
			ghost.CFrame = item.CFrame
			ghost.Parent = kit.folder()
			Debris:AddItem(ghost, life + 0.1)
			table.insert(ghosts, ghost)
		end
	end
	Vfx.run(life, function(_t: number, alpha: number)
		for _, ghost in ghosts do
			ghost.Transparency = start + (1 - start) * alpha
		end
	end)
end

-- Placa rúnica deitada (círculo mágico) que abre, gira e some; `tilt` deita em outro plano.
function Vfx.rune(cframe: CFrame, radius: number, color: Color3, life: number, spin: number, open: number?)
	local fx = Vfx.mesh("Placa", life + 0.1)
	if not fx then
		return
	end
	local turn = rng:NextNumber(0, math.pi * 2)
	local opening = open or 0.2
	Vfx.run(life, function(t: number, alpha: number)
		local grow = outCubic(math.min(t / opening, 1))
		local size = radius * 2 * (0.5 + 0.5 * grow)
		Vfx.place(fx, cframe * CFrame.Angles(0, turn + spin * t, 0), Vector3.new(size, 1, size))
		Vfx.paint(fx, color, math.max((1 - grow) * 0.8, ramp(alpha, 0.8, 1)))
	end)
end

-- Carrega as texturas antes do primeiro golpe (sem isso, as primeiras partículas saem como quadrados brancos).
function Vfx.preload()
	task.spawn(function()
		local decals: { Instance } = {}
		for _, group in { Vfx.TEX, Vfx.PART } :: { { [string]: string } } do
			for _, image in group do
				local decal = Instance.new("Decal")
				decal.Texture = image
				table.insert(decals, decal)
			end
		end
		local root = ReplicatedStorage:WaitForChild("ClasseFxModelos", 30)
		local folder = if root then root:WaitForChild("Vfx", 10) else nil
		if folder then
			table.insert(decals, folder)
		end
		pcall(function()
			ContentProvider:PreloadAsync(decals)
		end)
	end)
end

Vfx.WHITE = WHITE
Vfx.localPlayer = localPlayer

return Vfx
