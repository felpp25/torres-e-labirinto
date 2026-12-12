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
-- As malhas da luva e do soco vieram do .py com a origem no meio da peça (dedos +Y, frente +Z) e foram encaixadas à mão
-- em 08/12 (APPROVED, aprovado pelo designer). Aqui elas são convertidas UMA VEZ para a peça vestida, usando o avatar de
-- referência (REF, medido no Play em 12/12): no avatar de referência a peça sai exatamente como foi aprovada; nos
-- outros, o AvatarCompatibility move e escala pelo corpo. As botas (e as peças novas) já vêm do .py VESTIDAS, relativas
-- ao ponto de encaixe (malha <Forma>_<Marca>_<Categoria>_<Lado>_<papel>): só ganham o Handle e a Medida (WORN).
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
	BotasCombatenteA_Cristal_Bota_D_Couro = Vector3.new(0.005, -0.078, -0.256),
	BotasCombatenteA_Cristal_Bota_D_Sola = Vector3.new(0.005, -0.297, -0.266),
	BotasCombatenteA_Cristal_Bota_E_Couro = Vector3.new(-0.005, -0.078, -0.256),
	BotasCombatenteA_Cristal_Bota_E_Sola = Vector3.new(-0.005, -0.297, -0.266),
	BotasCombatenteA_Cristal_Cano_D_Couro = Vector3.new(0.0, 0.09, 0.0),
	BotasCombatenteA_Cristal_Cano_D_Dobra = Vector3.new(0.0, 0.48, 0.0),
	BotasCombatenteA_Cristal_Cano_D_Faixa = Vector3.new(0.0, 0.08, 0.0),
	BotasCombatenteA_Cristal_Cano_D_Pedra = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatenteA_Cristal_Cano_D_PedraRaro = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatenteA_Cristal_Cano_E_Couro = Vector3.new(0.0, 0.09, 0.0),
	BotasCombatenteA_Cristal_Cano_E_Dobra = Vector3.new(0.0, 0.48, 0.0),
	BotasCombatenteA_Cristal_Cano_E_Faixa = Vector3.new(0.0, 0.08, 0.0),
	BotasCombatenteA_Cristal_Cano_E_Pedra = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatenteA_Cristal_Cano_E_PedraRaro = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatenteA_Osso_Bota_D_Couro = Vector3.new(0.005, -0.078, -0.256),
	BotasCombatenteA_Osso_Bota_D_Sola = Vector3.new(0.005, -0.297, -0.266),
	BotasCombatenteA_Osso_Bota_E_Couro = Vector3.new(-0.005, -0.078, -0.256),
	BotasCombatenteA_Osso_Bota_E_Sola = Vector3.new(-0.005, -0.297, -0.266),
	BotasCombatenteA_Osso_Cano_D_Couro = Vector3.new(0.0, 0.09, 0.0),
	BotasCombatenteA_Osso_Cano_D_Dobra = Vector3.new(0.0, 0.48, 0.0),
	BotasCombatenteA_Osso_Cano_D_Faixa = Vector3.new(0.0, 0.08, 0.0),
	BotasCombatenteA_Osso_Cano_D_Pedra = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatenteA_Osso_Cano_D_PedraRaro = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatenteA_Osso_Cano_E_Couro = Vector3.new(0.0, 0.09, 0.0),
	BotasCombatenteA_Osso_Cano_E_Dobra = Vector3.new(0.0, 0.48, 0.0),
	BotasCombatenteA_Osso_Cano_E_Faixa = Vector3.new(0.0, 0.08, 0.0),
	BotasCombatenteA_Osso_Cano_E_Pedra = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatenteA_Osso_Cano_E_PedraRaro = Vector3.new(0.0, 0.08, -0.56),
	BotasCombatenteB_Cristal_Bota_D_Couro = Vector3.new(0.005, -0.078, -0.256),
	BotasCombatenteB_Cristal_Bota_D_Sola = Vector3.new(0.005, -0.297, -0.266),
	BotasCombatenteB_Cristal_Bota_D_Tiras = Vector3.new(0.005, -0.066, -0.43),
	BotasCombatenteB_Cristal_Bota_E_Couro = Vector3.new(-0.005, -0.078, -0.256),
	BotasCombatenteB_Cristal_Bota_E_Sola = Vector3.new(-0.005, -0.297, -0.266),
	BotasCombatenteB_Cristal_Bota_E_Tiras = Vector3.new(-0.005, -0.066, -0.43),
	BotasCombatenteB_Cristal_Cano_D_Couro = Vector3.new(0.0, 0.07, 0.0),
	BotasCombatenteB_Cristal_Cano_D_Faixa = Vector3.new(0.0, 0.4, 0.0),
	BotasCombatenteB_Cristal_Cano_D_Pedra = Vector3.new(0.0, 0.2, -0.63),
	BotasCombatenteB_Cristal_Cano_D_PedraRaro = Vector3.new(0.0, 0.2, -0.63),
	BotasCombatenteB_Cristal_Cano_D_Placa = Vector3.new(0.0, 0.12, -0.55),
	BotasCombatenteB_Cristal_Cano_D_Tiras = Vector3.new(0.0, 0.11, 0.001),
	BotasCombatenteB_Cristal_Cano_E_Couro = Vector3.new(0.0, 0.07, 0.0),
	BotasCombatenteB_Cristal_Cano_E_Faixa = Vector3.new(0.0, 0.4, 0.0),
	BotasCombatenteB_Cristal_Cano_E_Pedra = Vector3.new(0.0, 0.2, -0.63),
	BotasCombatenteB_Cristal_Cano_E_PedraRaro = Vector3.new(0.0, 0.2, -0.63),
	BotasCombatenteB_Cristal_Cano_E_Placa = Vector3.new(0.0, 0.12, -0.55),
	BotasCombatenteB_Cristal_Cano_E_Tiras = Vector3.new(0.0, 0.11, 0.001),
	BotasCombatenteB_Osso_Bota_D_Couro = Vector3.new(0.005, -0.078, -0.256),
	BotasCombatenteB_Osso_Bota_D_Sola = Vector3.new(0.005, -0.297, -0.266),
	BotasCombatenteB_Osso_Bota_D_Tiras = Vector3.new(0.005, -0.066, -0.43),
	BotasCombatenteB_Osso_Bota_E_Couro = Vector3.new(-0.005, -0.078, -0.256),
	BotasCombatenteB_Osso_Bota_E_Sola = Vector3.new(-0.005, -0.297, -0.266),
	BotasCombatenteB_Osso_Bota_E_Tiras = Vector3.new(-0.005, -0.066, -0.43),
	BotasCombatenteB_Osso_Cano_D_Couro = Vector3.new(0.0, 0.07, 0.0),
	BotasCombatenteB_Osso_Cano_D_Faixa = Vector3.new(0.0, 0.4, 0.0),
	BotasCombatenteB_Osso_Cano_D_Pedra = Vector3.new(0.0, 0.2, -0.63),
	BotasCombatenteB_Osso_Cano_D_PedraRaro = Vector3.new(0.0, 0.2, -0.63),
	BotasCombatenteB_Osso_Cano_D_Placa = Vector3.new(0.0, 0.12, -0.55),
	BotasCombatenteB_Osso_Cano_D_Tiras = Vector3.new(0.0, 0.11, 0.001),
	BotasCombatenteB_Osso_Cano_E_Couro = Vector3.new(0.0, 0.07, 0.0),
	BotasCombatenteB_Osso_Cano_E_Faixa = Vector3.new(0.0, 0.4, 0.0),
	BotasCombatenteB_Osso_Cano_E_Pedra = Vector3.new(0.0, 0.2, -0.63),
	BotasCombatenteB_Osso_Cano_E_PedraRaro = Vector3.new(0.0, 0.2, -0.63),
	BotasCombatenteB_Osso_Cano_E_Placa = Vector3.new(0.0, 0.12, -0.55),
	BotasCombatenteB_Osso_Cano_E_Tiras = Vector3.new(0.0, 0.11, 0.001),
	BotasGuardiaoA_Cristal_Bota_D_Couro = Vector3.new(0.005, -0.068, -0.256),
	BotasGuardiaoA_Cristal_Bota_D_Placa = Vector3.new(0.005, -0.107, -0.787),
	BotasGuardiaoA_Cristal_Bota_D_Sola = Vector3.new(0.005, -0.282, -0.266),
	BotasGuardiaoA_Cristal_Bota_E_Couro = Vector3.new(-0.005, -0.068, -0.256),
	BotasGuardiaoA_Cristal_Bota_E_Placa = Vector3.new(-0.005, -0.107, -0.787),
	BotasGuardiaoA_Cristal_Bota_E_Sola = Vector3.new(-0.005, -0.282, -0.266),
	BotasGuardiaoA_Cristal_Cano_D_Couro = Vector3.new(0.0, 0.13, 0.0),
	BotasGuardiaoA_Cristal_Cano_D_Faixa = Vector3.new(0.0, 0.51, 0.0),
	BotasGuardiaoA_Cristal_Cano_D_Nos = Vector3.new(0.0, 0.14, -0.663),
	BotasGuardiaoA_Cristal_Cano_D_Pedra = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiaoA_Cristal_Cano_D_PedraRaro = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiaoA_Cristal_Cano_D_Placa = Vector3.new(0.0, 0.216, -0.59),
	BotasGuardiaoA_Cristal_Cano_E_Couro = Vector3.new(0.0, 0.13, 0.0),
	BotasGuardiaoA_Cristal_Cano_E_Faixa = Vector3.new(0.0, 0.51, 0.0),
	BotasGuardiaoA_Cristal_Cano_E_Nos = Vector3.new(0.0, 0.14, -0.663),
	BotasGuardiaoA_Cristal_Cano_E_Pedra = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiaoA_Cristal_Cano_E_PedraRaro = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiaoA_Cristal_Cano_E_Placa = Vector3.new(0.0, 0.216, -0.59),
	BotasGuardiaoA_Osso_Bota_D_Couro = Vector3.new(0.005, -0.068, -0.256),
	BotasGuardiaoA_Osso_Bota_D_Placa = Vector3.new(0.005, -0.107, -0.787),
	BotasGuardiaoA_Osso_Bota_D_Sola = Vector3.new(0.005, -0.282, -0.266),
	BotasGuardiaoA_Osso_Bota_E_Couro = Vector3.new(-0.005, -0.068, -0.256),
	BotasGuardiaoA_Osso_Bota_E_Placa = Vector3.new(-0.005, -0.107, -0.787),
	BotasGuardiaoA_Osso_Bota_E_Sola = Vector3.new(-0.005, -0.282, -0.266),
	BotasGuardiaoA_Osso_Cano_D_Couro = Vector3.new(0.0, 0.13, 0.0),
	BotasGuardiaoA_Osso_Cano_D_Faixa = Vector3.new(0.0, 0.51, 0.0),
	BotasGuardiaoA_Osso_Cano_D_Nos = Vector3.new(0.0, 0.14, -0.663),
	BotasGuardiaoA_Osso_Cano_D_Pedra = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiaoA_Osso_Cano_D_PedraRaro = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiaoA_Osso_Cano_D_Placa = Vector3.new(0.0, 0.216, -0.59),
	BotasGuardiaoA_Osso_Cano_E_Couro = Vector3.new(0.0, 0.13, 0.0),
	BotasGuardiaoA_Osso_Cano_E_Faixa = Vector3.new(0.0, 0.51, 0.0),
	BotasGuardiaoA_Osso_Cano_E_Nos = Vector3.new(0.0, 0.14, -0.663),
	BotasGuardiaoA_Osso_Cano_E_Pedra = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiaoA_Osso_Cano_E_PedraRaro = Vector3.new(0.0, 0.22, -0.66),
	BotasGuardiaoA_Osso_Cano_E_Placa = Vector3.new(0.0, 0.216, -0.59),
	BotasGuardiaoB_Cristal_Bota_D_Couro = Vector3.new(0.005, -0.068, -0.256),
	BotasGuardiaoB_Cristal_Bota_D_Placa = Vector3.new(0.005, -0.087, -0.215),
	BotasGuardiaoB_Cristal_Bota_D_Sola = Vector3.new(0.005, -0.282, -0.266),
	BotasGuardiaoB_Cristal_Bota_E_Couro = Vector3.new(-0.005, -0.068, -0.256),
	BotasGuardiaoB_Cristal_Bota_E_Placa = Vector3.new(-0.005, -0.087, -0.215),
	BotasGuardiaoB_Cristal_Bota_E_Sola = Vector3.new(-0.005, -0.282, -0.266),
	BotasGuardiaoB_Cristal_Cano_D_Couro = Vector3.new(0.0, 0.11, 0.0),
	BotasGuardiaoB_Cristal_Cano_D_Metal = Vector3.new(0.0, 0.48, 0.0),
	BotasGuardiaoB_Cristal_Cano_D_Nos = Vector3.new(0.555, 0.13, 0.0),
	BotasGuardiaoB_Cristal_Cano_D_Pedra = Vector3.new(0.0, 0.14, -0.59),
	BotasGuardiaoB_Cristal_Cano_D_PedraRaro = Vector3.new(0.0, 0.14, -0.59),
	BotasGuardiaoB_Cristal_Cano_D_Placa = Vector3.new(0.0, 0.125, 0.0),
	BotasGuardiaoB_Cristal_Cano_E_Couro = Vector3.new(0.0, 0.11, 0.0),
	BotasGuardiaoB_Cristal_Cano_E_Metal = Vector3.new(0.0, 0.48, 0.0),
	BotasGuardiaoB_Cristal_Cano_E_Nos = Vector3.new(-0.555, 0.13, 0.0),
	BotasGuardiaoB_Cristal_Cano_E_Pedra = Vector3.new(0.0, 0.14, -0.59),
	BotasGuardiaoB_Cristal_Cano_E_PedraRaro = Vector3.new(0.0, 0.14, -0.59),
	BotasGuardiaoB_Cristal_Cano_E_Placa = Vector3.new(0.0, 0.125, 0.0),
	BotasGuardiaoB_Osso_Bota_D_Couro = Vector3.new(0.005, -0.068, -0.256),
	BotasGuardiaoB_Osso_Bota_D_Placa = Vector3.new(0.005, -0.087, -0.215),
	BotasGuardiaoB_Osso_Bota_D_Sola = Vector3.new(0.005, -0.282, -0.266),
	BotasGuardiaoB_Osso_Bota_E_Couro = Vector3.new(-0.005, -0.068, -0.256),
	BotasGuardiaoB_Osso_Bota_E_Placa = Vector3.new(-0.005, -0.087, -0.215),
	BotasGuardiaoB_Osso_Bota_E_Sola = Vector3.new(-0.005, -0.282, -0.266),
	BotasGuardiaoB_Osso_Cano_D_Couro = Vector3.new(0.0, 0.11, 0.0),
	BotasGuardiaoB_Osso_Cano_D_Metal = Vector3.new(0.0, 0.48, 0.0),
	BotasGuardiaoB_Osso_Cano_D_Nos = Vector3.new(0.555, 0.13, 0.0),
	BotasGuardiaoB_Osso_Cano_D_Pedra = Vector3.new(0.0, 0.14, -0.59),
	BotasGuardiaoB_Osso_Cano_D_PedraRaro = Vector3.new(0.0, 0.14, -0.59),
	BotasGuardiaoB_Osso_Cano_D_Placa = Vector3.new(0.0, 0.125, 0.0),
	BotasGuardiaoB_Osso_Cano_E_Couro = Vector3.new(0.0, 0.11, 0.0),
	BotasGuardiaoB_Osso_Cano_E_Metal = Vector3.new(0.0, 0.48, 0.0),
	BotasGuardiaoB_Osso_Cano_E_Nos = Vector3.new(-0.555, 0.13, 0.0),
	BotasGuardiaoB_Osso_Cano_E_Pedra = Vector3.new(0.0, 0.14, -0.59),
	BotasGuardiaoB_Osso_Cano_E_PedraRaro = Vector3.new(0.0, 0.14, -0.59),
	BotasGuardiaoB_Osso_Cano_E_Placa = Vector3.new(0.0, 0.125, 0.0),
	Luvas_Cristal_D_Faixa = Vector3.new(0.0, -0.56, 0.0),
	Luvas_Cristal_D_Luva = Vector3.new(-0.168, 0.285, 0.0),
	Luvas_Cristal_D_Nos = Vector3.new(0.0, 0.46, 0.31),
	Luvas_Cristal_D_Pedra = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Cristal_D_PedraRaro = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Cristal_D_Placa = Vector3.new(0.0, 0.1, 0.25),
	Luvas_Cristal_D_Punho = Vector3.new(0.0, -0.72, 0.0),
	Luvas_Cristal_E_Faixa = Vector3.new(0.0, -0.56, 0.0),
	Luvas_Cristal_E_Luva = Vector3.new(0.168, 0.285, 0.0),
	Luvas_Cristal_E_Nos = Vector3.new(0.0, 0.46, 0.31),
	Luvas_Cristal_E_Pedra = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Cristal_E_PedraRaro = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Cristal_E_Placa = Vector3.new(0.0, 0.1, 0.25),
	Luvas_Cristal_E_Punho = Vector3.new(0.0, -0.72, 0.0),
	Luvas_Osso_D_Faixa = Vector3.new(0.0, -0.56, 0.0),
	Luvas_Osso_D_Luva = Vector3.new(-0.168, 0.285, 0.0),
	Luvas_Osso_D_Nos = Vector3.new(0.0, 0.42, 0.27),
	Luvas_Osso_D_Pedra = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Osso_D_PedraRaro = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Osso_D_Placa = Vector3.new(0.0, 0.1, 0.25),
	Luvas_Osso_D_Punho = Vector3.new(0.0, -0.72, 0.0),
	Luvas_Osso_E_Faixa = Vector3.new(0.0, -0.56, 0.0),
	Luvas_Osso_E_Luva = Vector3.new(0.168, 0.285, 0.0),
	Luvas_Osso_E_Nos = Vector3.new(0.0, 0.42, 0.27),
	Luvas_Osso_E_Pedra = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Osso_E_PedraRaro = Vector3.new(0.0, -0.56, 0.6),
	Luvas_Osso_E_Placa = Vector3.new(0.0, 0.1, 0.25),
	Luvas_Osso_E_Punho = Vector3.new(0.0, -0.72, 0.0),
	Soco_Cristal_Cabo = Vector3.new(0.0, -0.62, 0.0),
	Soco_Cristal_Hastes = Vector3.new(0.0, -0.15, -0.06),
	Soco_Cristal_Metal = Vector3.new(0.0, 0.059, 0.0),
	Soco_Cristal_Pedra = Vector3.new(0.0, 0.56, 0.04),
	Soco_Cristal_PedraRaro = Vector3.new(0.0, 0.56, 0.04),
	Soco_Cristal_Tiras = Vector3.new(0.0, -0.62, 0.0),
	Soco_Osso_Cabo = Vector3.new(0.0, -0.62, 0.0),
	Soco_Osso_Hastes = Vector3.new(0.0, -0.15, -0.06),
	Soco_Osso_Metal = Vector3.new(0.0, 0.059, 0.0),
	Soco_Osso_Pedra = Vector3.new(0.0, 0.42, 0.12),
	Soco_Osso_PedraRaro = Vector3.new(0.0, 0.42, 0.12),
	Soco_Osso_Tiras = Vector3.new(0.0, -0.62, 0.0),
}

