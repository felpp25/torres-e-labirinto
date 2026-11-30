--!strict
-- Inscrições gravadas na pedra do lobby, que qualquer um lê pelo prompt "Ler" (nada é salvo). A peça tem o Attribute
-- Keys.InscriptionAttr com o id daqui: o client/Controllers/InscriptionController escreve o texto na pedra (SurfaceGui)
-- e abre a janela de leitura.
-- Parede dos Nomes (Túnel dos Ecos, decisão do designer de 29/11): onde os poceiros gravavam os nomes dos que a terra
-- levou. Liga com a Tábua 4 ("Escrevemos o nome dele na parede, onde a luz não chega"). Texto aprovado pelo
-- designer em 30/11.

export type Inscription = {
	title: string,
	intro: string,
	names: { string }, -- gravados na pedra, um por linha (o último é o mais recente)
	closing: string,
}

local INSCRIPTIONS: { [string]: Inscription } = {
	ParedeDosNomes = {
		title = "Parede dos Nomes",
		intro = "Riscados na rocha, onde a luz não chega, os nomes dos poceiros que a terra guardou. Os mais antigos "
			.. "já quase sumiram; o último ainda tem o pó da picareta.",
		names = {
			"Ivo, do Poço Dois",
			"Benedita, do Poço Três",
			"Caetano",
			"Marta e o filho, Joaquim",
			"Damião, do Poço Cinco",
			"Firmina",
			"Bartolo, o velho",
			"Rosa",
			"Severino, do Poço Seis",
			"Lúcia",
			"Otávio e Clara",
			"Aurélio",
			"Tomé, do Poço Sete",
		},
		closing = "A rocha guarda melhor que a gente.",
	},
}

return table.freeze(INSCRIPTIONS)
