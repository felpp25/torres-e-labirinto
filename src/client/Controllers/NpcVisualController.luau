--!strict
-- Pose e respiração dos NPCs do lobby com esqueleto (workspace.Lobby.Npcs; hoje só a Ariadne: de costas para a rocha da
-- coluna L3, de braços cruzados, respirando; designer, 30/11). Só aparência e só neste cliente (o Transform dos ossos
-- não volta para o servidor). Mesma conta do MobVisualController: o giro de cada osso é no espaço do NPC (frente = -z) e
-- em relação ao osso pai; no osso vira repouso⁻¹ * giro * repouso. Streaming: os ossos são procurados de novo quando
-- aparecem; a pose só entra quando TODOS chegaram (o repouso é medido antes de girar qualquer um).

local RunService: RunService = game:GetService("RunService")

local MAX_DISTANCE = 120 -- studs da câmera: mais longe, fica parado na pose
local BREATH_HZ = 0.25 -- respirações por segundo (calma)
local CHEST, SHOULDERS = math.rad(2.4), math.rad(3) -- quanto o peito abre e os ombros sobem ao inspirar
local LOOK_YAW, LOOK_PITCH = math.rad(7), math.rad(2) -- a cabeça olha em volta devagar
local BONE_PREFIX = "mixamorig:"

local function turn(x: number, y: number, z: number, degrees: number): CFrame
	return CFrame.fromAxisAngle(Vector3.new(x, y, z), math.rad(degrees))
end

-- Braços cruzados: o esquerdo por fora, com a mão sobre o braço direito; a mão direita por dentro. Os giros foram achados
-- sobre a malha (modelos/personagens/Ariadne.glb): cada osso mirado para cotovelo, pulso e mão na frente do peito
local POSES: { [string]: { [string]: CFrame } } = {
	Ariadne = {
		LeftShoulder = turn(0.000, -1.000, 0.000, 11.5),
		LeftArm = turn(0.751, -0.223, 0.622, 32.2),
		LeftForeArm = turn(0.577, -0.505, 0.642, 92.3),
		LeftHand = turn(-0.243, -0.047, 0.969, 51.0),
		LeftHandIndex1 = turn(-0.065, -0.188, 0.980, 20.1),
		LeftHandMiddle1 = turn(-0.065, -0.188, 0.980, 20.1),
		LeftHandRing1 = turn(-0.065, -0.188, 0.980, 20.1),
		LeftHandPinky1 = turn(-0.065, -0.188, 0.980, 20.1),
		RightShoulder = turn(0.000, 1.000, 0.000, 8.6),
		RightArm = turn(0.743, 0.258, -0.617, 28.6),
		RightForeArm = turn(0.419, 0.463, -0.781, 84.7),
		RightHand = turn(-0.349, -0.041, -0.936, 44.6),
		Spine1 = CFrame.identity,
		Spine2 = CFrame.identity,
		Head = CFrame.identity,
	},
}

type Entry = {
	model: Model,
	pose: { [string]: CFrame },
	bones: { [string]: Bone },
	rest: { [string]: CFrame },
	posed: boolean, -- a pose já foi aplicada nestes ossos
	clock: number,
}

local NpcVisualController = {}

local entries: { [Model]: Entry } = {}

-- Os ossos da pose que estão aqui agora; true = todos (o repouso é medido nessa hora)
local function collect(entry: Entry): boolean
	local root = entry.model.PrimaryPart
	if not root then
		return false
	end
	local found: { [string]: Bone } = {}
	for _, d in entry.model:GetDescendants() do
		if d:IsA("Bone") then
			local name = string.gsub(d.Name, "^" .. BONE_PREFIX, "")
			if entry.pose[name] then
				found[name] = d
			end
		end
	end
	for name in entry.pose do
		if not found[name] then
			return false
		end
	end
	for _, bone in found do
		bone.Transform = CFrame.identity
	end
	for name, bone in found do
		entry.rest[name] = root.CFrame:ToObjectSpace(bone.TransformedWorldCFrame).Rotation
	end
	entry.bones = found
	return true
end

local function ready(entry: Entry): boolean
	for name in entry.pose do
		local bone = entry.bones[name]
		if not bone or not bone:IsDescendantOf(workspace) then
			entry.posed = false
			return collect(entry)
		end
	end
	return true
end

local function apply(entry: Entry)
	local t = entry.clock
	local breath = math.sin(t * BREATH_HZ * math.pi * 2)
	for name, pose in entry.pose do
		local move = pose
		if name == "Spine1" or name == "Spine2" then
			move = CFrame.Angles(CHEST * breath, 0, 0) -- inspirando, o peito abre para cima e para trás
		elseif name == "Head" then
			-- desconta o peito (o olhar não balança com a respiração) e olha em volta devagar
			local pitch = -2 * CHEST * breath + math.sin(t * 0.37) * LOOK_PITCH
			move = CFrame.Angles(pitch, math.sin(t * 0.23) * LOOK_YAW, 0)
		elseif name == "LeftShoulder" then
			move = CFrame.Angles(0, 0, -SHOULDERS * breath) * pose
		elseif name == "RightShoulder" then
			move = CFrame.Angles(0, 0, SHOULDERS * breath) * pose
		end
		local rest = entry.rest[name]
		entry.bones[name].Transform = rest:Inverse() * move * rest
	end
	entry.posed = true
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	for model, entry in entries do
		local root = model.PrimaryPart
		if not root or not model:IsDescendantOf(workspace) or not ready(entry) then
			continue -- ainda não chegou (ou saiu) pelo streaming
		end
		local far = (root.Position - camera.CFrame.Position).Magnitude > MAX_DISTANCE
		if far and entry.posed then
			continue
		end
		entry.clock += dt
		apply(entry)
	end
end

local function track(instance: Instance)
	local pose = POSES[instance.Name]
	if pose and instance:IsA("Model") and not entries[instance] then
		entries[instance] = {
			model = instance,
			pose = pose,
			bones = {},
			rest = {},
			posed = false,
			clock = math.random() * 10,
		}
	end
end

function NpcVisualController.init() end

function NpcVisualController.start()
	local folder = workspace:WaitForChild("Lobby"):WaitForChild("Npcs")
	for _, child in folder:GetChildren() do
		track(child)
	end
	folder.ChildAdded:Connect(track)
	folder.ChildRemoved:Connect(function(child: Instance)
		if child:IsA("Model") then
			entries[child] = nil
		end
	end)
	-- antes da física, como o Animator do Roblox
	RunService.PreSimulation:Connect(step)
end

return NpcVisualController