-- Avatar de referência (o do designer, R15, escalas 1; medido no Play em 12/12). Juntas de repouso sem giro: os eixos
-- da mão são os do personagem.
local REF = {
	hand = Vector3.new(0.7531, 0.8905, 0.7729), -- LeftHand / RightHand
	lowerArm = Vector3.new(0.8119, 1.1605, 0.9023), -- LeftLowerArm / RightLowerArm
	wrist = { -- WristRigAttachment, no espaço da mão
		E = Vector3.new(0.0440, 0.2336, 0.1241),
		D = Vector3.new(-0.0443, 0.2333, 0.1241),
	},
	-- as botas foram modeladas no pé DIREITO (a esquerda é a direita espelhada): as duas usam as medidas dele
	foot = Vector3.new(0.8362, 0.6279, 1.2425), -- RightFoot
	ankle = Vector3.new(-0.0046, 0.0327, 0.2556), -- RightAnkleRigAttachment, no espaço do pé
	lowerLeg = Vector3.new(0.7420, 1.0774, 0.8213), -- RightLowerLeg
}

-- Medida das peças vestidas (a regra do GearFit no avatar de referência).
local LEG_THICKNESS = (REF.lowerLeg.X + REF.lowerLeg.Z) / 2
local WORN: { [string]: Vector3 } = {
	Bota = Vector3.new(REF.lowerLeg.X, REF.ankle.Y + REF.foot.Y / 2, REF.foot.Z), -- "Pe": canela, tornozelo-sola, pé
	Cano = Vector3.new(REF.lowerLeg.X, LEG_THICKNESS, REF.lowerLeg.Z), -- "Canela": largura, grossura, profundidade
}

