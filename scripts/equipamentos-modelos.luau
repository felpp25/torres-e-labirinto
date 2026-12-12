--!strict
-- Cache dos equipamentos (malhas do scripts/blender/equipamentos.py) em ServerStorage.EquipamentosModelos, no padrão do
-- encaixe universal (shared/GearFit; docs/Equipamentos — padrão de produção.md).
-- NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau). Monta tudo, confere com o
-- server/Equipment/EquipmentValidator e só troca a pasta se não houver erro (devolve os erros, senão).
--
-- Estrutura: EquipamentosModelos/<Forma>_<Marca>/<Categoria>_<Lado> (ex.: Luvas_Osso/Luva_D). Cada peça é um Model
-- vestido (eixos do personagem parado: X direita, Y cima, Z trás) com o Handle (invisível, PrimaryPart) no ponto de
-- encaixe, o Attachment RPG_* nele e uma MeshPart por PAPEL presa por WeldConstraint. Attribute Medida = a medida do
-- corpo de referência (GearFit: grossura do antebraço na luva, profundidade da mão no soco) em que a peça tem a escala 1.
--
-- Todas as malhas vêm do .py VESTIDAS, relativas ao ponto de encaixe da peça (malha <Forma>_<Marca>_<Categoria>_<Lado>_
-- <papel>): aqui só ganham o Handle e a Medida (WORN). Desde 12/12 as armas do Lutador também (punho fechado + braçal).
--
-- Malha nova: rode `blender -b --factory-startup --python scripts/blender/equipamentos.py -- --glb`, suba o GLB como
-- nova versão do asset (PATCH /assets/v1/assets/{id}), copie os centros do Equipamentos.json para CENTERS e rode este
-- script. O importador gira a malha 180° em Y (ver lobby1-pedras): cada malha leva CFrame.Angles(0, π, 0).

