--!strict
-- Monta uma peça do cache no corpo: clona, pinta pelo tema da torre e pela raridade (shared/GearVisuals), escala
-- (Model:ScaleTo: tamanhos, posições, Attachments e soldas internas juntos, sem deformar; na medida por eixo, como a
-- bota, cada malha é esticada em cada eixo a partir do Handle) e solda o Handle na peça do corpo fazendo o Attachment
-- RPG_* da peça coincidir com o do corpo (o mesmo cálculo do Humanoid:AddAccessory).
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

-- Estica a peça por eixo (eixos do Handle = os do personagem em repouso), a partir do Handle: tamanho e posição de cada
-- malha. Exato para malhas giradas de 90° em 90° (as do cache: o importador gira 180° em Y); as soldas são refeitas
-- na posição nova. O Attachment de encaixe fica no Handle, no ponto que não se move.
local function stretch(model: Model, handle: BasePart, scale: Vector3)
	local welds: { WeldConstraint } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("WeldConstraint") and d.Enabled then
			d.Enabled = false
			table.insert(welds, d)
		end
	end
	local origin = handle.CFrame
	local function along(direction: Vector3): number
		return math.abs(direction.X) * scale.X + math.abs(direction.Y) * scale.Y + math.abs(direction.Z) * scale.Z
	end
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part == handle then
			continue
		end
		local relative = origin:ToObjectSpace(part.CFrame)
		local rotation = relative.Rotation
		local size = part.Size
		part.Size = Vector3.new(
			size.X * along(rotation.XVector),
			size.Y * along(rotation.YVector),
			size.Z * along(rotation.ZVector)
		)
		part.CFrame = origin * CFrame.new(relative.Position * scale) * rotation
	end
	for _, weld in welds do
		weld.Enabled = true
	end
end

-- Clona `source` (peça validada do cache), escala por `scale` (número; Vector3 = por eixo) e solda em `bodyAttachment`
-- (Attachment RPG_* na peça do corpo). Devolve o Model ainda sem pai.
function EquipmentFitting.mount(
	source: Model,
	attachmentName: string,
	bodyAttachment: Attachment,
	scale: number | Vector3,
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

	local uniform = if typeof(scale) == "number" then scale else (scale.X * scale.Y * scale.Z) ^ (1 / 3) -- tamanho da luz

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
				light.Range = LIGHT_RANGE * uniform
				light.Brightness = LIGHT_BRIGHTNESS
				light.Shadows = false
				light.Parent = part
			end
		end
	end

	if typeof(scale) == "Vector3" then
		stretch(model, handle, scale)
	elseif math.abs(scale - 1) > 1e-4 then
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
