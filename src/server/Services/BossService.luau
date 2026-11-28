--!strict
-- Boss do último andar da torre. A IA é GENÉRICA: executa a lista de ataques do BossDef (Balance/Bosses),
-- então cada boss novo (tema e moveset próprios) é principalmente uma nova entrada de dados.
--
-- Comportamento:
-- - fica na arena; só persegue e ataca jogadores que estão DENTRO dela (fora dela, volta ao lugar dele);
-- - `sleeps`: começa dormindo e acorda quando alguém passa do centro da arena (ou bate nele);
-- - escolhe um ataque cujo `triggerRange` alcança o alvo, mostra o aviso no chão por `telegraphTime`,
--   acerta exatamente a área mostrada e fica parado `recovery` segundos (janela para revidar);
--   formas: Front (faixa), Circle (em volta), AtPlayers (círculo em cada jogador, em ondas), Cone (leque; repete por
--   fase: soco duplo), Rays (linhas em raios; quem pula escapa; por fase ficam acesas queimando) e Throw (pedra no
--   jogador mais longe; deixa uma poça de magma);
-- - `phases`: ao passar de cada limite de vida sai a `ultimate` (o chão vira magma; só as plataformas da arena
--   salvam), depois a janela `exposed` (ajoelhado, leva mais dano) e a fase seguinte; a partir de `comboFromPhase`
--   emenda dois golpes;
-- - não é empurrado; vida escala com o nº de participantes da run (coop);
-- - morto: quem tem direito (filtro do RunSessionService: na run desde antes do andar do boss) recebe o XP e o
--   Gold do boss, e o handler de "boss derrotado" é chamado com a run e a posição dele (o item garantido sai de lá).
-- Um boss por run (várias runs por servidor). A vida dele vai para o estado da run (barra no HUD). As poses são do
-- cliente (BossVisualController), pelos Attributes do modelo.

local Debris: Debris = game:GetService("Debris")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")
local TweenService: TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local Combat = require(Shared.Balance.Combat)

local EnemyFactory = require(script.Parent.Parent.Enemies.EnemyFactory)
local Telegraph = require(script.Parent.Parent.Enemies.Telegraph)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local CombatService = require(script.Parent.CombatService)
local ProgressionService = require(script.Parent.ProgressionService)

-- Plataforma da arena (abrigo da ultimate): `top` = meio do topo; `size` = lado
export type ArenaPlatform = { top: CFrame, size: number }

export type ArenaBounds = {
	center: Vector3,
	halfX: number,
	halfZ: number,
	bossSpawn: Vector3,
	platforms: { ArenaPlatform }?,
}

-- Área que queima por um tempo (poça da Pedra do Poço, linhas acesas dos Veios)
type Hazard = {
	contains: (position: Vector3) -> boolean,
	damage: number, -- por segundo
	expiresAt: number,
	visuals: { Instance },
}

type Boss = {
	run: RunRegistry.Run,
	def: Types.BossDef,
	statMultiplier: number, -- força da torre: vida (já aplicada no modelo) e dano dos ataques
	rewardMultiplier: number, -- recompensa da torre: XP e Gold
	xpMultiplier: number, -- só o XP, por cima do rewardMultiplier (Balance/Towers > xpMultiplier)
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	arena: ArenaBounds,
	groundY: number,
	nextAttackAt: number,
	originalColors: { [BasePart]: Color3 },
	highlight: Highlight?, -- brilho do aviso no modelo vestido (a cor da peça não muda a textura)
	heart: PointLight, -- o Coração de Brasa aceso na janela exposta
	phase: number,
	asleep: boolean,
	hazards: { Hazard },
	folder: Instance, -- onde ficam os efeitos no chão (o andar: some junto com ele)
	readyAt: { [string]: number }, -- golpes com recarga própria (`cooldown`): quando cada um volta
}

