"""Malhas dos efeitos de habilidade (VFX) das classes, refeitos em 13/12 (pedido do designer: efeitos "mais atuais,
mais bem feitos", com as técnicas dos tutoriais de VFX de anime do canal BlenderBuilder: lua de corte, onda de choque,
tornado, raio, bola de fogo e partículas de anime).

Cada malha tem a UV feita para a SUA textura (scripts/vfx-texturas.py, brancas com alfa; o jogo tinge):

    malha      textura       UV
    Corte      VfxCorte      U = ao longo do arco (0 = cauda, 1 = cabeça), V = de dentro (0) para o fio (1)
    Onda       VfxOnda       U = volta, V = de dentro (0) para fora (1)
    Parede     VfxParede     U = volta, V = de baixo (0) para cima (1)
    Tornado    VfxVento      U = volta (torcida com a altura), V = de baixo para cima
    Espiral    VfxVento      U = ao longo da fita, V = através
    Sino       VfxParede     U = volta, V = da boca estreita (0, frente) para a larga (1, atrás)
    Esfera     VfxEnergia    U = volta, V = do polo de baixo ao de cima
    Domo       VfxHex        U = volta, V = da base (0) ao topo (1)
    Placa      FxRuna        quadrado 1 x 1 deitado (normal +Y)
    AsaD/AsaE  FxPena        cada pena: U = através, V = da base (0) à ponta (1)
    Espinho, Pedra, Arco, ArcoLaminas, Flecha_Haste/Ponta/Penas, Elo: sem textura (Neon colorido pelo jogo)

Coordenadas no espaço do Roblox (Y para cima, frente = -Z). Tamanho base: raio 1 (Corte, Onda, Parede, Tornado,
Espiral, Sino, Esfera, Domo) ou o tamanho de verdade (asas, arco, flecha, elo). O jogo escala pelo Size.

Roda SEM abrir o Blender:

    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/vfx.py -- <pasta>        (prévia: render das malhas com as texturas)
    ... --python scripts/blender/vfx.py -- --glb           (lobby1-claude-code/modelos/equipamentos/Vfx.glb + .json)

O .json traz o centro e o tamanho da caixa de cada malha ("Vfx_<nome>"); scripts/classes-vfx-modelos.luau monta
ReplicatedStorage.ClasseFxModelos.Vfx com eles (o importador gira 180° em Y: cada peça leva CFrame.Angles(0, π, 0)).
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lobby1_blender as LB  # noqa: E402

GLB = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "equipamentos", "Vfx.glb")
TEX = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "animacoes")
PREFIX = "Vfx_"


def smoothstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------------------------------------------- construção


def build(name, verts, faces, uvs, col, smooth=True):
    """verts no espaço do Roblox; uvs: uma lista (u, v) por canto de cada face (mesma ordem de `faces`)."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(LB.rb(*p)) for p in verts], [], [tuple(f) for f in faces])
    me.update()
    layer = me.uv_layers.new(name="UVMap")
    k = 0
    for poly in me.polygons:
        for li in poly.loop_indices:
            layer.data[li].uv = uvs[k]
            k += 1
    for poly in me.polygons:
        poly.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    return ob


def surface(name, fn, nu, nv, col, uv=None, smooth=True, flip=False):
    """Grade (nu x nv quadrados) de fn(u, v) -> ponto do Roblox; uv(u, v) -> (U, V) (padrão: os próprios u, v).
    A costura (u = 0 e u = 1) fica com vértices duplicados: a UV não pula."""
    verts, faces, uvs = [], [], []
    idx = {}
    for j in range(nv + 1):
        for i in range(nu + 1):
            u, v = i / nu, j / nv
            idx[i, j] = len(verts)
            verts.append(fn(u, v))
    for j in range(nv):
        for i in range(nu):
            quad = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            if flip:
                quad.reverse()
            faces.append([idx[q] for q in quad])
            for qi, qj in quad:
                u, v = qi / nu, qj / nv
                uvs.append(uv(u, v) if uv else (u, v))
    return build(name, verts, faces, uvs, col, smooth)


def orient(ob, expect):
    """Vira as faces se a maioria aponta contra `expect(centro_no_roblox) -> direção` (malhas abertas)."""
    me = ob.data
    votes = 0
    for poly in me.polygons:
        c = LB.to_roblox(poly.center)
        n = LB.to_roblox(poly.normal)
        e = expect(c)
        votes += 1 if (n[0] * e[0] + n[1] * e[1] + n[2] * e[2]) >= 0 else -1
    if votes < 0:
        LB.flip(ob)
        me.update()


