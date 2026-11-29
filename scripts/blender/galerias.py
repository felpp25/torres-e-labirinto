"""Peças das GALERIAS ALTAS (Lobby 1, nas saliências de rocha a 36 de altura; BRIEFING-LOBBY1, fase 6). Decisões do
designer de 29/11: casas partidas de Áuren (algumas com interior e porta que qualquer um abre; as outras em ruína),
ponte de corda entre as saliências do norte, Braseiros de Áuren que acendem, mirantes com assento e escadas de
madeira até casas mais altas.

Roda DENTRO do Blender (MCP for Blender):
    import sys, importlib
    sys.path.insert(0, r"<projeto>\\scripts\\blender")
    import galerias as GA; importlib.reload(GA)
    GA.build_all(); GA.export()

Malhas <Modelo>_<Papel>; espaço do Roblox, base em y = 0, FRENTE = -z (a porta das casas fica na frente). O
scripts/lobby1-galerias.luau põe material e cor pelo papel. Peças:
- Casa (inteira: paredes de pedra lavrada em fiadas desencontradas, telhado de lascas de ardósia com alguns buracos,
  porta de tábuas separada no papel Porta, com a dobradiça em x = -DOOR_W / 2), CasaRuinaA (sem telhado, paredes
  quebradas), CasaRuinaB (idem, com a porta entupida de entulho);
- Cama, Mesa, Banquinho (o interior); Braseiro (pedestal, bacia de metal e a brasa "Luz");
- Ponte (tábuas e cordas, de x = -PONTE_L / 2 a +PONTE_L / 2, barriga de PONTE_SAG no meio);
- Escada (degraus de madeira de 0 até ESCADA_H, subindo para -z), Plataforma (bloco de pedra de PLATAFORMA_H).
"""

from __future__ import annotations

import json
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import acampamento as AC  # noqa: E402
import lobby1_blender as LB  # noqa: E402
from mathutils import Matrix  # noqa: E402

P = LB.load_generator("lobby1-pedras.py", "pedras")

OUT_DIR = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "galerias")
OUT = os.path.join(OUT_DIR, "GaleriasLobby1.glb")
OUT_JSON = os.path.join(OUT_DIR, "GaleriasLobby1.json")

CASA_W, CASA_D, CASA_H, WALL_T = 12.0, 10.0, 7.0, 1.0
DOOR_W, DOOR_H = 3.0, 5.0
ROOF_RISE = 3.4
PONTE_L, PONTE_SAG, PONTE_W = 164.0, 6.0, 4.0
ESCADA_H, PLATAFORMA_H = 8.0, 8.0


# ---------------------------------------------------------------- paredes de pedra lavrada


def wall(rng, origin, direction: float, length: float, heights: list, openings: list, top=None) -> list:
    """Parede de blocos em fiadas desencontradas ao longo de `direction` (giro em y), começando em `origin`.
    openings: (a, b, y0, y1) no eixo da parede (vãos de porta e janela). top(t) = altura máxima no ponto t
    (paredes quebradas das ruínas)."""
    c, s = math.cos(direction), math.sin(direction)
    tris = []
    y = 0.0
    for k, h in enumerate(heights):
        t = 0.0 if k % 2 == 0 else -rng.uniform(0.5, 1.0)
        while t < length:
            size = rng.uniform(1.3, 2.4)
            a, b = max(t, 0.0), min(t + size, length)
            t += size
            pieces = [(a, b)]
            for oa, ob, oy0, oy1 in openings:
                if y + h > oy0 + 0.05 and y < oy1 - 0.05:
                    cut = []
                    for pa, pb in pieces:
                        if pb <= oa or pa >= ob:
                            cut.append((pa, pb))
                        else:
                            if pa < oa:
                                cut.append((pa, oa))
                            if pb > ob:
                                cut.append((ob, pb))
                    pieces = cut
            for pa, pb in pieces:
                if pb - pa < 0.35:
                    continue
                mid = (pa + pb) / 2
                if top is not None and y + h * 0.5 > top(mid):
                    continue
                cx = origin[0] + c * mid
                cz = origin[2] - s * mid
                tris += P.block(rng, (cx, y + h / 2, cz), (pb - pa - 0.05, h - 0.04, WALL_T), seg=(1, 1, 1),
                                noise=0.05, chamfer=0.09, chips=1, chip_depth=0.1, yaw=direction)
        y += h
    return tris


