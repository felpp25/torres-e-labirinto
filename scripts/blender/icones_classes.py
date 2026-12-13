"""Ícones das classes (13/12): as 4 habilidades do Guerreiro, do Mago e do Arqueiro e as 6 armas delas, no mesmo
estilo dos ícones do kit Cartoon (scripts/blender/icones.py: low poly, cel shading "facetado"). As armas são os MESMOS
modelos do jogo (scripts/blender/equipamentos.py, marca Osso, Raro) e o Juízo do Dragão usa a Espada Colossal
(scripts/blender/espada_colossal.py).

Roda SEM abrir o Blender, na pasta dos renders do kit:

    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/icones_classes.py -- lobby1-claude-code/hud/kit-icones-cartoon/render [nomes...]

Depois, `python scripts/hud-icones.py` põe o contorno e monta o atlas (a ordem: NAMES do hud-icones.py = ICON_NAMES do
client/UiTheme.luau).
"""

import math
import os
import sys

import bpy
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import equipamentos as E  # noqa: E402
import espada_colossal as EC  # noqa: E402
import icones as I  # noqa: E402

from icones import (  # noqa: E402
    bm_cube,
    bm_cylinder,
    bm_ico,
    bm_prism,
    bm_sphere,
    bm_torus,
    feather,
    move,
    part,
    place,
    placed,
    rotate,
    scale,
    star_points,
)

I.SIZE = 256  # o equipamentos.py sobe para 512 (prévias); o atlas usa os renders de 256
I.STYLE = "facetado"
I.PALETTE.update(
    {
        "rubi": "#E8344A",
        "brasa": "#FF6A2E",
        "mana_escuro": "#6A3FE0",
        "menta": "#3FD9A8",
        "chama_amarela": "#FFD34A",
        "chama_verde": "#3FE08A",
        "chama_azul": "#47B8FF",
    }
)

# Arma deitada (lâmina para +y, largura em z, grossura em x) -> em pé de frente (lâmina para cima, largura na tela).
STAND = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def flame(height, width, depth=0.14):
    """Língua de fogo de frente (plano XZ): base redonda e ponta comprida e torta."""
    pts = [
        (width * 0.08, height),
        (width * 0.3, height * 0.7),
        (width * 0.5, height * 0.42),
        (width * 0.55, height * 0.16),
        (width * 0.3, 0.0),
        (-width * 0.3, 0.0),
        (-width * 0.55, height * 0.16),
        (-width * 0.45, height * 0.36),
        (-width * 0.2, height * 0.5),
        (-width * 0.12, height * 0.72),
    ]
    return bm_prism(pts, depth)


def fire(name, x, z, angle, height, width, outer, inner="chama_amarela", y=0.12):
    """Chama de duas cores (miolo claro na frente), com a ponta para `angle` graus (0 = cima)."""
    part(f"{name}Fora", move(rotate(flame(height, width), "Y", angle), x=x, y=y, z=z), outer)
    core = rotate(move(flame(height * 0.55, width * 0.5, 0.1), z=0.02), "Y", angle)
    part(f"{name}Dentro", move(core, x=x, y=y - 0.1, z=z), inner)


def crescent(radius, thick, arc, angle, color, name, y=0.0):
    """Corte em lua crescente de frente: arco de toro achatado, girado `angle` graus no plano da tela."""
    bm = bm_torus(radius, thick, n_major=14, n_minor=4, arc=math.radians(arc), closed=False)
    bm = scale(bm, 1.0, 1.0, 0.45)  # achata a seção (fica uma lâmina)
    bm = rotate(rotate(bm, "X", 90), "Y", angle)
    part(name, move(bm, y=y), color)


def small_sword(name, color_blade="aco", tilt=40, s=1.0, x=0.0, z=0.0, y=0.0):
    blade = [(-0.14, -0.2), (0.14, -0.2), (0.14, 1.2), (0.0, 1.46), (-0.14, 1.2)]
    with placed(place(x=x, y=y, z=z, ry=tilt, s=s)):
        part(f"{name}Lamina", bm_prism(blade, 0.12), color_blade, bevel=0.03)
        part(f"{name}Guarda", move(bm_cube(0.78, 0.24, 0.17), z=-0.28), "dourado", bevel=0.04)
        part(f"{name}Cabo", move(bm_cylinder(0.09, 0.5, n=8), z=-0.6), "couro_escuro")
        part(f"{name}Pomo", move(bm_sphere(0.14, 8, 6), z=-0.9), "dourado")


