--!strict
-- Sons dos golpes do Lutador (pedido do designer em 12/12) e das habilidades do Guerreiro, do Mago e do Arqueiro (13/12:
-- quem toca é o ClassFxController). Duas fontes:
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

-- Trecho de um arquivo da biblioteca (do segundo `from` ao `to`). Os arquivos de lá juntam várias tomadas e silêncio
-- no começo: o trecho começa no ataque do som (medido a cada 50 ms com AudioAnalyzer, 13/12). Um arquivo usado em
-- mais de um trecho deve ter TODAS as tomadas com trecho (a voz guarda o último PlaybackRegion).
local function clip(id: number, from: number, to: number, volume: number): Take
	return { asset = "rbxassetid://" .. id, region = NumberRange.new(from, to), volume = volume }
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

	-- ===== Guerreiro, Mago e Arqueiro (13/12): só gravações da Pro Sound Effects =====
	-- Volume: pico percebido (ponderação A) de cada trecho levado a um alvo em dB; os socos aprovados ficam em -12,5
	-- (golpe normal); golpes repetidos -15 a -17, ultimates -8 a -10. Volume 3 é o máximo do AudioPlayer.

	-- espada que acerta (Sword Duel: lâmina pesada com o "vuuush" junto)
	EspadaCorte = {
		takes = {
			clip(9119746108, 0.42, 0.95, 0.56), -- Sword Duel 402
			clip(9119746093, 0.93, 1.5, 0.89), -- Sword Duel 302
			clip(9119746351, 0.53, 1.0, 0.71), -- Sword Duel 5
			clip(9119746351, 1.47, 1.95, 0.71),
			clip(9119746355, 0.6, 1.1, 1.26), -- Sword Duel 7
			clip(9119746355, 1.57, 2.05, 1.12),
			clip(9119746355, 2.47, 2.95, 1.12),
		},
	},
	-- corte final (metal que bate e fica ressoando)
	EspadaFinal = { takes = { clip(9116690113, 0.33, 1.8, 1.41) } }, -- Metal Impacts 3
	-- raio vermelho da Investida Rubra
	Raio = {
		takes = {
			clip(9116279560, 0, 0.78, 1.15), -- Lightning Flashes Quick Electrical Bursts 56
			clip(9116276961, 0, 1.05, 0.62), -- ... 22
			clip(9116276051, 0.03, 1.1, 0.9), -- ... 11
			clip(9116275998, 0.04, 1.2, 0.77), -- ... 13
			clip(9116278351, 0.03, 1.25, 0.83), -- ... 38
		},
	},
	-- deslocamento rápido (avanço; com velocidade 0,7, a espada colossal caindo)
	Avanco = {
		takes = {
			clip(9114157694, 0.05, 0.95, 0.89), -- Doppler Whooshes Crackly Airy Bursts
			clip(9114159112, 0.1, 1.0, 0.98),
			clip(9114157695, 0.1, 1.0, 0.94),
		},
	},
	Bastiao = { takes = { clip(9119072660, 0, 0.7, 0.3) } }, -- Shield Clang As Hit Metal Sword Hubcap 1
	Brilho = { takes = { clip(9117884922, 0.18, 1.05, 1.55) } }, -- Power Up Sweeteners 11
	Invoca = { takes = { clip(9116393765, 0.03, 1.85, 1.62) } }, -- Magic Glow Short Pulsing Bursts 6
	ImpactoMetal = { takes = { clip(9116690113, 0.33, 3.3, 2.0) } }, -- Metal Impacts 3 (inteiro)
	ImpactoMagico = { takes = { clip(9116384485, 0.08, 3.1, 1.35) } }, -- Magic Burst 1
	Estrondo = { takes = { clip(9125484367, 0, 3.5, 3) } }, -- Deep Hits Big Reverberant Booms (grave, por baixo)

	-- Mago
	Orbe = {
		takes = {
			clip(9125640290, 0.03, 0.9, 1.35), -- Magic Poofs Short Breathy Bursts Wheezy Punchy 2
			clip(9116405618, 0, 0.85, 2.26), -- Magic Poofs Short Breathy Bursts Punchy 2
		},
	},
	OrbeAcerta = {
		takes = {
			clip(9116384799, 0.04, 1.3, 1.74), -- Magic Burst 2 (curto)
			clip(9116384757, 0.04, 1.3, 1.91), -- Magic Burst 1 (curto)
			clip(9116385056, 0.04, 1.3, 1.4), -- Magic Burst 3 (curto)
		},
	},
	Feixe = {
		takes = {
			clip(9119905054, 0.08, 1.75, 1.9), -- Synth Zap Tones Descending Throbby
			clip(9119903603, 0.04, 1.75, 2.24),
		},
	},
	Correntes = { takes = { clip(9116460113, 0, 0.75, 0.58) } }, -- Manacles Metal Clangs 3
	Protecao = {
		takes = {
			clip(9116393976, 0, 1.6, 2.34), -- Magic Glow Short Pulsing Bursts 9
			clip(9116394525, 0.03, 1.75, 2.5), -- ... 15
		},
	},
	EtereoCarga = { takes = { clip(9114056642, 0.12, 1.3, 1.3) } }, -- Descending Synth Burst Tonal Light Phasing 1
	EtereoImpacto = {
		takes = {
			clip(9116384483, 0.24, 3.7, 2.11), -- Magic Burst 3 (longo)
			clip(9116384762, 0.24, 2.6, 1.74), -- Magic Burst 4
		},
	},

	-- Arqueiro
	Arco = {
		takes = {
			clip(9125405163, 0.05, 0.7, 0.57), -- Bow Stretches Wood Creaking 1
			clip(9125407239, 0.08, 0.9, 0.73), -- ... 7
		},
	},
	Flecha = {
		takes = {
			clip(9113166206, 0.87, 1.6, 1.91), -- Arrow Out Whooshing Pass By
			clip(9113166218, 0.87, 1.6, 1.95),
			clip(9113166361, 0.87, 1.6, 1.72),
			clip(9113166355, 0.87, 1.6, 1.35),
		},
	},
	FlechaAcerta = {
		takes = {
			clip(9113161406, 0.66, 1.15, 0.32), -- Arrow In And Hit 13
			clip(9113161553, 0.52, 1.0, 0.42), -- ... 15
		},
	},
	Fogo = {
		takes = {
			clip(9114463208, 0.18, 1.65, 2.75), -- Flame Licks 7
			clip(9114463219, 0.18, 1.6, 2.1), -- Flame Licks 8
		},
	},
	Asas = {
		takes = {
			clip(9125386815, 0.2, 2.5, 3), -- Bat Noises Bursts Of Wings Flapping 3
			clip(9125386730, 0.2, 2.9, 3), -- ... 2
		},
	},
	IcaroTiro = { takes = { clip(9125534180, 0.75, 1.6, 2.4) } }, -- Electronic Bys Fast Humming Whooshes Flutter
	IcaroAcerta = { takes = { clip(9116384473, 0.24, 2.4, 1.38) } }, -- Magic Burst 2 (longo)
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
