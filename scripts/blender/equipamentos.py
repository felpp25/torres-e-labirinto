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

Armas (escolhidas pelo designer em 12/12, depois de ver no avatar): Luvas = manopla rúnica, Soco = soco de anéis, as
duas de PUNHO FECHADO (ajuda as animações de golpe). As variações recusadas ficaram no commit 5934f45.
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
        # armas das classes (13/12): madeira, runas da torre e o brilho de cada classe (Neon no jogo: tons fundos)
        "madeira": "#8A5A3C",
        "madeira_azul": "#3F5FA8",
        "runa_osso": "#7B47F0",
        "runa_cristal": "#1FC2E0",
        "brilho_guerreiro": "#FF3B2F",
        "brilho_mago": "#8B4BFF",
        "brilho_arqueiro": "#22E58A",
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
        "Lamina": "obsidiana",
        "Haste": "madeira",
        "Runa": "runa_osso",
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
        "Lamina": "prata",
        "Haste": "madeira_azul",
        "Runa": "runa_cristal",
        "forma": "lasca",
    },
}
# O que o Raro troca (por cima do tema da torre)
RARE = {
    "Osso": {"Pedra": "brilho_roxo", "Faixa": "dourado", "Tiras": "dourado"},
    "Cristal": {"Pedra": "brilho_ciano", "Nos": "brilho_ciano", "Faixa": "dourado", "Tiras": "dourado"},
}
RARE_STONE_SCALE = 1.3  # a pedra do Raro é maior (o jogo escala a malha "Pedra" do mesmo jeito)


def theme(mark, rarity, glow=None):
    """Cores de cada papel. `glow` = a classe dona da arma (o papel "Brilho" ganha a cor dela: CLASS_GLOW)."""
    colors = dict(THEMES[mark])
    if rarity == "Raro":
        colors.update(RARE[mark])
    if glow:
        colors["Brilho"] = CLASS_GLOW[glow]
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


def luvas(mark, rarity):
    """Manopla rúnica (escolhida pelo designer em 12/12; a "de placas" recusada está no commit 5934f45): punho grande e
    redondo, uma barra nos nós dos dedos com espinhos de osso (lascas de cristal), pedra grande num aro no dorso e
    braçal em sino com espinhos (lascas) na borda de cima, do lado de fora."""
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


def soco(mark, rarity):
    """Soco de anéis (escolhido pelo designer em 12/12; o "de bloco" recusado está no commit 5934f45): punho enfaixado
    com um soco inglês GROSSO: um anel em cada dedo, junto dos nós (de fora se veem os quatro anéis em fila), barra na
    face do golpe com tachas de osso (lascas de cristal) e a pedra na ponta de fora."""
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


# ------------------------------------------------------------------ armas das classes (EMPUNHADAS, 13/12)
#
# Guerreiro (Espada, EspadaLonga), Mago (Orbe, Cajado) e Arqueiro (Arco, Besta). Peça do jogo "Empunhada"
# (shared/GearFit): presa no pulso, a mão do avatar continua no corpo e SEGURA a arma. Mesmos eixos das luvas (x =
# direita/fora, y = frente = o lado do polegar, z = cima; origem = o pulso da mão DIREITA; o arco e a besta, da mão
# esquerda, são a direita espelhada). O cabo passa pelo meio da mão fechada (GRIP) de trás para a frente (eixo y) e a
# arma sai para +y: com o braço pendurado aponta para a frente; com o braço esticado à frente, para cima (as animações
# das classes contam com isso). A lâmina é um plano y-z (o fio em cima e embaixo, grossura em x); o arco fica no plano
# y-z com a corda para +z (para o arqueiro, quando ele mira), um pouco girado para fora (CANT) para a corda não
# atravessar o antebraço.
# Papéis que BRILHAM em todas as raridades (Neon no jogo): "Brilho" (a cor da CLASSE: Attribute CorBrilho do modelo no
# cache; CLASS_GLOW) e "Runa" (a cor da torre). POINTS = pontos para os efeitos (client/Controllers/ClassFxController):
# Ponta (ponta da lâmina, centro do orbe, descanso da flecha), Base (começo da lâmina) e Aura (onde nascem as
# partículas), no espaço do pulso da mão direita.
GRIP = (0.04, 0.12, -0.25)  # meio da mão fechada (scripts/animacoes-classes.py: GRIP do ClassFxController)
CLASS_GLOW = {"Warrior": "brilho_guerreiro", "Mage": "brilho_mago", "Archer": "brilho_arqueiro"}
POINTS = {}
CANT = 30  # graus: giro do arco e da besta em volta do cabo, para fora


