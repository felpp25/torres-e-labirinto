"""Arte da INTERFACE (docs/# Ascending Labyrinths RPG — HUD.md: MMORPG clássico / dark fantasy; metal escuro envelhecido,
bronze gasto, prata velha, pouco brilho). Molduras e ícones são MODELADOS (contornos 2D com espessura e chanfro) e
renderizados de cima no Cycles, com fundo transparente. Nada vem recortado da imagem de referência.

Roda DENTRO do Blender (MCP for Blender), numa cena própria "HUD" (não mexe na cena aberta):
    import sys, importlib
    sys.path.insert(0, r"<projeto>\\scripts\\blender")
    import hud as H; importlib.reload(H)
    H.render(["Slot"])      # só alguns, para avaliar
    H.render()              # todos os PNGs em lobby1-claude-code/hud/
    H.atlas()               # junta os ícones de 128 px num atlas só (Icones.png + Icones.json)

Coordenadas: 1 unidade = 100 px, centro da imagem na origem, x para a direita, y para cima, z para a câmera.
"""

from __future__ import annotations

import json
import math
import os

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "lobby1-claude-code", "hud")
PX = 100.0
SAMPLES = 96


# ---------------------------------------------------------------- cena e materiais


def scene():
    sc = bpy.data.scenes.get("HUD") or bpy.data.scenes.new("HUD")
    sc.render.engine = "CYCLES"
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    return sc


