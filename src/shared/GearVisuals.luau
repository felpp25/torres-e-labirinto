--!strict
-- Aparência das peças no corpo (GDD > Equipamentos > "Aparência das peças"; ART BIBLE seção 7; aprovada em 08/12).
-- Cada peça tem UMA forma (Balance/Gear > model; malhas em ServerStorage.EquipamentosModelos, montadas pelo
-- scripts/equipamentos-modelos.luau). O jogo pinta cada malha pelo PAPEL dela com o tema da torre; o Raro troca
-- algumas cores, mostra a pedra maior ("PedraRaro" no lugar de "Pedra") e as pedras brilham (Neon e uma luz fraca).
-- As cores são as do scripts/blender/equipamentos.py (THEMES / RARE): mudou lá, mude aqui. Exceção: o que vira Neon
-- usa um tom mais fundo que o do ícone (Neon claro estoura em branco com o Bloom).
-- Usado pelo GearVisualService (servidor).

local GearVisuals = {}

export type Theme = {
	suffix: string, -- parte do nome da forma no cache: "Luvas_Osso_E"
	colors: { [string]: Color3 }, -- papel -> cor (Comum)
	rare: { [string]: Color3 }, -- o que o Raro troca
	neon: { string }, -- papéis que viram Neon no Raro
	light: Color3, -- luz fraca do Raro (presa na pedra)
}

-- Como a forma encaixa na mão (R15: LeftHand / RightHand; dedos para -Y da mão). Escala UNIFORME (a forma aprovada
-- não deforma): o tamanho `span` do modelo no eixo `ref` vira `cover` vezes a mão nesse mesmo eixo.
export type Fit = {
	mirrored: boolean, -- true = uma malha por mão (_E / _D); false = a mesma nas duas
	hideHand: boolean, -- true = a peça É a mão (a mão do avatar some enquanto ela está equipada)
	-- direção, no espaço da mão, de cada eixo do MODELO (x, y, z), por lado
	axes: { E: { Vector3 }, D: { Vector3 } },
	ref: number, -- eixo do modelo que mede a escala (1 = x, 2 = y, 3 = z)
	span: number, -- tamanho do modelo nesse eixo
	cover: number, -- quanto da mão (nesse eixo) ele cobre: 1,3 = 30% maior que a mão
	center: Vector3, -- ponto do modelo que vai para o ponto `at` da mão
	at: Vector3, -- ponto da mão, em frações do tamanho dela (0 = centro; Y -0,5 = ponta dos dedos)
}

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

-- Por id da torre (Balance/Towers): a marca da peça ("de Osso") e o tema dela.
GearVisuals.themes = table.freeze({
	[1] = table.freeze({
		suffix = "Osso",
		colors = table.freeze({
			Luva = hex("C07E4E"), -- couro
			Punho = hex("7A4E3A"), -- couro escuro
			Nos = hex("EBDDBE"), -- osso
			Placa = hex("CDB68C"), -- osso na sombra
			Faixa = hex("EBDDBE"),
			Pedra = hex("4B3B72"), -- obsidiana
			Cabo = hex("7A4E3A"),
			Tiras = hex("E2B27C"), -- couro claro
			Metal = hex("EBDDBE"),
			Hastes = hex("CDB68C"),
		}),
		rare = table.freeze({
			Pedra = hex("5B2FC9"), -- obsidiana que brilha (Neon; 8A5CF0 estourava em rosa no lobby)
			Faixa = hex("F5C451"), -- ouro
			Tiras = hex("F5C451"),
		}),
		neon = table.freeze({ "Pedra" }),
		light = hex("A57BFF"),
	}),
	[2] = table.freeze({
		suffix = "Cristal",
		colors = table.freeze({
			Luva = hex("6E8FD4"), -- tecido azul
			Punho = hex("4E68B4"),
			Nos = hex("8ED6E8"), -- cristal
			Placa = hex("D3DDEA"), -- prata
			Faixa = hex("D3DDEA"),
			Pedra = hex("8ED6E8"),
			Cabo = hex("4E68B4"),
			Tiras = hex("D3DDEA"),
			Metal = hex("D3DDEA"),
			Hastes = hex("A3B3C8"),
		}),
		rare = table.freeze({
			Pedra = hex("1FC2E0"), -- cristal que brilha (Neon)
			Nos = hex("1FC2E0"),
			Faixa = hex("F5C451"),
			Tiras = hex("F5C451"),
		}),
		neon = table.freeze({ "Pedra", "Nos" }),
		light = hex("4FF2FF"),
	}),
} :: { [number]: Theme })

local X, Y, Z = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis

-- Encaixe de cada forma (medido no Play com o avatar R15; mão ~0,75 × 0,89 × 0,77).
-- Luva: substitui a mão (a mão R15 é quase um cubo; esticar a luva para cobrir achatava o punho). Dedos do modelo
-- (+Y) para a ponta dos dedos (-Y da mão), dorso (+Z) para fora do corpo, polegar para a frente; o punho sobe pelo
-- pulso. Soco inglês: na lateral de fora do punho fechado, como se vê de lado (os anéis à mostra, a frente do modelo
-- para fora do corpo); a barra com as pedras embaixo (viradas para o golpe: no soco a ponta dos dedos vai à frente) e o
-- cabo em cima, para o pulso. Na ponta dos dedos, deitado, ele parecia uma bandeja embaixo da mão (08/12).
GearVisuals.fits = table.freeze({
	Luvas = table.freeze({
		mirrored = true,
		hideHand = true,
		axes = { E = { -Z, -Y, -X }, D = { Z, -Y, X } },
		ref = 2,
		span = 1.45, -- palma + dedos
		cover = 1.3,
		center = Vector3.new(0, 0.275, 0), -- meio da palma + dedos
		at = Vector3.zero,
	}),
	Soco = table.freeze({
		mirrored = false,
		hideHand = false,
		axes = { E = { -Z, -Y, -X }, D = { Z, -Y, X } },
		ref = 1,
		span = 2.26, -- a fileira de anéis
		cover = 1.3,
		center = Vector3.new(0, 0, -0.95), -- puxa o modelo para fora: o fundo dele encosta na face de fora da mão
		at = Vector3.new(0, -0.225, 0), -- as pedras rente à ponta dos dedos
	}),
} :: { [string]: Fit })

-- Nome da forma no cache: "Luvas_Osso_E" (luva, por mão) ou "Soco_Osso" (o mesmo nas duas).
function GearVisuals.shapeName(model: string, tower: number, side: "E" | "D"): string?
	local theme = GearVisuals.themes[tower]
	local fit = GearVisuals.fits[model]
	if not theme or not fit then
		return nil
	end
	return if fit.mirrored then `{model}_{theme.suffix}_{side}` else `{model}_{theme.suffix}`
end

-- Cor de um papel (nil = papel desconhecido: a peça fica como veio).
function GearVisuals.colorOf(theme: Theme, role: string, rare: boolean): Color3?
	return (rare and theme.rare[role]) or theme.colors[role]
end

-- Tamanho da mão ao longo de uma direção do espaço dela (eixo do modelo já girado).
function GearVisuals.handSpan(handSize: Vector3, direction: Vector3): number
	return math.abs(direction.X) * handSize.X + math.abs(direction.Y) * handSize.Y + math.abs(direction.Z) * handSize.Z
end

return table.freeze(GearVisuals)
