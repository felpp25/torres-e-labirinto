"""Peças do ACAMPAMENTO DOS EXPLORADORES (Lobby 1, sudoeste; BRIEFING-LOBBY1, fase 6). Decisões do designer de 29/11:
fogueira com bancos, tendas de lona com assento, mesa de mapas e caixas, quadro de avisos com bilhetes fixos da
história; sem braseiros e sem sons por enquanto. Peças orgânicas (lona, madeira, corda) no Blender, como decidido em
25/11; a pedra vem do bloco lascado do lobby1-pedras.py.

Roda DENTRO do Blender (MCP for Blender):
    import sys, importlib
    sys.path.insert(0, r"<projeto>\\scripts\\blender")
    import acampamento as AC; importlib.reload(AC)
    AC.build_all()          # monta tudo na coleção "Acampamento"
    AC.export()             # GLB + JSON em lobby1-claude-code/modelos/acampamento

Cada malha se chama <Modelo>_<Papel> (ex.: Tenda_Lona); o scripts/lobby1-acampamento.luau junta as malhas de cada
modelo e põe material e cor pelo papel. Coordenadas locais no espaço do Roblox (1 unidade = 1 stud, Y para cima,
base no chão em y = 0, FRENTE = -z): todas as peças de um modelo dividem a mesma origem.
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

import bpy  # noqa: E402
import lobby1_blender as LB  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

P = LB.load_generator("lobby1-pedras.py", "pedras")

OUT_DIR = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "acampamento")
OUT = os.path.join(OUT_DIR, "AcampamentoLobby1.glb")
OUT_JSON = os.path.join(OUT_DIR, "AcampamentoLobby1.json")
BUDGET = 2000  # por modelo (BRIEFING-LOBBY1: props de roleplay até 2.000 triângulos)

# Tenda: cumeeira ao longo de z, entrada na frente (-z)
TENDA_L, TENDA_W, TENDA_H = 8.0, 7.0, 5.6
# Quadro de avisos: 3 colunas (um tema por coluna) × 3 bilhetes; centro de cada bilhete (o .luau não precisa dele)
QUADRO_Y0, QUADRO_Y1, QUADRO_W = 2.2, 5.2, 5.8
MESA_Y = 3.1  # topo da mesa de mapas
TRONCO_R = 0.55

Tri = tuple


# ---------------------------------------------------------------- geometria (espaço do Roblox)


def oriented(a, b, c, inside) -> Tri:
    return P.oriented(tuple(a), tuple(b), tuple(c), tuple(inside))


def transform(tris: list, matrix: Matrix, offset=(0.0, 0.0, 0.0)) -> list:
    off = Vector(offset)
    return [tuple(tuple(matrix @ Vector(p) + off) for p in t) for t in tris]


def rot(axis: tuple, angle: float) -> Matrix:
    return Matrix.Rotation(angle, 3, Vector(axis))


def tube(rng: random.Random, path: list, radius, sides: int, wobble: float = 0.0, twist: float = 0.0):
    """Tubo irregular pelo caminho (madeira, corda, chama). Devolve (lateral, tampas), com as faces para fora."""
    pts = [Vector(p) for p in path]
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            d = pts[1] - p
        elif i == len(pts) - 1:
            d = p - pts[i - 1]
        else:
            d = pts[i + 1] - pts[i - 1]
        d.normalize()
        up = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
        a = d.cross(up).normalized()
        b = d.cross(a).normalized()
        r = radius[i] if isinstance(radius, (list, tuple)) else radius
        ring = []
        for s in range(sides):
            ang = 2 * math.pi * s / sides + twist * i
            rr = r * (1 + rng.uniform(-wobble, wobble))
            ring.append(p + (a * math.cos(ang) + b * math.sin(ang)) * rr)
        rings.append(ring)
    side = []
    for i in range(len(rings) - 1):
        inside = (pts[i] + pts[i + 1]) / 2
        for s in range(sides):
            a0, a1 = rings[i][s], rings[i][(s + 1) % sides]
            b0, b1 = rings[i + 1][s], rings[i + 1][(s + 1) % sides]
            side.append(oriented(a0, a1, b1, inside))
            side.append(oriented(a0, b1, b0, inside))
    caps = []
    for ring, inner in ((rings[0], pts[1]), (rings[-1], pts[-2])):
        c = sum(ring, Vector()) / sides
        for s in range(sides):
            caps.append(oriented(c, ring[s], ring[(s + 1) % sides], inner))
    return side, caps


def plank(rng: random.Random, center, size, matrix: Matrix | None = None, chips: int = 1) -> list:
    """Tábua de madeira gasta (bloco com pouco ruído); `matrix` gira em volta do centro."""
    tris = P.block(rng, (0.0, 0.0, 0.0), size, seg=(max(1, round(size[0] / 1.5)), 1, max(1, round(size[2] / 1.5))),
                   noise=0.025, chamfer=0.05, chips=chips, chip_depth=0.06, flat_bottom=False)
    return transform(tris, matrix or Matrix.Identity(3), center)


def sheet(rng: random.Random, w: float, h: float, nx: int, ny: int, fn) -> list:
    """Folha (lona, papel): grade nx × ny; fn(u, v) -> ponto (u, v de 0 a 1). Faces só de um lado (o .luau não precisa:
    a lona ganha espessura pelo Solidify)."""
    grid = [[Vector(fn(i / nx, j / ny)) for j in range(ny + 1)] for i in range(nx + 1)]
    tris = []
    for i in range(nx):
        for j in range(ny):
            a, b, c, d = grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]
            tris.append((tuple(a), tuple(b), tuple(c)))
            tris.append((tuple(a), tuple(c), tuple(d)))
    return tris


# ---------------------------------------------------------------- tenda


def tenda() -> dict:
    rng = random.Random(9101)
    L, W, H = TENDA_L, TENDA_W, TENDA_H
    z0, z1 = -L / 2, L / 2
    lona = []

    def panel(side: int):
        def fn(u: float, v: float):
            # u: frente -> fundo; v: cumeeira -> chão. Barriga entre os postes, barra ondulada embaixo
            z = z0 - 0.25 + u * (L + 0.5)
            x = side * (W / 2) * v
            y = H - (H - 0.25) * v
            sag = 0.32 * math.sin(math.pi * min(1, max(0, u))) * math.sin(math.pi * v)
            x -= side * sag * 0.75
            y -= sag * 0.6
            if v > 0.95:
                y += 0.12 * math.sin(u * 17 + side)  # barra irregular
            return (x + rng.uniform(-0.03, 0.03) * v, y, z)

        return sheet(rng, W, H, 8, 6, fn)

    lona += panel(-1) + panel(1)
    # fundo fechado (triângulo com barriga para fora)
    def back(u: float, v: float):
        x = (u - 0.5) * W * v
        y = H - (H - 0.25) * v
        bulge = 0.25 * math.sin(math.pi * u) * math.sin(math.pi * v)
        return (x, y, z1 + 0.25 + bulge)

    lona += sheet(rng, W, H, 6, 6, back)
    # abas da frente, abertas e amarradas para os lados
    for side in (-1, 1):
        def flap(u: float, v: float, side=side):
            # u ao longo da borda de fora (cumeeira -> chão), v dobra para trás
            top = Vector((0.0, H, z0 - 0.25))
            bottom = Vector((side * W / 2, 0.3, z0 - 0.25))
            edge = top.lerp(bottom, u)
            tied = Vector((side * (W / 2 * 0.6 + 1.0), 1.7, z0 + 0.4))  # presa um pouco fora da parede
            p = edge.lerp(tied, v * (1 - abs(u - 0.6)))
            p.x += side * 0.35 * math.sin(math.pi * v)
            return tuple(p)

        lona += sheet(rng, 1, 1, 5, 2, flap)

    madeira = []
    pole_r = 0.16
    for z in (z0 - 0.3, z1 + 0.3):  # postes em "A" na frente e no fundo (cruzam acima da cumeeira: a entrada fica livre)
        for side in (-1, 1):
            foot = Vector((side * (W / 2 - 0.15), -0.1, z))
            top = Vector((-side * 0.35, H + 0.55, z))
            s, c = tube(rng, [tuple(foot), tuple(foot.lerp(top, 0.5)), tuple(top)], pole_r, 6, wobble=0.08)
            madeira += s + c
    s, c = tube(rng, [(0, H + 0.08, z0 - 0.6), (0, H + 0.12, 0), (0, H + 0.08, z1 + 0.6)], pole_r * 0.9, 6, 0.08)
    madeira += s + c
    estacas = [(side * (W / 2 + 0.25), zz) for side in (-1, 1) for zz in (z0 + 0.6, 0.0, z1 - 0.6)]
    # espias: da ponta da cumeeira, em diagonal, até estacas dos dois lados (nenhuma corda corta a entrada)
    espias = [(side * 2.6, z, z + math.copysign(2.4, z)) for z in (z0 - 0.5, z1 + 0.5) for side in (-1, 1)]
    estacas += [(x, zz) for x, _, zz in espias]
    for x, z in estacas:
        s, c = tube(rng, [(x, -0.2, z), (x + rng.uniform(-0.1, 0.1), 0.7, z)], [0.09, 0.06], 4, 0.1)
        madeira += s + c

    corda = []
    for x, z, zz in espias:
        mid = (x * 0.5, (H + 0.6) / 2 + 0.25, (z + zz) / 2)
        s, c = tube(rng, [(0, H + 0.3, z), mid, (x, 0.6, zz)], 0.05, 4)
        corda += s + c
    for side in (-1, 1):  # amarras das abas
        s, c = tube(rng, [(side * (W / 2 * 0.6 + 1.0), 1.7, z0 + 0.4), (side * (W / 2 * 0.6 + 0.2), 1.3, z0 + 1.2)],
                    0.05, 4)
        corda += s + c

    # saco de dormir enrolado lá dentro, na entrada (o assento fica em cima: SEATS)
    saco = []
    s, c = tube(rng, [(-1.1, 0.42, -0.4), (1.1, 0.42, -0.4)], 0.42, 8, 0.05)
    saco += s + c
    saco += transform(P.block(rng, (0, 0, 0), (2.4, 0.3, 4.2), seg=(2, 1, 3), noise=0.04, chamfer=0.2, chips=0),
                      Matrix.Identity(3), (0.0, 0.15, 1.8))
    return {"Lona": (lona, 0.12), "Madeira": madeira, "Corda": corda, "Saco": saco}


# ---------------------------------------------------------------- fogueira


def fogueira() -> dict:
    rng = random.Random(9201)
    pedra = []
    n = 10
    for i in range(n):
        a = 2 * math.pi * i / n + rng.uniform(-0.08, 0.08)
        r = 2.25 + rng.uniform(-0.1, 0.15)
        size = (rng.uniform(1.0, 1.3), rng.uniform(0.65, 0.95), rng.uniform(0.8, 1.0))
        pedra += P.block(rng, (math.cos(a) * r, size[1] / 2, math.sin(a) * r), size, seg=(1, 1, 1), noise=0.07,
                         chamfer=0.14, chips=1, chip_depth=0.15, yaw=-a + math.pi / 2)
    lenha = []
    apex = Vector((0.05, 2.0, -0.05))
    for i in range(5):  # cabana de lenha
        a = 2 * math.pi * i / 5 + 0.3
        foot = Vector((math.cos(a) * 1.35, 0.15, math.sin(a) * 1.35))
        top = foot.lerp(apex, 0.92)
        s, c = tube(rng, [tuple(foot), tuple(foot.lerp(top, 0.5)), tuple(top)], [0.2, 0.18, 0.13], 6, 0.1)
        lenha += s + c
    for a in (0.9, 2.6):  # duas achas deitadas por fora
        d = Vector((math.cos(a), 0, math.sin(a)))
        side = Vector((-d.z, 0, d.x))
        p = d * 1.15 + Vector((0, 0.2, 0))
        s, c = tube(rng, [tuple(p - side * 1.1), tuple(p + side * 1.1)], 0.2, 6, 0.1)
        lenha += s + c
    brasa_s, brasa_c = tube(rng, [(0, 0.0, 0), (0, 0.18, 0), (0, 0.32, 0)], [1.35, 1.2, 0.7], 9, 0.15)
    brasa = brasa_s + brasa_c
    # sem chama de malha: o fogo é de partículas (scripts/lobby1-acampamento.luau). A chama Neon sólida, mesmo em
    # línguas de dois tons, parecia um cone de plástico (designer, 29/11: "ficou bem feio")
    return {"Pedra": pedra, "Lenha": lenha, "Brasa": brasa}


# ---------------------------------------------------------------- assentos


def tronco() -> dict:
    rng = random.Random(9301)
    path = [(-2.2, TRONCO_R, 0.0), (-0.7, TRONCO_R + 0.03, 0.05), (0.8, TRONCO_R - 0.02, -0.04), (2.2, TRONCO_R, 0.0)]
    s, c = tube(rng, path, TRONCO_R, 9, 0.08)
    # galho cortado num lado
    gs, gc = tube(rng, [(0.6, TRONCO_R + 0.2, -0.3), (0.85, TRONCO_R + 0.55, -0.75)], [0.14, 0.1], 5, 0.1)
    return {"Casca": s + gs, "Cerne": c + gc}


def pedra_assento() -> dict:
    rng = random.Random(9401)
    return {"Pedra": P.block(rng, (0, 0.6, 0), (1.9, 1.2, 1.6), seg=(2, 1, 2), noise=0.09, chamfer=0.22, chips=2,
                             chip_depth=0.2)}


# ---------------------------------------------------------------- quadro de avisos


def quadro() -> dict:
    rng = random.Random(9501)
    madeira = []
    for x in (-QUADRO_W / 2 - 0.2, QUADRO_W / 2 + 0.2):  # postes
        s, c = tube(rng, [(x, -0.3, 0.15), (x, 3.2, 0.15), (x + rng.uniform(-0.05, 0.05), 6.6, 0.15)], 0.24, 6, 0.07)
        madeira += s + c
    n = 5
    h = (QUADRO_Y1 - QUADRO_Y0) / n
    for i in range(n):  # tábuas do quadro
        y = QUADRO_Y0 + h * (i + 0.5)
        madeira += plank(rng, (rng.uniform(-0.05, 0.05), y, 0.12), (QUADRO_W + rng.uniform(0.1, 0.4), h * 0.94, 0.18),
                         rot((0, 0, 1), rng.uniform(-0.015, 0.015)))
    madeira += plank(rng, (0, QUADRO_Y0 - 0.2, 0.0), (QUADRO_W + 0.5, 0.25, 0.4))  # moldura de baixo
    for side in (-1, 1):  # telhadinho de duas águas
        madeira += plank(rng, (side * 1.75, 6.55, 0.05), (3.9, 0.16, 1.5), rot((0, 0, 1), side * -0.42), chips=2)
    bilhetes = []
    cols = (-1.85, 0.0, 1.85)
    for ci, cx in enumerate(cols):
        for ri in range(3):
            cy = QUADRO_Y1 - 0.55 - ri * 0.98
            w, hh = rng.uniform(1.2, 1.45), rng.uniform(0.8, 0.92)
            ang = rng.uniform(-0.12, 0.12)
            m = rot((0, 0, 1), ang)
            curl = rng.uniform(0.04, 0.09)

            def fn(u: float, v: float, w=w, hh=hh, curl=curl):
                return ((u - 0.5) * w, (v - 0.5) * hh, -curl * (v**2) - 0.02)

            folha = sheet(rng, w, hh, 2, 2, fn)
            bilhetes += transform(folha, m, (cx + rng.uniform(-0.1, 0.1), cy, 0.0))
    return {"Madeira": madeira, "Bilhetes": (bilhetes, 0.03)}


# ---------------------------------------------------------------- mesa de mapas


def mesa_mapas() -> dict:
    rng = random.Random(9601)
    madeira = []
    for z in (-0.75, 0.0, 0.75):  # tampo de três tábuas
        madeira += plank(rng, (rng.uniform(-0.06, 0.06), MESA_Y - 0.12, z), (5.8, 0.24, 0.72))
    for x in (-2.2, 2.2):  # cavaletes em X
        for side in (-1, 1):
            madeira += plank(rng, (x, (MESA_Y - 0.25) / 2, 0.0), (0.22, MESA_Y + 0.4, 0.32),
                             rot((1, 0, 0), side * 0.42), chips=0)
        madeira += plank(rng, (x, MESA_Y - 0.4, 0.0), (0.3, 0.22, 2.1), chips=0)
    madeira += plank(rng, (0.0, 0.9, 0.0), (4.6, 0.2, 0.25), chips=0)  # travessa
    mapa = []

    def fn(u: float, v: float):
        x, z = (u - 0.5) * 3.2, (v - 0.5) * 2.2
        lift = 0.18 * max(0.0, abs(u - 0.5) * 2 - 0.75) ** 1.5 * 6  # pontas enrolando
        return (x, MESA_Y + 0.02 + lift, z)

    mapa += transform(sheet(rng, 3.2, 2.2, 8, 2, fn), rot((0, 1, 0), 0.12), (-0.5, 0.0, 0.05))

    def fn2(u: float, v: float):
        return ((u - 0.5) * 1.3, MESA_Y + 0.03, (v - 0.5) * 1.0)

    mapa += transform(sheet(rng, 1.3, 1.0, 1, 1, fn2), rot((0, 1, 0), -0.4), (1.7, 0.01, -0.35))
    return {"Madeira": madeira, "Mapa": (mapa, 0.03)}


# ---------------------------------------------------------------- montagem e exportação

MODELS = {
    "Tenda": tenda,
    "Fogueira": fogueira,
    "Tronco": tronco,
    "PedraAssento": pedra_assento,
    "Quadro": quadro,
    "MesaMapas": mesa_mapas,
}
COLORS = {  # só para ver no Blender (no Roblox, o .luau põe material e cor pelo papel)
    "Lona": (196, 178, 142), "Madeira": (110, 76, 52), "Corda": (168, 140, 96), "Saco": (120, 58, 50),
    "Pedra": (92, 86, 110), "Lenha": (46, 34, 30), "Brasa": (190, 70, 20), "Casca": (92, 64, 46), "Cerne": (190, 150, 104), "Bilhetes": (214, 196, 160),
    "Mapa": (214, 196, 160), "Tampa": (150, 104, 60), "Aro": (70, 66, 74), "Couro": (96, 60, 40),
    "Fivela": (190, 150, 70), "Tecido": (70, 84, 60), "Bolsa": (92, 104, 70), "Cabo": (110, 76, 52), "Ferro": (70, 66, 74),
}

objects: list = []
filler: list = []

# Enchimento da Poly Pizza (decisão "misto" do designer, 29/11), todos CC0 (créditos não exigidos): importe com o
# import_asset do MCP (ids e tamanhos abaixo; o nome do objeto importado é a chave) e rode enchimento(). Cada material
# vira um papel; a cor e o material do Roblox vêm do .luau.
ENCHIMENTO = {
    # objeto importado: (modelo, {material: papel}) | Poly Pizza id, tamanho, autor
    "Crate": ("Caixa", {"Wood": "Madeira", "Wood_Light": "Tampa"}),  # NlXe0ZJGUd, 2,2, Quaternius
    "barrel": ("Barril", {"cloth": "Madeira", "metal.001": "Aro"}),  # orjMeJQfFD, 3,0, Kenney
    "Backpack": ("Mochila", {"Brown": "Couro", "LightGreen": "Bolsa", "Gold": "Fivela", "Green": "Tecido"}),  # 2g9Jm7kvIU, 2,0, Quaternius
    "toolPickaxe": ("Picareta", {"wood": "Cabo", "metal.002": "Ferro"}),  # UHZH2OoWCS, 3,2, Kenney
    "CookingPot": ("Panela", {"Grey": "Ferro"}),  # jAUb3FoCN7, 1,5, Quaternius
    "Bag": ("Saco", {"Bag": "Saco"}),  # VRfAODZ0Xk, 1,8, Quaternius
}


def enchimento() -> dict:
    """Separa cada modelo importado por papel, com a origem no meio da base (y = 0 do Roblox)."""
    col = LB.collection("AcampamentoEnchimento")
    filler.clear()
    report = {}
    for src, (model, roles) in ENCHIMENTO.items():
        ob = bpy.data.objects[src]
        mw = ob.matrix_world
        world = [mw @ v.co for v in ob.data.vertices]
        lo = Vector((min(v.x for v in world), min(v.y for v in world), min(v.z for v in world)))
        hi = Vector((max(v.x for v in world), max(v.y for v in world), max(v.z for v in world)))
        base = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
        by_role: dict[str, list] = {}
        for poly in ob.data.polygons:
            mat = ob.material_slots[poly.material_index].material
            role = roles[mat.name]
            by_role.setdefault(role, []).append(poly)
        for role, polys in by_role.items():
            verts, faces, index = [], [], {}
            for poly in polys:
                face = []
                for vi in poly.vertices:
                    if vi not in index:
                        index[vi] = len(verts)
                        verts.append(world[vi] - base)
                    face.append(index[vi])
                faces.append(face)
            color = COLORS.get(role, (150, 150, 150))
            new = LB.mesh_object(f"{model}_{role}", verts, faces, col, LB.material(f"AC_{role}", color))
            filler.append(new)
        report[model] = sum(LB.triangles(o) for o in filler if o.name.startswith(model + "_"))
        ob.hide_set(True)
        ob.hide_render = True
    return report


def build_all() -> dict:
    col = LB.collection("Acampamento")
    objects.clear()
    report = {}
    for name, fn in MODELS.items():
        total = 0
        for role, data in fn().items():
            tris, thick = data if isinstance(data, tuple) else (data, 0.0)
            ob = LB.tris_object(f"{name}_{role}", tris, col, LB.material(f"AC_{role}", COLORS[role]))
            if thick > 0:
                mod = ob.modifiers.new("espessura", "SOLIDIFY")
                mod.thickness = thick
                mod.offset = 0.0
            objects.append(ob)
            total += LB.triangles(ob) * (2 if thick > 0 else 1) + (0 if thick == 0 else 0)
        report[name] = total
    return report


def preview_layout() -> None:
    """Espalha os modelos em fila (só para olhar no Blender; a exportação usa a origem de cada um)."""
    offsets = {"Tenda": -14, "Fogueira": -5, "Tronco": 1, "PedraAssento": 5, "Quadro": 10, "MesaMapas": 18}
    for ob in objects:
        model = ob.name.split("_")[0]
        ob.location = LB.rb(offsets[model], 0, 0)


def export() -> dict:
    for ob in objects + filler:
        ob.location = (0, 0, 0)
    boxes = LB.export_glb(objects + filler, OUT)
    with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(boxes, fh, indent=1, ensure_ascii=False)
    return boxes
