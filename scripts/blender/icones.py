"""Ícones da interface (etapa 3 da direção "Stylized Fantasy", ART BIBLE de 07/12): cada ícone é um modelo LOW POLY
montado por código (bmesh) e renderizado no EEVEE com fundo transparente, no estilo das referências (KayKit: formas
gordinhas, cores chapadas, chanfro nas quinas).

Roda SEM abrir o Blender (não mexe em nenhuma cena aberta):

    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/icones.py -- <pasta de saída> <acabamento> [nomes...]

acabamento: "suave" (sombreado macio, quinas suavizadas) ou "facetado" (faces retas, luz em 2 tons, cel shading).
Sai <pasta>/<nome>.png em 256 × 256. O contorno escuro (quando houver) é posto depois, fora do Blender.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

SIZE = 256

# ------------------------------------------------------------------ cores (paleta da ART BIBLE + couro e aço)


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i : i + 2], 16) / 255 for i in (0, 2, 4))


def to_linear(c):
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c)


PALETTE = {
    "carmesim": "#E95C70",
    "carmesim_escuro": "#B83C55",
    "dourado": "#F5C451",
    "dourado_escuro": "#D9962F",
    "laranja": "#F29446",
    "roxo": "#8754E8",
    "lilas": "#B79AFF",
    "azul": "#42A9F5",
    "ciano": "#48D7D0",
    "verde": "#54C878",
    "marfim": "#F5F0E6",
    "couro": "#C07E4E",
    "couro_claro": "#E2B27C",
    "couro_escuro": "#7A4E3A",
    "aco": "#B4C6D8",
    "aco_escuro": "#7F92AB",
    "interior": "#3B3252",
    "vidro": "#D8EEF8",
    "rolha": "#A86B3C",
    "branco": "#FFFFFF",
    "pele": "#F2C090",
    "tecido": "#6E8FD4",
    "pergaminho": "#F3E0B8",
    "pergaminho_escuro": "#D9B77E",
    "gema_branca": "#F4F6FF",
}

STYLE = "suave"
MATERIALS = {}


def material(key):
    if key in MATERIALS:
        return MATERIALS[key]
    color = to_linear(hex_rgb(PALETTE[key]))
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if STYLE == "facetado":
        # cel shading: luz difusa -> 2 tons (ColorRamp constante) x cor -> emissão
        diffuse = nt.nodes.new("ShaderNodeBsdfDiffuse")
        to_rgb = nt.nodes.new("ShaderNodeShaderToRGB")
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.interpolation = "CONSTANT"
        ramp.color_ramp.elements[0].position = 0.0
        ramp.color_ramp.elements[0].color = (0.62, 0.6, 0.72, 1)
        ramp.color_ramp.elements[1].position = 0.18
        ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
        top = ramp.color_ramp.elements.new(0.62)
        top.color = (1.18, 1.18, 1.18, 1)
        if key == "gema_branca":  # branco precisa de mais degraus para as facetas aparecerem
            ramp.color_ramp.elements[0].color = (0.5, 0.52, 0.62, 1)
            mid = ramp.color_ramp.elements.new(0.08)
            mid.color = (0.7, 0.72, 0.8, 1)
            ramp.color_ramp.elements[2].position = 0.3
            ramp.color_ramp.elements[2].color = (0.86, 0.87, 0.92, 1)
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        mix.inputs[7].default_value = (*color, 1)
        emit = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(diffuse.outputs[0], to_rgb.inputs[0])
        nt.links.new(to_rgb.outputs[0], ramp.inputs[0])
        nt.links.new(ramp.outputs[0], mix.inputs[6])
        nt.links.new(mix.outputs[2], emit.inputs[0])
        nt.links.new(emit.outputs[0], out.inputs[0])
    else:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Base Color"].default_value = (*color, 1)
        bsdf.inputs["Roughness"].default_value = 0.55
        bsdf.inputs["Specular IOR Level"].default_value = 0.35
        nt.links.new(bsdf.outputs[0], out.inputs[0])
    MATERIALS[key] = m
    return m


# ------------------------------------------------------------------ malhas


def bm_cube(sx, sy, sz):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    return bm


def bm_cylinder(r, h, n=12, r2=None, caps=True):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=n, radius1=r, radius2=r if r2 is None else r2,
                          depth=h)
    return bm


def bm_sphere(r, u=12, v=8):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
    return bm


def bm_ico(r, subdiv=1):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)
    return bm


def bm_torus(major, minor, n_major=20, n_minor=6, arc=2 * math.pi, closed=True):
    """Toro no plano XY (arco parcial se `closed` for falso)."""
    bm = bmesh.new()
    rings = []
    count = n_major if closed else n_major + 1
    for i in range(count):
        a = arc * i / n_major
        center = Vector((math.cos(a) * major, math.sin(a) * major, 0))
        out = Vector((math.cos(a), math.sin(a), 0))
        ring = []
        for j in range(n_minor):
            b = 2 * math.pi * j / n_minor
            ring.append(bm.verts.new(center + out * math.cos(b) * minor + Vector((0, 0, math.sin(b) * minor))))
        rings.append(ring)
    pairs = len(rings) if closed else len(rings) - 1
    for i in range(pairs):
        r0, r1 = rings[i], rings[(i + 1) % len(rings)]
        for j in range(n_minor):
            bm.faces.new((r0[j], r1[j], r1[(j + 1) % n_minor], r0[(j + 1) % n_minor]))
    if not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_prism(points, depth):
    """Polígono no plano XZ (vista de frente) extrudado em Y, centrado em y = 0."""
    bm = bmesh.new()
    verts = [bm.verts.new((x, -depth / 2, z)) for x, z in points]
    face = bm.faces.new(verts)
    res = bmesh.ops.extrude_face_region(bm, geom=[face])
    moved = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, depth, 0), verts=moved)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def delete_verts(bm, test):
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if test(v.co)], context="VERTS")


def move(bm, x=0.0, y=0.0, z=0.0):
    bmesh.ops.translate(bm, vec=(x, y, z), verts=bm.verts)
    return bm


def rotate(bm, axis, degrees):
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(degrees), 3, axis), verts=bm.verts)
    return bm


def scale(bm, x=1.0, y=1.0, z=1.0):
    bmesh.ops.scale(bm, vec=(x, y, z), verts=bm.verts)
    return bm


def bm_lathe(profile, n=12):
    """Perfil (raio, z) girado em volta de Z; raio 0 = ponta."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        if r <= 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append(
                [bm.verts.new((math.cos(2 * math.pi * i / n) * r, math.sin(2 * math.pi * i / n) * r, z)) for i in range(n)]
            )
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for i in range(n):
                bm.faces.new((a[0], b[i], b[(i + 1) % n]))
        elif len(b) == 1:
            for i in range(n):
                bm.faces.new((a[i], a[(i + 1) % n], b[0]))
        else:
            for i in range(n):
                bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


