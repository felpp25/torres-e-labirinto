--!strict
-- Confere as peças do cache (ServerStorage.EquipamentosModelos) contra o padrão do encaixe universal (shared/GearFit;
-- docs/Equipamentos — padrão de produção.md). Roda quando o servidor sobe (peça com erro não é usada e o console diz
-- o porquê) e no fim do scripts/equipamentos-modelos.luau (a montagem não grava um cache com erro).
--
-- Padrão de uma peça: Model "<Categoria>_<Lado>" com os Attributes Categoria, Lado e Medida; PrimaryPart "Handle" com o
-- Attachment RPG_* da categoria e do lado; cada malha presa no Handle por WeldConstraint; sem scripts, Humanoid,
-- Accessory, Tool, assentos, prompts ou outras soldas; tamanho dentro dos limites.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Gear = require(Shared.Balance.Gear)
local GearFit = require(Shared.GearFit)
local GearVisuals = require(Shared.GearVisuals)
local EquipmentFitting = require(script.Parent.EquipmentFitting)

local EquipmentValidator = {}

export type Report = { errors: { string }, warnings: { string } }

local FORBIDDEN: { string } = {
	"LuaSourceContainer",
	"Humanoid",
	"Accessory",
	"Tool",
	"Seat",
	"VehicleSeat",
	"ClickDetector",
	"ProximityPrompt",
	"JointInstance",
}

local function weldedToHandle(part: BasePart, handle: BasePart, model: Model): boolean
	for _, d in model:GetDescendants() do
		if
			d:IsA("WeldConstraint")
			and d.Enabled
			and ((d.Part0 == part and d.Part1 == handle) or (d.Part0 == handle and d.Part1 == part))
		then
			return true
		end
	end
	return false
end

-- Confere uma peça. `expected` = a categoria e o lado que a pasta pede (nil = só o padrão).
function EquipmentValidator.piece(piece: Instance, expected: GearFit.PieceRef?): Report
	local errors: { string } = {}
	local warnings: { string } = {}
	local path = piece:GetFullName()
	local function fail(message: string)
		table.insert(errors, `{path}: {message}`)
	end
	if not piece:IsA("Model") then
		fail("não é um Model")
		return { errors = errors, warnings = warnings }
	end

	local categoryName = piece:GetAttribute(GearFit.ATTR_CATEGORY)
	local side = piece:GetAttribute(GearFit.ATTR_SIDE)
	local measure = piece:GetAttribute(GearFit.ATTR_MEASURE)
	local category = if typeof(categoryName) == "string" then GearFit.categories[categoryName] else nil
	if not category then
		fail(`Attribute {GearFit.ATTR_CATEGORY} ausente ou desconhecido ({tostring(categoryName)})`)
	end
	if side ~= "E" and side ~= "D" then
		fail(`Attribute {GearFit.ATTR_SIDE} tem de ser "E" ou "D" ({tostring(side)})`)
	end
	if category and GearFit.perAxis(category) then
		if typeof(measure) ~= "Vector3" or measure.X <= 0 or measure.Y <= 0 or measure.Z <= 0 then
			fail(`Attribute {GearFit.ATTR_MEASURE} tem de ser um Vector3 > 0 (medida por eixo; {tostring(measure)})`)
		end
	elseif typeof(measure) ~= "number" or measure <= 0 then
		fail(`Attribute {GearFit.ATTR_MEASURE} tem de ser um número > 0 ({tostring(measure)})`)
	end
	if typeof(categoryName) == "string" and (side == "E" or side == "D") then
		local sideName: GearFit.Side = side
		if piece.Name ~= GearFit.pieceName(categoryName, sideName) then
			fail(`o nome tem de ser {GearFit.pieceName(categoryName, sideName)}`)
		end
		if expected and (expected.category ~= categoryName or expected.side ~= sideName) then
			fail(`a forma pede {GearFit.pieceName(expected.category, expected.side)}`)
		end
	end

	local handle = piece.PrimaryPart
	if not handle or handle.Name ~= GearFit.HANDLE then
		fail(`PrimaryPart tem de ser a peça "{GearFit.HANDLE}"`)
	elseif category and (side == "E" or side == "D") then
		local sideName: GearFit.Side = side
		local attachmentName = category.attachment[sideName]
		local count = 0
		for _, child in handle:GetChildren() do
			if child:IsA("Attachment") and child.Name == attachmentName then
				count += 1
			end
		end
		if count ~= 1 then
			fail(`o Handle precisa de exatamente um Attachment {attachmentName} (tem {count})`)
		end
	end

	for _, d in piece:GetDescendants() do
		for _, class in FORBIDDEN do
			if d:IsA(class) then
				fail(`{d:GetFullName()} ({d.ClassName}) não pode estar numa peça`)
				break
			end
		end
	end

	local roles = EquipmentFitting.knownRoles()
	local meshes = 0
	for _, d in piece:GetDescendants() do
		if not d:IsA("BasePart") or d == handle then
			continue
		end
		meshes += 1
		if handle and not weldedToHandle(d, handle, piece) then
			fail(`{d.Name} está solta (precisa de WeldConstraint com o Handle)`)
		end
		if not roles[d.Name] then
			table.insert(warnings, `{path}: papel desconhecido "{d.Name}" (fica com a cor que veio)`)
		end
	end
	if meshes == 0 then
		fail("sem malhas")
	end
	if (piece:FindFirstChild("Pedra") == nil) ~= (piece:FindFirstChild("PedraRaro") == nil) then
		table.insert(warnings, `{path}: tem só uma das pedras (Pedra / PedraRaro)`)
	end

	local extent = piece:GetExtentsSize()
	local biggest = math.max(extent.X, extent.Y, extent.Z)
	if biggest > GearFit.MAX_EXTENT or biggest < GearFit.MIN_EXTENT then
		fail(string.format("tamanho fora dos limites (%.2f studs)", biggest))
	end
	return { errors = errors, warnings = warnings }
