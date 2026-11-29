--!strict
-- Segredos dos andares em caverna (Torre 1; Guia de Designer, seção 5 > Segredos; decisões do designer de 28/11):
-- a Vereda Oculta (boca escondida numa parede) leva à Gruta Esquecida, com o Baú do Poceiro e, se alguém do grupo
-- ainda não tem todas, uma Tábua dos Poceiros (Story/Tablets). O andar e a geometria vêm do CavernGenerator /
-- CavernBuilder / CavernTerrain; aqui ficam as regras:
-- - a boca abre do jeito dela (Balance/Caverns > secret): golpes na Parede Rachada (`crackHits`) ou nas raízes da Toca
--   (`rootHits` cada), um golpe no Cristal Adormecido, ou atravessar a Cortina d'Água. Abriu: o grupo todo é avisado;
-- - a Tábua: cada jogador fica com a PRÓXIMA que a conta ainda não tem (a história em ordem), uma por andar; a conta
--   guarda (PlayerSchema > tablets) e salva na hora;
-- - o Baú: cada jogador abre o seu (loot individual): `chestGold` de Gold e `chestGearChance` de uma peça da torre
--   (Rara com a chance do chefão, pela Sorte de quem abre);
-- - o wipe refaz o andar igual (mesma semente), com a boca fechada de novo, mas quem já pegou a Tábua ou abriu o Baú
--   daquele andar não pega de novo na mesma run.
-- O servidor confere tudo: participante da run, vivo, perto (o prompt e a distância), uma vez por andar.

local ReplicatedStorage: ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Keys = require(Shared.Keys)
local Remotes = require(Shared.Remotes)
local Caverns = require(Shared.Balance.Caverns)
local Tablets = require(Shared.Story.Tablets)

local PlayerSchema = require(script.Parent.Parent.Data.PlayerSchema)
local CavernBuilder = require(script.Parent.Parent.Dungeon.CavernBuilder)
local CavernTerrain = require(script.Parent.Parent.Dungeon.CavernTerrain)
local SecretPieces = require(script.Parent.Parent.Dungeon.SecretPieces)
local RunRegistry = require(script.Parent.Parent.Runs.RunRegistry)
local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)
local GearService = require(script.Parent.GearService)
local ProgressionService = require(script.Parent.ProgressionService)

local HIT_COOLDOWN = 0.25 -- s entre dois golpes que contam na mesma peça (a rajada acerta várias vezes por golpe)
local CHECK_INTERVAL = 0.2 -- s entre as verificações da Cortina d'Água

type FloorState = {
	run: RunRegistry.Run,
	secret: CavernBuilder.Secret,
	terrain: CavernTerrain.Handle?,
	key: string, -- andar e semente: o que já foi pego não volta no wipe
	opened: boolean,
	hits: { [BasePart]: number }, -- golpes contados por peça
	lastHit: { [BasePart]: number },
	wall: SecretPieces.Wall?,
	roots: SecretPieces.Roots?,
	crystal: SecretPieces.Crystal?,
	chest: SecretPieces.Chest,
	tablet: SecretPieces.Tablet?,
}

local SecretService = {}

local floors: { [RunRegistry.Run]: FloorState } = {}
-- o que cada jogador já pegou em cada andar desta run: claims[run]["Tabua:2:12345"][userId] = true
local claims: { [RunRegistry.Run]: { [string]: { [number]: boolean } } } = {}

local function notify(player: Player, payload: Remotes.SecretNoticePayload)
	Remotes.get("SecretNotice"):FireClient(player, payload)
end

local function tabletsText(profile: PlayerSchema.Profile): string
	local parts: { string } = {}
	for _, id in profile.tablets do
		table.insert(parts, tostring(id))
	end
	return table.concat(parts, ",")
end

-- Tábuas da conta para o cliente (Keys.TabletsAttr: "1,2,5")
function SecretService.publish(player: Player)
	local profile = ProgressionService.getLoadedProfile(player)
	player:SetAttribute(Keys.TabletsAttr, if profile then tabletsText(profile) else "")
end