def courses(rng, total: float) -> list:
    hs, y = [], 0.0
    while y < total - 0.3:
        h = min(rng.uniform(0.9, 1.25), total - y)
        hs.append(h)
        y += h
    return hs


def casa(seed: int, ruin: bool, blocked: bool) -> dict:
    rng = random.Random(seed)
    W, D, H, T = CASA_W, CASA_D, CASA_H, WALL_T
    hw, hd = W / 2, D / 2
    door = (hw - DOOR_W / 2, hw + DOOR_W / 2, 0.0, DOOR_H)
    window_front = (hw + 2.6, hw + 4.2, 3.0, 4.6)
    window_side = (hd - 0.8 - T, hd + 0.8 - T, 3.0, 4.6)
    hs = courses(rng, H)

    def broken(scale: float):
        phase = rng.uniform(0, 10)
        return lambda t: H * (0.3 + 0.55 * (0.5 + 0.5 * math.sin(t * 0.55 + phase)) * scale) + rng.uniform(-0.4, 0.4)

    top_f = broken(1.0) if ruin else None
    top_b = broken(1.2) if ruin else None
    top_l = broken(0.9) if ruin else None
    top_r = broken(1.1) if ruin else None
    pedra = []
    # frente (-z) e fundo (+z): de x = -hw a +hw; laterais entre elas
    pedra += wall(rng, (-hw, 0, -hd + T / 2), 0.0, W, hs, [door, window_front], top_f)
    pedra += wall(rng, (-hw, 0, hd - T / 2), 0.0, W, hs, [], top_b)
    pedra += wall(rng, (-hw + T / 2, 0, -hd + T), -math.pi / 2, D - 2 * T, hs, [window_side], top_l)
    pedra += wall(rng, (hw - T / 2, 0, -hd + T), -math.pi / 2, D - 2 * T, hs, [], top_r)
    # verga da porta e piso de lajes
    if not ruin or top_f(hw) > DOOR_H + 0.5:
        pedra += P.block(rng, (0, DOOR_H + 0.35, -hd + T / 2), (DOOR_W + 1.4, 0.7, T + 0.15), seg=(2, 1, 1),
                         noise=0.05, chamfer=0.1, chips=1, chip_depth=0.12)
    for ix in range(-2, 3):
        for iz in range(-2, 2):
            pedra += P.block(rng, (ix * 2.0 + rng.uniform(-0.05, 0.05), 0.08, iz * 2.0 + 1.0), (1.95, 0.16, 1.95),
                             seg=(1, 1, 1), noise=0.03, chamfer=0.06, chips=0, flat_bottom=True)
    madeira, telha, porta, entulho = [], [], [], []
    if not ruin:
        # empenas: triângulos de pedra nas paredes laterais (a cumeeira corre ao longo de x; o telhado cai para a
        # frente e para o fundo)
        y = H
        rows = courses(rng, ROOF_RISE)
        for h in rows:
            half = hd * (1 - (y + h / 2 - H) / ROOF_RISE)
            if half > 0.6:
                for xx in (-hw + T / 2, hw - T / 2):
                    pedra += [tuple((p[0], p[1] + y, p[2]) for p in t)
                              for t in wall(rng, (xx, 0, -half), -math.pi / 2, 2 * half, [h], [])]
            y += h
        # telhado: cumeeira e caibros de madeira, lascas de ardósia em fileiras (alguns buracos: a casa é velha)
        eave = 0.8
        ridge_y = H + ROOF_RISE + 0.35
        s_, c_ = AC.tube(rng, [(-hw - eave, ridge_y, 0), (0, ridge_y + 0.05, 0), (hw + eave, ridge_y, 0)], 0.25, 6,
                         0.05)
        madeira += s_ + c_
        slope = math.atan2(ROOF_RISE, hd + eave)
        run = math.hypot(ROOF_RISE, hd + eave)
        for side in (-1, 1):
            for xr in (-hw + 0.3, -hw / 3, hw / 3, hw - 0.3):
                p0 = (xr, H - 0.1, side * (hd + eave))
                p1 = (xr, ridge_y - 0.1, 0.0)
                s_, c_ = AC.tube(rng, [p0, p1], 0.16, 5, 0.05)
                madeira += s_ + c_
            nrow = int(run / 0.9)
            for r in range(nrow):
                d = (r + 0.5) / nrow
                zc = side * (hd + eave) * (1 - d)
                yc = H + 0.15 + ROOF_RISE * d
                ncol = int((W + 2 * eave) / 1.5)
                for col in range(ncol):
                    if rng.random() < 0.06:
                        continue  # lasca faltando
                    xc = -hw - eave + (col + 0.5 + (0.5 if r % 2 else 0)) * (W + 2 * eave) / ncol
                    if abs(xc) > hw + eave:
                        continue
                    m = Matrix.Rotation(side * slope, 3, (1, 0, 0)) @ Matrix.Rotation(rng.uniform(-0.05, 0.05), 3,
                                                                                      (0, 1, 0))
                    slab = P.block(rng, (0, 0, 0), (1.5 + rng.uniform(-0.1, 0.1), 0.16, 1.15), seg=(1, 1, 1),
                                   noise=0.03, chamfer=0.05, chips=0, flat_bottom=False)
                    telha += AC.transform(slab, m, (xc, yc + 0.2, zc))
        # porta de tábuas (dobradiça em x = -DOOR_W / 2, no meio da parede da frente)
        for i in range(5):
            w = DOOR_W / 5
            x = -DOOR_W / 2 + w * (i + 0.5)
            porta += AC.plank(rng, (x, DOOR_H / 2 - 0.05, -hd + T / 2), (w + 0.04, DOOR_H - 0.12, 0.26), chips=0)
        for yb in (1.0, DOOR_H - 1.0):
            porta += AC.plank(rng, (0, yb, -hd + T / 2 - 0.15), (DOOR_W - 0.2, 0.3, 0.1), chips=0)
    else:
        # vigas caídas e entulho
        for _ in range(2):
            a = rng.uniform(-1, 1)
            s_, c_ = AC.tube(rng, [(rng.uniform(-hw + 2, hw - 2), 0.3, rng.uniform(-2, 3)),
                                   (rng.uniform(-hw + 2, hw - 2), rng.uniform(0.3, 2.5), rng.uniform(-2, 3) + a)],
                             0.2, 5, 0.06)
            madeira += s_ + c_
        piles = [(0.0, -hd + T / 2, 2.4)] if blocked else []
        piles += [(rng.uniform(-3, 3), rng.uniform(-2, 3), 1.6), (rng.uniform(-3, 3), rng.uniform(-2, 3), 1.2)]
        for px, pz, size in piles:
            for _ in range(int(size * 7)):
                r = rng.uniform(0, size)
                a = rng.uniform(0, math.tau)
                hb = size * (1 - r / size) * rng.uniform(0.6, 1.0)
                entulho += P.block(rng, (px + math.cos(a) * r, max(0.25, hb * 0.6), pz + math.sin(a) * r * 0.7),
                                   (rng.uniform(0.5, 1.1), rng.uniform(0.4, 0.8), rng.uniform(0.5, 1.0)),
                                   seg=(1, 1, 1), noise=0.06, chamfer=0.1, chips=1, chip_depth=0.1,
                                   yaw=rng.uniform(0, 3))
    out = {"Pedra": pedra}
    if madeira:
        out["Madeira"] = madeira
    if telha:
        out["Telha"] = telha
    if porta:
        out["Porta"] = porta
    if entulho:
        out["Entulho"] = entulho
    return out