end

-- Confere o cache inteiro: toda forma de Balance/Gear, na marca da torre de cada peça, tem de estar lá; as outras
-- pastas de formas conhecidas (variações em teste na bancada) são conferidas se existirem. Devolve as peças aprovadas
-- e todos os problemas.
function EquipmentValidator.cache(folder: Instance?): ({ [Instance]: boolean }, Report)
	local valid: { [Instance]: boolean } = {}
	local report: Report = { errors = {}, warnings = {} }
	if not folder then
		table.insert(
			report.errors,
			`falta ServerStorage.{GearFit.CACHE_FOLDER} (rode scripts/equipamentos-modelos.luau)`
		)
		return valid, report
	end
	local required: { [string]: boolean } = {}
	for _, def in Gear.byId do
		local shape = def.model
		if not shape then
			continue
		end
		local theme = GearVisuals.themes[def.tower]
		if not GearFit.shapes[shape] then
			table.insert(report.errors, `{def.id}: forma "{shape}" sem peças em GearFit.shapes`)
		elseif not theme then
			table.insert(report.errors, `{def.id}: torre {def.tower} sem tema em GearVisuals`)
		else
			required[GearFit.folderName(shape, theme.suffix)] = true
		end
	end
	for shape, pieces in GearFit.shapes do
		for _, theme in GearVisuals.themes do
			local folderName = GearFit.folderName(shape, theme.suffix)
			local shapeFolder = folder:FindFirstChild(folderName)
			if not shapeFolder then
				if required[folderName] then
					table.insert(report.errors, `falta a pasta {folderName} no cache`)
				end
				continue
			end
			for _, ref in pieces do
				local piece = shapeFolder:FindFirstChild(GearFit.pieceName(ref.category, ref.side))
				if not piece then
					table.insert(report.errors, `falta {folderName}/{GearFit.pieceName(ref.category, ref.side)}`)
					continue
				end
				local result = EquipmentValidator.piece(piece, ref)
				for _, message in result.errors do
					table.insert(report.errors, message)
				end
				for _, message in result.warnings do
					table.insert(report.warnings, message)
				end
				if #result.errors == 0 then
					valid[piece] = true
				end
			end
		end
	end
	return valid, report
end

return table.freeze(EquipmentValidator)