PARTS = []
# transformação aplicada às peças criadas (para reaproveitar um modelo girado: bota do Chute, punho da Rajada)
XFORM = [Matrix.Identity(4)]


class placed:
    def __init__(self, matrix):
        self.matrix = matrix

    def __enter__(self):
        XFORM.append(XFORM[-1] @ self.matrix)

    def __exit__(self, *exc):
        XFORM.pop()


def place(x=0.0, y=0.0, z=0.0, rx=0.0, ry=0.0, rz=0.0, s=1.0):
    rot = (
        Matrix.Rotation(math.radians(rz), 4, "Z")
        @ Matrix.Rotation(math.radians(ry), 4, "Y")
        @ Matrix.Rotation(math.radians(rx), 4, "X")
    )
    return Matrix.Translation((x, y, z)) @ rot @ Matrix.Scale(s, 4)


def part(name, bm, color, bevel=0.0, smooth_angle=40):
    bmesh.ops.transform(bm, matrix=XFORM[-1], verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    me.materials.append(material(color))
    if STYLE == "suave":
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(smooth_angle))
    if bevel > 0:
        mod = ob.modifiers.new("Chanfro", "BEVEL")
        mod.width = bevel
        mod.segments = 2 if STYLE == "suave" else 1
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(35)
    PARTS.append(ob)
    return ob


# ------------------------------------------------------------------ ícones (frente = -Y, em cima = +Z)


def heart_points(n=24, s=1.0):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17 * s, z / 17 * s))
    return pts


def icon_vida():
    part("Coracao", bm_prism(heart_points(), 0.7), "carmesim", bevel=0.3)
    return "frente_leve"


