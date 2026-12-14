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
local DUST = Color3.fromRGB(214, 196, 168)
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
		sparks = 1,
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

local SPIN_RADIUS = 7 -- Balance/Abilities SpinKick.range: a onda no chão mostra a área do golpe
local GHOST_LIFE = 0.16
local TRAIL_LIFE = 0.14
local TRAIL_HALF_WIDTH = 0.28 -- studs: um risco fino atrás do punho

local localPlayer = Players.LocalPlayer
local rng = Random.new()
local wired: { [AnimationTrack]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local rajadaStep: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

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

-- Energia juntando no punho (Palma e o golpe grande da Rajada): brilho preso na mão e faíscas elétricas estalando.
local function chargeFist(character: Model, side: string, palette: Palette)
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
	local crackle = Vfx.emitter(attachment, "eletrico", palette.accent, { scale = 0.7 })
	crackle.LockedToPart = true
	crackle.Rate = 40
	crackle.Enabled = true
	crackle:Emit(2)
	task.delay(0.14, function()
		crackle.Enabled = false
	end)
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
		chargeFist(character, value, palette)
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
	end
	if move == "RajadaDeCemPunhos" then
		rajadaStep[character] = 0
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
