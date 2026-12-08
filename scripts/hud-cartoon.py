"""Peças da interface "Cartoon Fantasy RPG" (ART BIBLE de 07/12; escolha do designer: pergaminho com rosa, azul e menta
pastel). Tudo desenhado por código, no estilo da prévia aprovada (lobby1-claude-code/art-direction/previas/
"previa - pergaminho rosa azul menta.png"): contorno escuro grosso, cor chapada com brilho em cima e beiço mais escuro
embaixo.

As peças coloridas saem em TONS DE CINZA para tingir no Roblox (ImageColor3 multiplica): o corpo é quase branco, o
beiço é cinza médio e o contorno fica escuro com qualquer cor. Desenhadas no dobro do tamanho (SliceScale 0,5 = o
tamanho da prévia). Saída: lobby1-claude-code/hud/kit-cartoon/*.png; as medidas (tamanho e SliceCenter) são impressas
no fim para o client/UiTheme.

Uso: python scripts/hud-cartoon.py
"""

import json
import os

from PIL import Image, ImageChops, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "lobby1-claude-code", "hud", "kit-cartoon")
SS = 4  # supersampling (desenha 4× maior e reduz)

INK = (0x2E, 0x26, 0x2C)  # contorno (quase preto quente)
CREAM_TOP, CREAM_BOTTOM = (0xFF, 0xFA, 0xEE), (0xEE, 0xE2, 0xC9)
CREAM_LIP = (0xC9, 0xB4, 0x8E)
CREAM_LINE = (0xFF, 0xFF, 0xFA)
RECESS = (0xE4, 0xD5, 0xB8)
RECESS_EDGE = (0xFF, 0xFB, 0xF0)
RECESS_SHADOW = (0x9C, 0x84, 0x5E)
TRACK = (0x55, 0x48, 0x4C)


def gray(v):
    return (v, v, v)


def vgrad(w, h, top, bottom):
    col = Image.new("RGBA", (1, h))
    for y in range(h):
        t = y / max(h - 1, 1)
        col.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    return col.resize((w, h))


def mask_rr(w, h, box, r):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([int(v) for v in box], radius=int(r), fill=255)
    return m


def mask_ellipse(w, h, box):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).ellipse([int(v) for v in box], fill=255)
    return m


def fill(img, mask, color_or_img, alpha=1.0):
    layer = color_or_img if isinstance(color_or_img, Image.Image) else Image.new("RGBA", img.size, color_or_img + (255,))
    layer = layer.copy()
    layer.putalpha(mask.point(lambda v: int(v * alpha)))
    img.alpha_composite(layer)


def finish(img, w, h):
    return img.resize((w, h), Image.LANCZOS)


# ------------------------------------------------------------------ peças


def block(w, h, r, ow, lip, body_top, body_bottom, lip_color, shine=None, line=None, shine_h=None):
    """Bloco arredondado: contorno, beiço embaixo, corpo em degradê, faixa de brilho e filete claro no topo."""
    S = SS
    W, H = w * S, h * S
    img = Image.new("RGBA", (W, H))
    fill(img, mask_rr(W, H, (0, 0, W - 1, H - 1), r * S), INK)
    fill(img, mask_rr(W, H, (ow * S, ow * S, W - 1 - ow * S, H - 1 - ow * S), (r - ow) * S), lip_color)
    body = (ow * S, ow * S, W - 1 - ow * S, H - 1 - (ow + lip) * S)
    m = mask_rr(W, H, body, (r - ow) * S)
    fill(img, m, vgrad(W, H, body_top, body_bottom))
    if shine:
        sh = (shine_h or 0.3) * (body[3] - body[1]) if shine_h is None or shine_h < 1 else shine_h * S
        sm = mask_rr(W, H, (body[0] + 5 * S, body[1] + 4 * S, body[2] - 5 * S, body[1] + 4 * S + sh),
                     min((r - ow) * S * 0.7, sh / 2))
        fill(img, ImageChops.multiply(sm, m), shine)
    if line:
        lm = Image.new("L", (W, H), 0)
        ImageDraw.Draw(lm).rounded_rectangle([int(v) for v in body], radius=int((r - ow) * S), outline=255,
                                             width=int(2.2 * S))
        fade = vgrad(W, H, (255,) * 3, (0,) * 3).getchannel("R").point(lambda v: 255 if v > 200 else int(v * 0.6))
        fill(img, ImageChops.multiply(lm, fade), line, 0.9)
    return finish(img, w, h)


