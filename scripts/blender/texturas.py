"""Texturas próprias dos personagens do Lobby 1 (Guia de Designer, seção 9), feitas no Blender (MCP).

As malhas vêm do Tripo (lobby1-claude-code/Tripo/{Bosses,mobs,NPC's}/) já COM esqueleto (Mixamo nos humanoides; a
Lasca-Viva e o Brokk com o esqueleto de 78 ossos do Tripo; o Kokuryū com o "Outro"). A textura do Tripo NÃO é usada
(decisão do designer): a textura nasce aqui, em duas etapas.

1. ASSAR os dados da superfície no Cycles, texel a texel da UV nova (Smart UV 66°, margem 0,02): posição e normal no
   espaço do modelo, zona de cada face, dois ruídos suaves, AO perto (frestas), AO longe (sombra das dobras) e a
   máscara de bordas (nó Bevel). O mapa normal sai pronto do Cycles (bordas arredondadas pelo Bevel, formato OpenGL,
   o único que o Roblox aceita).
2. COMPOR os mapas finais em numpy a partir desses dados, com as cores e os valores do guia: ColorMap, RoughnessMap,
   MetalnessMap e a máscara de emissão (cinza: preto não brilha, branco brilha). Mexer numa cor ou máscara não precisa
   assar de novo.

Regras do guia: a cor não leva luz (só um AO leve nas frestas), 3 a 6 zonas por malha, sem ruído fotográfico, PBR
completo, o que brilha vai na máscara de emissão, bordas gastas, 1024 nos chefões e NPCs e 512 nos mobs.

No Roblox, cor final = (luz + máscara × EmissiveStrength × EmissiveTint) × ColorMap (documentação do
SurfaceAppearance): a COR do brilho vem da ColorMap. Por isso o que brilha é pintado na cor do brilho (lava laranja,
cristal roxo) e o EmissiveTint fica branco: com a cor só no tint, lava e cristal da mesma malha não brilhariam em cores
diferentes. A fase 3 do Fornax (núcleo roxo) troca a ColorMap por uma segunda versão.

Uso no Blender (pelo MCP):
    import sys, importlib
    sys.path.insert(0, r"<projeto>\\scripts\\blender")
    import lobby1_blender as LB, texturas as T
    importlib.reload(LB); importlib.reload(T)
    mesh, arm = T.preparar("Fornax")
    dados = T.assar_dados(mesh, "Fornax")
    mapas = T.compor("Fornax", dados)
    T.preview(mesh, "Fornax")
    print(T.exportar("Fornax", mesh, arm))
"""

from __future__ import annotations

import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector

import lobby1_blender as LB

TRIPO = os.path.join(LB.ROOT, "lobby1-claude-code", "Tripo")
MODELOS = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos")

# ----------------------------------------------------------------- paleta (Guia de Designer, seção 1)

PALETA = {
    "void_black": "#160D20",
    "dark_stone": "#40364A",
    "dark_purple": "#35104F",
    "arcane_violet": "#8B36D6",
    "energy_purple": "#C18AFF",
    "crystal": "#B9A7D1",
    "moss_deep": "#2E4A2A",
    "musgo_lume": "#7BD66A",
    "gunmetal": "#252832",
    "silver": "#A5A5B0",
    "auren": "#8C7A4E",
    "magma_deep": "#7A1A08",
    "lava": "#FF5A1F",
    "brasa": "#FFA040",
}