def icon_gold():
    coin = rotate(bm_cylinder(1.0, 0.26, n=16), "X", 90)
    part("Moeda", coin, "dourado", bevel=0.06)
    rim = rotate(bm_torus(0.86, 0.06, n_major=16, n_minor=4), "X", 90)
    part("Borda", move(rim, y=-0.14), "dourado_escuro")
    star = []
    for i in range(10):
        a = math.pi / 2 + math.pi * i / 5
        r = 0.55 if i % 2 == 0 else 0.24
        star.append((math.cos(a) * r, math.sin(a) * r))
    part("Estrela", move(bm_prism(star, 0.1), y=-0.16), "dourado_escuro", bevel=0.02)
    return "frente_leve"


def icon_pocao(liquid="carmesim"):
    part("Corpo", move(bm_sphere(0.95, 14, 10), z=-0.25), liquid)
    part("Gargalo", move(bm_cylinder(0.32, 0.6, n=10), z=0.85), "vidro", bevel=0.03)
    part("Borda", move(bm_torus(0.36, 0.08, n_major=12, n_minor=4), z=1.12), "vidro")
    part("Rolha", move(bm_cylinder(0.26, 0.38, n=8, r2=0.3), z=1.36), "rolha", bevel=0.05)
    shine = scale(bm_sphere(0.22, 8, 6), 0.7, 0.35, 1.1)
    shine = rotate(shine, "Y", -30)
    part("Brilho", move(shine, x=-0.48, y=-0.72, z=0.05), "branco")
    return "frente_leve"


def icon_colar():
    chain = rotate(bm_torus(1.0, 0.09, n_major=26, n_minor=5), "X", 90)
    part("Corrente", scale(move(chain, z=0.3), 0.8, 1.0, 1.0), "dourado")
    # contas na metade de baixo da corrente
    for i in range(7):
        a = math.radians(-160 + i * 23.3)
        if abs(math.degrees(a) + 90) < 14:
            continue
        x, z = math.cos(a) * 0.8, math.sin(a) * 1.0 + 0.3
        part(f"Conta{i}", move(bm_sphere(0.13, 8, 6), x=x, y=-0.02, z=z), "dourado")
    part("Engaste", move(rotate(bm_cylinder(0.48, 0.18, n=10), "X", 90), z=-1.0), "dourado", bevel=0.04)
    gem = scale(bm_ico(0.42, 1), 1.0, 0.45, 1.12)
    part("Gema", move(gem, y=-0.12, z=-1.0), "roxo")
    return "frente_leve"


def icon_capacete():
    dome = bm_sphere(1.0, 16, 10)
    delete_verts(dome, lambda c: c.z < -0.02)
    part("Cupula", scale(dome, z=1.05), "aco")
    part("Lados", move(bm_cylinder(1.0, 0.85, n=16, caps=False), z=-0.42), "aco")
    # viseira em T (fenda escura) na frente
    part("Fenda", move(bm_cube(1.05, 0.2, 0.16), y=-0.92, z=-0.18), "interior", bevel=0.03)
    part("FendaV", move(bm_cube(0.18, 0.2, 0.5), y=-0.92, z=-0.45), "interior", bevel=0.03)
    part("Aro", bm_torus(1.03, 0.09, n_major=16, n_minor=4), "dourado")
    part("Barra", move(bm_torus(1.02, 0.07, n_major=16, n_minor=4), z=-0.84), "dourado")
    # crista de pluma de frente para trás, por cima da cúpula
    crest = bm_torus(0.95, 0.2, n_major=12, n_minor=6, arc=math.pi, closed=False)
    crest = rotate(rotate(crest, "X", 90), "Z", 90)
    part("Crista", move(scale(crest, 0.55, 1.0, 1.0), z=0.22), "carmesim")
    return "tres_quartos"


def icon_armadura():
    torso = bm_cube(1.7, 0.85, 1.8)
    for v in torso.verts:
        if v.co.z < 0:
            v.co.x *= 0.82
    part("Torso", torso, "couro", bevel=0.18)
    plate = bm_cube(1.15, 0.2, 0.75)
    part("Peitoral", move(plate, y=-0.44, z=0.35), "aco", bevel=0.08)
    for side in (-1, 1):
        pad = bm_sphere(0.55, 12, 8)
        delete_verts(pad, lambda c: c.z < -0.05)
        part("Ombreira", move(scale(pad, 0.9, 1.0, 0.7), x=side * 0.74, z=0.62), "aco")
    part("Cinto", move(bm_cube(1.52, 0.92, 0.28), z=-0.55), "couro_escuro", bevel=0.05)
    part("Fivela", move(bm_cube(0.34, 0.12, 0.34), y=-0.48, z=-0.55), "dourado", bevel=0.04)
    part("Gola", move(bm_torus(0.42, 0.12, n_major=12, n_minor=4), z=0.92), "couro_claro")
    return "tres_quartos"


