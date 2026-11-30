--!strict
-- Peças com função das áreas de roleplay do Lobby 1 (BRIEFING-LOBBY1, fase 6). A geometria é do place
-- (scripts/lobby1-arquivo.luau monta o Arquivo Soterrado; scripts/lobby1-acampamento.luau, o Acampamento dos
-- Exploradores); aqui só o que reage ao jogador:
-- - luzes acendíveis (Models com o Attribute "Lanterna": as Lanternas de Áuren e a fogueira do Acampamento): acendem e
--   apagam pelo prompt, para todos no servidor. A peça "Luz" troca Neon/apagada (cor acesa no Attribute "CorAcesa"),
--   as luzes e partículas do modelo ligam/desligam e as peças com o Attribute "Chama" somem; nome no prompt pelo
--   Attribute "NomeLuz";
-- - portas das casas das Galerias Altas (Model com o Attribute "Porta"): abrem e fecham pelo prompt, para todos; a
--   estante que gira na saída do Túnel dos Ecos (Arquivo Soterrado) é uma porta que fecha sozinha;
-- - inscrições na pedra (peça com Keys.InscriptionAttr: a Parede dos Nomes do Túnel dos Ecos): prompt "Ler"; o texto
--   e a janela são do cliente (client/Controllers/InscriptionController), fixos em Story/Inscriptions;
-- - Quadro de Avisos do Acampamento (Model com Keys.NoticeBoardAttr): prompt "Ler"; a janela é do cliente
--   (client/Controllers/NoticeBoardController), porque os avisos são fixos (Story/Notices) e não há nada a validar;
-- - Estante dos Poceiros (Arquivo Soterrado): uma Tábua dos Poceiros em cada um dos 8 nichos (Attachments "Nicho_n").
--   Cada jogador só vê as que a conta já achou (client/Controllers/ShowcaseController) e lê pelo prompt "Ler" (a mesma
--   janela de quando achou; o servidor confere se a conta tem a Tábua). Decisão do designer de 29/11: "Estante com 8
--   nichos".
-- Os bancos são Seats (sentar não precisa de script).

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")
local TweenService: TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local Inscriptions = require(Shared.Story.Inscriptions)
local Notices = require(Shared.Story.Notices)
local Tablets = require(Shared.Story.Tablets)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local ProgressionService = require(script.Parent.ProgressionService)

