--!strict
-- Peças comuns dos efeitos de golpe (o `kit`): pasta e âncora dos efeitos, Attachments e peças de emissão que somem
-- sozinhos, emissor de partícula por especificação, chão embaixo do personagem, animações curtas por quadro e a
-- "sensação" do próprio jogador nos golpes pesados (linhas na tela, FOV que pula e pausa curta da animação). Usado pelo
-- client/Vfx, pelo ClassFxController (Guerreiro, Mago, Arqueiro) e pelo FighterFxController (Lutador).
-- Até 13/12 este controller fazia também os efeitos do Lutador (v2, anéis e estrelas chatos de textura); a v3 foi para o
-- FighterFxController, com a biblioteca client/Vfx como as outras classes.
-- Texturas próprias, brancas (o jogo tinge): scripts/golpes-texturas.py (as linhas da tela e as da carga do Foco).

local ContentProvider: ContentProvider = game:GetService("ContentProvider")
local Debris: Debris = game:GetService("Debris")
local Players: Players = game:GetService("Players")
local RunService: RunService = game:GetService("RunService")
local TweenService: TweenService = game:GetService("TweenService")

local AttackSounds = require(script.Parent.Parent:WaitForChild("AttackSounds"))

-- Risco e Faisca: carga do Foco Interior (FighterFxController); Linhas: as linhas na borda da tela.
local IMAGES = {
	Risco = "rbxassetid://137097279563725",
	Faisca = "rbxassetid://78116954488814",
	Linhas = "rbxassetid://126774661782789",
}

local FOV_KICK = 7
local HITSTOP = 0.07

local localPlayer = Players.LocalPlayer

local AttackFxController = {}

local folder: Folder
local anchor: Part -- peça invisível na origem: os Attachments dos efeitos ficam nela
local rng = Random.new()

-- ===== Utilitários =====

local function seq(points: { { number } }): NumberSequence
	local keypoints = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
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

-- Peças comuns para o client/Vfx, o ClassFxController e o FighterFxController.
export type Kit = {
	images: { [string]: string },
	seq: (points: { { number } }) -> NumberSequence,
	towards: (position: Vector3, direction: Vector3) -> CFrame,
	attachmentAt: (cframe: CFrame, life: number) -> Attachment,
	shapePart: (cframe: CFrame, size: Vector3, life: number) -> Part,
	emitter: (parent: Instance, spec: EmitterSpec) -> ParticleEmitter,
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
	towards = towards,
	attachmentAt = attachmentAt,
	shapePart = shapePart,
	emitter = emitter,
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
end

return AttackFxController
