"""Peças dos ambientes da Torre 1 (Caverna das Profundezas; Guia de Designer, seção 5 > Ambientes).

Mesmo caminho das peças do lobby (scripts/lobby1-pedras.py): malha por código → GLB → upload (asset na conta do
Filipe) → cache em ServerStorage.Torre1Modelos.Ambientes pelo scripts/torre1-ambientes.luau → o jogo (CavernDecor)
clona. Low poly, faces chapadas (padrão visual do jogo).

Peças (coordenadas locais: a base de cada peça na origem, Y para cima, 1 unidade = 1 stud):
- Drusa_1..4: grupo de cristais (um maior no meio, menores inclinados para fora), em TRÊS malhas por tom de face
  (DrusaClaro / DrusaMedio / DrusaEscuro), como o Coração do Abismo: Neon puro vira borrão.
- Errante_1..2: Cristal Errante (Veios da Fenda): cristal de duas pontas que flutua; mesmos três tons.
- Rachadura_1..4: rachadura de lava no chão (só a face de cima, plana, em y = 0): tronco em zigue-zague que afina nas
  pontas, com galhos. Deitada no chão = lava; de pé numa parede = Veio roxo (Veios da Fenda).
- PocaLava_1..2: poça de lava (disco irregular plano, só a face de cima).
- TufoMusgo_1..3: almofada de musgo (domo baixo e irregular).
- BrotoHaste_1..3 + BrotoBulbo_1..3: Musgo-Lume (tufo de hastes finas com bulbos que brilham; as duas malhas de cada
  número se encaixam).

Uso (na raiz do projeto):  python scripts/torre1-ambientes.py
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
OUT = os.path.join(OUT_DIR, "AmbientesTorre1.glb")
OUT_JSON = os.path.join(OUT_DIR, "AmbientesTorre1.json")

P.BUDGET.update({
    "DrusaClaro": 600, "DrusaMedio": 600, "DrusaEscuro": 600,
    "ErranteClaro": 200, "ErranteMedio": 200, "ErranteEscuro": 200,
    "Rachadura": 400, "PocaLava": 200, "TufoMusgo": 400, "BrotoHaste": 400, "BrotoBulbo": 400,
})


# ------------------------------------------------------------------ cristais
def drusa(seed: int) -> list[Tri]:
    rng = random.Random(seed)
    base_y = -0.6  # um pouco enterrada
    tris = C.crystal(rng, (0.0, base_y, 0.0), C.tilted(rng, rng.uniform(0, math.tau), rng.uniform(0.0, 0.15)),
                     rng.uniform(1.1, 1.5), rng.uniform(7.5, 11.0), sides=6, tip=0.3)
    count = rng.randint(4, 6)
    for n in range(count):
        a = n * math.tau / count + rng.uniform(-0.35, 0.35)
        d = rng.uniform(1.2, 2.4)
        b = (math.cos(a) * d, base_y, math.sin(a) * d)
        tris += C.crystal(rng, b, C.tilted(rng, a, rng.uniform(0.35, 0.8)), rng.uniform(0.5, 0.95),
                          rng.uniform(2.5, 6.0), sides=rng.choice([5, 6]), tip=0.32)
    return tris


def errante(seed: int) -> list[Tri]:
    rng = random.Random(seed)
    radius, height = rng.uniform(0.9, 1.2), rng.uniform(3.0, 4.0)
    up = C.tilted(rng, rng.uniform(0, math.tau), rng.uniform(0.05, 0.2))
    down = (-up[0], -up[1], -up[2])
    # duas pontas a partir do meio (o corpo de uma encosta no da outra)
    return (C.crystal(rng, (0.0, 0.0, 0.0), up, radius, height, sides=6, tip=0.38)
            + C.crystal(rng, (0.0, 0.0, 0.0), down, radius, height * 0.7, sides=6, tip=0.45))


# ------------------------------------------------------------------ rachaduras e poças (só a face de cima)
def _ribbon(points: list[tuple[float, float]], widths: list[float]) -> list[Tri]:
    """Fita plana (y = 0) ao longo de uma linha; a largura de cada ponto vem de `widths`."""
    left, right = [], []
    for i, (x, z) in enumerate(points):
        a = points[max(i - 1, 0)]
        b = points[min(i + 1, len(points) - 1)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dz) or 1.0
        px, pz = -dz / length, dx / length
        w = widths[i] / 2
        left.append((x + px * w, 0.0, z + pz * w))
        right.append((x - px * w, 0.0, z - pz * w))
    below = (0.0, -1.0, 0.0)
    tris: list[Tri] = []
    for i in range(len(points) - 1):
        inside = add(scale(add(left[i], right[i + 1]), 0.5), below)
        tris.append(oriented(left[i], right[i], right[i + 1], inside))
        tris.append(oriented(left[i], right[i + 1], left[i + 1], inside))
    return tris


def _crack_line(rng: random.Random, start: tuple[float, float], angle: float, length: float, step: float,
                wander: float) -> list[tuple[float, float]]:
    pts = [start]
    x, z = start
    for _ in range(max(2, int(length / step))):
        angle += rng.uniform(-wander, wander)
        x += math.cos(angle) * step
        z += math.sin(angle) * step
        pts.append((x, z))
    return pts


def _taper(n: int, w: float, rng: random.Random) -> list[float]:
    out = []
    for i in range(n):
        t = i / (n - 1)
        out.append(max(0.08, w * math.sin(math.pi * t) ** 0.6 * rng.uniform(0.75, 1.15)))
    return out


def rachadura(seed: int) -> list[Tri]:
    rng = random.Random(seed)
    length = rng.uniform(16, 26)
    angle = rng.uniform(0, math.tau)
    start = (-math.cos(angle) * length / 2, -math.sin(angle) * length / 2)
    trunk = _crack_line(rng, start, angle, length, 1.6, 0.55)
    tris = _ribbon(trunk, _taper(len(trunk), rng.uniform(1.0, 1.5), rng))
    for _ in range(rng.randint(2, 4)):
        i = rng.randint(2, len(trunk) - 3)
        side = rng.choice([-1, 1])
        branch = _crack_line(rng, trunk[i], angle + side * rng.uniform(0.5, 1.1), rng.uniform(4, 9), 1.3, 0.6)
        widths = [w * 0.6 for w in _taper(len(branch), rng.uniform(0.6, 0.9), rng)]
        widths[0] = max(widths[0], 0.4)  # nasce com a largura do tronco
        tris += _ribbon(branch, widths)
    return tris


def poca(seed: int) -> list[Tri]:
    rng = random.Random(seed)
    sides = 14
    radius = rng.uniform(5.0, 7.0)
    a0 = rng.uniform(0, math.tau)
    pts = []
    for i in range(sides):
        a = a0 + math.tau * i / sides
        r = radius * (0.75 + 0.35 * rng.random()) * (1.15 if i % 5 == 0 else 1.0)
        pts.append((math.cos(a) * r, 0.0, math.sin(a) * r * 0.8))
    center = (0.0, 0.0, 0.0)
    below = (0.0, -1.0, 0.0)
    return [oriented(center, pts[i], pts[(i + 1) % sides], below) for i in range(sides)]


# ------------------------------------------------------------------ musgo
def tufo(seed: int) -> list[Tri]:
    """Almofada de musgo: domo baixo de anéis irregulares."""
    rng = random.Random(seed)
    sides = 10
    rx, rz, h = rng.uniform(2.6, 3.6), rng.uniform(2.0, 3.0), rng.uniform(1.0, 1.6)
    jitter = [rng.uniform(0.75, 1.2) for _ in range(sides)]
    levels = [(-0.3, 1.0), (h * 0.45, 0.9), (h * 0.85, 0.55)]
    rings = []
    for y, k in levels:
        ring = []
        for i in range(sides):
            a = math.tau * i / sides
            j = jitter[i] * rng.uniform(0.92, 1.08)
            ring.append((math.cos(a) * rx * k * j, y + rng.uniform(-0.1, 0.1), math.sin(a) * rz * k * j))
        rings.append(ring)
    top = (rng.uniform(-0.3, 0.3), h, rng.uniform(-0.3, 0.3))
    inside = (0.0, h * 0.3, 0.0)
    tris: list[Tri] = []
    for lo, hi in zip(rings, rings[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            tris.append(oriented(lo[i], lo[j], hi[j], inside))
            tris.append(oriented(lo[i], hi[j], hi[i], inside))
    for i in range(sides):
        tris.append(oriented(rings[-1][i], rings[-1][(i + 1) % sides], top, inside))
        tris.append(oriented(rings[0][i], rings[0][(i + 1) % sides], (0.0, -0.3, 0.0), inside))
    return tris


def _prism(a: Vec, b: Vec, r: float, sides: int = 4) -> list[Tri]:
    w, u, v = C.frame(sub(b, a))
    ring_a = [add(a, add(scale(u, math.cos(math.tau * i / sides) * r), scale(v, math.sin(math.tau * i / sides) * r)))
              for i in range(sides)]
    ring_b = [add(b, add(scale(u, math.cos(math.tau * i / sides) * r * 0.6),
                         scale(v, math.sin(math.tau * i / sides) * r * 0.6))) for i in range(sides)]
    inside = scale(add(a, b), 0.5)
    tris: list[Tri] = []
    for i in range(sides):
        j = (i + 1) % sides
        tris.append(oriented(ring_a[i], ring_a[j], ring_b[j], inside))
        tris.append(oriented(ring_a[i], ring_b[j], ring_b[i], inside))
    for i in range(1, sides - 1):
        tris.append(oriented(ring_a[0], ring_a[i], ring_a[i + 1], inside))
        tris.append(oriented(ring_b[0], ring_b[i], ring_b[i + 1], inside))
    return tris


def _bulb(c: Vec, r: float, rng: random.Random) -> list[Tri]:
    """Bulbo: octaedro um pouco alongado e torto (6 vértices, 8 faces)."""
    k = rng.uniform(1.2, 1.5)
    pts = [add(c, p) for p in ((r, 0, 0), (-r, 0, 0), (0, r * k, 0), (0, -r * 0.8, 0), (0, 0, r), (0, 0, -r))]
    faces = [(0, 2, 4), (4, 2, 1), (1, 2, 5), (5, 2, 0), (0, 4, 3), (4, 1, 3), (1, 5, 3), (5, 0, 3)]
    return [oriented(pts[a], pts[b], pts[d], c) for a, b, d in faces]


def broto(seed: int) -> tuple[list[Tri], list[Tri]]:
    rng = random.Random(seed)
    stems: list[Tri] = []
    bulbs: list[Tri] = []
    for _ in range(rng.randint(6, 9)):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.0, 1.6)
        base = (math.cos(a) * d, -0.3, math.sin(a) * d)
        h = rng.uniform(1.0, 2.6)
        lean = rng.uniform(0.1, 0.45)
        tip = add(base, (math.cos(a) * h * lean, h, math.sin(a) * h * lean))
        stems += _prism(base, tip, rng.uniform(0.07, 0.12))
        bulbs += _bulb(tip, rng.uniform(0.18, 0.32), rng)
    return stems, bulbs


def pieces() -> list[dict]:
    items: list[dict] = []
    for i in range(1, 5):
        light, mid, dark = C.tones(drusa(5100 + i))
        items += [
            {"name": f"DrusaClaro_{i}", "tris": light, "uv": "planar", "open": True},
            {"name": f"DrusaMedio_{i}", "tris": mid, "uv": "planar", "open": True},
            {"name": f"DrusaEscuro_{i}", "tris": dark, "uv": "planar", "open": True},
        ]
    for i in range(1, 3):
        light, mid, dark = C.tones(errante(5200 + i))
        items += [
            {"name": f"ErranteClaro_{i}", "tris": light, "uv": "planar", "open": True},
            {"name": f"ErranteMedio_{i}", "tris": mid, "uv": "planar", "open": True},
            {"name": f"ErranteEscuro_{i}", "tris": dark, "uv": "planar", "open": True},
        ]
    for i in range(1, 5):
        items.append({"name": f"Rachadura_{i}", "tris": rachadura(5300 + i), "uv": "planar", "open": True})
    for i in range(1, 3):
        items.append({"name": f"PocaLava_{i}", "tris": poca(5400 + i), "uv": "planar", "open": True})
    for i in range(1, 4):
        items.append({"name": f"TufoMusgo_{i}", "tris": tufo(5500 + i), "uv": "planar"})
    for i in range(1, 4):
        stems, bulbs = broto(5600 + i)
        items.append({"name": f"BrotoHaste_{i}", "tris": stems, "uv": "planar"})
        items.append({"name": f"BrotoBulbo_{i}", "tris": bulbs, "uv": "planar"})
    return items


if __name__ == "__main__":
    data = P.write_glb(pieces(), OUT)
    with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(data, fh, indent=1, ensure_ascii=False)
    print(f"ok: {OUT}")
