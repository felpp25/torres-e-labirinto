--!strict
-- Combate: recebe as INTENÇÕES do cliente (atacar, esquivar, usar habilidade), valida e aplica o resultado.
-- O servidor decide tudo: em que golpe do combo o jogador está, recargas, custo, hitbox, dano, crítico, empurrão.
-- O cliente nunca informa alvo, posição ou dano.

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
	channelUntil: number, -- até quando está preso numa sequência de golpes (Rajada): sem andar, atacar ou esquivar
}

local RESOURCE_TICK = 0.1 -- s entre atualizações de regeneração
local MAX_ABILITY_ID_LENGTH = 32
-- Aura do bônus de dano: um Highlight criado pelo servidor, para o grupo ver quem está fortalecido.
local AURA_NAME = "DamageBonusAura"
local AURA_FILL = Color3.fromRGB(90, 160, 255)
local AURA_OUTLINE = Color3.fromRGB(170, 210, 255)
local ULTIMATE_MAX = 100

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

-- Direção do golpe com assistência de mira (mesma função que o cliente usa para o visual).
local function aimDirection(root: BasePart, range: number): Vector3
	local positions: { Vector3 } = {}
	for _, enemy in aliveEnemies() do
		local primary = enemy.PrimaryPart
		if primary then
			table.insert(positions, primary.Position)
		end
	end
	return Formulas.chooseAimDirection(root.Position, root.CFrame.LookVector, positions, range, Combat.aimAssistAngle)
end

local function enemyOverlapParams(): OverlapParams
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = CollectionService:GetTagged(Keys.Tags.Enemy)
	return params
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

-- Inimigos vivos dentro da caixa à frente do personagem (na direção `direction`). Também avisa as peças quebráveis.
local function queryEnemies(player: Player, root: BasePart, direction: Vector3, range: number, width: number): { Model }
	local origin = root.Position
	local boxCFrame = CFrame.lookAt(origin, origin + direction) * CFrame.new(0, 0, -range / 2)
	local size = Vector3.new(width, Combat.hitboxHeight, range)
	local breakables = breakableParams()
	if breakables then
		notifyBreakables(player, workspace:GetPartBoundsInBox(boxCFrame, size, breakables))
	end
	return enemiesFromParts(workspace:GetPartBoundsInBox(boxCFrame, size, enemyOverlapParams()))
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
	local ignore: { Instance } = { enemy }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	Motion.push(root, direction, strength, Combat.knockbackDuration, ignore)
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

-- Habilidade em si mesmo (ex.: Foco Interior): cura na hora e bônus de dano por `duration` segundos.
-- Usar de novo com o bônus ativo renova a duração (não acumula).
local function applySelfBuff(player: Player, state: CombatState, def: Types.SelfBuffAbilityDef, t: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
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

	if def.damageBonus > 0 and def.duration > 0 then
		state.damageBonus = def.damageBonus
		state.damageBonusUntil = t + def.duration
		player:SetAttribute(Keys.PlayerAttr.DamageBonus, def.damageBonus)
		player:SetAttribute(Keys.PlayerAttr.DamageBonusUntil, state.damageBonusUntil)
		showAura(character, def.duration)
	end
end

-- Golpe em círculo (ex.: Chute Giratório): acerta todos em volta e empurra cada um para longe do personagem.
local function strikeCircle(player: Player, root: BasePart, def: Types.StrikeAbilityDef)
	local origin = root.Position
	for _, enemy in queryEnemiesInRadius(player, origin, def.range + Combat.rangeTolerance) do
		local primary = enemy.PrimaryPart
		local offset = if primary then (primary.Position - origin) * Vector3.new(1, 0, 1) else Vector3.zero
		local direction = if offset.Magnitude > 1e-3 then offset.Unit else root.CFrame.LookVector
		damageEnemy(player, enemy, def.baseDamage, def.damageType, direction, def.knockback, true, true)
	end
end

-- Sequência de golpes à frente (ex.: Rajada de Cem Punhos). O jogador fica parado (WalkSpeed 0, sem atacar nem
-- esquivar) até o fim; a direção é escolhida no início (assistência de mira) e não muda.
local function runBarrage(player: Player, state: CombatState, root: BasePart, def: Types.BarrageAbilityDef, t: number)
	local duration = def.hits * def.hitInterval
	state.channelUntil = t + duration
	state.nextAttackAt = math.max(state.nextAttackAt, t + duration + def.recovery)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = 0
	end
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
		if humanoid and humanoid.Parent and humanoid.Health > 0 and states[player] == state then
			humanoid.WalkSpeed = ProgressionService.getClass(player).walkSpeed
		end
	end)
