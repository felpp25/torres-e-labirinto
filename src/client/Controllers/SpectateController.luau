--!strict
-- Modo espectador (GDD > Morte e checkpoint): enquanto o jogador está morto, a câmera segue um aliado vivo.
-- Trocar de aliado: tecla F / R1 no controle / botão "Próximo" no celular.
-- É só câmera: nada aqui afeta o jogo. Quando o personagem renasce, a câmera volta para ele.
-- O aviso ("Espectando: ...") é um quadro de pergaminho do kit (UiKit) no topo, abaixo da barra do chefe.

local ContextActionService: ContextActionService = game:GetService("ContextActionService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Keys"))

local UiKit = require(script.Parent.Parent:WaitForChild("UiKit"))

local localPlayer = Players.LocalPlayer

local ACTION_NAME = "SpectateNext"
local CHECK_INTERVAL = 0.5 -- s entre verificações (o aliado espectado pode morrer ou sair)
local TOUCH_POSITION = UDim2.new(1, -320, 1, -120) -- à esquerda dos botões de combate
local LABEL_TOP = 104 -- px da tela virtual: logo abaixo da barra do chefe (HudController, 4 a 96)

local SpectateController = {}

local spectating = false
local spectateIndex = 0
local label: TextLabel? = nil

-- Aliados vivos da MESMA run (várias runs por servidor: os outros grupos não contam).
local function aliveAllies(): { Player }
	local result: { Player } = {}
	local runId = localPlayer:GetAttribute(Keys.RunAttr.RunId)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local sameRun = runId ~= nil and player:GetAttribute(Keys.RunAttr.RunId) == runId
		if player ~= localPlayer and sameRun and humanoid and humanoid.Health > 0 then
			table.insert(result, player)
		end
	end
	return result
end

local function setLabel(text: string?)
	if not label then
		local gui = Instance.new("ScreenGui")
		gui.Name = "SpectateGui"
		gui.ResetOnSpawn = false
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.Parent = localPlayer:WaitForChild("PlayerGui")
		local plate = UiKit.plate(UiKit.canvas(gui), UDim2.fromOffset(440, 52), UDim2.new(0.5, 0, 0, LABEL_TOP))
		plate.Name = "Plate"
		plate.AnchorPoint = Vector2.new(0.5, 0)
		local newLabel = UiKit.text(plate, "", UDim2.new(1, -36, 1, -14), UDim2.fromOffset(18, 5), 26)
		newLabel.TextXAlignment = Enum.TextXAlignment.Center
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = newLabel.TextSize
		limit.MinTextSize = 10
		limit.Parent = newLabel
		newLabel.TextScaled = true -- nome comprido encolhe em vez de vazar
		label = newLabel
	end
	local current = label :: TextLabel
	local plate = current.Parent :: GuiObject
	plate.Visible = text ~= nil
	current.Text = text or ""
end

local function setCameraSubject(humanoid: Humanoid)
	local camera = workspace.CurrentCamera
	camera.CameraSubject = humanoid
end

local function focusAlly(step: number)
	local allies = aliveAllies()
	if #allies == 0 then
		setLabel("Você morreu. Aguardando...")
		return
	end
	spectateIndex = (spectateIndex + step - 1) % #allies + 1
	local ally = allies[spectateIndex]
	local humanoid = ally.Character and ally.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		setCameraSubject(humanoid)
		setLabel(`Espectando: {ally.DisplayName}`)
	end
end

local function onNext(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		focusAlly(1)
	end
	return Enum.ContextActionResult.Sink
end

local function startSpectating()
	spectating = true
	spectateIndex = 0
	ContextActionService:BindAction(ACTION_NAME, onNext, true, Enum.KeyCode.F, Enum.KeyCode.ButtonR1)
	ContextActionService:SetTitle(ACTION_NAME, "Próximo")
	ContextActionService:SetPosition(ACTION_NAME, TOUCH_POSITION)
	focusAlly(1)
	task.spawn(function()
		while spectating do
			task.wait(CHECK_INTERVAL)
			local subject = workspace.CurrentCamera.CameraSubject
			local subjectAlive = subject ~= nil and subject:IsA("Humanoid") and subject.Health > 0
			if spectating and not subjectAlive then
				focusAlly(0)
			end
		end
	end)
end

local function stopSpectating(character: Model)
	spectating = false
	ContextActionService:UnbindAction(ACTION_NAME)
	setLabel(nil)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		setCameraSubject(humanoid)
	end
end

local function onCharacterAdded(character: Model)
	if spectating then
		stopSpectating(character)
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(startSpectating)
	end
end

function SpectateController.init() end

function SpectateController.start()
	localPlayer.CharacterAdded:Connect(onCharacterAdded)
	if localPlayer.Character then
		onCharacterAdded(localPlayer.Character)
	end
end

return SpectateController
