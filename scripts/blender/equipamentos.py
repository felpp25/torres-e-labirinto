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


def pointing(bm, direction):
    """Gira uma malha comprida em Z para apontar para `direction` (x, y, z)."""
    quat = I.Vector((0, 0, 1)).rotation_difference(I.Vector(direction).normalized())
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=quat.to_matrix(), verts=bm.verts)
    return bm


def spike(c, name, x, y, z, direction, length=0.3, width=0.09, role="Nos"):
    """Espinho de osso (Torre 1) ou lasca de cristal (Torre 2) que nasce em (x, y, z) e aponta para `direction`."""
    if c["forma"] == "lasca":
        bm = scale(bm_ico(width * 1.25, 1), 0.75, 0.75, length / (width * 1.25) / 2)
        bm = move(pointing(bm, direction), *(I.Vector(direction).normalized() * length * 0.42))
    else:
        bm = move(bm_cylinder(width, length, n=8, r2=0.012), z=length / 2)
        bm = pointing(bm, direction)
    rpart(role, name, move(bm, x=x, y=y, z=z), c)


# ------------------------------------------------------------------ armas do Lutador (VESTIDAS, punho FECHADO)
#
# Direção escolhida pelo designer em 12/12 (folha de referências: "manopla mágica" e "soco grosso"): o punho fica SEMPRE
# fechado, como num soco (ajuda as animações de golpe). As duas armas substituem a mão do avatar por um punho fechado.
# Modeladas já vestidas na mão DIREITA do avatar de referência (a esquerda é a direita espelhada), como as botas. Eixos:
# x = direita do personagem (o dorso da mão, para fora), y = FRENTE (o polegar), z = cima; origem = o pulso
# (RightWristRigAttachment). O braço parado fica pendurado: os nós dos dedos ficam EMBAIXO (no soco o braço estica e
# eles vão para a frente). Duas peças do jogo por mão (shared/GearFit):
#   Luva   = o punho fechado (substitui a mão; presa no pulso; cresce com a grossura do antebraço);
#   Bracal = o que veste o antebraço (presa no eixo dele, na altura do pulso; cresce por eixo, como o cano da bota):
#            quando o pulso dobra, o braçal fica com o antebraço e o punho gira com a mão.
# Avatar de referência (medido no Studio em 12/12), relativo ao pulso: o meio da mão aberta fica em (0,044; 0,124;
# -0,233) e o antebraço (caixa 0,812 × 1,160 × 0,902) tem o eixo em x = -0,068, y = -0,204 (a mão fica à frente dele).
FOREARM = (-0.0683, -0.2041)  # eixo do antebraço na altura do pulso: x, y
FIST_XY = (0.0, -0.02)  # meio do punho fechado em x, y (entre a mão e o antebraço: nos avatares comuns os dois se alinham)
FIST_TOP = 0.02  # topo do punho (logo acima do pulso, dentro do braçal)
FINGERS_Y = (0.315, 0.105, -0.105, -0.315)  # indicador (na frente) ... mindinho (atrás)
FINGER_DROP = (0.0, -0.03, 0.0, 0.05)  # o médio desce um pouco e o mindinho sobe: a curva do punho


def fist_place(size):
    """Transformação do espaço do punho (meio na origem, meia altura 0,4) para o vestido, no tamanho `size`."""
    return I.place(FIST_XY[0], FIST_XY[1], FIST_TOP - 0.4 * size, s=size)


def fist(c, role="Luva"):
    """Punho fechado, no espaço do punho (meio na origem): dorso para fora (+x), dedos dobrados embaixo e do lado de
    dentro (a palma, -x), polegar na frente cruzando o indicador."""
    rpart(role, "Mao", move(bm_cube(0.74, 0.86, 0.56), x=0.02, z=0.12), c, bevel=0.15)
    for i, y in enumerate(FINGERS_Y):
        drop = FINGER_DROP[i]
        rpart(role, f"Dedo{i}", move(bm_cube(0.62, 0.185, 0.3), x=0.07, y=y, z=-0.22 + drop), c, bevel=0.085)
        rpart(role, f"Ponta{i}", move(bm_cube(0.26, 0.185, 0.36), x=-0.27, y=y, z=-0.06 + drop), c, bevel=0.085)
    thumb = rotate(bm_cube(0.52, 0.24, 0.25), "Y", -18)
    rpart(role, "Polegar", move(thumb, x=-0.1, y=0.43, z=-0.07), c, bevel=0.09)


def back_shield(c, x, points, depth=0.09, role="Placa", name="Placa"):
    """Placa no dorso da mão: `points` = contorno (y, z) visto de fora."""
    plate = rotate(I.bm_prism(points, depth), "Z", 90)
    rpart(role, name, move(plate, x=x), c, bevel=0.03)


