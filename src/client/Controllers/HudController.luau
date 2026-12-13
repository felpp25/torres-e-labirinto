--!strict
-- HUD (só exibe; os valores vêm do servidor por Attributes do Player e do Humanoid).
-- Arte e peças em client/UiTheme e client/UiKit. Canto superior esquerdo: nível, barras de vida/stamina/mana/XP, Gold,
-- vidas da run e o lugar (os atributos ficam só na janela Personagem); o menu lateral (client/SideMenu) vem embaixo.
-- A janela de chat do Roblox, que fica nesse canto por padrão, é movida para o canto inferior esquerdo.
-- Embaixo, no centro: ícones de recarga da esquiva e das habilidades da classe (e o bônus de dano ativo).
-- Centro da tela: aviso de "subiu de nível".

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")
local StarterGui: StarterGui = game:GetService("StarterGui")
local TextChatService: TextChatService = game:GetService("TextChatService")
local TweenService: TweenService = game:GetService("TweenService")
local TextService: TextService = game:GetService("TextService")
local UserInputService: UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = Shared:WaitForChild("Balance")
local Keys = require(Shared:WaitForChild("Keys"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local GearInfo = require(Shared:WaitForChild("GearInfo"))
local GearSnapshot = require(Shared:WaitForChild("GearSnapshot"))
local Gear = require(Balance:WaitForChild("Gear"))
local Combat = require(Balance:WaitForChild("Combat"))
local Abilities = require(Balance:WaitForChild("Abilities"))
local ClassState = require(script.Parent.Parent:WaitForChild("ClassState"))
local Run = require(Balance:WaitForChild("Run"))
local Towers = require(Balance:WaitForChild("Towers"))
local Caverns = require(Balance:WaitForChild("Caverns"))
local Shop = require(Balance:WaitForChild("Shop"))
local Trophies = require(Balance:WaitForChild("Trophies"))
local Story = Shared:WaitForChild("Story")
local Dialogues = require(Story:WaitForChild("Dialogues"))
local Npcs = require(Story:WaitForChild("Npcs"))

local QUEUE_HINT = "Fique no portal: quem pisar nele agora entra no seu grupo"
local QUEUE_WIDTH = 470
local Hotkeys = require(script.Parent.Parent:WaitForChild("Hotkeys"))
local ActionBar = require(script.Parent.Parent:WaitForChild("ActionBar"))
local TextFit = require(script.Parent.Parent:WaitForChild("TextFit"))
local TouchControls = require(script.Parent.Parent:WaitForChild("TouchControls"))
local UiKit = require(script.Parent.Parent:WaitForChild("UiKit"))
local UiTheme = require(script.Parent.Parent:WaitForChild("UiTheme"))

local localPlayer = Players.LocalPlayer

local LOBBY_NAME = "Lobby 1 - Abismo de Áuren"
local BOSS_MAX_WIDTH, BOSS_SIDE_SPACE = 560, 800 -- a barra do chefe deixa livres os painéis dos dois lados
-- ícone de cada habilidade na barra de ações (UiTheme.icons), pelo nome curto dela
-- (o nome curto tem acento; o ícone, não: as quatro classes)
local ABILITY_ICONS: { [string]: string } = {
	Palma = "Palma",
	Foco = "Foco",
	Chute = "Chute",
	Rajada = "Rajada",
	["Lâminas"] = "Laminas",
	["Bastião"] = "Bastiao",
	Investida = "Investida",
	["Juízo"] = "Juizo",
	Feixe = "Feixe",
	Correntes = "Correntes",
	["Proteção"] = "Protecao",
	["Explosão"] = "Explosao",
	Perfurante = "Perfurante",
	Chuva = "Chuva",
	Veloz = "Veloz",
	["Ícaro"] = "Icaro",
}
-- Como liberar espaço no baú (aviso de baú cheio): vender na loja ou destruir arrastando para fora da mochila.
local FREE_SPACE_HINT = "Venda algo na loja ou arraste um item para fora da mochila (tecla C) para destruir."

local COLORS = UiTheme.colors
local makeText = UiKit.text
local setBar = UiKit.setBar

type Bar = UiKit.Bar
type SlotView = UiKit.SlotView

local HudController = {}

local bars: { [string]: Bar } = {}
local levelLabel: TextLabel? = nil
local goldLabel: TextLabel? = nil
local livesLabel: TextLabel? = nil
local livesIcon: ImageLabel? = nil
local lastLives: number? = nil
local floorLabel: TextLabel? = nil
local saveWarningLabel: TextLabel? = nil
local bossFrame: Frame? = nil
local bossBar: Bar? = nil
local bossNameLabel: TextLabel? = nil
local queueFrame: Frame? = nil
local queueTitle: TextLabel? = nil
local queueHint: TextLabel? = nil
local dodgeIcon: SlotView? = nil
local abilityIcons: { [string]: SlotView } = {} -- por id da habilidade
local ultimateIcon: SlotView? = nil
local actionRoot: Frame? = nil -- onde ficam os compartimentos (refeitos na troca de classe)
local buffLabel: TextLabel? = nil
local resonanceLabel: TextLabel? = nil
local canvas: Frame? = nil -- a tela virtual (UiKit.canvas)

local function numberAttr(name: string): number
	local value = localPlayer:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function updateCooldown(icon: SlotView, readyAt: number, duration: number, affordable: boolean)
	local remaining = math.max(readyAt - workspace:GetServerTimeNow(), 0)
	local text = if remaining > 0.05 then string.format("%.1f", remaining) else ""
	UiKit.setCooldown(icon, if duration > 0 then remaining / duration else 0, text)
	icon.icon.ImageColor3 = if affordable then Color3.new(1, 1, 1) else COLORS.unavailable
end

local function buildPlayerPanel(root: Frame)
	local panel = Instance.new("Frame")
	panel.Name = "PlayerPanel"
	panel.BackgroundTransparency = 1
	panel.Position = UDim2.fromOffset(8, 4)
	panel.Size = UDim2.fromOffset(390, 186)
	panel.Parent = root

	-- quadro de pergaminho atrás das barras, do EXP e do Gold
	local back = UiKit.plate(panel, UDim2.fromOffset(318, 138), UDim2.fromOffset(70, 0))
	back.Name = "Back"
	back.ZIndex = 0

	bars.health = UiKit.bar(panel, Vector2.new(262, 30), UDim2.fromOffset(112, 10), COLORS.health)
	bars.stamina = UiKit.bar(panel, Vector2.new(248, 26), UDim2.fromOffset(116, 42), COLORS.stamina)
	bars.mana = UiKit.bar(panel, Vector2.new(234, 26), UDim2.fromOffset(116, 70), COLORS.mana)
	bars.xp = UiKit.thinBar(panel, Vector2.new(214, 10), UDim2.fromOffset(122, 100), COLORS.xp)
	local spots: { [string]: Vector2 } =
		{ Vida = Vector2.new(116, 8), Stamina = Vector2.new(119, 38), Mana = Vector2.new(119, 66) }
	for name, spot in spots do
		local icon = UiKit.icon(panel, name, 32, UDim2.fromOffset(spot.X - 14, spot.Y))
		icon.ZIndex = 4
	end

	-- nível: círculo dourado com o miolo rosa e a faixinha "NÍVEL" embaixo
	local medallion = UiKit.circle(panel, 112, UDim2.fromOffset(-4, -2), COLORS.gold)
	medallion.Name = "Level"
	medallion.ZIndex = 5
	local inner = UiKit.circle(medallion, 78, UDim2.fromScale(0.5, 0.47), COLORS.accent)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.ZIndex = 6
	local level = makeText(inner, "1", UDim2.fromScale(1, 0.9), UDim2.new(), 0)
	level.TextSize = 40
	level.TextXAlignment = Enum.TextXAlignment.Center
	level.TextColor3 = COLORS.light
	level.ZIndex = 7
	UiKit.title(level)
	level.TextSize = 40
	levelLabel = level
	local ribbon, caption = UiKit.ribbon(medallion, "Nível", 20, 74, UDim2.new(0.5, 0, 1, -24), COLORS.danger)
	ribbon.ZIndex = 7
	caption.ZIndex = 8

	UiKit.icon(panel, "Gold", 26, UDim2.fromOffset(122, 112))
	local gold = makeText(panel, "0", UDim2.fromOffset(110, 26), UDim2.fromOffset(152, 112), 24)
	gold.TextColor3 = COLORS.gold
	goldLabel = gold
	local icon = UiKit.icon(panel, "Vidas", 28, UDim2.fromOffset(264, 111))
	icon.Visible = false
	livesIcon = icon
	livesLabel = makeText(panel, "", UDim2.fromOffset(80, 26), UDim2.fromOffset(296, 112), 24)

	-- nome do lugar (na torre: torre, andar e objetivo) numa faixa rosa
	local _, floor = UiKit.ribbon(panel, "", 34, 300, UDim2.fromOffset(154, 144), COLORS.accent)
	TextFit.shrinkToFit(floor, 11) -- na torre o texto é longo (torre, andar e objetivo)
	floorLabel = floor
end

-- Compartimentos das habilidades da classe do personagem ativo (refeitos quando a classe muda).
local function buildAbilitySlots()
	local root = actionRoot
	if not root then
		return
	end
	for _, icon in abilityIcons do
		icon.frame:Destroy()
	end
	table.clear(abilityIcons)
	if ultimateIcon then
		ultimateIcon.frame:Destroy()
		ultimateIcon = nil
	end
	local classDef = ClassState.current()
	for index, abilityId in classDef.abilities do
		local def = Abilities[abilityId]
		local slot = Hotkeys.abilities[index]
		if def and slot then
			local position = ActionBar.position(ActionBar.abilitySlot(index))
			local iconName = ABILITY_ICONS[def.shortName] or "Ataque"
			abilityIcons[abilityId] = UiKit.slot(root, ActionBar.iconSize, position, iconName, slot.label)
		end
	end
	local ultimateDef = Abilities[classDef.ultimate]
	if ultimateDef then
		local position = ActionBar.position(ActionBar.ultimateSlot())
		local iconName = ABILITY_ICONS[ultimateDef.shortName] or "Ataque"
		ultimateIcon = UiKit.slot(root, ActionBar.iconSize, position, iconName, Hotkeys.ultimate.label)
	end
end

local function buildActions(root: Frame)
	if not UserInputService.TouchEnabled then
		local first = ActionBar.position(1)
		local last = ActionBar.position(ActionBar.potionSlot(#Shop.order))
		local width = last.X.Offset - first.X.Offset + ActionBar.iconSize + 28
		local back = UiKit.plate(
			root,
			UDim2.fromOffset(width, ActionBar.iconSize + 26),
			UDim2.new(0.5, first.X.Offset - 14, 1, first.Y.Offset - 12)
		)
		back.Name = "ActionBarBack"
		back.ZIndex = 0
	end
	dodgeIcon = UiKit.slot(root, ActionBar.iconSize, ActionBar.position(1), "Esquiva", "Q")
	actionRoot = root
	buildAbilitySlots()
	-- Bônus de dano ativo (ex.: Foco Interior), logo acima da barra de ações.
	local buffPosition = ActionBar.position(1) + UDim2.fromOffset(0, -34)
	local buff = makeText(root, "", UDim2.fromOffset(240, 20), buffPosition, 18)
	buff.TextColor3 = COLORS.buff
	buff.TextStrokeTransparency = 0
	buff.Visible = false
	buffLabel = buff
	-- Ressonância (peças da torre da run), acima do bônus de dano. Só nas runs da Torre 2 em diante.
	local resonancePosition = ActionBar.position(1) + UDim2.fromOffset(0, -56)
	local resonance = makeText(root, "", UDim2.fromOffset(460, 20), resonancePosition, 18)
	resonance.Name = "Resonance"
	resonance.TextStrokeTransparency = 0
	resonance.Visible = false
	resonanceLabel = resonance
end

local function buildTop(root: Frame)
	-- Barra do chefe: topo central, escondida até existir um chefe vivo.
	local boss = Instance.new("Frame")
	boss.Name = "BossBar"
	boss.BackgroundTransparency = 1
	boss.AnchorPoint = Vector2.new(0.5, 0)
	boss.Position = UDim2.new(0.5, 0, 0, 4)
	boss.Size = UDim2.fromOffset(BOSS_MAX_WIDTH, 92)
	boss.Visible = false
	boss.Parent = root
	local name = makeText(boss, "", UDim2.new(1, 0, 0, 40), UDim2.new(), 40)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.TextColor3 = COLORS.metal
	UiKit.title(name)
	bossNameLabel = name
	bossBar = UiKit.bossBar(boss, 62, UDim2.fromOffset(0, 32))
	bossFrame = boss
	local function fit()
		local width = math.clamp(UiKit.canvasSize(root).X - BOSS_SIDE_SPACE, 300, BOSS_MAX_WIDTH)
		boss.Size = UDim2.fromOffset(width, 92)
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	-- Espera no portal (só no lobby; a barra do chefe só aparece na torre): topo central.
	local queue = UiKit.plate(root, UDim2.fromOffset(QUEUE_WIDTH, 66), UDim2.new(0.5, 0, 0, 8))
	queue.Name = "QueueBanner"
	queue.AnchorPoint = Vector2.new(0.5, 0)
	queue.Visible = false
	local title = makeText(queue, "", UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 5), 27)
	title.Name = "Title"
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextColor3 = COLORS.gold
	UiKit.title(title)
	queueTitle = title
	-- Até 2 linhas: o motivo do portal trancado pode ser longo (nível e chave). O quadro cresce nesse caso.
	local hint = makeText(queue, QUEUE_HINT, UDim2.new(1, -24, 0, 40), UDim2.fromOffset(12, 34), 16)
	hint.Name = "Hint"
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.TextYAlignment = Enum.TextYAlignment.Top
	hint.TextWrapped = true
	queueHint = hint
	queueFrame = queue
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	local root = UiKit.canvas(gui)
	canvas = root
	buildPlayerPanel(root)
	buildActions(root)
	buildTop(root)
	-- Aviso quando o progresso NÃO está sendo salvo (falha ao carregar do DataStore). Abaixo do menu lateral.
	local saveWarning =
		makeText(root, "Progresso NÃO está sendo salvo", UDim2.fromOffset(300, 22), UDim2.fromOffset(16, 310), 18)
	saveWarning.TextColor3 = COLORS.danger
	saveWarning.TextStrokeTransparency = 0
	saveWarning.Visible = false
	saveWarningLabel = saveWarning
end

local function update()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		setBar(bars.health, humanoid.Health, humanoid.MaxHealth)
	end
	setBar(bars.stamina, numberAttr(Keys.PlayerAttr.Stamina), numberAttr(Keys.PlayerAttr.MaxStamina))
	setBar(bars.mana, numberAttr(Keys.PlayerAttr.Mana), numberAttr(Keys.PlayerAttr.MaxMana))

	local toNext = numberAttr(Keys.PlayerAttr.XPToNext)
	if toNext > 0 then
		setBar(bars.xp, numberAttr(Keys.PlayerAttr.XP), toNext)
	else
		bars.xp.fill.Size = UDim2.fromScale(1, 1) -- nível máximo
	end

	if levelLabel then
		levelLabel.Text = tostring(math.max(numberAttr(Keys.PlayerAttr.Level), 1))
	end
	if goldLabel then
		goldLabel.Text = UiKit.thousands(numberAttr(Keys.PlayerAttr.Gold))
	end
	if livesLabel then
		local lives = localPlayer:GetAttribute(Keys.RunAttr.Lives)
		local inRun = localPlayer:GetAttribute(Keys.InRunAttr) == true
		local show = inRun and typeof(lives) == "number"
		livesLabel.Text = if show then `{lives}` else ""
		if livesIcon then
			livesIcon.Visible = show
		end
	end
	if saveWarningLabel then
		saveWarningLabel.Visible = localPlayer:GetAttribute(Keys.PlayerAttr.SaveStatus) == "offline"
	end
	if floorLabel then
		local floorNumber = localPlayer:GetAttribute(Keys.RunAttr.FloorNumber)
		local inRun = localPlayer:GetAttribute(Keys.InRunAttr) == true
		if inRun and typeof(floorNumber) == "number" then
			local active = localPlayer:GetAttribute(Keys.RunAttr.PlatesActive)
			local total = localPlayer:GetAttribute(Keys.RunAttr.PlatesTotal)
			local exitOpen = localPlayer:GetAttribute(Keys.RunAttr.ExitOpen) == true
			local isBossFloor = localPlayer:GetAttribute(Keys.RunAttr.IsBossFloor) == true
			local tower = localPlayer:GetAttribute(Keys.RunAttr.TowerId)
			-- caverna (Torre 1): mobs para abrir a passagem da Gruta do Portal; lá, as placas e a espera no Portal
			local mobsNeeded = localPlayer:GetAttribute(Keys.RunAttr.MobsNeeded)
			local isCavern = typeof(mobsNeeded) == "number" and mobsNeeded > 0
			local portalOpen = localPlayer:GetAttribute(Keys.RunAttr.PortalOpen) == true
			local gateOpen = localPlayer:GetAttribute(Keys.RunAttr.GateOpen) == true
			local goal = if isBossFloor
				then "Chefe"
				elseif isCavern and portalOpen then `Portal da Dobra {numberAttr(Keys.RunAttr.PortalCount)}/{numberAttr(
					Keys.RunAttr.PortalNeeded
				)}`
				elseif isCavern and typeof(total) == "number" and total > 0 then `Placas {active or 0}/{total}`
				elseif isCavern and gateOpen then "Passagem aberta!"
				elseif isCavern then `Mobs {numberAttr(Keys.RunAttr.MobsDefeated)}/{mobsNeeded}`
				elseif exitOpen then "Saída aberta!"
				else `Placas {active or 0}/{total or 0}`
			local towerText = if typeof(tower) == "number" then `Torre {tower}  ·  ` else ""
			floorLabel.Text = `{towerText}Andar {floorNumber}  ·  {goal}`
		else
			floorLabel.Text = LOBBY_NAME
		end
	end
	if queueFrame and queueTitle and queueHint then
		local inRun = localPlayer:GetAttribute(Keys.InRunAttr) == true
		local tower = localPlayer:GetAttribute(Keys.RunAttr.QueueTower)
		local startsAt = localPlayer:GetAttribute(Keys.RunAttr.QueueStartsAt)
		local size = localPlayer:GetAttribute(Keys.RunAttr.QueueSize)
		local blocked = localPlayer:GetAttribute(Keys.RunAttr.PortalBlocked)
		local blockedTower = localPlayer:GetAttribute(Keys.RunAttr.PortalBlockedTower)
		local waiting = typeof(tower) == "number" and typeof(startsAt) == "number" and not inRun
		local locked = typeof(blocked) == "string" and not inRun
		queueFrame.Visible = waiting or locked
		if waiting then
			local seconds = math.max(math.ceil((startsAt :: number) - workspace:GetServerTimeNow()), 0)
			local count = if typeof(size) == "number" then size else 1
			queueTitle.Text = `TORRE {tower}  ·  começa em {seconds} s  ·  {count}/{Run.maxGroupSize} no grupo`
			queueTitle.TextColor3 = COLORS.gold
			queueHint.Text = QUEUE_HINT
			queueFrame.Size = UDim2.fromOffset(QUEUE_WIDTH, 66)
		elseif locked then
			queueTitle.Text = if typeof(blockedTower) == "number" then `TORRE {blockedTower} TRANCADA` else "TRANCADA"
			queueTitle.TextColor3 = COLORS.danger
			queueHint.Text = blocked :: string
			queueFrame.Size = UDim2.fromOffset(QUEUE_WIDTH, 86)
		end
	end
	local stamina = numberAttr(Keys.PlayerAttr.Stamina)
	if dodgeIcon then
		local readyAt = numberAttr(Keys.PlayerAttr.DodgeReadyAt)
		updateCooldown(dodgeIcon, readyAt, Combat.dodge.cooldown, stamina >= Combat.dodge.staminaCost)
	end
	for abilityId, icon in abilityIcons do
		local ability = Abilities[abilityId]
		local readyAt = numberAttr(Keys.abilityReadyAttr(abilityId))
		local affordable = numberAttr(Keys.resourceAttr(ability.resource)) >= ability.cost
		if ability.kind == "Dash" then
			-- usos seguidos: a recarga só corre depois do último; o canto mostra quantos ainda restam
			local left = localPlayer:GetAttribute(Keys.abilityChargesAttr(abilityId))
			local charges = if typeof(left) == "number" then left else ability.charges
			icon.corner.Text = if charges < ability.charges then `{charges}` else ""
		end
		updateCooldown(icon, readyAt, ability.cooldown, affordable)
	end
	-- Ultimate: a cortina escura cobre a parte da barra que falta encher; cheia, o ícone fica dourado.
	local ultimate = Abilities[ClassState.current().ultimate]
	if ultimateIcon and ultimate then
		local charge = numberAttr(Keys.PlayerAttr.UltimateCharge)
		local ready = charge >= ultimate.cost
		UiKit.setCooldown(ultimateIcon, 1 - charge / ultimate.cost, if ready then "" else `{charge}%`)
		-- cheia: a moldura dourada pulsa devagar
		local base = COLORS.blue
		local pulse = 0.5 + 0.5 * math.sin(os.clock() * 3)
		ultimateIcon.art.ImageColor3 = if ready then base:Lerp(COLORS.gold, 0.45 + 0.55 * pulse) else base
	end
	if resonanceLabel then
		local tower = localPlayer:GetAttribute(Keys.RunAttr.TowerId)
		local show = localPlayer:GetAttribute(Keys.InRunAttr) == true
			and typeof(tower) == "number"
			and tower >= Gear.resonanceFromTower
		resonanceLabel.Visible = show
		if show then
			local count = numberAttr(Keys.PlayerAttr.Resonance)
			local damage = math.round((Formulas.resonanceDamage(count) - 1) * 100)
			local reduction = math.round(Formulas.resonanceReduction(count) * 100)
			resonanceLabel.Text = if count > 0
				then `Ressonância {count}/{#Gear.slots}: +{damage}% dano, -{reduction}% dano recebido`
				else `Ressonância 0/{#Gear.slots}: use peças da Torre {tower}`
			resonanceLabel.TextColor3 = if count > 0 then COLORS.resonance else COLORS.resonanceNone
		end
	end
	if buffLabel then
		local remaining = numberAttr(Keys.PlayerAttr.DamageBonusUntil) - workspace:GetServerTimeNow()
		local bonus = numberAttr(Keys.PlayerAttr.DamageBonus)
		buffLabel.Visible = remaining > 0 and bonus > 0
		if buffLabel.Visible then
			buffLabel.Text = `Dano +{math.round(bonus * 100)}% ({math.ceil(remaining)} s)`
		end
	end
end

-- Avisos na tela agora (faixa vertical ocupada, em pixels): um aviso novo não cobre os outros.
type ToastSpace = { top: number, bottom: number }
local activeToasts: { ToastSpace } = {}
local TOAST_WIDTH = 560
local TOAST_TITLE_HEIGHT = 60
local TOAST_DETAIL_SIZE = 24
local TOAST_GAP = 6
local TOAST_MIN_TOP = 102 -- abaixo da barra do chefe / aviso do portal
local TOAST_BOTTOM_MARGIN = 100 -- acima da barra de ações

local function toastFits(top: number, height: number, screenHeight: number): boolean
	if top < TOAST_MIN_TOP or top + height > screenHeight - TOAST_BOTTOM_MARGIN then
		return false
	end
	for _, other in activeToasts do
		if top < other.bottom + TOAST_GAP and top + height + TOAST_GAP > other.top then
			return false
		end
	end
	return true
end

-- Onde pôr um aviso de altura `height`: a altura preferida, se estiver livre; senão o lugar livre mais perto dela
-- (logo abaixo ou logo acima de algum aviso na tela). Sem lugar livre, a preferida mesmo.
local function toastTop(preferred: number, height: number, screenHeight: number): number
	if toastFits(preferred, height, screenHeight) then
		return preferred
	end
	local best: number? = nil
	for _, other in activeToasts do
		for _, candidate in { other.bottom + TOAST_GAP, other.top - TOAST_GAP - height } do
			local closer = best == nil or math.abs(candidate - preferred) < math.abs((best :: number) - preferred)
			if closer and toastFits(candidate, height, screenHeight) then
				best = candidate
			end
		end
	end
	return best or preferred
end

-- Aviso grande no centro da tela que some sozinho (subiu de nível, andar novo). `heightScale` = altura preferida
-- (fração da tela); se outro aviso já ocupa ali (ex.: no fim da torre chegam o nível, a torre concluída, a peça do
-- chefe e a chave juntos), este vai para o lugar livre mais perto.
local function showToast(title: string, detailText: string, color: Color3, heightScale: number)
	local gui = canvas
	if not gui then
		return
	end
	-- O detalhe quebra em até 2 linhas (ex.: o aviso de baú cheio explica como liberar espaço).
	local detailHeight = TextService:GetTextSize(
		detailText,
		TOAST_DETAIL_SIZE,
		UiTheme.fontEnum,
		Vector2.new(TOAST_WIDTH, TOAST_DETAIL_SIZE * 3)
	).Y
	local height = TOAST_TITLE_HEIGHT + detailHeight
	local screenHeight = UiKit.canvasSize(gui).Y
	local top = toastTop(heightScale * screenHeight, height, screenHeight)
	local space: ToastSpace = { top = top, bottom = top + height }
	table.insert(activeToasts, space)

	local toast = makeText(
		gui,
		title,
		UDim2.fromOffset(TOAST_WIDTH, TOAST_TITLE_HEIGHT),
		UDim2.new(0.5, -TOAST_WIDTH / 2, 0, top),
		54
	)
	toast.TextXAlignment = Enum.TextXAlignment.Center
	toast.TextColor3 = color
	UiKit.title(toast)
	local detail = makeText(
		toast,
		detailText,
		UDim2.new(1, 0, 0, detailHeight),
		UDim2.fromOffset(0, TOAST_TITLE_HEIGHT),
		TOAST_DETAIL_SIZE
	)
	detail.TextXAlignment = Enum.TextXAlignment.Center
	detail.TextYAlignment = Enum.TextYAlignment.Top
	detail.TextWrapped = true
	detail.TextColor3 = COLORS.light

	task.delay(1.8, function()
		-- Começou a sumir: o espaço já fica livre para o próximo aviso.
		local index = table.find(activeToasts, space)
		if index then
			table.remove(activeToasts, index)
		end
		local info = TweenInfo.new(0.6)
		TweenService:Create(toast, info, { TextTransparency = 1 }):Play()
		local outline = toast:FindFirstChildOfClass("UIStroke")
		if outline then
			TweenService:Create(outline, info, { Transparency = 1 }):Play()
		end
		TweenService:Create(detail, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.wait(0.7)
		toast:Destroy()
	end)
end

local function showLevelUp(payload: unknown)
	if typeof(payload) ~= "table" or not canvas then
		return
	end
	local data = payload :: Remotes.LevelUpPayload
	if typeof(data.level) ~= "number" or typeof(data.points) ~= "number" then
		return
	end
	showToast(
		`NÍVEL {data.level}!`,
		`+{data.points} pontos de atributo (tecla C ou botão "Personagem" para distribuir)`,
		COLORS.gold,
		0.22
	)
end

-- Ganhou uma peça de equipamento (ou Gold, se o baú estava cheio). O aviso não depende de o GearData ou o Gold
-- já terem chegado (o Roblox não garante a ordem entre Remotes e Attributes). Altura 0.42: a 0.22 é do nível e da
-- torre concluída, que chegam junto com a peça do chefe.
local function onGearNotice(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	local defId = data.defId
	local rarity: Types.Rarity? = Formulas.parseRarity(data.rarity)
	local goldInstead = data.goldInstead
	local def = if typeof(defId) == "string" then Gear.byId[defId] else nil
	if not def or not rarity or typeof(goldInstead) ~= "number" or goldInstead < 0 then
		return
	end
	local name = GearInfo.fullName(def, rarity)
	if goldInstead > 0 then
		showToast("BAÚ CHEIO", `{name} virou {goldInstead} Gold. {FREE_SPACE_HINT}`, COLORS.gold, 0.42)
	else
		showToast("ITEM NOVO!", `{name} foi para o baú`, GearInfo.rarityColor(rarity), 0.42)
	end
end

local upper = UiKit.upper

-- Segredo da caverna (SecretService): a Vereda Oculta abriu, o Baú do Poceiro, ou já pegou. A Tábua é mostrada pelo
-- TabletController (a janela de leitura).
local function onSecretNotice(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	if data.kind == "Opened" then
		showToast("VEREDA OCULTA", "Uma passagem escondida se abriu na rocha.", COLORS.resonance, 0.32)
	elseif data.kind == "Chest" and typeof(data.gold) == "number" then
		showToast("BAÚ DO POCEIRO", `+{data.gold} Gold`, COLORS.gold, 0.32)
	elseif data.kind == "Taken" then
		showToast("JÁ PEGOU", "O que estava aqui já é seu.", COLORS.light, 0.32)
	elseif data.kind == "Trophy" and typeof(data.trophy) == "string" then
		local def = Trophies.byId[data.trophy]
		if def then
			showToast(upper(def.displayName), "Ela fica exposta no Marco dos Recordes, no lobby.", COLORS.gold, 0.42)
		end
	end
end

-- Legenda de um NPC sem abrir a conversa (Story/Dialogues "Narration_..."): as falas em sequência, embaixo da tela,
-- com o nome na cor do NPC (ex.: o Observador quando o Fornax cai)
local function onNarration(payload: unknown)
	local gui = canvas
	if typeof(payload) ~= "table" or not gui then
		return
	end
	local id = (payload :: { [string]: unknown }).dialogue
	local dialogue = if typeof(id) == "string" then Dialogues[id] else nil
	local npc = dialogue and Npcs.byId[dialogue.npc]
	if not dialogue or not npc then
		return
	end
	task.spawn(function()
		for _, line in dialogue.lines do
			local label =
				makeText(gui, "", UDim2.fromOffset(TOAST_WIDTH, 52), UDim2.new(0.5, -TOAST_WIDTH / 2, 0.72, 0), 24)
			label.TextXAlignment = Enum.TextXAlignment.Center
			label.TextWrapped = true
			label.RichText = true
			label.TextColor3 = COLORS.light
			local hex = npc.color:ToHex()
			label.Text = `<font color="#{hex}">{npc.displayName}:</font> “{line}”`
			label.TextStrokeTransparency = 0.2
			task.wait(math.max(3.5, #line / 14))
			TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.wait(0.6)
			label:Destroy()
		end
	end)
end

-- A conta liberou uma torre (fim da missão: a chave forjada pelo NPC).
local function onTowerUnlocked(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	local towerId = data.towerId
	local def = if typeof(towerId) == "number" then Towers.byId[towerId] else nil
	if not def then
		return
	end
	local detail = if data.source == "Quest" and def.keyName
		then `Você recebeu a {def.keyName}! O acesso vale para toda a conta (nível {def.minLevel}+).`
		else `O acesso vale para toda a conta (nível {def.minLevel}+).`
	-- No fim da missão o aviso chega junto com a última conversa: espera ela fechar para não cobrir o NPC.
	task.spawn(function()
		while localPlayer:GetAttribute(Keys.DialogueOpenAttr) == true do
			localPlayer:GetAttributeChangedSignal(Keys.DialogueOpenAttr):Wait()
		end
		showToast(`{upper(def.displayName)} LIBERADA!`, detail, COLORS.gold, 0.32)
	end)
end

-- Baú cheio ao entrar na torre ou ao chegar no andar do chefe: avisa ANTES de o drop virar Gold (decisão do
-- designer: o jogador pode vender ou destruir algo, arrastando para fora da mochila, inclusive dentro da torre).
local function warnIfChestFull()
	local snapshot = GearSnapshot.decode(localPlayer:GetAttribute(Keys.PlayerAttr.GearData))
	if GearSnapshot.chestCount(snapshot) >= Gear.chestCapacity then
		showToast("BAÚ CHEIO", `O que cair vira Gold. {FREE_SPACE_HINT}`, COLORS.gold, 0.42)
	end
end

-- Vidas mudaram: perdeu (wipe) ou ganhou (Coração). O game over é avisado por onGameOver.
-- Ao entrar numa run as vidas aparecem junto com a troca do id da run: essa mudança não é "+1 VIDA". Espera um
-- instante para os Attributes chegarem e compara o id da run de agora com o da última vez.
-- Fora da torre (no lobby) nada é avisado.
local livesRunId: unknown = nil
local function onLivesChanged()
	task.wait(0.2)
	local lives = localPlayer:GetAttribute(Keys.RunAttr.Lives)
	local runId = localPlayer:GetAttribute(Keys.RunAttr.RunId)
	if typeof(lives) ~= "number" or runId == nil then
		lastLives = nil
		livesRunId = nil
		return
	end
	local sameRun = livesRunId == nil or runId == livesRunId
	livesRunId = runId
	local previous = lastLives
	lastLives = lives
	local inRun = localPlayer:GetAttribute(Keys.InRunAttr) == true
	if previous == nil or not sameRun or not inRun then
		return
	end
	if lives < previous then
		local suffix = if lives == 1 then "ÚLTIMA VIDA!" else `restam {lives} vidas`
		showToast("VIDA PERDIDA", `O andar recomeçou: {suffix}`, COLORS.danger, 0.32)
	elseif lives > previous then
		showToast("+1 VIDA!", `Vidas: {lives}`, COLORS.danger, 0.32)
	end
end

local lastGameOvers: number? = nil
local function onGameOver()
	local count = localPlayer:GetAttribute(Keys.RunAttr.GameOvers)
	if typeof(count) ~= "number" then
		return
	end
	-- O contador fica no jogador e começa vazio (nil) em cada sessão: o primeiro game over vai de nada para 1.
	local previous = lastGameOvers or 0
	lastGameOvers = count
	if count > previous then
		showToast("GAME OVER", "De volta ao lobby. Seu XP e Gold foram mantidos.", COLORS.danger, 0.32)
	end
end

local function onFloorChanged()
	task.wait(0.2) -- o Attribute "InRun" pode chegar logo depois do andar
	local floorNumber = localPlayer:GetAttribute(Keys.RunAttr.FloorNumber)
	if typeof(floorNumber) == "number" and localPlayer:GetAttribute(Keys.InRunAttr) == true then
		local isBossFloor = localPlayer:GetAttribute(Keys.RunAttr.IsBossFloor) == true
		local towerId = localPlayer:GetAttribute(Keys.RunAttr.TowerId)
		local tower = if typeof(towerId) == "number" then Towers.byId[towerId] else nil
		local isCavern = tower ~= nil and tower.layout == "Cavernas"
		-- o nome do ambiente do andar (Balance/Caverns > environments) abre a dica
		local envId = localPlayer:GetAttribute(Keys.RunAttr.CaveEnvironment)
		local env = if typeof(envId) == "string" then (Caverns.environments :: any)[envId] else nil
		local place = if env then `{env.name}. ` else ""
		local hint = if isBossFloor and isCavern
			then "O Último Poço: o chefe espera na arena"
			elseif isBossFloor then "Último andar: o chefe espera na arena vermelha"
			elseif
				isCavern
			then `{place}Derrote {math.round(Caverns.gateKillShare * 100)}% dos mobs do andar para abrir a passagem da Gruta do Portal`
			else "Ative as placas na sala azul para abrir a saída"
		showToast(`ANDAR {floorNumber}`, hint, if isBossFloor then COLORS.danger else COLORS.light, 0.32)
		if isBossFloor then
			warnIfChestFull()
		end
	end
end

local lastTowersCompleted: number? = nil
local function onTowersCompletedChanged()
	local count = localPlayer:GetAttribute(Keys.RunAttr.TowersCompleted)
	if typeof(count) ~= "number" then
		return
	end
	local previous = lastTowersCompleted or 0
	lastTowersCompleted = count
	if count > previous then
		showToast(
			"TORRE CONCLUÍDA!",
			"Recompensa do chefe recebida. De volta ao lobby em instantes.",
			COLORS.gold,
			0.22
		)
	end
end

-- Barra de vida do chefe no topo central (só aparece com um chefe vivo).
local function updateBossBar()
	local frame = bossFrame
	if not frame then
		return
	end
	local maxHealth = localPlayer:GetAttribute(Keys.RunAttr.BossMaxHealth)
	local health = localPlayer:GetAttribute(Keys.RunAttr.BossHealth)
	local active = typeof(maxHealth) == "number" and maxHealth > 0 and typeof(health) == "number" and health > 0
	frame.Visible = active
	if active and bossBar and bossNameLabel then
		local name = localPlayer:GetAttribute(Keys.RunAttr.BossName)
		bossNameLabel.Text = if typeof(name) == "string" then name else "Chefe"
		setBar(bossBar, health :: number, maxHealth :: number)
	end
end

-- A barra de vida padrão do Roblox some (a do HUD a substitui) e a lista de jogadores também (o canto superior direito
-- é do minimapa; plano da interface aprovado pelo designer em 30/11). SetCoreGuiEnabled pode falhar se chamado
-- cedo demais, por isso as tentativas.
local function hideDefaultGuis()
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		end)
		if ok then
			return
		end
		task.wait(0.5)
	end
end

function HudController.init()
	build()
end

-- Leva a janela de chat para o canto inferior esquerdo, liberando o superior esquerdo para o HUD.
local function moveChatWindow()
	local config = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		or TextChatService:WaitForChild("ChatWindowConfiguration", 10)
	if config and config:IsA("ChatWindowConfiguration") then
		config.HorizontalAlignment = Enum.HorizontalAlignment.Left
		config.VerticalAlignment = Enum.VerticalAlignment.Bottom
	end
end

local function giveAbilityTouchViews()
	if not UserInputService.TouchEnabled then
		return
	end
	for index, abilityId in ClassState.current().abilities do
		local icon = abilityIcons[abilityId]
		if icon then
			TouchControls.setView(`Ability{index}`, icon)
		end
	end
	if ultimateIcon then
		TouchControls.setView("Ultimate", ultimateIcon)
	end
end

-- Celular: os compartimentos viram os botões de toque (TouchControls; a barra de baixo some)
local function giveTouchViews()
	if not UserInputService.TouchEnabled then
		return
	end
	if dodgeIcon then
		TouchControls.setView("Dodge", dodgeIcon)
	end
	giveAbilityTouchViews()
	local attack = UiKit.slot(Instance.new("Folder"), ActionBar.iconSize, UDim2.new(), "Ataque", "")
	TouchControls.setView("Attack", attack)
end

function HudController.start()
	task.spawn(hideDefaultGuis)
	task.spawn(moveChatWindow)
	giveTouchViews()
	ClassState.onChanged(function()
		buildAbilitySlots()
		giveAbilityTouchViews()
	end)
	Remotes.get("LevelUp").OnClientEvent:Connect(showLevelUp)
	Remotes.get("GearNotice").OnClientEvent:Connect(onGearNotice)
	Remotes.get("TowerUnlocked").OnClientEvent:Connect(onTowerUnlocked)
	Remotes.get("SecretNotice").OnClientEvent:Connect(onSecretNotice)
	Remotes.get("Narration").OnClientEvent:Connect(onNarration)
	localPlayer:GetAttributeChangedSignal(Keys.RunAttr.FloorNumber):Connect(onFloorChanged)
	task.spawn(onFloorChanged)
	localPlayer:GetAttributeChangedSignal(Keys.RunAttr.GameOvers):Connect(onGameOver)
	localPlayer:GetAttributeChangedSignal(Keys.RunAttr.Lives):Connect(onLivesChanged)
	onGameOver()
	task.spawn(onLivesChanged)
	localPlayer:GetAttributeChangedSignal(Keys.RunAttr.TowersCompleted):Connect(onTowersCompletedChanged)
	onTowersCompletedChanged()
	-- aviso grande do chefão (ex.: a ultimate do Fornax: subir nas plataformas)
	localPlayer:GetAttributeChangedSignal(Keys.RunAttr.BossAlert):Connect(function()
		local text = localPlayer:GetAttribute(Keys.RunAttr.BossAlert)
		if typeof(text) == "string" then
			showToast("CUIDADO!", text, COLORS.danger, 0.32)
		end
	end)
	-- Entrou na torre com o baú cheio: avisa (um instante depois, para não cobrir o aviso do andar).
	localPlayer:GetAttributeChangedSignal(Keys.InRunAttr):Connect(function()
		if localPlayer:GetAttribute(Keys.InRunAttr) == true then
			task.delay(1, warnIfChestFull)
		end
	end)
	RunService.Heartbeat:Connect(update)
	RunService.Heartbeat:Connect(updateBossBar)
end

return HudController