local VISUAL_JOINT = Keys.BossVisual.Joint
local VISUAL_TELEGRAPH = Keys.BossVisual.Telegraph
local VISUAL_ATTACK = Keys.BossVisual.Attack
local THINK_INTERVAL = 0.1
local HAZARD_TICK = 0.5 -- s entre os danos das áreas que queimam
local RAIN_ROCK_SIZE = 4 -- pedra da Chuva de Rochas (só visual)
local THROW_ROCK_SIZE = 7 -- bloco da Pedra do Poço (só visual)
local HOME_TOLERANCE = 4 -- studs: perto o bastante do lugar dele, para de andar
local JUMP_CLEARANCE = 5.5 -- quem está com a raiz do corpo acima disto (do chão) está pulando: escapa dos Veios
local STANDING_HEIGHT = 5 -- quem está acima disto do chão não pisa na poça nem na linha acesa
local MAGMA_COLOR = Color3.fromRGB(230, 90, 30) -- Neon de lava (mais claro estoura em branco no Bloom)
local HEART_COLOR = Color3.fromRGB(255, 130, 60)
-- fase 3 (fúria): o Coração fica aceso em roxo e solta faíscas roxas (tingir o brilho da textura não serve: laranja ×
-- roxo dá vermelho-escuro, medido em 28/11)
local FURY_COLOR = Color3.fromRGB(170, 90, 255)
local NO_PLATFORMS: { ArenaPlatform } = {}

local BossService = {}

local rng = Random.new()
local bosses: { [RunRegistry.Run]: Boss } = {}
local onDefeated: (run: RunRegistry.Run, position: Vector3) -> () = function(_: RunRegistry.Run, _: Vector3) end
local rewardFilter: (run: RunRegistry.Run, player: Player) -> boolean = function(_: RunRegistry.Run, _: Player): boolean
	return true
end

local function publishHealth(run: RunRegistry.Run, boss: Boss?)
	if boss then
		RunRegistry.setState(run, Keys.RunAttr.BossName, boss.def.displayName)
		RunRegistry.setState(run, Keys.RunAttr.BossHealth, math.max(math.floor(boss.humanoid.Health), 0))
		RunRegistry.setState(run, Keys.RunAttr.BossMaxHealth, boss.humanoid.MaxHealth)
	else
		RunRegistry.setState(run, Keys.RunAttr.BossHealth, 0)
		RunRegistry.setState(run, Keys.RunAttr.BossMaxHealth, 0)
	end
end

-- Aviso grande no HUD (ex.: a ultimate); o texto sai do estado logo depois
local function alert(run: RunRegistry.Run, text: string)
	RunRegistry.setState(run, Keys.RunAttr.BossAlert, text)
	task.delay(1, function()
		if run.state[Keys.RunAttr.BossAlert] == text then
			RunRegistry.setState(run, Keys.RunAttr.BossAlert, nil)
		end
	end)
end

local function inArena(boss: Boss, position: Vector3): boolean
	local c = boss.arena.center
	return math.abs(position.X - c.X) <= boss.arena.halfX and math.abs(position.Z - c.Z) <= boss.arena.halfZ
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function alive(boss: Boss): boolean
	return boss.humanoid.Health > 0 and boss.model.Parent ~= nil
end

-- Participantes vivos DENTRO da arena (o corpo de cada um).
local function targetsInArena(boss: Boss): { BasePart }
	local result: { BasePart } = {}
	for _, player in boss.run.members do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") and inArena(boss, root.Position) then
			table.insert(result, root)
		end
	end
	return result
end

-- Jogadores vivos na arena, com o corpo de cada um
local function playersInArena(boss: Boss): { [Player]: BasePart }
	local result: { [Player]: BasePart } = {}
	for _, player in boss.run.members do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") and inArena(boss, root.Position) then
			result[player] = root
		end
	end
	return result
end

-- Participante vivo mais próximo (ou o mais longe, `farthest`) DENTRO da arena.
local function pickTarget(boss: Boss, farthest: boolean?): BasePart?
	local best: BasePart? = nil
	local bestDistance = if farthest then -1 else math.huge
	for _, root in targetsInArena(boss) do
		local distance = flatDistance(root.Position, boss.root.Position)
		if (farthest and distance > bestDistance) or (not farthest and distance < bestDistance) then
			best = root
			bestDistance = distance
		end
	end
	return best
end

local function face(boss: Boss, target: BasePart)
	local origin = boss.root.Position
	boss.root.CFrame = CFrame.lookAt(origin, Vector3.new(target.Position.X, origin.Y, target.Position.Z))
end

-- `attackId`: o golpe do aviso (o cliente escolhe o movimento por ele: braços no golpe pesado, perna no pisão)
local function setTelegraphColor(boss: Boss, active: boolean, attackId: string?)
	for part, color in boss.originalColors do
		part.Color = if active then Telegraph.COLOR else color
	end
	if boss.highlight then
		boss.highlight.Enabled = active
	end
	-- o cliente (BossVisualController) arma o golpe no aviso e bate quando ele acaba
	if active then
		boss.model:SetAttribute(VISUAL_ATTACK, attackId)
	end
	boss.model:SetAttribute(VISUAL_TELEGRAPH, active)
