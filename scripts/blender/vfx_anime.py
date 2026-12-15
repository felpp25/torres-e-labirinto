"""Malhas de efeito "anime" entalhadas por ruído (VFX v3, 13/12), com a técnica dos tutoriais do canal BlenderBuilder
que o designer mandou (lobby1-claude-code/../Referencias de VFX):

    malha base bem subdividida -> peso por vértice = ruído de nuvem (Vertex Weight Edit com textura Clouds)
    -> Mask pelo peso (limiar ~0,4-0,57, com "Smooth": corta no contorno) -> Smooth (0,5 x 30) -> Simple Deform Twist

O resultado são FITAS RASGADAS na própria malha (o "rasgado" não vem da textura). Várias cópias com limiares
diferentes viram camadas: núcleo branco, meio claro, fora na cor, e uma camada PRETA (emissão 0) para contraste.

Aqui o peso é calculado em Python (mathutils.noise, coordenadas escolhidas por malha: o ruído alongado ao longo do giro
vira riscos) e o Mask/Smooth/Twist são os modificadores de verdade do Blender, aplicados na exportação.

Coordenadas no espaço do Roblox (Y para cima, frente = -Z), tamanho base raio 1. Malhas sem textura: o jogo pinta
(Neon colorido; a camada escura é SmoothPlastic preta).

Roda SEM abrir o Blender:
    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/vfx_anime.py -- <pasta>        (prévia PNG, emissão sobre fundo escuro)
    ... --python scripts/blender/vfx_anime.py -- --glb [arquivo] (GLB + .json com centro e caixa de cada malha)
"""

import json
import math
import os
import sys

import bpy
from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lobby1_blender as LB  # noqa: E402

GLB = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "equipamentos", "VfxAnime.glb")
PREFIX = "Anime_"
TAU = 2 * math.pi


def smoothstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def clouds(x, y, z, seed):
    """Ruído de nuvem de 0 a 1 (3 oitavas), como a textura Clouds do Blender."""
    p = Vector((x + seed * 17.13, y - seed * 9.71, z + seed * 5.37))
    v = noise.fractal(p, 1.0, 2.0, 3, noise_basis="PERLIN_ORIGINAL")
    return min(max(0.5 + 0.5 * v, 0.0), 1.0)


# ---------------------------------------------------------------------------------------------------- base


def grid(name, nu, nv, fn, weight, col, closed_u=True):
    """Grade nu x nv (u em volta, v através). fn(u, v) -> ponto do Roblox; weight(u, v) -> 0..1 (o que fica).
    closed_u: a última coluna encosta na primeira (cilindro, esfera, anel)."""
    verts, weights, faces = [], [], []
    cols = nu if closed_u else nu + 1
    for j in range(nv + 1):
        for i in range(cols):
            u, v = i / nu, j / nv
            verts.append(tuple(LB.rb(*fn(u, v))))
            weights.append(weight(u, v))
    for j in range(nv):
        for i in range(nu):
            i2 = (i + 1) % cols if closed_u else i + 1
            faces.append((j * cols + i, j * cols + i2, (j + 1) * cols + i2, (j + 1) * cols + i))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    me.update()
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    group = ob.vertex_groups.new(name="Peso")
    for k, w in enumerate(weights):
        group.add([k], w, "REPLACE")
    return ob


def carve(ob, threshold, smooth_repeat=30, twist=0.0, solid=0.0):
    """Mask (limiar, corte suave no contorno) -> Smooth -> Twist em volta do Y do Roblox (Z do Blender)
    -> Solidify opcional. Aplica tudo e devolve o objeto com a malha final."""
    m = ob.modifiers.new("Mascara", "MASK")
    m.mode = "VERTEX_GROUP"
    m.vertex_group = "Peso"
    m.threshold = threshold
    if hasattr(m, "use_smooth"):
        m.use_smooth = True
    if smooth_repeat:
        s = ob.modifiers.new("Suave", "SMOOTH")
        s.factor = 0.5
        s.iterations = smooth_repeat
    if twist:
        t = ob.modifiers.new("Giro", "SIMPLE_DEFORM")
        t.deform_method = "TWIST"
        t.deform_axis = "Z"
        t.angle = twist
    if solid:
        so = ob.modifiers.new("Espessura", "SOLIDIFY")
        so.thickness = solid
        so.offset = 0
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)
    ob.vertex_groups.clear()
    for poly in me.polygons:
        poly.use_smooth = True
    return ob


