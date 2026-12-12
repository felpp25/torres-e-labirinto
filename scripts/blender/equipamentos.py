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
import math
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
I.VIEWS["bota"] = I.Vector((0.75, 1.0, 0.36))  # bota direita vestida: de frente (+y) e de fora (+x)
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
        "Couro": "couro",
        "Sola": "couro_escuro",
        "Dobra": "couro_claro",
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
        "Couro": "tecido",
        "Sola": "tecido_escuro",
        "Dobra": "prata",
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
    """Peça com papel (a cor vem do tema; no GLB, as peças do mesmo papel viram uma malha só) e, nas formas de várias
    peças do jogo (botas), a peça em que ela entra (bloco `on`)."""
    ob = part(name, bm, c[role], bevel=bevel)
    ob["papel"] = role
    if PIECE[-1]:
        ob["peca"] = PIECE[-1]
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


# ------------------------------------------------------------------ botas (peças VESTIDAS, padrão do encaixe universal)
#
# Modeladas já no corpo, na bota DIREITA (a esquerda é a direita espelhada), em volta do pé de referência: o direito
# do avatar do designer (R15, escalas 1; medido no Play em 12/12). Eixos: x = direita do personagem, y = FRENTE,
# z = cima; origem = o tornozelo (a junta do pé com a canela). Cada bota são duas peças do jogo (shared/GearFit):
#   Bota = o pé (substitui o pé do avatar; presa no tornozelo; cresce por eixo: largura da canela, altura do tornozelo
#          até o chão e comprimento do pé, para a sola ficar sempre no chão);
#   Cano = em volta da canela (presa no eixo da canela, na altura do tornozelo; cresce com a grossura da canela).
# O cano desce por dentro da bota e a bota sobe por dentro do cano: o tornozelo gira sem abrir fresta.
GROUND = -0.3466  # sola = fundo da caixa do pé (0,0327 + 0,6279 / 2 abaixo do tornozelo)
AXIS = (-0.0023, 0.0713)  # eixo da canela (meio da caixa da perna) na altura do tornozelo: x, y
FOOT_X = 0.0046  # meio da caixa do pé em x
HEEL, TOE = -0.366, 0.877  # caixa do pé, de trás para a frente
KNEE = 0.688  # joelho acima do tornozelo (o cano fica abaixo)
SHIN = (0.46, 0.49)  # raio do cano em x e em y (a canela de referência: caixa 0,742 × 0,821)


SQUIRCLE = 4  # expoente do oval do cano: 2 = elipse; 4 = quase quadrado (cobre a canela "quadrada" dos avatares em
# bloco: com a elipse, as quinas da canela furavam o cano)


def squircle(t):
    return math.copysign(abs(t) ** (2 / SQUIRCLE), t)


def tube(rx, ry, z0, z1, n=16, flare=1.0, caps=True):
    """Cano oval (superelipse) em volta do eixo da canela, de z0 a z1 (`flare` = raio em cima ÷ raio embaixo)."""
    bm = bm_cylinder(1.0, z1 - z0, n=n, r2=flare, caps=caps)
    for v in bm.verts:
        r = math.hypot(v.co.x, v.co.y)
        if r > 1e-6:
            v.co.x, v.co.y = r * rx * squircle(v.co.x / r), r * ry * squircle(v.co.y / r)
    return move(bm, x=AXIS[0], y=AXIS[1], z=(z0 + z1) / 2)


def on_shin(angle, z, out=0.0):
    """Ponto na superfície do cano (ângulo em graus: 0 = fora (+x), 90 = frente), `out` studs para fora."""
    rx, ry = SHIN
    a = math.radians(angle)
    return AXIS[0] + (rx + out) * squircle(math.cos(a)), AXIS[1] + (ry + out) * squircle(math.sin(a)), z


