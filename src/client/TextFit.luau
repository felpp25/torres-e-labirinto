--!strict
-- Texto de uma linha que ENCOLHE para caber, em vez de cortar com "...". Feito para os nomes das peças, que são
-- "peça base + marca da torre" (GDD > Mundo e temas) e passam da caixa com o "+N" (medido: "Pulseira do Combatente de
-- Cristal +10" tem 245 px a 14 e a caixa do painel Personagem, 230; cabe a 13). O tamanho atual vira o máximo:
-- texto curto não muda. Abaixo do mínimo o Roblox corta o texto (TextFits = false).

local TextFit = {}

local SMALLEST_CANVAS = 0.4 -- escala da tela virtual no celular mais baixo

function TextFit.shrinkToFit(label: TextLabel, minSize: number)
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = label.TextSize
	-- O limite conta em px de VERDADE, mesmo dentro da tela virtual (UiKit.canvas): no celular a tela virtual encolhe a
	-- ~0,42 e o mínimo cheio não cabia na caixa (medido: os atributos do painel Personagem quebravam em duas linhas).
	constraint.MinTextSize = math.max(1, math.floor(minSize * SMALLEST_CANVAS))
	constraint.Parent = label
	label.TextScaled = true
end

return TextFit
