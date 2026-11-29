--!strict
-- Peças expostas no lobby que só aparecem para quem tem (o modelo é de todos; aqui, só neste cliente, as de quem não
-- tem ficam invisíveis, com a luz, as faíscas e o prompt desligados):
-- - troféus (TrophyService; Attribute Keys.TrophyDisplayAttr = id do troféu), pela lista Keys.TrophiesAttr da conta;
-- - Tábuas dos Poceiros nos nichos da Estante dos Poceiros, no Arquivo Soterrado (RoleplayService; Attribute
--   Keys.TabletDisplayAttr = número da Tábua), pela lista Keys.TabletsAttr.
-- Streaming: o modelo pode chegar (ou sair e voltar) depois; refaz quando ele aparece e quando a conta ganha algo.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))

local localPlayer = Players.LocalPlayer

local ShowcaseController = {}

-- tipo de peça exposta: o Attribute do modelo e a lista da conta (Attribute do jogador) que diz se ela aparece
type Kind = { displayAttr: string, ownedAttr: string }
local KINDS: { Kind } = {
	{ displayAttr = Keys.TrophyDisplayAttr, ownedAttr = Keys.TrophiesAttr },
	{ displayAttr = Keys.TabletDisplayAttr, ownedAttr = Keys.TabletsAttr },
}

local displays: { [Model]: Kind } = {}

local function owns(kind: Kind, id: unknown): boolean
	local text = localPlayer:GetAttribute(kind.ownedAttr)
	if typeof(text) ~= "string" or id == nil then
		return false
	end
	local wanted = tostring(id)
	for item in string.gmatch(text, "[^,]+") do
		if item == wanted then
			return true
		end
	end
	return false
end

local function apply(model: Model, kind: Kind)
	local visible = owns(kind, model:GetAttribute(kind.displayAttr))
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if visible then 0 else 1
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("ProximityPrompt") then
			(d :: any).Enabled = visible
		end
	end
end

local function track(instance: Instance)
	if not instance:IsA("Model") or displays[instance] then
		return
	end
	for _, kind in KINDS do
		if instance:GetAttribute(kind.displayAttr) ~= nil then
			displays[instance] = kind
			apply(instance, kind)
			instance.DescendantAdded:Connect(function()
				apply(instance, kind)
			end)
			instance.AncestryChanged:Connect(function(_, parent: Instance?)
				if not parent then
					displays[instance] = nil
				end
			end)
			return
		end
	end
end

local function applyAll()
	for model, kind in displays do
		apply(model, kind)
	end
end

function ShowcaseController.init() end

function ShowcaseController.start()
	workspace.DescendantAdded:Connect(track)
	for _, d in workspace:GetDescendants() do
		track(d)
	end
	for _, kind in KINDS do
		localPlayer:GetAttributeChangedSignal(kind.ownedAttr):Connect(applyAll)
	end
end

return ShowcaseController
