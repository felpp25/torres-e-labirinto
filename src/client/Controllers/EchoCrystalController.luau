--!strict
-- Cristais do Túnel dos Ecos (decisão do designer de 29/11: "cristais que acendem"): cada tufo (Model com a tag
-- Keys.Tags.EchoCrystal, peças Clara/Media/Escura e uma PointLight apagada) acende quando QUALQUER jogador passa perto
-- e apaga devagar depois, deixando o rastro de quem passou (como a Garganta dos Ecos do Guia de Designer). Só no
-- cliente: nada a validar, e o servidor não gasta nada. Com o streaming, os tufos chegam e saem aos poucos (tag).

local CollectionService: CollectionService = game:GetService("CollectionService")
local Players: Players = game:GetService("Players")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService: RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Keys = require(Shared:WaitForChild("Keys"))

local RADIUS = 13 -- studs: alguém mais perto que isso acende o tufo
local HOLD = 2.5 -- s aceso depois que a pessoa se afasta
local RISE, FALL = 0.25, 4 -- s para acender e para apagar
local CHECK = 0.1 -- s entre duas checagens de distância
local LIGHT_BRIGHTNESS = 1.4
-- apagado (pedra escura, quase sem cor) e aceso (roxo de cristal: tons fundos, que o Bloom não estoura em branco)
local DIM: { [string]: Color3 } = {
	Clara = Color3.fromRGB(62, 50, 86),
	Media = Color3.fromRGB(48, 38, 70),
	Escura = Color3.fromRGB(30, 24, 44),
}
local LIT: { [string]: Color3 } = {
	Clara = Color3.fromRGB(160, 96, 255),
	Media = Color3.fromRGB(112, 50, 220),
	Escura = Color3.fromRGB(46, 30, 78),
}

type Crystal = {
	model: Model,
	parts: { BasePart },
	light: PointLight?,
	level: number, -- 0 apagado a 1 aceso
	target: number,
	lastNear: number,
}

local EchoCrystalController = {}

local crystals: { [Model]: Crystal } = {}

local function apply(c: Crystal)
	local t = c.level
	for _, part in c.parts do
		local role = part.Name
		local dim, lit = DIM[role], LIT[role]
		if dim and lit then
			part.Color = dim:Lerp(lit, t)
			-- a escura nunca brilha (as faces em 3 tons são o desenho do cristal); as outras viram Neon acesas
			part.Material = if role ~= "Escura" and t > 0.03 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
	end
	local light = c.light
	if light then
		light.Brightness = LIGHT_BRIGHTNESS * t
		light.Enabled = t > 0.01
	end
end

local function add(instance: Instance)
	if not instance:IsA("Model") or crystals[instance] then
		return
	end
	local c: Crystal = { model = instance, parts = {}, light = nil, level = 0, target = 0, lastNear = -math.huge }
	-- com o streaming, o Model pode chegar antes das peças (medido: a lista ficava vazia e nada acendia)
	local function take(d: Instance)
		if d:IsA("BasePart") and DIM[d.Name] then
			table.insert(c.parts, d)
		elseif d:IsA("PointLight") then
			c.light = d
		end
	end
	for _, d in instance:GetDescendants() do
		take(d)
	end
	instance.DescendantAdded:Connect(function(d: Instance)
		take(d)
		apply(c)
	end)
	crystals[instance] = c
	apply(c)
end

local function remove(instance: Instance)
	if instance:IsA("Model") then
		crystals[instance] = nil
	end
end

function EchoCrystalController.init() end

function EchoCrystalController.start()
	for _, m in CollectionService:GetTagged(Keys.Tags.EchoCrystal) do
		add(m)
	end
	CollectionService:GetInstanceAddedSignal(Keys.Tags.EchoCrystal):Connect(add)
	CollectionService:GetInstanceRemovedSignal(Keys.Tags.EchoCrystal):Connect(remove)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		if next(crystals) == nil then
			return
		end
		acc += dt
		if acc >= CHECK then
			acc = 0
			local now = os.clock()
			local roots: { Vector3 } = {}
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					table.insert(roots, root.Position)
				end
			end
			for model, c in crystals do
				if not model.Parent then
					crystals[model] = nil
					continue
				end
				local center = model:GetPivot().Position
				for _, p in roots do
					if (p - center).Magnitude < RADIUS then
						c.lastNear = now
						break
					end
				end
				c.target = if now - c.lastNear < HOLD then 1 else 0
			end
		end
		for _, c in crystals do
			if c.level ~= c.target then
				if c.target > c.level then
					c.level = math.min(c.target, c.level + dt / RISE)
				else
					c.level = math.max(c.target, c.level - dt / FALL)
				end
				apply(c)
			end
		end
	end)
end

return EchoCrystalController
