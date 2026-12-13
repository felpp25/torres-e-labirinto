--!strict
-- Janela "Personagem" (interface nova, etapa 3; peças e arte em client/UiKit e client/UiTheme):
-- - à esquerda: nome, nível e EXP; o personagem 3D no meio, sobre um pedestal e com o círculo mágico girando atrás; os
--   equipamentos do corpo numa coluna (Capacete, Armadura, Calças, Botas) e a arma e os acessórios na outra (Arma,
--   Pulseira, Colar); EMBAIXO do avatar, a faixa Vida, Stamina, Mana, Dano, Defesa e Crítico e os 7 atributos;
-- - à direita: a mochila (baú da conta), uma grade com as peças que não estão equipadas e as pilhas de gemas e
--   Removedores (cada pilha ocupa 1 espaço do baú; decisão do designer);
-- - clicar numa peça (slot ou mochila) mostra os detalhes e a ação: Equipar/Trocar ou Tirar. Gemas e Removedores
--   só mostram os detalhes (incrustar e extrair são na Forja).
-- Distribuir pontos de atributo fica numa janela separada (botão "Distribuir pontos").
-- O cliente só PEDE (AllocateAttribute, AllocateRecommended, EquipGear, UnequipGear); o servidor valida tudo e
-- responde pelo GearResult. Botões cinza quando a ação é impossível (ex.: dentro da torre); a regra é do servidor.
--
-- Abrir/fechar: tecla C, botão X do controle, ou o botão "Personagem" do menu lateral (sempre visível: no celular é
-- o único jeito de abrir).

