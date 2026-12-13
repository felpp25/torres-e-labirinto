"""Texturas dos efeitos de habilidade (VFX) das classes, refeitos em 13/12 a pedido do designer ("quero algo mais atual,
mais bem feito", com as técnicas dos tutoriais de VFX de anime do canal BlenderBuilder).

Todas BRANCAS com alfa (o jogo tinge: VertexColor/Color da malha, ParticleEmitter.Color, Beam.Color). Dois grupos:

1. Texturas das MALHAS de efeito (scripts/blender/vfx.py). A UV de cada malha foi feita para a sua textura:
   U = ao longo (arco do corte, volta do anel, comprimento do vento), V = através (de dentro para fora, de baixo para
   cima). Convenção do Blender: V = 0 embaixo da imagem.
   - VfxCorte (1024 x 256): lua de corte. Fio firme em V ~ 0,93, corpo que some para dentro com fiapos ("rasgado"),
     cauda (U = 0) apagada e cabeça (U ~ 0,9) forte.
   - VfxCorteFio (1024 x 128): só o fio branco (camada de núcleo por cima da cor).
   - VfxOnda (1024 x 128): anel de choque; repete em U. Borda forte por fora e riscos radiais por dentro.
   - VfxParede (512 x 256): parede de luz (cilindro); repete em U. Forte embaixo, raios verticais, topo em chamas.
   - VfxVento (1024 x 256): riscos de vento afinando nas pontas; repete em U (tornado, espiral, sino).
   - VfxEnergia (512 x 256): nervuras de energia (ruído "ridged"); repete nos dois eixos (esfera, domo).
   - VfxHex (512 x 256): colmeia do escudo; repete em U.
   - VfxRaio1..3 (512 x 128): raios com galhos para Beams (Stretch), três desenhos para piscar trocando.
   - VfxFeixe (256 x 64): miolo de feixe (laser) com ruído que corre (Beam.TextureSpeed).
2. Partículas (ParticleEmitter):
   - PFaisca (256): estrela de 4 pontas de anime com brilho.
   - PBrilho (128): brilho redondo.
   - PRisco (256): risco de velocidade VERTICAL (o alto da imagem vai para onde a partícula anda: VelocityParallel).
   - PFumaca (1024, flipbook 4 x 4): fumaça de desenho em dois tons que cresce e se desfaz (OneShot).
   - PFogo (1024, flipbook 4 x 4): língua de fogo de anime em dois tons, em laço (Loop).
   - PImpacto (512, flipbook 2 x 2): estrela de impacto que abre e se quebra (OneShot).
   - PEletrico (512, flipbook 2 x 2): faíscas elétricas (Random).

Saída: lobby1-claude-code/modelos/animacoes/ (pasta já liberada para upload no MCP). Sobem pelo Open Cloud com
assetType "Image" (o id serve direto em TextureID/Texture) e os ids ficam em scripts/classes-vfx-modelos.luau e em
src/client/Vfx.luau.

Uso (na raiz do projeto):  python scripts/vfx-texturas.py [nomes...]
"""

from __future__ import annotations

import math
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "lobby1-claude-code", "modelos", "animacoes")


# ----------------------------------------------------------------------------------------------- utilitários


