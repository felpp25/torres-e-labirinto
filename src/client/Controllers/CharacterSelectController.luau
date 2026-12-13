--!strict
-- Tela de personagem (GDD > Tela de personagem). Só mostra e pede: o CharacterService confere tudo.
-- - 1ª vez (Attribute ChooseClass): tela cheia com os 4 cartões de classe; as que ainda não estão prontas ficam
--   apagadas com "Em breve". Não fecha sem escolher.
-- - Janela "Personagens" (menu lateral): as vagas da conta (classe, nível, arma). Jogar troca o personagem ativo (o
--   corpo renasce no mesmo lugar); Apagar pede o nome da classe digitado; a vaga livre cria um personagem novo com os
--   mesmos cartões da 1ª vez. Só no lobby: dentro da run os botões ficam apagados.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local RosterSnapshot = require(Shared:WaitForChild("RosterSnapshot"))
local GearInfo = require(Shared:WaitForChild("GearInfo"))
local Balance = Shared:WaitForChild("Balance")
local Classes = require(Balance:WaitForChild("Classes"))
local Gear = require(Balance:WaitForChild("Gear"))

local ChatBlocker = require(script.Parent.Parent:WaitForChild("ChatBlocker"))
local SideMenu = require(script.Parent.Parent:WaitForChild("SideMenu"))
local TextFit = require(script.Parent.Parent:WaitForChild("TextFit"))
local UiKit = require(script.Parent.Parent:WaitForChild("UiKit"))
local UiTheme = require(script.Parent.Parent:WaitForChild("UiTheme"))

local localPlayer = Players.LocalPlayer
local COLORS = UiTheme.colors

local CHOOSE_SIZE = Vector2.new(1080, 560)
local WINDOW_SIZE = Vector2.new(780, 600)
local CARD_HEIGHT = 380
local ROW_HEIGHT = 104
local VIEW_HEIGHT = 468 -- as três visões da janela; a mensagem fica logo abaixo
local LOBBY_ONLY = "Troca de personagem só no lobby."

type RowView = {
	frame: Frame,
	icon: ImageLabel,
	name: TextLabel,
	info: TextLabel,
	role: TextLabel,
	tag: Frame,
	play: UiKit.Button,
	delete: UiKit.Button,
	create: UiKit.Button,
}

type View = "List" | "Picker" | "Delete"

local CharacterSelectController = {}

local chooseGui: ScreenGui? = nil
local chooseMessage: TextLabel? = nil
local window: UiKit.Window? = nil
local menuEntry: SideMenu.Entry? = nil
local views: { [View]: Frame } = {}
local rows: { RowView } = {}
local message: TextLabel? = nil
local deleteSlot: number? = nil
local deleteTitle: TextLabel? = nil
local deleteText: TextLabel? = nil
local deletePrompt: TextLabel? = nil
local deleteBox: TextBox? = nil

local function inRun(): boolean
	return localPlayer:GetAttribute(Keys.InRunAttr) == true
end

local function roster(): { RosterSnapshot.Entry | false }
	return RosterSnapshot.decode(localPlayer:GetAttribute(Keys.PlayerAttr.Roster))
end

local function activeSlot(): number
	local value = localPlayer:GetAttribute(Keys.PlayerAttr.ActiveSlot)
	return if typeof(value) == "number" then value else 1
end

local function centered(label: TextLabel): TextLabel
	label.TextXAlignment = Enum.TextXAlignment.Center
	return label
end

local function wrapped(label: TextLabel): TextLabel
	label.TextWrapped = true
	label.TextYAlignment = Enum.TextYAlignment.Top
	return label
end

local function showMessage(text: string, color: Color3)
	for _, label in { message, chooseMessage } do
		if label then
			label.Text = text
			label.TextColor3 = color
		end
	end
end

-- ------------------------------------------------------------------ cartão de classe

