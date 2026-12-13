"""Espada Colossal do Juízo do Dragão (ultimate do Guerreiro, pedido do designer em 13/12: "espada gigante bem
ornamentada, dracônica, translúcida, várias cores, cai do céu e se enfia no chão"). 34 studs da ponta ao pomo.

Roda SEM abrir o Blender:

    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/espada_colossal.py -- <pasta de saída>          (prévias PNG)
    ... --python scripts/blender/espada_colossal.py -- --glb [arquivo]           (malhas para o jogo)

GLB: lobby1-claude-code/modelos/equipamentos/EspadaColossal.glb (+ .json com o centro de cada malha), uma malha por
PAPEL ("EspadaColossal_<papel>"). O jogo pinta cada papel (cor, Neon, transparência) em scripts/classes-fx-modelos.luau,
que monta ReplicatedStorage.ClasseFxModelos.EspadaColossal (o client/Controllers/ClassFxController usa; sem ele, a
espada de blocos do código).

Montagem: deitada como as armas do equipamentos.py (guarda na origem, lâmina para +y, largura em z, grossura em x) e
depois posta EM PÉ com a PONTA na origem e a lâmina para +z do Blender (= +Y do Roblox): a mesma origem da espada de
blocos do ClassFxController.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import equipamentos as E  # noqa: E402
import icones as I  # noqa: E402
import lobby1_blender as LB  # noqa: E402

from icones import bm_cube, bm_ico, move, scale  # noqa: E402

GLB = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "equipamentos", "EspadaColossal.glb")
NAME = "EspadaColossal"
TIP = 23.6  # ponta da lâmina (y, na montagem deitada); o pomo termina em y = -10,4: 34 studs ao todo

# Papel -> cor da prévia (o jogo repete estas cores no .luau, com Neon e transparência: tons FUNDOS, porque Neon claro
# estoura em branco com o Bloom).
COLORS = {
    "Lamina": "#3FA9FF",  # cristal azul (translúcido)
    "Fio": "#FF3D8E",  # fio rosa
    "Runa": "#FFB21F",  # sulco dourado
    "Escamas": "#2FE0B0",  # losangos e barbatanas menta
    "Guarda": "#F09A1A",  # cabeça do dragão e ossos das asas (ouro)
    "Asas": "#8A4DFF",  # membranas lilás (translúcidas)
    "Chifres": "#2FE0B0",
    "Olhos": "#FF2A2A",
    "Gema": "#FF2A55",
    "Cabo": "#5A2BE0",
    "Faixa": "#FFB21F",
    "Pomo": "#F09A1A",
    "Aura": "#FF6FD0",  # véu translúcido em volta da lâmina (só no GLB)
}
AURA = [False]
for _role, _hex in COLORS.items():
    I.PALETTE[f"colossal_{_role}"] = _hex
C = {role: f"colossal_{role}" for role in COLORS}


def standing():
    """Deitada (guarda na origem, ponta em y = TIP) -> em pé (ponta na origem, lâmina para +z)."""
    return Matrix.Rotation(math.radians(-90), 4, "X") @ Matrix.Translation((0, -TIP, 0))


def blade():
    # contorno (y, meia largura): base larga, um "dente" de dragão perto da guarda, barriga e ponta longa
    outline = [(0.9, 1.7), (1.8, 2.5), (2.6, 2.15), (3.4, 2.7), (5.0, 2.5), (9.0, 2.6), (14.0, 2.45), (18.0, 2.1),
               (20.5, 1.45), (22.4, 0.7), (TIP, 0.0)]
    E.rpart("Fio", "Fio", E.bm_blade([(y, w, 0.3 if w else 0) for y, w in outline]), C)
    core = [(y, w * 0.7, 0.56) for y, w in outline[:-1]] + [(TIP - 0.45, 0.0, 0.0)]
    E.rpart("Lamina", "Lamina", E.bm_blade(core), C)
    if AURA[0]:  # véu em volta da lâmina (só no jogo: na prévia opaca ele esconderia a espada)
        veil = [(y, w * 1.14 + 0.25, 0.75 if w else 0) for y, w in outline[:-1]] + [(TIP + 0.7, 0.0, 0.0)]
        E.rpart("Aura", "Aura", E.bm_blade(veil), C)
    # sulco dourado nas duas faces e losangos menta por cima
    groove = [(2.6, 0.0), (3.2, 0.34), (18.6, 0.26), (19.8, 0.0), (18.6, -0.26), (3.2, -0.34)]
    for side in (-1, 1):
        E.rpart("Runa", f"Sulco{'E' if side < 0 else 'D'}", E.prism_yz(groove, 0.06, x=side * 0.57), C)
    for i, y in enumerate((4.6, 7.2, 9.8, 12.4, 15.0, 17.4)):
        s = 0.95 * (1 - 0.08 * i)
        diamond = [(y - s, 0.0), (y, s * 0.6), (y + s, 0.0), (y, -s * 0.6)]
        for side in (-1, 1):
            E.rpart("Escamas", f"Losango{i}{'E' if side < 0 else 'D'}", E.prism_yz(diamond, 0.06, x=side * 0.6), C)
    # barbatanas de dragão nos dois fios, perto da base, varridas para a ponta
    for i, y in enumerate((3.5, 5.3, 7.1)):
        w = 2.6 - 0.05 * i
        fin = [(y, w - 0.4), (y + 1.7, w + 1.0 - 0.2 * i), (y + 1.1, w - 0.15)]
        for k, poly in enumerate((fin, E.mirror_z(fin))):
            E.rpart("Escamas", f"Barbatana{i}{k}", E.prism_yz(poly, 0.22), C)


def guard():
    # cabeça do dragão no meio, mordendo a base da lâmina (focinho para +y)
    head = [(-1.0, -1.3), (0.2, -1.55), (1.4, -1.05), (2.1, -0.45), (2.1, 0.45), (1.4, 1.05), (0.2, 1.55),
            (-1.0, 1.3)]
    E.rpart("Guarda", "Cabeca", E.prism_yz(head, 1.7), C)
    E.rpart("Guarda", "Focinho", move(scale(bm_ico(0.7, 1), 1.1, 1.3, 1.0), y=1.9), C)
    for side in (-1, 1):
        for k, z in enumerate((0.6, -0.6)):
            E.rpart("Olhos", f"Olho{side}{k}", move(bm_cube(0.12, 0.55, 0.28), x=side * 0.88, y=1.15, z=z), C)
        E.rpart("Gema", f"Testa{side}", move(scale(bm_ico(0.5, 1), 0.45, 1.0, 1.0), x=side * 0.86, y=0.0), C)
    # chifres varridos para trás (para o cabo) e para fora
    horn = [(0.6, 1.15), (-0.4, 1.55), (-2.6, 3.1), (-3.8, 4.8), (-1.7, 2.5), (-0.6, 1.25)]
    for i, poly in enumerate((horn, E.mirror_z(horn))):
        E.rpart("Chifres", f"Chifre{i}", E.prism_yz(poly, 0.75), C)
    # asas abertas PARA CIMA (y negativo = para o cabo): o "braço" dourado sobe até a ponta da asa e os "dedos" abrem a
    # membrana lilás, com a borda de baixo recortada
    wing = [(0.2, 1.4), (-0.8, 3.0), (-2.4, 5.2), (-4.6, 6.8), (-3.2, 6.9), (-2.4, 7.6), (-1.6, 6.5), (-0.4, 6.4),
            (-0.3, 5.3), (0.9, 4.2), (0.3, 3.4), (0.8, 2.2), (0.5, 1.5)]
    arm = [(0.2, 1.4), (-0.8, 3.0), (-2.4, 5.2), (-4.6, 6.8)]
    fingers = [(-2.4, 7.6), (-0.4, 6.4), (0.9, 4.2)]
    for side, sign in (("E", -1), ("D", 1)):
        poly = wing if sign > 0 else E.mirror_z(wing)
        E.rpart("Asas", f"Membrana{side}", E.prism_yz(poly, 0.3), C)
        E.rpart("Guarda", f"Braco{side}", E.tube_path([(0, y, z * sign) for y, z in arm], (0.4, 0.34, 0.26, 0.0), n=6),
                C)
        for k, (fy, fz) in enumerate(fingers):
            E.rpart("Guarda", f"Dedo{side}{k}", E.tube_path([(0, -2.4, 5.2 * sign), (0, fy, fz * sign)], (0.22, 0.0),
                                                            n=5), C)


def hilt():
    E.rpart("Cabo", "Cabo", E.cyl_y(0.62, -7.3, -1.0, n=10), C)
    for i, y in enumerate((-2.2, -3.6, -5.0, -6.4)):
        E.rpart("Faixa", f"Anel{i}", E.cyl_y(0.76, y - 0.2, y + 0.2, n=10), C)
    # pomo: gola, gema grande presa por quatro garras e um espinho no fim
    E.rpart("Pomo", "Gola", E.cyl_y(0.85, -8.0, -7.2, n=10, r2=0.7), C)
    E.rpart("Gema", "GemaDoPomo", move(scale(bm_ico(1.05, 1), 1.0, 1.15, 1.0), y=-9.1), C)
    for i in range(4):
        a = math.radians(45 + 90 * i)
        ca, sa = math.cos(a), math.sin(a)
        claw = [(ca * 0.6, -7.9, sa * 0.6), (ca * 1.2, -8.9, sa * 1.2), (ca * 0.55, -10.0, sa * 0.55)]
        E.rpart("Pomo", f"Garra{i}", E.tube_path(claw, (0.3, 0.24, 0.0), n=5), C)
    E.rpart("Chifres", "Espinho", E.cyl_y(0.4, -10.4, -9.9, n=8, r2=0.0), C)


def build(_mark=None, _rarity=None):
    with I.placed(standing()):
        blade()
        guard()
        hilt()
    return "frente"


def export_glb(path):
    AURA[0] = True
    meshes = E.role_meshes(build, None, None, False)
    I.reset_scene()
    objects = []
    for (_piece, role), bm in meshes.items():
        name = f"{NAME}_{role}"
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        for poly in me.polygons:
            poly.use_smooth = False
        LB.planar_uv(me, tile=8.0)
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        objects.append(ob)
    boxes = LB.export_glb(objects, path)
    with open(os.path.splitext(path)[0] + ".json", "w", encoding="utf-8", newline="\n") as fh:
        json.dump(boxes, fh, indent=1, ensure_ascii=False)
    tris = sum(len(p.vertices) - 2 for ob in objects for p in ob.data.polygons)
    print("GLB", path, len(objects), "malhas", tris, "triângulos")


def render(out_dir):
    for view in ("frente", "tres_quartos", "lado"):
        I.reset_scene()
        I.MATERIALS.clear()
        with I.placed(I.place(s=0.05)):
            build()
        I.add_lights()
        I.add_camera(view)
        scene = bpy.context.scene
        scene.render.filepath = os.path.join(out_dir, f"{NAME}_{view}.png")
        bpy.ops.render.render(write_still=True)
        print("PREVIA", scene.render.filepath)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if args and args[0] == "--glb":
        export_glb(os.path.abspath(args[1]) if len(args) > 1 else GLB)
    else:
        out = os.path.abspath(args[0] if args else "espada-colossal")
        os.makedirs(out, exist_ok=True)
        I.setup_render()
        render(out)