def _bridge(bm, rings):
    """Faces entre anéis seguidos (anel de 1 vértice = ponta) e tampas nas pontas abertas."""
    n = max(len(r) for r in rings)
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for i in range(n):
                bm.faces.new((a[0], b[(i + 1) % n], b[i]))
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


def blade_section(w, t):
    """Seção da lâmina (x, z): fio em cima e embaixo, faces planas dos lados (a parte do meio é a mais grossa)."""
    return [(0.0, w), (t, w * 0.38), (t, -w * 0.38), (0.0, -w), (-t, -w * 0.38), (-t, w * 0.38)]


def bm_blade(stations, section=blade_section):
    """Lâmina por estações ao longo de y: [(y, meia largura, meia grossura)]; largura 0 = a ponta."""
    bm = bmesh.new()
    rings = []
    for y, w, t in stations:
        if w <= 1e-6:
            rings.append([bm.verts.new((0.0, y, 0.0))])
        else:
            rings.append([bm.verts.new((x, y, z)) for x, z in section(w, t)])
    return _bridge(bm, rings)


def tube_path(points, radii, n=6, flat=1.0):
    """Tubo ao longo de uma linha 3D com o raio de cada ponto (0 = ponta). `flat` achata no eixo que não é x."""
    bm = bmesh.new()
    pts = [I.Vector(p) for p in points]
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        ref = I.Vector((1, 0, 0)) if abs(d.x) < 0.9 else I.Vector((0, 0, 1))
        a = (ref - d * ref.dot(d)).normalized()
        b = d.cross(a)
        r = radii[i]
        if r <= 1e-6:
            rings.append([bm.verts.new(p)])
            continue
        ring = []
        for k in range(n):
            t = 2 * math.pi * k / n
            ring.append(bm.verts.new(p + a * (math.cos(t) * r) + b * (math.sin(t) * r * flat)))
        rings.append(ring)
    return _bridge(bm, rings)


def prism_yz(points, depth, x=0.0):
    """Polígono no plano y-z (pontos (y, z)) com grossura `depth` em x, centrado em `x`."""
    bm = I.bm_prism(list(points), depth)  # (x, z) extrudado em y
    rotate(bm, "Z", 90)  # (x, y, z) -> (-y, x, z)
    return move(bm, x=x)


def mirror_z(points):
    return [(y, -z) for y, z in reversed(points)]


def cyl_y(r, y0, y1, n=10, r2=None):
    """Cilindro no eixo y, de y0 (raio r) a y1 (raio r2)."""
    return move(rotate(bm_cylinder(r, y1 - y0, n=n, r2=r2), "X", -90), y=(y0 + y1) / 2)


def lathe_y(profile, n=12):
    """Perfil (raio, y) girado em volta do eixo y."""
    return rotate(I.bm_lathe(profile, n), "X", -90)


def rune_diamonds(c, ys, size, x, role="Runa", name="Runa"):
    """Losangos que brilham nas duas faces de uma lâmina (x = meia grossura no meio)."""
    for i, y in enumerate(ys):
        s = size * (1 - 0.12 * i)
        diamond = [(y - s, 0.0), (y, s * 0.55), (y + s, 0.0), (y, -s * 0.55)]
        for side in (-1, 1):
            rpart(role, f"{name}{i}{'E' if side < 0 else 'D'}", prism_yz(diamond, 0.02, x=side * x), c)