def paper():
    """Janela e quadros: pergaminho marfim (sem tingir)."""
    return block(192, 192, 48, 10, 16, CREAM_TOP, CREAM_BOTTOM, CREAM_LIP, line=CREAM_LINE)


def recess():
    """Área afundada no pergaminho: sombra por dentro em cima, filete claro embaixo."""
    w = h = 192
    r = 44
    S = SS
    W, H = w * S, h * S
    img = Image.new("RGBA", (W, H))
    fill(img, mask_rr(W, H, (0, 0, W - 1, H - 1), r * S), RECESS_EDGE)
    fill(img, mask_rr(W, H, (0, 0, W - 1, H - 1 - 4 * S), r * S), INK)
    inner = (4 * S, 6 * S, W - 1 - 4 * S, H - 1 - 8 * S)
    m = mask_rr(W, H, inner, (r - 4) * S)
    fill(img, m, RECESS)
    # sombra por dentro: forte rente à borda de cima e some em ~22 px (no dobro)
    ramp = Image.new("L", (1, H))
    for y in range(H):
        t = max(0.0, 1 - (y - inner[1]) / (22 * S))
        ramp.putpixel((0, y), int(255 * t ** 1.6))
    shadow_mask = ImageChops.multiply(m, ramp.resize((W, H)))
    fill(img, shadow_mask, RECESS_SHADOW, 0.5)
    return finish(img, w, h)


def tint_block(shine=True):
    """Bloco para tingir (botões, compartimentos, fichas, abas, plaquinha da tecla, cartões)."""
    if shine:
        return block(160, 160, 40, 8, 10, gray(236), gray(222), gray(182), shine=gray(255), line=gray(255),
                     shine_h=34)
    return block(160, 160, 40, 8, 10, gray(255), gray(240), gray(196), line=gray(255))


def ribbon():
    """Faixa de título para tingir: banda com brilho, pontas dobradas mais baixas com corte em V."""
    band_w, band_h, tail, drop = 360, 112, 84, 26
    w, h = band_w + 2 * tail, band_h + drop
    S = SS
    W, H = w * S, h * S
    img = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(img)
    ow = 8
    for side in (0, 1):
        tw = tail + 26
        x0 = 0 if side == 0 else w - tw
        y0, y1 = drop, h - 1
        notch = tail * 0.5
        if side == 0:
            pts = [(x0 + tw, y0), (x0, y0), (x0 + notch, (y0 + y1) / 2), (x0, y1), (x0 + tw, y1)]
        else:
            pts = [(x0, y0), (x0 + tw, y0), (x0 + tw - notch, (y0 + y1) / 2), (x0 + tw, y1), (x0, y1)]
        d.polygon([(x * S, y * S) for x, y in pts], fill=INK + (255,))
        cx = sum(p[0] for p in pts) / len(pts)
        cy = (y0 + y1) / 2
        inner = []
        for px, py in pts:
            vx, vy = px - cx, py - cy
            ln = (vx * vx + vy * vy) ** 0.5 or 1
            inner.append(((px - vx / ln * ow * 1.4) * S, (py - vy / ln * ow * 1.4) * S))
        d.polygon(inner, fill=gray(176) + (255,))
        # dobra: triângulo escuro do canto de baixo da banda até a ponta de dentro do rabo
        fx = tail if side == 0 else w - tail
        sx = 1 if side == 0 else -1
        d.polygon([(fx * S, (band_h - 4) * S), ((fx + sx * 26) * S, (band_h - 4) * S),
                   ((fx + sx * 26) * S, (h - 1 - ow * 0.8) * S)], fill=gray(118) + (255,))
    img = img.resize((w, h), Image.LANCZOS)
    band = block(band_w, band_h, 26, 8, 10, gray(236), gray(222), gray(182), shine=gray(255), line=gray(255),
                 shine_h=30)
    img.alpha_composite(band, (tail, 0))
    return img


