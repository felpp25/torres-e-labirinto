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

# Guarda v3 (13/12): punhos na altura do PEITO (y ≈ 1,1; o rosto fica em ≈ 1,9). Na v2 eles ficavam do lado do rosto
# (y ≈ 1,8) e, com as manoplas grandes, cobriam a cabeça de qualquer ângulo ("bem ruim comparado aos demais").
GUARD = {
    "UpperTorso": (0, 0, 0),
    "Head": (0, 0, 0),
    "RightUpperArm": (35, 0, -28),
    "RightLowerArm": (100, 0, 0),
    "RightHand": (0, 0, 0),
    "LeftUpperArm": (29, 0, 28),
    "LeftLowerArm": (102, 0, 0),
    "LeftHand": (0, 0, 0),
}
# guarda fechada do braço que não bate: logo abaixo do queixo (y ≈ 1,4)
TUCK_R = {"RightUpperArm": (45, 0, -34), "RightLowerArm": (115, 0, 0)}
TUCK_L = {"LeftUpperArm": (37, 0, 34), "LeftLowerArm": (119, 0, 0)}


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
    """Junta poses (a última ganha) e troca peças soltas: pose(GUARD, TUCK_R, UpperTorso=(...))."""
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


def aim(p, side, target_x=0.0):
    """Gira o ombro (Z) do braço `side` até o punho cair em x = target_x (a linha do meio da frente)."""
    part = f"{'Right' if side == 'R' else 'Left'}UpperArm"
    x, y, _ = p[part]
    lo, hi = -75.0, 75.0
    sign = 1 if fist_position(pose(p, **{part: (x, y, hi)}), side)[0] > fist_position(pose(p, **{part: (x, y, lo)}),
                                                                                         side)[0] else -1
    for _ in range(40):
        mid = (lo + hi) / 2
        fx = fist_position(pose(p, **{part: (x, y, mid)}), side)[0]
        if (fx - target_x) * sign > 0:
            hi = mid
        else:
            lo = mid
    return pose(p, **{part: (x, y, round((lo + hi) / 2, 2))})


def straight(side, lift=0.0, elbow=0.0):
    """Braço esticado à frente (o Z sai do `aim`)."""
    if side == "R":
        return {"RightUpperArm": (92 + lift, 0, 0), "RightLowerArm": (elbow, 0, 0)}
    return {"LeftUpperArm": (92 + lift, 0, 0), "LeftLowerArm": (elbow, 0, 0)}


def punch(base, side, lift=0.0, elbow=0.0):
    return aim(pose(base, straight(side, lift, elbow)), side)


# ------------------------------------------------------------------------------------------------------ animações
def guarda():
    up = pose(GUARD, UpperTorso=(-3, 0, 0), RightUpperArm=(39, 0, -28), LeftUpperArm=(33, 0, 28))
    return {
        "loop": True,
        "priority": ACTION,
        "keys": [key(0, GUARD, CUBIC), key(0.45, up, CUBIC), key(0.9, GUARD)],
    }


PORTE_IDLE = 0  # Enum.AnimationPriority.Idle: acima do andar padrão (Core), abaixo do Movement


def porte():
    """Porte (Idle, em laço, só os braços; v3): os punhos fechados na frente do quadril (y ≈ 0,35), cotovelos dobrados,
    respirando. Como as outras classes seguram a arma o tempo todo, o Lutador fica com as manoplas prontas em vez de
    pendurar os braços."""
    def arms(lift):
        return {"RightUpperArm": (18 + lift, 0, -14), "RightLowerArm": (70 + lift, 0, 0), "RightHand": (0, 0, 0),
                "LeftUpperArm": (18 + lift, 0, 14), "LeftLowerArm": (70 + lift, 0, 0), "LeftHand": (0, 0, 0)}
    return {"loop": True, "priority": PORTE_IDLE,
            "keys": [key(0, arms(0), CUBIC), key(1.2, arms(4), CUBIC), key(2.4, arms(0))]}