def arrow(name, length=2.0, head="aco", shaft="couro", fletch="verde", s=1.0, **at):
    """Flecha em pé (ponta para +z), centrada na origem, girada/posta por `at` (place)."""
    with placed(place(s=s, **at)):
        part(f"{name}Haste", bm_cylinder(0.055, length, n=6), shaft)
        tip = [(-0.2, 0.0), (0.2, 0.0), (0.0, 0.42)]
        part(f"{name}Ponta", move(bm_prism(tip, 0.1), z=length / 2 - 0.05), head, bevel=0.02)
        for k, side in enumerate((-1, 1)):
            vane = [(0.0, 0.0), (side * 0.26, -0.12), (side * 0.26, 0.38), (0.0, 0.5)]
            part(f"{name}Pena{k}", move(bm_prism(vane, 0.05), z=-length / 2 + 0.02), fletch)


# ------------------------------------------------------------------ Guerreiro


def icon_laminas():
    """Tempestade de Lâminas: três cortes em lua crescente cruzados e a espada no meio."""
    crescent(1.05, 0.2, 150, 25, "carmesim", "Corte0", y=0.2)
    crescent(0.95, 0.18, 140, 145, "laranja", "Corte1", y=0.25)
    crescent(0.8, 0.16, 130, 265, "dourado", "Corte2", y=0.3)
    small_sword("Espada", s=0.85, tilt=35)
    return "frente_leve"


def icon_bastiao():
    """Bastião Dourado: escudo de ouro envolto em chama amarela translúcida."""
    for i, (x, h, w, ang) in enumerate(((-0.95, 1.7, 0.7, 18), (0.95, 1.7, 0.7, -18), (0.0, 2.1, 0.9, 0),
                                        (-0.55, 2.0, 0.6, 8), (0.55, 2.0, 0.6, -8))):
        f = rotate(flame(h, w), "Y", ang)
        part(f"Chama{i}", move(f, x=x, y=0.35, z=-1.0), "chama_amarela" if i % 2 == 0 else "laranja")
    shape = [(-0.75, 0.8), (0.75, 0.8), (0.75, 0.18), (0.52, -0.4), (0.0, -0.9), (-0.52, -0.4), (-0.75, 0.18)]
    part("Borda", move(bm_prism([(x * 1.14, z * 1.1 + 0.02) for x, z in shape], 0.22), y=0.05), "dourado_escuro",
         bevel=0.04)
    part("Escudo", bm_prism(shape, 0.3), "dourado", bevel=0.06)
    part("Leao", move(bm_prism(star_points(0.36, 0.17, n=5), 0.12), y=-0.18, z=0.02), "branco", bevel=0.02)
    return "frente_leve"


def icon_investida():
    """Investida Rubra: espada em avanço com um raio vermelho atrás."""
    bolt = [(0.1, 1.0), (0.62, 1.0), (0.22, 0.2), (0.58, 0.2), (-0.28, -1.05), (-0.02, -0.1), (-0.42, -0.1)]
    with placed(place(x=-0.1, y=0.35, ry=-62, s=1.15)):  # raio deitado, correndo na direção do avanço
        part("Raio", bm_prism(bolt, 0.22), "rubi", bevel=0.04)
    small_sword("Espada", color_blade="aco", tilt=58, s=1.0, x=0.1, z=0.05)
    for i, z in enumerate((0.45, 0.0, -0.45)):
        line = rotate(bm_cylinder(0.05, 0.55 - 0.1 * i, n=6), "Y", 90)
        part(f"Risco{i}", move(line, x=-1.1, y=0.1, z=z - 0.15), "carmesim")
    return "frente_leve"


