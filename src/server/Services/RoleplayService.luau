--!strict
-- Peças com função das áreas de roleplay do Lobby 1 (BRIEFING-LOBBY1, fase 6). A geometria é do place
-- (scripts/lobby1-arquivo.luau monta o Arquivo Soterrado); aqui só o que reage ao jogador:
-- - Lanternas de Áuren (Models com o Attribute "Lanterna"): acendem e apagam pelo prompt, para todos no servidor;
-- - Estante dos Poceiros (Arquivo Soterrado): uma Tábua dos Poceiros em cada um dos 8 nichos (Attachments "Nicho_n").
--   Cada jogador só vê as que a conta já achou (client/Controllers/ShowcaseController) e lê pelo prompt "Ler" (a mesma
--   janela de quando achou; o servidor confere se a conta tem a Tábua). Decisão do designer de 29/11: "Estante com 8
--   nichos".
-- Os bancos são Seats (sentar não precisa de script).

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local Tablets = require(Shared.Story.Tablets)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local ProgressionService = require(script.Parent.ProgressionService)

local LANTERN_COOLDOWN = 0.4 -- s entre dois cliques na mesma lanterna (anti-spam)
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
	local core = model:FindFirstChild("Luz")
	if core and core:IsA("BasePart") then
		core.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		core.Color = if lit then LIT_COLOR else UNLIT_COLOR
		for _, d in core:GetChildren() do
			if d:IsA("Light") then
				d.Enabled = lit
			end
		end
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
	prompt.ObjectText = "Lanterna de Áuren"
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

function RoleplayService.init() end

function RoleplayService.start()
	local lobby = workspace:FindFirstChild("Lobby1")
	if not lobby then
		return -- place sem o Lobby 1 (ex.: rojo build)
	end
	for _, d in lobby:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("Lanterna") == true then
			setupLantern(d)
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
