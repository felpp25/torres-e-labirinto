"""Peças principais da Torre 1 (Caverna das Profundezas; Guia de Designer, fases 8 e 9 da Torre 1).

Mesmo caminho das peças do lobby (scripts/lobby1-pedras.py): malha por código → GLB → upload (asset na conta do
Filipe) → cache em ServerStorage.Torre1Modelos.Pecas pelo scripts/torre1-pecas.luau → o jogo
(server/Dungeon/CavernPieces) clona. Pedra lavrada e lascada (padrão visual do jogo), runas no estilo dos Anéis
Rúnicos do Coração do Abismo.

Peças (coordenadas locais, 1 unidade = 1 stud, Y para cima, base no chão em y = 0 salvo dito):
- PortalBase: plataforma redonda de pedra em dois degraus (~28 de diâmetro, topo em 1,2): o Portal da Dobra.
- PortalRunas: o círculo de runas em cima dela (só a face de cima, plana, em y = 0; vai no topo da base).
- Placa / PlacaRuna: placa de pedra hexagonal (topo em 0,5) e a runa dela (plana, em y = 0).
- PonteMadeira / PonteMetal: a Ponte dos Poceiros ao longo de X (44 de comprimento, 11 de largura; o tabuleiro tem o
  topo em y = 0): tábuas e vigas de madeira; postes e corrimãos de metal de Áuren.
- Raiz_1..3: raízes penduradas (Musgo-Lume): nascem em y = 0 e descem.
- Tabua / TabuaEscrita: Tábua dos Poceiros (segredo da Gruta Esquecida): laje de pedra lascada em pé numa base, com a
  escrita (traços planos de runas) na face da frente (-z).
- BauCorpo / BauTampa / BauMetalCorpo / BauMetalTampa: Baú do Poceiro (madeira e metal de Áuren; frente = -z). A
  tampa gira na dobradiça de trás, em (0, BAU_ALTURA, +BAU_FUNDO/2).
- PicaretaCabo / PicaretaFerro: a Picareta do Último Poço (troféu do Fornax): cabo de madeira em pé (a ponta de baixo
  na origem, sobe em +y) e o ferro de metal de Áuren em cima, com as duas pontas ao longo de x.

Uso (na raiz do projeto):  python scripts/torre1-pecas.py
"""

from __future__ import annotations

import importlib.util
import json
import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name: str, file: str):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


C = _load("cristais", "lobby1-cristais.py")
P = C.P

Vec = P.Vec
Tri = P.Tri
add, sub, scale, norm, cross, oriented = P.add, P.sub, P.scale, P.norm, P.cross, P.oriented

OUT_DIR = os.path.join(P.ROOT, "lobby1-claude-code", "modelos", "torre1")
OUT = os.path.join(OUT_DIR, "PecasTorre1.glb")
OUT_JSON = os.path.join(OUT_DIR, "PecasTorre1.json")

P.BUDGET.update({
    "PortalBase": 3000, "PortalRunas": 3000, "Placa": 600, "PlacaRuna": 400,
    "PonteMadeira": 8000, "PonteMetal": 4000, "Raiz": 800,
    "Tabua": 1500, "TabuaEscrita": 3000, "BauCorpo": 2000, "BauTampa": 800, "BauMetalCorpo": 1200,
    "BauMetalTampa": 800, "PicaretaCabo": 600, "PicaretaFerro": 800,
})

PORTAL_TOP = 1.2
PLATE_TOP = 0.5
BRIDGE_LENGTH = 44.0
BRIDGE_WIDTH = 11.0
TABUA_FRENTE = -0.46  # plano da escrita (um fio à frente da face da laje)
BAU_LARGURA, BAU_FUNDO, BAU_ALTURA, BAU_TAMPA = 4.4, 2.8, 2.2, 0.9


