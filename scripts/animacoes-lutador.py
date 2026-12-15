"""Animações de golpe do Lutador, versão 2 "anime" (punho SEMPRE fechado; GDD > Classes > Lutador e "Armas
escolhidas"). Cada golpe é um KeyframeSequence montado por código e salvo em .rbxmx, que sobe pelo Open Cloud como asset
de Animação (assetType "Animation"; nova versão do mesmo asset: PATCH /assets/v1/assets/{id}). Os ids ficam em
src/client/Controllers/AttackAnimationController.luau.

    python scripts/animacoes-lutador.py [pasta] [nomes...]     (pasta padrão: lobby1-claude-code/modelos/animacoes)
    python scripts/animacoes-lutador.py --conferir             (onde cada punho cai no quadro de impacto)

Como ler as poses (medido nas poses de teste do avatar em 12/12): cada pose é o Transform da junta (o CFrame da Pose),
em graus, no espaço da peça de cima, aplicado como CFrame.Angles(x, y, z) (= Rx · Ry · Rz). Eixos do R15: X = direita,
Y = cima, Z = trás (frente = -Z).
- ombro (UpperArm) +X = braço para a frente/cima; com o braço esticado à frente, Z vira o braço para os lados (direito
  -Z e esquerdo +Z = para dentro);
- cotovelo (LowerArm) +X = dobra o antebraço para a frente;
- cintura (UpperTorso) +Y = gira para a ESQUERDA (o ombro direito vem para a frente), -X = inclina para a frente;
- cabeça -X = abaixa; ela gira ao contrário do tronco para continuar olhando o alvo (calculado em `finish`);
- raiz (LowerTorso) gira e desloca o corpo todo (posição em studs, escalada pelo AuthoredHipHeight = 2: avatar maior
  anda mais); quadril +X = coxa para a frente, +Z = perna direita para fora; joelho -X = dobra; tornozelo +X = ponta
  do pé para cima.

Regras do estilo (pedido do designer em 12/12: "bem chamativo", efeitos com ondas de soco saindo):
- antecipação marcada (o corpo enrola para o lado contrário), golpe em 1-2 quadros que PASSA do ponto, quadro de
  impacto parado e volta lenta; o corpo todo vai junto (raiz e pernas: passo, agachada, ponta dos pés).
- "Guarda" (Action, em laço) fica por baixo enquanto o combo está aberto e é só do tronco para cima (andar com a guarda
  não desliza os pés); os golpes (Action2) começam e terminam na guarda com as pernas em repouso.
- marcadores (KeyframeMarker) dizem ao client/Controllers/FighterFxController onde pôr os efeitos, em TODOS os
  clientes: "Impacto" com o valor "<lado>:<força>" (lado E/D; força leve, pesado, final, rajada) ou "giro"/"foco", e
  "Carga" ("D" ou "foco") quando o golpe começa a juntar força.
- os braços dos socos retos miram a linha do meio da frente: `aim` acha o giro do ombro (Z) por cinemática direta num
  R15 em bloco aproximado (`--conferir` mostra onde o punho cai).
- impacto cedo (o servidor dá o dano quando o pedido chega): ~0,09 s nos socos leves, ~0,14 s nos pesados; a Rajada
  bate a cada 0,2 s (Balance/Abilities) e aqui soca a cada 0,1 s, com o golpe grande no fim.
- poses que só seguram a hierarquia (HumanoidRootPart) vão com Weight 0: não mexem na junta.

Versão 3 (13/12, designer: "as animações do Lutador estão bem ruins comparadas às dos outros personagens"):
- a guarda desceu: na v2 os punhos ficavam em y ≈ 1,8, do lado do rosto, e as manoplas grandes cobriam a cara; agora
  ficam na altura do peito (`GUARD`, `TUCK_R`/`TUCK_L` = o braço que volta para perto do corpo);
- "PorteLutador" (Idle, em laço; as outras classes já tinham porte): punhos fechados na frente do quadril, respirando,
  por cima do andar padrão (sem ele os braços ficavam soltos);
- os efeitos foram para o client/Controllers/FighterFxController (estilo das classes novas: anéis entalhados, cortes,
  raios, esfera, fumaça, impact frame); o AttackFxController ficou só com o kit que os dois controllers usam.

Versão 4 (14/12, designer: "melhore as animações do lutador"): ver o começo da seção "animações". Cada punho vai a um
ponto por cinemática inversa (`reach`); a v3 deixava os braços paralelos esticados à frente (guarda e porte).

    python scripts/animacoes-lutador.py --json SAIDA.json [nomes...]   (prévia: o Studio monta a animação desse JSON
                                                                         com KeyframeSequenceProvider, sem subir asset)
"""

import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DEFAULT = os.path.join(ROOT, "lobby1-claude-code", "modelos", "animacoes")

