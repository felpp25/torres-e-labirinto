--!strict
-- Efeitos dos golpes do Lutador (só visual; pedido do designer em 12/12: "ondas de soco saindo, bem chamativo").
-- As animações (scripts/animacoes-lutador.py) levam marcadores: "Impacto" com o valor "<lado>:<força>" (lado E/D;
-- força leve, pesado, final ou rajada) ou "giro"/"foco", e "Carga" ("D" ou "foco"). Este controller escuta o Animator
-- de cada personagem de jogador: a animação replica para os outros clientes e os marcadores disparam em cada um, então
-- todo mundo vê o efeito na hora do golpe, sem Remote.
-- Texturas próprias, brancas (o jogo tinge): scripts/golpes-texturas.py. Cores (pedido do designer em 12/12: "mais
-- variação de cores, tipo amarelo, azul, branco, rosa"): cada golpe tem uma cor dominante e uma de destaque (ART BIBLE
-- 3.3: uma cor dominante por elemento); a Rajada, que é a ultimate, passa por todas, soco a soco.
-- Só para o próprio jogador, nos golpes pesados: linhas de foco na borda da tela, FOV que pula e uma pausa curta da
-- animação (hitstop).
-- ART BIBLE: efeitos curtos (até ~0,6 s), poucos de cada vez e sem brilho forte (Brightness 1, LightEmission < 1).
-- Sons (client/AttackSounds) nos mesmos marcadores: corte do ar no começo do golpe, "pá" ou estrondo no impacto e
-- energia subindo na carga. Cada soco varia um pouco a altura, para a repetição não cansar.

local ContentProvider: ContentProvider = game:GetService("ContentProvider")
local Debris: Debris = game:GetService("Debris")
local Players: Players = game:GetService("Players")
local RunService: RunService = game:GetService("RunService")
local TweenService: TweenService = game:GetService("TweenService")

local AttackAnimationController = require(script.Parent.AttackAnimationController)
local AttackSounds = require(script.Parent.Parent:WaitForChild("AttackSounds"))

local IMAGES = {
	Anel = "rbxassetid://110868517331362",
	Estrela = "rbxassetid://115273029921122",
	Risco = "rbxassetid://137097279563725",
	Poeira = "rbxassetid://91825958542310",
	Faisca = "rbxassetid://78116954488814",
	Linhas = "rbxassetid://126774661782789",
}

-- Azul arcano, dourado e lilás da paleta da ART BIBLE (3.2); o rosa é mais vivo que o rosa pastel da interface (o
-- pastel some nas partículas) e o amarelo um pouco mais claro que o dourado (com o brilho, o dourado puxa para laranja).
local COLORS = {
	Azul = Color3.fromHex("42A9F5"),
	Rosa = Color3.fromHex("FF6FAE"),
	Amarelo = Color3.fromHex("FFD54A"),
	Branco = Color3.fromHex("FFFFFF"),
	Lilas = Color3.fromHex("B79AFF"),
}