def combo1():
    """Jab de esquerda: o corpo enrola para a direita, o punho dispara com um passo curto e fica parado no impacto."""
    load = finish(pose(GUARD, TUCK_R, body((0, -10, 0, 0, -0.08, 0.12), (8, -16, 8), (-6, -10, 12)),
                       UpperTorso=(4, -16, 0), LeftUpperArm=(38, 0, 30), LeftLowerArm=(130, 0, 0)))
    base = pose(GUARD, TUCK_R, body((0, -14, 0, 0, -0.2, -0.5), (30, -44, 14), (-22, -14, 30)),
                UpperTorso=(-11, -32, 0))
    hit = finish(punch(base, "L", lift=9, elbow=0))
    hold = finish(punch(pose(base, UpperTorso=(-9, -29, 0)), "L", lift=7, elbow=4))
    settle = finish(punch(pose(base, UpperTorso=(-7, -26, 0), LowerTorso=(0, -12, 0, 0, -0.16, -0.42)), "L",
                          lift=4, elbow=12))
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, pose(GUARD, STAND), CUBIC), key(0.05, load), key(0.085, hit, CUBIC, FREIA, [("Impacto", "E:leve")]),
                 key(0.13, hold), key(0.2, settle, CUBIC), key(0.36, pose(GUARD, STAND))],
    }


def combo2():
    """Direto de direita: o quadril gira inteiro, o calcanhar de trás sobe e o braço passa do ponto."""
    load = finish(pose(GUARD, TUCK_L, body((0, -14, 0, 0, -0.1, 0.14), (10, -18, 8), (-4, -12, 12)),
                       UpperTorso=(3, -20, 0), RightUpperArm=(32, 0, -22), RightLowerArm=(132, 0, 0)))
    base = pose(GUARD, TUCK_L, body((0, 22, 0, 0, -0.24, -0.6), (32, -48, 16), (-24, -18, 34)),
                UpperTorso=(-13, 40, 0))
    hit = finish(punch(base, "R", lift=9, elbow=0))
    hold = finish(punch(pose(base, UpperTorso=(-11, 37, 0)), "R", lift=7, elbow=3))
    settle = finish(punch(pose(base, UpperTorso=(-8, 32, 0), LowerTorso=(0, 18, 0, 0, -0.2, -0.5)), "R", lift=4,
                          elbow=12))
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, pose(GUARD, STAND), CUBIC), key(0.05, load), key(0.09, hit, CUBIC, FREIA, [("Impacto", "D:leve")]),
                 key(0.135, hold), key(0.21, settle, CUBIC), key(0.38, pose(GUARD, STAND))],
    }


def combo3():
    """Finalizador: agacha fundo e sobe na ponta dos pés num gancho de esquerda que termina com o braço lá em cima."""
    load = finish(pose(GUARD, TUCK_R, body((0, 18, 0, 0, -0.55, 0.05), (40, -78, 36), (35, -74, 38), spread=6),
                       UpperTorso=(-16, 22, 0), LeftUpperArm=(12, 0, 14), LeftLowerArm=(100, 0, 0)), pitch=4)
    up = body((0, -18, 0, 0, 0.35, -0.35), (6, -4, -28), (-12, -6, -24))
    hit = finish(pose(GUARD, up, UpperTorso=(14, -28, 0), LeftUpperArm=(162, 0, 10), LeftLowerArm=(12, 0, 0),
                      RightUpperArm=(-15, 0, -22), RightLowerArm=(96, 0, 0)), pitch=22)
    hold = finish(pose(hit, UpperTorso=(12, -26, 0), LeftUpperArm=(158, 0, 10), LeftLowerArm=(16, 0, 0)), pitch=20)
    drop = finish(pose(hold, body((0, -14, 0, 0, 0.08, -0.3), (12, -18, 4), (-8, -12, 8)), UpperTorso=(6, -18, 0),
                       LeftUpperArm=(140, 0, 12), LeftLowerArm=(30, 0, 0)), pitch=10)
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, pose(GUARD, STAND), CUBIC, SUAVE), key(0.08, load), key(0.135, hit, CUBIC, FREIA,
                                                                                 [("Impacto", "E:final")]),
                 key(0.185, hold, CUBIC), key(0.33, drop, CUBIC), key(0.6, pose(GUARD, STAND))],
    }


