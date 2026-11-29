"""Peças do Arquivo Soterrado (Lobby 1, noroeste; BRIEFING-LOBBY1, fase 6; decisões do designer de 29/11: props por
código no padrão da pedra lavrada, enchimento pequeno da Poly Pizza, estante com 8 nichos para reler as Tábuas).

Mesmo caminho das outras peças do lobby (scripts/lobby1-pedras.py): malha por código -> GLB -> upload (asset na conta
do Filipe) -> cache em ServerStorage.Lobby1Modelos.Arquivo pelo scripts/lobby1-arquivo.luau, que também monta a área.
Nada de forma geométrica perfeita (padrão de beleza do jogo): blocos lascados, desalinhados, quinas gastas.

Peças (coordenadas locais, 1 unidade = 1 stud, Y para cima, base no chão em y = 0, frente = -z):
- EstanteNichos: a Estante dos Poceiros, parede de pedra com 8 nichos (2 fileiras de 4) para as Tábuas. Os nichos
  ficam em NICHOS (centro do piso de cada nicho), que o .luau grava como Attachments.
- EstantePedra / EstantePedraQuebrada: estante de pedra com 3 prateleiras (pergaminhos e livros por cima); a quebrada
  perdeu o canto de cima.
- MesaLeitura: mesa de pedra (laje sobre dois pés); Banco: banco de pedra.
- LanternaPoste / LanternaGaiola / LanternaLuz: Lanterna de Áuren (poste de pedra, gaiola de metal e o miolo que
  acende; a luz é peça separada para o jogo trocar o material).

Uso (na raiz do projeto):  python scripts/lobby1-arquivo.py
"""

from __future__ import annotations

import importlib.util
import json
import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name: str, file: str):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


P = _load("pedras", "lobby1-pedras.py")
Tri = P.Tri

OUT_DIR = os.path.join(P.ROOT, "lobby1-claude-code", "modelos", "arquivo")
OUT = os.path.join(OUT_DIR, "ArquivoLobby1.glb")
OUT_JSON = os.path.join(OUT_DIR, "ArquivoLobby1.json")

P.BUDGET.update({
    "EstanteNichos": 3000, "EstantePedra": 2000, "EstantePedraQuebrada": 2000, "MesaLeitura": 1000, "Banco": 600,
    "LanternaPoste": 800, "LanternaGaiola": 1500, "LanternaLuz": 200,
})

# Estante dos Poceiros: 4 nichos de 3,0 por fileira, pilares de 0,8 (16 de largura); fileiras de 3,4 de altura
NICHO_L, NICHO_A, PILAR = 3.0, 3.4, 0.8
LARGURA = 4 * NICHO_L + 5 * PILAR
FAIXA_BAIXO, FAIXA_MEIO, FAIXA_CIMA = 1.2, 0.8, 1.2
ALTURA = FAIXA_BAIXO + 2 * NICHO_A + FAIXA_MEIO + FAIXA_CIMA
FUNDO, MOLDURA = 1.0, 2.0  # o fundo (atrás) e a moldura dos nichos (na frente)
NICHOS = []  # (x, y do piso, z do meio do nicho), na ordem de leitura: de cima para baixo, da esquerda para a direita
for fila, y in enumerate((FAIXA_BAIXO + NICHO_A + FAIXA_MEIO, FAIXA_BAIXO)):
    for col in range(4):
        x = -LARGURA / 2 + PILAR + NICHO_L / 2 + col * (NICHO_L + PILAR)
        NICHOS.append((round(x, 3), round(y, 3), round(-MOLDURA / 2 + 0.3, 3)))


