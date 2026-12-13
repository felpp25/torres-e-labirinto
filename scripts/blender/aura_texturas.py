"""Texturas da AURA de anime (v2 da aura, 13/12), a partir das referências do designer: forma INTEIRA (não picotada)
com a borda recortada em lascas e pontas, miolo claro que escurece para a borda, línguas grossas e afiadas com
mármore por dentro e borda clara, pontinhos subindo e lascas soltas.

Todas BRANCAS (tons de cinza) com alfa: o jogo tinge (ParticleEmitter.Color) e empilha camadas em tons (a de trás
na cor de destaque, a do meio na cor da classe, o brilho quase branco por cima). Medido no jogo: o manto e as
línguas SOMANDO luz (LightEmission 1) viravam um bloco branco ou um véu claro e lavado; PINTADOS (LightEmission 0,
Brightness ~1,6) ficam sólidos e na cor, como as referências. Só o brilho do meio soma (o miolo branco).

As formas são MALHAS 2D modeladas aqui (contorno em polígono + pontos de dentro, triangulados com
delaunay_2d_cdt) com a luz de cada canto de face num atributo de cor ("Luz") e renderizadas de cima (câmera
ortográfica, fundo transparente, EEVEE, transformação Standard). As peças de um flipbook 2 x 2 ficam nos 4
quadrantes da cena e saem num render só (ordem do Roblox: esquerda para a direita, de cima para baixo).

    PAuraManto   (1024, flipbook 2 x 2): o manto que fica atrás do corpo (largo embaixo, lascas nos lados, línguas
                 em cima; claro por inteiro, riscos verticais leves, fio claro na borda e lascas em tons perto dela)
    PAuraLinguas (1024, flipbook 2 x 2): leque de línguas afiadas curvas, mármore por dentro, borda clara
    PAuraLasca   (256): lasca solta (vírgula curva)
    PAuraBrilho  (512): brilho macio em cápsula com manchas (numpy)
    PAuraPontos  (256): coluna de pontinhos que diminuem (numpy)

Roda DENTRO do Blender aberto pelo MCP (o designer acompanha):
    import aura_texturas as AT; AT.build(); AT.render_all()
ou sem janela:
    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/aura_texturas.py
Saída: lobby1-claude-code/modelos/animacoes/ (pasta liberada para upload; sobem com assetType "Image").
"""

import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector, geometry, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lobby1_blender as LB  # noqa: E402

OUT = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "animacoes")
SCENE = "AuraTexturas"
CELLS = [(-0.5, 0.5), (0.5, 0.5), (-0.5, -0.5), (0.5, -0.5)]  # quadrantes do 2 x 2, na ordem do Roblox


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------------------------------------------- geometria 2D


def inside(points, poly):
    """points (N, 2), poly (M, 2): dentro do polígono (paridade dos cruzamentos)."""
    px, py = points[:, 0], points[:, 1]
    result = np.zeros(len(points), dtype=bool)
    m = len(poly)
    for i in range(m):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % m]
        cross = (y1 > py) != (y2 > py)
        with np.errstate(divide="ignore", invalid="ignore"):
            xs = (x2 - x1) * (py - y1) / (y2 - y1) + x1
        result ^= cross & (px < xs)
    return result


def edge_distance(points, poly):
    """Distância de cada ponto ao contorno do polígono."""
    a = poly
    b = np.roll(poly, -1, axis=0)
    ab = b - a
    ap = points[:, None, :] - a[None, :, :]
    t = np.clip((ap * ab[None]).sum(-1) / np.maximum((ab * ab).sum(-1), 1e-12)[None], 0, 1)
    closest = a[None] + t[..., None] * ab[None]
    return np.sqrt(((points[:, None, :] - closest) ** 2).sum(-1)).min(axis=1)


