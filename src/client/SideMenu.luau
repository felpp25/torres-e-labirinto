--!strict
-- Menu lateral do HUD (abaixo do painel do jogador): um botão por janela, na ordem em que `order` manda. Cada controller
-- cria o seu (Personagem: CharacterController; Missões: MissionController) e diz quando a janela dele está aberta.
-- No celular é o único jeito de abrir as janelas.

local Players: Players = game:GetService("Players")

local UiKit = require(script.Parent:WaitForChild("UiKit"))
local UiTheme = require(script.Parent:WaitForChild("UiTheme"))

local LEFT, TOP = 8, 196 -- abaixo do painel do jogador (HudController)
local SIZE = Vector2.new(206, 48)
local STEP = 54

export type Entry = {
	setText: (text: string, highlight: boolean) -> (),
	setActive: (active: boolean) -> (),
}

local SideMenu = {}

local canvas: Frame? = nil

local function getCanvas(): Frame
	local existing = canvas
	if existing then
		return existing
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "MenuGui"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local created = UiKit.canvas(gui)
	canvas = created
	return created
end

-- `order`: 1 = o de cima
function SideMenu.add(name: string, order: number, iconName: string, text: string, onClick: () -> ()): Entry
	local position = UDim2.fromOffset(LEFT, TOP + (order - 1) * STEP)
	local menu = UiKit.menuButton(getCanvas(), SIZE, position, iconName, text)
	menu.button.Name = name
	menu.button.Activated:Connect(onClick)
	return {
		setText = function(value: string, highlight: boolean)
			menu.label.Text = value
			menu.label.TextColor3 = if highlight then UiTheme.colors.gold else UiTheme.colors.title
		end,
		setActive = function(active: boolean)
			UiKit.setMenuActive(menu, active)
		end,
	}
end

return SideMenu