# ------------------------------------------------------------------ pedra redonda em degraus
def tiers_disc(rng: random.Random, tiers: list[tuple[float, float, float]], sides: int, chips: int) -> list[Tri]:
    """Base redonda (ou poligonal) em degraus de pedra lascada, como o pedestal do Coração do Abismo."""
    tris: list[Tri] = []
    for y0, y1, r in tiers:
        hs = [y0, y0 + min(0.2, (y1 - y0) / 3), y1 - min(0.2, (y1 - y0) / 3), y1]
        rings = []
        a0 = rng.uniform(0, math.tau)
        for idx, y in enumerate(hs):
            edge = idx in (0, len(hs) - 1)
            pts = []
            for s in range(sides):
                a = a0 + math.tau * s / sides + (rng.uniform(-0.04, 0.04) if sides > 8 else 0.0)
                rr = r * rng.uniform(0.97, 1.03) * (rng.uniform(0.93, 0.97) if idx == len(hs) - 1 else 1.0)
                yy = y if edge else y + rng.uniform(-0.05, 0.05)
                pts.append((math.cos(a) * rr, yy, math.sin(a) * rr))
            rings.append(pts)
        for _ in range(chips):  # lascas na borda de cima
            s = rng.randrange(sides)
            for ds, f in ((0, 1.0), (1, 0.5), (-1, 0.5)):
                i = (s + ds) % sides
                for ri, g in ((3, 1.0), (2, 0.5)):
                    p = rings[ri][i]
                    radial = norm((p[0], 0.0, p[2]))
                    rings[ri][i] = sub(p, add(scale(radial, 0.5 * f * g), (0.0, 0.15 * f * g, 0.0)))
        mid = (0.0, (y0 + y1) / 2, 0.0)
        for k in range(len(rings) - 1):
            lo, hi = rings[k], rings[k + 1]
            for s in range(sides):
                t = (s + 1) % sides
                tris.append(oriented(lo[s], lo[t], hi[t], mid))
                tris.append(oriented(lo[s], hi[t], hi[s], mid))
        for ring, inside in ((rings[0], (0.0, y0 + 0.1, 0.0)), (rings[-1], (0.0, y1 - 0.1, 0.0))):
            c = (0.0, ring[0][1], 0.0)
            for s in range(sides):
                t = (s + 1) % sides
                tris.append(oriented(c, ring[s], ring[t], inside))
    return tris


# ------------------------------------------------------------------ runas planas (só a face de cima, y = 0)
def flat_stroke(p0: tuple[float, float], p1: tuple[float, float], width: float) -> list[Tri]:
    dx, dz = p1[0] - p0[0], p1[1] - p0[1]
    length = math.hypot(dx, dz) or 1.0
    px, pz = -dz / length * width / 2, dx / length * width / 2
    # um pouco além das pontas, para os traços se emendarem
    ex, ez = dx / length * width / 2, dz / length * width / 2
    a = (p0[0] - ex + px, 0.0, p0[1] - ez + pz)
    b = (p0[0] - ex - px, 0.0, p0[1] - ez - pz)
    c = (p1[0] + ex - px, 0.0, p1[1] + ez - pz)
    d = (p1[0] + ex + px, 0.0, p1[1] + ez + pz)
    below = (p0[0], -1.0, p0[1])
    return [oriented(a, b, c, below), oriented(a, c, d, below)]


def flat_circle(radius: float, width: float, segments: int) -> list[Tri]:
    tris: list[Tri] = []
    for i in range(segments):
        a0, a1 = math.tau * i / segments, math.tau * (i + 1) / segments
        tris += flat_stroke((math.cos(a0) * radius, math.sin(a0) * radius),
                            (math.cos(a1) * radius, math.sin(a1) * radius), width)
    return tris


