--!strict
-- Sons dos golpes do Lutador (pedido do designer em 12/12). Duas fontes:
-- * Soco que acerta: gravações reais da biblioteca Pro Sound Effects, que o Roblox licenciou para qualquer experiência
--   (conta "ProSoundEffects" na Creator Store; não gasta upload). As versões 1 e 2, montadas por nós, foram
--   reprovadas ("bateria virtual"; depois, "quero um soco mais realista").
-- * "Vuuush", Carga e Foco Interior: o nosso arquivo (scripts/golpes-sons.py), um trecho por som (PlaybackRegion). Os
--   socos que ainda estão nele não são usados. Áudio não aceita versão nova e o Open Cloud limita os uploads por mês:
--   mudou um som dele = gerar de novo, subir e trocar aqui o id e os trechos que o script imprime.
-- Cada som tem várias versões, sorteadas sem repetir a anterior; cada versão tem o seu volume (medido: volume percebido,
-- com a ponderação A, comparado ao do FocoBurst, aprovado).
-- Vozes: AudioPlayers já carregados, cada um ligado por um Wire a um AudioEmitter num Attachment, separados por
-- arquivo. Tocar = levar o Attachment até o golpe, escolher o trecho e dar Play (o primeiro golpe não espera o arquivo
-- carregar). Quem ouve é a câmera (SoundService.DefaultListenerLocation = Camera, no place).

local ContentProvider: ContentProvider = game:GetService("ContentProvider")

local SPRITE = "rbxassetid://75049413506037" -- o nosso arquivo

type Take = { asset: string, region: NumberRange?, volume: number }
type Sound = { takes: { Take }, last: number? }

local function ours(from: number, to: number, volume: number): Take
	return { asset = SPRITE, region = NumberRange.new(from, to), volume = volume }
end

-- Arquivo inteiro da biblioteca Pro Sound Effects (o nome na Creator Store vai no comentário).
local function library(id: number, volume: number): Take
	return { asset = "rbxassetid://" .. id, volume = volume }
end

local SOUNDS: { [string]: Sound } = {
	-- soco rápido cortando o ar
	Swing = { takes = { ours(0.046, 0.464, 0.44), ours(0.756, 1.174, 0.44) } },
	SwingPesado = { takes = { ours(1.466, 2.034, 0.64) } }, -- gancho
	Giro = { takes = { ours(2.326, 3.014, 0.43) } }, -- chute giratório
	-- jab e direto: soco seco no saco de pancada
	HitLeve = {
		takes = {
			library(9117969078, 0.36), -- Punching Bag Hits 19
			library(9117967328, 0.54), -- Punching Bag Hits 1
			library(9117969202, 0.7), -- Punching Bag Hits 21
			library(9117968256, 0.84), -- Punching Bag Hits 10
		},
	},
	-- cada soco da Rajada: os mais curtos
	HitRajada = {
		takes = {
			library(9117967582, 0.44), -- Punching Bag Hits 2
			library(9117968168, 0.9), -- Punching Bag Hits 8
			library(9117969314, 0.89), -- Punching Bag Hits 20
		},
	},
	-- golpe pesado (Palma, gancho, golpe final da Rajada, chute): soco encorpado
	HitPesado = {
		takes = {
			library(9117970193, 0.35), -- Punch Kit Beefy Hit 7
			library(9117969990, 0.48), -- Punch Kit Beefy Hit 6
			library(9117970227, 0.55), -- Punch Kit Beefy Hit 8
		},
	},
	Carga = { takes = { ours(8.999, 9.207, 0.38) } }, -- energia subindo até o soco
	FocoCarga = { takes = { ours(9.499, 9.987, 0.55) } },
	FocoBurst = { takes = { ours(10.279, 12.686, 0.75) } },
}

-- Vozes por arquivo: o nosso toca vários sons ao mesmo tempo; cada arquivo da biblioteca é uma versão só.
local SPRITE_VOICES = 12
local LIBRARY_VOICES = 3 -- a Rajada repete uma versão a cada 2 ou 3 socos (0,1 s entre eles)
-- Volume pela distância (studs): cheio até 15; um golpe a 120 studs já não se ouve.
local DISTANCE_CURVE: { [number]: number } = { [0] = 1, [15] = 1, [50] = 0.45, [120] = 0 }

type Voice = { player: AudioPlayer, attachment: Attachment }
type Pool = { voices: { Voice }, nextVoice: number }
local pools: { [string]: Pool } = {}
local rng = Random.new()

local AttackSounds = {}

local function newVoice(anchor: BasePart, asset: string, name: string): Voice
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	local emitter = Instance.new("AudioEmitter")
	emitter:SetDistanceAttenuation(DISTANCE_CURVE)
	emitter.Parent = attachment
	local player = Instance.new("AudioPlayer")
	player.Asset = asset
	player.Parent = attachment
	local wire = Instance.new("Wire")
	wire.SourceInstance = player
	wire.TargetInstance = emitter
	wire.Parent = attachment
	attachment.Parent = anchor
	return { player = player, attachment = attachment }
end

-- Cria as vozes presas a uma peça ancorada na origem (a âncora dos efeitos).
function AttackSounds.init(anchor: BasePart)
	local toLoad: { Instance } = {}
	for _, sound in SOUNDS do
		for _, take in sound.takes do
			if not pools[take.asset] then
				local count = if take.asset == SPRITE then SPRITE_VOICES else LIBRARY_VOICES
				local pool: Pool = { voices = {}, nextVoice = 1 }
				for index = 1, count do
					table.insert(pool.voices, newVoice(anchor, take.asset, `Voz{#toLoad + 1}_{index}`))
				end
				pools[take.asset] = pool
				table.insert(toLoad, pool.voices[1].player)
			end
		end
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(toLoad)
		end)
	end)
end

-- Toca um som num ponto do mundo. speed muda a altura e a duração juntas (1 = como foi gravado).
function AttackSounds.play(name: string, position: Vector3, speed: number?)
	local sound = SOUNDS[name]
	if not sound then
		return
	end
	-- Sorteia a versão sem repetir a anterior (a mesma amostra seguida soa como máquina).
	local count = #sound.takes
	local index = rng:NextInteger(1, count)
	if count > 1 and index == sound.last then
		index = index % count + 1
	end
	sound.last = index
	local take = sound.takes[index]
	local pool = pools[take.asset]
	if not pool then
		return
	end
	local voice = pool.voices[pool.nextVoice]
	pool.nextVoice = pool.nextVoice % #pool.voices + 1 -- a voz mais antiga é reaproveitada
	local player = voice.player
	if player.IsPlaying then
		player:Stop()
	end
	voice.attachment.WorldPosition = position
	local region = take.region
	if region then
		player.PlaybackRegion = region
		player.TimePosition = region.Min
	else
		player.TimePosition = 0
	end
	player.PlaybackSpeed = speed or 1
	player.Volume = take.volume
	player:Play()
end

return AttackSounds
