--!strict
-- Monta o modelo greybox de um inimigo a partir da definição em Balance/Mobs.
-- Estrutura: HumanoidRootPart (corpo) + Head + "nariz" (mostra para onde ele está virado) + Humanoid.

local CollectionService: CollectionService = game:GetService("CollectionService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Keys = require(Shared.Keys)

local HOVER_HEIGHT = 1.2 -- studs entre a base do corpo e o chão (= maior degrau que o mob consegue subir)
local TELEGRAPH_COLOR = Color3.fromRGB(255, 40, 40) -- o vermelho do aviso (Telegraph.COLOR)

local EnemyFactory = {}

-- Distância do centro do corpo até o chão = size.Y / 2 + HOVER_HEIGHT (o BossService veste o chefão a partir dela).
EnemyFactory.HOVER_HEIGHT = HOVER_HEIGHT

local function weld(root: BasePart, part: BasePart)
	local constraint = Instance.new("WeldConstraint")
	constraint.Part0 = root
	constraint.Part1 = part
	constraint.Parent = part
end

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

-- Veste o corpo (a caixa do código) com um modelo pronto (`template`: chefões em ServerStorage.ChefoesModelos, mobs em
-- ServerStorage.PersonagensModelos), escalado para `modelHeight` (nil = do tamanho dele): as peças do modelo (só
-- aparência, sem colisão nem consulta) ficam presas por Motor6D (Keys.BossVisual.Joint), cada uma na peça "Pai" dela
-- (ou no corpo), girando em volta da "Junta" (Attributes do modelo). A caixa fica invisível, mas continua sendo a
-- colisão e o alvo dos golpes. Grava no modelo o Attribute "Escala" (o cliente escala as poses em studs). Devolve o
-- Highlight do aviso (desligado), ou nil se o modelo não tem peças.
function EnemyFactory.dress(model: Model, template: Model, bodySize: Vector3, modelHeight: number?): Highlight?
	local root = model.PrimaryPart
	if not root then
		return nil
	end
	local copy = template:Clone()
	local scale = 1
	if modelHeight then
		scale = modelHeight / math.max(copy:GetExtentsSize().Y, 0.1)
		copy:ScaleTo(scale) -- escala peças e ossos juntos
	end
	model:SetAttribute("Escala", scale)
	local ground = root.CFrame * CFrame.new(0, -(bodySize.Y / 2 + HOVER_HEIGHT), 0)
	local pivot = copy:GetPivot()
	local pieces: { [string]: BasePart } = {}
	for _, child in copy:GetChildren() do
		if child:IsA("BasePart") then
			local part = child:Clone()
			part.CFrame = ground * pivot:ToObjectSpace(child.CFrame)
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			pieces[child.Name] = part
		end
	end
	copy:Destroy()
	if next(pieces) == nil then
		return nil
	end
	for _, part in pieces do
		local parentName = part:GetAttribute("Pai")
		local joint = part:GetAttribute("Junta")
		local part0: BasePart = if type(parentName) == "string" and pieces[parentName] then pieces[parentName] else root
		-- a junta está no espaço do modelo original: escala junto (em volta do pivô)
		local jointLocal = if typeof(joint) == "Vector3"
			then template:GetPivot():PointToObjectSpace(joint) * scale
			else Vector3.zero
		local jointWorld = ground * CFrame.new(jointLocal)
		local motor = Instance.new("Motor6D")
		motor.Name = Keys.BossVisual.Joint
		motor.Part0 = part0
		motor.Part1 = part
		motor.C0 = part0.CFrame:ToObjectSpace(jointWorld)
		motor.C1 = part.CFrame:ToObjectSpace(jointWorld)
		motor.Parent = part
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Transparency = 1 -- caixa, cabeça, nariz e pernas do greybox
		end
	end
	for _, part in pieces do
		part.Parent = model
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = TELEGRAPH_COLOR
	highlight.FillTransparency = 0.55
	highlight.OutlineColor = TELEGRAPH_COLOR
	highlight.OutlineTransparency = 0.2
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Adornee = model
	highlight.Parent = model
	return highlight
end

-- `statMultiplier` escala a vida (dificuldade do andar). O chamador define o Parent e depois chama setServerOwned.
function EnemyFactory.create(def: Types.MobDef, cframe: CFrame, statMultiplier: number): Model
	local model = Instance.new("Model")
	model.Name = def.displayName

	local root = makePart("HumanoidRootPart", def.size, cframe, def.color)
	root.Parent = model

	local headSize = math.min(def.size.X, def.size.Z) * 0.6
	local headCFrame = cframe * CFrame.new(0, def.size.Y / 2 + headSize / 2, 0)
	local head = makePart("Head", Vector3.one * headSize, headCFrame, def.color)
	head.Massless = true
	head.CanCollide = false
	head.Parent = model
	weld(root, head)

	local noseSize = headSize * 0.35
	local noseCFrame = headCFrame * CFrame.new(0, 0, -(headSize / 2 + noseSize / 2))
	local nose = makePart("Nose", Vector3.one * noseSize, noseCFrame, Color3.fromRGB(30, 30, 30))
	nose.Massless = true
	nose.CanCollide = false
	nose.Parent = model
	weld(root, nose)

	-- "Pernas" só visuais preenchendo o vão entre o corpo e o chão (sem colisão: não travam em degraus).
	local legsSize = Vector3.new(def.size.X * 0.6, HOVER_HEIGHT, def.size.Z * 0.6)
	local legsCFrame = cframe * CFrame.new(0, -(def.size.Y / 2 + HOVER_HEIGHT / 2), 0)
	local legs = makePart("Legs", legsSize, legsCFrame, def.color:Lerp(Color3.new(0, 0, 0), 0.35))
	legs.Massless = true
	legs.CanCollide = false
	legs.Parent = model
	weld(root, legs)

	local humanoid = Instance.new("Humanoid")
	-- R15 sem pernas de verdade: o Humanoid sustenta o HumanoidRootPart HOVER_HEIGHT acima do chão.
	-- Medido em playtest:
	-- - 0: o Humanoid fica preso em Freefall e desliza sem parar (~21 studs/s até cair do mapa);
	-- - o mob só sobe degraus com altura <= HOVER_HEIGHT (0,5 travava na plataforma de spawn, de 1 stud).
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = HOVER_HEIGHT
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = def.health * statMultiplier
	humanoid.Health = humanoid.MaxHealth
	humanoid.WalkSpeed = def.walkSpeed
	humanoid.Parent = model

	model.PrimaryPart = root
	model:SetAttribute("MobId", def.id)
	model:SetAttribute("Defense", def.defense)
	CollectionService:AddTag(model, Keys.Tags.Enemy)
	return model
end

-- A física do inimigo fica com o servidor. Sem isso, o Roblox pode entregá-la ao cliente mais próximo,
-- que poderia manipular a posição do mob. Só funciona depois que o modelo está no workspace.
function EnemyFactory.setServerOwned(model: Model)
	local root = model.PrimaryPart
	if root then
		root:SetNetworkOwner(nil)
	end
end

return table.freeze(EnemyFactory)
