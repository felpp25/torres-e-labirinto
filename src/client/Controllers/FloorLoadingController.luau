--!strict
-- Tela de passagem entre andares: enquanto o servidor monta o andar novo aos poucos (Keys.RunAttr.FloorLoading), o
-- jogador fica parado e a tela escurece com a fala da Dobra. Some quando o andar está pronto (o HUD mostra
-- "ANDAR N" logo depois). Só visual: quem segura o personagem é o servidor.
-- A fala usa a letra do kit (Fredoka One) com o contorno grosso (Shared/PlaceLabel), em lavanda.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService: TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local PlaceLabel = require(Shared:WaitForChild("PlaceLabel"))

local UiTheme = require(script.Parent.Parent:WaitForChild("UiTheme"))

local localPlayer = Players.LocalPlayer

local FADE = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local LINES = {
	"A Dobra rearranja as pedras...",
	"A Fenda respira. A caverna muda.",
	"Aqui, subir é descer...",
}

local FloorLoadingController = {}

local cover: Frame? = nil
local caption: TextLabel? = nil
local captionStroke: UIStroke? = nil
local shown = false

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FloorLoadingGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20 -- acima do HUD e das janelas
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Name = "Cover"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(10, 6, 16)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.Parent = gui
	cover = frame

	local text = Instance.new("TextLabel")
	text.Name = "Caption"
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.fromScale(0.5, 0.5)
	text.Size = UDim2.fromOffset(600, 40)
	text.BackgroundTransparency = 1
	text.TextColor3 = PlaceLabel.COLOR
	text.TextTransparency = 1
	text.TextSize = 26
	text.FontFace = UiTheme.font
	text.Text = ""
	text.Parent = frame
	local stroke = PlaceLabel.outline(text, 2.5)
	stroke.Transparency = 1
	caption, captionStroke = text, stroke
end

local function refresh()
	local frame, text, stroke = cover, caption, captionStroke
	if not frame or not text or not stroke then
		return
	end
	local loading = localPlayer:GetAttribute(Keys.RunAttr.FloorLoading) == true
	if loading == shown then
		return
	end
	shown = loading
	if loading then
		text.Text = LINES[math.random(1, #LINES)]
		frame.Visible = true
		TweenService:Create(frame, FADE, { BackgroundTransparency = 0 }):Play()
		TweenService:Create(text, FADE, { TextTransparency = 0 }):Play()
		TweenService:Create(stroke, FADE, { Transparency = 0 }):Play()
	else
		TweenService:Create(frame, FADE, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(stroke, FADE, { Transparency = 1 }):Play()
		local fadeText = TweenService:Create(text, FADE, { TextTransparency = 1 })
		fadeText.Completed:Once(function()
			if not shown then
				frame.Visible = false
			end
		end)
		fadeText:Play()
	end
end

function FloorLoadingController.init()
	build()
end

function FloorLoadingController.start()
	localPlayer:GetAttributeChangedSignal(Keys.RunAttr.FloorLoading):Connect(refresh)
	refresh()
end

return FloorLoadingController
