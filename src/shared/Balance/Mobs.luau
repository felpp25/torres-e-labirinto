--!strict
-- Inimigos: Brutamontes (corpo a corpo, segura o jogador), Arremessador (à distância, Torre 2+) e o boneco de treino
-- (só para testes). Quais mobs cada torre usa: Balance/Towers. Os números aqui são na escala da Torre 1; a torre e o
-- andar multiplicam vida e dano (Balance/Towers e Balance/Dungeon).

local Types = require(script.Parent.Parent.Types)

local Mobs: { [string]: Types.MobDef } = table.freeze({
	Brute = table.freeze({
		id = "Brute",
		displayName = "Brutamontes",
		health = 60,
		damage = 12,
		defense = 0,
		walkSpeed = 12,
		aggroRange = 60,
		attackRange = 5,
		hitRange = 7,
		hitWidth = 6,
		telegraphTime = 0.6,
		attackCooldown = 1.5,
		-- Mobs dão pouco; o grosso fica com o boss (GDD > Progressão global e torres).
		xp = 8,
		goldMin = 1,
		goldMax = 3,
		size = Vector3.new(4, 5, 4),
		color = Color3.fromRGB(150, 70, 60),
	} :: Types.MobDef),

	-- Lasca-Viva (Guia de Designer, seção 6: Crias do Poço; o mob da Torre 1 no lugar do Brutamontes, decisão do
	-- designer de 28/11): lasca do Fornax, corpo redondo de basalto rachado, bocarra acesa, cristal roxo nas costas.
	-- MESMOS números do Brutamontes (decisão do designer: ajustar depois de jogar), trocando o soco pela Cabeçada: se
	-- encolhe (aviso de 0,6 s com a faixa no chão), investe ~9 studs em linha reta e fica tonta 0,8 s. Bandos de 3-4.
	-- Ponto fraco nas costas (guia): o cristal leva dano ×1,5 (ensina a rodear o inimigo).
	LascaViva = table.freeze({
		id = "LascaViva",
		displayName = "Lasca-Viva",
		health = 60,
		damage = 12,
		defense = 0,
		walkSpeed = 15, -- designer (28/11): "mais rápidas" (era 12, a do Brutamontes; o jogador anda 16)
		aggroRange = 60,
		attackRange = 9, -- começa a cabeçada de mais longe que o soco (5): a investida alcança
		attack = "Charge",
		hitRange = 9, -- guia: investida de 8-10 studs
		hitWidth = 5,
		telegraphTime = 0.6,
		attackCooldown = 1.5,
		chargeTime = 0.3,
		dizzyTime = 0.8, -- guia: tonta ~0,8 s
		backDamage = 1.5,
		xp = 8,
		goldMin = 1,
		goldMax = 3,
		size = Vector3.new(4, 4.3, 4), -- caixa do modelo de 5,5 studs (guia: 5-6)
		color = Color3.fromRGB(60, 50, 60),
		model = "LascaViva",
		modelHeight = 5.5,
		pack = { 3, 4 },
		-- a brasa de dentro: sem luz, no escuro da caverna ela era só uma silhueta preta (teste de 28/11)
		glow = Color3.fromRGB(255, 120, 50),
		-- Salto (designer, 28/11: "um ataque com pulo"): de média distância, cai em cima de quem se afasta do bando
		leapRange = { 12, 26 },
		leapRadius = 6,
		leapTelegraph = 0.8, -- o círculo marca onde ela vai cair: dá para sair
		leapAirTime = 0.5,
		leapHeight = 9,
		leapCooldown = 5,
	} :: Types.MobDef),

	-- Arremessador (GDD > Torre 2 > Conteúdo; decisões do designer): marca um círculo no chão onde o jogador está e a
	-- pedra cai 0,8 s depois (dá para sair). Fica parado arremessando, mesmo de perto (o Lutador alcança e derruba);
	-- só anda para chegar ao alcance ou à linha de visão. 1 pedra a cada 2,3 s (aviso 0,8 + recarga 1,5). Recompensa
	-- igual à do Brutamontes (mantém o XP da run da Torre 2).
	Thrower = table.freeze({
		id = "Thrower",
		displayName = "Arremessador",
		health = 40,
		damage = 10,
		defense = 0,
		walkSpeed = 10,
		aggroRange = 60,
		attackRange = 30,
		attack = "Lob",
		areaRadius = 4,
		hitRange = 0,
		hitWidth = 0,
		telegraphTime = 0.8,
		attackCooldown = 1.5,
		xp = 8,
		goldMin = 1,
		goldMax = 3,
		size = Vector3.new(3, 4, 3),
		color = Color3.fromRGB(125, 118, 105), -- pedra
	} :: Types.MobDef),

	-- Não anda, não ataca e não dá recompensa. Vida alta: recupera tudo depois de alguns segundos sem apanhar.
	TrainingDummy = table.freeze({
		id = "TrainingDummy",
		displayName = "Boneco de treino",
		health = 5000,
		damage = 0,
		defense = 0,
		walkSpeed = 0,
		aggroRange = 0,
		attackRange = 0,
		hitRange = 0,
		hitWidth = 0,
		telegraphTime = 0,
		attackCooldown = 0,
		xp = 0,
		goldMin = 0,
		goldMax = 0,
		size = Vector3.new(3, 5, 3),
		color = Color3.fromRGB(190, 160, 110),
	} :: Types.MobDef),
})

return Mobs
