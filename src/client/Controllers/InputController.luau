--!strict
-- Entrada do jogador (PC, controle e celular) -> intenções para o servidor.
-- ContextActionService: cada ação vale para teclado/mouse/controle; no celular, o botão na tela é do client/TouchControls.
-- O cliente faz uma PREVISÃO (recarga, stamina, combo, cargas) só para responder na hora; quem decide é o servidor.
--
-- PC: clique = ataque (combo de 3) | Q = esquiva | 1, 2, 3 = habilidades da classe | 4 = ultimate
-- Controle: R2 = ataque | B = esquiva | Y, R1, L2 = habilidades | L1 = ultimate
-- Celular: botões de ataque, esquiva, habilidades e ultimate em volta do pulo (TouchControls)
-- As teclas das habilidades vêm de client/Hotkeys, na ordem das habilidades da classe. Trocar de personagem (outra
-- classe) refaz as ações na hora.
--
-- Mira (client/Aim): as classes de longe atiram para o mouse no PC e para a frente nos outros; a Chuva de Flechas no PC
-- mostra o círculo enquanto a tecla está apertada e cai onde o mouse está ao soltar.

local ContextActionService: ContextActionService = game:GetService("ContextActionService")
local Players: Players = game:GetService("Players")
local CollectionService: CollectionService = game:GetService("CollectionService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = Shared:WaitForChild("Balance")
local Formulas = require(Shared:WaitForChild("Formulas"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Keys = require(Shared:WaitForChild("Keys"))
local Motion = require(Shared:WaitForChild("Motion"))
local Types = require(Shared:WaitForChild("Types"))
local Combat = require(Balance:WaitForChild("Combat"))
local Abilities = require(Balance:WaitForChild("Abilities"))

local ClassState = require(script.Parent.Parent:WaitForChild("ClassState"))
local Aim = require(script.Parent.Parent:WaitForChild("Aim"))
local AreaPreview = require(script.Parent.Parent:WaitForChild("AreaPreview"))
local Hotkeys = require(script.Parent.Parent:WaitForChild("Hotkeys"))
local TouchControls = require(script.Parent.Parent:WaitForChild("TouchControls"))
local CombatFeedbackController = require(script.Parent.CombatFeedbackController)
local AttackAnimationController = require(script.Parent.AttackAnimationController)

local localPlayer = Players.LocalPlayer

local RAIN_PREVIEW_COLOR = Color3.fromRGB(255, 196, 92)
local HOVER_CEILING_MARGIN = 4 -- a Flecha de Ícaro sobe menos se houver teto

local InputController = {}

-- Previsões locais, no relógio do servidor (workspace:GetServerTimeNow).
local nextAttackAt = 0
local comboIndex = 0
local comboExpiresAt = 0
local dodgeReadyAt = 0
local abilityReadyAt: { [string]: number } = {}
local channelUntil = 0 -- preso numa sequência (Rajada, Feixe, ultimates): sem esquiva nem outras habilidades até aqui

-- Avanço com cargas (Investida Rubra): quantas já foram nesta sequência e até quando ela fica aberta.
type DashChain = { used: number, openUntil: number, lastUse: number }
local dashChains: { [string]: DashChain } = {}

-- Chuva de Flechas no PC: o círculo aparece ao apertar e a habilidade sai ao soltar.
type PendingArea = { abilityId: string, preview: AreaPreview.Handle, connection: RBXScriptConnection }
local pendingArea: PendingArea? = nil

local boundActions: { string } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function numberAttribute(name: string): number
	local value = localPlayer:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function getAliveCharacter(): (Model?, Humanoid?, BasePart?)
	local character = localPlayer.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return character, humanoid, root
	end
	return nil, nil, nil
end

-- Golpes de perto: a mesma assistência de mira do servidor (frente do personagem), para o visual apontar para onde
-- o golpe vai.
local function meleeDirection(root: BasePart, range: number): Vector3
	return Formulas.chooseAimDirection(
		root.Position,
		root.CFrame.LookVector,
		Aim.enemyPositions(),
		range,
		Combat.aimAssistAngle
	)
end

-- Vira o personagem para a direção do golpe (o servidor vê essa rotação porque a física do personagem é do cliente).
local function face(root: BasePart, direction: Vector3)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	local origin = root.Position
	root.CFrame = CFrame.lookAt(origin, origin + flat.Unit)
end

local function otherCharacters(): { Instance }
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	return ignore
end

-- Avanço que atravessa os inimigos (Investida Rubra): os mobs perto deixam de colidir SÓ neste cliente (a física do
-- personagem é dele) durante o avanço, e o Motion.push não os conta como parede. Devolve a lista a ignorar.
local PASS_RADIUS = 40
local function passThroughEnemies(root: BasePart, duration: number): { Instance }
	local ignore = otherCharacters()
	local changed: { BasePart } = {}
	for _, instance in CollectionService:GetTagged(Keys.Tags.Enemy) do
		local primary = if instance:IsA("Model") then instance.PrimaryPart else nil
		if primary and (primary.Position - root.Position).Magnitude <= PASS_RADIUS then
			table.insert(ignore, instance)
			for _, part in instance:GetDescendants() do
				if part:IsA("BasePart") and part.CanCollide then
					part.CanCollide = false
					table.insert(changed, part)
				end
			end
		end
	end
	task.delay(duration + 0.15, function()
		for _, part in changed do
			if part.Parent then
				part.CanCollide = true
			end
		end
	end)
	return ignore
end

-- Bônus de velocidade de ataque ativo (Flecha Veloz): encurta a recuperação dos golpes do combo.
local function attackSpeedBonus(t: number): number
	if t < numberAttribute(Keys.PlayerAttr.AuraUntil) then
		return numberAttribute(Keys.PlayerAttr.AttackSpeedBonus)
	end
	return 0
end

local function onAttack(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local _, _, root = getAliveCharacter()
	local t = now()
	if not root or t < math.max(nextAttackAt, channelUntil) then
		return Enum.ContextActionResult.Sink
	end

	local classDef = ClassState.current()
	local combo = classDef.combo
	comboIndex = if t > comboExpiresAt then 1 else comboIndex % #combo + 1
	local hit = combo[comboIndex]
	local recovery = hit.recovery * (1 - attackSpeedBonus(t))
	nextAttackAt = t + recovery
	comboExpiresAt = t + recovery + Combat.comboWindow

	local ranged = classDef.ranged
	if ranged then
		local direction = Aim.direction(root, hit.range, ranged.aimAngle)
		face(root, direction)
		Remotes.get("AttackRequest"):FireServer(direction)
	else
		local direction = meleeDirection(root, hit.range + Combat.rangeTolerance)
		face(root, direction)
		Remotes.get("AttackRequest"):FireServer()
	end
	AttackAnimationController.combo(comboIndex, recovery + Combat.comboWindow, hit.recovery / recovery)
	return Enum.ContextActionResult.Sink
end

-- Esquiva: Motion.push para antes de paredes e mobs (sem isso, esquivar contra a parede arremessava o jogador).
-- Personagens de jogadores não contam como obstáculo para a medição.
local function onDodge(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local character, humanoid, root = getAliveCharacter()
	local t = now()
	if not character or not humanoid or not root then
		return Enum.ContextActionResult.Sink
	end
	if t < math.max(dodgeReadyAt, numberAttribute(Keys.PlayerAttr.DodgeReadyAt), channelUntil) then
		return Enum.ContextActionResult.Sink
	end
	if numberAttribute(Keys.PlayerAttr.Stamina) < Combat.dodge.staminaCost then
		return Enum.ContextActionResult.Sink
	end
	dodgeReadyAt = t + Combat.dodge.cooldown

	-- Esquiva para onde o jogador está andando; parado, esquiva para a frente.
	local move = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	local direction = if move.Magnitude > 0.1 then move.Unit else Aim.facing(root)

	Remotes.get("DodgeRequest"):FireServer()
	Motion.push(root, direction, Combat.dodge.speed, Combat.dodge.duration, otherCharacters())
	CombatFeedbackController.playDodge(character, Combat.dodge.invulnerableTime)
	return Enum.ContextActionResult.Sink
end

-- Flecha de Ícaro: o personagem sobe e fica parado no ar até o fim (o servidor o prende no chão do mapa: sem andar).
local function hover(root: BasePart, height: number, duration: number)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = otherCharacters()
	local up = workspace:Raycast(root.Position, Vector3.new(0, height + HOVER_CEILING_MARGIN, 0), params)
	local rise = if up then math.max(up.Distance - HOVER_CEILING_MARGIN, 0) else height
	local attachment = Instance.new("Attachment")
	attachment.Name = "HoverAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignPosition")
	align.Name = "Hover"
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.Position = root.Position + Vector3.new(0, rise, 0)
	align.MaxForce = root.AssemblyMass * workspace.Gravity * 6
	align.MaxVelocity = 40
	align.Responsiveness = 25
	align.Parent = root
	task.delay(duration, function()
		align:Destroy()
		attachment:Destroy()
	end)
end

-- Pode usar a habilidade agora? (sequência, recarga, recurso). Não muda nada.
local function canUse(abilityId: string, def: Types.AbilityDef, t: number): boolean
	if t < math.max(nextAttackAt, channelUntil) then
		return false
	end
	local ready = math.max(abilityReadyAt[abilityId] or 0, numberAttribute(Keys.abilityReadyAttr(abilityId)))
	if def.kind == "Dash" then
		local chain = dashChains[abilityId]
		if chain and chain.used > 0 and t > chain.openUntil then
			-- a sequência fechou sem gastar todas as cargas: a recarga começa no último uso
			abilityReadyAt[abilityId] = math.max(abilityReadyAt[abilityId] or 0, chain.lastUse + def.cooldown)
			chain.used = 0
			ready = math.max(ready, abilityReadyAt[abilityId])
		end
	end
	if t < ready then
		return false
	end
	return numberAttribute(Keys.resourceAttr(def.resource)) >= def.cost
end

-- Marca a recarga prevista (no avanço com cargas, só fecha quando a última carga sai).
local function startCooldown(abilityId: string, def: Types.AbilityDef, t: number)
	if def.kind == "Dash" then
		local chain: DashChain = dashChains[abilityId] or { used = 0, openUntil = 0, lastUse = 0 }
		dashChains[abilityId] = chain
		chain.used += 1
		chain.lastUse = t
		if chain.used == 1 then
			chain.openUntil = t + def.chainWindow
		end
		if chain.used >= def.charges then
			chain.used = 0
			abilityReadyAt[abilityId] = t + def.cooldown
		else
			abilityReadyAt[abilityId] = t + def.chainGap
		end
	else
		abilityReadyAt[abilityId] = t + def.cooldown
	end
	nextAttackAt = t + def.recovery
	comboExpiresAt = 0
end

local function lockFor(t: number, duration: number, recovery: number)
	channelUntil = t + duration
	nextAttackAt = t + duration + recovery
end

-- Usa a habilidade (as checagens já passaram). `point`: onde cai a Chuva de Flechas (nil = o servidor escolhe).
local function cast(abilityId: string, def: Types.AbilityDef, root: BasePart, humanoid: Humanoid, point: Vector3?)
	local t = now()
	startCooldown(abilityId, def, t)
	local request = Remotes.get("AbilityRequest")
	local hold = def.recovery + Combat.comboWindow

	if def.kind == "Strike" then
		if def.shape == "Circle" then
			request:FireServer(abilityId)
		elseif def.shape == "Cone" then
			local direction = Aim.direction(root, def.range, (def.angle or 60) / 2)
			face(root, direction)
			request:FireServer(abilityId, direction)
		else
			local direction = meleeDirection(root, def.range + Combat.rangeTolerance)
			face(root, direction)
			request:FireServer(abilityId, direction)
		end
	elseif def.kind == "Barrage" then
		local duration = def.hits * def.hitInterval
		lockFor(t, duration, def.recovery)
		hold += duration
		face(root, meleeDirection(root, def.range + Combat.rangeTolerance))
		request:FireServer(abilityId)
	elseif def.kind == "Dash" then
		-- andando: para onde anda; parado: para a frente (puxada para o inimigo mais perto no alcance do avanço)
		local move = humanoid.MoveDirection * Vector3.new(1, 0, 1)
		local direction = if move.Magnitude > 0.1 then move.Unit else meleeDirection(root, def.distance)
		face(root, direction)
		request:FireServer(abilityId, direction)
		local ignore = passThroughEnemies(root, def.duration)
		Motion.push(root, direction, def.distance / def.duration, def.duration, ignore)
		hold = def.duration + def.recovery + Combat.comboWindow
	elseif def.kind == "SkyStrike" then
		lockFor(t, def.root, def.recovery)
		hold += def.root
		local direction = Aim.direction(root, def.targetRange, 35)
		face(root, direction)
		request:FireServer(abilityId, direction)
	elseif def.kind == "Beam" then
		local duration = def.ticks * def.tickInterval
		lockFor(t, duration, def.recovery)
		hold += duration
		local direction = Aim.direction(root, def.length, 20)
		face(root, direction)
		request:FireServer(abilityId, direction)
	elseif def.kind == "Line" then
		local direction = Aim.direction(root, def.length, 15)
		face(root, direction)
		request:FireServer(abilityId, direction)
	elseif def.kind == "Rain" then
		-- sem prender: dá para lançar andando ou pulando
		request:FireServer(abilityId, Aim.direction(root, def.maxRange, 90), point)
	elseif def.kind == "Volley" then
		local total = def.firstShot + def.shots * def.shotInterval + 0.3
		lockFor(t, total, def.recovery)
		hold += total
		local direction = Aim.direction(root, def.range, 180)
		face(root, direction)
		request:FireServer(abilityId, direction)
		hover(root, def.riseHeight, total)
	else
		-- efeito em si mesmo (Foco, Bastião, Flecha Veloz) e escudo em volta (Proteção Mágica): sem mira
		request:FireServer(abilityId)
	end
	AttackAnimationController.ability(abilityId, hold)
end

local function cancelPendingArea()
	local pending = pendingArea
	if pending then
		pendingArea = nil
		pending.connection:Disconnect()
		pending.preview.hide()
	end
end

local function makeAbilityHandler(abilityId: string)
	return function(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		local def = Abilities[abilityId]
		if not def then
			return Enum.ContextActionResult.Pass
		end

		-- Chuva de Flechas com o mouse: soltar a tecla lança onde o círculo está
		if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			local pending = pendingArea
			if not pending or pending.abilityId ~= abilityId then
				return Enum.ContextActionResult.Pass
			end
			cancelPendingArea()
			local _, humanoid, root = getAliveCharacter()
			if state == Enum.UserInputState.End and humanoid and root and def.kind == "Rain" then
				if canUse(abilityId, def, now()) then
					cast(abilityId, def, root, humanoid, Aim.groundPoint(root, def.maxRange))
				end
			end
			return Enum.ContextActionResult.Sink
		end
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end

		local _, humanoid, root = getAliveCharacter()
		if not humanoid or not root or not canUse(abilityId, def, now()) then
			return Enum.ContextActionResult.Sink
		end
		if def.kind == "Rain" and input.UserInputType == Enum.UserInputType.Keyboard and Aim.usesMouse() then
			cancelPendingArea()
			local preview = AreaPreview.show(def.radius, RAIN_PREVIEW_COLOR)
			local maxRange = def.maxRange
			local connection = RunService.RenderStepped:Connect(function()
				local _, _, currentRoot = getAliveCharacter()
				if not currentRoot then
					cancelPendingArea()
					return
				end
				local point = Aim.groundPoint(currentRoot, maxRange)
				if point then
					preview.move(point)
				end
			end)
			pendingArea = { abilityId = abilityId, preview = preview, connection = connection }
			return Enum.ContextActionResult.Sink
		end
		cast(abilityId, def, root, humanoid, nil)
		return Enum.ContextActionResult.Sink
	end
end

local function noTouchAction(_: string, _: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	return Enum.ContextActionResult.Sink
end

-- Uma ação por habilidade da classe e uma para a ultimate (o nome da ação é o id da habilidade). Chamada de novo
-- quando a classe muda: desfaz as ações da classe anterior e zera as previsões dela.
local function bindClassActions()
	cancelPendingArea()
	for _, name in boundActions do
		ContextActionService:UnbindAction(name)
	end
	boundActions = {}
	abilityReadyAt = {}
	dashChains = {}
	channelUntil = 0
	comboExpiresAt = 0

	local function bindAbility(abilityId: string, slot: Hotkeys.Slot, spotName: string)
		if not Abilities[abilityId] then
			TouchControls.setHandler(spotName, noTouchAction)
			return
		end
		local handler = makeAbilityHandler(abilityId)
		ContextActionService:BindAction(abilityId, handler, false, slot.key, slot.pad)
		table.insert(boundActions, abilityId)
		TouchControls.setHandler(spotName, handler)
	end
	local classDef = ClassState.current()
	for index, slot in Hotkeys.abilities do
		bindAbility(classDef.abilities[index] or "", slot, `Ability{index}`)
	end
	bindAbility(classDef.ultimate, Hotkeys.ultimate, "Ultimate")
end

function InputController.init() end

function InputController.start()
	ContextActionService:BindAction("Attack", onAttack, false, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	ContextActionService:BindAction("Dodge", onDodge, false, Enum.KeyCode.Q, Enum.KeyCode.ButtonB)
	TouchControls.setHandler("Attack", onAttack)
	TouchControls.setHandler("Dodge", onDodge)
	bindClassActions()
	ClassState.onChanged(bindClassActions)
	localPlayer.CharacterAdded:Connect(function()
		cancelPendingArea()
		channelUntil = 0
	end)
end

return InputController