def wrapped_grip(c, y0, y1, r=0.105, bands=3):
    """Cabo de couro (tecido) com tiras."""
    rpart("Cabo", "Cabo", cyl_y(r, y0, y1), c)
    for i in range(bands):
        y = y0 + (y1 - y0) * (i + 0.5) / bands
        rpart("Tiras", f"Tira{i}", cyl_y(r + 0.022, y - 0.035, y + 0.035), c, bevel=0.01)


def held(shape, points, ry=0.0):
    """Guarda os pontos dos efeitos (no espaço da arma: em GRIP, girada `ry` graus em volta do cabo) no espaço do
    pulso."""
    a = math.radians(ry)
    out = {}
    for k, (x, y, z) in points.items():
        rx, rz = x * math.cos(a) + z * math.sin(a), -x * math.sin(a) + z * math.cos(a)
        out[k] = (round(GRIP[0] + rx, 3), round(y, 3), round(GRIP[2] + rz, 3))
    POINTS[shape] = out


def espada(mark, rarity, glow="Warrior"):
    """Espada Média ("lâmina dracônica"): lâmina larga de obsidiana (prata) com o fio que brilha na cor do Guerreiro e
    uma fileira de runas no meio; guarda em asas de dragão com a pedra no centro; pomo de osso com pedra."""
    c = theme(mark, rarity, glow)
    with I.placed(I.place(GRIP[0], 0, GRIP[2])):
        wrapped_grip(c, -0.42, 0.52)
        rpart("Metal", "Pomo", move(scale(bm_ico(0.17, 1), 1, 1.2, 1), y=-0.56), c, bevel=0.02)
        rpart("Metal", "PomoPonta", cyl_y(0.07, -0.78, -0.68, n=8, r2=0.11), c)
        for side in (-1, 1):
            stone(c, rarity, side * 0.13, -0.56, 0.0, flat="x", size=0.075)
        # guarda: bloco do meio + asas varridas para a frente (e um esporão para trás)
        rpart("Metal", "Guarda", move(bm_cube(0.24, 0.2, 0.5), y=0.6), c, bevel=0.05)
        wing = [(0.5, 0.17), (0.7, 0.2), (0.8, 0.37), (1.02, 0.7), (0.82, 0.6), (0.62, 0.47), (0.5, 0.3)]
        spur = [(0.52, 0.27), (0.47, 0.44), (0.34, 0.58), (0.4, 0.4), (0.44, 0.27)]
        for i, poly in enumerate((wing, mirror_z(wing))):
            rpart("Metal", f"Asa{i}", prism_yz(poly, 0.15), c, bevel=0.03)
        for i, poly in enumerate((spur, mirror_z(spur))):
            rpart("Faixa", f"Esporao{i}", prism_yz(poly, 0.1), c, bevel=0.02)
        for side in (-1, 1):
            stone(c, rarity, side * 0.13, 0.6, 0.0, flat="x", size=0.1)
        # lâmina: o miolo (Lamina) é mais estreito e mais grosso; o fio (Brilho) aparece só nas bordas
        outline = [(0.66, 0.24), (0.95, 0.27), (1.7, 0.3), (2.5, 0.3), (3.05, 0.25), (3.45, 0.13), (3.75, 0.0)]
        rpart("Brilho", "Fio", bm_blade([(y, w, 0.04 if w else 0) for y, w in outline]), c)
        core = [(y, w * 0.74, 0.075) for y, w in outline[:-1]] + [(3.62, 0.0, 0.0)]
        rpart("Lamina", "Lamina", bm_blade(core), c)
        rune_diamonds(c, (1.0, 1.42, 1.82, 2.2, 2.56), 0.13, 0.078)
    held("Espada", {"Ponta": (0, 3.75, 0), "Base": (0, 0.7, 0), "Aura": (0, 2.0, 0)})
    return "arma"


