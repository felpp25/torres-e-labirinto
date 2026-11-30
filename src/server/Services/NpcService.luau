--!strict
-- NPCs do lobby (GDD > Missão e história): o Observador (Crônicas), Ariadne, Brokk e Tanu (missão). Montados por código
-- em workspace.Lobby.Npcs com os modelos do place (ServerStorage: Observador do Tripo; Ariadne, Brokk e Tanu com as
-- texturas próprias) ou, sem eles, em greybox; cada um com um ProximityPrompt "Falar" (tecla F, como os balcões).
-- Falar é validado aqui (vivo, fora da torre, perto, sem spam); o StoryService ou o MissionService decide o que
-- mostrar e já conta o progresso; o cliente só mostra a conversa (Remote NpcDialogue).
-- O "!" em cima de quem tem algo novo é do cliente (lê os Attributes da história e da missão).

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local PlaceLabel = require(Shared.PlaceLabel)
local Remotes = require(Shared.Remotes)
local Npcs = require(Shared.Story.Npcs)

local StoryService = require(script.Parent.StoryService)
local MissionService = require(script.Parent.MissionService)

local PROMPT_RANGE = 8 -- studs
local TALK_TOLERANCE = 4 -- studs a mais na validação (rede)
local TALK_COOLDOWN = 0.5 -- s entre conversas do mesmo jogador
local PROMPT_NAME = "NpcPrompt"
local LOOK_AT = Vector3.new(0, 0, 80) -- os NPCs olham para o spawn do lobby (fora os de FACINGS)

-- Onde cada um fica no Lobby 1 (chão em y = 0; GDD > Lobby e loja). Tanu e Brokk na frente dos prédios da Loja do
-- Tanu e da Forja de Cristal (Mercado das Raízes, LobbyService), do lado OPOSTO ao de quem chega (pela nave, a
-- noroeste) e a ~13 e ~7 studs do balcão: quem chega fica mais perto do balcão, e o F abre a janela, não a conversa.
-- Tanu do outro lado da porta da loja; Brokk do lado leste da bigorna (a fornalha fica a oeste). Ariadne ao pé da
-- coluna L3, do lado da avenida, perto do portão da Torre 2 (designer, 28/11: "no lugar do meu boneco"; antes no meio
-- da avenida, em 12, 0, 0); o chão ali é o Terrain, em y -0,45. De costas para a rocha da base da coluna (designer,
-- 30/11): a trança encosta nela e o rosto vai para a avenida (FACINGS). O Observador ao pé do Altar do Coração.
local POSITIONS: { [string]: Vector3 } = {
	Tanu = Vector3.new(188.5, 0, 157),
	Brokk = Vector3.new(161.5, 0, 189),
	Ariadne = Vector3.new(21.96, -0.45, 11.71),
	Observer = Vector3.new(-14, 0, -72),
}
-- Para onde olha quem NÃO olha para o spawn (LOOK_AT). Ariadne: a normal da face da rocha atrás dela (medida por raio)
local FACINGS: { [string]: Vector3 } = {
	Ariadne = Vector3.new(-0.802, 0, -0.597),
}

local NpcService = {}

local lastTalkAt: { [Player]: number } = {}

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function ball(name: string, diameter: number, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = makePart(name, Vector3.one * diameter, cframe, color, parent)
	part.Shape = Enum.PartType.Ball
	return part
end

local function nameTag(head: BasePart, def: Npcs.NpcDef)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(200, 50)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 60
	gui.Parent = head
	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromScale(1, 0.68)
	name.BackgroundTransparency = 1
	name.Text = def.displayName
	name.TextColor3 = def.color
	name.TextStrokeTransparency = 0.2
	name.TextScaled = true
	name.FontFace = PlaceLabel.TITLE_FACE
	name.Parent = gui
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.32)
	title.Position = UDim2.fromScale(0, 0.68)
	title.BackgroundTransparency = 1
	title.Text = def.title
	title.TextColor3 = Color3.fromRGB(220, 220, 230)
	title.TextStrokeTransparency = 0.3
	title.TextScaled = true
	title.Font = Enum.Font.GothamMedium
	title.Parent = gui
end

