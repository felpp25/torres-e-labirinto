"""Fundo das janelas da interface: metal negro envelhecido, 256 × 256, sem emenda (ScaleType Tile no Roblox). Ruído em
FFT (periódico por construção). Saída: lobby1-claude-code/hud/Fundo.png. Uso: python scripts/hud-fundo.py"""

import os

import numpy as np
from PIL import Image

N = 256
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "lobby1-claude-code", "hud", "Fundo.png")


def ruido(rng, expoente, estica=(1.0, 1.0)):
    fy, fx = np.meshgrid(np.fft.fftfreq(N), np.fft.fftfreq(N), indexing="ij")
    f = np.sqrt((fx * estica[0]) ** 2 + (fy * estica[1]) ** 2)
    f[0, 0] = 1
    espectro = np.fft.fft2(rng.standard_normal((N, N))) / f**expoente
    espectro[0, 0] = 0
    r = np.real(np.fft.ifft2(espectro))
    return r / np.abs(r).max()


rng = np.random.default_rng(1130)
manchas = ruido(rng, 1.7)
grao = ruido(rng, 0.6)
riscos = ruido(rng, 1.0, (0.25, 2.5))
v = 18 + manchas * 5 + grao * 4 + np.clip(riscos - 0.35, 0, 1) * 16
cor = np.stack([v * 1.06, v * 0.98, v * 0.9], -1)  # metal negro puxando para o quente (Modern Dark Fantasy, 30/11)
Image.fromarray(np.clip(cor, 0, 255).astype(np.uint8)).save(OUT)
print(OUT, v.min().round(1), v.max().round(1))