def _clear():
    sc = scene()
    for ob in list(sc.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for cu in list(bpy.data.curves):
        if cu.users == 0 and cu.name.startswith("HUD_"):
            bpy.data.curves.remove(cu)
    return sc


def _rig(sc, w: float, h: float):
    cam_data = bpy.data.cameras.new("HUD_cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(w, h) / PX
    cam = bpy.data.objects.new("HUD_cam", cam_data)
    cam.location = (0, 0, 20)
    sc.collection.objects.link(cam)
    sc.camera = cam
    # luz principal de cima à esquerda (como nas interfaces clássicas), contraluz fraca e preenchimento frio
    for name, rot, energy, color in (
        ("chave", (math.radians(38), math.radians(-34), 0), 3.2, (1.0, 0.94, 0.84)),
        ("volta", (math.radians(-50), math.radians(40), 0), 0.7, (0.70, 0.78, 1.0)),
    ):
        ld = bpy.data.lights.new("HUD_" + name, "SUN")
        ld.energy, ld.color, ld.angle = energy, color, math.radians(8)
        ob = bpy.data.objects.new("HUD_" + name, ld)
        ob.rotation_euler = rot
        sc.collection.objects.link(ob)
    world = bpy.data.worlds.get("HUD_mundo") or bpy.data.worlds.new("HUD_mundo")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.42, 0.43, 0.47, 1)
    bg.inputs[1].default_value = 0.55
    sc.world = world


def _lin(c):
    return tuple((x / 255 / 12.92) if x / 255 <= 0.04045 else ((x / 255 + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


def material(name: str, base, edge, metallic=0.75, rough=0.48, grime=0.5, scale=3.0, bump=0.12):
    """Metal (ou pedra) gasto: a cor da quina aparece onde o chanfro "lasca" (Bevel) e a sujeira escurece por ruído."""
    m = bpy.data.materials.get("HUD_" + name)
    if m:
        bpy.data.materials.remove(m)
    m = bpy.data.materials.new("HUD_" + name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    L = nt.links.new
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    bevel = nt.nodes.new("ShaderNodeBevel")
    bevel.samples = 6
    bevel.inputs["Radius"].default_value = 0.035
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    L(bevel.outputs[0], dot.inputs[0])
    L(geo.outputs["Normal"], dot.inputs[1])
    ramp = nt.nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value = 0.999
    ramp.inputs["From Max"].default_value = 0.93
    L(dot.outputs["Value"], ramp.inputs["Value"])
    coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 8
    noise.inputs["Roughness"].default_value = 0.65
    L(coord.outputs["Object"], noise.inputs["Vector"])
    wear = nt.nodes.new("ShaderNodeMath")  # desgaste irregular: quina × ruído
    wear.operation = "MULTIPLY"
    nr = nt.nodes.new("ShaderNodeMapRange")
    nr.inputs["From Min"].default_value = 0.35
    nr.inputs["From Max"].default_value = 0.6
    L(noise.outputs[0], nr.inputs["Value"])
    L(ramp.outputs[0], wear.inputs[0])
    L(nr.outputs[0], wear.inputs[1])
    dirt = nt.nodes.new("ShaderNodeMix")
    dirt.data_type = "RGBA"
    dark = tuple(c * (1 - grime) for c in _lin(base)[:3]) + (1.0,)
    colors = [i for i in dirt.inputs if i.type == "RGBA"]
    colors[0].default_value, colors[1].default_value = dark, _lin(base)
    fac = next(i for i in dirt.inputs if i.type == "VALUE")
    L(noise.outputs[0], fac)
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    colors2 = [i for i in mix.inputs if i.type == "RGBA"]
    out_dirt = next(o for o in dirt.outputs if o.type == "RGBA")
    L(out_dirt, colors2[0])
    colors2[1].default_value = _lin(edge)
    L(wear.outputs[0], next(i for i in mix.inputs if i.type == "VALUE"))
    L(next(o for o in mix.outputs if o.type == "RGBA"), bsdf.inputs["Base Color"])
    bp = nt.nodes.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = bump
    bp.inputs["Distance"].default_value = 0.05
    L(noise.outputs[0], bp.inputs["Height"])
    L(bp.outputs[0], bsdf.inputs["Normal"])
    return m


MATS: dict = {}


def mats():
    if MATS:
        try:
            MATS["ferro"].name
            return MATS
        except ReferenceError:
            MATS.clear()
    M = MATS
    M["ferro"] = material("ferro", (78, 74, 78), (158, 148, 138), 0.6, 0.52, 0.45)
    M["escuro"] = material("escuro", (24, 23, 26), (58, 55, 56), 0.3, 0.75, 0.4)
    M["bronze"] = material("bronze", (112, 84, 54), (214, 176, 122), 0.8, 0.42, 0.6)
    M["prata"] = material("prata", (134, 134, 140), (226, 226, 230), 0.75, 0.4, 0.5)
    M["ouro"] = material("ouro", (196, 146, 48), (255, 224, 140), 0.75, 0.36, 0.45)
    M["vermelho"] = material("vermelho", (168, 26, 30), (255, 120, 104), 0.1, 0.35, 0.4, bump=0.05)
    M["amarelo"] = material("amarelo", (222, 160, 40), (255, 226, 140), 0.1, 0.4, 0.35, bump=0.05)
    M["azul"] = material("azul", (36, 84, 178), (150, 190, 255), 0.1, 0.32, 0.4, bump=0.05)
    M["roxo"] = material("roxo", (96, 44, 168), (192, 140, 255), 0.1, 0.35, 0.4, bump=0.05)
    M["vidro"] = material("vidro", (92, 104, 112), (210, 222, 226), 0.1, 0.2, 0.3, bump=0.02)
    M["couro"] = material("couro", (96, 62, 40), (168, 120, 82), 0.0, 0.75, 0.5)
    M["papel"] = material("papel", (186, 158, 112), (226, 204, 162), 0.0, 0.85, 0.35)
    M["pele"] = material("pele", (172, 128, 98), (222, 182, 150), 0.0, 0.7, 0.35, bump=0.06)
    return M


# ---------------------------------------------------------------- formas


def shape(loops, mat: str, z=0.0, depth=0.06, bevel=0.02, name="forma"):
    """Contorno(s) fechados em px (furos = contornos de dentro) com espessura e chanfro."""
    sc = scene()
    cu = bpy.data.curves.new("HUD_" + name, "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    cu.extrude = depth / 2
    cu.bevel_depth = bevel
    cu.bevel_resolution = 2
    cu.offset = -bevel  # o chanfro não passa do contorno
    for pts in loops:
        sp = cu.splines.new("POLY")
        sp.points.add(len(pts) - 1)
        for p, (x, y) in zip(sp.points, pts):
            p.co = (x / PX, y / PX, 0, 1)
        sp.use_cyclic_u = True
    ob = bpy.data.objects.new("HUD_" + name, cu)
    ob.location.z = z
    cu.materials.append(mats()[mat])
    sc.collection.objects.link(ob)
    return ob


def rect(x0, y0, x1, y1, cut=0.0):
    if cut <= 0:
        return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    c = cut
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c),
            (x0, y0 + c)]


def circle(cx, cy, r, n=64):
    return [(cx + r * math.cos(2 * math.pi * k / n), cy + r * math.sin(2 * math.pi * k / n)) for k in range(n)]


def arc(cx, cy, r, a0, a1, n=24):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * k / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * k / n)))
            for k in range(n + 1)]