end

-- Veste o chefão com o modelo dele (ServerStorage.ChefoesModelos.<bossId>, montado por scripts/chefoes-modelos.luau),
-- escalado para `modelHeight`: as peças do modelo (só aparência, sem colisão nem consulta) ficam presas por Motor6D,
-- cada uma na peça "Pai" dela (ou no corpo), girando em volta da "Junta" (Attributes do modelo). O corpo do código (a
-- caixa) fica invisível, mas continua sendo a colisão e o alvo dos golpes. Sem modelo, fica o greybox.
local function dress(model: Model, def: Types.BossDef): Highlight?
	local folder = ServerStorage:FindFirstChild("ChefoesModelos")
	local source = folder and folder:FindFirstChild(def.id)
	local root = model.PrimaryPart
	if not source or not source:IsA("Model") or not root then
		return nil
	end
	local template = source:Clone()
	local scale = 1
	if def.modelHeight then
		scale = def.modelHeight / math.max(template:GetExtentsSize().Y, 0.1)
		template:ScaleTo(scale) -- escala peças e ossos juntos
	end
	model:SetAttribute("Escala", scale) -- o cliente escala as poses (subir e descer o corpo, em studs)
	local ground = root.CFrame * CFrame.new(0, -(def.body.size.Y / 2 + EnemyFactory.HOVER_HEIGHT), 0)
	local pivot = template:GetPivot()
	local pieces: { [string]: BasePart } = {}
	for _, child in template:GetChildren() do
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
	template:Destroy()
	if next(pieces) == nil then
		return nil
	end
	for _, part in pieces do
		local parentName = part:GetAttribute("Pai")
		local joint = part:GetAttribute("Junta")
		local part0: BasePart = if type(parentName) == "string" and pieces[parentName] then pieces[parentName] else root
		-- a junta está no espaço do modelo original: escala junto (em volta do pivô)
		local jointLocal = if typeof(joint) == "Vector3"
			then source:GetPivot():PointToObjectSpace(joint) * scale
			else Vector3.zero
		local jointWorld = ground * CFrame.new(jointLocal)
		local motor = Instance.new("Motor6D")
		motor.Name = VISUAL_JOINT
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
	highlight.FillColor = Telegraph.COLOR
	highlight.FillTransparency = 0.55
	highlight.OutlineColor = Telegraph.COLOR
	highlight.OutlineTransparency = 0.2
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Adornee = model
	highlight.Parent = model
	return highlight
end