# ---------------------------------------------------------------------------------------------------- malhas


def casca(col, name, seed, threshold, radius=1.0, scale=2.2):
    """Casca da esfera de energia (raio 1): fitas rasgadas que dão a volta (giro de 360° depois do corte)."""

    def fn(u, v):
        th, ph = TAU * u, math.pi * (v - 0.5)
        return (radius * math.cos(ph) * math.cos(th), radius * math.sin(ph), -radius * math.cos(ph) * math.sin(th))

    def weight(u, v):
        x, y, z = fn(u, v)
        # alongado em volta (pouca frequência no ângulo, muita na altura): vira faixas depois do giro
        return clouds(x * scale * 0.6, y * scale * 2.2, z * scale * 0.6, seed)

    ob = grid(PREFIX + name, 80, 40, fn, weight, col)
    return carve(ob, threshold, twist=math.radians(360))


def anel(col, name, seed, threshold):
    """Anel rasgado (faixa de cilindro, raio 1, altura 0,24) com um pouco de giro: as órbitas da esfera de energia."""

    def fn(u, v):
        th = TAU * u
        return (math.cos(th), 0.24 * (v - 0.5), -math.sin(th))

    def weight(u, v):
        th = TAU * u
        ends = math.sin(math.pi * v) ** 0.5
        return clouds(math.cos(th) * 1.3, math.sin(th) * 1.3, v * 2.5, seed) * (0.55 + 0.45 * ends)

    ob = grid(PREFIX + name, 120, 6, fn, weight, col)
    return carve(ob, threshold, smooth_repeat=10, twist=math.radians(40))


def corte(col, name, seed, threshold, r0, r1, spread=230, turns=2.2, scale=(0.7, 8.0)):
    """Lua de corte: anel de r0 a r1 em volta do Y, de -spread/2 a +spread/2 graus (frente = -Z no meio; o mesmo
    arco do Corte antigo). O ruído é lido em coordenadas giradas pelo raio (espiral) e alongado ao longo do arco: vira
    riscos que convergem. As pontas afinam (peso cai perto das pontas) e a borda de fora (o fio) fica mais cheia."""
    a0, a1 = -math.radians(spread) / 2, math.radians(spread) / 2

    def fn(u, v):
        th = a0 + (a1 - a0) * u
        r = r0 + (r1 - r0) * v
        y = -0.1 * (1 - v)
        return (r * math.sin(th), y, -r * math.cos(th))

    def weight(u, v):
        th = a0 + (a1 - a0) * u
        r = r0 + (r1 - r0) * v
        su = th + TAU * turns * (1 - r)  # espiral
        n = clouds(math.cos(su) * scale[0], math.sin(su) * scale[0], r * scale[1], seed)
        head = math.sin(math.pi * min(max(u, 0.0), 1.0) ** 1.25) ** 0.6  # pontas finas, cabeça mais para a frente
        edge = 0.7 + 0.3 * smoothstep(0.0, 1.0, v)  # fio (fora) um pouco mais cheio
        return n * head * edge

    ob = grid(PREFIX + name, 160, 28, fn, weight, col, closed_u=False)
    return carve(ob, threshold, smooth_repeat=20)


def disco(col, name, seed, threshold, r0, r1, turns, scale, rim=0.0):
    """Disco/anel deitado (plano XZ), volta inteira. turns = espiral (0 = riscos em volta, anel de choque);
    rim = quanto a borda de fora fica mais cheia."""

    def fn(u, v):
        th = TAU * u
        r = r0 + (r1 - r0) * v
        return (r * math.cos(th), 0.04 * (1 - v), -r * math.sin(th))  # leve cone: malha plana (espessura 0) não escala

    def weight(u, v):
        th = TAU * u
        r = r0 + (r1 - r0) * v
        su = th + TAU * turns * (1 - r)
        n = clouds(math.cos(su) * scale[0], math.sin(su) * scale[0], r * scale[1], seed)
        return n * (1 - rim + rim * smoothstep(0.2, 1.0, v))

    ob = grid(PREFIX + name, 140, 22, fn, weight, col)
    return carve(ob, threshold, smooth_repeat=16)