# Árvore das juntas do R15 (pose -> pose de cima).
PARENT = {
    "LowerTorso": "HumanoidRootPart",
    "UpperTorso": "LowerTorso",
    "Head": "UpperTorso",
    "RightUpperArm": "UpperTorso",
    "RightLowerArm": "RightUpperArm",
    "RightHand": "RightLowerArm",
    "LeftUpperArm": "UpperTorso",
    "LeftLowerArm": "LeftUpperArm",
    "LeftHand": "LeftLowerArm",
    "RightUpperLeg": "LowerTorso",
    "RightLowerLeg": "RightUpperLeg",
    "RightFoot": "RightLowerLeg",
    "LeftUpperLeg": "LowerTorso",
    "LeftLowerLeg": "LeftUpperLeg",
    "LeftFoot": "LeftLowerLeg",
}
ORDER = list(PARENT)  # ordem estável das peças no arquivo

# Prioridades (Enum.AnimationPriority) e curvas (Enum.PoseEasingStyle / PoseEasingDirection).
ACTION, ACTION2 = 2, 3
LINEAR, CUBIC = 0, 5
# Atenção: no Roblox o "In" e o "Out" das poses são o CONTRÁRIO do TweenService. A curva de um quadro vale do quadro
# até o seguinte.
ACELERA, FREIA, SUAVE = 1, 0, 2  # Out = começa devagar e acaba rápido; In = começa rápido e freia; InOut

# ---------------------------------------------------------------------------------------------------------- poses
LEGS = ["RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"]

def body(root=(0, 0, 0), left=(0, 0, 0), right=(0, 0, 0), spread=0.0):
    """Raiz e pernas. root = LowerTorso (x, y, z em graus e, se vier, deslocamento em studs); left/right = (quadril,
    joelho, tornozelo) em X; spread abre as duas pernas para os lados (graus)."""
    root = tuple(root) + (0, 0, 0)[: max(0, 6 - len(root))]
    return {
        "LowerTorso": root,
        "LeftUpperLeg": (left[0], 0, -spread),
        "LeftLowerLeg": (left[1], 0, 0),
        "LeftFoot": (left[2], 0, 0),
        "RightUpperLeg": (right[0], 0, spread),
        "RightLowerLeg": (right[1], 0, 0),
        "RightFoot": (right[2], 0, 0),
    }


STAND = body()


def pose(*parts, **changes):
    """Junta poses (a última ganha) e troca peças soltas: pose(GUARD, STAND, UpperTorso=(...))."""
    result = {}
    for part in parts:
        result.update(part)
    result.update(changes)
    return result


def finish(p, pitch=0.0, follow=0.9):
    """Cabeça olhando o alvo: gira ao contrário do tronco (raiz + cintura) e inclina `pitch` graus (+ = para cima)."""
    turn = p.get("LowerTorso", (0, 0, 0))[1] + p.get("UpperTorso", (0, 0, 0))[1]
    lean = p.get("LowerTorso", (0, 0, 0))[0] + p.get("UpperTorso", (0, 0, 0))[0]
    return pose(p, Head=(pitch - lean * 0.6, -turn * follow, 0))


def key(t, p, ease=LINEAR, direction=SUAVE, marks=()):
    """Um quadro. marks = [(nome, valor), ...] vira KeyframeMarker (o AttackFxController escuta pelo nome)."""
    return {"t": t, "pose": p, "ease": ease, "dir": direction, "marks": list(marks)}


# --------------------------------------------------------------------------------- cinemática direta (aproximada)
# Juntas de um R15 em bloco (studs, no espaço da peça de cima, a partir da junta de cima): serve para mirar os socos e
# para o `--conferir`. Não precisa ser exato: o avatar de cada um muda um pouco.
JOINT_OFFSET = {
    "LowerTorso": (0, -0.2, 0),
    "UpperTorso": (0, 0.2, 0),
    "RightUpperArm": (1.0, 1.17, 0),
    "LeftUpperArm": (-1.0, 1.17, 0),
    "RightLowerArm": (0.5, -0.73, 0),
    "LeftLowerArm": (-0.5, -0.73, 0),
    "RightHand": (0, -0.75, 0),
    "LeftHand": (0, -0.75, 0),
}
FIST = (0, -0.3, 0)  # centro do punho fechado (luva) a partir do pulso


def matrix(x, y, z):
    """CFrame.Angles(x, y, z) em graus = Rx · Ry · Rz (linhas da matriz)."""
    ax, ay, az = (math.radians(v) for v in (x, y, z))
    cx, sx, cy, sy, cz, sz = math.cos(ax), math.sin(ax), math.cos(ay), math.sin(ay), math.cos(az), math.sin(az)
    rx = [[1, 0, 0], [0, cx, -sx], [0, sx, cx]]
    ry = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
    rz = [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]

    def mul(a, b):
        return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]

    return mul(mul(rx, ry), rz)


def mat_vec(m, v):
    return [sum(m[i][k] * v[k] for k in range(3)) for i in range(3)]


def mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def fist_position(p, side):
    """Posição do punho (lado "R"/"L") no espaço do HumanoidRootPart para a pose p."""
    chain = ["LowerTorso", "UpperTorso", f"{'Right' if side == 'R' else 'Left'}UpperArm",
             f"{'Right' if side == 'R' else 'Left'}LowerArm", f"{'Right' if side == 'R' else 'Left'}Hand"]
    rot = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    pos = [0.0, 0.0, 0.0]
    for part in chain:
        offset = mat_vec(rot, JOINT_OFFSET[part])
        pos = [pos[i] + offset[i] for i in range(3)]
        spec = p.get(part, (0, 0, 0))
        if len(spec) > 3:  # deslocamento da junta (raiz)
            shift = mat_vec(rot, spec[3:6])
            pos = [pos[i] + shift[i] for i in range(3)]
        rot = mat_mul(rot, matrix(*spec[:3]))
    tip = mat_vec(rot, FIST)
    return [pos[i] + tip[i] for i in range(3)]


def shoulder_position(p, side):
    """Junta do ombro `side` no espaço do HumanoidRootPart."""
    names = ["LowerTorso", "UpperTorso", f"{'Right' if side == 'R' else 'Left'}UpperArm"]
    rot = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    pos = [0.0, 0.0, 0.0]
    for part in names:
        offset = mat_vec(rot, JOINT_OFFSET[part])
        pos = [pos[i] + offset[i] for i in range(3)]
        if part.endswith("UpperArm"):
            return pos
        spec = p.get(part, (0, 0, 0))
        if len(spec) > 3:
            shift = mat_vec(rot, spec[3:6])
            pos = [pos[i] + shift[i] for i in range(3)]
        rot = mat_mul(rot, matrix(*spec[:3]))
    return pos


def reach(p, side, target, weight=0.002, keep_elbow=None):
    """v4: põe o CENTRO DO PUNHO do braço `side` em `target` (espaço do HumanoidRootPart: x direita, y cima, z trás)
    mexendo o ombro (x, y, z) e o cotovelo, perto da pose de partida (`weight` puxa para ela: a pose de partida decide
    se o cotovelo fica para baixo ou para fora). Mesma busca do `reach` das outras classes, mas mirando o punho."""
    upper = f"{'Right' if side == 'R' else 'Left'}UpperArm"
    lower = f"{'Right' if side == 'R' else 'Left'}LowerArm"
    ux, uy, uz = p.get(upper, (0, 0, 0))[:3]
    ex = p.get(lower, (0, 0, 0))[0] if keep_elbow is None else keep_elbow
    start = [ux, uy, uz, ex]
    vals = list(start)

    def cost(v):
        q = pose(p, **{upper: (v[0], v[1], v[2]), lower: (v[3], 0, 0)})
        f = fist_position(q, side)
        err = sum((f[i] - target[i]) ** 2 for i in range(3))
        reg = sum((v[i] - start[i]) ** 2 for i in range(4)) * weight / 100
        bend = max(0.0, -v[3]) ** 2 * 0.01 + max(0.0, v[3] - 150) ** 2 * 0.01  # cotovelo só dobra para a frente
        return err + reg + bend

    step = 24.0
    best = cost(vals)
    free = [0, 1, 2] + ([] if keep_elbow is not None else [3])
    while step > 0.1:
        improved = False
        for i in free:
            for s in (step, -step):
                trial = list(vals)
                trial[i] += s
                c = cost(trial)
                if c < best - 1e-9:
                    vals, best, improved = trial, c, True
        if not improved:
            step /= 2
    return pose(p, **{upper: tuple(round(v, 2) for v in vals[:3]), lower: (round(vals[3], 2), 0, 0)})


# ------------------------------------------------------------------------------------------------------ animações
# v4 (14/12, designer: "melhore as animações do lutador"). Na v3 os punhos ficavam em x = ±1,2, cada um na frente do
# seu ombro, com o antebraço apontando para a frente: com a manopla e o braçal grandes, pareciam dois braços esticados
# ("zumbi"), na guarda e no porte. Agora cada punho vai a um PONTO (`reach`, cinemática inversa):
# - guarda compacta de artes marciais: corpo de lado (ombro esquerdo à frente), cotovelos baixos, antebraços quase em
#   pé e os punhos no meio, logo abaixo do queixo (o rosto continua à mostra);
# - porte: só o cotovelo dobrado e o punho firme; o ombro continua com o balanço do andar padrão;
# - cada soco acerta a linha do meio, com a mão de trás guardando o queixo; a Palma é o soco do kung fu (o punho sai do
#   quadril e a outra mão volta para o quadril); o finalizador é um uppercut com pulo.

# Ponto de partida da busca: cotovelos para baixo e dobrados (a busca acha a solução perto dele).
ARMS_START = {
    "RightUpperArm": (15, 0, -10),
    "RightLowerArm": (125, 0, 0),
    "RightHand": (0, 0, 0),
    "LeftUpperArm": (25, 0, 10),
    "LeftLowerArm": (115, 0, 0),
    "LeftHand": (0, 0, 0),
}
# Braço esticado à frente (ponto de partida dos socos).
PUNCH_START = {"RightUpperArm": (90, 0, 0), "RightLowerArm": (5, 0, 0), "LeftUpperArm": (90, 0, 0),
               "LeftLowerArm": (5, 0, 0)}