-- Pessoa greybox: pernas, corpo e cabeça. `scale` < 1 = mais baixo (Brokk). Devolve o corpo e a cabeça.
local function person(
	model: Model,
	base: CFrame,
	scale: number,
	width: number,
	bodyColor: Color3,
	legColor: Color3,
	skin: Color3
): (Part, Part)
	local legH = 2 * scale
	local bodyH = 2.6 * scale
	makePart("Legs", Vector3.new(1.6 * width, legH, 1), base * CFrame.new(0, legH / 2, 0), legColor, model)
	local body = makePart(
		"Body",
		Vector3.new(2.2 * width, bodyH, 1.2 * width),
		base * CFrame.new(0, legH + bodyH / 2, 0),
		bodyColor,
		model
	)
	body.CanCollide = true
	local head = ball("Head", 1.5, base * CFrame.new(0, legH + bodyH + 0.75, 0), skin, model)
	return body, head
end

local MANA = Color3.fromRGB(90, 220, 255) -- ciano da Mana: olhos, faíscas e luz do Observador
local OBSERVER_FLOAT = 0.8 -- o Observador flutua um pouco acima do chão

-- Anel da Fenda no chão, faíscas de Mana em volta e a luz ciano no capuz (o modelo novo e o greybox usam os mesmos).
local function observerEffects(model: Model, base: CFrame, body: BasePart, head: BasePart)
	local ring = makePart(
		"Ring",
		Vector3.new(0.1, 5, 5),
		base * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(150, 70, 230),
		model
	)
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.5
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(MANA)
	sparks.LightEmission = 1
	sparks.Rate = 6
	sparks.Lifetime = NumberRange.new(1.5, 2.5)
	sparks.Speed = NumberRange.new(0.3, 0.8)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new(0.15)
	sparks.Parent = body
	local light = Instance.new("PointLight")
	light.Color = MANA
	light.Range = 10
	light.Brightness = 1.5
	light.Parent = head
end

-- O Observador com o modelo do designer: ServerStorage.Lobby1Modelos.Observador (gerado no Tripo, reduzido no Blender;
-- montado por scripts/lobby1-observador.luau). As peças do modelo estão com a origem no chão e a frente em -z. Devolve
-- nil se o modelo não existe no place (ex.: place gerado pelo rojo build): aí vale o greybox.
local function observerFromModel(model: Model, base: CFrame): (BasePart?, BasePart?)
	local storage = ServerStorage:FindFirstChild("Lobby1Modelos")
	local template = storage and storage:FindFirstChild("Observador")
	if not template or not template:IsA("Model") then
		return nil, nil
	end
	local float = base * CFrame.new(0, OBSERVER_FLOAT, 0)
	for _, child in template:GetChildren() do
		if child:IsA("BasePart") then
			local part = child:Clone()
			part.CFrame = float * child.CFrame
			part.Anchored = true
			part.Parent = model
		end
	end
	local head = model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil, nil
	end
	-- colisão simples e invisível (a malha tem a capa aberta: a colisão dela seria larga demais); o prompt fica nela
	local body = makePart("Body", Vector3.new(2.4, 6.6, 1.8), float * CFrame.new(0, 3.3, 0), Color3.new(), model)
	body.Transparency = 1
	body.CanCollide = true
	return body, head
end

local HEAD_ABOVE_BONE = 0.35 -- o osso da cabeça fica na base do crânio; a "Head" vai no meio do rosto
local BODY_MAX_WIDTH = 2.2 -- colisão no tronco (os braços abertos da pose A ficam de fora)
local BODY_MAX_DEPTH = 1.6

-- NPC com o modelo texturizado (malha do Tripo com esqueleto, texturas próprias): ServerStorage.PersonagensModelos.<nome>
-- (montado por scripts/personagens-modelos.luau; pivô no chão, frente em -z). Cria a "Head" invisível no osso da cabeça
-- (o nome, o "!" e a câmera da conversa usam ela) e a colisão simples onde fica o prompt. Devolve nil se o modelo não
-- existe no place (ex.: place gerado pelo rojo build): aí vale o greybox.
local function characterFromModel(model: Model, base: CFrame, name: string): (BasePart?, BasePart?)
	local storage = ServerStorage:FindFirstChild("PersonagensModelos")
	local template = storage and storage:FindFirstChild(name)
	if not template or not template:IsA("Model") then
		return nil, nil
	end
	local size = template:GetExtentsSize() -- no molde (pivô no chão, eixos do NPC)
	local copy = template:Clone()
	copy:PivotTo(base)
	local headBone: Bone? = nil
	for _, child in copy:GetChildren() do
		if child:IsA("BasePart") then
			child.Anchored = true
			child.CanCollide = false
			child.CanTouch = false
			child.Parent = model
			for _, bone in child:GetDescendants() do
				if bone:IsA("Bone") and (bone.Name == "Head" or bone.Name == "mixamorig:Head") then
					headBone = bone
				end
			end
		end
	end
	copy:Destroy()
	if not headBone then
		return nil, nil
	end
	local height = size.Y
	local body = makePart(
		"Body",
		Vector3.new(math.min(size.X, BODY_MAX_WIDTH), height, math.min(size.Z, BODY_MAX_DEPTH)),
		base * CFrame.new(0, height / 2, 0),
		Color3.new(),
		model
	)
	body.Transparency = 1
	body.CanCollide = true
	local headAt = headBone.WorldPosition + Vector3.new(0, HEAD_ABOVE_BONE, 0)
	local head = makePart("Head", Vector3.one, base.Rotation + headAt, Color3.new(), model)
	head.Transparency = 1
	head.CanQuery = false
	return body, head
