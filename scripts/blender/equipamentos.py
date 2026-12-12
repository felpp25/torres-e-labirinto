"""Equipamentos em 3D (direção "Stylized Fantasy", ART BIBLE de 07/12, seção 7): cada peça é um modelo LOW POLY montado
por código (bmesh), com as mesmas peças e o mesmo acabamento dos ícones aprovados (scripts/blender/icones.py:
formas gordinhas, chanfro nas quinas, cel shading "facetado").

Roda SEM abrir o Blender:

    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/equipamentos.py -- <pasta de saída> [nomes...]

Sai <pasta>/<nome>.png (512 × 512, fundo transparente). O contorno escuro entra depois, fora do Blender
(scripts/hud-icones.py: outline).

Malhas para o jogo (`-- --glb [arquivo]`): lobby1-claude-code/modelos/equipamentos/Equipamentos.glb (+ .json com o
centro de cada malha), uma malha por PAPEL de cada forma (o jogo pinta pelo tema da torre e pela raridade). Sobe pelo
Open Cloud (nova versão do mesmo asset) e scripts/equipamentos-modelos.luau monta ServerStorage.EquipamentosModelos.

Desenho aprovado (08/12, prévia "armas do lutador de osso A B C"): A = couro e osso, a mais perto do ícone "Arma".
Descartados: B (manopla robusta: punho fechado, carapaça e presas de osso) e C (mágica: faixas e obsidiana que flutua).
Cada peça tem a MESMA forma em todas as torres e raridades; muda o TEMA (as cores e o material dos detalhes):
- marca da torre: Torre 1 "de Osso" (osso marfim e obsidiana roxa), Torre 2 "de Cristal" (tecido azul, prata e
  lascas de cristal ciano);
- raridade (seção 7.2 da bíblia): o Raro ganha elementos mágicos discretos: as pedras brilham e os arremates viram ouro.
Frente = -Y, em cima = +Z.
"""

import json
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import icones as I  # noqa: E402
import lobby1_blender as LB  # noqa: E402

from icones import bm_cube, bm_cylinder, bm_ico, bm_torus, move, part, rotate, scale  # noqa: E402

I.STYLE = "facetado"
I.SIZE = 512
I.PALETTE.update(
    {
        # Torre 1: osso e obsidiana
        "osso": "#EBDDBE",
        "osso_sombra": "#CDB68C",
        "obsidiana": "#4B3B72",
        "brilho_roxo": "#C29BFF",
        # Torre 2: tecido azul, prata e cristal
        "tecido_escuro": "#4E68B4",
        "prata": "#D3DDEA",
        "prata_sombra": "#A3B3C8",
        "cristal": "#8ED6E8",
        "brilho_ciano": "#4FF2FF",
    }
)

# Tema de cada marca de torre: PAPEL da peça -> cor. Cada papel vira uma malha no GLB e o jogo pinta pelo mesmo tema
# (src/shared/GearVisuals.luau repete estas cores: mudou aqui, mude lá). `forma` = nós dos dedos e tachas em "placa"
# (osso) ou "lasca" (cristal).
THEMES = {
    "Osso": {
        "Luva": "couro",
        "Punho": "couro_escuro",
        "Nos": "osso",
        "Placa": "osso_sombra",
        "Faixa": "osso",
        "Pedra": "obsidiana",
        "Cabo": "couro_escuro",
        "Tiras": "couro_claro",
        "Metal": "osso",
        "Hastes": "osso_sombra",
        "forma": "placa",
    },
    "Cristal": {
        "Luva": "tecido",
        "Punho": "tecido_escuro",
        "Nos": "cristal",
        "Placa": "prata",
        "Faixa": "prata",
        "Pedra": "cristal",
        "Cabo": "tecido_escuro",
        "Tiras": "prata",
        "Metal": "prata",
        "Hastes": "prata_sombra",
        "forma": "lasca",
    },
}
# O que o Raro troca (por cima do tema da torre)
RARE = {
    "Osso": {"Pedra": "brilho_roxo", "Faixa": "dourado", "Tiras": "dourado"},
    "Cristal": {"Pedra": "brilho_ciano", "Nos": "brilho_ciano", "Faixa": "dourado", "Tiras": "dourado"},
}
RARE_STONE_SCALE = 1.3  # a pedra do Raro é maior (o jogo escala a malha "Pedra" do mesmo jeito)


