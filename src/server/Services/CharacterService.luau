--!strict
-- Tela de personagem (GDD > Tela de personagem): até 4 personagens por conta, cada um com classe, nível, atributos e
-- equipamento próprios; Gold, baú, poções, história, missões e torres são da conta.
-- - Conta nova: a tela da 1ª vez abre (Attribute ChooseClass) e o jogador escolhe a classe. O perfil novo já nasce com
--   um Lutador (o resto do jogo sempre tem um personagem ativo); escolher outra classe troca esse personagem, que
--   ainda está como nasceu (PlayerSchema.replaceStarter).
-- - Depois, pelo menu lateral (só no lobby, fora da run): criar numa vaga livre (o novo vira o ativo), trocar de
--   personagem e apagar outro (o nome da classe digitado confirma; as peças dele voltam ao baú se couberem).
-- - Trocar o ativo refaz o corpo no mesmo lugar (LifeService.respawnInPlace): vida, velocidade e arma vêm do novo.
-- O cliente só pede; tudo é conferido aqui (tipo, vaga, classe pronta, lobby, intervalo entre pedidos).

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local RosterSnapshot = require(Shared.RosterSnapshot)
local Classes = require(Shared.Balance.Classes)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local DataService = require(script.Parent.DataService)
local ProgressionService = require(script.Parent.ProgressionService)
local GearService = require(script.Parent.GearService)
local LifeService = require(script.Parent.LifeService)

local WEAPON_SLOT: Types.EquipSlot = "Weapon"
local REQUEST_COOLDOWN = 0.5 -- s entre pedidos do mesmo jogador
local MAX_TYPED_LENGTH = 40 -- texto de confirmação maior que isto é recusado sem olhar

local CharacterService = {}

local lastRequestAt: { [Player]: number } = {}
local busy: { [Player]: boolean } = {} -- trocando de corpo: outro pedido espera acabar

local function reply(player: Player, ok: boolean, message: string)
	local payload: Remotes.CharacterResultPayload = { ok = ok, message = message }
	Remotes.get("CharacterResult"):FireClient(player, payload)
end

local function className(classId: string): string
	local card = Classes.cardById[classId]
	return if card then card.displayName else classId
end

-- Envia ao cliente os personagens da conta, a vaga ativa e se a tela da 1ª vez deve abrir.
function CharacterService.publish(player: Player)
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return
	end
	local entries: { RosterSnapshot.Entry } = {}
	for _, character in profile.characters do
		local weaponId = character.equipped[WEAPON_SLOT]
		local piece = if weaponId ~= nil then PlayerSchema.findGear(profile, weaponId) else nil
		local known = piece ~= nil and PlayerSchema.defOf(piece) ~= nil
		table.insert(entries, {
			classId = character.classId,
			level = character.level,
			weapon = if piece and known then piece.defId else nil,
			rarity = if piece and known then piece.rarity else nil,
			enhance = if piece and known then piece.enhance else 0,
		})
	end
	player:SetAttribute(Keys.PlayerAttr.Roster, RosterSnapshot.encode(entries))
	player:SetAttribute(Keys.PlayerAttr.ActiveSlot, profile.activeSlot)
	player:SetAttribute(Keys.PlayerAttr.ChooseClass, not profile.classChosen)
end

-- Depois de mudar os personagens: publica tudo, salva logo (apagar é para sempre) e, se o ativo mudou, refaz o corpo.
local function afterChange(player: Player, newBody: boolean)
	ProgressionService.reloadActive(player)
	GearService.publish(player)
	CharacterService.publish(player)
	DataService.requestSave(player)
	if newBody then
		busy[player] = true
		LifeService.respawnInPlace(player)
		busy[player] = nil
	end
end

-- Confere o que vale para todo pedido: intervalo, perfil carregado, sem troca em andamento e fora de run.
local function check(player: Player): (PlayerSchema.Profile?, string?)
	local t = os.clock()
	if t - (lastRequestAt[player] or -math.huge) < REQUEST_COOLDOWN or busy[player] then
		return nil, nil -- pedido em excesso: ignora sem responder
	end
	lastRequestAt[player] = t
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return nil, nil
	end
	if RunRegistry.runOf(player) ~= nil then
		return nil, "Troca de personagem só no lobby."
	end
	return profile, nil
end

local function playableClass(classId: unknown): string?
	if typeof(classId) == "string" and Classes.byId[classId] ~= nil then
		return classId
	end
	return nil
end

local function validSlot(profile: PlayerSchema.Profile, slot: unknown): number?
	if typeof(slot) == "number" and slot % 1 == 0 and slot >= 1 and slot <= #profile.characters then
		return slot
	end
	return nil
end

