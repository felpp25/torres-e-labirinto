--!strict
-- Troféus expostos no lobby (TrophyService; Balance/Trophies): o modelo em cima do pedestal é de todos, mas só aparece
-- para quem tem o troféu na conta (Attribute Keys.TrophiesAttr). Aqui, só neste cliente: as peças de quem não tem
-- ficam invisíveis (LocalTransparencyModifier) e a luz e as faíscas, desligadas. Streaming: o modelo pode chegar
-- (ou sair e voltar) depois; refaz quando ele aparece e quando a conta ganha um troféu.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))

local localPlayer = Players.LocalPlayer

local TrophyController = {}

local displays: { [Model]: boolean } = {}

local function owns(trophyId: string): boolean
	local text = localPlayer:GetAttribute(Keys.TrophiesAttr)
	if typeof(text) ~= "string" then
		return false
	end
	for id in string.gmatch(text, "[^,]+") do
		if id == trophyId then
			return true
		end
	end
	return false
end

local function apply(model: Model)
	local id = model:GetAttribute(Keys.TrophyDisplayAttr)
	local visible = typeof(id) == "string" and owns(id)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if visible then 0 else 1
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") then
			(d :: any).Enabled = visible
		end
	end
end

local function track(instance: Instance)
	if not instance:IsA("Model") or instance:GetAttribute(Keys.TrophyDisplayAttr) == nil or displays[instance] then
		return
	end
	displays[instance] = true
	apply(instance)
	instance.DescendantAdded:Connect(function()
		apply(instance)
	end)
	instance.AncestryChanged:Connect(function(_, parent: Instance?)
		if not parent then
			displays[instance] = nil
		end
	end)
end

local function applyAll()
	for model in displays do
		apply(model)
	end
end

function TrophyController.init() end

function TrophyController.start()
	-- o pedestal fica em workspace.Lobby.Trofeus (o modelo leva o Attribute; sem tag, procura no workspace)
	workspace.DescendantAdded:Connect(track)
	for _, d in workspace:GetDescendants() do
		track(d)
	end
	localPlayer:GetAttributeChangedSignal(Keys.TrophiesAttr):Connect(applyAll)
end

return TrophyController