def diamond(cx, cy, rx, ry=None):
    ry = ry or rx
    return [(cx + rx, cy), (cx, cy + ry), (cx - rx, cy), (cx, cy - ry)]


def smooth(pts, times=2):
    """Chaikin: arredonda um polígono fechado."""
    for _ in range(times):
        out = []
        for i, a in enumerate(pts):
            b = pts[(i + 1) % len(pts)]
            out.append((a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25))
            out.append((a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75))
        pts = out
    return pts


def capsule(x0, y0, x1, y1, r, n=10):
    a = math.degrees(math.atan2(y1 - y0, x1 - x0))
    return arc(x1, y1, r, a - 90, a + 90, n) + arc(x0, y0, r, a + 90, a + 270, n)


def move(pts, dx=0.0, dy=0.0, s=1.0, rot=0.0):
    c, k = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    return [((x * c - y * k) * s + dx, (x * k + y * c) * s + dy) for x, y in pts]


def crescent(cx, cy, r_out, r_in, a0, a1, shift=0.0):
    return arc(cx, cy, r_out, a0, a1) + list(reversed(arc(cx + shift, cy, r_in, a0, a1)))


# ---------------------------------------------------------------- molduras (9 partes)


def moldura():
    """Janela grande, 384 × 384, cantos de 96: trilho duplo de bronze sobre ferro e cantoneiras com ponta."""
    h = 176
    shape([rect(-h, -h, h, h, 14), rect(-h + 18, -h + 18, h - 18, h - 18, 10)], "ferro", 0, 0.08, 0.03)
    shape([rect(-h + 1, -h + 1, h - 1, h - 1, 14), rect(-h + 7, -h + 7, h - 7, h - 7, 12)], "bronze", 0.07, 0.06, 0.022)
    shape([rect(-h + 14, -h + 14, h - 14, h - 14, 10), rect(-h + 18, -h + 18, h - 18, h - 18, 9)], "bronze", 0.06, 0.05, 0.015)
    for sx in (-1, 1):
        for sy in (-1, 1):
            def f(pts):
                q = [(sx * x, sy * y) for x, y in pts]
                return q if sx * sy > 0 else list(reversed(q))
            c = h - 4
            # cantoneira: lasca de ferro com pontas que correm pelos dois lados
            shape([f([(c + 10, c + 10), (c - 24, c + 4), (c - 62, c - 2), (c - 30, c - 12), (c - 22, c - 22),
                      (c - 12, c - 30), (c - 2, c - 62), (c + 4, c - 24)])], "ferro", 0.14, 0.09, 0.04)
            shape([f([(c + 5, c + 5), (c - 18, c), (c - 34, c - 4), (c - 14, c - 9), (c - 9, c - 14), (c - 4, c - 34),
                      (c, c - 18)])], "bronze", 0.23, 0.05, 0.03)
            shape([f(diamond(c - 9, c - 9, 9))], "prata", 0.30, 0.05, 0.035)


def moldura_peq():
    """Quadro pequeno, 192 × 96, cantos de 28."""
    w, h = 92, 44
    shape([rect(-w, -h, w, h, 10)], "escuro", -0.05, 0.02, 0.0)
    shape([rect(-w, -h, w, h, 10), rect(-w + 8, -h + 8, w - 8, h - 8, 7)], "ferro", 0, 0.06, 0.025)
    shape([rect(-w + 1, -h + 1, w - 1, h - 1, 10), rect(-w + 5, -h + 5, w - 5, h - 5, 8)], "bronze", 0.06, 0.04, 0.016)
    for sx in (-1, 1):
        for sy in (-1, 1):
            shape([diamond(sx * (w - 7), sy * (h - 7), 7)], "bronze", 0.12, 0.05, 0.028)