def icon_botas():
    build_boot()
    return "lado"


def build_boot():
    part("Cano", move(bm_cylinder(0.42, 1.25, n=12), y=0.15, z=1.0), "couro", bevel=0.04)
    foot = bm_cube(0.82, 1.35, 0.55)
    for v in foot.verts:
        if v.co.y < 0 and v.co.z > 0:
            v.co.z -= 0.15
    part("Pe", move(foot, y=-0.2, z=0.3), "couro", bevel=0.2)
    part("Sola", move(bm_cube(0.9, 1.45, 0.16), y=-0.22, z=0.02), "couro_escuro", bevel=0.05)
    part("Dobra", move(bm_cylinder(0.5, 0.3, n=12), y=0.15, z=1.62), "couro_claro", bevel=0.05)
    part("Tira", move(bm_cylinder(0.45, 0.14, n=12), y=0.15, z=0.82), "couro_escuro")
    part("Fivela", move(bm_cube(0.12, 0.22, 0.22), x=-0.46, y=0.1, z=0.82), "dourado", bevel=0.03)


def icon_luvas():
    part("Mao", move(bm_cube(1.0, 0.45, 0.9), z=0.0), "couro", bevel=0.14)
    for i in range(4):
        x = -0.36 + i * 0.24
        h = 0.62 if i in (1, 2) else 0.52
        finger = bm_cube(0.2, 0.42, h)
        part(f"Dedo{i}", move(finger, x=x, z=0.45 + h / 2 - 0.05), "couro", bevel=0.08)
    thumb = rotate(bm_cube(0.22, 0.4, 0.55), "Y", -45)
    part("Polegar", move(thumb, x=0.62, z=0.08), "couro", bevel=0.08)
    part("Punho", move(bm_cylinder(0.56, 0.55, n=12, r2=0.5), z=-0.72), "couro_claro", bevel=0.05)
    part("Faixa", move(bm_cylinder(0.6, 0.14, n=12), z=-0.58), "dourado")
    part("Placa", move(bm_cube(0.8, 0.1, 0.28), y=-0.25, z=0.35), "aco", bevel=0.04)
    return "frente_leve"


def build_fist():
    """Punho fechado visto de frente (como o emoji): palma atrás, 4 dedos dobrados lado a lado, polegar por cima."""
    part("Palma", move(bm_cube(1.0, 0.7, 0.95), y=0.1, z=0.0), "pele", bevel=0.2)
    for i in range(4):
        x = -0.36 + i * 0.24
        part(f"Dedo{i}", move(bm_cube(0.23, 0.36, 0.46), x=x, y=-0.3, z=0.2), "pele", bevel=0.09)
    thumb = rotate(bm_cube(0.62, 0.3, 0.24), "Y", 12)
    part("Polegar", move(thumb, x=-0.08, y=-0.46, z=-0.14), "pele", bevel=0.09)
    part("Faixa", move(bm_cylinder(0.5, 0.5, n=12), y=0.1, z=-0.72), "couro_claro", bevel=0.05)
    part("Tira", move(bm_cylinder(0.53, 0.13, n=12), y=0.1, z=-0.62), "couro_escuro")


def icon_stamina():
    bolt = [(0.1, 1.0), (0.62, 1.0), (0.22, 0.2), (0.58, 0.2), (-0.28, -1.05), (-0.02, -0.1), (-0.42, -0.1)]
    part("Raio", bm_prism(bolt, 0.36), "dourado", bevel=0.08)
    return "frente_leve"


def icon_mana():
    drop = [(0, 1.2), (0.13, 0.95), (0.33, 0.6), (0.53, 0.25), (0.63, -0.05), (0.6, -0.32), (0.5, -0.53),
            (0.3, -0.68), (0, -0.74)]
    part("Gota", bm_lathe(drop, 12), "azul")
    shine = rotate(scale(bm_sphere(0.14, 8, 6), 0.7, 0.4, 1.2), "Y", -25)
    part("Brilho", move(shine, x=-0.3, y=-0.5, z=0.12), "branco")
    return "frente_leve"


