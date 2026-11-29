--!strict
-- Tábuas dos Poceiros (Torre 1; Guia de Designer, seção 5 > Segredos): 8 colecionáveis de lore, achados nas Grutas
-- Esquecidas e guardados na CONTA (PlayerSchema > tablets). Vão para o Arquivo Soterrado do lobby (noroeste).
-- Textos aprovados pelo designer em 28/11/2026 (as marcadas com ★ vêm do guia). A ordem conta a história: cada
-- jogador acha a próxima que ainda não tem (SecretService), da primeira descida até a pedra do Último Poço acordar.

export type Tablet = {
	id: number,
	text: string,
}

local TABLETS: { Tablet } = {
	{
		id = 1,
		text = "Hoje desci pela primeira vez. Meu pai disse que o primeiro calor a gente sente nos dentes. Senti. "
			.. "Lá em cima ninguém sabe o gosto da rocha morna.",
	},
	{
		id = 2, -- ★
		text = "Cavamos mais trinta braças hoje. A rocha está morna, mas não quente. O Conselho diz que lá embaixo o "
			.. "calor não acaba. Lá embaixo é sempre mais embaixo.",
	},
	{
		id = 3, -- ★
		text = "Minha filha perguntou por que as luzes da cidade piscam à noite. Eu disse que é o coração de Áuren "
			.. "cansado. Não disse que somos nós, que não cavamos rápido o bastante.",
	},
	{
		id = 4,
		text = "Perdemos o Tomé no Poço Sete. A escora cedeu e a rocha veio inteira. Escrevemos o nome dele na parede, "
			.. "onde a luz não chega. A rocha guarda melhor que a gente.",
	},
	{
		id = 5,
		text = "Chegou um homem do Conselho com um cristal que brilha sozinho. Chamou de Mana. Disse que logo ninguém "
			.. "vai precisar descer. Os mais velhos riram. Eu não.",
	},
	{
		id = 6, -- ★
		text = "Fecharam o Último Poço. Disseram que nem todo o calor da terra acenderia Áuren por um inverno. Deixei "
			.. "minha picareta lá dentro. Um dia alguém vai achar outro jeito.",
	},
	{
		id = 7,
		text = "Os poços estão mudando. Ontem a galeria era reta; hoje faz uma curva que ninguém cavou. Subimos a "
			.. "escada, e quando olhei para trás, ela descia.",
	},
	{
		id = 8,
		text = "A pedra do Último Poço se mexeu. Brilhava por dentro, igual ao cristal do Conselho. O calor que a gente "
			.. "procurou a vida inteira finalmente nos achou.",
	},
}

local byId: { [number]: Tablet } = {}
for index, tablet in TABLETS do
	assert(tablet.id == index, "Tablets: ids em ordem, de 1 em 1")
	byId[tablet.id] = tablet
end

return table.freeze({
	title = "Tábua dos Poceiros",
	list = TABLETS,
	byId = byId,
	count = #TABLETS,
})