def tube_at(axis, rx, ry, z0, z1, n=16, flare=1.0, caps=True):
    """Tubo oval (superelipse) vertical em volta de `axis` (x, y), de z0 a z1."""
    bm = bm_cylinder(1.0, z1 - z0, n=n, r2=flare, caps=caps)
    for v in bm.verts:
        r = math.hypot(v.co.x, v.co.y)
        if r > 1e-6:
            v.co.x, v.co.y = r * rx * squircle(v.co.x / r), r * ry * squircle(v.co.y / r)
    return move(bm, x=axis[0], y=axis[1], z=(z0 + z1) / 2)


def on_tube(axis, rx, ry, angle, z, out=0.0):
    """Ponto na superfície de um tubo oval (ângulo em graus: 0 = fora (+x), 90 = frente), `out` studs para fora."""
    a = math.radians(angle)
    return axis[0] + (rx + out) * squircle(math.cos(a)), axis[1] + (ry + out) * squircle(math.sin(a)), z


# O braçal cobre a caixa do antebraço (meia caixa 0,406 × 0,451) com folga: superelipse 0,5 × 0,55.
CUFF = (0.5, 0.55)


def wrist_collar(c, size):
    """Gola do pulso (peça Luva): fecha a fresta entre o punho e o braçal quando o pulso dobra."""
    rpart("Punho", "Pulso", tube_at((0.0, -0.1), 0.44 * size / 1.3, 0.47 * size / 1.3, -0.12, 0.1), c, bevel=0.03)


def manopla_a(mark, rarity):
    """Manopla de placas: punho de couro (tecido na Torre 2), escudo no dorso com a pedra, um nó de osso (lasca de
    cristal) em cada dedo e braçal de couro escuro com bordas de osso (prata)."""
    c = theme(mark, rarity)
    size = 1.3
    with on("Luva"):
        with I.placed(fist_place(size)):
            fist(c)
            back_shield(c, 0.43, [(-0.34, 0.38), (0.34, 0.38), (0.4, 0.02), (0.0, -0.2), (-0.4, 0.02)])
            for i, y in enumerate(FINGERS_Y):
                z = -0.31 + FINGER_DROP[i]
                if c["forma"] == "lasca":
                    spike(c, f"No{i}", 0.3, y, z, (1, 0, -0.9), length=0.3, width=0.085)
                else:
                    plate = rotate(bm_cube(0.12, 0.19, 0.25), "Y", 45)
                    rpart("Nos", f"No{i}", move(plate, x=0.35, y=y, z=z), c, bevel=0.04)
            stone(c, rarity, 0.5, 0.0, 0.12, flat="x", size=0.15)
        wrist_collar(c, size)
    with on("Bracal"):
        rx, ry = CUFF
        rpart("Punho", "Bracal", tube_at(FOREARM, rx, ry, -0.1, 0.42, flare=1.08), c, bevel=0.03)
        rpart("Faixa", "Borda", tube_at(FOREARM, rx + 0.04, ry + 0.04, -0.13, -0.03), c)
        rpart("Faixa", "BordaAlta", tube_at(FOREARM, rx * 1.08 + 0.04, ry * 1.08 + 0.04, 0.35, 0.45), c)
        px, py, _ = on_tube(FOREARM, rx * 1.04, ry * 1.04, 0, 0.0, out=0.02)
        back_shield(c, px, [(py - 0.19, 0.3), (py + 0.19, 0.3), (py + 0.19, 0.06), (py, -0.05), (py - 0.19, 0.06)],
                    depth=0.07)
    return "mao"


def manopla_b(mark, rarity):
    """Manopla rúnica: punho maior e mais redondo, uma barra nos nós dos dedos com espinhos de osso (lascas de cristal),
    pedra grande num aro no dorso e braçal em sino com espinhos (lascas) na borda de cima, do lado de fora."""
    c = theme(mark, rarity)
    size = 1.42
    with on("Luva"):
        with I.placed(fist_place(size)):
            fist(c)
            disc = rotate(bm_cylinder(0.34, 0.08, n=14), "Y", 90)
            rpart("Placa", "Placa", move(scale(disc, 1, 1, 1.05), x=0.42, z=0.1), c, bevel=0.03)
            ring = rotate(bm_torus(0.2, 0.05, n_major=14, n_minor=5), "Y", 90)
            rpart("Faixa", "Aro", move(ring, x=0.47, z=0.1), c)
            stone(c, rarity, 0.51, 0.0, 0.1, flat="x", size=0.18)
            bar = rotate(bm_cube(0.16, 0.9, 0.24), "Y", 45)
            rpart("Placa", "Barra", move(bar, x=0.33, z=-0.33), c, bevel=0.05)
            for i, y in enumerate((-0.21, 0.0, 0.21)):
                spike(c, f"Espinho{i}", 0.37, y, -0.38, (1, 0, -1.1), length=0.3, width=0.08)
        wrist_collar(c, size)
    with on("Bracal"):
        rx, ry = CUFF
        rpart("Punho", "Bracal", tube_at(FOREARM, rx, ry, -0.12, 0.48, flare=1.26), c, bevel=0.03)
        rpart("Faixa", "Borda", tube_at(FOREARM, rx + 0.04, ry + 0.04, -0.15, -0.05), c)
        rpart("Faixa", "BordaAlta", tube_at(FOREARM, rx * 1.26 + 0.04, ry * 1.26 + 0.04, 0.42, 0.53), c)
        for i, angle in enumerate((-45, 0, 45)):
            x, y, z = on_tube(FOREARM, rx * 1.26, ry * 1.26, angle, 0.47)
            a = math.radians(angle)
            spike(c, f"Espinho{i}", x, y, z, (math.cos(a) * 0.55, math.sin(a) * 0.55, 1), length=0.3, width=0.075)
    return "mao"


