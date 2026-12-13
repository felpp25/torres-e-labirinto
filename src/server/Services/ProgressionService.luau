--!strict
-- Progressão do jogador: classe, atributos, nível, XP e Gold.
-- - XP sobe de nível (curva em Formulas.xpToNextLevel, teto em Balance/Progression.maxLevel);
-- - cada nível dá 3 pontos LIVRES; o jogador escolhe onde colocar (GDD > Atributos):
--   AllocateAttribute (1 ponto num atributo) ou AllocateRecommended (todos nos atributos de scaling da classe);
--   o ponto colocado é definitivo (sem reset, por enquanto);
-- - aplica no personagem o que vem da classe e dos atributos (vida máxima, velocidade).
-- Atributos de dois tipos:
-- - DISTRIBUÍDOS (data.attributes): os pontos que o jogador colocou. Usados para distribuir, "Recomendado" e o
--   reset. O equipamento NUNCA entra aqui (senão o reset devolveria pontos de equipamento como pontos livres).
-- - EFETIVOS (distribuídos + equipamento): usados pelo combate, vida/stamina/mana máximas, crítico e Sorte.
-- O bônus do equipamento fica em cache; quem muda o equipamento chama refreshEquipment (GearService).
-- Tudo só muda aqui; o cliente só PEDE (validado abaixo) e recebe por Attributes (HUD) e pelo Remote LevelUp.
-- Persistência: os dados de cada jogador SÃO o personagem ativo carregado pelo DataService (mesma tabela);
-- o que muda aqui é o que o DataService grava. O jogador só nasce depois do carregamento (LifeService espera).

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Formulas = require(Shared.Formulas)
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local Classes = require(Shared.Balance.Classes)
local Combat = require(Shared.Balance.Combat)
local Progression = require(Shared.Balance.Progression)
local Shop = require(Shared.Balance.Shop)
local Gear = require(Shared.Balance.Gear)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local DataService = require(script.Parent.DataService)

type PlayerData = PlayerSchema.Character

-- O que o equipamento do personagem ativo soma: pontos por atributo e o Poder da arma (só no tipo de dano dela).
type GearBonus = {
	attributes: Types.Attributes,
	power: number,
	damageType: Types.DamageType?,
	resonance: number, -- peças equipadas que ressoam na run em que o jogador está (0 fora de run)
}

local LOAD_WAIT_TIMEOUT = 60 -- s: o DataService pode esperar uma trava de outro servidor (~30 s) antes de desistir

local ProgressionService = {}

local profiles: { [Player]: PlayerSchema.Profile } = {} -- conta inteira (Gold global + personagens)
local playerData: { [Player]: PlayerData } = {} -- personagem ativo (dentro do perfil)
local loaded: { [Player]: boolean } = {}
local gearBonus: { [Player]: GearBonus } = {} -- cache; nil = recalcular
local loadedHandlers: { (player: Player) -> () } = {}

-- Ainda não carregou (não deveria acontecer: o jogador só nasce depois): valores temporários, nunca salvos;
-- quando o carregamento terminar, são substituídos pelo perfil salvo.
local function getProfile(player: Player): PlayerSchema.Profile
	local profile = profiles[player]
	if not profile then
		profile = PlayerSchema.newProfile()
		profiles[player] = profile
	end
	return profile
end

local function getData(player: Player): PlayerData
	local data = playerData[player]
	if not data then
		local profile = getProfile(player)
		data = profile.characters[profile.activeSlot]
		playerData[player] = data
	end
	return data
end

-- Espera os dados do jogador carregarem (o LifeService chama antes de fazê-lo nascer).
function ProgressionService.waitUntilLoaded(player: Player): boolean
	local deadline = os.clock() + LOAD_WAIT_TIMEOUT
	while not loaded[player] and player.Parent and os.clock() < deadline do
		task.wait(0.1)
	end
	return loaded[player] == true
end