local LANTERN_COOLDOWN = 0.4 -- s entre dois cliques na mesma lanterna (anti-spam)
local DOOR_TIME = 0.6 -- s para a porta abrir ou fechar
local DOOR_COOLDOWN = 0.7
local DOOR_CLEARANCE = 9 -- studs da dobradiça: com alguém mais perto, a porta que fecha sozinha espera
local LIT_COLOR = Color3.fromRGB(255, 184, 92) -- a luz de Áuren (#FFB85C)
local UNLIT_COLOR = Color3.fromRGB(70, 58, 48)
local WRITING = Color3.fromRGB(200, 96, 34) -- a escrita da Tábua (igual à da Gruta Esquecida)
local STONE = Color3.fromRGB(200, 192, 218)
local TABLET_SCALE = 0.75 -- cabe no nicho da Estante dos Poceiros (escala 1,5 no lobby)
local PROMPT_DISTANCE = 9

local RoleplayService = {}

-- ------------------------------------------------------------------ Lanternas de Áuren

local function setLantern(model: Model, lit: boolean)
	model:SetAttribute("Acesa", lit)
	for _, d in model:GetDescendants() do
		if d:IsA("Light") or d:IsA("ParticleEmitter") then
			(d :: any).Enabled = lit -- os dois têm Enabled
		elseif d:IsA("BasePart") and d:GetAttribute("Chama") == true then
			d.Transparency = if lit then 0 else 1
		end
	end
	local core = model:FindFirstChild("Luz")
	if core and core:IsA("BasePart") then
		local litColor = core:GetAttribute("CorAcesa")
		core.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		core.Color = if not lit then UNLIT_COLOR elseif typeof(litColor) == "Color3" then litColor else LIT_COLOR
		local prompt = core:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.ActionText = if lit then "Apagar" else "Acender"
		end
	end
end

local function setupLantern(model: Model)
	local core = model:FindFirstChild("Luz")
	if not core or not core:IsA("BasePart") or core:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	local name = model:GetAttribute("NomeLuz")
	prompt.ObjectText = if typeof(name) == "string" then name else "Lanterna de Áuren"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = core
	local last = 0
	prompt.Triggered:Connect(function()
		if os.clock() - last < LANTERN_COOLDOWN then
			return
		end
		last = os.clock()
		setLantern(model, model:GetAttribute("Acesa") == false)
	end)
	setLantern(model, true)
end

-- ------------------------------------------------------------------ Estante dos Poceiros

-- Põe a ORIGEM do modelo guardado (a base da Tábua) em `cframe` (o pivô do cache é o centro da peça)
local function placeTablet(cframe: CFrame, parent: Instance): Model?
	local root = ServerStorage:FindFirstChild("Torre1Modelos")
	local folder = root and root:FindFirstChild("Pecas")
	local template = folder and folder:FindFirstChild("Tabua")
	if not template or not template:IsA("Model") then
		return nil
	end
	local copy = template:Clone()
	local pivot = template:GetPivot()
	copy:ScaleTo(TABLET_SCALE)
	copy:PivotTo(cframe * CFrame.new(pivot.Position * TABLET_SCALE) * pivot.Rotation)
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			if d.Name == "Escrita" then
				d.Material, d.Color = Enum.Material.Neon, WRITING
			else
				d.Material, d.Color = Enum.Material.Rock, STONE
			end
		end
	end
	copy.Parent = parent
	return copy
end

local function onRead(player: Player, tabletId: number)
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile or not PlayerSchema.hasTablet(profile, tabletId) then
		return -- só lê a Tábua que a conta achou
	end
	local payload: Remotes.SecretNoticePayload = { kind = "Tablet", tablet = tabletId, found = #profile.tablets }
	Remotes.get("SecretNotice"):FireClient(player, payload)
end

local function setupShelf(estante: Model)
	local base = estante.PrimaryPart
	if not base then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Tabuas"
	folder.Parent = estante
	for id = 1, Tablets.count do
		local niche = base:FindFirstChild(`Nicho_{id}`)
		if niche and niche:IsA("Attachment") then
			local tablet = placeTablet(niche.WorldCFrame, folder)
			if tablet then
				tablet.Name = `Tabua_{id}`
				tablet:SetAttribute(Keys.TabletDisplayAttr, id)
				tablet.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- chega inteira (o cliente esconde de uma vez)
				local anchor = Instance.new("Part")
				anchor.Name = "Prompt"
				anchor.Size = Vector3.new(2, 2, 1)
				anchor.CFrame = niche.WorldCFrame * CFrame.new(0, 1.6, -0.6)
				anchor.Transparency = 1
				anchor.Anchored = true
				anchor.CanCollide = false
				anchor.CanQuery = false
				anchor.CanTouch = false
				anchor.Parent = tablet
				local prompt = Instance.new("ProximityPrompt")
				prompt.ActionText = "Ler"
				prompt.ObjectText = `{Tablets.title} {id}`
				prompt.HoldDuration = 0
				prompt.MaxActivationDistance = PROMPT_DISTANCE
				prompt.RequiresLineOfSight = false
				prompt.Parent = anchor
				prompt.Triggered:Connect(function(player: Player)
					onRead(player, id)
				end)
			end
		end
	end
end

-- ------------------------------------------------------------------ Portas (Galerias Altas)

-- Alguém (personagem vivo ou não) a menos de `radius` studs de `position`?
local function someoneNear(position: Vector3, radius: number): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and (root.Position - position).Magnitude < radius then
			return true
		end
	end
	return false
end

-- Porta: Model com o Attribute "Porta" = true e o pivô na dobradiça (fechada); gira AnguloAberta graus em y (padrão
-- -100: para dentro da casa) pelo prompt, para todos no servidor (decisão do designer de 29/11: "qualquer um abre").
-- Opcionais: "NomePorta" (texto do prompt; padrão "Porta"), "TextoAbrir" (padrão "Abrir") e "FechaSozinha" (s: fecha
-- sozinha depois disso, quando não há ninguém perto; a estante que gira do Túnel dos Ecos)
local function setupDoor(door: Model)
	local leaf = door.PrimaryPart
	if not leaf or leaf:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local closed = door:GetPivot()
	local angle = door:GetAttribute("AnguloAberta")
	local opened = closed * CFrame.Angles(0, math.rad(if typeof(angle) == "number" then angle else -100), 0)
	local name = door:GetAttribute("NomePorta")
	local openText = door:GetAttribute("TextoAbrir")
	local autoClose = door:GetAttribute("FechaSozinha")
	local openLabel = if typeof(openText) == "string" then openText else "Abrir"
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = openLabel
	prompt.ObjectText = if typeof(name) == "string" then name else "Porta"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = leaf
	local pivot = Instance.new("CFrameValue")
	pivot.Value = closed
	pivot.Changed:Connect(function(value: CFrame)
		door:PivotTo(value)
	end)
	local openedAt = 0 -- quando abriu pela última vez (cada abertura tem o seu relógio de fechar sozinha)
	local function setOpen(open: boolean)
		door:SetAttribute("Aberta", open)
		prompt.ActionText = if open then "Fechar" else openLabel
		local info = TweenInfo.new(DOOR_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(pivot, info, { Value = if open then opened else closed }):Play()
		if open and typeof(autoClose) == "number" then
			local stamp = os.clock()
			openedAt = stamp
			task.delay(autoClose, function()
				-- espera não ter ninguém no caminho dela (a estante passaria por dentro do personagem)
				while openedAt == stamp and door:GetAttribute("Aberta") == true do
					if not someoneNear(closed.Position, DOOR_CLEARANCE) then
						setOpen(false)
						return
					end
					task.wait(1)
				end
			end)
		end
	end
	local last = 0
	prompt.Triggered:Connect(function()
		if os.clock() - last < DOOR_COOLDOWN then
			return
		end
		last = os.clock()
		setOpen(door:GetAttribute("Aberta") ~= true)
	end)
end

-- ------------------------------------------------------------------ Inscrições na pedra

-- Peça com Keys.InscriptionAttr (id em Story/Inscriptions): prompt "Ler"; o texto na pedra e a janela são do cliente
local function setupInscription(part: BasePart)
	local id = part:GetAttribute(Keys.InscriptionAttr)
	local inscription = if typeof(id) == "string" then Inscriptions[id] else nil
	if not inscription or part:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ler"
	prompt.ObjectText = inscription.title
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(Keys.InscriptionAttr, id)
	prompt.Parent = part
end

-- ------------------------------------------------------------------ Quadro de Avisos

local function setupBoard(board: Model)
	local paper = board:FindFirstChild("Bilhetes")
	if not paper or not paper:IsA("BasePart") or paper:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ler"
	prompt.ObjectText = Notices.title
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(Keys.NoticeBoardAttr, true)
	prompt.Parent = paper
end

function RoleplayService.init() end

function RoleplayService.start()
	local lobby = workspace:FindFirstChild("Lobby1")
	if not lobby then
		return -- place sem o Lobby 1 (ex.: rojo build)
	end
	for _, d in lobby:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("Lanterna") == true then
			setupLantern(d)
		elseif d:IsA("Model") and d:GetAttribute(Keys.NoticeBoardAttr) == true then
			setupBoard(d)
		elseif d:IsA("Model") and d:GetAttribute("Porta") == true then
			setupDoor(d)
		elseif d:IsA("BasePart") and d:GetAttribute(Keys.InscriptionAttr) ~= nil then
			setupInscription(d)
		end
	end
	local roleplay = lobby:FindFirstChild("Roleplay")
	local archive = roleplay and roleplay:FindFirstChild("Arquivo Soterrado")
	local estante = archive and archive:FindFirstChild("EstanteDosPoceiros")
	if estante and estante:IsA("Model") then
		setupShelf(estante)
	end
end

return RoleplayService