def estante_nichos() -> list[Tri]:
    rng = random.Random(7101)
    tris: list[Tri] = []
    zf = -MOLDURA / 2  # meio da moldura (na frente); o fundo fica atrás dela
    # o fundo (a parede de trás dos nichos)
    tris += P.block(rng, (0.0, ALTURA / 2, FUNDO / 2), (LARGURA, ALTURA, FUNDO), seg=(5, 4, 1), noise=0.06,
                    chamfer=0.12, chips=3, chip_depth=0.25)
    # faixas horizontais: embaixo, no meio e em cima
    for y0, h in ((0.0, FAIXA_BAIXO), (FAIXA_BAIXO + NICHO_A, FAIXA_MEIO), (ALTURA - FAIXA_CIMA, FAIXA_CIMA)):
        tris += P.block(rng, (rng.uniform(-0.05, 0.05), y0 + h / 2, zf), (LARGURA + 0.1, h, MOLDURA), seg=(5, 1, 1),
                        noise=0.05, chamfer=0.1, chips=2, chip_depth=0.2)
    # pilares entre os nichos (cada fileira um tambor, levemente desalinhados)
    for col in range(5):
        x = -LARGURA / 2 + PILAR / 2 + col * (NICHO_L + PILAR)
        for y0 in (FAIXA_BAIXO, FAIXA_BAIXO + NICHO_A + FAIXA_MEIO):
            tris += P.block(rng, (x + rng.uniform(-0.04, 0.04), y0 + NICHO_A / 2, zf + rng.uniform(-0.05, 0.05)),
                            (PILAR, NICHO_A, MOLDURA - 0.1), seg=(1, 2, 1), noise=0.04, chamfer=0.08, chips=1,
                            chip_depth=0.12)
    # cornija lascada por cima e um rodapé mais largo
    tris += P.block(rng, (0.0, ALTURA + 0.3, zf + 0.4), (LARGURA + 1.0, 0.6, MOLDURA + FUNDO + 0.6), seg=(6, 1, 1),
                    noise=0.06, chamfer=0.15, chips=4, chip_depth=0.25)
    tris += P.block(rng, (0.0, 0.25, zf + 0.3), (LARGURA + 0.8, 0.5, MOLDURA + FUNDO + 0.8), seg=(6, 1, 1),
                    noise=0.05, chamfer=0.12, chips=3, chip_depth=0.2)
    return tris


def estante_pedra(seed: int, quebrada: bool) -> list[Tri]:
    rng = random.Random(seed)
    w, h, d = 8.0, 7.0, 2.4
    tris: list[Tri] = []
    for side in (-1, 1):  # laterais
        hh = h - (2.2 if quebrada and side > 0 else 0.0)
        tris += P.block(rng, (side * (w / 2 - 0.3), hh / 2, 0.0), (0.6, hh, d), seg=(1, 3, 1), noise=0.05,
                        chamfer=0.1, chips=2, chip_depth=0.2)
    tris += P.block(rng, (0.0, h / 2, d / 2 - 0.15), (w - 0.6, h - (1.2 if quebrada else 0.0), 0.3), seg=(3, 3, 1),
                    noise=0.04, chamfer=0.06, chips=1, chip_depth=0.1)  # o fundo
    for y in (0.4, 2.6, 4.8):  # prateleiras (a de cima falta na quebrada)
        tris += P.block(rng, (rng.uniform(-0.05, 0.05), y, 0.0), (w - 0.5, 0.4, d - 0.1), seg=(3, 1, 1), noise=0.04,
                        chamfer=0.08, chips=1, chip_depth=0.12)
    if not quebrada:
        tris += P.block(rng, (0.0, h - 0.2, 0.0), (w + 0.2, 0.4, d + 0.2), seg=(3, 1, 1), noise=0.05, chamfer=0.1,
                        chips=2, chip_depth=0.2)
    else:  # o pedaço que caiu, no chão ao lado
        tris += P.block(rng, (w / 2 + 0.9, 0.35, -0.4), (1.6, 0.7, 1.3), seg=(1, 1, 1), noise=0.08, chamfer=0.15,
                        chips=2, chip_depth=0.2, yaw=0.5)
    return tris


def mesa_leitura() -> list[Tri]:
    rng = random.Random(7301)
    tris = P.block(rng, (0.0, 3.15, 0.0), (6.0, 0.5, 3.2), seg=(3, 1, 2), noise=0.05, chamfer=0.12, chips=3,
                   chip_depth=0.2)
    for side in (-1, 1):
        tris += P.block(rng, (side * 2.1, 1.45, 0.0), (1.0, 2.9, 2.4), seg=(1, 2, 1), noise=0.05, chamfer=0.1,
                        chips=1, chip_depth=0.15, yaw=rng.uniform(-0.05, 0.05))
    return tris