def _tag(w, h, tip, d):
    return [(-w + tip + d * 0.4, -h + d), (w - tip - d * 0.4, -h + d), (w - d * 1.4, 0), (w - tip - d * 0.4, h - d),
            (-w + tip + d * 0.4, h - d), (-w + d * 1.4, 0)]


def botao():
    """Botão de menu, 320 × 88, pontas em seta."""
    w, h = 156, 40
    shape([_tag(w, h, 24, 0)], "escuro", -0.05, 0.02, 0.0)
    shape([_tag(w, h, 24, 0), _tag(w, h, 24, 9)], "ferro", 0, 0.06, 0.026)
    shape([_tag(w, h, 24, 1), _tag(w, h, 24, 5)], "bronze", 0.06, 0.04, 0.016)
    for sx in (-1, 1):
        shape([diamond(sx * (w - 9), 0, 8, 10)], "bronze", 0.12, 0.05, 0.03)


def botao_ativo():
    """O mesmo botão aceso (prata e azul escuro): janela aberta ou mouse em cima."""
    w, h = 156, 40
    shape([_tag(w, h, 24, 0)], "escuro", -0.05, 0.02, 0.0)
    shape([_tag(w, h, 24, 0), _tag(w, h, 24, 9)], "ferro", 0, 0.06, 0.026)
    shape([_tag(w, h, 24, 1), _tag(w, h, 24, 6)], "prata", 0.06, 0.05, 0.02)
    for sx in (-1, 1):
        shape([diamond(sx * (w - 9), 0, 10, 13)], "azul", 0.12, 0.06, 0.04)


def barra():
    """Moldura de barra, 400 × 48: reta à esquerda (entra no medalhão), ponta à direita. Furo no meio."""
    x0, x1, h = -196, 176, 20
    outer = [(x0, -h), (x1, -h), (196, 0), (x1, h), (x0, h)]
    inner = [(x0 + 6, -h + 6), (x1 - 3, -h + 6), (186, 0), (x1 - 3, h - 6), (x0 + 6, h - 6)]
    shape([outer, inner], "ferro", 0, 0.06, 0.022)
    o2 = [(x0 + 1, -h + 1), (x1 - 1, -h + 1), (194, 0), (x1 - 1, h - 1), (x0 + 1, h - 1)]
    i2 = [(x0 + 4, -h + 4), (x1 - 2, -h + 4), (189, 0), (x1 - 2, h - 4), (x0 + 4, h - 4)]
    shape([o2, i2], "bronze", 0.06, 0.04, 0.012)


def barra_chefe():
    """Barra do chefe, 512 × 80, pontas trabalhadas dos dois lados. Furo no meio."""
    w, h = 250, 24
    outer = [(-w + 30, -h), (w - 30, -h), (w, 0), (w - 30, h), (-w + 30, h), (-w, 0)]
    inner = [(-w + 36, -h + 8), (w - 36, -h + 8), (w - 18, 0), (w - 36, h - 8), (-w + 36, h - 8), (-w + 18, 0)]
    shape([outer, inner], "ferro", 0, 0.07, 0.028)
    o2 = [(-w + 31, -h + 1), (w - 31, -h + 1), (w - 3, 0), (w - 31, h - 1), (-w + 31, h - 1), (-w + 3, 0)]
    i2 = [(-w + 34, -h + 5), (w - 34, -h + 5), (w - 10, 0), (w - 34, h - 5), (-w + 34, h - 5), (-w + 10, 0)]
    shape([o2, i2], "bronze", 0.07, 0.05, 0.016)
    for s in (-1, 1):
        shape([[(s * (w - 34), 36), (s * (w - 46), 20), (s * (w - 34), 12), (s * (w - 22), 20)][::s]], "ferro", 0.12, 0.07, 0.03)
        shape([[(s * (w - 34), -36), (s * (w - 46), -20), (s * (w - 34), -12), (s * (w - 22), -20)][::-s]], "ferro", 0.12, 0.07, 0.03)
        shape([diamond(s * (w - 34), 0, 12, 22)], "bronze", 0.16, 0.08, 0.04)
        shape([diamond(s * (w - 34), 0, 6, 11)], "vermelho", 0.26, 0.06, 0.03)


