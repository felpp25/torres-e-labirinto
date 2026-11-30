--!strict
-- TODOS os atalhos de habilidades e poções num lugar só (para trocar tecla, mexa só aqui).
-- Usado pelo InputController e PotionController (entrada) e pelo HudController (texto da tecla nos ícones).
--
-- Teclado (decisão do designer): 1, 2, 3 = habilidades da classe (na ordem de Balance/Classes > abilities);
-- 4 = ultimate; E = Poção de Vida, R = Poção de Mana, T = Poção de Stamina.
-- B = liga/desliga a Bússola (Select no controle; no celular, tocar no mostrador).
-- Fora daqui: clique = ataque, Q = esquiva, C = painel Personagem, J = Missões, F = loja (lobby) / próximo aliado (espectador).
-- Controle: habilidades Y, R1, L2; ultimate L1; poções no direcional (a loja usa o direcional para cima).

export type Slot = {
	key: Enum.KeyCode, -- teclado
	pad: Enum.KeyCode, -- controle
	label: string, -- tecla mostrada no ícone do HUD
}

-- Por POSIÇÃO na lista de habilidades da classe.
local ABILITIES: { Slot } = {
	{ key = Enum.KeyCode.One, pad = Enum.KeyCode.ButtonY, label = "1" },
	{ key = Enum.KeyCode.Two, pad = Enum.KeyCode.ButtonR1, label = "2" },
	{ key = Enum.KeyCode.Three, pad = Enum.KeyCode.ButtonL2, label = "3" },
}

local ULTIMATE: Slot = { key = Enum.KeyCode.Four, pad = Enum.KeyCode.ButtonL1, label = "4" }

-- Por id do item (Balance/Shop).
local POTIONS: { [string]: Slot } = {
	HealthPotion = {
		key = Enum.KeyCode.E,
		pad = Enum.KeyCode.DPadLeft,
		label = "E",
	},
	ManaPotion = { key = Enum.KeyCode.R, pad = Enum.KeyCode.DPadDown, label = "R" },
	StaminaPotion = {
		key = Enum.KeyCode.T,
		pad = Enum.KeyCode.DPadRight,
		label = "T",
	},
}

-- Bússola (CompassController)
local COMPASS = { key = Enum.KeyCode.B, pad = Enum.KeyCode.ButtonSelect, label = "B" }

return table.freeze({
	compass = table.freeze(COMPASS),
	abilities = table.freeze(ABILITIES),
	ultimate = table.freeze(ULTIMATE),
	potions = table.freeze(POTIONS),
})