def wraps(c, z0=-0.1, z1=0.4):
    """Ataduras no antebraço (peça Bracal): tubo de faixa com três tiras."""
    rx, ry = 0.49, 0.54
    rpart("Luva", "Atadura", tube_at(FOREARM, rx, ry, z0, z1, flare=1.04), c, bevel=0.02)
    for i in range(3):
        z = z0 + 0.06 + i * (z1 - z0 - 0.1) / 2
        rpart("Tiras", f"Tira{i}", tube_at(FOREARM, rx + 0.025, ry + 0.025, z - 0.035, z + 0.035), c)


def wrapped_fist(c):
    """Punho enfaixado: o punho e duas tiras em volta da mão."""
    fist(c)
    for i, z in enumerate((0.04, 0.27)):
        rpart("Tiras", f"TiraMao{i}", move(bm_cube(0.78, 0.9, 0.07), x=0.02, z=z), c, bevel=0.03)


SOCO_SIZE = 1.22


def soco_a(mark, rarity):
    """Soco de anéis: punho enfaixado com um soco inglês GROSSO: um anel em cada dedo, junto dos nós (de fora se veem os
    quatro anéis em fila), barra na face do golpe com tachas de osso (lascas de cristal) e a pedra na ponta de fora."""
    c = theme(mark, rarity)
    with on("Luva"):
        with I.placed(fist_place(SOCO_SIZE)):
            wrapped_fist(c)
            for i, y in enumerate(FINGERS_Y):
                ring = scale(rotate(bm_torus(0.15, 0.075, n_major=14, n_minor=6), "Y", 90), 1, 1, 1.22)
                rpart("Metal", f"Anel{i}", move(ring, x=0.29, y=y, z=-0.22 + FINGER_DROP[i]), c)
            rpart("Metal", "Barra", move(bm_cube(0.32, 1.0, 0.15), x=0.22, z=-0.47), c, bevel=0.06)
            for i, y in enumerate(FINGERS_Y):
                if c["forma"] == "lasca":
                    spike(c, f"Tacha{i}", 0.24, y, -0.52, (0.3, 0, -1), length=0.22, width=0.07)
                else:
                    stud_bm = move(bm_cube(0.17, 0.15, 0.11), x=0.24, y=y, z=-0.57)
                    rpart("Nos", f"Tacha{i}", stud_bm, c, bevel=0.045)
            stone(c, rarity, 0.4, 0.0, -0.47, flat="x", size=0.1)
    with on("Bracal"):
        wraps(c)
    return "mao"


def soco_b(mark, rarity):
    """Soco de bloco: punho enfaixado com um bloco maciço na frente dos nós (que dobra pelo lado de fora), três
    espinhos de osso (lascas de cristal) e a pedra grande do lado de fora."""
    c = theme(mark, rarity)
    with on("Luva"):
        with I.placed(fist_place(SOCO_SIZE)):
            wrapped_fist(c)
            block = rotate(bm_cube(0.58, 1.04, 0.3), "Y", 30)
            rpart("Metal", "Bloco", move(block, x=0.22, z=-0.4), c, bevel=0.09)
            for i, y in enumerate((-0.32, 0.0, 0.32)):
                spike(c, f"Espinho{i}", 0.36, y, -0.5, (0.65, 0, -1), length=0.38, width=0.1)
            stone(c, rarity, 0.47, 0.0, -0.3, flat="x", size=0.13)
    with on("Bracal"):
        wraps(c)
    return "mao"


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


