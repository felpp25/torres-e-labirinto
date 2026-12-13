"""Animações do Guerreiro, do Mago e do Arqueiro (13/12; GDD > Classes). Mesmo caminho das do Lutador
(scripts/animacoes-lutador.py: KeyframeSequence em .rbxmx -> Open Cloud, assetType "Animation"; ids em
src/client/Controllers/AttackAnimationController.luau). Usa as funções de lá (poses, quadros, escrita do .rbxmx).

    python scripts/animacoes-classes.py [pasta] [nomes...]     (pasta padrão: lobby1-claude-code/modelos/animacoes)
    python scripts/animacoes-classes.py --conferir             (mãos e arma nos quadros com marcador)

A arma fica presa na mão (shared/GearFit > Empunhada): o cabo passa pelo meio da mão fechada e a lâmina (o orbe, os
braços do arco) sai para o -Z da mão (o lado do polegar). Com o braço pendurado ela aponta para a frente; com o braço
esticado à frente, para cima. `point_weapon` acha o giro do pulso que aponta a arma para uma direção (no espaço do
HumanoidRootPart: x direita, y cima, z trás) e `reach` põe o pulso num ponto (cinemática inversa simples, por busca).

Prioridades: "Porte" de cada classe (Idle, em laço, só o braço da arma) fica por cima do andar padrão do Roblox (Core)
o tempo todo; "Guarda" (Action, em laço, do tronco para cima) enquanto o combo está aberto; golpes e habilidades
(Action2). A Chuva de Flechas e a Flecha Veloz são só do tronco para cima: dá para usar andando e pulando.

Marcadores (o client/Controllers/ClassFxController escuta em TODOS os clientes):
- "Corte" = "<forma>:<força>" (forma h = horizontal da direita para a esquerda, r = de volta, d = diagonal, v =
  vertical, x = em X; força leve, pesado, final, rubro): o arco de aura do corte sai da lâmina;
- "Aura" (Bastião: a espada finca no chão), "Invoca" (a espada colossal aparece no céu), "Disparo" (orbe), "Solta"
  (flecha), "Carga" (junta força na arma).
"""

import importlib.util
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("lutador", os.path.join(HERE, "animacoes-lutador.py"))
L = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(L)

pose, key, body, finish, STAND = L.pose, L.key, L.body, L.finish, L.STAND
ACTION, ACTION2 = L.ACTION, L.ACTION2
IDLE = 0  # Enum.AnimationPriority.Idle: acima do Core (andar padrão), abaixo do Movement
LINEAR, CUBIC = L.LINEAR, L.CUBIC
ACELERA, FREIA, SUAVE = L.ACELERA, L.FREIA, L.SUAVE
matrix, mat_vec, mat_mul = L.matrix, L.mat_vec, L.mat_mul

OFFSET = dict(L.JOINT_OFFSET)
GRIP = (0.04, -0.25, -0.12)  # meio da mão fechada a partir do pulso (onde o cabo passa)

ARM_R = ["RightUpperArm", "RightLowerArm", "RightHand"]
ARM_L = ["LeftUpperArm", "LeftLowerArm", "LeftHand"]
UPPER = ["UpperTorso", "Head"] + ARM_R + ARM_L  # do tronco para cima


def side_parts(side):
    return ARM_R if side == "R" else ARM_L


# --------------------------------------------------------------------------------------------- cinemática direta
def chain(p, side, upto="Hand"):
    """(posição, rotação) da junta de `upto` do braço `side`, no espaço do HumanoidRootPart."""
    names = ["LowerTorso", "UpperTorso"] + side_parts(side)
    rot = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    pos = [0.0, 0.0, 0.0]
    for part in names:
        offset = mat_vec(rot, OFFSET[part])
        pos = [pos[i] + offset[i] for i in range(3)]
        spec = p.get(part, (0, 0, 0))
        if len(spec) > 3:
            shift = mat_vec(rot, spec[3:6])
            pos = [pos[i] + shift[i] for i in range(3)]
        if part.endswith(upto):
            return pos, rot
        rot = mat_mul(rot, matrix(*spec[:3]))
    return pos, rot


def wrist(p, side):
    return chain(p, side, "Hand")[0]


def hand_frame(p, side):
    pos, rot = chain(p, side, "Hand")
    return pos, mat_mul(rot, matrix(*p.get(f"{'Right' if side == 'R' else 'Left'}Hand", (0, 0, 0))[:3]))


def grip(p, side):
    pos, rot = hand_frame(p, side)
    g = mat_vec(rot, GRIP)
    return [pos[i] + g[i] for i in range(3)]


def weapon_dir(p, side):
    _, rot = hand_frame(p, side)
    return mat_vec(rot, (0, 0, -1))


def normalize(v):
    n = math.sqrt(sum(c * c for c in v)) or 1
    return [c / n for c in v]


