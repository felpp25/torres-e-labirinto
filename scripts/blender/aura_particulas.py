"""Aura v4-v6 (13/12): texturas das partículas da aura no estilo do tutorial "How to Learn Roblox Aura VFX in 1 Hour"
(Twist VFX), que o designer mandou em `Referencias de VFX/`. A aura dele não é UMA forma: é uma nuvem de MUITAS
partículas pequenas numa cor só (mais o branco) em volta do corpo, brilhos grandes e fracos no meio, e coisas
deitadas no chão (ondas, brilho, círculo mágico, poeira que sobe). As texturas dele são de um pacote de terceiros
(ZonitoVisuals): aqui fazemos as nossas, no mesmo espírito.

Todas BRANCAS com alfa (o jogo tinge pelo ParticleEmitter.Color). Desenhadas em numpy com supersample (borda
lisa), salvas pelo Blender aberto (o designer acompanha; as imagens ficam abertas no Blender para ver).

    PAuraPonto      (256): ponto de luz macio (miolo forte, halo largo): os "espíritos" que flutuam
    PAuraOrbita     (256): ponto fora do centro: girando (RotSpeed), ele ORBITA
    PAuraBrasas     (512): nuvem de pontinhos de tamanhos diferentes (asset 71161576825488; SEM USO: no jogo virava
                    um monte de bolinhas e o designer pediu faíscas)
    PAuraEstrela    (256): estrela de 4 pontas com raios finos e miolo (cintila girando)
    PAuraLente      (512): brilho de lente: miolo, risco horizontal comprido e um anel fraco
    PAuraAnel       (512): anel fino com halo (onda no chão que cresce)
    PAuraNevoa      (512): brilho de névoa (nuvem macia que some na borda), deitado no chão
    PAuraLascas     (512, flipbook 2 x 2): lascas de cristal angulosas, borda clara (um desenho por partícula)
    PAuraRiscos     (256): três riscos verticais curtos (asset 136444336676718; SEM USO: no tutorial as linhas
                    subindo ficaram feias e saíram)
    PAuraRachadura  (512): rachaduras no chão (linha PRETA com halo claro; o jogo tinge só o halo)
    PAuraFaiscas    (512, flipbook 2 x 2): faíscas (cabeça quente em cima, cauda fina que afina). Asset
                    95658106498027; SEM USO desde a v6: o designer pediu eletricidade no lugar das faíscas
    PAuraRaios      (512, flipbook 2 x 2): raios VERTICAIS de ponta a ponta (deslocamento do ponto médio com
                    quebras secas, 1 ou 2 galhos). No jogo, `FlipbookMode.Random` a 20-30 quadros/s: o raio muda
                    de forma enquanto vive (o "tremor" elétrico). Asset 83759268338282
    PAuraArcos      (512, flipbook 2 x 2): arcos elétricos em meia elipse (envolvem o corpo pela frente ou por
                    trás; o jogo gira 180° o de trás). Asset 106124801875983
    PAuraFumaca     (1024, flipbook 4 x 4 em LAÇO): coluna de fumaça alta e fina feita de 6 fiapos que ondulam
                    (seno que sobe com o tempo: o 16º quadro emenda no 1º). Substitui a névoa redonda do corpo
                    ("muito redonda"). Asset 80734765117562

Roda DENTRO do Blender aberto pelo MCP:
    import aura_particulas as AP; AP.render_all()
ou sem janela:
    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/aura_particulas.py
Saída: lobby1-claude-code/modelos/animacoes/ (sobem com assetType "Image").
"""

import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lobby1_blender as LB  # noqa: E402

OUT = os.path.join(LB.ROOT, "lobby1-claude-code", "modelos", "animacoes")
TAU = math.pi * 2
SS = 2  # supersample


def grid(size):
    """Coordenadas de -1 a 1 (x para a direita, y para CIMA), já no tamanho do supersample."""
    n = size * SS
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    return x, -y