def espada_longa(mark, rarity, glow="Warrior"):
    """Espada Longa ("presa do dragão"): cabo de duas mãos, guarda em cabeça de dragão com chifres varridos para trás e
    olhos que brilham, lâmina longa com o fio aceso e um sulco de runa no meio; pomo em garra segurando a pedra."""
    c = theme(mark, rarity, glow)
    with I.placed(I.place(GRIP[0], 0, GRIP[2])):
        wrapped_grip(c, -0.78, 0.58, r=0.1, bands=4)
        # pomo: garra de três dedos em volta da pedra
        rpart("Metal", "Pomo", cyl_y(0.15, -0.9, -0.78, n=8, r2=0.12), c, bevel=0.02)
        k = RARE_STONE_SCALE if rarity == "Raro" else 1
        rpart("Pedra", "Pedra", move(bm_ico(0.13 * k, 1), y=-1.05), c)
        for i in range(3):
            a = math.radians(90 + 120 * i)
            ca, sa = math.cos(a), math.sin(a)
            claw = [(ca * 0.1, -0.88, sa * 0.1), (ca * 0.2, -1.0, sa * 0.2), (ca * 0.12, -1.16, sa * 0.12)]
            rpart("Faixa", f"Garra{i}", tube_path(claw, (0.05, 0.04, 0.0), n=5), c)
        # cabeça de dragão: focinho para a frente, mordendo a base da lâmina
        head = [(0.56, -0.2), (0.66, -0.3), (0.92, -0.2), (1.08, -0.06), (1.08, 0.06), (0.92, 0.2), (0.66, 0.3),
                (0.56, 0.2)]
        rpart("Metal", "Cabeca", prism_yz(head, 0.3), c, bevel=0.05)
        rpart("Metal", "Gola", cyl_y(0.15, 0.56, 0.66, n=8, r2=0.17), c)
        horn = [(0.62, 0.26), (0.82, 0.32), (0.7, 0.6), (0.36, 0.98), (0.5, 0.62), (0.56, 0.4)]
        for i, poly in enumerate((horn, mirror_z(horn))):
            rpart("Faixa", f"Chifre{i}", prism_yz(poly, 0.12), c, bevel=0.025)
        for side in (-1, 1):
            rpart("Runa", f"Olho{'E' if side < 0 else 'D'}", move(bm_cube(0.03, 0.1, 0.05), x=side * 0.155, y=0.86,
                                                                     z=0.12), c)
            rpart("Runa", f"OlhoB{'E' if side < 0 else 'D'}", move(bm_cube(0.03, 0.1, 0.05), x=side * 0.155, y=0.86,
                                                                      z=-0.12), c)
        # lâmina longa com um entalhe perto da base
        outline = [(1.0, 0.18), (1.25, 0.18), (1.32, 0.23), (2.6, 0.24), (3.9, 0.22), (4.4, 0.14), (4.8, 0.0)]
        rpart("Brilho", "Fio", bm_blade([(y, w, 0.035 if w else 0) for y, w in outline]), c)
        core = [(y, w * 0.72, 0.07) for y, w in outline[:-1]] + [(4.66, 0.0, 0.0)]
        rpart("Lamina", "Lamina", bm_blade(core), c)
        for side in (-1, 1):
            groove = [(1.4, 0.0), (1.5, 0.045), (3.9, 0.035), (4.15, 0.0), (3.9, -0.035), (1.5, -0.045)]
            rpart("Runa", f"Sulco{'E' if side < 0 else 'D'}", prism_yz(groove, 0.02, x=side * 0.072), c)
    held("EspadaLonga", {"Ponta": (0, 4.8, 0), "Base": (0, 1.05, 0), "Aura": (0, 2.6, 0)})
    return "arma"


