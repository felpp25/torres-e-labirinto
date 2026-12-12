--!strict
-- Lê o corpo do avatar (R15) e diz, para cada categoria de peça (shared/GearFit), onde ela encaixa, em que escala e se
-- encaixa: "ok", "ajustado" (escala presa no limite) ou "incompativel" (com o motivo). Só LÊ o avatar: não mexe no rig
-- nem nas proporções. A única coisa que cria são os Attachments RPG_* nas peças do corpo (`attachmentFor`).
--
-- As juntas do avatar são AnimationConstraint (Avatar Joint Upgrade; Motor6D só em rig antigo, como plano B). A pose de
-- repouso sai das juntas, sem a animação: peça filha = pai × Attachment0 × Attachment1⁻¹ (Motor6D: C0 × C1⁻¹). Os
-- eixos do encaixe são os do personagem em repouso (HumanoidRootPart), vistos de dentro da peça do corpo: a peça
-- encaixa igual em qualquer momento da animação e num corpo com as juntas giradas.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearFit = require(ReplicatedStorage.Shared.GearFit)

local AvatarCompatibility = {}

local MAX_CHAIN = 16 -- peças entre uma parte do corpo e o HumanoidRootPart (R15: no máximo 5)

export type Verdict = "ok" | "ajustado" | "incompativel"

export type Fit = {
	verdict: Verdict,
	reason: string?, -- motivo, quando não é "ok"
	bodyPart: BasePart?,
	anchor: CFrame?, -- ponto de encaixe no espaço da peça do corpo (eixos do personagem em repouso)
	measure: number?, -- a medida do corpo (studs)
	ratio: number?, -- medida ÷ referência
	scale: number?, -- escala que a peça recebe (a razão presa nos limites; por eixo: a média geométrica dos três)
	-- só na medida por eixo (GearFit.perAxis): a medida, a razão e a escala de cada eixo
	measureAxes: Vector3?,
	ratioAxes: Vector3?,
	scaleAxes: Vector3?,
}

type Joint = {
	parent: BasePart,
	point: Vector3, -- o ponto da junta no espaço da peça filha
	parentPoint: Vector3, -- o mesmo ponto, no espaço da peça pai
	rest: CFrame, -- peça filha no espaço da peça pai, em repouso
}

export type Body = {
	character: Model,
	root: BasePart?,
	reason: string?, -- o corpo inteiro não serve (sem Humanoid, não é R15...)
	joints: { [BasePart]: Joint }, -- peça filha -> a junta com a peça de cima
}

local function asPart(instance: Instance?): BasePart?
	if instance and instance:IsA("BasePart") then
		return instance
	end
	return nil
end

-- Tamanho da caixa da peça ao longo de uma direção do espaço dela (direção unitária).
local function span(size: Vector3, direction: Vector3): number
	return math.abs(direction.X) * size.X + math.abs(direction.Y) * size.Y + math.abs(direction.Z) * size.Z
end

local function readJoints(character: Model): { [BasePart]: Joint }
	local joints: { [BasePart]: Joint } = {}
	local legacy: { [BasePart]: Joint } = {}
	for _, d in character:GetDescendants() do
		if d:IsA("AnimationConstraint") then
			local a0, a1 = d.Attachment0, d.Attachment1
			local parent = if a0 then asPart(a0.Parent) else nil
			local child = if a1 then asPart(a1.Parent) else nil
			if a0 and a1 and parent and child then
				joints[child] = {
					parent = parent,
					point = a1.Position,
					parentPoint = a0.Position,
					rest = a0.CFrame * a1.CFrame:Inverse(),
				}
			end
		elseif d:IsA("Motor6D") then
			local parent, child = d.Part0, d.Part1
			if parent and child then
				legacy[child] = {
					parent = parent,
					point = d.C1.Position,
					parentPoint = d.C0.Position,
					rest = d.C0 * d.C1:Inverse(),
				}
			end
		end
	end
	for child, joint in legacy do
		if not joints[child] then
			joints[child] = joint
		end
	end
	return joints
end

function AvatarCompatibility.read(character: Model): Body
	local body: Body = { character = character, root = nil, reason = nil, joints = {} }
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		body.reason = "o personagem não tem Humanoid"
		return body
	end
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		body.reason = "o avatar não é R15"
		return body
	end
	body.root = humanoid.RootPart or asPart(character:FindFirstChild("HumanoidRootPart"))
	if not body.root then
		body.reason = "o personagem não tem HumanoidRootPart"
		return body
	end
	body.joints = readJoints(character)
	return body
end

-- A peça no espaço do HumanoidRootPart, em repouso (nil = não chega na raiz pelas juntas).
local function restFromRoot(body: Body, part: BasePart): CFrame?
	local cf = CFrame.identity
	local current = part
	for _ = 1, MAX_CHAIN do
		if current == body.root then
			return cf
		end
		local joint = body.joints[current]
		if not joint then
			return nil
		end
		cf = joint.rest * cf
		current = joint.parent
	end
	return nil