end

local function onAttackRequest(player: Player)
	local state = states[player]
	local root = getAliveRoot(player)
	if not state or not root then
		return
	end
	local t = now()
	if t + Combat.serverTimingTolerance < state.nextAttackAt then
		return -- ainda na recuperação do golpe anterior (ou no meio da Rajada)
	end

	local combo = ProgressionService.getClass(player).combo
	state.comboIndex = if t > state.comboExpiresAt then 1 else state.comboIndex % #combo + 1
	local hit = combo[state.comboIndex]
	state.nextAttackAt = t + hit.recovery
	state.comboExpiresAt = t + hit.recovery + Combat.comboWindow

	local range = hit.range + Combat.rangeTolerance
	local direction = aimDirection(root, range)
	for _, enemy in queryEnemies(player, root, direction, range, hit.width) do
		damageEnemy(player, enemy, hit.baseDamage, "Physical", direction, hit.knockback, hit.isFinisher, true)
	end
end

local function onDodgeRequest(player: Player)
	local state = states[player]
	if not state or not getAliveRoot(player) then
		return
	end
	local t = now()
	if t + Combat.serverTimingTolerance < math.max(state.dodgeReadyAt, state.channelUntil) then
		return -- em recarga, ou preso na Rajada
	end
	if not trySpend(state, "Stamina", Combat.dodge.staminaCost) then
		return
	end
	state.dodgeReadyAt = t + Combat.dodge.cooldown
	state.invulnerableUntil = t + Combat.dodge.invulnerableTime
	player:SetAttribute(Keys.PlayerAttr.DodgeReadyAt, state.dodgeReadyAt)
end

local function onAbilityRequest(player: Player, abilityId: unknown)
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
		return -- em recarga, ou preso na Rajada
	end
	if not trySpend(state, def.resource, def.cost) then
		return
	end
	if def.resource == "Ultimate" then
		replicateUltimate(player, state)
	end
	state.abilityReadyAt[abilityId] = t + def.cooldown
	state.nextAttackAt = math.max(state.nextAttackAt, t + def.recovery)
	state.comboExpiresAt = 0 -- habilidade quebra o combo
	player:SetAttribute(Keys.abilityReadyAttr(abilityId), state.abilityReadyAt[abilityId])

	if def.kind == "Strike" then
		if def.shape == "Circle" then
			strikeCircle(player, root, def)
		else
			local range = def.range + Combat.rangeTolerance
			local direction = aimDirection(root, range)
			for _, enemy in queryEnemies(player, root, direction, range, def.width) do
				damageEnemy(player, enemy, def.baseDamage, def.damageType, direction, def.knockback, true, true)
			end
		end
	elseif def.kind == "Barrage" then
		runBarrage(player, state, root, def, t)
	else
		applySelfBuff(player, state, def, t)
	end
end

local function resetState(player: Player)
	local old = states[player]
	local state = newState(player)
	-- A barra de ultimate fica com o jogador ao morrer; zera só ao entrar na torre (CombatService.resetUltimate).
	state.ultimateCharge = if old then old.ultimateCharge else 0
	states[player] = state
	replicateUltimate(player, state)
	-- Morreu/renasceu: o bônus de dano acaba (a aura some junto com o personagem antigo).
	player:SetAttribute(Keys.PlayerAttr.DamageBonus, 0)
	player:SetAttribute(Keys.PlayerAttr.DamageBonusUntil, 0)
	local classDef = ProgressionService.getClass(player)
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

-- Dano em um jogador (vindo de mobs). Respeita a invencibilidade da esquiva, a Defesa do jogador e a Ressonância
-- (corta uma fração do dano). Devolve true se o dano foi aplicado.
function CombatService.damagePlayer(player: Player, rawDamage: number): boolean
	if CombatService.isInvulnerable(player) then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local attributes = ProgressionService.getEffectiveAttributes(player)
	local afterDefense = Formulas.applyDefense(rawDamage, attributes.Defense)
	local reduction = Formulas.resonanceReduction(ProgressionService.getResonance(player))
	local damage = math.max(1, math.round(afterDefense * (1 - reduction)))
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

-- Regeneração de stamina (depois de um tempo sem gastar) e de mana (contínua).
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
			state.mana = math.min(maxMana, state.mana + Combat.manaRegenPerSecond * dt)
			replicateResources(player, state, maxStamina, maxMana)
		end
	end
end

return CombatService