def icon_personagem():
    part("Cabeca", move(bm_cube(0.95, 0.85, 0.85), z=1.05), "pele", bevel=0.22)
    for side in (-1, 1):
        eye = scale(bm_sphere(0.08, 8, 6), 1.0, 0.5, 1.5)
        part("Olho", move(eye, x=side * 0.2, y=-0.43, z=1.12), "interior")
    smile = rotate(bm_torus(0.2, 0.04, n_major=10, n_minor=4, arc=math.pi, closed=False), "X", -90)
    part("Sorriso", move(smile, y=-0.44, z=0.98), "interior")
    part("Tronco", move(bm_cube(1.6, 0.8, 1.0), z=0.08), "azul", bevel=0.14)
    part("Gola", move(bm_cube(0.6, 0.82, 0.12), z=0.56), "branco", bevel=0.04)
    return "frente_leve"


def icon_missoes():
    part("Folha", move(bm_cube(1.25, 0.08, 1.5), z=0.0), "pergaminho", bevel=0.03)
    for z in (0.8, -0.8):
        part("Rolo", move(rotate(bm_cylinder(0.2, 1.42, n=10), "Y", 90), z=z), "pergaminho_escuro", bevel=0.03)
        for x in (-0.76, 0.76):
            part("Ponta", move(rotate(bm_cylinder(0.13, 0.14, n=8), "Y", 90), x=x, z=z), "couro_escuro")
    for i, (z, w) in enumerate(((0.42, 0.8), (0.18, 0.9), (-0.06, 0.7))):
        part(f"Linha{i}", move(bm_cube(w, 0.04, 0.07), x=-0.1 + (0.9 - w) / 2 * -1, y=-0.06, z=z), "pergaminho_escuro")
    part("Selo", move(rotate(bm_cylinder(0.22, 0.1, n=10), "X", 90), x=0.3, y=-0.1, z=-0.4), "carmesim", bevel=0.03)
    for side in (-1, 1):
        tail = rotate(bm_cube(0.1, 0.05, 0.36), "Y", side * 18)
        part("Fita", move(tail, x=0.3 + side * 0.09, y=-0.08, z=-0.66), "carmesim")
    return "frente_leve"


def icon_aviso():
    bar = [(-0.24, 1.0), (0.24, 1.0), (0.13, -0.22), (-0.13, -0.22)]
    part("Barra", bm_prism(bar, 0.4), "dourado", bevel=0.12)
    part("Ponto", move(bm_sphere(0.21, 10, 8), z=-0.62), "dourado")
    return "frente_leve"


def icon_objetivo():
    diamond = [(0, 1.0), (0.75, 0), (0, -1.0), (-0.75, 0)]
    part("Moldura", bm_prism(diamond, 0.26), "dourado", bevel=0.05)
    inner = [(x * 0.55, z * 0.55) for x, z in diamond]
    part("Gema", move(bm_prism(inner, 0.42), y=-0.04), "ciano", bevel=0.07)
    return "frente_leve"


def icon_feito():
    check = [(-0.92, 0.12), (-0.56, 0.48), (-0.24, 0.14), (0.6, 0.98), (0.96, 0.62), (-0.24, -0.62)]
    part("Marca", bm_prism(check, 0.36), "verde", bevel=0.09)
    return "frente_leve"


def icon_vidas():
    part("Moldura", move(bm_prism(heart_points(s=1.22), 0.34), y=0.16), "dourado", bevel=0.06)
    part("Coracao", bm_prism(heart_points(s=0.98), 0.62), "carmesim", bevel=0.24)
    part("Gema", move(scale(bm_ico(0.16, 1), 1, 0.6, 1.15), y=-0.05, z=1.02), "ciano")
    return "frente_leve"


def feather(length, width):
    pts = [(math.sin(math.pi * i / 10) * width * (1 - i / 14), length * i / 10) for i in range(11)]
    pts += [(-x * 0.6, z) for x, z in reversed(pts[1:-1])]
    return bm_prism(pts, 0.08)