end

-- Eixos do personagem em repouso vistos de dentro da peça (só a rotação).
local function characterAxes(body: Body, part: BasePart): CFrame?
	local rest = restFromRoot(body, part)
	return if rest then rest.Rotation:Inverse() else nil
end

-- Grossura da peça em volta do eixo vertical do personagem: média da largura (X) e da profundidade (Z).
local function thickness(size: Vector3, axes: CFrame): number
	return (span(size, axes.XVector) + span(size, axes.ZVector)) / 2
end

local function incompatible(reason: string, bodyPart: BasePart?): Fit
	return { verdict = "incompativel", reason = reason, bodyPart = bodyPart }
end

-- Razão presa nos limites: a escala, ou nil se passa dos limites duros.
local function limited(ratio: number, limits: GearFit.Limits): number?
	if ratio < limits.hardMin or ratio > limits.hardMax then
		return nil
	end
	return math.clamp(ratio, limits.min, limits.max)
end

local AXIS_NAMES = { "X", "Y", "Z" }

-- Onde e em que escala uma peça da categoria encaixa neste corpo. `reference` = Attribute Medida da peça no cache
-- (Vector3 na medida por eixo).
function AvatarCompatibility.fit(body: Body, categoryName: string, side: GearFit.Side, reference: number | Vector3): Fit
	local category = GearFit.categories[categoryName]
	if not category then
		return incompatible(`categoria desconhecida: {categoryName}`)
	end
	if body.reason then
		return incompatible(body.reason)
	end
	local partName = category.bodyPart[side]
	local part = asPart(body.character:FindFirstChild(partName))
	if not part then
		return incompatible(`o avatar não tem {partName}`)
	end
	local axes = characterAxes(body, part)
	local joint = body.joints[part]
	if not axes or not joint then
		return incompatible(`{partName} não está ligada ao corpo por juntas`, part)
	end
	local up = axes.YVector

	local point: Vector3
	if category.anchor == "Junta" then
		point = joint.point
	elseif category.anchor == "FaceDeFora" then
		local out = if side == "D" then axes.XVector else -axes.XVector
		point = out * span(part.Size, out) / 2
	else -- EixoDaJuntaDeBaixo
		local belowName = if category.below then category.below[side] else "a peça de baixo"
		local below = asPart(body.character:FindFirstChild(belowName))
		local belowJoint = if below then body.joints[below] else nil
		if not belowJoint or belowJoint.parent ~= part then
			return incompatible(`{partName} não tem junta com {belowName}`, part)
		end
		point = up * belowJoint.parentPoint:Dot(up)
	end
	local anchor = CFrame.new(point) * axes

	-- medida do corpo (número, ou Vector3 na medida por eixo) e o nome de cada uma, para o motivo
	local measure: number | Vector3
	local measured: { string }
	if category.measure == "GrossuraDoPai" or category.measure == "Pe" then
		local parentAxes = characterAxes(body, joint.parent)
		if not parentAxes then
			return incompatible(`{joint.parent.Name} não está ligada ao corpo por juntas`, part)
		end
		if category.measure == "Pe" then
			measure = Vector3.new(
				span(joint.parent.Size, parentAxes.XVector),
				joint.point:Dot(up) + span(part.Size, up) / 2,
				span(part.Size, axes.ZVector)
			)
			measured = {
				`largura de {joint.parent.Name}`,
				`altura da junta de {partName} acima da sola`,
				`comprimento de {partName}`,
			}
		else
			measure = thickness(joint.parent.Size, parentAxes)
			measured = { `grossura de {joint.parent.Name}` }
		end
	elseif category.measure == "Canela" then
		measure = Vector3.new(span(part.Size, axes.XVector), thickness(part.Size, axes), span(part.Size, axes.ZVector))
		measured = { `largura de {partName}`, `grossura de {partName}`, `profundidade de {partName}` }
	else -- ProfundidadeDaPeca
		measure = span(part.Size, axes.ZVector)
		measured = { `profundidade de {partName}` }
	end

	local limits = category.limits
	if typeof(measure) == "Vector3" then
		if typeof(reference) ~= "Vector3" then
			return incompatible("a peça não tem a medida por eixo (Medida tem de ser Vector3)", part)
		end
		local measures = { measure.X, measure.Y, measure.Z }
		local references = { reference.X, reference.Y, reference.Z }
		local ratios: { number } = {}
		local scales: { number } = {}
		local problem: string? = nil
		local clamped: { string } = {}
		for i = 1, 3 do
			if not (references[i] > 0) or not (measures[i] > 0) then
				return incompatible(`medida inválida ({measured[i]})`, part)
			end
			local ratio = measures[i] / references[i]
			ratios[i] = ratio
			local s = limited(ratio, limits)
			if not s then
				problem = problem
					or string.format(
						"corpo %s demais para a peça (%s = %.2f× a referência)",
						if ratio < limits.hardMin then "pequeno" else "grande",
						measured[i],
						ratio
					)
				scales[i] = ratio
			else
				if s ~= ratio then
					table.insert(clamped, string.format("%s %.2f× → %.2f×", AXIS_NAMES[i], ratio, s))
				end
				scales[i] = s
			end
		end
		local fit: Fit = {
			verdict = if problem then "incompativel" elseif #clamped > 0 then "ajustado" else "ok",
			reason = problem or if #clamped > 0 then `escala presa no limite ({table.concat(clamped, ", ")})` else nil,
			bodyPart = part,
			anchor = anchor,
			measureAxes = measure,
			ratioAxes = Vector3.new(ratios[1], ratios[2], ratios[3]),
		}
		if not problem then
			fit.scaleAxes = Vector3.new(scales[1], scales[2], scales[3])
			fit.scale = (scales[1] * scales[2] * scales[3]) ^ (1 / 3)
		end
		return fit
	end

	if typeof(reference) ~= "number" then
		return incompatible("a peça tem medida por eixo numa categoria de medida única", part)
	end
	if not (reference > 0) or not (measure > 0) then
		return incompatible("medida inválida", part)
	end
	local ratio = measure / reference
	local scale = limited(ratio, limits)
	if not scale then
		local fit = incompatible(
			string.format(
				"corpo %s demais para a peça (%s = %.2f× a referência)",
				if ratio < limits.hardMin then "pequeno" else "grande",
				measured[1],
				ratio
			),
			part
		)
		fit.measure, fit.ratio, fit.anchor = measure, ratio, anchor
		return fit
	end
	return {
		verdict = if scale == ratio then "ok" else "ajustado",
		reason = if scale == ratio
			then nil
			else string.format("escala presa no limite (%.2f× → %.2f×)", ratio, scale),
		bodyPart = part,
		anchor = anchor,
		measure = measure,
		ratio = ratio,
		scale = scale,
	}
