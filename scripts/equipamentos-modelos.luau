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
-- As malhas de hoje vieram do .py com a origem no meio da peça (dedos +Y, frente +Z) e foram encaixadas à mão em 08/12
-- (APPROVED, aprovado pelo designer). Aqui elas são convertidas UMA VEZ para a peça vestida, usando o avatar de
-- referência (REF, medido no Play em 12/12): no avatar de referência a peça sai exatamente como foi aprovada; nos
-- outros, o AvatarCompatibility move e escala pelo corpo. As peças redesenhadas virão do .py já vestidas, com o ponto de
-- encaixe: aí APPROVED sai deste script.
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

			local model = Instance.new("Model")
			model.Name = GearFit.pieceName(approved.category, side)
			model:SetAttribute(GearFit.ATTR_CATEGORY, approved.category)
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

			for role, meshName in roles do
				local mesh = meshes[meshName]
				assert(mesh, `falta a malha {meshName}`)
				local center = CENTERS[meshName]
				local original = CFrame.new(center) * CFrame.Angles(0, math.pi, 0) -- a malha no modelo do .py
				local inHand = placement * CFrame.new((original.Position - approved.center) * scale) * original.Rotation
				local part = mesh:Clone()
				part.Name = role
				part.Size = mesh.Size * scale
				part.CFrame = anchor:Inverse() * inHand -- relativo ao ponto de encaixe (= Handle)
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