def boot_foot(c, top=0.08, toe=-0.06, width=0.9, sole=0.1, sole_role="Sola", ankle=True):
    """O pé da bota: sola, gáspea (o topo desce do calcanhar para o bico) e o tornozelo redondo, que sobe por dentro
    do cano."""
    y0, y1 = HEEL - 0.05, TOE + 0.05
    z0 = GROUND + sole * 0.7
    upper = bm_cube(width, y1 - y0, top - z0)
    for v in upper.verts:
        if v.co.y > 0 and v.co.z > 0:
            v.co.z -= top - toe
    rpart("Couro", "Gaspea", move(upper, x=FOOT_X, y=(y0 + y1) / 2, z=(z0 + top) / 2), c, bevel=0.16)
    if ankle:
        rx, ry = SHIN[0] - 0.03, SHIN[1] - 0.03
        rpart("Couro", "Tornozelo", tube(rx, ry, z0 + 0.05, 0.12), c, bevel=0.03)
    slab = bm_cube(width + 0.08, y1 - y0 + 0.08, sole)
    rpart(sole_role, "Sola", move(slab, x=FOOT_X, y=(y0 + y1) / 2 + 0.01, z=GROUND + sole / 2), c, bevel=0.04)
    return y0, y1


def stone(c, rarity, x, y, z, flat="y", size=0.11):
    k = RARE_STONE_SCALE if rarity == "Raro" else 1
    s = {"x": (0.6, 1, 1.25), "y": (1, 0.6, 1.25)}[flat]
    rpart("Pedra", "Pedra", move(scale(bm_ico(size * k, 1), *s), x=x, y=y, z=z), c)


def stud(c, name, x, y, z, angle):
    """Tacha que aponta para `angle` (graus no plano do chão: 0 = fora (+x), 90 = frente): placa de osso (Torre 1) ou
    lasca de cristal inclinada para cima (Torre 2)."""
    if c["forma"] == "lasca":
        shard = rotate(rotate(scale(bm_ico(0.1, 1), 1.6, 0.7, 0.7), "Y", -30), "Z", angle)
        rpart("Nos", name, move(shard, x=x, y=y, z=z), c)
    else:
        knob = rotate(bm_cube(0.17, 0.14, 0.15), "Z", angle)
        rpart("Nos", name, move(knob, x=x, y=y, z=z), c, bevel=0.05)


def instep(y, top, toe):
    """Altura do topo da gáspea em `y` (ela desce do calcanhar para o bico)."""
    y0, y1 = HEEL - 0.05, TOE + 0.05
    return top - (top - toe) * (y - y0) / (y1 - y0)


def botas_combatente_a(mark, rarity):
    """A: o ícone "Botas" vestido. Couro com dobra clara em cima, faixa no meio do cano com a pedra na frente."""
    c = theme(mark, rarity)
    with on("Bota"):
        boot_foot(c)
    with on("Cano"):
        rpart("Couro", "Cano", tube(*SHIN, -0.24, 0.42, flare=1.06), c, bevel=0.03)
        rpart("Dobra", "Dobra", tube(SHIN[0] + 0.09, SHIN[1] + 0.09, 0.36, 0.6, flare=1.08), c, bevel=0.06)
        rpart("Faixa", "Faixa", tube(SHIN[0] + 0.055, SHIN[1] + 0.055, 0.02, 0.14), c)
        stone(c, rarity, *on_shin(90, 0.08, out=0.07))
    return "bota"


def botas_combatente_b(mark, rarity):
    """B: botas de luta: cano baixo amarrado com tiras cruzadas, caneleira de osso na frente com a pedra."""
    c = theme(mark, rarity)
    with on("Bota"):
        boot_foot(c, top=0.04, toe=-0.08)
        for i, y in enumerate((0.3, 0.56)):  # tiras cruzadas por cima do peito do pé
            band = rotate(rotate(bm_cube(0.78, 0.11, 0.07), "X", -5), "Z", 14 if i else -14)
            rpart("Tiras", f"TiraPe{i}", move(band, x=FOOT_X, y=y, z=instep(y, 0.04, -0.08) - 0.03), c, bevel=0.025)
    with on("Cano"):
        rpart("Couro", "Cano", tube(*SHIN, -0.24, 0.38, flare=1.04), c, bevel=0.03)
        for i, z in enumerate((-0.04, 0.12, 0.28)):
            wrap = rotate(tube(SHIN[0] + 0.03, SHIN[1] + 0.03, -0.045, 0.045), "X", 8 if i % 2 else -8)
            wrap = move(wrap, z=z)
            rpart("Tiras", f"Tira{i}", wrap, c)
        rpart("Faixa", "Borda", tube(SHIN[0] + 0.04, SHIN[1] + 0.04, 0.36, 0.44, flare=1.02), c)
        plate = rotate(bm_cube(0.42, 0.12, 0.56), "X", -6)
        px, py, _ = on_shin(90, 0.0, out=0.06)
        rpart("Placa", "Caneleira", move(plate, x=px, y=py, z=0.12), c, bevel=0.07)
        stone(c, rarity, px, py + 0.08, 0.2)
    return "bota"