def palma_poses():
    """As 4 poses da Palma de Ferro (carga, golpe, impacto parado, volta): servem também ao fim da Rajada."""
    load = finish(pose(GUARD, body((0, -28, 0, 0, -0.25, 0.28), (18, -6, -10), (24, -48, 24)),
                       UpperTorso=(6, -36, 0), RightUpperArm=(-35, 0, -12), RightLowerArm=(120, 0, 0),
                       LeftUpperArm=(84, 0, 14), LeftLowerArm=(16, 0, 0)), follow=0.8)
    base = pose(GUARD, body((0, 26, 0, 0, -0.5, -1.0), (50, -80, 28), (-36, -10, 38)), UpperTorso=(-18, 44, 0),
                LeftUpperArm=(-25, 0, 18), LeftLowerArm=(100, 0, 0))
    hit = finish(punch(base, "R", lift=17, elbow=0))
    hold = finish(punch(pose(base, UpperTorso=(-17, 42, 0)), "R", lift=15, elbow=2))
    settle = finish(punch(pose(base, UpperTorso=(-13, 36, 0), LowerTorso=(0, 22, 0, 0, -0.44, -0.9)), "R", lift=10,
                          elbow=10))
    return load, hit, hold, settle


def palma():
    """Palma de Ferro: puxa a direita lá atrás (o punho junta força), avança num passo enorme e congela no impacto.
    A "Carga" vai num quadro em 0,02 s: marcador no tempo 0 pode não disparar."""
    load, hit, hold, settle = palma_poses()
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, pose(GUARD, STAND)), key(0.02, pose(GUARD, STAND), CUBIC, FREIA, [("Carga", "D")]),
                 key(0.09, load, CUBIC, ACELERA), key(0.145, hit, CUBIC, FREIA, [("Impacto", "D:pesado")]),
                 key(0.21, hold), key(0.36, settle, CUBIC), key(0.62, pose(GUARD, STAND))],
    }


def chute():
    """Chute Giratório: agacha girando para a direita, salta numa volta inteira para a esquerda com a perna direita
    esticada e cai agachado."""
    arms_out = {"RightUpperArm": (25, 0, 70), "RightLowerArm": (30, 0, 0), "LeftUpperArm": (25, 0, -70),
                "LeftLowerArm": (30, 0, 0)}
    leg_out = {"RightUpperLeg": (5, 0, 88), "RightLowerLeg": (-4, 0, 0), "RightFoot": (0, 0, 0),
               "LeftUpperLeg": (45, 0, -6), "LeftLowerLeg": (-85, 0, 0), "LeftFoot": (20, 0, 0)}

    def spin(angle, lift, tilt):
        return pose(GUARD, STAND, arms_out, leg_out, LowerTorso=(0, angle, tilt, 0, lift, 0), UpperTorso=(0, 0, 6))

    crouch = pose(GUARD, TUCK_R, TUCK_L, body((0, -28, 0, 0, -0.42, 0), (38, -66, 28), (38, -66, 28)),
                  UpperTorso=(-10, -10, 0))
    chamber = pose(GUARD, STAND, arms_out, LowerTorso=(0, 55, 8, 0, 0.25, 0), UpperTorso=(0, 0, 4),
                   RightUpperLeg=(60, 0, 20), RightLowerLeg=(-95, 0, 0), LeftUpperLeg=(10, 0, 0),
                   LeftLowerLeg=(-15, 0, 0), LeftFoot=(10, 0, 0))
    land = pose(GUARD, body((0, 385, 6, 0, -0.38, 0), (36, -64, 28), (34, -60, 26)), UpperTorso=(-8, 0, 0))
    # a volta em passos de até 90°: a interpolação entre duas poses pega o caminho mais curto
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [
            key(0, pose(GUARD, STAND), CUBIC),
            key(0.07, finish(crouch)),
            key(0.12, finish(chamber, follow=0)),
            key(0.18, finish(spin(145, 0.45, 16), follow=0)),
            key(0.22, finish(spin(200, 0.48, 16), follow=0), marks=[("Impacto", "giro")]),
            key(0.27, finish(spin(270, 0.45, 16), follow=0)),
            key(0.33, finish(spin(345, 0.3, 12), follow=0)),
            key(0.39, finish(land), CUBIC),
            key(0.56, pose(GUARD, STAND)),
        ],
    }


