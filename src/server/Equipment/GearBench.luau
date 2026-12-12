--!strict
-- Bancada de corpos do encaixe universal (só no Studio; os comandos ficam no DevService: "GearBench..."). Monta bonecos
-- R15 de pacotes de corpo do catálogo e de escalas extremas do avatar do jogador, numa fila à frente dele
-- (workspace.DevBench), veste com o GearVisualService.dress (o MESMO código dos jogadores), toca as animações padrão
-- do R15 e mede o encaixe (docs/Equipamentos — padrão de produção.md > Bancada).

local AssetService: AssetService = game:GetService("AssetService")
local HttpService: HttpService = game:GetService("HttpService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Gear = require(Shared.Balance.Gear)
local GearFit = require(Shared.GearFit)

local GearVisualService = require(script.Parent.Parent.Services.GearVisualService)

local GearBench = {}

local FOLDER_NAME = "DevBench"
local SPACING = 5 -- studs entre os bonecos
local DISTANCE = 14 -- da fila até o jogador
local ORIGINAL_ATTR = "BancadaMaoOriginal" -- transparência da mão (e do pé) quando o boneco nasceu
local EXTREMITIES = { "LeftHand", "RightHand", "LeftFoot", "RightFoot" }
-- junta do rig onde a peça de âncora "Junta" prende, por peça do corpo
local JOINT_ATTACHMENT: { [string]: string } = {
	LeftHand = "LeftWristRigAttachment",
	RightHand = "RightWristRigAttachment",
	LeftFoot = "LeftAnkleRigAttachment",
	RightFoot = "RightAnkleRigAttachment",
}

type Scales = {
	height: number,
	width: number,
	depth: number,
	head: number,
	bodyType: number,
	proportion: number,
}
type BodySpec = { name: string, bundle: number?, scales: Scales? }

-- Pacotes de corpo (os mesmos da bancada de 08/12) + o avatar do jogador com as escalas nos extremos permitidos.
local BODIES: { BodySpec } = {
	{ name = "Jogador" },
	{
		name = "Pequeno",
		scales = { height = 0.9, width = 0.7, depth = 0.7, head = 0.95, bodyType = 0, proportion = 0 },
	},
	{ name = "Grande", scales = { height = 1.05, width = 1, depth = 1, head = 1, bodyType = 1, proportion = 0 } },
	{
		name = "Esbelto",
		scales = { height = 1.05, width = 0.7, depth = 0.7, head = 0.95, bodyType = 1, proportion = 1 },
	},
	{ name = "Devin", bundle = 986 },
	{ name = "MulherUrbana", bundle = 337 },
	{ name = "Anime", bundle = 146741836652039 },
	{ name = "AnimeSlender", bundle = 1031196 },
	{ name = "Chibi", bundle = 84272500857291 },
	{ name = "Musculo", bundle = 222489361482882 },
	{ name = "Pinguim", bundle = 144984072660676 },
	{ name = "Bloco", bundle = 65611690738797 },
}

-- Animações padrão do R15 (as do script Animate do Roblox).
local ANIMATIONS: { [string]: string } = {
	idle = "rbxassetid://507766388",
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
	jump = "rbxassetid://507765000",
	climb = "rbxassetid://507765644",
	wave = "rbxassetid://507770239",
	point = "rbxassetid://507770453",
	cheer = "rbxassetid://507770677",
	dance = "rbxassetid://507771019",
	dance2 = "rbxassetid://507776043",
	dance3 = "rbxassetid://507777268",
}

local playing: { [Model]: AnimationTrack } = {}

local function folder(): Folder
	local existing = workspace:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = workspace
	return created
end

local function dummies(): { Model }
	local list: { Model } = {}
	for _, child in folder():GetChildren() do
		if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a: Model, b: Model): boolean
		return (a:GetAttribute("Ordem") :: number? or 0) < (b:GetAttribute("Ordem") :: number? or 0)
	end)
	return list
end

local function bundleDescription(bundleId: number): HumanoidDescription
	local details = AssetService:GetBundleDetailsAsync(bundleId)
	for _, item in details.Items do
		if item.Type == "UserOutfit" then
			return Players:GetHumanoidDescriptionFromOutfitIdAsync(item.Id)
		end
	end
	error(`o pacote {bundleId} não tem roupa (UserOutfit)`)
