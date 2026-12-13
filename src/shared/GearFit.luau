--!strict
-- Encaixe universal das peças no corpo (GDD > Equipamentos > "Encaixe universal"; padrão de produção em
-- docs/Equipamentos — padrão de produção.md). A PEÇA SE ADAPTA AO AVATAR: o jogo não muda o corpo do jogador.
--
-- Cada forma de Balance/Gear (`model`) põe uma ou mais PEÇAS no corpo; cada peça é de uma CATEGORIA, que diz:
--   - em que peça do corpo R15 ela prende e o nome do Attachment de encaixe (RPG_*: criado pelo jogo na peça do
--     corpo; os Attachments do rig nunca são mexidos);
--   - onde fica o ponto de encaixe (`anchor`) e qual medida do corpo dá a escala (`measure`), lidos pelo
--     server/Equipment/AvatarCompatibility;
--   - os limites da escala (razão = medida do corpo ÷ medida de referência gravada na peça, Attribute `Medida`).
-- Os eixos do ponto de encaixe são SEMPRE os do personagem em repouso (X = direita, Y = cima, Z = trás), nas duas
-- mãos: a peça de cada lado é modelada já vestida, como se vê no personagem parado.
--
-- Nomes reservados para a Fase 5 (ainda sem forma; GDD > "Encaixe universal"): RPG_Head_Helmet (Capacete),
-- RPG_UpperTorso_Armor + RPG_LeftShoulder_Armor / RPG_RightShoulder_Armor (Armadura), RPG_UpperTorso_Cape (capa: sem
-- slot).

local GearFit = {}

export type Side = "E" | "D"

-- Onde fica o ponto de encaixe, no espaço da peça do corpo:
--   Junta              = o ponto da junta dessa peça com a de cima (mão: o pulso; pé: o tornozelo)
--   FaceDeFora         = o meio da face da caixa da peça virada para fora do corpo (direita: +X; esquerda: -X)
--   EixoDaJuntaDeBaixo = o eixo vertical da caixa da peça (o meio dela em X e Z), na altura da junta com a peça de
--                        baixo (`below`; canela: na altura do tornozelo)
export type Anchor = "Junta" | "FaceDeFora" | "EixoDaJuntaDeBaixo"

-- Medida do corpo que dá a escala da peça:
--   GrossuraDoPai      = grossura da peça de cima (média da largura em X e em Z; mão: o antebraço)
--   ProfundidadeDaPeca = largura da própria peça de frente para trás (Z)
-- Medidas POR EIXO (a peça é esticada em cada eixo pela sua razão; Medida = Vector3):
--   Pe     = X: largura da peça de cima (a bota acompanha a canela), Y: altura da junta acima do fundo da caixa (do
--            tornozelo até a sola: a sola fica no chão em qualquer corpo), Z: comprimento da peça
--   Canela = X: largura da peça, Y: grossura dela (a altura do cano acompanha a perna sem esticar os enfeites),
--            Z: profundidade (perna funda ou achatada: o cano a cobre dos dois jeitos). Vale também para o braçal
--            (antebraço).
export type Measure = "GrossuraDoPai" | "ProfundidadeDaPeca" | "Pe" | "Canela"

-- Razão medida ÷ referência: dentro de [min, max] a peça acompanha o corpo; entre os limites e [hardMin, hardMax] ela
-- fica presa no limite ("ajustado"); fora disso não aparece ("incompatível": o bônus continua valendo).
export type Limits = { min: number, max: number, hardMin: number, hardMax: number }

export type Category = {
	bodyPart: { E: string, D: string },
	attachment: { E: string, D: string },
	anchor: Anchor,
	measure: Measure,
	limits: Limits, -- na medida por eixo, valem para cada eixo
	hideBodyPart: boolean, -- true = a peça É essa parte do corpo (a do avatar some enquanto ela está no corpo)
	below: { E: string, D: string }?, -- a peça do corpo de baixo (âncora EixoDaJuntaDeBaixo)
	-- acessórios do avatar que somem junto com a peça do corpo escondida, além dos presos nela (sapato em camadas:
	-- veste o corpo inteiro e não é preso no pé)
	hideAccessoryType: { E: Enum.AccessoryType, D: Enum.AccessoryType }?,
}

export type PieceRef = { category: string, side: Side }