def icon_esquiva():
    build_boot()
    for i, (ang, ln) in enumerate(((15, 1.25), (42, 1.05), (68, 0.85))):
        f = rotate(feather(ln, 0.3), "Z", 90)  # pena no plano YZ (de lado)
        f = rotate(f, "X", -ang)
        part(f"Pena{i}", move(f, x=-0.5, y=0.3, z=1.15), "marfim", bevel=0.02)
    return "lado"


def icon_palma():
    part("Aura", move(rotate(bm_torus(1.18, 0.08, n_major=24, n_minor=4), "X", 90), y=0.4, z=0.15), "ciano")
    part("Mao", move(bm_cube(0.95, 0.32, 0.9), z=0.0), "pele", bevel=0.14)
    for i, ang in enumerate((-14, -5, 4, 13)):
        h = 0.62 if i in (1, 2) else 0.52
        finger = move(bm_cube(0.2, 0.3, h), z=h / 2)
        finger = rotate(finger, "Y", ang)
        part(f"Dedo{i}", move(finger, x=-0.34 + i * 0.23, z=0.4), "pele", bevel=0.08)
    thumb = rotate(bm_cube(0.22, 0.3, 0.5), "Y", -50)
    part("Polegar", move(thumb, x=0.6, z=0.02), "pele", bevel=0.08)
    part("Faixa", move(bm_cylinder(0.5, 0.45, n=12), z=-0.68), "couro_claro", bevel=0.05)
    return "frente"


def icon_foco():
    for i in range(8):
        a = math.pi * 2 * i / 8 + math.pi / 8
        ray = [(-0.16, 0.0), (0.16, 0.0), (0.0, 0.42)]
        r = move(bm_prism(ray, 0.18), z=1.0)
        r = rotate(r, "Y", -math.degrees(a))
        part(f"Raio{i}", move(r, y=0.15), "dourado", bevel=0.02)
    part("Anel", move(rotate(bm_torus(1.0, 0.1, n_major=20, n_minor=4), "X", 90), y=0.12), "dourado")
    part("Olho", scale(bm_sphere(0.92, 16, 10), 1.0, 0.36, 0.62), "marfim")
    part("Iris", move(rotate(bm_cylinder(0.36, 0.12, n=14), "X", 90), y=-0.3), "roxo")
    part("Pupila", move(rotate(bm_cylinder(0.15, 0.08, n=10), "X", 90), y=-0.38), "interior")
    part("Brilho", move(bm_sphere(0.07, 6, 4), x=-0.12, y=-0.42, z=0.12), "branco")
    return "frente"


def icon_chute():
    with placed(place(rx=-55)):
        build_boot()
    # rastro do chute: arco no plano YZ, atrás da bota, girando em volta do joelho
    for i, (radius, arc) in enumerate(((1.55, 70), (1.25, 55))):
        swoosh = bm_torus(radius, 0.09, n_major=10, n_minor=4, arc=math.radians(arc), closed=False)
        swoosh = rotate(rotate(swoosh, "Y", 90), "X", 185 + i * 6)
        part(f"Rastro{i}", move(swoosh, x=0.35, y=1.35, z=0.95), "lilas")
    return "lado"


def icon_rajada():
    with placed(place(x=-0.55, y=0.5, z=0.55, s=0.85)):
        build_fist()
    with placed(place(x=0.35, y=-0.2, z=-0.25)):
        build_fist()
    for i, (z, ln) in enumerate(((0.7, 0.7), (0.25, 0.9), (-0.2, 0.6))):
        line = rotate(bm_cylinder(0.06, ln, n=6), "Y", 90)
        part(f"Rastro{i}", move(line, x=-1.25 - ln / 2 + 0.4, y=0.2, z=z), "lilas")
    return "frente_leve"


def icon_ataque():
    build_fist()
    return "frente_leve"


def icon_calcas():
    part("Cinto", move(bm_cube(1.32, 0.62, 0.26), z=0.92), "couro_escuro", bevel=0.05)
    part("Fivela", move(bm_cube(0.3, 0.1, 0.3), y=-0.33, z=0.92), "dourado", bevel=0.03)
    part("Quadril", move(bm_cube(1.26, 0.58, 0.55), z=0.55), "tecido", bevel=0.1)
    for side in (-1, 1):
        leg = bm_cube(0.56, 0.52, 1.45)
        for v in leg.verts:
            if v.co.z < 0:
                v.co.x *= 0.82
        leg = rotate(move(leg, z=-0.72), "Y", side * -5)
        part("Perna", move(leg, x=side * 0.33, z=0.5), "tecido", bevel=0.08)
        part("Joelho", move(bm_cube(0.36, 0.12, 0.3), x=side * 0.36, y=-0.28, z=-0.15), "couro", bevel=0.05)
        part("Barra", move(bm_cylinder(0.27, 0.16, n=10), x=side * 0.42, z=-0.88), "couro_claro")
    return "frente_leve"