def fill(name, outline, light, col, offset=(0.0, 0.0), z=0.0, step=0.006, facet=0.0, seed=0):
    """Malha 2D do polígono `outline` (lista de (x, y), sem se cruzar) com pontos de dentro a cada `step`.
    light(x, y, d) -> luz 0..1 por vértice (d = distância à borda); `facet` = quanto cada face (lasca) varia por
    inteiro perto da borda (o "cristal" da referência). Devolve o objeto, posto em `offset` (quadrante)."""
    poly = np.array(outline, dtype=float)
    lo, hi = poly.min(0), poly.max(0)
    rnd = np.random.default_rng(seed)
    gx, gy = np.meshgrid(np.arange(lo[0], hi[0], step), np.arange(lo[1], hi[1], step * 0.866))
    gx = gx + (np.arange(gx.shape[0])[:, None] % 2) * step * 0.5  # grade triangular
    pts = np.stack([gx.ravel(), gy.ravel()], 1) + rnd.uniform(-0.15, 0.15, (gx.size, 2)) * step
    keep = inside(pts, poly)
    pts = pts[keep]
    pts = pts[edge_distance(pts, poly) > step * 0.45]
    allpts = np.concatenate([poly, pts])
    n = len(poly)
    out = geometry.delaunay_2d_cdt(
        [Vector((float(x), float(y))) for x, y in allpts], [(i, (i + 1) % n) for i in range(n)], [list(range(n))], 1,
        1e-7,
    )
    verts, faces = out[0], out[2]
    vp = np.array([[v.x, v.y] for v in verts])
    d = edge_distance(vp, poly)
    lum = np.array([light(float(x), float(y), float(dd)) for (x, y), dd in zip(vp, d)])
    me = bpy.data.meshes.new(name)
    me.from_pydata([(float(x) + offset[0], float(y) + offset[1], z) for x, y in vp], [], [tuple(f) for f in faces])
    me.validate()
    attr = me.color_attributes.new("Luz", "FLOAT_COLOR", "CORNER")
    # lascas: a luz muda por inteiro de uma célula de Voronoi para a outra (células de ~0,05), só perto da borda
    sites = rnd.uniform(lo, hi, (max(int((hi - lo).prod() / 0.003), 8), 2))
    site_jolt = rnd.uniform(-1, 1, len(sites))
    values = []
    for poly_ in me.polygons:
        corners = list(poly_.vertices)
        cd = float(np.mean(d[corners]))
        center = vp[corners].mean(0)
        cell = int(((sites - center) ** 2).sum(1).argmin())
        jolt = facet * float(site_jolt[cell]) * float(1 - smoothstep(0.03, 0.13, cd))
        for vi in corners:
            v = float(np.clip(lum[vi] + jolt, 0, 1)) ** 2.2  # o PNG sai em sRGB: guarda o valor que se quer VER
            values.append((v, v, v, 1.0))
    for k, v in enumerate(values):
        attr.data[k].color = v
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(material())
    col.objects.link(ob)
    return ob


def material():
    mat = bpy.data.materials.get("AuraLuz")
    if mat:
        return mat
    mat = bpy.data.materials.new("AuraLuz")
    mat.use_nodes = True
    nt = mat.node_tree
    for node in list(nt.nodes):
        nt.nodes.remove(node)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Luz"
    nt.links.new(attr.outputs[0], emit.inputs[0])
    nt.links.new(emit.outputs[0], out.inputs[0])
    return mat


# ---------------------------------------------------------------------------------------------------- formas


def manto_outline(seed):
    """Contorno do manto (célula de -0,5 a 0,5): arco largo nos ombros que fecha para cima, lados com LASCAS grandes
    que apontam para fora e para cima (~62°, medidas a partir da base de cada uma: assim o contorno não se cruza) e
    uma coroa de línguas em cima (a do meio mais alta)."""
    rnd = random.Random(seed)
    y0, y1 = -0.44, 0.14

    def hw(y):
        t = (y - y0) / (y1 - y0)
        return 0.30 + 0.07 * math.sin(math.pi * min(t * 1.5, 1.0)) - 0.1 * t**2

    def side(sign):
        pts = []
        y = y0 + 0.02
        while y < y1 - 0.02:
            base = (sign * hw(y), y)
            pts.append(base)
            step = rnd.uniform(0.05, 0.085)
            if rnd.random() < 0.9:
                length = rnd.uniform(0.05, 0.13) * (1.1 - 0.4 * (y - y0) / (y1 - y0))
                ang = math.radians(62 + rnd.uniform(-4, 4))
                pts.append((base[0] + sign * length * math.cos(ang), y + length * math.sin(ang)))
            y += step
        pts.append((sign * hw(y1), y1))
        return pts

    left = side(-1)
    right = side(1)
    # coroa: línguas entre os dois lados, as de fora inclinadas para fora
    crown = []
    k = rnd.randint(5, 6)
    xs = np.linspace(-hw(y1), hw(y1), k + 1)
    for i in range(k):
        a, b = xs[i], xs[i + 1]
        mid = (a + b) / 2
        center = 1 - abs(mid) / hw(y1)  # 1 no meio, 0 nas pontas
        height = 0.12 + 0.2 * center**1.2 + rnd.uniform(-0.03, 0.04)
        lean = 0.45 * mid + rnd.uniform(-0.02, 0.02)
        valley = y1 + 0.05 * center + rnd.uniform(-0.015, 0.015)
        if i > 0:
            crown.append((a, valley))
        crown.append((mid - (b - a) * 0.2 + lean * 0.45, valley + height * 0.5))
        crown.append((mid + lean, min(valley + height, 0.48)))
    # embaixo: dentes curtos para baixo e para fora nos cantos, meio quase reto
    bottom = []
    for x in np.linspace(hw(y0) * 0.92, -hw(y0) * 0.92, 7)[1:-1]:
        bottom.append((float(x), y0 - 0.01 - rnd.uniform(0, 0.03) * (abs(x) / hw(y0)) ** 2))
    outline = left + crown + list(reversed(right)) + bottom
    return outline