# ---------------------------------------------------------------------------------------------------- malhas

CUT_FROM, CUT_TO = math.radians(-115), math.radians(115)


def corte(col):
    """Lua de corte: arco de 230° em volta do eixo Y (varre da esquerda, passa pela frente -Z, termina na direita),
    raio de fora 1, grossura máxima 0,36 perto da cabeça, pontas finas. A parte de dentro desce um pouco (tigela)."""

    def width(u):
        return 0.36 * math.sin(math.pi * u**1.4) ** 0.75

    def fn(u, v):
        th = CUT_FROM + (CUT_TO - CUT_FROM) * u
        w = width(u)
        r = 1 - w * (1 - v)
        y = -0.12 * (1 - v) * w / 0.36
        return (r * math.sin(th), y, -r * math.cos(th))

    ob = surface(PREFIX + "Corte", fn, 72, 4, col)
    orient(ob, lambda c: (0, 1, 0))
    return ob


def onda(col):
    def fn(u, v):
        th = 2 * math.pi * u
        r = 0.55 + 0.45 * v
        return (r * math.cos(th), -0.04 * v, r * math.sin(th))  # cone raso: sem espessura zero na caixa

    ob = surface(PREFIX + "Onda", fn, 72, 3, col)
    orient(ob, lambda c: (0, 1, 0))
    return ob


def parede(col):
    def fn(u, v):
        th = 2 * math.pi * u
        r = 1 + 0.18 * v**1.5
        return (r * math.cos(th), v, r * math.sin(th))

    ob = surface(PREFIX + "Parede", fn, 48, 6, col)
    orient(ob, lambda c: (c[0], 0, c[2]))
    return ob


def tornado(col):
    """Funil torcido: estreito embaixo (raio 0,18), largo em cima (1); três gomos que giram com a altura."""

    def fn(u, v):
        th = 2 * math.pi * u
        phi = th - 1.6 * math.pi * v
        r = (0.18 + 0.82 * v**1.25) * (1 + 0.07 * math.sin(3 * phi))
        return (r * math.cos(th), v, r * math.sin(th))

    ob = surface(PREFIX + "Tornado", fn, 48, 16, col, uv=lambda u, v: (u + 0.6 * v, v))
    orient(ob, lambda c: (c[0], 0, c[2]))
    return ob


def espiral(col):
    """Fita em hélice em volta do eixo Z, de z = 0 a z = -1 (a frente), raio 1, 2,2 voltas; afina nas pontas."""
    turns = 2.2

    def fn(u, v):
        a = 2 * math.pi * turns * u
        w = 0.24 * math.sin(math.pi * u) ** 0.5
        r = 1 + 0.12 * (v - 0.5)
        return (r * math.cos(a), r * math.sin(a), -u - (v - 0.5) * w)

    ob = surface(PREFIX + "Espiral", fn, 120, 2, col)
    orient(ob, lambda c: (c[0], c[1], 0))
    return ob


def sino(col):
    """Anel de pressão (bum sônico): boca estreita na frente (z = 0, raio 0,45) abrindo para trás (z = 0,6, raio 1)."""

    def fn(u, v):
        th = 2 * math.pi * u
        r = 0.45 + 0.55 * v**0.6
        return (r * math.cos(th), r * math.sin(th), 0.6 * v)

    ob = surface(PREFIX + "Sino", fn, 48, 6, col)
    orient(ob, lambda c: (c[0], c[1], 0))
    return ob


def esfera(col):
    def fn(u, v):
        th = 2 * math.pi * u
        phi = math.pi * (v - 0.5)
        return (math.cos(phi) * math.cos(th), math.sin(phi), math.cos(phi) * math.sin(th))

    ob = surface(PREFIX + "Esfera", fn, 40, 20, col)
    orient(ob, lambda c: c)
    return ob


def domo(col):
    def fn(u, v):
        th = 2 * math.pi * u
        phi = 0.5 * math.pi * v
        return (math.cos(phi) * math.cos(th), math.sin(phi), math.cos(phi) * math.sin(th))

    ob = surface(PREFIX + "Domo", fn, 40, 10, col)
    orient(ob, lambda c: c)
    return ob


