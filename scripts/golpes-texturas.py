"""Texturas dos efeitos de golpe do Lutador (pedido do designer em 12/12: "ondas de soco saindo, bem chamativo").

O Roblox só traz partículas genéricas (fumaça, explosão realista); no estilo Stylized Fantasy da ART BIBLE os efeitos
são desenhos limpos, de borda firme. Todas as texturas são BRANCAS com alfa: o jogo tinge pela cor da arma
(ParticleEmitter.Color), então um desenho serve para todas as torres. Sobem pelo Open Cloud com assetType "Image"
(o id serve direto em Texture/Image, sem passar por Decal) e os ids ficam em
src/client/Controllers/AttackFxController.luau.

- FxAnel.png (256): onda de choque. Borda de fora firme e grossa, miolo que some para dentro (a onda "empurra o ar"),
  um anel fino por dentro e a espessura variando de leve em volta (traço à mão).
- FxEstrela.png (256): estrela de impacto de anime, pontas de tamanhos diferentes, mais clara no centro.
- FxRisco.png (64 x 256): risco de velocidade (afina nas duas pontas); partículas orientadas pela velocidade.
- FxPoeira.png (256): nuvem de poeira cartoon (círculos juntos, sombra embaixo); o jogo tinge com a cor do chão.
- FxFaisca.png (128): brilho de 4 pontas (Foco Interior).
- FxLinhas.png (512): linhas de foco de anime para a borda da tela nos golpes pesados (o meio fica livre).

Uso (na raiz do projeto):  python scripts/golpes-texturas.py
"""

from __future__ import annotations

import math
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "lobby1-claude-code", "modelos", "animacoes")
SS = 4  # supersampling: desenha 4x maior e reduz (borda firme sem serrilhado)
rng = np.random.default_rng(1212)


def grid(w: int, h: int) -> tuple[np.ndarray, np.ndarray]:
    """Coordenadas de -1 a 1 (centro = 0), já na resolução grande."""
    ys, xs = np.mgrid[0 : h * SS, 0 : w * SS].astype(np.float64)
    return (xs + 0.5) / (w * SS) * 2 - 1, (ys + 0.5) / (h * SS) * 2 - 1


