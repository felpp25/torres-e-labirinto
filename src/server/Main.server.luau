--!strict
-- Ponto de entrada do servidor (único Script do servidor).
-- Carrega os serviços em ordem: primeiro todos os init() (preparar estado, conectar Remotes),
-- depois todos os start() (começar a rodar). Assim um serviço pode usar outro já inicializado.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

-- Todo serviço exporta init() e start() (mesmo que vazios).
type Service = {
	init: () -> (),
	start: () -> (),
}

local Services = script.Parent.Services

-- Ordem importa: quem é usado por outros vem antes. No start(), o RunSessionService define onde cada jogador
-- nasce (lobby ou torre) antes de o LifeService (último) fazê-los nascer; os outros já ouvem CharacterAdded.
local SERVICES: { [string]: Service } = {
	DataService = require(Services.DataService),
	ProgressionService = require(Services.ProgressionService),
	GearService = require(Services.GearService),
	GearVisualService = require(Services.GearVisualService),
	CharacterService = require(Services.CharacterService),
	GemService = require(Services.GemService),
	TowerService = require(Services.TowerService),
	ToolService = require(Services.ToolService),
	CombatService = require(Services.CombatService),
	EnemyService = require(Services.EnemyService),
	TrainingAreaService = require(Services.TrainingAreaService),
	PuzzleService = require(Services.PuzzleService),
	GrutaService = require(Services.GrutaService),
	SecretService = require(Services.SecretService),
	TrophyService = require(Services.TrophyService),
	HazardService = require(Services.HazardService),
	BossService = require(Services.BossService),
	DungeonService = require(Services.DungeonService),
	LobbyService = require(Services.LobbyService),
	ShopService = require(Services.ShopService),
	ForgeService = require(Services.ForgeService),
	ConsumableService = require(Services.ConsumableService),
	RunSessionService = require(Services.RunSessionService),
	StoryService = require(Services.StoryService),
	MissionService = require(Services.MissionService),
	NpcService = require(Services.NpcService),
	RoleplayService = require(Services.RoleplayService),
	DevService = require(Services.DevService),
	LifeService = require(Services.LifeService),
}
local SERVICE_ORDER: { string } = {
	"DataService",
	"ProgressionService",
	"GearService",
	"GearVisualService", -- arma equipada nas mãos do personagem (ouve o GearService)
	"CharacterService", -- tela de personagem: criar, trocar e apagar personagens (ouve o GearService)
	"GemService",
	"TowerService",
	"ToolService", -- ferramentas da conta (Bússola): usada pela loja e pela caverna
	"CombatService",
	"EnemyService",
	"TrainingAreaService",
	"PuzzleService",
	"GrutaService", -- grutas da caverna (Torre 1): usa o PuzzleService para as placas do Portal
	"SecretService", -- segredos da caverna (Vereda Oculta, Tábuas, Baú): usado pelo DungeonService
	"TrophyService", -- troféus da conta (a Picareta do Fornax): usado pelo RunSessionService
	"HazardService", -- perigos dos ambientes da caverna (faísca, gêiser, correnteza nos mobs): idem
	"BossService",
	"DungeonService",
	"LobbyService",
	"ShopService",
	"ForgeService",
	"ConsumableService",
	"RunSessionService",
	"StoryService", -- antes da missão: na 1ª vitória o capítulo 1 é liberado antes de a missão começar
	"MissionService",
	"NpcService", -- depois do LobbyService (os NPCs ficam em workspace.Lobby)
	"RoleplayService", -- lanternas e a Estante dos Poceiros das áreas de roleplay (workspace.Lobby1)
	"DevService",
	"LifeService",
}

Remotes.setupServer()

for _, name in SERVICE_ORDER do
	SERVICES[name].init()
end

for _, name in SERVICE_ORDER do
	task.spawn(SERVICES[name].start)
end

print(`[Servidor] {Config.GAME_NAME} v{Config.VERSION} iniciado ({#SERVICE_ORDER} serviços)`)