def icon_juizo():
    """Juízo do Dragão: a Espada Colossal fincada num chão rachado, com raios de luz."""
    with placed(place(z=-1.05, rz=90, s=0.075)):  # de frente: a largura da lâmina na tela
        EC.build()
    part("Chao", move(scale(bm_cylinder(1.1, 0.18, n=16), 1.0, 0.45, 1.0), z=-1.15), "pergaminho_escuro", bevel=0.04)
    for i, ang in enumerate((-60, -25, 25, 60)):
        ray = rotate(move(bm_cube(0.08, 0.06, 0.7), z=0.35), "Y", ang)
        part(f"Luz{i}", move(ray, y=-0.15, z=-1.0), "dourado")
    return "frente_leve"


# ------------------------------------------------------------------ Mago


def icon_feixe():
    """Feixe de Mana: orbe roxo disparando um feixe com anéis."""
    part("Feixe", move(rotate(bm_cylinder(0.2, 2.0, n=10), "Y", 90), x=0.55, z=0.0), "lilas")
    part("Miolo", move(rotate(bm_cylinder(0.09, 2.05, n=8), "Y", 90), x=0.55, y=-0.12), "branco")
    for i, x in enumerate((0.35, 0.95)):
        ring = rotate(bm_torus(0.36 - 0.06 * i, 0.06, n_major=16, n_minor=4), "Y", 90)
        part(f"Anel{i}", move(ring, x=x), "azul")
    part("Orbe", move(bm_ico(0.62, 2), x=-0.75), "mana_escuro")
    part("Brilho", move(bm_sphere(0.12, 8, 6), x=-0.95, y=-0.55, z=0.22), "branco")
    return "frente_leve"


def icon_correntes():
    """Correntes de Mana: corrente de elos mágicos fazendo uma volta, com a runa no meio."""
    n = 9
    for i in range(n):
        a = math.radians(200 - i * 250 / (n - 1))
        x, z = math.cos(a) * 0.95, math.sin(a) * 0.95
        tangent = math.degrees(a) + 90
        link = scale(bm_torus(0.2, 0.06, n_major=12, n_minor=4), 1.6, 1.0, 1.0)  # elo comprido em x
        if i % 2 == 0:
            link = rotate(link, "X", 90)  # de frente para a câmera; os ímpares ficam de lado (vistos de perfil)
        link = rotate(link, "Y", -tangent)
        part(f"Elo{i}", move(link, x=x, z=z), "azul" if i % 2 == 0 else "lilas")
    part("Runa", move(bm_prism(star_points(0.42, 0.18, n=4), 0.12), y=0.05), "mana_escuro", bevel=0.03)
    return "frente_leve"


def icon_protecao():
    """Proteção Mágica: bolha de escudo com a runa hexagonal."""
    hexagon = [(math.cos(math.radians(30 + 60 * i)) * 0.78, math.sin(math.radians(30 + 60 * i)) * 0.78)
               for i in range(6)]
    part("Hexagono", bm_prism(hexagon, 0.26), "azul", bevel=0.06)
    part("Runa", move(bm_prism(star_points(0.42, 0.2, n=6), 0.12), y=-0.16), "lilas", bevel=0.03)
    part("Bolha", move(rotate(bm_torus(1.12, 0.1, n_major=24, n_minor=4), "X", 90), y=0.1), "ciano")
    for i in range(3):
        a = math.radians(120 * i + 50)
        part(f"Faisca{i}", move(bm_prism(star_points(0.16, 0.06, n=4), 0.08), x=math.cos(a) * 1.15,
                                 z=math.sin(a) * 1.15, y=-0.1), "branco")
    return "frente_leve"


def icon_explosao():
    """Explosão Etérea: estrela de oito pontas em três camadas e o miolo branco."""
    part("Fora", rotate(bm_prism(star_points(1.15, 0.55, n=8), 0.2), "Y", 22.5), "mana_escuro", bevel=0.03)
    part("Meio", move(bm_prism(star_points(0.85, 0.42, n=8), 0.2), y=-0.14), "lilas", bevel=0.03)
    part("Dentro", move(bm_ico(0.38, 2), y=-0.25), "branco")
    part("Anel", move(rotate(bm_torus(0.62, 0.05, n_major=20, n_minor=4), "X", 90), y=-0.2), "azul")
    return "frente_leve"


# ------------------------------------------------------------------ Arqueiro