-- Soma o equipamento do personagem ativo (peças e as gemas encaixadas nelas). Peça inerte (fora do catálogo) ou id
-- que sumiu não conta. Os atributos valem sempre inteiros; `runTower` = torre da run em que o jogador está (nil =
-- lobby) só decide quais peças ressoam (Balance/Gear: bônus de dano e de redução de dano na run).
local function computeGearBonus(profile: PlayerSchema.Profile, data: PlayerData, runTower: number?): GearBonus
	local bonus: GearBonus = { attributes = Formulas.emptyAttributes(), power = 0, damageType = nil, resonance = 0 }
	for _, slot: Types.EquipSlot in Gear.slots do
		local id = data.equipped[slot]
		local piece = if id ~= nil then PlayerSchema.findGear(profile, id) else nil
		local def = if piece then PlayerSchema.defOf(piece) else nil
		if piece and def then
			bonus.attributes =
				Formulas.addAttributes(bonus.attributes, Formulas.gearAttributes(def, piece.rarity, piece.enhance))
			bonus.attributes = Formulas.addAttributes(bonus.attributes, Formulas.gemAttributes(piece.gem))
			if slot == "Weapon" then
				bonus.power = Formulas.gearPower(def, piece.rarity, piece.enhance)
				bonus.damageType = def.damageType
			end
			if Formulas.resonates(def, runTower) then
				bonus.resonance += 1
			end
		end
	end
	return bonus
end

local function getGearBonus(player: Player): GearBonus
	local bonus = gearBonus[player]
	if not bonus then
		local run = RunRegistry.runOf(player)
		bonus = computeGearBonus(getProfile(player), getData(player), if run then run.towerId else nil)
		gearBonus[player] = bonus
	end
	return bonus
end

local function replicate(player: Player, data: PlayerData)
	local bonus = getGearBonus(player)
	player:SetAttribute(Keys.PlayerAttr.Level, data.level)
	player:SetAttribute(Keys.PlayerAttr.XP, data.xp)
	local toNext = Formulas.xpToNextLevel(data.level)
	player:SetAttribute(Keys.PlayerAttr.XPToNext, if toNext == math.huge then 0 else toNext)
	player:SetAttribute(Keys.PlayerAttr.Gold, getProfile(player).gold) -- Gold da CONTA
	for itemId in Shop.items do
		player:SetAttribute(Keys.itemAttr(itemId), getProfile(player).inventory[itemId] or 0)
	end
	player:SetAttribute(Keys.PlayerAttr.UnspentPoints, data.unspentPoints)
	for _, name in Formulas.attributeNames() do
		player:SetAttribute(Keys.statAttr(name), data.attributes[name]) -- distribuídos
		player:SetAttribute(Keys.gearStatAttr(name), bonus.attributes[name]) -- do equipamento
	end
	player:SetAttribute(Keys.PlayerAttr.WeaponPower, bonus.power)
	player:SetAttribute(Keys.PlayerAttr.Resonance, bonus.resonance)
	player:SetAttribute(Keys.PlayerAttr.ClassId, data.classId)
end

function ProgressionService.getClass(player: Player): Types.ClassDef
	local classDef = Classes.byId[getData(player).classId]
	assert(classDef, "classe desconhecida")
	return classDef
end

-- Pontos que o jogador DISTRIBUIU (sem equipamento). Para distribuir, reset e "Recomendado". Cópia.
function ProgressionService.getDistributedAttributes(player: Player): Types.Attributes
	return table.clone(getData(player).attributes)
end

-- Atributos EFETIVOS (distribuídos + equipamento): o que vale no jogo (dano, vida, recursos, crítico, Sorte).
function ProgressionService.getEffectiveAttributes(player: Player): Types.Attributes
	return Formulas.addAttributes(getData(player).attributes, getGearBonus(player).attributes)
end

-- Só os pontos do equipamento (cópia). Para testes e para mostrar.
function ProgressionService.getGearAttributes(player: Player): Types.Attributes
	return table.clone(getGearBonus(player).attributes)
end

-- Poder da arma equipada para um golpe deste tipo de dano (0 se a arma for de outro tipo ou não houver arma).
function ProgressionService.getWeaponPower(player: Player, damageType: Types.DamageType): number
	local bonus = getGearBonus(player)
	return if bonus.damageType == damageType then bonus.power else 0
end

-- Peças equipadas que ressoam na run em que o jogador está (0 no lobby e na Torre 1).
function ProgressionService.getResonance(player: Player): number
	return getGearBonus(player).resonance
end

-- Perfil e personagem ativo JÁ CARREGADOS (nil antes do carregamento ou depois que o jogador saiu). Toda alteração
-- de equipamento passa por aqui: nunca mexe no perfil temporário de antes do carregamento.
function ProgressionService.getLoadedProfile(player: Player): (PlayerSchema.Profile?, PlayerData?)
	if not loaded[player] or not player.Parent then
		return nil, nil
	end
	return profiles[player], playerData[player]
end