def circle():
    """Círculo para tingir (nível, fechar, avisos, anel do avatar e do minimapa)."""
    size, ow = 256, 10
    S = SS
    D = size * S
    img = Image.new("RGBA", (D, D))
    fill(img, mask_ellipse(D, D, (0, 0, D - 1, D - 1)), INK)
    fill(img, mask_ellipse(D, D, (ow * S, ow * S, D - 1 - ow * S, D - 1 - ow * S)), gray(178))
    body = (ow * S, ow * S, D - 1 - ow * S, D - 1 - ow * S - D * 0.06)
    m = mask_ellipse(D, D, body)
    fill(img, m, vgrad(D, D, gray(236), gray(222)))
    sm = mask_ellipse(D, D, (body[0] + D * 0.17, body[1] + D * 0.05, body[2] - D * 0.17, body[1] + D * 0.36))
    fill(img, ImageChops.multiply(sm, m), gray(255))
    return finish(img, size, size)


def bar_track():
    """Fundo das barras (sem tingir): contorno e sulco escuro."""
    w, h, ow = 256, 64, 8
    S = SS
    W, H = w * S, h * S
    img = Image.new("RGBA", (W, H))
    fill(img, mask_rr(W, H, (0, 0, W - 1, H - 1), H / 2), INK)
    fill(img, mask_rr(W, H, (ow * S, ow * S, W - 1 - ow * S, H - 1 - ow * S), H / 2 - ow * S), TRACK)
    return finish(img, w, h)


def bar_fill():
    """Enchimento das barras para tingir: brilho em cima e linha escura embaixo (cabe no sulco do fundo)."""
    w, h = 256, 48
    S = SS
    W, H = w * S, h * S
    img = Image.new("RGBA", (W, H))
    m = mask_rr(W, H, (0, 0, W - 1, H - 1), H / 2)
    fill(img, m, vgrad(W, H, gray(240), gray(205)))
    lm = Image.new("L", (W, H), 0)
    ImageDraw.Draw(lm).rectangle([0, int(H - 7 * S), W, H], fill=255)
    fill(img, ImageChops.multiply(lm, m), gray(165))
    sm = mask_rr(W, H, (10 * S, 5 * S, W - 1 - 10 * S, 5 * S + H * 0.3), 6 * S)
    fill(img, sm, gray(255), 0.9)
    return finish(img, w, h)


# ------------------------------------------------------------------ saída

PIECES = {
    # nome: (função, SliceCenter (x0, y0, x1, y1) ou None)
    "01_papel": (paper, (60, 60, 132, 116)),
    "02_afundado": (recess, (56, 56, 136, 132)),
    "03_bloco": (lambda: tint_block(True), (52, 52, 108, 100)),
    "04_bloco_liso": (lambda: tint_block(False), (52, 52, 108, 100)),
    "05_faixa": (ribbon, (200, 40, 328, 92)),
    "06_circulo": (circle, None),
    "07_barra_fundo": (bar_track, (34, 30, 222, 34)),
    "08_barra_cheia": (bar_fill, (26, 22, 230, 26)),
}


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    info = {}
    for name, (make, center) in PIECES.items():
        img = make()
        path = os.path.join(OUT_DIR, name + ".png")
        img.save(path)
        info[name] = {"size": img.size, "center": center}
        print(name, img.size, center)
    with open(os.path.join(OUT_DIR, "medidas.json"), "w", encoding="utf-8") as f:
        json.dump(info, f, indent=1)
