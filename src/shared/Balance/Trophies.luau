--!strict
-- Troféus da conta (PlayerSchema > trophies; TrophyService). Um por torre: cai na arena quando o chefão cai, cada
-- participante com direito ao prêmio do chefão pega o seu (uma vez por conta) e ele fica exposto no lobby, só para quem
-- tem (decisões do designer de 28/11: a Picareta do Último Poço é troféu da conta, "Troféu da conta no lobby").
-- Guia de Designer, seção 6: "Ao ser derrotado, a Picareta do Último Poço cai na arena como troféu, e o Observador
-- diz: 'Alguém achou outro jeito.'" (a Tábua 6 fala dela).

export type TrophyDef = {
	id: string, -- salvo na conta (texto curto; não renomear)
	displayName: string,
	towerId: number, -- cai na vitória desta torre
	model: string, -- ServerStorage.Torre1Modelos.Pecas.<model> (a origem do .py na ponta de baixo)
	narration: string?, -- fala (Story/Dialogues) mostrada ao grupo quando o chefão cai
	display: Vector3, -- onde fica exposto no lobby (no chão), para quem tem
	displayFacing: Vector3, -- para onde a frente do pedestal olha
}

local LIST: { TrophyDef } = {
	{
		id = "Picareta",
		displayName = "Picareta do Último Poço",
		towerId = 1,
		model = "Picareta",
		narration = "Narration_FornaxDefeated",
		-- na frente do Marco dos Recordes (atrás do Círculo Rúnico), olhando para o spawn
		display = Vector3.new(0, 0.43, 97.5),
		displayFacing = Vector3.new(0, 0, -1),
	},
}

local byId: { [string]: TrophyDef } = {}
local byTower: { [number]: TrophyDef } = {}
for _, def in LIST do
	assert(not byId[def.id], `Trophies: id repetido {def.id}`)
	byId[def.id] = def
	byTower[def.towerId] = def
end

return table.freeze({
	list = LIST,
	byId = byId,
	byTower = byTower,
	pickupDistance = 8, -- studs: chegar perto já pega (o grupo tem Run.towerCompleteDelay s antes da volta ao lobby)
	promptDistance = 12,
})