# Braço para cima (uppercut).
UP_START = {"RightUpperArm": (160, 0, -10), "RightLowerArm": (15, 0, 0), "LeftUpperArm": (160, 0, 10),
            "LeftLowerArm": (15, 0, 0)}

# Pontos (espaço do HumanoidRootPart: x direita, y cima, z trás; frente = -z). Medido no avatar de referência (14/12):
# centro da cabeça em y ≈ 1,6, queixo em ≈ 0,95, e cada manopla tem ~1,45 stud (maior que a cabeça). Punho no meio e
# na altura do queixo tampa o rosto inteiro de frente: a guarda deixa os punhos na frente do peito, um pouco abertos.
LEAD = (-0.42, 0.8, -1.3)  # punho esquerdo (da frente) na guarda
REAR = (0.6, 0.72, -0.62)  # punho direito (de trás), mais perto do corpo
CHIN_R = (0.52, 0.85, -0.55)  # mão de trás guardando o corpo enquanto a outra bate
CHIN_L = (-0.52, 0.85, -0.55)
HIP_R = (0.95, 0.5, 0.3)  # punho recolhido no quadril (kung fu)
HIP_L = (-0.95, 0.5, 0.3)


def place_fist(p, side, target, start=None, elbow=None):
    """Punho `side` em `target`, partindo dos cotovelos baixos (ou de `start`). elbow = cotovelo fixo (o soco vai
    esticado: o ombro só mira o ponto)."""
    s = start or ARMS_START
    names = [f"{'Right' if side == 'R' else 'Left'}{part}" for part in ("UpperArm", "LowerArm")]
    base = pose(p, **{name: s[name] for name in names})
    return reach(base, side, target, keep_elbow=elbow)


def guard_arms(p, lead=LEAD, rear=REAR):
    return place_fist(place_fist(p, "L", lead), "R", rear)


def strike(p, side, target, guard=None, elbow=4):
    """Soco do braço `side` mirando `target` com o braço esticado (`elbow` graus); a outra mão guarda o queixo (ou vai
    para `guard`)."""
    other = "L" if side == "R" else "R"
    p = place_fist(p, other, guard or (CHIN_L if other == "L" else CHIN_R))
    # com o braço esticado, um alvo perto faria a busca torcer o braço para chegar mais perto: mira um ponto longe
    # na mesma reta (o punho fica na direção do alvo, no alcance do braço)
    s = shoulder_position(p, side)
    far = tuple(s[i] + (target[i] - s[i]) * 3 for i in range(3))
    return place_fist(p, side, far, PUNCH_START, elbow=elbow)


def upper(**changes):
    """Pose do tronco para cima (braços na partida da busca)."""
    return pose(ARMS_START, {"UpperTorso": (0, 0, 0), "Head": (0, 0, 0)}, changes)


GUARD = finish(guard_arms(upper(UpperTorso=(-5, -16, 0))))
REST = pose(GUARD, STAND)


def guarda():
    """Guarda (Action, em laço, do tronco para cima): o corpo sobe e desce um pouco com a respiração."""
    up = finish(guard_arms(upper(UpperTorso=(-3, -15, 0)), lead=(LEAD[0], LEAD[1] + 0.05, LEAD[2]),
                           rear=(REAR[0], REAR[1] + 0.04, REAR[2])))
    return {"loop": True, "priority": ACTION, "keys": [key(0, GUARD, CUBIC), key(0.45, up, CUBIC), key(0.9, GUARD)]}


PORTE_IDLE = 0  # Enum.AnimationPriority.Idle: acima do andar padrão (Core), abaixo do Movement


def porte():
    """Porte (Idle, em laço; v4): só o cotovelo dobrado e o punho firme. O ombro fica com o andar padrão (o braço
    continua balançando ao andar); na v3 os dois braços ficavam esticados à frente do quadril."""
    def arms(bend):
        return {"RightLowerArm": (24 + bend, 0, 0), "LeftLowerArm": (24 + bend, 0, 0), "RightHand": (0, 0, 0),
                "LeftHand": (0, 0, 0)}
    return {"loop": True, "priority": PORTE_IDLE,
            "keys": [key(0, arms(0), CUBIC), key(1.2, arms(5), CUBIC), key(2.4, arms(0))]}


