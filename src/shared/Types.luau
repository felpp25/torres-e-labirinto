--!strict
-- Tipos compartilhados entre servidor e cliente.
-- Identificadores em inglês (código); textos de interface em português (displayName).

-- Os 7 atributos do GDD (docs/GDD-resumo.md > Atributos).
export type AttributeName = "Strength" | "Vitality" | "Intelligence" | "Wisdom" | "Dexterity" | "Defense" | "Luck"

export type Attributes = {
	Strength: number, -- Força: dano físico
	Vitality: number, -- Vitalidade: vida máxima
	Intelligence: number, -- Inteligência: dano mágico
	Wisdom: number, -- Sabedoria: mana máxima
	Dexterity: number, -- Destreza: stamina
	Defense: number, -- Defesa: reduz dano físico e mágico
	Luck: number, -- Sorte: crítico e achados raros (Coração, equipamentos; baús no futuro)
}

-- Físico escala com Força; mágico escala com Inteligência. O recurso gasto é de cada habilidade (AbilityDef).
export type DamageType = "Physical" | "Magical"
export type ResourceType = "Stamina" | "Mana"
-- Recurso que uma habilidade gasta. "Ultimate" = a barra de ultimate (enche lutando; `cost` 100 = barra cheia).
export type AbilityResource = ResourceType | "Ultimate"

-- Um golpe do combo do ataque básico. Corpo a corpo: caixa `range` × `width` à frente. À distância (classe com
-- `ranged`): um projétil que voa `range` studs na mira e acerta o primeiro inimigo do caminho.
export type ComboHitDef = {
	baseDamage: number,
	range: number, -- profundidade da hitbox à frente do personagem (studs); à distância: alcance do projétil
	width: number, -- largura da hitbox (studs); à distância: grossura do projétil
	recovery: number, -- tempo mínimo até o próximo golpe (s)
	knockback: number, -- velocidade do empurrão aplicado no alvo (studs/s); 0 = nenhum
	isFinisher: boolean, -- golpe final do combo (tremor de câmera)
	splashRadius: number?, -- à distância: o projétil explode e acerta todos neste raio (0/nil = só o alvo)
}

-- Ataque básico à distância (Mago e Arqueiro): projétil na mira do jogador.
export type RangedDef = {
	projectileSpeed: number, -- studs/s (o dano chega depois de distância ÷ velocidade)
	aimAngle: number, -- graus em volta da mira em que o servidor "gruda" o tiro no inimigo mais perto do ângulo
	fx: string, -- efeito do projétil no cliente (client/Controllers/ClassFxController)
}

-- Habilidades. Cada uma declara o próprio recurso pela NATUREZA dela (GDD > Atributos > Recursos): golpes, armas
-- e movimento gastam stamina; Chi, sagrado, elemental e cura gastam mana. `kind` diz o que a habilidade faz.

-- Área de um golpe: "Front" = retângulo à frente do personagem; "Circle" = círculo em volta dele; "Cone" = leque à
-- frente (`range` = alcance, `angle` = abertura em graus).
export type StrikeShape = "Front" | "Circle" | "Cone"

-- "Strike": golpe único com dano numa área.
export type StrikeAbilityDef = {
	kind: "Strike",
	id: string,
	displayName: string,
	shortName: string, -- texto curto para botões e ícones
	resource: AbilityResource,
	cost: number,
	cooldown: number, -- s
	recovery: number, -- s em que o ataque básico fica bloqueado depois de usar a habilidade
	damageType: DamageType,
	baseDamage: number,
	shape: StrikeShape,
	range: number, -- Front: profundidade da área; Circle: raio; Cone: alcance (studs)
	width: number, -- Front: largura da área (Circle e Cone ignoram)
	knockback: number, -- Front: empurra para a frente; Circle e Cone: empurra para longe do personagem
	angle: number?, -- Cone: abertura (graus)
	stun: number?, -- s em que os atingidos ficam atordoados (parados, sem atacar); chefões não
	maxTargets: number?, -- no máximo este número de alvos (os mais perto); nil = todos
	aimed: boolean?, -- usa a mira do jogador (habilidade à distância); nil = assistência de mira do corpo a corpo
}