def placa(col):
    # pirâmide rasíssima (miolo 0,01 acima): a caixa não fica com espessura zero
    verts = [(-0.5, 0, -0.5), (0.5, 0, -0.5), (0.5, 0, 0.5), (-0.5, 0, 0.5), (0, 0.01, 0)]
    corner_uv = [(0, 1), (1, 1), (1, 0), (0, 0)]
    faces, uvs = [], []
    for i in range(4):
        a, b = i, (i + 1) % 4
        faces.append([a, 4, b])
        uvs += [corner_uv[a], (0.5, 0.5), corner_uv[b]]
    ob = build(PREFIX + "Placa", verts, faces, uvs, col, smooth=False)
    orient(ob, lambda c: (0, 1, 0))
    return ob


def espinho(col):
    """Espinho de cristal de 6 lados: base (raio 0,3) em y = 0, barriga em y = 0,22, ponta em y = 1."""
    verts, faces, uvs = [], [], []
    sides = 6
    rings = [(0.0, 0.26, 0.0), (0.22, 0.34, math.pi / sides)]
    for y, r, off in rings:
        for i in range(sides):
            a = 2 * math.pi * i / sides + off
            verts.append((r * math.cos(a), y, r * math.sin(a)))
    tip = len(verts)
    verts.append((0.03, 1.0, 0.0))
    for i in range(sides):
        a, b = i, (i + 1) % sides
        c, d = sides + i, sides + (i + 1) % sides
        faces.append([a, b, d, c])
        uvs += [(i / sides, 0), ((i + 1) / sides, 0), ((i + 1) / sides, 0.22), (i / sides, 0.22)]
        faces.append([c, d, tip])
        uvs += [(i / sides, 0.22), ((i + 1) / sides, 0.22), ((i + 0.5) / sides, 1)]
    ob = build(PREFIX + "Espinho", verts, faces, uvs, col, smooth=False)
    orient(ob, lambda c: (c[0], 0.2, c[2]))
    return ob


def pedra(col):
    """Lasca de rocha (destroços que saltam do chão): icosfera amassada, faces chapadas, ~1 stud."""
    from mathutils import noise

    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.5)
    for v in bm.verts:
        p = v.co
        k = 1 + 0.35 * noise.noise(Vector((p.x * 2.3 + 4, p.y * 2.3, p.z * 2.3 - 1)))
        v.co = Vector((p.x * k * 1.15, p.y * k * 0.8, p.z * k))
    me = bpy.data.meshes.new(PREFIX + "Pedra")
    bm.to_mesh(me)
    bm.free()
    me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        poly.use_smooth = False
    ob = bpy.data.objects.new(PREFIX + "Pedra", me)
    col.objects.link(ob)
    LB.recalc_normals(ob)
    return ob


def asa(col, side):
    """Asa de penas (Ícaro), já no tamanho do jogo: 9 penas saindo de um "braço" da asa, abertas de quase
    horizontal (para fora) a quase vertical, com a ponta curvada para trás (+Z). Origem = ombro. side = 1 (direita,
    +X) ou -1 (esquerda, espelhada)."""
    verts, faces, uvs = [], [], []
    count = 9
    nl, nw = 6, 2
    for k in range(count):
        t = k / (count - 1)
        angle = math.radians(-8 + 100 * t)
        length = 2.3 + 2.0 * math.sin(math.pi * (0.25 + 0.75 * (1 - t)) * 0.9) + 0.6 * (1 - t)
        base = Vector((0.25 + 1.5 * (1 - t) ** 0.8, 0.35 + 1.1 * t, 0.05 * k))
        d = Vector((math.cos(angle), math.sin(angle), 0.12))
        d.normalize()
        across = Vector((-math.sin(angle), math.cos(angle), 0))
        width = 0.62 + 0.18 * (1 - t)
        start = len(verts)
        for j in range(nl + 1):
            s = j / nl
            centre = base + d * (length * s) + Vector((0, 0, 0.7 * s * s))
            half = width * 0.5 * (0.35 + 0.65 * math.sin(math.pi * min(0.15 + s * 0.85, 1.0)) ** 0.7)
            for i in range(nw + 1):
                a = i / nw - 0.5
                p = centre + across * (a * 2 * half)
                verts.append((side * p.x, p.y, p.z))
        for j in range(nl):
            for i in range(nw):
                q = [start + j * (nw + 1) + i, start + j * (nw + 1) + i + 1,
                     start + (j + 1) * (nw + 1) + i + 1, start + (j + 1) * (nw + 1) + i]
                corners = [(i / nw, j / nl), ((i + 1) / nw, j / nl), ((i + 1) / nw, (j + 1) / nl), (i / nw, (j + 1) / nl)]
                if side < 0:
                    q.reverse()
                    corners.reverse()
                faces.append(q)
                uvs += corners
    ob = build(PREFIX + ("AsaD" if side > 0 else "AsaE"), verts, faces, uvs, col, smooth=True)
    orient(ob, lambda c: (0, 0, -1))
    return ob


