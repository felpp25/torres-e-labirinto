--!strict
-- Zoom máximo da câmera dentro da torre em caverna (Guia de Designer, seção 5: ~45 studs). Fora dela (lobby, torre em
-- labirinto) volta o valor de antes. Só aparência: o servidor não depende disso.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))
local Balance = Shared:WaitForChild("Balance")
local Caverns = require(Balance:WaitForChild("Caverns"))
local Towers = require(Balance:WaitForChild("Towers"))

local localPlayer = Players.LocalPlayer

local TowerCameraController = {}

local defaultMaxZoom = localPlayer.CameraMaxZoomDistance

local function apply()
	local inRun = localPlayer:GetAttribute(Keys.InRunAttr) == true
	local towerId = localPlayer:GetAttribute(Keys.RunAttr.TowerId)
	local tower = if typeof(towerId) == "number" then Towers.byId[towerId] else nil
	local cavern = inRun and tower ~= nil and tower.layout == "Cavernas"
	-- no andar do chefão, mais longe: o Fornax tem ~40 studs
	local bossFloor = localPlayer:GetAttribute(Keys.RunAttr.IsBossFloor) == true
	local zoom = if bossFloor then Caverns.bossCameraMaxZoom else Caverns.cameraMaxZoom
	localPlayer.CameraMaxZoomDistance = if cavern then math.min(zoom, defaultMaxZoom) else defaultMaxZoom
end

function TowerCameraController.init() end

function TowerCameraController.start()
	localPlayer:GetAttributeChangedSignal(Keys.InRunAttr):Connect(apply)
	localPlayer:GetAttributeChangedSignal(Keys.RunAttr.TowerId):Connect(apply)
	localPlayer:GetAttributeChangedSignal(Keys.RunAttr.IsBossFloor):Connect(apply)
	apply()
end

return TowerCameraController
