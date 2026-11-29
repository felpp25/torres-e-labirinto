--!strict
-- Perigos dos ambientes nos andares em caverna (Torre 1; Guia de Designer, seção 5 > Ambientes; decisões do designer
-- de 28/11; números em Balance/Caverns > hazards). Planejados no chão pela decoração (gruta.hazards):
-- - Veios da Fenda: cristal que pulsa (aviso) e solta faísca em volta;
-- - Poços de Calor: gêiser que treme e solta vapor (aviso) e depois uma coluna que joga para cima;
-- - Cisternas Afogadas: o canal com correnteza (CavernDecor). O cliente empurra o próprio personagem
--   (CurrentController); aqui só os mobs.
-- O dano é fixo, como a lava (sem Defesa), e SÓ nos jogadores; a esquiva (invulnerável) escapa. Sempre ativos, mas só
-- disparam com alguém do grupo na gruta (ninguém vê, nada acontece). Cada perigo começa num ponto diferente do ciclo.

local CollectionService: CollectionService = game:GetService("CollectionService")
local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local Motion = require(Shared.Motion)
local Caverns = require(Shared.Balance.Caverns)

local CavernBuilder = require(script.Parent.Parent.Dungeon.CavernBuilder)
local CavernTerrain = require(script.Parent.Parent.Dungeon.CavernTerrain)
local HazardPieces = require(script.Parent.Parent.Dungeon.HazardPieces)
local Telegraph = require(script.Parent.Parent.Enemies.Telegraph)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local CombatService = require(script.Parent.CombatService)

local TICK = 0.1
local AWAKE_MARGIN = 10 -- studs além do retângulo útil: quem está ali conta como "na gruta"
local HEIGHT_TOLERANCE = 8 -- quem está acima disso do chão não é atingido (pulou por cima)
local LAUNCH_TIME = 0.25 -- s do arremesso do gêiser

type Active = {
	hazard: CavernBuilder.Hazard,
	gruta: CavernBuilder.Gruta,
	piece: HazardPieces.Piece,
	nextAt: number,
	busy: boolean,
}

type Channel = { box: BasePart, direction: Vector3, speed: number }

type FloorState = {
	run: RunRegistry.Run,
	folder: Instance,
	hazards: { Active },
	channels: { Channel },
	pushed: { [BasePart]: boolean }, -- mobs com a correnteza ligada
}

local HazardService = {}

local floors: { [RunRegistry.Run]: FloorState } = {}
local rng = Random.new()

local function period(kind: Caverns.HazardKind): number
	local cfg = Caverns.hazards
	if kind == "Faisca" then
		return cfg.sparkPeriod
	end
	return rng:NextNumber(cfg.geyserPeriod[1], cfg.geyserPeriod[2])
end

local function memberNear(run: RunRegistry.Run, gruta: CavernBuilder.Gruta): boolean
	for _, player in run.members do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local offset = root.Position - gruta.center
			if
				math.abs(offset.X) <= gruta.halfX + AWAKE_MARGIN
				and math.abs(offset.Z) <= gruta.halfZ + AWAKE_MARGIN
				and math.abs(offset.Y) <= 30
			then
				return true
			end
		end
	end
	return false
end

-- Aviso, depois a descarga: quem está na área nessa hora (e no chão, sem esquivar) leva o dano
local function fire(floor: FloorState, active: Active)
	active.busy = true
	local cfg = Caverns.hazards
	local hazard = active.hazard
	local spark = hazard.kind == "Faisca"
	local telegraph = if spark then cfg.sparkTelegraph else cfg.geyserTelegraph
	local groundY = active.gruta.center.Y + CavernTerrain.FLOOR_SURFACE
	local circle = Telegraph.circle(hazard.position, hazard.radius, groundY)
	circle.Parent = floor.folder
	active.piece.charge(telegraph)
	task.wait(telegraph)
	circle:Destroy()
	if floors[floor.run] ~= floor or not active.piece.model.Parent then
		return -- o andar acabou durante o aviso
	end
	active.piece.fire()
	local damage = if spark then cfg.sparkDamage else cfg.geyserDamage
	for _, player in Telegraph.playersInRadius(hazard.position, hazard.radius, groundY) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			RunRegistry.isMember(floor.run, player)
			and root
			and root:IsA("BasePart")
			and root.Position.Y - groundY <= HEIGHT_TOLERANCE
			and not CombatService.isInvulnerable(player)
		then
			if CombatService.environmentDamage(player, damage) and not spark then
				Motion.launch(root, cfg.geyserLaunch, LAUNCH_TIME)
			end
		end
	end
	active.busy = false
end