-- Encaixe aprovado em 08/12 (era o GearVisuals.fits). Escala uniforme: o tamanho `span` do modelo no eixo `ref` vira
-- `cover` vezes a mão nesse eixo; o ponto `center` do modelo vai para o ponto `at` da mão (frações do tamanho dela).
-- `axes` = direção, no espaço da mão, de cada eixo do modelo (x, y, z), por lado.
local X, Y, Z = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis
type Approved = {
	category: string,
	axes: { E: { Vector3 }, D: { Vector3 } },
	ref: number,
	span: number,
	cover: number,
	center: Vector3,
	at: Vector3,
}
local APPROVED: { [string]: Approved } = {
	-- substitui a mão: dedos do modelo (+Y) para a ponta dos dedos, dorso (+Z) para fora do corpo, polegar para a frente
	Luvas = {
		category = "Luva",
		axes = { E = { -Z, -Y, -X }, D = { Z, -Y, X } },
		ref = 2,
		span = 1.45,
		cover = 1.3,
		center = Vector3.new(0, 0.275, 0),
		at = Vector3.zero,
	},
	-- na lateral de fora do punho: anéis à mostra, pedras embaixo (para o golpe), cabo em cima
	Soco = {
		category = "Soco",
		axes = { E = { -Z, -Y, -X }, D = { Z, -Y, X } },
		ref = 1,
		span = 2.26,
		cover = 1.3,
		center = Vector3.new(0, 0, -0.95),
		at = Vector3.new(0, -0.225, 0),
	},
}