-- "Barrage": sequência de golpes à frente com o personagem PARADO (não anda, não ataca, não esquiva) até acabar.
-- Os primeiros golpes dão `baseDamage`; o último dá `finalDamage` e empurra.
export type BarrageAbilityDef = {
	kind: "Barrage",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number,
	cooldown: number,
	recovery: number, -- s extras de bloqueio do ataque básico depois do último golpe
	damageType: DamageType,
	hits: number,
	hitInterval: number, -- s entre golpes (duração total = hits × hitInterval)
	baseDamage: number,
	finalDamage: number,
	range: number,
	width: number,
	finalKnockback: number,
}

-- "SelfBuff": efeito no próprio jogador por `duration` segundos (cura na hora e bônus). Usar de novo com o efeito ativo
-- renova a duração (não acumula).
export type SelfBuffAbilityDef = {
	kind: "SelfBuff",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number,
	cooldown: number,
	recovery: number,
	healFraction: number, -- cura na hora: fração da vida máxima (0,12 = 12%)
	damageBonus: number, -- dano extra enquanto durar (0,12 = +12%), em todo golpe e habilidade
	duration: number, -- s do efeito
	damageReduction: number?, -- corta esta fração do dano recebido (0,4 = -40%)
	speedBonus: number?, -- velocidade de andar a mais (0,3 = +30%)
	attackSpeedBonus: number?, -- recuperação dos golpes do combo menor (0,3 = 30% mais curta)
	aura: string, -- aura no corpo, vista por todos (client/Controllers/ClassFxController > AURAS)
}

-- "Dash": avanço com a arma; acerta quem está no caminho. `charges` usos seguidos; a recarga começa depois do último
-- (ou quando a janela acaba sem usar todos).
export type DashAbilityDef = {
	kind: "Dash",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number, -- por uso
	cooldown: number, -- s depois do último uso
	recovery: number,
	damageType: DamageType,
	baseDamage: number,
	distance: number, -- studs (o cliente move o personagem; o servidor mede a faixa)
	duration: number, -- s do avanço
	width: number, -- largura da faixa que acerta
	charges: number,
	chainWindow: number, -- s depois do 1º uso para gastar os outros
	chainGap: number, -- s mínimos entre dois usos seguidos
}

-- "SkyStrike": golpe que cai do céu num ponto (o inimigo mais perto na mira, até `targetRange`; sem ninguém, `fallback`
-- studs à frente) depois de `delay` segundos e acerta todos no raio.
export type SkyStrikeAbilityDef = {
	kind: "SkyStrike",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number,
	cooldown: number,
	recovery: number,
	damageType: DamageType,
	baseDamage: number,
	targetRange: number,
	fallback: number,
	delay: number,
	radius: number,
	knockback: number,
	stun: number?,
	root: number, -- s em que o personagem fica parado conjurando
}

-- "Beam": feixe contínuo na mira por `ticks` × `tickInterval` segundos, com o personagem parado; cada pulso acerta todos
-- na linha.
export type BeamAbilityDef = {
	kind: "Beam",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number,
	cooldown: number,
	recovery: number,
	damageType: DamageType,
	tickDamage: number,
	ticks: number,
	tickInterval: number,
	length: number,
	width: number,
}

-- "Line": um tiro que atravessa e acerta todos numa linha na mira (o dano chega com o tiro: distância ÷ velocidade).
export type LineAbilityDef = {
	kind: "Line",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number,
	cooldown: number,
	recovery: number,
	damageType: DamageType,
	baseDamage: number,
	length: number,
	width: number,
	speed: number,
	knockback: number,
}

-- "Ward": escudo em si mesmo e nos aliados perto. Absorve `shieldFlat` + `shieldFraction` × vida máxima de cada um.
export type WardAbilityDef = {
	kind: "Ward",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number,
	cooldown: number,
	recovery: number,
	radius: number,
	shieldFlat: number,
	shieldFraction: number,
	duration: number,
}

-- "Rain": chuva numa área escolhida pelo jogador (até `maxRange` studs): `ticks` pulsos de dano a cada `tickInterval`,
-- o primeiro depois de `delay`. Pode ser usada andando ou no ar.
export type RainAbilityDef = {
	kind: "Rain",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number,
	cooldown: number,
	recovery: number,
	damageType: DamageType,
	tickDamage: number,
	ticks: number,
	tickInterval: number,
	delay: number,
	maxRange: number,
	radius: number,
}