def rajada():
    """Rajada de Cem Punhos: base larga e parada (o servidor trava o andar), socos alternados a cada 0,1 s em alturas
    variadas e o direto grande da Palma no fim."""
    stance = body((0, 0, 0, 0, -0.32, -0.15), (26, -50, 22), (-10, -32, 30), spread=12)
    keys = [key(0, pose(GUARD, STAND), CUBIC), key(0.05, finish(pose(GUARD, stance, UpperTorso=(-6, 0, 0))))]
    t = 0.1
    n = 0
    while t < 1.26:
        lift = (0, 10, -6, 4, 14, -2)[n % 6]  # altura variada: parece mais rápido e menos robótico
        sway = 6 if n % 2 == 0 else -6
        root = (0, sway, 0, 0, -0.32, -0.15 - 0.05 * (n % 2))
        if n % 2 == 0:
            base = pose(GUARD, TUCK_R, stance, LowerTorso=root, UpperTorso=(-9, -20, 0))
            p, side = punch(base, "L", lift=lift, elbow=4), "E"
        else:
            base = pose(GUARD, TUCK_L, stance, LowerTorso=root, UpperTorso=(-9, 22, 0))
            p, side = punch(base, "R", lift=lift, elbow=4), "D"
        keys.append(key(round(t, 3), finish(p), marks=[("Impacto", f"{side}:rajada")]))
        t += 0.1
        n += 1
    load, hit, hold, settle = palma_poses()
    keys.append(key(1.33, load, CUBIC, ACELERA, [("Carga", "D")]))  # puxa a direita lá atrás
    keys.append(key(1.42, hit, CUBIC, FREIA, [("Impacto", "D:pesado")]))  # o golpe que empurra
    keys.append(key(1.5, hold))
    keys.append(key(1.62, settle, CUBIC))
    keys.append(key(1.88, pose(GUARD, STAND)))
    return {"loop": False, "priority": ACTION2, "keys": keys}


def foco():
    """Foco Interior: junta os punhos no peito, agacha tremendo enquanto a energia converge e explode abrindo o peito
    com os braços para baixo e as pernas abertas."""
    together_arms = {"RightUpperArm": (42, 0, -44), "RightLowerArm": (100, 0, 0), "LeftUpperArm": (42, 0, 44),
                     "LeftLowerArm": (100, 0, 0)}

    def gather(depth, shake):
        hip, knee, ankle = 18 + 10 * depth, -34 - 21 * depth, 16 + 11 * depth
        return finish(pose(GUARD, together_arms, body((0, 0, 0, 0, -0.15 - 0.15 * depth, 0), (hip, knee, ankle),
                                                      (hip, knee, ankle), spread=8),
                           UpperTorso=(-8 - 2 * depth, 0, shake)), pitch=-16)

    burst = finish(pose(GUARD, body((0, 0, 0, 0, -0.2, 0), (10, -24, 14), (10, -24, 14), spread=20),
                        UpperTorso=(14, 0, 0), RightUpperArm=(-12, 0, 38), RightLowerArm=(80, 0, 0),
                        LeftUpperArm=(-12, 0, -38), LeftLowerArm=(80, 0, 0)), pitch=12)
    hold = pose(burst, UpperTorso=(12, 0, 0))
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, pose(GUARD, STAND), CUBIC), key(0.1, gather(0, 0), marks=[("Carga", "foco")]),
                 key(0.2, gather(0.4, 2.5)), key(0.28, gather(0.6, -2.5)), key(0.36, gather(0.8, 2.5)),
                 key(0.46, gather(1, -1), CUBIC, ACELERA), key(0.52, burst, CUBIC, FREIA, [("Impacto", "foco")]),
                 key(0.64, hold, CUBIC), key(0.86, pose(GUARD, STAND))],
    }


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


def main():
    args = sys.argv[1:]
    if args == ["--conferir"]:
        conferir()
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