def point_weapon(p, side, direction, roll=0.0):
    """Gira o pulso para a arma apontar para `direction` (espaço do HumanoidRootPart). roll = giro em volta da própria
    arma (graus; muda o fio da lâmina e o lado da corda do arco)."""
    _, rot = chain(p, side, "Hand")
    d = normalize(direction)
    local = [sum(rot[k][i] * d[k] for k in range(3)) for i in range(3)]  # rot^T · d
    y = math.degrees(math.asin(max(-1.0, min(1.0, -local[0]))))
    x = math.degrees(math.atan2(local[1], -local[2]))
    hand = f"{'Right' if side == 'R' else 'Left'}Hand"
    # roll em volta do -Z da mão: Rx·Ry·Rz (o Rz gira em volta do eixo da arma)
    return pose(p, **{hand: (round(x, 2), round(y, 2), round(roll, 2))})


def reach(p, side, target, keep_elbow=None, weight=0.002):
    """Põe o pulso do braço `side` em `target` (espaço do HumanoidRootPart) mexendo o ombro (x, y, z) e o cotovelo,
    perto da pose de partida (`weight` puxa para ela). keep_elbow = cotovelo fixo."""
    upper = f"{'Right' if side == 'R' else 'Left'}UpperArm"
    lower = f"{'Right' if side == 'R' else 'Left'}LowerArm"
    ux, uy, uz = p.get(upper, (0, 0, 0))[:3]
    ex = p.get(lower, (0, 0, 0))[0] if keep_elbow is None else keep_elbow
    start = [ux, uy, uz, ex]
    vals = list(start)

    def cost(v):
        q = pose(p, **{upper: (v[0], v[1], v[2]), lower: (v[3], 0, 0)})
        w = wrist(q, side)
        err = sum((w[i] - target[i]) ** 2 for i in range(3))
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


def place(p, side, target, direction, roll=0.0, keep_elbow=None):
    """Pulso em `target` e arma apontando para `direction`."""
    return point_weapon(reach(p, side, target, keep_elbow), side, direction, roll)


def arm_only(p, side):
    """Só as juntas do braço (para animações que deixam o resto do corpo com o andar)."""
    return {k: v for k, v in p.items() if k in side_parts(side)}


def upper_only(p):
    return {k: v for k, v in p.items() if k in UPPER}


# Ponto de partida das poses: braços pendurados (o andar padrão cuida das pernas)
REST_ARMS = {
    "RightUpperArm": (0, 0, 0),
    "RightLowerArm": (0, 0, 0),
    "RightHand": (0, 0, 0),
    "LeftUpperArm": (0, 0, 0),
    "LeftLowerArm": (0, 0, 0),
    "LeftHand": (0, 0, 0),
    "UpperTorso": (0, 0, 0),
    "Head": (0, 0, 0),
}
BASE = pose(REST_ARMS, STAND)

# Lugares úteis (espaço do HumanoidRootPart; frente = -z). Ombros em x = ±1,5, y ≈ 1,2; rosto em y ≈ 1,9.
CHIN_R = (0.45, 1.75, -0.25)


def front(x, y, z):
    return (x, y, z)


# ============================================================================================================ Guerreiro
# Espada na mão direita. "Guarda": espada à frente, ponta para cima e um pouco para a esquerda; o punho esquerdo
# fechado perto do peito.
def w_guard_pose(breath=0.0):
    p = pose(BASE, UpperTorso=(-4 + breath, -12, 0))
    p = place(p, "R", (0.75, 0.55 + breath * 0.02, -1.25), (-0.25, 0.85, -0.45), roll=0)
    p = reach(p, "L", (-0.35, 0.75, -0.9))
    return finish(p)


def w_porte():
    """Porte (Idle, em laço): a espada baixa à frente, ponta para a frente e para baixo; só o braço direito."""
    a = place(BASE, "R", (1.45, -0.15, -0.55), (0.15, -0.45, -0.88))
    b = place(BASE, "R", (1.45, -0.12, -0.58), (0.15, -0.42, -0.89))
    a, b = arm_only(a, "R"), arm_only(b, "R")
    return {"loop": True, "priority": IDLE, "keys": [key(0, a, CUBIC), key(1.2, b, CUBIC), key(2.4, a)]}


def w_guarda():
    a, b = upper_only(w_guard_pose(0)), upper_only(w_guard_pose(-2))
    return {"loop": True, "priority": ACTION, "keys": [key(0, a, CUBIC), key(0.6, b, CUBIC), key(1.2, a)]}


def slash(torso_y, target, direction, roll=0.0, legs=None, torso_x=-6, left=(-0.3, 0.7, -0.6), pitch=0.0):
    """Uma pose de corte: tronco girado, pulso direito em `target`, lâmina para `direction`."""
    p = pose(BASE, legs or STAND, UpperTorso=(torso_x, torso_y, 0))
    p = place(p, "R", target, direction, roll)
    p = reach(p, "L", left)
    return finish(p, pitch)


GUARD_W = None  # preenchido em run()