-- Cartão de uma classe (tela da 1ª vez e "novo personagem"). Classe sem ClassDef ainda: apagada, com "Em breve".
local function classCard(
	parent: Instance,
	card: Classes.ClassCard,
	width: number,
	position: UDim2,
	actionText: string,
	onPick: (classId: string) -> ()
): Frame
	local available = Classes.byId[card.id] ~= nil
	local frame = UiKit.card(
		parent,
		UDim2.fromOffset(width, CARD_HEIGHT),
		position,
		if available then COLORS.card else COLORS.resonanceNone
	)
	frame.Name = card.id
	local icon = UiKit.icon(frame, if available then "Arma" else "ArmaVazio", 72, UDim2.new(0.5, -36, 0, 14))
	if not available then
		icon.ImageColor3 = COLORS.silhouette
	end
	local name = centered(UiKit.text(frame, card.displayName, UDim2.new(1, -20, 0, 36), UDim2.fromOffset(10, 92), 32))
	name.Name = "ClassName"
	name.TextColor3 = if available then COLORS.metal else COLORS.dim
	UiKit.title(name)
	TextFit.shrinkToFit(name, 14)
	local role =
		wrapped(centered(UiKit.text(frame, card.role, UDim2.new(1, -20, 0, 46), UDim2.fromOffset(10, 130), 19)))
	role.TextColor3 = if available then COLORS.quote else COLORS.dim
	local blurb =
		wrapped(centered(UiKit.text(frame, card.blurb, UDim2.new(1, -24, 0, 92), UDim2.fromOffset(12, 178), 17)))
	blurb.TextColor3 = if available then COLORS.text else COLORS.dim
	local weapon = centered(
		UiKit.text(frame, `Arma inicial: {card.weapon}`, UDim2.new(1, -20, 0, 22), UDim2.new(0, 10, 1, -100), 16)
	)
	weapon.TextColor3 = COLORS.dim
	TextFit.shrinkToFit(weapon, 10) -- "Arma inicial: Espada Média" encostava na borda do cartão estreito
	local button = UiKit.button(
		frame,
		"Pick",
		if available then actionText else "Em breve",
		Vector2.new(width - 40, 44),
		UDim2.new(0, 20, 1, -64)
	)
	UiKit.styleButton(button, if available then "primary" else "disabled")
	button.button.Activated:Connect(function()
		if available then
			onPick(card.id)
		end
	end)
	return frame
end

-- Uma fileira de cartões (todas as classes da tela, na ordem de Balance/Classes) ocupando `width`.
local function cardRow(
	parent: Instance,
	width: number,
	top: number,
	gap: number,
	actionText: string,
	onPick: (string) -> ()
)
	local count = #Classes.roster
	local cardWidth = math.floor((width - gap * (count - 1)) / count)
	for index, card in Classes.roster do
		classCard(parent, card, cardWidth, UDim2.fromOffset((index - 1) * (cardWidth + gap), top), actionText, onPick)
	end
end

-- ------------------------------------------------------------------ tela da 1ª vez

local function setChooser(visible: boolean)
	local gui = chooseGui
	if not gui or gui.Enabled == visible then
		return
	end
	gui.Enabled = visible
	ChatBlocker.setHidden("ChooseClass", visible)
	if visible then
		showMessage("", COLORS.dim)
	end
end

local function buildChooser()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ChooseClassGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20 -- por cima do HUD, das janelas e dos avisos
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	local canvas = UiKit.canvas(gui)
	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.Active = true -- o clique não passa para o jogo
	dim.ZIndex = 0
	dim.Parent = canvas
	local view = UiKit.window(canvas, "Window", CHOOSE_SIZE, "Escolha sua classe", "Personagem")
	view.close.Visible = false -- não fecha sem escolher
	view.frame.Visible = true
	local bodyWidth = CHOOSE_SIZE.X - 60
	local intro = wrapped(
		centered(
			UiKit.text(
				view.body,
				"Cada personagem tem nível, atributos e equipamento próprios; Gold, baú e missões são da conta. "
					.. "Depois você pode criar outros no menu Personagens.",
				UDim2.fromOffset(bodyWidth, 44),
				UDim2.new(),
				18
			)
		)
	)
	intro.TextColor3 = COLORS.dim
	cardRow(view.body, bodyWidth, 52, 20, "Escolher", function(classId: string)
		Remotes.get("ChooseClass"):FireServer(classId)
	end)
	local note = centered(UiKit.text(view.body, "", UDim2.fromOffset(bodyWidth, 26), UDim2.fromOffset(0, 444), 18))
	note.Name = "Message"
	chooseMessage = note
	chooseGui = gui
