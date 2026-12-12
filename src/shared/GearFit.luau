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
-- Nomes reservados para a Fase 5 (ainda sem forma; GDD > "Encaixe universal"): RPG_LeftFoot_Boot /
-- RPG_RightFoot_Boot (Botas), RPG_Head_Helmet (Capacete), RPG_UpperTorso_Armor + RPG_LeftShoulder_Armor /
-- RPG_RightShoulder_Armor (Armadura), RPG_UpperTorso_Cape (capa: sem slot).

local GearFit = {}

export type Side = "E" | "D"

-- Onde fica o ponto de encaixe, no espaço da peça do corpo:
--   Junta      = o ponto da junta dessa peça com a de cima (mão: o pulso)
--   FaceDeFora = o meio da face da caixa da peça virada para fora do corpo (direita: +X; esquerda: -X)
export type Anchor = "Junta" | "FaceDeFora"

-- Medida do corpo que dá a escala da peça:
--   GrossuraDoPai      = grossura da peça de cima (média da largura em X e em Z; mão: o antebraço)
--   ProfundidadeDaPeca = largura da própria peça de frente para trás (Z)
export type Measure = "GrossuraDoPai" | "ProfundidadeDaPeca"

-- Razão medida ÷ referência: dentro de [min, max] a peça acompanha o corpo; entre os limites e [hardMin, hardMax] ela
-- fica presa no limite ("ajustado"); fora disso não aparece ("incompatível": o bônus continua valendo).
export type Limits = { min: number, max: number, hardMin: number, hardMax: number }

export type Category = {
	bodyPart: { E: string, D: string },
	attachment: { E: string, D: string },
	anchor: Anchor,
	measure: Measure,
	limits: Limits,
	hideBodyPart: boolean, -- true = a peça É essa parte do corpo (a do avatar some enquanto ela está no corpo)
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

-- Locais anotados: sem o tipo, o verificador alarga "Junta" / "E" para string.
local CATEGORIES: { [string]: Category } = {
	-- Luva: substitui a mão (preso no pulso; acompanha a grossura do antebraço).
	Luva = {
		bodyPart = { E = "LeftHand", D = "RightHand" },
		attachment = { E = "RPG_LeftHand_Glove", D = "RPG_RightHand_Glove" },
		anchor = "Junta",
		measure = "GrossuraDoPai",
		limits = HAND_LIMITS,
		hideBodyPart = true,
	},
	-- Soco inglês: na face de fora da mão (que continua à mostra); acompanha a mão de frente para trás.
	Soco = {
		bodyPart = { E = "LeftHand", D = "RightHand" },
		attachment = { E = "RPG_LeftHand_Knuckles", D = "RPG_RightHand_Knuckles" },
		anchor = "FaceDeFora",
		measure = "ProfundidadeDaPeca",
		limits = HAND_LIMITS,
		hideBodyPart = false,
	},
}
for _, category in CATEGORIES do
	table.freeze(category.bodyPart)
	table.freeze(category.attachment)
	table.freeze(category)
end
GearFit.categories = table.freeze(CATEGORIES)

-- Forma (Balance/Gear > model) -> peças que ela põe no corpo.
local SHAPES: { [string]: { PieceRef } } = {
	Luvas = { { category = "Luva", side = "E" }, { category = "Luva", side = "D" } },
	Soco = { { category = "Soco", side = "E" }, { category = "Soco", side = "D" } },
}
for _, refs in SHAPES do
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

-- "Luva_D": a peça dentro da pasta.
function GearFit.pieceName(category: string, side: Side): string
	return `{category}_{side}`
end

return table.freeze(GearFit)