def icon_perfurante():
    """Flecha Perfurante: flecha em chamas atravessando."""
    tilt = 50
    a = math.radians(tilt)
    dx, dz = math.sin(a), math.cos(a)  # para onde a flecha aponta (cima e direita)
    for i, (d, h) in enumerate(((0.55, 1.0), (0.05, 0.85), (-0.42, 0.7))):
        fire(f"Chama{i}", dx * d, dz * d, tilt + 180, h, 0.55, "brasa" if i % 2 == 0 else "laranja")
    arrow("Flecha", length=2.3, s=1.0, ry=tilt, y=-0.05)
    return "frente_leve"


def icon_chuva():
    """Chuva de Flechas: flechas caindo num círculo no chão."""
    part("Circulo", move(scale(bm_torus(1.0, 0.09, n_major=24, n_minor=4), 1.0, 0.45, 1.0), z=-0.95), "dourado")
    for i, (x, z, s) in enumerate(((-0.55, 0.1, 0.8), (0.1, 0.35, 0.9), (0.65, 0.0, 0.8))):
        arrow(f"Flecha{i}", length=1.6, s=s, x=x, z=z, rx=0, ry=180 + 12)
    return "frente_leve"


def icon_veloz():
    """Flecha Veloz: flecha disparada com a aura verde e azul atrás."""
    for i, (x, z, h, c) in enumerate(((0.2, 0.18, 1.1, "chama_verde"), (-0.15, -0.18, 1.0, "chama_azul"),
                                      (-0.55, 0.05, 0.8, "chama_verde"))):
        fire(f"Aura{i}", x, z, -90, h, 0.6, c, inner="branco" if c == "chama_azul" else "ciano")
    arrow("Flecha", length=2.2, head="aco", fletch="chama_azul", ry=90)
    for i, z in enumerate((0.4, -0.4)):
        line = rotate(bm_cylinder(0.045, 0.6, n=6), "Y", 90)
        part(f"Risco{i}", move(line, x=-1.0, y=0.1, z=z), "ciano")
    return "frente_leve"


def icon_icaro():
    """Flecha de Ícaro: asas abertas e a flecha gigante de luz entre elas."""
    for side in (-1, 1):
        for i, (ang, ln) in enumerate(((20, 1.25), (45, 1.1), (70, 0.9))):
            f = feather(ln, 0.28)
            f = rotate(f, "Y", side * ang)
            part(f"Pena{side}{i}", move(f, x=side * 0.25, y=0.2, z=-0.25), "marfim" if i != 1 else "dourado",
                 bevel=0.02)
    arrow("Flecha", length=2.4, head="ciano", shaft="dourado", fletch="ciano", s=1.0)
    return "frente_leve"


# ------------------------------------------------------------------ armas (os modelos do jogo)


def weapon(build, tilt=-40):
    def make():
        with placed(place(ry=tilt) @ STAND):
            build("Osso", "Raro")
        return "frente_leve"

    return make


ICONS = {
    "Laminas": icon_laminas,
    "Bastiao": icon_bastiao,
    "Investida": icon_investida,
    "Juizo": icon_juizo,
    "Feixe": icon_feixe,
    "Correntes": icon_correntes,
    "Protecao": icon_protecao,
    "Explosao": icon_explosao,
    "Perfurante": icon_perfurante,
    "Chuva": icon_chuva,
    "Veloz": icon_veloz,
    "Icaro": icon_icaro,
    "Espada": weapon(E.espada),
    "EspadaLonga": weapon(E.espada_longa),
    "Orbe": weapon(E.orbe, tilt=0),
    "Cajado": weapon(E.cajado, tilt=-30),
    "Arco": weapon(E.arco, tilt=0),
    "Besta": weapon(E.besta, tilt=0),
}


def render(name, out_dir):
    I.reset_scene()
    I.MATERIALS.clear()
    view = ICONS[name]()
    I.add_lights()
    I.add_camera(view)
    scene = bpy.context.scene
    scene.render.filepath = os.path.join(out_dir, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("ICONE", name, scene.render.filepath)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    out_dir = os.path.abspath(args[0] if args else "icones")
    names = args[1:] or list(ICONS)
    os.makedirs(out_dir, exist_ok=True)
    I.setup_render()
    for icon_name in names:
        render(icon_name, out_dir)
