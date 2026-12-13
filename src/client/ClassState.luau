--!strict
-- Classe do personagem ativo, para o cliente (o CharacterService põe o Attribute ClassId no jogador). Antes de o
-- Attribute chegar (ou com uma classe que este cliente não conhece), vale a classe padrão.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Keys = require(Shared:WaitForChild("Keys"))
local Classes = require(Shared:WaitForChild("Balance"):WaitForChild("Classes"))

local ClassState = {}

function ClassState.id(): string
	local value = Players.LocalPlayer:GetAttribute(Keys.PlayerAttr.ClassId)
	if typeof(value) == "string" and Classes.byId[value] ~= nil then
		return value
	end
	return Classes.defaultClassId
end

function ClassState.current(): Types.ClassDef
	return Classes.byId[ClassState.id()]
end

-- Chama `callback` quando a classe do personagem ativo muda (troca de personagem).
function ClassState.onChanged(callback: () -> ()): RBXScriptConnection
	return Players.LocalPlayer:GetAttributeChangedSignal(Keys.PlayerAttr.ClassId):Connect(callback)
end

return ClassState