# ---------------------------------------------------------------- interior


def cama() -> dict:
    rng = random.Random(9411)
    madeira = []
    for x in (-1.2, 1.2):
        madeira += AC.plank(rng, (x, 0.75, 0), (0.25, 0.3, 4.6), chips=0)
        for z in (-2.2, 2.2):
            madeira += AC.plank(rng, (x, 0.45, z), (0.3, 0.9, 0.3), chips=0)
    madeira += AC.plank(rng, (0, 1.4, 2.25), (2.7, 1.2, 0.2), chips=0)  # cabeceira
    palha = P.block(rng, (0, 1.05, 0), (2.3, 0.4, 4.3), seg=(2, 1, 3), noise=0.08, chamfer=0.18, chips=0)
    manta = P.block(rng, (0, 1.32, -0.7), (2.4, 0.14, 2.6), seg=(2, 1, 2), noise=0.05, chamfer=0.08, chips=0)
    return {"Madeira": madeira, "Palha": palha, "Manta": manta}


def mesa() -> dict:
    rng = random.Random(9421)
    madeira = AC.plank(rng, (0, 2.9, 0), (3.6, 0.22, 2.2))
    for x in (-1.5, 1.5):
        for z in (-0.8, 0.8):
            madeira += AC.plank(rng, (x, 1.4, z), (0.25, 2.8, 0.25), chips=0)
    return {"Madeira": madeira}