def banco() -> list[Tri]:
    rng = random.Random(7401)
    tris = P.block(rng, (0.0, 1.45, 0.0), (5.0, 0.4, 1.5), seg=(2, 1, 1), noise=0.04, chamfer=0.1, chips=2,
                   chip_depth=0.15)
    for side in (-1, 1):
        tris += P.block(rng, (side * 1.8, 0.65, 0.0), (0.8, 1.3, 1.2), seg=(1, 1, 1), noise=0.04, chamfer=0.08,
                        chips=1, chip_depth=0.12)
    return tris


def lanterna_poste() -> list[Tri]:
    rng = random.Random(7501)
    tris = P.block(rng, (0.0, 0.35, 0.0), (1.6, 0.7, 1.6), seg=(1, 1, 1), noise=0.05, chamfer=0.12, chips=2,
                   chip_depth=0.15)
    tris += P.block(rng, (0.0, 3.2, 0.0), (0.7, 5.0, 0.7), seg=(1, 3, 1), noise=0.04, chamfer=0.08, chips=1,
                    chip_depth=0.1)
    tris += P.block(rng, (0.0, 5.85, 0.0), (1.3, 0.3, 1.3), seg=(1, 1, 1), noise=0.03, chamfer=0.08, chips=0)
    return tris


LANTERNA_Y = 6.0  # base da gaiola (em cima do poste)


def lanterna_gaiola() -> list[Tri]:
    rng = random.Random(7502)
    tris: list[Tri] = []
    y0, h, r = LANTERNA_Y, 1.8, 0.55
    for sx in (-1, 1):  # quatro hastes de metal
        for sz in (-1, 1):
            tris += P.block(rng, (sx * r, y0 + h / 2, sz * r), (0.14, h, 0.14), seg=(1, 1, 1), noise=0.01,
                            chamfer=0.02, chips=0)
    tris += P.block(rng, (0.0, y0 + 0.08, 0.0), (1.35, 0.16, 1.35), seg=(1, 1, 1), noise=0.01, chamfer=0.03, chips=0)
    tris += P.block(rng, (0.0, y0 + h, 0.0), (1.4, 0.22, 1.4), seg=(1, 1, 1), noise=0.01, chamfer=0.04, chips=0)
    tris += P.block(rng, (0.0, y0 + h + 0.35, 0.0), (0.7, 0.5, 0.7), seg=(1, 1, 1), noise=0.01, chamfer=0.1, chips=0,
                    taper=-0.5)  # o chapeuzinho
    return tris


def lanterna_luz() -> list[Tri]:
    rng = random.Random(7503)
    return P.block(rng, (0.0, LANTERNA_Y + 0.95, 0.0), (0.9, 1.3, 0.9), seg=(1, 1, 1), noise=0.02, chamfer=0.04,
                   chips=0)


def pieces() -> list[dict]:
    return [
        {"name": "EstanteNichos_1", "tris": estante_nichos(), "uv": "planar"},
        {"name": "EstantePedra_1", "tris": estante_pedra(7201, False), "uv": "planar"},
        {"name": "EstantePedraQuebrada_1", "tris": estante_pedra(7202, True), "uv": "planar"},
        {"name": "MesaLeitura_1", "tris": mesa_leitura(), "uv": "planar"},
        {"name": "Banco_1", "tris": banco(), "uv": "planar"},
        {"name": "LanternaPoste_1", "tris": lanterna_poste(), "uv": "planar"},
        {"name": "LanternaGaiola_1", "tris": lanterna_gaiola(), "uv": "planar"},
        {"name": "LanternaLuz_1", "tris": lanterna_luz(), "uv": "planar"},
    ]


if __name__ == "__main__":
    data = P.write_glb(pieces(), OUT)
    data["_nichos"] = NICHOS
    with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(data, fh, indent=1, ensure_ascii=False)
    print("nichos:", NICHOS)
    print(f"ok: {OUT}")