local function span(size: Vector3, direction: Vector3): number
	return math.abs(direction.X) * size.X + math.abs(direction.Y) * size.Y + math.abs(direction.Z) * size.Z
end

-- Ponto de encaixe no avatar de referência (espaço da mão) e a medida de referência, pela regra da categoria.
local function referenceAnchor(category: GearFit.Category, side: GearFit.Side): (CFrame, number)
	local anchor: CFrame
	if category.anchor == "Junta" then
		anchor = CFrame.new(REF.wrist[side])
	else -- FaceDeFora
		anchor = CFrame.new((if side == "D" then 1 else -1) * REF.hand.X / 2, 0, 0)
	end
	local measure = if category.measure == "GrossuraDoPai" then (REF.lowerArm.X + REF.lowerArm.Z) / 2 else REF.hand.Z
	return anchor, measure
end

local source = InsertService:LoadAsset(ASSET_ID)
local meshes: { [string]: MeshPart } = {}
for _, d in source:GetDescendants() do
	if d:IsA("MeshPart") then
		meshes[d.Name] = d
	end
end

-- malhas de cada forma do .py: "Luvas_Osso_E" -> { papel -> malha }
local shapesFromPy: { [string]: { [string]: string } } = {}
for meshName in CENTERS do
	local shape, role = string.match(meshName, "^(.+)_([^_]+)$")
	assert(shape and role, `nome inesperado: {meshName}`)
	shapesFromPy[shape] = shapesFromPy[shape] or {}
	shapesFromPy[shape][role] = meshName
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
local function addMesh(model: Model, handle: BasePart, mesh: MeshPart, role: string, cframe: CFrame, scale: number)
	local part = mesh:Clone()
	part.Name = role
	part.Size = mesh.Size * scale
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

