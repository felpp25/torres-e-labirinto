--!strict
-- Sons dos golpes do Lutador (pedido do designer em 12/12). Sintetizados por scripts/golpes-sons.py, todos num arquivo
-- só: cada som é um trecho do arquivo (PlaybackRegion). Áudio não aceita versão nova e o Open Cloud limita os uploads
-- por mês, então um arquivo serve para todos (mudou um som: gerar de novo, subir e trocar aqui o id e os trechos que o
-- script imprime).
-- Vozes: AudioPlayers já carregados, cada um ligado por um Wire a um AudioEmitter num Attachment. Tocar = levar o
-- Attachment até o golpe, escolher o trecho e dar Play (o primeiro golpe não espera o arquivo carregar). Quem ouve é a
-- câmera (SoundService.DefaultListenerLocation = Camera, no place).

local ContentProvider: ContentProvider = game:GetService("ContentProvider")

local ASSET = "rbxassetid://119756638160492"

-- Trechos do arquivo (s) e volume de cada som (0 a 3).
type Region = { from: number, to: number, volume: number }
local REGIONS: { [string]: Region } = {
	Swing = { from = 0.046, to = 0.274, volume = 0.45 }, -- soco rápido cortando o ar
	SwingPesado = { from = 0.566, to = 0.894, volume = 0.55 }, -- gancho
	Giro = { from = 1.186, to = 1.654, volume = 0.6 }, -- chute giratório
	HitLeve = { from = 1.946, to = 2.254, volume = 0.8 }, -- "pá" do jab e do direto
	HitRajada = { from = 2.546, to = 2.724, volume = 0.6 }, -- cada soco da Rajada
	HitPesado = { from = 3.016, to = 4.594, volume = 1 }, -- estrondo (Palma, gancho, golpe final, chute)
	Carga = { from = 4.886, to = 5.064, volume = 0.5 }, -- energia subindo até o soco
	FocoCarga = { from = 5.356, to = 5.844, volume = 0.55 },
	FocoBurst = { from = 6.136, to = 8.543, volume = 0.75 },
}

local VOICE_COUNT = 12 -- sons ao mesmo tempo (a Rajada tem 13 socos em 1,3 s; cada um dura 0,18 s)
-- Volume pela distância (studs): cheio até 15; um golpe a 120 studs já não se ouve.
local DISTANCE_CURVE: { [number]: number } = { [0] = 1, [15] = 1, [50] = 0.45, [120] = 0 }

type Voice = { player: AudioPlayer, attachment: Attachment }
local voices: { Voice } = {}
local nextVoice = 1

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
	local region = REGIONS[name]
	local voice = voices[nextVoice]
	if not region or not voice then
		return
	end
	nextVoice = nextVoice % #voices + 1 -- a voz mais antiga é reaproveitada
	local player = voice.player
	if player.IsPlaying then
		player:Stop()
	end
	voice.attachment.WorldPosition = position
	player.PlaybackRegion = NumberRange.new(region.from, region.to)
	player.TimePosition = region.from
	player.PlaybackSpeed = speed or 1
	player.Volume = region.volume
	player:Play()
end

return AttackSounds