def glyph(rng: random.Random, center: tuple[float, float], angle: float, size: float, width: float) -> list[Tri]:
    """Runa de Áuren plana: uma haste e 2 ou 3 traços numa grade 3 × 4 (as mesmas regras dos Anéis Rúnicos)."""
    ca, sa = math.cos(angle), math.sin(angle)

    def pt(col: int, row: int) -> tuple[float, float]:
        u = (col / 2 - 0.5) * size * 0.7
        v = (row / 3 - 0.5) * size
        return center[0] + u * ca - v * sa, center[1] + u * sa + v * ca

    stem = rng.randint(0, 2)
    segs = [((stem, 0), (stem, 3))]
    for _ in range(rng.randint(2, 3)):
        a = (rng.randint(0, 2), rng.randint(0, 3))
        b = (rng.randint(0, 2), rng.randint(0, 3))
        if a != b:
            segs.append((a, b))
    tris: list[Tri] = []
    for a, b in segs:
        tris += flat_stroke(pt(*a), pt(*b), width)
    return tris


def portal_runas() -> list[Tri]:
    rng = random.Random(6101)
    tris = flat_circle(11.0, 0.35, 64) + flat_circle(8.2, 0.3, 56) + flat_circle(3.0, 0.3, 28)
    count = 18
    for n in range(count):
        a = math.tau * n / count
        r = 9.6
        # a runa fica de pé ao longo do raio (a haste aponta para o centro)
        tris += glyph(rng, (math.cos(a) * r, math.sin(a) * r), a - math.pi / 2, 1.9, 0.24)
    # estrela de seis pontas no meio e raios ligando os círculos
    for n in range(6):
        a = math.tau * n / 6
        tris += flat_stroke((math.cos(a) * 3.0, math.sin(a) * 3.0),
                            (math.cos(a + math.tau / 3) * 3.0, math.sin(a + math.tau / 3) * 3.0), 0.22)
        tris += flat_stroke((math.cos(a) * 3.0, math.sin(a) * 3.0), (math.cos(a) * 8.2, math.sin(a) * 8.2), 0.18)
    return tris


def placa() -> list[Tri]:
    return tiers_disc(random.Random(6201), [(0.0, PLATE_TOP, 3.4)], 6, 1)


def placa_runa() -> list[Tri]:
    rng = random.Random(6202)
    return flat_circle(2.5, 0.22, 6) + glyph(rng, (0.0, 0.0), 0.0, 2.6, 0.3)


# ------------------------------------------------------------------ Ponte dos Poceiros
def ponte_madeira() -> list[Tri]:
    rng = random.Random(6301)
    tris: list[Tri] = []
    step = 1.75
    n = int(BRIDGE_LENGTH / step)
    for i in range(n):
        x = -BRIDGE_LENGTH / 2 + (i + 0.5) * step
        w = BRIDGE_WIDTH + rng.uniform(-0.6, 0.3)
        tris += P.block(rng, (x + rng.uniform(-0.1, 0.1), -0.25, rng.uniform(-0.3, 0.3)),
                        (step - 0.22, 0.45, w), seg=(1, 1, 3), noise=0.05, chamfer=0.08, chips=1,
                        chip_depth=0.15, yaw=rng.uniform(-0.04, 0.04))
    for z in (-BRIDGE_WIDTH / 2 + 1.2, BRIDGE_WIDTH / 2 - 1.2):  # vigas embaixo
        tris += P.block(rng, (0.0, -0.95, z), (BRIDGE_LENGTH, 0.9, 0.9), seg=(8, 1, 1), noise=0.06, chamfer=0.1,
                        chips=2, chip_depth=0.2)
    return tris