-- Peças vestidas: "BotasCombatenteA_Osso" -> "Bota_D" -> papel -> malha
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
			addMesh(model, handle, mesh, role, CFrame.new(CENTERS[meshName]) * CFrame.Angles(0, math.pi, 0), 1)
		end
		model.Parent = shapeFolder
		pieces += 1
	end
end
for shape, approved in APPROVED do
	local category = GearFit.categories[approved.category]
	assert(category, `categoria desconhecida: {approved.category}`)
	for _, suffix in { "Osso", "Cristal" } do
		local shapeFolder = Instance.new("Folder")
		shapeFolder.Name = GearFit.folderName(shape, suffix)
		shapeFolder.Parent = folder
		for _, side: GearFit.Side in { "E", "D" } do
			-- a luva tem uma malha por mão (_E / _D); o soco é o mesmo nas duas
			local pyShape = if shapesFromPy[`{shape}_{suffix}_{side}`]
				then `{shape}_{suffix}_{side}`
				else `{shape}_{suffix}`
			local roles = shapesFromPy[pyShape]
			assert(roles, `faltam as malhas de {pyShape}`)

			local axes = approved.axes[side]
			local rotation = CFrame.fromMatrix(Vector3.zero, axes[1], axes[2], axes[3])
			local scale = span(REF.hand, axes[approved.ref]) * approved.cover / approved.span
			local placement = CFrame.new(REF.hand * approved.at) * rotation -- o `center` do modelo, no espaço da mão
			local anchor, measure = referenceAnchor(category, side)
			local model, handle = newPiece(approved.category, side, measure)
			for role, meshName in roles do
				local mesh = meshes[meshName]
				assert(mesh, `falta a malha {meshName}`)
				local center = CENTERS[meshName]
				local original = CFrame.new(center) * CFrame.Angles(0, math.pi, 0) -- a malha no modelo do .py
				local inHand = placement * CFrame.new((original.Position - approved.center) * scale) * original.Rotation
				addMesh(model, handle, mesh, role, anchor:Inverse() * inHand, scale) -- relativo ao ponto de encaixe
			end
			model.Parent = shapeFolder
			pieces += 1
		end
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