def coluna(col, name, seed, threshold, turns=0.06):
    """Coluna de luz (cilindro aberto, raio 1, y de 0 a 1): riscos verticais, cheia embaixo, rasgada em cima."""

    def fn(u, v):
        th = TAU * u
        return (math.cos(th), v, -math.sin(th))

    def weight(u, v):
        th = TAU * u
        n = clouds(math.cos(th) * 3.2, math.sin(th) * 3.2, v * 1.1, seed)
        return n * (1.0 - 0.55 * smoothstep(0.35, 1.0, v)) + 0.12 * (1 - smoothstep(0.0, 0.12, v))

    ob = grid(PREFIX + name, 96, 30, fn, weight, col)
    return carve(ob, threshold, smooth_repeat=16, twist=TAU * turns)


def tornado(col, name, seed, threshold, grow=1.0, turns=2.0):
    """Casca de tornado em ampulheta (saia larga embaixo, cintura fina, boca larga em cima), altura 1 (y de 0 a 1).
    Ruído alongado na vertical + giro grande = riscos em espiral (o tutorial junta as cascas e gira 720° a 1820°)."""

    def radius(h):
        skirt = 0.9 * math.exp(-((h / 0.16) ** 2))
        top = 1.05 * smoothstep(0.42, 1.0, h) ** 1.6
        return grow * (0.2 + skirt + top)

    def fn(u, v):
        th = TAU * u
        r = radius(v)
        return (r * math.cos(th), v, -r * math.sin(th))

    def weight(u, v):
        th = TAU * u
        return clouds(math.cos(th) * 1.4, math.sin(th) * 1.4, v * 6.0, seed)

    ob = grid(PREFIX + name, 84, 52, fn, weight, col)
    return carve(ob, threshold, smooth_repeat=20, twist=TAU * turns)


def aura_radius(h):
    """Perfil da aura (gota): aberta nos pés (0,62), mais larga no meio do corpo, fecha numa ponta em cima."""
    bulge = 0.62 + 0.38 * math.sin(math.pi * h * 0.9)
    return bulge * (1 - 0.85 * smoothstep(0.55, 1.0, h))


def aura(col, name, seed, threshold, freq=3.4, vfreq=1.1, fade=0.75, turns=0.07, nu=80, nv=36):
    """Aura de anime (energia em volta do corpo, NÃO fogo): casca em gota (raio 1, y de 0 a 1) cortada em FAIXAS
    VERTICAIS pelo ruído (pouca frequência na altura = riscos compridos). O peso cai com a altura (fade): cada faixa
    acaba numa altura diferente e afina até uma ponta (as "línguas" da aura). freq = quantas faixas em volta."""

    def fn(u, v):
        th = TAU * u
        r = aura_radius(v)
        return (r * math.cos(th), v, -r * math.sin(th))

    def weight(u, v):
        th = TAU * u
        n = clouds(math.cos(th) * freq, math.sin(th) * freq, v * vfreq, seed)
        top = 1.0 - fade * smoothstep(0.2, 1.0, v)
        feet = 0.6 + 0.4 * smoothstep(0.0, 0.12, v)
        return n * top * feet

    ob = grid(PREFIX + name, nu, nv, fn, weight, col)
    return carve(ob, threshold, smooth_repeat=16, twist=TAU * turns)


