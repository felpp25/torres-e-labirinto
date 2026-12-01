"""Atlas de ícones da interface a partir do kit do designer (lobby1-claude-code/hud/kit-icones-hud, 30/11): cada nome que o
jogo usa (client/UiTheme, ICON_NAMES, na MESMA ordem) aponta para um arquivo do kit. Saída: lobby1-claude-code/hud/Icones.png
(1024 × 1024, células de 128) e Icones.json. Uso: python scripts/hud-kit.py
"""

import json
import os

from PIL import Image

HUD = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "lobby1-claude-code", "hud")
KIT = os.path.join(HUD, "kit-icones-hud")
CELL, COLS, PAD = 128, 8, 4

# nome no jogo -> arquivo do kit (uso sugerido no LEIA-ME-icones.md)
ICONS = [
    ("Vida", "coracao"),
    ("Stamina", "raio"),
    ("Mana", "gota_mana"),
    ("Gold", "moeda"),
    ("Personagem", "elmo_espartano"),
    ("Missoes", "pergaminho"),
    ("Aviso", "exclamacao"),
    ("Objetivo", "losango_gema"),
    ("Feito", "check"),
    ("Vidas", "coracao_gema"),  # vidas da run
    ("Esquiva", "bota_espinhos"),
    ("Palma", "luva"),
    ("Foco", "olho"),
    ("Chute", "braco_gancho"),
    ("Rajada", "tres_punhos"),
    ("PocaoVida", "pocao_vermelha"),
    ("PocaoMana", "pocao_azul"),
    ("PocaoStamina", "pocao_amarela"),
    ("Ataque", "punho"),
    ("Arma", "manopla_cristal"),  # a arma do Lutador são as luvas
    ("Capacete", "elmo"),
    ("Armadura", "peitoral"),
    ("Calcas", "calca"),
    ("Botas", "bota"),
    ("Pulseira", "anel"),
    ("Colar", "colar"),
    ("Gema", "diamante"),  # quase branca: o jogo tinge com a cor do atributo
    ("Removedor", "pingente"),  # engaste vazio: a gema sai da peça
    ("Dano", "espada"),
    ("Defesa", "escudo"),
    ("Critico", "estrela"),
]

sheet = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
table = {}
for index, (name, file) in enumerate(ICONS):
    icon = Image.open(os.path.join(KIT, file + ".png")).convert("RGBA")
    icon = icon.crop(icon.getbbox())
    side = CELL - 2 * PAD
    k = side / max(icon.size)
    icon = icon.resize((max(1, round(icon.width * k)), max(1, round(icon.height * k))), Image.LANCZOS)
    x, y = (index % COLS) * CELL, (index // COLS) * CELL
    sheet.alpha_composite(icon, (x + (CELL - icon.width) // 2, y + (CELL - icon.height) // 2))
    table[name] = [x, y]
sheet.save(os.path.join(HUD, "Icones.png"))
with open(os.path.join(HUD, "Icones.json"), "w", encoding="utf-8", newline="\n") as fh:
    json.dump({"cell": CELL, "icons": table, "origem": "kit-icones-hud"}, fh, indent=1)
print(len(ICONS), "ícones")