end

local function describe(spec: BodySpec, base: HumanoidDescription): HumanoidDescription
	if spec.bundle then
		return bundleDescription(spec.bundle)
	end
	local description = base:Clone()
	local scales = spec.scales
	if scales then
		description.HeightScale = scales.height
		description.WidthScale = scales.width
		description.DepthScale = scales.depth
		description.HeadScale = scales.head
		description.BodyTypeScale = scales.bodyType
		description.ProportionScale = scales.proportion
	end
	return description
end

-- `shape` troca a forma da peça (variações em teste, GearFit.shapes) sem mexer no catálogo.
local function wearing(defId: string?, rarity: string?, shape: string?): { GearVisualService.Wearing }
	if defId == "none" then
		return {}
	end
	local def = Gear.byId[defId or "LeatherGloves"]
	assert(def, `peça desconhecida: {defId}`)
	if shape then
		assert(GearFit.shapes[shape], `forma desconhecida: {shape}`)
		local copy = table.clone(def)
		copy.model = shape
		def = copy
	end
	local chosen: Types.Rarity = if rarity == "Rare" then "Rare" else "Common"
	return { { def = def, rarity = chosen, slot = def.slot } }
end

type Row = { spec: BodySpec, shape: string? }

-- Monta uma fila de bonecos à frente do jogador (um por linha de `rows`) e veste cada um com `defId` (padrão: as Luvas
-- de Osso), na forma da linha (ou `shape`). Devolve o relatório (JSON).
local function buildRows(player: Player, rows: { Row }, defId: string?, rarity: string?, shape: string?): string
	local character = player.Character
	assert(character, "jogador sem personagem")
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	assert(root and root:IsA("BasePart") and humanoid, "jogador sem personagem")
	GearBench.clear()
	local base = humanoid:GetAppliedDescription()
	local bench = folder()
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local right = forward:Cross(Vector3.yAxis)
	local center = root.Position + forward * DISTANCE
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { bench, character }
	local failures: { string } = {}
	for index, row in rows do
		local spec = row.spec
		local ok, result = pcall(function(): Model
			local description = describe(spec, base)
			return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
		end)
		if not ok then
			table.insert(failures, `{spec.name}: {result}`)
			continue
		end
		local model = result :: Model
		model.Name = if row.shape then `{spec.name}_{row.shape}` else spec.name
		model:SetAttribute("Ordem", index)
		local dummyHumanoid = model:FindFirstChildOfClass("Humanoid")
		local dummyRoot = model:FindFirstChild("HumanoidRootPart")
		if not dummyHumanoid or not dummyRoot or not dummyRoot:IsA("BasePart") then
			model:Destroy()
			table.insert(failures, `{spec.name}: modelo sem Humanoid/HumanoidRootPart`)
			continue
		end
		if not dummyHumanoid:FindFirstChildOfClass("Animator") then
			Instance.new("Animator").Parent = dummyHumanoid
		end
		dummyHumanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and table.find(EXTREMITIES, part.Name) then
				part:SetAttribute(ORIGINAL_ATTR, part.Transparency)
			end
		end
		local offset = (index - (#rows + 1) / 2) * SPACING
		local spot = center + right * offset
		local hit = workspace:Raycast(spot + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), params)
		local ground = if hit then hit.Position.Y else root.Position.Y - 3
		local height = dummyHumanoid.HipHeight + dummyRoot.Size.Y / 2
		dummyRoot.Anchored = true
		-- todos olhando para o lado do jogador, em paralelo (fotos da fila de frente)
		local position = Vector3.new(spot.X, ground + height, spot.Z)
		model:PivotTo(CFrame.lookAt(position, position - forward))
		model.Parent = bench
		model:SetAttribute("Forma", row.shape or shape)
		GearVisualService.dress(model, wearing(defId, rarity, row.shape or shape))
	end
	local report = GearBench.report()
	if #failures > 0 then
		return HttpService:JSONEncode({ falhas = failures, bonecos = HttpService:JSONDecode(report) })
	end
	return report
end

-- Monta a bancada de corpos (todos os BODIES) à frente do jogador e veste com `defId`. Devolve o relatório (JSON).
function GearBench.build(player: Player, defId: string?, rarity: string?, shape: string?): string
	local rows: { Row } = {}
	for _, spec in BODIES do
		table.insert(rows, { spec = spec })
	end
	return buildRows(player, rows, defId, rarity, shape)
end

-- Fila de comparação: uma cópia do avatar do jogador para cada forma de `shapes` (variações da mesma arma lado a
-- lado, na ordem da lista), vestida com `defId` trocando a forma. Devolve o relatório (JSON).
function GearBench.lineup(player: Player, shapes: { string }, defId: string?, rarity: string?): string
	local rows: { Row } = {}
	for _, shape in shapes do
		table.insert(rows, { spec = BODIES[1], shape = shape })
	end
	return buildRows(player, rows, defId, rarity)
end

-- Veste de novo todos os bonecos ("none" = tira tudo).
function GearBench.dress(defId: string?, rarity: string?, shape: string?): string
	for _, model in dummies() do
		GearVisualService.dress(model, wearing(defId, rarity, shape))
	end
	return GearBench.report()
end

-- Toca uma animação padrão em todos ("stop" = para). Devolve as que falharam ao carregar.
function GearBench.play(name: string, speed: number?): string
	local problems: { string } = {}
	for model, track in playing do
		track:Stop(0)
		playing[model] = nil
	end
	if name == "stop" then
		-- o Animator deixa a última pose nas juntas: volta ao repouso para medir o giro sem pose
		for _, model in dummies() do
			for _, joint in model:GetDescendants() do
				if joint:IsA("AnimationConstraint") or joint:IsA("Motor6D") then
					-- as duas classes têm Transform (o verificador não junta a união)
					(joint :: any).Transform = CFrame.identity
				end
			end
		end
		return "parado (juntas em repouso)"
	end
	local id = ANIMATIONS[name]
	assert(id, `animação desconhecida: {name}`)
	for _, model in dummies() do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
		if not animator then
			table.insert(problems, `{model.Name}: sem Animator`)
			continue
		end
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local ok, track = pcall(function(): AnimationTrack
			return animator:LoadAnimation(animation)
		end)
		if not ok then
			table.insert(problems, `{model.Name}: {track}`)
			continue
		end
		local loaded = track :: AnimationTrack
		loaded.Looped = true
		loaded:Play(0.1, 1, speed or 1)
		playing[model] = loaded
	end
	return if #problems == 0 then `tocando {name}` else table.concat(problems, "\n")
end

local function jointKind(model: Model): string
	for _, d in model:GetDescendants() do
		if d:IsA("AnimationConstraint") then
			return "AnimationConstraint"
		end
	end
	return "Motor6D"
end

local function round(value: number, places: number): number
	local factor = 10 ^ places
	return math.round(value * factor) / factor
end

local function sizeText(part: Instance?): string?
	if part and part:IsA("BasePart") then
		return string.format("%.2f × %.2f × %.2f", part.Size.X, part.Size.Y, part.Size.Z)
	end
	return nil
end

-- Medidas de cada boneco: juntas, mão e antebraço, veredito de cada peça, erro do ponto de encaixe (ponto da peça ×
-- ponto RPG_* do corpo × junta do pulso), giro da peça em relação ao corpo, mãos e acessórios.
function GearBench.report(): string
	local rows = {}
	for _, model in dummies() do
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local results = model:GetAttribute("EncaixeVeredito")
		local pieceRows = {}
		local maxPointError, maxJointError, maxAngle = 0, 0, 0
		local soleGaps: { [string]: number } = {}
		for _, piece in model:GetChildren() do
			if piece.Name ~= "EquipamentoVisual" or not piece:IsA("Model") then
				continue
			end
			local handle = piece.PrimaryPart
			local categoryName = piece:GetAttribute(GearFit.ATTR_CATEGORY)
			local side = piece:GetAttribute(GearFit.ATTR_SIDE)
			local category = if typeof(categoryName) == "string" then GearFit.categories[categoryName] else nil
			if not handle or not category or (side ~= "E" and side ~= "D") then
				continue
			end
			local sideName: GearFit.Side = side
			local attachmentName = category.attachment[sideName]
			local bodyPart = model:FindFirstChild(category.bodyPart[sideName])
			local gearPoint = handle:FindFirstChild(attachmentName)
			local bodyPoint = if bodyPart then bodyPart:FindFirstChild(attachmentName) else nil
			if gearPoint and gearPoint:IsA("Attachment") and bodyPoint and bodyPoint:IsA("Attachment") then
				maxPointError = math.max(maxPointError, (gearPoint.WorldPosition - bodyPoint.WorldPosition).Magnitude)
				local jointName = if bodyPart then JOINT_ATTACHMENT[bodyPart.Name] else nil
				if category.anchor == "Junta" and bodyPart and jointName then
					-- luva e bota prendem na junta (pulso, tornozelo): o ponto RPG_* tem de estar em cima dela
					local rigPoint = bodyPart:FindFirstChild(jointName)
					if rigPoint and rigPoint:IsA("Attachment") then
						local distance = (rigPoint.WorldPosition - bodyPoint.WorldPosition).Magnitude
						maxJointError = math.max(maxJointError, distance)
					end
				end
				if categoryName == "Bota" and bodyPart and bodyPart:IsA("BasePart") then
					-- a sola tem de ficar no fundo da caixa do pé (o chão do personagem parado)
					local box, extents = piece:GetBoundingBox() -- eixos do Handle: os do personagem parado
					local bottom = box.Position.Y - extents.Y / 2
					local footBottom = (bodyPart.CFrame * Vector3.new(0, -bodyPart.Size.Y / 2, 0)).Y
					soleGaps[`{categoryName}_{side}`] = round(bottom - footBottom, 3)
				end
				if root then
					local relative = root.CFrame.Rotation:ToObjectSpace(gearPoint.WorldCFrame.Rotation)
					local _, angle = relative:ToAxisAngle()
					maxAngle = math.max(maxAngle, math.deg(angle))
				end
			end
			local axes = piece:GetAttribute("EscalaEixos")
			local scaleText = if typeof(axes) == "Vector3"
				then string.format("x(%.2f, %.2f, %.2f)", axes.X, axes.Y, axes.Z)
				else `x{round(piece:GetAttribute("Escala") :: number? or 0, 3)}`
			table.insert(pieceRows, `{categoryName}_{side} {scaleText}`)
		end
		local hands = {}
		for _, handName in EXTREMITIES do
			local hand = model:FindFirstChild(handName)
			if hand and hand:IsA("BasePart") then
				table.insert(hands, `{handName}={round(hand.Transparency, 2)}/{hand:GetAttribute(ORIGINAL_ATTR)}`)
			end
		end
		local accessories, hidden = 0, {}
		for _, child in model:GetChildren() do
			if child:IsA("Accessory") then
				accessories += 1
				local handle = child:FindFirstChild("Handle")
				if handle and handle:IsA("BasePart") and handle.Transparency >= 1 then
					table.insert(hidden, child.Name)
				end
			end
		end
		local rpg = 0
		for _, d in model:GetDescendants() do
			if d:IsA("Attachment") and string.sub(d.Name, 1, 4) == "RPG_" then
				rpg += 1
			end
		end
		table.insert(rows, {
			nome = model.Name,
			juntas = jointKind(model),
			mao = sizeText(model:FindFirstChild("RightHand")),
			antebraco = sizeText(model:FindFirstChild("RightLowerArm")),
			pe = sizeText(model:FindFirstChild("RightFoot")),
			canela = sizeText(model:FindFirstChild("RightLowerLeg")),
			solaAcimaDoPe = soleGaps,
			pecas = pieceRows,
			veredito = if typeof(results) == "string" then HttpService:JSONDecode(results) else nil,
			erroPontoPeca = round(maxPointError, 5),
			erroPontoJunta = round(maxJointError, 5),
			giroGraus = round(maxAngle, 2),
			maos = hands,
			acessorios = accessories,
			escondidos = hidden,
			pontosRPG = rpg,
		})
	end
	return HttpService:JSONEncode(rows)
end

function GearBench.clear()
	for model, track in playing do
		track:Stop(0)
		playing[model] = nil
	end
	local existing = workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end
end

return GearBench