def raio(col, name, seed, branches=2):
    """Raio: tubo fino de 4 lados de z = 0 a z = -1 (Roblox), deslocado por dois ruídos (grande e fino) com as pontas
    presas (como o Displace com o Empty do tutorial), e galhos curtos. Raio do tubo 0,012 no comprimento 1 (miolo
    branco) e uma segunda malha, "<nome>Brilho", no MESMO caminho com raio 0,026 (o halo na cor). Devolve as duas."""
    import random

    rnd = random.Random(seed)

    def path(n, amp_big, amp_fine, s):
        # poucos pontos e trechos RETOS entre eles: as quebras secas do raio (com muitos pontos e só ruído, a linha
        # saía ondulada); ruído grande + médio (os dois Displace do tutorial) + um tranco aleatório por ponto
        pts = []
        for k in range(n + 1):
            t = k / n
            env = math.sin(math.pi * t) ** 0.6
            kick = amp_fine * 0.9
            ox = (
                amp_big * noise.noise(Vector((t * 2.5, s, 0.0)))
                + amp_fine * noise.noise(Vector((t * 9.0, s, 5.0)))
                + rnd.uniform(-kick, kick)
            )
            oy = (
                amp_big * noise.noise(Vector((t * 2.5, s, 9.0)))
                + amp_fine * noise.noise(Vector((t * 9.0, s, 13.0)))
                + rnd.uniform(-kick, kick)
            )
            pts.append(Vector((ox * env, oy * env, -t)))
        return pts

    def tube(pts, r0, r1, verts, faces):
        sides = 4
        base = len(verts)
        for k, p in enumerate(pts):
            d = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
            a = d.orthogonal().normalized()
            b = d.cross(a).normalized()
            r = r0 + (r1 - r0) * (k / (len(pts) - 1))
            for i in range(sides):
                ang = TAU * i / sides
                q = p + (a * math.cos(ang) + b * math.sin(ang)) * r
                verts.append(tuple(LB.rb(q.x, q.y, q.z)))
        for k in range(len(pts) - 1):
            for i in range(sides):
                i2 = (i + 1) % sides
                faces.append((base + k * sides + i, base + k * sides + i2, base + (k + 1) * sides + i2,
                              base + (k + 1) * sides + i))

    main = path(26, 0.06, 0.04, seed * 3.7)
    twigs = []
    for _ in range(branches):
        k0 = rnd.randint(6, 18)
        start = main[k0]
        direction = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), -rnd.uniform(0.6, 1.2))).normalized()
        length = rnd.uniform(0.12, 0.22)
        pts = []
        for k in range(7):
            t = k / 6
            jit = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) if k > 0 else Vector((0, 0, 0))
            pts.append(start + direction * (length * t) + jit * 0.03)
        twigs.append(pts)
    out = []
    for suffix, r_main, r_twig in (("", 0.012, (0.009, 0.002)), ("Brilho", 0.026, (0.018, 0.005))):
        verts, faces = [], []
        tube(main, r_main, r_main, verts, faces)
        for pts in twigs:
            tube(pts, r_twig[0], r_twig[1], verts, faces)
        me = bpy.data.meshes.new(PREFIX + name + suffix)
        me.from_pydata(verts, [], faces)
        me.validate()
        me.update()
        ob = bpy.data.objects.new(PREFIX + name + suffix, me)
        col.objects.link(ob)
        out.append(ob)
    return out


def _bezier(a, b, c, t):
    return tuple((1 - t) ** 2 * a[i] + 2 * (1 - t) * t * b[i] + t * t * c[i] for i in range(3))


# Punho gigante da Rajada de Cem Punhos (14/12; o designer: "6 punhos gigantes atravessando o alvo de várias direções").
# Mão fechada com a palma para baixo, os nós para a frente (-Z do Roblox) e o polegar por baixo dos dedos; o antebraço
# curto vira 3 línguas afiadas atrás (+Z). Peças de metaball (forma INTEIRA e sólida, sem buracos de ruído: as auras
# picotadas foram reprovadas). Origem no meio do punho; ~1,1 de largura.
FIST_FINGERS = (  # x do dedo, quanto ele avança (o médio e o indicador são mais compridos), raio
    (-0.37, 0.0, 0.118),
    (-0.125, 0.04, 0.128),
    (0.125, 0.03, 0.128),
    (0.37, -0.03, 0.112),
)
FIST_TONGUES = (  # (meio da curva, ponta) das línguas de trás, no espaço do Roblox
    ((0.0, 0.32, 1.9), (0.0, 0.55, 3.05)),
    ((-0.42, -0.1, 1.8), (-0.62, -0.32, 2.65)),
    ((0.42, -0.1, 1.8), (0.62, -0.32, 2.75)),
)


