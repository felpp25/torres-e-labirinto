--!strict
-- Peças dos perigos dos ambientes (Balance/Caverns > hazards; o HazardService decide quando disparam). Guia: o perigo
-- é marcado por MOVIMENTO (luz que pulsa, faísca, tremor), porque o roxo já domina; o círculo vermelho no chão vem do
-- Telegraph.
-- - Cristal que solta faísca (Veios da Fenda): drusa acesa no chão com faíscas fracas. No aviso, a luz pulsa forte, as
--   faíscas aceleram e o cristal treme; na descarga, uma explosão de faíscas roxas em volta.
-- - Gêiser (Poços de Calor): boca rachada com brasa e um fio de vapor, num anel de pedrinhas. No aviso, o vapor engrossa,
--   a brasa pulsa e as pedras tremem; na erupção, uma coluna de vapor quente sobe.
-- Malhas: ServerStorage.Torre1Modelos.Ambientes (Drusa_n, Rachadura_n) e as pedras do pacote BONES; sem elas, blocos.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")
local TweenService: TweenService = game:GetService("TweenService")

local Caverns = require(ReplicatedStorage.Shared.Balance.Caverns)

export type Piece = {
	model: Model,
	charge: (duration: number) -> (), -- o aviso (volta sozinho ao normal depois de `fire`)
	fire: () -> (), -- a descarga / erupção
}

local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local PURPLE = Color3.fromRGB(150, 96, 255)
local EMBER = Color3.fromRGB(255, 110, 40)
local GEYSER_JET = 0.6 -- s de jato na erupção

local HazardPieces = {}

local function template(name: string): Model?
	local root = ServerStorage:FindFirstChild("Torre1Modelos")
	local folder = root and root:FindFirstChild("Ambientes")
	local item = folder and folder:FindFirstChild(name)
	return if item and item:IsA("Model") then item else nil
end