def w_combo1():
    """Corte horizontal da direita para a esquerda: a espada vai lá atrás à direita e varre a frente com um passo."""
    load = slash(-38, (1.75, 0.95, 0.15), (0.85, 0.15, 0.5), roll=90,
                 legs=body((0, -12, 0, 0, -0.1, 0.15), (8, -16, 8), (-6, -10, 12)), left=(0.2, 0.8, -0.9))
    hit = slash(10, (0.35, 0.95, -1.85), (-0.25, 0.05, -1.0), roll=90,
                legs=body((0, 10, 0, 0, -0.22, -0.55), (30, -46, 16), (-20, -14, 30)), torso_x=-10)
    through = slash(34, (-0.9, 0.85, -1.25), (-0.95, -0.05, -0.3), roll=90,
                    legs=body((0, 16, 0, 0, -0.22, -0.55), (30, -46, 16), (-20, -14, 30)), torso_x=-10,
                    left=(-0.9, 0.5, 0.2))
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_W, CUBIC), key(0.06, load, CUBIC, ACELERA), key(0.1, hit, LINEAR, SUAVE, [("Corte", "h:leve")]),
        key(0.15, through, CUBIC, FREIA), key(0.24, through, CUBIC), key(0.4, GUARD_W)]}


def w_combo2():
    """Corte de volta, em diagonal: de cima à esquerda para baixo à direita."""
    load = slash(28, (-0.6, 1.9, -0.7), (-0.6, 0.75, 0.3), roll=-90,
                 legs=body((0, 12, 0, 0, -0.08, 0.1), (6, -12, 6), (-4, -10, 10)), left=(-0.9, 0.9, -0.2))
    hit = slash(-6, (0.6, 0.75, -1.8), (0.35, -0.35, -0.95), roll=-90,
                legs=body((0, -10, 0, 0, -0.24, -0.6), (-20, -14, 30), (32, -48, 16)), torso_x=-12)
    through = slash(-30, (1.55, 0.0, -0.95), (0.6, -0.75, -0.3), roll=-90,
                    legs=body((0, -16, 0, 0, -0.26, -0.6), (-20, -14, 30), (32, -50, 18)), torso_x=-14,
                    left=(-0.5, 0.9, -0.6))
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_W, CUBIC), key(0.06, load, CUBIC, ACELERA), key(0.1, hit, LINEAR, SUAVE, [("Corte", "d:leve")]),
        key(0.15, through, CUBIC, FREIA), key(0.25, through, CUBIC), key(0.42, GUARD_W)]}


def w_combo3():
    """Finalizador: a espada sobe por cima da cabeça, o corpo salta para a frente e o corte vertical racha o chão."""
    load = slash(-10, (0.6, 2.45, 0.15), (0.05, 0.35, 0.95), roll=0,
                 legs=body((10, 0, 0, 0, 0.1, 0.25), (4, -10, 4), (-8, -14, 10)), torso_x=16, left=(0.3, 2.3, 0.1),
                 pitch=14)
    top = slash(-8, (0.45, 2.3, -1.0), (0.0, 0.85, -0.5), roll=0,
                legs=body((0, 0, 0, 0, 0.35, -0.4), (20, -30, 0), (-10, -20, 10)), torso_x=6, left=(0.2, 2.0, -0.8),
                pitch=10)
    hit = slash(-4, (0.4, 0.45, -2.1), (0.0, -0.45, -0.9), roll=0,
                legs=body((0, 0, 0, 0, -0.55, -0.9), (52, -82, 30), (-30, -26, 40)), torso_x=-28,
                left=(0.15, 0.5, -1.6), pitch=-6)
    hold = slash(-4, (0.4, 0.35, -2.05), (0.0, -0.55, -0.85), roll=0,
                 legs=body((0, 0, 0, 0, -0.6, -0.9), (54, -84, 30), (-30, -26, 40)), torso_x=-30,
                 left=(0.15, 0.4, -1.5), pitch=-8)
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_W, CUBIC), key(0.1, load, CUBIC, ACELERA), key(0.16, top, LINEAR),
        key(0.2, hit, CUBIC, FREIA, [("Corte", "v:final")]), key(0.32, hold, CUBIC), key(0.62, GUARD_W)]}


