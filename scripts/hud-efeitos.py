"""Peças brancas da interface que o Roblox tinge (ImageColor3): a borda de raridade dos compartimentos (SlotBorda, 256 px,
mesmo contorno do furo do Slot de scripts/blender/hud.py) e o brilho redondo atrás do avatar (Brilho, 256 px).
Saída: lobby1-claude-code/hud/. Uso: python scripts/hud-efeitos.py"""

import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "lobby1-claude-code", "hud")
N, K = 256, 4


def octogono(m, c):
    a, b = m, 128 - m
    pts = [(a + c, a), (b - c, a), (b, a + c), (b, b - c), (b - c, b), (a + c, b), (a, b - c), (a, a + c)]
    return [(x * 2 * K, y * 2 * K) for x, y in pts]


def mascara(m, c):
    im = Image.new("L", (N * K, N * K), 0)
    ImageDraw.Draw(im).polygon(octogono(m, c), fill=255)
    return im


fora, dentro = mascara(13, 7), mascara(16, 6)
linha = np.asarray(fora, np.float32) - np.asarray(dentro, np.float32)
# brilho para dentro: a linha borrada, só na parte de dentro do compartimento
borrado = np.asarray(Image.fromarray(linha.astype(np.uint8)).filter(ImageFilter.GaussianBlur(9 * K)), np.float32)
alfa = np.maximum(linha, borrado * 2.0 * (np.asarray(fora, np.float32) / 255))
alfa = np.asarray(Image.fromarray(np.clip(alfa, 0, 255).astype(np.uint8)).resize((N, N), Image.LANCZOS))
Image.merge("RGBA", [Image.new("L", (N, N), 255)] * 3 + [Image.fromarray(alfa)]).save(os.path.join(OUT, "SlotBorda.png"))

y, x = np.mgrid[0:N, 0:N]
r = np.hypot(x - N / 2 + 0.5, y - N / 2 + 0.5) / (N / 2)
a = (np.clip(1 - r, 0, 1) ** 1.8 * 255).astype(np.uint8)
Image.merge("RGBA", [Image.new("L", (N, N), 255)] * 3 + [Image.fromarray(a)]).save(os.path.join(OUT, "Brilho.png"))
