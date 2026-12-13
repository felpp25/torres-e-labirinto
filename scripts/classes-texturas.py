"""Texturas dos efeitos do Guerreiro, do Mago e do Arqueiro (pedido do designer em 13/12: cortes com aura, auras de
chama translúcida, círculo mágico, asas de Ícaro).

Mesmo padrão do scripts/golpes-texturas.py: desenhos limpos, BRANCOS com alfa; o jogo tinge (ParticleEmitter.Color,
ImageColor3). Sobem pelo Open Cloud com assetType "Image" e os ids ficam em src/client/Controllers/ClassFxController.luau.

- FxLua.png (512 x 256): corte em lua crescente, simétrica. Borda de fora firme e clara (o fio da lâmina), corpo
  translúcido que some para dentro; a direção do corte vem da varredura animada no jogo (UIGradient).
- FxRuna.png (512): círculo mágico (dois anéis, marcas rúnicas entre eles, dois quadrados cruzados por dentro).
- FxPena.png (128 x 256): pena (asas de Ícaro e penas que caem).
- FxChama.png (128 x 256): língua de fogo estilizada, ponta para cima (auras de chama translúcida).

Uso (na raiz do projeto):  python scripts/classes-texturas.py
"""

from __future__ import annotations

import math
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "lobby1-claude-code", "modelos", "animacoes")  # pasta liberada para upload no MCP
SS = 4  # supersampling: desenha 4x maior e reduz (borda firme sem serrilhado)
rng = np.random.default_rng(1312)


def grid(w: int, h: int) -> tuple[np.ndarray, np.ndarray]:
    """Coordenadas em unidades de altura: y de -0,5 a 0,5 e x proporcional (sem esticar círculos)."""
    ys, xs = np.mgrid[0 : h * SS, 0 : w * SS].astype(np.float64)
    scale = h * SS
    return (xs + 0.5 - w * SS / 2) / scale, (ys + 0.5 - h * SS / 2) / scale


