--!strict
-- Inimigos: spawn, IA e morte.
-- IA: persegue o jogador vivo mais próximo (linha reta quando há linha de visão; PathfindingService quando há parede
-- no caminho) e ataca com AVISO: para, fica vermelho e mostra no chão a área do golpe por `telegraphTime` segundos.
-- O golpe acerta exatamente a área mostrada (justo e legível).
-- - "Melee" (Brutamontes): faixa à frente do mob; se ele morrer durante o aviso, o golpe não sai.
-- - "Lob" (Arremessador): círculo onde o jogador estava; ataca de longe (precisa de linha de visão) e não se afasta.
--   A pedra já está no ar: cai mesmo se ele morrer durante o aviso (círculo no chão = perigo, sempre).
-- - Salto (Lasca-Viva, `leapRange`): com o alvo a média distância, marca um círculo onde ele está, pula em arco e cai
--   em cima (dano na área do círculo); recarga própria (`leapCooldown`).
-- - "Charge" (Lasca-Viva): cabeçada. Se encolhe com a faixa do caminho no chão, investe em linha reta (Motion.push,
--   para antes de paredes) acertando quem está na faixa e fica tonta um instante (janela para bater).
-- Mobs com `model` vestem o modelo pronto (ServerStorage.PersonagensModelos; EnemyFactory.dress) e o cliente anima
-- (MobVisualController) pelos Attributes do modelo: Visual, aviso (Keys.BossVisual.Telegraph), Investida e Tonto.
-- Na morte o modelo esfria (o brilho apaga e a cor vai para o cinza) e solta faíscas roxas (o cristal estourando).
-- Morte: XP inteiro para cada jogador vivo por perto; Gold sorteado individualmente para cada um.