end

-- ------------------------------------------------------------------ janela Personagens

local function setView(name: View)
	for viewName, frame in views do
		frame.Visible = viewName == name
	end
	if name == "Delete" and deleteBox then
		deleteBox.Text = ""
	end
end

local function refreshList()
	local entries = roster()
	local active = activeSlot()
	local locked = inRun()
	for index, row in rows do
		local raw = entries[index]
		local entry: RosterSnapshot.Entry? = if typeof(raw) == "table" then raw else nil
		local filled = entry ~= nil
		row.create.button.Visible = raw == nil
		row.tag.Visible = filled and index == active
		row.play.button.Visible = filled and index ~= active
		row.delete.button.Visible = filled and index ~= active
		UiKit.styleButton(row.create, if locked then "disabled" else "normal")
		UiKit.styleButton(row.play, if locked then "disabled" else "primary")
		UiKit.styleButton(row.delete, if locked then "disabled" else "danger")
		if entry then
			local card = Classes.cardById[entry.classId]
			local def = if entry.weapon then Gear.byId[entry.weapon] else nil
			row.name.Text = card.displayName
			row.name.TextColor3 = COLORS.metal
			row.info.Text = if def
				then `Nível {entry.level}  ·  {GearInfo.displayName(def, entry.enhance)}`
				else `Nível {entry.level}`
			row.role.Text = card.role
			row.icon.ImageRectOffset = UiTheme.icons.Arma
			row.icon.ImageColor3 = Color3.new(1, 1, 1)
		else
			row.name.Text = if raw == false then "Personagem" else "Vaga livre"
			row.name.TextColor3 = COLORS.dim
			row.info.Text = if raw == false then "Não deu para ler este personagem." else ""
			row.role.Text = ""
			row.icon.ImageRectOffset = UiTheme.icons.ArmaVazio
			row.icon.ImageColor3 = COLORS.silhouette
		end
	end
	if locked then
		showMessage(LOBBY_ONLY, COLORS.dim)
	elseif message and message.Text == LOBBY_ONLY then
		showMessage("", COLORS.dim)
	end
end

local function setWindow(open: boolean)
	local view = window
	if not view then
		return
	end
	if open then
		setView("List")
		showMessage("", COLORS.dim)
		refreshList()
	end
	UiKit.showWindow(view, open)
	ChatBlocker.setHidden("Characters", open)
	if menuEntry then
		menuEntry.setActive(open)
	end
end

local function toggleWindow()
	local view = window
	if view and not (chooseGui and chooseGui.Enabled) then
		setWindow(not view.frame.Visible)
	end
end

local function openDelete(slot: number)
	local raw = roster()[slot]
	local entry: RosterSnapshot.Entry? = if typeof(raw) == "table" then raw else nil
	if not entry or inRun() then
		return
	end
	local card = Classes.cardById[entry.classId]
	deleteSlot = slot
	if deleteTitle then
		deleteTitle.Text = `Apagar o {card.displayName}?`
	end
	if deleteText then
		deleteText.Text = `Nível {entry.level}. O nível some para sempre; as peças dele voltam para o baú. `
			.. "Gold, baú e missões da conta não mudam."
	end
	if deletePrompt then
		deletePrompt.Text = `Digite {string.upper(card.displayName)} para confirmar:`
	end
	showMessage("", COLORS.dim)
	setView("Delete")