def arco(col):
    """Arco espiritual de Ícaro (10 studs de altura): empunhadura na origem, braços curvando para a frente e pontas
    voltando para trás (+Z), onde a corda (Beam no jogo) passa em z = 2,2. Corte elíptico que afina nas pontas."""
    nt, ns = 64, 10

    def centre(t):  # t de -1 (embaixo) a 1 (em cima)
        z = -1.6 * (1 - t * t) + 0.6 * smoothstep(0.72, 1.0, abs(t)) + 1.6
        return Vector((0.0, 5.0 * t, z))

    verts, faces, uvs = [], [], []
    for j in range(nt + 1):
        t = -1 + 2 * j / nt
        c = centre(t)
        tangent = (centre(min(t + 0.01, 1)) - centre(max(t - 0.01, -1))).normalized()
        side = Vector((1, 0, 0))
        normal = tangent.cross(side).normalized()
        grip = 1 + 0.45 * math.exp(-((t / 0.12) ** 2))
        wx = 0.22 * (1 - 0.55 * abs(t)) * grip
        wz = 0.34 * (1 - 0.5 * abs(t)) * grip
        for i in range(ns + 1):
            a = 2 * math.pi * i / ns
            p = c + side * (math.cos(a) * wx) + normal * (math.sin(a) * wz)
            verts.append(tuple(p))
    for j in range(nt):
        for i in range(ns):
            q = [j * (ns + 1) + i, j * (ns + 1) + i + 1, (j + 1) * (ns + 1) + i + 1, (j + 1) * (ns + 1) + i]
            faces.append(q)
            uvs += [(i / ns, j / nt), ((i + 1) / ns, j / nt), ((i + 1) / ns, (j + 1) / nt), (i / ns, (j + 1) / nt)]
    ob = build(PREFIX + "Arco", verts, faces, uvs, col, smooth=True)
    LB.recalc_normals(ob)

    # lâminas de luz nas costas dos braços (enfeite em forma de pena, outra cor no jogo)
    verts, faces, uvs = [], [], []
    for sgn in (-1, 1):
        for k, (t0, t1, out) in enumerate(((0.28, 0.62, 1.1), (0.5, 0.86, 0.9), (0.7, 0.98, 0.6))):
            a, b = centre(sgn * t0), centre(sgn * t1)
            mid = centre(sgn * (t0 + t1) / 2)
            tip = mid + Vector((0.06 * (1 if k % 2 == 0 else -1), sgn * 0.5, -out))
            base = len(verts)
            verts += [tuple(a), tuple(tip), tuple(b)]
            faces.append([base, base + 1, base + 2])
            uvs += [(0, 0), (0.5, 1), (1, 0)]
    blades = build(PREFIX + "ArcoLaminas", verts, faces, uvs, col, smooth=False)
    return ob, blades


def flecha(col):
    """Flecha de 2,6 studs (haste de z = 1,3 a -1,3; frente = -Z), ponta de 4 lâminas e 3 penas."""
    sides = 6
    haste = surface(PREFIX + "Flecha_Haste",
                    lambda u, v: (0.06 * math.cos(2 * math.pi * u), 0.06 * math.sin(2 * math.pi * u), 1.3 - 2.6 * v),
                    sides, 1, col)
    orient(haste, lambda c: (c[0], c[1], 0))

    verts = [(0, 0, -1.85), (0, 0, -1.26)]
    for i in range(4):
        a = math.pi / 2 * i
        verts.append((0.21 * math.cos(a), 0.21 * math.sin(a), -1.42))
    faces, uvs = [], []
    for i in range(4):
        r0, r1 = 2 + i, 2 + (i + 1) % 4
        faces.append([0, r0, r1])
        uvs += [(0.5, 1), (0, 0.3), (1, 0.3)]
        faces.append([1, r1, r0])
        uvs += [(0.5, 0), (1, 0.3), (0, 0.3)]
    ponta = build(PREFIX + "Flecha_Ponta", verts, faces, uvs, col, smooth=False)
    LB.recalc_normals(ponta)

    verts, faces, uvs = [], [], []
    for k in range(3):
        a = 2 * math.pi * k / 3 + math.pi / 2
        out = Vector((math.cos(a), math.sin(a), 0))
        base = len(verts)
        pts = [Vector((0, 0, 0.72)) + out * 0.05, Vector((0, 0, 0.72)) + out * 0.14 + Vector((0, 0, 0.12)),
               Vector((0, 0, 1.22)) + out * 0.27, Vector((0, 0, 1.3)) + out * 0.05]
        verts += [tuple(p) for p in pts]
        faces.append([base, base + 1, base + 2, base + 3])
        uvs += [(0, 0), (0.3, 0.2), (1, 1), (0, 1)]
    penas = build(PREFIX + "Flecha_Penas", verts, faces, uvs, col, smooth=False)
    return haste, ponta, penas