def down(a):
    """Volta do supersample para o tamanho final (média de SS x SS)."""
    h, w = a.shape[:2]
    return a.reshape(h // SS, SS, w // SS, SS, *a.shape[2:]).mean(axis=(1, 3))


def white(alpha, value=None):
    v = np.ones_like(alpha) if value is None else value
    return np.dstack([v, v, v, np.clip(alpha, 0, 1)])


def save_png(rgba, filename):
    """rgba (H, W, 4) de 0 a 1, linha 0 = topo. Fica aberta no Blender (Image Editor) com o mesmo nome."""
    h, w = rgba.shape[:2]
    old = bpy.data.images.get(filename)
    if old is not None:
        bpy.data.images.remove(old)
    img = bpy.data.images.new(filename, w, h, alpha=True)
    img.pixels.foreach_set(np.flipud(rgba).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, filename)
    img.file_format = "PNG"
    img.save()
    print("PNG", os.path.join(OUT, filename))


def value_noise(x, y, freq, seed, octaves=4):
    """Ruído de valor suave (fBm) em numpy, de 0 a 1."""
    rng = np.random.default_rng(seed)
    total = np.zeros_like(x)
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        f = freq * (2**o)
        table = rng.random((int(f) + 3, int(f) + 3))
        gx = (x * 0.5 + 0.5) * f
        gy = (y * 0.5 + 0.5) * f
        ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
        fx, fy = gx - ix, gy - iy
        sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        ix = np.clip(ix, 0, table.shape[1] - 2)
        iy = np.clip(iy, 0, table.shape[0] - 2)
        a = table[iy, ix] + (table[iy, ix + 1] - table[iy, ix]) * sx
        b = table[iy + 1, ix] + (table[iy + 1, ix + 1] - table[iy + 1, ix]) * sx
        total += (a + (b - a) * sy) * amp
        norm += amp
        amp *= 0.5
    return total / norm


# ---------------------------------------------------------------------------------------------------- texturas


def ponto(size=256):
    x, y = grid(size)
    r = np.hypot(x, y)
    a = 1.0 * np.exp(-((r / 0.16) ** 2)) + 0.5 * np.exp(-((r / 0.42) ** 2) * 1.2)
    a *= np.clip((1 - r) / 0.15, 0, 1)
    return white(down(a))


def orbita(size=256):
    x, y = grid(size)
    r = np.hypot(x - 0.55, y)
    a = 1.0 * np.exp(-((r / 0.1) ** 2)) + 0.45 * np.exp(-((r / 0.22) ** 2))
    return white(down(a))


def brasas(size=512, seed=3):
    x, y = grid(size)
    rng = np.random.default_rng(seed)
    a = np.zeros_like(x)
    for _ in range(16):
        ang, dist = rng.uniform(0, TAU), 0.8 * math.sqrt(rng.uniform(0, 1))
        cx, cy = dist * math.cos(ang), dist * math.sin(ang)
        rad = rng.uniform(0.012, 0.04)
        r = np.hypot(x - cx, y - cy)
        a = np.maximum(a, np.clip(1.4 - r / rad, 0, 1) ** 1.3 + 0.3 * np.exp(-((r / (rad * 3)) ** 2)))
    return white(down(a))


def estrela(size=256):
    x, y = grid(size)
    r = np.hypot(x, y)

    def ray(u, v, width, length):
        return np.exp(-((v / (width * (1 - np.clip(np.abs(u) / length, 0, 1)) + 1e-4)) ** 2)) * np.clip(
            1 - np.abs(u) / length, 0, 1
        )

    a = np.maximum(ray(x, y, 0.035, 0.95), ray(y, x, 0.035, 0.95))
    d1, d2 = (x + y) / math.sqrt(2), (x - y) / math.sqrt(2)
    a = np.maximum(a, 0.55 * np.maximum(ray(d1, d2, 0.025, 0.45), ray(d2, d1, 0.025, 0.45)))
    a = np.maximum(a, np.exp(-((r / 0.12) ** 2)))
    a += 0.25 * np.exp(-((r / 0.35) ** 2))
    return white(down(a))


def lente(size=512):
    x, y = grid(size)
    r = np.hypot(x, y)
    core = np.exp(-((r / 0.1) ** 2)) + 0.4 * np.exp(-((r / 0.3) ** 2))
    streak = np.exp(-((y / 0.018) ** 2)) * np.clip(1 - np.abs(x) / 0.98, 0, 1) ** 1.6
    vstreak = 0.35 * np.exp(-((x / 0.014) ** 2)) * np.clip(1 - np.abs(y) / 0.45, 0, 1) ** 2
    ring = 0.22 * np.exp(-(((r - 0.55) / 0.02) ** 2))
    return white(down(core + streak + vstreak + ring))


def anel(size=512):
    x, y = grid(size)
    r = np.hypot(x, y)
    a = np.exp(-(((r - 0.86) / 0.018) ** 2)) + 0.35 * np.exp(-(((r - 0.82) / 0.08) ** 2))
    a += 0.18 * np.exp(-(((r - 0.66) / 0.012) ** 2))  # um eco fino por dentro
    return white(down(a))


def nevoa(size=512, seed=9):
    x, y = grid(size)
    r = np.hypot(x, y)
    n = value_noise(x, y, 3, seed, octaves=5)
    swirl = value_noise(x + 0.3 * np.sin(3 * r), y, 6, seed + 1, octaves=3)
    a = np.exp(-((r / 0.55) ** 2) * 1.3) * (0.35 + 0.65 * np.clip((n - 0.3) / 0.45, 0, 1))
    a *= 0.8 + 0.2 * swirl
    a *= np.clip((1 - r) / 0.2, 0, 1)
    return white(down(a))


def _shard(x, y, cx, cy, ang, length, width, rng):
    """Lasca angulosa: polígono de 5 pontas (comprido e afiado), miolo 0,75, borda clara, um risco de luz."""
    ca, sa = math.cos(ang), math.sin(ang)
    u = (x - cx) * ca + (y - cy) * sa  # ao longo
    v = -(x - cx) * sa + (y - cy) * ca  # de lado
    # contorno por fatias: largura muda ao longo (losango torto)
    t = u / length
    k = rng.uniform(-0.25, 0.25)
    half = width * np.clip(np.where(t < k, (t + 1) / (k + 1), (1 - t) / (1 - k)), 0, 1)
    skew = 0.35 * width * t
    inside = (np.abs(t) <= 1) & (np.abs(v - skew) <= half)
    edge = np.abs(np.abs(v - skew) - half)
    rim = np.exp(-((edge / 0.012) ** 2)) * (np.abs(t) <= 1)
    shine = np.exp(-(((v - skew + 0.25 * half) / 0.01) ** 2)) * inside
    alpha = np.where(inside, 1.0, 0.0)
    alpha = np.maximum(alpha, rim * 0.9)
    value = np.where(inside, 0.75 + 0.25 * np.clip((v - skew) / (half + 1e-6), -1, 1) * 0.5, 1.0)
    value = np.clip(np.maximum(value, rim), 0, 1)
    value = np.maximum(value, shine)
    return alpha, value


def lascas(size=512, seed=5):
    """Flipbook 2 x 2: uma lasca grande e uma ou duas pequenas por quadro."""
    rng = np.random.default_rng(seed)
    cell = size // 2
    sheet = np.zeros((size, size, 4))
    for k in range(4):
        x, y = grid(cell)
        alpha = np.zeros_like(x)
        value = np.ones_like(x)
        pieces = [(0.0, 0.0, rng.uniform(0, TAU), rng.uniform(0.55, 0.75), rng.uniform(0.16, 0.24))]
        for _ in range(rng.integers(1, 3)):
            pieces.append((rng.uniform(-0.55, 0.55), rng.uniform(-0.55, 0.55), rng.uniform(0, TAU),
                           rng.uniform(0.18, 0.28), rng.uniform(0.06, 0.1)))
        for cx, cy, ang, length, width in pieces:
            a, v = _shard(x, y, cx, cy, ang, length, width, rng)
            take = a > alpha
            value = np.where(take, v, value)
            alpha = np.maximum(alpha, a)
        rgba = down(white(alpha, value))
        row, col = divmod(k, 2)
        sheet[row * cell : (row + 1) * cell, col * cell : (col + 1) * cell] = rgba
    return sheet


def riscos(size=256):
    x, y = grid(size)
    a = np.zeros_like(x)
    for cx, cy, h, w in ((-0.35, 0.25, 0.4, 0.035), (0.1, -0.2, 0.55, 0.045), (0.45, 0.35, 0.3, 0.03)):
        d = np.hypot((x - cx) / w, (y - cy) / h)
        a = np.maximum(a, np.clip(1.3 - d, 0, 1) + 0.25 * np.exp(-((d / 1.6) ** 2)))
    a *= np.clip((1 - np.abs(y)) / 0.15, 0, 1)  # nada encosta em cima e embaixo do quadro
    return white(down(a))


def rachadura(size=512, seed=11):
    """Rachaduras saindo do centro (vista de cima): galhos em zigue-zague que afinam, linha PRETA com um halo claro
    em volta (o jogo tinge o halo; o preto continua preto)."""
    rng = np.random.default_rng(seed)
    x, y = grid(size)
    line = np.zeros_like(x)
    glow = np.zeros_like(x)

    def seg_dist(a, b):
        ax, ay = a
        bx, by = b
        dx, dy = bx - ax, by - ay
        t = np.clip(((x - ax) * dx + (y - ay) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
        return np.hypot(x - (ax + t * dx), y - (ay + t * dy))

    def branch(start, angle, length, width, depth):
        pos = np.array(start, dtype=float)
        steps = rng.integers(4, 7)
        for k in range(steps):
            angle += rng.normal(0, 0.28)  # quebras secas, quase retas (com mais giro viravam raízes)
            seg = length / steps * rng.uniform(0.7, 1.3)
            nxt = pos + seg * np.array([math.cos(angle), math.sin(angle)])
            frac = k / steps
            wdt = width * (1 - 0.7 * frac)
            d = seg_dist(pos, nxt)
            line[:] = np.maximum(line, np.clip(1.5 - d / wdt, 0, 1))
            glow[:] = np.maximum(glow, np.exp(-((d / (wdt * 5)) ** 2)) * (1 - 0.6 * frac))
            if depth > 0 and k > 0 and rng.random() < 0.3:
                branch(nxt.copy(), angle + rng.choice([-1, 1]) * rng.uniform(0.5, 0.9), length * 0.4, wdt * 0.75,
                       depth - 1)
            pos = nxt

    for i in range(9):
        a0 = i / 9 * TAU + rng.uniform(-0.25, 0.25)
        branch(0.08 * np.array([math.cos(a0), math.sin(a0)]), a0, rng.uniform(0.6, 0.88), 0.02, 1)
    r = np.hypot(x, y)
    line = np.maximum(line, np.clip(1 - r / 0.12, 0, 1) * 0.85)
    glow = np.maximum(glow, np.exp(-((r / 0.2) ** 2)))
    fade = np.clip((0.98 - r) / 0.25, 0, 1)
    value = 1 - line
    alpha = np.clip(np.maximum(line, glow * 0.75) * fade, 0, 1)
    return down(np.dstack([value, value, value, alpha]))


def faiscas(size=512):
    """Flipbook 2 x 2 de faíscas (pedido do designer, 13/12: "passar a sensação de faíscas"): cabeça quente EM CIMA
    (com VelocityParallel o topo vai para onde a partícula voa) e cauda fina que afina e apaga para baixo; duas retas,
    duas curvas, comprimentos diferentes (cada partícula fica num desenho)."""
    x, y = grid(size)
    a = np.zeros_like(x)
    # (comprimento da cauda, grossura na cabeça, curva no fim da cauda), na ordem das células. 1ª versão (cauda até
    # 1,5 e caindo com potência 1,6, cabeça de halo 0,16) no jogo parecia bolinha: a cauda sumia de longe
    variants = [(1.6, 0.065, 0.0), (1.2, 0.06, 0.18), (1.7, 0.055, -0.14), (1.0, 0.07, 0.0)]
    for i, (length, width, curve) in enumerate(variants):
        cx = -0.5 if i % 2 == 0 else 0.5
        cy = 0.5 if i < 2 else -0.5
        u, v = (x - cx) * 2, (y - cy) * 2  # -1 a 1 dentro da célula
        inside = (np.abs(u) <= 1) & (np.abs(v) <= 1)
        head_v = 0.8
        t = (head_v - v) / length  # 0 na cabeça, 1 no fim da cauda
        tc = np.clip(t, 0, 1)
        d = np.abs(u - curve * tc**2)
        w = width * (1 - tc) ** 0.7 + 1e-4
        tail = np.exp(-((d / w) ** 2)) * (1 - tc) ** 0.9 * (t >= 0) * (t <= 1)
        r = np.hypot(u, v - head_v)
        head = np.exp(-((r / 0.045) ** 2)) + 0.22 * np.exp(-((r / 0.11) ** 2))
        edge = np.clip((1 - np.maximum(np.abs(u), np.abs(v))) / 0.08, 0, 1)
        a = np.where(inside, np.maximum(a, np.maximum(tail, head) * edge), a)
    return white(down(a))


def sheet(side, cell, fn):
    """Monta uma folha side x side de células `cell` px: fn(i, u, v) devolve o alfa da célula i (u, v de -1 a 1,
    v para CIMA, já no supersample). Ordem das células = a do flipbook do Roblox (linha a linha, de cima)."""
    n = cell * SS
    v, u = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    v = -v
    rows = []
    for r in range(side):
        rows.append(np.hstack([down(fn(r * side + c, u, v)) for c in range(side)]))
    return white(np.vstack(rows))


def _bolt(rng, a, b, rough, depth, decay=1.15):
    """Caminho de raio por deslocamento do ponto médio: lista de pontos de `a` até `b`. O desvio é proporcional a
    cada trecho e cai pouco por nível (`decay`): tronco quase reto com muitas quebras pequenas e secas (com desvio
    grande no 1º nível o raio dobrava em curvas largas e parecia galho)."""
    pts = [np.array(a, float), np.array(b, float)]
    for level in range(depth):
        out = [pts[0]]
        for p, q in zip(pts[:-1], pts[1:]):
            d = q - p
            normal = np.array([-d[1], d[0]])
            mid = (p + q) / 2 + normal * rng.normal(0, rough / (decay**level))
            out += [mid, q]
        pts = out
    return pts


def _stroke(u, v, pts, w0, w1, glow=5.0):
    """Alfa de um traço (polilinha): núcleo fino que vai de w0 a w1 e halo `glow` vezes mais largo."""
    core = np.zeros_like(u)
    halo = np.zeros_like(u)
    n = len(pts) - 1
    for k, (p, q) in enumerate(zip(pts[:-1], pts[1:])):
        d = q - p
        t = np.clip(((u - p[0]) * d[0] + (v - p[1]) * d[1]) / max(d @ d, 1e-9), 0, 1)
        dist = np.hypot(u - (p[0] + t * d[0]), v - (p[1] + t * d[1]))
        w = w0 + (w1 - w0) * (k + t) / n
        core = np.maximum(core, np.exp(-((dist / w) ** 2)))
        halo = np.maximum(halo, np.exp(-((dist / (w * glow)) ** 2)))
    return np.maximum(core, 0.4 * halo)


def _edge(u, v, margin=0.06):
    return np.clip((1 - np.maximum(np.abs(u), np.abs(v))) / margin, 0, 1)


def raios(size=512, seed=21):
    """Flipbook 2 x 2 de raios VERTICAIS (designer, 13/12: "elementos elétricos na aura, raios na vertical"): tronco em
    zigue-zague de baixo até em cima, com 1 ou 2 galhos. No jogo o quadro troca sozinho (FlipbookMode Random): o raio
    muda de forma enquanto vive, como eletricidade."""
    rng = np.random.default_rng(seed)

    def cell(i, u, v):
        a = (rng.uniform(-0.12, 0.12), -0.92)
        b = (rng.uniform(-0.12, 0.12), 0.92)
        trunk = _bolt(rng, a, b, 0.09, 6)
        alpha = _stroke(u, v, trunk, 0.03, 0.012)
        for _ in range(int(rng.integers(1, 3))):
            k = int(rng.integers(len(trunk) // 5, len(trunk) * 3 // 4))
            p = trunk[k]
            side = rng.choice([-1, 1])
            q = p + np.array([side * rng.uniform(0.25, 0.45), rng.uniform(0.15, 0.4)])
            alpha = np.maximum(alpha, 0.85 * _stroke(u, v, _bolt(rng, p, q, 0.12, 4), 0.018, 0.006))
        return alpha * _edge(u, v)

    return sheet(2, size // 2, cell)


def arcos(size=512, seed=33):
    """Flipbook 2 x 2 de arcos elétricos EM VOLTA do corpo: meia elipse deitada (a parte de baixo = a frente do anel,
    vista um pouco de cima) em zigue-zague, mais fina nas pontas. No jogo: um emissor na frente do corpo com estes
    arcos e outro atrás com os mesmos girados 180° (a parte de trás do anel)."""
    rng = np.random.default_rng(seed)

    def cell(i, u, v):
        rx, ry = rng.uniform(0.78, 0.88), rng.uniform(0.42, 0.55)
        a0 = math.radians(rng.uniform(165, 195))
        a1 = math.radians(rng.uniform(345, 375))
        angles = np.linspace(a0, a1, 26)
        pts = []
        for k, ang in enumerate(angles):
            jitter = 0 if k in (0, len(angles) - 1) else rng.normal(0, 0.03)
            pts.append(np.array([(rx + jitter) * math.cos(ang), (ry + jitter) * math.sin(ang)]))
        fine = [pts[0]]
        for p, q in zip(pts[:-1], pts[1:]):
            d = q - p
            fine += [(p + q) / 2 + np.array([-d[1], d[0]]) * rng.normal(0, 0.35), q]
        alpha = _stroke(u, v, fine, 0.012, 0.012)
        # mais grosso no meio do arco: um segundo traço por cima, só na metade do meio (as pontas ficam finas)
        middle = fine[len(fine) // 4 : len(fine) * 3 // 4 + 1]
        alpha = np.maximum(alpha, _stroke(u, v, middle, 0.022, 0.022))
        k =int(rng.integers(len(fine) // 3, len(fine) * 2 // 3))
        p = fine[k]
        q = p + np.array([rng.uniform(-0.15, 0.15), -rng.uniform(0.2, 0.35)])
        alpha = np.maximum(alpha, 0.8 * _stroke(u, v, _bolt(rng, p, q, 0.2, 3), 0.012, 0.005))
        return alpha * _edge(u, v)

    return sheet(2, size // 2, cell)


def fumaca(size=1024, frames=16):
    """Flipbook 4 x 4 EM LAÇO de uma coluna de fumaça alta que oscila (designer, 13/12: "a fumaça está muito redonda,
    deixe mais alongada na vertical, com sensação de oscilação"). Três fios que ondulam de um lado para o outro, com a
    onda subindo; o balanço cresce para cima, a base some aos poucos e o topo afina. Tudo é periódico na fase (seno
    de 2π × fase): o quadro 16 emenda no 1."""
    side = int(math.sqrt(frames))
    # fios: (balanço, ondas na altura, defasagem, grossura, peso). 1ª versão (3 fios grossos e um brilho que
    # pulsava) parecia uma corrente de bolhas; fios finos que se cruzam lêem como fumaça
    rng = np.random.default_rng(8)
    wisps = [
        (rng.uniform(0.1, 0.24), rng.uniform(0.7, 1.8), rng.uniform(0, TAU), rng.uniform(0.05, 0.1), rng.uniform(0.5, 1))
        for _ in range(6)
    ]

    def cell(i, u, v):
        phase = i / frames
        h = (v + 1) / 2  # 0 embaixo, 1 em cima
        a = 0.35 * np.exp(-((u / (0.28 * (1.1 - 0.6 * h))) ** 2))  # corpo macio no meio
        for amp, freq, off, width, weight in wisps:
            center = amp * (0.3 + 0.7 * h) * np.sin(TAU * (freq * h - phase) + off)
            w = width * (1.15 - 0.5 * h)
            a += weight * np.exp(-(((u - center) / w) ** 2))
        a = 1 - np.exp(-a * 0.9)  # soma que satura (sem caroço onde os fios se cruzam)
        base = np.clip((h - 0.02) / 0.22, 0, 1)
        top = np.clip((0.97 - h) / 0.5, 0, 1)
        return np.clip(a, 0, 1) * base**1.5 * top**1.4 * _edge(u, v, 0.1)

    return sheet(side, size // side, cell)


TEXTURES = {
    "PAuraRaios.png": raios,
    "PAuraArcos.png": arcos,
    "PAuraFumaca.png": fumaca,
    "PAuraFaiscas.png": faiscas,
    "PAuraPonto.png": ponto,
    "PAuraOrbita.png": orbita,
    "PAuraBrasas.png": brasas,
    "PAuraEstrela.png": estrela,
    "PAuraLente.png": lente,
    "PAuraAnel.png": anel,
    "PAuraNevoa.png": nevoa,
    "PAuraLascas.png": lascas,
    "PAuraRiscos.png": riscos,
    "PAuraRachadura.png": rachadura,
}


def render_all(names=None):
    os.makedirs(OUT, exist_ok=True)
    done = []
    for filename, fn in TEXTURES.items():
        if names and filename not in names:
            continue
        save_png(fn(), filename)
        done.append(os.path.join(OUT, filename))
    return done


if __name__ == "__main__":
    render_all()