def orbe(mark, rarity, glow="Mage"):
    """Orbe Arcano: cetro curto com quatro garras segurando uma esfera que brilha na cor do Mago, dois aros em volta
    (a "órbita") e lascas de runa flutuando."""
    c = theme(mark, rarity, glow)
    with I.placed(I.place(GRIP[0], 0, GRIP[2])):
        wrapped_grip(c, -0.36, 0.46, r=0.1, bands=2)
        rpart("Metal", "Pomo", move(scale(bm_ico(0.13, 1), 1, 1.25, 1), y=-0.47), c, bevel=0.02)
        rpart("Metal", "Gola", lathe_y([(0.11, 0.44), (0.16, 0.5), (0.2, 0.6), (0.13, 0.66)], n=10), c, bevel=0.02)
        center = 1.12
        for i in range(4):
            a = math.radians(45 + 90 * i)
            ca, sa = math.cos(a), math.sin(a)
            prong = [(ca * r, y, sa * r) for r, y in ((0.12, 0.62), (0.3, 0.8), (0.42, 1.04), (0.36, 1.3), (0.22, 1.46))]
            rpart("Metal", f"Garra{i}", tube_path(prong, (0.06, 0.06, 0.055, 0.04, 0.0), n=5), c)
        rpart("Brilho", "Orbe", move(bm_ico(0.36, 2), y=center), c)
        for i, (rx, rz) in enumerate(((62, 20), (-48, -35))):
            ring = rotate(rotate(bm_torus(0.55, 0.03, n_major=24, n_minor=4), "X", rx), "Z", rz)
            rpart("Faixa", f"Aro{i}", move(ring, y=center), c)
        for i, (a, h) in enumerate(((20, 0.35), (140, -0.2), (260, 0.1))):
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            shard = scale(bm_ico(0.06, 1), 0.7, 2.0, 0.7)
            rpart("Runa", f"Lasca{i}", move(shard, x=ca * 0.68, y=center + h, z=sa * 0.68), c)
        for side in (-1, 1):
            stone(c, rarity, side * 0.2, 0.58, 0.0, flat="x", size=0.06)
    held("Orbe", {"Ponta": (0, center, 0), "Base": (0, 0.62, 0), "Aura": (0, center, 0)})
    return "arma"


def cajado(mark, rarity, glow="Mage"):
    """Cajado Lunar: haste longa (madeira) com faixas, cabeça em lua crescente segurando um cristal que brilha na cor do
    Mago e duas runas flutuando; ponteira embaixo."""
    c = theme(mark, rarity, glow)
    with I.placed(I.place(GRIP[0], 0, GRIP[2])):
        rpart("Haste", "Haste", cyl_y(0.075, -1.7, 3.4, n=8, r2=0.09), c)
        rpart("Metal", "Ponteira", cyl_y(0.0, -2.0, -1.68, n=8, r2=0.1), c)
        wrapped_grip(c, -0.36, 0.5, r=0.098, bands=2)
        for i, y in enumerate((-1.2, 1.15, 2.25, 3.25)):
            rpart("Faixa", f"Faixa{i}", cyl_y(0.11, y - 0.05, y + 0.05, n=8), c, bevel=0.01)
        head = 4.05
        rpart("Metal", "Gola", lathe_y([(0.09, 3.35), (0.17, 3.45), (0.2, 3.55), (0.12, 3.62)], n=10), c, bevel=0.02)
        # lua crescente no plano y-z, aberta para cima (+y)
        moon = rotate(rotate(bm_torus(0.56, 0.085, n_major=22, n_minor=5, arc=math.radians(290), closed=False), "Z",
                             125), "Y", 90)
        rpart("Metal", "Lua", move(scale(moon, 1, 1, 1), y=head), c, bevel=0.0)
        for i, a in enumerate((125, 125 + 290)):
            ar = math.radians(a)
            # (x, y) do toro -> depois do giro em Y: (0, y, -x)
            tip_y, tip_z = head + math.sin(ar) * 0.56, -math.cos(ar) * 0.56
            spike(c, f"Ponta{i}", 0, tip_y, tip_z, (0, 1, 0.35 if i == 0 else -0.35), length=0.26, width=0.07,
                  role="Faixa")
        rpart("Brilho", "Cristal", move(scale(bm_ico(0.2, 1), 1, 1.9, 1), y=head + 0.05), c)
        for side in (-1, 1):
            rpart("Runa", f"Runa{'E' if side < 0 else 'D'}", move(scale(bm_ico(0.07, 1), 0.7, 1.6, 0.7), y=head + 0.1,
                                                                    z=side * 0.82), c)
        for side in (-1, 1):
            stone(c, rarity, side * 0.1, 3.5, 0.0, flat="x", size=0.07)
    held("Cajado", {"Ponta": (0, head + 0.05, 0), "Base": (0, 3.4, 0), "Aura": (0, head, 0)})
    return "arma"


