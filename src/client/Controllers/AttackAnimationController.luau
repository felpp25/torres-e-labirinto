--!strict
-- Animações de golpe de cada classe. As animações são montadas por código (Lutador: scripts/animacoes-lutador.py;
-- Guerreiro, Mago e Arqueiro: scripts/animacoes-classes.py) e sobem pelo Open Cloud como assets de Animação: os ids
-- ficam aqui.
--
-- O InputController chama `combo`/`ability` no mesmo instante em que o pedido vai para o servidor. Animação tocada no
-- Animator do próprio personagem replica sozinha para os outros jogadores, com os marcadores que o AttackFxController
-- (Lutador) e o ClassFxController (as outras classes) usam para os efeitos.
-- Cada classe tem:
--   "Porte" (Idle, em laço, só o braço da arma; no Lutador, os dois braços com os punhos prontos): fica por cima do
--   andar padrão do Roblox o tempo todo (a arma na mão);
--   "Guarda" (Action, em laço, do tronco para cima): por baixo enquanto o combo está aberto;
--   golpes e habilidades (Action2), que começam e terminam na guarda.

local Players: Players = game:GetService("Players")

local ClassState = require(script.Parent.Parent:WaitForChild("ClassState"))

local IDS: { [string]: number } = {
	-- Lutador
	PorteLutador = 71133581136434, -- punhos prontos na frente do quadril (v3, 13/12)
	Guarda = 79270441906669,
	Combo1 = 135310710440222, -- jab de esquerda
	Combo2 = 72605681753357, -- direto de direita
	Combo3 = 118644337279927, -- uppercut de esquerda (finalizador)
	PalmaDeFerro = 91527607681712,
	ChuteGiratorio = 70867264471866,
	RajadaDeCemPunhos = 101337404889752,
	FocoInterior = 107452736380757,
	-- Guerreiro
	PorteEspada = 78571816264553,
	GuardaEspada = 71294282059878,
	Espada1 = 71892015100060, -- corte horizontal
	Espada2 = 70402397817744, -- corte de volta, em diagonal
	Espada3 = 120136715823565, -- corte vertical (finalizador)
	TempestadeDeLaminas = 98721238512589,
	BastiaoDourado = 128473642158160,
	InvestidaRubra = 115443739979324,
	JuizoDoDragao = 92743845381220,
	-- Mago
	PorteOrbe = 99112987647814,
	GuardaOrbe = 104169816165744,
	Orbe1 = 95038207286175,
	Orbe2 = 127908872173587,
	Orbe3 = 102351742582329,
	FeixeDeMana = 71483454126494,
	CorrentesDeMana = 106451511430023,
	ProtecaoMagica = 115136409747269,
	ExplosaoEterea = 80382452247235,
	-- Arqueiro
	PorteArco = 118974213524163,
	GuardaArco = 130811401606037,
	Tiro1 = 97609563816957,
	Tiro2 = 128177691956447,
	Tiro3 = 115317971560792,
	FlechaPerfurante = 118092772722772,
	ChuvaDeFlechas = 114558821327164,
	FlechaVeloz = 98627047114036,
	FlechaDeIcaro = 129534573985308,
}

-- Por classe (Balance/Classes): a guarda, o porte (nil = sem) e um golpe do combo por posição (se o combo crescer, os
-- extras repetem os primeiros).
type ClassMoves = { guard: string, carry: string?, combo: { string } }
local CLASS_MOVES: { [string]: ClassMoves } = {
	Fighter = { guard = "Guarda", carry = "PorteLutador", combo = { "Combo1", "Combo2", "Combo3" } },
	Warrior = { guard = "GuardaEspada", carry = "PorteEspada", combo = { "Espada1", "Espada2", "Espada3" } },
	Mage = { guard = "GuardaOrbe", carry = "PorteOrbe", combo = { "Orbe1", "Orbe2", "Orbe3" } },
	Archer = { guard = "GuardaArco", carry = "PorteArco", combo = { "Tiro1", "Tiro2", "Tiro3" } },
}

-- Habilidade (id do Balance/Abilities) -> animação.
local ABILITY_MOVES: { [string]: string } = {
	IronPalm = "PalmaDeFerro",
	SpinKick = "ChuteGiratorio",
	HundredFists = "RajadaDeCemPunhos",
	InnerFocus = "FocoInterior",
	BladeStorm = "TempestadeDeLaminas",
	GoldenBastion = "BastiaoDourado",
	CrimsonRush = "InvestidaRubra",
	DragonVerdict = "JuizoDoDragao",
	ManaBeam = "FeixeDeMana",
	ManaChains = "CorrentesDeMana",
	ArcaneWard = "ProtecaoMagica",
	EtherealBlast = "ExplosaoEterea",
	PiercingArrow = "FlechaPerfurante",
	ArrowRain = "ChuvaDeFlechas",
	SwiftArrow = "FlechaVeloz",
	IcarusArrow = "FlechaDeIcaro",
}

-- Laços que não são golpes (não têm efeito): guardas e portes.
local LOOPS: { [string]: boolean } = {}
for _, moves in CLASS_MOVES do
	LOOPS[moves.guard] = true
	if moves.carry then
		LOOPS[moves.carry] = true
	end
end

local MOVE_FADE = 0.04 -- s de mistura na entrada do golpe (curto: o impacto vem em ~0,09 s)
local GUARD_FADE_IN = 0.08
local GUARD_FADE_OUT = 0.3 -- volta devagar para a animação normal quando o combo fecha

local localPlayer = Players.LocalPlayer