-- main = anéis, estrela, onda no chão e punhos fantasmas; accent = o 2º anel de cada soco, riscos, brilhos e carga.
export type Palette = { main: Color3, accent: Color3 }
local PALETTES: { [string]: Palette } = {
	Combo1 = { main = COLORS.Azul, accent = COLORS.Branco }, -- jab
	Combo2 = { main = COLORS.Rosa, accent = COLORS.Branco }, -- direto
	Combo3 = { main = COLORS.Amarelo, accent = COLORS.Rosa }, -- gancho final
	PalmaDeFerro = { main = COLORS.Amarelo, accent = COLORS.Branco },
	ChuteGiratorio = { main = COLORS.Azul, accent = COLORS.Rosa },
	FocoInterior = { main = COLORS.Branco, accent = COLORS.Amarelo },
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

local DUST_COLOR = Color3.fromRGB(214, 196, 168)
local WHITE = Color3.new(1, 1, 1)
local VISUAL_NAME = "EquipamentoVisual" -- peça no corpo (GearVisualService)

-- Membros com rastro durante cada golpe (o resto do corpo não deixa rastro).
local TRAILS: { [string]: { string } } = {
	Combo1 = { "LeftHand" },
	Combo2 = { "RightHand" },
	Combo3 = { "LeftHand" },
	PalmaDeFerro = { "RightHand" },
	ChuteGiratorio = { "RightLowerLeg" },
	RajadaDeCemPunhos = { "LeftHand", "RightHand" },
}

-- Força do golpe -> tamanho das ondas e quantidades (studs, segundos, partículas).
type Strength = {
	rings: number,
	ringSize: number,
	ringSpeed: number,
	ringLife: number,
	star: number,
	streaks: number,
	ghosts: number,
	ground: boolean,
	heavy: boolean, -- linhas na tela, FOV e hitstop (só o próprio jogador)
}
local STRENGTHS: { [string]: Strength } = {
	leve = {
		rings = 3,
		ringSize = 4.2,
		ringSpeed = 7,
		ringLife = 0.22,
		star = 2.3,
		streaks = 8,
		ghosts = 0,
		ground = false,
		heavy = false,
	},
	rajada = {
		rings = 2,
		ringSize = 3.6,
		ringSpeed = 8,
		ringLife = 0.18,
		star = 2,
		streaks = 4,
		ghosts = 2,
		ground = false,
		heavy = false,
	},
	pesado = {
		rings = 4,
		ringSize = 7.5,
		ringSpeed = 9,
		ringLife = 0.32,
		star = 5.5,
		streaks = 16,
		ghosts = 0,
		ground = true,
		heavy = true,
	},
	final = {
		rings = 4,
		ringSize = 7,
		ringSpeed = 9,
		ringLife = 0.32,
		star = 5,
		streaks = 14,
		ghosts = 0,
		ground = true,
		heavy = true,
	},
}

local GHOST_LIFE = 0.16
local TRAIL_LIFE = 0.14
local TRAIL_HALF_WIDTH = 0.28 -- studs: um risco fino atrás do punho
local SPIN_RADIUS = 7 -- Balance/Abilities SpinKick.range: a onda do giro mostra a área do golpe
local FOV_KICK = 7
local HITSTOP = 0.07

local localPlayer = Players.LocalPlayer

local AttackFxController = {}

local folder: Folder
local anchor: Part -- peça invisível na origem: os Attachments dos efeitos ficam nela
local rng = Random.new()
local wired: { [AnimationTrack]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- ===== Utilitários =====

local function seq(points: { { number } }): NumberSequence
	local keypoints = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
end

local function fade(color: Color3): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, WHITE),
		ColorSequenceKeypoint.new(0.3, color),
		ColorSequenceKeypoint.new(1, color),
	})
end

-- CFrame com o +Y apontando para `direction` (o ParticleEmitter solta para o +Y do Attachment).
local function towards(position: Vector3, direction: Vector3): CFrame
	local up = if direction.Magnitude > 1e-4 then direction.Unit else Vector3.yAxis
	local reference = if math.abs(up.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	local right = up:Cross(reference).Unit
	return CFrame.fromMatrix(position, right, up)
end

local function attachmentAt(cframe: CFrame, life: number): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Parent = anchor -- o Parent antes: sem ele, o WorldCFrame vira posição local
	attachment.WorldCFrame = cframe
	Debris:AddItem(attachment, life)
	return attachment
end

-- Peça invisível do tamanho da forma de emissão (cilindro e esfera precisam de uma peça, não de Attachment).
local function shapePart(cframe: CFrame, size: Vector3, life: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cframe
	part.Parent = folder
	Debris:AddItem(part, life)
	return part
end

export type EmitterSpec = {
	texture: string,
	size: NumberSequence,
	transparency: NumberSequence,
	life: NumberRange,
	speed: NumberRange,
	color: ColorSequence,
	orientation: Enum.ParticleOrientation?,
	spread: Vector2?,
	drag: number?,
	squash: NumberSequence?,
	rotation: NumberRange?,
	spin: NumberRange?,
	light: number?,
	lightInfluence: number?,
	acceleration: Vector3?,
	zOffset: number?,
	locked: boolean?,
}

local function emitter(parent: Instance, spec: EmitterSpec): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	e.Texture = spec.texture
	e.Size = spec.size
	e.Transparency = spec.transparency
	e.Lifetime = spec.life
	e.Speed = spec.speed
	e.Color = spec.color
	e.Orientation = spec.orientation or Enum.ParticleOrientation.FacingCamera
	e.SpreadAngle = spec.spread or Vector2.zero
	e.Drag = spec.drag or 0
	e.Squash = spec.squash or NumberSequence.new(0)
	e.Rotation = spec.rotation or NumberRange.new(0, 360)
	e.RotSpeed = spec.spin or NumberRange.new(0)
	e.LightEmission = spec.light or 0.5
	e.LightInfluence = spec.lightInfluence or 0
	e.Acceleration = spec.acceleration or Vector3.zero
	e.ZOffset = spec.zOffset or 0
	e.LockedToPart = spec.locked == true
	e.Parent = parent
	return e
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

local function partOf(character: Model, name: string): BasePart?
	local part = character:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

-- Ponto do chão embaixo do personagem (raio para baixo; sem chão, a altura do quadril).
local function floorBelow(character: Model, root: BasePart): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -12, 0), params)
	if hit then
		return hit.Position + Vector3.new(0, 0.15, 0)
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 2
	return root.Position - Vector3.new(0, hip + root.Size.Y / 2, 0)
