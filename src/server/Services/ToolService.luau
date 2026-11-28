--!strict
-- Ferramentas da conta (Balance/Shop > tools): compra ÚNICA e permanente, vale para todos os personagens. A primeira
-- é a Bússola (caverna da Torre 1: DungeonService calcula para onde ela aponta).
-- A compra é pedida na loja (ShopService confere a distância do balcão) e decidida aqui: a ferramenta existe, a conta
-- ainda não tem e há Gold. Salva logo depois (compra vitalícia). O que a conta tem vai para Attributes do jogador
-- (Keys.toolAttr), para a loja e o HUD.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local Shop = require(Shared.Balance.Shop)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local DataService = require(script.Parent.DataService)
local ProgressionService = require(script.Parent.ProgressionService)

local ToolService = {}

function ToolService.publish(player: Player)
	local profile = ProgressionService.getLoadedProfile(player)
	for toolId in Shop.tools do
		player:SetAttribute(Keys.toolAttr(toolId), profile ~= nil and PlayerSchema.hasTool(profile, toolId))
	end
end

-- A conta tem a ferramenta?
function ToolService.has(player: Player, toolId: string): boolean
	local profile = ProgressionService.getLoadedProfile(player)
	return profile ~= nil and PlayerSchema.hasTool(profile, toolId)
end

-- Compra (regras: existe, a conta ainda não tem, Gold suficiente). Devolve ok e a mensagem para a tela.
function ToolService.tryBuy(player: Player, toolId: string): (boolean, string)
	local def = Shop.tools[toolId]
	local profile = ProgressionService.getLoadedProfile(player)
	if not def or not profile then
		return false, "Aguarde, carregando seus dados"
	end
	if PlayerSchema.hasTool(profile, toolId) then
		return false, `Você já tem a {def.displayName}`
	end
	if not ProgressionService.trySpendGold(player, def.price) then
		return false, `Gold insuficiente (custa {def.price})`
	end
	PlayerSchema.addTool(profile, toolId)
	ToolService.publish(player)
	DataService.requestSave(player) -- compra vitalícia: não espera o autosave
	print(`[Loja] {player.Name} comprou a ferramenta {toolId} por {def.price} Gold`)
	return true, `Comprou a {def.displayName}!`
end

-- SÓ TESTES (DevService): dá ou tira a ferramenta sem custo.
function ToolService.debugSet(player: Player, toolId: string, owned: boolean): boolean
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile or not Shop.tools[toolId] then
		return false
	end
	local changed = if owned then PlayerSchema.addTool(profile, toolId) else PlayerSchema.removeTool(profile, toolId)
	ToolService.publish(player)
	return changed
end

function ToolService.init()
	ProgressionService.setLoadedHandler(ToolService.publish)
end

function ToolService.start() end

return ToolService