def icon_pulseira():
    band = scale(bm_torus(0.88, 0.17, n_major=18, n_minor=4), 1, 1, 2.3)
    part("Banda", band, "couro")
    for z in (-0.4, 0.4):
        part("Aro", move(bm_torus(0.9, 0.08, n_major=18, n_minor=4), z=z), "dourado")
    for i, a in enumerate((-130, -90, -50)):
        x, y = math.cos(math.radians(a)) * 1.04, math.sin(math.radians(a)) * 1.04
        gem = move(scale(bm_ico(0.17, 1), 1, 0.6, 1.2), x=x, y=y)
        part(f"Gema{i}", gem, "roxo" if i == 1 else "dourado")
    return "pulseira"


def icon_gema():
    gem = bm_lathe([(0.0, 0.42), (0.5, 0.42), (0.84, 0.2), (0.92, 0.08), (0.0, -0.95)], 8)
    part("Gema", rotate(gem, "Z", 22.5), "gema_branca")
    return "gema"


def icon_removedor():
    part("Argola", move(rotate(bm_torus(0.22, 0.08, n_major=10, n_minor=4), "X", 90), z=1.05), "dourado")
    for side in (-1, 1):
        arm = move(bm_cube(0.2, 0.16, 1.5), z=-0.75)
        arm = rotate(arm, "Y", side * -10)
        part("Braco", move(arm, x=side * 0.12, z=0.9), "aco", bevel=0.03)
        tip = move(bm_cube(0.2, 0.12, 0.1), x=side * 0.22, z=-0.62)
        part("Ponta", tip, "aco", bevel=0.02)
    part("Pedra", move(scale(bm_ico(0.2, 1), 1, 0.6, 1.1), z=-0.82), "roxo")
    return "frente_leve"


def icon_dano():
    blade = [(-0.14, -0.2), (0.14, -0.2), (0.14, 1.2), (0.0, 1.46), (-0.14, 1.2)]
    with placed(place(ry=40)):
        part("Lamina", bm_prism(blade, 0.12), "aco", bevel=0.03)
        part("Guarda", move(bm_cube(0.78, 0.24, 0.17), z=-0.28), "dourado", bevel=0.04)
        part("Cabo", move(bm_cylinder(0.09, 0.5, n=8), z=-0.6), "couro_escuro")
        part("Pomo", move(bm_sphere(0.14, 8, 6), z=-0.9), "dourado")
    return "frente_leve"


def icon_defesa():
    shape = [(-0.85, 0.9), (0.85, 0.9), (0.85, 0.2), (0.6, -0.45), (0.0, -1.0), (-0.6, -0.45), (-0.85, 0.2)]
    part("Borda", move(bm_prism([(x * 1.13, z * 1.1 + 0.02) for x, z in shape], 0.22), y=0.08), "dourado", bevel=0.04)
    part("Escudo", bm_prism(shape, 0.3), "azul", bevel=0.06)
    cross_v = [(-0.11, 0.62), (0.11, 0.62), (0.11, -0.62), (-0.11, -0.62)]
    cross_h = [(-0.45, 0.24), (0.45, 0.24), (0.45, 0.02), (-0.45, 0.02)]
    part("CruzV", move(bm_prism(cross_v, 0.12), y=-0.17), "dourado", bevel=0.03)
    part("CruzH", move(bm_prism(cross_h, 0.12), y=-0.17), "dourado", bevel=0.03)
    return "frente_leve"


def star_points(outer, inner, n=5):
    pts = []
    for i in range(n * 2):
        a = math.pi / 2 + math.pi * i / n
        r = outer if i % 2 == 0 else inner
        pts.append((math.cos(a) * r, math.sin(a) * r))
    return pts


def icon_critico():
    part("Estrela", bm_prism(star_points(1.0, 0.46), 0.42), "dourado", bevel=0.1)
    part("Miolo", move(bm_prism(star_points(0.5, 0.23), 0.2), y=-0.22), "laranja", bevel=0.04)
    return "frente_leve"


