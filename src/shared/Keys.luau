--!strict
-- Nomes usados em mais de um lugar (tags do CollectionService e Attributes replicados).
-- Centralizados aqui para um erro de digitação virar erro de tipo, não um bug silencioso.

local Keys = {}

-- Tags do CollectionService (o Roblox replica tags para os clientes).
Keys.Tags = table.freeze({
	Enemy = "Enemy",
	-- peça que os golpes acertam sem ser inimigo (a boca oculta de um segredo: parede, raiz, cristal); o
	-- CombatService avisa o SecretService
	Breakable = "Breakable",
	-- mob morto (o corpo fica ~1,5 s): flechas e magias passam por ele (EnemyService põe ao tirar a tag Enemy)
	Corpse = "Corpo",
	-- caixa de água com correnteza (o canal das Cisternas): Attributes Direcao (Vector3) e Velocidade (studs/s); o
	-- client/Controllers/CurrentController empurra o próprio personagem, o HazardService empurra os mobs
	Current = "Correnteza",
	-- luz de fogo (a da fogueira do Acampamento): o client/Controllers/FlameController faz tremer, só no cliente
	FlameLight = "Tremula",
	-- cristal do Túnel dos Ecos (Model): acende quando um jogador passa perto e apaga devagar depois; só no cliente
	-- (client/Controllers/EchoCrystalController)
	EchoCrystal = "CristalEco",
	-- peça com uma inscrição na pedra (o id no Attribute Keys.InscriptionAttr): o cliente acha pela tag (com o
	-- streaming, a peça chega depois)
	Inscription = "Inscricao",
})

-- Aparência dos chefões vestidos (BossService veste; o client/Controllers/BossVisualController anima).
Keys.BossVisual = table.freeze({
	Joint = "VisualJoint", -- Motor6D que prende cada peça do modelo (o cliente mexe no Transform dele)
	Telegraph = "Telegraph", -- Attribute do modelo: true durante o aviso de um golpe
	Attack = "TelegraphAttack", -- Attribute do modelo: id do golpe do aviso (Balance/Bosses), ex.: "HeavySlam"
})

-- Attributes do Player, definidos SÓ pelo servidor; o cliente lê para o HUD e para prever recargas.
-- Os horários de recarga usam workspace:GetServerTimeNow(), que é sincronizado entre servidor e clientes.
Keys.PlayerAttr = table.freeze({
	Stamina = "Stamina",
	MaxStamina = "MaxStamina",
	Mana = "Mana",
	MaxMana = "MaxMana",
	DodgeReadyAt = "DodgeReadyAt",
	DamageBonus = "DamageBonus", -- bônus de dano ativo (0,12 = +12%), ex.: Foco Interior
	DamageBonusUntil = "DamageBonusUntil", -- até quando (relógio do servidor) o bônus vale
	UltimateCharge = "UltimateCharge", -- barra de ultimate, 0 a 100
	WeaponPower = "WeaponPower", -- Poder da arma equipada (0,05 = +5% de dano do tipo dela); 0 = sem arma
	Resonance = "Resonance", -- peças equipadas que ressoam na run atual (Balance/Gear); 0 no lobby e na Torre 1
	GearData = "GearData", -- JSON com as peças da conta e os slots do personagem ativo (Shared/GearSnapshot)
	Level = "Level",
	XP = "XP", -- XP dentro do nível atual
	XPToNext = "XPToNext", -- XP necessário para o próximo nível (0 no nível máximo)
	Gold = "Gold",
	UnspentPoints = "UnspentPoints", -- pontos de atributo ganhos e ainda não distribuídos
	SaveStatus = "SaveStatus", -- "ok" = progresso sendo salvo; "offline" = jogando sem salvar (falha no DataStore)
	-- Tela de personagem (server/Services/CharacterService)
	ClassId = "ClassId", -- classe do personagem ativo (Balance/Classes)
	Roster = "Roster", -- JSON com os personagens da conta (Shared/RosterSnapshot)
	ActiveSlot = "ActiveSlot", -- vaga do personagem ativo (1 = a primeira)
	ChooseClass = "ChooseClass", -- true = conta nova que ainda não escolheu a classe (a tela da 1ª vez abre)
	-- Efeitos ativos das habilidades (CombatService; relógio do servidor). O cliente prevê e desenha (auras, escudo).
	Aura = "Aura", -- aura do efeito em si mesmo (Balance/Abilities > aura): "Bastiao", "Veloz"...; "" = nenhuma
	AuraUntil = "AuraUntil",
	DamageReduction = "DamageReduction", -- fração do dano recebido cortada (Bastião Dourado), até AuraUntil
	SpeedBonus = "SpeedBonus", -- velocidade de andar a mais (Flecha Veloz), até AuraUntil
	AttackSpeedBonus = "AttackSpeedBonus", -- recuperação do combo menor (Flecha Veloz), até AuraUntil
	Shield = "Shield", -- escudo atual (Proteção Mágica): absorve dano antes da vida
	ShieldMax = "ShieldMax",
	ShieldUntil = "ShieldUntil",
})