def medalhao():
    """Medalhão do nível, 256 × 256: anel de bronze com oito pontas."""
    for k in range(8):
        a = k * 45
        r, half = (122, 15) if k % 2 == 0 else (110, 10)
        shape([move([(88, -half), (r, 0), (88, half)], rot=a)], "ferro", 0.02, 0.06, 0.03)
    shape([circle(0, 0, 104)], "escuro", -0.04, 0.02, 0)
    shape([circle(0, 0, 104), circle(0, 0, 82)], "ferro", 0.06, 0.09, 0.04)
    shape([circle(0, 0, 102), circle(0, 0, 95)], "bronze", 0.15, 0.06, 0.025)
    shape([circle(0, 0, 87), circle(0, 0, 82)], "bronze", 0.13, 0.05, 0.02)
    for k in range(4):
        shape([move(diamond(98, 0, 13, 9), rot=k * 90)], "prata", 0.22, 0.06, 0.035)
    for k in range(24):
        if k % 6:
            shape([move(circle(91, 0, 2.6, 12), rot=k * 15)], "bronze", 0.15, 0.04, 0.012)


def slot():
    """Compartimento, 128 × 128, cantos de 32."""
    h = 62
    shape([rect(-h, -h, h, h, 12)], "escuro", -0.06, 0.02, 0)
    shape([rect(-h, -h, h, h, 12), rect(-h + 10, -h + 10, h - 10, h - 10, 8)], "ferro", 0, 0.07, 0.03)
    shape([rect(-h + 1, -h + 1, h - 1, h - 1, 12), rect(-h + 5, -h + 5, h - 5, h - 5, 10)], "bronze", 0.07, 0.05, 0.018)
    shape([rect(-h + 10, -h + 10, h - 10, h - 10, 8), rect(-h + 12.5, -h + 12.5, h - 12.5, h - 12.5, 7)], "bronze", 0.02, 0.04, 0.01)


def tecla():
    """Plaquinha da tecla, 64 × 64."""
    shape([rect(-29, -29, 29, 29, 8)], "ferro", 0, 0.05, 0.02)
    shape([rect(-29, -29, 29, 29, 8), rect(-24, -24, 24, 24, 6)], "bronze", 0.05, 0.04, 0.015)
    shape([rect(-23, -23, 23, 23, 6)], "escuro", 0.05, 0.02, 0.008)


# ---------------------------------------------------------------- ícones (128 × 128)


def ic_vida():
    pts = [(0, -46), (-30, -18), (-50, 8), (-50, 34), (-36, 48), (-18, 48), (0, 32), (18, 48), (36, 48), (50, 34),
           (50, 8), (30, -18)]
    shape([smooth(pts, 2)], "vermelho", 0, 0.16, 0.14)


def ic_stamina():
    shape([[(14, 54), (-36, -8), (-6, -4), (-18, -54), (36, 14), (6, 8), (30, 54)]], "amarelo", 0, 0.12, 0.028)


def ic_mana():
    pts = [(-3, 60), (-12, 34), (-30, 4), (-40, -16), (-38, -38), (-20, -54), (20, -54), (38, -38), (40, -16), (30, 4),
           (12, 34), (3, 60)]
    shape([smooth(pts, 2)], "azul", 0, 0.12, 0.05)
    shape([move(smooth(pts, 2), 0, -8, 0.7)], "azul", 0.10, 0.10, 0.09)


def ic_gold():
    shape([circle(0, 0, 52)], "ouro", 0, 0.10, 0.05)
    shape([circle(0, 0, 46), circle(0, 0, 39)], "ouro", 0.10, 0.05, 0.02)
    shape([diamond(0, 0, 17, 25)], "ouro", 0.10, 0.07, 0.045)


