--!strict
-- Missões da conta (GDD > Missão e história; etapas em Balance/Missions; progresso no save, PlayerSchema.missions).
-- - Começa na 1ª vitória da torre `startTower` (só se a conta ainda não tem o acesso à torre da recompensa).
-- - Uma etapa por vez, em ordem; o contador zera a cada etapa. Etapas que já estão cumpridas ao começar concluem na
--   hora (ex.: "Enhance" com uma peça +3 no baú; "Chapter" com o capítulo já ouvido).
-- - Etapa "List" (13/12, decisão do designer): os itens contam todos ao mesmo tempo, em qualquer ordem; a etapa acaba
--   quando o último item enche. Item com `unlockNpc` só começa a contar depois da conversa com esse NPC.
-- - Quem conta (decisões do designer): vitórias = quem tem direito ao prêmio do chefão (RunSessionService); mobs =
--   quem recebe o XP do mob (EnemyService), só dentro de uma run da torre da etapa; venda e fortalecimento = a conta.
-- - Fim: a última etapa é uma conversa (ex.: Ariadne forja a Chave de Cristal) e libera a torre (TowerService).
-- O progresso vai para Attributes do jogador (Keys.missionAttr e Keys.missionTaskAttr): o HUD e os "!" dos NPCs leem
-- dali.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local Missions = require(Shared.Balance.Missions)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local DataService = require(script.Parent.DataService)
local ProgressionService = require(script.Parent.ProgressionService)
local GearService = require(script.Parent.GearService)
local TowerService = require(script.Parent.TowerService)
local EnemyService = require(script.Parent.EnemyService)
local RunSessionService = require(script.Parent.RunSessionService)
local StoryService = require(script.Parent.StoryService)

local MissionService = {}

local NO_TASKS: { Missions.MissionTask } = {}

function MissionService.publish(player: Player)
	local profile = ProgressionService.getLoadedProfile(player)
	for _, def in Missions.list do
		local progress = if profile then profile.missions[def.id] else nil
		player:SetAttribute(Keys.missionAttr(def.id, "Step"), if progress then progress.step else nil)
		player:SetAttribute(Keys.missionAttr(def.id, "Count"), if progress then progress.count else nil)
		player:SetAttribute(Keys.missionAttr(def.id, "Done"), if progress then progress.done else nil)
		for index, step in def.steps do
			local current = progress ~= nil and not progress.done and progress.step == index
			for _, item in step.tasks or NO_TASKS do
				local count = if current and progress then progress.tasks[item.id] else nil
				player:SetAttribute(Keys.missionTaskAttr(def.id, item.id), count)
			end
		end
	end
end

local function bestEnhance(profile: PlayerSchema.Profile): number
	local best = 0
	for _, piece in profile.gear do
		if PlayerSchema.defOf(piece) ~= nil then
			best = math.max(best, piece.enhance)
		end
	end
	return best
end

local function currentStep(def: Missions.MissionDef, progress: PlayerSchema.MissionProgress): Missions.MissionStep?
	if progress.done then
		return nil
	end
	return def.steps[progress.step]
end

-- Começa a contar um item da lista (o fortalecimento já vale o que a conta tem).
local function startTask(
	profile: PlayerSchema.Profile,
	progress: PlayerSchema.MissionProgress,
	item: Missions.MissionTask
)
	progress.tasks[item.id] = if item.kind == "Enhance" then math.min(bestEnhance(profile), item.target) else 0
end

-- Todos os itens da lista estão liberados e cheios?
local function listDone(step: Missions.MissionStep, progress: PlayerSchema.MissionProgress): boolean
	for _, item in step.tasks or NO_TASKS do
		local count = progress.tasks[item.id]
		if count == nil or count < item.target then
			return false
		end
	end
	return true
end

-- Prepara a etapa atual: contador zerado (fortalecimento: o que a conta já tem); na lista, abre os itens que não
-- pedem conversa.
local function enterStep(
	profile: PlayerSchema.Profile,
	progress: PlayerSchema.MissionProgress,
	step: Missions.MissionStep
)
	progress.count = if step.kind == "Enhance" then math.min(bestEnhance(profile), step.target) else 0
	progress.tasks = {}
	for _, item in step.tasks or NO_TASKS do
		if item.unlockNpc == nil then
			startTask(profile, progress, item)
		end
	end