def manto_light(seed):
    """Claro por inteiro (o jogo PINTA o manto por cima do fundo, sem somar luz: tom escuro aqui vira mancha suja
    na cor da classe), riscos verticais leves e um fio claro na borda (o corte do cristal)."""

    def light(x, y, d):
        body = smoothstep(0.0, 0.15, d)
        streak = noise.noise(Vector((x * 22 + seed, y * 2.4, seed * 0.7)))  # riscos verticais (-1 a 1)
        fine = noise.noise(Vector((x * 60 - seed, y * 5, seed)))
        rim = 1 - smoothstep(0.0, 0.012, d)
        return 0.78 + 0.08 * body + 0.07 * streak + 0.03 * fine + 0.25 * rim

    return light


def lingua(base, tip, bend, width, asym=0.0, n=28):
    """Língua afiada: linha central em curva (Bézier quadrática de `base` a `tip`, puxada `bend` para o lado),
    larga perto da base, ponta fina. Devolve o contorno."""
    b, t = Vector(base), Vector(tip)
    d = t - b
    normal = Vector((-d.y, d.x)).normalized()
    c = (b + t) / 2 + normal * bend
    left, right = [], []
    for i in range(n + 1):
        s = i / n
        p = (1 - s) ** 2 * b + 2 * (1 - s) * s * c + s * s * t
        dp = 2 * (1 - s) * (c - b) + 2 * s * (t - c)
        nn = Vector((-dp.y, dp.x)).normalized()
        w = width * (0.45 + 2.3 * s) * (1 - s) ** 1.35
        left.append(p + nn * w * (1 + asym))
        right.append(p - nn * w * (1 - asym))
    pts = left[:-1] + [left[-1]] + list(reversed(right[1:-1])) + [right[0]]
    return [(q.x, q.y) for q in pts]


def lingua_light(seed):
    def light(x, y, d):
        p = Vector((x * 9 + seed, y * 9 - seed, seed * 0.3))
        warp = noise.noise(p * 0.7) * 1.6
        marble = abs(math.sin((y * 14 + x * 4 + warp * 2.2) + noise.noise(p * 2.1) * 1.4))
        rim = 1 - smoothstep(0.0, 0.013, d)
        return 0.5 + 0.32 * marble + 0.45 * rim

    return light


def linguas_set(seed):
    """Leque de 5 a 6 línguas saindo de baixo (de -0,44), curvando para fora."""
    rnd = random.Random(seed)
    out = []
    k = rnd.randint(5, 6)
    for i in range(k):
        f = (i / (k - 1)) * 2 - 1  # -1 a 1
        ang = math.radians(f * 38 + rnd.uniform(-6, 6))
        length = rnd.uniform(0.62, 0.88) * (1 - 0.22 * abs(f))
        base = (f * 0.1 + rnd.uniform(-0.03, 0.03), -0.44 + rnd.uniform(0, 0.06))
        tip = (base[0] + math.sin(ang) * length, base[1] + math.cos(ang) * length)
        tip = (max(-0.47, min(0.47, tip[0])), min(0.47, tip[1]))
        bend = (0.06 + rnd.uniform(0, 0.05)) * (-1 if f > 0 else 1) * (0.4 + abs(f))
        width = rnd.uniform(0.07, 0.11) * (1.1 - 0.3 * abs(f))
        out.append((lingua(base, tip, bend, width, asym=0.25 * f), 1 - abs(f)))
    return out


# ---------------------------------------------------------------------------------------------------- cena e render


def scene():
    sc = bpy.data.scenes.get(SCENE) or bpy.data.scenes.new(SCENE)
    if bpy.context.window is not None:
        bpy.context.window.scene = sc
    cam = bpy.data.objects.get("AuraCam")
    if cam is None:
        data = bpy.data.cameras.new("AuraCam")
        data.type = "ORTHO"
        cam = bpy.data.objects.new("AuraCam", data)
        sc.collection.objects.link(cam)
    cam.location = (0, 0, 10)
    cam.rotation_euler = (0, 0, 0)
    sc.camera = cam
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except TypeError:
        pass
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    views = [i.identifier for i in bpy.types.ColorManagedViewSettings.bl_rna.properties["view_transform"].enum_items]
    if "Standard" in views:
        sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0
    sc.view_settings.gamma = 1
    if hasattr(sc, "eevee") and hasattr(sc.eevee, "taa_render_samples"):
        sc.eevee.taa_render_samples = 16
    world = sc.world or bpy.data.worlds.new("AuraMundo")
    sc.world = world
    return sc


