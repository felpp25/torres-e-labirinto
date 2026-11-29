--!strict
-- Luz de fogo que tremula, só no cliente (o servidor não gasta rede com isso): as luzes com a tag
-- Keys.Tags.FlameLight (a da fogueira do Acampamento) oscilam o brilho em volta do valor de quando chegaram. As chamas
-- em si são partículas (scripts/lobby1-acampamento.luau); quem acende e apaga é o RoleplayService (Enabled). Longe da
-- câmera não mexe. Streaming: a luz pode sair e voltar (a tag avisa de novo).

local CollectionService: CollectionService = game:GetService("CollectionService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))

local MAX_DISTANCE = 160
local FLICKER = 0.18 -- fração do brilho

local FlameController = {}

type Glow = { light: Light, brightness: number, position: Vector3, phase: number }

local glows: { [Light]: Glow } = {}

local function track(instance: Instance)
	if instance:IsA("Light") and not glows[instance] then
		local parent = instance.Parent
		local position = if parent and parent:IsA("BasePart") then parent.Position else Vector3.zero
		glows[instance] = {
			light = instance,
			brightness = instance.Brightness,
			position = position,
			phase = (position.X * 1.7 + position.Z * 0.9) % 6.28,
		}
	end
end

local function update()
	local t = os.clock()
	local camera = workspace.CurrentCamera.CFrame.Position
	for light, g in glows do
		if light.Parent and (g.position - camera).Magnitude <= MAX_DISTANCE then
			local k = 0.6 * math.sin(t * 8.3 + g.phase) + 0.4 * math.sin(t * 13.9 + g.phase * 2.1)
			light.Brightness = g.brightness * (1 + FLICKER * k)
		end
	end
end

function FlameController.init() end

function FlameController.start()
	for _, instance in CollectionService:GetTagged(Keys.Tags.FlameLight) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(Keys.Tags.FlameLight):Connect(track)
	CollectionService:GetInstanceRemovedSignal(Keys.Tags.FlameLight):Connect(function(instance: Instance)
		if instance:IsA("Light") then
			glows[instance] = nil
		end
	end)
	RunService.RenderStepped:Connect(update)
end

return FlameController
