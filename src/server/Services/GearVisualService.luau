--!strict
-- A arma equipada aparece nas mãos do personagem (GDD > Equipamentos > "Aparência das peças"). Só visual: o dano e
-- os atributos continuam no GearService/CombatService.
-- Clona a forma de ServerStorage.EquipamentosModelos (scripts/equipamentos-modelos.luau), pinta pelo tema da torre e
-- pela raridade (shared/GearVisuals) e solda cada malha na mão (Weld: acompanha as animações). Feito no servidor: todos
-- os jogadores veem. A luva substitui a mão (a mão do avatar fica invisível enquanto ela está equipada). Sem a pasta do cache (ou forma desconhecida), o personagem fica sem nada nas mãos.
-- Refaz quando o equipamento muda (GearService.addChangedListener), quando o personagem nasce e quando o avatar troca
-- as mãos (a aparência do avatar chega depois do CharacterAdded e substitui as peças do corpo).

local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local GearVisuals = require(Shared.GearVisuals)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local ProgressionService = require(script.Parent.ProgressionService)
local GearService = require(script.Parent.GearService)

local VISUAL_NAME = "ArmaVisual" -- Model no personagem, um por mão
type Side = "E" | "D"
local HANDS: { { side: Side, hand: string } } = {
	{ side = "E", hand = "LeftHand" },
	{ side = "D", hand = "RightHand" },
}
local HIDDEN_ATTR = "ArmaEscondeMao" -- na mão escondida pela luva: a transparência que ela tinha
local LIGHT_RANGE = 5
local LIGHT_BRIGHTNESS = 1.2

local GearVisualService = {}

local shown: { [Player]: string } = {} -- o que está nas mãos agora ("Luvas|1|Rare"); "" = nada
local handWatch: { [Player]: RBXScriptConnection } = {}

local function equippedWeapon(player: Player): (Types.GearDef?, Types.Rarity?)
	local profile, data = ProgressionService.getLoadedProfile(player)
	if not profile or not data then
		return nil, nil
	end
	local slot: Types.EquipSlot = "Weapon"
	local id = data.equipped[slot]
	local piece = if id then PlayerSchema.findGear(profile, id) else nil
	local def = if piece then PlayerSchema.defOf(piece) else nil
	if not piece or not def then
		return nil, nil
	end
	return def, piece.rarity
end

-- Tira a arma das mãos e devolve a mão do avatar (a luva esconde a mão; o Attribute guarda a transparência dela).
local function clear(character: Model)
	for _, child in character:GetChildren() do
		if child.Name == VISUAL_NAME and child:IsA("Model") then
			child:Destroy()
		end
	end
	for _, entry in HANDS do
		local hand = character:FindFirstChild(entry.hand)
		local original = if hand then hand:GetAttribute(HIDDEN_ATTR) else nil
		if hand and hand:IsA("BasePart") and typeof(original) == "number" then
			hand.Transparency = original
			hand:SetAttribute(HIDDEN_ATTR, nil)
		end
	end
end

local function hideHand(hand: BasePart)
	if hand:GetAttribute(HIDDEN_ATTR) == nil then
		hand:SetAttribute(HIDDEN_ATTR, hand.Transparency)
	end
	hand.Transparency = 1
end

-- Monta a forma numa mão. Cada malha guarda no cache a posição em relação à origem do modelo.
local function attach(
	hand: BasePart,
	source: Model,
	fit: GearVisuals.Fit,
	side: Side,
	theme: GearVisuals.Theme,
	rare: boolean
)
	local axes = fit.axes[side]
	local rotation = CFrame.fromMatrix(Vector3.zero, axes[1], axes[2], axes[3])
	local size = hand.Size
	local scale = GearVisuals.handSpan(size, axes[fit.ref]) * fit.cover / fit.span
	local base = CFrame.new(size * fit.at) * rotation
	local model = Instance.new("Model")
	model.Name = VISUAL_NAME
	model:SetAttribute("Lado", side)
	for _, original in source:GetChildren() do
		if not original:IsA("BasePart") then
			continue
		end
		-- o Raro usa a pedra maior; o Comum, a normal
		local role = original.Name
		if (role == "PedraRaro" and not rare) or (role == "Pedra" and rare) then
			continue
		end
		if role == "PedraRaro" then
			role = "Pedra"
		end
		local offset = original.CFrame
		local part = original:Clone()
		part.Name = role
		-- a peça no cache só gira em Y (π): os eixos dela são os do modelo, então o tamanho escala eixo a eixo
		part.Size = original.Size * scale
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = false
		part.Color = GearVisuals.colorOf(theme, role, rare) or part.Color
		if rare and table.find(theme.neon, role) then
			part.Material = Enum.Material.Neon
			if role == "Pedra" then
				local light = Instance.new("PointLight")
				light.Color = theme.light
				light.Range = LIGHT_RANGE
				light.Brightness = LIGHT_BRIGHTNESS
				light.Shadows = false
				light.Parent = part
			end
		end
		local weld = Instance.new("Weld")
		weld.Part0 = hand
		weld.Part1 = part
		weld.C0 = base * CFrame.new((offset.Position - fit.center) * scale) * offset.Rotation
		weld.Parent = part
		part.CFrame = hand.CFrame * weld.C0
		part.Parent = model
	end
	model.Parent = hand.Parent
end

-- Põe nas mãos a arma equipada (ou tira). `force` refaz mesmo se nada mudou (as mãos foram trocadas).
function GearVisualService.refresh(player: Player, force: boolean?)
	local character = player.Character
	if not character then
		return
	end
	local def, rarity = equippedWeapon(player)
	local folder = ServerStorage:FindFirstChild("EquipamentosModelos")
	local fit = if def and def.model then GearVisuals.fits[def.model] else nil
	local theme = if def then GearVisuals.themes[def.tower] else nil
	local key = if def and fit and theme and folder then `{def.model}|{def.tower}|{rarity}` else ""
	if key == shown[player] and not force then
		return
	end
	clear(character)
	shown[player] = key
	if key == "" or not def or not def.model or not fit or not theme or not folder then
		return
	end
	local rare = rarity == "Rare"
	for _, entry in HANDS do
		local hand = character:FindFirstChild(entry.hand)
		local shape = GearVisuals.shapeName(def.model, def.tower, entry.side)
		local source = if shape then folder:FindFirstChild(shape) else nil
		if hand and hand:IsA("BasePart") and source and source:IsA("Model") then
			attach(hand, source, fit, entry.side, theme, rare)
			if fit.hideHand then
				hideHand(hand)
			end
		end
	end
end

local function onCharacter(player: Player, character: Model)
	if handWatch[player] then
		handWatch[player]:Disconnect()
	end
	-- a aparência do avatar troca as peças do corpo depois do nascimento: mão nova = monta de novo
	handWatch[player] = character.ChildAdded:Connect(function(child: Instance)
		if child.Name == HANDS[1].hand or child.Name == HANDS[2].hand then
			task.defer(GearVisualService.refresh, player, true)
		end
	end)
	GearVisualService.refresh(player, true)
end

function GearVisualService.init()
	GearService.addChangedListener(function(player: Player)
		GearVisualService.refresh(player)
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			onCharacter(player, character)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		shown[player] = nil
		if handWatch[player] then
			handWatch[player]:Disconnect()
			handWatch[player] = nil
		end
	end)
end

function GearVisualService.start() end

return GearVisualService
