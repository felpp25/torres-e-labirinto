"""Enchimento das barras da interface (branco com sombra: o Roblox tinge com ImageColor3). Mesmo contorno do furo das
molduras de scripts/blender/hud.py (barra e barra_chefe), um pouco maior para sumir embaixo delas. 2× o tamanho das
molduras. Saída: lobby1-claude-code/hud/BarraCheia.png e BarraChefeCheia.png. Uso: python scripts/hud-barras.py"""

import os

import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "lobby1-claude-code", "hud")


def cheia(nome, w, h, pontos):
    k = 4  # supersampling (a imagem final tem 2×)
    mask = Image.new("L", (w * 2 * k, h * 2 * k), 0)
    ImageDraw.Draw(mask).polygon([((x + w / 2) * 2 * k, (h / 2 - y) * 2 * k) for x, y in pontos], fill=255)
    a = np.asarray(mask.resize((w * 2, h * 2), Image.LANCZOS), np.float32) / 255
    meia = max(abs(y) for _, y in pontos)
    t = (np.arange(h * 2) / 2 - h / 2) / meia  # -1 em cima, 1 embaixo
    luz = 0.80 + 0.20 * np.exp(-(((t + 0.45) / 0.28) ** 2)) - 0.34 * np.clip(t, 0, 1) ** 1.3
    img = np.zeros((h * 2, w * 2, 4), np.float32)
    img[..., :3] = np.clip(luz, 0, 1)[:, None, None]
    img[..., 3] = a
    Image.fromarray((img * 255).astype(np.uint8)).save(os.path.join(OUT, nome + ".png"))


cheia("BarraCheia", 400, 48, [(-192, -16), (174, -16), (190, 0), (174, 16), (-192, 16)])
w, h = 250, 24
cheia("BarraChefeCheia", 512, 80, [(-w + 33, -h + 5), (w - 33, -h + 5), (w - 14, 0), (w - 33, h - 5), (-w + 33, h - 5), (-w + 14, 0)])