def save(name: str, alpha: np.ndarray, shade: np.ndarray | None = None) -> None:
    h, w = alpha.shape
    rgb = np.ones((h, w)) if shade is None else np.clip(shade, 0, 1)
    rgba = np.zeros((h, w, 4), dtype=np.float64)
    rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = rgb * 255
    rgba[..., 3] = np.clip(alpha, 0, 1) * 255
    image = Image.fromarray(rgba.astype(np.uint8), "RGBA").resize((w // SS, h // SS), Image.Resampling.LANCZOS)
    path = os.path.join(OUT_DIR, f"{name}.png")
    image.save(path)
    print(path, image.size)


def smooth(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


def lua() -> None:
    """Lua crescente: círculo de fora menos o mesmo círculo descido (a grossura é a descida, no meio)."""
    x, y = grid(512, 256)  # x de -1 a 1, y de -0,5 a 0,5
    radius = 0.9825  # passa pelo topo (0, -0,46) e pelas pontas (+-0,98, 0,45)
    cy = radius - 0.46
    thick = 0.3
    d_out = np.hypot(x, y - cy)
    d_in = np.hypot(x, y - cy - thick)
    inside = (d_out <= radius) & (d_in > radius)
    # profundidade: 0 no fio (borda de fora), 1 na borda de dentro
    to_edge = radius - d_out
    to_inner = d_in - radius
    depth = np.clip(to_edge / np.maximum(to_edge + to_inner, 1e-6), 0, 1)
    edge = depth < 0.22
    body = 0.8 * (1 - smooth(0.2, 1.0, depth)) + 0.12
    alpha = np.where(inside, np.where(edge, 1.0, body), 0.0)
    # dois fios finos por dentro (traço de anime)
    for at in (0.45, 0.68):
        line = np.abs(depth - at) < 0.03
        alpha = np.where(inside & line, np.maximum(alpha, 0.7), alpha)
    # simétrica: as duas pontas afinam e somem um pouco (a direção do corte vem da varredura animada no jogo)
    alpha *= smooth(1.0, 0.7, np.abs(x))
    shade = 1.0 - 0.22 * depth
    save("FxLua", alpha, shade)


def runa() -> None:
    x, y = grid(512, 512)  # -0,5 a 0,5
    r = np.hypot(x, y) * 2  # 0 no centro, 1 na borda
    a = np.arctan2(y, x)
    alpha = np.zeros_like(r)
    alpha = np.where(np.abs(r - 0.95) < 0.025, 1.0, alpha)
    alpha = np.where(np.abs(r - 0.76) < 0.014, 1.0, alpha)
    alpha = np.where(np.abs(r - 0.3) < 0.012, 1.0, alpha)
    # marcas rúnicas entre os anéis: traços de tamanhos e ângulos sorteados
    marks = 24
    for k in range(marks):
        center = k / marks * math.tau
        diff = (a - center + math.pi) % math.tau - math.pi
        arc = diff * 0.855  # comprimento do arco no raio do meio
        kind = rng.integers(0, 3)
        if kind == 0:  # traço reto
            hit = (np.abs(arc) < 0.012) & (np.abs(r - 0.855) < 0.06)
        elif kind == 1:  # traço com um galho
            hit = ((np.abs(arc) < 0.011) & (np.abs(r - 0.855) < 0.06)) | (
                (np.abs(arc - (r - 0.855) * 0.6 - 0.015) < 0.01) & (r > 0.85) & (r < 0.905)
            )
        else:  # losango pequeno
            hit = (np.abs(arc) / 0.03 + np.abs(r - 0.855) / 0.05) < 1
        alpha = np.where(hit, 1.0, alpha)
    # dois quadrados cruzados (estrela de oito pontas, sem símbolo religioso)
    for turn in (0.0, math.pi / 4):
        for k in range(4):
            angle = turn + k * math.tau / 4
            nx, ny = math.cos(angle), math.sin(angle)
            dist = x * 2 * nx + y * 2 * ny  # distância à reta do lado, na direção da normal
            side = np.abs(dist - 0.535) < 0.011
            alpha = np.where(side & (r < 0.762), 1.0, alpha)
    # miolo com brilho suave
    alpha = np.maximum(alpha, 0.25 * (1 - smooth(0.0, 0.3, r)))
    save("FxRuna", alpha)


def pena() -> None:
    x, y = grid(128, 256)  # x -0,25..0,25, y -0,5..0,5 (ponta em cima)
    t = (y + 0.47) / 0.94  # 0 na ponta, 1 na base
    # meia largura da pena ao longo do comprimento: cresce rápido e afina devagar até o cálamo
    half = 0.15 * np.sin(np.clip(t, 0, 1) ** 0.7 * math.pi) * np.where(t > 0.85, smooth(1.0, 0.85, t), 1)
    # entalhes (barbas separadas) dos dois lados
    notch = np.zeros_like(x)
    for at in (0.3, 0.52, 0.68):
        notch = np.maximum(notch, (np.abs(t - at - x * 0.5) < 0.012).astype(np.float64))
    vane = (np.abs(x - 0.02 * np.sin(t * 3)) <= half) & (notch < 0.5)
    shaft = (np.abs(x) < 0.008 + 0.006 * t) & (t > 0.03) & (t < 1.0)
    alpha = np.where(vane | shaft, 1.0, 0.0)
    shade = np.where(shaft, 0.7, 1.0 - 0.15 * np.abs(x) / 0.15)
    save("FxPena", alpha, shade)


def chama() -> None:
    x, y = grid(128, 256)
    t = (y + 0.48) / 0.96  # 0 na ponta (em cima), 1 na base
    # gota: larga embaixo, ponta fina em cima e balançando para o lado
    sway = 0.05 * np.sin((1 - t) * 4.2) * (1 - t)
    half = 0.23 * np.clip(t, 0, 1) ** 1.25 * np.where(t > 0.8, np.sqrt(np.clip((1.02 - t) / 0.22, 0, 1)), 1)
    body = np.abs(x - sway) <= half
    # língua menor por dentro (um tom mais claro no miolo)
    inner = np.abs(x - sway * 0.6) <= half * 0.5 * smooth(0.25, 0.6, t)
    alpha = body.astype(np.float64)
    shade = np.where(inner, 1.0, 0.82)
    save("FxChama", alpha, shade)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    lua()
    runa()
    pena()
    chama()


if __name__ == "__main__":
    main()
