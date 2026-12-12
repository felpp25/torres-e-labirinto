--!strict
-- Monta uma peça do cache no corpo: clona, pinta pelo tema da torre e pela raridade (shared/GearVisuals), escala
-- (Model:ScaleTo: tamanhos, posições, Attachments e soldas internas juntos, sem deformar) e solda o Handle na peça do
-- corpo fazendo o Attachment RPG_* da peça coincidir com o do corpo (o mesmo cálculo do Humanoid:AddAccessory).
-- Não é Accessory de propósito: as regras de acessório das configurações de avatar (escala e limite de tamanho) não
-- encolhem nem tiram as nossas peças. Só visual: nada aqui conta para combate.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GearFit = require(Shared.GearFit)
local GearVisuals = require(Shared.GearVisuals)

local EquipmentFitting = {}

local LIGHT_RANGE = 5 -- luz fraca do Raro, presa na pedra (studs na escala 1)
local LIGHT_BRIGHTNESS = 1.2
local RARE_STONE = "PedraRaro" -- o Raro usa a pedra maior; vira "Pedra" na peça montada
local STONE = "Pedra"

-- Clona `source` (peça validada do cache), escala por `scale` e solda em `bodyAttachment` (Attachment RPG_* na peça do
-- corpo). Devolve o Model ainda sem pai.
function EquipmentFitting.mount(
	source: Model,
	attachmentName: string,
	bodyAttachment: Attachment,
	scale: number,
	theme: GearVisuals.Theme,
	rare: boolean
): Model?
	local bodyPart = bodyAttachment.Parent
	if not bodyPart or not bodyPart:IsA("BasePart") then
		return nil
	end
	local model = source:Clone()
	local handle = model.PrimaryPart
	local gearAttachment = if handle then handle:FindFirstChild(attachmentName) else nil
	if not handle or not gearAttachment or not gearAttachment:IsA("Attachment") then
		model:Destroy()
		return nil
	end

	-- pedra: só a da raridade
	local unused = model:FindFirstChild(if rare then STONE else RARE_STONE)
	if unused then
		unused:Destroy()
	end
	local rareStone = model:FindFirstChild(RARE_STONE)
	if rareStone then
		rareStone.Name = STONE
	end

	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = false
		if part == handle then
			continue
		end
		local role = part.Name
		part.Color = GearVisuals.colorOf(theme, role, rare) or part.Color
		if rare and table.find(theme.neon, role) then
			part.Material = Enum.Material.Neon
			if role == STONE then
				local light = Instance.new("PointLight")
				light.Color = theme.light
				light.Range = LIGHT_RANGE * scale
				light.Brightness = LIGHT_BRIGHTNESS
				light.Shadows = false
				light.Parent = part
			end
		end
	end

	if math.abs(scale - 1) > 1e-4 then
		model:ScaleTo(scale)
	end

	-- põe a peça no lugar (a solda prende o Handle; as malhas vêm junto pelas WeldConstraints) e solta
	local target = bodyPart.CFrame * bodyAttachment.CFrame * gearAttachment.CFrame:Inverse()
	model:PivotTo(target * handle.CFrame:Inverse() * model:GetPivot())
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "Encaixe"
	weld.Part0 = bodyPart
	weld.Part1 = handle
	weld.C0 = bodyAttachment.CFrame
	weld.C1 = gearAttachment.CFrame
	weld.Parent = handle
	return model
end

-- O papel de cada malha (para o validador): as cores de todas as torres.
function EquipmentFitting.knownRoles(): { [string]: boolean }
	local roles: { [string]: boolean } = { [RARE_STONE] = true, [GearFit.HANDLE] = true }
	for _, theme in GearVisuals.themes do
		for role in theme.colors do
			roles[role] = true
		end
	end
	return roles
end

return table.freeze(EquipmentFitting)