-- Attributes da peça no cache (ServerStorage.EquipamentosModelos/<Forma>_<Marca>/<Categoria>_<Lado>)
GearFit.ATTR_CATEGORY = "Categoria"
GearFit.ATTR_SIDE = "Lado"
GearFit.ATTR_MEASURE = "Medida" -- a medida do corpo de referência em que a peça está na escala 1
GearFit.HANDLE = "Handle" -- peça raiz (PrimaryPart, invisível): leva o Attachment RPG_*; as malhas presas nela
GearFit.CACHE_FOLDER = "EquipamentosModelos"
GearFit.MAX_EXTENT = 10 -- studs: peça maior que isso no cache é erro de escala na montagem
GearFit.MIN_EXTENT = 0.05

-- Peças da mão (luva e soco), calibradas na bancada de 12 corpos (12/12, aprovado pelo designer). Os corpos finos do
-- catálogo medem de 0,36 a 0,57 da referência: com o mínimo antigo (0,6) a peça ficava grande demais neles (e um ficava
-- sem luva); com 0,35 ela acompanha o braço e a mão. Os maiores medidos: 1,17 (luva) e 1,29 (soco), no Bloco. Abaixo de
-- 0,25 a peça não aparece: o Chibi (soco: 0,22) tem a caixa da mão com 1,95 de altura e o meio abaixo do chão, e o soco
-- ficaria flutuando onde não há mão.
local HAND_LIMITS: Limits = table.freeze({ min = 0.35, max = 1.6, hardMin = 0.25, hardMax = 2.2 })
-- Botas (bota e cano; medida POR EIXO, cada eixo confere os limites), calibradas na bancada de 12 corpos (12/12, aprovado
-- pelo designer). O máximo sobe para 2,0 porque a altura do pé (tornozelo até a sola) varia muito: o Grande mede 1,83 no
-- pé esquerdo e o Esbelto 1,64; com o máximo 1,6 a bota ficava baixa e a sola flutuava. O menor medido: 0,34 (cano do
-- Pinguim, sobe para 0,35). Abaixo de 0,25 a bota não aparece: o pé do Chibi tem 0,19 de altura e 0,10 de comprimento.
local FOOT_LIMITS: Limits = table.freeze({ min = 0.35, max = 2.0, hardMin = 0.25, hardMax = 2.2 })
-- Arma empunhada (espada, orbe, cajado, arco, besta): acompanha o braço só um pouco (uma espada não pode encolher até
-- virar um palito num avatar fino, nem crescer demais num avatar em bloco); fora disso fica presa no limite.
local HELD_LIMITS: Limits = table.freeze({ min = 0.7, max = 1.3, hardMin = 0.2, hardMax = 2.5 })