def botas_guardiao_a(mark, rarity):
    """A: grevas. Bota de couro com uma greva grande de osso cobrindo a canela, tachas dos lados, biqueira de osso."""
    c = theme(mark, rarity)
    with on("Bota"):
        _, y1 = boot_foot(c, sole=0.13)
        cap = bm_cube(0.96, 0.36, 0.26)
        rpart("Placa", "Biqueira", move(cap, x=FOOT_X, y=y1 - 0.14, z=GROUND + 0.24), c, bevel=0.1)
    with on("Cano"):
        rpart("Couro", "Cano", tube(*SHIN, -0.24, 0.5, flare=1.05), c, bevel=0.03)
        rpart("Faixa", "Borda", tube(SHIN[0] + 0.05, SHIN[1] + 0.05, 0.46, 0.56, flare=1.02), c)
        shield = I.bm_prism([(-0.36, -0.2), (0.36, -0.2), (0.4, 0.42), (0.0, 0.66), (-0.4, 0.42)], 0.12)
        px, py, _ = on_shin(90, 0.0, out=0.08)
        rpart("Placa", "Greva", move(rotate(shield, "X", -5), x=px, y=py, z=0.0), c, bevel=0.05)
        for i, z in enumerate((-0.08, 0.36)):  # tachas nos cantos da greva, apontando para a frente e para fora
            for s in (-1, 1):
                stud(c, f"Tacha{i}{s}", px + s * 0.25, py + 0.08 + z * 0.09, z, 90 - s * 35)
        stone(c, rarity, px, py + 0.09, 0.22, size=0.13)
    return "bota"


def botas_guardiao_b(mark, rarity):
    """B: cano de anéis de osso empilhados (cada um mais largo), espinhos do lado de fora, aro em cima."""
    c = theme(mark, rarity)
    with on("Bota"):
        _, y1 = boot_foot(c, sole=0.13)
        for i in range(2):  # biqueira de duas placas
            cap = bm_cube(0.92 - i * 0.14, 0.22, 0.22 - i * 0.04)
            rpart("Placa", f"Biqueira{i}", move(cap, x=FOOT_X, y=y1 - 0.08 - i * 0.2, z=GROUND + 0.2 + i * 0.06), c,
                  bevel=0.08)
        heel = bm_cube(0.7, 0.16, 0.3)
        rpart("Placa", "Calcanhar", move(heel, x=FOOT_X, y=HEEL - 0.08, z=GROUND + 0.28), c, bevel=0.06)
    with on("Cano"):
        rpart("Couro", "Cano", tube(*SHIN, -0.24, 0.46), c, bevel=0.03)
        for i in range(3):
            z0 = -0.16 + i * 0.2
            grow = 0.05 + i * 0.025
            ring = tube(SHIN[0] + grow, SHIN[1] + grow, z0, z0 + 0.17, flare=1.06)
            rpart("Placa", f"Anel{i}", ring, c, bevel=0.05)
        rpart("Metal", "Aro", tube(SHIN[0] + 0.13, SHIN[1] + 0.13, 0.43, 0.53), c, bevel=0.03)
        for i, z in enumerate((-0.07, 0.13, 0.33)):
            sx, sy, _ = on_shin(0, z, out=0.07 + i * 0.025)
            stud(c, f"Espinho{i}", sx, sy, z, 0)
        stone(c, rarity, *on_shin(90, 0.14, out=0.1), size=0.12)
    return "bota"


# Peça do jogo em que cada parte do modelo entra (GearFit: categoria). Fora de um bloco `on`, a parte não tem peça.
PIECE = [None]