def theme(mark, rarity):
    colors = dict(THEMES[mark])
    if rarity == "Raro":
        colors.update(RARE[mark])
    return colors


# ------------------------------------------------------------------ peças


def rpart(role, name, bm, c, bevel=0.0):
    """Peça com papel (a cor vem do tema; no GLB, as peças do mesmo papel viram uma malha só)."""
    ob = part(name, bm, c[role], bevel=bevel)
    ob["papel"] = role
    return ob


def knuckle(name, c, x, y, z):
    """Nó do dedo: placa de osso (Torre 1) ou lasca de cristal apontando para fora (Torre 2)."""
    if c["forma"] == "lasca":
        shard = rotate(scale(bm_ico(0.13, 1), 0.85, 0.75, 1.45), "X", -35)
        rpart("Nos", name, move(shard, x=x, y=y - 0.04, z=z + 0.04), c)
    else:
        rpart("Nos", name, move(bm_cube(0.22, 0.14, 0.2), x=x, y=y, z=z), c, bevel=0.06)


def luvas(mark, rarity):
    c = theme(mark, rarity)
    rpart("Luva", "Mao", bm_cube(1.0, 0.45, 0.9), c, bevel=0.14)
    for i in range(4):
        x = -0.36 + i * 0.24
        h = 0.62 if i in (1, 2) else 0.52
        rpart("Luva", f"Dedo{i}", move(bm_cube(0.2, 0.42, h), x=x, z=0.45 + h / 2 - 0.05), c, bevel=0.08)
        knuckle(f"No{i}", c, x, -0.27, 0.42)
    thumb = rotate(bm_cube(0.22, 0.4, 0.55), "Y", -45)
    rpart("Luva", "Polegar", move(thumb, x=0.62, z=0.08), c, bevel=0.08)
    rpart("Placa", "Placa", move(bm_cube(0.86, 0.12, 0.3), y=-0.25, z=0.1), c, bevel=0.05)
    rpart("Punho", "Punho", move(bm_cylinder(0.56, 0.55, n=12, r2=0.5), z=-0.72), c, bevel=0.05)
    rpart("Faixa", "Faixa", move(bm_cylinder(0.6, 0.16, n=12), z=-0.56), c)
    stone = 0.13 * (RARE_STONE_SCALE if rarity == "Raro" else 1)
    rpart("Pedra", "Pedra", move(scale(bm_ico(stone, 1), 1, 0.6, 1.2), y=-0.6, z=-0.56), c)
    return "frente_leve"


def soco(mark, rarity):
    c = theme(mark, rarity)
    for i in range(4):
        ring = rotate(bm_torus(0.25, 0.1, n_major=14, n_minor=6), "X", 90)
        rpart("Metal", f"Anel{i}", move(ring, x=-0.78 + i * 0.52), c)
    rpart("Metal", "Barra", move(bm_cube(2.05, 0.3, 0.26), z=0.33), c, bevel=0.08)
    k = RARE_STONE_SCALE if rarity == "Raro" else 1
    for i in range(4):
        x = -0.78 + i * 0.52
        if c["forma"] == "lasca":  # lascas de cristal em cima de cada anel
            shard = scale(bm_ico(0.13 * k, 1), 0.85, 0.75, 1.6)
            rpart("Pedra", f"Tacha{i}", move(shard, x=x, y=-0.04, z=0.56), c)
        else:
            rpart("Pedra", f"Tacha{i}", move(scale(bm_ico(0.1 * k, 1), 1.0, 0.7, 1.0), x=x, y=-0.12, z=0.42), c)
    grip = rotate(bm_cylinder(0.17, 1.5, n=10), "Y", 90)
    rpart("Cabo", "Cabo", move(grip, z=-0.62), c, bevel=0.03)
    for i in range(5):
        band = rotate(bm_cylinder(0.19, 0.07, n=10), "Y", 90)
        rpart("Tiras", f"Tira{i}", move(band, x=-0.56 + i * 0.28, z=-0.62), c)
    for side in (-1, 1):
        post = move(bm_cube(0.24, 0.26, 1.0), x=side * 0.84, y=0.06, z=-0.15)
        rpart("Hastes", f"Ponta{side}", post, c, bevel=0.07)
    return "frente_leve"


