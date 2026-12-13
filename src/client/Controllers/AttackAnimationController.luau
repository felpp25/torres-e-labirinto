--!strict
-- Animações de golpe do Lutador (punho sempre fechado). As animações são montadas por código em
-- scripts/animacoes-lutador.py e sobem pelo Open Cloud como assets de Animação: os ids ficam aqui.
--
-- O InputController chama `combo`/`ability` no mesmo instante em que o pedido vai para o servidor (o impacto cai em
-- ~0,09 s nos socos leves e ~0,14 s nos pesados). Animação tocada no Animator do próprio personagem replica sozinha
-- para os outros jogadores, com os marcadores que o AttackFxController usa para os efeitos.
-- "Guarda" (Action, em laço, só do tronco para cima) fica por baixo enquanto o combo está aberto; os golpes (Action2)
-- usam o corpo todo (passo, agachada) e começam e terminam na guarda com as pernas em repouso.

local Players: Players = game:GetService("Players")

local IDS: { [string]: number } = {
	Guarda = 79270441906669,
	Combo1 = 135310710440222, -- jab de esquerda
	Combo2 = 72605681753357, -- direto de direita
	Combo3 = 118644337279927, -- uppercut de esquerda (finalizador)
	PalmaDeFerro = 91527607681712,
	ChuteGiratorio = 70867264471866,
	RajadaDeCemPunhos = 101337404889752,
	FocoInterior = 107452736380757,
}

-- Um golpe do combo por posição (o combo do Lutador tem 3; se crescer, os extras repetem os primeiros).
local COMBO_MOVES: { string } = { "Combo1", "Combo2", "Combo3" }

-- Habilidade (id do Balance/Abilities) -> animação.
local ABILITY_MOVES: { [string]: string } = {
	IronPalm = "PalmaDeFerro",
	SpinKick = "ChuteGiratorio",
	HundredFists = "RajadaDeCemPunhos",
	InnerFocus = "FocoInterior",
}

local MOVE_FADE = 0.04 -- s de mistura na entrada do golpe (curto: o impacto vem em ~0,09 s)
local GUARD_FADE_IN = 0.08
local GUARD_FADE_OUT = 0.3 -- volta devagar para a animação normal quando o combo fecha

local localPlayer = Players.LocalPlayer

local AttackAnimationController = {}

local tracks: { [string]: AnimationTrack } = {}
local current: AnimationTrack? = nil
local guardUntil = 0
local loadToken = 0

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
	end
end

-- Mantém a guarda por `holdFor` segundos a partir de agora (o que vier depois só estica).
local function holdGuard(holdFor: number)
	local guard = tracks.Guarda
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

local function play(name: string, holdFor: number)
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
		if known == id and name ~= "Guarda" then
			return name
		end
	end
	return nil
end

-- Golpe `index` do combo (1 = primeiro); a guarda fica `holdFor` segundos (recuperação + janela do combo).
function AttackAnimationController.combo(index: number, holdFor: number)
	play(COMBO_MOVES[(index - 1) % #COMBO_MOVES + 1], holdFor)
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
	local character = localPlayer.Character
	if character then
		task.spawn(loadTracks, character)
	end
end

return AttackAnimationController