-- Correnteza nos mobs: dentro da caixa do canal, a velocidade ao longo dele vira a da correnteza
local function pushMobs(floor: FloorState)
	if #floor.channels == 0 then
		return
	end
	local still: { [BasePart]: boolean } = {}
	for _, enemy in CollectionService:GetTagged(Keys.Tags.Enemy) do
		if not enemy:IsA("Model") or not enemy:IsDescendantOf(floor.folder) then
			continue
		end
		local root = enemy.PrimaryPart
		local humanoid = enemy:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.Health <= 0 or root.Anchored then
			continue
		end
		for _, channel in floor.channels do
			local localPos = channel.box.CFrame:PointToObjectSpace(root.Position)
			local half = channel.box.Size / 2
			if
				math.abs(localPos.X) <= half.X
				and math.abs(localPos.Z) <= half.Z
				and math.abs(localPos.Y) <= half.Y + 3
			then
				Motion.setCurrent(root, channel.direction, channel.speed, 0)
				still[root] = true
				break
			end
		end
	end
	for root in floor.pushed do
		if not still[root] and root.Parent then
			Motion.setCurrent(root, nil, 0, 0)
		end
	end
	floor.pushed = still
end

local function step(floor: FloorState)
	local now = os.clock()
	for _, active in floor.hazards do
		if not active.busy and now >= active.nextAt then
			active.nextAt = now + period(active.hazard.kind)
			if memberNear(floor.run, active.gruta) then
				task.spawn(fire, floor, active)
			end
		end
	end
	pushMobs(floor)
end

-- Monta os perigos do andar recém-construído (depois da decoração, que planejou e pôs o canal).
function HazardService.setup(run: RunRegistry.Run, built: CavernBuilder.BuiltCavern, seed: number)
	local folder = Instance.new("Folder")
	folder.Name = "Perigos"
	folder.Parent = built.folder
	local hazards: { Active } = {}
	local now = os.clock()
	for _, gruta in built.grutas do
		for i, hazard in gruta.hazards do
			local pieceSeed = seed + gruta.index * 97 + i
			local piece = if hazard.kind == "Faisca"
				then HazardPieces.sparkCrystal(folder, hazard.position, pieceSeed)
				else HazardPieces.geyser(folder, hazard.position, pieceSeed)
			table.insert(hazards, {
				hazard = hazard,
				gruta = gruta,
				piece = piece,
				nextAt = now + rng:NextNumber(0, period(hazard.kind)), -- fora de compasso uns dos outros
				busy = false,
			})
		end
	end
	local channels: { Channel } = {}
	for _, box in CollectionService:GetTagged(Keys.Tags.Current) do
		local direction = box:GetAttribute("Direcao")
		local speed = box:GetAttribute("Velocidade")
		if
			box:IsA("BasePart")
			and box:IsDescendantOf(built.folder)
			and typeof(direction) == "Vector3"
			and typeof(speed) == "number"
		then
			table.insert(channels, { box = box, direction = direction, speed = speed })
		end
	end
	floors[run] = { run = run, folder = folder, hazards = hazards, channels = channels, pushed = {} }
	if #hazards > 0 or #channels > 0 then
		print(`[Perigos] run {run.id}: {#hazards} perigo(s), {#channels} canal(is) com correnteza`)
	end
end

-- Andar trocado, sem caverna ou run encerrada
function HazardService.clear(run: RunRegistry.Run)
	floors[run] = nil
end

-- SÓ TESTES (DevService): onde estão os perigos do andar da run e dispara um agora (o mais perto de `near`)
function HazardService.debugList(run: RunRegistry.Run): { { [string]: any } }
	local list: { { [string]: any } } = {}
	local floor = floors[run]
	if floor then
		for _, active in floor.hazards do
			local p = active.hazard.position
			table.insert(list, { kind = active.hazard.kind, gruta = active.gruta.index, x = p.X, y = p.Y, z = p.Z })
		end
		for _, channel in floor.channels do
			local p = channel.box.Position
			table.insert(list, { kind = "Canal", x = p.X, y = p.Y, z = p.Z, size = tostring(channel.box.Size) })
		end
	end
	return list
end

function HazardService.debugFire(run: RunRegistry.Run, near: Vector3): boolean
	local floor = floors[run]
	if not floor then
		return false
	end
	local best: Active? = nil
	for _, active in floor.hazards do
		if
			not active.busy
			and (not best or (active.hazard.position - near).Magnitude < (best.hazard.position - near).Magnitude)
		then
			best = active
		end
	end
	if not best then
		return false
	end
	task.spawn(fire, floor, best)
	return true
end

function HazardService.init() end

function HazardService.start()
	while true do
		task.wait(TICK)
		for run, floor in floors do
			if not run.active or not floor.folder.Parent then
				floors[run] = nil
			else
				step(floor)
			end
		end
	end
end

return HazardService
