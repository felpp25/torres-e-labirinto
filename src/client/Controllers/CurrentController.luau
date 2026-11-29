--!strict
-- Correnteza do canal das Cisternas (Balance/Caverns > hazards; caixas com a tag Keys.Tags.Current, montadas pelo
-- CavernDecor). O personagem do jogador é simulado no cliente, então o empurrão é aqui: dentro da caixa, a velocidade
-- ao longo do canal vira "o quanto ele anda nessa direção + a correnteza" (contra ela, sobe mais devagar; de lado,
-- atravessa normal, só arrastado). Os mobs são empurrados no servidor (HazardService). Só movimento: sem dano.

local CollectionService: CollectionService = game:GetService("CollectionService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local Motion = require(Shared:WaitForChild("Motion"))

local localPlayer = Players.LocalPlayer

local CurrentController = {}

local active: BasePart? = nil -- raiz com a correnteza ligada

local function step()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local inside: BasePart? = nil
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		for _, box in CollectionService:GetTagged(Keys.Tags.Current) do
			if box:IsA("BasePart") then
				local localPos = box.CFrame:PointToObjectSpace(root.Position)
				local half = box.Size / 2
				if
					math.abs(localPos.X) <= half.X
					and math.abs(localPos.Z) <= half.Z
					and math.abs(localPos.Y) <= half.Y + 3
				then
					inside = box
					break
				end
			end
		end
	end
	local box = inside
	if box and root and root:IsA("BasePart") and humanoid then
		local direction = box:GetAttribute("Direcao")
		local speed = box:GetAttribute("Velocidade")
		if typeof(direction) == "Vector3" and typeof(speed) == "number" then
			local own = humanoid.MoveDirection:Dot(direction) * humanoid.WalkSpeed
			Motion.setCurrent(root, direction, speed, own)
			active = root
			return
		end
	end
	local previous = active
	if previous then
		if previous.Parent then
			Motion.setCurrent(previous, nil, 0, 0)
		end
		active = nil
	end
end

function CurrentController.init() end

function CurrentController.start()
	RunService.Heartbeat:Connect(step)
end

return CurrentController