end

local function buildRow(parent: Frame, index: number): RowView
	local frame = UiKit.card(parent, UDim2.new(1, 0, 0, ROW_HEIGHT - 10), UDim2.fromOffset(0, (index - 1) * ROW_HEIGHT))
	frame.Name = `Slot{index}`
	local icon = UiKit.icon(frame, "ArmaVazio", 72, UDim2.fromOffset(12, 11))
	local name = UiKit.text(frame, "", UDim2.fromOffset(300, 36), UDim2.fromOffset(96, 6), 30)
	name.Name = "ClassName"
	UiKit.title(name)
	local info = UiKit.text(frame, "", UDim2.fromOffset(360, 24), UDim2.fromOffset(96, 42), 18)
	info.Name = "Info"
	TextFit.shrinkToFit(info, 12)
	local role = UiKit.text(frame, "", UDim2.fromOffset(360, 22), UDim2.fromOffset(96, 66), 15)
	role.TextColor3 = COLORS.dim

	local tag = UiKit.card(frame, UDim2.fromOffset(150, 42), UDim2.new(1, -166, 0, 26), COLORS.mint)
	tag.Name = "InUse"
	local tagLabel = centered(UiKit.text(tag, "Em uso", UDim2.fromScale(1, 0.9), UDim2.new(), 22))
	tagLabel.TextColor3 = COLORS.light
	UiKit.title(tagLabel)

	local play = UiKit.button(frame, "Play", "Jogar", Vector2.new(130, 42), UDim2.new(1, -270, 0, 26))
	local delete = UiKit.button(frame, "Delete", "Apagar", Vector2.new(120, 42), UDim2.new(1, -132, 0, 26))
	local create = UiKit.button(frame, "Create", "Novo personagem", Vector2.new(250, 42), UDim2.new(1, -266, 0, 26))
	play.button.Activated:Connect(function()
		if not inRun() then
			Remotes.get("SelectCharacter"):FireServer(index)
		end
	end)
	delete.button.Activated:Connect(function()
		openDelete(index)
	end)
	create.button.Activated:Connect(function()
		if not inRun() then
			showMessage("", COLORS.dim)
			setView("Picker")
		end
	end)
	return {
		frame = frame,
		icon = icon,
		name = name,
		info = info,
		role = role,
		tag = tag,
		play = play,
		delete = delete,
		create = create,
	}
end

local function viewFrame(parent: Frame, name: View): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, VIEW_HEIGHT)
	frame.Visible = false
	frame.Parent = parent
	views[name] = frame
	return frame
end

