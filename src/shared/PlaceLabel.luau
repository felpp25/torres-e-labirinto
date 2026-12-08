--!strict
-- Estilo do texto NO MUNDO: nomes dos lugares e estruturas (Mercado das Raízes, Avenida das Colunas, portais das
-- torres...), nomes dos NPCs, o "!" da missão, números de dano e avisos que flutuam. Compartilhado porque o servidor
-- também cria letreiros (placas dos portais, nomes dos NPCs, Coração, placas do puzzle).
-- Nomes de lugar: menores e só de perto, como os nomes dos NPCs (até 60 studs; pedido do designer de 28/11).
-- Letra (ART BIBLE de 07/12, interface "Cartoon Fantasy RPG"; substitui a gótica Grenze Gotisch): a mesma da interface,
-- Luckiest Guy nos títulos e Fredoka One no texto comum, com o contorno escuro grosso do kit (UIStroke).
-- Usado pelo LobbyService, NpcService, PuzzleService e RunSessionService (servidor) e pelo PlaceLabelController,
-- CombatFeedbackController, MissionController e InscriptionController (cliente).

local PlaceLabel = {}

PlaceLabel.FONT = Enum.Font.LuckiestGuy
PlaceLabel.BODY_FONT = Enum.Font.FredokaOne
PlaceLabel.TITLE_FACE = Font.fromEnum(PlaceLabel.FONT)
PlaceLabel.MAX_DISTANCE = 60 -- o mesmo dos nomes dos NPCs (NpcService)
PlaceLabel.SIZE = UDim2.fromOffset(170, 30)
PlaceLabel.COLOR = Color3.fromRGB(214, 196, 255) -- lavanda (o roxo do lobby, claro o bastante para ler no escuro)
PlaceLabel.OUTLINE = Color3.fromRGB(46, 38, 44) -- o contorno de tudo na interface (UiTheme.colors.outline)

-- Contorno grosso e arredondado do kit (o TextStroke do Roblox tem só 1 px). Devolve o UIStroke para quem anima a
-- transparência junto com o texto.
function PlaceLabel.outline(label: TextLabel, thickness: number): UIStroke
	label.TextStrokeTransparency = 1
	local stroke = label:FindFirstChild("Outline")
	if stroke and stroke:IsA("UIStroke") then
		stroke.Thickness = thickness
		return stroke
	end
	local new = Instance.new("UIStroke")
	new.Name = "Outline"
	new.Color = PlaceLabel.OUTLINE
	new.Thickness = thickness
	new.LineJoinMode = Enum.LineJoinMode.Round
	new.Parent = label
	return new
end

-- Aplica o estilo a um rótulo de lugar. `color` nil = a cor padrão (as placas dos portais mantêm a cor delas).
function PlaceLabel.apply(gui: BillboardGui, label: TextLabel, color: Color3?)
	gui.Size = PlaceLabel.SIZE
	gui.MaxDistance = PlaceLabel.MAX_DISTANCE
	gui.AlwaysOnTop = false
	label.Size = UDim2.fromScale(1, 1)
	label.Font = PlaceLabel.FONT
	label.TextScaled = true
	label.TextColor3 = color or PlaceLabel.COLOR
	PlaceLabel.outline(label, 2)
end

return table.freeze(PlaceLabel)