end

-- A etapa atual já está cumprida? (Ao começar uma etapa: o que o jogador já tem conta.)
local function alreadyMet(
	player: Player,
	profile: PlayerSchema.Profile,
	progress: PlayerSchema.MissionProgress,
	step: Missions.MissionStep
): boolean
	if step.kind == "Enhance" then
		return bestEnhance(profile) >= step.target
	elseif step.kind == "Chapter" then
		return step.chapter ~= nil and StoryService.hasHeard(player, step.chapter)
	elseif step.kind == "List" then
		return listDone(step, progress)
	end
	return false
end

-- Conclui a etapa atual e entra na próxima (e nas seguintes, se já estiverem cumpridas). Na última, a recompensa.
local function completeStep(player: Player, profile: PlayerSchema.Profile, def: Missions.MissionDef)
	local progress = profile.missions[def.id]
	if not progress or progress.done then
		return
	end
	while true do
		progress.step += 1
		local step = def.steps[progress.step]
		if not step then
			progress.done = true
			progress.step = #def.steps
			progress.count = 0
			progress.tasks = {}
			print(`[Missão] {player.Name} concluiu "{def.displayName}"`)
			TowerService.unlock(player, def.rewardTower, "Quest")
			break
		end
		enterStep(profile, progress, step)
		if not alreadyMet(player, profile, progress, step) then
			print(`[Missão] {player.Name}: "{def.displayName}" etapa {progress.step} ({step.objective})`)
			break
		end
	end
	MissionService.publish(player)
	DataService.requestSave(player)
end

-- O item aceita esta contagem? (Liberado, do mesmo tipo, da mesma torre ou de qualquer uma, e ainda não cheio.)
local function taskAccepts(
	progress: PlayerSchema.MissionProgress,
	item: Missions.MissionTask,
	kind: Missions.CountKind,
	towerId: number?
): boolean
	local count = progress.tasks[item.id]
	return count ~= nil
		and item.kind == kind
		and (item.towerId == nil or item.towerId == towerId)
		and count < item.target
end

-- Soma `amount` nas etapas (e itens de lista) atuais do tipo `kind` que aceitam esta torre (nil = qualquer). Conclui
-- ao chegar no alvo.
local function bump(player: Player, kind: Missions.CountKind, towerId: number?, amount: number)
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return
	end
	for _, def in Missions.list do
		local progress = profile.missions[def.id]
		local step = if progress then currentStep(def, progress) else nil
		if not progress or not step then
			continue
		end
		if step.kind == "List" then
			local changed, filled = false, false
			for _, item in step.tasks or NO_TASKS do
				if taskAccepts(progress, item, kind, towerId) then
					local count = math.min(progress.tasks[item.id] + amount, item.target)
					progress.tasks[item.id] = count
					changed = true
					if count >= item.target then
						filled = true
						print(`[Missão] {player.Name}: "{def.displayName}" item cumprido ({item.objective})`)
					end
				end
			end
			if listDone(step, progress) then
				completeStep(player, profile, def)
			elseif changed then
				MissionService.publish(player)
				if filled then
					DataService.requestSave(player)
				end
			end
		elseif step.kind == kind and (step.towerId == nil or step.towerId == towerId) then
			progress.count = math.min(progress.count + amount, step.target)
			if progress.count >= step.target then
				completeStep(player, profile, def)
			else
				MissionService.publish(player)
			end
		end
	end
end

-- Confere a etapa atual pelo que a conta tem agora (equipamento mudou, perfil carregou): o fortalecimento acompanha
-- a peça mais fortalecida; na lista, abre os itens sem conversa que faltarem (ex.: item novo no catálogo) e conclui
-- se tudo já está cheio. Devolve se mudou algo.
local function refresh(player: Player, profile: PlayerSchema.Profile, def: Missions.MissionDef): boolean
	local progress = profile.missions[def.id]
	local step = if progress then currentStep(def, progress) else nil
	if not progress or not step then
		return false
	end
	if step.kind == "Enhance" then
		local best = math.min(bestEnhance(profile), step.target)
		if best >= step.target then
			completeStep(player, profile, def)
			return true
		elseif best ~= progress.count then
			progress.count = best
			return true
		end
	elseif step.kind == "List" then
		local changed = false
		for _, item in step.tasks or NO_TASKS do
			local count = progress.tasks[item.id]
			if count == nil and item.unlockNpc == nil then
				startTask(profile, progress, item)
				changed = true
			elseif count ~= nil and count > item.target then
				-- o alvo diminuiu no Balance (ex.: 6 -> 3 vitórias em 13/12): o contador salvo não passa dele
				progress.tasks[item.id] = item.target
				changed = true
			elseif count ~= nil and item.kind == "Enhance" then
				local best = math.min(bestEnhance(profile), item.target)
				if best ~= count then
					progress.tasks[item.id] = best
					changed = true
					if best >= item.target then
						print(`[Missão] {player.Name}: "{def.displayName}" item cumprido ({item.objective})`)
					end
				end
			end
		end
		if listDone(step, progress) then
			completeStep(player, profile, def)
			return true
		end
		return changed
	end
	return false