def group(sc, name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        sc.collection.children.link(col)
    for ob in list(col.objects):
        me = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)
    return col


def build():
    """Monta as 3 folhas na cena AuraTexturas (cada uma na sua coleção, lado a lado para ver no Blender)."""
    sc = scene()
    made = {}
    col = group(sc, "Aura_Manto")
    for k, (cx, cy) in enumerate(CELLS):
        fill(f"Manto{k + 1}", manto_outline(70 + k), manto_light(70 + k), col, (cx, cy), step=0.0055, facet=0.12,
             seed=70 + k)
    made["Manto"] = col
    col = group(sc, "Aura_Linguas")
    for k, (cx, cy) in enumerate(CELLS):
        for j, (outline, front) in enumerate(linguas_set(80 + k)):
            fill(f"Lingua{k + 1}_{j + 1}", outline, lingua_light(80 + k + j), col, (cx, cy), z=front * 0.1,
                 step=0.0045, seed=80 + k * 10 + j)
    made["Linguas"] = col
    col = group(sc, "Aura_Lasca")
    fill("Lasca", lingua((-0.18, -0.42), (0.12, 0.44), -0.22, 0.2, asym=0.3), lingua_light(95), col, step=0.004,
         seed=95)
    made["Lasca"] = col
    # lado a lado na vista (o render põe cada folha no centro de novo)
    for k, name in enumerate(("Manto", "Linguas", "Lasca")):
        for ob in made[name].objects:
            ob["dx"] = k * 2.4
            ob.location.x = k * 2.4
    return made


def render(name, filename, size, ortho):
    sc = scene()
    for col in sc.collection.children:
        col.hide_render = col.name != "Aura_" + name
        for ob in col.objects:
            ob.location.x = 0 if col.name == "Aura_" + name else ob.get("dx", 0)
    sc.camera.data.ortho_scale = ortho
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    os.makedirs(OUT, exist_ok=True)
    sc.render.filepath = os.path.join(OUT, filename)
    bpy.ops.render.render(write_still=True, scene=sc.name)
    for col in sc.collection.children:
        col.hide_render = False
        for ob in col.objects:
            ob.location.x = ob.get("dx", 0)
    print("PNG", sc.render.filepath)


def save_png(rgba, filename):
    """rgba (H, W, 4) de 0 a 1, linha 0 = topo."""
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(filename, w, h, alpha=True)
    img.pixels.foreach_set(np.flipud(rgba).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, filename)
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print("PNG", os.path.join(OUT, filename))


def brilho(size=512, seed=7):
    """Cápsula de luz macia (alta), com manchas claras por dentro (referência 6)."""
    y, x = np.mgrid[0:size, 0:size] / size - 0.5
    r = np.sqrt((x / 0.2) ** 2 + (np.maximum(np.abs(y) - 0.18, 0) / 0.2) ** 2)
    rng = np.random.default_rng(seed)
    blot = np.zeros_like(x)
    for _ in range(26):
        cx, cy = rng.uniform(-0.12, 0.12), rng.uniform(-0.36, 0.36)
        s = rng.uniform(0.03, 0.07)
        blot += np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / (2 * s * s)) * rng.uniform(0.2, 0.5)
    a = np.exp(-(r**2) * 1.6) * (0.75 + 0.25 * np.clip(blot, 0, 1))
    v = np.clip(0.7 + 0.3 * np.exp(-(r**2) * 3), 0, 1)
    return np.dstack([v, v, v, np.clip(a, 0, 1)])


def pontos(size=256):
    """Coluna de 4 pontinhos que diminuem para cima (o "rastro" de brilho das referências 1 e 6)."""
    y, x = np.mgrid[0:size, 0:size] / size - 0.5
    a = np.zeros_like(x)
    for k, (cy, rad) in enumerate(((0.3, 0.075), (0.08, 0.06), (-0.12, 0.045), (-0.3, 0.032))):
        d = np.sqrt(x**2 + (y + cy) ** 2) / rad  # linha 0 = topo: o maior embaixo
        a = np.maximum(a, np.clip(1.6 - d * 1.3, 0, 1) ** 1.5)
        a = np.maximum(a, np.exp(-(d**2) * 0.35) * 0.35)
    return np.dstack([np.ones_like(a), np.ones_like(a), np.ones_like(a), a])


def render_all():
    build()
    render("Manto", "PAuraManto.png", 1024, 2.0)
    render("Linguas", "PAuraLinguas.png", 1024, 2.0)
    render("Lasca", "PAuraLasca.png", 256, 1.0)
    save_png(brilho(), "PAuraBrilho.png")
    save_png(pontos(), "PAuraPontos.png")


if __name__ == "__main__":
    render_all()
