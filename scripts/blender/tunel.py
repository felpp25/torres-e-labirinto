"""Peças do TÚNEL DOS ECOS (Lobby 1: passagem secreta atrás da Cascata do Abismo até o Arquivo Soterrado; BRIEFING-LOBBY1,
fase 6). Decisões do designer de 29/11: Parede dos Nomes (os poceiros que a terra guardou, com o Tomé da Tábua 4),
saída no Arquivo por uma estante que gira, cristais que acendem quando alguém passa, Musgo-Lume e gotas, restos dos
poceiros (escoras, trilhos, carrinho tombado, picareta) e pedras para pular até atrás da queda.

Roda DENTRO do Blender (MCP for Blender):
    import sys, importlib
    sys.path.insert(0, r"<projeto>\\scripts\\blender")
    import tunel as TU; importlib.reload(TU)
    TU.build_all(); TU.export()

Malhas <Modelo>_<Papel>; espaço do Roblox, base em y = 0, FRENTE = -z. O scripts/lobby1-tunel.luau põe material e
cor pelo papel. Peças:
- Escora: dois postes de tronco e a travessa (o quadro que segura o teto), largura ESCORA_W, altura ESCORA_H;
- Trilho: um trecho de TRILHO_L ao longo de z (dormentes de madeira e dois trilhos de ferro);
- Carrinho: carrinho de mina de tábuas com cintas e rodas de ferro (em pé; o .luau tomba);
- ParedeDosNomes: laje de pedra lavrada encostada na parede do túnel, com moldura lascada (os nomes são texto do
  jogo, numa SurfaceGui na frente dela: Story/Inscriptions);
- PedraChata1..3: pedras de pisar, topo quase plano em y = PEDRA_TOPO (o resto fica debaixo d'água);
- MusgoLume: tufo de musgo baixo (Musgo) com pontinhos que brilham (Pontos).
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

import acampamento as AC  # noqa: E402  (tube, plank, transform, rot)
import lobby1_blender as LB  # noqa: E402
from mathutils import Matrix  # noqa: E402

P = LB.load_generator("lobby1-pedras.py", "pedras")

OUT_DIR = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "tunel")
OUT = os.path.join(OUT_DIR, "TunelLobby1.glb")
OUT_JSON = os.path.join(OUT_DIR, "TunelLobby1.json")

ESCORA_W, ESCORA_H = 8.0, 8.2  # vão entre os postes e altura da travessa
TRILHO_L = 8.0
NOMES_W, NOMES_H = 9.0, 6.5  # a laje da Parede dos Nomes
PEDRA_TOPO = 1.8  # topo das pedras de pisar (o .luau põe a base a 1,8 - 1,1 abaixo da água)


# ---------------------------------------------------------------- restos dos poceiros


def escora() -> dict:
    rng = random.Random(9501)
    madeira = []
    hw = ESCORA_W / 2
    for side in (-1, 1):
        x = side * hw
        lean = side * rng.uniform(0.05, 0.2)
        s, c = AC.tube(rng, [(x, -0.2, rng.uniform(-0.1, 0.1)), (x + lean * 0.5, ESCORA_H * 0.5, 0),
                             (x + lean, ESCORA_H + 0.1, rng.uniform(-0.1, 0.1))], [0.36, 0.33, 0.32], 7, 0.1)
        madeira += s + c
        # mão-francesa: o calço diagonal entre o poste e a travessa
        m = Matrix.Rotation(side * math.radians(45), 3, (0, 0, 1))
        madeira += AC.plank(rng, (x - side * 0.75, ESCORA_H - 0.75, 0), (0.3, 2.0, 0.34), m, chips=0)
    # travessa: um tronco lavrado um pouco torto, passando dos postes
    m = Matrix.Rotation(rng.uniform(-0.03, 0.03), 3, (0, 0, 1))
    madeira += AC.plank(rng, (0, ESCORA_H + 0.35, 0), (ESCORA_W + 1.6, 0.7, 0.8), m, chips=2)
    # cunhas entre a travessa e o teto
    for x in (-hw * 0.5, hw * 0.4):
        madeira += AC.plank(rng, (x, ESCORA_H + 0.85, rng.uniform(-0.1, 0.1)), (0.9, 0.35, 0.6), chips=0)
    return {"Madeira": madeira}


def trilho() -> dict:
    rng = random.Random(9511)
    madeira, metal = [], []
    n = 5
    for i in range(n):
        z = -TRILHO_L / 2 + (i + 0.5) * TRILHO_L / n
        m = Matrix.Rotation(rng.uniform(-0.08, 0.08), 3, (0, 1, 0))
        madeira += AC.plank(rng, (rng.uniform(-0.1, 0.1), 0.1, z), (3.0, 0.2, 0.55), m, chips=1)
    for x in (-1.1, 1.1):
        metal += P.block(rng, (x, 0.32, 0), (0.18, 0.24, TRILHO_L), seg=(1, 1, 4), noise=0.01, chamfer=0.02,
                         chips=0, flat_bottom=True)
    return {"Madeira": madeira, "Metal": metal}


def carrinho() -> dict:
    rng = random.Random(9521)
    L, W, H, y0 = 3.4, 2.2, 1.6, 0.55  # caçamba (comprimento em z), base dela em y0
    madeira, metal = [], []
    # fundo e paredes de tábuas (as laterais abrem um pouco para cima)
    madeira += AC.plank(rng, (0, y0 + 0.08, 0), (W - 0.1, 0.16, L - 0.1), chips=0)
    rows = 3
    for k in range(rows):
        y = y0 + 0.16 + (k + 0.5) * (H - 0.16) / rows
        flare = 0.12 * k
        for side in (-1, 1):
            madeira += AC.plank(rng, (side * (W / 2 + flare), y, 0), (0.14, (H - 0.16) / rows - 0.04, L + flare * 2),
                                chips=1)
            madeira += AC.plank(rng, (0, y, side * (L / 2 + flare)), (W + flare * 2, (H - 0.16) / rows - 0.04, 0.14),
                                chips=1)
    # cintas de ferro nos cantos e na boca
    for sx in (-1, 1):
        for sz in (-1, 1):
            metal += P.block(rng, (sx * (W / 2 + 0.15), y0 + H / 2 + 0.05, sz * (L / 2 + 0.15)), (0.12, H + 0.1, 0.12),
                             seg=(1, 1, 1), noise=0.01, chamfer=0.02, chips=0)
    for sz in (-1, 1):
        metal += P.block(rng, (0, y0 + H + 0.05, sz * (L / 2 + 0.3)), (W + 0.7, 0.1, 0.1), seg=(2, 1, 1),
                         noise=0.01, chamfer=0.02, chips=0)
    # eixos e rodas
    for z in (-L * 0.3, L * 0.3):
        s, c = AC.tube(rng, [(-W / 2 - 0.25, 0.45, z), (W / 2 + 0.25, 0.45, z)], 0.07, 5)
        metal += s + c
        for x in (-W / 2 - 0.15, W / 2 + 0.15):
            s, c = AC.tube(rng, [(x - 0.08, 0.45, z), (x + 0.08, 0.45, z)], 0.45, 10, 0.02)
            metal += s + c
    return {"Madeira": madeira, "Metal": metal}


# ---------------------------------------------------------------- Parede dos Nomes


def parede_nomes() -> dict:
    rng = random.Random(9531)
    W, H = NOMES_W, NOMES_H
    # a laje (a face da frente, -z, é onde ficam os nomes) e a moldura de blocos lascados em volta
    pedra = P.block(rng, (0, H / 2 + 0.3, 0.2), (W, H, 0.9), seg=(4, 3, 1), noise=0.05, chamfer=0.12, chips=2,
                    chip_depth=0.2)
    # base: degrau de pedra onde os poceiros deixavam as velas
    pedra += P.block(rng, (0, 0.3, -0.3), (W + 1.0, 0.6, 1.8), seg=(3, 1, 1), noise=0.06, chamfer=0.12, chips=2,
                     chip_depth=0.15)
    t = 0.0
    while t < W:  # verga lascada em cima
        size = min(rng.uniform(1.4, 2.4), W + 0.6 - t)
        pedra += P.block(rng, (-W / 2 - 0.3 + t + size / 2, H + 0.65, -0.05), (size - 0.06, 0.75, 1.2),
                         seg=(1, 1, 1), noise=0.05, chamfer=0.12, chips=1, chip_depth=0.15)
        t += size
    for side in (-1, 1):  # ombreiras
        y = 0.6
        while y < H + 0.3:
            h = min(rng.uniform(1.0, 1.6), H + 0.3 - y)
            pedra += P.block(rng, (side * (W / 2 + 0.05), y + h / 2, -0.05), (0.8, h - 0.05, 1.2), seg=(1, 1, 1),
                             noise=0.05, chamfer=0.12, chips=1, chip_depth=0.12)
            y += h
    return {"Pedra": pedra}


# ---------------------------------------------------------------- pedras de pisar e Musgo-Lume


def pedra_chata(seed: int, w: float, d: float) -> dict:
    rng = random.Random(seed)
    h = 2.6
    pedra = P.block(rng, (0, PEDRA_TOPO - h / 2, 0), (w, h, d), seg=(3, 2, 3), noise=0.3, chamfer=0.7, chips=4,
                    chip_depth=0.4, top_noise=0.06, taper=0.15, yaw=rng.uniform(0, 3))
    return {"Pedra": pedra}


def musgo() -> dict:
    rng = random.Random(9551)
    tufos, pontos = [], []
    for n in range(6):
        a = rng.uniform(0, math.tau)
        d = 0.0 if n == 0 else rng.uniform(0.6, 1.4)
        w = rng.uniform(0.8, 1.5)
        x, z = math.cos(a) * d, math.sin(a) * d
        h = rng.uniform(0.25, 0.5)
        tufos += P.block(rng, (x, h / 2 - 0.08, z), (w, h, w * rng.uniform(0.7, 1.0)), seg=(2, 1, 2), noise=0.08,
                         chamfer=min(0.35, h * 0.7), chips=1, chip_depth=0.08, yaw=rng.uniform(0, 3))
        for _ in range(rng.randint(2, 4)):  # pontinhos que brilham em cima do tufo
            px, pz = x + rng.uniform(-w / 3, w / 3), z + rng.uniform(-w / 3, w / 3)
            r = rng.uniform(0.06, 0.11)
            s, c = AC.tube(rng, [(px, h - 0.12, pz), (px, h + r, pz), (px, h + r * 2.2, pz)], [r * 0.6, r, 0.02], 5)
            pontos += s + c
    return {"Musgo": tufos, "Pontos": pontos}


MODELS = {
    "Escora": escora,
    "Trilho": trilho,
    "Carrinho": carrinho,
    "ParedeDosNomes": parede_nomes,
    "PedraChata1": lambda: pedra_chata(9541, 3.4, 2.9),
    "PedraChata2": lambda: pedra_chata(9542, 2.9, 2.6),
    "PedraChata3": lambda: pedra_chata(9543, 3.8, 3.1),
    "MusgoLume": musgo,
}
COLORS = {  # só para ver no Blender
    "Madeira": (100, 70, 50), "Metal": (60, 56, 60), "Pedra": (150, 140, 160), "Musgo": (47, 90, 58),
    "Pontos": (91, 227, 125),
}

objects: list = []


def build_all() -> dict:
    col = LB.collection("Tunel")
    objects.clear()
    report = {}
    for name, fn in MODELS.items():
        total = 0
        for role, tris in fn().items():
            ob = LB.tris_object(f"{name}_{role}", tris, col, LB.material(f"TU_{role}", COLORS[role]))
            objects.append(ob)
            total += LB.triangles(ob)
        report[name] = total
    return report


def preview_layout() -> None:
    offsets = {"Escora": -14, "Trilho": -5, "Carrinho": 0, "ParedeDosNomes": 9, "PedraChata1": 18, "PedraChata2": 22,
               "PedraChata3": 26, "MusgoLume": 31}
    for ob in objects:
        ob.location = LB.rb(offsets[ob.name.split("_")[0]], 0, 0)


def export() -> dict:
    os.makedirs(OUT_DIR, exist_ok=True)
    for ob in objects:
        ob.location = (0, 0, 0)
    boxes = LB.export_glb(objects, OUT)
    with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(boxes, fh, indent=1, ensure_ascii=False)
    return boxes