def combo1():
    """Jab de esquerda: o punho da frente recua um tico, dispara reto com um passo curto e volta rápido."""
    load = finish(guard_arms(pose(upper(UpperTorso=(-3, -10, 0)), body((0, -6, 0, 0, -0.08, 0.1), (8, -16, 8),
                                                                        (-6, -10, 12))), lead=(-0.32, 0.76, -1.0)))
    step = body((0, -14, 0, 0, -0.2, -0.5), (30, -44, 14), (-22, -14, 30))
    hit = finish(strike(pose(upper(UpperTorso=(-11, -32, 0)), step), "L", (-0.02, 1.32, -2.55)))
    hold = finish(strike(pose(upper(UpperTorso=(-9, -29, 0)), step), "L", (-0.02, 1.3, -2.47)))
    back = finish(guard_arms(pose(upper(UpperTorso=(-7, -22, 0)), body((0, -8, 0, 0, -0.1, -0.25), (14, -22, 8),
                                                                       (-10, -8, 14))), lead=(-0.36, 0.86, -1.5)))
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, REST, CUBIC), key(0.04, load), key(0.085, hit, CUBIC, FREIA, [("Impacto", "E:leve")]),
        key(0.13, hold), key(0.22, back, CUBIC), key(0.36, REST)]}


def combo2():
    """Direto de direita: o corpo enrola para a direita, o quadril gira inteiro, o calcanhar de trás sobe e o punho
    cruza até a linha do meio."""
    load = finish(guard_arms(pose(upper(UpperTorso=(-2, -26, 0)), body((0, -10, 0, 0, -0.1, 0.12), (10, -18, 8),
                                                                       (-4, -12, 12))), rear=(0.64, 0.72, -0.35)))
    step = body((0, 22, 0, 0, -0.24, -0.6), (32, -48, 16), (-24, -18, 34))
    hit = finish(strike(pose(upper(UpperTorso=(-13, 40, 0)), step), "R", (0.02, 1.32, -2.7)))
    hold = finish(strike(pose(upper(UpperTorso=(-11, 37, 0)), step), "R", (0.02, 1.3, -2.62)))
    back = finish(guard_arms(pose(upper(UpperTorso=(-8, 12, 0)), body((0, 10, 0, 0, -0.12, -0.3), (16, -24, 8),
                                                                      (-12, -10, 16))), rear=(0.44, 0.86, -1.15)))
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, REST, CUBIC), key(0.05, load), key(0.09, hit, CUBIC, FREIA, [("Impacto", "D:leve")]),
        key(0.135, hold), key(0.23, back, CUBIC), key(0.38, REST)]}


def combo3():
    """Finalizador: agacha fundo com o punho esquerdo lá embaixo e sobe num uppercut com pulo (os pés saem do chão);
    cai agachado com o braço ainda alto."""
    crouch = body((0, 14, 0, 0, -0.55, 0.05), (40, -78, 36), (35, -74, 38), spread=6)
    load = finish(place_fist(place_fist(pose(upper(UpperTorso=(-18, 20, -6)), crouch), "R", CHIN_R), "L",
                             (-0.85, 0.35, -0.8)), pitch=6)
    air = body((0, -16, 0, 0, 0.55, -0.4), (14, -24, -30), (-6, -30, -26))
    hit = finish(place_fist(place_fist(pose(upper(UpperTorso=(12, -30, 4)), air), "R", (0.58, 0.9, -0.5)), "L",
                            (-0.15, 3.25, -1.35), UP_START), pitch=24)
    apex = pose(air, LowerTorso=(0, -16, 0, 0, 0.6, -0.42))
    hold = finish(place_fist(place_fist(pose(upper(UpperTorso=(10, -28, 4)), apex), "R", (0.58, 0.92, -0.5)), "L",
                             (-0.15, 3.3, -1.3), UP_START), pitch=22)
    land = finish(guard_arms(pose(upper(UpperTorso=(-8, -18, 0)), body((0, -10, 0, 0, -0.32, -0.35), (34, -60, 26),
                                                                       (20, -50, 26), spread=4)),
                             lead=(-0.3, 1.9, -1.4)), pitch=4)
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, REST, CUBIC, SUAVE), key(0.08, load), key(0.135, hit, CUBIC, FREIA, [("Impacto", "E:final")]),
        key(0.2, hold, CUBIC), key(0.34, land, CUBIC), key(0.6, REST)]}


def palma_poses():
    """As 4 poses da Palma de Ferro (carga, golpe, impacto parado, volta): servem também ao fim da Rajada. Soco do
    kung fu: o punho direito recolhe no quadril com a esquerda apontando o alvo; no golpe, a direita sai do quadril num
    passo enorme e a esquerda volta para o quadril."""
    coil = body((0, -28, 0, 0, -0.25, 0.28), (18, -6, -10), (24, -48, 24))
    load = finish(strike(pose(upper(UpperTorso=(4, -38, 0)), coil), "L", (-0.35, 1.35, -1.9), guard=HIP_R),
                  follow=0.8)
    lunge = body((0, 26, 0, 0, -0.5, -1.0), (50, -80, 28), (-36, -10, 38))
    hit = finish(strike(pose(upper(UpperTorso=(-18, 44, 0)), lunge), "R", (0.05, 1.3, -3.1), guard=HIP_L))
    hold = finish(strike(pose(upper(UpperTorso=(-17, 42, 0)), lunge), "R", (0.05, 1.28, -3.02), guard=HIP_L))
    settle = finish(strike(pose(upper(UpperTorso=(-13, 36, 0)), body((0, 22, 0, 0, -0.44, -0.9), (44, -70, 26),
                                                                      (-30, -10, 34))), "R", (0.1, 1.25, -2.7),
                           guard=HIP_L))
    return load, hit, hold, settle


