"""Animações de golpe do Lutador (punho SEMPRE fechado; GDD > Classes > Lutador e "Armas escolhidas"): cada golpe é um
KeyframeSequence montado por código e salvo em .rbxmx, que sobe pelo Open Cloud como asset de Animação
(assetType "Animation"; nova versão do mesmo asset: PATCH /assets/v1/assets/{id}). Os ids ficam em
src/client/Controllers/AttackAnimationController.luau.

    python scripts/animacoes-lutador.py [pasta] [nomes...]     (pasta padrão: lobby1-claude-code/modelos/animacoes)

Como ler as poses (medido nas poses de teste do avatar em 12/12): cada pose é o Transform da junta (o CFrame da Pose),
em graus, no espaço da peça de cima, aplicado como CFrame.Angles(x, y, z) (= Rx · Ry · Rz). Eixos do R15: X = direita,
Y = cima, Z = trás (frente = -Z).
- ombro (UpperArm) +X = braço para a frente/cima; Z leva o braço para dentro (direito -Z, esquerdo +Z) ou para fora;
- cotovelo (LowerArm) +X = dobra o antebraço para a frente;
- cintura (UpperTorso) +Y = gira para a ESQUERDA (o ombro direito vem para a frente), -X = inclina para a frente;
- cabeça -X = abaixa (a cabeça gira ao contrário da cintura para continuar olhando o alvo);
- raiz (LowerTorso, só no Chute Giratório) gira o corpo inteiro; quadril +Z = perna direita para o lado de fora;
  joelho -X = dobra (o pé vai para trás).

Regras:
- só o tronco para cima (as pernas continuam com a animação de andar, que é Core); o Chute Giratório é o corpo todo.
- "Guarda" (Action, em laço) fica por baixo enquanto o combo está aberto; os golpes (Action2) começam e terminam na
  guarda, então não há salto de pose quando um golpe acaba.
- impacto em ~0,09 s (o servidor dá o dano quando o pedido chega); a Rajada bate a cada 0,2 s (Balance/Abilities) e
  aqui soca a cada 0,1 s (um soco "extra" entre dois golpes de verdade), com o golpe grande no último.
- poses que só seguram a hierarquia (HumanoidRootPart, LowerTorso fora do chute) vão com Weight 0: não mexem na junta.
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
# Atenção: no Roblox o "In" e o "Out" das poses são o CONTRÁRIO do TweenService.
ACELERA, FREIA, SUAVE = 1, 0, 2  # Out = começa devagar e acaba rápido; In = começa rápido e freia; InOut

# ---------------------------------------------------------------------------------------------------------- poses
UPPER = ["UpperTorso", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm",
         "LeftHand"]
LEGS = ["RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"]

GUARD = {
    "UpperTorso": (0, 0, 0),
    "Head": (0, 0, 0),
    "RightUpperArm": (65, 0, -25),
    "RightLowerArm": (105, 0, 0),
    "RightHand": (0, 0, 0),
    "LeftUpperArm": (55, 0, 25),
    "LeftLowerArm": (110, 0, 0),
    "LeftHand": (0, 0, 0),
}
STAND = {"LowerTorso": (0, 0, 0), **{name: (0, 0, 0) for name in LEGS}}

# Braço esticado no centro da frente (conferido na conta: com a cintura girada, o punho cai na linha do meio).
JAB_L = {"LeftUpperArm": (90, 0, 6), "LeftLowerArm": (6, 0, 0)}
CROSS_R = {"RightUpperArm": (90, 0, -3), "RightLowerArm": (4, 0, 0)}
TUCK_R = {"RightUpperArm": (70, 0, -30), "RightLowerArm": (112, 0, 0)}  # guarda mais fechada do braço parado
TUCK_L = {"LeftUpperArm": (48, 0, 30), "LeftLowerArm": (118, 0, 0)}


def pose(*parts, **changes):
    """Junta poses (a última ganha) e troca peças soltas: pose(GUARD, JAB_L, UpperTorso=(...))."""
    result = {}
    for part in parts:
        result.update(part)
    result.update(changes)
    return result


def key(t, p, ease=LINEAR, direction=SUAVE):
    return {"t": t, "pose": p, "ease": ease, "dir": direction}


# ------------------------------------------------------------------------------------------------------ animações
def guarda():
    breathe = pose(GUARD, UpperTorso=(-2, 0, 0), RightUpperArm=(63, 0, -25), LeftUpperArm=(53, 0, 25))
    return {
        "loop": True,
        "priority": ACTION,
        "keys": [key(0, GUARD, CUBIC), key(0.8, breathe, CUBIC), key(1.6, GUARD)],
    }


def combo1():
    """Jab de esquerda."""
    load = pose(GUARD, UpperTorso=(0, 8, 0), Head=(0, -6, 0), LeftUpperArm=(48, 0, 22), LeftLowerArm=(122, 0, 0))
    hit = pose(GUARD, TUCK_R, JAB_L, UpperTorso=(-5, -22, 0), Head=(4, 18, 0))
    hold = pose(hit, UpperTorso=(-5, -24, 0), LeftUpperArm=(91, 0, 6), LeftLowerArm=(4, 0, 0))
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, GUARD), key(0.04, load, CUBIC, ACELERA), key(0.09, hit), key(0.15, hold, CUBIC),
                 key(0.34, GUARD)],
    }


def combo2():
    """Direto de direita."""
    load = pose(GUARD, UpperTorso=(0, -8, 0), Head=(0, 6, 0), RightUpperArm=(52, 0, -20),
                RightLowerArm=(124, 0, 0))
    hit = pose(GUARD, TUCK_L, CROSS_R, UpperTorso=(-7, 30, 0), Head=(5, -26, 0))
    hold = pose(hit, UpperTorso=(-7, 32, 0), RightUpperArm=(91, 0, -3), RightLowerArm=(3, 0, 0))
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, GUARD), key(0.04, load, CUBIC, ACELERA), key(0.09, hit), key(0.15, hold, CUBIC),
                 key(0.34, GUARD)],
    }


def combo3():
    """Finalizador: gancho de baixo para cima (uppercut) de esquerda, abaixando antes e subindo no golpe."""
    load = pose(GUARD, TUCK_R, UpperTorso=(-14, 18, 0), Head=(12, -14, 0), LeftUpperArm=(15, 0, 12),
                LeftLowerArm=(95, 0, 0))
    hit = pose(GUARD, TUCK_R, UpperTorso=(8, -20, 0), Head=(-6, 16, 0), LeftUpperArm=(128, 0, 14),
               LeftLowerArm=(62, 0, 0))
    hold = pose(hit, UpperTorso=(9, -22, 0), LeftUpperArm=(132, 0, 14), LeftLowerArm=(58, 0, 0))
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, GUARD), key(0.06, load, CUBIC, ACELERA), key(0.12, hit), key(0.22, hold, CUBIC),
                 key(0.56, GUARD)],
    }


def palma():
    """Palma de Ferro: direto pesado de direita, com o braço puxado lá atrás e o corpo todo indo junto."""
    load = pose(GUARD, UpperTorso=(6, -34, 0), Head=(-4, 28, 0), RightUpperArm=(-20, 0, -10),
                RightLowerArm=(115, 0, 0), LeftUpperArm=(80, 0, 12), LeftLowerArm=(25, 0, 0))
    hit = pose(GUARD, CROSS_R, UpperTorso=(-16, 40, 0), Head=(14, -32, 0), RightUpperArm=(92, 0, -4),
               RightLowerArm=(0, 0, 0), LeftUpperArm=(-20, 0, 14), LeftLowerArm=(115, 0, 0))
    hold = pose(hit, UpperTorso=(-17, 42, 0), RightUpperArm=(93, 0, -4))
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, GUARD, CUBIC, FREIA), key(0.07, load, CUBIC, ACELERA), key(0.13, hit), key(0.24, hold, CUBIC),
                 key(0.52, GUARD)],
    }


def chute():
    """Chute Giratório: uma volta inteira para a esquerda com a perna direita esticada para o lado."""
    arms = {"RightUpperArm": (20, 0, 55), "RightLowerArm": (40, 0, 0), "LeftUpperArm": (20, 0, -55),
            "LeftLowerArm": (40, 0, 0)}
    leg_out = {"RightUpperLeg": (0, 0, 85), "RightLowerLeg": (-5, 0, 0), "LeftUpperLeg": (0, 0, -6),
               "LeftLowerLeg": (-10, 0, 0)}
    chamber = {"RightUpperLeg": (55, 0, 25), "RightLowerLeg": (-85, 0, 0)}

    def spin(angle, legs, tilt=10):
        return pose(GUARD, STAND, arms, legs, LowerTorso=(0, angle, tilt), UpperTorso=(0, 0, 4))

    # a volta em passos de até 90°: a interpolação entre duas poses pega o caminho mais curto
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [
            key(0, pose(GUARD, STAND)),
            key(0.06, spin(30, chamber, 6)),
            key(0.14, spin(120, leg_out)),
            key(0.22, spin(210, leg_out)),
            key(0.30, spin(300, leg_out)),
            key(0.36, spin(360, chamber, 4), CUBIC),
            key(0.50, pose(GUARD, STAND)),
        ],
    }


def rajada():
    """Rajada de Cem Punhos: socos alternados a cada 0,1 s (o servidor bate a cada 0,2 s) e o direto grande no 8º."""
    keys = [key(0, GUARD)]
    t = 0.05
    n = 0
    while t < 1.26:
        lift = (0, 6, -4, 3)[n % 4]  # altura variada: parece mais rápido e menos robótico
        if n % 2 == 0:
            p = pose(GUARD, UpperTorso=(-6, -14, 0), Head=(2, 12, 0), LeftUpperArm=(88 + lift, 0, 6),
                     LeftLowerArm=(8, 0, 0), RightUpperArm=(62, 0, -28), RightLowerArm=(112, 0, 0))
        else:
            p = pose(GUARD, UpperTorso=(-6, 14, 0), Head=(2, -12, 0), RightUpperArm=(88 + lift, 0, -3),
                     RightLowerArm=(8, 0, 0), LeftUpperArm=(55, 0, 25), LeftLowerArm=(112, 0, 0))
        keys.append(key(round(t, 3), p))
        t += 0.1
        n += 1
    big = palma()["keys"]
    keys.append(key(1.33, big[1]["pose"], CUBIC, ACELERA))  # puxa a direita lá atrás
    keys.append(key(1.42, big[2]["pose"]))  # último golpe (o que empurra)
    keys.append(key(1.55, big[3]["pose"], CUBIC))
    keys.append(key(1.8, GUARD))
    return {"loop": False, "priority": ACTION2, "keys": keys}


def foco():
    """Foco Interior: junta os punhos na frente do peito de cabeça baixa e abre o peito com os braços para baixo."""
    together = pose(GUARD, UpperTorso=(-6, 0, 0), Head=(-14, 0, 0), RightUpperArm=(40, 0, -42),
                    RightLowerArm=(100, 0, 0), LeftUpperArm=(40, 0, 42), LeftLowerArm=(100, 0, 0))
    squeeze = pose(together, UpperTorso=(-8, 0, 0), RightUpperArm=(42, 0, -44), LeftUpperArm=(42, 0, 44))
    flex = pose(GUARD, UpperTorso=(8, 0, 0), Head=(6, 0, 0), RightUpperArm=(-8, 0, 30), RightLowerArm=(70, 0, 0),
                LeftUpperArm=(-8, 0, -30), LeftLowerArm=(70, 0, 0))
    return {
        "loop": False,
        "priority": ACTION2,
        "keys": [key(0, GUARD, CUBIC), key(0.12, together), key(0.4, squeeze, CUBIC, ACELERA), key(0.52, flex, CUBIC),
                 key(0.75, GUARD)],
    }


ANIMATIONS = {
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
        w.lines.append("\t\t</Item>")
    w.lines.append("\t</Item>")
    w.lines.append("</roblox>")
    return "\n".join(w.lines) + "\n"


def main():
    args = sys.argv[1:]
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
        print(f"{path}  {len(anim['keys'])} quadros, {length:.2f} s")


if __name__ == "__main__":
    main()