def punho(col, name, grow=0.0, resolution=0.025, smooth=8):
    """Punho fechado de energia. grow = quanto engordar cada peça (a casca de fora usa a mesma forma, mais gorda)."""
    mb = bpy.data.metaballs.new(name)
    mb.resolution = resolution
    mb.render_resolution = resolution
    mb.threshold = 0.6

    def element(kind, co, radius, size=None, rotation=None, stiffness=2.2):
        e = mb.elements.new(type=kind)
        e.co = LB.rb(*co)
        e.radius = radius + grow
        e.stiffness = stiffness
        if size:
            e.size_x, e.size_y, e.size_z = size
        if rotation is not None:
            e.rotation = rotation
        return e

    def capsule(a, b, radius, stiffness=2.2):
        pa, pb = LB.rb(*a), LB.rb(*b)
        mid = (pa + pb) / 2
        axis = pb - pa
        e = mb.elements.new(type="CAPSULE")
        e.co = mid
        e.radius = radius + grow
        e.stiffness = stiffness
        e.size_x = axis.length / 2
        e.rotation = Vector((1, 0, 0)).rotation_difference(axis.normalized())
        return e

    # costas da mão (a palma fica para baixo), um bloco arredondado
    element("CUBE", (0.0, 0.0, 0.08), 0.34, size=(0.3, 0.12, 0.16))
    for x, ahead, r in FIST_FINGERS:
        front = -0.34 - ahead
        element("BALL", (x, 0.15, front + 0.06), r * 1.75)  # nó do dedo (em cima, na frente)
        capsule((x, 0.1, front), (x, -0.2, front + 0.03), r * 1.45)  # o dedo dobrado, de frente
        capsule((x, -0.24, front + 0.06), (x, -0.25, -0.02), r * 1.3)  # por baixo, voltando para a palma
    capsule((-0.52, -0.08, 0.12), (-0.16, -0.33, -0.3), 0.17)  # polegar por baixo do indicador e do médio
    capsule((0.0, -0.02, 0.3), (0.0, 0.0, 1.05), 0.42, stiffness=1.8)  # pulso e antebraço
    for mid, tip in FIST_TONGUES:
        start = (0.0, 0.0, 0.95)
        steps = 16
        for k in range(steps):
            t0, t1 = k / steps, (k + 1) / steps
            radius = 0.34 * (1 - t0) ** 1.1 + 0.03
            capsule(_bezier(start, mid, tip, t0), _bezier(start, mid, tip, t1), radius, stiffness=1.2)

    holder = bpy.data.objects.new(name + "_Meta", mb)
    col.objects.link(holder)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(holder.evaluated_get(dg))
    bpy.data.objects.remove(holder, do_unlink=True)
    bpy.data.metaballs.remove(mb)
    me.name = name
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    if smooth:
        s = ob.modifiers.new("Suave", "SMOOTH")
        s.factor = 0.5
        s.iterations = smooth
    d = ob.modifiers.new("Reduz", "DECIMATE")
    d.ratio = min(1.0, 2600 / max(1, len(me.polygons) * 2))
    dg = bpy.context.evaluated_depsgraph_get()
    final = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    ob.data = final
    bpy.data.meshes.remove(me)
    final.name = name
    for poly in final.polygons:
        poly.use_smooth = True
    return ob


FIST_LIGHT = (-0.35, 0.85, -0.4)  # luz "pintada" no punho (Roblox): de cima, um pouco da frente e da esquerda
FIST_BANDS = (0.72, 0.42)  # tom acima de 0,72 = claro; acima de 0,42 = meio; o resto = escuro (embaixo e nos vãos)


