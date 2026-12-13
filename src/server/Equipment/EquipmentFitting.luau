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
local AURA = "Aura" -- Attachment das armas das classes onde nasce a aura (partículas e luz na cor da classe)
local AURA_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

-- Aura da arma (cor da classe): faíscas que sobem devagar e uma luz curta. O Raro solta mais e maiores. Criadas ANTES
-- do ScaleTo (ele escala partículas e luz junto com a peça).
local function addAura(attachment: Attachment, color: Color3, rare: boolean)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "AuraDaArma"
	sparks.Texture = AURA_TEXTURE
	sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.25), color)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, if rare then 0.42 else 0.3),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Lifetime = NumberRange.new(0.6, 1.1)
	sparks.Speed = NumberRange.new(0.3, 1.2)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, 1.5, 0)
	sparks.RotSpeed = NumberRange.new(-90, 90)
	sparks.Rate = if rare then 16 else 8
	sparks.Shape = Enum.ParticleEmitterShape.Sphere
	sparks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	sparks.LockedToPart = false
	sparks.Parent = attachment
	local light = Instance.new("PointLight")
	light.Name = "LuzDaArma"
	light.Color = color
	light.Range = if rare then 7 else 5
	light.Brightness = if rare then 1.4 else 0.9
	light.Shadows = false
	light.Parent = attachment
end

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

	local classGlow = model:GetAttribute(GearVisuals.CLASS_GLOW_ATTR)
	local glowColor: Color3? = if typeof(classGlow) == "Color3" then classGlow else nil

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
		if role == GearVisuals.CLASS_GLOW_ROLE then
			part.Color = glowColor or part.Color
			part.Material = Enum.Material.Neon
			continue
		end
		part.Color = GearVisuals.colorOf(theme, role, rare) or part.Color
		if table.find(theme.glow, role) then
			part.Material = Enum.Material.Neon
		elseif rare and table.find(theme.neon, role) then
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

	local aura = handle:FindFirstChild(AURA)
	if glowColor and aura and aura:IsA("Attachment") then
		addAura(aura, glowColor, rare)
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
	local roles: { [string]: boolean } =
		{ [RARE_STONE] = true, [GearFit.HANDLE] = true, [GearVisuals.CLASS_GLOW_ROLE] = true }
	for _, theme in GearVisuals.themes do
		for role in theme.colors do
			roles[role] = true
		end
	end
	return roles
end

return table.freeze(EquipmentFitting)