local AttackAnimationController = {}

local tracks: { [string]: AnimationTrack } = {}
local current: AnimationTrack? = nil
local guardUntil = 0
local loadToken = 0

local function classMoves(): ClassMoves
	return CLASS_MOVES[ClassState.id()] or CLASS_MOVES.Fighter
end

local carryWaiting = false

-- Porte da classe: toca em laço enquanto a classe estiver ativa; os das outras classes param.
-- Medido (13/12): logo depois do respawn a faixa ainda não carregou (Length 0 e Looped falso) e um Play nela acaba na
-- hora ("Ended" no mesmo instante): o porte não aparecia depois de trocar de personagem. Espera o asset e toca depois.
local function refreshCarry()
	local wanted = classMoves().carry
	for name in LOOPS do
		local track = tracks[name]
		if track and name ~= wanted and track.IsPlaying and not string.find(name, "^Guarda") then
			track:Stop(0.2)
		end
	end
	local carry = if wanted then tracks[wanted] else nil
	if not carry or carry.IsPlaying then
		return
	end
	if carry.Length <= 0 then
		if not carryWaiting then
			carryWaiting = true
			task.spawn(function()
				local deadline = os.clock() + 15
				while carry.Length <= 0 and os.clock() < deadline do
					task.wait(0.1)
				end
				carryWaiting = false
				if carry.Length > 0 then
					refreshCarry()
				end
			end)
		end
		return
	end
	carry.Looped = true
	carry:Play(0.25)
end

local function loadTracks(character: Model)
	loadToken += 1
	local token = loadToken
	tracks = {}
	current = nil
	guardUntil = 0
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local animator = humanoid:WaitForChild("Animator", 10)
	if not animator or not animator:IsA("Animator") or token ~= loadToken then
		return
	end
	local loaded: { [string]: AnimationTrack } = {}
	for name, id in IDS do
		local animation = Instance.new("Animation")
		animation.AnimationId = `rbxassetid://{id}`
		local ok, track = pcall(function(): AnimationTrack
			return animator:LoadAnimation(animation)
		end)
		if ok then
			loaded[name] = track
		else
			warn(`[Golpes] não carregou {name}: {track}`)
		end
	end
	if token == loadToken then
		tracks = loaded
		refreshCarry()
	end
end

-- Mantém a guarda por `holdFor` segundos a partir de agora (o que vier depois só estica).
local function holdGuard(holdFor: number)
	local guard = tracks[classMoves().guard]
	if not guard then
		return
	end
	local untilTime = math.max(guardUntil, os.clock() + holdFor)
	guardUntil = untilTime
	if not guard.IsPlaying then
		guard:Play(GUARD_FADE_IN)
	end
	task.delay(holdFor + 0.02, function()
		if guardUntil == untilTime and guard.IsPlaying then
			guard:Stop(GUARD_FADE_OUT)
		end
	end)
end

local function play(name: string, holdFor: number, speed: number?)
	local track = tracks[name]
	if not track then
		return
	end
	if current and current ~= track and current.IsPlaying then
		current:Stop(MOVE_FADE)
	end
	if track.IsPlaying then
		track.TimePosition = 0 -- o mesmo golpe de novo: recomeça
	else
		track:Play(MOVE_FADE)
	end
	track:AdjustSpeed(speed or 1)
	current = track
	holdGuard(holdFor)
end

-- Nome do golpe de um AnimationId ("rbxassetid://..."), em qualquer personagem (o AttackFxController usa nas animações
-- replicadas dos outros jogadores). nil = não é golpe nosso (a Guarda também devolve nil: não tem efeito).
function AttackAnimationController.moveFromAnimationId(animationId: string): string?
	local id = tonumber(string.match(animationId, "%d+$"))
	if not id then
		return nil
	end
	for name, known in IDS do
		if known == id and not LOOPS[name] then
			return name
		end
	end
	return nil
end

-- Golpe `index` do combo da classe (1 = primeiro); a guarda fica `holdFor` segundos (recuperação + janela do combo).
-- `speed` acelera o golpe (Flecha Veloz: a recuperação fica mais curta).
function AttackAnimationController.combo(index: number, holdFor: number, speed: number?)
	local combo = classMoves().combo
	play(combo[(index - 1) % #combo + 1], holdFor, speed)
end

-- Animação da habilidade `abilityId` (sem animação: não faz nada).
function AttackAnimationController.ability(abilityId: string, holdFor: number)
	local name = ABILITY_MOVES[abilityId]
	if name then
		play(name, holdFor)
	end
end

function AttackAnimationController.init() end

function AttackAnimationController.start()
	localPlayer.CharacterAdded:Connect(function(character: Model)
		loadTracks(character)
	end)
	ClassState.onChanged(function()
		local old = tracks[classMoves().guard]
		for name in LOOPS do
			local track = tracks[name]
			if track and track ~= old and string.find(name, "^Guarda") and track.IsPlaying then
				track:Stop(0.1)
			end
		end
		refreshCarry()
	end)
	local character = localPlayer.Character
	if character then
		task.spawn(loadTracks, character)
	end
	-- Medido (13/12): o script Animate padrão, quando começa (~0,3 s depois do personagem nascer), para e destrói toda
	-- faixa que já está tocando: o porte tocado no carregamento morria ali, sem aviso. Tocar de novo funciona; este laço
	-- religa o porte sempre que ele parar.
	task.spawn(function()
		while true do
			task.wait(0.5)
			refreshCarry()
		end
	end)
end

return AttackAnimationController