def save(name: str, alpha: np.ndarray, shade: np.ndarray | None = None) -> None:
    """Grava branco (ou cinza de `shade`, 0..1) com o alfa dado, reduzindo do tamanho grande."""
    h, w = alpha.shape
    rgb = np.ones((h, w)) if shade is None else np.clip(shade, 0, 1)
    rgba = np.zeros((h, w, 4), dtype=np.float64)
    rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = rgb * 255
    rgba[..., 3] = np.clip(alpha, 0, 1) * 255
    image = Image.fromarray(rgba.astype(np.uint8), "RGBA").resize((w // SS, h // SS), Image.Resampling.LANCZOS)
    path = os.path.join(OUT_DIR, f"{name}.png")
    image.save(path)
    print(path, image.size)


def periodic_noise(angle: np.ndarray, waves: int, amount: float) -> np.ndarray:
    """Variação suave e fechada em volta do círculo (soma de senos com fases sorteadas)."""
    total = np.zeros_like(angle)
    for k in range(2, 2 + waves):
        total += math.sin(rng.random() * math.tau) * np.cos(k * angle + rng.random() * math.tau) / k
    return total * amount


def anel() -> None:
    x, y = grid(256, 256)
    r = np.hypot(x, y)
    a = np.arctan2(y, x)
    outer = 0.93 + periodic_noise(a, 4, 0.012)
    band = 0.085 + periodic_noise(a, 5, 0.035)
    inner_edge = outer - band
    alpha = np.zeros_like(r)
    # miolo que nasce do nada e cresce até a faixa
    fade = np.clip((r - (inner_edge - 0.42)) / 0.42, 0, 1) ** 2.2
    alpha = np.where(r < inner_edge, fade * 0.55, alpha)
    alpha = np.where((r >= inner_edge) & (r <= outer), 1.0, alpha)
    # anel fino por dentro
    thin = np.abs(r - (outer - 0.24)) < 0.016
    alpha = np.where(thin, np.maximum(alpha, 0.85), alpha)
    save("FxAnel", alpha)


def estrela() -> None:
    x, y = grid(256, 256)
    r = np.hypot(x, y)
    a = np.arctan2(y, x)
    spikes = 9
    lengths = 0.66 + rng.random(spikes) * 0.22
    lengths[::3] = 0.98  # três pontas compridas
    inner = 0.42
    # raio da borda em cada ângulo: sobe em linha reta até a ponta e desce até o vale
    step = math.tau / spikes
    pos = (a + math.pi) / step
    idx = np.floor(pos).astype(int) % spikes
    frac = pos - np.floor(pos)
    tip = lengths[idx]
    edge = np.where(frac < 0.5, inner + (tip - inner) * (frac / 0.5) ** 1.15, inner + (tip - inner) * ((1 - frac) / 0.5) ** 1.15)
    alpha = (r <= edge).astype(np.float64)
    # o centro mais claro que as pontas (o jogo tinge: o miolo fica quase branco, as pontas na cor)
    shade = 1.0 - 0.18 * np.clip(r / 0.98, 0, 1) ** 1.5
    save("FxEstrela", alpha, shade)


def risco() -> None:
    x, y = grid(64, 256)
    # largura máxima no meio, pontas finas; mais forte perto de uma ponta (a da frente)
    half = 0.9 * np.clip(1 - np.abs(y) ** 1.6, 0, 1) * (0.55 + 0.45 * (1 - y) / 2)
    alpha = (np.abs(x) <= half).astype(np.float64) * np.clip(1.15 - np.abs(y) ** 3, 0, 1)
    save("FxRisco", alpha)


def poeira() -> None:
    x, y = grid(256, 256)
    alpha = np.zeros_like(x)
    blobs = [(0.0, 0.12, 0.55), (-0.42, 0.25, 0.4), (0.44, 0.22, 0.42), (-0.2, -0.28, 0.42), (0.25, -0.3, 0.38),
             (0.0, -0.05, 0.5)]
    for bx, by, br in blobs:
        d = np.hypot(x - bx, y - by)
        alpha = np.maximum(alpha, (d <= br * 0.95).astype(np.float64))
    # sombra cartoon: a metade de baixo de cada bolha um tom mais escuro
    shade = np.where(y > 0.18 + 0.12 * np.sin(x * 4), 0.78, 1.0)
    save("FxPoeira", alpha, shade)


def faisca() -> None:
    x, y = grid(128, 128)
    ax, ay = np.abs(x), np.abs(y)
    # estrela de 4 pontas: |x|^p + |y|^p com p < 1 (lados curvos para dentro)
    p = 0.5
    alpha = ((ax**p + ay**p) <= 0.92**p).astype(np.float64)
    save("FxFaisca", alpha)


def linhas() -> None:
    x, y = grid(512, 512)
    r = np.hypot(x, y)
    a = np.arctan2(y, x)
    count = 46
    centers = np.sort(rng.random(count) * math.tau)
    widths = 0.012 + rng.random(count) * 0.03
    starts = 0.62 + rng.random(count) * 0.35
    alpha = np.zeros_like(r)
    for c, w, s in zip(centers, widths, starts):
        diff = np.abs((a - c + math.pi) % math.tau - math.pi)
        # cunha que afina para o centro
        width_here = w * np.clip((r - s) / 0.5, 0, 1)
        alpha = np.maximum(alpha, ((diff <= width_here) & (r >= s)).astype(np.float64))
    save("FxLinhas", alpha)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    anel()
    estrela()
    risco()
    poeira()
    faisca()
    linhas()


if __name__ == "__main__":
    main()
