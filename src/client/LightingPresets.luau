--!strict
-- Iluminação de cada lugar. O Lighting do Roblox vale para o mundo inteiro (lobby e andares da torre), então o
-- LightingController troca o preset no cliente conforme o jogador está no lobby ou numa run.
-- - Lobby 1 (Abismo de Áuren): meia-noite; a luz vem do feixe, dos cristais roxos e das lanternas de Áuren montados no
--   mundo. Teste de visual (o designer achou a primeira versão "apagada, fosca, antiga"): ambiente mais baixo e violeta
--   (contraste: escuro onde é escuro, vivo onde há luz), névoa clara e roxa que acende com a distância e em volta das
--   luzes (Haze/Glare) em vez de escurecer, Bloom forte e mais saturação e contraste. Junto com LightingStyle =
--   Realistic e ShadowSoftness 0,12, que ficam no Lighting do place (valem para lobby e torre).
--   Versões anteriores: a do briefing (24, 20, 34; névoa escura 0,4) deixava a rocha preta; a primeira correção
--   (75, 62, 105; exposição +0,8) achatava tudo num violeta morno.
-- - Caverna: a Torre 1 (andares em caverna de Terrain, Balance/Towers > layout).
-- - Torre: o visual de antes do Lobby 1 (luz de dia do template), na Torre 2 (labirinto greybox, sem luzes) até ela
--   ganhar iluminação própria.

export type Preset = {
	clockTime: number,
	brightness: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	environmentDiffuseScale: number,
	environmentSpecularScale: number,
	exposureCompensation: number,
	atmosphere: {
		density: number,
		offset: number,
		color: Color3,
		decay: Color3,
		glare: number,
		haze: number,
	},
	bloom: { intensity: number, size: number, threshold: number },
	colorCorrection: { brightness: number, contrast: number, saturation: number, tintColor: Color3 },
	sunRays: { enabled: boolean, intensity: number, spread: number },
	sky: { starCount: number, celestialBodiesShown: boolean },
	-- água do Terrain (propriedades do Terrain, valem para o mundo inteiro: trocam junto com o lugar)
	water: Water,
}

export type Water = {
	color: Color3,
	transparency: number,
	reflectance: number,
	waveSize: number,
	waveSpeed: number,
}

-- a de antes do Lago Espelhado (escura, parada e espelhada): torre e caverna continuam com ela
local WATER_DEFAULT: Water = {
	color = Color3.fromRGB(28, 30, 48),
	transparency = 0.25,
	reflectance = 1,
	waveSize = 0,
	waveSpeed = 0,
}
-- Lago Espelhado (designer, 29/11: "brilho vindo do fundo"): transparente o bastante para a luz ciano dos cristais do
-- fundo aparecer, ainda espelhando a cascata; ondinhas lentas. Com a água parada e reflexo 1 o lago ficava preto.
local WATER_LAKE: Water = {
	color = Color3.fromRGB(20, 70, 82),
	transparency = 0.75,
	reflectance = 0.45,
	waveSize = 0.05,
	waveSpeed = 6,
}

local function waterWith(color: Color3): Water
	local w = table.clone(WATER_DEFAULT)
	w.color = color
	return w
end

-- Caverna fechada: a luz do "céu" (OutdoorAmbient e EnvironmentDiffuse) é bloqueada pelo teto. O Roblox calcula esse
-- bloqueio aos poucos e só perto da câmera: nos primeiros segundos tudo recebia a luz do céu e depois escurecia em
-- volta do personagem, enquanto o longe continuava claro (bug do vídeo em lobby1-claude-code/bugs). Por isso a luz de
-- fundo vai TODA no Ambient (que não é bloqueado). Medido no Acampamento: 108, 96, 142 (a soma do Ambient e do
-- OutdoorAmbient de antes) ficou estável mas mais escuro que o começo do vídeo; 140, 126, 182 chega perto dele.
local Lobby1: Preset = {
	clockTime = 0,
	brightness = 3,
	ambient = Color3.fromRGB(140, 126, 182),
	outdoorAmbient = Color3.fromRGB(0, 0, 0),
	environmentDiffuseScale = 0,
	environmentSpecularScale = 1, -- reflexo do chão molhado (Piso de Áuren)
	exposureCompensation = 0.35,
	-- Cores de névoa e de correção pouco saturadas (vídeo "Environmental Art": a Atmosphere mistura as cores da cena
	-- sem supersaturar). O designer achou as luzes fortes demais com Bloom 1,2, saturação 0,35 e Haze 1,3.
	atmosphere = {
		density = 0.3,
		offset = 0.15,
		color = Color3.fromRGB(135, 120, 160),
		decay = Color3.fromRGB(95, 80, 120),
		glare = 0.1,
		haze = 0.6,
	},
	bloom = { intensity = 0.6, size = 24, threshold = 1.4 },
	colorCorrection = {
		brightness = 0,
		contrast = 0.12,
		saturation = 0.05,
		tintColor = Color3.fromRGB(255, 250, 255),
	},
	sunRays = { enabled = false, intensity = 0.01, spread = 0.1 }, -- caverna fechada, sem sol
	-- Sem estrelas nem lua: medido em Play, o céu da meia-noite vazava por trás do teto escuro (pontinhos brancos)
	sky = { starCount = 0, celestialBodiesShown = false },
	water = WATER_LAKE,
}