-- Próxima Tábua que a conta ainda não tem (a história em ordem); nil = já tem todas (ou o perfil não carregou)
local function nextTablet(player: Player): number?
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return nil
	end
	for _, tablet in Tablets.list do
		if not PlayerSchema.hasTablet(profile, tablet.id) then
			return tablet.id
		end
	end
	return nil
end

local function aliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Participante vivo da run, perto de `position`?
local function canUse(floor: FloorState, player: Player, position: Vector3): boolean
	if not floor.run.active or not RunRegistry.isMember(floor.run, player) then
		return false
	end
	local root = aliveRoot(player)
	return root ~= nil and (root.Position - position).Magnitude <= Caverns.secret.interactDistance + 4
end

-- Marca que o jogador pegou `what` neste andar; false se já tinha pegado
local function claim(floor: FloorState, what: string, player: Player): boolean
	local perRun = claims[floor.run]
	if not perRun then
		perRun = {}
		claims[floor.run] = perRun
	end
	local key = `{what}:{floor.key}`
	local taken = perRun[key]
	if not taken then
		taken = {}
		perRun[key] = taken
	end
	if taken[player.UserId] then
		return false
	end
	taken[player.UserId] = true
	return true
end

local function open(floor: FloorState, by: Player?)
	if floor.opened then
		return
	end
	floor.opened = true
	local secret = floor.secret
	if not secret.open and floor.terrain then
		CavernTerrain.openSecret(floor.terrain, secret)
	end
	secret.open = true
	print(`[Segredo] run {floor.run.id}: Vereda Oculta aberta ({secret.kind}) por {if by then by.Name else "?"}`)
	for _, player in floor.run.members do
		notify(player, { kind = "Opened" })
	end
end

-- Golpe numa peça quebrável (CombatService)
local function onBreakableHit(player: Player, part: BasePart)
	for _, floor in floors do
		if floor.opened or not RunRegistry.isMember(floor.run, player) then
			continue
		end
		local now = os.clock()
		if now - (floor.lastHit[part] or 0) < HIT_COOLDOWN then
			return
		end
		local cfg = Caverns.secret
		local wall, roots, crystal = floor.wall, floor.roots, floor.crystal
		if wall and part == wall.hitbox then
			floor.lastHit[part] = now
			local hits = (floor.hits[part] or 0) + 1
			floor.hits[part] = hits
			wall.hit(hits / cfg.crackHits)
			if hits >= cfg.crackHits then
				wall.crumble()
				open(floor, player)
			end
			return
		elseif crystal and part == crystal.hitbox then
			floor.lastHit[part] = now
			crystal.wake()
			task.delay(0.6, open, floor, player) -- o cristal acende, depois a parede cede
			return
		elseif roots and table.find(roots.hitboxes, part :: Part) then
			floor.lastHit[part] = now
			local hits = (floor.hits[part] or 0) + 1
			floor.hits[part] = hits
			if hits >= cfg.rootHits then
				roots.cut(part :: Part)
				local index = table.find(roots.hitboxes, part :: Part)
				if index then
					table.remove(roots.hitboxes, index)
				end
				if #roots.hitboxes == 0 then
					roots.blocker:Destroy()
					open(floor, player)
				end
			end
			return
		end
	end
end