def smooth(e0: float, e1: float, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def uv_grid(w: int, h: int, ss: int = 2):
    """u (0..1, esquerda -> direita) e v (0..1, de BAIXO para cima: convenção da UV do Blender)."""
    ys, xs = np.mgrid[0 : h * ss, 0 : w * ss].astype(np.float64)
    u = (xs + 0.5) / (w * ss)
    v = 1 - (ys + 0.5) / (h * ss)
    return u, v


def fft_noise(h: int, w: int, seed: int, beta: float = 2.0, stretch: tuple[float, float] = (1, 1)) -> np.ndarray:
    """Ruído que repete nos dois eixos (sai da FFT inversa), normalizado de 0 a 1. `stretch` > 1 num eixo deixa o
    ruído comprido nele (riscos): (sx, sy) multiplica a frequência daquele eixo (as altas somem: varia devagar)."""
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(h)[:, None] * h * stretch[1]
    fx = np.fft.fftfreq(w)[None, :] * w * stretch[0]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1
    amp = 1 / f ** (beta / 2)
    amp[0, 0] = 0
    phase = rng.uniform(0, 2 * math.pi, (h, w))
    field = np.real(np.fft.ifft2(amp * np.exp(1j * phase)))
    field -= field.min()
    return field / max(field.max(), 1e-9)


def save(name: str, alpha: np.ndarray, shade: np.ndarray | None = None, size: tuple[int, int] | None = None) -> None:
    h, w = alpha.shape
    rgb = np.ones((h, w)) if shade is None else np.clip(shade, 0, 1)
    rgba = np.zeros((h, w, 4))
    rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = rgb * 255
    rgba[..., 3] = np.clip(alpha, 0, 1) * 255
    image = Image.fromarray(rgba.astype(np.uint8), "RGBA")
    if size is not None and image.size != size:
        image = image.resize(size, Image.Resampling.LANCZOS)
    path = os.path.join(OUT_DIR, f"{name}.png")
    image.save(path)
    print(path, image.size)


def resample(field: np.ndarray, u: np.ndarray, v: np.ndarray) -> np.ndarray:
    """Lê `field` (que repete) nas coordenadas u, v (0..1, v de baixo para cima), vizinho mais perto."""
    h, w = field.shape
    xi = (np.floor(u * w).astype(int)) % w
    yi = (np.floor((1 - v) * h).astype(int)) % h
    return field[yi, xi]


# ----------------------------------------------------------------------------------------------- malhas


def vfx_corte() -> None:
    w, h, ss = 1024, 256, 2
    u, v = uv_grid(w, h, ss)
    streak = fft_noise(h * ss, w * ss, 11, beta=2.2, stretch=(14, 1))  # comprido em U: fiapos ao longo do arco
    fine = fft_noise(h * ss, w * ss, 12, beta=1.6, stretch=(30, 1))
    s = smooth(0.3, 0.75, 0.65 * streak + 0.35 * fine)
    rim = smooth(0.80, 0.925, v) * (1 - smooth(0.955, 1.0, v))
    # borda de dentro rasgada: o corpo começa mais alto onde o ruído é fraco
    inner = smooth(0.05 + 0.35 * (1 - streak), 0.45 + 0.35 * (1 - streak), v)
    body = (v**0.9) * inner * (1 - smooth(0.96, 1.0, v))
    along_body = smooth(0.0, 0.8, u) ** 1.2
    along_rim = smooth(0.02, 0.55, u)
    head = 1 - smooth(0.9, 1.0, u)  # a cabeça afina até sumir na ponta
    alpha = (rim * along_rim * 1.05 + body * (0.3 + 0.7 * s) * along_body) * head
    shade = 0.78 + 0.22 * np.clip(rim * 1.3, 0, 1)
    save("VfxCorte", alpha, shade, (w, h))


def vfx_corte_fio() -> None:
    w, h, ss = 1024, 128, 2
    u, v = uv_grid(w, h, ss)
    # o mesmo V do VfxCorte (malha igual): fio em ~0,93, quase sem corpo
    line = np.exp(-(((v - 0.925) / 0.022) ** 2))
    glow = np.exp(-(((v - 0.91) / 0.07) ** 2)) * 0.35
    breaks = smooth(0.25, 0.55, fft_noise(h * ss, w * ss, 21, beta=2.0, stretch=(40, 4)))
    along = smooth(0.15, 0.85, u) ** 1.6 * (1 - smooth(0.92, 1.0, u))
    alpha = (line * (0.55 + 0.45 * breaks) + glow) * along
    save("VfxCorteFio", alpha, None, (w, h))


def vfx_onda() -> None:
    w, h, ss = 1024, 128, 2
    u, v = uv_grid(w, h, ss)
    rays = fft_noise(h * ss, w * ss, 31, beta=2.0, stretch=(1, 10))  # comprido em V: riscos radiais
    gaps = fft_noise(h * ss, w * ss, 32, beta=2.6, stretch=(3, 50))  # varia só em U: arcos mais fracos
    rim = smooth(0.72, 0.9, v) * (1 - smooth(0.93, 1.0, v))
    inner = (v**2.2) * smooth(0.3, 0.75, rays) * 0.75
    alpha = (rim * (0.55 + 0.45 * smooth(0.25, 0.6, gaps)) + inner) * (1 - smooth(0.96, 1.0, v))
    shade = 0.8 + 0.2 * rim
    save("VfxOnda", alpha, shade, (w, h))


def vfx_parede() -> None:
    w, h, ss = 512, 256, 2
    u, v = uv_grid(w, h, ss)
    rays = fft_noise(h * ss, w * ss, 41, beta=2.0, stretch=(1, 12))  # raios verticais
    top = fft_noise(h * ss, w * ss, 42, beta=2.4, stretch=(1.5, 40))  # recorte do topo (varia em U)
    edge = 0.45 + 0.45 * top
    fade = (1 - v) ** 1.25 * (1 - smooth(edge - 0.15, edge + 0.1, v))
    base = np.exp(-((v / 0.07) ** 2))
    alpha = fade * (0.35 + 0.65 * smooth(0.3, 0.8, rays)) + base * 0.9
    shade = 0.8 + 0.2 * np.clip(base + (1 - v) * 0.3, 0, 1)
    save("VfxParede", alpha, shade, (w, h))


def vfx_vento() -> None:
    w, h, ss = 1024, 256, 2
    u, v = uv_grid(w, h, ss)
    rng = np.random.default_rng(51)
    acc = np.zeros_like(u)
    for _ in range(46):
        vc = rng.uniform(0.08, 0.92)
        thick = rng.uniform(0.006, 0.022)
        start = rng.uniform(0, 1)
        length = rng.uniform(0.18, 0.55)
        strength = rng.uniform(0.45, 1.0)
        along = ((u - start) % 1.0) / length
        inside = (along >= 0) & (along <= 1)
        taper = np.where(inside, np.sin(np.pi * np.clip(along, 0, 1)) ** 0.8 * (0.35 + 0.65 * np.clip(along, 0, 1)), 0)
        # o risco afina nas pontas (a grossura acompanha o "taper")
        local = thick * (0.35 + 0.65 * taper)
        acc += strength * taper * np.exp(-(((v - vc) / np.maximum(local, 1e-4)) ** 2))
    envelope = smooth(0.0, 0.18, v) * (1 - smooth(0.82, 1.0, v))
    haze = fft_noise(h * ss, w * ss, 52, beta=2.0, stretch=(8, 1)) * 0.22
    alpha = np.clip(acc, 0, 1) * envelope + haze * envelope
    save("VfxVento", alpha, None, (w, h))


def vfx_energia() -> None:
    w, h, ss = 512, 256, 2
    # linhas de nível de dois ruídos suaves: nervuras finas que se cruzam (cáustica de energia)
    n1 = fft_noise(h * ss, w * ss, 61, beta=3.4, stretch=(0.5, 1))
    n2 = fft_noise(h * ss, w * ss, 62, beta=3.0, stretch=(0.5, 1))
    m1, m2 = np.median(n1), np.median(n2)
    ridge1 = np.exp(-(((n1 - m1) / 0.018) ** 2))
    ridge2 = np.exp(-(((n2 - m2) / 0.012) ** 2))
    alpha = np.clip(0.14 + 0.9 * ridge1 + 0.6 * ridge2, 0, 1)
    shade = 0.82 + 0.18 * np.clip(ridge1 * 1.5, 0, 1)
    save("VfxEnergia", alpha, shade, (w, h))


def vfx_hex() -> None:
    w, h, ss = 512, 256, 2
    u, v = uv_grid(w, h, ss)
    cols = 16  # repete em U: 16 colunas na volta inteira
    x = u * cols
    y = v * cols * (h / w) * 2 / math.sqrt(3) * 1.5  # mesma proporção nos dois eixos da esfera (U = 360°, V = 180°)
    # distância até a borda do hexágono: duas grades deslocadas, vale a mais perto
    ax = x % 1 - 0.5
    ay = y % math.sqrt(3) - math.sqrt(3) / 2
    bx = (x + 0.5) % 1 - 0.5
    by = (y + math.sqrt(3) / 2) % math.sqrt(3) - math.sqrt(3) / 2
    da = np.maximum(np.abs(ax), np.abs(ax) * 0.5 + np.abs(ay) * math.sqrt(3) / 2)
    db = np.maximum(np.abs(bx), np.abs(bx) * 0.5 + np.abs(by) * math.sqrt(3) / 2)
    d = np.minimum(da, db)  # 0 no centro da célula, 0,5 na borda
    line = smooth(0.43, 0.49, d)
    glow = smooth(0.3, 0.5, d) * 0.3
    pulse = fft_noise(h * ss, w * ss, 71, beta=2.6)
    alpha = np.clip(0.1 + line * (0.6 + 0.4 * pulse) + glow, 0, 1)
    save("VfxHex", alpha, None, (w, h))


def bolt_polyline(rng, a, b, depth: int, jitter: float) -> list:
    pts = [a, b]
    for level in range(depth):
        new = [pts[0]]
        for p, q in zip(pts[:-1], pts[1:]):
            mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
            seg = math.hypot(q[0] - p[0], q[1] - p[1])
            nx, ny = -(q[1] - p[1]) / max(seg, 1e-9), (q[0] - p[0]) / max(seg, 1e-9)
            off = rng.normal(0, jitter * seg)
            new.append((mid[0] + nx * off, mid[1] + ny * off))
            new.append(q)
        pts = new
    return pts


def seg_distance(px, py, pts) -> np.ndarray:
    d = np.full(px.shape, 1e9)
    for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
        dx, dy = x1 - x0, y1 - y0
        length2 = dx * dx + dy * dy + 1e-12
        t = np.clip(((px - x0) * dx + (py - y0) * dy) / length2, 0, 1)
        d = np.minimum(d, np.hypot(px - (x0 + t * dx), py - (y0 + t * dy)))
    return d


def vfx_raio(index: int) -> None:
    w, h, ss = 512, 128, 2
    u, v = uv_grid(w, h, ss)
    aspect = w / h
    px, py = u * aspect, v
    rng = np.random.default_rng(80 + index)
    main = bolt_polyline(rng, (0.0, 0.5), (aspect, 0.5), 7, 0.07)
    spread = max(abs(y - 0.5) for _, y in main)
    main = [(x, 0.5 + (y - 0.5) * min(1, 0.3 / max(spread, 1e-6))) for x, y in main]  # cabe na faixa sem achatar
    d = seg_distance(px, py, main)
    branches = []
    for _ in range(4):
        k = rng.integers(len(main) // 6, len(main) * 5 // 6)
        sx, sy = main[k]
        ang = rng.uniform(-0.9, 0.9)
        length = rng.uniform(0.35, 0.8)
        end = (sx + math.cos(ang) * length, min(max(sy + math.sin(ang) * length * 0.6, 0.08), 0.92))
        branch = bolt_polyline(rng, (sx, sy), end, 5, 0.12)
        branches.append(branch)
    db = np.full(px.shape, 1e9)
    for branch in branches:
        db = np.minimum(db, seg_distance(px, py, branch))
    core = np.exp(-((d / 0.012) ** 2)) + 0.7 * np.exp(-((db / 0.007) ** 2))
    glow = 0.45 * np.exp(-((d / 0.06) ** 2)) + 0.25 * np.exp(-((db / 0.035) ** 2))
    alpha = np.clip(core + glow, 0, 1)
    shade = 0.75 + 0.25 * np.clip(core, 0, 1)
    save(f"VfxRaio{index}", alpha, shade, (w, h))


def vfx_feixe() -> None:
    w, h, ss = 256, 64, 2
    u, v = uv_grid(w, h, ss)
    flow = fft_noise(h * ss, w * ss, 91, beta=2.0, stretch=(6, 1))
    core = np.exp(-(((v - 0.5) / 0.09) ** 2))
    halo = np.exp(-(((v - 0.5) / 0.3) ** 2)) * (0.3 + 0.5 * smooth(0.3, 0.8, flow))
    alpha = np.clip(core + halo, 0, 1)
    shade = 0.8 + 0.2 * core
    save("VfxFeixe", alpha, shade, (w, h))


# ----------------------------------------------------------------------------------------------- partículas


def centered(n: int, ss: int = 2):
    ys, xs = np.mgrid[0 : n * ss, 0 : n * ss].astype(np.float64)
    x = (xs + 0.5) / (n * ss) - 0.5
    y = 0.5 - (ys + 0.5) / (n * ss)  # y para cima
    return x, y


def p_faisca() -> None:
    n = 256
    x, y = centered(n)
    p = 0.55
    star = (np.abs(x) ** p + np.abs(y) ** p) ** (1 / p)
    shape = 1 - smooth(0.12, 0.5, star)
    core = np.exp(-((np.hypot(x, y) / 0.06) ** 2))
    glow = np.exp(-((np.hypot(x, y) / 0.2) ** 2)) * 0.35
    alpha = np.clip(shape * 1.1 + core + glow, 0, 1)
    save("PFaisca", alpha, None, (n, n))


def p_brilho() -> None:
    n = 128
    x, y = centered(n)
    r = np.hypot(x, y)
    alpha = np.clip(np.exp(-((r / 0.2) ** 2)) * 0.85 + np.exp(-((r / 0.07) ** 2)) * 0.6, 0, 1) * (1 - smooth(0.45, 0.5, r))
    save("PBrilho", alpha, None, (n, n))


def p_risco() -> None:
    n = 256
    x, y = centered(n)
    t = np.clip(y + 0.5, 0, 1)  # 0 embaixo (cauda), 1 em cima (cabeça)
    taper = np.sin(np.pi * t) ** 0.6 * (0.3 + 0.7 * t)
    width = 0.018 * (0.3 + 0.7 * taper)
    alpha = np.exp(-((x / np.maximum(width, 1e-4)) ** 2)) * taper
    alpha += np.exp(-((x / 0.08) ** 2)) * taper * 0.15
    save("PRisco", np.clip(alpha, 0, 1), None, (n, n))


def cloud_density(x, y, rng, puffs: int, radius: float) -> np.ndarray:
    d = np.zeros_like(x)
    for _ in range(puffs):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0, radius * 0.6)
        cx, cy = math.cos(a) * r, math.sin(a) * r * 0.8
        rr = radius * rng.uniform(0.45, 0.75)
        d = np.maximum(d, 1 - np.hypot(x - cx, y - cy) / rr)
    return d


def p_fumaca() -> None:
    cell, grid, ss = 256, 4, 2
    out_a = np.zeros((cell * grid * ss, cell * grid * ss))
    out_s = np.zeros_like(out_a)
    x, y = centered(cell, ss)
    erosion = fft_noise(cell * ss, cell * ss, 102, beta=2.4)
    for f in range(grid * grid):
        t = f / (grid * grid - 1)
        grow = 0.6 + 0.4 * (1 - (1 - t) ** 2)
        xs, ys = x / grow, (y - 0.05 * t) / grow  # cresce e sobe um pouco
        dens = cloud_density(xs, ys, np.random.default_rng(101), 8, 0.47)
        threshold = 0.02 + 0.85 * t**1.4  # se desfaz por dentro do ruído
        alpha = smooth(threshold, threshold + 0.06, dens * 0.6 + erosion * 0.55)
        alpha *= smooth(0.0, 0.04, dens)
        # dois tons: luz de cima-esquerda (claro) e sombra (mais escuro) com borda seca
        light = smooth(-0.02, 0.02, (x + y * 1.2) / grow + 0.05 - dens * 0.15)
        shade = 0.7 + 0.3 * light
        r0, c0 = (f // grid) * cell * ss, (f % grid) * cell * ss
        out_a[r0 : r0 + cell * ss, c0 : c0 + cell * ss] = alpha
        out_s[r0 : r0 + cell * ss, c0 : c0 + cell * ss] = shade
    save("PFumaca", out_a, out_s, (cell * grid, cell * grid))


def p_fogo() -> None:
    cell, grid, ss = 256, 4, 2
    out_a = np.zeros((cell * grid * ss, cell * grid * ss))
    out_s = np.zeros_like(out_a)
    x, y = centered(cell, ss)
    period = cell * ss
    noise = fft_noise(period, period, 111, beta=3.6)  # suave e repete em y: o fogo "sobe" em laço
    tongues = fft_noise(period, period, 112, beta=3.0, stretch=(1, 3))  # línguas compridas na vertical
    for f in range(grid * grid):
        phase = f / (grid * grid)
        yy = ((y + 0.5) - phase) % 1.0
        nv = resample(noise, x + 0.5, yy)
        nt = resample(tongues, x + 0.5, yy)
        # gota de anime: fundo redondo (até 30% da altura), lados côncavos até uma ponta fina que balança com o ruído;
        # a borda treme mais em cima e o topo se abre em línguas
        height = y + 0.5  # 0 embaixo, 1 em cima

        def drop(scale: float, lift: float):
            h2 = (height - lift) / scale
            bottom = 0.28 * np.sqrt(np.clip(1 - ((0.3 - h2) / 0.3) ** 2, 0, 1))
            top = 0.28 * np.clip((1 - h2) / 0.7, 0, 1) ** 1.7
            return np.where(h2 < 0.3, bottom, top) * scale * (h2 >= 0)

        sway = (nv - 0.5) * 0.34 * height**1.5
        wobble = sway + (nt - 0.5) * 0.08 * height
        alpha = smooth(-0.006, 0.006, drop(0.95, 0.03) - np.abs(x + wobble))
        core = smooth(-0.006, 0.006, drop(0.55, 0.05) - np.abs(x + wobble * 0.6))
        shade = 0.72 + 0.28 * core
        r0, c0 = (f // grid) * cell * ss, (f % grid) * cell * ss
        out_a[r0 : r0 + cell * ss, c0 : c0 + cell * ss] = alpha
        out_s[r0 : r0 + cell * ss, c0 : c0 + cell * ss] = shade
    save("PFogo", out_a, out_s, (cell * grid, cell * grid))


def p_impacto() -> None:
    cell, grid, ss = 256, 2, 2
    out_a = np.zeros((cell * grid * ss, cell * grid * ss))
    x, y = centered(cell, ss)
    r = np.hypot(x, y)
    theta = np.arctan2(y, x)
    rng = np.random.default_rng(121)
    spikes = 11
    lengths = rng.uniform(0.75, 1.0, spikes)
    k = (theta / (2 * math.pi) * spikes) % spikes
    i0 = np.floor(k).astype(int) % spikes
    frac = k - np.floor(k)
    tip = lengths[i0]
    # perfil de estrela: ponta no meio de cada setor
    star_r = 0.12 + (tip * 0.36 - 0.12) * (1 - np.abs(2 * frac - 1)) ** 1.6
    for f in range(grid * grid):
        t = f / (grid * grid - 1)
        scale = 0.55 + 0.45 * t
        outer = smooth(-0.01, 0.01, star_r * scale - r)
        hole = smooth(-0.01, 0.01, r - star_r * scale * (0.0 + 0.85 * t**1.2)) if t > 0 else 1
        alpha = outer * hole
        if f == grid * grid - 1:
            alpha *= smooth(0.4, 0.6, fft_noise(cell * ss, cell * ss, 122, beta=1.6))
        r0, c0 = (f // grid) * cell * ss, (f % grid) * cell * ss
        out_a[r0 : r0 + cell * ss, c0 : c0 + cell * ss] = alpha
    save("PImpacto", out_a, None, (cell * grid, cell * grid))


def p_eletrico() -> None:
    cell, grid, ss = 256, 2, 2
    out_a = np.zeros((cell * grid * ss, cell * grid * ss))
    x, y = centered(cell, ss)
    for f in range(grid * grid):
        rng = np.random.default_rng(131 + f)
        d = np.full(x.shape, 1e9)
        for _ in range(3):
            ang = rng.uniform(0, 2 * math.pi)
            length = rng.uniform(0.3, 0.45)
            pts = bolt_polyline(rng, (0.0, 0.0), (math.cos(ang) * length, math.sin(ang) * length), 4, 0.3)
            d = np.minimum(d, seg_distance(x, y, pts))
        alpha = np.clip(np.exp(-((d / 0.01) ** 2)) + 0.4 * np.exp(-((d / 0.04) ** 2)), 0, 1)
        alpha *= 1 - smooth(0.4, 0.5, np.hypot(x, y))
        r0, c0 = (f // grid) * cell * ss, (f % grid) * cell * ss
        out_a[r0 : r0 + cell * ss, c0 : c0 + cell * ss] = alpha
    save("PEletrico", out_a, None, (cell * grid, cell * grid))


ALL = {
    "VfxCorte": vfx_corte,
    "VfxCorteFio": vfx_corte_fio,
    "VfxOnda": vfx_onda,
    "VfxParede": vfx_parede,
    "VfxVento": vfx_vento,
    "VfxEnergia": vfx_energia,
    "VfxHex": vfx_hex,
    "VfxRaio1": lambda: vfx_raio(1),
    "VfxRaio2": lambda: vfx_raio(2),
    "VfxRaio3": lambda: vfx_raio(3),
    "VfxFeixe": vfx_feixe,
    "PFaisca": p_faisca,
    "PBrilho": p_brilho,
    "PRisco": p_risco,
    "PFumaca": p_fumaca,
    "PFogo": p_fogo,
    "PImpacto": p_impacto,
    "PEletrico": p_eletrico,
}

if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    names = sys.argv[1:] or list(ALL)
    for name in names:
        ALL[name]()
