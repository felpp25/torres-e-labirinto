--!strict
-- Atalhos das poções (GDD > Lobby e loja): tecla E = Vida, R = Mana, T = Stamina; no controle, direcional
-- esquerda/baixo/direita; no celular, botões na tela. Teclas em client/Hotkeys.
-- Ícones embaixo, à direita dos de esquiva e habilidades, com quantidade e recarga.
-- O cliente só PEDE (UsePotion); o servidor valida (tem o item, recarga, vivo) e aplica.

local ContextActionService: ContextActionService = game:GetService("ContextActionService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Shop = require(Shared:WaitForChild("Balance"):WaitForChild("Shop"))
local ActionBar = require(script.Parent.Parent:WaitForChild("ActionBar"))
local Hotkeys = require(script.Parent.Parent:WaitForChild("Hotkeys"))
local TouchControls = require(script.Parent.Parent:WaitForChild("TouchControls"))
local UiKit = require(script.Parent.Parent:WaitForChild("UiKit"))
local UiTheme = require(script.Parent.Parent:WaitForChild("UiTheme"))

local localPlayer = Players.LocalPlayer

local ICONS: { [string]: string } =
	{ HealthPotion = "PocaoVida", StaminaPotion = "PocaoStamina", ManaPotion = "PocaoMana" }

local PotionController = {}

local icons: { [string]: UiKit.SlotView } = {}

local function numberAttr(name: string): number
	local value = localPlayer:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "PotionGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 1 -- por cima do quadro da barra de ações (HUD)
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	local root = UiKit.canvas(gui)
	for index, itemId in Shop.order do
		local slot = Hotkeys.potions[itemId]
		local key = if slot then slot.label else ""
		local position = ActionBar.position(ActionBar.potionSlot(index)) -- depois da esquiva e das habilidades
		local view = UiKit.slot(root, ActionBar.iconSize, position, ICONS[itemId] or "PocaoVida", key)
		view.frame.Name = `Potion_{itemId}`
		view.art.ImageColor3 = UiTheme.colors.tan -- poções em bege, habilidades em azul
		icons[itemId] = view
	end
end

local function update()
	local now = workspace:GetServerTimeNow()
	for itemId, view in icons do
		local def = Shop.items[itemId]
		local owned = numberAttr(Keys.itemAttr(itemId))
		view.corner.Text = tostring(owned)
		view.icon.ImageColor3 = if owned > 0 then Color3.new(1, 1, 1) else UiTheme.colors.empty
		local remaining = math.max(numberAttr(Keys.itemReadyAttr(itemId)) - now, 0)
		local text = if remaining > 0.05 then string.format("%.0f", math.ceil(remaining)) else ""
		UiKit.setCooldown(view, remaining / def.cooldown, text)
	end
end

local function makeHandler(itemId: string)
	return function(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local ready = workspace:GetServerTimeNow() >= numberAttr(Keys.itemReadyAttr(itemId))
		if numberAttr(Keys.itemAttr(itemId)) > 0 and ready then
			Remotes.get("UsePotion"):FireServer(itemId)
		end
		return Enum.ContextActionResult.Sink
	end
end

function PotionController.init()
	build()
end

function PotionController.start()
	for index, itemId in Shop.order do
		local slot = Hotkeys.potions[itemId]
		if slot then
			local handler = makeHandler(itemId)
			ContextActionService:BindAction(`Potion_{itemId}`, handler, false, slot.key, slot.pad)
			local view = icons[itemId]
			if view then
				TouchControls.setView(`Potion{index}`, view)
			end
			TouchControls.setHandler(`Potion{index}`, handler)
		end
	end
	RunService.Heartbeat:Connect(update)
end

return PotionController
