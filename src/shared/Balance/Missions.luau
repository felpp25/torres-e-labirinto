--!strict
-- Missões da conta (GDD > Missão e história; decisões do designer). O MissionService segue as etapas em ordem; o
-- progresso fica no save (PlayerSchema.missions) e vale para todos os personagens da conta.
--
-- Tipos de etapa (o contador zera a cada etapa):
--   "Chapter"      ouvir o capítulo `chapter` das Crônicas com o Observador
--   "Talk"         falar com `npc` (a fala `dialogue`, em Story/Dialogues)
--   "List"         uma LISTA: os itens `tasks` contam todos ao mesmo tempo, em qualquer ordem; a etapa acaba quando todos
--                  acabam (13/12, decisão do designer). Um item com `unlockNpc` só começa a contar depois de falar com
--                  esse NPC (a fala `unlockDialogue`). Cada item tem o seu contador no save, pelo `id`.
-- Tipos que contam (etapa sozinha ou item da lista):
--   "BossWins"     vencer a torre `towerId` (contam os que estavam na run antes do andar do chefão: a regra do item)
--   "MobKills"     derrotar mobs na torre `towerId` (conta para quem recebe o XP do mob)
--   "SellGear"     vender peças na loja
--   "Enhance"      ter uma peça fortalecida até `target` (conta a maior da conta; se já tiver, conclui na hora)
--   "FlawlessWins" vencer a torre `towerId` sem o grupo perder vida (nenhum wipe na run)

local Npcs = require(script.Parent.Parent.Story.Npcs)
local Dialogues = require(script.Parent.Parent.Story.Dialogues)
local Chronicles = require(script.Parent.Parent.Story.Chronicles)

export type CountKind = "BossWins" | "MobKills" | "SellGear" | "Enhance" | "FlawlessWins"
export type StepKind = "Chapter" | "Talk" | "List" | CountKind

-- Item de uma etapa "List".
export type MissionTask = {
	id: string, -- vai para o save (chave texto, até 24 letras): NUNCA renomear
	kind: CountKind,
	target: number, -- quantas vezes (Enhance: o nível do fortalecimento)
	towerId: number?, -- BossWins, MobKills e FlawlessWins
	objective: string, -- texto do HUD, com "(2/6)" depois
	unlockNpc: Npcs.NpcId?, -- o item só começa a contar depois de falar com este NPC
	unlockDialogue: string?, -- a fala dessa conversa (id em Story/Dialogues)
}

export type MissionStep = {
	kind: StepKind,
	target: number, -- quantas vezes (Talk, Chapter e List: 1; Enhance: o nível do fortalecimento)
	npc: Npcs.NpcId?, -- Talk e Chapter: com quem falar
	dialogue: string?, -- Talk: id em Story/Dialogues
	chapter: number?, -- Chapter: id em Story/Chronicles
	towerId: number?, -- BossWins, MobKills e FlawlessWins
	tasks: { MissionTask }?, -- List: os itens
	objective: string, -- texto do HUD; as etapas com contador mostram "(2/4)" depois
}

export type MissionDef = {
	id: string, -- vai para o save (chave texto): NUNCA renomear
	displayName: string,
	startTower: number, -- a missão começa na 1ª vitória nesta torre
	rewardTower: number, -- concluir libera o acesso da conta a esta torre (TowerService)
	steps: { MissionStep },
}

-- Os itens da lista do Caminho de Cristal (a ordem é a do HUD).
local CRYSTAL_PATH_LIST: { MissionTask } = {
	{
		id = "Fragments",
		kind = "BossWins",
		target = 3,
		towerId = 1,
		objective = "Fragmentos do Fornax", -- 1 por vitória (a fala da Ariadne explica)
	},
	{ id = "Mobs", kind = "MobKills", target = 150, towerId = 1, objective = "Derrote mobs na Torre 1" },
	{
		id = "Flawless",
		kind = "FlawlessWins",
		target = 1,
		towerId = 1,
		objective = "Vença a Torre 1 sem perder vida",
	},
	{
		id = "Sell",
		kind = "SellGear",
		target = 2,
		objective = "Venda peças na loja",
		unlockNpc = "Tanu",
		unlockDialogue = "CrystalPath_Sell",
	},
	{
		id = "Forge",
		kind = "Enhance",
		target = 3,
		objective = "Fortaleça uma peça até +3",
		unlockNpc = "Brokk",
		unlockDialogue = "CrystalPath_Forge",
	},
}

