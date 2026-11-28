--!strict
-- Movimento dos mobs vestidos com modelo pronto (Attribute "Visual" do modelo; EnemyService): só aparência e só neste
-- cliente (o Transform dos ossos não volta para o servidor). Hoje: a Lasca-Viva (esqueleto do Tripo: Hip, Pelvis,
-- L_/R_Thigh, L_/R_Calf, Spine01, Spine02, Head...).
-- - parada: respira e olha em volta; andando: as pernas alternam e o corpo quica;
-- - aviso da Cabeçada (Keys.BossVisual.Telegraph): se encolhe, tronco e cabeça para a frente (a "mola");
-- - Investida: joga a cabeça para a frente e as pernas para trás;
-- - Salto: no ar, encolhe as pernas e estica o corpo para cima;
-- - Tonto: a cabeça gira em círculos e o corpo balança.
-- Mesma conta do BossVisualController: o giro de cada pose é no espaço do mob (frente = -z); no osso vira
-- repouso⁻¹ * giro * repouso (o repouso é medido quando o osso aparece). Streaming: os ossos são procurados de novo
-- quando aparecem; mobs longe da câmera não são animados.

local CollectionService: CollectionService = game:GetService("CollectionService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))

local MAX_DISTANCE = 150 -- studs da câmera: mais longe, não anima
local WALK_SPEED_FULL = 8
local STEP_HZ = 1.6
local SPEED_RELAX = 8
local SPEED_FAST = 20

type Entry = {
	model: Model,
	bones: { [string]: Bone },
	rest: { [Bone]: CFrame },
	current: { [Bone]: CFrame },
	lastPosition: Vector3?,
	speed: number,
	clock: number,
}

local MobVisualController = {}

local entries: { [Model]: Entry } = {}

local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(x, y, z)
end

local function collect(entry: Entry)
	for _, d in entry.model:GetDescendants() do
		if d:IsA("Bone") then
			entry.bones[d.Name] = d
		end
	end
end

local function track(instance: Instance)
	if not instance:IsA("Model") or entries[instance] or instance:GetAttribute("Visual") ~= "LascaViva" then
		return
	end
	local entry: Entry = {
		model = instance,
		bones = {},
		rest = {},
		current = {},
		lastPosition = nil,
		speed = 0,
		clock = math.random() * 10,
	}
	entries[instance] = entry
	collect(entry)
	instance.DescendantAdded:Connect(function(d)
		if d:IsA("Bone") then
			collect(entry)
		end
	end)
end

-- Pose da Lasca-Viva por osso (giro e posição no espaço do mob) e a rapidez para chegar nela
local function lascaPose(entry: Entry, walk: number): ({ [string]: CFrame }, number)
	local model = entry.model
	local t = entry.clock
	local phase = t * STEP_HZ * math.pi * 2
	local s = math.sin(phase)
	local breath = math.sin(t * 2.2)
	local pose: { [string]: CFrame } = {
		Hip = CFrame.new(0, math.abs(s) * 0.25 * walk + breath * 0.04 * (1 - walk), 0),
		Spine01 = rot(-0.05 * walk + breath * 0.03, 0, s * 0.06 * walk),
		Head = rot(math.sin(t * 0.7) * 0.06, math.sin(t * 0.5) * 0.2, 0),
		L_Thigh = rot(s * 0.6 * walk, 0, 0),
		R_Thigh = rot(-s * 0.6 * walk, 0, 0),
		L_Calf = rot(-math.max(0, -s) * 0.9 * walk, 0, 0),
		R_Calf = rot(-math.max(0, s) * 0.9 * walk, 0, 0),
	}
	local speed = SPEED_RELAX
	if model:GetAttribute(Keys.BossVisual.Telegraph) == true then -- se encolhe (mola)
		local shake = math.sin(t * 45) * 0.03
		pose.Hip = CFrame.new(0, -0.6, 0)
		pose.Spine01 = rot(-0.45 + shake, 0, 0)
		pose.Head = rot(-0.25, 0, shake)
		pose.L_Thigh = rot(0.7, 0, 0)
		pose.R_Thigh = rot(0.7, 0, 0)
		pose.L_Calf = rot(-1.1, 0, 0)
		pose.R_Calf = rot(-1.1, 0, 0)
		speed = SPEED_FAST
	elseif model:GetAttribute("Investida") == true then -- cabeça à frente, pernas para trás
		pose.Hip = CFrame.new(0, 0.2, 0)
		pose.Spine01 = rot(-0.8, 0, 0)
		pose.Head = rot(-0.3, 0, 0)
		pose.L_Thigh = rot(-0.6, 0, 0)
		pose.R_Thigh = rot(-0.4, 0, 0)
		pose.L_Calf = rot(-0.3, 0, 0)
		pose.R_Calf = rot(-0.5, 0, 0)
		speed = SPEED_FAST
	elseif model:GetAttribute("Salto") == true then -- no ar: pernas encolhidas, corpo para cima
		pose.Hip = CFrame.new(0, 0.3, 0)
		pose.Spine01 = rot(0.25, 0, 0)
		pose.Head = rot(0.2, 0, 0)
		pose.L_Thigh = rot(1.3, 0, 0)
		pose.R_Thigh = rot(1.3, 0, 0)
		pose.L_Calf = rot(-1.7, 0, 0)
		pose.R_Calf = rot(-1.7, 0, 0)
		speed = SPEED_FAST
	elseif model:GetAttribute("Tonto") == true then -- cabeça girando, corpo balançando
		pose.Hip = CFrame.new(0, -0.2, 0)
		pose.Spine01 = rot(math.sin(t * 6) * 0.12, 0, math.cos(t * 6) * 0.15)
		pose.Head = rot(math.sin(t * 9) * 0.3, 0, math.cos(t * 9) * 0.3)
	end
	return pose, speed
end

local function step(dt: number)
	local camera = workspace.CurrentCamera.CFrame.Position
	for model, entry in entries do
		if not model.Parent then
			entries[model] = nil
			continue
		end
		local root = model.PrimaryPart
		if not root or (root.Position - camera).Magnitude > MAX_DISTANCE then
			continue
		end
		local position = root.Position
		if entry.lastPosition and dt > 0 then
			local delta = position - entry.lastPosition
			local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude / dt
			entry.speed += (flat - entry.speed) * math.min(1, dt * 6)
		end
		entry.lastPosition = position
		entry.clock += dt
		local walk = math.clamp(entry.speed / WALK_SPEED_FULL, 0, 1)
		local byName, speed = lascaPose(entry, walk)
		local alpha = 1 - math.exp(-speed * dt)
		local scaleValue = model:GetAttribute("Escala")
		local scale = if typeof(scaleValue) == "number" then scaleValue else 1
		-- repouso de todos antes de girar qualquer um (o filho herda o giro do pai)
		for name in byName do
			local bone = entry.bones[name]
			if bone and not entry.rest[bone] then
				entry.rest[bone] = root.CFrame:ToObjectSpace(bone.TransformedWorldCFrame).Rotation
			end
		end
		for name, pose in byName do
			local bone = entry.bones[name]
			local rest = bone and entry.rest[bone]
			if bone and rest then
				local target = CFrame.new(rest:VectorToObjectSpace(pose.Position * scale))
					* (rest:Inverse() * pose.Rotation * rest)
				local current = (entry.current[bone] or CFrame.identity):Lerp(target, alpha)
				entry.current[bone] = current
				bone.Transform = current
			end
		end
	end
end

function MobVisualController.init() end

function MobVisualController.start()
	for _, instance in CollectionService:GetTagged(Keys.Tags.Enemy) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(Keys.Tags.Enemy):Connect(track)
	-- antes da física, como o Animator do Roblox
	RunService.PreSimulation:Connect(step)
end

return MobVisualController