local function settle(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- Põe a ORIGEM do modelo (a base, no .py) em `cframe` (o pivô guardado é o centro da peça: ver SecretPieces)
local function clone(model: Model, cframe: CFrame, scale: number, parent: Instance): Model
	local copy = model:Clone()
	local pivot = model:GetPivot()
	if scale ~= 1 then
		copy:ScaleTo(scale)
	end
	copy:PivotTo(cframe * CFrame.new(pivot.Position * scale) * pivot.Rotation)
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			settle(d)
		end
	end
	copy.Parent = parent
	return copy
end

local function holder(name: string, cframe: CFrame, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.one
	p.CFrame = cframe
	p.Transparency = 1
	settle(p)
	p.Parent = parent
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

-- Faz as peças tremerem em volta do lugar delas por `duration` s (o aviso por movimento do guia)
local function shake(parts: { BasePart }, duration: number, amount: number)
	local rest: { [BasePart]: CFrame } = {}
	for _, p in parts do
		rest[p] = p.CFrame
	end
	local t0 = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.Heartbeat:Connect(function()
		local done = os.clock() - t0 >= duration
		for p, cf in rest do
			if not p.Parent then
				continue
			end
			if done then
				p.CFrame = cf
			else
				p.CFrame = cf
					* CFrame.new(
						(math.random() - 0.5) * amount,
						(math.random() - 0.5) * amount * 0.5,
						(math.random() - 0.5) * amount
					)
			end
		end
		if done and connection then
			connection:Disconnect()
		end
	end)
end

-- ------------------------------------------------------------------ Cristal que solta faísca (Veios da Fenda)

function HazardPieces.sparkCrystal(parent: Instance, position: Vector3, seed: number): Piece
	local model = Instance.new("Model")
	model.Name = "CristalDeFaisca"
	model.Parent = parent
	local rng = Random.new(seed)
	local base = CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local parts: { BasePart } = {}
	local source = template(`Drusa_{rng:NextInteger(1, 4)}`)
	local tones = Caverns.decor.crystalTones
	if source then
		local copy = clone(source, base, 0.8, model)
		for _, p in copy:GetDescendants() do
			if p:IsA("BasePart") then
				if p.Name == "Claro" then
					p.Material, p.Color = Enum.Material.Neon, tones[1]
				elseif p.Name == "Medio" then
					p.Material, p.Color = Enum.Material.Neon, tones[2]
				else
					p.Material, p.Color = Enum.Material.SmoothPlastic, tones[3]
				end
				table.insert(parts, p)
			end
		end
	else
		local p = holder("Cristal", base * CFrame.new(0, 3, 0), model)
		p.Size = Vector3.new(2, 6, 2)
		p.Transparency = 0
		p.Material, p.Color = Enum.Material.Neon, tones[1]
		table.insert(parts, p)
	end
	local core = holder("Nucleo", base * CFrame.new(0, 3, 0), model)
	local glow = light(core, PURPLE, 16, 1)
	local idle = Instance.new("ParticleEmitter")
	idle.Name = "Faiscas"
	idle.Texture = SPARK_TEXTURE
	idle.Color = ColorSequence.new(PURPLE)
	idle.LightEmission = 1
	idle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	idle.Lifetime = NumberRange.new(0.5, 1)
	idle.Speed = NumberRange.new(2, 5)
	idle.SpreadAngle = Vector2.new(180, 180)
	idle.Rate = 2
	idle.Parent = core
	-- a descarga: faíscas rápidas que se espalham até a borda da área
	local burst = idle:Clone()
	burst.Name = "Descarga"
	burst.Rate = 0
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	burst.Speed = NumberRange.new(14, 24)
	burst.Lifetime = NumberRange.new(0.3, 0.5)
	burst.SpreadAngle = Vector2.new(80, 180)
	burst.Parent = core

	return {
		model = model,
		charge = function(duration: number)
			idle.Rate = 25
			shake(parts, duration, 0.35)
			-- a luz pulsa (sobe e desce 3 vezes) e termina no máximo
			local pulse = TweenService:Create(
				glow,
				TweenInfo.new(duration / 6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 2, true),
				{ Brightness = 5, Range = 22 }
			)
			pulse:Play()
		end,
		fire = function()
			burst:Emit(90)
			glow.Brightness = 8
			glow.Range = 26
			idle.Rate = 2
			TweenService:Create(glow, TweenInfo.new(0.6), { Brightness = 1, Range = 16 }):Play()
		end,
	}
end

-- ------------------------------------------------------------------ Gêiser (Poços de Calor)

function HazardPieces.geyser(parent: Instance, position: Vector3, seed: number): Piece
	local model = Instance.new("Model")
	model.Name = "Geiser"
	model.Parent = parent
	local rng = Random.new(seed)
	local base = CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local stones: { BasePart } = {}
	-- a boca: uma rachadura de brasa
	local crack = template(`Rachadura_{rng:NextInteger(1, 4)}`)
	if crack then
		local copy = clone(crack, base * CFrame.new(0, 0.08, 0), 0.45, model)
		for _, p in copy:GetDescendants() do
			if p:IsA("BasePart") then
				p.Material, p.Color = Enum.Material.Neon, Caverns.decor.crackColor
			end
		end
	end
	-- anel de pedrinhas em volta (as que tremem no aviso)
	local pack = ServerStorage:FindFirstChild("BonesStylizedPackAssets")
	local meshes: { MeshPart } = {}
	if pack then
		for _, child in pack:GetChildren() do
			if child:IsA("MeshPart") and string.find(child.Name, "Stone") then
				table.insert(meshes, child)
			end
		end
	end
	local pocos: Caverns.EnvironmentId = "PocosDeCalor"
	local rock = Caverns.environments[pocos].rockColor
	for i = 1, 7 do
		local angle = i / 7 * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local at = base * CFrame.new(math.cos(angle) * 2.6, 0.3, math.sin(angle) * 2.6)
		local stone: BasePart
		if #meshes > 0 then
			local mesh = meshes[rng:NextInteger(1, #meshes)]:Clone()
			mesh.Size = mesh.Size.Unit * rng:NextNumber(1.4, 2.4)
			stone = mesh
		else
			local p = Instance.new("Part")
			p.Size = Vector3.new(1.4, 1, 1.4)
			stone = p
		end
		stone.Name = "Pedra"
		stone.Color = rock[rng:NextInteger(1, #rock)]
		stone.CFrame = at * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		settle(stone)
		stone.Parent = model
		table.insert(stones, stone)
	end
	local vent = holder("Boca", base * CFrame.new(0, 0.3, 0), model)
	local glow = light(vent, EMBER, 14, 0.8)
	-- o fio de vapor de sempre (no aviso, engrossa)
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Vapor"
	steam.Texture = SMOKE_TEXTURE
	steam.Color = ColorSequence.new(Color3.fromRGB(255, 190, 160), Color3.fromRGB(150, 140, 140))
	steam.LightEmission = 0.2
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 4) })
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Lifetime = NumberRange.new(1.5, 2.5)
	steam.Speed = NumberRange.new(3, 5)
	steam.SpreadAngle = Vector2.new(10, 10)
	steam.EmissionDirection = Enum.NormalId.Top
	steam.Rate = 2
	steam.Parent = vent
	-- a erupção: jato contínuo de vapor quente por GEYSER_JET s (tudo de uma vez virava uma bola branca no Bloom)
	local column = steam:Clone()
	column.Name = "Coluna"
	column.Rate = 0
	column.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 140, 60)),
		ColorSequenceKeypoint.new(0.3, Color3.fromRGB(220, 190, 175)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(130, 120, 120)),
	})
	column.LightEmission = 0.1
	column.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 6) })
	column.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.6, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	column.Lifetime = NumberRange.new(0.8, 1.1)
	column.Speed = NumberRange.new(26, 36)
	column.Acceleration = Vector3.new(0, -12, 0)
	column.SpreadAngle = Vector2.new(6, 6)
	column.Parent = vent

	return {
		model = model,
		charge = function(duration: number)
			steam.Rate = 18
			shake(stones, duration, 0.4)
			TweenService:Create(
				glow,
				TweenInfo.new(duration / 4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 1, true),
				{ Brightness = 3, Range = 20 }
			):Play()
		end,
		fire = function()
			column.Rate = 110
			task.delay(GEYSER_JET, function()
				column.Rate = 0
			end)
			steam.Rate = 2
			glow.Brightness = 5
			glow.Range = 26
			TweenService:Create(glow, TweenInfo.new(1), { Brightness = 0.8, Range = 14 }):Play()
		end,
	}
end

return table.freeze(HazardPieces)
