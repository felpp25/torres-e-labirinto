"""Peças do LAGO ESPELHADO (Lobby 1, nordeste; BRIEFING-LOBBY1, fase 6). Decisões do designer de 29/11: água com
brilho vindo do fundo (drusas de cristal submersas), Poço de Calor só visual, pedras para sentar (as do Acampamento),
plantas que brilham e vaga-lumes; cascata e lago "bem realistas" (a cascata é de Beams e partículas no
scripts/lobby1-lago.luau, com as texturas do scripts/lobby1-lago-texturas.py).

Roda DENTRO do Blender (MCP for Blender):
    import sys, importlib
    sys.path.insert(0, r"<projeto>\\scripts\\blender")
    import lago as LG; importlib.reload(LG)
    LG.build_all(); LG.export()

Malhas <Modelo>_<Papel> (o .luau põe material e cor pelo papel); espaço do Roblox, base em y = 0:
- Drusa1..3: tufos de cristal em 3 tons por face (Clara/Media/Escura, como os do Coração do Abismo);
- BrotoLume: hastes finas com bulbos que brilham (Haste, Bulbo);
- CogumeloLume: cogumelos com chapéu que brilha (Pe, Chapeu);
- PocoDeCalor: borda de pedra lascada, lava e placas de crosta boiando (Pedra, Lava, Crosta).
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

import acampamento as AC  # noqa: E402  (tube, transform, rot, oriented)
import lobby1_blender as LB  # noqa: E402

P = LB.load_generator("lobby1-pedras.py", "pedras")
CR = LB.load_generator("lobby1-cristais.py", "cristais")

OUT_DIR = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "lago")
OUT = os.path.join(OUT_DIR, "LagoLobby1.glb")
OUT_JSON = os.path.join(OUT_DIR, "LagoLobby1.json")
POCO_R = 4.0  # raio da lava do Poço de Calor


def drusa(seed: int, size: float) -> dict:
    rng = random.Random(seed)
    tris = CR.crystal(rng, (0.0, -0.3, 0.0), (0.05, 1.0, 0.03), 0.45 * size, 3.0 * size, sides=6, tip=0.3)
    count = rng.randint(4, 7)
    for n in range(count):
        a = n * math.tau / count + rng.uniform(-0.3, 0.3)
        d = rng.uniform(0.4, 0.9) * size
        base = (math.cos(a) * d, -0.2, math.sin(a) * d)
        tris += CR.crystal(rng, base, CR.tilted(rng, a, rng.uniform(0.3, 0.8)), rng.uniform(0.18, 0.32) * size,
                           rng.uniform(0.9, 2.0) * size, sides=rng.choice([5, 6]), tip=0.32)
    clara, media, escura = CR.tones(tris)
    return {"Clara": clara, "Media": media, "Escura": escura}


def broto() -> dict:
    rng = random.Random(9701)
    haste, bulbo = [], []
    for n in range(7):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.0, 0.5)
        h = rng.uniform(0.9, 2.2)
        lean = rng.uniform(0.15, 0.5)
        x0, z0 = math.cos(a) * d, math.sin(a) * d
        path = []
        for k in range(5):
            t = k / 4
            bend = lean * t * t * h
            path.append((x0 + math.cos(a) * bend, h * t, z0 + math.sin(a) * bend))
        s, c = AC.tube(rng, path, [0.06, 0.05, 0.045, 0.04, 0.035], 4, 0.1)
        haste += s + c
        tip = path[-1]
        r = rng.uniform(0.14, 0.22)
        s, c = AC.tube(rng, [(tip[0], tip[1] - 0.05, tip[2]), (tip[0], tip[1] + r * 0.9, tip[2]),
                             (tip[0], tip[1] + r * 2.0, tip[2])], [r * 0.5, r, 0.02], 6, 0.12)
        bulbo += s + c
    return {"Haste": haste, "Bulbo": bulbo}


def cogumelo() -> dict:
    rng = random.Random(9801)
    pe, chapeu = [], []
    for n in range(5):
        a = rng.uniform(0, math.tau)
        d = 0.0 if n == 0 else rng.uniform(0.5, 1.0)
        size = 1.0 if n == 0 else rng.uniform(0.45, 0.8)
        x0, z0 = math.cos(a) * d, math.sin(a) * d
        h = 1.1 * size
        lean = rng.uniform(-0.12, 0.12)
        top = (x0 + lean, h, z0 + lean * 0.5)
        s, c = AC.tube(rng, [(x0, -0.1, z0), ((x0 + top[0]) / 2, h / 2, (z0 + top[2]) / 2), top],
                       [0.16 * size, 0.12 * size, 0.11 * size], 6, 0.08)
        pe += s + c
        r = 0.55 * size
        s, c = AC.tube(rng, [(top[0], h - 0.1 * size, top[2]), (top[0], h + 0.12 * size, top[2]),
                             (top[0], h + 0.3 * size, top[2])], [r, r * 0.8, 0.04], 9, 0.1)
        chapeu += s + c
    return {"Pe": pe, "Chapeu": chapeu}


def poco() -> dict:
    rng = random.Random(9901)
    pedra = []
    n = 14
    for i in range(n):
        a = math.tau * i / n + rng.uniform(-0.06, 0.06)
        r = POCO_R + 0.8 + rng.uniform(-0.1, 0.3)
        size = (rng.uniform(1.6, 2.3), rng.uniform(0.9, 1.6), rng.uniform(1.3, 1.8))
        pedra += P.block(rng, (math.cos(a) * r, size[1] / 2 - 0.2, math.sin(a) * r), size, seg=(1, 1, 1),
                         noise=0.1, chamfer=0.2, chips=1, chip_depth=0.2, yaw=-a + math.pi / 2)
        if rng.random() < 0.35:  # uma pedra por cima, aqui e ali
            s2 = (size[0] * 0.6, size[1] * 0.6, size[2] * 0.6)
            pedra += P.block(rng, (math.cos(a) * (r + 0.4), size[1] + s2[1] / 2 - 0.35, math.sin(a) * (r + 0.4)), s2,
                             seg=(1, 1, 1), noise=0.08, chamfer=0.15, chips=1, chip_depth=0.15, yaw=rng.uniform(0, 3))
    # a lava: disco de borda irregular e superfície levemente ondulada
    lava = []
    seg = 28
    rim = [(POCO_R * (1 + rng.uniform(-0.06, 0.06)), math.tau * k / seg) for k in range(seg)]
    center = (0.0, 0.32, 0.0)
    mid = [(math.cos(a) * r * 0.55, 0.3 + rng.uniform(-0.05, 0.05), math.sin(a) * r * 0.55) for r, a in rim]
    edge = [(math.cos(a) * r, 0.22, math.sin(a) * r) for r, a in rim]
    below = (0.0, -1.0, 0.0)
    for k in range(seg):
        j = (k + 1) % seg
        lava.append(AC.oriented(center, mid[k], mid[j], below))
        lava.append(AC.oriented(mid[k], edge[k], edge[j], below))
        lava.append(AC.oriented(mid[k], edge[j], mid[j], below))
    # placas de crosta escura boiando na lava
    crosta = []
    for _ in range(6):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.6, POCO_R - 1.0)
        w = rng.uniform(0.8, 1.6)
        crosta += P.block(rng, (math.cos(a) * d, 0.36, math.sin(a) * d), (w, 0.16, w * rng.uniform(0.6, 1.0)),
                          seg=(1, 1, 1), noise=0.06, chamfer=0.12, chips=1, chip_depth=0.08, yaw=rng.uniform(0, 3),
                          flat_bottom=False)
    return {"Pedra": pedra, "Lava": lava, "Crosta": crosta}


MODELS = {
    "Drusa1": lambda: drusa(9601, 1.0),
    "Drusa2": lambda: drusa(9602, 1.4),
    "Drusa3": lambda: drusa(9603, 0.75),
    "BrotoLume": broto,
    "CogumeloLume": cogumelo,
    "PocoDeCalor": poco,
}
COLORS = {  # só para ver no Blender
    "Clara": (150, 240, 245), "Media": (60, 190, 210), "Escura": (20, 80, 100), "Haste": (60, 110, 90),
    "Bulbo": (120, 250, 230), "Pe": (190, 200, 205), "Chapeu": (90, 220, 240), "Pedra": (80, 72, 88),
    "Lava": (255, 120, 30), "Crosta": (40, 30, 30),
}

objects: list = []


def build_all() -> dict:
    col = LB.collection("Lago")
    objects.clear()
    report = {}
    for name, fn in MODELS.items():
        total = 0
        for role, tris in fn().items():
            ob = LB.tris_object(f"{name}_{role}", tris, col, LB.material(f"LG_{role}", COLORS[role]))
            objects.append(ob)
            total += LB.triangles(ob)
        report[name] = total
    return report


def preview_layout() -> None:
    offsets = {"Drusa1": -12, "Drusa2": -7, "Drusa3": -3, "BrotoLume": 0, "CogumeloLume": 3, "PocoDeCalor": 10}
    for ob in objects:
        ob.location = LB.rb(offsets[ob.name.split("_")[0]], 0, 0)


def export() -> dict:
    for ob in objects:
        ob.location = (0, 0, 0)
    boxes = LB.export_glb(objects, OUT)
    with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(boxes, fh, indent=1, ensure_ascii=False)
    return boxes