-- Troca o personagem ativo pelo da vaga `slot` (CharacterService: já conferiu o pedido e que o jogador está no
-- lobby). Recalcula o equipamento e replica; o corpo novo (vida, velocidade, arma) vem quando ele renasce.
function ProgressionService.activateSlot(player: Player, slot: number): boolean
	local profile = if loaded[player] then profiles[player] else nil
	local data = if profile then profile.characters[slot] else nil
	if not profile or not data then
		return false
	end
	profile.activeSlot = slot
	playerData[player] = data
	gearBonus[player] = nil
	replicate(player, data)
	return true
end

-- O personagem ativo foi trocado POR DENTRO do perfil (a escolha da 1ª vez troca a classe do personagem inicial; apagar
-- outro muda o número da vaga): relê o ativo e replica.
function ProgressionService.reloadActive(player: Player)
	local profile = if loaded[player] then profiles[player] else nil
	if profile then
		ProgressionService.activateSlot(player, profile.activeSlot)
	end
end

-- Chamado quando o perfil do jogador termina de carregar (ex.: GearService publica o equipamento).
function ProgressionService.setLoadedHandler(handler: (player: Player) -> ())
	table.insert(loadedHandlers, handler)
end

function ProgressionService.getLevel(player: Player): number
	return getData(player).level
end

