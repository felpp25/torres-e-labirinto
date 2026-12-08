--!strict
-- Os rótulos dos lugares do Lobby 1 que vivem no place (BillboardGui "Rotulo" do blockout: Mercado das Raízes, Avenida
-- das Colunas, Lago Espelhado...): aplica o estilo de Shared/PlaceLabel (menores, só de perto, letra de título com
-- contorno). No cliente porque o place guarda o rótulo cru (visível a 2.000 studs) e o estilo fica num lugar só, em src/.
-- Streaming: o rótulo chega com a peça dele (DescendantAdded).

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlaceLabel = require(Shared:WaitForChild("PlaceLabel"))

local LABEL_NAME = "Rotulo"

local PlaceLabelController = {}

local function style(instance: Instance)
	-- o texto pode chegar depois do BillboardGui (streaming): estiliza pelo pai
	local parent = instance.Parent
	if instance:IsA("TextLabel") and parent and parent:IsA("BillboardGui") then
		instance = parent
	end
	if not instance:IsA("BillboardGui") or instance.Name ~= LABEL_NAME then
		return
	end
	local label = instance:FindFirstChildWhichIsA("TextLabel", true)
	if not label then
		return
	end
	-- "(spawn)" e outras notas do blockout não são para o jogador
	label.Text = string.gsub(label.Text, "%s*%b()", "")
	PlaceLabel.apply(instance, label)
end

function PlaceLabelController.init() end

function PlaceLabelController.start()
	for _, d in workspace:GetDescendants() do
		style(d)
	end
	workspace.DescendantAdded:Connect(style)
end

return PlaceLabelController