def palma():
    """Palma de Ferro: puxa a direita para o quadril, avança num passo enorme e congela no impacto.
    A "Carga" vai num quadro em 0,02 s: marcador no tempo 0 pode não disparar."""
    load, hit, hold, settle = palma_poses()
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, REST), key(0.02, REST, CUBIC, FREIA, [("Carga", "D")]), key(0.09, load, CUBIC, ACELERA),
        key(0.145, hit, CUBIC, FREIA, [("Impacto", "D:pesado")]), key(0.21, hold), key(0.36, settle, CUBIC),
        key(0.62, REST)]}


def chute():
    """Chute Giratório: agacha girando para a direita, salta numa volta inteira para a esquerda com a perna direita
    esticada e cai agachado, já em guarda."""
    arms_out = {"RightUpperArm": (25, 0, 70), "RightLowerArm": (30, 0, 0), "LeftUpperArm": (25, 0, -70),
                "LeftLowerArm": (30, 0, 0)}
    leg_out = {"RightUpperLeg": (5, 0, 88), "RightLowerLeg": (-4, 0, 0), "RightFoot": (0, 0, 0),
               "LeftUpperLeg": (45, 0, -6), "LeftLowerLeg": (-85, 0, 0), "LeftFoot": (20, 0, 0)}

    def spin(angle, lift, tilt):
        return pose(GUARD, STAND, arms_out, leg_out, LowerTorso=(0, angle, tilt, 0, lift, 0), UpperTorso=(0, 0, 6))

    crouch = guard_arms(pose(upper(UpperTorso=(-10, -10, 0)), body((0, -28, 0, 0, -0.42, 0), (38, -66, 28),
                                                                    (38, -66, 28))), lead=(-0.42, 0.72, -1.1))
    chamber = pose(GUARD, STAND, arms_out, LowerTorso=(0, 55, 8, 0, 0.25, 0), UpperTorso=(0, 0, 4),
                   RightUpperLeg=(60, 0, 20), RightLowerLeg=(-95, 0, 0), LeftUpperLeg=(10, 0, 0),
                   LeftLowerLeg=(-15, 0, 0), LeftFoot=(10, 0, 0))
    land = guard_arms(pose(upper(UpperTorso=(-8, -10, 0)), body((0, 385, 6, 0, -0.38, 0), (36, -64, 28),
                                                                (34, -60, 26))))
    # a volta em passos de até 90°: a interpolação entre duas poses pega o caminho mais curto
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, REST, CUBIC),
        key(0.07, finish(crouch)),
        key(0.12, finish(chamber, follow=0)),
        key(0.18, finish(spin(145, 0.45, 16), follow=0)),
        key(0.22, finish(spin(200, 0.48, 16), follow=0), marks=[("Impacto", "giro")]),
        key(0.27, finish(spin(270, 0.45, 16), follow=0)),
        key(0.33, finish(spin(345, 0.3, 12), follow=0)),
        key(0.39, finish(land), CUBIC),
        key(0.56, REST)]}