def ponte_metal() -> list[Tri]:
    rng = random.Random(6302)
    tris: list[Tri] = []
    posts = 8
    for side in (-1, 1):
        z = side * (BRIDGE_WIDTH / 2 - 0.35)
        for i in range(posts):
            x = -BRIDGE_LENGTH / 2 + 0.6 + i * (BRIDGE_LENGTH - 1.2) / (posts - 1)
            tris += P.block(rng, (x, 1.5, z), (0.5, 3.3, 0.5), seg=(1, 2, 1), noise=0.02, chamfer=0.05, chips=0)
            tris += P.block(rng, (x, 3.2, z), (0.8, 0.3, 0.8), seg=(1, 1, 1), noise=0.02, chamfer=0.06, chips=0)
        for y, thick in ((3.0, 0.3), (1.7, 0.18)):  # corrimão e travessa do meio
            tris += P.block(rng, (0.0, y, z), (BRIDGE_LENGTH - 1.0, thick, thick), seg=(8, 1, 1), noise=0.02,
                            chamfer=0.03, chips=0, flat_bottom=False)
    return tris


# ------------------------------------------------------------------ raízes penduradas
def raiz(seed: int) -> list[Tri]:
    rng = random.Random(seed)

    def tube(points: list[Vec], r0: float, r1: float) -> list[Tri]:
        sides = 5
        rings = []
        for i, p in enumerate(points):
            t = i / (len(points) - 1)
            r = r0 + (r1 - r0) * t
            a_next = points[min(i + 1, len(points) - 1)]
            a_prev = points[max(i - 1, 0)]
            w, u, v = C.frame(sub(a_next, a_prev))
            rings.append([add(p, add(scale(u, math.cos(math.tau * s / sides) * r),
                                     scale(v, math.sin(math.tau * s / sides) * r))) for s in range(sides)])
        tris: list[Tri] = []
        for k in range(len(rings) - 1):
            mid = scale(add(points[k], points[k + 1]), 0.5)
            for s in range(sides):
                t2 = (s + 1) % sides
                tris.append(oriented(rings[k][s], rings[k][t2], rings[k + 1][t2], mid))
                tris.append(oriented(rings[k][s], rings[k + 1][t2], rings[k + 1][s], mid))
        top = points[0]
        below_top = add(top, (0.0, -0.3, 0.0))
        for s in range(1, sides - 1):
            tris.append(oriented(rings[0][0], rings[0][s], rings[0][s + 1], below_top))
        return tris

    def line(start: Vec, length: float, wander: float) -> list[Vec]:
        pts = [start]
        p = start
        dx, dz = rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3)
        for _ in range(int(length / 1.6)):
            dx += rng.uniform(-wander, wander)
            dz += rng.uniform(-wander, wander)
            p = add(p, (dx, -1.6, dz))
            pts.append(p)
        return pts

    main = line((0.0, 0.0, 0.0), rng.uniform(12, 20), 0.25)
    tris = tube(main, rng.uniform(0.55, 0.75), 0.08)
    for _ in range(rng.randint(2, 3)):
        start = main[rng.randint(1, max(1, len(main) // 2))]
        tris += tube(line(start, rng.uniform(4, 8), 0.35), 0.28, 0.05)
    return tris


# ------------------------------------------------------------------ Tábua dos Poceiros
def tabua() -> list[Tri]:
    rng = random.Random(6501)
    tris = P.block(rng, (0.0, 0.3, 0.1), (4.6, 0.6, 1.8), seg=(3, 1, 2), noise=0.06, chamfer=0.14, chips=2,
                   chip_depth=0.2)
    tris += P.block(rng, (0.0, 2.8, 0.0), (3.6, 4.4, 0.7), seg=(3, 4, 1), noise=0.05, chamfer=0.12, chips=4,
                    chip_depth=0.3, flat_bottom=True)
    return tris


def tabua_escrita() -> list[Tri]:
    """Linhas de runas pequenas, deitadas no plano XZ e levadas para a face da frente: (x, 0, z) -> (x, z, frente)."""
    rng = random.Random(6502)
    flat: list[Tri] = []
    rows = [4.45, 3.85, 3.25, 2.65, 2.05, 1.45]
    for r, y in enumerate(rows):
        count = 5 if r < len(rows) - 1 else 3  # a última linha é mais curta
        for c in range(count):
            x = -1.3 + c * 0.65 + rng.uniform(-0.05, 0.05)
            flat += glyph(rng, (x, y), rng.uniform(-0.08, 0.08), 0.42, 0.06)
    out: list[Tri] = []
    for tri in flat:
        # giro próprio (det +1): x fica, z vira a altura e a "normal para cima" vira -z (a frente)
        out.append(tuple((v[0], v[2], TABUA_FRENTE - v[1]) for v in tri))  # type: ignore[misc]
    return out


# ------------------------------------------------------------------ Baú do Poceiro
def bau_corpo() -> list[Tri]:
    rng = random.Random(6601)
    tris: list[Tri] = []
    boards = 3
    h = BAU_ALTURA / boards
    for i in range(boards):  # tábuas deitadas, cada uma um pouco desalinhada
        tris += P.block(rng, (rng.uniform(-0.04, 0.04), h * (i + 0.5), rng.uniform(-0.03, 0.03)),
                        (BAU_LARGURA - 0.1 * (i % 2), h - 0.06, BAU_FUNDO - 0.08 * ((i + 1) % 2)), seg=(3, 1, 2),
                        noise=0.03, chamfer=0.06, chips=1, chip_depth=0.08)
    return tris


def bau_tampa() -> list[Tri]:
    rng = random.Random(6602)
    tris: list[Tri] = []
    y0 = BAU_ALTURA
    for i, (dy, hh, inset) in enumerate(((0.0, 0.45, 0.0), (0.45, 0.45, 0.25))):
        tris += P.block(rng, (0.0, y0 + dy + hh / 2, 0.0), (BAU_LARGURA + 0.1 - inset, hh - 0.04,
                                                           BAU_FUNDO + 0.1 - inset), seg=(3, 1, 2), noise=0.03,
                        chamfer=0.08, chips=1, chip_depth=0.08)
    return tris


def bau_metal_corpo() -> list[Tri]:
    rng = random.Random(6603)
    tris: list[Tri] = []
    hw, hd = BAU_LARGURA / 2, BAU_FUNDO / 2
    for x in (-1.45, 1.45):  # duas cintas: frente e trás
        for z in (-hd - 0.04, hd + 0.04):
            tris += P.block(rng, (x, BAU_ALTURA / 2, z), (0.36, BAU_ALTURA, 0.1), seg=(1, 2, 1), noise=0.01,
                            chamfer=0.02, chips=0)
    for sx in (-1, 1):  # cantoneiras
        for sz in (-1, 1):
            tris += P.block(rng, (sx * (hw - 0.12), BAU_ALTURA / 2, sz * (hd - 0.12)), (0.36, BAU_ALTURA + 0.04, 0.36),
                            seg=(1, 2, 1), noise=0.01, chamfer=0.03, chips=0)
    tris += P.block(rng, (0.0, BAU_ALTURA - 0.45, -hd - 0.08), (0.7, 0.8, 0.14), seg=(1, 1, 1), noise=0.01,
                    chamfer=0.03, chips=0)  # fechadura
    return tris


def bau_metal_tampa() -> list[Tri]:
    rng = random.Random(6604)
    tris: list[Tri] = []
    hd = BAU_FUNDO / 2
    for x in (-1.45, 1.45):  # as cintas passam por cima da tampa
        tris += P.block(rng, (x, BAU_ALTURA + BAU_TAMPA + 0.03, 0.0), (0.36, 0.1, BAU_FUNDO + 0.16), seg=(1, 1, 2),
                        noise=0.01, chamfer=0.02, chips=0, flat_bottom=False)
        for z in (-hd - 0.09, hd + 0.09):
            tris += P.block(rng, (x, BAU_ALTURA + BAU_TAMPA / 2, z), (0.36, BAU_TAMPA, 0.1), seg=(1, 1, 1),
                            noise=0.01, chamfer=0.02, chips=0)
    return tris


# ------------------------------------------------------------------ Picareta do Último Poço
PICARETA_CABO = 6.0


def picareta_cabo() -> list[Tri]:
    rng = random.Random(6701)
    tris: list[Tri] = []
    n = 4  # o cabo em gomos levemente tortos (madeira gasta)
    for i in range(n):
        h = PICARETA_CABO / n
        tris += P.block(rng, (rng.uniform(-0.03, 0.03), h * (i + 0.5), rng.uniform(-0.03, 0.03)),
                        (0.7 - 0.04 * i, h + 0.02, 0.7 - 0.04 * i), seg=(1, 1, 1), noise=0.02, chamfer=0.08,
                        chips=1, chip_depth=0.05)
    return tris


def picareta_ferro() -> list[Tri]:
    rng = random.Random(6702)
    top = PICARETA_CABO
    tris = P.block(rng, (0.0, top - 0.3, 0.0), (0.8, 0.9, 0.7), seg=(1, 1, 1), noise=0.02, chamfer=0.08, chips=1,
                   chip_depth=0.08)  # o olho que abraça o cabo
    tris += P.block(rng, (0.0, top - 1.0, 0.0), (0.55, 0.25, 0.55), seg=(1, 1, 1), noise=0.01, chamfer=0.04,
                    chips=0)  # a cinta logo abaixo
    for side in (-1, 1):  # as duas pontas, afinando e curvando para baixo
        for x, sx, sy, sz, dy in ((0.95, 1.1, 0.55, 0.5, -0.05), (1.8, 0.8, 0.42, 0.38, -0.18),
                                  (2.45, 0.6, 0.28, 0.26, -0.36), (2.9, 0.4, 0.16, 0.16, -0.55)):
            tris += P.block(rng, (side * x, top - 0.3 + dy, 0.0), (sx, sy, sz), seg=(1, 1, 1), noise=0.015,
                            chamfer=0.05, chips=1 if x < 2 else 0, chip_depth=0.05, flat_bottom=False)
    return tris


def pieces() -> list[dict]:
    items = [
        {"name": "PortalBase_1", "tris": tiers_disc(random.Random(6001), [(0.0, 0.6, 14.0), (0.6, PORTAL_TOP, 12.2)],
                                                    28, 6), "uv": "planar"},
        {"name": "PortalRunas_1", "tris": portal_runas(), "uv": "planar", "open": True},
        {"name": "Placa_1", "tris": placa(), "uv": "planar"},
        {"name": "PlacaRuna_1", "tris": placa_runa(), "uv": "planar", "open": True},
        {"name": "PonteMadeira_1", "tris": ponte_madeira(), "uv": "planar"},
        {"name": "PonteMetal_1", "tris": ponte_metal(), "uv": "planar"},
    ]
    for i in range(1, 4):
        items.append({"name": f"Raiz_{i}", "tris": raiz(6400 + i), "uv": "planar"})
    items += [
        {"name": "Tabua_1", "tris": tabua(), "uv": "planar"},
        {"name": "TabuaEscrita_1", "tris": tabua_escrita(), "uv": "planar", "open": True},
        {"name": "BauCorpo_1", "tris": bau_corpo(), "uv": "planar"},
        {"name": "BauTampa_1", "tris": bau_tampa(), "uv": "planar"},
        {"name": "BauMetalCorpo_1", "tris": bau_metal_corpo(), "uv": "planar"},
        {"name": "BauMetalTampa_1", "tris": bau_metal_tampa(), "uv": "planar"},
        {"name": "PicaretaCabo_1", "tris": picareta_cabo(), "uv": "planar"},
        {"name": "PicaretaFerro_1", "tris": picareta_ferro(), "uv": "planar"},
    ]
    return items


if __name__ == "__main__":
    data = P.write_glb(pieces(), OUT)
    with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(data, fh, indent=1, ensure_ascii=False)
    print(f"ok: {OUT}")
