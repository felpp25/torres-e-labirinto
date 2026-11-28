--!strict
-- Efeitos de movimento da caverna, só no cliente (o servidor não gasta rede com isso): gira em volta do pivô e faz
-- flutuar os modelos com a tag "Gira" (server/Dungeon/CavernPieces.spin): os cristais em cima do Portal da Dobra e
-- os Cristais Errantes. Attributes do modelo: GiraGrausPorSegundo, Flutua (studs de sobe e desce), PivoBase (CFrame
-- de onde ele foi posto). O modelo chega inteiro (ModelStreamingMode Atomic), então girar o pivô não deixa peça para
-- trás. Os anéis do lobby usam o mesmo Attribute de giro e podem ganhar a tag quando forem animados.

local CollectionService: CollectionService = game:GetService("CollectionService")
local RunService: RunService = game:GetService("RunService")

local TAG = "Gira"
local MAX_DISTANCE = 320 -- longe da câmera não vale a pena mexer

local CaveFxController = {}

type Spinner = { model: Model, base: CFrame, speed: number, bob: number, phase: number }

local spinners: { [Model]: Spinner } = {}

local function track(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local base = instance:GetAttribute("PivoBase")
	local speed = instance:GetAttribute("GiraGrausPorSegundo")
	local bob = instance:GetAttribute("Flutua")
	spinners[instance] = {
		model = instance,
		base = if typeof(base) == "CFrame" then base else instance:GetPivot(),
		speed = if typeof(speed) == "number" then speed else 0,
		bob = if typeof(bob) == "number" then bob else 0,
		phase = (instance:GetPivot().Position.X + instance:GetPivot().Position.Z) * 0.37,
	}
end

local function untrack(instance: Instance)
	if instance:IsA("Model") then
		spinners[instance] = nil
	end
end

local function update()
	local t = os.clock()
	local camera = workspace.CurrentCamera.CFrame.Position
	for model, s in spinners do
		if not model.Parent then
			continue
		end
		if (s.base.Position - camera).Magnitude > MAX_DISTANCE then
			continue
		end
		local lift = if s.bob ~= 0 then math.sin(t * 1.3 + s.phase) * s.bob else 0
		model:PivotTo(CFrame.new(0, lift, 0) * s.base * CFrame.Angles(0, math.rad(s.speed * t + s.phase * 40), 0))
	end
end

function CaveFxController.init() end

function CaveFxController.start()
	for _, instance in CollectionService:GetTagged(TAG) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(untrack)
	RunService.RenderStepped:Connect(update)
end

return CaveFxController