-- Escolhe, entre os ataques que alcançam o alvo, um ao acaso.
local function chooseAttack(boss: Boss, distance: number): Types.BossAttackDef?
	local options: { Types.BossAttackDef } = {}
	local now = os.clock()
	for _, attack in boss.def.attacks do
		local ready = now >= (boss.readyAt[attack.id] or 0)
		if ready and distance <= attack.triggerRange and distance >= (attack.minRange or 0) then
			table.insert(options, attack)
		end
	end
	if #options == 0 then
		return nil
	end
	return options[rng:NextInteger(1, #options)]
end

local function hitAll(boss: Boss, attack: Types.BossAttackDef, players: { Player })
	for _, player in players do
		CombatService.damagePlayer(player, attack.damage * boss.statMultiplier)
	end
end

local function phaseValue(list: { number }?, phase: number, default: number): number
	if not list then
		return default
	end
	return list[math.min(phase, #list)] or default
end

-- ------------------------------------------------------------------ áreas que queimam

local function addHazard(boss: Boss, hazard: Hazard)
	table.insert(boss.hazards, hazard)
end

local function clearHazards(boss: Boss)
	for _, hazard in boss.hazards do
		for _, v in hazard.visuals do
			v:Destroy()
		end
	end
	table.clear(boss.hazards)
end

-- A cada HAZARD_TICK: queima quem está numa área acesa (dano fixo, como a lava) e apaga as vencidas.
local function hazardLoop(boss: Boss)
	while alive(boss) do
		task.wait(HAZARD_TICK)
		local now = os.clock()
		for i = #boss.hazards, 1, -1 do
			local hazard = boss.hazards[i]
			if now >= hazard.expiresAt then
				for _, v in hazard.visuals do
					v:Destroy()
				end
				table.remove(boss.hazards, i)
			end
		end
		if #boss.hazards > 0 then
			for player, root in playersInArena(boss) do
				for _, hazard in boss.hazards do
					if root.Position.Y - boss.groundY < STANDING_HEIGHT and hazard.contains(root.Position) then
						CombatService.environmentDamage(player, hazard.damage * HAZARD_TICK)
						break
					end
				end
			end
		end
	end
	clearHazards(boss)
end

-- ------------------------------------------------------------------ golpes

-- Ondas de círculos embaixo de cada participante na arena. Cada onda congela a posição de cada um no início do
-- aviso; quem está em mais de um círculo leva o golpe uma vez só. Devolve false se o boss morreu no meio.
local function performAtPlayers(boss: Boss, attack: Types.BossAttackDef): boolean
	for _ = 1, attack.waves or 1 do
		local targets = targetsInArena(boss)
		if #targets == 0 then
			break -- ninguém mais na arena: as ondas param
		end
		local centers: { Vector3 } = {}
		local indicators: { Part } = {}
		for _, root in targets do
			local center = Vector3.new(root.Position.X, boss.groundY, root.Position.Z)
			table.insert(centers, center)
			table.insert(indicators, Telegraph.circle(center, attack.range, boss.groundY))
			Telegraph.rockFall(center, boss.groundY, attack.telegraphTime, RAIN_ROCK_SIZE)
		end
		task.wait(attack.telegraphTime)
		for _, indicator in indicators do
			indicator:Destroy()
		end
		if boss.humanoid.Health <= 0 then
			return false
		end
		local hit: { [Player]: boolean } = {}
		for _, center in centers do
			for _, player in Telegraph.playersInRadius(center, attack.range, boss.groundY) do
				if not hit[player] then
					hit[player] = true
					CombatService.damagePlayer(player, attack.damage * boss.statMultiplier)
				end
			end
		end
	end
	return true
end

-- Área fixa ("Front" ou "Circle"), congelada no início do aviso: o jogador tem `telegraphTime` para sair dela.
-- Devolve false se o boss morreu durante o aviso (o golpe não sai).
local function performArea(boss: Boss, attack: Types.BossAttackDef): boolean
	local indicator: Part
	local hitPlayers: () -> { Player }
	local effect: () -> () = function() end
	if attack.shape == "Circle" then
		local center = boss.root.Position
		indicator = Telegraph.circle(center, attack.range, boss.groundY)
		hitPlayers = function()
			return Telegraph.playersInRadius(center, attack.range, boss.groundY)
		end
	else
		local size = Vector3.new(attack.width, Combat.hitboxHeight * 1.5, attack.range)
		local hitCFrame = boss.root.CFrame * CFrame.new(0, 0, -(boss.def.body.size.Z / 2 + attack.range / 2))
		indicator = Telegraph.rect(hitCFrame, size, boss.groundY)
		hitPlayers = function()
			return Telegraph.playersInBox(hitCFrame, size)
		end
		if attack.effect == "MagmaFissure" then
			effect = function()
				Telegraph.magmaFissure(hitCFrame, attack.range, attack.width, boss.groundY)
			end
		end
	end
	task.wait(attack.telegraphTime)
	indicator:Destroy()
	if boss.humanoid.Health <= 0 then
		return false
	end
	effect()
	hitAll(boss, attack, hitPlayers())
	return true
end

-- Punho de Basalto: leque à frente; repete por fase (soco duplo), mirando de novo a cada soco.
local function performCone(boss: Boss, attack: Types.BossAttackDef): boolean
	local repeats = phaseValue(attack.phaseRepeats, boss.phase, 1)
	for i = 1, repeats do
		if i > 1 then
			local target = pickTarget(boss)
			if not target then
				break
			end
			face(boss, target)
			setTelegraphColor(boss, false)
			task.wait(0.15) -- o cliente vê o golpe acabar e armar de novo (no mesmo quadro ele perderia a batida)
			setTelegraphColor(boss, true, attack.id)
		end
		local origin = boss.root.Position
		local forward = boss.root.CFrame.LookVector
		local indicator = Telegraph.cone(origin, forward, attack.range, attack.angle or 60, boss.groundY)
		task.wait(if i == 1 then attack.telegraphTime else (attack.repeatTelegraph or attack.telegraphTime))
		indicator:Destroy()
		if boss.humanoid.Health <= 0 then
			return false
		end
		Telegraph.magmaFissure(
			CFrame.lookAt(origin, origin + Vector3.new(forward.X, 0, forward.Z)) * CFrame.new(0, 0, -attack.range / 2),
			attack.range * 0.8,
			6,
			boss.groundY
		)
		hitAll(boss, attack, Telegraph.playersInCone(origin, forward, attack.range, attack.angle or 60, boss.groundY))
	end
	return true
end

-- Veios Despertos: linhas de magma em raios a partir dele. Quem está pulando escapa; por fase, as linhas ficam
-- acesas queimando.
local function performRays(boss: Boss, attack: Types.BossAttackDef): boolean
	local count = attack.rays or 6
	local origin = Vector3.new(boss.root.Position.X, boss.groundY, boss.root.Position.Z)
	local offset = rng:NextNumber(0, math.pi * 2)
	local boxes: { { cframe: CFrame, size: Vector3 } } = {}
	local indicators: { Part } = {}
	for i = 1, count do
		local angle = offset + (i - 1) / count * math.pi * 2
		local cframe = CFrame.new(origin) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 3, -attack.range / 2)
		local size = Vector3.new(attack.width, 6, attack.range)
		table.insert(boxes, { cframe = cframe, size = size })
		table.insert(indicators, Telegraph.rect(cframe, size, boss.groundY))
	end
	task.wait(attack.telegraphTime)
	for _, indicator in indicators do
		indicator:Destroy()
	end
	if boss.humanoid.Health <= 0 then
		return false
	end
	local hit: { [Player]: boolean } = {}
	local victims: { Player } = {}
	for _, box in boxes do
		Telegraph.magmaFissure(box.cframe, attack.range, attack.width, boss.groundY)
		for _, player in Telegraph.playersInBox(box.cframe, box.size) do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local jumping = root ~= nil and root:IsA("BasePart") and root.Position.Y - boss.groundY > JUMP_CLEARANCE
			if not hit[player] and not jumping then
				hit[player] = true
				table.insert(victims, player)
			end
		end
	end
	hitAll(boss, attack, victims)
	-- fase 2+: as linhas ficam acesas
	local linger = phaseValue(attack.phaseLinger, boss.phase, 0)
	if linger > 0 and attack.lingerDamage then
		local visuals: { Instance } = {}
		for _, box in boxes do
			local strip = Instance.new("Part")
			strip.Name = "VeioAceso"
			strip.Anchored = true
			strip.CanCollide = false
			strip.CanQuery = false
			strip.CanTouch = false
			strip.CastShadow = false
			strip.Material = Enum.Material.Neon
			strip.Color = MAGMA_COLOR
			strip.Transparency = 0.15
			strip.Size = Vector3.new(box.size.X * 0.7, 0.25, box.size.Z)
			strip.CFrame = CFrame.new(box.cframe.Position.X, boss.groundY + 0.15, box.cframe.Position.Z)
				* box.cframe.Rotation
			strip.Parent = boss.folder
			table.insert(visuals, strip)
		end
		addHazard(boss, {
			contains = function(position: Vector3): boolean
				for _, box in boxes do
					local p = box.cframe:PointToObjectSpace(Vector3.new(position.X, box.cframe.Y, position.Z))
					if math.abs(p.X) <= box.size.X / 2 and math.abs(p.Z) <= box.size.Z / 2 then
						return true
					end
				end
				return false
			end,
			damage = attack.lingerDamage,
			expiresAt = os.clock() + linger,
			visuals = visuals,
		})
	end
	return true
end

-- Pedra do Poço: no jogador mais longe; o lugar vira poça de magma por um tempo.
local function performThrow(boss: Boss, attack: Types.BossAttackDef): boolean
	local target = pickTarget(boss, true)
	if not target then
		return true
	end
	face(boss, target)
	local center = Vector3.new(target.Position.X, boss.groundY, target.Position.Z)
	local indicator = Telegraph.circle(center, attack.range, boss.groundY)
	Telegraph.rockFall(center, boss.groundY, attack.telegraphTime, THROW_ROCK_SIZE)
	task.wait(attack.telegraphTime)
	indicator:Destroy()
	if boss.humanoid.Health <= 0 then
		return false
	end
	hitAll(boss, attack, Telegraph.playersInRadius(center, attack.range, boss.groundY))
	local radius = attack.poolRadius
	if radius and attack.poolDuration and attack.poolDamage then
		local pool = Telegraph.disc(center, radius, boss.groundY, MAGMA_COLOR, 0.1)
		pool.Name = "PocaDeMagma"
		pool.Parent = boss.folder
		addHazard(boss, {
			contains = function(position: Vector3): boolean
				return flatDistance(position, center) <= radius
			end,
			damage = attack.poolDamage,
			expiresAt = os.clock() + attack.poolDuration,
			visuals = { pool },
		})
	end
	return true
end

local function perform(boss: Boss, attack: Types.BossAttackDef, target: BasePart)
	if attack.cooldown then
		boss.readyAt[attack.id] = os.clock() + attack.cooldown
	end
	boss.humanoid:MoveTo(boss.root.Position)
	boss.humanoid.AutoRotate = false
	boss.humanoid.WalkSpeed = 0
	face(boss, target)

	setTelegraphColor(boss, true, attack.id)
	local shape = attack.shape
	local ok = if shape == "AtPlayers"
		then performAtPlayers(boss, attack)
		elseif shape == "Cone" then performCone(boss, attack)
		elseif shape == "Rays" then performRays(boss, attack)
		elseif shape == "Throw" then performThrow(boss, attack)
		else performArea(boss, attack)
	if not ok then
		return
	end
	setTelegraphColor(boss, false)

	task.wait(attack.recovery)
	if boss.humanoid.Health > 0 then
		boss.humanoid.AutoRotate = true
		boss.humanoid.WalkSpeed = boss.def.body.walkSpeed
	end
	boss.nextAttackAt = os.clock() + boss.def.attackCooldown
end

-- ------------------------------------------------------------------ ultimate, janela exposta e fases

local function onPlatform(boss: Boss, root: BasePart): boolean
	local platforms: { ArenaPlatform } = boss.arena.platforms or NO_PLATFORMS
	for _, platform in platforms do
		local p = platform.top:PointToObjectSpace(root.Position)
		local half = platform.size / 2 + 1
		if math.abs(p.X) <= half and math.abs(p.Z) <= half and p.Y >= 0 then
			return true
		end
	end
	return false
end

local function setPhaseLook(boss: Boss)
	boss.model:SetAttribute("Fase", boss.phase)
	local thresholds = boss.def.phases
	local furyFrom = (if thresholds then #thresholds else 0) + 1
	if boss.phase >= furyFrom and furyFrom > 1 then
		-- fúria (guia: núcleo e olhos roxos): o Coração aceso em roxo o resto da luta e faíscas roxas subindo
		boss.heart.Color = FURY_COLOR
		boss.heart.Enabled = true
		if not boss.root:FindFirstChild("Furia") then
			local sparks = Instance.new("ParticleEmitter")
			sparks.Name = "Furia"
			sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			sparks.Color = ColorSequence.new(FURY_COLOR)
			sparks.LightEmission = 1
			sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
			sparks.Lifetime = NumberRange.new(1, 2)
			sparks.Speed = NumberRange.new(4, 9)
			sparks.SpreadAngle = Vector2.new(60, 60)
			sparks.EmissionDirection = Enum.NormalId.Top
			sparks.Rate = 30
			sparks.Parent = boss.root
		end
	end
end

-- Erupção: rugido e o chão avermelhando; depois o chão vira magma (só as plataformas salvam); depois ajoelha com o
-- Coração exposto; então a fase seguinte.
local function performUltimate(boss: Boss)
	local ultimate = boss.def.ultimate
	if not ultimate then
		return
	end
	boss.humanoid:MoveTo(boss.root.Position)
	boss.humanoid.WalkSpeed = 0
	boss.humanoid.AutoRotate = false
	setTelegraphColor(boss, true, ultimate.id)
	alert(boss.run, "Suba nas Plataformas dos Poceiros!")
	local center = boss.arena.center
	local radius = math.max(boss.arena.halfX, boss.arena.halfZ)
	local warning = Telegraph.disc(center, radius, boss.groundY, Telegraph.COLOR, 1)
	warning.Parent = boss.folder
	TweenService:Create(warning, TweenInfo.new(ultimate.telegraphTime), { Transparency = 0.55 }):Play()
	task.wait(ultimate.telegraphTime)
	warning:Destroy()
	if not alive(boss) then
		return
	end
	setTelegraphColor(boss, false)
	local magma = Telegraph.disc(center, radius, boss.groundY, MAGMA_COLOR, 0.12)
	magma.Name = "ChaoDeMagma"
	magma.Size += Vector3.new(0.2, 0, 0)
	magma.Parent = boss.folder
	local finish = os.clock() + ultimate.duration
	while os.clock() < finish and alive(boss) do
		for player, root in playersInArena(boss) do
			if not onPlatform(boss, root) then
				CombatService.environmentDamage(player, ultimate.damagePerSecond * HAZARD_TICK)
			end
		end
		task.wait(HAZARD_TICK)
	end
	TweenService:Create(magma, TweenInfo.new(0.6), { Transparency = 1 }):Play()
	Debris:AddItem(magma, 0.7)
	if not alive(boss) then
		return
	end
	-- janela de dano: ajoelha com o Coração de Brasa exposto
	local exposed = boss.def.exposed
	if exposed then
		boss.model:SetAttribute("Exposto", true)
		boss.model:SetAttribute("DanoRecebido", exposed.damageTaken)
		boss.heart.Enabled = true
		alert(boss.run, "O Coração de Brasa está exposto!")
		task.wait(exposed.duration)
		boss.model:SetAttribute("Exposto", false)
		boss.model:SetAttribute("DanoRecebido", nil)
		boss.heart.Enabled = false -- (a fúria acende de novo, em roxo)
	end
	boss.phase += 1
	setPhaseLook(boss)
	if alive(boss) then
		boss.humanoid.AutoRotate = true
		boss.humanoid.WalkSpeed = boss.def.body.walkSpeed
	end
	boss.nextAttackAt = os.clock() + 1
end

-- Passou do limite de vida da fase atual?
local function phaseDue(boss: Boss): boolean
	local thresholds = boss.def.phases
	if not thresholds then
		return false
	end
	local limit = thresholds[boss.phase]
	return limit ~= nil and boss.humanoid.Health / boss.humanoid.MaxHealth <= limit
end

-- Dormindo: acorda quando alguém passa do centro da arena (para o lado dele) ou bate nele.
local function checkWake(boss: Boss)
	local center = boss.arena.center
	local towardBoss = boss.arena.bossSpawn - center
	local woke = boss.humanoid.Health < boss.humanoid.MaxHealth
	for _, root in targetsInArena(boss) do
		local offset = root.Position - center
		if Vector3.new(offset.X, 0, offset.Z):Dot(Vector3.new(towardBoss.X, 0, towardBoss.Z)) > 0 then
			woke = true
		end
	end
	if not woke then
		return
	end
	boss.asleep = false
	boss.model:SetAttribute("Dormindo", false)
	setTelegraphColor(boss, true, "Wake") -- rugido ao acordar (sem dano)
	task.wait(1.2)
	setTelegraphColor(boss, false)
	boss.humanoid.WalkSpeed = boss.def.body.walkSpeed
	boss.nextAttackAt = os.clock() + 0.8
end

local function runAI(boss: Boss)
	while alive(boss) do
		if boss.asleep then
			checkWake(boss)
		elseif phaseDue(boss) then
			performUltimate(boss)
		else
			local target = pickTarget(boss)
			if target then
				local distance = flatDistance(target.Position, boss.root.Position)
				local attack = if os.clock() >= boss.nextAttackAt then chooseAttack(boss, distance) else nil
				if attack then
					perform(boss, attack, target)
					-- fúria: emenda mais um golpe logo depois
					local combo = boss.def.comboFromPhase
					if combo and boss.phase >= combo and alive(boss) and not phaseDue(boss) then
						local nextTarget = pickTarget(boss)
						local follow = if nextTarget
							then chooseAttack(boss, flatDistance(nextTarget.Position, boss.root.Position))
							else nil
						if nextTarget and follow then
							perform(boss, follow, nextTarget)
						end
					end
				else
					boss.humanoid:MoveTo(target.Position)
				end
			elseif flatDistance(boss.root.Position, boss.arena.bossSpawn) > HOME_TOLERANCE then
				boss.humanoid:MoveTo(boss.arena.bossSpawn) -- ninguém na arena: volta ao lugar dele
			else
				boss.humanoid:MoveTo(boss.root.Position)
			end
		end
		task.wait(THINK_INTERVAL)
	end
end

local function onDied(boss: Boss)
	local run = boss.run
	print(`[Boss] {boss.def.displayName} derrotado (run {run.id})!`)
	publishHealth(run, nil)
	clearHazards(boss)
	local position = boss.root.Position
	-- O boss dá o grosso da recompensa da torre: para cada participante com direito (vivo ou espectando).
	local xp = math.round(boss.def.xp * boss.rewardMultiplier * boss.xpMultiplier)
	local gold = math.round(boss.def.gold * boss.rewardMultiplier)
	for _, player in RunRegistry.members(run) do
		if rewardFilter(run, player) then
			ProgressionService.addXp(player, xp)
			ProgressionService.addGold(player, gold)
			local payload: Remotes.RewardPayload = { xp = xp, gold = gold, position = position }
			Remotes.get("RewardGranted"):FireClient(player, payload)
		end
	end
	for part in boss.originalColors do
		if part.Transparency < 1 then -- a caixa de um chefão vestido continua invisível
			part.Transparency = 0.6
		end
		part.CanCollide = false
	end
	if boss.highlight then
		boss.highlight.Enabled = false
	end
	boss.heart.Enabled = false
	boss.model:SetAttribute(VISUAL_TELEGRAPH, false)
	Debris:AddItem(boss.model, Combat.corpseLifetime * 2)
	if bosses[run] == boss then
		bosses[run] = nil
	end
	onDefeated(run, position)
end

-- Cria o boss na arena da run. A vida escala com o nº de participantes da run (coop) e com a força da torre
-- (`statMultiplier`, que também vale para o dano dos ataques); `rewardMultiplier` escala o XP e o Gold e
-- `xpMultiplier`, só o XP.
function BossService.spawn(
	run: RunRegistry.Run,
	def: Types.BossDef,
	arena: ArenaBounds,
	groundY: number,
	parent: Instance,
	statMultiplier: number,
	rewardMultiplier: number,
	xpMultiplier: number
)
	local extraPlayers = math.max(#run.members - 1, 0)
	local healthMultiplier = (1 + def.healthPerExtraPlayer * extraPlayers) * statMultiplier
	local spawnPosition = arena.bossSpawn + Vector3.new(0, def.body.size.Y / 2 + 3, 0)
	-- de frente para a entrada da arena (o centro)
	local facing = Vector3.new(arena.center.X, spawnPosition.Y, arena.center.Z)
	local spawnCFrame = if (facing - spawnPosition).Magnitude > 1
		then CFrame.lookAt(spawnPosition, facing)
		else CFrame.new(spawnPosition)
	local model = EnemyFactory.create(def.body, spawnCFrame, healthMultiplier)
	model:SetAttribute("KnockbackImmune", true)
	model:SetAttribute("BossId", def.id)
	local highlight = dress(model, def)
	model.Parent = parent
	EnemyFactory.setServerOwned(model)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	assert(humanoid and root, "boss sem Humanoid ou PrimaryPart")

	local originalColors: { [BasePart]: Color3 } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name ~= "Nose" and descendant.Name ~= "Legs" then
			originalColors[descendant] = descendant.Color
		end
	end

	-- Coração de Brasa: luz no peito, acesa só na janela exposta
	local heart = Instance.new("PointLight")
	heart.Name = "CoracaoDeBrasa"
	heart.Color = HEART_COLOR
	heart.Range = 30
	heart.Brightness = 3
	heart.Shadows = false
	heart.Enabled = false
	heart.Parent = root

	local boss: Boss = {
		run = run,
		def = def,
		statMultiplier = statMultiplier,
		rewardMultiplier = rewardMultiplier,
		xpMultiplier = xpMultiplier,
		model = model,
		humanoid = humanoid,
		root = root,
		arena = arena,
		groundY = groundY,
		nextAttackAt = os.clock() + 1.5, -- pequena folga ao primeiro contato
		originalColors = originalColors,
		highlight = highlight,
		heart = heart,
		phase = 1,
		asleep = def.sleeps == true,
		hazards = {},
		folder = parent,
		readyAt = {},
	}
	model:SetAttribute("Fase", 1)
	if boss.asleep then
		model:SetAttribute("Dormindo", true)
		humanoid.WalkSpeed = 0
	end
	bosses[run] = boss
	publishHealth(run, boss)
	humanoid.HealthChanged:Connect(function()
		if bosses[run] == boss then
			publishHealth(run, boss)
		end
	end)
	humanoid.Died:Connect(function()
		onDied(boss)
	end)
	task.spawn(runAI, boss)
	task.spawn(hazardLoop, boss)
	print(
		`[Boss] {def.displayName} apareceu na run {run.id} com {humanoid.MaxHealth} de vida ({extraPlayers + 1} jogador(es))`
	)
end

-- Andar sem boss (andar trocado ou run encerrada): esconde a barra do HUD.
function BossService.clear(run: RunRegistry.Run)
	local boss = bosses[run]
	if boss then
		clearHazards(boss)
	end
	bosses[run] = nil
	publishHealth(run, nil)
end

function BossService.setDefeatedHandler(handler: (run: RunRegistry.Run, position: Vector3) -> ())
	onDefeated = handler
end

-- Quem recebe o XP e o Gold do boss (padrão: todos os participantes). O RunSessionService restringe aos que têm
-- direito.
function BossService.setRewardFilter(filter: (run: RunRegistry.Run, player: Player) -> boolean)
	rewardFilter = filter
end

function BossService.init() end

function BossService.start() end

return BossService