def punho_tons(col, base, prefix):
    """Divide o punho em 3 malhas por TOM de face (a técnica dos cristais do lobby: Neon liso apagaria a forma e o
    punho viraria uma silhueta). Tom = luz de cima x (1 - oclusão): os vãos entre os dedos, embaixo dos nós e o
    polegar ficam escuros. Devolve [claro, meio, escuro]; `base` é apagado."""
    import bmesh
    from mathutils.bvhtree import BVHTree

    me = base.data
    bvh = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
    light = LB.rb(*FIST_LIGHT).normalized()
    golden = math.pi * (3 - math.sqrt(5))
    dirs = []
    for k in range(48):  # direções espalhadas na esfera (Fibonacci), as mesmas para todas as faces
        z = 1 - 2 * (k + 0.5) / 48
        r = math.sqrt(1 - z * z)
        dirs.append(Vector((math.cos(golden * k) * r, math.sin(golden * k) * r, z)))
    tone = []
    for poly in me.polygons:
        n = poly.normal
        origin = poly.center + n * 0.004
        hits = total = 0
        for d in dirs:
            cos = d.dot(n)
            if cos <= 0.05:
                continue
            total += cos
            loc, _, _, dist = bvh.ray_cast(origin, d, 0.4)
            if loc is not None:
                hits += cos
        occlusion = hits / total if total else 0.0
        lit = 0.4 + 0.6 * max(0.0, n.dot(light))
        tone.append(lit * (1 - 0.85 * occlusion))
    parts = []
    for band, label in enumerate(("Claro", "Meio", "Escuro")):
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        drop = []
        for face in bm.faces:
            value = tone[face.index]
            mine = (
                value > FIST_BANDS[0]
                if band == 0
                else (FIST_BANDS[1] < value <= FIST_BANDS[0] if band == 1 else value <= FIST_BANDS[1])
            )
            if not mine:
                drop.append(face)
        bmesh.ops.delete(bm, geom=drop, context="FACES")
        out = bpy.data.meshes.new(prefix + label)
        bm.to_mesh(out)
        bm.free()
        for poly in out.polygons:
            poly.use_smooth = True
        ob = bpy.data.objects.new(prefix + label, out)
        col.objects.link(ob)
        parts.append(ob)
    bpy.data.objects.remove(base, do_unlink=True)
    bpy.data.meshes.remove(me)
    return parts


def build_all():
    col = LB.collection("VFX_Anime")
    obs = [
        casca(col, "Casca1", 1, 0.5),
        casca(col, "Casca2", 2, 0.53, radius=1.08),
        anel(col, "Anel", 11, 0.45),
        corte(col, "CorteNucleo", 3, 0.46, 0.8, 1.0),
        corte(col, "CorteMeio", 4, 0.42, 0.6, 1.02),
        corte(col, "CorteFora", 5, 0.42, 0.42, 1.06, spread=250),
        disco(col, "Onda", 12, 0.47, 0.55, 1.0, 0.12, (1.6, 12.0), rim=0.45),
        disco(col, "Remoinho", 13, 0.45, 0.12, 1.0, 1.3, (0.8, 8.0)),
        coluna(col, "Coluna", 14, 0.47),
        tornado(col, "Tornado1", 6, 0.5),
        tornado(col, "Tornado2", 7, 0.55, grow=1.1),
        tornado(col, "TornadoEscuro", 8, 0.62, grow=1.05),
    ]
    for k in range(1, 5):
        obs += raio(col, "Raio%d" % k, 20 + k)
    # aura (Bastião, Veloz, flecha com aura): 4 variações do mesmo desenho, trocadas no jogo para a aura "correr".
    # Escolhida no Blender aberto (13/12) entre 3 desenhos: faixas finas (freq 7) e compridas (vfreq 0,5)
    for k in range(1, 5):
        obs.append(aura(col, "Aura%d" % k, 40 + k, 0.45, freq=7.0, vfreq=0.5, fade=0.55))
    # punho gigante da Rajada (14/12): 3 tons de face + casca de fora, todos com a mesma origem (o meio do punho)
    obs += punho_tons(col, punho(col, PREFIX + "PunhoBase"), PREFIX + "Punho")
    obs.append(punho(col, PREFIX + "PunhoCasca", grow=0.07))
    return obs


# ---------------------------------------------------------------------------------------------------- prévia

