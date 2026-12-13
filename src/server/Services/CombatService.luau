--!strict
-- Combate: recebe as INTENÇÕES do cliente (atacar, esquivar, usar habilidade), valida e aplica o resultado.
-- O servidor decide tudo: em que golpe do combo o jogador está, recargas, custo, hitbox, dano, crítico, empurrão.
-- O cliente nunca informa alvo nem dano. As classes à distância mandam a DIREÇÃO da mira (e a Chuva de Flechas o ponto
-- escolhido): o servidor confere o formato, limita o alcance e decide quem é atingido (paredes param os tiros).
--
-- Tipos de habilidade (Types > AbilityDef): Strike (área à frente, em volta ou em leque), Barrage (sequência parada),
-- SelfBuff (efeito em si mesmo), Dash (avanço com cargas), SkyStrike (golpe que cai num ponto), Beam (feixe contínuo),
-- Line (tiro que atravessa), Ward (escudo em si e nos aliados), Rain (chuva numa área) e Volley (tiros do alto).
-- Os efeitos com posição vão para todos pelo Remote SkillFx (o cliente só desenha).

local CollectionService: CollectionService = game:GetService("CollectionService")
local Debris: Debris = game:GetService("Debris")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Formulas = require(Shared.Formulas)
local Remotes = require(Shared.Remotes)
local Keys = require(Shared.Keys)
local Motion = require(Shared.Motion)
local Combat = require(Shared.Balance.Combat)
local Abilities = require(Shared.Balance.Abilities)

local ProgressionService = require(script.Parent.ProgressionService)

type CombatState = {
	comboIndex: number, -- golpe atual do combo (0 = nenhum ainda)
	nextAttackAt: number, -- tempo do servidor a partir do qual pode atacar de novo
	comboExpiresAt: number, -- depois disso, o próximo ataque volta ao 1º golpe
	dodgeReadyAt: number,
	invulnerableUntil: number,
	abilityReadyAt: { [string]: number },
	stamina: number,
	mana: number,
	lastStaminaUseAt: number,
	damageBonus: number, -- bônus de dano ativo (0,12 = +12%), ex.: Foco Interior
	damageBonusUntil: number,
	ultimateCharge: number, -- barra de ultimate, 0 a ULTIMATE_MAX
	channelUntil: number, -- até quando está preso numa sequência (Rajada, Feixe, ultimate): sem andar, atacar ou esquivar
	-- efeitos em si mesmo (Bastião Dourado, Flecha Veloz), até buffUntil
	damageReduction: number,
	speedBonus: number,
	attackSpeedBonus: number,
	buffUntil: number,
	buffToken: number,
	-- escudo (Proteção Mágica)
	shield: number,
	shieldUntil: number,
	-- habilidade com cargas (Investida Rubra): usos na sequência atual e até quando ela vale
	chargesUsed: { [string]: number },
	chainUntil: { [string]: number },
	chainToken: { [string]: number },
}

local RESOURCE_TICK = 0.1 -- s entre atualizações de regeneração
local MAX_ABILITY_ID_LENGTH = 32
-- Aura do bônus de dano: um Highlight criado pelo servidor, para o grupo ver quem está fortalecido (Foco Interior).
local AURA_NAME = "DamageBonusAura"
local AURA_FILL = Color3.fromRGB(90, 160, 255)
local AURA_OUTLINE = Color3.fromRGB(170, 210, 255)
local FOCUS_AURA = "Foco" -- a aura do Foco Interior continua a do servidor (aprovada); as outras são do cliente
local ULTIMATE_MAX = 100
local SHOT_HEIGHT = 1.2 -- studs acima do centro do personagem: altura de onde saem tiros e feixes
local GROUND_PROBE = 60
local SKY_AIM_ANGLE = 60 -- graus em volta da mira em que a ultimate procura o alvo
local RAIN_TOLERANCE = 4 -- studs além do alcance da Chuva aceitos (rede); o resto é limitado
local MAX_AIM_COMPONENT = 1e4

local CombatService = {}

local states: { [Player]: CombatState } = {}
local rng = Random.new()

-- Relógio sincronizado com os clientes (os horários de recarga são replicados nele).
local function now(): number
	return workspace:GetServerTimeNow()
end

local function newState(player: Player): CombatState
	local classDef = ProgressionService.getClass(player)
	local attributes = ProgressionService.getEffectiveAttributes(player)
	return {
		comboIndex = 0,
		nextAttackAt = 0,
		comboExpiresAt = 0,
		dodgeReadyAt = 0,
		invulnerableUntil = 0,
		abilityReadyAt = {},
		stamina = Formulas.maxStamina(classDef, attributes),
		mana = Formulas.maxMana(classDef, attributes),
		lastStaminaUseAt = 0,
		damageBonus = 0,
		damageBonusUntil = 0,
		ultimateCharge = 0,
		channelUntil = 0,
		damageReduction = 0,
		speedBonus = 0,
		attackSpeedBonus = 0,
		buffUntil = 0,
		buffToken = 0,
		shield = 0,
		shieldUntil = 0,
		chargesUsed = {},
		chainUntil = {},
		chainToken = {},
	}
end

local function replicateUltimate(player: Player, state: CombatState)
	local shown = math.floor(state.ultimateCharge)
	if player:GetAttribute(Keys.PlayerAttr.UltimateCharge) ~= shown then
		player:SetAttribute(Keys.PlayerAttr.UltimateCharge, shown)
	end
end

-- Soma carga na barra de ultimate (dano causado ou recebido) e replica para o HUD.
local function addUltimateCharge(player: Player, amount: number)
	local state = states[player]
	if not state or amount <= 0 then
		return
	end
	state.ultimateCharge = math.min(ULTIMATE_MAX, state.ultimateCharge + amount)
	replicateUltimate(player, state)
end

local function setIfChanged(player: Player, name: string, value: number)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

local function replicateResources(player: Player, state: CombatState, maxStamina: number, maxMana: number)
	setIfChanged(player, Keys.PlayerAttr.Stamina, math.floor(state.stamina))
	setIfChanged(player, Keys.PlayerAttr.MaxStamina, maxStamina)
	setIfChanged(player, Keys.PlayerAttr.Mana, math.floor(state.mana))
	setIfChanged(player, Keys.PlayerAttr.MaxMana, maxMana)
end

local function replicateShield(player: Player, state: CombatState)
	local shown = if now() < state.shieldUntil then math.ceil(state.shield) else 0
	setIfChanged(player, Keys.PlayerAttr.Shield, shown)
end

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function enemyFromPart(part: BasePart): Model?
	local current: Instance? = part
	while current do
		if current:IsA("Model") and CollectionService:HasTag(current, Keys.Tags.Enemy) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function aliveEnemies(): { Model }
	local result: { Model } = {}
	for _, instance in CollectionService:GetTagged(Keys.Tags.Enemy) do
		if instance:IsA("Model") and instance.PrimaryPart then
			local humanoid = instance:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				table.insert(result, instance)
			end
		end
	end
	return result