-- "Volley": o personagem salta, fica parado no ar e atira `shots` vezes no inimigo mais perto (até `range`); cada tiro
-- acerta todos em `splashRadius` em volta do alvo.
export type VolleyAbilityDef = {
	kind: "Volley",
	id: string,
	displayName: string,
	shortName: string,
	resource: AbilityResource,
	cost: number,
	cooldown: number,
	recovery: number,
	damageType: DamageType,
	baseDamage: number,
	shots: number,
	firstShot: number, -- s do salto até o 1º tiro
	shotInterval: number,
	range: number,
	splashRadius: number,
	riseHeight: number, -- studs que o personagem sobe
	speed: number, -- velocidade das flechas (visual e atraso do dano)
}

export type AbilityDef =
	StrikeAbilityDef
	| BarrageAbilityDef
	| SelfBuffAbilityDef
	| DashAbilityDef
	| SkyStrikeAbilityDef
	| BeamAbilityDef
	| LineAbilityDef
	| WardAbilityDef
	| RainAbilityDef
	| VolleyAbilityDef

export type ClassDef = {
	id: string,
	displayName: string,
	scalingAttributes: { AttributeName }, -- 2 atributos com M = 1,5
	baseHealth: number,
	healthPerLevel: number, -- vida a mais por nível acima do 1 (o Lutador ganha vida pela Vitalidade ★: 0)
	baseDefense: number, -- Defesa da classe, somada à dos atributos (armadura do tank)
	damageTaken: number, -- multiplica o dano recebido (1 = normal; 1,15 = classe frágil)
	baseMana: number,
	baseStamina: number,
	manaRegen: number?, -- mana por segundo (nil = Balance/Combat > manaRegenPerSecond)
	walkSpeed: number,
	comboDamageType: DamageType, -- tipo de dano do ataque básico (o Poder da arma vale se for o mesmo)
	ranged: RangedDef?, -- ataque básico à distância (nil = corpo a corpo)
	combo: { ComboHitDef },
	abilities: { string }, -- ids em Balance/Abilities (as 3 habilidades, na ordem dos atalhos)
	ultimate: string, -- id em Balance/Abilities (gasta a barra de ultimate)
}

-- Ataque do mob. "Melee": golpe à frente (caixa hitRange × hitWidth). "Lob": pedra que cai onde o alvo estava ao
-- começar o aviso (círculo de raio `areaRadius`); precisa de linha de visão até o alvo.
-- Melee: golpe à frente; Lob: pedra num círculo onde o jogador estava; Charge: cabeçada (investida em linha reta)
export type MobAttack = "Melee" | "Lob" | "Charge"

export type MobDef = {
	id: string,
	displayName: string,
	health: number,
	damage: number,
	defense: number,
	walkSpeed: number,
	aggroRange: number, -- distância para começar a perseguir (studs)
	attackRange: number, -- distância (centro a centro) para iniciar o ataque (studs)
	attack: MobAttack?, -- nil = "Melee"
	areaRadius: number?, -- só "Lob": raio do círculo onde a pedra cai (studs)
	hitRange: number, -- profundidade da área do golpe à frente do mob (studs)
	hitWidth: number, -- largura da área do golpe (studs)
	telegraphTime: number, -- aviso visual antes do golpe (s)
	attackCooldown: number, -- s
	xp: number,
	goldMin: number,
	goldMax: number,
	size: Vector3,
	color: Color3,
	-- Charge: a investida percorre `hitRange` studs (a faixa do aviso, `hitWidth` de largura) em `chargeTime` s;
	-- depois fica tonto `dizzyTime` s (janela para bater)
	chargeTime: number?,
	dizzyTime: number?,
	backDamage: number?, -- dano recebido pelas costas × isto (ponto fraco: o cristal nas costas)
	model: string?, -- modelo pronto em ServerStorage.PersonagensModelos (nil = greybox)
	modelHeight: number?, -- altura do modelo vestido (studs)
	pack: { number }?, -- nasce em bandos de {mín, máx} juntos (nas grutas da caverna)
	glow: Color3?, -- luz pequena no corpo (guia: luz de recorte para a silhueta não sumir no escuro)
	-- Salto (segundo golpe, de média distância): com o alvo entre {mín, máx} studs, marca um círculo onde ele está,
	-- pula em arco e cai em cima (`damage`); recarga própria
	leapRange: { number }?,
	leapRadius: number?,
	leapTelegraph: number?,
	leapAirTime: number?,
	leapHeight: number?,
	leapCooldown: number?,
}