def arco(mark, rarity, glow="Archer"):
    """Arco Espiritual (mão ESQUERDA; modelado na direita e espelhado): braços recurvos de osso (prata) com runas,
    lâminas em folha nas pontas, corda que brilha na cor do Arqueiro e a pedra no punho."""
    c = theme(mark, rarity, glow)
    with I.placed(I.place(GRIP[0], 0, GRIP[2], ry=CANT)):
        mid = GRIP[1]
        wrapped_grip(c, -0.3, 0.55, r=0.11, bands=2)
        rpart("Metal", "Punho", cyl_y(0.13, 0.55, 0.88, n=8, r2=0.1), c, bevel=0.02)
        rpart("Metal", "PunhoB", cyl_y(0.1, -0.64, -0.3, n=8, r2=0.13), c, bevel=0.02)
        limb = [(0.86, 0.0), (1.25, 0.08), (1.65, 0.22), (2.05, 0.42), (2.38, 0.58), (2.6, 0.56), (2.74, 0.44)]
        radii = (0.14, 0.13, 0.115, 0.1, 0.082, 0.065, 0.05)
        tips = []
        for i, sign in enumerate((1, -1)):
            pts = [(0.0, mid + sign * (y - mid), z) for y, z in limb]
            rpart("Placa", f"Braco{i}", tube_path(pts, radii, n=6, flat=0.55), c)
            tips.append(pts[-1])
            # runas ao longo do braço (de frente para o alvo, -z)
            for j, k in enumerate((1, 2, 3)):
                (y0, z0), (y1, z1) = limb[k], limb[k + 1]
                ym, zm = (y0 + y1) / 2, (z0 + z1) / 2
                gem = move(scale(bm_ico(0.05, 1), 0.8, 1.7, 0.5), y=mid + sign * (ym - mid), z=zm - 0.06)
                rpart("Runa", f"Runa{i}{j}", gem, c)
            # lâmina em folha na ponta (varrida para fora)
            leaf = [(2.5, 0.58), (2.85, 0.76), (3.3, 0.62), (2.98, 0.46), (2.72, 0.38)]
            leaf = [(mid + sign * (y - mid), z) for y, z in leaf]
            rpart("Faixa", f"Folha{i}", prism_yz(leaf if sign > 0 else list(reversed(leaf)), 0.06), c, bevel=0.015)
        # asas do punho (para o alvo, -z): duas penas grandes de cada lado da mão, com a pedra no meio
        wing = [(0.6, -0.05), (0.9, -0.48), (1.55, -0.78), (1.28, -0.45), (1.8, -0.42), (1.05, -0.06)]
        for i, sign in enumerate((1, -1)):
            poly = [(mid + sign * (y - mid), z) for y, z in wing]
            rpart("Faixa", f"Asa{i}", prism_yz(poly, 0.07, x=0.0), c, bevel=0.015)
            rpart("Runa", f"Veio{i}", prism_yz([(mid + sign * (y - mid), z) for y, z in
                                                ((0.78, -0.12), (1.42, -0.62), (0.98, -0.18))], 0.085), c)
        rpart("Metal", "Disco", move(rotate(bm_cylinder(0.2, 0.1, n=10), "Y", 90), y=mid, z=-0.16), c, bevel=0.02)
        # corda entre as pontas
        (_, ya, za), (_, yb, zb) = tips
        rpart("Brilho", "Corda", tube_path([(0, ya, za + 0.02), (0, yb, zb + 0.02)], (0.022, 0.022), n=5), c)
        for side in (-1, 1):
            stone(c, rarity, side * 0.12, 0.72, 0.0, flat="x", size=0.07)
    held("Arco", {"Ponta": (0, 0.66, -0.12), "Base": (0, 0.66, 0.46), "Aura": (0, 0.66, 0)}, ry=CANT)
    return "arma"