def w_tempestade():
    """Tempestade de Lâminas: cinco cortes em 0,6 s (Balance: 5 golpes a cada 0,15 s), cada um num ângulo, e o último em
    X com o corpo inteiro. Base larga e parada (o servidor trava o andar)."""
    stance = body((0, 0, 0, 0, -0.3, -0.2), (26, -50, 22), (-10, -32, 30), spread=10)
    cuts = [
        ((-38, (1.75, 1.0, 0.0), (0.85, 0.1, 0.5), 90), (30, (-0.9, 0.9, -1.3), (-0.95, -0.05, -0.3), 90), "h"),
        ((30, (-0.7, 1.9, -0.6), (-0.6, 0.7, 0.3), -90), (-30, (1.5, 0.1, -1.0), (0.6, -0.7, -0.3), -90), "d"),
        ((-30, (1.5, 0.2, -0.8), (0.6, -0.6, -0.4), 90), (28, (-0.6, 1.9, -1.0), (-0.5, 0.8, -0.3), 90), "r"),
        ((-10, (0.5, 2.4, 0.1), (0.0, 0.4, 0.9), 0), (-6, (0.4, 0.45, -2.0), (0.0, -0.45, -0.9), 0), "v"),
    ]
    keys = [key(0, GUARD_W, CUBIC)]
    t = 0.0
    for (ly, lt, ld, lr), (hy, ht, hd, hr), shape in cuts:
        load = slash(ly, lt, ld, lr, legs=stance, torso_x=-8)
        hit = slash(hy, ht, hd, hr, legs=stance, torso_x=-10)
        keys.append(key(round(t + 0.05, 3), load, CUBIC, ACELERA))
        keys.append(key(round(t + 0.09, 3), hit, CUBIC, FREIA, [("Corte", f"{shape}:leve")]))
        t += 0.15
    # o quinto: em X (a espada sobe à esquerda e desce cruzando) com o passo grande
    big = body((0, 0, 0, 0, -0.55, -0.9), (52, -82, 30), (-30, -26, 40))
    load = slash(26, (-0.6, 2.2, -0.4), (-0.6, 0.75, 0.2), -45, legs=stance, torso_x=10, pitch=10)
    hit = slash(-26, (1.3, 0.2, -1.8), (0.55, -0.6, -0.6), -45, legs=big, torso_x=-26)
    hold = slash(-28, (1.35, 0.1, -1.75), (0.55, -0.65, -0.55), -45, legs=big, torso_x=-28)
    keys.append(key(round(t + 0.03, 3), load, CUBIC, ACELERA, [("Carga", "D")]))
    keys.append(key(round(t + 0.09, 3), hit, CUBIC, FREIA, [("Corte", "x:final")]))
    keys.append(key(round(t + 0.24, 3), hold, CUBIC))
    keys.append(key(round(t + 0.5, 3), GUARD_W))
    return {"loop": False, "priority": ACTION2, "keys": keys}


def w_bastiao():
    """Bastião Dourado: ergue a espada de pé diante do rosto e a finca no chão com um joelho dobrado."""
    salute = finish(place(pose(BASE, STAND, UpperTorso=(4, 0, 0)), "R", (0.35, 1.25, -0.75), (0, 1, -0.05), 0),
                    pitch=8)
    salute = reach(salute, "L", (0.0, 1.05, -0.55))
    kneel = body((0, 0, 0, 0, -0.85, -0.2), (70, -100, 30), (-30, -70, 40))
    plant = place(pose(BASE, kneel, UpperTorso=(-14, -6, 0)), "R", (0.45, -0.2, -1.4), (0.0, -1, -0.1), 0)
    plant = finish(reach(plant, "L", (0.25, -0.05, -1.35)), pitch=4)
    hold = place(pose(BASE, kneel, UpperTorso=(-10, -6, 0)), "R", (0.45, -0.15, -1.38), (0.0, -1, -0.08), 0)
    hold = finish(reach(hold, "L", (0.25, 0.0, -1.33)), pitch=10)
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_W, CUBIC), key(0.14, salute, CUBIC, SUAVE, [("Carga", "bastiao")]), key(0.3, salute, CUBIC, ACELERA),
        key(0.38, plant, CUBIC, FREIA, [("Aura", "bastiao")]), key(0.62, hold, CUBIC), key(0.9, GUARD_W)]}


def w_investida():
    """Investida Rubra (0,2 s, 16 studs): o corpo mergulha baixo com a espada para trás, corta para a frente no meio do
    avanço e termina agachado com a lâmina estendida para o lado."""
    low = body((0, -10, 0, 0, -0.6, -0.4), (58, -88, 30), (-24, -40, 40))
    lunge = place(pose(BASE, low, UpperTorso=(-30, -24, 0)), "R", (1.6, 0.2, 0.9), (0.4, 0.1, 1.0), 90)
    lunge = finish(reach(lunge, "L", (-0.6, 0.8, -1.0)))
    cut = place(pose(BASE, low, UpperTorso=(-26, 22, 0)), "R", (-0.4, 0.7, -2.0), (-0.85, 0.0, -0.5), 90)
    cut = finish(reach(cut, "L", (-1.2, 0.6, 0.3)))
    end = place(pose(BASE, body((0, 14, 0, 0, -0.5, -0.4), (50, -80, 28), (-20, -40, 36)), UpperTorso=(-16, 30, 0)),
                "R", (-1.1, 0.5, -1.2), (-0.95, -0.15, -0.2), 90)
    end = finish(reach(end, "L", (-1.0, 0.5, 0.5)))
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_W, CUBIC), key(0.04, lunge, LINEAR, SUAVE, [("Carga", "rubro")]),
        key(0.12, cut, CUBIC, FREIA, [("Corte", "h:rubro")]), key(0.22, end, CUBIC), key(0.45, GUARD_W)]}