-- Um ataque de boss. Cada boss tem a própria lista (tema e moveset únicos); a IA só executa o que está descrito.
-- "Front": área retangular à frente do boss. "Circle": área circular ao redor dele. "AtPlayers": um círculo embaixo de
-- CADA jogador vivo na arena (raio `range`), em `waves` ondas seguidas; cada onda mira de novo. "Cone": leque à frente.
-- "Rays": linhas saindo dele em raios (pula-se por cima ou fica-se entre elas). "Throw": no jogador mais longe.
export type BossAttackShape = "Front" | "Circle" | "AtPlayers" | "Cone" | "Rays" | "Throw"

export type BossAttackDef = {
	id: string,
	shape: BossAttackShape,
	telegraphTime: number, -- aviso no chão antes do golpe (s)
	damage: number,
	range: number, -- Front: profundidade da área; Circle e AtPlayers: raio (studs)
	width: number, -- Front: largura da área (os outros ignoram)
	waves: number?, -- AtPlayers: quantas ondas seguidas (padrão 1); a pausa `recovery` vem depois da última
	triggerRange: number, -- o boss escolhe este ataque se o alvo estiver até esta distância
	minRange: number?, -- ... e a pelo menos esta (golpe de longe: de perto ficam os outros); padrão 0
	recovery: number, -- s parado depois do golpe (janela para o jogador revidar)
	effect: string?, -- efeito visual no golpe (Telegraph), ex.: "MagmaFissure" (rachadura de lava pela faixa)
	angle: number?, -- Cone: abertura (graus); `range` = alcance a partir do centro dele
	rays: number?, -- Rays: quantas linhas (`range` = comprimento, `width` = largura de cada uma)
	-- Por fase do chefão (índice = fase; falta = 1 / 0): quantas vezes o golpe sai seguido (soco duplo) e quantos
	-- segundos as linhas de Rays ficam queimando depois do golpe
	phaseRepeats: { number }?,
	repeatTelegraph: number?, -- aviso das repetições (s)
	phaseLinger: { number }?,
	lingerDamage: number?, -- dano por segundo de quem fica nas linhas acesas (fixo, como a lava)
	-- Throw: a poça de magma que fica onde a pedra cai
	poolRadius: number?,
	poolDuration: number?,
	poolDamage: number?, -- dano por segundo (fixo)
	cooldown: number?, -- s mínimos entre dois usos deste golpe (golpe de longe: sem isto, ele só arremessava)
}

-- Ultimate do chefão (sai ao passar de cada limite de vida de `phases`): o chão vira magma; só quem está nas
-- plataformas da arena escapa. Depois dela, a janela de dano (`exposed`).
export type BossUltimateDef = {
	id: string,
	telegraphTime: number, -- rugido e o chão avermelhando antes
	duration: number, -- s com o chão em magma
	damagePerSecond: number, -- fixo (sem Defesa), em quem não está numa plataforma
}

export type BossExposedDef = {
	duration: number, -- s ajoelhado, com o núcleo exposto
	damageTaken: number, -- multiplicador do dano que ele recebe nesse tempo
}

export type BossDef = {
	id: string,
	displayName: string,
	body: MobDef, -- corpo (tamanho, cor, vida base, velocidade); os campos de ataque de mob são ignorados
	healthPerExtraPlayer: number, -- +X da vida base por jogador além do primeiro (coop)
	attacks: { BossAttackDef },
	attackCooldown: number, -- s entre o fim da recuperação de um ataque e o próximo
	modelHeight: number?, -- altura do modelo vestido (studs); o modelo de ServerStorage.ChefoesModelos é escalado
	sleeps: boolean?, -- começa dormindo e acorda quando alguém passa do centro da arena
	phases: { number }?, -- limites de vida (fração) que trocam de fase, ex.: {0.66, 0.33} = 3 fases
	ultimate: BossUltimateDef?, -- sai em cada troca de fase
	exposed: BossExposedDef?, -- janela de dano depois da ultimate
	comboFromPhase: number?, -- a partir desta fase emenda dois golpes seguidos
	xp: number, -- para CADA jogador da run, ao derrotar
	gold: number,
}

-- Item consumível da loja (poções). Guardado na conta; usado por atalho na run.
export type ConsumableEffect = "Heal" | "Stamina" | "Mana"