-- Attributes do Player com o estado da RUN dele (várias runs por servidor: cada participante recebe o estado da
-- sua; definidos SÓ pelo servidor, server/Runs/RunRegistry; o HUD lê). Fora de uma run ficam nil.
Keys.RunAttr = table.freeze({
	RunId = "RunId", -- id da run (nil = no lobby); o espectador só segue quem tem o mesmo
	TowerId = "TowerId", -- torre da run
	FloorNumber = "FloorNumber",
	-- O andar novo está sendo montado (aos poucos, com os jogadores parados): o cliente mostra a tela de passagem
	FloorLoading = "FloorLoading",
	CaveEnvironment = "CaveEnvironment", -- ambiente do andar em caverna (Balance/Caverns > environments); nil = nenhum
	PlatesActive = "PlatesActive",
	PlatesTotal = "PlatesTotal",
	ExitOpen = "ExitOpen",
	-- Andar em caverna (Torre 1, GrutaService): mobs derrotados para abrir a passagem da Gruta do Portal e a espera
	-- no Portal da Dobra
	MobsDefeated = "MobsDefeated",
	MobsNeeded = "MobsNeeded", -- 0 = andar sem grutas (labirinto ou andar do chefão)
	GateOpen = "GateOpen", -- a passagem (Véu de Cristal) para a Gruta do Portal abriu
	PortalOpen = "PortalOpen",
	PortalCount = "PortalCount", -- quantos do grupo já estão no Portal
	PortalNeeded = "PortalNeeded", -- quantos vivos o Portal espera
	Lives = "Lives", -- vidas do grupo
	IsBossFloor = "IsBossFloor", -- o andar atual é o do boss
	BossName = "BossName",
	BossHealth = "BossHealth",
	BossMaxHealth = "BossMaxHealth", -- 0 = nenhum boss ativo (o HUD esconde a barra)
	BossAlert = "BossAlert", -- aviso grande do chefão (ex.: a ultimate); o HUD mostra quando muda; nil = nenhum
	-- Contadores do jogador (sobrevivem ao fim da run): o HUD avisa quando o número sobe.
	TowersCompleted = "TowersCompleted", -- torre concluída ("TORRE CONCLUÍDA")
	GameOvers = "GameOvers", -- game over
	-- Espera no portal (GDD: um portal por torre, ~10 s para o grupo se formar). nil = não está esperando.
	QueueTower = "QueueTower", -- torre do portal
	QueueStartsAt = "QueueStartsAt", -- quando a run começa (workspace:GetServerTimeNow())
	QueueSize = "QueueSize", -- quantos estão no grupo
	PortalBlocked = "PortalBlocked", -- em cima de um portal trancado: o motivo (texto); nil = não está
	PortalBlockedTower = "PortalBlockedTower", -- torre desse portal
})

-- Capítulos das Crônicas do Observador da conta (StoryService): ids separados por vírgula, ex.: "1,2".
Keys.ChaptersUnlockedAttr = "ChaptersUnlocked"
Keys.ChaptersSeenAttr = "ChaptersSeen"

-- Progresso de uma missão da conta (MissionService): etapa atual, contador da etapa e se terminou. Sem a missão
-- começada: nil.
function Keys.missionAttr(missionId: string, field: "Step" | "Count" | "Done"): string
	return `Mission_{missionId}_{field}`
end

-- Contador de um item da etapa "lista" atual (Balance/Missions > tasks). nil = o item ainda pede conversa (ou a etapa
-- atual não é a lista dele).
function Keys.missionTaskAttr(missionId: string, taskId: string): string
	return `Mission_{missionId}_Task_{taskId}`
end

-- O acesso da conta à torre (true = liberada: a chave, que sai da missão). Só torres que exigem acesso.
function Keys.towerAccessAttr(towerId: number): string
	return `TowerAccess_{towerId}`
end

-- Quantidade de um item da conta (ex.: "Item_HealthPotion"), replicada no Player para a loja e os atalhos.
function Keys.itemAttr(itemId: string): string
	return `Item_{itemId}`