# nome -> (modelo, marca, raridade)
MODELS = {}
for _mark in THEMES:
    for _rarity in ("Comum", "Raro"):
        MODELS[f"Luvas_{_mark}_{_rarity}"] = (luvas, _mark, _rarity)
        MODELS[f"Soco_{_mark}_{_rarity}"] = (soco, _mark, _rarity)


def render(name, out_dir):
    I.reset_scene()
    I.MATERIALS.clear()
    build, mark, rarity = MODELS[name]
    view = build(mark, rarity)
    I.add_lights()
    I.add_camera(view)
    scene = bpy.context.scene
    scene.render.filepath = os.path.join(out_dir, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("EQUIPAMENTO", name, scene.render.filepath)


# ------------------------------------------------------------------ GLB para o Roblox

# Formas que sobem para o Roblox: nome -> (modelo, marca, espelhar). A luva tem polegar: a da mão direita (D) é a
# esquerda (E) espelhada. O soco inglês é simétrico: um só para as duas mãos.
SHAPES = {
    "Luvas_Osso_E": (luvas, "Osso", False),
    "Luvas_Osso_D": (luvas, "Osso", True),
    "Luvas_Cristal_E": (luvas, "Cristal", False),
    "Luvas_Cristal_D": (luvas, "Cristal", True),
    "Soco_Osso": (soco, "Osso", False),
    "Soco_Cristal": (soco, "Cristal", False),
}
GLB = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "equipamentos", "Equipamentos.glb")


def role_meshes(build, mark, rarity, mirror):
    """Monta a forma e devolve um bmesh por papel (chanfros aplicados), em coordenadas do Blender."""
    I.reset_scene()
    I.MATERIALS.clear()
    build(mark, rarity)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    groups = {}
    for ob in I.PARTS:
        groups.setdefault(ob["papel"], []).append(ob)
    out = {}
    for role, objects in groups.items():
        bm = bmesh.new()
        for ob in objects:
            me = bpy.data.meshes.new_from_object(ob.evaluated_get(depsgraph))
            me.transform(ob.matrix_world)
            bm.from_mesh(me)
            bpy.data.meshes.remove(me)
        if mirror:
            bmesh.ops.scale(bm, vec=(-1, 1, 1), verts=bm.verts)
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        out[role] = bm
    return out


def export_glb(path):
    """Uma malha por papel de cada forma (<forma>_<papel>) + a pedra do Raro (<forma>_PedraRaro, maior)."""
    meshes = {}
    for shape, (build, mark, mirror) in SHAPES.items():
        for role, bm in role_meshes(build, mark, "Comum", mirror).items():
            meshes[f"{shape}_{role}"] = bm
        meshes[f"{shape}_PedraRaro"] = role_meshes(build, mark, "Raro", mirror)["Pedra"]
    I.reset_scene()
    objects = []
    for name, bm in meshes.items():
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        for poly in me.polygons:
            poly.use_smooth = False
        LB.planar_uv(me, tile=1.0)
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        objects.append(ob)
    boxes = LB.export_glb(objects, path)
    with open(os.path.splitext(path)[0] + ".json", "w", encoding="utf-8", newline="\n") as fh:
        json.dump(boxes, fh, indent=1, ensure_ascii=False)
    print("GLB", path, len(objects), "malhas")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if args and args[0] == "--glb":
        export_glb(os.path.abspath(args[1]) if len(args) > 1 else GLB)
    else:
        out_dir = os.path.abspath(args[0] if args else "equipamentos")
        names = args[1:] or list(MODELS)
        os.makedirs(out_dir, exist_ok=True)
        I.setup_render()
        for model_name in names:
            render(model_name, out_dir)