end

local function enemyPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, enemy in aliveEnemies() do
		local primary = enemy.PrimaryPart
		if primary then
			table.insert(positions, primary.Position)
		end
	end
	return positions
end

-- Direção do golpe com assistência de mira (mesma função que o cliente usa para o visual).
local function aimDirection(root: BasePart, range: number): Vector3
	return Formulas.chooseAimDirection(
		root.Position,
		root.CFrame.LookVector,
		enemyPositions(),
		range,
		Combat.aimAssistAngle
	)
end

local function enemyOverlapParams(): OverlapParams
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = CollectionService:GetTagged(Keys.Tags.Enemy)
	return params
end

-- Raycast que só enxerga o mapa: ignora inimigos (vivos e mortos) e personagens de jogadores.
local function mapParams(): RaycastParams
	local ignore: { Instance } = CollectionService:GetTagged(Keys.Tags.Enemy)
	for _, corpse in CollectionService:GetTagged(Keys.Tags.Corpse) do
		table.insert(ignore, corpse)
	end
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

-- Distância livre até a primeira parede na direção (unitária), até `maxDistance`.
local function wallDistance(origin: Vector3, direction: Vector3, maxDistance: number): number
	local hit = workspace:Raycast(origin, direction * maxDistance, mapParams())
	return if hit then (hit.Position - origin).Magnitude else maxDistance
end

-- O chão embaixo de um ponto (o ponto, se não houver chão perto).
local function groundAt(position: Vector3): Vector3
	local hit = workspace:Raycast(position + Vector3.new(0, 8, 0), Vector3.new(0, -GROUND_PROBE, 0), mapParams())
	return if hit then hit.Position else position - Vector3.new(0, 3, 0)
end

-- Um inimigo por modelo (várias peças do mesmo mob podem estar na área).
local function enemiesFromParts(parts: { BasePart }): { Model }
	local found: { Model } = {}
	local seen: { [Model]: boolean } = {}
	for _, part in parts do
		local enemy = enemyFromPart(part)
		if enemy and not seen[enemy] then
			seen[enemy] = true
			table.insert(found, enemy)
		end
	end
	return found
end

-- Peças que os golpes acertam sem serem inimigos (Keys.Tags.Breakable: a boca oculta de um segredo). Quem trata é o
-- SecretService (setBreakableHandler); aqui só se acha a peça na área do golpe, uma vez por peça por golpe.
local breakableHandler: (player: Player, part: BasePart) -> () = function(_: Player, _: BasePart) end

local function notifyBreakables(player: Player, parts: { BasePart })
	for _, part in parts do
		task.spawn(breakableHandler, player, part)
	end
end

local function breakableParams(): OverlapParams?
	local tagged = CollectionService:GetTagged(Keys.Tags.Breakable)
	if #tagged == 0 then
		return nil
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = tagged
	return params
end

-- Inimigos vivos numa caixa de `range` × `width` que começa em `origin` e vai na direção `direction`. Também avisa as
-- peças quebráveis.
local function queryBox(player: Player, origin: Vector3, direction: Vector3, range: number, width: number): { Model }
	local boxCFrame = CFrame.lookAt(origin, origin + direction) * CFrame.new(0, 0, -range / 2)
	local size = Vector3.new(width, Combat.hitboxHeight, range)
	local breakables = breakableParams()
	if breakables then
		notifyBreakables(player, workspace:GetPartBoundsInBox(boxCFrame, size, breakables))
	end
	return enemiesFromParts(workspace:GetPartBoundsInBox(boxCFrame, size, enemyOverlapParams()))
end

-- Inimigos vivos dentro da caixa à frente do personagem (na direção `direction`).
local function queryEnemies(player: Player, root: BasePart, direction: Vector3, range: number, width: number): { Model }
	return queryBox(player, root.Position, direction, range, width)
end

-- Inimigos vivos num círculo (esfera) em volta de `origin`. Também avisa as peças quebráveis.
local function queryEnemiesInRadius(player: Player, origin: Vector3, radius: number): { Model }
	local breakables = breakableParams()
	if breakables then
		notifyBreakables(player, workspace:GetPartBoundsInRadius(origin, radius, breakables))
	end
	return enemiesFromParts(workspace:GetPartBoundsInRadius(origin, radius, enemyOverlapParams()))
end

-- Empurrão via Motion.push (LinearVelocity por um instante, parando antes de paredes, força limitada).
-- Só mudar a velocidade não funciona: o Humanoid freia na hora (a Palma movia o alvo ~1 stud).
local function applyKnockback(enemy: Model, direction: Vector3, strength: number)
	local root = enemy.PrimaryPart
	-- Bosses não são empurrados (Attribute "KnockbackImmune" no modelo).
	if strength <= 0 or not root or enemy:GetAttribute("KnockbackImmune") == true then
		return
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	local ignore: { Instance } = { enemy }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	Motion.push(root, flat.Unit, strength, Combat.knockbackDuration, ignore)
end

-- Atordoa um mob por `seconds` (o EnemyService para a IA dele). Chefões não ficam atordoados.
local function stunEnemy(enemy: Model, seconds: number)
	if seconds <= 0 or enemy:GetAttribute("KnockbackImmune") == true then
		return
	end
	local current = enemy:GetAttribute(Keys.StunUntilAttr)
	local untilTime = math.max(if typeof(current) == "number" then current else 0, now() + seconds)
	enemy:SetAttribute(Keys.StunUntilAttr, untilTime)
end

-- Dano antes do crítico e da Defesa do alvo: fórmula do GDD com os atributos EFETIVOS (distribuídos +
-- equipamento), o Poder da arma (só se for do mesmo tipo de dano), o bônus ativo (Foco Interior) e a Ressonância
-- (peças da torre da run). Devolve também os atributos efetivos (o crítico usa a Sorte deles).
local function computeRawDamage(
	attacker: Player,
	baseDamage: number,
	damageType: Types.DamageType
): (number, Types.Attributes)
	local classDef = ProgressionService.getClass(attacker)
	local attributes = ProgressionService.getEffectiveAttributes(attacker)
	local power = ProgressionService.getWeaponPower(attacker, damageType)
	local raw = Formulas.damage(baseDamage, damageType, attributes, classDef, power)
	local state = states[attacker]
	if state and now() < state.damageBonusUntil then
		raw *= 1 + state.damageBonus
	end
	raw *= Formulas.resonanceDamage(ProgressionService.getResonance(attacker))
	return raw, attributes
end

