--!strict
-- As peças equipadas aparecem no corpo do personagem (GDD > Equipamentos > "Aparência das peças" e "Encaixe
-- universal"). Só visual: o dano e os atributos continuam no GearService/CombatService. Feito no servidor: todos os
-- jogadores veem; o cliente não manda nada.
--
-- A PEÇA SE ADAPTA AO AVATAR: o server/Equipment/AvatarCompatibility lê o corpo (juntas, tamanhos) e diz onde e em que
-- escala cada peça encaixa; o EquipmentFitting clona a peça do cache (ServerStorage.EquipamentosModelos, conferido pelo
-- EquipmentValidator quando o servidor sobe), escala e solda. A peça que não cabe no avatar não aparece (o bônus
-- continua valendo): o jogador recebe o Attribute Keys.gearOutOfBodyAttr(slot) com o motivo (o painel mostra). Uma peça de
-- várias partes (as duas luvas) aparece inteira ou nada.
-- A luva substitui a mão e a bota substitui o pé; acessórios do avatar presos neles (e o sapato em camadas) somem junto. Tudo volta quando a peça sai (a
-- transparência original fica no Attribute EquipEscondido de cada parte escondida). Nada do avatar é apagado.
-- Refaz quando o equipamento muda (GearService.addChangedListener), quando o personagem nasce, quando a aparência do
-- avatar chega (troca as peças do corpo e as escalas) e quando uma peça do corpo muda de tamanho.

local HttpService: HttpService = game:GetService("HttpService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Gear = require(Shared.Balance.Gear)
local Keys = require(Shared.Keys)
local GearFit = require(Shared.GearFit)
local GearVisuals = require(Shared.GearVisuals)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local Equipment = script.Parent.Parent.Equipment
local AvatarCompatibility = require(Equipment.AvatarCompatibility)
local EquipmentFitting = require(Equipment.EquipmentFitting)
local EquipmentValidator = require(Equipment.EquipmentValidator)
local ProgressionService = require(script.Parent.ProgressionService)
local GearService = require(script.Parent.GearService)

local VISUAL_NAME = "EquipamentoVisual" -- Model no personagem, um por peça (Attributes Categoria, Lado, Slot...)
local HIDDEN_ATTR = "EquipEscondido" -- na parte escondida (mão, acessório): a transparência que ela tinha
local VERDICT_ATTR = "EncaixeVeredito" -- no personagem: JSON com o resultado de cada peça (testes)
local REFIT_DELAY = 0.1 -- espera para juntar várias mudanças do corpo num encaixe só
local RPG_PREFIX = "RPG_" -- Attachments de encaixe nas peças do corpo (GearFit): saem junto com as peças

export type Wearing = { def: Types.GearDef, rarity: Types.Rarity, slot: Types.EquipSlot }

export type PieceResult = {
	slot: string,
	piece: string, -- "Luvas_Osso/Luva_D"
	verdict: AvatarCompatibility.Verdict,
	reason: string?,
	measure: number?,
	ratio: number?,
	scale: number?,
	-- medida por eixo (bota): { x, y, z } (o JSON não leva Vector3)
	measureAxes: { number }?,
	ratioAxes: { number }?,
	scaleAxes: { number }?,
}

local GearVisualService = {}

local validPieces: { [Instance]: boolean } = {}
local shown: { [Player]: string } = {} -- o que está no corpo agora ("Weapon:Luvas|1|Common"); "" = nada
local watchers: { [Player]: { RBXScriptConnection } } = {}

local function wornBy(player: Player): { Wearing }
	local wearing: { Wearing } = {}
	local profile, data = ProgressionService.getLoadedProfile(player)
	if not profile or not data then
		return wearing
	end
	for _, slot: Types.EquipSlot in Gear.slots do
		local id = data.equipped[slot]
		local piece = if id then PlayerSchema.findGear(profile, id) else nil
		local def = if piece then PlayerSchema.defOf(piece) else nil
		if piece and def and def.model then
			table.insert(wearing, { def = def, rarity = piece.rarity, slot = slot })
		end
	end
	return wearing
end

local function keyOf(wearing: { Wearing }): string
	local parts: { string } = {}
	for _, w in wearing do
		table.insert(parts, `{w.slot}:{w.def.model}|{w.def.tower}|{w.rarity}`)
	end
	return table.concat(parts, ",")
end

local function axesOf(v: Vector3?): { number }?
	if not v then
		return nil
	end
	local function r(n: number): number
		return math.round(n * 1000) / 1000
	end
	return { r(v.X), r(v.Y), r(v.Z) }
end

local function hide(part: BasePart)
	if part:GetAttribute(HIDDEN_ATTR) == nil then
		part:SetAttribute(HIDDEN_ATTR, part.Transparency)
	end
	part.Transparency = 1
end

-- Tira todas as peças do corpo e devolve o que foi escondido.
local function clear(character: Model)
	for _, child in character:GetChildren() do
		if child.Name == VISUAL_NAME and child:IsA("Model") then
			child:Destroy()
		end
	end
	for _, d in character:GetDescendants() do
		local original = d:GetAttribute(HIDDEN_ATTR)
		if d:IsA("BasePart") and typeof(original) == "number" then
			d.Transparency = original
			d:SetAttribute(HIDDEN_ATTR, nil)
		elseif d:IsA("Attachment") and string.sub(d.Name, 1, #RPG_PREFIX) == RPG_PREFIX then
			d:Destroy() -- ponto de encaixe criado pelo AvatarCompatibility: o próximo encaixe faz de novo
		end
	end
end

type Planned = {
	source: Model,
	fit: AvatarCompatibility.Fit,
	category: GearFit.Category,
	ref: GearFit.PieceRef,
	result: PieceResult,
}

-- Veste as peças num personagem qualquer (jogador ou boneco de teste). Devolve o resultado de cada peça.
function GearVisualService.dress(character: Model, wearing: { Wearing }): { PieceResult }
	clear(character)
	local results: { PieceResult } = {}
	local cache = ServerStorage:FindFirstChild(GearFit.CACHE_FOLDER)
	local body = AvatarCompatibility.read(character)
	for _, w in wearing do
		local shape = w.def.model
		local theme = GearVisuals.themes[w.def.tower]
		local refs = if shape then GearFit.shapes[shape] else nil
		if not shape or not theme or not refs then
			continue
		end
		local folderName = GearFit.folderName(shape, theme.suffix)
		local folder = if cache then cache:FindFirstChild(folderName) else nil
		-- avalia todas as partes da peça antes de montar: ou aparecem todas, ou nenhuma
		local planned: { Planned } = {}
		local blocked = false
		for _, ref in refs do
			local pieceName = GearFit.pieceName(ref.category, ref.side)
			local source = if folder then folder:FindFirstChild(pieceName) else nil
			local result: PieceResult = {
				slot = w.slot,
				piece = `{folderName}/{pieceName}`,
				verdict = "incompativel",
			}
			table.insert(results, result)
			local category = GearFit.categories[ref.category]
			local reference = if source then source:GetAttribute(GearFit.ATTR_MEASURE) else nil
			if
				not source
				or not source:IsA("Model")
				or not validPieces[source]
				or (typeof(reference) ~= "number" and typeof(reference) ~= "Vector3")
			then
				result.reason = "peça fora do cache ou reprovada pelo validador (ver o console)"
				blocked = true
				continue
			end
			local fit = AvatarCompatibility.fit(body, ref.category, ref.side, reference)
			result.verdict, result.reason = fit.verdict, fit.reason
			result.measure, result.ratio, result.scale = fit.measure, fit.ratio, fit.scale
			result.measureAxes, result.ratioAxes = axesOf(fit.measureAxes), axesOf(fit.ratioAxes)
			result.scaleAxes = axesOf(fit.scaleAxes)
			if fit.verdict == "incompativel" then
				blocked = true
			else
				table.insert(planned, { source = source, fit = fit, category = category, ref = ref, result = result })
			end
		end
		if blocked then
			continue
		end
		local rare = w.rarity == "Rare"
		for _, plan in planned do
			local attachmentName = plan.category.attachment[plan.ref.side]
			local attachment = AvatarCompatibility.attachmentFor(plan.fit, attachmentName)
			local bodyPart = plan.fit.bodyPart
			local scale: (number | Vector3)? = plan.fit.scaleAxes or plan.fit.scale
			local model = if attachment and scale
				then EquipmentFitting.mount(plan.source, attachmentName, attachment, scale, theme, rare)
				else nil
			if not model or not bodyPart then
				plan.result.verdict, plan.result.reason = "incompativel", "falha ao montar a peça"
				continue
			end
			model.Name = VISUAL_NAME
			model:SetAttribute(GearFit.ATTR_CATEGORY, plan.ref.category)
			model:SetAttribute(GearFit.ATTR_SIDE, plan.ref.side)
			model:SetAttribute("Slot", w.slot)
			model:SetAttribute("Escala", plan.fit.scale)
			model:SetAttribute("EscalaEixos", plan.fit.scaleAxes)
			model:SetAttribute("Veredito", plan.fit.verdict)
			model:SetAttribute("CorEfeito", theme.light) -- cor dos efeitos de golpe (client/AttackFxController)
			model.Parent = character
			if plan.category.hideBodyPart then
				hide(bodyPart)
				local accessories = AvatarCompatibility.accessoriesOn(character, bodyPart)
				local accessoryType = plan.category.hideAccessoryType
				if accessoryType then
					for _, accessory in AvatarCompatibility.accessoriesOfType(character, accessoryType[plan.ref.side]) do
						table.insert(accessories, accessory)
					end
				end
				for _, accessory in accessories do
					local handle = accessory:FindFirstChild("Handle")
					if handle and handle:IsA("BasePart") then
						hide(handle)
					end
				end
			end
		end
	end
	character:SetAttribute(VERDICT_ATTR, HttpService:JSONEncode(results))
	return results
end

-- Põe no corpo o que o jogador tem equipado. `force` refaz mesmo se nada mudou (o corpo mudou).
function GearVisualService.refresh(player: Player, force: boolean?)
	local character = player.Character
	if not character then
		return
	end
	local wearing = wornBy(player)
	local key = keyOf(wearing)
	if key == shown[player] and not force then
		return
	end
	shown[player] = key
	local results = GearVisualService.dress(character, wearing)
	local out: { [string]: string } = {}
	for _, result in results do
		if result.verdict == "incompativel" and not out[result.slot] then
			out[result.slot] = result.reason or "não cabe no avatar"
			warn(`[Equip] {player.Name}: {result.piece} não aparece ({result.reason})`)
		end
	end
	for _, slot in Gear.slots do
		player:SetAttribute(Keys.gearOutOfBodyAttr(slot), out[slot])
	end
end

local function unwatch(player: Player)
	local connections = watchers[player]
	watchers[player] = nil
	if not connections then
		return
	end
	for _, connection in connections do
		connection:Disconnect()
	end
end

-- O corpo muda depois do nascimento (a aparência troca as peças e as escalas): junta as mudanças e encaixa de novo.
local function watchCharacter(player: Player, character: Model)
	unwatch(player)
	local connections: { RBXScriptConnection } = {}
	watchers[player] = connections
	local pending = false
	local function schedule()
		if pending then
			return
		end
		pending = true
		task.delay(REFIT_DELAY, function()
			pending = false
			if player.Character == character and character.Parent then
				GearVisualService.refresh(player, true)
			end
		end)
	end
	local function watchPart(part: BasePart)
		table.insert(connections, part:GetPropertyChangedSignal("Size"):Connect(schedule))
	end
	for _, child in character:GetChildren() do
		if child:IsA("BasePart") then
			watchPart(child)
		end
	end
	table.insert(
		connections,
		character.ChildAdded:Connect(function(child: Instance)
			if child:IsA("BasePart") then
				watchPart(child)
				schedule()
			elseif child:IsA("Accessory") then
				schedule()
			end
		end)
	)
	table.insert(
		connections,
		character.ChildRemoved:Connect(function(child: Instance)
			if child:IsA("BasePart") then
				schedule()
			end
		end)
	)
	shown[player] = nil
	GearVisualService.refresh(player, true)
end

-- Peças do cache aprovadas pelo validador (chamado no init; os testes podem chamar de novo depois de remontar o cache).
function GearVisualService.validateCache(): number
	local valid, report = EquipmentValidator.cache(ServerStorage:FindFirstChild(GearFit.CACHE_FOLDER))
	validPieces = valid
	for _, message in report.errors do
		warn(`[Equip] {message}`)
	end
	for _, message in report.warnings do
		print(`[Equip] aviso: {message}`)
	end
	return #report.errors
end

function GearVisualService.init()
	GearVisualService.validateCache()
	GearService.addChangedListener(function(player: Player)
		GearVisualService.refresh(player)
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			watchCharacter(player, character)
		end)
		player.CharacterAppearanceLoaded:Connect(function(character: Model)
			if player.Character == character then
				GearVisualService.refresh(player, true)
			end
		end)
		if player.Character then
			watchCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		shown[player] = nil
		unwatch(player)
	end)
end

function GearVisualService.start() end

return GearVisualService