def elo(col):
    """Elo de corrente (estádio): 0,7 de comprimento em Z, 0,42 de largura em X, arame de raio 0,07."""
    a, rr, wire = 0.14, 0.14, 0.07
    n_path, n_tube = 28, 8
    path = []
    for i in range(n_path):
        s = i / n_path * 4  # 4 trechos: reta, curva, reta, curva
        if s < 1:
            p, t = Vector((rr, 0, a - 2 * a * s)), Vector((0, 0, -1))
        elif s < 2:
            ang = math.pi * (s - 1)
            p = Vector((rr * math.cos(ang), 0, -a - rr * math.sin(ang)))
            t = Vector((-math.sin(ang), 0, -math.cos(ang)))
        elif s < 3:
            p, t = Vector((-rr, 0, -a + 2 * a * (s - 2))), Vector((0, 0, 1))
        else:
            ang = math.pi * (s - 3)
            p = Vector((-rr * math.cos(ang), 0, a + rr * math.sin(ang)))
            t = Vector((math.sin(ang), 0, math.cos(ang)))
        path.append((p, t))
    verts, faces, uvs = [], [], []
    for p, t in path:
        n = t.cross(Vector((0, 1, 0))).normalized()
        for j in range(n_tube):
            ang = 2 * math.pi * j / n_tube
            verts.append(tuple(p + n * (math.cos(ang) * wire) + Vector((0, 1, 0)) * (math.sin(ang) * wire)))
    for i in range(n_path):
        for j in range(n_tube):
            i2, j2 = (i + 1) % n_path, (j + 1) % n_tube
            faces.append([i * n_tube + j, i2 * n_tube + j, i2 * n_tube + j2, i * n_tube + j2])
            uvs += [(0, 0), (1, 0), (1, 1), (0, 1)]
    ob = build(PREFIX + "Elo", verts, faces, uvs, col, smooth=True)
    LB.recalc_normals(ob)
    return ob


def build_all():
    col = LB.collection("VFX")
    obs = [corte(col), onda(col), parede(col), tornado(col), espiral(col), sino(col), esfera(col), domo(col),
           placa(col), espinho(col), pedra(col), asa(col, 1), asa(col, -1)]
    obs += list(arco(col))
    obs += list(flecha(col))
    obs.append(elo(col))
    return obs


# ---------------------------------------------------------------------------------------------------- prévia

PREVIEW = {  # malha -> (textura, cor, posição na grade, escala)
    "Corte": ("VfxCorte", (0.26, 0.66, 0.96), 0, 2.6),
    "Onda": ("VfxOnda", (1.0, 0.84, 0.29), 1, 2.4),
    "Parede": ("VfxParede", (1.0, 0.76, 0.23), 2, 1.8),
    "Tornado": ("VfxVento", (0.36, 0.95, 0.69), 3, 2.4),
    "Espiral": ("VfxVento", (0.61, 0.42, 1.0), 4, 1.4),
    "Sino": ("VfxParede", (0.36, 0.9, 1.0), 5, 1.8),
    "Esfera": ("VfxEnergia", (0.61, 0.42, 1.0), 6, 1.5),
    "Domo": ("VfxHex", (0.36, 0.9, 1.0), 7, 1.8),
    "Placa": ("FxRuna", (1.0, 0.76, 0.23), 8, 3.2),
    "Espinho": (None, (0.36, 0.9, 1.0), 9, 2.0),
    "Pedra": (None, (0.45, 0.42, 0.4), 10, 1.4),
    "AsaD": ("FxPena", (1.0, 0.85, 0.4), 11, 0.5),
    "AsaE": ("FxPena", (1.0, 0.85, 0.4), 11, 0.5),
    "Arco": (None, (1.0, 0.76, 0.23), 12, 0.3),
    "ArcoLaminas": (None, (0.36, 0.9, 1.0), 12, 0.3),
    "Flecha_Haste": (None, (0.48, 0.33, 0.2), 13, 1.0),
    "Flecha_Ponta": (None, (0.36, 0.95, 0.69), 13, 1.0),
    "Flecha_Penas": (None, (0.36, 0.95, 0.69), 13, 1.0),
    "Elo": (None, (0.61, 0.42, 1.0), 14, 3.0),
}