local function damageEnemy(
	attacker: Player,
	enemy: Model,
	baseDamage: number,
	damageType: Types.DamageType,
	direction: Vector3,
	knockback: number,
	isFinisher: boolean,
	chargesUltimate: boolean -- false nos golpes da própria ultimate (ela não recarrega a si mesma)
)
	local humanoid = enemy:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local raw, attributes = computeRawDamage(attacker, baseDamage, damageType)
	local isCrit = Formulas.rollCrit(attributes.Luck, rng:NextNumber())
	if isCrit then
		raw *= Combat.critMultiplier
	end
	local defenseValue = enemy:GetAttribute("Defense")
	local defense = if typeof(defenseValue) == "number" then defenseValue else 0
	-- janela de dano de um chefão (ex.: o Coração de Brasa exposto do Fornax): o modelo diz quanto mais ele leva
	local takenValue = enemy:GetAttribute("DanoRecebido")
	local taken = if typeof(takenValue) == "number" then takenValue else 1
	-- ponto fraco nas costas (ex.: o cristal da Lasca-Viva): quem bate de trás tira mais
	local backValue = enemy:GetAttribute("CostasFrageis")
	local attackerRoot = attacker.Character and attacker.Character:FindFirstChild("HumanoidRootPart")
	local enemyRoot = enemy.PrimaryPart
	if typeof(backValue) == "number" and attackerRoot and attackerRoot:IsA("BasePart") and enemyRoot then
		local toAttacker = attackerRoot.Position - enemyRoot.Position
		local flat = Vector3.new(toAttacker.X, 0, toAttacker.Z)
		local look = enemyRoot.CFrame.LookVector
		if flat.Magnitude > 0.1 and flat.Unit:Dot(Vector3.new(look.X, 0, look.Z).Unit) < -0.35 then
			taken *= backValue
		end
	end
	local damage = math.max(1, math.round(Formulas.applyDefense(raw, defense) * taken))

	local dealt = math.min(damage, humanoid.Health) -- só a vida que o golpe realmente tirou carrega a ultimate
	humanoid.Health = math.max(humanoid.Health - damage, 0)
	applyKnockback(enemy, direction, knockback)
	if chargesUltimate then
		addUltimateCharge(attacker, dealt / Combat.ultimate.damageDealtToFill * ULTIMATE_MAX)
	end

	local payload: Remotes.CombatFeedbackPayload = {
		target = enemy,
		attacker = attacker,
		damage = damage,
		isCrit = isCrit,
		isFinisher = isFinisher,
	}
	Remotes.get("CombatFeedback"):FireAllClients(payload)
end

local function sendFx(payload: Remotes.SkillFxPayload)
	payload.at = now()
	Remotes.get("SkillFx"):FireAllClients(payload)
end

local function trySpend(state: CombatState, resource: Types.AbilityResource, cost: number): boolean
	if resource == "Stamina" then
		if state.stamina < cost then
			return false
		end
		state.stamina -= cost
		state.lastStaminaUseAt = now()
	elseif resource == "Mana" then
		if state.mana < cost then
			return false
		end
		state.mana -= cost
	else
		if state.ultimateCharge < cost then
			return false
		end
		state.ultimateCharge -= cost
	end
	return true
end

-- Velocidade de andar certa agora: parado numa sequência, a da classe, ou com o bônus da Flecha Veloz.
local function refreshWalkSpeed(player: Player)
	local state = states[player]
	local humanoid = getHumanoid(player)
	if not state or not humanoid or humanoid.Health <= 0 then
		return
	end
	local t = now()
	if t < state.channelUntil then
		humanoid.WalkSpeed = 0
		return
	end
	local bonus = if t < state.buffUntil then state.speedBonus else 0
	humanoid.WalkSpeed = ProgressionService.getClass(player).walkSpeed * (1 + bonus)
end

-- Prende o personagem parado por `duration` segundos (sem andar, atacar ou esquivar) e solta no fim.
local function channel(player: Player, state: CombatState, t: number, duration: number)
	state.channelUntil = math.max(state.channelUntil, t + duration)
	refreshWalkSpeed(player)
	task.delay(duration + 0.02, function()
		if states[player] == state and now() >= state.channelUntil then
			refreshWalkSpeed(player)
		end
	end)
end

local function showAura(character: Model, duration: number)
	local old = character:FindFirstChild(AURA_NAME)
	if old then
		old:Destroy()
	end
	local aura = Instance.new("Highlight")
	aura.Name = AURA_NAME
	aura.FillColor = AURA_FILL
	aura.FillTransparency = 0.75
	aura.OutlineColor = AURA_OUTLINE
	aura.OutlineTransparency = 0.2
	aura.DepthMode = Enum.HighlightDepthMode.Occluded
	aura.Parent = character
	Debris:AddItem(aura, duration)
end

local function clearBuffAttributes(player: Player)
	player:SetAttribute(Keys.PlayerAttr.Aura, "")
	player:SetAttribute(Keys.PlayerAttr.AuraUntil, 0)
	player:SetAttribute(Keys.PlayerAttr.DamageReduction, 0)
	player:SetAttribute(Keys.PlayerAttr.SpeedBonus, 0)
	player:SetAttribute(Keys.PlayerAttr.AttackSpeedBonus, 0)
end

