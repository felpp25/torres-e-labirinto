--!strict
-- Formato dos dados salvos de um jogador (DataStore). Funções puras: criar padrão, validar/migrar e copiar.
--
-- Uma chave por jogador (User_<UserId>) com o PERFIL da conta:
--   schemaVersion  versão do formato (para migrações)
--   gold           Gold da CONTA, compartilhado por todos os personagens
--   inventory      itens da CONTA (ex.: poções): { [itemId] = quantidade }
--   activeSlot     personagem em uso
--   characters     lista de personagens (até Balance/Classes.maxCharacters); cada um com classe, nível, XP,
--                  atributos, pontos livres e equipamento
--   classChosen    a conta já escolheu a classe do 1º personagem (false = a tela de personagem abre ao entrar)
--   gear           TODAS as peças de equipamento da conta (baú + equipadas): { id, defId, rarity, enhance, gem? }
--   nextGearId     próximo id de peça (só cresce; um id nunca é reutilizado)
--   gems           gemas soltas no baú da conta: { ["Strength:1"] = quantidade } (atributo:nível)
--   removers       Removedores no baú da conta: { ["1"] = quantidade } (nível; chave texto, ver removerKey)
--   towers         torres LIBERADAS na conta (acesso vitalício, pela missão): lista de ids, ex.: { 2 }
--   chapters       capítulos das Crônicas do Observador LIBERADOS na conta (1 por torre concluída): ex.: { 1, 2 }
--   chaptersSeen   capítulos já ouvidos (o Observador mostra "!" nos liberados e não vistos)
--   missions       progresso das missões da conta: { ["CrystalPath"] = { step, count, done, tasks } } (id texto;
--                  tasks = itens liberados de uma etapa "lista": { ["Mobs"] = contador })
--   tools          ferramentas COMPRADAS na conta (compra única, vitalícia): lista de ids, ex.: { "Compass" }
--   tablets        Tábuas dos Poceiros ACHADAS na conta (segredos da Torre 1; Story/Tablets): ids, ex.: { 1, 2 }
--   trophies       troféus da conta (ex.: a Picareta do Último Poço, do Fornax): ids texto, ex.: { "Picareta" }
--   session       trava de sessão (qual servidor está com os dados e desde quando); nil = livre
-- Decisões do designer: vários personagens por conta; Gold GLOBAL da conta (trocar de personagem no lobby para
-- atender o grupo sem recomeçar a economia); run em andamento NÃO é salva.
--
-- Equipamento (GDD > Equipamentos > Dono): as peças são da CONTA; cada personagem tem 7 slots que apontam para ids
-- de `gear` (character.equipped). O baú = peças que nenhum personagem equipa (50 espaços; equipadas não contam).
-- O save guarda só referências: pontos, Poder, nome e preço vêm do catálogo (Shared/Balance/Gear).
-- Gemas e Removedores também ficam no baú (decisão do designer): cada pilha (tipo + nível) ocupa 1 espaço.
-- character.attributes guarda SÓ os pontos distribuídos; o equipamento nunca entra ali (o reset devolveria pontos).
-- Peça com defId fora do catálogo (ex.: id renomeado por engano) fica guardada, mas "inerte": não aparece, não dá
-- pontos e não conta no baú. Se o id voltar ao catálogo, ela volta. Nada é apagado em silêncio.
-- O slot de arma nunca fica vazio (decisão do designer: a arma só é trocada); se ficar (dados velhos ou
-- corrompidos), a arma inicial da classe é dada de novo.
--
-- Versões:
--   1  Gold dentro de cada personagem.
--   2  Gold na conta. Migração: soma o Gold de todos os personagens da v1.
--   3  Inventário da conta (poções). Migração: inventário vazio.
--   4  Equipamento: peças da conta (gear) e 7 slots por personagem (equipped). Migração: todo personagem cuja
--      classe tem arma inicial ganha a arma Comum equipada (Lutador: as Luvas da Torre 1, id LeatherGloves).
--   5  Fortalecimento da peça (enhance, 0 a 10). Migração: todas as peças ficam +0.
--      (A peça fortalecida não era vendida; depois a loja passou a comprá-la, sem mudar o formato.)
--   6  Gemas: a gema encaixada na peça (gem) e as pilhas de gemas e Removedores do baú (gems, removers).
--      Migração: sem gemas. Peça com gema não é vendida (decisão do designer: extraia antes).
--   7  Acesso às torres da conta (towers). Migração: nenhuma torre liberada (a Torre 1 é livre). Ids de torres que
--      este servidor ainda não conhece (2 a 99) são mantidos: uma torre nova no catálogo não exige versão nova.
--   8  História e missões da conta (chapters, chaptersSeen, missions). Migração: nada liberado, nenhuma missão.
--      Capítulos de 1 a 99 e missões de id desconhecido são mantidos (um capítulo ou missão nova não exige versão).
--   9  Ferramentas da conta (tools; a primeira é a Bússola). Migração: nenhuma. Ids de texto curtos que este
--      servidor ainda não conhece são mantidos (uma ferramenta nova na loja não exige versão nova).
--  10  Tábuas dos Poceiros achadas (tablets). Migração: nenhuma. Ids de 1 a 99 são mantidos mesmo que este servidor
--      não conheça a Tábua (uma Tábua nova não exige versão nova).
--  11  Troféus da conta (trophies; o primeiro é a Picareta do Último Poço). Migração: nenhum. Ids de texto curtos que
--      este servidor ainda não conhece são mantidos (um troféu novo não exige versão nova).
--  12  Itens da etapa "lista" das missões (missions[id].tasks). O Caminho de Cristal passou de 14 etapas em ordem para
--      4, a 3ª uma lista (13/12, decisão do designer). Migração: o que o jogador já fez vira crédito nos itens
--      (migrateCrystalPath).
--  13  Tela de personagem (classChosen). Migração: true (quem já jogava continua com o Lutador; a tela da 1ª vez é
--      só para contas novas).
--  14  Classes Guerreiro, Mago e Arqueiro (valores novos de classId) e as peças novas (armas delas e as linhas Ágil e
--      Arcano: defIds novos). Sem migração: o formato não muda. Um servidor v13 trocaria um Guerreiro por Lutador e
--      deixaria as peças novas inertes; com a versão maior ele recusa carregar.
--
-- REGRA: todo campo NOVO salvo (mesmo opcional, ex.: a gema da peça) e todo VALOR novo num campo
-- que o reconcile valida (ex.: raridade "Epic", classe ou slot novos) aumenta VERSION. O servidor que encontra dados
-- de uma versão MAIOR que a dele recusa carregar (DataService) em vez de apagar o que não conhece.
-- PUBLICAÇÃO: ao publicar um VERSION novo, feche os servidores antigos ("Shut Down All Servers" ou "Migrate to
-- Latest Update"). A v3 não tem a proteção acima: um servidor v3 aberto apagaria o equipamento de quem entrar nele.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Formulas = require(Shared.Formulas)
local Classes = require(Shared.Balance.Classes)
local Progression = require(Shared.Balance.Progression)
local Shop = require(Shared.Balance.Shop)
local Gear = require(Shared.Balance.Gear)
local Forge = require(Shared.Balance.Forge)
local Gems = require(Shared.Balance.Gems)
local Missions = require(Shared.Balance.Missions)

export type Character = {
	classId: string,
	level: number,
	xp: number, -- XP dentro do nível atual
	unspentPoints: number,
	attributes: Types.Attributes, -- pontos DISTRIBUÍDOS (o equipamento soma por fora)
	equipped: { [Types.EquipSlot]: number }, -- slot -> id da peça em Profile.gear
}

export type Session = {
	id: string, -- identificador do servidor que está com os dados
	time: number, -- os.time() da última renovação da trava
}

-- Progresso de uma missão da conta (as etapas ficam em Balance/Missions). `step` = etapa atual (1 = a primeira);
-- `count` = contador da etapa atual (ex.: mobs derrotados), zerado a cada etapa; `done` = concluída; `tasks` = na etapa
-- "lista", o contador de cada item já liberado (id do item -> contador; item que ainda pede conversa não está aqui),
-- vazio nas outras etapas.
export type MissionProgress = {
	step: number,
	count: number,
	done: boolean,
	tasks: { [string]: number },
}

export type Profile = {
	schemaVersion: number,
	gold: number,
	inventory: { [string]: number },
	activeSlot: number,
	characters: { Character },
	classChosen: boolean, -- false = conta nova que ainda não escolheu a classe (a tela da 1ª vez abre)
	gear: { Types.OwnedGear }, -- lista densa, na ordem em que as peças chegaram
	nextGearId: number,
	gems: { [string]: number }, -- PlayerSchema.gemKey(atributo, nível) -> quantidade (só pilhas não vazias)
	removers: { [string]: number }, -- PlayerSchema.removerKey(nível) -> quantidade (só pilhas não vazias)
	towers: { number }, -- torres liberadas na conta (ids em ordem crescente, sem repetir; a Torre 1 não entra)
	chapters: { number }, -- capítulos liberados (ids em ordem crescente, sem repetir)
	chaptersSeen: { number }, -- capítulos já ouvidos (sempre um subconjunto de `chapters`)
	missions: { [string]: MissionProgress }, -- id da missão -> progresso
	tools: { string }, -- ferramentas compradas (ids, sem repetir, na ordem da compra)
	tablets: { number }, -- Tábuas dos Poceiros achadas (ids em ordem crescente, sem repetir)
	trophies: { string }, -- troféus (ids, sem repetir, na ordem em que foram ganhos)
	session: Session?,
}

-- Resultados das regras de equipamento (funções puras abaixo). O GearService transforma em mensagens.
export type EquipOutcome =
	"Equipped"
	| "AlreadyEquipped"
	| "NotFound"
	| "WrongClass"
	| "LowLevel"
	| "ChestFull"
	| "OtherCharacterWeapon"
export type UnequipOutcome = "Unequipped" | "Empty" | "WeaponLocked" | "ChestFull"
export type SellOutcome = "Sold" | "NotFound" | "InUse" | "HasGem"
-- Destruir (arrastar para fora da mochila): a fortalecida pode; equipada e com gema, não.
export type DestroyOutcome = "Destroyed" | "NotFound" | "InUse" | "HasGem"
-- Transferir o fortalecimento (troca de níveis). "Blocked" = a regra de Formulas.transferCheck não deixa (o
-- GearService diz o motivo).
export type TransferOutcome = "Transferred" | "NotFound" | "SamePiece" | "Blocked"
-- Gemas (o GemService transforma em mensagens; o Gold é conferido e cobrado lá).
export type StoreOutcome = "Stored" | "ChestFull" | "StackFull"
export type TakeOutcome = "Taken" | "NotEnough"
export type SocketOutcome = "Socketed" | "NotFound" | "HasGem" | "NoGem"
export type ExtractOutcome = "Extracted" | "NotFound" | "Empty" | "NoRemover" | "ChestFull" | "StackFull"
export type FuseOutcome = "Fused" | "CannotFuse" | "NotEnough" | "ChestFull" | "StackFull"
-- Personagens (o CharacterService transforma em mensagens).
export type CreateOutcome = "Created" | "Full" | "UnknownClass"
export type DeleteOutcome = "Deleted" | "NotFound" | "Active" | "ChestFull"

local PlayerSchema = {}

PlayerSchema.VERSION = 14

local WEAPON_SLOT: Types.EquipSlot = "Weapon"
local MAX_TOWER_ID = 99 -- ids de torre aceitos no save (mesmo os que este servidor ainda não conhece)
local MAX_CHAPTER_ID = 99 -- idem, capítulos das Crônicas
local MAX_MISSION_ID_LENGTH = 32
local MAX_TOOL_ID_LENGTH = 32
local MAX_TOOLS = 50
local MAX_TABLET_ID = 99 -- ids de Tábua aceitos no save (mesmo os que este servidor ainda não conhece)
local MAX_TROPHY_ID_LENGTH = 32
local MAX_TROPHIES = 50
local MAX_MISSION_STEP = 1000
local MAX_MISSION_TASKS = 16 -- itens de uma lista guardados no save
local MAX_DEF_ID_LENGTH = 64 -- defId salvo maior que isto é lixo (os ids do catálogo são curtos)

function PlayerSchema.newCharacter(classId: string): Character
	return {
		classId = classId,
		level = 1,
		xp = 0,
		unspentPoints = 0,
		attributes = Formulas.emptyAttributes(),
		equipped = {},
	}
end

-- Perfil padrão SEM a arma inicial (base do reconcile: dar a arma é decisão do próprio reconcile).
local function baseProfile(): Profile
	return {
		schemaVersion = PlayerSchema.VERSION,
		gold = 0,
		inventory = {},
		activeSlot = 1,
		characters = { PlayerSchema.newCharacter(Classes.defaultClassId) },
		classChosen = false,
		gear = {},
		nextGearId = 1,
		gems = {},
		removers = {},
		towers = {},
		chapters = {},
		chaptersSeen = {},
		missions = {},
		tools = {},
		tablets = {},
		trophies = {},
		session = nil,
	}
end

-- Põe `id` numa lista de ids em ordem crescente, sem repetir. Devolve false se ele já estava lá.
local function insertSorted(list: { number }, id: number): boolean
	if table.find(list, id) then
		return false
	end
	table.insert(list, id)
	table.sort(list)
	return true
end

-- A conta já liberou esta torre (chave ou missão)?
function PlayerSchema.hasTowerAccess(profile: Profile, towerId: number): boolean
	return table.find(profile.towers, towerId) ~= nil
end

-- Libera a torre para a conta. Devolve false se ela já estava liberada.
function PlayerSchema.unlockTower(profile: Profile, towerId: number): boolean
	return insertSorted(profile.towers, towerId)
end

-- SÓ TESTES: tira o acesso. Devolve false se a torre não estava liberada.
function PlayerSchema.lockTower(profile: Profile, towerId: number): boolean
	local index = table.find(profile.towers, towerId)
	if not index then
		return false
	end
	table.remove(profile.towers, index)
	return true
end

-- A conta comprou esta ferramenta?
function PlayerSchema.hasTool(profile: Profile, toolId: string): boolean
	return table.find(profile.tools, toolId) ~= nil
end

-- Dá a ferramenta para a conta. Devolve false se ela já tinha.
function PlayerSchema.addTool(profile: Profile, toolId: string): boolean
	if table.find(profile.tools, toolId) then
		return false
	end
	table.insert(profile.tools, toolId)
	return true
end

-- SÓ TESTES: tira a ferramenta. Devolve false se a conta não tinha.
function PlayerSchema.removeTool(profile: Profile, toolId: string): boolean
	local index = table.find(profile.tools, toolId)
	if not index then
		return false
	end
	table.remove(profile.tools, index)
	return true
end

-- A conta tem este troféu?
function PlayerSchema.hasTrophy(profile: Profile, trophyId: string): boolean
	return table.find(profile.trophies, trophyId) ~= nil
end

-- Guarda o troféu. Devolve false se a conta já tinha (ou o id é inválido).
function PlayerSchema.addTrophy(profile: Profile, trophyId: string): boolean
	if #trophyId == 0 or #trophyId > MAX_TROPHY_ID_LENGTH or table.find(profile.trophies, trophyId) then
		return false
	end
	table.insert(profile.trophies, trophyId)
	return true
end

-- SÓ TESTES: tira o troféu. Devolve false se a conta não tinha.
function PlayerSchema.removeTrophy(profile: Profile, trophyId: string): boolean
	local index = table.find(profile.trophies, trophyId)
	if not index then
		return false
	end
	table.remove(profile.trophies, index)
	return true
end

-- A conta já achou esta Tábua dos Poceiros?
function PlayerSchema.hasTablet(profile: Profile, tabletId: number): boolean
	return table.find(profile.tablets, tabletId) ~= nil
end

-- Guarda a Tábua achada. Devolve false se a conta já tinha (ou o id é inválido).
function PlayerSchema.addTablet(profile: Profile, tabletId: number): boolean
	if tabletId < 1 or tabletId > MAX_TABLET_ID or tabletId % 1 ~= 0 then
		return false
	end
	return insertSorted(profile.tablets, tabletId)
end

-- SÓ TESTES: esquece a Tábua. Devolve false se a conta não tinha.
function PlayerSchema.removeTablet(profile: Profile, tabletId: number): boolean
	local index = table.find(profile.tablets, tabletId)
	if not index then
		return false
	end
	table.remove(profile.tablets, index)
	return true
end

-- Libera um capítulo das Crônicas. Devolve false se ele já estava liberado.
function PlayerSchema.unlockChapter(profile: Profile, chapterId: number): boolean
	return insertSorted(profile.chapters, chapterId)
end

-- Marca um capítulo LIBERADO como ouvido. Devolve false se ele não está liberado ou já tinha sido ouvido.
function PlayerSchema.markChapterSeen(profile: Profile, chapterId: number): boolean
	if not table.find(profile.chapters, chapterId) then
		return false
	end
	return insertSorted(profile.chaptersSeen, chapterId)
end

-- Chaves das pilhas no save. Texto também nos Removedores: uma tabela com chaves numéricas 1..n viraria lista no
-- JSON do DataStore (e um buraco na lista mudaria o formato).
function PlayerSchema.gemKey(attribute: Types.GemAttribute, level: number): string
	return `{attribute}:{level}`
end

function PlayerSchema.removerKey(level: number): string
	return tostring(level)
end

-- ===== Equipamento: consultas e alterações (puras, sem yield e sem Random: valem dentro do UpdateAsync) =====

local function indexOfGear(profile: Profile, id: number): number?
	for index, piece in profile.gear do
		if piece.id == id then
			return index
		end
	end
	return nil
end

function PlayerSchema.findGear(profile: Profile, id: number): Types.OwnedGear?
	local index = indexOfGear(profile, id)
	return if index then profile.gear[index] else nil
end

-- Def do catálogo de uma peça; nil se a peça for inerte (defId fora do catálogo).
function PlayerSchema.defOf(piece: Types.OwnedGear): Types.GearDef?
	return Gear.byId[piece.defId]
end

-- Qual personagem (índice) equipa a peça, e em que slot. Nil = está no baú (ou é inerte).
function PlayerSchema.ownerOf(profile: Profile, id: number): (number?, Types.EquipSlot?)
	for index, character in profile.characters do
		-- Pela lista fixa de slots, com o tipo anotado (sem anotação o verificador alarga o slot para `string`).
		for _, slot: Types.EquipSlot in Gear.slots do
			if character.equipped[slot] == id then
				return index, slot
			end
		end
	end
	return nil, nil
end

function PlayerSchema.equippedIds(profile: Profile): { [number]: boolean }
	local used: { [number]: boolean } = {}
	for _, character in profile.characters do
		for _, equippedId in character.equipped do
			used[equippedId] = true
		end
	end
	return used
end

-- Espaços ocupados no baú: as peças do catálogo que nenhum personagem equipa + 1 por pilha de gema ou de
-- Removedor (decisão do designer: gemas e Removedores ficam no baú de 50; cada tipo empilha).
function PlayerSchema.chestCount(profile: Profile): number
	local used = PlayerSchema.equippedIds(profile)
	local count = 0
	for _, piece in profile.gear do
		if not used[piece.id] and Gear.byId[piece.defId] ~= nil then
			count += 1
		end
	end
	for _, amount in profile.gems do
		if amount > 0 then
			count += 1
		end
	end
	for _, amount in profile.removers do
		if amount > 0 then
			count += 1
		end
	end
	return count
end

-- ===== Gemas e Removedores no baú (puras; o GemService confere e cobra o Gold) =====

function PlayerSchema.gemCount(profile: Profile, attribute: Types.GemAttribute, level: number): number
	return profile.gems[PlayerSchema.gemKey(attribute, level)] or 0
end

function PlayerSchema.removerCount(profile: Profile, level: number): number
	return profile.removers[PlayerSchema.removerKey(level)] or 0
end

-- Soma `delta` numa pilha; pilha zerada some (libera o espaço do baú).
local function changeStack(stacks: { [string]: number }, key: string, delta: number)
	local amount = (stacks[key] or 0) + delta
	if amount > 0 then
		stacks[key] = amount
	else
		stacks[key] = nil
	end
end

-- Cabe mais `amount` numa pilha que hoje tem `current`? Pilha nova ocupa 1 espaço do baú; `freed` = espaços que a
-- mesma operação libera antes (ex.: a extração gasta o último Removedor de uma pilha).
local function canStore(profile: Profile, current: number, amount: number, freed: number): StoreOutcome
	if current + amount > Gems.stackMax then
		return "StackFull"
	end
	if current == 0 and PlayerSchema.chestCount(profile) - freed + 1 > Gear.chestCapacity then
		return "ChestFull"
	end
	return "Stored"
end

-- Guarda gemas no baú (compra na loja, testes). Não guarda nada se não couber.
function PlayerSchema.storeGems(
	profile: Profile,
	attribute: Types.GemAttribute,
	level: number,
	amount: number
): StoreOutcome
	local outcome: StoreOutcome = canStore(profile, PlayerSchema.gemCount(profile, attribute, level), amount, 0)
	if outcome == "Stored" then
		changeStack(profile.gems, PlayerSchema.gemKey(attribute, level), amount)
	end
	return outcome
end

function PlayerSchema.storeRemovers(profile: Profile, level: number, amount: number): StoreOutcome
	local outcome: StoreOutcome = canStore(profile, PlayerSchema.removerCount(profile, level), amount, 0)
	if outcome == "Stored" then
		changeStack(profile.removers, PlayerSchema.removerKey(level), amount)
	end
	return outcome
end

-- Tira `amount` de uma pilha do baú (venda na loja, destruir a pilha). Não tira nada se não houver o bastante.
function PlayerSchema.takeGems(
	profile: Profile,
	attribute: Types.GemAttribute,
	level: number,
	amount: number
): TakeOutcome
	if amount < 1 or PlayerSchema.gemCount(profile, attribute, level) < amount then
		return "NotEnough"
	end
	changeStack(profile.gems, PlayerSchema.gemKey(attribute, level), -amount)
	return "Taken"
end

function PlayerSchema.takeRemovers(profile: Profile, level: number, amount: number): TakeOutcome
	if amount < 1 or PlayerSchema.removerCount(profile, level) < amount then
		return "NotEnough"
	end
	changeStack(profile.removers, PlayerSchema.removerKey(level), -amount)
	return "Taken"
end

-- Encaixa uma gema do baú na peça `id` (equipada ou não). 1 gema por peça: para trocar, extraia antes.
function PlayerSchema.socketGem(
	profile: Profile,
	id: number,
	attribute: Types.GemAttribute,
	level: number
): SocketOutcome
	local piece = PlayerSchema.findGear(profile, id)
	if piece == nil or Gear.byId[piece.defId] == nil then
		return "NotFound"
	end
	if piece.gem ~= nil then
		return "HasGem"
	end
	if PlayerSchema.gemCount(profile, attribute, level) <= 0 then
		return "NoGem"
	end
	changeStack(profile.gems, PlayerSchema.gemKey(attribute, level), -1)
	piece.gem = { attribute = attribute, level = level }
	return "Socketed"
end

-- Tira a gema da peça `id`: gasta 1 Removedor do nível da gema, que volta INTEIRA para o baú. Devolve a gema.
function PlayerSchema.extractGem(profile: Profile, id: number): (ExtractOutcome, Types.Gem?)
	local piece = PlayerSchema.findGear(profile, id)
	if piece == nil or Gear.byId[piece.defId] == nil then
		return "NotFound", nil
	end
	local gem = piece.gem
	if gem == nil then
		return "Empty", nil
	end
	local removers = PlayerSchema.removerCount(profile, gem.level)
	if removers <= 0 then
		return "NoRemover", nil
	end
	local freed = if removers == 1 then 1 else 0
	local outcome = canStore(profile, PlayerSchema.gemCount(profile, gem.attribute, gem.level), 1, freed)
	if outcome == "ChestFull" then
		return "ChestFull", nil
	elseif outcome == "StackFull" then
		return "StackFull", nil
	end
	changeStack(profile.removers, PlayerSchema.removerKey(gem.level), -1)
	changeStack(profile.gems, PlayerSchema.gemKey(gem.attribute, gem.level), 1)
	piece.gem = nil
	return "Extracted", gem
end

-- Funde 3 gemas iguais do baú em 1 do nível seguinte (mesmo atributo). Só os níveis com custo em Balance/Gems.
function PlayerSchema.fuseGems(profile: Profile, attribute: Types.GemAttribute, level: number): FuseOutcome
	if Gems.fuseCost[level] == nil then
		return "CannotFuse"
	end
	local have = PlayerSchema.gemCount(profile, attribute, level)
	if have < Gems.fuseCount then
		return "NotEnough"
	end
	local freed = if have == Gems.fuseCount then 1 else 0
	local outcome = canStore(profile, PlayerSchema.gemCount(profile, attribute, level + 1), 1, freed)
	if outcome == "ChestFull" then
		return "ChestFull"
	elseif outcome == "StackFull" then
		return "StackFull"
	end
	changeStack(profile.gems, PlayerSchema.gemKey(attribute, level), -Gems.fuseCount)
	changeStack(profile.gems, PlayerSchema.gemKey(attribute, level + 1), 1)
	return "Fused"
end

-- Cria uma peça nova na conta (vai para o baú). Quem chama decide o que fazer com o baú cheio (GearService).
function PlayerSchema.addGear(profile: Profile, defId: string, rarity: Types.Rarity): Types.OwnedGear
	assert(Gear.byId[defId] ~= nil, `PlayerSchema.addGear: peça desconhecida {defId}`)
	local id = profile.nextGearId
	assert(Formulas.parseGearId(id) ~= nil, `PlayerSchema.addGear: nextGearId inválido ({id})`)
	local piece: Types.OwnedGear = { id = id, defId = defId, rarity = rarity, enhance = 0 }
	table.insert(profile.gear, piece)
	profile.nextGearId = id + 1
	return piece
end

-- Dá e equipa a arma inicial da classe, se o slot de arma estiver vazio. Devolve se deu.
function PlayerSchema.grantStartingGear(profile: Profile, character: Character): boolean
	local defId = Gear.startingWeapon[character.classId]
	if defId == nil or character.equipped[WEAPON_SLOT] ~= nil then
		return false
	end
	local piece = PlayerSchema.addGear(profile, defId, "Common")
	character.equipped[WEAPON_SLOT] = piece.id
	return true
end

-- Equipa a peça `id` no personagem `charIndex`. Valida tudo antes de alterar qualquer coisa.
-- A peça que estava no slot volta para o baú; a que vem de outro personagem sai dele (GDD > Dono).
function PlayerSchema.equip(profile: Profile, charIndex: number, id: number): EquipOutcome
	local character = profile.characters[charIndex]
	local piece = PlayerSchema.findGear(profile, id)
	local def = if piece then Gear.byId[piece.defId] else nil
	if character == nil or def == nil then
		return "NotFound"
	end
	if def.classId ~= nil and def.classId ~= character.classId then
		return "WrongClass"
	end
	if character.level < def.minLevel then
		return "LowLevel"
	end
	local slot: Types.EquipSlot = def.slot
	if character.equipped[slot] == id then
		return "AlreadyEquipped"
	end
	local ownerIndex: number?, ownerSlot: Types.EquipSlot? = PlayerSchema.ownerOf(profile, id)
	-- O slot de arma nunca fica vazio: não dá para tirar a arma que OUTRO personagem está usando.
	if ownerIndex ~= nil and ownerIndex ~= charIndex and ownerSlot == WEAPON_SLOT then
		return "OtherCharacterWeapon"
	end
	-- Baú: entra a peça que sai deste slot; sai a peça, se ela estava no baú. Troca simples não muda a contagem.
	local delta = (if character.equipped[slot] ~= nil then 1 else 0) - (if ownerIndex == nil then 1 else 0)
	if delta > 0 and PlayerSchema.chestCount(profile) + delta > Gear.chestCapacity then
		return "ChestFull"
	end
	if ownerIndex ~= nil and ownerSlot ~= nil then
		profile.characters[ownerIndex].equipped[ownerSlot] = nil
	end
	character.equipped[slot] = id
	return "Equipped"
end

-- Tira a peça do slot (vai para o baú). A arma não pode ser tirada, só trocada (decisão do designer).
function PlayerSchema.unequip(profile: Profile, charIndex: number, slot: Types.EquipSlot): UnequipOutcome
	local character = profile.characters[charIndex]
	if character == nil or character.equipped[slot] == nil then
		return "Empty"
	end
	if slot == WEAPON_SLOT then
		return "WeaponLocked"
	end
	if PlayerSchema.chestCount(profile) >= Gear.chestCapacity then
		return "ChestFull"
	end
	character.equipped[slot] = nil
	return "Unequipped"
end

-- Tira uma peça do BAÚ da conta (venda). Peça equipada, com gema ou inerte não sai (decisão do designer: a gema é
-- extraída antes, com Removedor). A fortalecida sai (o preço dela é do GearService). Devolve a peça removida.
function PlayerSchema.sell(profile: Profile, id: number): (SellOutcome, Types.OwnedGear?)
	local index = indexOfGear(profile, id)
	if index == nil then
		return "NotFound", nil
	end
	local piece = profile.gear[index]
	if Gear.byId[piece.defId] == nil then
		return "NotFound", nil
	end
	if PlayerSchema.ownerOf(profile, id) ~= nil then
		return "InUse", nil
	end
	if piece.gem ~= nil then
		return "HasGem", nil
	end
	table.remove(profile.gear, index)
	return "Sold", piece
end

-- Destrói uma peça do BAÚ (arrastada para fora da mochila; decisão do designer). A fortalecida pode; equipada, com
-- gema (extraia antes) ou inerte não. Devolve a peça removida.
-- Troca o fortalecimento das peças `fromId` e `toId` (decisão do designer: os níveis trocam de lugar; nada se
-- perde). Peças de qualquer personagem da conta ou do baú; a gema de cada uma fica onde está. O Gold é do GearService.
function PlayerSchema.transferEnhance(profile: Profile, fromId: number, toId: number): TransferOutcome
	if fromId == toId then
		return "SamePiece"
	end
	local from = PlayerSchema.findGear(profile, fromId)
	local to = PlayerSchema.findGear(profile, toId)
	local defFrom = if from then Gear.byId[from.defId] else nil
	local defTo = if to then Gear.byId[to.defId] else nil
	if not from or not to or not defFrom or not defTo then
		return "NotFound"
	end
	if Formulas.transferCheck(defFrom, from.enhance, defTo, to.enhance) ~= "Ok" then
		return "Blocked"
	end
	from.enhance, to.enhance = to.enhance, from.enhance
	return "Transferred"
end

function PlayerSchema.destroyGear(profile: Profile, id: number): (DestroyOutcome, Types.OwnedGear?)
	local index = indexOfGear(profile, id)
	if index == nil then
		return "NotFound", nil
	end
	local piece = profile.gear[index]
	if Gear.byId[piece.defId] == nil then
		return "NotFound", nil
	end
	if PlayerSchema.ownerOf(profile, id) ~= nil then
		return "InUse", nil
	end
	if piece.gem ~= nil then
		return "HasGem", nil
	end
	table.remove(profile.gear, index)
	return "Destroyed", piece
end

-- ===== Personagens (GDD > Tela de personagem; puras: o CharacterService confere lobby, pedido e mensagens) =====

-- O personagem ainda está como nasceu: nível 1 sem XP, sem pontos e só com a arma inicial Comum +0 sem gema. Só um
-- personagem assim pode trocar de classe na escolha da 1ª vez (nada se perde).
function PlayerSchema.isPristine(profile: Profile, index: number): boolean
	local character = profile.characters[index]
	if character == nil or character.level ~= 1 or character.xp ~= 0 or character.unspentPoints ~= 0 then
		return false
	end
	for _, name in Formulas.attributeNames() do
		if character.attributes[name] ~= 0 then
			return false
		end
	end
	for _, slot: Types.EquipSlot in Gear.slots do
		local id = character.equipped[slot]
		if id ~= nil then
			local piece = PlayerSchema.findGear(profile, id)
			if
				slot ~= WEAPON_SLOT
				or piece == nil
				or piece.defId ~= Gear.startingWeapon[character.classId]
				or piece.rarity ~= "Common"
				or piece.enhance ~= 0
				or piece.gem ~= nil
			then
				return false
			end
		end
	end
	return true
end

-- Cria um personagem numa vaga livre, com a arma inicial da classe equipada (não ocupa espaço do baú). Devolve a vaga.
function PlayerSchema.createCharacter(profile: Profile, classId: string): (CreateOutcome, number?)
	if Classes.byId[classId] == nil then
		return "UnknownClass", nil
	end
	if #profile.characters >= Classes.maxCharacters then
		return "Full", nil
	end
	local character = PlayerSchema.newCharacter(classId)
	table.insert(profile.characters, character)
	PlayerSchema.grantStartingGear(profile, character)
	return "Created", #profile.characters
end

-- Escolha da 1ª vez: troca a classe de um personagem que ainda está como nasceu (isPristine). A arma inicial dele sai
-- da conta (ninguém chegou a usá-la) e entra a da classe nova. Devolve se trocou.
function PlayerSchema.replaceStarter(profile: Profile, index: number, classId: string): boolean
	if Classes.byId[classId] == nil or not PlayerSchema.isPristine(profile, index) then
		return false
	end
	local old = profile.characters[index]
	local weaponId = old.equipped[WEAPON_SLOT]
	local character = PlayerSchema.newCharacter(classId)
	profile.characters[index] = character
	if weaponId ~= nil then
		local gearIndex = indexOfGear(profile, weaponId)
		if gearIndex ~= nil then
			table.remove(profile.gear, gearIndex)
		end
	end
	PlayerSchema.grantStartingGear(profile, character)
	return true
end

-- Espaços do baú que o personagem `index` liberaria se fosse apagado (peças equipadas dele que estão no catálogo).
function PlayerSchema.equippedCount(profile: Profile, index: number): number
	local character = profile.characters[index]
	local count = 0
	if character then
		for _, slot: Types.EquipSlot in Gear.slots do
			local id = character.equipped[slot]
			local piece = if id ~= nil then PlayerSchema.findGear(profile, id) else nil
			if piece and Gear.byId[piece.defId] ~= nil then
				count += 1
			end
		end
	end
	return count
end

-- Apaga o personagem da vaga `index` (não o ativo). As peças que ele usava voltam ao baú: só apaga se couberem
-- (o segundo valor é quantos espaços faltam). O ativo continua o mesmo personagem (a vaga dele pode mudar de número).
function PlayerSchema.deleteCharacter(profile: Profile, index: number): (DeleteOutcome, number)
	if profile.characters[index] == nil then
		return "NotFound", 0
	end
	if index == profile.activeSlot then
		return "Active", 0
	end
	local missing = PlayerSchema.chestCount(profile) + PlayerSchema.equippedCount(profile, index) - Gear.chestCapacity
	if missing > 0 then
		return "ChestFull", missing
	end
	table.remove(profile.characters, index)
	if index < profile.activeSlot then
		profile.activeSlot -= 1
	end
	return "Deleted", 0
end

function PlayerSchema.newProfile(): Profile
	local profile = baseProfile()
	for _, character in profile.characters do
		PlayerSchema.grantStartingGear(profile, character)
	end
	return profile
end

local function wholeNumber(value: unknown, minimum: number, maximum: number, default: number): number
	if typeof(value) ~= "number" or value ~= value then -- value ~= value: NaN
		return default
	end
	return math.clamp(math.floor(value), minimum, maximum)
end

local function reconcileCharacter(raw: unknown): Character
	local character = PlayerSchema.newCharacter(Classes.defaultClassId)
	if typeof(raw) ~= "table" then
		return character
	end
	local data = raw :: { [string]: unknown }
	local classId = data.classId
	if typeof(classId) == "string" and Classes.byId[classId] then
		character.classId = classId
	end
	character.level = wholeNumber(data.level, 1, Progression.maxLevel, 1)
	character.xp = wholeNumber(data.xp, 0, math.huge, 0)
	character.unspentPoints = wholeNumber(data.unspentPoints, 0, math.huge, 0)
	local attributes = data.attributes
	if typeof(attributes) == "table" then
		local values = attributes :: { [string]: unknown }
		for _, name in Formulas.attributeNames() do
			character.attributes[name] = wholeNumber(values[name], 0, math.huge, 0)
		end
	end
	return character
end

-- Equipamento salvo (v4+). Lê na ordem da lista (determinístico: o UpdateAsync pode rodar o callback mais de uma
-- vez). Descarta só o que é lixo (id inválido ou repetido, raridade inválida); peça fora do catálogo fica inerte.
local function reconcileGear(data: { [string]: unknown }, profile: Profile, rawCharacters: { unknown })
	local byId: { [number]: Types.OwnedGear } = {}
	local maxId = 0
	local dropped = 0
	local droppedGems = 0
	if typeof(data.gear) == "table" then
		local rawGear = data.gear :: { unknown }
		for i = 1, #rawGear do
			local rawPiece = rawGear[i]
			local id: number? = nil
			local rarity: Types.Rarity? = nil
			local defId: string? = nil
			if typeof(rawPiece) == "table" then
				local p = rawPiece :: { [string]: unknown }
				id = Formulas.parseGearId(p.id)
				rarity = Formulas.parseRarity(p.rarity)
				local rawDefId = p.defId
				if typeof(rawDefId) == "string" and #rawDefId > 0 and #rawDefId <= MAX_DEF_ID_LENGTH then
					defId = rawDefId
				end
			end
			if id ~= nil and rarity ~= nil and defId ~= nil and byId[id] == nil then
				local p = rawPiece :: { [string]: unknown }
				-- Fortalecimento (v5+): ausente (migração da v4) ou inválido = +0.
				local enhance = wholeNumber(p.enhance, 0, Forge.maxEnhance, 0)
				-- Gema encaixada (v6+): ausente = sem gema; inválida (lixo) é descartada com aviso.
				local gem = Formulas.parseGem(p.gem)
				if p.gem ~= nil and gem == nil then
					droppedGems += 1
				end
				local piece: Types.OwnedGear = { id = id, defId = defId, rarity = rarity, enhance = enhance, gem = gem }
				table.insert(profile.gear, piece)
				byId[id] = piece
				maxId = math.max(maxId, id)
			else
				dropped += 1
			end
		end
	end
	if dropped > 0 then
		warn(`[Save] {dropped} peça(s) de equipamento inválida(s) descartada(s) ao carregar`)
	end
	if droppedGems > 0 then
		warn(`[Save] {droppedGems} gema(s) encaixada(s) inválida(s) descartada(s) ao carregar`)
	end
	profile.nextGearId = math.max(Formulas.parseGearId(data.nextGearId) or 1, maxId + 1)

	-- Slots de cada personagem, na ordem fixa dos slots. Só fica a referência válida: peça existente e do catálogo,
	-- do slot certo, da classe certa (armas) e ainda não usada por outro personagem (o primeiro fica com ela).
	local claimed: { [number]: boolean } = {}
	for index, character in profile.characters do
		local rawCharacter = rawCharacters[index]
		local rawEquipped: { [string]: unknown } = {}
		if typeof(rawCharacter) == "table" then
			local equippedValue = (rawCharacter :: { [string]: unknown }).equipped
			if typeof(equippedValue) == "table" then
				rawEquipped = equippedValue :: { [string]: unknown }
			end
		end
		for _, slot: Types.EquipSlot in Gear.slots do
			local id = Formulas.parseGearId(rawEquipped[slot])
			local piece = if id ~= nil then byId[id] else nil
			local def = if piece then Gear.byId[piece.defId] else nil
			if
				id ~= nil
				and def ~= nil
				and not claimed[id]
				and def.slot == slot
				and (def.classId == nil or def.classId == character.classId)
			then
				character.equipped[slot] = id
				claimed[id] = true
			end
		end
	end

	-- Arma nunca vazia. Dados corrompidos: equipa a primeira arma da classe que estiver no baú. Sem nenhuma (ou na
	-- migração da v3, sem peças), dá a arma inicial da classe.
	for _, character in profile.characters do
		if character.equipped[WEAPON_SLOT] == nil then
			for _, piece in profile.gear do
				local def = Gear.byId[piece.defId]
				if
					def ~= nil
					and not claimed[piece.id]
					and def.slot == WEAPON_SLOT
					and def.classId == character.classId
				then
					character.equipped[WEAPON_SLOT] = piece.id
					claimed[piece.id] = true
					break
				end
			end
		end
		if PlayerSchema.grantStartingGear(profile, character) then
			-- A arma recém-dada é deste personagem: o próximo não pode "achá-la" no baú.
			claimed[character.equipped[WEAPON_SLOT] :: number] = true
		end
	end
end

-- Valida e MIGRA o que veio do DataStore para a versão atual. Nunca falha: campos ausentes ou inválidos recebem o
-- valor padrão. `raw` nil = jogador novo.
-- Migração v11 -> v12 do Caminho de Cristal. Antes eram 14 etapas em ordem (números só aqui): 1 Observador, 2 Ariadne,
-- 3 vencer o Fornax 4 vezes, 4 Ariadne, 5 derrotar 200 mobs, 6 Tanu, 7 vender 2 peças, 8 Brokk, 9 fortalecer até +3,
-- 10 Ariadne, 11 vencer sem perder vida, 12 Ariadne, 13 juntar 5 Fragmentos, 14 Ariadne (a chave). Agora: 1 Observador,
-- 2 Ariadne, 3 a lista, 4 Ariadne. Etapa antiga já cumprida = item cheio; vitórias e Fragmentos viram um item só
-- (somados e limitados ao alvo novo).
local function migrateCrystalPath(old: MissionProgress): MissionProgress
	local def = Missions.byId.CrystalPath
	local listIndex = 0
	for index, step in def.steps do
		if step.kind == "List" then
			listIndex = index
		end
	end
	if listIndex == 0 then
		return old
	end
	if old.done then
		return { step = #def.steps, count = 0, done = true, tasks = {} }
	elseif old.step <= 2 then
		return { step = old.step, count = old.count, done = false, tasks = {} }
	elseif old.step >= 14 then
		return { step = listIndex + 1, count = 0, done = false, tasks = {} }
	end
	local s, c = old.step, old.count
	local credit: { [string]: number? } = {
		Fragments = if s == 3 then c else 4 + (if s == 13 then c else 0),
		Mobs = if s < 5 then 0 elseif s == 5 then c else math.huge,
		Sell = if s <= 6 then nil elseif s == 7 then c else math.huge,
		Forge = if s <= 8 then nil elseif s == 9 then c else math.huge,
		Flawless = if s <= 11 then 0 else math.huge,
	}
	local tasks: { [string]: number } = {}
	local items = def.steps[listIndex].tasks
	if items then
		for _, item in items do
			local value = credit[item.id]
			if value ~= nil then
				tasks[item.id] = math.min(value, item.target)
			end
		end
	end
	return { step = listIndex, count = 0, done = false, tasks = tasks }
end

function PlayerSchema.reconcile(raw: unknown): Profile
	if typeof(raw) ~= "table" then
		return PlayerSchema.newProfile()
	end
	local data = raw :: { [string]: unknown }
	local profile = baseProfile()

	local rawCharacters: { unknown } = {}
	if typeof(data.characters) == "table" then
		rawCharacters = data.characters :: { unknown }
	end
	local list: { Character } = {}
	local listRaw: { unknown } = {} -- personagem cru de cada item de `list` (mesmo índice), para ler o equipamento
	for _, rawCharacter in rawCharacters do
		table.insert(list, reconcileCharacter(rawCharacter))
		table.insert(listRaw, rawCharacter)
	end
	if #list > 0 then
		profile.characters = list
	end
	profile.activeSlot = wholeNumber(data.activeSlot, 1, #profile.characters, 1)

	-- Gold da conta. Migração v1 -> v2: o Gold estava em cada personagem; soma tudo no cofre da conta.
	local version = wholeNumber(data.schemaVersion, 0, math.huge, 1)
	if version < 2 then
		local total = 0
		for _, rawCharacter in rawCharacters do
			if typeof(rawCharacter) == "table" then
				total += wholeNumber((rawCharacter :: { [string]: unknown }).gold, 0, math.huge, 0)
			end
		end
		profile.gold = total
	else
		profile.gold = wholeNumber(data.gold, 0, math.huge, 0)
	end

	-- Inventário (v3+). Só itens que existem na loja, com a quantidade limitada ao máximo permitido.
	if typeof(data.inventory) == "table" then
		local rawInventory = data.inventory :: { [string]: unknown }
		for itemId, def in Shop.items do
			local count = wholeNumber(rawInventory[itemId], 0, def.maxOwned, 0)
			if count > 0 then
				profile.inventory[itemId] = count
			end
		end
	end

	-- Equipamento (v4+). Na migração da v3 (sem `gear`), cada personagem só recebe a arma inicial.
	reconcileGear(data, profile, listRaw)

	-- Gemas e Removedores do baú (v6+). Só tipos e níveis que existem, com a quantidade limitada à pilha. Na
	-- migração da v5 (sem os campos), o baú fica sem gemas.
	if typeof(data.gems) == "table" then
		local rawGems = data.gems :: { [string]: unknown }
		for _, attribute: Types.GemAttribute in Gems.attributes do
			for level = 1, Gems.maxLevel do
				local key = PlayerSchema.gemKey(attribute, level)
				local count = wholeNumber(rawGems[key], 0, Gems.stackMax, 0)
				if count > 0 then
					profile.gems[key] = count
				end
			end
		end
	end
	if typeof(data.removers) == "table" then
		local rawRemovers = data.removers :: { [string]: unknown }
		for level = 1, Gems.maxLevel do
			local key = PlayerSchema.removerKey(level)
			local count = wholeNumber(rawRemovers[key], 0, Gems.stackMax, 0)
			if count > 0 then
				profile.removers[key] = count
			end
		end
	end

	-- Torres liberadas (v7+). Só ids inteiros de 2 a 99, sem repetir; na migração da v6 (sem o campo), nenhuma.
	if typeof(data.towers) == "table" then
		local rawTowers = data.towers :: { unknown }
		for i = 1, #rawTowers do
			local id = rawTowers[i]
			if typeof(id) == "number" and id == math.floor(id) and id >= 2 and id <= MAX_TOWER_ID then
				PlayerSchema.unlockTower(profile, id)
			end
		end
	end

	-- Capítulos (v8+). Ids inteiros de 1 a 99; os ouvidos só valem se estiverem liberados.
	local function readIds(value: unknown, maximum: number): { number }
		local ids: { number } = {}
		if typeof(value) == "table" then
			local rawIds = value :: { unknown }
			for i = 1, #rawIds do
				local id = rawIds[i]
				if typeof(id) == "number" and id == math.floor(id) and id >= 1 and id <= maximum then
					insertSorted(ids, id)
				end
			end
		end
		return ids
	end
	profile.chapters = readIds(data.chapters, MAX_CHAPTER_ID)
	for _, id in readIds(data.chaptersSeen, MAX_CHAPTER_ID) do
		PlayerSchema.markChapterSeen(profile, id)
	end

	-- Missões (v8+). Id texto curto; etapa e contador inteiros; ids desconhecidos ficam (missão nova não pede versão).
	if typeof(data.missions) == "table" then
		for missionId, rawProgress in data.missions :: { [unknown]: unknown } do
			if
				typeof(missionId) == "string"
				and #missionId > 0
				and #missionId <= MAX_MISSION_ID_LENGTH
				and typeof(rawProgress) == "table"
			then
				local progress = rawProgress :: { [string]: unknown }
				local tasks: { [string]: number } = {}
				if typeof(progress.tasks) == "table" then
					local kept = 0
					for taskId, rawCount in progress.tasks :: { [unknown]: unknown } do
						if
							kept < MAX_MISSION_TASKS
							and typeof(taskId) == "string"
							and #taskId > 0
							and #taskId <= Missions.maxTaskIdLength
						then
							tasks[taskId] = wholeNumber(rawCount, 0, math.huge, 0)
							kept += 1
						end
					end
				end
				local entry: MissionProgress = {
					step = wholeNumber(progress.step, 1, MAX_MISSION_STEP, 1),
					count = wholeNumber(progress.count, 0, math.huge, 0),
					done = progress.done == true,
					tasks = tasks,
				}
				profile.missions[missionId] = if version < 12 and missionId == "CrystalPath"
					then migrateCrystalPath(entry)
					else entry
			end
		end
	end

	-- Ferramentas (v9+). Ids de texto curtos, sem repetir; na migração da v8 (sem o campo), nenhuma.
	if typeof(data.tools) == "table" then
		local rawTools = data.tools :: { unknown }
		for i = 1, math.min(#rawTools, MAX_TOOLS) do
			local id = rawTools[i]
			if typeof(id) == "string" and #id > 0 and #id <= MAX_TOOL_ID_LENGTH then
				PlayerSchema.addTool(profile, id)
			end
		end
	end

	-- Tábuas dos Poceiros (v10+). Ids inteiros de 1 a 99; na migração da v9 (sem o campo), nenhuma.
	profile.tablets = readIds(data.tablets, MAX_TABLET_ID)

	-- Troféus (v11+). Ids de texto curtos, sem repetir; na migração da v10 (sem o campo), nenhum.
	if typeof(data.trophies) == "table" then
		local rawTrophies = data.trophies :: { unknown }
		for i = 1, math.min(#rawTrophies, MAX_TROPHIES) do
			local id = rawTrophies[i]
			if typeof(id) == "string" then
				PlayerSchema.addTrophy(profile, id)
			end
		end
	end

	-- Escolha da classe (v13+). Quem já jogava antes da tela de personagem continua com o personagem que tinha.
	profile.classChosen = if typeof(data.classChosen) == "boolean" then data.classChosen else version < 13

	local session = data.session
	if typeof(session) == "table" then
		local s = session :: { [string]: unknown }
		if typeof(s.id) == "string" and typeof(s.time) == "number" then
			profile.session = { id = s.id, time = s.time }
		end
	end
	return profile
end

-- Cópia profunda (o que vai para o DataStore não pode ser alterado depois por quem continua jogando).
function PlayerSchema.deepCopy<T>(value: T): T
	if typeof(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value :: any do
		copy[key] = PlayerSchema.deepCopy(item)
	end
	return copy :: any
end

return table.freeze(PlayerSchema)