local InsertService: InsertService = game:GetService("InsertService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService: ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local GearFit = require(ReplicatedStorage.Shared.GearFit)

local ASSET_ID = 74872521249804

-- centro da caixa de cada malha no glTF (Equipamentos.json)
local CENTERS: { [string]: Vector3 } = {
	BotasCombatente_Cristal_Bota_D_Couro = Vector3.new(0.005, -0.078, -0.256),
	BotasCombatente_Cristal_Bota_D_Sola = Vector3.new(0.005, -0.297, -0.266),
	BotasCombatente_Cristal_Bota_E_Couro = Vector3.new(-0.005, -0.078, -0.256),
	BotasCombatente_Cristal_Bota_E_Sola = Vector3.new(-0.005, -0.297, -0.266),
	BotasCombatente_Cristal_Cano_D_Couro = Vector3.new(0.0, 0.09, 0.0),
	BotasCombatente_Cristal_Cano_D_Dobra = Vector3.new(0.0, 0.48, 0.0),
	BotasCombatente_Cristal_Cano_D_Faixa = Vector3.new(0.0, 0.08, 0.0),
	BotasCombatente_Cristal_Cano_D_Pedra = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatente_Cristal_Cano_D_PedraRaro = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatente_Cristal_Cano_E_Couro = Vector3.new(0.0, 0.09, 0.0),
	BotasCombatente_Cristal_Cano_E_Dobra = Vector3.new(0.0, 0.48, 0.0),
	BotasCombatente_Cristal_Cano_E_Faixa = Vector3.new(0.0, 0.08, 0.0),
	BotasCombatente_Cristal_Cano_E_Pedra = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatente_Cristal_Cano_E_PedraRaro = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatente_Osso_Bota_D_Couro = Vector3.new(0.005, -0.078, -0.256),
	BotasCombatente_Osso_Bota_D_Sola = Vector3.new(0.005, -0.297, -0.266),
	BotasCombatente_Osso_Bota_E_Couro = Vector3.new(-0.005, -0.078, -0.256),
	BotasCombatente_Osso_Bota_E_Sola = Vector3.new(-0.005, -0.297, -0.266),
	BotasCombatente_Osso_Cano_D_Couro = Vector3.new(0.0, 0.09, 0.0),
	BotasCombatente_Osso_Cano_D_Dobra = Vector3.new(0.0, 0.48, 0.0),
	BotasCombatente_Osso_Cano_D_Faixa = Vector3.new(0.0, 0.08, 0.0),
	BotasCombatente_Osso_Cano_D_Pedra = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatente_Osso_Cano_D_PedraRaro = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatente_Osso_Cano_E_Couro = Vector3.new(0.0, 0.09, 0.0),
	BotasCombatente_Osso_Cano_E_Dobra = Vector3.new(0.0, 0.48, 0.0),
	BotasCombatente_Osso_Cano_E_Faixa = Vector3.new(0.0, 0.08, 0.0),
	BotasCombatente_Osso_Cano_E_Pedra = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatente_Osso_Cano_E_PedraRaro = Vector3.new(0.0, 0.08, -0.56),
	BotasGuardiao_Cristal_Bota_D_Couro = Vector3.new(0.005, -0.068, -0.256),
	BotasGuardiao_Cristal_Bota_D_Placa = Vector3.new(0.005, -0.107, -0.787),
	BotasGuardiao_Cristal_Bota_D_Sola = Vector3.new(0.005, -0.282, -0.266),
	BotasGuardiao_Cristal_Bota_E_Couro = Vector3.new(-0.005, -0.068, -0.256),
	BotasGuardiao_Cristal_Bota_E_Placa = Vector3.new(-0.005, -0.107, -0.787),
	BotasGuardiao_Cristal_Bota_E_Sola = Vector3.new(-0.005, -0.282, -0.266),
	BotasGuardiao_Cristal_Cano_D_Couro = Vector3.new(0.0, 0.13, 0.0),
	BotasGuardiao_Cristal_Cano_D_Faixa = Vector3.new(0.0, 0.51, 0.0),
	BotasGuardiao_Cristal_Cano_D_Nos = Vector3.new(0.0, 0.14, -0.663),
	BotasGuardiao_Cristal_Cano_D_Pedra = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiao_Cristal_Cano_D_PedraRaro = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiao_Cristal_Cano_D_Placa = Vector3.new(0.0, 0.216, -0.59),
	BotasGuardiao_Cristal_Cano_E_Couro = Vector3.new(0.0, 0.13, 0.0),
	BotasGuardiao_Cristal_Cano_E_Faixa = Vector3.new(0.0, 0.51, 0.0),
	BotasGuardiao_Cristal_Cano_E_Nos = Vector3.new(0.0, 0.14, -0.663),
	BotasGuardiao_Cristal_Cano_E_Pedra = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiao_Cristal_Cano_E_PedraRaro = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiao_Cristal_Cano_E_Placa = Vector3.new(0.0, 0.216, -0.59),
	BotasGuardiao_Osso_Bota_D_Couro = Vector3.new(0.005, -0.068, -0.256),
	BotasGuardiao_Osso_Bota_D_Placa = Vector3.new(0.005, -0.107, -0.787),
	BotasGuardiao_Osso_Bota_D_Sola = Vector3.new(0.005, -0.282, -0.266),
	BotasGuardiao_Osso_Bota_E_Couro = Vector3.new(-0.005, -0.068, -0.256),
	BotasGuardiao_Osso_Bota_E_Placa = Vector3.new(-0.005, -0.107, -0.787),
	BotasGuardiao_Osso_Bota_E_Sola = Vector3.new(-0.005, -0.282, -0.266),
	BotasGuardiao_Osso_Cano_D_Couro = Vector3.new(0.0, 0.13, 0.0),
	BotasGuardiao_Osso_Cano_D_Faixa = Vector3.new(0.0, 0.51, 0.0),
	BotasGuardiao_Osso_Cano_D_Nos = Vector3.new(0.0, 0.14, -0.663),
	BotasGuardiao_Osso_Cano_D_Pedra = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiao_Osso_Cano_D_PedraRaro = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiao_Osso_Cano_D_Placa = Vector3.new(0.0, 0.216, -0.59),
	BotasGuardiao_Osso_Cano_E_Couro = Vector3.new(0.0, 0.13, 0.0),
	BotasGuardiao_Osso_Cano_E_Faixa = Vector3.new(0.0, 0.51, 0.0),
	BotasGuardiao_Osso_Cano_E_Nos = Vector3.new(0.0, 0.14, -0.663),
	BotasGuardiao_Osso_Cano_E_Pedra = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiao_Osso_Cano_E_PedraRaro = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiao_Osso_Cano_E_Placa = Vector3.new(0.0, 0.216, -0.59),
	LuvasB_Cristal_Bracal_D_Faixa = Vector3.new(0.0, 0.19, 0.0),
	LuvasB_Cristal_Bracal_D_Nos = Vector3.new(0.634, 0.58, 0.0),
	LuvasB_Cristal_Bracal_D_Punho = Vector3.new(0.0, 0.18, 0.0),
	LuvasB_Cristal_Bracal_E_Faixa = Vector3.new(0.0, 0.19, 0.0),
	LuvasB_Cristal_Bracal_E_Nos = Vector3.new(-0.634, 0.58, 0.0),
	LuvasB_Cristal_Bracal_E_Punho = Vector3.new(0.0, 0.18, 0.0),
	LuvasB_Cristal_Luva_D_Faixa = Vector3.new(0.667, -0.406, 0.02),
	LuvasB_Cristal_Luva_D_Luva = Vector3.new(-0.007, -0.548, -0.065),
	LuvasB_Cristal_Luva_D_Nos = Vector3.new(0.646, -1.22, 0.02),
	LuvasB_Cristal_Luva_D_Pedra = Vector3.new(0.724, -0.406, 0.02),
	LuvasB_Cristal_Luva_D_PedraRaro = Vector3.new(0.724, -0.406, 0.02),
	LuvasB_Cristal_Luva_D_Placa = Vector3.new(0.478, -0.547, 0.02),
	LuvasB_Cristal_Luva_D_Punho = Vector3.new(0.0, -0.01, 0.1),
	LuvasB_Cristal_Luva_E_Faixa = Vector3.new(-0.667, -0.406, 0.02),
	LuvasB_Cristal_Luva_E_Luva = Vector3.new(0.007, -0.548, -0.065),
	LuvasB_Cristal_Luva_E_Nos = Vector3.new(-0.646, -1.22, 0.02),
	LuvasB_Cristal_Luva_E_Pedra = Vector3.new(-0.724, -0.406, 0.02),
	LuvasB_Cristal_Luva_E_PedraRaro = Vector3.new(-0.724, -0.406, 0.02),
	LuvasB_Cristal_Luva_E_Placa = Vector3.new(-0.478, -0.547, 0.02),
	LuvasB_Cristal_Luva_E_Punho = Vector3.new(0.0, -0.01, 0.1),
	LuvasB_Osso_Bracal_D_Faixa = Vector3.new(0.0, 0.19, 0.0),
	LuvasB_Osso_Bracal_D_Nos = Vector3.new(0.622, 0.586, 0.0),
	LuvasB_Osso_Bracal_D_Punho = Vector3.new(0.0, 0.18, 0.0),
	LuvasB_Osso_Bracal_E_Faixa = Vector3.new(0.0, 0.19, 0.0),
	LuvasB_Osso_Bracal_E_Nos = Vector3.new(-0.622, 0.586, 0.0),
	LuvasB_Osso_Bracal_E_Punho = Vector3.new(0.0, 0.18, 0.0),
	LuvasB_Osso_Luva_D_Faixa = Vector3.new(0.667, -0.406, 0.02),
	LuvasB_Osso_Luva_D_Luva = Vector3.new(-0.007, -0.548, -0.065),
	LuvasB_Osso_Luva_D_Nos = Vector3.new(0.633, -1.213, 0.02),
	LuvasB_Osso_Luva_D_Pedra = Vector3.new(0.724, -0.406, 0.02),
	LuvasB_Osso_Luva_D_PedraRaro = Vector3.new(0.724, -0.406, 0.02),
	LuvasB_Osso_Luva_D_Placa = Vector3.new(0.478, -0.547, 0.02),
	LuvasB_Osso_Luva_D_Punho = Vector3.new(0.0, -0.01, 0.1),
	LuvasB_Osso_Luva_E_Faixa = Vector3.new(-0.667, -0.406, 0.02),
	LuvasB_Osso_Luva_E_Luva = Vector3.new(0.007, -0.548, -0.065),
	LuvasB_Osso_Luva_E_Nos = Vector3.new(-0.633, -1.213, 0.02),
	LuvasB_Osso_Luva_E_Pedra = Vector3.new(-0.724, -0.406, 0.02),
	LuvasB_Osso_Luva_E_PedraRaro = Vector3.new(-0.724, -0.406, 0.02),
	LuvasB_Osso_Luva_E_Placa = Vector3.new(-0.478, -0.547, 0.02),
	LuvasB_Osso_Luva_E_Punho = Vector3.new(0.0, -0.01, 0.1),
	Luvas_Cristal_Bracal_D_Faixa = Vector3.new(0.0, 0.16, 0.0),
	Luvas_Cristal_Bracal_D_Placa = Vector3.new(0.54, 0.133, 0.0),
	Luvas_Cristal_Bracal_D_Punho = Vector3.new(0.0, 0.16, 0.0),
	Luvas_Cristal_Bracal_E_Faixa = Vector3.new(0.0, 0.16, 0.0),
	Luvas_Cristal_Bracal_E_Placa = Vector3.new(-0.54, 0.133, 0.0),
	Luvas_Cristal_Bracal_E_Punho = Vector3.new(0.0, 0.16, 0.0),
	Luvas_Cristal_Luva_D_Luva = Vector3.new(-0.006, -0.5, -0.058),
	Luvas_Cristal_Luva_D_Nos = Vector3.new(0.512, -1.0, 0.02),
	Luvas_Cristal_Luva_D_Pedra = Vector3.new(0.65, -0.344, 0.02),
	Luvas_Cristal_Luva_D_PedraRaro = Vector3.new(0.65, -0.344, 0.02),
	Luvas_Cristal_Luva_D_Placa = Vector3.new(0.559, -0.376, 0.02),
	Luvas_Cristal_Luva_D_Punho = Vector3.new(0.0, -0.01, 0.1),
	Luvas_Cristal_Luva_E_Luva = Vector3.new(0.006, -0.5, -0.058),
	Luvas_Cristal_Luva_E_Nos = Vector3.new(-0.512, -1.0, 0.02),
	Luvas_Cristal_Luva_E_Pedra = Vector3.new(-0.65, -0.344, 0.02),
	Luvas_Cristal_Luva_E_PedraRaro = Vector3.new(-0.65, -0.344, 0.02),
	Luvas_Cristal_Luva_E_Placa = Vector3.new(-0.559, -0.376, 0.02),
	Luvas_Cristal_Luva_E_Punho = Vector3.new(0.0, -0.01, 0.1),
	Luvas_Osso_Bracal_D_Faixa = Vector3.new(0.0, 0.16, 0.0),
	Luvas_Osso_Bracal_D_Placa = Vector3.new(0.54, 0.133, 0.0),
	Luvas_Osso_Bracal_D_Punho = Vector3.new(0.0, 0.16, 0.0),
	Luvas_Osso_Bracal_E_Faixa = Vector3.new(0.0, 0.16, 0.0),
	Luvas_Osso_Bracal_E_Placa = Vector3.new(-0.54, 0.133, 0.0),
	Luvas_Osso_Bracal_E_Punho = Vector3.new(0.0, 0.16, 0.0),
	Luvas_Osso_Luva_D_Luva = Vector3.new(-0.006, -0.5, -0.058),
	Luvas_Osso_Luva_D_Nos = Vector3.new(0.455, -0.89, 0.02),
	Luvas_Osso_Luva_D_Pedra = Vector3.new(0.65, -0.344, 0.02),
	Luvas_Osso_Luva_D_PedraRaro = Vector3.new(0.65, -0.344, 0.02),
	Luvas_Osso_Luva_D_Placa = Vector3.new(0.559, -0.376, 0.02),
	Luvas_Osso_Luva_D_Punho = Vector3.new(0.0, -0.01, 0.1),
	Luvas_Osso_Luva_E_Luva = Vector3.new(0.006, -0.5, -0.058),
	Luvas_Osso_Luva_E_Nos = Vector3.new(-0.455, -0.89, 0.02),
	Luvas_Osso_Luva_E_Pedra = Vector3.new(-0.65, -0.344, 0.02),
	Luvas_Osso_Luva_E_PedraRaro = Vector3.new(-0.65, -0.344, 0.02),
	Luvas_Osso_Luva_E_Placa = Vector3.new(-0.559, -0.376, 0.02),
	Luvas_Osso_Luva_E_Punho = Vector3.new(0.0, -0.01, 0.1),
	SocoB_Cristal_Bracal_D_Luva = Vector3.new(0.0, 0.15, 0.0),
	SocoB_Cristal_Bracal_D_Tiras = Vector3.new(0.0, 0.16, 0.0),
	SocoB_Cristal_Bracal_E_Luva = Vector3.new(0.0, 0.15, 0.0),
	SocoB_Cristal_Bracal_E_Tiras = Vector3.new(0.0, 0.16, 0.0),
	SocoB_Cristal_Luva_D_Luva = Vector3.new(-0.006, -0.468, -0.053),
	SocoB_Cristal_Luva_D_Metal = Vector3.new(0.268, -0.956, 0.02),
	SocoB_Cristal_Luva_D_Nos = Vector3.new(0.545, -1.241, 0.02),
	SocoB_Cristal_Luva_D_Pedra = Vector3.new(0.573, -0.834, 0.02),
	SocoB_Cristal_Luva_D_PedraRaro = Vector3.new(0.573, -0.834, 0.02),
	SocoB_Cristal_Luva_D_Tiras = Vector3.new(0.024, -0.279, 0.02),
	SocoB_Cristal_Luva_E_Luva = Vector3.new(0.006, -0.468, -0.053),
	SocoB_Cristal_Luva_E_Metal = Vector3.new(-0.268, -0.956, 0.02),
	SocoB_Cristal_Luva_E_Nos = Vector3.new(-0.545, -1.241, 0.02),
	SocoB_Cristal_Luva_E_Pedra = Vector3.new(-0.573, -0.834, 0.02),
	SocoB_Cristal_Luva_E_PedraRaro = Vector3.new(-0.573, -0.834, 0.02),
	SocoB_Cristal_Luva_E_Tiras = Vector3.new(-0.024, -0.279, 0.02),
	SocoB_Osso_Bracal_D_Luva = Vector3.new(0.0, 0.15, 0.0),
	SocoB_Osso_Bracal_D_Tiras = Vector3.new(0.0, 0.16, 0.0),
	SocoB_Osso_Bracal_E_Luva = Vector3.new(0.0, 0.15, 0.0),
	SocoB_Osso_Bracal_E_Tiras = Vector3.new(0.0, 0.16, 0.0),
	SocoB_Osso_Luva_D_Luva = Vector3.new(-0.006, -0.468, -0.053),
	SocoB_Osso_Luva_D_Metal = Vector3.new(0.268, -0.956, 0.02),
	SocoB_Osso_Luva_D_Nos = Vector3.new(0.521, -1.243, 0.02),
	SocoB_Osso_Luva_D_Pedra = Vector3.new(0.573, -0.834, 0.02),
	SocoB_Osso_Luva_D_PedraRaro = Vector3.new(0.573, -0.834, 0.02),
	SocoB_Osso_Luva_D_Tiras = Vector3.new(0.024, -0.279, 0.02),
	SocoB_Osso_Luva_E_Luva = Vector3.new(0.006, -0.468, -0.053),
	SocoB_Osso_Luva_E_Metal = Vector3.new(-0.268, -0.956, 0.02),
	SocoB_Osso_Luva_E_Nos = Vector3.new(-0.521, -1.243, 0.02),
	SocoB_Osso_Luva_E_Pedra = Vector3.new(-0.573, -0.834, 0.02),
	SocoB_Osso_Luva_E_PedraRaro = Vector3.new(-0.573, -0.834, 0.02),
	SocoB_Osso_Luva_E_Tiras = Vector3.new(-0.024, -0.279, 0.02),
	Soco_Cristal_Bracal_D_Luva = Vector3.new(0.0, 0.15, 0.0),
	Soco_Cristal_Bracal_D_Tiras = Vector3.new(0.0, 0.16, 0.0),
	Soco_Cristal_Bracal_E_Luva = Vector3.new(0.0, 0.15, 0.0),
	Soco_Cristal_Bracal_E_Tiras = Vector3.new(0.0, 0.16, 0.0),
	Soco_Cristal_Luva_D_Luva = Vector3.new(-0.006, -0.468, -0.053),
	Soco_Cristal_Luva_D_Metal = Vector3.new(0.268, -0.737, 0.02),
	Soco_Cristal_Luva_D_Nos = Vector3.new(0.325, -1.21, 0.02),
	Soco_Cristal_Luva_D_Pedra = Vector3.new(0.488, -1.041, 0.02),
	Soco_Cristal_Luva_D_PedraRaro = Vector3.new(0.488, -1.041, 0.02),
	Soco_Cristal_Luva_D_Tiras = Vector3.new(0.024, -0.279, 0.02),
	Soco_Cristal_Luva_E_Luva = Vector3.new(0.006, -0.468, -0.053),
	Soco_Cristal_Luva_E_Metal = Vector3.new(-0.268, -0.737, 0.02),
	Soco_Cristal_Luva_E_Nos = Vector3.new(-0.325, -1.21, 0.02),
	Soco_Cristal_Luva_E_Pedra = Vector3.new(-0.488, -1.041, 0.02),
	Soco_Cristal_Luva_E_PedraRaro = Vector3.new(-0.488, -1.041, 0.02),
	Soco_Cristal_Luva_E_Tiras = Vector3.new(-0.024, -0.279, 0.02),
	Soco_Osso_Bracal_D_Luva = Vector3.new(0.0, 0.15, 0.0),
	Soco_Osso_Bracal_D_Tiras = Vector3.new(0.0, 0.16, 0.0),
	Soco_Osso_Bracal_E_Luva = Vector3.new(0.0, 0.15, 0.0),
	Soco_Osso_Bracal_E_Tiras = Vector3.new(0.0, 0.16, 0.0),
	Soco_Osso_Luva_D_Luva = Vector3.new(-0.006, -0.468, -0.053),
	Soco_Osso_Luva_D_Metal = Vector3.new(0.268, -0.737, 0.02),
	Soco_Osso_Luva_D_Nos = Vector3.new(0.293, -1.163, 0.02),
	Soco_Osso_Luva_D_Pedra = Vector3.new(0.488, -1.041, 0.02),
	Soco_Osso_Luva_D_PedraRaro = Vector3.new(0.488, -1.041, 0.02),
	Soco_Osso_Luva_D_Tiras = Vector3.new(0.024, -0.279, 0.02),
	Soco_Osso_Luva_E_Luva = Vector3.new(0.006, -0.468, -0.053),
	Soco_Osso_Luva_E_Metal = Vector3.new(-0.268, -0.737, 0.02),
	Soco_Osso_Luva_E_Nos = Vector3.new(-0.293, -1.163, 0.02),
	Soco_Osso_Luva_E_Pedra = Vector3.new(-0.488, -1.041, 0.02),
	Soco_Osso_Luva_E_PedraRaro = Vector3.new(-0.488, -1.041, 0.02),
	Soco_Osso_Luva_E_Tiras = Vector3.new(-0.024, -0.279, 0.02),
}

-- Avatar de referência (o do designer, R15, escalas 1; medido em 12/12).
local REF = {
	lowerArm = Vector3.new(0.8119, 1.1605, 0.9023), -- LeftLowerArm / RightLowerArm
	-- as botas foram modeladas no pé DIREITO (a esquerda é a direita espelhada): as duas usam as medidas dele
	foot = Vector3.new(0.8362, 0.6279, 1.2425), -- RightFoot
	ankle = Vector3.new(-0.0046, 0.0327, 0.2556), -- RightAnkleRigAttachment, no espaço do pé
	lowerLeg = Vector3.new(0.7420, 1.0774, 0.8213), -- RightLowerLeg
}

-- Medida das peças vestidas (a regra do GearFit no avatar de referência).
local LEG_THICKNESS = (REF.lowerLeg.X + REF.lowerLeg.Z) / 2
local ARM_THICKNESS = (REF.lowerArm.X + REF.lowerArm.Z) / 2
local WORN: { [string]: number | Vector3 } = {
	Bota = Vector3.new(REF.lowerLeg.X, REF.ankle.Y + REF.foot.Y / 2, REF.foot.Z), -- "Pe": canela, tornozelo-sola, pé
	Cano = Vector3.new(REF.lowerLeg.X, LEG_THICKNESS, REF.lowerLeg.Z), -- "Canela": largura, grossura, profundidade
	Luva = ARM_THICKNESS, -- "GrossuraDoPai": a grossura do antebraço
	Bracal = Vector3.new(REF.lowerArm.X, ARM_THICKNESS, REF.lowerArm.Z), -- "Canela", no antebraço
}

local source = InsertService:LoadAsset(ASSET_ID)
local meshes: { [string]: MeshPart } = {}
for _, d in source:GetDescendants() do
	if d:IsA("MeshPart") then
		meshes[d.Name] = d
	end
end

local folder = Instance.new("Folder")
folder.Name = GearFit.CACHE_FOLDER
local pieces = 0

-- Model da peça com o Handle invisível no ponto de encaixe (origem) e o Attachment RPG_* nele.
local function newPiece(categoryName: string, side: GearFit.Side, measure: number | Vector3): (Model, BasePart)
	local category = GearFit.categories[categoryName]
	assert(category, `categoria desconhecida: {categoryName}`)
	local model = Instance.new("Model")
	model.Name = GearFit.pieceName(categoryName, side)
	model:SetAttribute(GearFit.ATTR_CATEGORY, categoryName)
	model:SetAttribute(GearFit.ATTR_SIDE, side)
	model:SetAttribute(GearFit.ATTR_MEASURE, measure)
	local handle = Instance.new("Part")
	handle.Name = GearFit.HANDLE
	handle.Size = Vector3.new(0.1, 0.1, 0.1)
	handle.Transparency = 1
	handle.Anchored = true
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.CastShadow = false
	handle.Massless = true
	handle.CFrame = CFrame.identity
	handle.Parent = model
	local attachment = Instance.new("Attachment")
	attachment.Name = category.attachment[side]
	attachment.Parent = handle
	model.PrimaryPart = handle
	return model, handle
end

-- Malha do cache presa no Handle (`cframe` relativo ao ponto de encaixe).
local function addMesh(model: Model, handle: BasePart, mesh: MeshPart, role: string, cframe: CFrame)
	local part = mesh:Clone()
	part.Name = role
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

-- Peças vestidas: "BotasCombatente_Osso" -> "Bota_D" -> papel -> malha
local worn: { [string]: { [string]: { [string]: string } } } = {}
for meshName in CENTERS do
	local shape, mark, category, side, role = string.match(meshName, "^([^_]+)_([^_]+)_([^_]+)_([ED])_([^_]+)$")
	if not shape or not WORN[category :: string] then
		continue
	end
	local key = GearFit.folderName(shape :: string, mark :: string)
	worn[key] = worn[key] or {}
	local name = `{category}_{side}`
	worn[key][name] = worn[key][name] or {}
	worn[key][name][role :: string] = meshName
end
for folderName, byPiece in worn do
	local shapeFolder = Instance.new("Folder")
	shapeFolder.Name = folderName
	shapeFolder.Parent = folder
	for pieceName, roles in byPiece do
		local categoryName, side = string.match(pieceName, "^(.+)_([ED])$")
		assert(categoryName and side, `peça inesperada: {pieceName}`)
		local sideName: GearFit.Side = if side == "E" then "E" else "D"
		local model, handle = newPiece(categoryName, sideName, WORN[categoryName])
		for role, meshName in roles do
			local mesh = meshes[meshName]
			assert(mesh, `falta a malha {meshName}`)
			addMesh(model, handle, mesh, role, CFrame.new(CENTERS[meshName]) * CFrame.Angles(0, math.pi, 0))
		end
		model.Parent = shapeFolder
		pieces += 1
	end
end
source:Destroy()

-- confere antes de gravar (clone do módulo: o require do Edit fica em cache)
local original = ServerScriptService.Equipment.EquipmentValidator
local copy = original:Clone()
copy.Parent = original.Parent
local ok, validator = pcall(require, copy)
copy:Destroy()
assert(ok, `não deu para carregar o validador: {validator}`)
local _, report = (validator :: any).cache(folder)
if #report.errors > 0 then
	folder:Destroy()
	return `NÃO GRAVOU ({#report.errors} erros):\n` .. table.concat(report.errors, "\n")
end
local old = ServerStorage:FindFirstChild(GearFit.CACHE_FOLDER)
if old then
	old:Destroy()
end
folder.Parent = ServerStorage
return `{pieces} peças em ServerStorage.{GearFit.CACHE_FOLDER}; avisos: {#report.warnings}\n`
	.. table.concat(report.warnings, "\n")
