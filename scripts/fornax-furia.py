"""ColorMap da fúria do Fornax (fase 3; Guia de Designer, seção 9: "Laranja #FF7A30 nas fases 1–2; o script troca
para roxo #C18AFF na fase 3").

No Roblox a cor do brilho vem da ColorMap (scripts/blender/texturas.py), então a fúria é uma SEGUNDA ColorMap: a
mesma textura com a lava (laranja) pintada no degradê roxo do guia. Não precisa assar de novo: parte do PNG aprovado.
- quanto é lava: o "laranja" do pixel (vermelho bem acima do azul; o basalto e o cristal do peito são roxos, com
  vermelho e azul parecidos), com a máscara de emissão dizendo o quanto ele brilha;
- a cor nova: Dark Purple (#3D1A5C) onde a lava é fria, Arcane Violet (#8B36D6) e Energy Purple (#C18AFF) no miolo
  mais quente (o lugar do Brasa).

Uso (na raiz do projeto): python scripts/fornax-furia.py  ->  lobby1-claude-code/modelos/chefoes/Fornax_cor_furia.png
(e Fornax_furia_comparacao.png, lado a lado, para conferir). Depois: subir como Decal (Open Cloud), pegar o id da
imagem (InsertService:LoadAsset(decal).Texture) e pôr em `furyColor` no scripts/chefoes-modelos.luau.
"""

import os

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PASTA = os.path.join(ROOT, "lobby1-claude-code", "modelos", "chefoes")


def srgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i : i + 2], 16) for i in (0, 2, 4)], dtype=np.float32) / 255.0


def suave(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def main():
    bgr = cv2.imread(os.path.join(PASTA, "Fornax_cor.png"), cv2.IMREAD_COLOR).astype(np.float32) / 255.0
    rgb = bgr[..., ::-1]
    emis = cv2.imread(os.path.join(PASTA, "Fornax_emissao.png"), cv2.IMREAD_GRAYSCALE).astype(np.float32) / 255.0
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    # laranja: vermelho forte e bem acima do azul (o basalto roxo-acinzentado e o cristal têm r ~ b)
    laranja = suave(0.08, 0.35, r - b) * suave(0.15, 0.45, r)
    # calor: o brilho da máscara (lava quente brilha mais) e o verde (o Brasa amarelado tem mais verde)
    calor = np.clip(0.75 * emis + 0.6 * suave(0.15, 0.6, g), 0.0, 1.0)
    frio, medio, quente = srgb("#3D1A5C"), srgb("#8B36D6"), srgb("#C18AFF")
    roxo = np.where(
        (calor < 0.5)[..., None],
        frio + (medio - frio) * (calor / 0.5)[..., None],
        medio + (quente - medio) * ((calor - 0.5) / 0.5)[..., None],
    )
    saida = rgb * (1 - laranja[..., None]) + roxo * laranja[..., None]
    out = np.clip(saida[..., ::-1] * 255.0 + 0.5, 0, 255).astype(np.uint8)
    cv2.imwrite(os.path.join(PASTA, "Fornax_cor_furia.png"), out)
    lado = np.concatenate([np.clip(bgr * 255 + 0.5, 0, 255).astype(np.uint8), out], axis=1)
    cv2.imwrite(os.path.join(PASTA, "Fornax_furia_comparacao.png"), cv2.resize(lado, (1024, 512)))
    print(f"lava trocada em {float((laranja > 0.5).mean()) * 100:.1f}% dos texels")


if __name__ == "__main__":
    main()
