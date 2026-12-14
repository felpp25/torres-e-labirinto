--!strict
-- Ponto de entrada do cliente (único LocalScript, em StarterPlayerScripts).
-- Mesmo padrão do servidor: todos os init() e depois todos os start() dos controllers.

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

-- No cliente, a replicação pode ainda não ter terminado: WaitForChild evita erro de "nil".
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

-- Todo controller exporta init() e start() (mesmo que vazios).
type Controller = {
	init: () -> (),
	start: () -> (),
}

local Controllers = script.Parent:WaitForChild("Controllers")

local CONTROLLERS: { [string]: Controller } = {
	CombatFeedbackController = require(Controllers:WaitForChild("CombatFeedbackController")),
	AttackAnimationController = require(Controllers:WaitForChild("AttackAnimationController")),
	AttackFxController = require(Controllers:WaitForChild("AttackFxController")),
	ClassFxController = require(Controllers:WaitForChild("ClassFxController")),
	FighterFxController = require(Controllers:WaitForChild("FighterFxController")),
	InputController = require(Controllers:WaitForChild("InputController")),
	SpectateController = require(Controllers:WaitForChild("SpectateController")),
	HudController = require(Controllers:WaitForChild("HudController")),
	CharacterController = require(Controllers:WaitForChild("CharacterController")),
	ShopController = require(Controllers:WaitForChild("ShopController")),
	ForgeController = require(Controllers:WaitForChild("ForgeController")),
	PotionController = require(Controllers:WaitForChild("PotionController")),
	DialogueController = require(Controllers:WaitForChild("DialogueController")),
	MissionController = require(Controllers:WaitForChild("MissionController")),
	CharacterSelectController = require(Controllers:WaitForChild("CharacterSelectController")),
	LightingController = require(Controllers:WaitForChild("LightingController")),
	BossVisualController = require(Controllers:WaitForChild("BossVisualController")),
	TowerCameraController = require(Controllers:WaitForChild("TowerCameraController")),
	CompassController = require(Controllers:WaitForChild("CompassController")),
	CaveFxController = require(Controllers:WaitForChild("CaveFxController")),
	FloorLoadingController = require(Controllers:WaitForChild("FloorLoadingController")),
	PlaceLabelController = require(Controllers:WaitForChild("PlaceLabelController")),
	MobVisualController = require(Controllers:WaitForChild("MobVisualController")),
	TabletController = require(Controllers:WaitForChild("TabletController")),
	CurrentController = require(Controllers:WaitForChild("CurrentController")),
	ShowcaseController = require(Controllers:WaitForChild("ShowcaseController")),
	FlameController = require(Controllers:WaitForChild("FlameController")),
	NoticeBoardController = require(Controllers:WaitForChild("NoticeBoardController")),
	InscriptionController = require(Controllers:WaitForChild("InscriptionController")),
	EchoCrystalController = require(Controllers:WaitForChild("EchoCrystalController")),
	NpcVisualController = require(Controllers:WaitForChild("NpcVisualController")),
}
local CONTROLLER_ORDER: { string } = {
	"LightingController",
	"HudController",
	"CharacterController",
	"ShopController",
	"ForgeController",
	"PotionController",
	"DialogueController",
	"MissionController",
	"CharacterSelectController", -- tela de personagem (1ª vez e menu Personagens)
	"CombatFeedbackController",
	"AttackAnimationController",
	"AttackFxController",
	"ClassFxController", -- efeitos do Guerreiro, do Mago e do Arqueiro (usa o kit do AttackFxController)
	"FighterFxController", -- efeitos do Lutador (o mesmo kit e o client/Vfx)
	"InputController",
	"SpectateController",
	"BossVisualController",
	"TowerCameraController",
	"CompassController",
	"CaveFxController",
	"FloorLoadingController",
	"PlaceLabelController",
	"MobVisualController",
	"TabletController",
	"CurrentController",
	"ShowcaseController",
	"FlameController",
	"NoticeBoardController",
	"InscriptionController",
	"EchoCrystalController",
	"NpcVisualController",
}

for _, name in CONTROLLER_ORDER do
	CONTROLLERS[name].init()
end

for _, name in CONTROLLER_ORDER do
	task.spawn(CONTROLLERS[name].start)
end

print(`[Cliente] {Players.LocalPlayer.Name} conectado ({Config.GAME_NAME} v{Config.VERSION})`)