def w_juizo():
    """Juízo do Dragão (preso 0,9 s; a espada colossal cai em 0,9 s): ergue a espada ao céu com as duas mãos (a colossal
    aparece lá em cima), segura tremendo e desce o braço apontando o alvo quando ela crava."""
    up = pose(BASE, body((0, 0, 0, 0, -0.1, 0), (10, -20, 10), (10, -20, 10), spread=10), UpperTorso=(18, 0, 0))
    up = place(up, "R", (0.35, 3.1, -0.3), (0, 1, 0.05), 0)
    up = finish(reach(up, "L", (0.05, 3.0, -0.3)), pitch=30)
    shake = pose(up, UpperTorso=(17, 0, 2))
    shake2 = pose(up, UpperTorso=(19, 0, -2))
    swing = pose(BASE, body((0, 0, 0, 0, -0.5, -0.8), (48, -80, 28), (-28, -24, 38)), UpperTorso=(-24, 0, 0))
    swing = place(swing, "R", (0.4, 0.6, -2.0), (0.0, -0.4, -0.92), 0)
    swing = finish(reach(swing, "L", (0.1, 0.65, -1.85)), pitch=-4)
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_W, CUBIC), key(0.15, up, CUBIC, FREIA, [("Invoca", "dragao")]), key(0.35, shake, LINEAR),
        key(0.5, shake2, LINEAR), key(0.65, shake, LINEAR), key(0.78, up, CUBIC, ACELERA),
        key(0.9, swing, CUBIC, FREIA, [("Corte", "v:final")]), key(1.15, swing, CUBIC), key(1.45, GUARD_W)]}


# ================================================================================================================= Mago
# Orbe (ou cajado) na mão direita: com o antebraço à frente, o orbe flutua acima da mão.
def m_guard_pose(breath=0.0):
    p = pose(BASE, UpperTorso=(-2 + breath, -8, 0))
    p = place(p, "R", (0.95, 0.55, -1.0), (0.05, 1.0, 0.1))
    p = reach(p, "L", (-0.7, 0.75, -1.05))
    p = pose(p, LeftHand=(-20, 0, 0))
    return finish(p)


def m_porte():
    a = arm_only(place(BASE, "R", (1.3, 0.35, -0.85), (0.0, 1.0, 0.12)), "R")
    b = arm_only(place(BASE, "R", (1.3, 0.42, -0.86), (0.0, 1.0, 0.1)), "R")
    return {"loop": True, "priority": IDLE, "keys": [key(0, a, CUBIC), key(1.3, b, CUBIC), key(2.6, a)]}


def m_guarda():
    a, b = upper_only(m_guard_pose(0)), upper_only(m_guard_pose(-2))
    return {"loop": True, "priority": ACTION, "keys": [key(0, a, CUBIC), key(0.7, b, CUBIC), key(1.4, a)]}


GUARD_M = None


def cast_pose(torso_y, right_target, left_target, legs=None, pitch=0.0, right_dir=(0, 1, -0.3), torso_x=-6):
    p = pose(BASE, legs or STAND, UpperTorso=(torso_x, torso_y, 0))
    p = place(p, "R", right_target, right_dir)
    p = reach(p, "L", left_target)
    return finish(p, pitch)


def m_orbe(n):
    """Tiros do combo: 1 = empurra com a direita (o orbe), 2 = com a esquerda, 3 = as duas juntas, com passo."""
    if n == 1:
        load = cast_pose(-24, (1.1, 1.1, 0.0), (-0.6, 0.8, -0.8))
        shot = cast_pose(12, (0.5, 1.15, -2.2), (-0.8, 0.7, -0.4), right_dir=(0, 0.6, -0.8),
                         legs=body((0, 8, 0, 0, -0.1, -0.3), (20, -30, 10), (-12, -10, 20)))
        mark = ("Disparo", "D")
    elif n == 2:
        load = cast_pose(24, (1.1, 0.6, -0.4), (-1.0, 1.1, 0.0))
        shot = cast_pose(-14, (1.0, 0.7, -0.6), (-0.4, 1.15, -2.2),
                         legs=body((0, -8, 0, 0, -0.1, -0.3), (-12, -10, 20), (20, -30, 10)))
        shot = pose(shot, LeftHand=(-40, 0, 0))
        mark = ("Disparo", "E")
    else:
        load = cast_pose(0, (0.9, 1.6, 0.2), (-0.9, 1.6, 0.2), pitch=8, torso_x=10,
                         legs=body((0, 0, 0, 0, -0.3, 0.1), (20, -40, 20), (20, -40, 20), spread=8))
        shot = cast_pose(0, (0.35, 1.2, -2.3), (-0.35, 1.2, -2.3), right_dir=(0, 0.7, -0.7), torso_x=-16,
                         legs=body((0, 0, 0, 0, -0.35, -0.7), (44, -70, 24), (-24, -20, 34)))
        shot = pose(shot, LeftHand=(-40, 0, 0))
        mark = ("Disparo", "final")
    rec = 0.62 if n == 3 else 0.38
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_M, CUBIC), key(0.05 if n < 3 else 0.1, load, CUBIC, ACELERA),
        key(0.1 if n < 3 else 0.17, shot, CUBIC, FREIA, [mark]), key(rec * 0.6, shot, CUBIC), key(rec, GUARD_M)]}