def ic_personagem():
    """Elmo fechado (frente)."""
    casco = [(0, 58), (-26, 52), (-42, 30), (-44, 0), (-36, -32), (-20, -56), (-6, -56), (-5, -18), (5, -18), (6, -56),
             (20, -56), (36, -32), (44, 0), (42, 30), (26, 52)]
    olho = [(-33, 8), (-9, 2), (-9, -12), (-30, -7)]
    shape([move(smooth(casco, 1), 0, 0, 0.9)], "escuro", -0.05, 0.02, 0)
    shape([smooth(casco, 1), olho, [(-x, y) for x, y in reversed(olho)]], "bronze", 0, 0.16, 0.035)
    shape([[(0, 60), (-6, 46), (-5, 8), (0, 0), (5, 8), (6, 46)]], "prata", 0.20, 0.06, 0.04)


def ic_missoes():
    """Pergaminho com uma exclamação."""
    shape([rect(-34, -44, 34, 44, 4)], "papel", 0, 0.05, 0.02)
    for y in (46, -46):
        shape([capsule(-42, y, 42, y, 10)], "papel", 0.08, 0.10, 0.07)
        for s in (-1, 1):
            shape([circle(s * 48, y, 7, 20)], "bronze", 0.12, 0.10, 0.04)
    shape([[(-8, 30), (8, 30), (4, -10), (-4, -10)]], "vermelho", 0.08, 0.05, 0.02)
    shape([circle(0, -24, 7, 24)], "vermelho", 0.08, 0.05, 0.03)


def _bota(q):
    bota = [(-8, 52), (28, 52), (26, 10), (32, -6), (54, -16), (58, -40), (-10, -40), (-12, -10), (-6, 14)]
    shape([q(smooth(bota, 1))], "couro", 0, 0.14, 0.06)
    shape([q([(-13, -34), (62, -34), (62, -50), (34, -50), (28, -44), (14, -44), (10, -50), (-13, -50)])], "ferro", 0.04,
          0.14, 0.03)
    shape([q(rect(-11, 38, 31, 56, 3))], "bronze", 0.10, 0.10, 0.03)
    shape([q(rect(-13, -2, 30, 8, 2))], "bronze", 0.12, 0.08, 0.02)


def ic_esquiva():
    """Bota com rastro de vento."""
    _bota(lambda p: move(p, 2, 0))
    for y, x0, x1 in ((34, -62, -18), (6, -56, -18), (-22, -62, -20)):
        shape([[(x0, y), (x1, y + 7), (x1, y - 6)]], "prata", 0.02, 0.06, 0.02)


def _mao(mat="pele"):
    shape([smooth([(-30, -8), (-28, -44), (-14, -56), (18, -56), (32, -36), (32, -4), (-28, 4)], 2)], mat, 0, 0.12, 0.07)
    for x, y, r in ((-22, 38, 8.5), (-6, 50, 9), (11, 47, 9), (26, 32, 8)):
        shape([capsule(x * 0.9, -8, x * 1.08, y, r)], mat, 0.02, 0.12, 0.07)
    shape([capsule(-26, -24, -50, 8, 9)], mat, 0.02, 0.12, 0.07)


def ic_palma():
    """Palma de Ferro: mão aberta de ferro."""
    _mao("prata")
    shape([rect(-26, -62, 26, -50, 4)], "bronze", 0.08, 0.12, 0.04)


def ic_foco():
    """Foco Interior: olho dentro de um anel com pontas."""
    for k in range(8):
        shape([move([(44, -7), (60, 0), (44, 7)], rot=k * 45)], "bronze", 0, 0.06, 0.02)
    shape([circle(0, 0, 47), circle(0, 0, 39)], "bronze", 0.04, 0.07, 0.03)
    olho = arc(0, -18, 38, 28, 152, 18) + arc(0, 18, 38, 208, 332, 18)
    shape([olho], "prata", 0, 0.06, 0.03)
    shape([circle(0, 0, 14, 40)], "azul", 0.06, 0.08, 0.05)
    shape([circle(0, 0, 6, 24)], "escuro", 0.16, 0.03, 0.01)


