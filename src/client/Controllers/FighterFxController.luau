--!strict
-- Efeitos dos golpes do Lutador, v3 (13/12; o designer: "melhore as animações do lutador, ela está bem ruim comparado
-- aos demais personagens"). Mesmo estilo das outras classes (client/Vfx; skill vfx-habilidades): ondas de choque
-- entalhadas saindo do punho na direção do soco, uma atrás da outra; esfera de energia e estrela de impacto em flipbook;
-- riscos de velocidade; faíscas elétricas de chi (a aura aprovada do Bastião e da Veloz é elétrica) e raios saindo do
-- punho nos golpes pesados; lua de corte no gancho e no Chute; onda no chão PARADA (o designer reprovou o "redemoinho"
-- do Bastião); poeira e pedras. O Foco Interior deixa a aura azul no corpo (ClassFxController, Attribute
-- DamageBonusUntil). A v2 (12/12) usava anéis e estrelas chatos de textura.
-- Marcadores das animações (scripts/animacoes-lutador.py): "Impacto" = "<lado>:<força>" (lado E/D; força leve,
-- pesado, final, rajada) ou "giro"/"foco"; "Carga" = "D"/"E" ou "foco". A animação replica para os outros clientes e
-- os marcadores disparam em cada um: todo mundo vê o efeito na hora do golpe, sem Remote.
-- Só no próprio jogador, nos pesados: linhas na tela, FOV, pausa curta (hitstop), tremor e, na Palma, o impact frame.
-- Cores (pedido do designer em 12/12: "amarelo, azul, branco, rosa"): uma dominante e uma de destaque por golpe; a
-- Rajada, que é a ultimate, passa por todas, soco a soco. Sons: client/AttackSounds, nos mesmos marcadores.

local Debris: Debris = game:GetService("Debris")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Balance")
local Abilities = require(Balance:WaitForChild("Abilities"))
local AttackAnimationController = require(script.Parent.AttackAnimationController)
local AttackFxController = require(script.Parent.AttackFxController)
local AttackSounds = require(script.Parent.Parent:WaitForChild("AttackSounds"))
local Vfx = require(script.Parent.Parent:WaitForChild("Vfx"))

local kit = AttackFxController.kit

local COLORS = {
	Azul = Color3.fromHex("42A9F5"),
	Rosa = Color3.fromHex("FF6FAE"),
	Amarelo = Color3.fromHex("FFD54A"),
	Branco = Color3.fromHex("FFFFFF"),
	Lilas = Color3.fromHex("B79AFF"),
}
local WHITE = COLORS.Branco
local BLACK = Color3.new(0, 0, 0)
local DUST = Color3.fromRGB(214, 196, 168)
local SMOKE_GRAY = Color3.fromRGB(196, 198, 212)
local UP = Vector3.yAxis
local VISUAL_NAME = "EquipamentoVisual" -- peça no corpo (GearVisualService)

type Palette = { main: Color3, accent: Color3 }
local PALETTES: { [string]: Palette } = {
	Combo1 = { main = COLORS.Azul, accent = COLORS.Branco }, -- jab
	Combo2 = { main = COLORS.Rosa, accent = COLORS.Branco }, -- direto
	Combo3 = { main = COLORS.Amarelo, accent = COLORS.Rosa }, -- gancho final
	PalmaDeFerro = { main = COLORS.Amarelo, accent = COLORS.Branco },
	ChuteGiratorio = { main = COLORS.Azul, accent = COLORS.Rosa },
	FocoInterior = { main = COLORS.Azul, accent = COLORS.Branco }, -- azul como a aura que fica (GDD: "aura azul")
	RajadaDeCemPunhos = { main = COLORS.Amarelo, accent = COLORS.Rosa }, -- carga e golpe grande do fim
}
-- Socos da Rajada: um tom por soco, em roda (o destaque é o tom seguinte).
local RAJADA_CYCLE: { Color3 } = { COLORS.Azul, COLORS.Rosa, COLORS.Amarelo, COLORS.Branco, COLORS.Lilas }
local FALLBACK: Palette = { main = COLORS.Azul, accent = COLORS.Branco }

-- Som do corte do ar no começo de cada golpe (a Palma e o Foco começam pela carga; a Rajada, pelos socos).
local SWING_SOUNDS: { [string]: string } = {
	Combo1 = "Swing",
	Combo2 = "Swing",
	Combo3 = "SwingPesado",
	ChuteGiratorio = "Giro",
}
-- Força do soco -> som do impacto e faixa de variação da altura.
local IMPACT_SOUNDS: { [string]: { name: string, low: number, high: number } } = {
	leve = { name = "HitLeve", low = 0.94, high = 1.1 },
	rajada = { name = "HitRajada", low = 0.9, high = 1.15 },
	pesado = { name = "HitPesado", low = 0.97, high = 1.03 },
	final = { name = "HitPesado", low = 1.04, high = 1.08 },
}

-- Membros com rastro durante cada golpe (o resto do corpo não deixa rastro).
local TRAILS: { [string]: { string } } = {
	Combo1 = { "LeftHand" },
	Combo2 = { "RightHand" },
	Combo3 = { "LeftHand" },
	PalmaDeFerro = { "RightHand" },
	ChuteGiratorio = { "RightLowerLeg" },
	RajadaDeCemPunhos = { "LeftHand", "RightHand" },
}

-- Força do golpe -> tamanhos (studs), vidas (s) e quantidades.
type Strength = {
	ring: number, -- raio final da onda do soco
	ringLife: number,
	waves: number, -- ondas que saem uma atrás da outra
	sphere: number, -- raio da esfera de energia (0 = sem)
	star: number, -- escala da estrela de impacto
	streaks: number,
	sparks: number, -- faíscas elétricas
	bolts: number, -- raios saindo do punho
	ghosts: number, -- punhos fantasmas (Rajada)
	ground: number, -- raio da onda no chão (0 = sem)
	heavy: boolean, -- linhas na tela, FOV, hitstop e tremor (só o próprio jogador)
}
local STRENGTHS: { [string]: Strength } = {
	leve = {
		ring = 2.6,
		ringLife = 0.24,
		waves = 2,
		sphere = 0.9,
		star = 0.55,
		streaks = 6,
		sparks = 2,
		bolts = 0,
		ghosts = 0,
		ground = 0,
		heavy = false,
	},
	rajada = {
		ring = 2.1,
		ringLife = 0.2,
		waves = 1,
		sphere = 0,
		star = 0.45,
		streaks = 3,
		sparks = 0, -- a Rajada não tem nada elétrico (designer, 14/12: "não precisa colocar os raios")
		bolts = 0,
		ghosts = 2,
		ground = 0,
		heavy = false,
	},
	pesado = {
		ring = 5.5,
		ringLife = 0.34,
		waves = 3,
		sphere = 2.3,
		star = 1.2,
		streaks = 14,
		sparks = 5,
		bolts = 3,
		ghosts = 0,
		ground = 7.5,
		heavy = true,
	},
	final = {
		ring = 4.5,
		ringLife = 0.32,
		waves = 2,
		sphere = 1.8,
		star = 1,
		streaks = 10,
		sparks = 4,
		bolts = 2,
		ghosts = 0,
		ground = 6,
		heavy = true,
	},
}

-- O golpe grande do fim da Rajada: o mesmo peso da Palma, sem faíscas elétricas nem raios.
local RAJADA_FINAL: Strength = table.clone(STRENGTHS.pesado)
RAJADA_FINAL.sparks = 0
RAJADA_FINAL.bolts = 0

-- Rajada de Cem Punhos (ultimate), v2 (14/12; o designer: "6 punhos gigantes atravessando o alvo de várias direções,
-- mais chamativo, efeito de fumaça e partículas, não precisa colocar os raios"). Cada punho nasce no marcador
-- "Gigante" (1 a 6) da animação, chega ao alvo GIANT_IN depois (a hora dos golpes 2 a 7 do servidor, um a cada 0,2 s),
-- para um instante e sai do outro lado sumindo. Malhas Anime_Punho* (scripts/blender/vfx_anime.py): 3 tons de face em
-- Neon (claro em cima, a cor no meio, escuro embaixo e entre os dedos: com um tom só, o punho virava uma silhueta) e a
-- casca de fora, que vira o "eco" que cresce no impacto.
local GIANT_SCALE = 4.2 -- a malha tem ~1,26 de largura: punho de ~5,3 studs, maior que o personagem (3,4 ficava pequeno)
local GIANT_IN = 0.1 -- s do marcador até o punho chegar ao alvo
local GIANT_HOLD = 0.05 -- s quase parado no alvo (o peso do impacto)
local GIANT_OUT = 0.16 -- s atravessando e sumindo do outro lado
local GIANT_FROM = 16 -- studs do alvo de onde ele vem
local GIANT_PAST = 9 -- studs depois do alvo até onde ele vai
-- De onde vem cada punho, no espaço do Lutador no começo da Rajada (x direita, y cima, z para trás: o alvo fica em -z).
local GIANT_FROM_DIRS: { Vector3 } = {
	Vector3.new(-1, 0.3, 0.2), -- da esquerda
	Vector3.new(1, 0.4, 0.1), -- da direita, um pouco de cima
	Vector3.new(-0.2, 1, 0.3), -- de cima (martelo)
	Vector3.new(0.7, -0.5, 0.3), -- de baixo, saindo do chão (gancho)
	Vector3.new(-0.6, 0.55, -0.7), -- de trás do alvo, pela esquerda
	Vector3.new(0.2, 0.3, 1), -- por cima do ombro do Lutador, reto: o maior, antes do golpe final
}
local GIANT_SIZES: { number } = { 1, 1, 1.05, 1, 1, 1.35 }
local GIANT_COLORS: { Color3 } = { COLORS.Azul, COLORS.Rosa, COLORS.Lilas, COLORS.Azul, COLORS.Rosa, COLORS.Amarelo }
local GIANT_TRAIL_LIFE = 0.22

local SPIN_RADIUS = 7 -- Balance/Abilities SpinKick.range: a onda no chão mostra a área do golpe
local GHOST_LIFE = 0.16
local TRAIL_LIFE = 0.14
local TRAIL_HALF_WIDTH = 0.28 -- studs: um risco fino atrás do punho

local localPlayer = Players.LocalPlayer
local rng = Random.new()
local wired: { [AnimationTrack]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local rajadaStep: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Rajada em curso de cada personagem: o espaço do Lutador no começo (o servidor fixa a direção no início) e o alvo.
type Barrage = { frame: CFrame, target: Model?, point: Vector3 }
local barrages: { [Model]: Barrage } = setmetatable({}, { __mode = "k" }) :: any

local FighterFxController = {}

-- ===== Utilitários =====

local function partOf(character: Model, name: string): BasePart?
	local part = character:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

local function gloveOf(character: Model, side: string): Model?
	for _, child in character:GetChildren() do
		if child.Name == VISUAL_NAME and child:IsA("Model") and child:GetAttribute("Categoria") == "Luva" then
			if child:GetAttribute("Lado") == side then
				return child
			end
		end
	end
	return nil
end

-- Uma direção qualquer perpendicular a `direction` (unitária).
local function sideways(direction: Vector3): Vector3
	local reference = if math.abs(direction.Y) > 0.9 then Vector3.xAxis else UP
	local cross = direction:Cross(reference)
	local angle = rng:NextNumber(0, math.pi * 2)
	local other = direction:Cross(cross)
	local v = cross.Unit * math.cos(angle) + other.Unit * math.sin(angle)
	return if v.Magnitude > 1e-3 then v.Unit else Vector3.xAxis
end

-- ===== Peças do efeito =====

-- Ondas de choque entalhadas saindo do punho: a 1ª nasce no punho e as outras mais à frente, menores e na cor de
-- destaque, uma a cada 0,05 s (parece uma onda que anda).
local function punchWaves(fist: Vector3, direction: Vector3, palette: Palette, strength: Strength)
	for i = 1, strength.waves do
		local function wave()
			local center = fist + direction * (0.3 + (i - 1) * strength.ring * 0.32)
			local color = if i % 2 == 1 then palette.main else palette.accent
			local size = strength.ring * (1 - (i - 1) * 0.18)
			Vfx.shockwave(kit.towards(center, direction), size * 0.12, size, color, strength.ringLife, {
				start = if i == 1 then 0 else 0.15,
			})
		end
		if i == 1 then
			wave()
		else
			task.delay((i - 1) * 0.05, wave)
		end
	end
end

-- Miolo do impacto: estrela em flipbook, esfera de energia, riscos para a frente, faíscas elétricas e raios.
local function impactCore(fist: Vector3, direction: Vector3, palette: Palette, strength: Strength)
	Vfx.burst(CFrame.new(fist + direction * 0.3), "impacto", 1, palette.main, { scale = strength.star })
	if strength.sphere > 0 then
		Vfx.sphere(
			fist + direction * 0.5,
			strength.sphere * 0.25,
			strength.sphere,
			palette.main,
			if strength.heavy then 0.3 else 0.18,
			{ hold = 0.15 }
		)
	end
	Vfx.burst(kit.towards(fist, direction), "risco", strength.streaks, palette.accent, {
		spread = if strength.heavy then 22 else 28,
		scale = if strength.heavy then 0.8 else 0.55,
	})
	if strength.sparks > 0 then
		Vfx.burst(CFrame.new(fist + direction * 0.4), "eletrico", strength.sparks, palette.accent, {
			scale = if strength.heavy then 1.1 else 0.65,
		})
	end
	for _ = 1, strength.bolts do
		local tip = fist + direction * rng:NextNumber(3.5, 5.5) + sideways(direction) * rng:NextNumber(0.6, 2)
		Vfx.lightning(fist + direction * 0.4, tip, palette.main, 0.13, 0.24)
	end
end

-- Onda no chão (parada: dois anéis entalhados que crescem) e poeira. Devolve o ponto do chão.
local function groundHit(character: Model, root: BasePart, palette: Palette, radius: number, dust: number): Vector3
	local floor = kit.floorBelow(character, root)
	Vfx.shockwave(CFrame.new(floor + Vector3.new(0, 0.2, 0)), 1, radius, palette.main, 0.42, { spin = 0 })
	Vfx.shockwave(CFrame.new(floor + Vector3.new(0, 0.25, 0)), 0.6, radius * 0.65, palette.accent, 0.34, {
		spin = 0,
		start = 0.3,
	})
	if dust > 0 then
		Vfx.burst(kit.towards(floor, UP), "fumaca", dust, DUST, { spread = 80, scale = 0.7 })
	end
	return floor
end

-- Peso do golpe, só no próprio jogador.
local function feel(track: AnimationTrack, power: number, frameTint: Color3?)
	kit.screenLines()
	kit.fovKick()
	kit.hitstop(track)
	Vfx.shake(power, 0.28)
	if frameTint then
		Vfx.impactFrame(frameTint)
	end
end

-- Punhos fantasmas da Rajada: cópias da luva (ou da mão) em Neon que disparam para a frente e somem.
local function ghostFists(character: Model, side: string, direction: Vector3, color: Color3, count: number)
	local source: Instance? = gloveOf(character, side)
	if not source then
		source = partOf(character, if side == "D" then "RightHand" else "LeftHand")
	end
	if not source then
		return
	end
	local pivot = if source:IsA("Model") then source:GetPivot() elseif source:IsA("BasePart") then source.CFrame else nil
	if not pivot then
		return
	end
	for _ = 1, count do
		local clone = source:Clone()
		if not clone then
			continue
		end
		local parts: { BasePart } = {}
		local all = clone:GetDescendants()
		table.insert(all, clone)
		for _, item in all do
			if item:IsA("BasePart") then
				item.Anchored = true
				item.CanCollide = false
				item.CanQuery = false
				item.CanTouch = false
				item.CastShadow = false
				item.Massless = true
				if item.Transparency < 1 then
					item.Material = Enum.Material.Neon
					item.Color = color:Lerp(WHITE, 0.25)
					if item:IsA("MeshPart") then
						item.TextureID = ""
					end
					table.insert(parts, item)
				end
			elseif item ~= clone then
				item:Destroy()
			end
		end
		local start = pivot + sideways(direction) * rng:NextNumber(0.4, 1.2) + direction * rng:NextNumber(0.2, 0.9)
		local travel = direction * rng:NextNumber(1.6, 2.6)
		clone.Parent = kit.folder()
		Debris:AddItem(clone, GHOST_LIFE + 0.2)
		local function place(cframe: CFrame)
			if clone:IsA("Model") then
				clone:PivotTo(cframe)
			elseif clone:IsA("BasePart") then
				clone.CFrame = cframe
			end
		end
		kit.animate(GHOST_LIFE, function(alpha: number)
			if not clone.Parent then
				return
			end
			place(start + travel * alpha)
			for _, part in parts do
				part.Transparency = 0.35 + 0.65 * alpha
			end
			if alpha >= 1 then
				clone:Destroy()
			end
		end)
	end
end

-- Energia juntando no punho (Palma e o golpe grande da Rajada): brilho preso na mão e faíscas elétricas estalando (na
-- Rajada, pontinhos de luz subindo no lugar das faíscas: ela não tem nada elétrico).
local function chargeFist(character: Model, side: string, palette: Palette, electric: boolean)
	local hand = partOf(character, if side == "D" then "RightHand" else "LeftHand")
	if not hand then
		return
	end
	AttackSounds.play("Carga", hand.Position)
	local attachment = Instance.new("Attachment")
	attachment.Parent = hand
	Debris:AddItem(attachment, 0.6)
	local glow = Vfx.emitter(attachment, "brilho", palette.main, { scale = 0.4, life = 1.6 })
	glow.LockedToPart = true
	glow:Emit(1)
	if not electric then
		Vfx.burst(CFrame.new(hand.Position), "pontos", 10, palette.main, { spread = 60, scale = 0.8 })
		return
	end
	local crackle = Vfx.emitter(attachment, "eletrico", palette.accent, { scale = 0.7 })
	crackle.LockedToPart = true
	crackle.Rate = 40
	crackle.Enabled = true
	crackle:Emit(2)
	task.delay(0.14, function()
		crackle.Enabled = false
	end)
end

-- ===== Rajada de Cem Punhos: punhos gigantes =====

-- Alvo da Rajada: o mob mais perto dentro da área do golpe (Balance/Abilities HundredFists: alcance e largura à
-- frente); sem mob, um ponto à frente do Lutador.
local function barrageOf(character: Model, root: BasePart): Barrage
	local def = Abilities.HundredFists
	local range = if def and def.kind == "Barrage" then def.range else 7
	local width = if def and def.kind == "Barrage" then def.width else 6
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local frame = CFrame.lookAt(root.Position, root.Position + flat)
	local center = root.Position + flat * (range * 0.5)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, kit.folder() }
	local best: Model? = nil
	local bestDistance = math.huge
	local box = CFrame.lookAt(center, center + flat)
	for _, part in workspace:GetPartBoundsInBox(box, Vector3.new(width, 10, range), params) do
		local model = part:FindFirstAncestorWhichIsA("Model")
		while model and model:GetAttribute("MobId") == nil do
			model = model:FindFirstAncestorWhichIsA("Model")
		end
		if model then
			local distance = (model:GetPivot().Position - root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = model, distance
			end
		end
	end
	return { frame = frame, target = best, point = root.Position + flat * 4.5 + Vector3.new(0, 0.6, 0) }
end

-- Onde o alvo está agora (os punhos seguem o mob se ele se mexer).
local function barragePoint(barrage: Barrage): Vector3
	local model = barrage.target
	if model and model.Parent then
		local hrp = model:FindFirstChild("HumanoidRootPart")
		return if hrp and hrp:IsA("BasePart") then hrp.Position else model:GetPivot().Position
	end
	return barrage.point
end

-- Começo da Rajada: o chão estoura em volta do Lutador (anel parado, fumaça em roda, pontinhos subindo).
local function barrageOpening(character: Model, root: BasePart, isLocal: boolean)
	local palette = PALETTES.RajadaDeCemPunhos
	local floor = kit.floorBelow(character, root)
	Vfx.ring(CFrame.new(floor + Vector3.new(0, 0.15, 0)), 1, 8, palette.main, 0.42)
	task.delay(0.06, function()
		Vfx.ring(CFrame.new(floor + Vector3.new(0, 0.2, 0)), 0.6, 5.5, palette.accent, 0.34)
	end)
	local ring = kit.shapePart(CFrame.new(floor + Vector3.new(0, 0.5, 0)), Vector3.new(3, 0.5, 3), 1.6)
	local dust = Vfx.emitter(ring, "fumaca", DUST, { scale = 1.2, speed = 1.2, life = 1.2 })
	dust.Shape = Enum.ParticleEmitterShape.Cylinder
	dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	dust.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	dust:Emit(16)
	Vfx.burst(CFrame.new(floor), "pontos", 18, palette.main, { spread = 30, scale = 1.2, speed = 1.4 })
	Vfx.burst(CFrame.new(floor + Vector3.new(0, 1, 0)), "lasca", 8, palette.accent, { scale = 1.1, speed = 1.3 })
	Vfx.flash(root.Position, palette.main, 16, 3, 0.35)
	if isLocal then
		kit.fovKick()
		Vfx.shake(0.6, 0.2)
	end
end

-- Impacto de um punho gigante no alvo: anéis abrindo de frente para o punho, estrela, faíscas e riscos saindo do
-- outro lado, fumaça clara para a frente e escura por trás (contraste), lascas e luz.
local function giantImpact(
	point: Vector3,
	travel: Vector3,
	color: Color3,
	accent: Color3,
	size: number,
	isLocal: boolean
)
	AttackSounds.play("HitPesado", point, rng:NextNumber(0.92, 1.05))
	local across = kit.towards(point, travel)
	Vfx.ring(across, 0.8 * size, 6.5 * size, color, 0.3)
	task.delay(0.05, function()
		Vfx.ring(across, 0.5 * size, 4.6 * size, accent, 0.26)
	end)
	Vfx.burst(CFrame.new(point), "impacto", 1, color, { scale = 1.5 * size })
	Vfx.burst(CFrame.new(point), "brilho", 1, WHITE:Lerp(color, 0.4), { scale = 0.8 * size })
	Vfx.burst(across, "faisca", 16, accent, { spread = 55, scale = 1.3 * size, speed = 1.2 })
	Vfx.burst(across, "risco", 10, color, { spread = 35, scale = 1.1 * size })
	Vfx.burst(across, "fumaca", 8, WHITE:Lerp(color, 0.4), {
		spread = 70,
		scale = 1.3 * size,
		speed = 1.3,
		color2 = SMOKE_GRAY,
	})
	Vfx.burst(kit.towards(point, -travel), "sombra", 6, color:Lerp(BLACK, 0.82), { spread = 90, scale = 1.4 * size })
	Vfx.burst(CFrame.new(point), "lasca", 8, accent, { scale = 1.2 * size, speed = 1.6 })
	Vfx.flash(point, color, 18 * size, 4, 0.25)
	if isLocal then
		Vfx.shake(0.5 * size, 0.18)
	end
end

-- Eco do punho no impacto: a casca pisca na cor de destaque e some. Curto e transparente de propósito: com 0,3 s,
-- crescendo até 1,55× e começando em 0,35, o eco do 6º punho parecia um 7º punho (vídeo de 14/12).
local function giantEcho(frame: CFrame, scale: number, accent: Color3)
	local echo = Vfx.mesh("Anime_PunhoCasca", 0.3, "")
	if not echo then
		return
	end
	Vfx.run(0.18, function(_t: number, alpha: number)
		local s = scale * (1.05 + 0.25 * Vfx.outCubic(alpha))
		Vfx.place(echo, frame, Vector3.new(s, s, s))
		Vfx.paint(echo, accent, 0.55 + 0.45 * alpha)
	end)
end

-- Rastro e fumaça presos ao punho enquanto ele voa (a fumaça fica no ar: as partículas não andam com ele).
local function giantWake(holder: BasePart, scale: number, color: Color3, accent: Color3): () -> ()
	local half = 0.5 * scale
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(-half, 0, 0)
	a0.Parent = holder
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(half, 0, 0)
	a1.Parent = holder
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = GIANT_TRAIL_LIFE
	trail.MinLength = 0.2
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Brightness = 1.4
	trail.Color = ColorSequence.new(WHITE:Lerp(color, 0.6), accent)
	trail.Transparency = kit.seq({ { 0, 0.4 }, { 1, 1 } })
	trail.WidthScale = kit.seq({ { 0, 1 }, { 1, 0.15 } })
	trail.Parent = holder
	local wrist = Instance.new("Attachment")
	wrist.Position = Vector3.new(0, 0, 0.9 * scale) -- atrás do punho, no antebraço (+Z = para trás)
	wrist.Parent = holder
	-- fumaça GRANDE e espalhada: o punho anda ~2,3 studs entre duas partículas; pequenas (1,2 stud) saíam como um colar
	-- de bolinhas enfileiradas (medido no vídeo de 14/12)
	local dark = Vfx.emitter(wrist, "sombra", color:Lerp(BLACK, 0.82), { scale = 1.6, speed = 1.2 })
	dark.Rate = 30
	dark.Enabled = true
	local light =
		Vfx.emitter(wrist, "fumaca", WHITE:Lerp(color, 0.35), { scale = 1.4, speed = 0.9, color2 = SMOKE_GRAY })
	light.Rate = 26 -- com 45 a fumaça escondia o punho seguinte
	light.Enabled = true
	local dots = Vfx.emitter(wrist, "pontos", color, { scale = 1.1, speed = 0.6 })
	dots.Rate = 50
	dots.Enabled = true
	return function()
		trail.Enabled = false
		dark.Enabled = false
		light.Enabled = false
		dots.Enabled = false
	end
end

-- Um punho gigante (`index` de 1 a 6): vem de longe acelerando, para um instante no alvo e sai do outro lado sumindo.
local function giantFist(character: Model, index: number, isLocal: boolean)
	local barrage = barrages[character]
	local fromLocal = GIANT_FROM_DIRS[index]
	if not barrage or not fromLocal then
		return
	end
	local from = barrage.frame:VectorToWorldSpace(fromLocal.Unit)
	local travel = -from
	local color = GIANT_COLORS[index]
	local accent = GIANT_COLORS[index % #GIANT_COLORS + 1]
	local size = GIANT_SIZES[index] or 1
	local scale = GIANT_SCALE * size
	local total = GIANT_IN + GIANT_HOLD + GIANT_OUT
	local layers: { { fx: Vfx.MeshFx, color: Color3 } } = {}
	local tones: { { name: string, color: Color3 } } = {
		-- o Neon clareia muito: com o claro a 22% da cor, o punho saía branco e só as línguas tinham cor
		{ name = "Anime_PunhoClaro", color = WHITE:Lerp(color, 0.55) },
		{ name = "Anime_PunhoMeio", color = color },
		{ name = "Anime_PunhoEscuro", color = color:Lerp(BLACK, 0.5) },
	}
	for _, tone in tones do
		local fx = Vfx.mesh(tone.name, total + 0.1, "")
		if fx then
			table.insert(layers, { fx = fx, color = tone.color })
		end
	end
	if #layers == 0 then
		return -- cache sem as malhas do punho (scripts/classes-vfx-modelos.luau)
	end
	local up = if math.abs(travel.Y) > 0.9 then barrage.frame.LookVector else UP
	local function frameAt(position: Vector3): CFrame
		return CFrame.lookAt(position, position + travel, up)
	end
	local start = barragePoint(barrage) + from * GIANT_FROM
	local holder = kit.shapePart(frameAt(start), Vector3.one, total + GIANT_TRAIL_LIFE + 1)
	local stopWake = giantWake(holder, scale, color, accent)
	local impacted = false
	local stopped = false
	Vfx.run(total, function(t: number)
		local target = barragePoint(barrage)
		local position: Vector3
		local s: number
		local transparency: number
		if t < GIANT_IN then
			local k = Vfx.inQuad(t / GIANT_IN) -- acelera chegando
			position = target + from * GIANT_FROM * (1 - k)
			s = scale * (0.7 + 0.3 * k)
			transparency = 0.45 * (1 - k)
		elseif t < GIANT_IN + GIANT_HOLD then
			local k = (t - GIANT_IN) / GIANT_HOLD
			position = target + travel * 0.8 * k
			s = scale * (1 + 0.06 * k)
			transparency = 0
		else
			local k = Vfx.ramp(t, GIANT_IN + GIANT_HOLD, total)
			position = target + travel * (0.8 + (GIANT_PAST - 0.8) * Vfx.outCubic(k))
			s = scale * (1.06 + 0.15 * k)
			transparency = k ^ 1.5
		end
		local frame = frameAt(position)
		for _, layer in layers do
			Vfx.place(layer.fx, frame, Vector3.new(s, s, s))
			Vfx.paint(layer.fx, layer.color, transparency)
		end
		if holder.Parent then
			holder.CFrame = frame
		end
		if not impacted and t >= GIANT_IN then
			impacted = true
			giantImpact(target, travel, color, accent, size, isLocal)
			giantEcho(frameAt(target), scale, accent)
			if index == #GIANT_FROM_DIRS then
				-- o último (o maior) estoura numa esfera e avisa o golpe final
				Vfx.sphere(target, 0.6, 3.2 * size, color, 0.3, { hold = 0.1 })
				if isLocal then
					kit.screenLines()
					kit.fovKick()
				end
			end
		end
		if not stopped and t >= total - 0.04 then
			stopped = true
			stopWake()
		end
	end)
end

-- Golpe final da Rajada (o soco da Palma no fim): além do golpe pesado no punho, o alvo explode em fumaça e luz.
local function barrageFinale(character: Model, isLocal: boolean)
	local barrage = barrages[character]
	if not barrage then
		return
	end
	local palette = PALETTES.RajadaDeCemPunhos
	local point = barragePoint(barrage)
	AttackSounds.play("Estrondo", point)
	Vfx.sphere(point, 0.8, 4.4, palette.main, 0.42, { hold = 0.15 })
	Vfx.ring(kit.towards(point, barrage.frame.LookVector), 1, 10, palette.main, 0.4)
	task.delay(0.07, function()
		Vfx.ring(kit.towards(point, barrage.frame.LookVector), 0.8, 7, palette.accent, 0.34)
	end)
	local ignore: { Instance } = { kit.folder(), character }
	if barrage.target then
		table.insert(ignore, barrage.target)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(point, Vector3.new(0, -14, 0), params)
	local floor = if hit then hit.Position + Vector3.new(0, 0.5, 0) else point - Vector3.new(0, 2.5, 0)
	local ring = kit.shapePart(CFrame.new(floor), Vector3.new(4, 0.5, 4), 2)
	local dust = Vfx.emitter(ring, "fumaca", DUST, { scale = 1.3, speed = 1.5, life = 1.3 })
	dust.Shape = Enum.ParticleEmitterShape.Cylinder
	dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	dust.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	dust:Emit(14)
	Vfx.burst(CFrame.new(point), "sombra", 8, palette.main:Lerp(BLACK, 0.82), { scale = 1.7, speed = 1.4 })
	Vfx.burst(CFrame.new(point), "fumaca", 7, WHITE:Lerp(palette.main, 0.4), {
		scale = 1.5,
		speed = 1.6,
		color2 = SMOKE_GRAY,
	})
	Vfx.burst(CFrame.new(point), "faisca", 26, palette.accent, { scale = 1.5, speed = 1.4 })
	Vfx.burst(CFrame.new(point), "lasca", 16, palette.main, { scale = 1.4, speed = 2 })
	Vfx.burst(CFrame.new(point), "pontos", 20, palette.accent, { scale = 1.3, speed = 1.6 })
	Vfx.flash(point, palette.main, 24, 5, 0.45)
	if isLocal then
		Vfx.shake(1.4, 0.35)
	end
end

-- Foco Interior, parte 1: riscos e brilhos convergindo para o peito (uma esfera que segue o tronco) e o círculo rúnico
-- abrindo no chão, devagar.
local function chargeFocus(character: Model, palette: Palette)
	local torso = partOf(character, "UpperTorso")
	local root = partOf(character, "HumanoidRootPart")
	if not torso or not root then
		return
	end
	AttackSounds.play("FocoCarga", torso.Position)
	local floor = kit.floorBelow(character, root)
	Vfx.rune(CFrame.new(floor + Vector3.new(0, 0.12, 0)), 4.2, palette.main, 0.8, 0.6, 0.25)
	local duration = 0.42
	local sphere = kit.shapePart(torso.CFrame, Vector3.new(7, 7, 7), duration + 0.4)
	local lines = kit.emitter(sphere, {
		texture = kit.images.Risco,
		orientation = Enum.ParticleOrientation.VelocityParallel,
		size = kit.seq({ { 0, 0.45 }, { 1, 0.2 } }),
		squash = NumberSequence.new(2.2),
		transparency = kit.seq({ { 0, 0.6 }, { 0.3, 0.15 }, { 1, 0.5 } }),
		life = NumberRange.new(0.22),
		speed = NumberRange.new(14),
		color = ColorSequence.new(WHITE, palette.main),
		rotation = NumberRange.new(0),
		light = 0.8,
	})
	local sparks = kit.emitter(sphere, {
		texture = kit.images.Faisca,
		size = kit.seq({ { 0, 0.7 }, { 1, 0.2 } }),
		transparency = kit.seq({ { 0, 0.4 }, { 0.3, 0.1 }, { 1, 0.6 } }),
		life = NumberRange.new(0.25),
		speed = NumberRange.new(12),
		color = ColorSequence.new(WHITE, palette.accent),
		light = 0.8,
	})
	for _, e in { lines, sparks } do
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	end
	lines.Rate = 80
	sparks.Rate = 28
	lines.Enabled = true
	sparks.Enabled = true
	kit.animate(duration, function(alpha: number)
		if sphere.Parent and torso.Parent then
			sphere.CFrame = torso.CFrame
		end
		if alpha >= 1 then
			lines.Enabled = false
			sparks.Enabled = false
		end
	end)
end

-- ===== Marcadores =====

-- Chute Giratório: duas luas de corte na altura da cintura (a volta inteira), a onda parada no chão com o tamanho da
-- área do golpe, riscos saindo em roda, poeira e uma silhueta que fica para trás.
local function onSpin(character: Model, root: BasePart, track: AnimationTrack, palette: Palette, isLocal: boolean)
	local waist = root.Position - Vector3.new(0, 0.4, 0)
	AttackSounds.play("HitPesado", waist, 1.18)
	local base = CFrame.new(waist) * root.CFrame.Rotation
	-- o giro é para a esquerda: a perna passa pela frente da direita para a esquerda (mirror)
	Vfx.slash(base, 4.6, palette.main, palette.accent, { life = 0.34, sweep = math.rad(110), mirror = true })
	Vfx.slash(base * CFrame.Angles(0, math.pi, 0), 4.3, palette.accent, palette.main, {
		life = 0.3,
		sweep = math.rad(110),
		mirror = true,
	})
	groundHit(character, root, palette, SPIN_RADIUS, 8)
	local ring = kit.shapePart(CFrame.new(waist), Vector3.new(3, 0.5, 3), 0.6)
	local e = Vfx.emitter(ring, "risco", palette.accent, { scale = 0.6 })
	e.Shape = Enum.ParticleEmitterShape.Cylinder
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e:Emit(16)
	Vfx.afterimage(character, palette.main, 0.22, 0.55)
	Vfx.flash(waist, palette.main, 14, 3, 0.3)
	if isLocal then
		kit.fovKick()
		kit.hitstop(track)
		Vfx.shake(0.8, 0.22)
	end
end

-- Foco Interior, parte 2: a energia explode do peito (esfera, raios curtos em volta, onda parada no chão). A aura azul
-- que fica vem do ClassFxController (Attribute DamageBonusUntil).
local function onFocusBurst(character: Model, root: BasePart, palette: Palette, isLocal: boolean)
	local torso = partOf(character, "UpperTorso")
	local chest = if torso then torso.Position else root.Position + Vector3.new(0, 1, 0)
	AttackSounds.play("FocoBurst", chest)
	Vfx.sphere(chest, 0.6, 3.4, palette.main, 0.42, { hold = 0.25 })
	Vfx.burst(CFrame.new(chest), "impacto", 1, palette.main, { scale = 1.3 })
	Vfx.burst(CFrame.new(chest), "eletrico", 6, palette.accent, { scale = 1.2 })
	for k = 1, 4 do
		local angle = (k / 4 + rng:NextNumber(-0.08, 0.08)) * math.pi * 2
		local tip = chest + Vector3.new(math.cos(angle) * 3.5, rng:NextNumber(1.5, 3.5), math.sin(angle) * 3.5)
		task.delay(k * 0.03, function()
			Vfx.lightning(chest, tip, palette.main, 0.12, 0.26)
		end)
	end
	groundHit(character, root, palette, 9, 6)
	Vfx.flash(chest, palette.main, 16, 4, 0.45)
	if isLocal then
		kit.fovKick()
		Vfx.shake(0.8, 0.25)
	end
end

local function onImpact(character: Model, track: AnimationTrack, move: string, value: string, isLocal: boolean)
	local root = partOf(character, "HumanoidRootPart")
	if not root then
		return
	end
	local palette = PALETTES[move] or FALLBACK
	if value == "giro" then
		onSpin(character, root, track, palette, isLocal)
		return
	end
	if value == "foco" then
		onFocusBurst(character, root, palette, isLocal)
		return
	end

	local sideText, strengthText = string.match(value, "^(%a):(%a+)$")
	local strength = if strengthText then STRENGTHS[strengthText] else nil
	if not sideText or not strength or not strengthText then
		return
	end
	local side: string = sideText
	local rajadaFinal = move == "RajadaDeCemPunhos" and strengthText == "pesado"
	if rajadaFinal then
		strength = RAJADA_FINAL
		barrageFinale(character, isLocal)
	end
	local hand = partOf(character, if side == "D" then "RightHand" else "LeftHand")
	local forearm = partOf(character, if side == "D" then "RightLowerArm" else "LeftLowerArm")
	if not hand or not forearm then
		return
	end
	-- direção do soco = o antebraço (cotovelo -> punho): reto à frente nos diretos, para cima no gancho
	local direction = hand.Position - forearm.Position
	direction = if direction.Magnitude > 1e-3 then direction.Unit else root.CFrame.LookVector
	local fist = hand.Position + direction * 0.5
	if strengthText == "rajada" then
		local step = (rajadaStep[character] or 0) + 1
		rajadaStep[character] = step
		palette = {
			main = RAJADA_CYCLE[(step - 1) % #RAJADA_CYCLE + 1],
			accent = RAJADA_CYCLE[step % #RAJADA_CYCLE + 1],
		}
	end

	local sound = IMPACT_SOUNDS[strengthText]
	if sound then
		AttackSounds.play(sound.name, fist, rng:NextNumber(sound.low, sound.high))
	end
	punchWaves(fist, direction, palette, strength)
	impactCore(fist, direction, palette, strength)
	if strength.ghosts > 0 then
		ghostFists(character, side, direction, palette.main, strength.ghosts)
	end

	if strengthText == "pesado" then
		-- Palma (e o fim da Rajada): o sino de choque abre PARA A FRENTE (+Z do CFrame = a direção do golpe)
		Vfx.boom(CFrame.lookAt(fist, fist - direction), 3.4, palette.main, 0.36)
		local floor = groundHit(character, root, palette, strength.ground, 6)
		local flat = Vector3.new(direction.X, 0, direction.Z)
		Vfx.crater(floor + (if flat.Magnitude > 1e-3 then flat.Unit else root.CFrame.LookVector) * 2.2, 1.4, 5, 1.1)
		Vfx.flash(fist, palette.main, 16, 4, 0.35)
		if isLocal then
			feel(track, 1.4, palette.main)
		end
	elseif strengthText == "final" then
		-- gancho: a lua sobe pela frente do corpo (plano vertical, de baixo para cima)
		local frame = CFrame.new(root.Position + Vector3.new(0, 0.9, 0))
			* root.CFrame.Rotation
			* CFrame.Angles(0, 0, math.rad(90))
		Vfx.slash(frame, 4.4, palette.main, palette.accent, { life = 0.36, thick = 1.3 })
		groundHit(character, root, palette, strength.ground, 5)
		Vfx.flash(fist, palette.main, 14, 3.5, 0.3)
		if isLocal then
			feel(track, 1.1, nil)
		end
	end
end

local function onCharge(character: Model, move: string, value: string)
	local palette = PALETTES[move] or FALLBACK
	if value == "foco" then
		chargeFocus(character, palette)
	elseif value == "D" or value == "E" then
		chargeFist(character, value, palette, move ~= "RajadaDeCemPunhos")
	end
end

-- ===== Rastros =====

type TrailSet = { [string]: Trail }

local function makeTrail(part: BasePart, isLeg: boolean): Trail
	local a0 = Instance.new("Attachment")
	local a1 = Instance.new("Attachment")
	a0.Name = "RastroA"
	a1.Name = "RastroB"
	if isLeg then
		-- canela inteira: o giro desenha uma lua crescente
		a0.Position = Vector3.new(0, -part.Size.Y * 0.5, 0)
		a1.Position = Vector3.new(0, part.Size.Y * 0.15, 0)
	else
		a0.Position = Vector3.new(-TRAIL_HALF_WIDTH, 0, 0)
		a1.Position = Vector3.new(TRAIL_HALF_WIDTH, 0, 0)
	end
	a0.Parent = part
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Name = "RastroDeGolpe"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = TRAIL_LIFE
	-- parado no quadro de impacto o punho quase não anda: com MinLength curto, o último pedaço virava um quadrado
	trail.MinLength = 0.3
	trail.FaceCamera = not isLeg
	trail.LightEmission = 0.8
	trail.LightInfluence = 0
	trail.Brightness = 1.6
	trail.Transparency = kit.seq({ { 0, 0.3 }, { 1, 1 } })
	trail.WidthScale = kit.seq({ { 0, 1 }, { 1, 0.1 } })
	trail.Enabled = false
	trail.Parent = part
	return trail
end

local trailCache: { [Model]: TrailSet } = setmetatable({}, { __mode = "k" }) :: any

local function trailsOf(character: Model, limbs: { string }): { Trail }
	local set = trailCache[character]
	if not set then
		set = {}
		trailCache[character] = set
	end
	local result: { Trail } = {}
	for _, limb in limbs do
		local trail = set[limb]
		if not trail or not trail.Parent then
			local part = partOf(character, limb)
			if part then
				local made = makeTrail(part, limb == "RightLowerLeg")
				set[limb] = made
				trail = made
			end
		end
		if trail then
			table.insert(result, trail)
		end
	end
	return result
end

-- ===== Ligação com as animações =====

local function onTrackPlayed(character: Model, track: AnimationTrack, isLocal: boolean)
	local animation = track.Animation
	local move = if animation then AttackAnimationController.moveFromAnimationId(animation.AnimationId) else nil
	if not move or not PALETTES[move] then
		return -- não é golpe do Lutador (as outras classes: ClassFxController)
	end
	if not wired[track] then
		wired[track] = true
		track:GetMarkerReachedSignal("Impacto"):Connect(function(value: string)
			onImpact(character, track, move, value, isLocal)
		end)
		track:GetMarkerReachedSignal("Carga"):Connect(function(value: string)
			onCharge(character, move, value)
		end)
		track:GetMarkerReachedSignal("Gigante"):Connect(function(value: string)
			local index = tonumber(value)
			if index then
				giantFist(character, index, isLocal)
			end
		end)
	end
	if move == "RajadaDeCemPunhos" then
		rajadaStep[character] = 0
		local root = partOf(character, "HumanoidRootPart")
		if root then
			barrages[character] = barrageOf(character, root)
			barrageOpening(character, root, isLocal)
		end
	end
	local swing = SWING_SOUNDS[move]
	local body = partOf(character, "HumanoidRootPart")
	if swing and body then
		AttackSounds.play(swing, body.Position, rng:NextNumber(0.94, 1.08))
	end
	local limbs = TRAILS[move]
	if not limbs then
		return
	end
	-- o rastro vai da cor dominante (perto do punho) para a de destaque (na ponta)
	local palette = PALETTES[move] or FALLBACK
	local color = ColorSequence.new(palette.main:Lerp(WHITE, 0.25), palette.accent)
	local trails = trailsOf(character, limbs)
	for _, trail in trails do
		trail.Color = color
		trail.Enabled = true
	end
	local length = if track.Length > 0 then track.Length else 0.6
	local function stop()
		for _, trail in trails do
			trail.Enabled = false
		end
	end
	track.Stopped:Once(stop)
	task.delay(length + 0.05, function()
		if not track.IsPlaying then
			stop()
		end
	end)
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
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		watchCharacter(player, character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	end
end

function FighterFxController.init() end

function FighterFxController.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return FighterFxController
