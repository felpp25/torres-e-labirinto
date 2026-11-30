--!strict
-- Estilo dos nomes dos lugares e estruturas do mundo (Mercado das Raízes, Avenida das Colunas, portais das torres...).
-- Pedido do designer (28/11): menores e só de perto, como os nomes dos NPCs (até 60 studs), numa fonte "medonha,
-- abissal, sombria e vazia". Escolhida a Grenze Gotisch (gótica e ainda legível); comparadas na mesma placa: Creepster
-- (terror de desenho animado), Fantasy e Special Elite (pouco sombrias). Trocar a fonte = mudar FONT aqui.
-- Usado pelo LobbyService (placas dos portais, servidor) e pelo PlaceLabelController (rótulos do place, cliente).

local PlaceLabel = {}

PlaceLabel.FONT = Enum.Font.GrenzeGotisch
-- Negrito da mesma letra: títulos, itens, missões, chefes e NPCs (designer, 30/11; UiTheme.fontTitle e NpcService)
PlaceLabel.TITLE_FACE = Font.new(Font.fromEnum(PlaceLabel.FONT).Family, Enum.FontWeight.Bold)
PlaceLabel.MAX_DISTANCE = 60 -- o mesmo dos nomes dos NPCs (NpcService)
PlaceLabel.SIZE = UDim2.fromOffset(170, 30)
PlaceLabel.COLOR = Color3.fromRGB(205, 180, 255) -- lavanda (o roxo do lobby, claro o bastante para ler no escuro)
PlaceLabel.STROKE = Color3.fromRGB(16, 8, 26)

-- Aplica o estilo a um rótulo. `color` nil = a cor padrão (as placas dos portais mantêm a cor delas).
function PlaceLabel.apply(gui: BillboardGui, label: TextLabel, color: Color3?)
	gui.Size = PlaceLabel.SIZE
	gui.MaxDistance = PlaceLabel.MAX_DISTANCE
	gui.AlwaysOnTop = false
	label.Size = UDim2.fromScale(1, 1)
	label.Font = PlaceLabel.FONT
	label.TextScaled = true
	label.TextColor3 = color or PlaceLabel.COLOR
	label.TextStrokeColor3 = PlaceLabel.STROKE
	label.TextStrokeTransparency = 0.25
end

return table.freeze(PlaceLabel)