-- Vida máxima pela classe + Vitalidade. Quando ela aumenta (subiu de nível), a diferença entra na vida atual:
-- não é cura total (vida cheia só no checkpoint), mas o ponto novo não fica "vazio".
local function applyHealth(player: Player, fillToMax: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local newMax = Formulas.maxHealth(
		ProgressionService.getClass(player),
		ProgressionService.getEffectiveAttributes(player),
		getData(player).level
	)
	local gained = math.max(newMax - humanoid.MaxHealth, 0)
	humanoid.MaxHealth = newMax
	humanoid.Health = if fillToMax then newMax else math.min(humanoid.Health + gained, newMax)
end

function ProgressionService.addXp(player: Player, amount: number)
	if amount <= 0 then
		return
	end
	local data = getData(player)
	local newLevel, newXp, levelsGained = Formulas.addXp(data.level, data.xp, amount)
	data.level = newLevel
	data.xp = newXp

	if levelsGained > 0 then
		local points = levelsGained * Progression.pointsPerLevel
		data.unspentPoints += points
		local payload: Remotes.LevelUpPayload = { level = newLevel, points = points }
		Remotes.get("LevelUp"):FireClient(player, payload)
		applyHealth(player, false) -- classes com vida por nível (Guerreiro, Mago, Arqueiro)
	end
	replicate(player, data)
end

-- Depois de mudar atributos: replica e ajusta a vida máxima (o ganho de Vitalidade entra na vida atual).
-- Mana e stamina máximas são recalculadas pelo CombatService a cada atualização de recursos.
local function afterAttributesChanged(player: Player, data: PlayerData)
	applyHealth(player, false)
	replicate(player, data)
end

-- O equipamento do personagem ativo mudou (GearService): recalcula o bônus, a vida máxima e replica.
-- Stamina e mana máximas seguem sozinhas no próximo ciclo de recursos do CombatService.
function ProgressionService.refreshEquipment(player: Player)
	gearBonus[player] = nil
	afterAttributesChanged(player, getData(player))
end

-- SÓ PARA TESTES no Studio (DevService): define o nível do personagem ativo (XP zerado; os pontos ficam como estão).
-- Devolve o nível aplicado.
function ProgressionService.debugSetLevel(player: Player, level: number): number
	local data = getData(player)
	data.level = math.clamp(math.floor(level), 1, Progression.maxLevel)
	data.xp = 0
	applyHealth(player, false)
	replicate(player, data)
	return data.level
end

-- SÓ PARA TESTES no Studio (chamado pelo DevService, que não existe fora do Studio): define atributos direto.
-- `values` = { Defense = 100, ... }; nomes inválidos são ignorados; atributos não citados ficam como estão.
function ProgressionService.debugSetAttributes(player: Player, values: { [string]: number })
	local data = getData(player)
	for key, value in values do
		local name = Formulas.parseAttributeName(key)
		if name and typeof(value) == "number" then
			data.attributes[name] = math.max(math.floor(value), 0)
		end
	end
	afterAttributesChanged(player, data)
end

-- Pedido do cliente: 1 ponto livre no atributo `attributeName`. VALIDADO: tipo, nome e se há ponto livre.
local function onAllocateAttribute(player: Player, attributeName: unknown)
	local name = Formulas.parseAttributeName(attributeName)
	if not name then
		return
	end
	local data = getData(player)
	if data.unspentPoints <= 0 then
		return
	end
	data.unspentPoints -= 1
	data.attributes[name] += 1
	afterAttributesChanged(player, data)
end

-- Pedido do cliente: todos os pontos livres no "recomendado" (atributos de scaling da classe, equilibrados).
local function onAllocateRecommended(player: Player)
	local data = getData(player)
	if data.unspentPoints <= 0 then
		return
	end
	data.attributes =
		Formulas.distributeRecommended(data.attributes, data.unspentPoints, ProgressionService.getClass(player))
	data.unspentPoints = 0
	afterAttributesChanged(player, data)
end

-- Gold é da CONTA (compartilhado por todos os personagens).
function ProgressionService.addGold(player: Player, amount: number)
	if amount <= 0 then
		return
	end
	getProfile(player).gold += math.floor(amount)
	replicate(player, getData(player))
end

function ProgressionService.getGold(player: Player): number
	return getProfile(player).gold
end

-- Gasta Gold da conta se houver o suficiente. Devolve se gastou. (Quem chama já validou o motivo da compra.)
function ProgressionService.trySpendGold(player: Player, amount: number): boolean
	local profile = getProfile(player)
	if amount < 0 or profile.gold < amount then
		return false
	end
	profile.gold -= math.floor(amount)
	replicate(player, getData(player))
	return true
end

-- Inventário da CONTA (poções etc.): { [itemId] = quantidade }.
function ProgressionService.getItemCount(player: Player, itemId: string): number
	return getProfile(player).inventory[itemId] or 0
end

function ProgressionService.addItem(player: Player, itemId: string, amount: number)
	local inventory = getProfile(player).inventory
	inventory[itemId] = (inventory[itemId] or 0) + amount
	replicate(player, getData(player))
end

-- Consome 1 unidade se houver. Devolve se consumiu.
function ProgressionService.tryConsumeItem(player: Player, itemId: string): boolean
	local inventory = getProfile(player).inventory
	local count = inventory[itemId] or 0
	if count <= 0 then
		return false
	end
	inventory[itemId] = count - 1 -- (zeros são descartados ao carregar: PlayerSchema.reconcile)
	replicate(player, getData(player))
	return true
end

-- Reset de atributos: todos os pontos colocados voltam a ser pontos livres. (A cobrança é da loja.)
function ProgressionService.resetAttributes(player: Player)
	local data = getData(player)
	local refunded = 0
	for _, name in Formulas.attributeNames() do
		refunded += data.attributes[name]
	end
	data.attributes = Formulas.emptyAttributes()
	data.unspentPoints += refunded
	afterAttributesChanged(player, data)
end

-- Vida cheia (checkpoint, M6).
function ProgressionService.restoreHealth(player: Player)
	applyHealth(player, true)
end

local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.WalkSpeed = ProgressionService.getClass(player).walkSpeed
	applyHealth(player, true)

	if Combat.disableNaturalHealthRegen then
		-- O Roblox coloca um Script "Health" em todo personagem que regenera vida aos poucos.
		local healthScript = character:WaitForChild("Health", 5)
		if healthScript then
			healthScript:Destroy()
		end
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		onCharacterAdded(player, character)
	end)
	-- Carrega o perfil salvo (espera o DataStore e a trava de sessão).
	local profile = DataService.loadAsync(player)
	if not player.Parent then
		return -- saiu durante o carregamento
	end
	local data = profile.characters[profile.activeSlot]
	profiles[player] = profile
	playerData[player] = data
	loaded[player] = true
	gearBonus[player] = nil -- o bônus calculado no perfil temporário (antes de carregar) não vale mais
	replicate(player, data)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
	for _, handler in loadedHandlers do
		task.spawn(handler, player)
	end
end

function ProgressionService.init()
	Remotes.get("AllocateAttribute").OnServerEvent:Connect(onAllocateAttribute)
	Remotes.get("AllocateRecommended").OnServerEvent:Connect(onAllocateRecommended)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		-- (O DataService guarda a sua própria referência e salva na saída; aqui só limpa o mapa.)
		profiles[player] = nil
		playerData[player] = nil
		loaded[player] = nil
		gearBonus[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

function ProgressionService.start() end

return ProgressionService