def preview_material(name, texture, rgb):
    mat = bpy.data.materials.new("Prev_" + name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    emit.inputs[1].default_value = 2.2
    mix = nt.nodes.new("ShaderNodeMixShader")
    transp = nt.nodes.new("ShaderNodeBsdfTransparent")
    rgb_node = nt.nodes.new("ShaderNodeRGB")
    rgb_node.outputs[0].default_value = (*rgb, 1)
    if texture:
        img = bpy.data.images.load(os.path.join(TEX, texture + ".png"), check_existing=True)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        mult = nt.nodes.new("ShaderNodeMix")
        mult.data_type = "RGBA"
        mult.blend_type = "MULTIPLY"
        mult.inputs[0].default_value = 1.0
        nt.links.new(tex.outputs["Color"], mult.inputs[6])
        nt.links.new(rgb_node.outputs[0], mult.inputs[7])
        nt.links.new(mult.outputs[2], emit.inputs[0])
        nt.links.new(tex.outputs["Alpha"], mix.inputs[0])
    else:
        nt.links.new(rgb_node.outputs[0], emit.inputs[0])
        mix.inputs[0].default_value = 0.92
    nt.links.new(transp.outputs[0], mix.inputs[1])
    nt.links.new(emit.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs[0])
    for attr, value in (("surface_render_method", "BLENDED"), ("blend_method", "BLEND")):
        if hasattr(mat, attr):
            try:
                setattr(mat, attr, value)
            except (TypeError, AttributeError):
                pass
    if hasattr(mat, "use_backface_culling"):
        mat.use_backface_culling = False
    return mat


def preview(objects, out_dir):
    scene = bpy.context.scene
    for ob in objects:
        key = ob.name[len(PREFIX):]
        texture, rgb, slot, scale = PREVIEW[key]
        ob.data.materials.clear()
        ob.data.materials.append(preview_material(key, texture, rgb))
        col_i, row_i = slot % 5, slot // 5
        ob.scale = (scale, scale, scale)
        ob.location = LB.rb(col_i * 7 - 14, -row_i * 7 + 7, 0)
        if key == "Corte":
            ob.rotation_euler = (math.radians(70), 0, 0)
        elif key in ("Onda", "Placa"):
            ob.rotation_euler = (math.radians(65), 0, 0)
        elif key in ("Espiral", "Sino"):
            ob.rotation_euler = (0, 0, math.radians(40))
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1500, 900
    scene.render.film_transparent = False
    world = scene.world or bpy.data.worlds.new("Mundo")
    scene.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.012, 0.01, 0.03, 1)
    cam_data = bpy.data.cameras.new("VfxCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 38
    cam = bpy.data.objects.new("VfxCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (0, -40, 0)
    cam.rotation_euler = (math.radians(90), 0, 0)
    scene.camera = cam
    os.makedirs(out_dir, exist_ok=True)
    scene.render.filepath = os.path.join(out_dir, "vfx_malhas.png")
    bpy.ops.render.render(write_still=True)
    print("PREVIA", scene.render.filepath)


def export(objects, path):
    boxes = LB.export_glb(objects, path)
    with open(os.path.splitext(path)[0] + ".json", "w", encoding="utf-8", newline="\n") as fh:
        json.dump(boxes, fh, indent=1, ensure_ascii=False)
    tris = sum(LB.triangles(ob) for ob in objects)
    print("GLB", path, len(objects), "malhas", tris, "triângulos")
    for name, box in sorted(boxes.items()):
        print(name, box)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    objs = build_all()
    if args and args[0] == "--glb":
        export(objs, os.path.abspath(args[1]) if len(args) > 1 else GLB)
    else:
        preview(objs, os.path.abspath(args[0]) if args else os.path.join(LB.ROOT, "build", "vfx-previa"))