local CollectionService: CollectionService = game:GetService("CollectionService")
local Debris: Debris = game:GetService("Debris")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")
local TweenService: TweenService = game:GetService("TweenService")
local RunService: RunService = game:GetService("RunService")
local PathfindingService: PathfindingService = game:GetService("PathfindingService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local Combat = require(Shared.Balance.Combat)
local Progression = require(Shared.Balance.Progression)
local Motion = require(Shared.Motion)

local EnemyFactory = require(script.Parent.Parent.Enemies.EnemyFactory)
local Telegraph = require(script.Parent.Parent.Enemies.Telegraph)
local CombatService = require(script.Parent.CombatService)
local ProgressionService = require(script.Parent.ProgressionService)

type Enemy = {
	model: Model,
	def: Types.MobDef,
	humanoid: Humanoid,
	root: BasePart,
	damageMultiplier: number,
	rewardMultiplier: number, -- XP e Gold (recompensa da torre)
	xpMultiplier: number, -- só o XP, por cima do rewardMultiplier (Balance/Towers > xpMultiplier)
	nextAttackAt: number,
	pathParams: { [string]: any },
	waypoints: { PathWaypoint },
	waypointIndex: number,
	nextRepathAt: number,
	originalColors: { [BasePart]: Color3 },
	aggroed: boolean, -- já viu um jogador (a partir daí persegue mesmo sem linha de visão)
	highlight: Highlight?, -- aviso no modelo vestido (a cor da peça não muda a textura)
	nextLeapAt: number, -- recarga do Salto
}

local WAYPOINT_REACHED_DISTANCE = 2.5
local ROCK_SIZE = 2.5 -- pedra do "Lob" (só visual: Telegraph.rockFall)
local GROUND_PROBE = 20 -- studs procurando o chão embaixo do alvo
local LEAP_AFTER_ATTACK = 0.5 -- s depois do fim de um golpe para poder saltar
local TORSO_HEIGHT = 3 -- sem chão achado: o chão fica esta distância abaixo do centro do personagem

local EnemyService = {}

local rng = Random.new()
local isWakeSafe: (position: Vector3) -> boolean = function(_: Vector3): boolean
	return false
end
-- Chamado quando um mob morre (drops da run, ex.: Coração). `parent` = pasta onde o mob estava.
local deathHandler: (def: Types.MobDef, position: Vector3, parent: Instance) -> () = function(
	_: Types.MobDef,
	_: Vector3,
	_: Instance
)
end

-- Ouvintes do crédito de cada mob derrotado (ex.: MissionService): quem recebeu o XP dele e a pasta onde ele estava.
local killListeners: { (player: Player, def: Types.MobDef, parent: Instance) -> () } = {}

local function aliveCharacterRoots(): { [Player]: BasePart }
	local result: { [Player]: BasePart } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			result[player] = root
		end
	end
	return result
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Raycast que só enxerga o mapa (ignora inimigos e personagens; os avisos no chão já não são consultáveis).
local function mapOnlyParams(): RaycastParams
	local ignore: { Instance } = CollectionService:GetTagged(Keys.Tags.Enemy)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return params
end

-- Linha de visão: nada além de inimigos e personagens entre o mob e o alvo.
local hasLineOfSight: (from: Vector3, to: Vector3) -> boolean

-- Mob "dormindo" só acorda ao VER um jogador dentro do aggroRange (paredes bloqueiam).
-- Acordado, persegue o jogador vivo mais próximo dentro do aggroRange × leash, mesmo atrás de paredes.
local function nearestTarget(enemy: Enemy): BasePart?
	local best: BasePart? = nil
	local maxDistance = if enemy.aggroed
		then enemy.def.aggroRange * Combat.enemyLeashMultiplier
		else enemy.def.aggroRange
	local bestDistance = maxDistance
	for _, root in aliveCharacterRoots() do
		local distance = (root.Position - enemy.root.Position).Magnitude
		local canWake = not isWakeSafe(root.Position) and hasLineOfSight(enemy.root.Position, root.Position)
		if distance <= bestDistance and (enemy.aggroed or canWake) then
			best = root
			bestDistance = distance
		end
	end
	if best then
		enemy.aggroed = true
	end
	return best
end

function hasLineOfSight(from: Vector3, to: Vector3): boolean
	return workspace:Raycast(from, to - from, mapOnlyParams()) == nil
end

-- Altura do chão embaixo de uma posição (ex.: o jogador no ar, pulando).
local function groundBelow(position: Vector3): number
	local hit = workspace:Raycast(position, Vector3.new(0, -GROUND_PROBE, 0), mapOnlyParams())
	return if hit then hit.Position.Y else position.Y - TORSO_HEIGHT
end

local function moveTowards(enemy: Enemy, targetPosition: Vector3)
	if hasLineOfSight(enemy.root.Position, targetPosition) then
		enemy.waypoints = {}
		enemy.humanoid:MoveTo(targetPosition)
		return
	end

	local t = os.clock()
	if t >= enemy.nextRepathAt then
		enemy.nextRepathAt = t + Combat.enemyRepathInterval
		local path = PathfindingService:CreatePath(enemy.pathParams)
		local ok = pcall(function()
			path:ComputeAsync(enemy.root.Position, targetPosition)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			enemy.waypoints = path:GetWaypoints()
			enemy.waypointIndex = 2 -- o 1º waypoint é a posição atual
		else
			enemy.waypoints = {}
		end
	end

	local waypoint = enemy.waypoints[enemy.waypointIndex]
	if waypoint and flatDistance(waypoint.Position, enemy.root.Position) < WAYPOINT_REACHED_DISTANCE then
		enemy.waypointIndex += 1
		waypoint = enemy.waypoints[enemy.waypointIndex]
	end
	if waypoint then
		enemy.humanoid:MoveTo(waypoint.Position)
	end
end

local function stop(enemy: Enemy)
	enemy.humanoid:MoveTo(enemy.root.Position)
end

-- Atordoado (Correntes de Mana, Juízo do Dragão; o CombatService põe o horário no modelo): parado e sem atacar. Golpe
-- com aviso em andamento quando o atordoamento chega não sai.
local function isStunned(enemy: Enemy): boolean
	local untilTime = enemy.model:GetAttribute(Keys.StunUntilAttr)
	return typeof(untilTime) == "number" and workspace:GetServerTimeNow() < untilTime
end

local function setTelegraphColor(enemy: Enemy, active: boolean)
	for part, color in enemy.originalColors do
		part.Color = if active then Telegraph.COLOR else color
	end
	if enemy.highlight then
		enemy.highlight.Enabled = active
	end
	enemy.model:SetAttribute(Keys.BossVisual.Telegraph, active)
end

local function hitPlayersInBox(enemy: Enemy, hitCFrame: CFrame, size: Vector3)
	for _, player in Telegraph.playersInBox(hitCFrame, size) do
		CombatService.damagePlayer(player, enemy.def.damage * enemy.damageMultiplier)
	end
end

local function meleeAttack(enemy: Enemy, target: BasePart)
	stop(enemy)
	enemy.humanoid.AutoRotate = false
	enemy.humanoid.WalkSpeed = 0

	-- Vira para o alvo e "congela" a área do golpe neste instante.
	local origin = enemy.root.Position
	enemy.root.CFrame = CFrame.lookAt(origin, Vector3.new(target.Position.X, origin.Y, target.Position.Z))
	local size = Vector3.new(enemy.def.hitWidth, Combat.hitboxHeight, enemy.def.hitRange)
	local hitCFrame = enemy.root.CFrame * CFrame.new(0, 0, -enemy.def.hitRange / 2)
	local groundY = origin.Y - enemy.root.Size.Y / 2 - enemy.humanoid.HipHeight

	setTelegraphColor(enemy, true)
	local indicator = Telegraph.rect(hitCFrame, size, groundY)
	task.wait(enemy.def.telegraphTime)
	indicator:Destroy()

	if enemy.humanoid.Health > 0 then
		setTelegraphColor(enemy, false)
		if not isStunned(enemy) then
			hitPlayersInBox(enemy, hitCFrame, size)
		end
		enemy.humanoid.AutoRotate = true
		enemy.humanoid.WalkSpeed = enemy.def.walkSpeed
	end
	enemy.nextAttackAt = os.clock() + enemy.def.attackCooldown
end

local function lobAttack(enemy: Enemy, target: BasePart)
	stop(enemy)
	local origin = enemy.root.Position
	enemy.root.CFrame = CFrame.lookAt(origin, Vector3.new(target.Position.X, origin.Y, target.Position.Z))

	-- O círculo fica onde o jogador está AGORA: dá para sair dele durante o aviso.
	local center = target.Position
	local groundY = groundBelow(center)
	local radius = enemy.def.areaRadius or 0
	local damage = enemy.def.damage * enemy.damageMultiplier
	local telegraphTime = enemy.def.telegraphTime

	setTelegraphColor(enemy, true)
	local indicator = Telegraph.circle(center, radius, groundY)
	Telegraph.rockFall(center, groundY, telegraphTime, ROCK_SIZE)
	task.wait(telegraphTime)
	indicator:Destroy()
	for _, player in Telegraph.playersInRadius(center, radius, groundY) do
		CombatService.damagePlayer(player, damage)
	end

	if enemy.humanoid.Health > 0 then
		setTelegraphColor(enemy, false)
	end
	enemy.nextAttackAt = os.clock() + enemy.def.attackCooldown
end

-- Cabeçada (Lasca-Viva): se encolhe com a faixa do caminho no chão, investe em linha reta acertando quem está na
-- faixa (a mesma mostrada) e fica tonta. A faixa é congelada no começo do aviso.
local function chargeAttack(enemy: Enemy, target: BasePart)
	stop(enemy)
	enemy.humanoid.AutoRotate = false
	enemy.humanoid.WalkSpeed = 0
	local origin = enemy.root.Position
	enemy.root.CFrame = CFrame.lookAt(origin, Vector3.new(target.Position.X, origin.Y, target.Position.Z))
	local forward = enemy.root.CFrame.LookVector
	local distance = enemy.def.hitRange
	local size = Vector3.new(enemy.def.hitWidth, Combat.hitboxHeight, distance + enemy.def.size.Z)
	local hitCFrame = enemy.root.CFrame * CFrame.new(0, 0, -distance / 2)
	local groundY = origin.Y - enemy.root.Size.Y / 2 - enemy.humanoid.HipHeight

	setTelegraphColor(enemy, true)
	local indicator = Telegraph.rect(hitCFrame, size, groundY)
	task.wait(enemy.def.telegraphTime)
	indicator:Destroy()
	if enemy.humanoid.Health <= 0 then
		return
	end
	setTelegraphColor(enemy, false)
	if isStunned(enemy) then
		enemy.humanoid.AutoRotate = true
		enemy.humanoid.WalkSpeed = enemy.def.walkSpeed
		enemy.nextAttackAt = os.clock() + enemy.def.attackCooldown
		return
	end
	-- investida: o mob atravessa a faixa (para antes de paredes); quem está nela leva a cabeçada
	local chargeTime = enemy.def.chargeTime or 0.3
	enemy.model:SetAttribute("Investida", true)
	local ignore: { Instance } = { enemy.model }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character) -- atravessa o jogador (a faixa decide quem leva o golpe)
		end
	end
	Motion.push(enemy.root, Vector3.new(forward.X, 0, forward.Z).Unit, distance / chargeTime, chargeTime, ignore)
	hitPlayersInBox(enemy, hitCFrame, size)
	task.wait(chargeTime)
	enemy.model:SetAttribute("Investida", false)
	-- tonta: parada, a janela para bater
	if enemy.humanoid.Health > 0 then
		enemy.model:SetAttribute("Tonto", true)
		task.wait(enemy.def.dizzyTime or 0)
		enemy.model:SetAttribute("Tonto", false)
	end
	if enemy.humanoid.Health > 0 then
		enemy.humanoid.AutoRotate = true
		enemy.humanoid.WalkSpeed = enemy.def.walkSpeed
	end
	enemy.nextAttackAt = os.clock() + enemy.def.attackCooldown
end

-- Salto: marca o círculo onde o alvo está (congelado), pula em arco e cai em cima; quem ficou no círculo leva o dano.
local function leapAttack(enemy: Enemy, target: BasePart)
	stop(enemy)
	enemy.humanoid.AutoRotate = false
	enemy.humanoid.WalkSpeed = 0
	local origin = enemy.root.Position
	local flatDir = Vector3.new(target.Position.X - origin.X, 0, target.Position.Z - origin.Z)
	enemy.root.CFrame = CFrame.lookAt(origin, origin + flatDir)
	local groundY = groundBelow(target.Position)
	local center = Vector3.new(target.Position.X, groundY, target.Position.Z)
	local radius = enemy.def.leapRadius or 5

	setTelegraphColor(enemy, true)
	local indicator = Telegraph.circle(center, radius, groundY)
	task.wait(enemy.def.leapTelegraph or 0.7)
	if enemy.humanoid.Health <= 0 or isStunned(enemy) then
		indicator:Destroy()
		if enemy.humanoid.Health > 0 then
			setTelegraphColor(enemy, false)
			enemy.humanoid.AutoRotate = true
			enemy.humanoid.WalkSpeed = enemy.def.walkSpeed
			enemy.nextLeapAt = os.clock() + (enemy.def.leapCooldown or 5)
		end
		return
	end
	setTelegraphColor(enemy, false)
	-- o voo: o corpo vai preso (âncora) num arco até o meio do círculo
	enemy.model:SetAttribute("Salto", true)
	local hover = enemy.def.size.Y / 2 + EnemyFactory.HOVER_HEIGHT
	local start = enemy.root.Position
	local finish = Vector3.new(center.X, groundY + hover, center.Z)
	local airTime = enemy.def.leapAirTime or 0.5
	local height = enemy.def.leapHeight or 8
	local look = if flatDir.Magnitude > 0.1 then flatDir.Unit else enemy.root.CFrame.LookVector
	enemy.root.Anchored = true
	local t0 = os.clock()
	while enemy.model.Parent do
		local a = math.min((os.clock() - t0) / airTime, 1)
		local position = start:Lerp(finish, a) + Vector3.new(0, 4 * height * a * (1 - a), 0)
		enemy.root.CFrame = CFrame.lookAt(position, position + look)
		if a >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	enemy.root.Anchored = false
	indicator:Destroy()
	enemy.model:SetAttribute("Salto", false)
	if enemy.humanoid.Health > 0 then
		for _, player in Telegraph.playersInRadius(center, radius, groundY) do
			CombatService.damagePlayer(player, enemy.def.damage * enemy.damageMultiplier)
		end
		-- aterrissa meio tonta (metade da tontura da cabeçada)
		enemy.model:SetAttribute("Tonto", true)
		task.wait((enemy.def.dizzyTime or 0) / 2)
		enemy.model:SetAttribute("Tonto", false)
	end
	if enemy.humanoid.Health > 0 then
		enemy.humanoid.AutoRotate = true
		enemy.humanoid.WalkSpeed = enemy.def.walkSpeed
	end
	enemy.nextAttackAt = os.clock() + enemy.def.attackCooldown
	enemy.nextLeapAt = os.clock() + (enemy.def.leapCooldown or 5)
end

-- Pode saltar no alvo agora? (média distância, recarga pronta, linha de visão)
local function canLeap(enemy: Enemy, target: BasePart, distance: number): boolean
	local range = enemy.def.leapRange
	local now = os.clock()
	-- só a recarga do salto e meio segundo depois do golpe anterior (com a recarga normal, a Lasca chegava perto
	-- antes e nunca saltava: teste de 28/11)
	return range ~= nil
		and now >= enemy.nextAttackAt - enemy.def.attackCooldown + LEAP_AFTER_ATTACK
		and now >= enemy.nextLeapAt
		and distance >= range[1]
		and distance <= range[2]
		and hasLineOfSight(enemy.root.Position, target.Position)
end

-- Pode atacar daqui? Corpo a corpo: basta o alcance. À distância: alcance + linha de visão (não arremessa por cima
-- da parede em quem não vê; sem linha de visão, anda até enxergar).
local function canAttackFrom(enemy: Enemy, target: BasePart, distance: number): boolean
	if distance > enemy.def.attackRange then
		return false
	end
	return enemy.def.attack ~= "Lob" or hasLineOfSight(enemy.root.Position, target.Position)
end

local function runAI(enemy: Enemy)
	while enemy.humanoid.Health > 0 and enemy.model.Parent do
		if isStunned(enemy) then
			stop(enemy)
			task.wait(Combat.enemyThinkInterval)
			continue
		end
		local target = nearestTarget(enemy)
		if target then
			local distance = flatDistance(target.Position, enemy.root.Position)
			if canLeap(enemy, target, distance) then
				leapAttack(enemy, target)
			elseif canAttackFrom(enemy, target, distance) then
				if os.clock() >= enemy.nextAttackAt then
					-- espera o aviso terminar
					if enemy.def.attack == "Lob" then
						lobAttack(enemy, target)
					elseif enemy.def.attack == "Charge" then
						chargeAttack(enemy, target)
					else
						meleeAttack(enemy, target)
					end
				else
					stop(enemy) -- perto, esperando a recarga do golpe
				end
			else
				moveTowards(enemy, target.Position)
			end
		else
			stop(enemy)
		end
		task.wait(Combat.enemyThinkInterval)
	end
end

local function grantRewards(enemy: Enemy)
	local position = enemy.root.Position
	local parent = enemy.model.Parent
	for player, root in aliveCharacterRoots() do
		if (root.Position - position).Magnitude <= Progression.xpShareRadius then
			if parent and enemy.def.xp > 0 then
				for _, listener in killListeners do
					task.spawn(listener, player, enemy.def, parent)
				end
			end
			local gold = math.round(rng:NextInteger(enemy.def.goldMin, enemy.def.goldMax) * enemy.rewardMultiplier)
			local xp = math.round(enemy.def.xp * enemy.rewardMultiplier * enemy.xpMultiplier)
			ProgressionService.addXp(player, xp)
			ProgressionService.addGold(player, gold)
			local payload: Remotes.RewardPayload = { xp = xp, gold = gold, position = position }
			Remotes.get("RewardGranted"):FireClient(player, payload)
		end
	end
end

local function onDied(enemy: Enemy)
	-- Sem a tag, o mob morto sai da hitbox e da assistência de mira na hora.
	CollectionService:RemoveTag(enemy.model, Keys.Tags.Enemy)
	CollectionService:AddTag(enemy.model, Keys.Tags.Corpse) -- tiros e magias passam pelo corpo
	setTelegraphColor(enemy, false)
	grantRewards(enemy)
	local parent = enemy.model.Parent
	if parent then
		deathHandler(enemy.def, enemy.root.Position, parent)
	end
	for part in enemy.originalColors do
		if part.Transparency < 1 then -- a caixa de um mob vestido continua invisível
			part.Transparency = 0.6
		end
		part.CanCollide = false
	end
	if enemy.highlight then
		-- esfria (guia): o brilho apaga e a cor vai para o cinza; o cristal estoura em faíscas roxas
		local cool = TweenInfo.new(1.2)
		for _, d in enemy.model:GetDescendants() do
			if d:IsA("SurfaceAppearance") then
				TweenService:Create(d, cool, { Color = Color3.fromRGB(120, 115, 125), EmissiveStrength = 0 } :: any)
					:Play()
			end
		end
		local burst = Instance.new("ParticleEmitter")
		burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		burst.Color = ColorSequence.new(Color3.fromRGB(176, 110, 255))
		burst.LightEmission = 1
		burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		burst.Lifetime = NumberRange.new(0.4, 0.9)
		burst.Speed = NumberRange.new(8, 16)
		burst.SpreadAngle = Vector2.new(180, 180)
		burst.Rate = 0
		burst.Parent = enemy.root
		burst:Emit(30)
	end
	local glow = enemy.root:FindFirstChild("Brasa")
	if glow and glow:IsA("PointLight") then
		TweenService:Create(glow, TweenInfo.new(1.2), { Brightness = 0 }):Play() -- esfria
	end
	Debris:AddItem(enemy.model, Combat.corpseLifetime)
end

-- Ajustes opcionais de um mob (padrão: dorme até ver alguém, sem escala extra).
-- `awake`: já nasce acordado, perseguindo quem estiver no alcance (as grutas da caverna criam os mobs quando o grupo
-- entra). `damageScale`: só o dano, por cima do statMultiplier. `xpScale`: só o XP, por cima do rewardMultiplier
-- (Balance/Towers > mobDamageMultiplier e xpMultiplier).
export type SpawnOptions = {
	awake: boolean?,
	damageScale: number?,
	xpScale: number?,
}

-- Cria um mob com IA. `statMultiplier` escala vida e dano (dificuldade do andar e da torre); `rewardMultiplier`
-- escala o XP e o Gold (recompensa da torre; padrão 1).
function EnemyService.spawn(
	def: Types.MobDef,
	cframe: CFrame,
	statMultiplier: number,
	parent: Instance,
	rewardMultiplier: number?,
	options: SpawnOptions?
): Model
	local model = EnemyFactory.create(def, cframe, statMultiplier)
	-- modelo pronto (ex.: Lasca-Viva): veste a caixa; o cliente anima pelo Attribute Visual
	local highlight: Highlight? = nil
	local folder = ServerStorage:FindFirstChild("PersonagensModelos")
	local template = def.model and folder and folder:FindFirstChild(def.model)
	if template and template:IsA("Model") then
		highlight = EnemyFactory.dress(model, template, def.size, def.modelHeight)
		model:SetAttribute("Visual", def.model)
	end
	if def.backDamage then
		model:SetAttribute("CostasFrageis", def.backDamage) -- ponto fraco nas costas (CombatService)
	end
	if def.glow and model.PrimaryPart then
		local light = Instance.new("PointLight")
		light.Name = "Brasa"
		light.Color = def.glow
		light.Range = 10
		light.Brightness = 1.4
		light.Shadows = false
		light.Parent = model.PrimaryPart
	end
	model.Parent = parent
	EnemyFactory.setServerOwned(model)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	assert(humanoid and root, "inimigo sem Humanoid ou PrimaryPart")

	local originalColors: { [BasePart]: Color3 } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name ~= "Nose" and descendant.Name ~= "Legs" then
			originalColors[descendant] = descendant.Color
		end
	end

	local enemy: Enemy = {
		model = model,
		def = def,
		humanoid = humanoid,
		root = root,
		damageMultiplier = statMultiplier * (if options and options.damageScale then options.damageScale else 1),
		rewardMultiplier = rewardMultiplier or 1,
		xpMultiplier = if options and options.xpScale then options.xpScale else 1,
		nextAttackAt = 0,
		pathParams = {
			AgentRadius = math.max(def.size.X, def.size.Z) / 2 + 0.5,
			AgentHeight = def.size.Y + 2,
			AgentCanJump = false,
		},
		waypoints = {},
		waypointIndex = 1,
		nextRepathAt = 0,
		originalColors = originalColors,
		aggroed = options ~= nil and options.awake == true,
		highlight = highlight,
		nextLeapAt = os.clock() + 0.5, -- não salta no instante em que nasce
	}
	humanoid.Died:Connect(function()
		onDied(enemy)
	end)
	task.spawn(runAI, enemy)
	return model
end

-- Zona segura para ACORDAR mobs (ex.: a sala de Entrada do andar): um jogador ali não acorda mobs dormindo,
-- mas mobs já acordados continuam perseguindo. Evita emboscada no instante em que o jogador nasce.
function EnemyService.setWakeSafeZone(predicate: (position: Vector3) -> boolean)
	isWakeSafe = predicate
end

-- Chamado para CADA jogador que recebe o XP de um mob derrotado (mobs sem recompensa, como o boneco, não contam).
function EnemyService.addKillListener(listener: (player: Player, def: Types.MobDef, parent: Instance) -> ())
	table.insert(killListeners, listener)
end

function EnemyService.setDeathHandler(handler: (def: Types.MobDef, position: Vector3, parent: Instance) -> ())
	deathHandler = handler
end

function EnemyService.init() end

function EnemyService.start() end

return EnemyService
