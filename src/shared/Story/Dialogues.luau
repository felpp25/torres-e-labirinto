--!strict
-- Falas dos NPCs fora das Crônicas (as do Observador estão em Story/Chronicles). As etapas da missão apontam para
-- estes ids (Balance/Missions); "Idle_<npc>_..." são as falas de quando o NPC não tem nada novo para o jogador;
-- "Narration_..." são falas mostradas como legenda, sem abrir a conversa (Remote Narration; ex.: o Fornax caindo).
-- Falas da missão aprovadas pelo designer (GDD > Missão e história); até ~100 letras cada, para caber no celular.

local Npcs = require(script.Parent.Npcs)

export type Dialogue = {
	npc: Npcs.NpcId,
	lines: { string },
}

local MAX_LINE_LENGTH = 110

local DIALOGUES: { [string]: Dialogue } = {
	-- ===== Missão: O Caminho de Cristal =====
	CrystalPath_Intro = {
		npc = "Ariadne",
		lines = {
			"O Observador falou com você, não falou? Ele sempre aparece para quem volta do labirinto.",
			"Eu sou Ariadne. Já tirei muita gente de labirintos. Mas este é diferente: ele só sobe.",
			"A Torre 2 está selada por cristal de Áuren. Só uma Chave de Cristal abre a passagem.",
			"Eu sei forjar essa chave. Mas antes quero ver do que você é capaz. Guarde esta lista.",
			"O Fornax guarda um Fragmento de Cristal a cada derrota. Traga seis.",
			"As criaturas da Torre 1 estão inquietas. Derrote 300 delas.",
			"O cristal só responde a quem não cai: vença a torre uma vez sem que o seu grupo perca vida.",
			"Fale com Tanu, na loja, e com Brokk, na Forja. Os dois têm algo a te ensinar.",
			"Faça na ordem que quiser. Quando a lista acabar, volte aqui.",
		},
	},
	CrystalPath_Sell = {
		npc = "Tanu",
		lines = {
			"Ossos, pó de cristal, peças velhas... tudo tem valor aqui embaixo!",
			"Ariadne mandou você, é? Então vou te ensinar a fazer Gold.",
			"Venda aqui na loja duas peças que você não usa. Eu pago bem. Quase sempre.",
		},
	},
	CrystalPath_Forge = {
		npc = "Brokk",
		lines = {
			"Hmpf. Ariadne mandou você.",
			"Peça boa se faz no fogo. Escolha uma e fortaleça na bigorna até +3.",
			"Até o +3 a forja nunca falha. Depois disso... aí é com a sorte.",
		},
	},
	CrystalPath_Key = {
		npc = "Ariadne",
		lines = {
			"Seis fragmentos. Segure firme.",
			"(O cristal se funde nas mãos de Ariadne e vira uma chave.)",
			"A Chave de Cristal. A Torre 2 está aberta para você e para todos os seus personagens.",
			"Lá em cima, o Observador vai ter mais para contar. Suba, e não olhe para baixo.",
		},
	},

	-- ===== Quando o NPC não tem nada novo =====
	Idle_Observer_Early = {
		npc = "Observer",
		lines = {
			"Ainda não é a hora, viajante. Volte do labirinto, e eu conto o que vi.",
		},
	},
	Idle_Ariadne_Early = {
		npc = "Ariadne",
		lines = {
			"Volte quando tiver vencido o Fornax. Aí a gente conversa.",
		},
	},
	Idle_Ariadne_Busy = {
		npc = "Ariadne",
		lines = {
			"Ainda falta coisa na lista. Eu espero aqui.",
		},
	},
	Idle_Ariadne_Done = {
		npc = "Ariadne",
		lines = {
			"A Torre 2 te espera. Cuidado com Kokuryū.",
		},
	},
	Idle_Tanu = {
		npc = "Tanu",
		lines = {
			"Comprando ou vendendo? O balcão está logo ali.",
		},
	},
	Idle_Brokk = {
		npc = "Brokk",
		lines = {
			"Se não vai forjar nada, não atrapalhe a bigorna.",
		},
	},

	-- ===== Legendas (sem conversa) =====
	-- Guia de Designer, seção 6: quando o Fornax cai, a Picareta do Último Poço cai na arena e o Observador diz isto
	-- (a resposta à Tábua 6: "Deixei minha picareta lá dentro. Um dia alguém vai achar outro jeito.")
	Narration_FornaxDefeated = {
		npc = "Observer",
		lines = {
			"Alguém achou outro jeito.",
		},
	},
}

for id, dialogue in DIALOGUES do
	assert(Npcs.byId[dialogue.npc], `Dialogues: NPC desconhecido em {id}`)
	assert(#dialogue.lines > 0, `Dialogues: {id} não tem falas`)
	for _, line in dialogue.lines do
		assert((utf8.len(line) or 0) <= MAX_LINE_LENGTH, `Dialogues: fala longa demais em {id}`)
	end
	table.freeze(dialogue.lines)
	table.freeze(dialogue)
end

return table.freeze(DIALOGUES)