end

-- Começa as missões desta torre (1ª vitória), se a conta ainda não tem o acesso que elas dão.
local function startMissions(player: Player, profile: PlayerSchema.Profile, towerId: number)
	for _, def in Missions.list do
		if def.startTower == towerId and profile.missions[def.id] == nil then
			if not TowerService.hasAccess(player, def.rewardTower) then
				local progress: PlayerSchema.MissionProgress = { step = 1, count = 0, done = false, tasks = {} }
				profile.missions[def.id] = progress
				print(`[Missão] {player.Name} começou "{def.displayName}"`)
				local first = def.steps[1]
				enterStep(profile, progress, first)
				if alreadyMet(player, profile, progress, first) then
					completeStep(player, profile, def)
				else
					MissionService.publish(player)
					DataService.requestSave(player)
				end
			end
		end
	end
end

local function onVictory(player: Player, towerId: number, flawless: boolean)
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return
	end
	bump(player, "BossWins", towerId, 1)
	if flawless then
		bump(player, "FlawlessWins", towerId, 1)
	end
	-- Depois de contar: a vitória que começa a missão não vale para as etapas dela (a 1ª é ouvir o Observador).
	startMissions(player, profile, towerId)
end

local function onMobKilled(player: Player, _: Types.MobDef, parent: Instance)
	local run = RunRegistry.fromInstance(parent)
	if run and RunRegistry.isMember(run, player) then
		bump(player, "MobKills", run.towerId, 1)
	end
end

local function onChapterHeard(player: Player, chapterId: number)
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return
	end
	for _, def in Missions.list do
		local progress = profile.missions[def.id]
		local step = if progress then currentStep(def, progress) else nil
		if step and step.kind == "Chapter" and step.chapter == chapterId then
			completeStep(player, profile, def)
		end
	end
end

-- Equipamento mudou: o fortalecimento (etapa ou item da lista) acompanha a peça mais fortalecida da conta.
local function onGearChanged(player: Player)
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return
	end
	local changed = false
	for _, def in Missions.list do
		if refresh(player, profile, def) then
			changed = true
		end
	end
	if changed then
		MissionService.publish(player)
	end
end

-- Perfil carregou: confere as etapas (a migração do save pode deixar uma lista já cheia) e publica.
local function onLoaded(player: Player)
	local profile = ProgressionService.getLoadedProfile(player)
	if profile then
		for _, def in Missions.list do
			refresh(player, profile, def)
		end
	end
	MissionService.publish(player)
end

-- Fala de quando o NPC não tem etapa para o jogador.
local function idleDialogue(profile: PlayerSchema.Profile?, npcId: string): string?
	if npcId == "Ariadne" then
		local progress = if profile then profile.missions.CrystalPath else nil
		if not progress then
			return "Idle_Ariadne_Early"
		end
		return if progress.done then "Idle_Ariadne_Done" else "Idle_Ariadne_Busy"
	elseif npcId == "Tanu" then
		return "Idle_Tanu"
	elseif npcId == "Brokk" then
		return "Idle_Brokk"
	end
	return nil
end

-- Depois da conversa que liberou um item: se a lista já estiver cheia (ex.: a peça +3 já existia), conclui a etapa.
local function afterUnlock(player: Player, profile: PlayerSchema.Profile, def: Missions.MissionDef, stepIndex: number)
	local progress = profile.missions[def.id]
	local step = if progress then currentStep(def, progress) else nil
	if not progress or not step or progress.step ~= stepIndex then
		return
	end
	if listDone(step, progress) then
		completeStep(player, profile, def)
	else
		MissionService.publish(player)
		DataService.requestSave(player)
	end
