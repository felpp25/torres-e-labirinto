--!strict
-- Missão no HUD e o "!" dos NPCs (GDD > Missão e história). Só lê Attributes do jogador: o MissionService publica a
-- etapa e o contador de cada missão; o StoryService, os capítulos liberados e ouvidos. O servidor conta tudo.
-- - Janela "Missões" (menu lateral ou tecla J): cada missão com as etapas feitas, a atual e quantas faltam (as próximas
--   não aparecem, para não contar a história antes).
-- - Quadro no canto direito: o nome da missão e o objetivo atual ("Fale com Ariadne, perto dos portais"); numa etapa
--   "lista", uma linha por item que falta ("Derrote mobs na Torre 1 (120/300)"; item que pede conversa: "Fale com
--   Tanu, na loja"). Pisca em dourado quando a etapa muda e quando um item é liberado ou cumprido; some sem missão ou
--   com ela concluída.
-- - "!" dourado em cima de quem tem algo novo: o Observador com capítulo liberado e não ouvido; o NPC da etapa atual;
--   na lista, quem libera um item ainda fechado.
-- O jogo usa Streaming: as peças dos NPCs chegam (e saem) aos poucos. O "!" é criado quando a cabeça chega e de novo
-- se ela sair e voltar (medido: no começo do jogo as cabeças ainda não tinham chegado e o "!" não aparecia).

local ContextActionService: ContextActionService = game:GetService("ContextActionService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService: TextService = game:GetService("TextService")
local TweenService: TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local PlaceLabel = require(Shared:WaitForChild("PlaceLabel"))
local Missions = require(Shared:WaitForChild("Balance"):WaitForChild("Missions"))
local Npcs = require(Shared:WaitForChild("Story"):WaitForChild("Npcs"))

local Towers = require(Shared:WaitForChild("Balance"):WaitForChild("Towers"))

local ChatBlocker = require(script.Parent.Parent:WaitForChild("ChatBlocker"))
local SideMenu = require(script.Parent.Parent:WaitForChild("SideMenu"))
local UiKit = require(script.Parent.Parent:WaitForChild("UiKit"))
local UiTheme = require(script.Parent.Parent:WaitForChild("UiTheme"))

local localPlayer = Players.LocalPlayer

local ACTION_NAME = "ToggleMissions"
local WINDOW_SIZE = Vector2.new(560, 520)
local TRACKER_WIDTH = 310
local TRACKER_TOP = 214 -- abaixo do espaço do minimapa
local TRACKER_TOP_PHONE = 162 -- tela baixa: minimapa menor, e os botões de toque ficam logo abaixo
local PHONE_HEIGHT = 420
local COLORS = UiTheme.colors
local MARKER_NAME = "NewsMarker"
local NPC_WAIT = 30 -- s esperando os NPCs do lobby aparecerem
local BULLET = "• "
local NO_TASKS: { Missions.MissionTask } = {}

type Tracker = { frame: Frame, title: TextLabel, objective: TextLabel, flash: Frame }

local MissionController = {}

local tracker: Tracker? = nil
local window: UiKit.Window? = nil
local list: ScrollingFrame? = nil
local menuEntry: SideMenu.Entry? = nil
local markers: { [string]: BillboardGui } = {}
local shownState: { [string]: string } = {} -- etapa e estado dos itens mostrados (para piscar quando mudam)

local function idList(attribute: string): { number }
	local raw = localPlayer:GetAttribute(attribute)
	local ids: { number } = {}
	if typeof(raw) == "string" then
		for piece in string.gmatch(raw, "%d+") do
			local id = tonumber(piece)
			if id then
				table.insert(ids, id)
			end
		end
	end
	return ids
end

-- Etapa atual de cada missão em andamento (nil = sem missão ou concluída).
local function currentStep(def: Missions.MissionDef): (Missions.MissionStep?, number, number)
	local step = localPlayer:GetAttribute(Keys.missionAttr(def.id, "Step"))
	local count = localPlayer:GetAttribute(Keys.missionAttr(def.id, "Count"))
	local done = localPlayer:GetAttribute(Keys.missionAttr(def.id, "Done"))
	if typeof(step) ~= "number" or done == true then
		return nil, 0, 0
	end
	return def.steps[step], step, if typeof(count) == "number" then count else 0
end

-- Contador de um item da lista atual (nil = ainda pede a conversa).
local function taskCount(def: Missions.MissionDef, item: Missions.MissionTask): number?
	local count = localPlayer:GetAttribute(Keys.missionTaskAttr(def.id, item.id))
	return if typeof(count) == "number" then count else nil
end

local function countText(objective: string, kind: Missions.CountKind | Missions.StepKind, count: number, target: number)
	if kind == "Enhance" then
		return `{objective} (+{count}/+{target})`
	elseif target > 1 then
		return `{objective} ({count}/{target})`
	end
	return objective
end

local function objectiveText(step: Missions.MissionStep, count: number): string
	if step.kind == "Talk" or step.kind == "Chapter" then
		local npc = if step.npc then Npcs.byId[step.npc] else nil
		return if npc then `{step.objective}, {npc.place}` else step.objective
	elseif step.kind == "List" then
		return step.objective
	end
	return countText(step.objective, step.kind, count, step.target)
end

-- Texto de um item da lista: fechado = falar com quem libera; aberto = objetivo e contador.
local function taskText(item: Missions.MissionTask, count: number?): string
	if count == nil then
		local npc = if item.unlockNpc then Npcs.byId[item.unlockNpc] else nil
		return if npc then `Fale com {npc.displayName}, {npc.place}` else item.objective
	end
	return countText(item.objective, item.kind, count, item.target)
end

-- Estado da lista para piscar o quadro: muda quando um item é liberado ou cumprido (não a cada mob).
local function listState(def: Missions.MissionDef, step: Missions.MissionStep): string
	local parts: { string } = {}
	for _, item in step.tasks or NO_TASKS do
		local count = taskCount(def, item)
		table.insert(parts, if count == nil then "f" elseif count >= item.target then "c" else "a")
	end
	return table.concat(parts)
end

local function npcsWithNews(): { [string]: boolean }
	local news: { [string]: boolean } = {}
	local seen = idList(Keys.ChaptersSeenAttr)
	for _, id in idList(Keys.ChaptersUnlockedAttr) do
		if not table.find(seen, id) then
			news.Observer = true
		end
	end
	for _, def in Missions.list do
		local step = currentStep(def)
		if step and (step.kind == "Talk" or step.kind == "Chapter") and step.npc then
			news[step.npc] = true
		elseif step and step.kind == "List" then
			for _, item in step.tasks or NO_TASKS do
				if item.unlockNpc and taskCount(def, item) == nil then
					news[item.unlockNpc] = true
				end
			end
		end
	end
	return news
end

local function flash(view: Tracker)
	view.flash.BackgroundTransparency = 0.4
	local info = TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(view.flash, info, { BackgroundTransparency = 1 }):Play()
end

-- ------------------------------------------------------------------ janela

local function listText(order: number, text: string, size: number, color: Color3, indent: number): TextLabel
	local holder = list :: ScrollingFrame
	local label = UiKit.text(holder, text, UDim2.new(1, -10, 0, 0), UDim2.new(), size)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.TextColor3 = color
	label.LayoutOrder = order
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, indent)
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = label
	return label
end

local function stepLine(order: number, iconName: string, text: string, color: Color3, indent: number?)
	local left = indent or 34
	local label = listText(order, text, if indent then 18 else 20, color, left)
	local icon = UiKit.icon(label, iconName, 22, UDim2.fromOffset(-32, 1)) -- o UIPadding já empurra o ícone
	icon.ImageColor3 = if color == COLORS.dim then COLORS.dim else Color3.new(1, 1, 1)
end

local function rebuildList()
	local holder = list
	if not holder then
		return
	end
	for _, child in holder:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	local shown = 0
	for _, def in Missions.list do
		local index = localPlayer:GetAttribute(Keys.missionAttr(def.id, "Step"))
		local count = localPlayer:GetAttribute(Keys.missionAttr(def.id, "Count"))
		local done = localPlayer:GetAttribute(Keys.missionAttr(def.id, "Done")) == true
		if typeof(index) ~= "number" and not done then
			continue -- ainda não começou
		end
		shown += 1
		UiKit.title(listText(nextOrder(), def.displayName, 42, COLORS.metal, 0))
		local reward = Towers.byId[def.rewardTower]
		if reward then
			listText(nextOrder(), `Recompensa: acesso à {reward.displayName}`, 18, COLORS.dim, 0)
		end
		local current = if done then #def.steps + 1 else index :: number
		for i, step in def.steps do
			if i < current then
				stepLine(nextOrder(), "Feito", objectiveText(step, step.target), COLORS.dim)
			elseif i == current then
				local progress = if typeof(count) == "number" then count else 0
				stepLine(nextOrder(), "Objetivo", objectiveText(step, progress), COLORS.text)
				-- lista: um item por linha; os cumpridos apagados, como as etapas feitas
				for _, item in step.tasks or NO_TASKS do
					local itemCount = taskCount(def, item)
					if itemCount and itemCount >= item.target then
						stepLine(nextOrder(), "Feito", taskText(item, item.target), COLORS.dim, 66)
					else
						stepLine(nextOrder(), "Objetivo", taskText(item, itemCount), COLORS.text, 66)
					end
				end
			end
		end
		local left = #def.steps - current
		if done then
			stepLine(nextOrder(), "Aviso", "Missão concluída!", COLORS.gold)
		elseif left > 0 then
			local suffix = if left == 1 then "etapa" else "etapas"
			listText(nextOrder(), `Depois desta, mais {left} {suffix}.`, 18, COLORS.dim, 34)
		end
	end
	if shown == 0 then
		listText(nextOrder(), "Nenhuma missão ainda.", 20, COLORS.dim, 0)
	end
end

local function setWindow(open: boolean)
	local view = window
	if not view then
		return
	end
	if open then
		rebuildList()
	end
	UiKit.showWindow(view, open)
	ChatBlocker.setHidden("Missions", open)
	if menuEntry then
		menuEntry.setActive(open)
	end
end

local function toggleWindow()
	local view = window
	if view then
		setWindow(not view.frame.Visible)
	end
end

local function buildWindow()
	local gui = Instance.new("ScreenGui")
	gui.Name = "MissionsWindowGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	local view = UiKit.window(UiKit.canvas(gui), "Window", WINDOW_SIZE, "Missões", "Missoes")
	view.close.Activated:Connect(function()
		setWindow(false)
	end)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = COLORS.bronze
	scroll.Parent = view.body
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = scroll
	list = scroll
	window = view
	menuEntry = SideMenu.add("MissionsButton", 2, "Missoes", "Missões", toggleWindow)
end

local function refresh()
	local view = tracker
	if view then
		local visible = false
		for _, def in Missions.list do
			local step, index, count = currentStep(def)
			local state = tostring(index)
			if step and not visible then
				visible = true
				view.title.Text = def.displayName
				if step.kind == "List" then
					-- uma linha por item que falta
					local lines: { string } = {}
					for _, item in step.tasks or NO_TASKS do
						local itemCount = taskCount(def, item)
						if itemCount == nil or itemCount < item.target then
							table.insert(lines, BULLET .. taskText(item, itemCount))
						end
					end
					view.objective.Text = if #lines > 0 then table.concat(lines, "\n") else step.objective
					state ..= ":" .. listState(def, step)
				else
					view.objective.Text = objectiveText(step, count)
				end
				-- o quadro cresce com o texto do objetivo
				local needed = TextService:GetTextSize(
					view.objective.Text,
					view.objective.TextSize,
					UiTheme.fontEnum,
					Vector2.new(TRACKER_WIDTH - 70, 1000)
				)
				local height = math.max(needed.Y, 19)
				view.objective.Size = UDim2.new(1, -56, 0, height + 4)
				view.frame.Size = UDim2.fromOffset(TRACKER_WIDTH, 46 + height)
				if shownState[def.id] ~= nil and shownState[def.id] ~= state then
					flash(view)
				end
			end
			shownState[def.id] = state
		end
		view.frame.Visible = visible
	end
	if window and window.frame.Visible then
		rebuildList()
	end
	local news = npcsWithNews()
	for npcId, marker in markers do
		marker.Enabled = news[npcId] == true
	end
end

local function addMarker(model: Instance)
	local npcId = model:GetAttribute("NpcId")
	local head = model:FindFirstChild("Head")
	local existing = if typeof(npcId) == "string" then markers[npcId] else nil
	if typeof(npcId) ~= "string" or not head or not head:IsA("BasePart") or (existing and existing.Parent) then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = MARKER_NAME
	gui.Size = UDim2.fromOffset(40, 56)
	gui.StudsOffset = Vector3.new(0, 4.4, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 140
	gui.Enabled = false
	gui.Parent = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "!"
	label.TextColor3 = COLORS.gold
	label.TextScaled = true
	label.Font = PlaceLabel.FONT
	PlaceLabel.outline(label, 3)
	label.Parent = gui
	markers[npcId] = gui
end

local function buildTracker(): Tracker
	local gui = Instance.new("ScreenGui")
	gui.Name = "MissionGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1 -- acima do HUD, abaixo das janelas
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	local frame = UiKit.plate(UiKit.canvas(gui), UDim2.fromOffset(TRACKER_WIDTH, 65), UDim2.new(1, -12, 0, TRACKER_TOP))
	frame.Name = "Tracker"
	local function place()
		local top = if gui.AbsoluteSize.Y < PHONE_HEIGHT then TRACKER_TOP_PHONE else TRACKER_TOP
		frame.Position = UDim2.new(1, -12, 0, top)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
	frame.AnchorPoint = Vector2.new(1, 0)
	frame.Visible = false
	local glow = Instance.new("Frame")
	glow.Name = "Flash"
	glow.BackgroundColor3 = COLORS.gold
	glow.BackgroundTransparency = 1
	glow.BorderSizePixel = 0
	glow.Position = UDim2.fromOffset(6, 6)
	glow.Size = UDim2.new(1, -12, 1, -12)
	glow.Parent = frame
	UiKit.icon(frame, "Aviso", 24, UDim2.fromOffset(12, 10))
	local title = UiKit.text(frame, "", UDim2.new(1, -56, 0, 34), UDim2.fromOffset(42, 3), 31)
	title.Name = "Title"
	title.TextColor3 = COLORS.metal
	UiKit.title(title)
	UiKit.icon(frame, "Objetivo", 20, UDim2.fromOffset(14, 38))
	local objective = UiKit.text(frame, "", UDim2.new(1, -56, 0, 38), UDim2.fromOffset(42, 37), 17)
	objective.Name = "Objective"
	objective.TextWrapped = true
	objective.TextYAlignment = Enum.TextYAlignment.Top
	return { frame = frame, title = title, objective = objective, flash = glow }
end

function MissionController.init()
	tracker = buildTracker()
	buildWindow()
	localPlayer.AttributeChanged:Connect(function(name: string)
		if
			string.sub(name, 1, 8) == "Mission_"
			or name == Keys.ChaptersUnlockedAttr
			or name == Keys.ChaptersSeenAttr
		then
			refresh()
		end
	end)
end

function MissionController.start()
	ContextActionService:BindAction(ACTION_NAME, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			toggleWindow()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.J)
	refresh()
	local lobby = workspace:WaitForChild("Lobby", NPC_WAIT)
	local folder = lobby and lobby:WaitForChild("Npcs", NPC_WAIT)
	if not folder then
		return
	end
	for _, model in folder:GetChildren() do
		addMarker(model)
	end
	folder.DescendantAdded:Connect(function(descendant: Instance)
		local model = descendant.Parent
		if descendant.Name == "Head" and model then
			addMarker(model)
			refresh()
		end
	end)
	refresh()
end

return MissionController
