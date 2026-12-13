--!strict
-- Sons dos golpes do Lutador (pedido do designer em 12/12). Montados por scripts/golpes-sons.py (gravações CC0 em
-- camadas; o Foco Interior é o sintetizado aprovado na 1ª versão), todos num arquivo só: cada som é um trecho do arquivo
-- (PlaybackRegion), e os socos têm várias tomadas, sorteadas sem repetir a anterior. Áudio não aceita versão nova e o
-- Open Cloud limita os uploads por mês, então um arquivo serve para todos (mudou um som: gerar de novo, subir e trocar
-- aqui o id e a tabela que o script imprime).
-- Vozes: AudioPlayers já carregados, cada um ligado por um Wire a um AudioEmitter num Attachment. Tocar = levar o
-- Attachment até o golpe, escolher o trecho e dar Play (o primeiro golpe não espera o arquivo carregar). Quem ouve é a
-- câmera (SoundService.DefaultListenerLocation = Camera, no place).

local ContentProvider: ContentProvider = game:GetService("ContentProvider")

local ASSET = "rbxassetid://75049413506037"

-- Volume de cada som (0 a 3; o script calcula pelo volume percebido) e as tomadas: trechos do arquivo (s).
type Sound = { volume: number, takes: { NumberRange }, last: number? }
local SOUNDS: { [string]: Sound } = {
	-- soco rápido cortando o ar
	Swing = { volume = 0.44, takes = { NumberRange.new(0.046, 0.464), NumberRange.new(0.756, 1.174) } },
	SwingPesado = { volume = 0.64, takes = { NumberRange.new(1.466, 2.034) } }, -- gancho
	Giro = { volume = 0.43, takes = { NumberRange.new(2.326, 3.014) } }, -- chute giratório
	-- "pá" do jab e do direto
	HitLeve = {
		volume = 0.74,
		takes = { NumberRange.new(3.306, 4.114), NumberRange.new(4.406, 4.925), NumberRange.new(5.217, 5.797) },
	},
	-- cada soco da Rajada
	HitRajada = {
		volume = 0.57,
		takes = { NumberRange.new(6.089, 6.277), NumberRange.new(6.569, 6.757), NumberRange.new(7.049, 7.237) },
	},
	-- estrondo (Palma, gancho, golpe final, chute)
	HitPesado = { volume = 0.99, takes = { NumberRange.new(7.529, 8.707) } },
	Carga = { volume = 0.38, takes = { NumberRange.new(8.999, 9.207) } }, -- energia subindo até o soco
	FocoCarga = { volume = 0.55, takes = { NumberRange.new(9.499, 9.987) } },
	FocoBurst = { volume = 0.75, takes = { NumberRange.new(10.279, 12.686) } },
}

local VOICE_COUNT = 12 -- sons ao mesmo tempo (a Rajada tem 13 socos em 1,3 s; cada um dura 0,18 s)
-- Volume pela distância (studs): cheio até 15; um golpe a 120 studs já não se ouve.
local DISTANCE_CURVE: { [number]: number } = { [0] = 1, [15] = 1, [50] = 0.45, [120] = 0 }

type Voice = { player: AudioPlayer, attachment: Attachment }
local voices: { Voice } = {}
local nextVoice = 1
local rng = Random.new()

local AttackSounds = {}

-- Cria as vozes presas a uma peça ancorada na origem (a âncora dos efeitos).
function AttackSounds.init(anchor: BasePart)
	for index = 1, VOICE_COUNT do
		local attachment = Instance.new("Attachment")
		attachment.Name = "Voz" .. index
		local emitter = Instance.new("AudioEmitter")
		emitter:SetDistanceAttenuation(DISTANCE_CURVE)
		emitter.Parent = attachment
		local player = Instance.new("AudioPlayer")
		player.Asset = ASSET
		player.Parent = attachment
		local wire = Instance.new("Wire")
		wire.SourceInstance = player
		wire.TargetInstance = emitter
		wire.Parent = attachment
		attachment.Parent = anchor
		table.insert(voices, { player = player, attachment = attachment })
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ voices[1].player })
		end)
	end)
end

-- Toca um som num ponto do mundo. speed muda a altura e a duração juntas (1 = como foi gerado).
function AttackSounds.play(name: string, position: Vector3, speed: number?)
	local sound = SOUNDS[name]
	local voice = voices[nextVoice]
	if not sound or not voice then
		return
	end
	-- Sorteia a tomada sem repetir a anterior (a mesma amostra seguida soa como máquina).
	local count = #sound.takes
	local take = rng:NextInteger(1, count)
	if count > 1 and take == sound.last then
		take = take % count + 1
	end
	sound.last = take
	local region = sound.takes[take]
	nextVoice = nextVoice % #voices + 1 -- a voz mais antiga é reaproveitada
	local player = voice.player
	if player.IsPlaying then
		player:Stop()
	end
	voice.attachment.WorldPosition = position
	player.PlaybackRegion = region
	player.TimePosition = region.Min
	player.PlaybackSpeed = speed or 1
	player.Volume = sound.volume
	player:Play()
end

return AttackSounds