-- Torre em caverna (Torre 1, Caverna das Profundezas): fechada como o lobby, então a mesma regra (luz de fundo toda
-- no Ambient, sem céu). Névoa curta dá profundidade às grutas grandes; as fontes de luz são as do mundo (Gotas da
-- Fenda, cristais, lava, Musgo-Lume: CavernDecor). Este é o dos Veios da Fenda (roxo); os outros ambientes mudam só
-- o tom (`cavernVariant`).
local Caverna: Preset = {
	clockTime = 0,
	brightness = 3,
	-- mais baixo que o lobby: as Gotas da Fenda (luz roxa) e os cristais dos ambientes fazem o contraste
	ambient = Color3.fromRGB(132, 120, 170),
	outdoorAmbient = Color3.fromRGB(0, 0, 0),
	environmentDiffuseScale = 0,
	environmentSpecularScale = 1,
	exposureCompensation = 0.4,
	atmosphere = {
		density = 0.34,
		offset = 0.1,
		color = Color3.fromRGB(120, 105, 150),
		decay = Color3.fromRGB(80, 66, 108),
		glare = 0.05,
		haze = 0.8,
	},
	bloom = { intensity = 0.6, size = 24, threshold = 1.4 },
	colorCorrection = {
		brightness = 0,
		contrast = 0.14,
		saturation = 0.05,
		tintColor = Color3.fromRGB(255, 250, 255),
	},
	sunRays = { enabled = false, intensity = 0.01, spread = 0.1 },
	sky = { starCount = 0, celestialBodiesShown = false },
	water = WATER_DEFAULT,
}

-- Mesma caverna com outro tom: luz de fundo, névoa (cor e cor ao longe) e água
local function cavernVariant(ambient: Color3, fog: Color3, decay: Color3, water: Color3?): Preset
	local preset = table.clone(Caverna)
	preset.ambient = ambient
	preset.atmosphere = table.clone(Caverna.atmosphere)
	preset.atmosphere.color = fog
	preset.atmosphere.decay = decay
	preset.water = if water then waterWith(water) else WATER_DEFAULT
	return preset
end

-- Galerias de Musgo-Lume: verde-acinzentado (o verde forte vem do musgo que brilha)
local CavernaMusgo =
	cavernVariant(Color3.fromRGB(138, 150, 152), Color3.fromRGB(110, 134, 122), Color3.fromRGB(66, 88, 76))
-- Poços de Calor: quente, névoa avermelhada (a lava faz o laranja)
local CavernaPocos =
	cavernVariant(Color3.fromRGB(150, 116, 124), Color3.fromRGB(150, 100, 92), Color3.fromRGB(96, 52, 48))
-- Cisternas Afogadas: frio, névoa azulada, água ciano-escura
local CavernaCisternas = cavernVariant(
	Color3.fromRGB(132, 148, 178),
	Color3.fromRGB(104, 132, 156),
	Color3.fromRGB(58, 78, 104),
	Color3.fromRGB(34, 112, 124)
)

local Tower: Preset = {
	clockTime = 14.5,
	brightness = 3,
	ambient = Color3.fromRGB(70, 70, 70),
	outdoorAmbient = Color3.fromRGB(70, 70, 70),
	environmentDiffuseScale = 1,
	environmentSpecularScale = 1,
	exposureCompensation = 0,
	atmosphere = {
		density = 0.3,
		offset = 0.25,
		color = Color3.fromRGB(199, 199, 199),
		decay = Color3.fromRGB(106, 112, 125),
		glare = 0,
		haze = 0,
	},
	bloom = { intensity = 1, size = 24, threshold = 2 },
	colorCorrection = { brightness = 0, contrast = 0, saturation = 0, tintColor = Color3.new(1, 1, 1) },
	sunRays = { enabled = true, intensity = 0.01, spread = 0.1 },
	sky = { starCount = 3000, celestialBodiesShown = true },
	water = WATER_DEFAULT,
}

-- preset de cada ambiente da caverna (Balance/Caverns > environments); sem ambiente: Caverna
local byEnvironment: { [string]: Preset } = {
	MusgoLume = CavernaMusgo,
	VeiosDaFenda = Caverna,
	PocosDeCalor = CavernaPocos,
	CisternasAfogadas = CavernaCisternas,
}

return table.freeze({
	Lobby1 = Lobby1,
	Caverna = Caverna,
	Tower = Tower,
	byEnvironment = table.freeze(byEnvironment),
})