def banquinho() -> dict:
    rng = random.Random(9431)
    s, c = AC.tube(rng, [(0, 1.3, 0), (0, 1.55, 0)], 0.6, 8, 0.05)
    madeira = s + c
    for k in range(3):
        a = k * math.tau / 3
        s, c = AC.tube(rng, [(math.cos(a) * 0.5, 0, math.sin(a) * 0.5), (math.cos(a) * 0.3, 1.35, math.sin(a) * 0.3)],
                       0.08, 4, 0.05)
        madeira += s + c
    return {"Madeira": madeira}


# ---------------------------------------------------------------- Braseiro de Áuren


def braseiro() -> dict:
    rng = random.Random(9441)
    pedra = P.block(rng, (0, 1.2, 0), (1.6, 2.4, 1.6), seg=(1, 2, 1), noise=0.06, chamfer=0.12, chips=2,
                    chip_depth=0.15, taper=0.25)
    pedra += P.block(rng, (0, 0.2, 0), (2.2, 0.4, 2.2), seg=(1, 1, 1), noise=0.05, chamfer=0.1, chips=1)
    s, c = AC.tube(rng, [(0, 2.35, 0), (0, 2.7, 0), (0, 3.2, 0), (0, 3.35, 0)], [0.7, 1.15, 1.35, 1.4], 10, 0.03)
    metal = s + c
    s, c = AC.tube(rng, [(0, 2.9, 0), (0, 3.25, 0), (0, 3.4, 0)], [1.15, 0.9, 0.3], 9, 0.15)
    return {"Pedra": pedra, "Metal": metal, "Brasa": s + c}


# ---------------------------------------------------------------- ponte de corda


def ponte() -> dict:
    rng = random.Random(9451)
    L, sag, w = PONTE_L, PONTE_SAG, PONTE_W

    def y_at(x: float, s: float = sag) -> float:
        return -s * (1 - (2 * x / L) ** 2)

    madeira, corda = [], []
    n = int(L / 1.3)
    for i in range(n + 1):
        x = -L / 2 + i * L / n
        if rng.random() < 0.03 and 4 < i < n - 4:
            continue  # tábua faltando
        slope = math.atan(sag * 8 * x / (L * L))
        m = Matrix.Rotation(-slope, 3, (0, 0, 1)) @ Matrix.Rotation(rng.uniform(-0.04, 0.04), 3, (0, 1, 0))
        madeira += AC.plank(rng, (x, y_at(x) - 0.08, 0), (1.05, 0.16, w + rng.uniform(-0.2, 0.2)), m, chips=0)
    # postes nas pontas
    for xe in (-L / 2, L / 2):
        for z in (-w / 2 - 0.3, w / 2 + 0.3):
            s, c = AC.tube(rng, [(xe, -1.0, z), (xe, 2.0, z), (xe + rng.uniform(-0.1, 0.1), 4.2, z)], 0.3, 6, 0.08)
            madeira += s + c
    # cordas: duas no chão (segurando as tábuas) e dois corrimões, com pendurais
    segs = 40
    for z in (-w / 2 - 0.1, w / 2 + 0.1):
        for base, s_ in ((0.05, sag), (3.4, sag * 0.8)):
            path = [(-L / 2 + k * L / segs, base + y_at(-L / 2 + k * L / segs, s_), z) for k in range(segs + 1)]
            s, c = AC.tube(rng, path, 0.07, 5)
            corda += s + c
        for k in range(1, segs, 2):
            x = -L / 2 + k * L / segs
            s, c = AC.tube(rng, [(x, y_at(x) + 0.05, z), (x, 3.4 + y_at(x, sag * 0.8), z)], 0.04, 4)
            corda += s + c
    return {"Madeira": madeira, "Corda": corda}