ICONS = {
    "Vida": icon_vida,
    "Stamina": icon_stamina,
    "Mana": icon_mana,
    "Gold": icon_gold,
    "Personagem": icon_personagem,
    "Missoes": icon_missoes,
    "Aviso": icon_aviso,
    "Objetivo": icon_objetivo,
    "Feito": icon_feito,
    "Vidas": icon_vidas,
    "Esquiva": icon_esquiva,
    "Palma": icon_palma,
    "Foco": icon_foco,
    "Chute": icon_chute,
    "Rajada": icon_rajada,
    "PocaoVida": lambda: icon_pocao("carmesim"),
    "PocaoMana": lambda: icon_pocao("azul"),
    "PocaoStamina": lambda: icon_pocao("dourado"),
    "Ataque": icon_ataque,
    "Arma": icon_luvas,
    "Capacete": icon_capacete,
    "Armadura": icon_armadura,
    "Calcas": icon_calcas,
    "Botas": icon_botas,
    "Pulseira": icon_pulseira,
    "Colar": icon_colar,
    "Gema": icon_gema,
    "Removedor": icon_removedor,
    "Dano": icon_dano,
    "Defesa": icon_defesa,
    "Critico": icon_critico,
}

VIEWS = {
    "frente": Vector((0.0, -1.0, 0.05)),
    "frente_leve": Vector((0.32, -1.0, 0.28)),
    "tres_quartos": Vector((0.62, -1.0, 0.42)),
    "lado": Vector((-1.0, -0.55, 0.35)),
    "pulseira": Vector((0.25, -1.0, 0.75)),
    "gema": Vector((0.2, -1.0, 0.38)),
}

# ------------------------------------------------------------------ cena e render


def reset_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)
    PARTS.clear()


def setup_render():
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    world = scene.world or bpy.data.worlds.new("Mundo")
    scene.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (*to_linear(hex_rgb("#C9D6F0")), 1)
    bg.inputs[1].default_value = 0.42


def add_lights():
    def sun(name, rot, energy, color="#FFFFFF"):
        data = bpy.data.lights.new(name, "SUN")
        data.energy = energy
        data.color = to_linear(hex_rgb(color))
        data.angle = math.radians(12)
        ob = bpy.data.objects.new(name, data)
        ob.rotation_euler = [math.radians(a) for a in rot]
        bpy.context.collection.objects.link(ob)

    sun("Chave", (50, 0, -35), 4.2, "#FFF6E8")  # de cima, à esquerda e da frente
    sun("Recorte", (-60, 0, 160), 1.6, "#CFE0FF")  # de trás, contorno de luz


def add_camera(view):
    direction = VIEWS[view].normalized()
    data = bpy.data.cameras.new("Camera")
    data.type = "ORTHO"
    cam = bpy.data.objects.new("Camera", data)
    bpy.context.collection.objects.link(cam)
    cam.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    bpy.context.view_layer.update()
    # enquadra: pontos de todas as peças no espaço da câmera
    inv = cam.rotation_euler.to_matrix().to_4x4().inverted()
    xs, ys = [], []
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for ob in PARTS:
        ev = ob.evaluated_get(depsgraph)
        for v in ev.to_mesh().vertices:
            p = inv @ (ob.matrix_world @ v.co)
            xs.append(p.x)
            ys.append(p.y)
        ev.to_mesh_clear()
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    extent = max(max(xs) - min(xs), max(ys) - min(ys))
    data.ortho_scale = extent * 1.16
    center = cam.rotation_euler.to_matrix() @ Vector((cx, cy, 0))
    cam.location = center + direction * 20
    data.clip_end = 60


def render(name, out_dir):
    reset_scene()
    for key in list(MATERIALS):
        MATERIALS.pop(key)
    view = ICONS[name]()
    add_lights()
    add_camera(view)
    scene = bpy.context.scene
    scene.render.filepath = os.path.join(out_dir, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("ICONE", name, scene.render.filepath)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    out_dir = os.path.abspath(args[0] if args else "icones")
    STYLE = args[1] if len(args) > 1 else "suave"
    names = args[2:] or list(ICONS)
    os.makedirs(out_dir, exist_ok=True)
    setup_render()
    for icon_name in names:
        render(icon_name, out_dir)