def _srgb_para_linear(c):
    c = np.asarray(c, dtype=np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _linear_para_srgb(c):
    c = np.clip(np.asarray(c, dtype=np.float32), 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def cor(nome_ou_hex: str) -> np.ndarray:
    """Cor da paleta (ou "#RRGGBB") em RGB LINEAR (as misturas são feitas em linear)."""
    h = PALETA.get(nome_ou_hex, nome_ou_hex).lstrip("#")
    srgb = [int(h[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    return _srgb_para_linear(srgb)


def suave(a: float, b: float, x):
    """smoothstep de a até b (a > b inverte)."""
    t = np.clip((np.asarray(x, dtype=np.float32) - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def misturar(c0, c1, t):
    t = np.asarray(t, dtype=np.float32)[..., None]
    return np.asarray(c0, dtype=np.float32) * (1 - t) + np.asarray(c1, dtype=np.float32) * t


# ----------------------------------------------------------------- personagens

# altura = no jogo (studs; o export sai com 1 unidade = 1 stud). triangulos = orçamento do guia (seção 10).
PERSONAGENS = {
    "Fornax": {
        "arquivo": os.path.join("Bosses", "Golem Boss.glb"),
        # o guia pede 35-45 studs (arena nova da Torre 1); até lá ele veste o corpo do chefão atual (8 x 10 x 8)
        "altura": 11.0,
        "textura": 1024,
        "triangulos": 10000,
        "saida": "chefoes",
        "zonas": ["basalto", "punho", "coracao"],
    },
    "LascaViva": {
        "arquivo": os.path.join("mobs", "Lasca Viva.glb"),
        "altura": 5.5,
        # guia: mobs 512, 1024 se aparecem de perto; a Lasca luta colada no jogador (Cabeçada)
        "textura": 1024,
        "triangulos": 8000,
        "saida": "personagens",
        "zonas": ["casca"],
        # corpo = esfera (medido na malha de 1 de altura): centro em z 0,55, raio 0,437; a boca é a cavidade da frente
        "esfera": (0.55, 0.437),
    },
    "Cavaleiro": {
        "arquivo": os.path.join("Bosses", "skeleton warrior Boss.glb"),
        # o guia pede 28-35 studs (a definir no blockout da Torre 2); até lá, o tamanho do chefão atual
        "altura": 11.0,
        "textura": 1024,
        "triangulos": 10000,
        "saida": "chefoes",
        "lixo_faces": 0,  # os espinhos são pedacinhos soltos: nada sai
        "zonas": ["armadura", "prata", "capa", "cranio", "auren", "espada", "peito"],
    },
    "Esqueleto": {
        "arquivo": os.path.join("mobs", "Skeleton.glb"),
        "altura": 5.5,
        "textura": 1024,  # mob de perto (luta corpo a corpo); ossos finos precisam de resolução
        "triangulos": 8000,
        "saida": "personagens",
        "lixo_faces": 0,  # cada osso, dente e falange é um pedacinho solto
        "zonas": ["osso", "ponta", "cranio", "auren", "dente"],
    },
    # NPCs: as cores da arte de cada um (guia: a paleta do lobby não vale para eles)
    "Ariadne": {
        "arquivo": os.path.join("NPC's", "Ariadna.glb"),
        "altura": 5.5,
        "textura": 1024,
        "triangulos": 8000,
        "saida": "personagens",
        "lixo_faces": 0,
        "zonas": ["vestido", "capa", "pele", "cabelo", "couro", "ouro", "fio", "calca", "olho"],
        # guia, seção 4: quíton creme e dourado claro, capa curta, botas e braçadeiras de couro, trança castanho-escura
        # com anéis, carretel dourado e as voltas do fio brilhando no antebraço; sem ciano
        "materiais": {
            "vestido": {"a": "#E6D8B8", "b": "#F1E7CE", "rug": 0.85},
            "capa": {"a": "#C9A65E", "b": "#D9BA74", "rug": 0.8},
            "pele": {"a": "#E3AE8C", "b": "#ECBC9C", "rug": 0.6, "fresta": 0.4},
            "cabelo": {"a": "#3A2416", "b": "#4E3220", "rug": 0.7},
            "couro": {"a": "#5E3E26", "b": "#74503A", "rug": 0.65},
            "ouro": {"a": "#C9A04A", "b": "#E2BE66", "rug": 0.35, "metal": 1.0},
            "fio": {"a": "#F5C861", "b": "#FFE08E", "rug": 0.3, "metal": 0.5, "brilho": 0.9},
            # zona das pernas: na arte do designer elas ficam à mostra entre a túnica e as botas (pele)
            "calca": {"a": "#DDA585", "b": "#E8B696", "rug": 0.6, "fresta": 0.4},
            "olho": {"a": "#2A1A10", "b": "#3A2416", "rug": 0.2, "fresta": 0.0},
        },
    },
    "Brokk": {
        "arquivo": os.path.join("NPC's", "Brokk.glb"),
        "altura": 3.8,
        "textura": 1024,
        "triangulos": 8000,
        "saida": "personagens",
        "lixo_faces": 0,
        "zonas":["avental", "pele", "barba", "camisa", "gorro", "lente", "ferro", "manopla", "cristal", "bota",
                  "latao"],
        # guia, seção 4: barba enorme laranja-brasa, óculos de lentes de cristal roxo na testa, avental de couro com
        # rebites e rachaduras de brasa, camisa carvão, manoplas com lascas de cristal, cinto com tenaz e bolsa, botas
        # pesadas, pele de tom normal
        "materiais": {
            "avental": {"a": "#5E3C24", "b": "#74492C", "rug": 0.7, "rachadura": 0.9},
            "pele": {"a": "#D49A78", "b": "#E0AA88", "rug": 0.6, "fresta": 0.4},
            "barba": {"a": "#C9541F", "b": "#EE7F34", "rug": 0.75},
            "camisa": {"a": "#2B2B31", "b": "#3A3A42", "rug": 0.85},
            "gorro": {"a": "#45311F", "b": "#584029", "rug": 0.75},
            "lente": {"a": "#8B36D6", "b": "#C18AFF", "rug": 0.15, "brilho": 0.8, "fresta": 0.2},
            "ferro": {"a": "#55585F", "b": "#7A7D86", "rug": 0.4, "metal": 1.0},
            "manopla": {"a": "#6A4228", "b": "#855434", "rug": 0.7},
            "cristal": {"a": "#8B36D6", "b": "#C18AFF", "rug": 0.2, "brilho": 0.6, "fresta": 0.2},
            # calça e botas: carvão escuro, como na arte
            "bota": {"a": "#2A2624", "b": "#38322E", "rug": 0.7},
            # rebites, fivelas e aro dos óculos
            "latao": {"a": "#9A7638", "b": "#C29A4E", "rug": 0.35, "metal": 1.0},
        },
    },
    "Tanu": {
        "arquivo": os.path.join("NPC's", "Tanu.glb"),
        "altura": 4.0,
        "textura": 1024,
        "triangulos": 8000,
        "saida": "personagens",
        "lixo_faces": 0,
        # "barriga" e "barra" (as últimas) não têm faces: saem do corpo na composição, pela posição
        "zonas": ["haori", "pelo", "focinho", "mascara", "faixa", "palha", "corda", "ouro", "bolsa", "capa_livro",
                  "folhas", "barriga", "barra"],
        # guia, seção 4: chapéu de palha cônico, haori verde-lima com moedinhas, faixa escura, sandálias de palha, rabo
        # com anéis; livro-razão e bolsa de Gold (a lanterna de papel não está na malha)
        "materiais": {
            "haori": {"a": "#93C43A", "b": "#AED64F", "rug": 0.85},
            "pelo": {"a": "#6E4E33", "b": "#86613F", "rug": 0.9},
            "focinho": {"a": "#D9C3A0", "b": "#E6D3B4", "rug": 0.85},
            "mascara": {"a": "#2E211A", "b": "#3A2A20", "rug": 0.9},
            "faixa": {"a": "#2B2723", "b": "#38322C", "rug": 0.8},
            "palha": {"a": "#B8914A", "b": "#D2AE62", "rug": 0.85},
            "corda": {"a": "#CDBB8E", "b": "#DCCCA2", "rug": 0.85},
            "ouro": {"a": "#C9A040", "b": "#E6C25C", "rug": 0.3, "metal": 1.0},
            "bolsa": {"a": "#5E4029", "b": "#735036", "rug": 0.8},
            "capa_livro": {"a": "#6E3326", "b": "#843F2E", "rug": 0.6},
            "folhas": {"a": "#E3D6BA", "b": "#EEE3CB", "rug": 0.9},
            "barriga": {"a": "#D4A877", "b": "#E0B88A", "rug": 0.9},
            "barra": {"a": "#E0B240", "b": "#EDC458", "rug": 0.7},
        },
    },
    "Kokuryu": {
        "arquivo": os.path.join("Bosses", "Lindwyrm.glb"),
        # malha esticada (1 de comprimento, 1/3 de altura): 20 de altura = 60 studs de comprimento (o guia sugere
        # 120-160; o tamanho final sai no blockout da sala secreta: só muda no export, a textura não depende disso)
        "altura": 20.0,
        "textura": 1024,
        "triangulos": 10000,
        "saida": "chefoes",
        "lixo_faces": 0,
        "zonas": ["corpo", "garra", "olho", "chifre", "bigode", "musgo"],
        "esqueleto": "KokuryuEsqueleto",  # os ossos dão o eixo do corpo (espinhos = o que sai do raio)
    },
}


# ----------------------------------------------------------------- preparar a malha


def _malha_do_esqueleto(objs: list):
    arm = next(o for o in objs if o.type == "ARMATURE")
    # o importador de glTF também cria uma "Esfera icosaédrica" para desenhar os ossos: a malha certa é a filha do
    # esqueleto com grupos de vértices
    mesh = next(o for o in objs if o.type == "MESH" and o.parent == arm and len(o.vertex_groups) > 0)
    return mesh, arm


def _pedacos(bm) -> list:
    """Pedaços soltos (faces ligadas por vértice), como listas de faces."""
    bm.faces.ensure_lookup_table()
    visto: set[int] = set()
    pedacos = []
    for f in bm.faces:
        if f.index in visto:
            continue
        pilha = [f]
        visto.add(f.index)
        faces = []
        while pilha:
            g = pilha.pop()
            faces.append(g)
            for v in g.verts:
                for h in v.link_faces:
                    if h.index not in visto:
                        visto.add(h.index)
                        pilha.append(h)
        pedacos.append(faces)
    return pedacos


def preparar(chave: str):
    """Importa o personagem, põe na altura do jogo com os pés em z = 0 e o centro em x = y = 0 (escala aplicada no
    esqueleto e na malha), solda as costuras, tira os pedacinhos soltos (lixo do Tripo), reduz os triângulos se
    passar do orçamento, refaz o sombreamento e abre a UV nova. Devolve (malha, esqueleto)."""
    cfg = PERSONAGENS[chave]
    col = LB.collection("TX_" + chave)
    for o in list(col.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    antes = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(TRIPO, cfg["arquivo"]))
    novos = [o for o in bpy.data.objects if o not in antes]
    for o in novos:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        col.objects.link(o)
    mesh, arm = _malha_do_esqueleto(novos)
    for o in novos:
        if o.type == "MESH" and o is not mesh:
            o.hide_set(True)
            o.hide_render = True
    arm.name = chave + "Esqueleto"
    mesh.name = chave
    me = mesh.data

    # textura e UV do Tripo fora
    me.materials.clear()
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])

    # escala para a altura do jogo e pés em z = 0, centro em x = y = 0, aplicados (o esqueleto leva a malha junto)
    def caixa():
        bpy.context.view_layer.update()
        pts = [mesh.matrix_world @ v.co for v in me.vertices]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        return lo, hi

    def aplicar(**kw):
        bpy.ops.object.select_all(action="DESELECT")
        for o in (arm, mesh):
            o.hide_set(False)
            o.select_set(True)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.transform_apply(**kw)

    lo, hi = caixa()
    k = cfg["altura"] / (hi.z - lo.z)
    arm.scale = (arm.scale[0] * k, arm.scale[1] * k, arm.scale[2] * k)
    aplicar(location=False, rotation=True, scale=True)
    lo, hi = caixa()
    arm.location -= Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    aplicar(location=True, rotation=False, scale=False)

    # solda as costuras (o Tripo separa os vértices na costura da UV dele) e tira os pedacinhos soltos
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4 * cfg["altura"])
    lixo = []
    for faces in _pedacos(bm):
        vs = {v for f in faces for v in f.verts}
        lo = Vector((min(v.co.x for v in vs), min(v.co.y for v in vs), min(v.co.z for v in vs)))
        hi = Vector((max(v.co.x for v in vs), max(v.co.y for v in vs), max(v.co.z for v in vs)))
        if len(faces) <= cfg.get("lixo_faces", 30) and (hi - lo).length < 0.025 * cfg["altura"]:
            lixo.extend(vs)
    bmesh.ops.delete(bm, geom=list(set(lixo)), context="VERTS")
    bm.to_mesh(me)
    bm.free()

    tris = LB.triangles(mesh)
    if tris > cfg["triangulos"]:
        mod = mesh.modifiers.new("Reducao", "DECIMATE")
        mod.ratio = cfg["triangulos"] / tris * 0.99
        mesh.modifiers.move(mesh.modifiers.find(mod.name), 0)  # antes do Armature
        bpy.context.view_layer.objects.active = mesh
        bpy.ops.object.modifier_apply(modifier=mod.name)

    # sombreamento: liso nas curvas, quebra nas quinas (as normais do Tripo se perdem na solda)
    if hasattr(me, "shade_smooth"):
        me.shade_smooth()
    else:
        for p in me.polygons:
            p.use_smooth = True
    if hasattr(me, "set_sharp_from_angle"):
        me.set_sharp_from_angle(angle=math.radians(cfg.get("angulo_quina", 45)))

    # UV nova (guia: Smart UV 66°, margem 0,02)
    me.uv_layers.new(name="UVTextura")
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    # o Smart UV deixa ~60% da textura vazia: arrumar as ilhas de novo (margem de ~4 texels) quase dobra a resolução
    bpy.ops.uv.select_all(action="SELECT")
    kw = {"rotate": True, "margin": 4.0 / cfg["textura"]}
    props = bpy.ops.uv.pack_islands.get_rna_type().properties.keys()
    if "shape_method" in props:
        kw["shape_method"] = "CONCAVE"
    if "margin_method" in props:
        kw["margin_method"] = "FRACTION"
    bpy.ops.uv.pack_islands(**kw)
    bpy.ops.object.mode_set(mode="OBJECT")

    marcar_zonas(mesh, chave)
    return mesh, arm


# ----------------------------------------------------------------- zonas (uma por face)


def _zonas_fornax(mesh, cfg) -> list:
    """basalto (todo o corpo; a lava das frestas é máscara dentro dele), punho (os dois punhos: lava mais grossa entre
    os dedos) e coracao (o centro do peito, onde a composição desenha o Coração de Brasa)."""
    H = cfg["altura"]
    zonas = []
    for p in mesh.data.polygons:
        c = p.center
        if abs(c.x) > 0.27 * H and c.z < 0.42 * H:
            zonas.append(1)
        elif abs(c.x) < 0.11 * H and 0.64 * H < c.z < 0.88 * H and c.y < -0.15 * H and p.normal.y < -0.3:
            zonas.append(2)
        else:
            zonas.append(0)
    return zonas


def _zonas_unica(mesh, cfg) -> list:
    """Uma zona só (o resto sai da posição na composição)."""
    return [0] * len(mesh.data.polygons)


def _pedaco_por_face(mesh) -> tuple:
    """(pedaço de cada face, dados de cada pedaço: faces, centro e tamanho da caixa)."""
    bm = bmesh.new()
    bm.from_mesh(mesh.data)
    pedaco = [0] * len(bm.faces)
    info = []
    for i, faces in enumerate(_pedacos(bm)):
        vs = {v for f in faces for v in f.verts}
        lo = Vector((min(v.co.x for v in vs), min(v.co.y for v in vs), min(v.co.z for v in vs)))
        hi = Vector((max(v.co.x for v in vs), max(v.co.y for v in vs), max(v.co.z for v in vs)))
        for f in faces:
            pedaco[f.index] = i
        info.append({"n": len(faces), "centro": (lo + hi) / 2, "tam": hi - lo})
    bm.free()
    return pedaco, info


def _zonas_cavaleiro(mesh, cfg) -> list:
    """Pelos pedaços soltos (medidos na malha do Tripo, em alturas): espinhos e pontas da coroa = pedacinhos (prata);
    crânio = o pedaço no alto; espadas das costas = o pedaço fino em y; enfeites e fivela do cinto (Áuren); ombreiras,
    braçadeiras e pernas (armadura). O pedaço maior (tronco, braços, saia e capa) se divide por posição: peito de
    costelas na frente, capa nas costas e na saia, o resto armadura."""
    H = cfg["altura"]
    pedaco, info = _pedaco_por_face(mesh)
    maior = max(range(len(info)), key=lambda i: info[i]["n"])
    zonas = []
    for p, i in zip(mesh.data.polygons, pedaco):
        d = info[i]
        c = d["centro"] / H
        t = d["tam"] / H
        if i == maior:
            q = p.center / H
            if abs(q.x) > 0.19:
                zonas.append(0)
            elif q.y < 0.0 and 0.58 < q.z < 0.80 and abs(q.x) < 0.16:
                zonas.append(6)
            elif q.z < 0.56 or q.y > 0.02 or q.z > 0.78:
                zonas.append(2)
            else:
                zonas.append(0)
        elif d["n"] <= 40 and 0.45 < c.z < 0.56 and abs(c.x) < 0.12:
            zonas.append(4)  # tacha do cinto
        elif d["n"] <= 40:
            zonas.append(1)
        elif c.z > 0.84:
            zonas.append(3)
        elif t.y < 0.06 and t.x > 0.2:
            zonas.append(5)
        elif 0.45 < c.z < 0.56 and abs(c.x) < 0.13 and d["n"] < 200:
            zonas.append(4)
        else:
            zonas.append(0)
    return zonas


def _zonas_esqueleto(mesh, cfg) -> list:
    """Esqueleto de metal: cada osso é um pedaço solto. Crânio = o pedaço grande no alto; dentes = pedacinhos na
    altura da boca; pinos de Áuren = os pedaços redondos médios das juntas (joelhos, tornozelos); nos ossos compridos,
    as duas pontas (18% de cada lado no eixo maior) ficam de prata e o meio Gunmetal."""
    H = cfg["altura"]
    pedaco, info = _pedaco_por_face(mesh)
    zonas = []
    for p, i in zip(mesh.data.polygons, pedaco):
        d = info[i]
        c = d["centro"] / H
        t = d["tam"] / H
        maior, menor = max(t), max(min(t), 1e-6)
        if d["n"] > 250 and c.z > 0.88:
            zonas.append(2)
        elif d["n"] <= 12 and 0.83 < c.z < 0.89:
            zonas.append(4)
        elif 20 <= d["n"] <= 50 and maior < 0.07 and maior / menor < 1.8:
            zonas.append(3)
        elif maior / menor > 2.5 and maior > 0.06:
            eixo = max(range(3), key=lambda k: t[k])
            rel = (p.center[eixo] / H - c[eixo]) / (t[eixo] / 2)
            zonas.append(1 if abs(rel) > 0.64 else 0)
        else:
            zonas.append(0)
    return zonas


def _zonas_ariadne(mesh, cfg) -> list:
    """Pedaços (medidos na malha do Tripo, em alturas; -x = lado direito dela): olhos (8 faces, no alto), trança (o
    pedaço grande no alto, fora o corpo), broche de sol no ombro, anéis da trança, cinto (tiras de couro e fivelas),
    braçadeira com as voltas do fio (a do braço direito: brilha), braçadeira esquerda, bolsa, carretel (pontas de ouro,
    o fio no meio brilha), mãos, pernas (calça), botas e fivelas das botas. O pedaço maior (cabeça, vestido, mangas e
    capa) se divide por posição: rosto na frente da cabeça, cabelo no resto da cabeça, capa nas costas, vestido."""
    H = cfg["altura"]
    pedaco, info = _pedaco_por_face(mesh)
    maior = max(range(len(info)), key=lambda i: info[i]["n"])
    zonas = []
    for p, i in zip(mesh.data.polygons, pedaco):
        d = info[i]
        c = d["centro"] / H
        t = d["tam"] / H
        n = d["n"]
        q = p.center / H
        if i == maior:
            if q.z > 0.845:
                rosto = q.y < -0.035 and p.normal.y < -0.35 and q.z < 0.935 and abs(q.x) < 0.06
                zonas.append(2 if rosto else 3)
            elif q.z > 0.80 and abs(q.x) < 0.05 and q.y < -0.02:
                zonas.append(2)  # pescoço
            elif q.y > 0.03 and q.z > 0.44 and abs(q.x) < 0.17:
                zonas.append(1)  # capa nas costas
            else:
                zonas.append(0)
        elif n <= 8 and c.z > 0.87:
            zonas.append(8)
        elif n > 400 and c.z > 0.75:
            zonas.append(3)  # trança
        elif 0.73 < c.z < 0.79 and 0.03 < c.x < 0.1:
            zonas.append(5)  # broche de sol
        elif 0.62 < c.z < 0.70 and c.y < -0.08 and n < 60:
            zonas.append(5)  # anéis da trança
        elif 0.62 < c.z < 0.70 and abs(c.x) < 0.05:
            zonas.append(0)  # pano por baixo da gola
        elif n > 150 and abs(c.x) > 0.24 and c.z < 0.53:
            zonas.append(2)  # mãos (antes da bolsa e do carretel, que ficam na mesma altura)
        elif n == 287 or (0.5 < c.z < 0.62 and c.x < -0.19 and n > 200):
            zonas.append(6)  # braçadeira com as voltas do fio
        elif 0.5 < c.z < 0.62 and abs(c.x) > 0.19:
            zonas.append(4)  # braçadeira de couro
        elif 0.45 < c.z < 0.56 and c.x > 0.06 and n > 150:
            # carretel: pontas de ouro, o fio enrolado no meio brilha
            eixo = max(range(3), key=lambda k: t[k])
            rel = (q[eixo] - c[eixo]) / (t[eixo] / 2)
            zonas.append(6 if abs(rel) < 0.45 else 5)
        elif 0.45 < c.z < 0.58 and c.x < -0.06 and n > 150:
            zonas.append(4)  # bolsa
        elif 0.53 < c.z < 0.61 and abs(c.x) < 0.13:
            zonas.append(5 if n <= 30 else 4)  # fivelas e argolas / tiras do cinto
        elif n > 150 and abs(c.x) > 0.24:
            zonas.append(2)  # mãos
        elif n > 150 and 0.25 < c.z < 0.45:
            zonas.append(7)  # pernas
        elif n > 300 and c.z < 0.25:
            zonas.append(4)  # botas
        else:
            zonas.append(5)  # fivelas das botas e o resto pequeno
    return zonas


def _zonas_brokk(mesh, cfg) -> list:
    """Pedaços (em alturas): gorro no alto; óculos (as duas peças de 84 faces: lente no meio, aro de ferro em volta);
    nariz e orelhas (pele); bigode (barba); cabeça + barba trançada (o pedaço de 634 faces: o rosto é a frente acima do
    bigode, o resto é barba); peitilho do avental; braços (camisa carvão); lascas de cristal nos pulsos; manoplas;
    avental de baixo; botas; o resto pequeno (fivela, tenaz, ferramentas, rebites) de ferro, e a bolsa de couro."""
    H = cfg["altura"]
    pedaco, info = _pedaco_por_face(mesh)
    zonas = []
    for p, i in zip(mesh.data.polygons, pedaco):
        d = info[i]
        c = d["centro"] / H
        t = d["tam"] / H
        n = d["n"]
        q = p.center / H
        if c.z > 0.93 and n > 150:
            zonas.append(4)
        elif 70 <= n <= 90 and c.z > 0.9 and abs(c.x) > 0.02:
            raio = math.hypot(q.x - c.x, q.z - c.z)
            zonas.append(5 if raio < 0.3 * max(t.x, t.z) and p.normal.y < -0.3 else 10)  # lente / aro de latão
        elif c.z > 0.86 and n < 100:
            zonas.append(1)  # nariz e orelhas
        elif 0.83 < c.z < 0.87 and n > 100 and c.y < -0.05:
            zonas.append(2)  # bigode
        elif 0.70 < c.z < 0.82 and n > 500:
            rosto = q.z / 1.0 > 0.865 and q.y < -0.02
            zonas.append(1 if rosto else 2)
        elif n > 300 and 0.55 < c.z < 0.72 and abs(c.x) < 0.05:
            zonas.append(0)  # peitilho do avental
        elif n > 300 and abs(c.x) > 0.2 and c.z > 0.5:
            zonas.append(3)  # braços
        elif 40 <= n <= 60 and abs(c.x) > 0.35:
            zonas.append(8)  # lascas de cristal nos pulsos
        elif n > 300 and abs(c.x) > 0.3:
            zonas.append(7)  # manoplas
        elif n > 300 and 0.25 < c.z < 0.5:
            zonas.append(0)  # avental
        elif n > 300 and c.z < 0.25:
            zonas.append(9)
        elif 70 <= n <= 90 and c.x > 0.15:
            zonas.append(0)  # bolsa (couro)
        elif n <= 40:
            zonas.append(10)  # rebites e fivelas: latão (a arte)
        else:
            zonas.append(6)  # ferramentas (tenaz, gancho): ferro
    return zonas


def _zonas_tanu(mesh, cfg) -> list:
    """Pedaços (em alturas; +x = lado esquerdo dele, onde fica o rabo): orelhas no alto, chapéu, tiras cruzadas no
    peito (corda), patas, bolsa de Gold, livro (capa e folhas), moedinhas e enfeites da faixa, sandálias. O corpo (um
    pedaço só) se divide por altura: cabeça de pelo (focinho claro, máscara escura em volta dos olhos, como um tanuki),
    haori verde-lima, faixa escura na cintura, pernas e rabo de pelo (o rabo com anéis escuros)."""
    H = cfg["altura"]
    pedaco, info = _pedaco_por_face(mesh)
    maior = max(range(len(info)), key=lambda i: info[i]["n"])
    zonas = []
    for p, i in zip(mesh.data.polygons, pedaco):
        d = info[i]
        c = d["centro"] / H
        n = d["n"]
        q = p.center / H
        if i == maior:
            if q.z > 0.70:
                if q.y < -0.15 and abs(q.x) < 0.07 and q.z < 0.83:
                    zonas.append(2)  # focinho
                elif q.y < -0.10 and 0.79 < q.z < 0.86 and 0.025 < abs(q.x) < 0.13:
                    zonas.append(3)  # máscara dos olhos
                elif q.y < -0.08 and q.z < 0.80 and abs(q.x) < 0.16:
                    zonas.append(2)  # bochechas claras
                else:
                    zonas.append(1)
            elif q.x > 0.14 and q.y > 0.05 and q.z < 0.42:
                zonas.append(1)  # rabo (os anéis saem na composição)
            elif q.z < 0.255:
                zonas.append(1)  # pernas
            elif 0.355 < q.z < 0.405 and abs(q.x) < 0.24:
                zonas.append(4)  # faixa
            else:
                zonas.append(0)
        elif c.z > 0.93:
            zonas.append(1)  # orelhas
        elif c.z > 0.85:
            zonas.append(5)  # chapéu
        elif n == 56:
            zonas.append(6)  # tiras cruzadas
        elif n > 200 and abs(c.x) > 0.3:
            zonas.append(3)  # patas (escuras)
        elif n > 200 and c.x > 0.1:
            zonas.append(8)  # bolsa de Gold
        elif c.x < -0.15 and 0.25 < c.z < 0.4:
            zonas.append(9 if n > 100 else 10)  # livro: capa / folhas
        elif c.z < 0.06:
            zonas.append(5 if n < 112 or c.z < 0.02 else 3)  # sandálias (sola de palha, tira escura)
        elif n == 104:
            zonas.append(4)  # nó da faixa
        else:
            zonas.append(7)  # moedinhas e enfeites
    return zonas


def _zonas_kokuryu(mesh, cfg) -> list:
    """Pedaços (medidos com 1 de comprimento: a cabeça em -x): o corpo é um pedaço só; garras e patas (embaixo, perto
    do corpo); olhos (os pedacinhos de 24 faces na ponta da cabeça); chifres (perto da cabeça, no alto); bigodes (na
    ponta do focinho); tufos de musgo e samambaia ao longo do corpo e da cauda."""
    pedaco, info = _pedaco_por_face(mesh)
    maior = max(range(len(info)), key=lambda i: info[i]["n"])
    comp = max(info[maior]["tam"].x, 1e-6)
    cx0 = info[maior]["centro"].x
    alt = max(info[maior]["tam"].z, 1e-6)
    z0 = info[maior]["centro"].z - info[maior]["tam"].z / 2
    zonas = []
    for p, i in zip(mesh.data.polygons, pedaco):
        if i == maior:
            zonas.append(0)
            continue
        d = info[i]
        x = (d["centro"].x - cx0) / comp  # -0,5 = ponta da cabeça
        z = (d["centro"].z - z0) / alt * 0.333  # na escala da malha original (altura 0,333)
        n = d["n"]
        if x < -0.45 and n <= 24 and z > 0.2:
            zonas.append(2)
        elif x < -0.47:
            zonas.append(4)
        elif x < -0.38 and z > 0.2:
            zonas.append(3)
        elif z < 0.16 and n >= 24 and x < 0.1:
            zonas.append(1)
        else:
            zonas.append(5)
    return zonas


REGRAS_ZONAS = {
    "Kokuryu": _zonas_kokuryu,
    "Tanu": _zonas_tanu,
    "Brokk": _zonas_brokk,
    "Fornax": _zonas_fornax,
    "LascaViva": _zonas_unica,
    "Cavaleiro": _zonas_cavaleiro,
    "Esqueleto": _zonas_esqueleto,
    "Ariadne": _zonas_ariadne,
}


def marcar_zonas(mesh, chave: str) -> dict:
    """Guarda a zona de cada face no atributo "tx_zona" (os materiais de assar são refeitos a partir dele)."""
    cfg = PERSONAGENS[chave]
    zonas = REGRAS_ZONAS[chave](mesh, cfg)
    me = mesh.data
    attr = me.attributes.get("tx_zona") or me.attributes.new("tx_zona", "INT", "FACE")
    attr.data.foreach_set("value", zonas)
    contagem: dict = {}
    for z in zonas:
        contagem[cfg["zonas"][z]] = contagem.get(cfg["zonas"][z], 0) + 1
    return contagem


# ----------------------------------------------------------------- assar os dados (Cycles)


def _sock(node, ident: str, saida: bool = False):
    socks = node.outputs if saida else node.inputs
    for s in socks:
        if s.identifier == ident:
            return s
    raise KeyError(f"{node.bl_idname} sem o soquete {ident}: {[s.identifier for s in socks]}")


def _material_dados(nome: str, zona: int, H: float):
    """Material de assar de uma zona: cada "passe" liga um dado diferente na Emissão (ou o BSDF, no mapa normal)."""
    mat = bpy.data.materials.get(nome) or bpy.data.materials.new(nome)
    if hasattr(mat, "use_nodes") and not mat.use_nodes:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    N = nt.nodes
    L = nt.links

    def novo(tipo: str, nome_no: str):
        n = N.new(tipo)
        n.name = nome_no
        return n

    out = novo("ShaderNodeOutputMaterial", "TX_saida")
    emit = novo("ShaderNodeEmission", "TX_emissao")
    _sock(emit, "Strength").default_value = 1.0
    bsdf = novo("ShaderNodeBsdfPrincipled", "TX_bsdf")
    tc = novo("ShaderNodeTexCoord", "TX_coord")
    geo = novo("ShaderNodeNewGeometry", "TX_geo")
    img = novo("ShaderNodeTexImage", "TX_imagem")

    # coordenadas em "alturas" (o ruído fica com o mesmo tamanho relativo em qualquer personagem)
    esc = novo("ShaderNodeVectorMath", "TX_escala")
    esc.operation = "SCALE"
    L.new(_sock(tc, "Object", True), _sock(esc, "Vector"))
    _sock(esc, "Scale").default_value = 1.0 / H

    def ruido(nome_no: str, escala: float, detalhe: float):
        n = novo("ShaderNodeTexNoise", nome_no)
        L.new(_sock(esc, "Vector", True), _sock(n, "Vector"))
        _sock(n, "Scale").default_value = escala
        _sock(n, "Detail").default_value = detalhe
        _sock(n, "Roughness").default_value = 0.5
        return n

    r1 = ruido("TX_ruido1", 3.0, 2.0)  # manchas grandes (variação suave da cor)
    r2 = ruido("TX_ruido2", 9.0, 3.0)  # manchas médias

    def ao(nome_no: str, distancia: float):
        n = novo("ShaderNodeAmbientOcclusion", nome_no)
        n.only_local = True
        n.samples = 16
        _sock(n, "Distance").default_value = distancia
        return n

    ao_perto = ao("TX_ao_perto", 0.025 * H)
    ao_longe = ao("TX_ao_longe", 0.12 * H)

    bevel = novo("ShaderNodeBevel", "TX_bevel")
    bevel.samples = 8
    _sock(bevel, "Radius").default_value = 0.012 * H
    dot = novo("ShaderNodeVectorMath", "TX_dot")
    dot.operation = "DOT_PRODUCT"
    L.new(_sock(geo, "Normal", True), _sock(dot, "Vector"))
    L.new(_sock(bevel, "Normal", True), _sock(dot, "Vector_001"))
    borda = novo("ShaderNodeMath", "TX_borda")  # (1 - dot) * 12, limitado a 0..1
    borda.operation = "MULTIPLY_ADD"
    borda.use_clamp = True
    L.new(_sock(dot, "Value", True), _sock(borda, "Value"))
    _sock(borda, "Value_001").default_value = -12.0
    _sock(borda, "Value_002").default_value = 12.0

    # passes (a cor da emissão de cada um)
    zona_cor = novo("ShaderNodeCombineColor", "TX_passe_zona")
    _sock(zona_cor, "Red").default_value = zona / 255.0
    L.new(_sock(r1, "Fac", True), _sock(zona_cor, "Green"))
    L.new(_sock(r2, "Fac", True), _sock(zona_cor, "Blue"))
    luz = novo("ShaderNodeCombineColor", "TX_passe_luz")
    L.new(_sock(ao_perto, "AO", True), _sock(luz, "Red"))
    L.new(_sock(ao_longe, "AO", True), _sock(luz, "Green"))
    L.new(_sock(borda, "Value", True), _sock(luz, "Blue"))

    # mapa normal: as quinas arredondadas do Bevel
    L.new(_sock(bevel, "Normal", True), _sock(bsdf, "Normal"))

    mat["tx_passes"] = {
        "pos": ("TX_coord", "Object"),
        "nrm": ("TX_geo", "Normal"),
        "zona": ("TX_passe_zona", "Color"),
        "luz": ("TX_passe_luz", "Color"),
    }
    nt.nodes.active = img
    return mat


def _ligar(mat, passe: str, imagem) -> None:
    nt = mat.node_tree
    out = nt.nodes["TX_saida"]
    emit = nt.nodes["TX_emissao"]
    for link in list(nt.links):
        if link.to_node in (out, emit) and link.to_socket.identifier in ("Surface", "Color"):
            nt.links.remove(link)
    if passe == "normal":
        nt.links.new(_sock(nt.nodes["TX_bsdf"], "BSDF", True), _sock(out, "Surface"))
    else:
        no, saida = mat["tx_passes"][passe]
        nt.links.new(_sock(nt.nodes[no], saida, True), _sock(emit, "Color"))
        nt.links.new(_sock(emit, "Emission", True), _sock(out, "Surface"))
    img = nt.nodes["TX_imagem"]
    img.image = imagem
    nt.nodes.active = img


def _imagem(nome: str, tamanho: int, flutuante: bool):
    img = bpy.data.images.get(nome)
    if img is not None:
        bpy.data.images.remove(img)
    img = bpy.data.images.new(nome, tamanho, tamanho, alpha=False, float_buffer=flutuante)
    img.colorspace_settings.name = "Non-Color"
    return img


def _pixels(img) -> np.ndarray:
    w, h = img.size
    a = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)


def _usar_cycles(amostras: int) -> None:
    sc = bpy.context.scene
    try:
        sc.render.engine = "CYCLES"
    except TypeError as e:
        raise RuntimeError(f"sem Cycles: {e}") from e
    sc.cycles.device = "CPU"
    sc.cycles.samples = amostras
    sc.render.bake.margin = 8
    if hasattr(sc.render.bake, "margin_type"):
        sc.render.bake.margin_type = "EXTEND"


def assar_dados(mesh, chave: str, so_zonas: bool = False) -> dict:
    """Assa os dados da superfície (imagens de ponto flutuante, só na memória) e o mapa normal (PNG). Devolve os
    dados em arrays numpy (linhas de baixo para cima, como no Blender). `so_zonas`: refaz só o passe das zonas (depois
    de mudar a regra de zonas e rodar marcar_zonas; a malha e a UV são as mesmas) e devolve dados_da_memoria."""
    cfg = PERSONAGENS[chave]
    H = cfg["altura"]
    tam = cfg["textura"]
    me = mesh.data
    me.uv_layers.active = me.uv_layers["UVTextura"]
    me.materials.clear()
    for i, nome in enumerate(cfg["zonas"]):
        me.materials.append(_material_dados(f"TX_{chave}_{nome}", i, H))
    zonas = np.zeros(len(me.polygons), dtype=np.int32)
    me.attributes["tx_zona"].data.foreach_get("value", zonas)
    me.polygons.foreach_set("material_index", zonas)
    me.update()

    bpy.ops.object.select_all(action="DESELECT")
    mesh.hide_set(False)
    mesh.hide_render = False
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh

    dados = {}
    # 1 amostra nos dados sem ruído (posição, normal, zona: sem misturar zonas vizinhas na borda das faces)
    passes = (("zona", 1),) if so_zonas else (("pos", 1), ("nrm", 1), ("zona", 1), ("luz", 32))
    for passe, amostras in passes:
        img = _imagem(f"TX_{chave}_dado_{passe}", tam, True)
        for slot in mesh.material_slots:
            _ligar(slot.material, passe, img)
        _usar_cycles(amostras)
        bpy.ops.object.bake(type="EMIT")
        dados[passe] = _pixels(img)[..., :3].copy()
    if so_zonas:
        return dados_da_memoria(chave)

    img = _imagem(f"TX_{chave}_normal", tam, False)
    for slot in mesh.material_slots:
        _ligar(slot.material, "normal", img)
    _usar_cycles(16)
    bpy.ops.object.bake(
        type="NORMAL", normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z"
    )
    pasta = os.path.join(MODELOS, cfg["saida"])
    os.makedirs(pasta, exist_ok=True)
    img.filepath_raw = os.path.join(pasta, f"{chave}_normal.png")
    img.file_format = "PNG"
    img.save()

    # texels fora das ilhas (e da margem): posição e normal zeradas
    dados["cobertura"] = np.linalg.norm(dados["nrm"], axis=-1) > 0.5
    return dados


def dados_da_memoria(chave: str) -> dict:
    """Os dados assados que ainda estão no Blender (imagens TX_<chave>_dado_*): para recompor sem assar de novo
    (mesma malha e mesma UV, então só os PNGs de cor, rugosidade, metal e emissão mudam no Roblox)."""
    dados = {}
    for passe in ("pos", "nrm", "zona", "luz"):
        img = bpy.data.images.get(f"TX_{chave}_dado_{passe}")
        if img is None:
            raise RuntimeError(f"sem TX_{chave}_dado_{passe}: rode preparar + assar_dados")
        dados[passe] = _pixels(img)[..., :3].copy()
    dados["cobertura"] = np.linalg.norm(dados["nrm"], axis=-1) > 0.5
    return dados


# ----------------------------------------------------------------- compor os mapas (numpy)


def _compor_fornax(d: dict, cfg) -> dict:
    H = cfg["altura"]
    zona = np.rint(d["zona"][..., 0] * 255).astype(np.int32)
    r1, r2 = d["zona"][..., 1], d["zona"][..., 2]
    ao_perto, ao_longe, borda = d["luz"][..., 0], d["luz"][..., 1], d["luz"][..., 2]
    pos = d["pos"]

    # basalto: entre o Void Black e o Dark Stone, em manchas grandes, um toque de roxo escuro e bordas gastas mais
    # claras. Medido no Studio: com os valores do guia (#160D20 -> #40364A) o corpo virava uma mancha preta na luz do
    # lobby (só as rachaduras apareciam); um degrau acima, as placas e as quinas se leem
    base = misturar(cor("#2B2236"), cor("#4E4460"), suave(0.35, 0.68, r1))
    base = misturar(base, cor("#3D1A5C"), 0.30 * suave(0.55, 0.75, r2))
    quina = borda * suave(0.80, 0.97, ao_perto)  # só quina para FORA (dobra para dentro tem AO baixo)
    base = misturar(base, cor("#8A7E9C"), 0.75 * quina)
    base = base * (0.70 + 0.30 * ao_longe)[..., None]  # AO leve
    rug = 0.9 + 0.04 * (r2 - 0.5) - 0.12 * quina
    emis = np.zeros_like(rug)

    # lava nas frestas: onde o AO perto é baixo (entre os blocos, nas rachaduras, entre os dedos). Mais grossa e mais
    # quente nas juntas (AO longe baixo: entre peças grandes) e nos punhos; nas rachaduras das placas, trechos quentes
    # e trechos frios (Magma Deep, quase sem brilho), para não virar um desenho de circuito
    fundo = 1.0 - ao_perto
    junta = suave(0.62, 0.30, ao_longe)
    limiar = np.where(zona == 1, 0.18, 0.26) - 0.08 * junta
    lava = suave(0.0, 1.0, (fundo - limiar) / 0.30)
    quente = np.clip(suave(0.30, 0.72, 0.6 * r1 + 0.4 * r2) + junta + (zona == 1) * 0.5, 0.0, 1.0)
    calor = lava * (0.25 + 0.75 * quente)  # 0 = rocha, 1 = lava no núcleo
    # com o Bloom, o Brasa (#FFA040) estoura em amarelo: ele fica só no miolo mais quente, e pela metade
    cor_lava = misturar(cor("magma_deep"), cor("lava"), suave(0.10, 0.50, calor))
    cor_lava = misturar(cor_lava, cor("brasa"), 0.5 * suave(0.80, 1.0, calor))
    base = misturar(base, cor_lava, suave(0.0, 0.30, lava))
    rug = rug * (1 - lava) + 0.6 * lava
    emis = np.maximum(emis, suave(0.12, 1.0, calor))

    # Coração de Brasa (centro do peito): cristal roxo em losango, facetado em 4 tons (como os cristais do lobby),
    # com um anel de lava em volta
    peito = zona == 2
    cx, cz = 0.0, 0.775 * H
    ux = (pos[..., 0] - cx) / (0.055 * H)
    uz = (pos[..., 2] - cz) / (0.095 * H)
    losango = np.abs(ux) + np.abs(uz)
    cristal = peito & (losango < 1.0)
    anel = peito & (losango >= 1.0) & (losango < 1.45)
    # faces do cristal: a luz "vem" de cima e da esquerda (só para separar os tons; não é sombra pintada)
    tom = np.where(uz > 0, np.where(ux < 0, 0, 1), np.where(ux < 0, 2, 3))
    tons = np.stack([cor("energy_purple"), cor("#A65BE8"), cor("arcane_violet"), cor("#5E1E96")])
    cor_cristal = tons[np.clip(tom, 0, 3)]
    cor_cristal = misturar(cor_cristal, cor("crystal"), 0.35 * suave(0.35, 0.0, losango))  # miolo mais claro
    base = np.where(cristal[..., None], cor_cristal, base)
    rug = np.where(cristal, 0.2, rug)
    emis = np.where(cristal, np.where(tom < 2, 0.9, 0.6), emis)
    t_anel = np.clip(1.0 - np.abs(losango - 1.15) / 0.30, 0, 1)
    cor_anel = misturar(cor("lava"), cor("brasa"), t_anel)
    base = np.where(anel[..., None], misturar(base, cor_anel, suave(0.0, 0.5, t_anel)), base)
    rug = np.where(anel, 0.6, rug)
    emis = np.where(anel, np.maximum(emis, suave(0.0, 0.9, t_anel)), emis)

    return {"cor": base, "rugosidade": rug, "metal": np.zeros_like(rug), "emissao": emis}


def _basalto(d: dict):
    """Casca de basalto do Fornax e das Crias do Poço (mesmos valores do piloto aprovado)."""
    r1, r2 = d["zona"][..., 1], d["zona"][..., 2]
    ao_perto, ao_longe, borda = d["luz"][..., 0], d["luz"][..., 1], d["luz"][..., 2]
    base = misturar(cor("#2B2236"), cor("#4E4460"), suave(0.35, 0.68, r1))
    base = misturar(base, cor("#3D1A5C"), 0.30 * suave(0.55, 0.75, r2))
    quina = borda * suave(0.80, 0.97, ao_perto)
    base = misturar(base, cor("#8A7E9C"), 0.75 * quina)
    base = base * (0.70 + 0.30 * ao_longe)[..., None]
    rug = 0.9 + 0.04 * (r2 - 0.5) - 0.12 * quina
    return base, rug, quina


def _cor_lava(calor):
    c = misturar(cor("magma_deep"), cor("lava"), suave(0.10, 0.50, calor))
    return misturar(c, cor("brasa"), 0.5 * suave(0.80, 1.0, calor))


def _compor_lasca(d: dict, cfg) -> dict:
    """Lasca-Viva: casca de basalto com lava nas rachaduras; a boca (a cavidade da frente) acesa por dentro, o mais
    forte do corpo; dentes mais claros; pés e chifrinho sem lava. O jogo aumenta o EmissiveStrength no aviso da
    Cabeçada (a frente e a boca acendem)."""
    H = cfg["altura"]
    cz, raio = cfg["esfera"]
    pos = d["pos"]
    r1, r2 = d["zona"][..., 1], d["zona"][..., 2]
    ao_perto, ao_longe, borda = d["luz"][..., 0], d["luz"][..., 1], d["luz"][..., 2]
    rel = (pos - np.array([0.0, 0.0, cz * H], dtype=np.float32)) / (raio * H)
    r = np.linalg.norm(rel, axis=-1)
    frente = suave(0.05, -0.25, rel[..., 1])  # -y = frente
    pe = suave(0.26, 0.20, pos[..., 2] / H) * suave(0.92, 1.0, r)  # pernas e pés, fora da esfera
    chifre = suave(1.02, 1.10, r) * suave(0.80, 0.86, pos[..., 2] / H)

    base, rug, quina = _basalto(d)
    emis = np.zeros_like(rug)

    # rachaduras da casca (como no Fornax), sem lava nos pés e no chifre
    fundo = 1.0 - ao_perto
    # (as rachaduras da Lasca são mais rasas que as do Fornax: limiar menor)
    lava = suave(0.0, 1.0, (fundo - 0.18) / 0.28) * (1 - pe) * (1 - chifre)
    quente = np.clip(suave(0.30, 0.72, 0.6 * r1 + 0.4 * r2), 0.0, 1.0)
    calor = lava * (0.25 + 0.75 * quente)
    base = misturar(base, _cor_lava(calor), suave(0.0, 0.30, lava))
    rug = rug * (1 - lava) + 0.6 * lava
    emis = np.maximum(emis, suave(0.12, 1.0, calor))

    # boca: dentro da esfera, na frente, com a superfície virada para DENTRO (a casca vira para fora). Os dentes são
    # as pontas em zigue-zague perto da borda (quina forte); o resto da cavidade é brasa acesa
    radial = rel / np.maximum(r, 1e-4)[..., None]
    para_fora = np.sum(d["nrm"] * radial, axis=-1)
    # (o fundo da cavidade fica a r < 0,9 e a normal dele aponta para a frente, como a casca: ali vale só o r)
    borda_boca = frente * suave(0.995, 0.97, r) * suave(0.55, 0.15, para_fora)
    fundo_boca = frente * suave(0.93, 0.88, r)
    boca = np.maximum(borda_boca, fundo_boca)
    # dentes: a faixa da borda da boca (r 0,85-0,95, medido: a cavidade vai até r 0,5), nas partes expostas (AO perto
    # alto); entre eles e no fundo, a brasa. (A máscara de quina quase não acende nesta malha lisa: não serve aqui.)
    dente = boca * suave(0.82, 0.88, r) * suave(0.86, 0.96, ao_perto)
    miolo = np.clip(boca - dente, 0.0, 1.0)
    cor_dente = misturar(cor("#9A8FA8"), cor("#C9BFD3"), 0.6 * quina + 0.3 * r2)
    base = misturar(base, cor_dente, dente)
    rug = rug * (1 - dente) + 0.7 * dente
    emis = emis * (1 - dente)
    # quanto mais fundo (AO longe baixo, r pequeno), mais quente; perto da borda, Magma Deep quase apagado
    fundura = np.clip(suave(0.92, 0.60, r) + 0.3 * suave(0.85, 0.6, ao_longe), 0.0, 1.0)
    calor_boca = 0.15 + 0.85 * fundura
    base = misturar(base, _cor_lava(calor_boca), miolo)
    rug = rug * (1 - miolo) + 0.6 * miolo
    emis = np.maximum(emis, miolo * suave(0.10, 0.9, calor_boca))

    return {"cor": base, "rugosidade": rug, "metal": np.zeros_like(rug), "emissao": emis}


def _compor_cavaleiro(d: dict, cfg) -> dict:
    """Cavaleiro (chefão da Torre 2; guia, seção 7): armadura Gunmetal quase preta com bordas gastas e pátina verde
    nas frestas; espinhos e coroa em prata; capa roxo-escura rasgada (mais escura na barra); crânio de metal com as
    órbitas pretas e os olhos roxos; peitoral de costelas em prata com roxo fraco nas frestas; espadas de prata com o
    roxo do cristal nos sulcos; fivelas de Áuren envelhecido."""
    zona = np.rint(d["zona"][..., 0] * 255).astype(np.int32)
    r1, r2 = d["zona"][..., 1], d["zona"][..., 2]
    ao_perto, ao_longe, borda = d["luz"][..., 0], d["luz"][..., 1], d["luz"][..., 2]
    pos = d["pos"]
    H = cfg["altura"]
    fresta = suave(0.85, 0.45, ao_perto)  # 1 = fundo da fresta
    exposto = suave(0.88, 0.99, ao_perto)
    quina = np.clip(borda * 4.0, 0, 1) * exposto

    def z(i):
        return (zona == i)[..., None]

    # armadura
    arm = misturar(cor("gunmetal"), cor("#343845"), suave(0.3, 0.7, r1))
    arm = misturar(arm, cor("#6E7180"), 0.6 * quina)
    patina = misturar(cor("moss_deep"), cor("#4F7A55"), r2)
    arm = misturar(arm, patina, 0.85 * fresta * suave(0.35, 0.6, r1 * 0.5 + r2 * 0.5 + 0.2))
    arm_rug = 0.45 - 0.12 * quina + 0.25 * fresta
    arm_met = 1.0 - 0.7 * fresta
    # prata
    prata = misturar(cor("silver"), cor("#C4C4CE"), 0.5 * quina)
    prata = misturar(prata, cor("#5A5C66"), 0.6 * fresta)
    # capa: roxo-escuro, a barra rasgada mais escura (perto do chão)
    altura_rel = pos[..., 2] / H
    capa = misturar(cor("dark_purple"), cor("#4A1C6A"), suave(0.3, 0.7, r1))
    capa = misturar(capa, cor("void_black"), 0.55 * suave(0.48, 0.36, altura_rel))
    capa = capa * (0.75 + 0.25 * ao_longe)[..., None]
    # crânio: metal mais claro, órbitas e frestas pretas; os olhos (fundo das órbitas, na frente) roxos
    cranio = misturar(cor("#7D7F8A"), cor("#9A9CA6"), 0.5 * quina + 0.3 * r2)
    cranio = misturar(cranio, cor("void_black"), fresta)
    olho = (zona == 3) * suave(0.70, 0.35, ao_perto) * suave(0.0, -0.05, pos[..., 1] / H)
    # Áuren
    auren = misturar(cor("auren"), cor("#B09A64"), 0.5 * quina)
    auren = misturar(auren, cor("#3A3220"), 0.7 * fresta)
    # peito de costelas: costelas em prata gasta, frestas roxo fraco
    peito = misturar(cor("#8E909B"), cor("#B4B5BF"), 0.5 * quina)
    roxo = misturar(cor("arcane_violet"), cor("energy_purple"), 0.5)
    peito = misturar(peito, roxo, fresta)
    # espada: lâmina de prata, cristal roxo nos sulcos
    espada = misturar(prata, roxo, fresta)

    base = np.where(z(0), arm, 0)
    base = np.where(z(1), prata, base)
    base = np.where(z(2), capa, base)
    base = np.where(z(3), cranio, base)
    base = np.where(z(4), auren, base)
    base = np.where(z(5), espada, base)
    base = np.where(z(6), peito, base)
    base = misturar(base, roxo, olho)
    base = base * (0.80 + 0.20 * ao_longe)[..., None]  # AO leve

    rug = np.select(
        [zona == 0, zona == 1, zona == 2, zona == 3, zona == 4, zona == 5, zona == 6],
        [arm_rug, 0.30 + 0.2 * fresta, 0.85 + 0.0 * r1, 0.40 + 0.3 * fresta, 0.45 + 0.2 * fresta, 0.3 + 0.0 * r1,
         0.35 + 0.0 * r1],
        0.5,
    )
    met = np.select(
        [zona == 0, zona == 1, zona == 2, zona == 3, zona == 4, zona == 5, zona == 6],
        [arm_met, 1.0 - 0.5 * fresta, 0.0 * r1, 1.0 - fresta, 1.0 - 0.5 * fresta, 1.0 - fresta, 1.0 - fresta],
        0.0,
    )
    emis = np.zeros_like(rug)
    emis = np.maximum(emis, olho)
    emis = np.where(zona == 6, 0.35 * fresta, emis)  # fresta das costelas: roxo fraco
    emis = np.where(zona == 5, 0.8 * fresta, emis)  # veia de cristal da espada
    return {"cor": base, "rugosidade": rug, "metal": met, "emissao": emis}


def _compor_esqueleto(d: dict, cfg) -> dict:
    """Esqueleto de metal (mob da Torre 2; guia, seção 7): ossos Gunmetal com as pontas de prata gasta, pátina verde
    nas frestas, pinos de Áuren nas juntas, crânio com as órbitas pretas e os olhos roxos (apagam na morte: o jogo zera
    o EmissiveStrength)."""
    zona = np.rint(d["zona"][..., 0] * 255).astype(np.int32)
    r1, r2 = d["zona"][..., 1], d["zona"][..., 2]
    ao_perto, ao_longe, borda = d["luz"][..., 0], d["luz"][..., 1], d["luz"][..., 2]
    pos = d["pos"]
    H = cfg["altura"]
    fresta = suave(0.85, 0.45, ao_perto)
    quina = np.clip(borda * 4.0, 0, 1) * suave(0.88, 0.99, ao_perto)
    patina = misturar(cor("moss_deep"), cor("#4F7A55"), r2)
    roxo = misturar(cor("arcane_violet"), cor("energy_purple"), 0.6)

    osso = misturar(cor("gunmetal"), cor("#363A47"), suave(0.3, 0.7, r1))
    osso = misturar(osso, cor("#7C7F8C"), 0.6 * quina)
    ponta = misturar(cor("#8D8F9A"), cor("silver"), 0.5 + 0.5 * quina)
    cranio = misturar(cor("#2E313C"), cor("#4A4E5C"), suave(0.3, 0.7, r1))
    cranio = misturar(cranio, cor("silver"), 0.5 * quina)
    auren = misturar(cor("auren"), cor("#B09A64"), 0.5 * quina)
    dente = misturar(cor("#9A9CA6"), cor("#C4C4CE"), r2)

    base = np.select(
        [(zona == k)[..., None] for k in range(5)], [osso, ponta, cranio, auren, dente], osso
    )
    base = misturar(base, patina, 0.8 * fresta * suave(0.3, 0.6, 0.5 * (r1 + r2) + 0.15))
    # olhos: fundo das órbitas, na frente do crânio
    olho = (zona == 2) * suave(0.62, 0.30, ao_perto) * suave(0.0, -0.04, pos[..., 1] / H)
    base = misturar(base, cor("void_black"), (zona == 2) * fresta * (1 - olho))
    base = misturar(base, roxo, olho)
    base = base * (0.80 + 0.20 * ao_longe)[..., None]

    rug = np.select([zona == 1, zona == 3, zona == 4], [0.30, 0.45, 0.35], 0.45) + 0.25 * fresta
    met = np.where(zona == 4, 0.8, 1.0) - 0.7 * fresta
    emis = olho.astype(np.float32)
    return {"cor": base, "rugosidade": rug, "metal": np.clip(met, 0, 1), "emissao": emis}


def _compor_npc(d: dict, cfg) -> dict:
    """NPCs: uma tabela de materiais por zona (cfg["materiais"]: cor A, cor B, rugosidade, metal, brilho), com
    variação suave entre A e B, quinas gastas um pouco mais claras, AO leve e, nos tecidos, a barra mais escura."""
    zona = np.rint(d["zona"][..., 0] * 255).astype(np.int32)
    r1, r2 = d["zona"][..., 1], d["zona"][..., 2]
    ao_perto, ao_longe, borda = d["luz"][..., 0], d["luz"][..., 1], d["luz"][..., 2]
    quina = np.clip(borda * 4.0, 0, 1) * suave(0.88, 0.99, ao_perto)
    fresta = suave(0.85, 0.45, ao_perto)
    base = np.zeros(zona.shape + (3,), dtype=np.float32)
    rug = np.full(zona.shape, 0.8, dtype=np.float32)
    met = np.zeros(zona.shape, dtype=np.float32)
    emis = np.zeros(zona.shape, dtype=np.float32)
    for k, nome in enumerate(cfg["zonas"]):
        m = cfg["materiais"][nome]
        sel = zona == k
        c = misturar(cor(m["a"]), cor(m["b"]), suave(0.3, 0.7, 0.7 * r1 + 0.3 * r2))
        c = misturar(c, c * 1.35 + 0.02, 0.5 * quina)  # quina gasta, mais clara
        c = misturar(c, c * 0.45, 0.6 * fresta * m.get("fresta", 1.0))  # sujeira nas frestas
        base = np.where(sel[..., None], c, base)
        rug = np.where(sel, m["rug"] + 0.1 * fresta - 0.08 * quina * m.get("metal", 0), rug)
        met = np.where(sel, m.get("metal", 0.0) * (1 - 0.6 * fresta), met)
        if m.get("brilho"):
            emis = np.where(sel, m["brilho"] * (1 - 0.5 * fresta), emis)
        if m.get("rachadura"):
            # rachaduras de brasa finas: as curvas de nível de um ruído (linhas sinuosas), só em parte do pano
            linha = suave(0.022, 0.004, np.abs(r2 - 0.5)) * suave(0.42, 0.58, r1) * sel
            base = misturar(base, _cor_lava(0.7 + 0.3 * linha), linha)
            emis = np.maximum(emis, linha * m["rachadura"])
    base = base * (0.78 + 0.22 * ao_longe)[..., None]  # AO leve
    return {"cor": base, "rugosidade": np.clip(rug, 0, 1), "metal": np.clip(met, 0, 1), "emissao": emis}


# ----------------------------------------------------------------- traços do rosto (pintados pela posição)
# Coordenadas em alturas (pos / H), x = lado (-x = direita do personagem), z = altura, frente em -y. As máscaras saem
# com borda suave de ~1 texel (a ~1700 texels por altura, um olho de 0,018 tem ~30 texels de largura).


def _pintar(base, cor_lin, mascara):
    return misturar(base, cor_lin, np.clip(mascara, 0, 1))


def _olho(x, z, cx: float, cz: float, rx: float, rz: float) -> dict:
    """Máscaras de um olho estilizado (íris grande, pupila, brilho em cima, do lado esquerdo de quem olha)."""
    u = (x - cx) / rx
    v = (z - cz) / rz
    e = np.sqrt(u * u + v * v)
    return {
        "e": e,
        "pupila": suave(0.46, 0.38, e),
        "aro": suave(0.80, 0.92, e),
        "brilho": suave(0.26, 0.18, np.sqrt((u + 0.32) ** 2 + (v - 0.36) ** 2))
        + 0.7 * suave(0.12, 0.07, np.sqrt((u - 0.30) ** 2 + (v + 0.34) ** 2)),
        "baixo": suave(0.0, -0.9, v),  # parte de baixo da íris, mais clara
    }


def _pintar_olho(base, rug, sel, x, z, cx, cz, rx, rz, iris_escura, iris_clara):
    o = _olho(x, z, cx, cz, rx, rz)
    m = sel.astype(np.float32)
    c = misturar(cor(iris_escura), cor(iris_clara), 0.85 * o["baixo"])
    c = misturar(c, cor("#140C08"), 0.8 * o["aro"])
    c = misturar(c, cor("#0D0806"), o["pupila"])
    c = misturar(c, cor("#FFFFFF"), np.clip(o["brilho"], 0, 1))
    base = np.where(sel[..., None], c, base)
    rug = np.where(sel, 0.12, rug)
    return base, rug, m


def _sobrancelha(x, z, s: int, bx: float, bz: float, largura: float, arco: float, inclina: float, grossura: float):
    """Arco de sobrancelha do lado s (-1 = direita do personagem): mais grossa por dentro, fina na ponta de fora."""
    u = (x - s * bx) / largura
    fora = np.clip(u * s, 0, 1)
    zc = bz + arco * (1 - u * u) - inclina * u * s
    g = grossura * (1.0 - 0.55 * fora)
    return suave(1.0, 0.85, np.abs(u)) * suave(1.0, 0.6, np.abs(z - zc) / np.maximum(g, 1e-6))


def _boca(x, z, mz: float, largura: float, sorriso: float, cima: float, baixo: float, linha: float) -> tuple:
    """(lábios, linha entre os lábios): lábio de cima fino, de baixo mais cheio; sorriso > 0 sobe as pontas."""
    u = x / largura
    dentro = suave(1.0, 0.8, np.abs(u))
    k = np.clip(1 - u * u, 0, 1)
    zl = mz + sorriso * u * u
    lab = ((z > zl) & (z < zl + cima * k**0.8)) | ((z <= zl) & (z > zl - baixo * k**0.7))
    labios = lab.astype(np.float32) * dentro
    risco = suave(1.0, 0.4, np.abs(z - zl) / linha) * suave(1.05, 0.85, np.abs(u))
    return labios, risco


def _compor_ariadne(d: dict, cfg) -> dict:
    """Ariadne (arte do designer, lobby1-claude-code/Tripo/NPC's/Ariadne.png): a tabela dos NPCs + o rosto (íris
    castanhas com brilho, branco dos olhos, cílios, sobrancelhas grossas, boca rosada, bochechas), a linha do cabelo
    lisa (dividida no meio; antes saía em dente de serra pelas faces), as mechas ao lado do rosto, a barra dourada
    da túnica e do painel da frente e o fio dourado brilhando em X em volta da braçadeira direita."""
    H = cfg["altura"]
    pos = d["pos"] / H
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    nrm = d["nrm"]
    zona = np.rint(d["zona"][..., 0] * 255).astype(np.int32)
    nova = zona.copy()

    # cabeça: pele ou cabelo por texel (rosto na frente, abaixo de uma linha do cabelo em arco)
    cabeca = np.isin(zona, [2, 3]) & (z > 0.845) & (np.abs(x) < 0.085) & (y < 0.02)
    # linha do cabelo: arco que desce nas têmporas, com a risca no meio subindo um pouco
    ax = np.abs(x)
    linha_cabelo = 0.927 - 3.0 * x * x - 0.014 * suave(0.03, 0.056, ax) + 0.004 * suave(0.010, 0.0, ax)
    rosto = cabeca & (y < -0.03) & (nrm[..., 1] < -0.05) & (ax < 0.064)
    # quanto é pele (0..1): borda suave na linha do cabelo e dos lados (a testa tem poucos texels: borda seca = degraus)
    t_pele = suave(0.0025, -0.0025, z - linha_cabelo) * suave(0.0605, 0.0545, ax) * rosto
    nova[cabeca] = 3
    # o pano que cruza o peito (do ombro direito dela até o broche de sol) é a capa mostarda, não a túnica: a borda de
    # baixo dele sobe na diagonal (medida pela sombra embaixo da dobra)
    borda_capa = 0.685 + 0.65 * x
    drapeado = (zona == 0) & (z < 0.80) & (x < 0.085) & (y < 0.06) & ((z > borda_capa) | ((x < -0.085) & (z > 0.70)))
    nova[drapeado] = 1
    # cinto: a faixa em relevo da cintura (z 0,575 a 0,603) faz parte do vestido na malha; na arte é couro
    nova[(zona == 0) & (z > 0.575) & (z < 0.603) & (np.abs(x) < 0.2)] = 4
    # mechas soltas ao lado do rosto (desciam abaixo da cabeça e ficavam com a cor do vestido)
    mecha = (zona == 0) & (z > 0.815) & (np.abs(x) > 0.045) & (np.abs(x) < 0.095) & (y < 0.03)
    nova[mecha] = 3

    def compor_com(zonas_txl):
        dd = dict(d)
        dd["zona"] = d["zona"].copy()
        dd["zona"][..., 0] = zonas_txl / 255.0
        return _compor_npc(dd, cfg)

    mapas = compor_com(nova)
    nova_pele = nova.copy()
    nova_pele[rosto] = 2
    so_pele = compor_com(nova_pele)
    for k in mapas:
        tt = t_pele[..., None] if mapas[k].ndim == 3 else t_pele
        mapas[k] = mapas[k] * (1 - tt) + so_pele[k] * tt
    nova[t_pele > 0.5] = 2
    base, rug, emis = mapas["cor"], mapas["rugosidade"], mapas["emissao"]

    # rosto
    # pele da frente: a da cabeça (borda suave) e, abaixo dela, o queixo e a boca (zona pele das faces)
    f = np.where(z > 0.845, t_pele, (zona == 2).astype(np.float32)) * (y < -0.045)
    olhos = zona == 8
    for s in (-1, 1):
        cx, cz = s * 0.032, 0.889
        # branco do olho (amêndoa) e cílios em cima
        u = (x - cx) / 0.0175
        v = (z - cz) / 0.0085
        amendoa = suave(1.0, 0.8, u * u + v * v) * f
        base = _pintar(base, cor("#F4ECE4"), amendoa)
        cu = (x - cx) / 0.0195
        cv = (z - cz - 0.0012) / 0.0108
        cilio = suave(1.0, 0.85, cu * cu + cv * cv) * (1 - amendoa / np.maximum(f, 1e-6)) * suave(0.0, 0.35, cv) * f
        cilio = np.maximum(cilio, suave(1.0, 0.85, cu * cu + cv * cv) * suave(0.55, 0.85, cv) * f)
        base = _pintar(base, cor("#24150D"), cilio)
        lado = olhos & ((x - cx) * s > -0.016)
        base, rug, _ = _pintar_olho(base, rug, lado, x, z, cx, cz, 0.0095, 0.0108, "#4A2A16", "#9A6234")
        sob = _sobrancelha(x, z, s, 0.033, 0.9075, 0.023, 0.0035, 0.0018, 0.0042) * f
        base = _pintar(base, cor("#2E1C11"), sob)
    labios, risco = _boca(x, z, 0.8355, 0.0150, 0.0006, 0.0034, 0.0052, 0.0010)
    base = _pintar(base, cor("#B86E60"), 0.9 * labios * f)
    base = _pintar(base, cor("#5E2A22"), 0.9 * risco * f)
    for s in (-1, 1):  # bochechas rosadas
        bo = suave(1.0, 0.0, ((x - s * 0.040) / 0.017) ** 2 + ((z - 0.852) / 0.011) ** 2)
        base = _pintar(base, cor("#E59A86"), 0.35 * bo * f)

    # túnica: barra dourada embaixo e o painel da frente (mais dourado, com borda)
    vestido = nova == 0
    if vestido.any():
        zs = z[vestido & d["cobertura"]]
        z_barra = np.percentile(zs, 0.5) if zs.size else 0.0
        barra = vestido & (z > z_barra + 0.010) & (z < z_barra + 0.024)
        painel = vestido & (y < -0.02) & (np.abs(x - 0.005) < 0.062) & (z < 0.55)
        borda_painel = painel & (np.abs(x - 0.005) > 0.050)
        base = np.where(painel[..., None], misturar(base, cor("#D9BF84"), 0.45), base)
        base = np.where((barra | borda_painel)[..., None], misturar(base, cor("#C9A04A"), 0.85), base)

    # braçadeira direita: couro, com o fio dourado em duas hélices (X) brilhando
    braca = (zona == 6) & (x < -0.15)
    if braca.any():
        idx = braca & d["cobertura"]
        pts = pos[idx]
        c0 = pts.mean(axis=0)
        _, _, vt = np.linalg.svd(pts - c0, full_matrices=False)
        eixo = vt[0]
        p = pos - c0
        s_ax = p @ eixo
        radial = p - s_ax[..., None] * eixo
        ref1 = np.cross(eixo, [0.0, 0.0, 1.0])
        ref1 /= np.linalg.norm(ref1)
        ref2 = np.cross(eixo, ref1)
        ang = np.arctan2(radial @ ref2, radial @ ref1) / (2 * math.pi)
        passo = 0.045
        fio = np.zeros_like(x)
        for sinal in (1, -1):
            fase = (s_ax / passo + sinal * ang) % 1.0
            fio = np.maximum(fio, suave(0.10, 0.04, np.minimum(fase, 1 - fase)))
        fio = fio * braca
        couro = misturar(cor("#5E3E26"), cor("#74503A"), suave(0.3, 0.7, d["zona"][..., 1]))
        base = np.where(braca[..., None], couro, base)
        emis = np.where(braca, 0.0, emis)
        base = _pintar(base, cor("#FFD36A"), fio)
        emis = np.maximum(emis, 0.95 * fio)
        rug = np.where(braca, 0.65 - 0.3 * fio, rug)
        mapas["metal"] = np.where(braca, 0.5 * fio, mapas["metal"])
    mapas.update({"cor": base, "rugosidade": rug, "emissao": emis})
    return mapas


def _compor_brokk(d: dict, cfg) -> dict:
    """Brokk (arte do designer, NPC's/Brokk.png): a tabela dos NPCs + o braço em três partes (manga curta carvão,
    braço de pele e o punho grande da manopla em couro, onde fica o cristal), os dedos de fora da luva, rebites, fivela
    e aro dos óculos de latão (as ferramentas continuam de ferro), os olhos atrás das lentes roxas (os óculos da malha
    ficam sobre os olhos, não na testa) e os prendedores de latão com contas de brasa na ponta das tranças da barba."""
    H = cfg["altura"]
    pos = d["pos"] / H
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    zona = np.rint(d["zona"][..., 0] * 255).astype(np.int32)
    nomes = cfg["zonas"]
    nova = zona.copy()
    braco = zona == nomes.index("camisa")
    nova[braco & (z < 0.685)] = nomes.index("pele")
    nova[braco & (z < 0.592)] = nomes.index("manopla")
    mao = zona == nomes.index("manopla")
    nova[mao & (z < 0.345)] = nomes.index("pele")  # dedos (luva sem dedos)
    dd = dict(d)
    dd["zona"] = d["zona"].copy()
    dd["zona"][..., 0] = nova / 255.0
    mapas = _compor_npc(dd, cfg)
    base, rug, met, emis = mapas["cor"], mapas["rugosidade"], mapas["metal"], mapas["emissao"]

    # olhos atrás das lentes: branco, íris castanha, brilho; a lente continua roxa em volta (e brilhando menos no olho)
    lente = zona == nomes.index("lente")
    for s in (-1, 1):
        cx, cz = s * 0.041, 0.921
        u = (x - cx) / 0.0165
        v = (z - cz) / 0.0105
        branco = suave(1.0, 0.8, u * u + v * v) * lente
        base = _pintar(base, cor("#EDE2D6"), branco)
        o = _olho(x, z, cx, cz, 0.0085, 0.0095)
        iris = suave(1.0, 0.88, o["e"]) * lente
        c = misturar(cor("#3E2514"), cor("#7A4A26"), 0.8 * o["baixo"])
        c = misturar(c, cor("#0D0806"), o["pupila"])
        c = misturar(c, cor("#FFFFFF"), np.clip(o["brilho"], 0, 1))
        base = _pintar(base, c, iris)
        # sobrancelha laranja grossa logo acima (pintada na lente, como um reflexo baixo do aro: sobe até a borda)
        sob = _sobrancelha(x, z, s, 0.041, 0.936, 0.020, 0.002, -0.002, 0.0045) * lente
        base = _pintar(base, cor("#C9541F"), sob)
        emis = emis * (1 - 0.8 * np.clip(branco + sob, 0, 1))

    # prendedores de latão com conta de brasa na ponta das tranças da barba (frente da barba)
    barba = (zona == nomes.index("barba")) & (y < -0.02)
    for cx, cz, larg in ((0.0, 0.628, 0.032), (-0.088, 0.700, 0.026), (0.088, 0.700, 0.026)):
        anel = suave(0.0085, 0.0065, np.abs(z - cz)) * suave(larg, larg * 0.85, np.abs(x - cx)) * barba
        base = _pintar(base, cor("#A07C3E"), anel)
        met = np.maximum(met, 0.9 * anel)
        rug = np.where(anel > 0.5, 0.35, rug)
        conta = suave(0.0075, 0.0050, np.sqrt((x - cx) ** 2 + (z - cz) ** 2)) * barba
        base = _pintar(base, _cor_lava(1.0), conta)
        emis = np.maximum(emis, conta)
    mapas.update({"cor": base, "rugosidade": rug, "metal": met, "emissao": emis})
    return mapas


def _compor_tanu(d: dict, cfg) -> dict:
    """Tanu (arte do designer, NPC's/Tanu.png): a tabela dos NPCs, com o corpo (um pedaço só) refeito por TEXEL, pela
    posição (as divisões por face saíam em dente de serra): haori verde-lima ABERTO na frente (entre as golas aparecem
    o peito de pelo e a barriga clara), barra dourada nas golas e nas mangas, moedinhas amarelas (aro + losango) no
    pano, faixa escura na cintura, pernas e rabo de pelo com anéis escuros. Rosto: focinho claro em volta do nariz
    preto, sorriso, a máscara escura inclinada (desce para fora) e os olhos castanhos com brilho dentro dela. Chapéu
    com a trama da palha."""
    H = cfg["altura"]
    pos = d["pos"] / H
    nrm = d["nrm"]
    zona = np.rint(d["zona"][..., 0] * 255).astype(np.int32)
    nomes = cfg["zonas"]
    x, y, zz = pos[..., 0], pos[..., 1], pos[..., 2]
    rabo = np.isin(zona, [0, 1]) & (x > 0.14) & (y > 0.05) & (zz < 0.42)
    cabeca = np.isin(zona, [1, 2, 3]) & (zz > 0.70)
    nova = zona.copy()
    nova[cabeca] = nomes.index("pelo")
    # (as faces claras das bochechas iam até abaixo do queixo: abaixo de 0,70 tudo é corpo)
    corpo = np.isin(zona, [0, 1, 2, 3, 4]) & (zz < 0.70) & ~rabo
    nova[corpo & (zz < 0.255)] = nomes.index("pelo")
    nova[corpo & (zz >= 0.255)] = nomes.index("haori")
    # frente aberta: entre as golas (retas, x de -0,094 a +0,102, medidas na vista de frente) o corpo aparece; no
    # pescoço a frente fica mais para trás (y até 0)
    xm = x - 0.004
    frente = (y < -0.05) | ((zz > 0.64) & (y < 0.0))
    abertura = corpo & frente & (np.abs(xm) < 0.098) & (zz > 0.40) & (zz < 0.715)
    abertura_baixo = corpo & (y < -0.05) & (np.abs(xm) < 0.068) & (zz > 0.285) & (zz < 0.355)
    nova[abertura | abertura_baixo] = nomes.index("barriga")
    golas = corpo & (y < -0.05) & (np.abs(xm) >= 0.098) & (np.abs(xm) < 0.124) & (zz > 0.40) & (zz < 0.715)
    golas |= corpo & (y < -0.05) & (np.abs(xm) >= 0.068) & (np.abs(xm) < 0.092) & (zz > 0.27) & (zz < 0.355)
    mangas = corpo & (np.abs(x) > 0.345) & (zz > 0.40)  # a manga vai até |x| 0,385: a barra é a boca dela
    nova[golas | mangas] = nomes.index("barra")
    # gola na frente do pescoço (faces do haori acima de 0,70): pelo, como o peito
    nova[(zona == 0) & (zz >= 0.70) & (y < 0.0) & (np.abs(xm) < 0.11)] = nomes.index("pelo")
    faixa = corpo & (zz > 0.355) & (zz < 0.405)
    nova[faixa] = nomes.index("faixa")
    nova[(zona == 4) & (y < -0.30)] = nomes.index("faixa")  # o nó da faixa (pedaço da frente)
    dd = dict(d)
    dd["zona"] = d["zona"].copy()
    dd["zona"][..., 0] = nova / 255.0
    mapas = _compor_npc(dd, cfg)
    base, rug = mapas["cor"], mapas["rugosidade"]

    # peito de pelo marrom no alto da abertura (com o tufo em V) e a barriga clara embaixo
    v_peito = 0.585 - 0.6 * np.abs(xm) * suave(0.0, 0.05, np.abs(xm))
    peito = suave(-0.004, 0.004, zz - v_peito) * abertura
    base = _pintar(base, cor("#86613F"), 0.9 * peito)

    # moedinhas no haori: grade em 2D no plano que a face mais encara (frente/costas: x,z; lados: y,z), fileiras
    # alternadas; aro amarelo e um losango no meio
    haori = nova == nomes.index("haori")
    lado = np.abs(nrm[..., 0]) > np.abs(nrm[..., 1])
    a = np.where(lado, y, x)
    passo = 0.062
    fila = np.floor(zz / passo)
    a2 = a + 0.5 * passo * (fila % 2)
    da = a2 - (np.floor(a2 / passo) + 0.5) * passo
    dz = zz - (fila + 0.5) * passo
    r = np.sqrt(da * da + dz * dz)
    aro = suave(0.0035, 0.0018, np.abs(r - 0.0135))
    losango = suave(0.0062, 0.0045, np.abs(da) + np.abs(dz))
    moeda = np.clip(aro + losango, 0, 1) * haori
    base = _pintar(base, cor("#E8C24E"), 0.95 * moeda)

    # rosto
    cab = cabeca & (y < -0.06)
    ax = np.abs(x)
    focinho = suave(1.0, 0.75, (x / 0.092) ** 2 + ((zz - 0.758) / 0.050) ** 2) * cab
    base = _pintar(base, cor("#E2C9A2"), focinho)
    # máscara: elipse inclinada (desce para fora), um pouco mais larga que o olho
    mu = (ax - 0.072) / 0.052
    mv = (zz - 0.814 + 0.35 * (ax - 0.072)) / 0.030
    mascara = suave(1.0, 0.78, mu * mu + mv * mv) * cab
    base = _pintar(base, cor("#2E211A"), mascara)
    for s in (-1, 1):
        cx, cz = s * 0.064, 0.818
        o = _olho(x, zz, cx, cz, 0.0175, 0.0205)
        olho = suave(1.0, 0.9, o["e"]) * cab
        c = misturar(cor("#3A2212"), cor("#7A4A26"), 0.85 * o["baixo"])
        c = misturar(c, cor("#140C08"), 0.8 * o["aro"])
        c = misturar(c, cor("#0D0806"), o["pupila"])
        c = misturar(c, cor("#FFFFFF"), np.clip(o["brilho"], 0, 1))
        base = _pintar(base, c, olho)
        rug = np.where(olho > 0.5, 0.15, rug)
    nariz = suave(1.0, 0.8, (x / 0.024) ** 2 + ((zz - 0.758) / 0.015) ** 2) * cab
    base = _pintar(base, cor("#1C1412"), nariz)
    rug = np.where(nariz > 0.5, 0.3, rug)
    # sorriso: o risco do nariz até a boca e a boca em arco subindo nas pontas
    _, risco = _boca(x, zz, 0.727, 0.036, 0.010, 0.0, 0.0, 0.0022)
    filtro = suave(0.0022, 0.0012, ax) * (zz < 0.746) * (zz > 0.727)
    base = _pintar(base, cor("#2A1A14"), np.clip(risco + filtro, 0, 1) * cab)

    # chapéu: a trama da palha (duas famílias de riscos cruzados) e o aro escuro da borda
    palha = nova == nomes.index("palha")
    t1 = ((x + y) / 0.022) % 1.0
    t2 = ((x - y) / 0.022) % 1.0
    trama = np.maximum(suave(0.12, 0.04, np.minimum(t1, 1 - t1)), suave(0.12, 0.04, np.minimum(t2, 1 - t2)))
    base = np.where(palha[..., None], base * (1 - 0.22 * trama)[..., None], base)

    # anéis escuros do rabo
    rabo = (nova == nomes.index("pelo")) & (x > 0.14) & (y > 0.05) & (zz < 0.42)
    base_rabo = np.array([0.14, 0.12, 0.28], dtype=np.float32)
    dist = np.linalg.norm(pos - base_rabo, axis=-1)
    anel = rabo & (np.sin(dist * 2 * math.pi / 0.085) > 0.35)
    base = np.where(anel[..., None], base * 0.42, base)
    mapas.update({"cor": base, "rugosidade": rug})
    return mapas


def _compor_kokuryu(d: dict, cfg) -> dict:
    """Kokuryū (guia, seção 7): escamas violeta e roxo-escuro em cima e nos lados, barriga e bordas pretas, manchas
    grandes de musgo no dorso (um pouco de Musgo-Lume brilhando), chamas roxas nas pontas dos espinhos (os espinhos
    são o que sobe acima do dorso, medido por fatias ao longo do corpo), olhos violeta, garras e chifres escuros."""
    zona = np.rint(d["zona"][..., 0] * 255).astype(np.int32)
    r1, r2 = d["zona"][..., 1], d["zona"][..., 2]
    ao_perto, ao_longe = d["luz"][..., 0], d["luz"][..., 1]
    pos, nrm = d["pos"], d["nrm"]
    cob = d["cobertura"]
    H = cfg["altura"]
    fresta = suave(0.85, 0.45, ao_perto)

    # escamas: violeta em cima, roxo-escuro nos lados, preto na barriga (normal para baixo)
    cima = suave(-0.2, 0.6, nrm[..., 2])
    escama = misturar(cor("dark_purple"), cor("arcane_violet"), cima * suave(0.3, 0.7, r1))
    escama = misturar(escama, cor("#5A2391"), 0.35 * suave(0.45, 0.75, r2))
    # escamas em losango (malha de linhas escuras: |sen| de duas diagonais na posição)
    u = pos[..., 0] / H * 55.0
    v = pos[..., 2] / H * 55.0 + pos[..., 1] / H * 55.0
    rede = np.minimum(np.abs(np.sin(u + v)), np.abs(np.sin(u - v)))
    escama = escama * (0.75 + 0.25 * suave(0.05, 0.35, rede))[..., None]
    barriga = suave(-0.25, -0.65, nrm[..., 2])
    escama = misturar(escama, cor("void_black"), barriga)
    escama = misturar(escama, cor("void_black"), 0.7 * fresta)

    # espinhos: o que se afasta do eixo do corpo (os ossos do esqueleto) mais que o raio do corpo naquele trecho, para
    # cima. (Por fatias em x não dava: no pescoço, que sobe na vertical, o "dorso" da fatia ficava baixo e o pescoço
    # inteiro virava espinho.)
    corpo = (zona == 0) & cob
    arm = bpy.data.objects[cfg["esqueleto"]]
    segs = [(arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local) for b in arm.data.bones]
    pts = pos[corpo]
    melhor = np.full(len(pts), np.inf, dtype=np.float32)
    qual = np.zeros(len(pts), dtype=np.int32)
    acima_osso = np.zeros(len(pts), dtype=np.float32)
    for k, (a, b) in enumerate(segs):
        a = np.array(a[:], dtype=np.float32)
        b = np.array(b[:], dtype=np.float32)
        ab = b - a
        t = np.clip(((pts - a) @ ab) / max(float(ab @ ab), 1e-9), 0, 1)
        proj = a + t[:, None] * ab
        dist = np.linalg.norm(pts - proj, axis=1)
        m = dist < melhor
        melhor[m] = dist[m]
        qual[m] = k
        acima_osso[m] = (pts[m, 2] - proj[m, 2])
    raio = np.zeros(len(segs), dtype=np.float32)
    for k in range(len(segs)):
        sel = qual == k
        raio[k] = np.median(melhor[sel]) if sel.any() else 1.0
    razao = np.zeros(pos.shape[:2], dtype=np.float32)
    razao[corpo] = melhor / np.maximum(raio[qual], 1e-4) * (acima_osso > 0)
    espinho = corpo * suave(1.30, 1.55, razao)
    ponta = corpo * suave(1.75, 2.40, razao)
    base = misturar(escama, cor("void_black"), 0.8 * espinho)
    chama = misturar(cor("arcane_violet"), cor("energy_purple"), ponta)
    base = misturar(base, chama, ponta)

    # musgo: manchas grandes no dorso, longe dos espinhos
    mancha = corpo * suave(0.50, 0.58, 0.65 * r1 + 0.35 * r2) * suave(0.1, 0.5, nrm[..., 2]) * (1 - espinho)
    lume = mancha * suave(0.70, 0.78, r2)
    musgo = misturar(cor("moss_deep"), cor("#3F6A38"), r2)
    base = misturar(base, musgo, mancha)
    base = misturar(base, cor("musgo_lume"), lume)
    tufo = zona == 5
    base = np.where(tufo[..., None], misturar(cor("moss_deep"), cor("musgo_lume"), 0.25 + 0.35 * r2), base)

    escuro = misturar(cor("#1A1420"), cor("#3A3044"), 0.5 * r2)
    base = np.where(np.isin(zona, [1, 3, 4])[..., None], escuro, base)
    olho = zona == 2
    base = np.where(olho[..., None], cor("energy_purple"), base)
    base = base * (0.75 + 0.25 * ao_longe)[..., None]

    rug = 0.55 - 0.15 * cima + 0.3 * mancha + 0.2 * fresta
    rug = np.where(np.isin(zona, [1, 3, 4]), 0.5, rug)
    rug = np.where(tufo, 0.9, rug)
    rug = np.where(olho, 0.15, rug)
    emis = np.maximum(ponta * 0.9, lume * 0.6)
    emis = np.where(olho, 1.0, emis)
    emis = np.where(tufo, 0.25 * suave(0.5, 0.8, r2), emis)
    return {"cor": base, "rugosidade": np.clip(rug, 0, 1), "metal": np.zeros_like(rug), "emissao": emis}


REGRAS_COMPOR = {
    "Kokuryu": _compor_kokuryu,
    "Ariadne": _compor_ariadne,
    "Brokk": _compor_brokk,
    "Tanu": lambda d, cfg: _compor_tanu(d, cfg),
    "Fornax": _compor_fornax,
    "LascaViva": _compor_lasca,
    "Cavaleiro": _compor_cavaleiro,
    "Esqueleto": _compor_esqueleto,
}


def _salvar_png(arr: np.ndarray, caminho: str, nome: str) -> None:
    """Salva 0..1 como PNG de 8 bits SEM conversão de cor (a imagem é Non-Color: o valor vai direto para o
    arquivo). A cor já chega em sRGB."""
    h, w = arr.shape[:2]
    rgba = np.ones((h, w, 4), dtype=np.float32)
    if arr.ndim == 2:
        rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = arr
    else:
        rgba[..., :3] = arr
    img = bpy.data.images.get(nome)
    if img is not None:
        bpy.data.images.remove(img)
    img = bpy.data.images.new(nome, w, h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.clip(rgba, 0, 1).ravel())
    img.filepath_raw = caminho
    img.file_format = "PNG"
    img.save()


def compor(chave: str, dados: dict) -> dict:
    """Compõe e salva os PNGs (cor, rugosidade, metal, emissao; o normal já saiu do Cycles). Devolve os caminhos."""
    cfg = PERSONAGENS[chave]
    mapas = REGRAS_COMPOR[chave](dados, cfg)
    pasta = os.path.join(MODELOS, cfg["saida"])
    caminhos = {"normal": os.path.join(pasta, f"{chave}_normal.png")}
    for nome, arr in mapas.items():
        if nome == "cor":
            arr = _linear_para_srgb(arr)
        caminho = os.path.join(pasta, f"{chave}_{nome}.png")
        _salvar_png(arr, caminho, f"TX_{chave}_{nome}")
        caminhos[nome] = caminho
    return caminhos


# ----------------------------------------------------------------- ver no Blender e exportar


def preview(mesh, chave: str, forca_emissao: float = 3.0):
    """Material de conferência (EEVEE) com os mapas salvos, imitando o Roblox: a emissão é a própria cor vezes a
    máscara (o EmissiveTint branco)."""
    cfg = PERSONAGENS[chave]
    pasta = os.path.join(MODELOS, cfg["saida"])
    mat = bpy.data.materials.get(f"TX_{chave}_Preview") or bpy.data.materials.new(f"TX_{chave}_Preview")
    if hasattr(mat, "use_nodes") and not mat.use_nodes:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    N, L = nt.nodes, nt.links
    out = N.new("ShaderNodeOutputMaterial")
    bsdf = N.new("ShaderNodeBsdfPrincipled")
    L.new(_sock(bsdf, "BSDF", True), _sock(out, "Surface"))

    def tex(nome: str, cor_srgb: bool):
        n = N.new("ShaderNodeTexImage")
        caminho = os.path.join(pasta, f"{chave}_{nome}.png")
        img = bpy.data.images.load(caminho, check_existing=True)
        img.reload()
        img.colorspace_settings.name = "sRGB" if cor_srgb else "Non-Color"
        n.image = img
        return n

    tc = tex("cor", True)
    L.new(_sock(tc, "Color", True), _sock(bsdf, "Base Color"))
    L.new(_sock(tc, "Color", True), _sock(bsdf, "Emission Color"))
    tr = tex("rugosidade", False)
    L.new(_sock(tr, "Color", True), _sock(bsdf, "Roughness"))
    tm = tex("metal", False)
    L.new(_sock(tm, "Color", True), _sock(bsdf, "Metallic"))
    te = tex("emissao", False)
    forca = N.new("ShaderNodeMath")
    forca.operation = "MULTIPLY"
    L.new(_sock(te, "Color", True), _sock(forca, "Value"))
    _sock(forca, "Value_001").default_value = forca_emissao
    L.new(_sock(forca, "Value", True), _sock(bsdf, "Emission Strength"))
    tn = tex("normal", False)
    nmap = N.new("ShaderNodeNormalMap")
    nmap.uv_map = "UVTextura"
    L.new(_sock(tn, "Color", True), _sock(nmap, "Color"))
    L.new(_sock(nmap, "Normal", True), _sock(bsdf, "Normal"))
    if not mesh.material_slots:  # depois do exportar (que tira os materiais)
        mesh.data.materials.append(mat)
    for slot in mesh.material_slots:
        slot.material = mat
    return mat


def exportar(chave: str, mesh, arm) -> dict:
    """GLB com a malha (só a UV nova, sem material: um MeshPart só no Roblox) e o esqueleto."""
    cfg = PERSONAGENS[chave]
    me = mesh.data
    for uv in [u for u in me.uv_layers if u.name != "UVTextura"]:
        me.uv_layers.remove(uv)
    me.materials.clear()
    caminho = os.path.join(MODELOS, cfg["saida"], f"{chave}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    for ob in (mesh, arm):
        ob.hide_set(False)
        ob.select_set(True)
    me.name = mesh.name
    bpy.context.view_layer.objects.active = mesh
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    kwargs = {"filepath": caminho, "export_format": "GLB", "use_selection": True}
    for key, value in (
        ("export_apply", True),
        ("export_yup", True),
        ("export_extras", False),
        ("export_animations", False),
        ("export_cameras", False),
        ("export_lights", False),
        ("export_tangents", True),
        ("export_materials", "NONE"),
    ):
        if key in props:
            kwargs[key] = value
    bpy.ops.export_scene.gltf(**kwargs)
    return LB.glb_boxes(caminho)