def besta(mark, rarity, glow="Archer"):
    """Besta (mão ESQUERDA; modelada na direita e espelhada): a mão segura a empunhadura; a coronha fica em cima da mão
    (do lado do polegar), de trás para a frente (z: +z = o atirador, -z = o alvo), com o arco atravessado na frente, a
    corda armada e um virote que brilha na cor do Arqueiro."""
    c = theme(mark, rarity, glow)
    with I.placed(I.place(GRIP[0], 0, GRIP[2])):
        top = 0.66  # y do meio da coronha
        wrapped_grip(c, -0.3, 0.52, r=0.1, bands=2)
        stock = [(0.0, -1.3), (0.13, -1.25), (0.14, 0.9), (0.2, 1.35), (0.24, 1.55), (0.0, 1.6)]
        rpart("Haste", "Coronha", move(prism_xz_profile(stock, 0.26), y=top), c, bevel=0.03)
        rpart("Metal", "Trilho", move(bm_cube(0.08, 0.06, 2.0), y=top + 0.15, z=-0.4), c)
        for i, z in enumerate((-0.95, 0.2, 0.85)):
            rpart("Faixa", f"Faixa{i}", move(bm_cube(0.3, 0.34 + 0.06 * i, 0.08), y=top, z=z), c, bevel=0.015)
        rpart("Metal", "Cabeca", move(bm_cube(0.34, 0.36, 0.34), y=top + 0.02, z=-1.1), c, bevel=0.05)
        rpart("Metal", "Gatilho", tube_path([(0, top - 0.12, 0.25), (0, top - 0.32, 0.32), (0, top - 0.4, 0.5)],
                                             (0.035, 0.03, 0.0), n=5), c)
        for side in (-1, 1):
            runes = [(-0.85 + 0.0, 0.0), (-0.75, 0.05), (0.05, 0.04), (0.15, 0.0), (0.05, -0.04), (-0.75, -0.05)]
            rpart("Runa", f"Veio{'E' if side < 0 else 'D'}", move(prism_yz([(y, z) for z, y in runes], 0.02,
                                                                            x=side * 0.135), y=top), c)
        # arco atravessado na frente (no plano x-z), curvado para o atirador
        prod = [(0.0, -1.18), (0.45, -1.12), (0.85, -0.95), (1.15, -0.72), (1.3, -0.62)]
        tips = []
        for i, sign in enumerate((1, -1)):
            pts = [(sign * x, top + 0.05, z) for x, z in prod]
            rpart("Placa", f"Braco{i}", tube_path(pts, (0.13, 0.12, 0.1, 0.08, 0.06), n=6, flat=0.6), c)
            tips.append(pts[-1])
            spike(c, f"Ponta{i}", sign * 1.3, top + 0.05, -0.62, (sign * 0.4, 0, -1), length=0.24, width=0.06,
                  role="Faixa")
        rpart("Faixa", "Estribo", move(rotate(bm_torus(0.17, 0.035, n_major=14, n_minor=4), "X", 90), y=top,
                                          z=-1.46), c)
        # corda armada (reta, presa na noz) e o virote que brilha
        (xa, ya, za), (xb, yb, zb) = tips
        rpart("Brilho", "Corda", tube_path([(xa, ya, za), (0.0, top + 0.12, -0.35), (xb, yb, zb)], (0.02, 0.02, 0.02),
                                            n=5), c)
        rpart("Metal", "Noz", move(bm_cube(0.16, 0.12, 0.12), y=top + 0.14, z=-0.35), c, bevel=0.02)
        rpart("Brilho", "Virote", tube_path([(0, top + 0.22, -0.3), (0, top + 0.22, -1.45)], (0.04, 0.04), n=5), c)
        rpart("Runa", "VirotePonta", tube_path([(0, top + 0.22, -1.42), (0, top + 0.22, -1.78)], (0.09, 0.0), n=5),
              c)
        for side in (-1, 1):
            stone(c, rarity, side * 0.14, top, 0.55, flat="x", size=0.08)
    held("Besta", {"Ponta": (0, 0.88, -1.78), "Base": (0, 0.88, -0.3), "Aura": (0, 0.7, -0.9)})
    return "arma"