-- Locais anotados: sem o tipo, o verificador alarga "Junta" / "E" para string.
local CATEGORIES: { [string]: Category } = {
	-- Luva: o punho FECHADO das armas do Lutador (manopla e soco inglês; decisão do designer em 12/12: o punho fica
	-- sempre fechado, como num soco). Substitui a mão (preso no pulso; acompanha a grossura do antebraço).
	Luva = {
		bodyPart = { E = "LeftHand", D = "RightHand" },
		attachment = { E = "RPG_LeftHand_Glove", D = "RPG_RightHand_Glove" },
		anchor = "Junta",
		measure = "GrossuraDoPai",
		limits = HAND_LIMITS,
		hideBodyPart = true,
	},
	-- Braçal da arma: em volta do antebraço (que continua no corpo), do pulso para cima. Fica com o antebraço quando o
	-- pulso dobra (o punho gira com a mão).
	Bracal = {
		bodyPart = { E = "LeftLowerArm", D = "RightLowerArm" },
		attachment = { E = "RPG_LeftLowerArm_Bracer", D = "RPG_RightLowerArm_Bracer" },
		anchor = "EixoDaJuntaDeBaixo",
		measure = "Canela",
		limits = HAND_LIMITS,
		hideBodyPart = false,
		below = { E = "LeftHand", D = "RightHand" },
	},
	-- Arma empunhada (Guerreiro, Mago, Arqueiro; 13/12): presa no pulso, a mão do avatar CONTINUA no corpo (segura a
	-- arma). Modelada vestida na mão do avatar de referência: o cabo passa pelo meio da mão fechada, de trás para a
	-- frente, e a lâmina (o orbe acima da mão, os braços do arco) sai para o lado do polegar (-Z da mão em repouso: com o
	-- braço esticado à frente, para cima). As animações das classes (scripts/animacoes-classes.py) contam com isso.
	Empunhada = {
		bodyPart = { E = "LeftHand", D = "RightHand" },
		attachment = { E = "RPG_LeftHand_Grip", D = "RPG_RightHand_Grip" },
		anchor = "Junta",
		measure = "GrossuraDoPai",
		limits = HELD_LIMITS,
		hideBodyPart = false,
	},
	-- Bota: substitui o pé (presa no tornozelo; esticada por eixo para a sola ficar no chão).
	Bota = {
		bodyPart = { E = "LeftFoot", D = "RightFoot" },
		attachment = { E = "RPG_LeftFoot_Boot", D = "RPG_RightFoot_Boot" },
		anchor = "Junta",
		measure = "Pe",
		limits = FOOT_LIMITS,
		hideBodyPart = true,
		hideAccessoryType = { E = Enum.AccessoryType.LeftShoe, D = Enum.AccessoryType.RightShoe },
	},
	-- Cano da bota: em volta da canela (que continua no corpo), do tornozelo para cima.
	Cano = {
		bodyPart = { E = "LeftLowerLeg", D = "RightLowerLeg" },
		attachment = { E = "RPG_LeftLowerLeg_Boot", D = "RPG_RightLowerLeg_Boot" },
		anchor = "EixoDaJuntaDeBaixo",
		measure = "Canela",
		limits = FOOT_LIMITS,
		hideBodyPart = false,
		below = { E = "LeftFoot", D = "RightFoot" },
	},
}
for _, category in CATEGORIES do
	table.freeze(category.bodyPart)
	table.freeze(category.attachment)
	if category.below then
		table.freeze(category.below)
	end
	if category.hideAccessoryType then
		table.freeze(category.hideAccessoryType)
	end
	table.freeze(category)
end
GearFit.categories = table.freeze(CATEGORIES)

-- Forma (Balance/Gear > model) -> peças que ela põe no corpo.
local BOOT_PIECES: { PieceRef } = {
	{ category = "Bota", side = "E" },
	{ category = "Bota", side = "D" },
	{ category = "Cano", side = "E" },
	{ category = "Cano", side = "D" },
}
-- Armas do Lutador: o punho fechado e o braçal em cada mão (Luvas = manopla rúnica, Soco = soco de anéis: escolhidas
-- pelo designer em 12/12; as variações recusadas ficaram no commit 5934f45).
local HAND_PIECES: { PieceRef } = {
	{ category = "Luva", side = "E" },
	{ category = "Luva", side = "D" },
	{ category = "Bracal", side = "E" },
	{ category = "Bracal", side = "D" },
}
-- Armas das outras classes: uma peça na mão da arma (espada, orbe e cajado na direita; arco e besta na esquerda).
local RIGHT_HELD: { PieceRef } = { { category = "Empunhada", side = "D" } }
local LEFT_HELD: { PieceRef } = { { category = "Empunhada", side = "E" } }
local SHAPES: { [string]: { PieceRef } } = {
	Luvas = HAND_PIECES,
	Soco = HAND_PIECES,
	Espada = RIGHT_HELD,
	EspadaLonga = RIGHT_HELD,
	Orbe = RIGHT_HELD,
	Cajado = RIGHT_HELD,
	Arco = LEFT_HELD,
	Besta = LEFT_HELD,
	BotasCombatente = BOOT_PIECES,
	BotasGuardiao = BOOT_PIECES,
}
for _, refs in SHAPES do
	if table.isfrozen(refs) then
		continue -- a mesma lista em várias formas
	end
	for _, ref in refs do
		table.freeze(ref)
	end
	table.freeze(refs)
end
GearFit.shapes = table.freeze(SHAPES)

-- "Luvas_Osso": pasta da forma com a marca da torre (GearVisuals.themes[torre].suffix).
function GearFit.folderName(shape: string, suffix: string): string
	return `{shape}_{suffix}`
end

-- A medida desta categoria é por eixo (Attribute Medida = Vector3)?
function GearFit.perAxis(category: Category): boolean
	return category.measure == "Pe" or category.measure == "Canela"
end

-- "Luva_D": a peça dentro da pasta.
function GearFit.pieceName(category: string, side: Side): string
	return `{category}_{side}`
end

return table.freeze(GearFit)