class on:
    def __init__(self, piece):
        self.piece = piece

    def __enter__(self):
        PIECE.append(self.piece)

    def __exit__(self, *exc):
        PIECE.pop()


# Ponto de encaixe de cada peça das botas, no espaço da bota direita (as malhas sobem relativas a ele).
ANCHORS = {"Bota": (0.0, 0.0, 0.0), "Cano": (AXIS[0], AXIS[1], 0.0)}

BOOTS = {
    "BotasCombatenteA": botas_combatente_a,
    "BotasCombatenteB": botas_combatente_b,
    "BotasGuardiaoA": botas_guardiao_a,
    "BotasGuardiaoB": botas_guardiao_b,
}

# nome -> (modelo, marca, raridade)
MODELS = {}
for _mark in THEMES:
    for _rarity in ("Comum", "Raro"):
        MODELS[f"Luvas_{_mark}_{_rarity}"] = (luvas, _mark, _rarity)
        MODELS[f"Soco_{_mark}_{_rarity}"] = (soco, _mark, _rarity)
        for _name, _build in BOOTS.items():
            MODELS[f"{_name}_{_mark}_{_rarity}"] = (_build, _mark, _rarity)


def render(name, out_dir):
    I.reset_scene()
    I.MATERIALS.clear()
    build, mark, rarity = MODELS[name]
    view = build(mark, rarity)
    if view == "bota":  # a canela saindo do cano (só na prévia)
        leg = tube(SHIN[0] - 0.08, SHIN[1] - 0.08, 0.3, KNEE + 0.25, caps=True)
        part("Perna", leg, "pele")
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
    """Monta a forma e devolve um bmesh por (peça do jogo, papel) (chanfros aplicados), em coordenadas do Blender. Nas
    formas de várias peças (botas), cada peça sai relativa ao ponto de encaixe dela (ANCHORS); a peça é None nas
    outras."""
    I.reset_scene()
    I.MATERIALS.clear()
    build(mark, rarity)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    groups = {}
    for ob in I.PARTS:
        groups.setdefault((ob.get("peca"), ob["papel"]), []).append(ob)
    out = {}
    for (piece, role), objects in groups.items():
        bm = bmesh.new()
        for ob in objects:
            me = bpy.data.meshes.new_from_object(ob.evaluated_get(depsgraph))
            me.transform(ob.matrix_world)
            bm.from_mesh(me)
            bpy.data.meshes.remove(me)
        if piece:
            ax, ay, az = ANCHORS[piece]
            bmesh.ops.translate(bm, vec=(-ax, -ay, -az), verts=bm.verts)
        if mirror:
            bmesh.ops.scale(bm, vec=(-1, 1, 1), verts=bm.verts)
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        out[(piece, role)] = bm
    return out


def all_meshes():
    """Nome da malha no GLB -> bmesh. Luvas e soco: <forma>_<papel> (+ <forma>_PedraRaro). Botas, já vestidas:
    <Forma>_<Marca>_<Peça>_<Lado>_<papel> (+ ..._PedraRaro na peça que tem a pedra); a esquerda (E) é a direita
    espelhada."""
    meshes = {}
    for shape, (build, mark, mirror) in SHAPES.items():
        for (_, role), bm in role_meshes(build, mark, "Comum", mirror).items():
            meshes[f"{shape}_{role}"] = bm
        meshes[f"{shape}_PedraRaro"] = role_meshes(build, mark, "Raro", mirror)[(None, "Pedra")]
    for shape, build in BOOTS.items():
        for mark in THEMES:
            for side in ("E", "D"):
                mirror = side == "E"
                for (piece, role), bm in role_meshes(build, mark, "Comum", mirror).items():
                    meshes[f"{shape}_{mark}_{piece}_{side}_{role}"] = bm
                for (piece, role), bm in role_meshes(build, mark, "Raro", mirror).items():
                    if role == "Pedra":
                        meshes[f"{shape}_{mark}_{piece}_{side}_PedraRaro"] = bm
                    else:
                        bm.free()
    return meshes


def export_glb(path):
    """Uma malha por papel de cada forma (ver all_meshes) + o .json com a caixa de cada uma (centro no glTF)."""
    meshes = all_meshes()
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