-- O Caminho de Cristal (acesso à Torre 2). A Chave de Cristal só sai daqui. 13/12 (designer): uma LISTA em vez de
-- etapas em ordem, com 3 vitórias e 150 mobs: ~4,5 runs (~1,1 a 1,4 h) contando a 1ª vitória (antes, ~14,5 runs em 14
-- etapas; a 1ª versão da lista, com 6 vitórias e 300 mobs, dava ~7). Numa lista, cada vitória conta para vários itens
-- ao mesmo tempo; as vitórias e os Fragmentos viraram um item só.
local CRYSTAL_PATH: MissionDef = {
	id = "CrystalPath",
	displayName = "O Caminho de Cristal",
	startTower = 1,
	rewardTower = 2,
	steps = {
		{ kind = "Chapter", target = 1, npc = "Observer", chapter = 1, objective = "Fale com o Observador" },
		{ kind = "Talk", target = 1, npc = "Ariadne", dialogue = "CrystalPath_Intro", objective = "Fale com Ariadne" },
		{
			kind = "List",
			target = 1,
			objective = "A lista de Ariadne",
			tasks = CRYSTAL_PATH_LIST,
		},
		{ kind = "Talk", target = 1, npc = "Ariadne", dialogue = "CrystalPath_Key", objective = "Fale com Ariadne" },
	},
}

local LIST: { MissionDef } = { CRYSTAL_PATH }
local MAX_TASK_ID_LENGTH = 24 -- o save (PlayerSchema) aceita até este tamanho

local BY_ID: { [string]: MissionDef } = {}
for _, def in LIST do
	assert(BY_ID[def.id] == nil, `Missions: id repetido {def.id}`)
	assert(#def.steps > 0, `Missions: {def.id} sem etapas`)
	for index, step in def.steps do
		assert(step.target >= 1, `Missions: alvo inválido na etapa {index} de {def.id}`)
		local needsNpc = step.kind == "Talk" or step.kind == "Chapter"
		assert(not needsNpc or step.npc ~= nil, `Missions: etapa {index} de {def.id} sem NPC`)
		if step.kind == "Talk" then
			local dialogue = if step.dialogue then Dialogues[step.dialogue] else nil
			assert(dialogue, `Missions: etapa {index} de {def.id} com fala desconhecida`)
			assert(dialogue.npc == step.npc, `Missions: a fala da etapa {index} de {def.id} é de outro NPC`)
		elseif step.kind == "List" then
			local tasks = step.tasks
			assert(tasks and #tasks > 0, `Missions: a lista da etapa {index} de {def.id} está vazia`)
			local ids: { [string]: boolean } = {}
			for _, item in tasks do
				assert(#item.id > 0 and #item.id <= MAX_TASK_ID_LENGTH, `Missions: id de item inválido em {def.id}`)
				assert(not ids[item.id], `Missions: item repetido {item.id} em {def.id}`)
				ids[item.id] = true
				assert(item.target >= 1, `Missions: alvo inválido no item {item.id} de {def.id}`)
				assert(
					(item.unlockNpc == nil) == (item.unlockDialogue == nil),
					`Missions: o item {item.id} de {def.id} precisa do NPC e da fala juntos`
				)
				if item.unlockDialogue then
					local dialogue = Dialogues[item.unlockDialogue]
					assert(dialogue, `Missions: o item {item.id} de {def.id} tem fala desconhecida`)
					assert(dialogue.npc == item.unlockNpc, `Missions: a fala do item {item.id} é de outro NPC`)
				end
				table.freeze(item)
			end
			table.freeze(tasks)
		elseif step.kind == "Chapter" then
			local chapter = if step.chapter then Chronicles.byId[step.chapter] else nil
			assert(chapter, `Missions: etapa {index} de {def.id} com capítulo desconhecido`)
			assert(step.npc == "Observer", `Missions: quem conta o capítulo é o Observador (etapa {index})`)
		end
		table.freeze(step)
	end
	-- A recompensa sai ao falar com o NPC na última etapa (ex.: Ariadne forja a chave).
	assert(def.steps[#def.steps].kind == "Talk", `Missions: a última etapa de {def.id} precisa ser uma conversa`)
	table.freeze(def.steps)
	table.freeze(def)
	BY_ID[def.id] = def
end

export type MissionsBalance = {
	list: { MissionDef },
	byId: { [string]: MissionDef },
	maxTaskIdLength: number,
}

local MISSIONS: MissionsBalance = {
	list = table.freeze(LIST),
	byId = table.freeze(BY_ID),
	maxTaskIdLength = MAX_TASK_ID_LENGTH,
}

return table.freeze(MISSIONS)