def prism_xz_profile(points, width):
    """Perfil lateral (pontos (meia altura em y, z)) de uma peça comprida em z, simétrica em y, com largura `width` em
    x: a coronha da besta."""
    poly = [(z, h) for h, z in points] + [(z, -h) for h, z in reversed(points) if h > 0]
    # polígono no plano z-y extrudado em x: monta no plano y-z e troca y por z
    bm = prism_yz([(a, b) for a, b in poly], width)
    for v in bm.verts:
        v.co.y, v.co.z = v.co.z, v.co.y
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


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
    "Empunhada": (0.0, 0.0, 0.0),
}

# Forma (Balance/Gear > model; shared/GearFit.shapes) -> modelo. Todas vestidas (uma peça do jogo por bloco `on`).
WORN = {
    "Luvas": luvas,
    "Soco": soco,
    "BotasCombatente": botas_combatente,
    "BotasGuardiao": botas_guardiao,
}

# Armas das classes (peça "Empunhada"): forma -> (modelo, lado). O arco e a besta são da mão esquerda.
HELD = {
    "Espada": (espada, "D"),
    "EspadaLonga": (espada_longa, "D"),
    "Orbe": (orbe, "D"),
    "Cajado": (cajado, "D"),
    "Arco": (arco, "E"),
    "Besta": (besta, "E"),
}

# nome -> (modelo, marca, raridade)
MODELS = {}
for _mark in THEMES:
    for _rarity in ("Comum", "Raro"):
        for _name, _build in WORN.items():
            MODELS[f"{_name}_{_mark}_{_rarity}"] = (_build, _mark, _rarity)
        for _name, (_build, _side) in HELD.items():
            MODELS[f"{_name}_{_mark}_{_rarity}"] = (_build, _mark, _rarity)

# Vistas da arma na prévia (a mão direita pendurada): de fora e da frente; de baixo (a face do golpe); de dentro.
I.VIEWS["mao"] = I.Vector((1.0, 0.4, 0.32))
I.VIEWS["golpe"] = I.Vector((0.35, 0.6, -1.0))
I.VIEWS["dentro"] = I.Vector((-1.0, 0.6, 0.25))
I.VIEWS["arma"] = I.Vector((1.0, 0.18, 0.3))  # arma empunhada: de fora, um pouco de frente e de cima
I.VIEWS["fio"] = I.Vector((0.25, 0.35, 1.0))  # de cima: a grossura da lâmina e o giro do arco
I.VIEWS["mira"] = I.Vector((0.7, -0.45, 0.55))  # arco e besta: de fora, por trás (o lado do atirador)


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
        elif view == "arma":  # a mão fechando no cabo e o antebraço (só na prévia)
            part("Antebraco", move(bm_cube(0.8119, 0.9023, 0.95), x=FOREARM[0], y=FOREARM[1], z=0.45), "pele")
            part("Mao", move(bm_cube(0.62, 0.7, 0.52), x=GRIP[0] - 0.04, y=GRIP[1], z=GRIP[2] + 0.02), "pele",
                 bevel=0.08)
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
    for shape, (build, side) in HELD.items():
        for mark in THEMES:
            mirror = side == "E"
            for (_, role), bm in role_meshes(build, mark, "Comum", mirror).items():
                meshes[f"{shape}_{mark}_Empunhada_{side}_{role}"] = bm
            for (_, role), bm in role_meshes(build, mark, "Raro", mirror).items():
                if role == "Pedra":
                    meshes[f"{shape}_{mark}_Empunhada_{side}_PedraRaro"] = bm
                else:
                    bm.free()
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
    # pontos dos efeitos das armas, no espaço do pulso da mão DIREITA em coordenadas do Roblox (x, z, -y do Blender):
    # scripts/equipamentos-modelos.luau (POINTS) põe um Attachment em cada um (a esquerda espelha o x)
    roblox = {shape: {k: (x, z, -y) for k, (x, y, z) in pts.items()} for shape, pts in POINTS.items()}
    with open(os.path.splitext(path)[0] + "-pontos.json", "w", encoding="utf-8", newline="\n") as fh:
        json.dump(roblox, fh, indent=1, ensure_ascii=False)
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
