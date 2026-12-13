"""Atlas de ícones da interface (etapa 3 da direção "Stylized Fantasy"; acabamento C aprovado pelo designer em 07/12:
cel shading com contorno). Os modelos saem do scripts/blender/icones.py (render 256 × 256, fundo transparente);
aqui entra o contorno escuro da interface e o atlas 1024 × 1024 com células de 128, na ordem do client/UiTheme
(ICON_NAMES).

Uso:
    "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python scripts/blender/icones.py -- lobby1-claude-code/hud/kit-icones-cartoon/render facetado
    python scripts/hud-icones.py
Sai lobby1-claude-code/hud/kit-icones-cartoon/<Nome>.png (128, com contorno) e Icones.png (o atlas que sobe como Decal).
Depois dos 49 ícones vêm as silhuetas das 7 peças ("<Nome>Vazio", brancas: o jogo tinge) para o compartimento vazio:
tingir o ícone colorido deixava um borrão marrom.
"""

import os

from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIT = os.path.join(ROOT, "lobby1-claude-code", "hud", "kit-icones-cartoon")
RENDER = os.path.join(KIT, "render")

# mesma ordem de ICON_NAMES no src/client/UiTheme.luau
NAMES = [
    "Vida", "Stamina", "Mana", "Gold", "Personagem", "Missoes", "Aviso", "Objetivo",
    "Feito", "Vidas", "Esquiva", "Palma", "Foco", "Chute", "Rajada", "PocaoVida",
    "PocaoMana", "PocaoStamina", "Ataque", "Arma", "Capacete", "Armadura", "Calcas", "Botas",
    "Pulseira", "Colar", "Gema", "Removedor", "Dano", "Defesa", "Critico",
    # classes (13/12, scripts/blender/icones_classes.py): habilidades do Guerreiro, do Mago e do Arqueiro e as armas
    "Laminas", "Bastiao", "Investida", "Juizo", "Feixe", "Correntes", "Protecao", "Explosao",
    "Perfurante", "Chuva", "Veloz", "Icaro", "Espada", "EspadaLonga", "Orbe", "Cajado",
    "Arco", "Besta",
]  # fmt: skip
SILHOUETTES = ["Arma", "Capacete", "Armadura", "Calcas", "Botas", "Pulseira", "Colar"]

INK = (0x2E, 0x26, 0x2C)  # o mesmo contorno das peças do kit (scripts/hud-cartoon.py)
CELL = 128
FIT = 120  # o ícone ocupa até 120 px da célula (sobra 4 px de cada lado)
OUTLINE = 9  # px no render de 256 (~4 px na célula)


def outline(icon, radius=OUTLINE):
    solid = icon.getchannel("A").point(lambda v: 255 if v > 60 else 0)
    grown = solid.filter(ImageFilter.MaxFilter(radius * 2 + 1)).filter(ImageFilter.GaussianBlur(1.2))
    grown = grown.point(lambda v: 255 if v > 110 else int(v * 2.3))
    layer = Image.new("RGBA", icon.size, INK + (0,))
    layer.putalpha(grown)
    layer.alpha_composite(icon)
    return layer


def fit_cell(image, box):
    image = image.crop(box)
    k = FIT / max(image.size)
    image = image.resize((max(1, round(image.width * k)), max(1, round(image.height * k))), Image.LANCZOS)
    cell = Image.new(image.mode, (CELL, CELL))
    cell.paste(image, ((CELL - image.width) // 2, (CELL - image.height) // 2))
    return cell


def cell_icon(name):
    """Devolve o ícone com contorno e a silhueta (miolo branco, contorno cinza claro), os dois em 128."""
    raw = Image.open(os.path.join(RENDER, name + ".png")).convert("RGBA")
    pad = OUTLINE + 4
    framed = Image.new("RGBA", (raw.width + pad * 2, raw.height + pad * 2))
    framed.alpha_composite(raw, (pad, pad))
    icon = outline(framed)
    box = icon.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    cell = fit_cell(icon, box)
    inner = fit_cell(framed.getchannel("A"), box)
    shade = Image.new("L", (CELL, CELL), 205)  # o contorno da silhueta: um degrau mais escuro que o miolo
    shade.paste(255, mask=inner)
    silhouette = Image.merge("RGBA", (shade, shade, shade, cell.getchannel("A")))
    return cell, silhouette


if __name__ == "__main__":
    atlas = Image.new("RGBA", (1024, 1024))
    cells = []
    silhouettes = {}
    for name in NAMES:
        cell, silhouettes[name] = cell_icon(name)
        cell.save(os.path.join(KIT, name + ".png"))
        cells.append(cell)
    for name in SILHOUETTES:  # depois do último ícone, na ordem de SILHOUETTES (UiTheme: "<Nome>Vazio")
        cells.append(silhouettes[name])
    for index, cell in enumerate(cells):
        atlas.alpha_composite(cell, ((index % 8) * CELL, (index // 8) * CELL))
    atlas.save(os.path.join(KIT, "Icones.png"))
    print(f"{len(NAMES)} ícones + {len(SILHOUETTES)} silhuetas -> {os.path.join(KIT, 'Icones.png')}")
