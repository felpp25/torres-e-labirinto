--!strict
-- Avisos fixos do Quadro de Avisos do Acampamento dos Exploradores (Lobby 1, sudoeste). Bilhetes pregados por
-- exploradores do mundo do jogo: o jogador só lê (decisão do designer de 29/11: "Avisos fixos da história", nos três
-- temas "Procurar grupo", "Recados de exploradores" e "Encontro no lobby"; textos aprovados no mesmo dia). As dicas
-- batem com o jogo: costas frágeis da Lasca-Viva, Véu de Cristal que abre com os mobs do andar, Chave de Cristal da
-- Ariadne, Fornax no quinto andar.

export type Theme = {
	title: string,
	notices: { string },
}

local THEMES: { Theme } = {
	{
		title = "Procura-se grupo",
		notices = {
			"Procura-se: dois braços fortes e um que saiba curar. Descemos à Caverna das Profundezas quando a "
				.. "fogueira apagar. — Iara",
			"Ninguém passa do quinto andar sozinho. O Fornax não dorme tanto quanto parece. Junte gente antes de descer.",
			"Grupo para as Ruínas Subterrâneas: só quem já tem a Chave de Cristal. Falem com a Ariadne antes. — Bento",
		},
	},
	{
		title = "Recados",
		notices = {
			"As Lascas-Vivas têm as costas frágeis. Quem me ensinou isso perdeu dois dentes aprendendo.",
			"Se o Véu de Cristal não abrir, ainda tem coisa viva no andar. Volte e termine o serviço.",
			"Voltei do Último Poço. Não digo o que vi. Digo só: obrigado a quem segurou a frente.",
		},
	},
	{
		title = "Encontros",
		notices = {
			"Quem chegou agora: o Observador fica ao pé do altar. Ele fala pouco, mas fala o que importa.",
			"Encontro na fogueira toda vez que alguém voltar da torre. Traga história; a lenha é por nossa conta.",
			"Brokk afia o que você trouxer. Tanu vende o que você esqueceu. Os dois cobram, então volte com Gold.",
		},
	},
}

return table.freeze({
	title = "Quadro de Avisos",
	themes = THEMES,
})