-- Conta nova: a classe do 1º personagem.
local function onChooseClass(player: Player, rawClassId: unknown)
	local profile, problem = check(player)
	if not profile then
		if problem then
			reply(player, false, problem)
		end
		return
	end
	if profile.classChosen then
		return -- a tela da 1ª vez já fechou (pedido repetido)
	end
	local classId = playableClass(rawClassId)
	if not classId then
		reply(player, false, "Esta classe ainda não está pronta.")
		return
	end
	local active = profile.activeSlot
	local newBody = false
	if profile.characters[active].classId ~= classId then
		if PlayerSchema.replaceStarter(profile, active, classId) then
			newBody = true
		else
			-- O personagem inicial já foi usado (ex.: ganhou XP com a tela aberta): a classe escolhida vira um
			-- personagem novo, se houver vaga.
			local outcome, slot = PlayerSchema.createCharacter(profile, classId)
			if outcome == "Created" and slot then
				profile.activeSlot = slot
				newBody = true
			end
		end
	end
	profile.classChosen = true
	print(`[Personagem] {player.Name} escolheu {className(classId)}`)
	afterChange(player, newBody)
	reply(player, true, "")
end

local function onCreateCharacter(player: Player, rawClassId: unknown)
	local profile, problem = check(player)
	if not profile then
		if problem then
			reply(player, false, problem)
		end
		return
	end
	local classId = playableClass(rawClassId)
	if not classId then
		reply(player, false, "Esta classe ainda não está pronta.")
		return
	end
	local outcome, slot = PlayerSchema.createCharacter(profile, classId)
	if outcome ~= "Created" or not slot then
		reply(player, false, `As {Classes.maxCharacters} vagas estão ocupadas: apague um personagem antes.`)
		return
	end
	profile.activeSlot = slot
	profile.classChosen = true
	print(`[Personagem] {player.Name} criou {className(classId)} na vaga {slot}`)
	afterChange(player, true)
	reply(player, true, `{className(classId)} criado na vaga {slot}.`)
end

local function onSelectCharacter(player: Player, rawSlot: unknown)
	local profile, problem = check(player)
	if not profile then
		if problem then
			reply(player, false, problem)
		end
		return
	end
	local slot = validSlot(profile, rawSlot)
	if not slot then
		return
	end
	if slot == profile.activeSlot then
		reply(player, false, "Este personagem já está em uso.")
		return
	end
	local character = profile.characters[slot]
	profile.activeSlot = slot
	print(`[Personagem] {player.Name} trocou para a vaga {slot} ({className(character.classId)})`)
	afterChange(player, true)
	reply(player, true, `Agora você joga com o {className(character.classId)} (nível {character.level}).`)
end

-- Compara o texto digitado com o nome da classe, sem diferenciar maiúsculas e ignorando espaços nas pontas.
local function typedMatches(typed: unknown, classId: string): boolean
	if typeof(typed) ~= "string" or #typed > MAX_TYPED_LENGTH then
		return false
	end
	local cleaned = string.lower((string.gsub(typed, "^%s*(.-)%s*$", "%1")))
	return cleaned == string.lower(className(classId))
end

local function onDeleteCharacter(player: Player, rawSlot: unknown, typed: unknown)
	local profile, problem = check(player)
	if not profile then
		if problem then
			reply(player, false, problem)
		end
		return
	end
	local slot = validSlot(profile, rawSlot)
	if not slot then
		return
	end
	local character = profile.characters[slot]
	local name = className(character.classId)
	if not typedMatches(typed, character.classId) then
		reply(player, false, `Digite {string.upper(name)} para confirmar.`)
		return
	end
	local outcome, missing = PlayerSchema.deleteCharacter(profile, slot)
	if outcome == "Active" then
		reply(player, false, "Troque de personagem antes de apagar este.")
		return
	elseif outcome == "ChestFull" then
		local spaces = if missing == 1 then "1 espaço" else `{missing} espaços`
		reply(player, false, `Baú cheio: libere {spaces} antes (as peças dele voltam para o baú).`)
		return
	elseif outcome ~= "Deleted" then
		return
	end
	print(`[Personagem] {player.Name} apagou {name} nível {character.level} (vaga {slot})`)
	afterChange(player, false)
	reply(player, true, `{name} nível {character.level} apagado. As peças dele foram para o baú.`)
end

-- SÓ PARA TESTES no Studio (DevService): a conta volta a "não escolheu a classe" (a tela da 1ª vez abre de novo).
function CharacterService.debugResetChoice(player: Player): boolean
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return false
	end
	profile.classChosen = false
	CharacterService.publish(player)
	return true
end

function CharacterService.init()
	Remotes.get("ChooseClass").OnServerEvent:Connect(onChooseClass)
	Remotes.get("CreateCharacter").OnServerEvent:Connect(onCreateCharacter)
	Remotes.get("SelectCharacter").OnServerEvent:Connect(onSelectCharacter)
	Remotes.get("DeleteCharacter").OnServerEvent:Connect(onDeleteCharacter)
	ProgressionService.setLoadedHandler(CharacterService.publish)
	-- O nível do ativo muda jogando: a lista acompanha (o nível dos outros não muda fora da troca).
	GearService.addChangedListener(CharacterService.publish)
	local function watchLevel(player: Player)
		player:GetAttributeChangedSignal(Keys.PlayerAttr.Level):Connect(function()
			CharacterService.publish(player)
		end)
	end
	Players.PlayerAdded:Connect(watchLevel)
	for _, player in Players:GetPlayers() do
		watchLevel(player)
		task.spawn(CharacterService.publish, player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequestAt[player] = nil
		busy[player] = nil
	end)
end

function CharacterService.start() end

return CharacterService
