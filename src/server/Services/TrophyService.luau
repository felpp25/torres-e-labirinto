--!strict
-- Troféus da conta (Balance/Trophies; decisão do designer de 28/11: a Picareta do Último Poço é troféu da conta,
-- exposto no lobby). Quando o chefão cai (RunSessionService):
-- 1. o Observador fala a legenda da torre para o grupo (Remote Narration);
-- 2. o troféu cai onde o chefão caiu, deitado no chão e brilhando. Cada participante com direito ao prêmio do chefão
--    pega o seu chegando perto (ou pelo prompt), uma vez por conta; salva na hora. O grupo tem
--    Run.towerCompleteDelay s antes da volta ao lobby;
-- 3. no lobby, um pedestal de pedra na frente do Marco dos Recordes mostra o troféu SÓ para quem tem (o modelo é de
--    todos; o client/Controllers/ShowcaseController esconde de quem não tem, pelo Attribute Keys.TrophiesAttr).
-- O servidor confere tudo: participante, com direito, vivo e perto.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local Trophies = require(Shared.Balance.Trophies)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local DataService = require(script.Parent.DataService)
local ProgressionService = require(script.Parent.ProgressionService)

local STONE = Color3.fromRGB(200, 192, 218)
local WOOD = Color3.fromRGB(104, 74, 52)
local AUREN_METAL = Color3.fromRGB(140, 122, 78)
local GLOW = Color3.fromRGB(255, 184, 92) -- o dourado de Áuren (#FFB85C)
local CHECK_INTERVAL = 0.2

type Drop = {
	run: RunRegistry.Run,
	def: Trophies.TrophyDef,
	model: Model,
	position: Vector3,
	eligible: { [Player]: boolean },
	taken: { [Player]: boolean },
}

local TrophyService = {}

local drops: { Drop } = {}

local function trophiesText(profile: PlayerSchema.Profile): string
	return table.concat(profile.trophies, ",")
end

-- Troféus da conta para o cliente (Keys.TrophiesAttr: "Picareta")
function TrophyService.publish(player: Player)
	local profile = ProgressionService.getLoadedProfile(player)
	player:SetAttribute(Keys.TrophiesAttr, if profile then trophiesText(profile) else "")
end

-- Põe a ORIGEM do modelo guardado (a ponta de baixo do cabo) em `cframe` (o pivô do cache é o centro da peça)
local function placeModel(name: string, cframe: CFrame, parent: Instance): Model?
	local root = ServerStorage:FindFirstChild("Torre1Modelos")
	local folder = root and root:FindFirstChild("Pecas")
	local template = folder and folder:FindFirstChild(name)
	if not template or not template:IsA("Model") then
		return nil
	end
	local copy = template:Clone()
	local pivot = template:GetPivot()
	copy:PivotTo(cframe * CFrame.new(pivot.Position) * pivot.Rotation)
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = true
			local metal = d.Name == "Ferro"
			d.Material = if metal then Enum.Material.Metal else Enum.Material.Wood
			d.Color = if metal then AUREN_METAL else WOOD
		end
	end
	copy.Parent = parent
	return copy
end

local function glow(parent: BasePart, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = GLOW
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(GLOW)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(1, 2)
	sparks.Speed = NumberRange.new(0.5, 1.5)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 6
	sparks.Parent = parent
end

local function holder(name: string, cframe: CFrame, size: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
	return p
end

local function aliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- O jogador pega o troféu do chão: guarda na conta (uma vez) e avisa
local function take(drop: Drop, player: Player)
	if drop.taken[player] or not drop.eligible[player] or not drop.run.active then
		return
	end
	if not RunRegistry.isMember(drop.run, player) then
		return
	end
	local root = aliveRoot(player)
	if not root or (root.Position - drop.position).Magnitude > Trophies.promptDistance + 4 then
		return
	end
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return
	end
	drop.taken[player] = true
	local new = PlayerSchema.addTrophy(profile, drop.def.id)
	TrophyService.publish(player)
	if new then
		DataService.requestSave(player) -- troféu da conta: não espera o autosave
		print(`[Troféu] {player.Name} pegou a {drop.def.displayName}`)
	end
	local payload: Remotes.SecretNoticePayload = { kind = if new then "Trophy" else "Taken", trophy = drop.def.id }
	Remotes.get("SecretNotice"):FireClient(player, payload)
end

-- O chefão da torre `towerId` caiu em `position`: legenda do Observador e o troféu no chão. `eligible` = quem tem
-- direito ao prêmio do chefão (o RunSessionService decide).
function TrophyService.onBossDefeated(run: RunRegistry.Run, towerId: number, position: Vector3, eligible: { Player })
	local def = Trophies.byTower[towerId]
	if not def then
		return
	end
	if def.narration then
		local payload: Remotes.NarrationPayload = { dialogue = def.narration }
		for _, player in run.members do
			Remotes.get("Narration"):FireClient(player, payload)
		end
	end
	-- no chão embaixo de onde ele caiu (o corpo do chefão flutua; o Terrain da arena está embaixo)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(position + Vector3.new(0, 5, 0), Vector3.new(0, -80, 0), params)
	local ground = if hit then hit.Position else position
	local model = Instance.new("Model")
	model.Name = "Trofeu_" .. def.id
	model.Parent = run.folder
	-- deitada no chão, com o ferro aberto: cravada em pé, vista de lado, o ferro fino sumia (a câmera olha de cima)
	local stand = CFrame.new(ground + Vector3.new(0, 0.3, 0))
		* CFrame.Angles(0, math.rad(35), 0)
		* CFrame.Angles(-math.pi / 2 + math.rad(4), 0, 0)
		* CFrame.new(0, -3, 0) -- o meio do cabo no ponto onde o chefão caiu
	placeModel(def.model, stand, model)
	local anchor = holder("Brilho", CFrame.new(ground + Vector3.new(0, 4, 0)), Vector3.new(4, 7, 4), model)
	glow(anchor, 18, 1.6)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pegar"
	prompt.ObjectText = def.displayName
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Trophies.promptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	local drop: Drop = {
		run = run,
		def = def,
		model = model,
		position = ground,
		eligible = {},
		taken = {},
	}
	for _, player in eligible do
		drop.eligible[player] = true
	end
	prompt.Triggered:Connect(function(player: Player)
		take(drop, player)
	end)
	table.insert(drops, drop)
end

-- Pedestais do lobby (um por troféu): de todos; o troféu em cima só aparece para quem tem (ShowcaseController)
local function buildDisplays()
	local lobby = workspace:WaitForChild("Lobby", 30) -- criado pelo LobbyService
	if not lobby then
		warn("[Troféu] sem workspace.Lobby: os pedestais não foram montados")
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Trofeus"
	folder.Parent = lobby
	for _, def in Trophies.list do
		local base = CFrame.lookAt(def.display, def.display + def.displayFacing)
		local pedestal = Instance.new("Part")
		pedestal.Name = "Pedestal_" .. def.id
		pedestal.Size = Vector3.new(3.2, 1.4, 3.2)
		pedestal.CFrame = base * CFrame.new(0, 0.7, 0)
		pedestal.Material = Enum.Material.Rock
		pedestal.Color = STONE
		pedestal.Anchored = true
		pedestal.Parent = folder
		local model = Instance.new("Model")
		model.Name = "Exposto_" .. def.id -- (o da arena se chama Trofeu_<id>)
		model:SetAttribute(Keys.TrophyDisplayAttr, def.id)
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- chega inteiro (o cliente esconde de uma vez)
		model.Parent = folder
		-- em pé no pedestal, levemente inclinada, as duas pontas do ferro de lado para quem chega do spawn
		placeModel(def.model, base * CFrame.new(0, 1.4, 0) * CFrame.Angles(0, 0, math.rad(6)), model)
		local anchor = holder("Brilho", base * CFrame.new(0, 5, 0), Vector3.one, model)
		glow(anchor, 12, 0.9)
	end
end

local function step()
	for index = #drops, 1, -1 do
		local drop = drops[index]
		if not drop.run.active or not drop.model.Parent then
			table.remove(drops, index)
			continue
		end
		for player in drop.eligible do
			if not drop.taken[player] then
				local root = aliveRoot(player)
				if root and (root.Position - drop.position).Magnitude <= Trophies.pickupDistance then
					take(drop, player)
				end
			end
		end
	end
end

-- SÓ TESTES (DevService): dá ou tira o troféu sem custo (não salva)
function TrophyService.debugSet(player: Player, trophyId: string, owned: boolean): boolean
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile or not Trophies.byId[trophyId] then
		return false
	end
	local changed = if owned
		then PlayerSchema.addTrophy(profile, trophyId)
		else PlayerSchema.removeTrophy(profile, trophyId)
	TrophyService.publish(player)
	return changed
end

function TrophyService.init()
	ProgressionService.setLoadedHandler(TrophyService.publish)
end

function TrophyService.start()
	buildDisplays()
	while true do
		task.wait(CHECK_INTERVAL)
		step()
	end
end

return TrophyService