def m_feixe():
    """Feixe de Mana (1,5 s parado): as duas mãos à frente segurando o feixe, o corpo recua com a força e treme."""
    legs = body((0, 0, 0, 0, -0.35, 0.2), (-10, -30, 30), (36, -60, 20), spread=10)
    base = cast_pose(0, (0.35, 1.1, -2.1), (-0.35, 1.1, -2.1), legs=legs, right_dir=(0, 0.6, -0.8), torso_x=-6)
    base = pose(base, LeftHand=(-40, 0, 0))
    keys = [key(0, GUARD_M, CUBIC), key(0.12, base, CUBIC, FREIA, [("Disparo", "feixe")])]
    t = 0.12
    n = 0
    while t < 1.5:
        t += 0.1
        n += 1
        jitter = (1.5 if n % 2 else -1.5)
        keys.append(key(round(t, 3), pose(base, UpperTorso=(-6 + jitter * 0.5, jitter, 0))))
    keys.append(key(1.72, base, CUBIC))
    keys.append(key(1.95, GUARD_M))
    return {"loop": False, "priority": ACTION2, "keys": keys}


def m_correntes():
    """Correntes de Mana: lança as duas mãos para a frente (as correntes saem) e puxa de volta com força."""
    throw = cast_pose(0, (0.5, 1.2, -2.2), (-0.5, 1.2, -2.2), right_dir=(0, 0.5, -0.9), torso_x=-14,
                      legs=body((0, 0, 0, 0, -0.25, -0.5), (36, -56, 20), (-20, -16, 30)))
    throw = pose(throw, LeftHand=(-40, 0, 0))
    pull = cast_pose(0, (0.9, 1.0, 0.2), (-0.9, 1.0, 0.2), torso_x=10,
                     legs=body((0, 0, 0, 0, -0.3, 0.3), (-8, -30, 30), (30, -56, 20)), pitch=6)
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_M, CUBIC), key(0.1, throw, CUBIC, FREIA, [("Disparo", "correntes")]), key(0.2, throw, CUBIC),
        key(0.32, pull, CUBIC, FREIA, [("Carga", "puxa")]), key(0.48, pull, CUBIC), key(0.7, GUARD_M)]}


def m_protecao():
    """Proteção Mágica: ergue o orbe acima da cabeça e abre o outro braço (a cúpula se espalha)."""
    up = cast_pose(0, (0.6, 3.0, -0.3), (-1.9, 1.4, -0.4), right_dir=(0, 1, 0), torso_x=12, pitch=18)
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_M, CUBIC), key(0.18, up, CUBIC, FREIA, [("Aura", "protecao")]), key(0.45, up, CUBIC),
        key(0.75, GUARD_M)]}


def m_explosao():
    """Explosão Etérea (preso 1 s; explode em 1 s): junta energia com as duas mãos no alto e arremessa no alvo."""
    gather = cast_pose(0, (0.55, 2.8, 0.0), (-0.55, 2.8, 0.0), right_dir=(0, 1, 0.1), torso_x=16, pitch=24,
                       legs=body((0, 0, 0, 0, -0.15, 0.1), (16, -30, 14), (16, -30, 14), spread=10))
    shake = pose(gather, UpperTorso=(15, 0, 2))
    shake2 = pose(gather, UpperTorso=(17, 0, -2))
    throw = cast_pose(0, (0.35, 1.0, -2.3), (-0.35, 1.0, -2.3), right_dir=(0, 0.3, -1), torso_x=-22,
                      legs=body((0, 0, 0, 0, -0.5, -0.8), (48, -80, 28), (-28, -24, 38)), pitch=-6)
    throw = pose(throw, LeftHand=(-40, 0, 0))
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_M, CUBIC), key(0.2, gather, CUBIC, FREIA, [("Carga", "etereo")]), key(0.4, shake),
        key(0.55, shake2), key(0.7, shake), key(0.78, gather, CUBIC, ACELERA),
        key(0.86, throw, CUBIC, FREIA, [("Disparo", "etereo")]), key(1.15, throw, CUBIC), key(1.45, GUARD_M)]}


# ============================================================================================================= Arqueiro
# Arco na mão esquerda: com o braço esticado à frente, os braços do arco ficam de pé. Tiro: o ombro esquerdo vai para
# a frente (o tronco gira para a direita) e a mão direita puxa a corda até o queixo.
def a_aim(torso=-55, draw=1.0, up=0.0, legs=None, pitch=0.0, lean=-4):
    """Pose de tiro: braço do arco para `up` (0 = reto, 1 = para o céu) e a mão da corda `draw` (0 a 1) puxada."""
    p = pose(BASE, legs or STAND, UpperTorso=(lean, torso, 0))
    reach_up = math.radians(75 * up)
    bow_hand = (0.0 - 0.1 * up, 1.25 + 2.1 * math.sin(reach_up), -2.05 * math.cos(reach_up) - 0.2)
    p = point_weapon(reach(p, "L", bow_hand), "L", (0, math.cos(reach_up), math.sin(reach_up)), roll=0)
    string_far = (bow_hand[0] + 0.15, bow_hand[1] - 0.05, bow_hand[2] + 0.4)
    near = CHIN_R if up < 0.5 else (0.35, 1.85, 0.0)
    hand = tuple(string_far[i] + (near[i] - string_far[i]) * draw for i in range(3))
    p = reach(p, "R", hand)
    return finish(p, pitch + 75 * up * 0.8)


