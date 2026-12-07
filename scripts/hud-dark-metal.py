"""Kit de interface "Dark Metal Minimalist" (escolha do designer, 05/12) recortado da folha
lobby1-claude-code/ideias de Interface/dark metal minimalist.png. Saída: lobby1-claude-code/hud/kit-dark-metal/.
As medidas de 9 partes de cada peça ficam em client/UiTheme (kit). Uso: python scripts/hud-dark-metal.py

- O fundo da folha (quase preto) vira transparente pelo brilho; o miolo das peças pequenas (barras, botões,
  compartimentos, círculos) fica opaco: é o fundo escuro delas.
- A moldura da janela sai VAZADA (a pedra vai por trás, 12_fundo_pedra) e SEM os losangos do meio dos lados: no 9-slice
  eles esticariam com a borda. Os losangos saem como 4 ornamentos (topo, base, esquerda, direita) que encaixam com a
  borda da imagem rente à da moldura.
"""

import os

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHEET = os.path.join(ROOT, "lobby1-claude-code", "ideias de Interface", "dark metal minimalist.png")
OUT = os.path.join(ROOT, "lobby1-claude-code", "hud", "kit-dark-metal")
PAD = 6

sheet = cv2.imread(SHEET)
BG = float(np.median(cv2.cvtColor(sheet, cv2.COLOR_BGR2GRAY)))


def crop(box):
    x, y, w, h = box
    return sheet[y - PAD:y + h + PAD, x - PAD:x + w + PAD].copy()


def stroke_alpha(img):
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)
    return np.clip((gray - BG - 6) / 30, 0, 1)


def inside_of(stroke):
    """Miolo = tem metal à esquerda, à direita, em cima e embaixo. As bordas das peças têm frestas (os losanguinhos do
    meio dos lados interrompem o friso): fecha antes, senão sai uma faixa transparente atravessando a peça."""
    strong = cv2.dilate((stroke > 0.5).astype(np.uint8), np.ones((11, 11), np.uint8)).astype(bool)
    left = np.maximum.accumulate(strong, axis=1)
    right = np.maximum.accumulate(strong[:, ::-1], axis=1)[:, ::-1]
    up = np.maximum.accumulate(strong, axis=0)
    down = np.maximum.accumulate(strong[::-1], axis=0)[::-1]
    inside = (left & right & up & down).astype(np.uint8)
    inside = cv2.morphologyEx(inside, cv2.MORPH_OPEN, np.ones((7, 7), np.uint8)).astype(np.float32)
    return cv2.GaussianBlur(inside, (5, 5), 0)


def save(name, img, alpha):
    rgba = np.dstack([img, (np.clip(alpha, 0, 1) * 255).astype(np.uint8)])
    cv2.imwrite(os.path.join(OUT, name + ".png"), rgba)
    return rgba.shape[1], rgba.shape[0]


def piece(name, box, solid=True):
    img = crop(box)
    stroke = stroke_alpha(img)
    alpha = np.maximum(stroke, inside_of(stroke) * 0.96) if solid else stroke
    return save(name, img, alpha)


os.makedirs(OUT, exist_ok=True)
sizes = {}

# --- moldura da janela: tira os losangos do meio de cada lado (cópia de um trecho liso da borda por cima)
frame = crop((14, 10, 534, 542))  # 546 × 554
fh, fw = frame.shape[:2]
ornaments = {
    "01b_ornamento_topo": (slice(0, 80), slice(215, 335)),
    "01c_ornamento_base": (slice(fh - 80, fh), slice(215, 335)),
    "01d_ornamento_esquerda": (slice(225, 335), slice(0, 80)),
    "01e_ornamento_direita": (slice(225, 335), slice(fw - 80, fw)),
}
for name, (ys, xs) in ornaments.items():
    part = frame[ys, xs]
    sizes[name] = save(name, part, stroke_alpha(part))