end

-- Ferramenta da conta (Balance/Shop > tools): true = comprada.
function Keys.toolAttr(toolId: string): string
	return `Tool_{toolId}`
end

-- Bússola (só para quem tem a ferramenta, numa run em caverna; DungeonService): para onde a seta aponta (Vector3,
-- a próxima boca do caminho), quantas grutas faltam (0 = já está na Gruta do Portal) e o destino ("Portal" ou
-- "Arena"). nil = nada a mostrar.
Keys.CompassTargetAttr = "CompassTarget"
Keys.CompassStepsAttr = "CompassSteps"
Keys.CompassGoalAttr = "CompassGoal"

-- Tábuas dos Poceiros achadas pela conta (Story/Tablets): ids separados por vírgula, ex.: "1,2,5"; "" = nenhuma
Keys.TabletsAttr = "Tablets"

-- Troféus da conta (Balance/Trophies): ids separados por vírgula, ex.: "Picareta"; "" = nenhum
Keys.TrophiesAttr = "Trophies"
-- Attribute do modelo exposto no lobby (TrophyService): o id do troféu; o cliente esconde de quem não tem
Keys.TrophyDisplayAttr = "TrofeuExposto"
-- Attribute da Tábua num nicho da Estante dos Poceiros (RoleplayService): o número dela; idem
Keys.TabletDisplayAttr = "TabuaExposta"
-- Attribute do Quadro de Avisos do Acampamento (Model) e do prompt "Ler" dele (RoleplayService põe; o
-- client/Controllers/NoticeBoardController abre a janela quando o próprio jogador aciona)
Keys.NoticeBoardAttr = "QuadroDeAvisos"
-- Attribute de uma inscrição na pedra (a peça onde o texto fica) e do prompt "Ler" dela: o id em Story/Inscriptions
-- (RoleplayService põe o prompt; o client/Controllers/InscriptionController escreve na pedra e abre a janela)
Keys.InscriptionAttr = "Inscricao"

-- Horário (relógio do servidor) em que o item pode ser usado de novo (recarga da poção).
function Keys.itemReadyAttr(itemId: string): string
	return `ItemReadyAt_{itemId}`
end

-- O jogador está dentro da torre (participando da run), e não no lobby.
Keys.InRunAttr = "InRun"

-- SÓ NO CLIENTE (não replica): uma conversa com NPC está aberta (DialogueController). O HUD segura avisos que
-- cobririam o rosto do NPC (ex.: "TORRE 2 LIBERADA!" no fim da missão) até ela fechar.
Keys.DialogueOpenAttr = "DialogueOpen"

function Keys.abilityReadyAttr(abilityId: string): string
	return `AbilityReadyAt_{abilityId}`
end

-- Habilidade com cargas (Investida Rubra): quantos usos ainda cabem na sequência atual.
function Keys.abilityChargesAttr(abilityId: string): string
	return `AbilityCharges_{abilityId}`
end

-- Attribute de um MOB (CombatService põe; EnemyService lê): atordoado até este horário (relógio do servidor).
Keys.StunUntilAttr = "StunUntil"

-- Attribute do Player com o valor atual do recurso que uma habilidade gasta (stamina, mana ou barra de ultimate).
function Keys.resourceAttr(resource: "Stamina" | "Mana" | "Ultimate"): string
	if resource == "Stamina" then
		return Keys.PlayerAttr.Stamina
	elseif resource == "Mana" then
		return Keys.PlayerAttr.Mana
	end
	return Keys.PlayerAttr.UltimateCharge
end

-- Pontos DISTRIBUÍDOS de cada atributo (Força, Vitalidade...) replicados para o HUD.
function Keys.statAttr(attributeName: string): string
	return `Stat_{attributeName}`
end

-- Pontos que o EQUIPAMENTO dá em cada atributo (efetivo = Stat_ + GearStat_).
function Keys.gearStatAttr(attributeName: string): string
	return `GearStat_{attributeName}`
end

function Keys.isGearStatAttr(name: string): boolean
	return string.sub(name, 1, 9) == "GearStat_"
end

-- Por que a peça equipada neste slot não aparece no corpo do avatar (o GearVisualService põe; nil = aparece). O bônus
-- dela continua valendo: o painel só avisa.
function Keys.gearOutOfBodyAttr(slot: string): string
	return `PecaForaDoCorpo_{slot}`
end

function Keys.isGearOutOfBodyAttr(name: string): boolean
	return string.sub(name, 1, 16) == "PecaForaDoCorpo_"
end

return table.freeze(Keys)