def a_porte():
    a = arm_only(point_weapon(reach(BASE, "L", (-1.4, -0.1, -0.45)), "L", (0.1, 1.0, -0.25)), "L")
    b = arm_only(point_weapon(reach(BASE, "L", (-1.4, -0.07, -0.47)), "L", (0.1, 1.0, -0.22)), "L")
    return {"loop": True, "priority": IDLE, "keys": [key(0, a, CUBIC), key(1.2, b, CUBIC), key(2.4, a)]}


GUARD_A = None


def a_guard_pose(breath=0.0):
    return a_aim(torso=-35, draw=0.15, up=-0.12 + breath * 0.01, lean=-2 + breath)


def a_guarda():
    a, b = upper_only(a_guard_pose(0)), upper_only(a_guard_pose(-2))
    return {"loop": True, "priority": ACTION, "keys": [key(0, a, CUBIC), key(0.6, b, CUBIC), key(1.2, a)]}


def a_tiro(n):
    """Tiros do combo: puxa rápido até o queixo, solta (a mão da corda abre para trás) e volta à guarda. O 3º puxa
    mais fundo e o corpo recua com o tiro."""
    legs = body((0, -20, 0, 0, -0.12, 0.1), (16, -26, 10), (-10, -14, 16), spread=6) if n == 3 else None
    drawn = upper_only(a_aim(torso=-60, draw=1.0, legs=legs)) if n < 3 else a_aim(torso=-64, draw=1.1, legs=legs)
    after = a_aim(torso=-58, draw=1.0, legs=legs)
    after = reach(after, "R", (0.95, 1.8, 0.45))
    after = after if n == 3 else upper_only(after)
    guard = GUARD_A if n == 3 else upper_only(GUARD_A)
    rec = 0.6 if n == 3 else 0.36
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, guard, CUBIC), key(0.07 if n < 3 else 0.12, drawn, CUBIC, FREIA),
        key(0.09 if n < 3 else 0.15, drawn, LINEAR, SUAVE, [("Solta", "final" if n == 3 else "leve")]),
        key(0.14 if n < 3 else 0.22, after, CUBIC, FREIA), key(rec * 0.7, after, CUBIC), key(rec, guard)]}


def a_perfurante():
    """Flecha Perfurante: puxa fundo e devagar (a flecha pega fogo), solta e o corpo recua um passo."""
    legs = body((0, -20, 0, 0, -0.2, 0.15), (24, -40, 14), (-12, -18, 22), spread=8)
    drawn = a_aim(torso=-66, draw=1.15, legs=legs, lean=-6)
    after = reach(a_aim(torso=-60, draw=1.0, legs=body((0, -24, 0, 0, -0.18, 0.5), (10, -30, 20), (-20, -10, 24))),
                  "R", (1.0, 1.8, 0.5))
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, GUARD_A, CUBIC), key(0.1, drawn, CUBIC, FREIA, [("Carga", "fogo")]),
        key(0.14, drawn, LINEAR, SUAVE, [("Solta", "fogo")]), key(0.22, after, CUBIC, FREIA), key(0.42, after, CUBIC),
        key(0.7, GUARD_A)]}


def a_chuva():
    """Chuva de Flechas: aponta o arco para o céu (o personagem olha para cima) e solta. Só do tronco para cima: dá
    para usar andando e pulando."""
    drawn = upper_only(a_aim(torso=-40, draw=1.0, up=1.0, lean=14))
    after = upper_only(reach(a_aim(torso=-38, draw=1.0, up=1.0, lean=16), "R", (0.6, 2.2, 0.6)))
    guard = upper_only(GUARD_A)
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, guard, CUBIC), key(0.1, drawn, CUBIC, FREIA), key(0.13, drawn, LINEAR, SUAVE, [("Solta", "ceu")]),
        key(0.22, after, CUBIC), key(0.4, after, CUBIC), key(0.62, guard)]}


def a_veloz():
    """Flecha Veloz: gira o arco à frente do corpo e o ergue (a aura verde e azul acende). Só do tronco para cima."""
    p = pose(BASE, UpperTorso=(8, 0, 0))
    spin1 = upper_only(finish(reach(point_weapon(reach(p, "L", (-0.4, 1.4, -1.3)), "L", (1, 0.1, 0)), "R",
                                    (0.4, 1.2, -1.0))))
    spin2 = upper_only(finish(reach(point_weapon(reach(p, "L", (-0.2, 2.0, -1.1)), "L", (0.2, 1, -0.2)), "R",
                                    (0.9, 0.9, -0.6)), pitch=12))
    guard = upper_only(GUARD_A)
    return {"loop": False, "priority": ACTION2, "keys": [
        key(0, guard, CUBIC), key(0.1, spin1, CUBIC), key(0.2, spin2, CUBIC, FREIA, [("Aura", "veloz")]),
        key(0.38, spin2, CUBIC), key(0.6, guard)]}