def ic_chute():
    """Chute Giratório: a bota no alto do giro e o arco em volta."""
    shape([crescent(0, 0, 60, 49, -150, 60, 6)], "prata", 0, 0.06, 0.02)
    shape([move([(0, 15), (24, 0), (0, -15)], 32, 48, 1, 140)], "prata", 0.02, 0.06, 0.02)
    _bota(lambda p: move(p, -6, 2, 0.74, 42))


def _punho(dx, dy, s, mat):
    def q(p):
        return move(p, dx, dy, s)
    shape([q(smooth([(-30, -30), (30, -30), (34, 22), (-34, 22)], 1))], mat, 0, 0.12, 0.06)
    for x in (-24, -8, 8, 24):
        shape([q(capsule(x, 2, x, 24, 8.5))], mat, 0.06, 0.12, 0.06)
    shape([q(capsule(-30, -8, 14, -12, 9))], mat, 0.12, 0.12, 0.06)
    shape([q(rect(-26, -46, 26, -30, 4))], "bronze", 0.02, 0.12, 0.04)


def ic_rajada():
    """Rajada de Cem Punhos: três punhos e riscos de velocidade."""
    for k, (x, y) in enumerate(((-34, 34), (36, 26))):
        _punho(x, y, 0.5, "pele")
    _punho(0, -12, 0.88, "pele")
    for x in (-54, 54):
        shape([[(x, -4), (x - 3, -50), (x + 3, -50)]], "prata", 0, 0.05, 0.015)


def ic_ataque():
    """Atacar (botão do celular): um punho."""
    _punho(0, 6, 1.15, "pele")


def _pocao(mat):
    corpo = smooth([(-12, 22), (-14, 8), (-38, -12), (-42, -38), (-26, -56), (26, -56), (42, -38), (38, -12), (14, 8),
                    (12, 22)], 2)
    shape([corpo], "vidro", 0, 0.14, 0.09)
    liq = smooth([(-32, -10), (-36, -36), (-22, -50), (22, -50), (36, -36), (32, -10)], 2)
    shape([liq], mat, 0.15, 0.06, 0.05)
    shape([rect(-14, 18, 14, 42, 3)], "vidro", 0.02, 0.12, 0.05)
    shape([rect(-17, 34, 17, 44, 3)], "bronze", 0.12, 0.10, 0.03)
    shape([rect(-11, 42, 11, 58, 3)], "couro", 0.02, 0.12, 0.05)
    shape([capsule(-26, -26, -22, -14, 3.5)], "papel", 0.26, 0.02, 0.01)


def ic_pocao_vida():
    _pocao("vermelho")


def ic_pocao_mana():
    _pocao("azul")


def ic_pocao_stamina():
    _pocao("amarelo")


def ic_aviso():
    shape([[(-12, 54), (12, 54), (7, -14), (-7, -14)]], "ouro", 0, 0.10, 0.05)
    shape([circle(0, -38, 13, 32)], "ouro", 0, 0.10, 0.06)


def ic_objetivo():
    shape([diamond(0, 0, 46), diamond(0, 0, 28)], "ouro", 0, 0.10, 0.05)
    shape([diamond(0, 0, 14)], "ouro", 0, 0.10, 0.06)


def ic_feito():
    shape([[(-50, 2), (-34, 20), (-12, -6), (34, 46), (50, 30), (-12, -42)]], "ouro", 0, 0.10, 0.05)


def ic_coracao_vida():
    """Vidas do grupo (na torre): coração com moldura."""
    pts = [(0, -46), (-30, -18), (-50, 8), (-50, 34), (-36, 48), (-18, 48), (0, 32), (18, 48), (36, 48), (50, 34),
           (50, 8), (30, -18)]
    shape([smooth(pts, 2)], "bronze", 0, 0.10, 0.06)
    shape([move(smooth(pts, 2), 0, 1, 0.74)], "vermelho", 0.10, 0.10, 0.08)