# Desenhos escolhidos pelo designer em 12/12, entre duas variações de cada (as recusadas estão no commit bad181b).
def botas_combatente(mark, rarity):
    """O ícone "Botas" vestido. Couro com dobra clara em cima, faixa no meio do cano com a pedra na frente."""
    c = theme(mark, rarity)
    with on("Bota"):
        boot_foot(c)
    with on("Cano"):
        rpart("Couro", "Cano", tube(*SHIN, -0.24, 0.42, flare=1.06), c, bevel=0.03)
        rpart("Dobra", "Dobra", tube(SHIN[0] + 0.09, SHIN[1] + 0.09, 0.36, 0.6, flare=1.08), c, bevel=0.06)
        rpart("Faixa", "Faixa", tube(SHIN[0] + 0.055, SHIN[1] + 0.055, 0.02, 0.14), c)
        stone(c, rarity, *on_shin(90, 0.08, out=0.07))
    return "bota"


def botas_guardiao(mark, rarity):
    """Grevas. Bota de couro com uma greva grande de osso cobrindo a canela, tachas dos lados, biqueira de osso."""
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


# Peça do jogo em que cada parte do modelo entra (GearFit: categoria). Fora de um bloco `on`, a parte não tem peça.
PIECE = [None]


class on:
    def __init__(self, piece):
        self.piece = piece

    def __enter__(self):
        PIECE.append(self.piece)

    def __exit__(self, *exc):
        PIECE.pop()


# Ponto de encaixe de cada peça, no espaço da peça direita vestida (as malhas sobem relativas a ele).
ANCHORS = {
    "Bota": (0.0, 0.0, 0.0),
    "Cano": (AXIS[0], AXIS[1], 0.0),
    "Luva": (0.0, 0.0, 0.0),
    "Bracal": (FOREARM[0], FOREARM[1], 0.0),
}

# Forma (Balance/Gear > model; shared/GearFit.shapes) -> modelo. Todas vestidas (uma peça do jogo por bloco `on`).
# "LuvasB" e "SocoB" = as segundas variações da direção escolhida em 12/12 (para o designer comparar no jogo).
WORN = {
    "Luvas": manopla_a,
    "LuvasB": manopla_b,
    "Soco": soco_a,
    "SocoB": soco_b,
    "BotasCombatente": botas_combatente,
    "BotasGuardiao": botas_guardiao,
}

# nome -> (modelo, marca, raridade)
MODELS = {}
for _mark in THEMES:
    for _rarity in ("Comum", "Raro"):
        for _name, _build in WORN.items():
            MODELS[f"{_name}_{_mark}_{_rarity}"] = (_build, _mark, _rarity)

# Vistas da arma na prévia (a mão direita pendurada): de fora e da frente; de baixo (a face do golpe); de dentro.
I.VIEWS["mao"] = I.Vector((1.0, 0.4, 0.32))
I.VIEWS["golpe"] = I.Vector((0.35, 0.6, -1.0))
I.VIEWS["dentro"] = I.Vector((-1.0, 0.6, 0.25))


def render(name, out_dir, views=None):
    for view_name in views or [None]:
        I.reset_scene()
        I.MATERIALS.clear()
        build, mark, rarity = MODELS[name]
        view = build(mark, rarity)
        if view == "bota":  # a canela saindo do cano (só na prévia)
            leg = tube(SHIN[0] - 0.08, SHIN[1] - 0.08, 0.3, KNEE + 0.25, caps=True)
            part("Perna", leg, "pele")
        elif view == "mao":  # o antebraço de referência saindo do braçal (só na prévia)
            part("Antebraco", move(bm_cube(0.8119, 0.9023, 0.95), x=FOREARM[0], y=FOREARM[1], z=0.45), "pele")
        view = view_name or view
        I.add_lights()
        I.add_camera(view)
        scene = bpy.context.scene
        suffix = f"_{view_name}" if view_name else ""
        scene.render.filepath = os.path.join(out_dir, name + suffix + ".png")
        bpy.ops.render.render(write_still=True)
        print("EQUIPAMENTO", name, scene.render.filepath)


# ------------------------------------------------------------------ GLB para o Roblox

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
    """Nome da malha no GLB -> bmesh, todas vestidas: <Forma>_<Marca>_<Peça>_<Lado>_<papel> (+ ..._PedraRaro na peça
    que tem a pedra); a esquerda (E) é a direita espelhada."""
    meshes = {}
    for shape, build in WORN.items():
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
        # `-- <pasta> [--vistas mao,golpe,dentro] [nomes...]`
        out_dir = os.path.abspath(args[0] if args else "equipamentos")
        rest = args[1:]
        views = None
        if rest[:1] == ["--vistas"]:
            views, rest = rest[1].split(","), rest[2:]
        names = rest or list(MODELS)
        os.makedirs(out_dir, exist_ok=True)
        I.setup_render()
        for model_name in names:
            render(model_name, out_dir, views)
