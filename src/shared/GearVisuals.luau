--!strict
-- Aparência das peças no corpo (GDD > Equipamentos > "Aparência das peças"; ART BIBLE seção 7; aprovada em 08/12).
-- Cada peça tem UMA forma (Balance/Gear > model; malhas em ServerStorage.EquipamentosModelos, montadas pelo
-- scripts/equipamentos-modelos.luau). O jogo pinta cada malha pelo PAPEL dela com o tema da torre; o Raro troca
-- algumas cores, mostra a pedra maior ("PedraRaro" no lugar de "Pedra") e as pedras brilham (Neon e uma luz fraca).
-- As cores são as do scripts/blender/equipamentos.py (THEMES / RARE): mudou lá, mude aqui. Exceção: o que vira Neon
-- usa um tom mais fundo que o do ícone (Neon claro estoura em branco com o Bloom).
-- Armas das classes (13/12): os papéis de `glow` brilham (Neon) em TODAS as raridades: "Runa" na cor da torre e
-- "Brilho" na cor da CLASSE dona da arma (Attribute CorBrilho do modelo no cache: scripts/equipamentos-modelos.luau).
-- A aura (partículas e luz no Attachment "Aura" da arma) usa a mesma cor da classe; no Raro ela fica mais forte.
-- Usado pelo server/Equipment/EquipmentFitting (o ENCAIXE no corpo fica no shared/GearFit, não aqui).

local GearVisuals = {}

export type Theme = {
	suffix: string, -- marca no nome da pasta da forma no cache: "Luvas_Osso"
	colors: { [string]: Color3 }, -- papel -> cor (Comum)
	rare: { [string]: Color3 }, -- o que o Raro troca
	neon: { string }, -- papéis que viram Neon no Raro
	glow: { string }, -- papéis que são Neon em todas as raridades (runas e o brilho da classe nas armas)
	light: Color3, -- luz fraca do Raro (presa na pedra)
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
			Couro = hex("C07E4E"), -- botas
			Sola = hex("7A4E3A"),
			Dobra = hex("E2B27C"), -- couro claro
			Punho = hex("7A4E3A"), -- couro escuro
			Nos = hex("EBDDBE"), -- osso
			Placa = hex("CDB68C"), -- osso na sombra
			Faixa = hex("EBDDBE"),
			Pedra = hex("4B3B72"), -- obsidiana
			Cabo = hex("7A4E3A"),
			Tiras = hex("E2B27C"), -- couro claro
			Metal = hex("EBDDBE"),
			Hastes = hex("CDB68C"),
			Lamina = hex("4B3B72"), -- lâmina de obsidiana (armas das classes)
			Haste = hex("8A5A3C"), -- madeira (cajado, besta)
			Runa = hex("5B2FC9"), -- runa roxa (Neon; 7B47F0 do ícone estoura em rosa)
		}),
		rare = table.freeze({
			Pedra = hex("5B2FC9"), -- obsidiana que brilha (Neon; 8A5CF0 estourava em rosa no lobby)
			Faixa = hex("F5C451"), -- ouro
			Tiras = hex("F5C451"),
		}),
		neon = table.freeze({ "Pedra" }),
		glow = table.freeze({ "Runa", "Brilho" }),
		light = hex("A57BFF"),
	}),
	[2] = table.freeze({
		suffix = "Cristal",
		colors = table.freeze({
			Luva = hex("6E8FD4"), -- tecido azul
			Couro = hex("6E8FD4"), -- botas
			Sola = hex("4E68B4"),
			Dobra = hex("D3DDEA"), -- prata
			Punho = hex("4E68B4"),
			Nos = hex("8ED6E8"), -- cristal
			Placa = hex("D3DDEA"), -- prata
			Faixa = hex("D3DDEA"),
			Pedra = hex("8ED6E8"),
			Cabo = hex("4E68B4"),
			Tiras = hex("D3DDEA"),
			Metal = hex("D3DDEA"),
			Hastes = hex("A3B3C8"),
			Lamina = hex("D3DDEA"), -- prata
			Haste = hex("3F5FA8"), -- madeira laqueada de azul
			Runa = hex("1FC2E0"), -- runa ciano (Neon)
		}),
		rare = table.freeze({
			Pedra = hex("1FC2E0"), -- cristal que brilha (Neon)
			Nos = hex("1FC2E0"),
			Faixa = hex("F5C451"),
			Tiras = hex("F5C451"),
		}),
		neon = table.freeze({ "Pedra", "Nos" }),
		glow = table.freeze({ "Runa", "Brilho" }),
		light = hex("4FF2FF"),
	}),
} :: { [number]: Theme })

-- Papel das armas que leva a cor da classe (Attribute CorBrilho do modelo) e o nome do Attribute.
GearVisuals.CLASS_GLOW_ROLE = "Brilho"
GearVisuals.CLASS_GLOW_ATTR = "CorBrilho"

-- Cor de um papel (nil = papel desconhecido: a peça fica como veio).
function GearVisuals.colorOf(theme: Theme, role: string, rare: boolean): Color3?
	return (rare and theme.rare[role]) or theme.colors[role]
end

return table.freeze(GearVisuals)