# nome -> (função, largura, altura)
FRAMES = {
    "Moldura": (moldura, 384, 384),
    "MolduraPeq": (moldura_peq, 192, 96),
    "Botao": (botao, 320, 88),
    "BotaoAtivo": (botao_ativo, 320, 88),
    "Barra": (barra, 400, 48),
    "BarraChefe": (barra_chefe, 512, 80),
    "Medalhao": (medalhao, 256, 256),
    "Slot": (slot, 128, 128),
    "Tecla": (tecla, 64, 64),
}
ICONS = {
    "Vida": ic_vida, "Stamina": ic_stamina, "Mana": ic_mana, "Gold": ic_gold, "Personagem": ic_personagem,
    "Missoes": ic_missoes, "Aviso": ic_aviso, "Objetivo": ic_objetivo, "Feito": ic_feito, "Vidas": ic_coracao_vida,
    "Esquiva": ic_esquiva, "Palma": ic_palma, "Foco": ic_foco, "Chute": ic_chute, "Rajada": ic_rajada,
    "PocaoVida": ic_pocao_vida, "PocaoMana": ic_pocao_mana, "PocaoStamina": ic_pocao_stamina,
    "Ataque": ic_ataque,
}


def render(names=None, scale=2):
    """Renderiza em `scale`× (os PNGs de moldura ficam nessa resolução; o atlas reduz os ícones)."""
    os.makedirs(os.path.join(OUT, "icones"), exist_ok=True)
    todo = [(n, f, w, h, OUT) for n, (f, w, h) in FRAMES.items()]
    todo += [(n, f, 128, 128, os.path.join(OUT, "icones")) for n, f in ICONS.items()]
    done = []
    for name, fn, w, h, folder in todo:
        if names and name not in names:
            continue
        sc = _clear()
        _rig(sc, w, h)
        fn()
        sc.render.resolution_x, sc.render.resolution_y = w * scale, h * scale
        sc.render.resolution_percentage = 100
        # reduzida na tela a arte escurece (medido no jogo: ícones de 26 px sumiam)
        sc.view_settings.exposure = 0.9 if folder != OUT else 0.5
        sc.render.filepath = os.path.join(folder, name + ".png")
        bpy.ops.render.render(write_still=True, scene=sc.name)
        done.append(name)
    return done


def _contorno(a, r):
    """Contorno escuro em volta do ícone (destaca sobre barra ou fundo da mesma cor)."""
    import numpy as np

    alpha = a[..., 3]
    h, w = alpha.shape
    pad = np.pad(alpha, r)
    grow = np.zeros_like(alpha)
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            d = math.hypot(dx, dy)
            if d <= r + 0.3:
                peso = min(1.0, r + 0.8 - d)
                grow = np.maximum(grow, pad[r + dy:r + dy + h, r + dx:r + dx + w] * peso)
    out = np.zeros_like(a)
    total = np.maximum(alpha, grow * 0.92)
    dark = np.array([0.05, 0.04, 0.04])
    k = (alpha / np.maximum(total, 1e-4))[..., None]
    out[..., :3] = a[..., :3] * k + dark * (1 - k)
    out[..., 3] = total
    return out


def atlas(cell=128, cols=8):
    """Ícones de 128 px num PNG só (o Roblox recorta por ImageRectOffset). Usa numpy do próprio Blender."""
    import numpy as np

    names = list(ICONS)
    rows = math.ceil(len(names) / cols)
    size = 1024
    sheet = np.zeros((size, size, 4), np.float32)
    table = {}
    for i, n in enumerate(names):
        img = bpy.data.images.load(os.path.join(OUT, "icones", n + ".png"))
        w, h = img.size
        a = np.array(img.pixels[:], np.float32).reshape(h, w, 4)[::-1]
        bpy.data.images.remove(img)
        k = w // cell
        a[..., :3] *= a[..., 3:4]
        a = a.reshape(cell, k, cell, k, 4).mean((1, 3))
        a[..., :3] /= np.maximum(a[..., 3:4], 1e-4)
        a = _contorno(a, 4)
        x, y = (i % cols) * cell, (i // cols) * cell
        sheet[y:y + cell, x:x + cell] = a
        table[n] = [x, y]
    out = bpy.data.images.new("HUD_atlas", size, size, alpha=True)
    out.pixels = sheet[::-1].ravel().tolist()
    out.filepath_raw = os.path.join(OUT, "Icones.png")
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    with open(os.path.join(OUT, "Icones.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump({"cell": cell, "icons": table}, fh, indent=1)
    return rows, table