end

-- Usa o modelo texturizado quando existe; senão, o greybox do `fallback`.
local function withModel(
	name: string,
	fallback: (model: Model, base: CFrame) -> (BasePart, BasePart)
): (model: Model, base: CFrame) -> (BasePart, BasePart)
	return function(model: Model, base: CFrame): (BasePart, BasePart)
		local body, head = characterFromModel(model, base, name)
		if body and head then
			return body, head
		end
		model:ClearAllChildren()
		return fallback(model, base)
	end
end

local BUILDERS: { [string]: (model: Model, base: CFrame) -> (BasePart, BasePart) } = {
	-- Túnica branca e dourada; o carretel de fio vermelho do mito na mão.
	Ariadne = withModel("Ariadne", function(model: Model, base: CFrame): (Part, Part)
		local body, head = person(
			model,
			base,
			1,
			1,
			Color3.fromRGB(235, 228, 205),
			Color3.fromRGB(200, 170, 90),
			Color3.fromRGB(225, 185, 150)
		)
		makePart(
			"Hair",
			Vector3.new(1.6, 1.4, 0.6),
			head.CFrame * CFrame.new(0, 0.1, 0.55),
			Color3.fromRGB(80, 50, 30),
			model
		)
		local spool = makePart(
			"Spool",
			Vector3.new(0.6, 0.6, 0.6),
			body.CFrame * CFrame.new(1.4, -0.4, -0.4),
			Color3.fromRGB(200, 40, 40),
			model
		)
		spool.Shape = Enum.PartType.Cylinder
		return body, head
	end),
	-- Anão: baixo e largo, barba ruiva e avental de couro.
	Brokk = withModel("Brokk", function(model: Model, base: CFrame): (Part, Part)
		local body, head = person(
			model,
			base,
			0.75,
			1.3,
			Color3.fromRGB(95, 70, 50),
			Color3.fromRGB(60, 50, 45),
			Color3.fromRGB(215, 170, 135)
		)
		makePart(
			"Beard",
			Vector3.new(1.2, 1.1, 0.4),
			head.CFrame * CFrame.new(0, -0.6, -0.6),
			Color3.fromRGB(190, 80, 30),
			model
		)
		makePart(
			"Apron",
			Vector3.new(1.8, 1.6, 0.2),
			body.CFrame * CFrame.new(0, -0.1, -1.0),
			Color3.fromRGB(70, 45, 30),
			model
		)
		return body, head
	end),
	-- Tanuki: corpo marrom redondo, máscara escura nos olhos, orelhas e chapéu de palha.
	Tanu = withModel("Tanu", function(model: Model, base: CFrame): (Part, Part)
		local brown = Color3.fromRGB(140, 100, 65)
		local body, head = person(model, base, 0.9, 1.2, brown, Color3.fromRGB(70, 50, 35), brown)
		makePart(
			"Belly",
			Vector3.new(1.6, 1.6, 0.2),
			body.CFrame * CFrame.new(0, -0.2, -0.75),
			Color3.fromRGB(215, 190, 150),
			model
		)
		makePart(
			"Mask",
			Vector3.new(1.3, 0.4, 0.2),
			head.CFrame * CFrame.new(0, 0.1, -0.7),
			Color3.fromRGB(35, 25, 20),
			model
		)
		makePart(
			"EarL",
			Vector3.new(0.4, 0.4, 0.3),
			head.CFrame * CFrame.new(-0.55, 0.75, 0),
			Color3.fromRGB(70, 50, 35),
			model
		)
		makePart(
			"EarR",
			Vector3.new(0.4, 0.4, 0.3),
			head.CFrame * CFrame.new(0.55, 0.75, 0),
			Color3.fromRGB(70, 50, 35),
			model
		)
		local hat = makePart(
			"Hat",
			Vector3.new(0.3, 2.6, 2.6),
			head.CFrame * CFrame.new(0, 0.85, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(215, 180, 110),
			model
		)
		hat.Shape = Enum.PartType.Cylinder
		return body, head
	end),
	-- Manto longo e capuz com o rosto na sombra, olhos de Mana (ciano), partículas e um anel da Fenda (roxo) no chão.
	-- Flutua um pouco acima do chão. Com o modelo do designer no place, usa ele; senão, o greybox abaixo.
	Observer = function(model: Model, base: CFrame): (BasePart, BasePart)
		local modelBody, modelHead = observerFromModel(model, base)
		if modelBody and modelHead then
			observerEffects(model, base, modelBody, modelHead)
			return modelBody, modelHead
		end
		local cloak = Color3.fromRGB(22, 20, 40)
		local float = base * CFrame.new(0, 1, 0)
		local robe = makePart("Body", Vector3.new(2.6, 5, 1.8), float * CFrame.new(0, 2.5, 0), cloak, model)
		robe.Material = Enum.Material.Fabric
		robe.CanCollide = true
		local hood = ball("Head", 2.1, float * CFrame.new(0, 5.6, 0), cloak, model)
		hood.Material = Enum.Material.Fabric
		makePart(
			"Face",
			Vector3.new(1.3, 1.1, 0.2),
			hood.CFrame * CFrame.new(0, -0.05, -0.95),
			Color3.new(0, 0, 0),
			model
		)
		for _, x in { -0.3, 0.3 } do
			local eye = ball("Eye", 0.25, hood.CFrame * CFrame.new(x, 0.05, -1.08), MANA, model)
			eye.Material = Enum.Material.Neon
		end
		for index, offset in { Vector3.new(-2.2, 4.2, 0), Vector3.new(2.2, 3.4, 0.6) } do
			local orb = ball(`Orb{index}`, 0.45, float * CFrame.new(offset), MANA, model)
			orb.Material = Enum.Material.Neon
		end
		observerEffects(model, base, robe, hood)
		return robe, hood
	end,
}

local function isNear(player: Player, position: Vector3, range: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local flat = Vector3.new(root.Position.X - position.X, 0, root.Position.Z - position.Z)
	return flat.Magnitude <= range and math.abs(root.Position.Y - position.Y) < 12
end

local function onTalk(player: Player, npcId: string)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or player:GetAttribute(Keys.InRunAttr) == true then
		return
	end
	local position = POSITIONS[npcId]
	if not position or not isNear(player, position, PROMPT_RANGE + TALK_TOLERANCE) then
		return
	end
	local now = os.clock()
	if now - (lastTalkAt[player] or 0) < TALK_COOLDOWN then
		return
	end
	lastTalkAt[player] = now
	local payload: Remotes.NpcDialoguePayload? = if npcId == "Observer"
		then StoryService.talk(player)
		else MissionService.talk(player, npcId)
	if payload then
		Remotes.get("NpcDialogue"):FireClient(player, payload)
	end
end

local function build()
	local lobby = workspace:FindFirstChild("Lobby")
	assert(lobby, "NpcService: o lobby precisa existir antes (LobbyService.init)")
	local folder = Instance.new("Folder")
	folder.Name = "Npcs"
	folder.Parent = lobby
	for _, def in Npcs.list do
		local position = POSITIONS[def.id]
		local builder = BUILDERS[def.id]
		assert(position and builder, `NpcService: falta posição ou modelo para {def.id}`)
		local model = Instance.new("Model")
		model.Name = def.id
		model:SetAttribute("NpcId", def.id)
		local direction = FACINGS[def.id]
		local facing = if direction then position + direction else Vector3.new(LOOK_AT.X, position.Y, LOOK_AT.Z)
		local base = CFrame.lookAt(position, facing)
		local body, head = builder(model, base)
		model.PrimaryPart = body
		nameTag(head, def)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = PROMPT_NAME
		prompt.ActionText = "Falar"
		prompt.ObjectText = def.displayName
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = PROMPT_RANGE
		prompt.RequiresLineOfSight = false
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.GamepadKeyCode = Enum.KeyCode.DPadUp
		prompt.Parent = body
		local npcId = def.id
		prompt.Triggered:Connect(function(player: Player)
			onTalk(player, npcId)
		end)
		model.Parent = folder
	end
end

function NpcService.init()
	build()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastTalkAt[player] = nil
	end)
end

function NpcService.start() end

return NpcService