local ContextActionService: ContextActionService = game:GetService("ContextActionService")
local UserInputService: UserInputService = game:GetService("UserInputService")
local Players: Players = game:GetService("Players")
local RunService: RunService = game:GetService("RunService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = Shared:WaitForChild("Balance")
local Types = require(Shared:WaitForChild("Types"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Keys = require(Shared:WaitForChild("Keys"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local AttributeInfo = require(Shared:WaitForChild("AttributeInfo"))
local GearInfo = require(Shared:WaitForChild("GearInfo"))
local GearSnapshot = require(Shared:WaitForChild("GearSnapshot"))
local ClassState = require(script.Parent.Parent:WaitForChild("ClassState"))
local Gear = require(Balance:WaitForChild("Gear"))

local ChatBlocker = require(script.Parent.Parent:WaitForChild("ChatBlocker"))
local SideMenu = require(script.Parent.Parent:WaitForChild("SideMenu"))
local TextFit = require(script.Parent.Parent:WaitForChild("TextFit"))
local UiKit = require(script.Parent.Parent:WaitForChild("UiKit"))
local UiTheme = require(script.Parent.Parent:WaitForChild("UiTheme"))

local localPlayer = Players.LocalPlayer

local ACTION_NAME = "ToggleCharacter"

-- Janela principal (px da tela virtual: UiKit.canvas)
local WINDOW_SIZE = Vector2.new(1080, 630)
local LEFT_WIDTH = 520 -- lado do personagem
local SLOT_SIZE = 76
local SLOT_GAP = 8
local CELL_SIZE = 62 -- célula da mochila (as células encostam; o bloco de cada uma fica 2 px para dentro)
local CELL_COLUMNS = 7
local TAB_HEIGHT = 30 -- abas das categorias da mochila
local GRID_TOP = 38 + TAB_HEIGHT + 6

-- Categorias da mochila (designer, 30/11: Todos, Armas, Equipamentos e Materiais; sem Consumíveis, que ficam na barra
-- de ações). Só filtram a tela: a ordem, o espaço do baú e as regras não mudam.
type Category = "All" | "Weapons" | "Gear" | "Materials"
local CATEGORIES: { { id: Category, text: string } } = {
	{ id = "All", text = "Todos" },
	{ id = "Weapons", text = "Armas" },
	{ id = "Gear", text = "Equipamentos" },
	{ id = "Materials", text = "Materiais" },
}
local CIRCLE_SPEED = 0 -- graus por segundo do anel atrás do avatar (o anel cartoon fica parado)
local VITALS_STEP = 0.2 -- s entre duas leituras da vida, stamina e mana com a janela aberta

-- Janela "Distribuir pontos"
local ROW_HEIGHT = 56
local ALLOC_SIZE = Vector2.new(540, 112 + #AttributeInfo * ROW_HEIGHT + 48)

local WEAPON_SLOT: Types.EquipSlot = "Weapon"
local LEFT_SLOTS: { Types.EquipSlot } = { "Helmet", "Armor", "Pants", "Boots" }
local RIGHT_SLOTS: { Types.EquipSlot } = { "Weapon", "Bracelet", "Necklace" }
local SLOT_ICONS: { [string]: string } = UiTheme.slotIcons
-- A faixa embaixo do avatar (3 × 2)
type CombatStat = { key: string, name: string, icon: string }
local COMBAT_STATS: { CombatStat } = {
	{ key = "Health", name = "Vida", icon = "Vida" },
	{ key = "Stamina", name = "Stamina", icon = "Stamina" },
	{ key = "Mana", name = "Mana", icon = "Mana" },
	{ key = "Damage", name = "Dano", icon = "Dano" },
	{ key = "Defense", name = "Defesa", icon = "Defesa" },
	{ key = "Crit", name = "Crítico", icon = "Critico" },
}

local COLORS = UiTheme.colors
local EMPTY_ICON = UiTheme.colors.silhouette -- tom da silhueta do slot vazio (ícone "<Nome>Vazio" do atlas)
local WHITE = Color3.new(1, 1, 1)
local BONUS_INK = Color3.fromRGB(46, 154, 85) -- pontos do equipamento em texto sobre fundo claro

type Row = { value: TextLabel, preview: TextLabel, plus: UiKit.Button }
-- Compartimento de uma pilha da mochila e a cor da borda fora da seleção.
type StackView = { slot: UiKit.ItemSlot, color: Color3 }

local makeText = UiKit.text
local fmt = GearInfo.formatNumber

local CharacterController = {}

-- Janela principal
local screenGui: ScreenGui? = nil
local window: UiKit.Window? = nil
local menuEntry: SideMenu.Entry? = nil
local previewViewport: ViewportFrame? = nil
local headerLabel: TextLabel? = nil
local xpLabel: TextLabel? = nil
local xpBar: UiKit.Bar? = nil
local magicCircle: ImageLabel? = nil
local slotViews: { [string]: UiKit.ItemSlot } = {}
local statLabels: { [string]: TextLabel } = {}
local combatLabels: { [string]: TextLabel } = {}
local distributeButton: UiKit.Button? = nil
local chestGrid: ScrollingFrame? = nil
local chestHeader: TextLabel? = nil
local category: Category = "All"
local categoryButtons: { [string]: UiKit.Button } = {}
local emptyNote: TextLabel? = nil -- "Nada nesta categoria." (fora da grade: o UIGridLayout trataria como célula)
local goldLabel: TextLabel? = nil
local cells: { [number]: UiKit.ItemSlot } = {}
local stackViews: { [string]: StackView } = {}
local detailName: TextLabel? = nil
local detailStats: TextLabel? = nil
local detailButton: UiKit.Button? = nil
local detailIcon: UiKit.ItemSlot? = nil
local messageLabel: TextLabel? = nil

-- Janela "Distribuir pontos"
local allocWindow: UiKit.Window? = nil
local recommendedButton: UiKit.Button? = nil
local rows: { [string]: Row } = {}

-- Estado
local snapshot: Types.GearSnapshot = GearSnapshot.empty()
local selectedSlot: Types.EquipSlot? = nil -- peça escolhida num slot do personagem
local selectedId: number? = nil -- ou peça escolhida na mochila
local selectedStack: string? = nil -- ou pilha escolhida na mochila (gemStackKey / removerStackKey)

local function numberAttr(name: string): number
	local value = localPlayer:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function unspent(): number
	return numberAttr(Keys.PlayerAttr.UnspentPoints)
end

local function inRun(): boolean
	return localPlayer:GetAttribute(Keys.InRunAttr) == true
end

local function distributedAttributes(): Types.Attributes
	local attributes = Formulas.emptyAttributes()
	for _, info in AttributeInfo do
		attributes[info.key] = numberAttr(Keys.statAttr(info.key))
	end
	return attributes
end

local function gearAttributes(): Types.Attributes
	local attributes = Formulas.emptyAttributes()
	for _, info in AttributeInfo do
		attributes[info.key] = numberAttr(Keys.gearStatAttr(info.key))
	end
	return attributes
end

-- Tipo de dano da arma equipada (o Poder só vale nele). Nil = sem arma.
local function weaponDamageType(): Types.DamageType?
	local id = snapshot.equipped[WEAPON_SLOT]
	local entry = if id ~= nil then GearSnapshot.find(snapshot, id) else nil
	local def = if entry then Gear.byId[entry.defId] else nil
	return if def then def.damageType else nil
end

local function weaponPowerFor(damageType: Types.DamageType): number
	return if weaponDamageType() == damageType then numberAttr(Keys.PlayerAttr.WeaponPower) else 0
end

-- 0.055 -> "5,5%"; 0.1 -> "10%" (uma casa decimal só quando precisa, sem arredondar 5,5 para 6).
local function percent(fraction: number): string
	local value = math.round(fraction * 1000) / 10
	local text = if value == math.floor(value) then tostring(math.floor(value)) else string.format("%.1f", value)
	local withComma = string.gsub(text, "%.", ",") -- gsub devolve (texto, nº de trocas): fica só o texto
	return `{withComma}%`
end

-- Texto do efeito atual de cada atributo (só exibição), com os atributos efetivos e o Poder da arma.
local function preview(key: Types.AttributeName, attributes: Types.Attributes, classDef: Types.ClassDef): string
	if key == "Strength" then
		local damage = Formulas.damage(100, "Physical", attributes, classDef, weaponPowerFor("Physical"))
		return `Dano físico +{math.round(damage - 100)}%`
	elseif key == "Intelligence" then
		local damage = Formulas.damage(100, "Magical", attributes, classDef, weaponPowerFor("Magical"))
		return `Dano mágico +{math.round(damage - 100)}%`
	elseif key == "Vitality" then
		local level = numberAttr(Keys.PlayerAttr.Level)
		return `Vida máx {fmt(Formulas.maxHealth(classDef, attributes, level))}`
	elseif key == "Wisdom" then
		return `Mana máx {fmt(Formulas.maxMana(classDef, attributes))}`
	elseif key == "Dexterity" then
		return `Stamina máx {fmt(Formulas.maxStamina(classDef, attributes))}`
	elseif key == "Defense" then
		-- com a armadura da classe (Guerreiro): é a Defesa que vale no jogo
		return `Reduz dano em {percent(Formulas.defenseReduction(Formulas.totalDefense(classDef, attributes)))}`
	else
		local finds = string.gsub(string.format("%.2f", Formulas.luckFindMultiplier(attributes.Luck)), "%.?0+$", "")
		local findsText = string.gsub(finds, "%.", ",")
		return `Crítico {percent(Formulas.critChance(attributes.Luck))}  ·  Achados ×{findsText}`
	end
end

local function hexColor(color: Color3): string
	return string.format(
		"#%02X%02X%02X",
		math.round(color.R * 255),
		math.round(color.G * 255),
		math.round(color.B * 255)
	)
end

local function showMessage(text: string, ok: boolean)
	local label = messageLabel
	if label then
		label.Text = text
		label.TextColor3 = if ok then COLORS.bonus else COLORS.danger
	end
end

local function chestEntries(): { Types.GearEntry }
	local chest: { Types.GearEntry } = {}
	for _, entry in snapshot.gear do
		if not entry.inUse then
			table.insert(chest, entry)
		end
	end
	GearSnapshot.sortEntries(chest)
	return chest
end

-- Gema encaixada na peça: o ícone na cor do atributo, com o nível. Some sem gema.
local function setGemMark(slot: UiKit.ItemSlot, gem: Types.Gem?)
	slot.gem.Visible = gem ~= nil
	if gem then
		slot.gem.ImageColor3 = GearInfo.gemColor(gem.attribute)
		slot.gemLevel.Text = tostring(gem.level)
	end
end

local function setIcon(slot: UiKit.ItemSlot, name: string, color: Color3)
	slot.icon.Visible = true
	slot.icon.ImageRectOffset = UiTheme.icons[name] or Vector2.zero
	slot.icon.ImageColor3 = color
end

local function gemStackKey(attribute: Types.GemAttribute, level: number): string
	return `gem:{attribute}:{level}`
end

local function removerStackKey(level: number): string
	return `remover:{level}`
end

local function equippedEntry(slot: Types.EquipSlot): Types.GearEntry?
	local id = snapshot.equipped[slot]
	return if id ~= nil then GearSnapshot.find(snapshot, id) else nil
end

-- Detalhes da pilha escolhida na mochila: nome, cor e texto. Nil se a pilha não existe mais.
local function stackDetail(key: string): (string?, Color3, string)
	for _, stack in snapshot.gems do
		if gemStackKey(stack.attribute, stack.level) == key then
			return GearInfo.gemName(stack.attribute, stack.level),
				GearInfo.gemColor(stack.attribute),
				`{GearInfo.gemEffect(stack.attribute, stack.level)} numa peça  ·  no baú: {stack.count}  ·  incruste`
					.. " na Forja (bigorna atrás da loja)"
		end
	end
	for _, stack in snapshot.removers do
		if removerStackKey(stack.level) == key then
			return GearInfo.removerName(stack.level),
				COLORS.text,
				`Tira uma gema Nv{stack.level} da peça, inteira (na Forja)  ·  no baú: {stack.count}`
		end
	end
	return nil, COLORS.text, ""
end

-- ===== Detalhes da peça escolhida =====

-- Ação possível para a peça escolhida: texto, estilo do botão (UiKit.styleButton) e motivo do bloqueio (nil = liberado).
local function currentAction(): (string?, string, string?)
	if selectedStack ~= nil then
		return nil, "disabled", nil -- gemas e Removedores: a ação é na Forja
	elseif selectedId ~= nil then
		local entry = GearSnapshot.find(snapshot, selectedId)
		local def = if entry then Gear.byId[entry.defId] else nil
		if not entry or not def or entry.inUse then
			return nil, "disabled", nil
		end
		local text = if snapshot.equipped[def.slot] ~= nil then "Trocar" else "Equipar"
		if inRun() then
			return text, "disabled", "Troca de equipamento só no lobby"
		end
		if def.classId ~= nil and def.classId ~= ClassState.id() then
			return text, "disabled", "Esta arma é de outra classe"
		end
		if numberAttr(Keys.PlayerAttr.Level) < def.minLevel then
			return text, "disabled", `Precisa do nível {def.minLevel}`
		end
		return text, "primary", nil
	elseif selectedSlot ~= nil then
		if not equippedEntry(selectedSlot) then
			return nil, "disabled", nil
		end
		if selectedSlot == WEAPON_SLOT then
			return "Só trocar", "disabled", "A arma não pode ser tirada: escolha outra arma na mochila"
		end
		if inRun() then
			return "Tirar", "disabled", "Troca de equipamento só no lobby"
		end
		if GearSnapshot.chestCount(snapshot) >= Gear.chestCapacity then
			return "Tirar", "disabled", `Baú cheio ({Gear.chestCapacity}/{Gear.chestCapacity}): venda algo antes`
		end
		return "Tirar", "danger", nil
	end
	return nil, "disabled", nil
end

local function refreshDetail()
	local nameLabel, statsLabel, button = detailName, detailStats, detailButton
	if not nameLabel or not statsLabel or not button then
		return
	end
	local entry: Types.GearEntry? = nil
	local emptySlot: Types.EquipSlot? = nil
	if selectedId ~= nil then
		entry = GearSnapshot.find(snapshot, selectedId)
	elseif selectedSlot ~= nil then
		entry = equippedEntry(selectedSlot)
		if not entry then
			emptySlot = selectedSlot
		end
	end
	local def = if entry then Gear.byId[entry.defId] else nil
	local stackName: string?, stackColor: Color3, stackText = nil, COLORS.text, ""
	if selectedStack ~= nil then
		stackName, stackColor, stackText = stackDetail(selectedStack)
	end
	if stackName then
		nameLabel.Text = `<font color="{hexColor(stackColor)}">{stackName}</font>`
		statsLabel.Text = stackText
	elseif entry and def then
		local rarity: Types.Rarity = entry.rarity
		-- Nome na cor da raridade; a raridade por extenso vai na linha de baixo (com o "+N" não cabia ao lado).
		local color = hexColor(GearInfo.rarityColor(rarity))
		nameLabel.Text = `<font color="{color}">{GearInfo.displayName(def, entry.enhance)}</font>`
		local slotText = `{GearInfo.rarityLabel(rarity)}  ·  {GearInfo.slotLabel(def.slot)}`
		local gem = entry.gem
		local gemText = if gem then `  ·  Gema Nv{gem.level}: {GearInfo.gemEffect(gem.attribute, gem.level)}` else ""
		-- peça equipada que não cabe no avatar: o bônus vale, só não aparece no corpo (GearVisualService)
		local worn = snapshot.equipped[def.slot] == entry.id
		local out = if worn then localPlayer:GetAttribute(Keys.gearOutOfBodyAttr(def.slot)) else nil
		local outText = if typeof(out) == "string"
			then "  ·  Não aparece no seu avatar (o bônus continua valendo)"
			else ""
		statsLabel.Text = `{slotText}  ·  {GearInfo.describe(def, rarity, entry.enhance)}{gemText}{outText}`
	elseif emptySlot then
		nameLabel.Text = `{GearInfo.slotLabel(emptySlot)}: vazio`
		statsLabel.Text = "Escolha uma peça deste tipo na mochila"
	else
		nameLabel.Text = "Clique numa peça"
		statsLabel.Text = "do personagem ou da mochila. Para destruir um item, arraste-o para fora da janela."
	end
	-- o compartimento grande ao lado do nome
	local big = detailIcon
	if big then
		local entryDef = if entry then Gear.byId[entry.defId] else nil
		big.icon.Visible = false
		big.badge.Text = ""
		setGemMark(big, nil)
		if stackName then
			local isGem = string.sub(selectedStack or "", 1, 4) == "gem:"
			setIcon(big, if isGem then "Gema" else "Removedor", if isGem then stackColor else WHITE)
			UiKit.setItemBorder(big, stackColor, false)
		elseif entry and entryDef then
			setIcon(big, UiTheme.gearIcon(entryDef.slot, entryDef.model), WHITE)
			big.badge.Text = GearInfo.enhanceLabel(entry.enhance)
			setGemMark(big, entry.gem)
			UiKit.setItemBorder(big, GearInfo.rarityColor(entry.rarity), false)
		elseif emptySlot then
			setIcon(big, SLOT_ICONS[emptySlot] .. "Vazio", EMPTY_ICON)
			UiKit.setItemBorder(big, nil, false)
		else
			UiKit.setItemBorder(big, nil, false)
		end
	end
	local text, style, _ = currentAction()
	button.button.Visible = text ~= nil
	button.label.Text = text or ""
	UiKit.styleButton(button, style)
end

local function onDetailAction()
	local text, _, blocked = currentAction()
	if not text then
		return
	end
	if blocked then
		showMessage(blocked, false)
		return
	end
	if selectedId ~= nil then
		Remotes.get("EquipGear"):FireServer(selectedId)
	elseif selectedSlot ~= nil then
		Remotes.get("UnequipGear"):FireServer(selectedSlot)
	end
end

-- ===== Slots, mochila e atributos =====

local function refreshSlots()
	for _, slot: Types.EquipSlot in Gear.slots do
		local view = slotViews[slot]
		if view then
			local entry = equippedEntry(slot)
			if entry then
				local def = Gear.byId[entry.defId]
				setIcon(view, UiTheme.gearIcon(slot, if def then def.model else nil), WHITE)
			else
				setIcon(view, SLOT_ICONS[slot] .. "Vazio", EMPTY_ICON)
			end
			view.badge.Text = if entry then GearInfo.enhanceLabel(entry.enhance) else ""
			setGemMark(view, if entry then entry.gem else nil)
			local color = if entry then GearInfo.rarityColor(entry.rarity) else nil
			UiKit.setItemBorder(view, color, selectedSlot == slot)
		end
	end
	for id, view in cells do
		local entry = GearSnapshot.find(snapshot, id)
		if entry then
			UiKit.setItemBorder(view, GearInfo.rarityColor(entry.rarity), selectedId == id)
		end
	end
	for key, view in stackViews do
		UiKit.setItemBorder(view.slot, view.color, selectedStack == key)
	end
end

local function effectiveAttributes(): Types.Attributes
	return Formulas.addAttributes(distributedAttributes(), gearAttributes())
end

local function setCombat(key: string, text: string)
	local label = combatLabels[key]
	if label then
		label.Text = text
	end
end

-- Vida, stamina e mana de agora (mudam o tempo todo: lidas em VITALS_STEP com a janela aberta)
local function refreshVitals()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		setCombat("Health", `{math.floor(humanoid.Health)} / {math.floor(humanoid.MaxHealth)}`)
	end
	local attr = Keys.PlayerAttr
	setCombat("Stamina", `{math.floor(numberAttr(attr.Stamina))} / {math.floor(numberAttr(attr.MaxStamina))}`)
	setCombat("Mana", `{math.floor(numberAttr(attr.Mana))} / {math.floor(numberAttr(attr.MaxMana))}`)
end

-- Do golpe mais fraco ao mais forte do combo, com os atributos e o Poder da arma (sem crítico e sem a Defesa do alvo)
local function damageRange(classDef: Types.ClassDef, attributes: Types.Attributes): string
	local low, high = math.huge, 0
	local damageType: Types.DamageType = classDef.comboDamageType -- o Mago ataca com dano mágico
	for _, hit in classDef.combo do
		local damage = Formulas.damage(hit.baseDamage, damageType, attributes, classDef, weaponPowerFor(damageType))
		low, high = math.min(low, damage), math.max(high, damage)
	end
	local first, last = math.round(low), math.round(high)
	return if first == last then tostring(first) else `{first} – {last}`
end

local function refreshStats()
	local classDef = ClassState.current()
	local distributed = distributedAttributes()
	local bonus = gearAttributes()
	local effective = effectiveAttributes()
	for _, info in AttributeInfo do
		local label = statLabels[info.key]
		if label then
			local extra = bonus[info.key]
			local value = if extra > 0
				then `{distributed[info.key]}<font color="{hexColor(BONUS_INK)}">+{fmt(extra)}</font>`
				else tostring(distributed[info.key])
			label.Text = `<font color="{hexColor(COLORS.dim)}">{info.short}</font> {value}`
		end
	end
	refreshVitals()
	setCombat("Damage", damageRange(classDef, effective))
	-- dano que sobra depois da Defesa total e da fragilidade da classe (Mago e Arqueiro recebem mais)
	local blocked = 1 - Formulas.damageTakenFactor(classDef, effective)
	setCombat("Defense", if blocked >= 0 then percent(blocked) else `-{percent(-blocked)}`)
	setCombat("Crit", percent(Formulas.critChance(effective.Luck)))
	local header = headerLabel
	if header then
		header.Text = `{classDef.displayName}  ·  Nível {numberAttr(Keys.PlayerAttr.Level)}`
	end
	local xp, toNext = numberAttr(Keys.PlayerAttr.XP), numberAttr(Keys.PlayerAttr.XPToNext)
	if xpLabel then
		xpLabel.Text = if toNext > 0 then `EXP: {math.floor(xp)} / {math.floor(toNext)}` else "Nível máximo"
	end
	if xpBar then
		UiKit.setBar(xpBar, if toNext > 0 then xp else 1, if toNext > 0 then toNext else 1)
	end
	local points = unspent()
	local distribute = distributeButton
	if distribute then
		distribute.label.Text = if points > 0 then `Distribuir pontos (+{points})` else "Distribuir pontos"
		UiKit.styleButton(distribute, if points > 0 then "gold" else "normal")
	end
	local gold = goldLabel
	if gold then
		gold.Text = UiKit.thousands(numberAttr(Keys.PlayerAttr.Gold))
	end
end

local refresh: () -> () -- definido abaixo (as células chamam ao serem clicadas)

-- ===== Destruir: arrastar um item da mochila para fora da janela, com confirmação (decisão do designer) =====
-- "Fora" = fora da janela Personagem inteira: soltar em cima do personagem não destrói nada.

-- O que o arrasto leva: o nome e o aviso da confirmação, a aparência do "fantasma" que segue o ponteiro e o pedido
-- ao servidor. `blocked` = motivo para não poder destruir (mostrado na hora, sem abrir a confirmação).
type DragItem = {
	name: string,
	warning: string,
	icon: string,
	iconColor: Color3,
	color: Color3, -- borda (raridade ou a cor da gema)
	blocked: string?,
	destroy: () -> (),
}

local DRAG_START_DISTANCE = 10 -- px que o ponteiro anda antes de virar arrasto (menos que isso é clique)
local TOUCH_HOLD_TIME = 0.35 -- s segurando no toque antes de arrastar (arrastar logo de cara é rolar a mochila)

local GHOST_SIZE = 54 -- px de verdade (o fantasma fica fora da tela virtual)

local pressItem: DragItem? = nil
local pressStart = Vector2.zero
local pressAt = 0
local pressTouch = false
local dragGhost: ImageButton? = nil
local confirmFrame: Frame? = nil
local confirmText: TextLabel? = nil
local pendingDestroy: DragItem? = nil

local function startPress(item: DragItem, input: InputObject)
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
		return
	end
	pressItem = item
	pressStart = Vector2.new(input.Position.X, input.Position.Y)
	pressAt = os.clock()
	pressTouch = kind == Enum.UserInputType.Touch
end

local function moveGhost(position: Vector2)
	local ghost = dragGhost
	if ghost then
		ghost.Position = UDim2.fromOffset(position.X, position.Y)
	end
end

local function startDrag(item: DragItem, position: Vector2)
	local parent = screenGui
	if not parent then
		return
	end
	local slot = UiKit.itemSlot(parent, "DragGhost", GHOST_SIZE, UDim2.new(), item.icon)
	slot.icon.ImageColor3 = item.iconColor
	UiKit.setItemBorder(slot, item.color, false)
	local ghost = slot.button
	ghost.AnchorPoint = Vector2.new(0.5, 0.5)
	ghost.Active = false
	ghost.ImageTransparency = 0.15
	ghost.ZIndex = 50
	dragGhost = ghost
	moveGhost(position)
	if chestGrid then
		chestGrid.ScrollingEnabled = false
	end
end

local function stopDrag()
	pressItem = nil
	if dragGhost then
		dragGhost:Destroy()
		dragGhost = nil
	end
	if chestGrid then
		chestGrid.ScrollingEnabled = true
	end
end

-- O ponto está dentro da janela Personagem? (Mesmo espaço de coordenadas do InputObject.Position e do
-- AbsolutePosition: o UIScale da janela já entra no AbsolutePosition/AbsoluteSize.)
local function insideWindow(position: Vector2): boolean
	local view = window
	if not view then
		return false
	end
	local frame = view.frame
	local topLeft = frame.AbsolutePosition
	local bottomRight = topLeft + frame.AbsoluteSize
	return position.X >= topLeft.X
		and position.X <= bottomRight.X
		and position.Y >= topLeft.Y
		and position.Y <= bottomRight.Y
end

local function closeConfirm()
	pendingDestroy = nil
	if confirmFrame then
		confirmFrame.Visible = false
	end
end

local function askDestroy(item: DragItem)
	if item.blocked then
		showMessage(item.blocked, false)
		return
	end
	pendingDestroy = item
	if confirmText then
		confirmText.Text = `{item.name}\n{item.warning}Não dá para desfazer.`
	end
	if confirmFrame then
		confirmFrame.Visible = true
	end
end

local function onPointerMoved(input: InputObject)
	local item = pressItem
	if not item then
		return
	end
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseMovement and kind ~= Enum.UserInputType.Touch then
		return
	end
	local position = Vector2.new(input.Position.X, input.Position.Y)
	if not dragGhost then
		if (position - pressStart).Magnitude < DRAG_START_DISTANCE then
			return
		end
		if pressTouch and os.clock() - pressAt < TOUCH_HOLD_TIME then
			pressItem = nil -- no toque, arrastar logo de cara é rolar a mochila
			return
		end
		startDrag(item, position)
	end
	moveGhost(position)
end

local function onPointerReleased(input: InputObject)
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
		return
	end
	local item = pressItem
	local dragged = dragGhost ~= nil
	stopDrag()
	local position = Vector2.new(input.Position.X, input.Position.Y)
	if item and dragged and not insideWindow(position) then
		askDestroy(item)
	end
end

local function rebuildChest()
	local grid = chestGrid
	if not grid then
		return
	end
	for _, child in grid:GetChildren() do
		if not child:IsA("UIGridLayout") then
			child:Destroy()
		end
	end
	table.clear(cells)
	table.clear(stackViews)
	local chest = chestEntries()
	local used = GearSnapshot.chestCount(snapshot) -- peças + 1 por pilha de gema ou Removedor
	local header = chestHeader
	if header then
		header.Text = `{used} / {Gear.chestCapacity}`
		header.TextColor3 = if used > Gear.chestCapacity then COLORS.danger else COLORS.dim
	end

	local function makeCell(name: string, index: number, iconName: string?): UiKit.ItemSlot
		local slot = UiKit.itemSlot(grid, name, CELL_SIZE, UDim2.new(), iconName, true)
		slot.button.LayoutOrder = index
		if not iconName then -- compartimento vazio: não clica
			slot.button.Active = false
			slot.button.AutoButtonColor = false
		end
		return slot
	end

	local function selectStack(key: string)
		selectedStack = key
		selectedId = nil
		selectedSlot = nil
		showMessage("", true)
		refresh()
	end

	-- Pilha (gema ou Removedor): ícone, "Nv1" no canto e a quantidade embaixo. Arrastar para fora destrói a pilha
	-- inteira (decisão do designer: destruir serve para liberar o espaço do baú).
	local function makeStack(key: string, index: number, level: number, count: number, item: DragItem)
		local slot = makeCell(`Stack_{key}`, index, item.icon)
		slot.icon.ImageColor3 = item.iconColor
		slot.badge.Text = `Nv{level}`
		slot.badge.TextColor3 = COLORS.light
		slot.count.Text = `×{count}`
		stackViews[key] = { slot = slot, color = item.color }
		slot.button.Activated:Connect(function()
			selectStack(key)
		end)
		slot.button.InputBegan:Connect(function(input: InputObject)
			startPress(item, input)
		end)
	end

	for id, view in categoryButtons do
		-- aba aberta em verde-menta com o texto branco; as outras em azul com o texto em tinta (sem contorno)
		local active = id == category
		view.button.ImageColor3 = if active then COLORS.mint else COLORS.blue
		view.label.TextColor3 = if active then COLORS.light else COLORS.ink
	end
	local showWeapons = category == "All" or category == "Weapons"
	local showGear = category == "All" or category == "Gear"
	local showMaterials = category == "All" or category == "Materials"

	local index = 0
	for _, entry in chest do
		local def = Gear.byId[entry.defId]
		local isWeapon = def.slot == WEAPON_SLOT
		if (isWeapon and not showWeapons) or (not isWeapon and not showGear) then
			continue
		end
		index += 1
		local rarity: Types.Rarity = entry.rarity
		local slot = makeCell(`Item_{entry.id}`, index, UiTheme.gearIcon(def.slot, def.model))
		slot.badge.Text = GearInfo.enhanceLabel(entry.enhance)
		setGemMark(slot, entry.gem)
		cells[entry.id] = slot
		local id = entry.id
		slot.button.Activated:Connect(function()
			selectedId = id
			selectedSlot = nil
			selectedStack = nil
			showMessage("", true)
			refresh()
		end)
		-- A fortalecida pode ser destruída (o aviso lembra quanto ela vale na loja); a com gema, não.
		local item: DragItem = {
			name = GearInfo.fullName(def, rarity, entry.enhance),
			warning = if entry.enhance > 0
				then `O +{entry.enhance} se perde junto (na loja ela vale {Formulas.gearSellPrice(
					def,
					rarity,
					entry.enhance
				)} Gold). `
				else "",
			icon = UiTheme.gearIcon(def.slot, def.model),
			iconColor = WHITE,
			color = GearInfo.rarityColor(rarity),
			blocked = if entry.gem then "Peça com gema: extraia a gema na Forja antes de destruir" else nil,
			destroy = function()
				Remotes.get("DestroyGear"):FireServer(id)
			end,
		}
		slot.button.InputBegan:Connect(function(input: InputObject)
			startPress(item, input)
		end)
	end
	local gemStacks: { Types.GemStack } = if showMaterials then snapshot.gems else {}
	for _, stack in gemStacks do
		index += 1
		local attribute: Types.GemAttribute = stack.attribute
		local level = stack.level
		makeStack(gemStackKey(attribute, level), index, level, stack.count, {
			name = `{GearInfo.gemName(attribute, level)} (×{stack.count})`,
			warning = "Some a pilha inteira. ",
			icon = "Gema",
			iconColor = GearInfo.gemColor(attribute),
			color = GearInfo.gemColor(attribute),
			blocked = nil,
			destroy = function()
				Remotes.get("DestroyGems"):FireServer(attribute, level)
			end,
		})
	end
	local removerStacks: { Types.RemoverStack } = if showMaterials then snapshot.removers else {}
	for _, stack in removerStacks do
		index += 1
		local level = stack.level
		makeStack(removerStackKey(level), index, level, stack.count, {
			name = `{GearInfo.removerName(level)} (×{stack.count})`,
			warning = "Some a pilha inteira. ",
			icon = "Removedor",
			iconColor = WHITE,
			color = COLORS.dim,
			blocked = nil,
			destroy = function()
				Remotes.get("DestroyRemovers"):FireServer(level)
			end,
		})
	end
	-- Todos: os espaços vazios até a capacidade do baú. Categoria: só completa as linhas (no mínimo 5), para a grade
	-- não parecer outra mochila com 50 espaços próprios.
	local total = if category == "All"
		then math.max(Gear.chestCapacity, index)
		else math.max(5 * CELL_COLUMNS, math.ceil(index / CELL_COLUMNS) * CELL_COLUMNS)
	for empty = index + 1, total do
		makeCell(`Empty_{empty}`, empty, nil)
	end
	if emptyNote then
		emptyNote.Visible = index == 0 and category ~= "All"
	end
end

refresh = function()
	local entry = menuEntry
	if entry then
		local points = unspent()
		entry.setText(if points > 0 then `Personagem (+{points})` else "Personagem", points > 0)
		entry.setActive(window ~= nil and window.frame.Visible)
	end
	if window and window.frame.Visible then
		refreshStats()
		refreshSlots()
		refreshDetail()
	end
	local alloc = allocWindow
	if alloc and alloc.frame.Visible then
		local points = unspent()
		if recommendedButton then
			UiKit.styleButton(recommendedButton, if points > 0 then "gold" else "disabled")
		end
		local classDef = ClassState.current()
		local distributed = distributedAttributes()
		local bonus = gearAttributes()
		local effective = Formulas.addAttributes(distributed, bonus)
		for _, info in AttributeInfo do
			local row = rows[info.key]
			if row then
				local extra = bonus[info.key]
				row.value.Text = if extra > 0
					then `{distributed[info.key]} <font color="{hexColor(BONUS_INK)}">+{fmt(extra)}</font>`
					else tostring(distributed[info.key])
				row.preview.Text = preview(info.key, effective, classDef)
				UiKit.styleButton(row.plus, if points > 0 then "primary" else "disabled")
			end
		end
	end
end

-- ===== Visual 3D do personagem =====

-- Cópia do personagem para a janela (sem scripts: um LocalScript copiado rodaria dentro do PlayerGui).
local function refreshPreview()
	local viewport = previewViewport
	if not viewport then
		return
	end
	for _, child in viewport:GetChildren() do
		child:Destroy()
	end
	local character = localPlayer.Character
	if not character then
		return
	end
	local wasArchivable = character.Archivable
	character.Archivable = true
	local clone = character:Clone()
	character.Archivable = wasArchivable
	if not clone then
		return
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("Sound") then
			descendant:Destroy()
		end
	end
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	clone:PivotTo(CFrame.new())
	clone.Parent = world
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	-- O personagem olha para -Z: a câmera fica na frente dele, um pouco acima, com os pés no tampo do pedestal.
	camera.CFrame = CFrame.lookAt(Vector3.new(0, -0.18, -10.2), Vector3.new(0, -0.78, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

-- ===== Montagem =====

local function buildSlotColumn(parent: Frame, slots: { Types.EquipSlot }, x: number, y: number)
	for index, slot: Types.EquipSlot in slots do
		local position = UDim2.fromOffset(x, y + (index - 1) * (SLOT_SIZE + SLOT_GAP))
		local view = UiKit.itemSlot(parent, `Slot_{slot}`, SLOT_SIZE, position, SLOT_ICONS[slot])
		view.button.Activated:Connect(function()
			selectedSlot = slot
			selectedId = nil
			selectedStack = nil
			showMessage("", true)
			refresh()
		end)
		slotViews[slot] = view
	end
end

-- O avatar no meio: brilho azul, círculo mágico (gira devagar), pedestal de pedra e o personagem 3D por cima
local function buildAvatar(side: Frame, x: number, y: number, width: number, height: number)
	local function image(name: string, id: string, size: Vector2, center: Vector2, z: number): ImageLabel
		local label = Instance.new("ImageLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromOffset(x + center.X, y + center.Y)
		label.Size = UDim2.fromOffset(size.X, size.Y)
		label.Image = id
		label.ZIndex = z
		label.Parent = side
		return label
	end
	local middle = width / 2
	-- anel azul com o miolo azul-claro (prévia aprovada), brilho branco atrás do personagem e a sombra dos pés
	local ring = image("MagicCircle", UiTheme.images.circle, Vector2.one * 290, Vector2.new(middle, 158), 1)
	ring.ImageColor3 = COLORS.ring
	magicCircle = ring
	-- miolo liso (com a arte do círculo, o brilho de cima fazia o fundo parecer uma bolha)
	local inner = image("Inner", "", Vector2.one * 244, Vector2.new(middle, 160), 2)
	inner.BackgroundTransparency = 0
	inner.BackgroundColor3 = COLORS.card
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = inner
	local glow = image("Glow", UiTheme.images.glow, Vector2.one * 230, Vector2.new(middle, 150), 3)
	glow.ImageColor3 = COLORS.magic
	glow.ImageTransparency = 0.5
	local shadow = image("Shadow", UiTheme.images.glow, Vector2.new(170, 36), Vector2.new(middle, height - 30), 3)
	shadow.ImageColor3 = COLORS.outline
	shadow.ImageTransparency = 0.45

	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Preview"
	viewport.Position = UDim2.fromOffset(x, y)
	viewport.Size = UDim2.fromOffset(width, height)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(165, 162, 172)
	viewport.LightColor = Color3.fromRGB(255, 246, 232)
	viewport.LightDirection = Vector3.new(-0.6, -1, 1)
	viewport.ZIndex = 4
	viewport.Parent = side
	previewViewport = viewport
end

local function buildCharacterSide(body: Frame)
	local side = Instance.new("Frame")
	side.Name = "CharacterSide"
	side.BackgroundTransparency = 1
	side.Size = UDim2.new(0, LEFT_WIDTH, 1, 0)
	side.Parent = body

	-- nome, classe, nível e EXP
	local name = makeText(side, localPlayer.DisplayName, UDim2.fromOffset(250, 34), UDim2.fromOffset(2, -4), 34)
	name.TextColor3 = COLORS.metal
	UiKit.title(name)
	TextFit.shrinkToFit(name, 16)
	local header = makeText(side, "", UDim2.fromOffset(250, 20), UDim2.fromOffset(4, 28), 18)
	header.TextColor3 = COLORS.title
	headerLabel = header
	local xpText = makeText(side, "", UDim2.fromOffset(230, 20), UDim2.fromOffset(LEFT_WIDTH - 232, 6), 17)
	xpText.TextXAlignment = Enum.TextXAlignment.Right
	xpText.TextColor3 = COLORS.dim
	xpLabel = xpText
	xpBar = UiKit.thinBar(side, Vector2.new(230, 10), UDim2.fromOffset(LEFT_WIDTH - 232, 31), COLORS.xp)

	local top = 58
	local height = 4 * SLOT_SIZE + 3 * SLOT_GAP
	local middleX = SLOT_SIZE + 8
	buildAvatar(side, middleX, top, LEFT_WIDTH - 2 * middleX, height)
	buildSlotColumn(side, LEFT_SLOTS, 0, top)
	buildSlotColumn(side, RIGHT_SLOTS, LEFT_WIDTH - SLOT_SIZE, top)

	-- faixa dos 6 valores de combate, abaixo do avatar (decisão do designer: nunca numa coluna lateral)
	local strip = UiKit.card(side, UDim2.fromOffset(LEFT_WIDTH, 84), UDim2.fromOffset(0, top + height + 6))
	strip.Name = "Stats"
	strip.ZIndex = 5
	local cellWidth = (LEFT_WIDTH - 30) / 3
	for index, info in COMBAT_STATS do
		local column, line = (index - 1) % 3, math.floor((index - 1) / 3)
		local x, y = 16 + column * cellWidth, 9 + line * 34
		UiKit.icon(strip, info.icon, 26, UDim2.fromOffset(x + 4, y + 2))
		local title = makeText(strip, info.name, UDim2.fromOffset(60, 30), UDim2.fromOffset(x + 32, y), 17)
		title.TextColor3 = COLORS.dim
		local value = makeText(strip, "", UDim2.fromOffset(cellWidth - 42, 30), UDim2.fromOffset(x + 32, y), 19)
		value.TextXAlignment = Enum.TextXAlignment.Right
		combatLabels[info.key] = value
		if column > 0 and line == 0 then
			UiKit.divider(strip, UDim2.fromOffset(1, 58), UDim2.fromOffset(x - 4, 13))
		end
	end

	-- os 7 atributos (distribuídos + equipamento em verde) e o botão de distribuir
	local statsTop = top + height + 94
	-- área afundada atrás do personagem, dos compartimentos, dos valores e dos atributos
	UiKit.recess(side, UDim2.fromOffset(LEFT_WIDTH + 20, statsTop + 40), UDim2.fromOffset(-10, -10))
	for index, info in AttributeInfo do
		local chipWidth = LEFT_WIDTH / 7
		UiKit.card(
			side,
			UDim2.fromOffset(chipWidth - 4, 28),
			UDim2.fromOffset((index - 1) * chipWidth + 2, statsTop - 3),
			COLORS.blue
		)
		local label = makeText(
			side,
			"",
			UDim2.fromOffset(LEFT_WIDTH / 7, 22),
			UDim2.fromOffset((index - 1) * LEFT_WIDTH / 7, statsTop),
			17
		)
		label.RichText = true
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.ZIndex = 2
		TextFit.shrinkToFit(label, 11)
		statLabels[info.key] = label
	end
	distributeButton = UiKit.button(
		side,
		"DistributeButton",
		"Distribuir pontos",
		Vector2.new(LEFT_WIDTH, 36),
		UDim2.fromOffset(0, statsTop + 27)
	)
end

local function buildInventorySide(body: Frame)
	local side = Instance.new("Frame")
	side.Name = "InventorySide"
	side.BackgroundTransparency = 1
	side.Position = UDim2.fromOffset(LEFT_WIDTH + 32, 0)
	side.Size = UDim2.new(1, -(LEFT_WIDTH + 32), 1, 0)
	side.Parent = body
	UiKit.ornateDivider(body, WINDOW_SIZE.Y - 122, UDim2.new(0, LEFT_WIDTH + 16, 0.5, 0), true)

	local title = makeText(side, "Mochila", UDim2.fromOffset(140, 34), UDim2.fromOffset(2, -4), 34)
	title.TextColor3 = COLORS.metal
	UiKit.title(title)
	local used = makeText(side, "", UDim2.fromOffset(80, 24), UDim2.fromOffset(120, 4), 19)
	used.TextColor3 = COLORS.dim
	chestHeader = used
	UiKit.icon(side, "Gold", 26, UDim2.new(1, -116, 0, 2))
	local gold = makeText(side, "0", UDim2.fromOffset(86, 26), UDim2.new(1, -86, 0, 2), 22)
	gold.TextColor3 = COLORS.gold
	goldLabel = gold

	local detailHeight = 148
	local gridWidth = CELL_COLUMNS * CELL_SIZE
	local tabs = Instance.new("Frame")
	tabs.Name = "Tabs"
	tabs.BackgroundTransparency = 1
	tabs.Position = UDim2.fromOffset(0, 38)
	tabs.Size = UDim2.fromOffset(gridWidth, TAB_HEIGHT)
	tabs.Parent = side
	local gap = 6
	local tabWidth = (gridWidth - gap * (#CATEGORIES - 1)) / #CATEGORIES
	for order, info in CATEGORIES do
		local id: Category = info.id
		local view = UiKit.button(
			tabs,
			`Tab_{id}`,
			info.text,
			Vector2.new(tabWidth, TAB_HEIGHT),
			UDim2.fromOffset((order - 1) * (tabWidth + gap), 0)
		)
		view.label.TextSize = 17
		TextFit.shrinkToFit(view.label, 12) -- "Equipamentos" encolhe em vez de cortar
		view.button.Activated:Connect(function()
			if category ~= id then
				category = id
				rebuildChest()
			end
		end)
		categoryButtons[id] = view
	end

	local grid = Instance.new("ScrollingFrame")
	-- área afundada atrás da grade
	UiKit.recess(
		side,
		UDim2.new(0, gridWidth + 12, 1, -(GRID_TOP + detailHeight + 10) + 12),
		UDim2.fromOffset(-6, GRID_TOP - 6)
	).Name =
		"GridBack"

	grid.Name = "Grid"
	grid.Position = UDim2.fromOffset(0, GRID_TOP)
	grid.Size = UDim2.new(0, gridWidth + 10, 1, -(GRID_TOP + detailHeight + 10)) -- a barra de rolagem fica fora do fundo
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 6
	grid.ScrollBarImageColor3 = COLORS.bronze
	grid.CanvasSize = UDim2.new()
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.ScrollingDirection = Enum.ScrollingDirection.Y
	grid.Parent = side
	local note = makeText(
		side,
		"Nada nesta categoria.",
		UDim2.fromOffset(gridWidth, CELL_SIZE),
		UDim2.fromOffset(0, GRID_TOP),
		17
	)
	note.Name = "EmptyNote"
	note.TextXAlignment = Enum.TextXAlignment.Center
	note.TextColor3 = COLORS.dim
	note.ZIndex = 3
	note.Visible = false
	emptyNote = note
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(CELL_SIZE, CELL_SIZE)
	layout.CellPadding = UDim2.new()
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	chestGrid = grid

	-- Detalhes da peça escolhida + ação.
	local detail = UiKit.card(side, UDim2.new(1, 0, 0, detailHeight), UDim2.new(0, 0, 1, -detailHeight))
	detail.Name = "Detail"
	local slot = UiKit.itemSlot(detail, "DetailIcon", 72, UDim2.fromOffset(14, 14))
	slot.button.Active = false
	slot.button.AutoButtonColor = false
	detailIcon = slot
	local name = makeText(detail, "", UDim2.new(1, -112, 0, 30), UDim2.fromOffset(98, 10), 29)
	name.RichText = true
	UiKit.title(name)
	TextFit.shrinkToFit(name, 15) -- nome longo + "+10" encolhe em vez de cortar
	detailName = name
	local stats = makeText(detail, "", UDim2.new(1, -112, 0, 54), UDim2.fromOffset(98, 40), 17) -- até 3 linhas
	stats.TextColor3 = COLORS.dim
	stats.TextWrapped = true
	stats.TextYAlignment = Enum.TextYAlignment.Top
	detailStats = stats
	local action = UiKit.button(detail, "Action", "", Vector2.new(150, 36), UDim2.new(1, -164, 1, -48))
	action.button.Visible = false
	action.button.Activated:Connect(onDetailAction)
	detailButton = action
	local message = makeText(detail, "", UDim2.new(1, -190, 0, 40), UDim2.new(0, 16, 1, -50), 16)
	message.TextWrapped = true
	messageLabel = message
end

local function buildAllocWindow(root: Frame)
	local view = UiKit.window(root, "AllocWindow", ALLOC_SIZE, "Distribuir pontos", "Critico")
	view.frame.ZIndex = 5
	allocWindow = view
	view.close.Activated:Connect(function()
		UiKit.showWindow(view, false)
	end)

	local classDef = ClassState.current()
	for index, info in AttributeInfo do
		local row =
			UiKit.card(view.body, UDim2.new(1, 0, 0, ROW_HEIGHT - 4), UDim2.fromOffset(0, (index - 1) * ROW_HEIGHT))
		row.Name = `Row_{info.key}`
		local isScaling = Formulas.isScaling(classDef, info.key)
		local name = makeText(row, info.long, UDim2.fromOffset(190, 24), UDim2.fromOffset(16, 4), 21)
		if isScaling then
			name.TextColor3 = COLORS.gold
			UiKit.icon(row, "Critico", 18, UDim2.fromOffset(150, 8))
		end
		local previewLabel = makeText(row, "", UDim2.fromOffset(250, 18), UDim2.fromOffset(16, 27), 16)
		previewLabel.TextColor3 = COLORS.dim
		local value = makeText(row, "0", UDim2.fromOffset(100, 48), UDim2.new(1, -192, 0, 2), 23)
		value.TextXAlignment = Enum.TextXAlignment.Right
		value.RichText = true
		local plus = UiKit.button(row, "Plus", "+1", Vector2.new(70, 34), UDim2.new(1, -82, 0, 9))
		local key = info.key
		plus.button.Activated:Connect(function()
			if unspent() > 0 then
				Remotes.get("AllocateAttribute"):FireServer(key)
			end
		end)
		rows[key] = { value = value, preview = previewLabel, plus = plus }
	end

	local footerY = #AttributeInfo * ROW_HEIGHT + 6
	local recommended =
		UiKit.button(view.body, "Recommended", "Recomendado", Vector2.new(260, 40), UDim2.new(0.5, -130, 0, footerY))
	recommended.button.Activated:Connect(function()
		if unspent() > 0 then
			Remotes.get("AllocateRecommended"):FireServer()
		end
	end)
	recommendedButton = recommended
	local hint = makeText(
		view.body,
		"Estrela = forte na sua classe (+50%)  ·  verde = equipamento",
		UDim2.new(1, 0, 0, 18),
		UDim2.fromOffset(0, footerY + 46),
		16
	)
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.TextColor3 = COLORS.dim
end

-- Confirmação de destruir (aparece ao soltar um item da mochila fora da janela). Fica por cima da janela.
local function buildConfirm(frame: Frame)
	local box = UiKit.plate(frame, UDim2.fromOffset(420, 190), UDim2.fromScale(0.5, 0.5))
	box.Name = "ConfirmDestroy"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Active = true -- não deixa o clique passar para a janela de trás
	box.ZIndex = 10
	box.Visible = false
	confirmFrame = box

	local title = makeText(box, "Destruir?", UDim2.new(1, -40, 0, 34), UDim2.fromOffset(20, 10), 32)
	title.TextColor3 = COLORS.danger
	UiKit.title(title)
	local text = makeText(box, "", UDim2.new(1, -40, 0, 76), UDim2.fromOffset(20, 48), 18)
	text.Name = "Text"
	text.TextWrapped = true
	text.TextYAlignment = Enum.TextYAlignment.Top
	confirmText = text

	local destroy = UiKit.button(box, "DestroyButton", "Destruir", Vector2.new(180, 40), UDim2.new(0, 20, 1, -56))
	UiKit.styleButton(destroy, "danger")
	destroy.button.Activated:Connect(function()
		local item = pendingDestroy
		closeConfirm()
		if item then
			item.destroy()
		end
	end)
	local cancel = UiKit.button(box, "CancelButton", "Cancelar", Vector2.new(180, 40), UDim2.new(1, -200, 1, -56))
	cancel.button.Activated:Connect(closeConfirm)
end

local function setOpen(open: boolean)
	local view = window
	if view then
		UiKit.showWindow(view, open)
	end
	ChatBlocker.setHidden("Character", open)
	stopDrag()
	closeConfirm()
	if open then
		showMessage("", true)
		rebuildChest()
		refreshPreview()
	elseif allocWindow then
		UiKit.showWindow(allocWindow, false)
	end
	refresh()
end

local function toggle()
	setOpen(not (window ~= nil and window.frame.Visible))
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CharacterGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	-- Sibling: cada elemento fica por cima de quem o contém (com Global, o fundo da janela "Distribuir pontos",
	-- de ZIndex maior, escondia os próprios botões dela).
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	screenGui = gui

	-- Botão "Personagem" no menu lateral do HUD. Dourado com pontos livres.
	menuEntry = SideMenu.add("CharacterButton", 1, "Personagem", "Personagem", toggle)

	local root = UiKit.canvas(gui)
	local view = UiKit.window(root, "Window", WINDOW_SIZE, "Personagem", "Personagem")
	view.close.Activated:Connect(function()
		setOpen(false)
	end)
	window = view

	buildCharacterSide(view.body)
	buildInventorySide(view.body)
	buildConfirm(view.frame)
	buildAllocWindow(root)

	local distribute = distributeButton
	if distribute then
		distribute.button.Activated:Connect(function()
			local alloc = allocWindow
			if alloc then
				UiKit.showWindow(alloc, not alloc.frame.Visible)
				refresh()
			end
		end)
	end
end

local function onToggleAction(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		toggle()
	end
	return Enum.ContextActionResult.Sink
end

local function onGearDataChanged()
	local before = snapshot.equipped
	snapshot = GearSnapshot.decode(localPlayer:GetAttribute(Keys.PlayerAttr.GearData))
	-- A peça escolhida na mochila foi equipada: passa a mostrar o slot dela.
	if selectedId ~= nil then
		local entry = GearSnapshot.find(snapshot, selectedId)
		if not entry then
			selectedId = nil
		elseif entry.inUse then
			local slot: Types.EquipSlot = Gear.byId[entry.defId].slot
			selectedSlot = slot
			selectedId = nil
		end
	end
	-- A pilha escolhida acabou (gema incrustada, fundida...).
	if selectedStack ~= nil and stackDetail(selectedStack) == nil then
		selectedStack = nil
	end
	if window and window.frame.Visible then
		rebuildChest()
	end
	refresh()
	if window and window.frame.Visible then
		for _, slot: Types.EquipSlot in Gear.slots do
			local view = slotViews[slot]
			if view and snapshot.equipped[slot] ~= nil and before[slot] ~= snapshot.equipped[slot] then
				UiKit.flashItem(view) -- acabou de equipar
			end
		end
	end
end

local elapsed = 0
local function onHeartbeat(dt: number)
	if not window or not window.frame.Visible then
		return
	end
	if magicCircle then
		magicCircle.Rotation = (magicCircle.Rotation + dt * CIRCLE_SPEED) % 360
	end
	elapsed += dt
	if elapsed >= VITALS_STEP then
		elapsed = 0
		refreshVitals()
	end
end

local function onGearResult(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	local message = data.message
	if typeof(message) == "string" then
		showMessage(message, data.ok == true)
	end
end

function CharacterController.init()
	build()
end

function CharacterController.start()
	-- Sem botão de toque do ContextActionService: no celular, o botão "Personagem" da tela abre a janela.
	ContextActionService:BindAction(ACTION_NAME, onToggleAction, false, Enum.KeyCode.C, Enum.KeyCode.ButtonX)
	-- Arrastar da mochila (destruir): o ponteiro é seguido pela tela toda, não só pela célula.
	UserInputService.InputChanged:Connect(onPointerMoved)
	UserInputService.InputEnded:Connect(onPointerReleased)
	localPlayer.AttributeChanged:Connect(function(name: string)
		if
			name == Keys.PlayerAttr.UnspentPoints
			or name == Keys.PlayerAttr.WeaponPower
			or name == Keys.PlayerAttr.Level
			or name == Keys.PlayerAttr.ClassId
			or name == Keys.PlayerAttr.XP
			or name == Keys.PlayerAttr.Gold
			or name == Keys.InRunAttr
			or string.sub(name, 1, 5) == "Stat_"
			or Keys.isGearStatAttr(name)
			or Keys.isGearOutOfBodyAttr(name)
		then
			refresh()
		end
	end)
	localPlayer:GetAttributeChangedSignal(Keys.PlayerAttr.GearData):Connect(onGearDataChanged)
	localPlayer.CharacterAdded:Connect(function()
		if window and window.frame.Visible then
			task.wait(0.5) -- acessórios e roupas do avatar chegam logo depois
			refreshPreview()
		end
	end)
	Remotes.get("GearResult").OnClientEvent:Connect(onGearResult)
	RunService.Heartbeat:Connect(onHeartbeat)
	onGearDataChanged()
end

return CharacterController