clean = frame.copy()
clean[0:80, 215:335] = frame[0:80, 95:215]
clean[fh - 80:fh, 215:335] = frame[fh - 80:fh, 95:215]
clean[225:335, 0:80] = frame[115:225, 0:80]
clean[225:335, fw - 80:fw] = frame[115:225, fw - 80:fw]
clean_stroke = stroke_alpha(clean)
# vazada: dentro dos frisos (x 52-494, y 58-498) só fica o metal claro dos cantos; a pedra do miolo (um pouco mais
# clara que o fundo da folha) some
inner = np.zeros(clean_stroke.shape, np.float32)
inner[58:fh - 56, 52:fw - 52] = 1
inner = cv2.GaussianBlur(inner, (9, 9), 0)
bright = np.clip((clean_stroke - 0.35) / 0.65, 0, 1)
sizes["01_moldura_painel"] = save("01_moldura_painel", clean, clean_stroke * (1 - inner) + bright * inner)

# --- fundo de pedra: o miolo da moldura grande
stone = frame[75:fh - 75, 75:fw - 75]
cv2.imwrite(os.path.join(OUT, "12_fundo_pedra.png"), stone)
sizes["12_fundo_pedra"] = (stone.shape[1], stone.shape[0])

# --- barras e botões
tab = crop((576, 134, 508, 66))
tab[:, 245:282] = tab[:, 150:187]  # tira o ponto do meio dos frisos (esticaria junto)
tab_stroke = stroke_alpha(tab)
sizes["02_aba_titulo"] = save("02_aba_titulo", tab, np.maximum(tab_stroke, inside_of(tab_stroke) * 0.96))
sizes["04_botao"] = piece("04_botao", (18, 709, 365, 64))
sizes["05_botao_aceso"] = piece("05_botao_aceso", (18, 639, 365, 63))
sizes["06_barra"] = piece("06_barra", (18, 709, 365, 64))

# --- compartimento: a peça é mais alta que larga (losangos em cima e embaixo): vai numa tela quadrada
img = crop((1055, 312, 171, 200))
stroke = stroke_alpha(img)
alpha = np.maximum(stroke, inside_of(stroke) * 0.96)
h, w = img.shape[:2]
side = max(h, w)
sq = np.zeros((side, side, 3), np.uint8)
sa = np.zeros((side, side), np.float32)
ox, oy = (side - w) // 2, (side - h) // 2
sq[oy:oy + h, ox:ox + w] = img
sa[oy:oy + h, ox:ox + w] = alpha
sizes["03_compartimento"] = save("03_compartimento", sq, sa)

# --- círculos: nível (pequeno) e avatar (grande)
sizes["07_circulo_nivel"] = piece("07_circulo_nivel", (426, 583, 164, 168))
sizes["08_circulo_avatar"] = piece("08_circulo_avatar", (1112, 33, 261, 264))

# --- fechar: o círculo pequeno com um X de metal
img = crop((593, 583, 165, 167))
stroke = stroke_alpha(img)
alpha = np.maximum(stroke, inside_of(stroke) * 0.96)
h, w = img.shape[:2]
cx, cy, r = w // 2, h // 2, int(min(w, h) * 0.17)
for (x0, y0, x1, y1) in ((cx - r, cy - r, cx + r, cy + r), (cx - r, cy + r, cx + r, cy - r)):
    cv2.line(img, (x0, y0), (x1, y1), (60, 60, 66), 13, cv2.LINE_AA)
    cv2.line(img, (x0, y0), (x1, y1), (196, 198, 206), 7, cv2.LINE_AA)
    cv2.line(img, (x0, y0 - 1), (x1, y1 - 1), (235, 236, 240), 2, cv2.LINE_AA)
sizes["10_fechar"] = save("10_fechar", img, alpha)

# --- divisor: tira a gema do meio (sai como peça própria)
div = crop((581, 791, 518, 64))
dh, dw = div.shape[:2]
gem = div[:, 230:300]
sizes["11b_divisor_gema"] = save("11b_divisor_gema", gem, stroke_alpha(gem))
plain = div.copy()
plain[:, 192:334] = div[:, 54:196]
sizes["11_divisor"] = save("11_divisor", plain, stroke_alpha(plain))

for name, size in sizes.items():
    print(f"{name}: {size[0]} × {size[1]}")
