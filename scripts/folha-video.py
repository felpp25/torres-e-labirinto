"""Folha de quadros (contact sheet) de um vídeo, para avaliar efeitos gravados no Studio (video_capture do MCP).

Uso:
  python scripts/folha-video.py VIDEO SAIDA.jpg INICIO FIM N COLUNAS [x0,y0,x1,y1] [LARGURA]

  INICIO/FIM em segundos (FIM 0 = até o fim), N quadros espalhados por igual, COLUNAS por linha.
  O recorte (x0,y0,x1,y1) é em pixels da tela de 1621 x 764 (o tamanho do viewport nas gravações de 13/12) e se
  ajusta ao tamanho real do vídeo; sem recorte = quadro inteiro. LARGURA = largura de cada quadro na folha (400).

A captura sai a ~15 quadros/s: um efeito de 0,1 s aparece em 1 ou 2 quadros. Para ver um trecho curto, use um
intervalo pequeno (ex.: 0,8 s em 12 quadros).
"""

import sys

import cv2
import numpy as np


def main() -> None:
    video, out = sys.argv[1], sys.argv[2]
    start, end, n, cols = float(sys.argv[3]), float(sys.argv[4]), int(sys.argv[5]), int(sys.argv[6])
    crop = [int(v) for v in sys.argv[7].split(",")] if len(sys.argv) > 7 else None
    width = int(sys.argv[8]) if len(sys.argv) > 8 else 400
    cap = cv2.VideoCapture(video)
    fps = cap.get(cv2.CAP_PROP_FPS)
    duration = cap.get(cv2.CAP_PROP_FRAME_COUNT) / fps if fps else 0
    end = min(end, duration) if end > 0 else duration
    tiles = []
    for i in range(n):
        t = start + (end - start) * i / max(n - 1, 1)
        cap.set(cv2.CAP_PROP_POS_MSEC, t * 1000)
        ok, frame = cap.read()
        if not ok:
            continue
        if crop:
            h, w = frame.shape[:2]
            sx, sy = w / 1621, h / 764
            x0, y0, x1, y1 = crop
            frame = frame[int(y0 * sy) : int(y1 * sy), int(x0 * sx) : int(x1 * sx)]
        h, w = frame.shape[:2]
        frame = cv2.resize(frame, (width, h * width // w))
        cv2.putText(frame, f"{t:.2f}s", (8, 24), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 2)
        tiles.append(frame)
    if not tiles:
        raise SystemExit("nenhum quadro lido")
    while len(tiles) % cols:
        tiles.append(np.zeros_like(tiles[0]))
    rows = [np.hstack(tiles[i : i + cols]) for i in range(0, len(tiles), cols)]
    cv2.imwrite(out, np.vstack(rows))
    print(f"duração {duration:.2f} s, {fps:.1f} quadros/s, {len(tiles)} quadros na folha")


if __name__ == "__main__":
    main()