def a_icaro():
    """Flecha de Ícaro (2,85 s no ar): abre os braços quando sobe (as asas aparecem), arma o arco gigante e solta cinco
    flechas (0,55 s e depois a cada 0,4 s, como o servidor), mirando para baixo."""
    spread_legs = body((8, 0, 0, 0, 0, 0), (-6, -24, 10), (10, -40, 20))
    open_arms = pose(BASE, spread_legs, UpperTorso=(14, 0, 0))
    open_arms = finish(reach(point_weapon(reach(open_arms, "L", (-2.0, 1.6, -0.3)), "L", (0, 1, 0)), "R",
                             (2.0, 1.6, -0.3)), pitch=20)
    keys = [key(0, GUARD_A, CUBIC), key(0.25, open_arms, CUBIC, FREIA, [("Carga", "icaro")])]
    t = 0.55
    for i in range(5):
        drawn = a_aim(torso=-55, draw=1.05, up=-0.35, legs=spread_legs, lean=-10, pitch=-10)
        after = reach(a_aim(torso=-52, draw=1.0, up=-0.35, legs=spread_legs, lean=-8, pitch=-10), "R", (1.0, 1.7, 0.4))
        keys.append(key(round(t - 0.12, 3), drawn, CUBIC, FREIA))
        keys.append(key(round(t, 3), drawn, LINEAR, SUAVE, [("Solta", "icaro")]))
        keys.append(key(round(t + 0.12, 3), after, CUBIC))
        t += 0.4
    keys.append(key(2.75, open_arms, CUBIC))
    keys.append(key(3.05, GUARD_A))
    return {"loop": False, "priority": ACTION2, "keys": keys}


# ============================================================================================================ catálogo
def run():
    global GUARD_W, GUARD_M, GUARD_A
    GUARD_W = pose(w_guard_pose(0), STAND)
    GUARD_M = pose(m_guard_pose(0), STAND)
    GUARD_A = pose(a_guard_pose(0), STAND)


run()

ANIMATIONS = {
    "PorteEspada": w_porte,
    "GuardaEspada": w_guarda,
    "Espada1": w_combo1,
    "Espada2": w_combo2,
    "Espada3": w_combo3,
    "TempestadeDeLaminas": w_tempestade,
    "BastiaoDourado": w_bastiao,
    "InvestidaRubra": w_investida,
    "JuizoDoDragao": w_juizo,
    "PorteOrbe": m_porte,
    "GuardaOrbe": m_guarda,
    "Orbe1": lambda: m_orbe(1),
    "Orbe2": lambda: m_orbe(2),
    "Orbe3": lambda: m_orbe(3),
    "FeixeDeMana": m_feixe,
    "CorrentesDeMana": m_correntes,
    "ProtecaoMagica": m_protecao,
    "ExplosaoEterea": m_explosao,
    "PorteArco": a_porte,
    "GuardaArco": a_guarda,
    "Tiro1": lambda: a_tiro(1),
    "Tiro2": lambda: a_tiro(2),
    "Tiro3": lambda: a_tiro(3),
    "FlechaPerfurante": a_perfurante,
    "ChuvaDeFlechas": a_chuva,
    "FlechaVeloz": a_veloz,
    "FlechaDeIcaro": a_icaro,
}


def fill_missing(anim):
    """Toda pose animada precisa estar em todos os quadros (o build confere): completa com a pose do quadro vizinho."""
    keyed = set()
    for k in anim["keys"]:
        keyed.update(k["pose"])
    last = {}
    for k in anim["keys"]:
        for part in keyed:
            if part not in k["pose"]:
                k["pose"][part] = last.get(part, (0, 0, 0))
        last.update(k["pose"])
    return anim


def conferir():
    for name, make in ANIMATIONS.items():
        anim = make()
        for k in anim["keys"]:
            for mark_name, mark_value in k["marks"]:
                p = k["pose"]
                side = "L" if name.startswith(("Tiro", "Flecha", "Chuva", "PorteArco", "GuardaArco")) else "R"
                g = [round(v, 2) for v in grip(p, side)] if f"{'Right' if side == 'R' else 'Left'}Hand" in p else "-"
                d = [round(v, 2) for v in weapon_dir(p, side)] if g != "-" else "-"
                print(f"{name:20} t={k['t']:<5} {mark_name}:{mark_value:12} mão {side} {g} arma {d}")


def main():
    args = sys.argv[1:]
    if args == ["--conferir"]:
        conferir()
        return
    out = L.OUT_DEFAULT
    if args and args[0] not in ANIMATIONS:
        out = args.pop(0)
    names = args or list(ANIMATIONS)
    os.makedirs(out, exist_ok=True)
    for name in names:
        anim = fill_missing(ANIMATIONS[name]())
        path = os.path.join(out, f"{name}.rbxmx")
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(L.build(name, anim))
        length = anim["keys"][-1]["t"]
        marks = sum(len(k["marks"]) for k in anim["keys"])
        print(f"{path}  {len(anim['keys'])} quadros, {length:.2f} s, {marks} marcadores")


if __name__ == "__main__":
    main()