# ---------------------------------------------------------------- escada e plataforma


def escada() -> dict:
    rng = random.Random(9461)
    steps = 11
    run = ESCADA_H * 1.25
    madeira = []
    for i in range(steps):
        t = (i + 0.5) / steps
        madeira += AC.plank(rng, (0, ESCADA_H * (i + 1) / steps - 0.1, -run * t), (3.2, 0.2, run / steps + 0.15))
    for x in (-1.75, 1.75):  # banzos inclinados
        ang = math.atan2(ESCADA_H, run)
        m = Matrix.Rotation(ang, 3, (1, 0, 0))
        madeira += AC.plank(rng, (x, ESCADA_H / 2 - 0.3, -run / 2), (0.25, 0.6, math.hypot(ESCADA_H, run)), m,
                            chips=0)
        for t in (0.0, 0.5, 1.0):  # postes do corrimão
            s, c = AC.tube(rng, [(x, ESCADA_H * t, -run * t), (x, ESCADA_H * t + 3.2, -run * t)], 0.14, 5, 0.06)
            madeira += s + c
    corda = []
    for x in (-1.75, 1.75):
        s, c = AC.tube(rng, [(x, 3.1, 0), (x, ESCADA_H / 2 + 3.0, -run / 2), (x, ESCADA_H + 3.1, -run)], 0.06, 5)
        corda += s + c
    return {"Madeira": madeira, "Corda": corda}


def plataforma() -> dict:
    rng = random.Random(9471)
    pedra = P.block(rng, (0, PLATAFORMA_H / 2 - 1, 0), (18, PLATAFORMA_H + 2, 15), seg=(5, 3, 4), noise=0.3,
                    chamfer=0.6, chips=6, chip_depth=0.8, top_noise=0.05, taper=-0.08)
    return {"Pedra": pedra}


MODELS = {
    "Casa": lambda: casa(9301, False, False),
    "CasaRuinaA": lambda: casa(9302, True, False),
    "CasaRuinaB": lambda: casa(9303, True, True),
    "Cama": cama,
    "Mesa": mesa,
    "Banquinho": banquinho,
    "Braseiro": braseiro,
    "Ponte": ponte,
    "Escada": escada,
    "Plataforma": plataforma,
}
COLORS = {
    "Pedra": (150, 140, 160), "Madeira": (110, 76, 52), "Telha": (70, 66, 82), "Porta": (95, 64, 44),
    "Entulho": (130, 120, 140), "Palha": (190, 160, 90), "Manta": (120, 58, 50), "Metal": (60, 56, 60),
    "Brasa": (255, 110, 40), "Corda": (168, 140, 96),
}

objects: list = []


def build_all() -> dict:
    col = LB.collection("Galerias")
    objects.clear()
    report = {}
    for name, fn in MODELS.items():
        total = 0
        for role, tris in fn().items():
            ob = LB.tris_object(f"{name}_{role}", tris, col, LB.material(f"GA_{role}", COLORS[role]))
            objects.append(ob)
            total += LB.triangles(ob)
        report[name] = total
    return report


def preview_layout() -> None:
    offsets = {"Casa": -30, "CasaRuinaA": -15, "CasaRuinaB": 0, "Cama": 10, "Mesa": 14, "Banquinho": 18,
               "Braseiro": 22, "Escada": 28, "Plataforma": 45, "Ponte": 0}
    for ob in objects:
        name = ob.name.split("_")[0]
        ob.location = LB.rb(offsets[name], 0, 40 if name == "Ponte" else 0)


def export() -> dict:
    for ob in objects:
        ob.location = (0, 0, 0)
    boxes = LB.export_glb(objects, OUT)
    with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(boxes, fh, indent=1, ensure_ascii=False)
    return boxes