end

-- Animações curtas por quadro (fantasmas do punho, peças que seguem o corpo).
type Animated = { startedAt: number, duration: number, step: (alpha: number) -> () }
local animated: { Animated } = {}

local function animate(duration: number, step: (alpha: number) -> ())
	table.insert(animated, { startedAt = os.clock(), duration = duration, step = step })
	step(0)
end

local function onFrame()
	local t = os.clock()
	for i = #animated, 1, -1 do
		local item = animated[i]
		local alpha = math.clamp((t - item.startedAt) / item.duration, 0, 1)
		item.step(alpha)
		if alpha >= 1 then
			table.remove(animated, i)
		end
	end
end

-- ===== Peças do efeito =====

-- Ondas de choque saindo do punho: anéis que nascem pequenos, crescem e andam para a frente, um atrás do outro.
-- `colors` alterna de anel em anel. Um emissor por anel: mudar a cor de um emissor muda também as partículas que já
-- saíram dele.
local function rings(cframe: CFrame, colors: { Color3 }, count: number, size: number, speed: number, life: number)
	local attachment = attachmentAt(cframe, life + count * 0.05 + 0.1)
	for i = 1, count do
		local e = emitter(attachment, {
			texture = IMAGES.Anel,
			orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			size = seq({ { 0, size * 0.1 }, { 0.25, size * 0.6 }, { 1, size } }),
			transparency = seq({ { 0, 0.05 }, { 0.55, 0.3 }, { 1, 1 } }),
			life = NumberRange.new(life),
			speed = NumberRange.new(speed * (1 + (i - 1) * 0.4)),
			color = fade(colors[(i - 1) % #colors + 1]),
			drag = 5,
			light = 0.55,
			zOffset = 0.5,
		})
		task.delay((i - 1) * 0.045, function()
			if e.Parent then
				e:Emit(1)
			end
		end)
	end
end

-- Estrela de impacto (anime): uma branca por cima de uma colorida.
local function star(position: Vector3, color: Color3, size: number)
	local attachment = attachmentAt(CFrame.new(position), 0.3)
	local colored = emitter(attachment, {
		texture = IMAGES.Estrela,
		size = seq({ { 0, size * 0.45 }, { 0.3, size }, { 1, size * 1.1 } }),
		transparency = seq({ { 0, 0 }, { 0.6, 0.15 }, { 1, 1 } }),
		life = NumberRange.new(0.13),
		speed = NumberRange.new(0),
		color = ColorSequence.new(color),
		light = 0.6,
		zOffset = 1,
	})
	local core = emitter(attachment, {
		texture = IMAGES.Estrela,
		size = seq({ { 0, size * 0.25 }, { 0.3, size * 0.55 }, { 1, size * 0.5 } }),
		transparency = seq({ { 0, 0 }, { 0.5, 0.1 }, { 1, 1 } }),
		life = NumberRange.new(0.09),
		speed = NumberRange.new(0),
		color = ColorSequence.new(WHITE),
		light = 0.8,
		zOffset = 1.5,
	})
	colored:Emit(1)
	core:Emit(1)
end

-- Riscos de velocidade saindo para a frente num cone.
local function streaks(cframe: CFrame, color: Color3, count: number, spread: number)
	local attachment = attachmentAt(cframe, 0.35)
	local e = emitter(attachment, {
		texture = IMAGES.Risco,
		orientation = Enum.ParticleOrientation.VelocityParallel,
		size = seq({ { 0, 0.5 }, { 1, 0.15 } }),
		squash = seq({ { 0, 2.4 }, { 1, 2.8 } }),
		transparency = seq({ { 0, 0.1 }, { 0.7, 0.3 }, { 1, 1 } }),
		life = NumberRange.new(0.12, 0.2),
		speed = NumberRange.new(28, 50),
		color = fade(color),
		spread = Vector2.new(spread, spread),
		drag = 4,
		rotation = NumberRange.new(0),
		light = 0.6,
	})
	e:Emit(count)
end

-- Onda no chão (anel deitado que cresce) e poeira correndo para os lados.
local function groundWave(position: Vector3, palette: Palette, size: number, dust: number)
	local flat = attachmentAt(towards(position, Vector3.yAxis), 0.7)
	local function wave(color: Color3, scale: number): ParticleEmitter
		return emitter(flat, {
			texture = IMAGES.Anel,
			orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			size = seq({ { 0, size * 0.15 * scale }, { 0.3, size * 0.7 * scale }, { 1, size * scale } }),
			transparency = seq({ { 0, 0.1 }, { 0.5, 0.35 }, { 1, 1 } }),
			life = NumberRange.new(0.38),
			speed = NumberRange.new(0.4),
			color = fade(color),
			rotation = NumberRange.new(0, 360),
			light = 0.45,
		})
	end
	wave(palette.main, 1):Emit(1)
	local inner = wave(palette.accent, 0.65)
	task.delay(0.07, function()
		if inner.Parent then
			inner:Emit(1)
		end
	end)
	if dust > 0 then
		local ring = shapePart(CFrame.new(position + Vector3.new(0, 0.4, 0)), Vector3.new(2.5, 0.3, 2.5), 0.8)
		local e = emitter(ring, {
			texture = IMAGES.Poeira,
			size = seq({ { 0, 0.7 }, { 1, 2.2 } }),
			transparency = seq({ { 0, 0.15 }, { 0.6, 0.45 }, { 1, 1 } }),
			life = NumberRange.new(0.35, 0.55),
			speed = NumberRange.new(12, 20),
			color = ColorSequence.new(DUST_COLOR),
			drag = 6,
			spin = NumberRange.new(-90, 90),
			light = 0,
			lightInfluence = 0.5,
		})
		e.Shape = Enum.ParticleEmitterShape.Cylinder
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		e:Emit(dust)
	end
end

-- Punhos fantasmas da Rajada: cópias da luva (ou da mão) que disparam para a frente e somem.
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
	local frame = towards(Vector3.zero, direction)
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
		local angle = rng:NextNumber(0, math.pi * 2)
		local radius = rng:NextNumber(0.4, 1.2)
		local lateral = frame.RightVector * math.cos(angle) * radius + frame.LookVector * math.sin(angle) * radius
		local start = pivot + lateral + direction * rng:NextNumber(0.2, 0.9)
		local travel = direction * rng:NextNumber(1.6, 2.6)
		clone.Parent = folder
		local function place(cframe: CFrame)
			if clone:IsA("Model") then
				clone:PivotTo(cframe)
			elseif clone:IsA("BasePart") then
				clone.CFrame = cframe
			end
		end
		animate(GHOST_LIFE, function(alpha: number)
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

-- Energia juntando no punho (Palma e o golpe grande da Rajada): brilhos que encolhem presos na mão.
local function chargeFist(character: Model, side: string, color: Color3)
	local hand = partOf(character, if side == "D" then "RightHand" else "LeftHand")
	if not hand then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = hand
	Debris:AddItem(attachment, 0.4)
	local sparks = emitter(attachment, {
		texture = IMAGES.Faisca,
		size = seq({ { 0, 1.3 }, { 1, 0 } }),
		transparency = seq({ { 0, 0.1 }, { 1, 0.4 } }),
		life = NumberRange.new(0.14),
		speed = NumberRange.new(0),
		color = fade(color),
		spin = NumberRange.new(-200, 200),
		light = 0.6,
		locked = true,
		zOffset = 1,
	})
	sparks.Rate = 60
	sparks.Enabled = true
	sparks:Emit(2)
	task.delay(0.13, function()
		sparks.Enabled = false
	end)
end

-- Foco Interior, parte 1: riscos e brilhos convergindo para o peito (uma esfera que segue o tronco).
local function chargeFocus(character: Model, palette: Palette)
	local torso = partOf(character, "UpperTorso")
	if not torso then
		return
	end
	local duration = 0.42
	local sphere = shapePart(torso.CFrame, Vector3.new(7, 7, 7), duration + 0.4)
	local lines = emitter(sphere, {
		texture = IMAGES.Risco,
		orientation = Enum.ParticleOrientation.VelocityParallel,
		size = seq({ { 0, 0.45 }, { 1, 0.2 } }),
		squash = NumberSequence.new(2.2),
		transparency = seq({ { 0, 0.6 }, { 0.3, 0.15 }, { 1, 0.5 } }),
		life = NumberRange.new(0.22),
		speed = NumberRange.new(14),
		color = fade(palette.main),
		rotation = NumberRange.new(0),
		light = 0.55,
	})
	local sparks = emitter(sphere, {
		texture = IMAGES.Faisca,
		size = seq({ { 0, 0.7 }, { 1, 0.2 } }),
		transparency = seq({ { 0, 0.4 }, { 0.3, 0.1 }, { 1, 0.6 } }),
		life = NumberRange.new(0.25),
		speed = NumberRange.new(12),
		color = fade(palette.accent),
		light = 0.6,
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
	animate(duration, function(alpha: number)
		if sphere.Parent and torso.Parent then
			sphere.CFrame = torso.CFrame
		end
		if alpha >= 1 then
			lines.Enabled = false
			sparks.Enabled = false
		end
	end)
end

-- ===== Efeitos só do próprio jogador =====

local linesImage: ImageLabel? = nil
local baseFov: number? = nil
local fovToken = 0

local function screenLines()
	local image = linesImage
	if not image then
		local gui = Instance.new("ScreenGui")
		gui.Name = "EfeitoDeGolpe"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = -1 -- por baixo da interface
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		local label = Instance.new("ImageLabel")
		label.Name = "Linhas"
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(1.25, 1.25)
		label.BackgroundTransparency = 1
		label.Image = IMAGES.Linhas
		label.ImageTransparency = 1
		label.Parent = gui
		gui.Parent = localPlayer:WaitForChild("PlayerGui")
		linesImage = label
		image = label
	end
	if not image then
		return
	end
	image.Rotation = rng:NextNumber(0, 360)
	image.Size = UDim2.fromScale(1.15, 1.15)
	image.ImageTransparency = 0.25
	local info = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(image, info, { ImageTransparency = 1, Size = UDim2.fromScale(1.35, 1.35) }):Play()
end

local function fovKick()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	fovToken += 1
	local token = fovToken
	local base = baseFov or camera.FieldOfView
	baseFov = base
	local out =
		TweenService:Create(camera, TweenInfo.new(0.05, Enum.EasingStyle.Quad), { FieldOfView = base + FOV_KICK })
	out:Play()
	out.Completed:Once(function()
		if token ~= fovToken then
			return
		end
		local back = TweenService:Create(
			camera,
			TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ FieldOfView = base }
		)
		back:Play()
		back.Completed:Once(function()
			if token == fovToken then
				baseFov = nil
			end
		end)
	end)
end

local function hitstop(track: AnimationTrack)
	track:AdjustSpeed(0.06)
	task.delay(HITSTOP, function()
		if track.IsPlaying then
			track:AdjustSpeed(1)
		end
	end)
end

-- ===== Marcadores =====

local rajadaStep: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function onImpact(character: Model, track: AnimationTrack, move: string, value: string, isLocal: boolean)
	local root = partOf(character, "HumanoidRootPart")
	if not root then
		return
	end
	local palette = PALETTES[move] or FALLBACK

	if value == "giro" then
		local waist = root.Position - Vector3.new(0, 0.6, 0)
		AttackSounds.play("HitPesado", waist, 1.18)
		rings(towards(waist, Vector3.yAxis), { palette.main, palette.accent }, 2, SPIN_RADIUS * 2, 0.6, 0.3)
		groundWave(floorBelow(character, root), palette, SPIN_RADIUS * 2.2, 16)
		local burst = shapePart(CFrame.new(waist), Vector3.new(3, 0.5, 3), 0.5)
		local e = emitter(burst, {
			texture = IMAGES.Risco,
			orientation = Enum.ParticleOrientation.VelocityParallel,
			size = seq({ { 0, 0.5 }, { 1, 0.15 } }),
			squash = seq({ { 0, 2.4 }, { 1, 2.8 } }),
			transparency = seq({ { 0, 0.1 }, { 0.7, 0.3 }, { 1, 1 } }),
			life = NumberRange.new(0.14, 0.22),
			speed = NumberRange.new(30, 45),
			color = fade(palette.accent),
			drag = 4,
			rotation = NumberRange.new(0),
			light = 0.6,
		})
		e.Shape = Enum.ParticleEmitterShape.Cylinder
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		e:Emit(18)
		return
	end

	if value == "foco" then
		local torso = partOf(character, "UpperTorso")
		local chest = if torso then torso.Position else root.Position + Vector3.new(0, 1, 0)
		AttackSounds.play("FocoBurst", chest)
		star(chest, palette.accent, 6)
		local waist = root.Position - Vector3.new(0, 0.4, 0)
		rings(towards(waist, Vector3.yAxis), { palette.main, palette.accent }, 2, 12, 0.6, 0.34)
		groundWave(floorBelow(character, root), palette, 16, 12)
		local rise = attachmentAt(towards(chest, Vector3.yAxis), 1)
		-- brilhos subindo em duas cores (um emissor por cor)
		for _, color in { palette.main, palette.accent } do
			local sparks = emitter(rise, {
				texture = IMAGES.Faisca,
				size = seq({ { 0, 0.8 }, { 1, 0 } }),
				transparency = seq({ { 0, 0.05 }, { 1, 0.5 } }),
				life = NumberRange.new(0.5, 0.8),
				speed = NumberRange.new(8, 14),
				color = fade(color),
				spread = Vector2.new(40, 40),
				drag = 2,
				spin = NumberRange.new(-180, 180),
				light = 0.6,
			})
			sparks:Emit(8)
		end
		if isLocal then
			fovKick()
		end
		return
	end

	local sideText, strengthText = string.match(value, "^(%a):(%a+)$")
	local strength = if strengthText then STRENGTHS[strengthText] else nil
	if not sideText or not strength then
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
	if direction.Magnitude < 1e-3 then
		direction = root.CFrame.LookVector
	end
	direction = direction.Unit
	local fist = hand.Position + direction * 0.5
	if strengthText == "rajada" then
		local step = (rajadaStep[character] or 0) + 1
		rajadaStep[character] = step
		palette = {
			main = RAJADA_CYCLE[(step - 1) % #RAJADA_CYCLE + 1],
			accent = RAJADA_CYCLE[step % #RAJADA_CYCLE + 1],
		}
	end

	local sound = if strengthText then IMPACT_SOUNDS[strengthText] else nil
	if sound then
		AttackSounds.play(sound.name, fist, rng:NextNumber(sound.low, sound.high))
	end

	local ringColors = { palette.main, palette.accent }
	rings(
		towards(fist, direction),
		ringColors,
		strength.rings,
		strength.ringSize,
		strength.ringSpeed,
		strength.ringLife
	)
	star(fist + direction * 0.4, palette.main, strength.star)
	streaks(towards(fist, direction), palette.accent, strength.streaks, if strength.heavy then 18 else 24)
	if strength.ghosts > 0 then
		ghostFists(character, side, direction, palette.main, strength.ghosts)
	end
	if strength.ground then
		groundWave(floorBelow(character, root), palette, strength.ringSize * 1.3, 14)
	end
	if strength.heavy and isLocal then
		screenLines()
		fovKick()
		hitstop(track)
	end
end

local function onCharge(character: Model, move: string, value: string)
	local palette = PALETTES[move] or FALLBACK
	if value == "foco" then
		local torso = partOf(character, "UpperTorso")
		if torso then
			AttackSounds.play("FocoCarga", torso.Position)
		end
		chargeFocus(character, palette)
	elseif value == "D" or value == "E" then
		local hand = partOf(character, if value == "D" then "RightHand" else "LeftHand")
		if hand then
			AttackSounds.play("Carga", hand.Position)
		end
		chargeFist(character, value, palette.accent)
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
	trail.LightEmission = 0.5
	trail.LightInfluence = 0
	trail.Transparency = seq({ { 0, 0.35 }, { 1, 1 } })
	trail.WidthScale = seq({ { 0, 1 }, { 1, 0.1 } })
	trail.Enabled = false
	trail.Parent = part
	return trail
end

local function trailsOf(character: Model, cache: { [Model]: TrailSet }, limbs: { string }): { Trail }
	local set = cache[character]
	if not set then
		set = {}
		cache[character] = set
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

local trailCache: { [Model]: TrailSet } = setmetatable({}, { __mode = "k" }) :: any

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
	local trails = trailsOf(character, trailCache, limbs)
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

-- Peças de efeito para o ClassFxController (as outras classes usam as mesmas texturas e formas).
export type Kit = {
	images: { [string]: string },
	seq: (points: { { number } }) -> NumberSequence,
	fade: (color: Color3) -> ColorSequence,
	towards: (position: Vector3, direction: Vector3) -> CFrame,
	attachmentAt: (cframe: CFrame, life: number) -> Attachment,
	shapePart: (cframe: CFrame, size: Vector3, life: number) -> Part,
	emitter: (parent: Instance, spec: EmitterSpec) -> ParticleEmitter,
	rings: (cframe: CFrame, colors: { Color3 }, count: number, size: number, speed: number, life: number) -> (),
	star: (position: Vector3, color: Color3, size: number) -> (),
	streaks: (cframe: CFrame, color: Color3, count: number, spread: number) -> (),
	groundWave: (position: Vector3, palette: Palette, size: number, dust: number) -> (),
	floorBelow: (character: Model, root: BasePart) -> Vector3,
	animate: (duration: number, step: (alpha: number) -> ()) -> (),
	screenLines: () -> (),
	fovKick: () -> (),
	hitstop: (track: AnimationTrack) -> (),
	folder: () -> Folder,
}
AttackFxController.kit = {
	images = IMAGES,
	seq = seq,
	fade = fade,
	towards = towards,
	attachmentAt = attachmentAt,
	shapePart = shapePart,
	emitter = emitter,
	rings = rings,
	star = star,
	streaks = streaks,
	groundWave = groundWave,
	floorBelow = floorBelow,
	animate = animate,
	screenLines = screenLines,
	fovKick = fovKick,
	hitstop = hitstop,
	folder = function(): Folder
		return folder
	end,
} :: Kit

function AttackFxController.init()
	folder = Instance.new("Folder")
	folder.Name = "EfeitosDeGolpe"
	folder.Parent = workspace
	anchor = Instance.new("Part")
	anchor.Name = "Ancora"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new()
	anchor.Parent = folder
	AttackSounds.init(anchor)
end

function AttackFxController.start()
	-- texturas carregadas antes do primeiro golpe (sem isso, as primeiras partículas saem como quadrados brancos)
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
	RunService.PreRender:Connect(onFrame)
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return AttackFxController
