"""Texturas da Cascata do Abismo (Lobby 1, Lago Espelhado; decisão do designer de 29/11: "cachoeira bem realista").

O Roblox só tem texturas genéricas de partícula (fumaça, faísca); para a água caindo ter fios, espuma e falhas como
uma cachoeira de verdade, geramos as nossas (PNG com alfa) e subimos como Decal (o id da IMAGEM sai do
InsertService:LoadAsset(decal).Texture, como nas texturas dos personagens).

- CascataFaixas.png (256 x 512): fios de água verticais de espessura e brilho variados, com falhas e "nós" de espuma;
  emenda em cima e embaixo (a textura rola no Beam com TextureMode Wrap).
- CascataEspuma.png (256 x 256): nuvem de espuma/névoa com borda irregular (partículas da borda, do pé e a névoa).
- CascataGota.png (64 x 256): traço de gota alongado (partículas que caem orientadas pela velocidade).

Uso (na raiz do projeto):  python scripts/lobby1-lago-texturas.py
"""

from __future__ import annotations

import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "lobby1-claude-code", "modelos", "lago")
rng = np.random.default_rng(2911)


def smooth_noise(w: int, h: int, cells_x: int, cells_y: int, wrap_x: bool = True, wrap_y: bool = True) -> np.ndarray:
    """Ruído de valor suave (interpolação cúbica) numa grade cells_x × cells_y, repetindo nas bordas pedidas."""
    grid = rng.random((cells_y + 1, cells_x + 1))
    if wrap_x:
        grid[:, -1] = grid[:, 0]
    if wrap_y:
        grid[-1, :] = grid[0, :]
    xs = np.linspace(0, cells_x, w, endpoint=False)
    ys = np.linspace(0, cells_y, h, endpoint=False)
    x0 = np.floor(xs).astype(int)
    y0 = np.floor(ys).astype(int)
    tx = xs - x0
    ty = ys - y0
    sx = tx * tx * (3 - 2 * tx)
    sy = ty * ty * (3 - 2 * ty)
    a = grid[np.ix_(y0, x0)]
    b = grid[np.ix_(y0, x0 + 1)]
    c = grid[np.ix_(y0 + 1, x0)]
    d = grid[np.ix_(y0 + 1, x0 + 1)]
    top = a + (b - a) * sx[None, :]
    bottom = c + (d - c) * sx[None, :]
    return top + (bottom - top) * sy[:, None]


def save(rgba: np.ndarray, name: str) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    img = Image.fromarray(np.clip(rgba * 255, 0, 255).astype(np.uint8), "RGBA")
    path = os.path.join(OUT_DIR, name)
    img.save(path)
    print("ok:", path)


def faixas() -> None:
    w, h = 256, 512
    # fios: muitas colunas finas (alongadas na vertical) + variação larga de densidade
    fios = 0.55 * smooth_noise(w, h, 48, 6) + 0.3 * smooth_noise(w, h, 96, 10) + 0.15 * smooth_noise(w, h, 160, 18)
    largo = smooth_noise(w, h, 6, 2)
    falhas = smooth_noise(w, h, 20, 5)  # buracos onde a água rareia
    n = fios * (0.6 + 0.6 * largo)
    n = np.where(falhas < 0.28, n * (falhas / 0.28) ** 2, n)
    # nós de espuma (manchas mais brancas e opacas que descem junto)
    # (alongados: com a grade 24 × 14 eles saíam redondos e pareciam gotas de chuva)
    nos = smooth_noise(w, h, 36, 4)
    espuma = np.clip((nos - 0.7) / 0.25, 0, 1) * fios
    alpha = np.clip((n - 0.28) / 0.55, 0, 1) ** 1.4
    alpha = np.clip(alpha + espuma * 0.45, 0, 1)
    # cor: branco azulado; os fios mais fortes e a espuma clareiam
    brilho = np.clip(0.75 + 0.35 * n + 0.3 * espuma, 0, 1)
    rgba = np.zeros((h, w, 4))
    rgba[..., 0] = brilho * 0.86
    rgba[..., 1] = brilho * 0.95
    rgba[..., 2] = brilho * 1.0
    rgba[..., 3] = alpha
    save(rgba, "CascataFaixas.png")


def espuma() -> None:
    s = 256
    y, x = np.mgrid[0:s, 0:s]
    cx = cy = (s - 1) / 2
    r = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / (s / 2)
    borda = 0.75 + 0.25 * smooth_noise(s, s, 6, 6, False, False)
    nuvem = 0.6 * smooth_noise(s, s, 8, 8, False, False) + 0.4 * smooth_noise(s, s, 20, 20, False, False)
    queda = np.clip(1 - r / borda, 0, 1) ** 1.6
    alpha = np.clip(queda * (0.45 + 0.75 * nuvem), 0, 1)
    rgba = np.ones((s, s, 4))
    rgba[..., 0] = 0.92
    rgba[..., 1] = 0.97
    rgba[..., 3] = alpha
    save(rgba, "CascataEspuma.png")


def gota() -> None:
    w, h = 64, 256
    y, x = np.mgrid[0:h, 0:w]
    u = (x - (w - 1) / 2) / (w / 2)
    v = y / (h - 1)  # 0 em cima (rabo) a 1 embaixo (cabeça)
    largura = 0.25 + 0.75 * v**2
    alpha = np.clip(1 - (u / largura) ** 2, 0, 1) * np.clip(v * 1.4, 0, 1) * np.clip((1 - v) * 8, 0, 1)
    rgba = np.ones((h, w, 4))
    rgba[..., 0] = 0.9
    rgba[..., 3] = alpha**1.2
    save(rgba, "CascataGota.png")


if __name__ == "__main__":
    faixas()
    espuma()
    gota()