-- Habilidade em si mesmo (Foco Interior, Bastião Dourado, Flecha Veloz): cura na hora e os bônus por `duration`.
-- Usar de novo com o efeito ativo renova a duração (não acumula).
local function applySelfBuff(player: Player, state: CombatState, def: Types.SelfBuffAbilityDef, t: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	if def.healFraction > 0 then
		local before = humanoid.Health
		humanoid.Health = math.min(humanoid.MaxHealth, before + humanoid.MaxHealth * def.healFraction)
		local healed = math.floor(humanoid.Health - before)
		if healed > 0 then
			local payload: Remotes.CombatFeedbackPayload = {
				target = character,
				attacker = player,
				damage = healed,
				isCrit = false,
				isFinisher = false,
				isHeal = true,
			}
			Remotes.get("CombatFeedback"):FireAllClients(payload)
		end
	end

	if def.damageBonus > 0 and def.duration > 0 then
		state.damageBonus = def.damageBonus
		state.damageBonusUntil = t + def.duration
		player:SetAttribute(Keys.PlayerAttr.DamageBonus, def.damageBonus)
		player:SetAttribute(Keys.PlayerAttr.DamageBonusUntil, state.damageBonusUntil)
	end
	if def.aura == FOCUS_AURA then
		showAura(character, def.duration)
		return
	end

	-- Bônus de defesa e velocidade (um efeito destes por vez: o novo substitui o anterior).
	state.damageReduction = def.damageReduction or 0
	state.speedBonus = def.speedBonus or 0
	state.attackSpeedBonus = def.attackSpeedBonus or 0
	state.buffUntil = t + def.duration
	state.buffToken += 1
	local token = state.buffToken
	player:SetAttribute(Keys.PlayerAttr.Aura, def.aura)
	player:SetAttribute(Keys.PlayerAttr.AuraUntil, state.buffUntil)
	player:SetAttribute(Keys.PlayerAttr.DamageReduction, state.damageReduction)
	player:SetAttribute(Keys.PlayerAttr.SpeedBonus, state.speedBonus)
	player:SetAttribute(Keys.PlayerAttr.AttackSpeedBonus, state.attackSpeedBonus)
	refreshWalkSpeed(player)
	task.delay(def.duration + 0.02, function()
		if states[player] == state and state.buffToken == token then
			state.damageReduction, state.speedBonus, state.attackSpeedBonus = 0, 0, 0
			clearBuffAttributes(player)
			refreshWalkSpeed(player)
		end
	end)
end

-- Golpe em círculo (ex.: Chute Giratório): acerta todos em volta e empurra cada um para longe do personagem.
local function strikeCircle(player: Player, root: BasePart, def: Types.StrikeAbilityDef)
	local origin = root.Position
	for _, enemy in queryEnemiesInRadius(player, origin, def.range + Combat.rangeTolerance) do
		local primary = enemy.PrimaryPart
		local offset = if primary then (primary.Position - origin) * Vector3.new(1, 0, 1) else Vector3.zero
		local direction = if offset.Magnitude > 1e-3 then offset.Unit else root.CFrame.LookVector
		damageEnemy(player, enemy, def.baseDamage, def.damageType, direction, def.knockback, true, true)
		stunEnemy(enemy, def.stun or 0)
	end
end

-- Golpe em leque na mira (Correntes de Mana): os mais perto dentro do ângulo, com dano e atordoamento.
local function strikeCone(player: Player, root: BasePart, def: Types.StrikeAbilityDef, aim: Vector3)
	local origin = root.Position
	local flatAim = Vector3.new(aim.X, 0, aim.Z).Unit
	local cosLimit = math.cos(math.rad((def.angle or 60) / 2))
	type Candidate = { enemy: Model, distance: number }
	local candidates: { Candidate } = {}
	for _, enemy in queryEnemiesInRadius(player, origin, def.range + Combat.rangeTolerance) do
		local primary = enemy.PrimaryPart
		if primary then
			local offset = (primary.Position - origin) * Vector3.new(1, 0, 1)
			if offset.Magnitude < 2 or offset.Unit:Dot(flatAim) >= cosLimit then
				table.insert(candidates, { enemy = enemy, distance = offset.Magnitude })
			end
		end
	end
	table.sort(candidates, function(a: Candidate, b: Candidate): boolean
		return a.distance < b.distance
	end)
	local hit: { Model } = {}
	for index, candidate in candidates do
		if def.maxTargets and index > def.maxTargets then
			break
		end
		local primary = candidate.enemy.PrimaryPart
		local direction = if primary then (primary.Position - origin) else flatAim
		damageEnemy(player, candidate.enemy, def.baseDamage, def.damageType, direction, def.knockback, true, true)
		stunEnemy(candidate.enemy, def.stun or 0)
		table.insert(hit, candidate.enemy)
	end
	sendFx({
		caster = player,
		fx = def.id,
		origin = origin,
		target = origin + flatAim * def.range,
		duration = def.stun,
		targets = hit,
	})
end

-- Sequência de golpes à frente (ex.: Rajada de Cem Punhos, Tempestade de Lâminas). O jogador fica parado (sem andar,
-- atacar nem esquivar) até o fim; a direção é escolhida no início (assistência de mira) e não muda.
local function runBarrage(player: Player, state: CombatState, root: BasePart, def: Types.BarrageAbilityDef, t: number)
	local duration = def.hits * def.hitInterval
	channel(player, state, t, duration)
	state.nextAttackAt = math.max(state.nextAttackAt, t + duration + def.recovery)
	local range = def.range + Combat.rangeTolerance
	local direction = aimDirection(root, range)

	task.spawn(function()
		for i = 1, def.hits do
			-- Morreu ou renasceu no meio: para (o personagem novo já nasce com a velocidade normal).
			if states[player] ~= state or not getAliveRoot(player) then
				return
			end
			local isLast = i == def.hits
			local damage = if isLast then def.finalDamage else def.baseDamage
			local knockback = if isLast then def.finalKnockback else 0
			for _, enemy in queryEnemies(player, root, direction, range, def.width) do
				damageEnemy(player, enemy, damage, def.damageType, direction, knockback, isLast, false)
			end
			task.wait(def.hitInterval)
		end
	end)
end

-- ===== Tiros (ataque básico à distância, Flecha Perfurante, Feixe) =====

-- Mira vinda do cliente: Vector3 finito e não nulo -> direção horizontal unitária. nil = inválida.
local function parseAim(value: unknown): Vector3?
	if typeof(value) ~= "Vector3" then
		return nil
	end
	local v = value :: Vector3
	if v ~= v or math.abs(v.X) > MAX_AIM_COMPONENT or math.abs(v.Z) > MAX_AIM_COMPONENT then
		return nil
	end
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude < 1e-3 or flat.Magnitude ~= flat.Magnitude then
		return nil
	end
	return flat.Unit
end

local function parsePoint(value: unknown): Vector3?
	if typeof(value) ~= "Vector3" then
		return nil
	end
	local v = value :: Vector3
	if v ~= v or math.abs(v.X) > 1e6 or math.abs(v.Y) > 1e6 or math.abs(v.Z) > 1e6 then
		return nil
	end
	return v
end

local function shotOrigin(root: BasePart): Vector3
	return root.Position + Vector3.new(0, SHOT_HEIGHT, 0)
end

-- Projétil do ataque básico: acerta o primeiro inimigo no caminho (paredes param), depois de distância ÷ velocidade.
-- O 3º orbe do Mago explode (`splashRadius`).
local function fireProjectile(
	player: Player,
	root: BasePart,
	aim: Vector3,
	hit: Types.ComboHitDef,
	classDef: Types.ClassDef,
	ranged: Types.RangedDef,
	comboIndex: number
)
	local origin = shotOrigin(root)
	local direction = Formulas.snapAim(origin, aim, enemyPositions(), hit.range, ranged.aimAngle)
	local free = wallDistance(origin, direction, hit.range)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = CollectionService:GetTagged(Keys.Tags.Enemy)
	local result = workspace:Spherecast(origin, math.max(hit.width / 2, 0.5), direction * free, params)
	local enemy = if result then enemyFromPart(result.Instance) else nil
	local impact = if result then origin + direction * result.Distance else origin + direction * free
	if not enemy then
		-- inimigo colado no personagem: o Spherecast não vê peças que já tocam a esfera no começo
		local close =
			enemiesFromParts(workspace:GetPartBoundsInRadius(origin + direction * 1.5, 2, enemyOverlapParams()))
		if close[1] and close[1].PrimaryPart then
			enemy = close[1]
			impact = (close[1].PrimaryPart :: BasePart).Position
		end
	end
	local breakables = breakableParams()
	if breakables then
		local length = (impact - origin).Magnitude + 1
		local box = CFrame.lookAt(origin, origin + direction) * CFrame.new(0, 0, -length / 2)
		notifyBreakables(
			player,
			workspace:GetPartBoundsInBox(box, Vector3.new(hit.width, hit.width, length), breakables)
		)
	end
	sendFx({
		caster = player,
		fx = ranged.fx,
		origin = origin,
		target = impact,
		value = ranged.projectileSpeed,
		index = comboIndex,
	})
	local travel = (impact - origin).Magnitude / ranged.projectileSpeed
	task.delay(travel, function()
		if hit.splashRadius and hit.splashRadius > 0 then
			for _, target in queryEnemiesInRadius(player, impact, hit.splashRadius) do
				damageEnemy(
					player,
					target,
					hit.baseDamage,
					classDef.comboDamageType,
					direction,
					hit.knockback,
					hit.isFinisher,
					true
				)
			end
		elseif enemy then
			damageEnemy(
				player,
				enemy,
				hit.baseDamage,
				classDef.comboDamageType,
				direction,
				hit.knockback,
				hit.isFinisher,
				true
			)
		end
	end)
end

-- Tiro que atravessa (Flecha Perfurante): todos na linha até a parede, cada um quando a flecha passa por ele.
local function fireLine(player: Player, root: BasePart, def: Types.LineAbilityDef, aim: Vector3)
	local origin = shotOrigin(root)
	local direction = Formulas.snapAim(origin, aim, enemyPositions(), def.length, 15)
	local length = wallDistance(origin, direction, def.length)
	sendFx({ caster = player, fx = def.id, origin = origin, target = origin + direction * length, value = def.speed })
	for _, enemy in queryBox(player, origin, direction, length, def.width) do
		local primary = enemy.PrimaryPart
		local along = if primary then math.max((primary.Position - origin):Dot(direction), 0) else 0
		task.delay(along / def.speed, function()
			damageEnemy(player, enemy, def.baseDamage, def.damageType, direction, def.knockback, true, true)
		end)
	end
end

-- Feixe contínuo (Feixe de Mana): parado, pulsos que acertam todos na linha (a direção fica a do começo).
local function runBeam(
	player: Player,
	state: CombatState,
	root: BasePart,
	def: Types.BeamAbilityDef,
	aim: Vector3,
	t: number
)
	local duration = def.ticks * def.tickInterval
	channel(player, state, t, duration)
	state.nextAttackAt = math.max(state.nextAttackAt, t + duration + def.recovery)
	local origin = shotOrigin(root)
	local direction = Formulas.snapAim(origin, aim, enemyPositions(), def.length, 20)
	local length = wallDistance(origin, direction, def.length)
	sendFx({
		caster = player,
		fx = def.id,
		origin = origin,
		target = origin + direction * length,
		duration = duration,
	})
	task.spawn(function()
		for _ = 1, def.ticks do
			if states[player] ~= state or not getAliveRoot(player) then
				return
			end
			for _, enemy in queryBox(player, origin, direction, length, def.width) do
				damageEnemy(player, enemy, def.tickDamage, def.damageType, direction, 0, false, true)
			end
			task.wait(def.tickInterval)
		end
	end)
end

-- ===== Avanço com cargas (Investida Rubra) =====

local function replicateCharges(player: Player, def: Types.DashAbilityDef, state: CombatState)
	local used = state.chargesUsed[def.id] or 0
	setIfChanged(player, Keys.abilityChargesAttr(def.id), def.charges - used)
end

-- Fecha a sequência de avanços: a recarga começa no último uso.
local function closeChain(player: Player, state: CombatState, def: Types.DashAbilityDef, lastUse: number)
	state.chargesUsed[def.id] = 0
	state.chainUntil[def.id] = 0
	state.abilityReadyAt[def.id] = math.max(lastUse + def.cooldown, now())
	player:SetAttribute(Keys.abilityReadyAttr(def.id), state.abilityReadyAt[def.id])
	replicateCharges(player, def, state)
end

local function runDash(
	player: Player,
	state: CombatState,
	root: BasePart,
	def: Types.DashAbilityDef,
	aim: Vector3,
	t: number
)
	local used = (state.chargesUsed[def.id] or 0) + 1
	state.chargesUsed[def.id] = used
	if used == 1 then
		state.chainUntil[def.id] = t + def.chainWindow
		local token = (state.chainToken[def.id] or 0) + 1
		state.chainToken[def.id] = token
		task.delay(def.chainWindow, function()
			-- a janela acabou sem gastar todas as cargas: a recarga começa
			if
				states[player] == state
				and state.chainToken[def.id] == token
				and (state.chargesUsed[def.id] or 0) > 0
			then
				closeChain(player, state, def, state.abilityReadyAt[def.id] - def.chainGap)
			end
		end)
	end
	if used >= def.charges then
		state.chainToken[def.id] = (state.chainToken[def.id] or 0) + 1
		closeChain(player, state, def, t)
	else
		state.abilityReadyAt[def.id] = t + def.chainGap
		player:SetAttribute(Keys.abilityReadyAttr(def.id), state.abilityReadyAt[def.id])
		replicateCharges(player, def, state)
	end
	-- o cliente move o personagem (Motion.push); aqui, a faixa do avanço a partir de onde ele está
	local origin = root.Position
	local length = wallDistance(origin, aim, def.distance + Combat.rangeTolerance)
	state.invulnerableUntil = math.max(state.invulnerableUntil, t + def.duration)
	sendFx({ caster = player, fx = def.id, origin = origin, target = origin + aim * length, duration = def.duration })
	task.delay(def.duration * 0.5, function()
		for _, enemy in queryBox(player, origin, aim, length + 1, def.width) do
			damageEnemy(player, enemy, def.baseDamage, def.damageType, aim, 25, true, true)
		end
	end)
end

-- ===== Golpe que cai num ponto (Juízo do Dragão, Explosão Etérea) =====

local function chooseTarget(root: BasePart, aim: Vector3?, range: number, angle: number): Vector3?
	local origin = root.Position
	local flatAim = if aim then aim else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local cosLimit = math.cos(math.rad(angle))
	local best: Vector3? = nil
	local bestDistance = math.huge
	for _, position in enemyPositions() do
		local offset = (position - origin) * Vector3.new(1, 0, 1)
		local distance = offset.Magnitude
		if distance <= range and distance < bestDistance and (distance < 3 or offset.Unit:Dot(flatAim) >= cosLimit) then
			best = position
			bestDistance = distance
		end
	end
	return best
end

local function runSkyStrike(
	player: Player,
	state: CombatState,
	root: BasePart,
	def: Types.SkyStrikeAbilityDef,
	aim: Vector3?,
	t: number
)
	channel(player, state, t, def.root)
	state.nextAttackAt = math.max(state.nextAttackAt, t + def.root + def.recovery)
	local flatAim = aim or Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local targetPosition = chooseTarget(root, aim, def.targetRange, SKY_AIM_ANGLE)
		or (root.Position + flatAim * def.fallback)
	local point = groundAt(targetPosition)
	sendFx({
		caster = player,
		fx = def.id,
		origin = root.Position,
		target = point,
		value = def.delay,
		radius = def.radius,
	})
	task.delay(def.delay, function()
		if states[player] ~= state then
			return
		end
		for _, enemy in queryEnemiesInRadius(player, point + Vector3.new(0, 2, 0), def.radius) do
			local primary = enemy.PrimaryPart
			local away = if primary then primary.Position - point else flatAim
			damageEnemy(player, enemy, def.baseDamage, def.damageType, away, def.knockback, true, false)
			stunEnemy(enemy, def.stun or 0)
		end
	end)
end

-- ===== Escudo (Proteção Mágica) =====

local function applyShield(target: Player, amount: number, duration: number)
	local state = states[target]
	if not state or amount <= 0 then
		return
	end
	local t = now()
	state.shield = if t < state.shieldUntil then math.max(state.shield, amount) else amount
	state.shieldUntil = t + duration
	target:SetAttribute(Keys.PlayerAttr.ShieldMax, math.ceil(state.shield))
	target:SetAttribute(Keys.PlayerAttr.ShieldUntil, state.shieldUntil)
	replicateShield(target, state)
	task.delay(duration + 0.02, function()
		if states[target] == state and now() >= state.shieldUntil then
			state.shield = 0
			replicateShield(target, state)
		end
	end)
end

local function runWard(player: Player, root: BasePart, def: Types.WardAbilityDef)
	local protected: { Model } = {}
	for _, other in Players:GetPlayers() do
		local otherRoot = getAliveRoot(other)
		local humanoid = getHumanoid(other)
		local character = other.Character
		if otherRoot and humanoid and character and (otherRoot.Position - root.Position).Magnitude <= def.radius then
			applyShield(other, def.shieldFlat + humanoid.MaxHealth * def.shieldFraction, def.duration)
			table.insert(protected, character)
		end
	end
	sendFx({
		caster = player,
		fx = def.id,
		origin = root.Position,
		radius = def.radius,
		duration = def.duration,
		targets = protected,
	})
end

-- ===== Chuva de Flechas =====

local function runRain(
	player: Player,
	state: CombatState,
	root: BasePart,
	def: Types.RainAbilityDef,
	point: Vector3?,
	aim: Vector3?
)
	local origin = root.Position
	local wanted = point
	if not wanted then
		-- sem ponto (toque, controle): o inimigo mais perto na mira, ou um pouco à frente
		local flatAim = aim or Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
		wanted = chooseTarget(root, aim, def.maxRange, 90) or (origin + flatAim * 14)
	end
	local chosen = wanted :: Vector3
	local offset = (chosen - origin) * Vector3.new(1, 0, 1)
	if offset.Magnitude > def.maxRange + RAIN_TOLERANCE then
		offset = offset.Unit * def.maxRange
	end
	local center = groundAt(Vector3.new(origin.X + offset.X, math.max(chosen.Y, origin.Y - 20), origin.Z + offset.Z))
	local duration = def.ticks * def.tickInterval
	sendFx({
		caster = player,
		fx = def.id,
		origin = origin,
		target = center,
		value = def.delay,
		radius = def.radius,
		duration = duration,
	})
	task.spawn(function()
		task.wait(def.delay)
		for _ = 1, def.ticks do
			if states[player] ~= state then
				return
			end
			for _, enemy in queryEnemiesInRadius(player, center + Vector3.new(0, 2, 0), def.radius) do
				damageEnemy(player, enemy, def.tickDamage, def.damageType, Vector3.zero, 0, false, true)
			end
			task.wait(def.tickInterval)
		end
	end)
end

-- ===== Flecha de Ícaro =====

local function runVolley(
	player: Player,
	state: CombatState,
	root: BasePart,
	def: Types.VolleyAbilityDef,
	aim: Vector3?,
	t: number
)
	local total = def.firstShot + def.shots * def.shotInterval + 0.3
	channel(player, state, t, total)
	state.nextAttackAt = math.max(state.nextAttackAt, t + total + def.recovery)
	sendFx({ caster = player, fx = def.id, origin = root.Position, value = def.riseHeight, duration = total })
	task.spawn(function()
		task.wait(def.firstShot)
		for index = 1, def.shots do
			local currentRoot = getAliveRoot(player)
			if states[player] ~= state or not currentRoot then
				return
			end
			local from = shotOrigin(currentRoot)
			local target = chooseTarget(currentRoot, aim, def.range, 180)
			if target then
				local impact = groundAt(target)
				local aimPoint = Vector3.new(target.X, math.max(impact.Y + 1.5, target.Y - 1), target.Z)
				sendFx({
					caster = player,
					fx = `{def.id}Tiro`,
					origin = from,
					target = aimPoint,
					value = def.speed,
					index = index,
				})
				local direction = aimPoint - from
				task.delay(direction.Magnitude / def.speed, function()
					for _, enemy in queryEnemiesInRadius(player, aimPoint, def.splashRadius) do
						damageEnemy(
							player,
							enemy,
							def.baseDamage,
							def.damageType,
							direction,
							15,
							index == def.shots,
							false
						)
					end
				end)
			end
			task.wait(def.shotInterval)
		end
	end)
end

-- ===== Pedidos dos clientes =====

local function onAttackRequest(player: Player, aimValue: unknown)
	local state = states[player]
	local root = getAliveRoot(player)
	if not state or not root then
		return
	end
	local t = now()
	if t + Combat.serverTimingTolerance < math.max(state.nextAttackAt, state.channelUntil) then
		return -- ainda na recuperação do golpe anterior (ou no meio de uma sequência)
	end

	local classDef = ProgressionService.getClass(player)
	local combo = classDef.combo
	state.comboIndex = if t > state.comboExpiresAt then 1 else state.comboIndex % #combo + 1
	local hit = combo[state.comboIndex]
	local recovery = hit.recovery
	if t < state.buffUntil and state.attackSpeedBonus > 0 then
		recovery *= 1 - state.attackSpeedBonus
	end
	state.nextAttackAt = t + recovery
	state.comboExpiresAt = t + recovery + Combat.comboWindow

	local ranged = classDef.ranged
	if ranged then
		local aim = parseAim(aimValue) or Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
		fireProjectile(player, root, aim, hit, classDef, ranged, state.comboIndex)
		return
	end
	local range = hit.range + Combat.rangeTolerance
	local direction = aimDirection(root, range)
	for _, enemy in queryEnemies(player, root, direction, range, hit.width) do
		damageEnemy(
			player,
			enemy,
			hit.baseDamage,
			classDef.comboDamageType,
			direction,
			hit.knockback,
			hit.isFinisher,
			true
		)
	end
end

local function onDodgeRequest(player: Player)
	local state = states[player]
	if not state or not getAliveRoot(player) then
		return
	end
	local t = now()
	if t + Combat.serverTimingTolerance < math.max(state.dodgeReadyAt, state.channelUntil) then
		return -- em recarga, ou preso numa sequência
	end
	if not trySpend(state, "Stamina", Combat.dodge.staminaCost) then
		return
	end
	state.dodgeReadyAt = t + Combat.dodge.cooldown
	state.invulnerableUntil = t + Combat.dodge.invulnerableTime
	player:SetAttribute(Keys.PlayerAttr.DodgeReadyAt, state.dodgeReadyAt)
end

local function onAbilityRequest(player: Player, abilityId: unknown, aimValue: unknown, targetValue: unknown)
	-- Validação do que veio do cliente: tipo, tamanho e se a classe do jogador tem essa habilidade.
	if typeof(abilityId) ~= "string" or #abilityId > MAX_ABILITY_ID_LENGTH then
		return
	end
	local classDef = ProgressionService.getClass(player)
	local def = Abilities[abilityId]
	local isClassAbility = table.find(classDef.abilities, abilityId) ~= nil or classDef.ultimate == abilityId
	if not def or not isClassAbility then
		return
	end

	local state = states[player]
	local root = getAliveRoot(player)
	if not state or not root then
		return
	end
	local t = now()
	if t + Combat.serverTimingTolerance < math.max(state.abilityReadyAt[abilityId] or 0, state.channelUntil) then
		return -- em recarga, ou preso numa sequência
	end
	if def.kind == "Dash" and (state.chargesUsed[abilityId] or 0) > 0 and t > (state.chainUntil[abilityId] or 0) then
		return -- a sequência acabou: a recarga já começou (o fechamento chega em instantes)
	end
	if not trySpend(state, def.resource, def.cost) then
		return
	end
	if def.resource == "Ultimate" then
		replicateUltimate(player, state)
	end
	if def.kind ~= "Dash" then
		state.abilityReadyAt[abilityId] = t + def.cooldown
		player:SetAttribute(Keys.abilityReadyAttr(abilityId), state.abilityReadyAt[abilityId])
	end
	state.nextAttackAt = math.max(state.nextAttackAt, t + def.recovery)
	state.comboExpiresAt = 0 -- habilidade quebra o combo

	local aim = parseAim(aimValue)
	local flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local facing = if flatLook.Magnitude > 1e-3 then flatLook.Unit else Vector3.new(0, 0, -1)

	if def.kind == "Strike" then
		if def.shape == "Circle" then
			strikeCircle(player, root, def)
		elseif def.shape == "Cone" then
			strikeCone(player, root, def, aim or facing)
		else
			local range = def.range + Combat.rangeTolerance
			local direction = aimDirection(root, range)
			for _, enemy in queryEnemies(player, root, direction, range, def.width) do
				damageEnemy(player, enemy, def.baseDamage, def.damageType, direction, def.knockback, true, true)
				stunEnemy(enemy, def.stun or 0)
			end
		end
	elseif def.kind == "Barrage" then
		runBarrage(player, state, root, def, t)
	elseif def.kind == "SelfBuff" then
		applySelfBuff(player, state, def, t)
	elseif def.kind == "Dash" then
		runDash(player, state, root, def, aim or facing, t)
	elseif def.kind == "SkyStrike" then
		runSkyStrike(player, state, root, def, aim, t)
	elseif def.kind == "Beam" then
		runBeam(player, state, root, def, aim or facing, t)
	elseif def.kind == "Line" then
		fireLine(player, root, def, aim or facing)
	elseif def.kind == "Ward" then
		runWard(player, root, def)
	elseif def.kind == "Rain" then
		runRain(player, state, root, def, parsePoint(targetValue), aim)
	elseif def.kind == "Volley" then
		runVolley(player, state, root, def, aim, t)
	end
end

local function resetState(player: Player)
	local old = states[player]
	local state = newState(player)
	-- A barra de ultimate fica com o jogador ao morrer; zera só ao entrar na torre (CombatService.resetUltimate).
	state.ultimateCharge = if old then old.ultimateCharge else 0
	states[player] = state
	replicateUltimate(player, state)
	-- Morreu/renasceu (ou trocou de personagem): os efeitos acabam (a aura some junto com o personagem antigo).
	player:SetAttribute(Keys.PlayerAttr.DamageBonus, 0)
	player:SetAttribute(Keys.PlayerAttr.DamageBonusUntil, 0)
	clearBuffAttributes(player)
	player:SetAttribute(Keys.PlayerAttr.Shield, 0)
	player:SetAttribute(Keys.PlayerAttr.ShieldMax, 0)
	player:SetAttribute(Keys.PlayerAttr.ShieldUntil, 0)
	local classDef = ProgressionService.getClass(player)
	for _, abilityId in classDef.abilities do
		local def = Abilities[abilityId]
		if def and def.kind == "Dash" then
			player:SetAttribute(Keys.abilityChargesAttr(abilityId), def.charges)
		end
	end
	local attributes = ProgressionService.getEffectiveAttributes(player)
	replicateResources(player, state, Formulas.maxStamina(classDef, attributes), Formulas.maxMana(classDef, attributes))
end

local function onPlayerAdded(player: Player)
	resetState(player)
	player.CharacterAdded:Connect(function()
		resetState(player)
	end)
end

-- Poção de stamina: soma `fraction` da stamina máxima.
local function maxResources(player: Player): (number, number)
	local classDef = ProgressionService.getClass(player)
	local attributes = ProgressionService.getEffectiveAttributes(player)
	return Formulas.maxStamina(classDef, attributes), Formulas.maxMana(classDef, attributes)
end

-- Poções: soma `fraction` do máximo do recurso (stamina ou mana).
function CombatService.addResource(player: Player, resource: Types.ResourceType, fraction: number)
	local state = states[player]
	if not state then
		return
	end
	local maxStamina, maxMana = maxResources(player)
	if resource == "Stamina" then
		state.stamina = math.min(maxStamina, state.stamina + maxStamina * fraction)
	else
		state.mana = math.min(maxMana, state.mana + maxMana * fraction)
	end
	replicateResources(player, state, maxStamina, maxMana)
end

function CombatService.isResourceFull(player: Player, resource: Types.ResourceType): boolean
	local state = states[player]
	if not state then
		return true
	end
	local maxStamina, maxMana = maxResources(player)
	return if resource == "Stamina" then state.stamina >= maxStamina else state.mana >= maxMana
end

-- SÓ PARA TESTES (DevService, só no Studio): define o valor atual de um recurso.
function CombatService.debugSetResource(player: Player, resource: Types.ResourceType, value: number)
	local state = states[player]
	if not state then
		return
	end
	local maxStamina, maxMana = maxResources(player)
	if resource == "Stamina" then
		state.stamina = math.clamp(value, 0, maxStamina)
		state.lastStaminaUseAt = now()
	else
		state.mana = math.clamp(value, 0, maxMana)
	end
	replicateResources(player, state, maxStamina, maxMana)
end

-- Barra de ultimate vazia. Chamado ao ENTRAR na torre: não dá para chegar com a ultimate carregada no lobby.
function CombatService.resetUltimate(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.ultimateCharge = 0
	replicateUltimate(player, state)
end

-- SÓ PARA TESTES (DevService, só no Studio): define a carga da barra de ultimate (0 a 100).
function CombatService.debugSetUltimate(player: Player, value: number)
	local state = states[player]
	if not state then
		return
	end
	state.ultimateCharge = math.clamp(value, 0, ULTIMATE_MAX)
	replicateUltimate(player, state)
end

-- SÓ PARA TESTES (DevService): zera as recargas e as cargas do jogador.
function CombatService.debugResetCooldowns(player: Player)
	local state = states[player]
	if not state then
		return
	end
	for abilityId in state.abilityReadyAt do
		state.abilityReadyAt[abilityId] = 0
		player:SetAttribute(Keys.abilityReadyAttr(abilityId), 0)
	end
	for abilityId in state.chargesUsed do
		state.chargesUsed[abilityId] = 0
		state.chainToken[abilityId] = (state.chainToken[abilityId] or 0) + 1
		local def = Abilities[abilityId]
		if def and def.kind == "Dash" then
			player:SetAttribute(Keys.abilityChargesAttr(abilityId), def.charges)
		end
	end
end

-- Stamina e mana cheias (checkpoint).
function CombatService.restoreResources(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local classDef = ProgressionService.getClass(player)
	local attributes = ProgressionService.getEffectiveAttributes(player)
	state.stamina = Formulas.maxStamina(classDef, attributes)
	state.mana = Formulas.maxMana(classDef, attributes)
	replicateResources(player, state, state.stamina, state.mana)
end

-- Usado por quem causa dano ao jogador (mobs, M3): durante a esquiva o jogador não toma dano.
function CombatService.isInvulnerable(player: Player): boolean
	local state = states[player]
	return state ~= nil and now() < state.invulnerableUntil
end

-- Dano em um jogador (vindo de mobs). Respeita a invencibilidade da esquiva, a Defesa do jogador (com a armadura da
-- classe), a fragilidade da classe, o Bastião Dourado, a Ressonância (corta uma fração do dano) e o escudo da Proteção
-- Mágica (absorve antes da vida). Devolve true se o dano foi aplicado.
function CombatService.damagePlayer(player: Player, rawDamage: number): boolean
	if CombatService.isInvulnerable(player) then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local classDef = ProgressionService.getClass(player)
	local attributes = ProgressionService.getEffectiveAttributes(player)
	local factor = Formulas.damageTakenFactor(classDef, attributes)
	local state = states[player]
	local t = now()
	if state and t < state.buffUntil then
		factor *= 1 - state.damageReduction
	end
	local reduction = Formulas.resonanceReduction(ProgressionService.getResonance(player))
	local damage = math.max(1, math.round(rawDamage * factor * (1 - reduction)))

	if state and t < state.shieldUntil and state.shield > 0 then
		local absorbed = math.min(state.shield, damage)
		state.shield -= absorbed
		damage -= absorbed
		replicateShield(player, state)
		local shieldPayload: Remotes.CombatFeedbackPayload = {
			target = character,
			attacker = nil,
			damage = math.round(absorbed),
			isCrit = false,
			isFinisher = false,
			isShield = true,
		}
		Remotes.get("CombatFeedback"):FireAllClients(shieldPayload)
		if damage <= 0 then
			return true
		end
	end

	local lost = math.min(damage, humanoid.Health)
	humanoid.Health = math.max(humanoid.Health - damage, 0)
	addUltimateCharge(player, lost / Combat.ultimate.damageTakenToFill * ULTIMATE_MAX)

	local payload: Remotes.CombatFeedbackPayload = {
		target = character,
		attacker = nil,
		damage = damage,
		isCrit = false,
		isFinisher = false,
	}
	Remotes.get("CombatFeedback"):FireAllClients(payload)
	return true
end

-- Dano de ambiente (lava da arena): valor fixo, sem Defesa, sem Ressonância e sem a esquiva; também NÃO carrega a
-- ultimate (ficar na lava não pode virar um jeito de encher a barra). Devolve true se o dano foi aplicado.
function CombatService.environmentDamage(player: Player, damage: number): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or damage <= 0 then
		return false
	end
	humanoid.Health = math.max(humanoid.Health - damage, 0)
	local payload: Remotes.CombatFeedbackPayload = {
		target = character,
		attacker = nil,
		damage = damage,
		isCrit = false,
		isFinisher = false,
	}
	Remotes.get("CombatFeedback"):FireAllClients(payload)
	return true
end

-- Quem trata os golpes nas peças quebráveis (SecretService). Um só.
function CombatService.setBreakableHandler(handler: (player: Player, part: BasePart) -> ())
	breakableHandler = handler
end

function CombatService.init()
	Remotes.get("AttackRequest").OnServerEvent:Connect(onAttackRequest)
	Remotes.get("DodgeRequest").OnServerEvent:Connect(onDodgeRequest)
	Remotes.get("AbilityRequest").OnServerEvent:Connect(onAbilityRequest)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

-- SÓ PARA TESTES no Studio (DevService): dano de um golpe antes do crítico e da Defesa do alvo (determinístico).
function CombatService.debugRawDamage(player: Player, baseDamage: number, damageType: Types.DamageType): number
	return (computeRawDamage(player, baseDamage, damageType))
end

-- Regeneração de stamina (depois de um tempo sem gastar) e de mana (contínua, no ritmo da classe).
function CombatService.start()
	while true do
		local dt = task.wait(RESOURCE_TICK)
		local t = now()
		for player, state in states do
			local classDef = ProgressionService.getClass(player)
			local attributes = ProgressionService.getEffectiveAttributes(player)
			local maxStamina = Formulas.maxStamina(classDef, attributes)
			local maxMana = Formulas.maxMana(classDef, attributes)
			-- O máximo pode cair (ex.: trocou a arma que dava Destreza): nunca mostrar 110/100.
			state.stamina = math.min(state.stamina, maxStamina)
			state.mana = math.min(state.mana, maxMana)
			if t - state.lastStaminaUseAt >= Combat.staminaRegenDelay then
				state.stamina = math.min(maxStamina, state.stamina + Combat.staminaRegenPerSecond * dt)
			end
			state.mana = math.min(maxMana, state.mana + Formulas.manaRegen(classDef) * dt)
			replicateResources(player, state, maxStamina, maxMana)
		end
	end
end

return CombatService