local function buildWindow()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CharactersWindowGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	local view = UiKit.window(UiKit.canvas(gui), "Window", WINDOW_SIZE, "Personagens", "Personagem")
	view.close.Activated:Connect(function()
		setWindow(false)
	end)
	local bodyWidth = WINDOW_SIZE.X - 60

	-- lista das vagas
	local list = viewFrame(view.body, "List")
	for index = 1, Classes.maxCharacters do
		rows[index] = buildRow(list, index)
	end
	local hint = UiKit.text(
		list,
		"Gold, baú, poções e missões são da conta: valem para todos os personagens.",
		UDim2.fromOffset(bodyWidth, 22),
		UDim2.fromOffset(0, Classes.maxCharacters * ROW_HEIGHT + 4),
		16
	)
	hint.TextColor3 = COLORS.dim

	-- novo personagem: os cartões das classes
	local picker = viewFrame(view.body, "Picker")
	local pickerTitle =
		centered(UiKit.text(picker, "Classe do novo personagem", UDim2.fromOffset(bodyWidth, 30), UDim2.new(), 22))
	pickerTitle.TextColor3 = COLORS.text
	cardRow(picker, bodyWidth, 34, 14, "Criar", function(classId: string)
		Remotes.get("CreateCharacter"):FireServer(classId)
	end)
	local back = UiKit.button(picker, "Back", "Voltar", Vector2.new(170, 42), UDim2.new(0.5, -85, 0, 422))
	back.button.Activated:Connect(function()
		showMessage("", COLORS.dim)
		setView("List")
	end)

	-- apagar: confirmação com o nome da classe digitado
	local remove = viewFrame(view.body, "Delete")
	local panel = UiKit.card(remove, UDim2.fromOffset(600, 330), UDim2.new(0.5, -300, 0, 40))
	panel.Name = "Panel"
	local title = centered(UiKit.text(panel, "", UDim2.new(1, -40, 0, 40), UDim2.fromOffset(20, 16), 32))
	title.TextColor3 = COLORS.danger
	UiKit.title(title)
	deleteTitle = title
	local text = wrapped(centered(UiKit.text(panel, "", UDim2.new(1, -60, 0, 52), UDim2.fromOffset(30, 64), 18)))
	deleteText = text
	local prompt = centered(UiKit.text(panel, "", UDim2.new(1, -40, 0, 24), UDim2.fromOffset(20, 128), 18))
	deletePrompt = prompt
	local recess = UiKit.recess(panel, UDim2.fromOffset(320, 50), UDim2.new(0.5, -160, 0, 160))
	recess.ZIndex = 1
	local box = Instance.new("TextBox")
	box.Name = "Confirm"
	box.BackgroundTransparency = 1
	box.Size = UDim2.new(1, -28, 1, -10)
	box.Position = UDim2.fromOffset(14, 5)
	box.FontFace = UiTheme.font
	box.TextSize = 22
	box.TextColor3 = COLORS.text
	box.PlaceholderColor3 = COLORS.dim
	box.PlaceholderText = "nome da classe"
	box.ClearTextOnFocus = false
	box.Text = ""
	box.ZIndex = 2
	box.Parent = recess
	deleteBox = box
	local confirm = UiKit.button(panel, "Confirm", "Apagar", Vector2.new(170, 46), UDim2.new(0.5, -186, 0, 244))
	UiKit.styleButton(confirm, "danger")
	local cancel = UiKit.button(panel, "Cancel", "Cancelar", Vector2.new(170, 46), UDim2.new(0.5, 16, 0, 244))
	confirm.button.Activated:Connect(function()
		local slot = deleteSlot
		if slot and not inRun() then
			Remotes.get("DeleteCharacter"):FireServer(slot, box.Text)
		end
	end)
	cancel.button.Activated:Connect(function()
		showMessage("", COLORS.dim)
		setView("List")
	end)

	local note = wrapped(
		centered(UiKit.text(view.body, "", UDim2.fromOffset(bodyWidth, 44), UDim2.fromOffset(0, VIEW_HEIGHT + 4), 18))
	)
	note.Name = "Message"
	message = note
	window = view
	menuEntry = SideMenu.add("CharactersButton", 3, "Personagem", "Personagens", toggleWindow)
end

local function onResult(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	local text = data.message
	if typeof(text) ~= "string" then
		return
	end
	if data.ok == true then
		setView("List")
		showMessage(text, COLORS.bonus)
	else
		showMessage(text, COLORS.danger)
	end
end

local function onAttribute(name: string)
	if name == Keys.PlayerAttr.ChooseClass then
		local choose = localPlayer:GetAttribute(Keys.PlayerAttr.ChooseClass) == true
		if choose then
			setWindow(false)
		end
		setChooser(choose)
	elseif name == Keys.PlayerAttr.Roster or name == Keys.PlayerAttr.ActiveSlot or name == Keys.InRunAttr then
		if window and window.frame.Visible then
			refreshList()
		end
	end
end

function CharacterSelectController.init()
	buildChooser()
	buildWindow()
	localPlayer.AttributeChanged:Connect(onAttribute)
end

function CharacterSelectController.start()
	Remotes.get("CharacterResult").OnClientEvent:Connect(onResult)
	onAttribute(Keys.PlayerAttr.ChooseClass)
end

return CharacterSelectController
