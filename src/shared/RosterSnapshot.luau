--!strict
-- Formato do Attribute "Roster" do Player (JSON): os personagens da conta, na ordem das vagas, para a tela de
-- personagem. O servidor monta e codifica (CharacterService); o cliente decodifica e VALIDA tudo (mesmo vindo do
-- servidor) antes de mostrar. Personagem inválido vira nil na lista (a vaga continua contando; a tela mostra a vaga
-- sem detalhes), e dado ausente vira a lista vazia.

local HttpService: HttpService = game:GetService("HttpService")

local Types = require(script.Parent.Types)
local Formulas = require(script.Parent.Formulas)
local Classes = require(script.Parent.Balance.Classes)
local Gear = require(script.Parent.Balance.Gear)
local Forge = require(script.Parent.Balance.Forge)
local Progression = require(script.Parent.Balance.Progression)

export type Entry = {
	classId: string,
	level: number,
	weapon: string?, -- defId da arma equipada (nil = nenhuma ou fora do catálogo)
	rarity: Types.Rarity?,
	enhance: number,
}

local RosterSnapshot = {}

function RosterSnapshot.encode(entries: { Entry }): string
	return HttpService:JSONEncode(entries)
end

local function parseEntry(raw: unknown): Entry?
	if typeof(raw) ~= "table" then
		return nil
	end
	local data = raw :: { [string]: unknown }
	local classId = data.classId
	local level = data.level
	local enhance = data.enhance
	if
		typeof(classId) ~= "string"
		or Classes.cardById[classId] == nil
		or typeof(level) ~= "number"
		or level % 1 ~= 0
		or level < 1
		or level > Progression.maxLevel
	then
		return nil
	end
	local weapon = data.weapon
	local rarity: Types.Rarity? = Formulas.parseRarity(data.rarity)
	local validWeapon = typeof(weapon) == "string" and Gear.byId[weapon] ~= nil and rarity ~= nil
	local validEnhance = typeof(enhance) == "number"
		and enhance % 1 == 0
		and enhance >= 0
		and enhance <= Forge.maxEnhance
	return {
		classId = classId,
		level = level,
		weapon = if validWeapon then weapon :: string else nil,
		rarity = if validWeapon then rarity else nil,
		enhance = if validWeapon and validEnhance then enhance :: number else 0,
	}
end

-- Lista de até Classes.maxCharacters personagens. Uma vaga com dado inválido fica `false` (mantém as posições).
function RosterSnapshot.decode(raw: unknown): { Entry | false }
	local entries: { Entry | false } = {}
	if typeof(raw) ~= "string" then
		return entries
	end
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or typeof(decoded) ~= "table" then
		return entries
	end
	local list = decoded :: { unknown }
	for i = 1, math.min(#list, Classes.maxCharacters) do
		table.insert(entries, parseEntry(list[i]) or false)
	end
	return entries
end

return RosterSnapshot