def rajada():
    """Rajada de Cem Punhos: base larga e baixa (cavalo; o servidor trava o andar), socos alternados a cada 0,1 s em
    alturas variadas, o outro punho recolhido no peito, e o soco grande da Palma no fim."""
    stance = body((0, 0, 0, 0, -0.38, -0.15), (30, -58, 26), (-8, -38, 34), spread=14)
    chamber = {"L": (-0.55, 0.78, -0.45), "R": (0.55, 0.78, -0.45)}
    targets = [(-0.05, 1.35, -2.45), (0.05, 1.1, -2.5), (-0.1, 1.55, -2.35), (0.1, 1.25, -2.55), (-0.05, 1.0, -2.45),
               (0.0, 1.45, -2.4)]
    ready = finish(guard_arms(pose(upper(UpperTorso=(-8, 0, 0)), stance), lead=chamber["L"], rear=chamber["R"]))
    keys = [key(0, REST, CUBIC), key(0.05, ready)]
    t = 0.1
    n = 0
    while t < 1.26:
        target = targets[n % len(targets)]
        lean = -10 - min(n, 8) * 0.6  # vai se inclinando para a frente
        if n % 2 == 0:
            base = pose(upper(UpperTorso=(lean, -20, 0)), stance, LowerTorso=(0, -6, 0, 0, -0.38, -0.2))
            p, side = strike(base, "L", target, guard=chamber["R"]), "E"
        else:
            base = pose(upper(UpperTorso=(lean, 22, 0)), stance, LowerTorso=(0, 6, 0, 0, -0.38, -0.15))
            p, side = strike(base, "R", target, guard=chamber["L"]), "D"
        marks = [("Impacto", f"{side}:rajada")]
        if n % 2 == 0 and n < 12:
            # punho gigante n/2 + 1 (FighterFxController): chega ao alvo 0,1 s depois, nos golpes 2 a 7 do servidor
            marks.append(("Gigante", str(n // 2 + 1)))
        keys.append(key(round(t, 3), finish(p), marks=marks))
        t += 0.1
        n += 1
    load, hit, hold, settle = palma_poses()
    keys.append(key(1.33, load, CUBIC, ACELERA, [("Carga", "D")]))  # puxa a direita para o quadril
    keys.append(key(1.42, hit, CUBIC, FREIA, [("Impacto", "D:pesado")]))  # o golpe que empurra
    keys.append(key(1.5, hold))
    keys.append(key(1.62, settle, CUBIC))
    keys.append(key(1.88, REST))
    return {"loop": False, "priority": ACTION2, "keys": keys}


def foco():
    """Foco Interior: junta os punhos no peito, agacha tremendo enquanto a energia converge e explode abrindo o peito
    com os braços para baixo e as pernas abertas."""
    def gather(depth, shake):
        hip, knee, ankle = 18 + 10 * depth, -34 - 21 * depth, 16 + 11 * depth
        p = pose(upper(UpperTorso=(-8 - 2 * depth, 0, shake)),
                 body((0, 0, 0, 0, -0.15 - 0.15 * depth, 0), (hip, knee, ankle), (hip, knee, ankle), spread=8))
        return finish(guard_arms(p, lead=(-0.17, 0.7 - 0.05 * depth, -0.8), rear=(0.17, 0.7 - 0.05 * depth, -0.8)),
                      pitch=-16)

    burst = finish(guard_arms(pose(upper(UpperTorso=(14, 0, 0)), body((0, 0, 0, 0, -0.2, 0), (10, -24, 14),
                                                                      (10, -24, 14), spread=20)),
                              lead=(-1.75, 0.45, -0.45), rear=(1.75, 0.45, -0.45)), pitch=12)
    hold = pose(burst, UpperTorso=(12, 0, 0))
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, REST, CUBIC), key(0.1, gather(0, 0), marks=[("Carga", "foco")]),
        key(0.2, gather(0.4, 2.5)), key(0.28, gather(0.6, -2.5)), key(0.36, gather(0.8, 2.5)),
        key(0.46, gather(1, -1), CUBIC, ACELERA), key(0.52, burst, CUBIC, FREIA, [("Impacto", "foco")]),
        key(0.64, hold, CUBIC), key(0.86, REST)]}


ANIMATIONS = {
    "PorteLutador": porte,
    "Guarda": guarda,
    "Combo1": combo1,
    "Combo2": combo2,
    "Combo3": combo3,
    "PalmaDeFerro": palma,
    "ChuteGiratorio": chute,
    "RajadaDeCemPunhos": rajada,
    "FocoInterior": foco,
}


# ---------------------------------------------------------------------------------------------------------- rbxmx
def num(v):
    v = round(v, 6)
    return "0" if v == 0 else repr(v)


class Writer:
    def __init__(self):
        self.ref = 0
        self.lines = []

    def referent(self):
        self.ref += 1
        return f"RBX{self.ref:08X}"

    def cframe(self, spec, depth):
        x, y, z = spec[:3]
        pos = spec[3:6] if len(spec) > 3 else (0, 0, 0)
        m = matrix(x, y, z)
        tabs = "\t" * depth
        cells = "".join(f"<R{i}{j}>{num(m[i][j])}</R{i}{j}>" for i in range(3) for j in range(3))
        return (f"{tabs}<CoordinateFrame name=\"CFrame\"><X>{num(pos[0])}</X><Y>{num(pos[1])}</Y>"
                f"<Z>{num(pos[2])}</Z>{cells}</CoordinateFrame>")

    def pose(self, name, spec, ease, direction, weight, children, depth):
        tabs = "\t" * depth
        self.lines.append(f'{tabs}<Item class="Pose" referent="{self.referent()}">')
        self.lines.append(f"{tabs}\t<Properties>")
        self.lines.append(self.cframe(spec or (0, 0, 0), depth + 2))
        self.lines.append(f'{tabs}\t\t<token name="EasingDirection">{direction}</token>')
        self.lines.append(f'{tabs}\t\t<token name="EasingStyle">{ease}</token>')
        self.lines.append(f'{tabs}\t\t<string name="Name">{name}</string>')
        self.lines.append(f'{tabs}\t\t<float name="Weight">{weight}</float>')
        self.lines.append(f"{tabs}\t</Properties>")
        for child in children:
            child(depth + 1)
        self.lines.append(f"{tabs}</Item>")