local function onTablet(floor: FloorState, player: Player, position: Vector3)
	if not canUse(floor, player, position) then
		return
	end
	local id = nextTablet(player)
	local profile = ProgressionService.getLoadedProfile(player)
	if not id or not profile or not claim(floor, "Tabua", player) then
		notify(player, { kind = "Taken" })
		return
	end
	PlayerSchema.addTablet(profile, id)
	SecretService.publish(player)
	DataService.requestSave(player) -- colecionável da conta: não espera o autosave
	print(`[Segredo] {player.Name} achou a Tábua dos Poceiros {id} ({#profile.tablets}/{Tablets.count})`)
	notify(player, { kind = "Tablet", tablet = id, found = #profile.tablets })
end

local function onChest(floor: FloorState, player: Player, position: Vector3)
	if not canUse(floor, player, position) then
		return
	end
	if not ProgressionService.getLoadedProfile(player) or not claim(floor, "Bau", player) then
		notify(player, { kind = "Taken" })
		return
	end
	local cfg = Caverns.secret
	local rng = Random.new()
	local gold = rng:NextInteger(cfg.chestGold[1], cfg.chestGold[2])
	ProgressionService.addGold(player, gold)
	floor.chest.open()
	notify(player, { kind = "Chest", gold = gold })
	local gotPiece = false
	if rng:NextNumber() < cfg.chestGearChance then
		local ok, err = pcall(function(): string?
			local luck = ProgressionService.getEffectiveAttributes(player).Luck
			local classId = ProgressionService.getClass(player).id
			local defId = GearService.rollDefId(classId, floor.run.towerId)
			GearService.grant(player, defId, GearService.rollBossRarity(luck), "Chest")
			return nil
		end)
		gotPiece = ok
		if not ok then
			warn(`[Segredo] falha na peça do baú de {player.Name}: {err}`)
		end
	end
	print(`[Segredo] {player.Name} abriu o Baú do Poceiro: +{gold} Gold{if gotPiece then " e uma peça" else ""}`)
end

-- Alguém do grupo ainda não tem todas as Tábuas? (decide se a Gruta Esquecida mostra uma)
local function groupNeedsTablet(run: RunRegistry.Run): boolean
	for _, player in run.members do
		if nextTablet(player) ~= nil then
			return true
		end
	end
	return false
end

-- Monta as peças do segredo do andar recém-construído (depois do Terrain e da decoração). Sem segredo, só limpa.
function SecretService.setup(
	run: RunRegistry.Run,
	built: CavernBuilder.BuiltCavern,
	terrain: CavernTerrain.Handle?,
	floorNumber: number,
	seed: number
)
	floors[run] = nil
	local secret = built.secret
	if not secret then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Segredo"
	folder.Parent = built.folder
	local mouthFolder = Instance.new("Folder")
	mouthFolder.Name = "BocaOculta"
	mouthFolder.Parent = secret.anchor.folder

	-- a Tábua e o Baú no fundo da Gruta Esquecida, de frente para a boca da Vereda
	local gruta = secret.gruta
	local toMouth = secret.entrance.position - gruta.center
	local forward = Vector3.new(toMouth.X, 0, toMouth.Z).Unit
	local right = forward:Cross(Vector3.yAxis)
	local floorY = gruta.center.Y + CavernTerrain.FLOOR_SURFACE
	local function standing(offset: Vector3): CFrame
		local p = Vector3.new(gruta.center.X, floorY, gruta.center.Z) + offset
		return CFrame.lookAt(p, p + forward)
	end
	local withTablet = groupNeedsTablet(run)
	local chestAt = if withTablet then standing(right * 9 - forward * 6) else standing(-forward * 8)
	local chest = SecretPieces.chest(folder, chestAt)
	local tablet = if withTablet then SecretPieces.tablet(folder, standing(-forward * 12)) else nil

	local floor: FloorState = {
		run = run,
		secret = secret,
		terrain = terrain,
		key = `{floorNumber}:{seed}`,
		opened = false, -- a Raiz e a Cascata não fecham a Vereda no Terrain, mas só contam como achadas quando o grupo passa
		hits = {},
		lastHit = {},
		wall = nil,
		roots = nil,
		crystal = nil,
		chest = chest,
		tablet = tablet,
	}
	if secret.kind == "Rachada" then
		floor.wall = SecretPieces.crackedWall(mouthFolder, secret.mouth)
	elseif secret.kind == "Raiz" then
		floor.roots = SecretPieces.rootCurtain(mouthFolder, secret.mouth)
	elseif secret.kind == "Cristal" then
		floor.crystal = SecretPieces.sleepingCrystal(mouthFolder, secret.mouth)
	else
		SecretPieces.waterfall(mouthFolder, secret.mouth)
	end

	local chestPosition = chestAt.Position
	chest.prompt.Triggered:Connect(function(player: Player)
		if floors[run] == floor then
			onChest(floor, player, chestPosition)
		end
	end)
	if tablet then
		local tabletPosition = tablet.model:GetPivot().Position
		tablet.prompt.Triggered:Connect(function(player: Player)
			if floors[run] == floor then
				onTablet(floor, player, tabletPosition)
			end
		end)
	end
	floors[run] = floor
	print(
		`[Segredo] run {run.id}: Vereda Oculta ({secret.kind}) na gruta {secret.anchor.index}, Gruta Esquecida `
			.. `{gruta.index} ({math.round(gruta.halfX * 2)} studs){if withTablet then ", com Tábua" else ""}`
	)
end

-- Andar trocado, sem caverna ou run encerrada. `runEnded`: esquece também o que foi pego na run.
function SecretService.clear(run: RunRegistry.Run, runEnded: boolean?)
	floors[run] = nil
	if runEnded or not run.active then
		claims[run] = nil
	end
end

-- Dentro da Vereda (do meio da boca em diante)? Para a Cortina d'Água e a Toca de Raiz contarem como achadas.
local function inVereda(secret: CavernBuilder.Secret, position: Vector3): boolean
	local p0 = secret.mouth.position
	local rel = position - p0
	local t = rel:Dot(secret.mouth.outward)
	local lateral = (rel - secret.mouth.outward * t)
	lateral = Vector3.new(lateral.X, 0, lateral.Z)
	return t > 2
		and t < (secret.entrance.position - p0):Dot(secret.mouth.outward)
		and lateral.Magnitude < Caverns.secret.veredaWidth / 2 + 2
		and math.abs(position.Y - p0.Y) < Caverns.secret.veredaHeight
end

local function step()
	for run, floor in floors do
		if not run.active then
			floors[run] = nil
			claims[run] = nil
			continue
		end
		if not floor.opened then
			for _, player in run.members do
				local root = aliveRoot(player)
				if root and inVereda(floor.secret, root.Position) then
					open(floor, player)
					break
				end
			end
		end
	end
	for run in claims do
		if not run.active and not floors[run] then
			claims[run] = nil
		end
	end
end

-- SÓ TESTES (DevService): o segredo do andar da run (onde fica e como abre), abrir na hora e trocar as Tábuas.
function SecretService.debugInfo(run: RunRegistry.Run): { [string]: any }?
	local floor = floors[run]
	if not floor then
		return nil
	end
	local secret = floor.secret
	local function v(p: Vector3): { number }
		return { math.round(p.X * 10) / 10, math.round(p.Y * 10) / 10, math.round(p.Z * 10) / 10 }
	end
	return {
		kind = secret.kind,
		opened = floor.opened,
		anchor = secret.anchor.index,
		anchorCenter = v(secret.anchor.center),
		mouth = v(secret.mouth.position),
		outward = v(secret.mouth.outward),
		gruta = secret.gruta.index,
		grutaCenter = v(secret.gruta.center),
		side = secret.gruta.halfX * 2,
		tablet = floor.tablet ~= nil,
	}
end

function SecretService.debugOpen(run: RunRegistry.Run): boolean
	local floor = floors[run]
	if not floor then
		return false
	end
	local wall, roots, crystal = floor.wall, floor.roots, floor.crystal
	if wall then
		wall.crumble()
	elseif crystal then
		crystal.wake()
	elseif roots then
		for _, box in table.clone(roots.hitboxes) do
			roots.cut(box)
		end
		roots.hitboxes = {}
		roots.blocker:Destroy()
	end
	open(floor, nil)
	return true
end

function SecretService.debugSetTablets(player: Player, ids: { number }): boolean
	local profile = ProgressionService.getLoadedProfile(player)
	if not profile then
		return false
	end
	profile.tablets = {}
	for _, id in ids do
		PlayerSchema.addTablet(profile, id)
	end
	SecretService.publish(player)
	return true
end

function SecretService.init()
	ProgressionService.setLoadedHandler(SecretService.publish)
	CombatService.setBreakableHandler(onBreakableHit)
	-- (o que cada um pegou fica até a run acabar: sair e voltar para a run não paga de novo)
end

function SecretService.start()
	while true do
		task.wait(CHECK_INTERVAL)
		step()
	end
end

return SecretService