end

-- Põe (ou atualiza) o Attachment RPG_* da peça do corpo no ponto de encaixe e o devolve.
function AvatarCompatibility.attachmentFor(fit: Fit, name: string): Attachment?
	local part, anchor = fit.bodyPart, fit.anchor
	if not part or not anchor then
		return nil
	end
	local existing = part:FindFirstChild(name)
	local attachment: Attachment
	if existing and existing:IsA("Attachment") then
		attachment = existing
	else
		attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Parent = part
	end
	attachment.CFrame = anchor
	return attachment
end

-- Este objeto do Handle de um acessório o prende na peça do corpo?
local function linksTo(d: Instance, handle: BasePart, part: BasePart, names: { [string]: boolean }): boolean
	if d:IsA("Attachment") then
		return d.Parent == handle and names[d.Name] == true
	elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") then
		return d.Part0 == part or d.Part1 == part
	elseif d:IsA("Constraint") then
		local a0, a1 = d.Attachment0, d.Attachment1
		return (a0 ~= nil and a0.Parent == part) or (a1 ~= nil and a1.Parent == part)
	end
	return false
end

-- Acessórios do avatar presos nesta peça do corpo (mesmo critério do Humanoid:AddAccessory: um Attachment do Handle
-- com o nome de um Attachment da peça, ou uma solda com ela). Roupa em camadas (WrapLayer) não conta: ela cobre o
-- corpo todo e não é "presa" numa peça.
function AvatarCompatibility.accessoriesOn(character: Model, part: BasePart): { Accessory }
	local names: { [string]: boolean } = {}
	for _, child in part:GetChildren() do
		if child:IsA("Attachment") then
			names[child.Name] = true
		end
	end
	local found: { Accessory } = {}
	for _, accessory in character:GetChildren() do
		if not accessory:IsA("Accessory") then
			continue
		end
		local handle = asPart(accessory:FindFirstChild("Handle"))
		if not handle or handle:FindFirstChildOfClass("WrapLayer") then
			continue
		end
		for _, d in handle:GetDescendants() do
			if linksTo(d, handle, part, names) then
				table.insert(found, accessory)
				break
			end
		end
	end
	return found
end

-- Acessórios do avatar deste tipo (ex.: o sapato em camadas do pé esquerdo), presos onde for.
function AvatarCompatibility.accessoriesOfType(character: Model, accessoryType: Enum.AccessoryType): { Accessory }
	local found: { Accessory } = {}
	for _, accessory in character:GetChildren() do
		if accessory:IsA("Accessory") and accessory.AccessoryType == accessoryType then
			table.insert(found, accessory)
		end
	end
	return found
end

return table.freeze(AvatarCompatibility)
