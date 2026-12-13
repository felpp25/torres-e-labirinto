--!strict
-- Mira das classes de longe (Mago, Arqueiro) e dos golpes que caem num ponto.
-- PC (teclado e mouse): para onde o mouse aponta no chão. Celular e controle: a frente do personagem. Nos dois casos a
-- assistência puxa para o inimigo mais perto dentro do ângulo (a mesma conta do servidor, Formulas.snapAim), só para o
-- personagem virar para onde o tiro vai: quem decide o alvo é o servidor.

local CollectionService: CollectionService = game:GetService("CollectionService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService: UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Formulas = require(Shared:WaitForChild("Formulas"))
local Keys = require(Shared:WaitForChild("Keys"))

local RAY_LENGTH = 600
local MIN_MOUSE_DISTANCE = 1.5 -- mouse em cima do personagem: vale a frente dele

local Aim = {}

function Aim.usesMouse(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

function Aim.enemyPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, instance in CollectionService:GetTagged(Keys.Tags.Enemy) do
		if instance:IsA("Model") and instance.PrimaryPart then
			table.insert(positions, instance.PrimaryPart.Position)
		end
	end
	return positions
end

local function characters(): { Instance }
	local list: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

-- Ponto do mundo sob o mouse (chão, parede ou inimigo; personagens não contam). Sem nada embaixo: o plano dos pés.
function Aim.mousePoint(root: BasePart): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local location = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(location.X, location.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = characters()
	params.IgnoreWater = true
	local result = workspace:Raycast(ray.Origin, ray.Direction * RAY_LENGTH, params)
	if result then
		return result.Position
	end
	local feetY = root.Position.Y - 3
	if math.abs(ray.Direction.Y) < 1e-3 then
		return nil
	end
	local distance = (feetY - ray.Origin.Y) / ray.Direction.Y
	if distance <= 0 then
		return nil
	end
	return ray.Origin + ray.Direction * distance
end

function Aim.facing(root: BasePart): Vector3
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	return if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1)
end

-- Direção do tiro (horizontal, unitária): mouse no PC, a frente nos outros; puxada para um inimigo a até `angle` graus.
function Aim.direction(root: BasePart, range: number, angle: number): Vector3
	local base = Aim.facing(root)
	if Aim.usesMouse() then
		local point = Aim.mousePoint(root)
		if point then
			local offset = (point - root.Position) * Vector3.new(1, 0, 1)
			if offset.Magnitude > MIN_MOUSE_DISTANCE then
				base = offset.Unit
			end
		end
	end
	local snapped = Formulas.snapAim(root.Position, base, Aim.enemyPositions(), range, angle)
	return snapped
end

-- Ponto no chão onde cai um efeito de área (Chuva de Flechas), até `maxRange` do personagem. nil = sem mouse (o
-- servidor escolhe o alvo).
function Aim.groundPoint(root: BasePart, maxRange: number): Vector3?
	if not Aim.usesMouse() then
		return nil
	end
	local point = Aim.mousePoint(root)
	if not point then
		return nil
	end
	local offset = (point - root.Position) * Vector3.new(1, 0, 1)
	if offset.Magnitude > maxRange then
		local clamped = offset.Unit * maxRange
		return Vector3.new(root.Position.X + clamped.X, point.Y, root.Position.Z + clamped.Z)
	end
	return point
end

return Aim