end

-- Conversa com um NPC da missão (não o Observador): se a etapa atual é falar com ele, conclui e mostra a fala dela; se
-- ele libera um item da lista atual, libera e mostra a fala do item; senão, a fala de "nada novo".
function MissionService.talk(player: Player, npcId: string): Remotes.NpcDialoguePayload?
	local profile = ProgressionService.getLoadedProfile(player)
	if profile then
		for _, def in Missions.list do
			local progress = profile.missions[def.id]
			local step = if progress then currentStep(def, progress) else nil
			if not progress or not step then
				continue
			end
			if step.kind == "Talk" and step.npc == npcId and step.dialogue then
				local dialogue = step.dialogue
				-- Depois de quem chamou mandar a conversa: o aviso da recompensa (ex.: "TORRE 2 LIBERADA!") chega ao
				-- cliente com a conversa já aberta, e o HUD espera ela fechar (medido: chegava antes e cobria o NPC).
				task.defer(completeStep, player, profile, def)
				return { npc = npcId, dialogue = dialogue, canSkip = false, menu = false }
			elseif step.kind == "List" then
				for _, item in step.tasks or NO_TASKS do
					local dialogue = item.unlockDialogue
					if item.unlockNpc == npcId and dialogue and progress.tasks[item.id] == nil then
						startTask(profile, progress, item)
						print(`[Missão] {player.Name}: "{def.displayName}" item liberado ({item.objective})`)
						task.defer(afterUnlock, player, profile, def, progress.step)
						return { npc = npcId, dialogue = dialogue, canSkip = false, menu = false }
					end
				end
			end
		end
	end
	local idle = idleDialogue(profile, npcId)
	if not idle then
		return nil
	end
	return { npc = npcId, dialogue = idle, canSkip = true, menu = false }
end

-- SÓ TESTES (DevService): põe a missão numa etapa (0 = apaga o progresso; acima do total = concluída, sem recompensa).
-- Na lista, os itens sem conversa já começam abertos.
function MissionService.debugSetStep(player: Player, missionId: string, step: number, count: number?): boolean
	local profile = ProgressionService.getLoadedProfile(player)
	local def = Missions.byId[missionId]
	if not profile or not def then
		return false
	end
	if step <= 0 then
		profile.missions[missionId] = nil
	elseif step > #def.steps then
		profile.missions[missionId] = { step = #def.steps, count = 0, done = true, tasks = {} }
	else
		local progress: PlayerSchema.MissionProgress = { step = step, count = 0, done = false, tasks = {} }
		enterStep(profile, progress, def.steps[step])
		progress.count = count or progress.count
		profile.missions[missionId] = progress
	end
	MissionService.publish(player)
	return true
end

-- SÓ TESTES (DevService): põe um item da lista atual num contador (nil ou negativo = volta a pedir a conversa). Conta
-- como progresso real: com a lista cheia, a etapa conclui.
function MissionService.debugSetTask(player: Player, missionId: string, taskId: string, count: number?): boolean
	local profile = ProgressionService.getLoadedProfile(player)
	local def = Missions.byId[missionId]
	local progress = if profile and def then profile.missions[missionId] else nil
	local step = if def and progress then currentStep(def, progress) else nil
	if not profile or not def or not progress or not step or step.kind ~= "List" then
		return false
	end
	for _, item in step.tasks or NO_TASKS do
		if item.id == taskId then
			if count and count >= 0 then
				progress.tasks[taskId] = math.min(math.floor(count), item.target)
			else
				progress.tasks[taskId] = nil
			end
			if listDone(step, progress) then
				completeStep(player, profile, def)
			else
				MissionService.publish(player)
			end
			return true
		end
	end
	return false
end

function MissionService.init()
	ProgressionService.setLoadedHandler(onLoaded)
	RunSessionService.addVictoryListener(onVictory)
	EnemyService.addKillListener(onMobKilled)
	StoryService.addHeardListener(onChapterHeard)
	GearService.addSoldListener(function(player: Player)
		bump(player, "SellGear", nil, 1)
	end)
	GearService.addChangedListener(onGearChanged)
end

function MissionService.start() end

return MissionService