PREVIEW = {  # malha -> (cor, coluna, linha, escala)
    "Casca1": ((0.35, 0.75, 1.0), 0, 0, 2.6),
    "Casca2": ((0.12, 0.35, 1.0), 0, 0, 2.6),
    "Anel": ((0.6, 0.9, 1.0), 0, 0, 3.6),
    "CorteNucleo": ((1.0, 1.0, 1.0), 1, 0, 3.2),
    "CorteMeio": ((0.45, 0.8, 1.0), 1, 0, 3.2),
    "CorteFora": ((0.1, 0.35, 1.0), 1, 0, 3.2),
    "Tornado1": ((0.5, 0.85, 1.0), 2, 0, 3.0),
    "Tornado2": ((0.12, 0.4, 1.0), 2, 0, 3.0),
    "TornadoEscuro": ((0.0, 0.0, 0.0), 2, 0, 3.0),
    "Onda": ((1.0, 0.8, 0.25), 0, 1, 3.2),
    "Remoinho": ((0.65, 0.45, 1.0), 1, 1, 3.2),
    "Coluna": ((1.0, 0.75, 0.2), 2, 1, 1.6),
    "Raio1": ((0.75, 0.55, 1.0), 3, 0, 7.0),
    "Raio2": ((0.75, 0.55, 1.0), 3, 0, 7.0),
    "Raio3": ((0.4, 0.8, 1.0), 3, 1, 7.0),
    "Raio4": ((0.4, 0.8, 1.0), 3, 1, 7.0),
}
PREVIEW.update({
    "PunhoClaro": ((1.0, 0.96, 0.8), 2, 1, 2.2),
    "PunhoMeio": ((1.0, 0.78, 0.2), 2, 1, 2.2),
    "PunhoEscuro": ((0.75, 0.32, 0.05), 2, 1, 2.2),
    "PunhoCasca": ((0.0, 0.0, 0.0), 2, 1, 0.0),  # a casca não entra na prévia (cobriria os tons)
})
for _k in range(1, 5):
    PREVIEW["Raio%dBrilho" % _k] = (PREVIEW["Raio%d" % _k][0], 3, PREVIEW["Raio%d" % _k][2], 7.0)
    PREVIEW["Aura%d" % _k] = ((1.0, 0.62, 0.08), 3, 1, 1.6)


def emission(name, rgb, strength=1.3):
    mat = bpy.data.materials.new("Prev_" + name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    emit.inputs[0].default_value = (*rgb, 1)
    emit.inputs[1].default_value = strength
    nt.links.new(emit.outputs[0], out.inputs[0])
    if hasattr(mat, "use_backface_culling"):
        mat.use_backface_culling = False
    return mat


def preview(objects, out_dir):
    scene = bpy.context.scene
    for ob in objects:
        key = ob.name[len(PREFIX):]
        rgb, cx, cy, sc = PREVIEW[key]
        ob.data.materials.clear()
        ob.data.materials.append(emission(key, rgb, 1.3 if any(rgb) else 0.0))
        ob.scale = (sc, sc, sc)
        x, z = cx * 9 - 13.5, 4.5 - cy * 9
        if key.startswith("Corte") or key in ("Onda", "Remoinho"):
            ob.rotation_euler = (math.radians(55), 0, 0)
        elif key.startswith("Tornado") or key == "Coluna":
            ob.scale = (sc, sc, sc * (1.9 if key.startswith("Tornado") else 3.0))
            z -= 3.2
        elif key == "Anel":
            ob.rotation_euler = (math.radians(70), math.radians(20), 0)
        elif key.startswith("Aura"):
            ob.scale = (sc, sc, sc * 4.0)
            x, z = 17.0, -7.7
            ob.rotation_euler = (0, 0, math.radians(90) * int(key[-1]))
        elif key.startswith("Raio"):
            ob.rotation_euler = (0, 0, math.radians(90))
            x -= 3.5
            z += 0.8 if key in ("Raio1", "Raio3") else -0.8
        ob.location = (x, 0, z)
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1600, 900
    world = scene.world or bpy.data.worlds.new("Mundo")
    scene.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.03, 0.03, 0.06, 1)
    cam_data = bpy.data.cameras.new("VfxCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 38
    cam = bpy.data.objects.new("VfxCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (0, -40, 0)
    cam.rotation_euler = (math.radians(90), 0, 0)
    scene.camera = cam
    os.makedirs(out_dir, exist_ok=True)
    scene.render.filepath = os.path.join(out_dir, "vfx_anime.png")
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
    for ob in objs:
        print(ob.name, LB.triangles(ob), "triângulos")
    if args and args[0] == "--glb":
        export(objs, os.path.abspath(args[1]) if len(args) > 1 else GLB)
    else:
        preview(objs, os.path.abspath(args[0]) if args else os.path.join(LB.ROOT, "build", "vfx-anime"))