export type ConsumableDef = {
	id: string,
	displayName: string,
	description: string,
	price: number, -- Gold
	maxOwned: number, -- quantos a conta pode guardar
	effect: ConsumableEffect,
	amount: number, -- Heal: fração da vida máxima; Stamina/Mana: fração do máximo do recurso
	cooldown: number, -- s entre usos deste item (o atalho fica no cliente: client/Hotkeys)
}

-- Equipamento (GDD > Equipamentos). O catálogo fica em Balance/Gear; o save guarda só referências (OwnedGear).
export type EquipSlot = "Weapon" | "Helmet" | "Armor" | "Pants" | "Boots" | "Bracelet" | "Necklace"
export type Rarity = "Common" | "Rare"
-- Linha da peça (o "scaling" dela: quais atributos dá). Armas não têm linha.
export type GearLine = "Combatant" | "Guardian" | "Agile" | "Arcane"

-- Peça do catálogo, com os valores da raridade COMUM (a Rara multiplica por Gear.rarityMultiplier).
export type GearDef = {
	id: string, -- vai para o save: NUNCA renomear nem apagar um id já usado
	displayName: string,
	slot: EquipSlot,
	line: GearLine?, -- nil nas armas
	classId: string?, -- só armas: a classe que pode usar
	damageType: DamageType?, -- só armas: o tipo de dano que o Poder multiplica
	power: number, -- Poder da arma Comum (0,05 = +5% de dano); 0 nas outras peças
	attributes: Attributes, -- pontos da peça Comum
	minLevel: number, -- nível mínimo do personagem para equipar
	tower: number, -- torre em que a peça cai: define a base do custo do fortalecimento (Balance/Forge)
	model: string?, -- forma em 3D (ServerStorage.EquipamentosModelos, sem a marca: "Luvas"); nil = não aparece no corpo
}

-- Gemas (GDD > Equipamentos > Gemas; números em Balance/Gems). O atributo é um dos 7, menos a Sorte.
export type GemAttribute = "Strength" | "Vitality" | "Intelligence" | "Wisdom" | "Dexterity" | "Defense"

export type Gem = {
	attribute: GemAttribute,
	level: number, -- 1 a 5 = 1 a 5 pontos no atributo
}

-- Pilha no baú da conta (gemas e Removedores empilham por tipo; cada pilha ocupa 1 espaço do baú).
export type GemStack = { attribute: GemAttribute, level: number, count: number }
export type RemoverStack = { level: number, count: number }

-- Peça que a conta possui (o que vai para o save). Pontos, Poder, nome e preço vêm do catálogo.
export type OwnedGear = {
	id: number, -- único na conta e nunca reutilizado
	defId: string,
	rarity: Rarity,
	enhance: number, -- fortalecimento: 0 (sem) a 10 (save v5)
	gem: Gem?, -- gema encaixada (save v6); nil = sem gema
}

-- Visão do cliente (atributo GearData; formato em Shared/GearSnapshot).
export type GearEntry = {
	id: number,
	defId: string,
	rarity: Rarity,
	enhance: number, -- fortalecimento (0 a 10)
	gem: Gem?,
	inUse: boolean, -- equipada por algum personagem da conta: não conta no baú e não pode ser vendida
}

export type GearSnapshot = {
	gear: { GearEntry },
	equipped: { [EquipSlot]: number }, -- slots do personagem ativo (slot -> id da peça)
	gems: { GemStack }, -- gemas soltas no baú (na ordem de Balance/Gems: atributo, depois nível)
	removers: { RemoverStack }, -- Removedores no baú (por nível)
}

-- Uma sala na grade do labirinto (gerada pelo MazeGenerator).
-- "Puzzle" = sala final dos andares normais; "Boss" = sala final do último andar da torre (vira a arena).
export type RoomKind = "Entrance" | "Combat" | "Puzzle" | "DeadEnd" | "Boss"

export type Room = {
	x: number,
	y: number,
	kind: RoomKind,
	doors: { North: boolean, South: boolean, East: boolean, West: boolean },
}

export type FloorLayout = {
	seed: number,
	floorNumber: number,
	width: number,
	height: number,
	rooms: { Room },
}

-- ModuleScript precisa devolver um valor não-nil; os tipos são usados como Types.Attributes etc.
return {}