def build(name, anim):
    keyed = set()
    for k in anim["keys"]:
        keyed.update(k["pose"])
    # toda pose animada precisa das de cima na árvore (as que não são animadas entram com Weight 0)
    needed = set(keyed)
    for part in list(keyed):
        while part in PARENT:
            part = PARENT[part]
            needed.add(part)
    for k in anim["keys"]:
        missing = keyed - set(k["pose"])
        assert not missing, f"{name} t={k['t']}: faltam {sorted(missing)}"

    w = Writer()
    w.lines += [
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
        "\t<External>null</External>",
        "\t<External>nil</External>",
        f'\t<Item class="KeyframeSequence" referent="{w.referent()}">',
        "\t\t<Properties>",
        '\t\t\t<float name="AuthoredHipHeight">2</float>',
        f'\t\t\t<bool name="Loop">{"true" if anim["loop"] else "false"}</bool>',
        f'\t\t\t<string name="Name">{name}</string>',
        f'\t\t\t<token name="Priority">{anim["priority"]}</token>',
        "\t\t</Properties>",
    ]
    for k in anim["keys"]:
        w.lines.append(f'\t\t<Item class="Keyframe" referent="{w.referent()}">')
        w.lines.append("\t\t\t<Properties>")
        w.lines.append('\t\t\t\t<string name="Name">Keyframe</string>')
        w.lines.append(f'\t\t\t\t<float name="Time">{num(k["t"])}</float>')
        w.lines.append("\t\t\t</Properties>")

        def node(part):
            kids = [child for child in ORDER if PARENT[child] == part and child in needed]
            spec = k["pose"].get(part)
            weight = 1 if part in keyed else 0
            return lambda depth: w.pose(part, spec, k["ease"], k["dir"], weight, [node(c) for c in kids], depth)

        node("HumanoidRootPart")(3)
        for mark_name, mark_value in k["marks"]:
            w.lines.append(f'\t\t\t<Item class="KeyframeMarker" referent="{w.referent()}">')
            w.lines.append("\t\t\t\t<Properties>")
            w.lines.append(f'\t\t\t\t\t<string name="Name">{mark_name}</string>')
            w.lines.append(f'\t\t\t\t\t<string name="Value">{mark_value}</string>')
            w.lines.append("\t\t\t\t</Properties>")
            w.lines.append("\t\t\t</Item>")
        w.lines.append("\t\t</Item>")
    w.lines.append("\t</Item>")
    w.lines.append("</roblox>")
    return "\n".join(w.lines) + "\n"


def conferir():
    """Onde cada punho cai (espaço do HumanoidRootPart: x = direita, y = cima, z = trás) nos quadros com marcador."""
    for name, make in ANIMATIONS.items():
        for k in make()["keys"]:
            for mark_name, mark_value in k["marks"]:
                if mark_name != "Impacto":
                    continue
                r = [round(v, 2) for v in fist_position(k["pose"], "R")] if "RightUpperArm" in k["pose"] else "-"
                l = [round(v, 2) for v in fist_position(k["pose"], "L")] if "LeftUpperArm" in k["pose"] else "-"
                print(f"{name:18} t={k['t']:<5} {mark_value:10} punho D {r}  punho E {l}")


def to_json(anims):
    """Prévia: as animações num JSON que o Studio monta como KeyframeSequence (mesmas poses, pesos e marcadores do
    .rbxmx). `anims` = {nome: animação}."""
    import json

    out = {"parent": PARENT, "anims": {}}
    for name, anim in anims.items():
        keyed = set()
        for k in anim["keys"]:
            keyed.update(k["pose"])
        out["anims"][name] = {
            "loop": anim["loop"],
            "priority": anim["priority"],
            "keyed": sorted(keyed),
            "keys": [{"t": k["t"], "e": k["ease"], "d": k["dir"],
                      "p": {part: [round(v, 4) for v in (tuple(spec) + (0, 0, 0))[:6]]
                            for part, spec in k["pose"].items()},
                      "m": k["marks"]} for k in anim["keys"]],
        }
    return json.dumps(out, separators=(",", ":"))


def main():
    args = sys.argv[1:]
    if args == ["--conferir"]:
        conferir()
        return
    if args and args[0] == "--json":
        names = args[2:] or list(ANIMATIONS)
        with open(args[1], "w", encoding="utf-8") as f:
            f.write(to_json({name: ANIMATIONS[name]() for name in names}))
        print(f"{args[1]}: {', '.join(names)}")
        return
    out = OUT_DEFAULT
    if args and not args[0] in ANIMATIONS:
        out = args.pop(0)
    names = args or list(ANIMATIONS)
    os.makedirs(out, exist_ok=True)
    for name in names:
        anim = ANIMATIONS[name]()
        path = os.path.join(out, f"{name}.rbxmx")
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(build(name, anim))
        length = anim["keys"][-1]["t"]
        marks = sum(len(k["marks"]) for k in anim["keys"])
        print(f"{path}  {len(anim['keys'])} quadros, {length:.2f} s, {marks} marcadores")


if __name__ == "__main__":
    main()
