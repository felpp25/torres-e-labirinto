"""Sons dos golpes do Lutador, sintetizados (pedido do designer em 12/12: som nos golpes; sem pacote pago).

Todos os sons saem num arquivo só (GolpesSons.wav), separados por silêncio: o jogo toca cada trecho pelo
PlaybackRegion do AudioPlayer (client/AttackSounds). Assim, um upload serve para todos: áudio não aceita versão nova e
o Open Cloud limita os uploads por mês (10 sem verificação de identidade).

Uso:
    python scripts/golpes-sons.py                 # gera o arquivo e imprime a tabela de trechos para o AttackSounds
    python scripts/golpes-sons.py --previas DIR   # também grava cada som solto em DIR (para ouvir) e um espectrograma

Só numpy (filtros escritos à mão). Mono, 48 kHz, 16 bits.
"""

from __future__ import annotations

import math
import sys
import wave
from pathlib import Path

import numpy as np

SR = 48000
GAP = 0.3  # silêncio entre os sons no arquivo (s)
OUT = Path(__file__).resolve().parent.parent / "lobby1-claude-code" / "modelos" / "animacoes" / "GolpesSons.wav"

rng = np.random.default_rng(1212)


# ===== Peças básicas =====


def times(duration: float) -> np.ndarray:
    return np.arange(int(duration * SR)) / SR


def noise(duration: float) -> np.ndarray:
    return rng.uniform(-1.0, 1.0, int(duration * SR))


def pink(duration: float) -> np.ndarray:
    """Ruído rosa (mesma energia por oitava): o branco puxa tudo para o chiado agudo."""
    n = int(duration * SR)
    spectrum = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    spectrum[1:] /= np.sqrt(f[1:])
    spectrum[0] = 0
    x = np.fft.irfft(spectrum, n)
    return x / (np.max(np.abs(x)) + 1e-9)


def as_curve(value, n: int) -> np.ndarray:
    if np.isscalar(value):
        return np.full(n, float(value))
    return np.asarray(value, dtype=float)


def sweep(points: list[tuple[float, float]], n: int) -> np.ndarray:
    """Curva por pontos (fração do tempo, valor), interpolada em escala log (para frequências)."""
    xs = np.array([p[0] for p in points])
    ys = np.log(np.array([p[1] for p in points]))
    return np.exp(np.interp(np.linspace(0, 1, n), xs, ys))


def svf(x: np.ndarray, cutoff, q: float = 0.7) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Filtro de estado variável (Chamberlin, 2x sobreamostrado), corte que pode variar no tempo.
    Devolve (passa-baixa, passa-banda, passa-alta)."""
    n = len(x)
    fc = np.clip(as_curve(cutoff, n), 20, SR * 0.2)
    f = 2 * np.sin(np.pi * fc / (SR * 2))
    damp = 1.0 / q
    low = band = 0.0
    lp = np.empty(n)
    bp = np.empty(n)
    hp = np.empty(n)
    xl = x.tolist()
    fl = f.tolist()
    for i in range(n):
        fi = fl[i]
        xi = xl[i]
        for _ in range(2):
            low += fi * band
            high = xi - low - damp * band
            band += fi * high
        lp[i] = low
        bp[i] = band
        hp[i] = high
    return lp, bp, hp


def lowpass(x, cutoff, q=0.7):
    return svf(x, cutoff, q)[0]


def bandpass(x, cutoff, q=1.0):
    return svf(x, cutoff, q)[1]


def highpass(x, cutoff, q=0.7):
    return svf(x, cutoff, q)[2]


def tone(freq, duration: float, harmonics: tuple[float, ...] = (1.0,)) -> np.ndarray:
    """Oscilador com frequência que varia no tempo (Hz por amostra) e harmônicos com pesos."""
    n = int(duration * SR)
    f = as_curve(freq, n)
    phase = 2 * np.pi * np.cumsum(f) / SR
    out = np.zeros(n)
    for k, weight in enumerate(harmonics, start=1):
        out += weight * np.sin(phase * k)
    return out


def decay(duration: float, tau: float, attack: float = 0.0015) -> np.ndarray:
    t = times(duration)
    env = np.exp(-t / tau)
    if attack > 0:
        env *= np.clip(t / attack, 0, 1)
    return env


def hump(duration: float, peak: float, sharp: float = 2.0) -> np.ndarray:
    """Envelope que sobe até 'peak' (fração do tempo) e desce (whoosh)."""
    x = np.linspace(0, 1, int(duration * SR))
    rise = np.clip(x / peak, 0, 1) ** sharp
    fall = np.clip((1 - x) / (1 - peak), 0, 1) ** sharp
    return np.where(x < peak, rise, fall)


def saturate(x: np.ndarray, drive: float) -> np.ndarray:
    return np.tanh(drive * x) / np.tanh(drive)


def reverb(x: np.ndarray, length: float, wet: float, brightness: float = 3500) -> np.ndarray:
    """Sala curta: convolução com ruído que decai (o rabo escurece)."""
    ir = noise(length) * np.exp(-times(length) / (length / 5))
    ir = lowpass(ir, sweep([(0, brightness), (1, 600)], len(ir)))
    ir[: int(0.008 * SR)] = 0  # pré-atraso
    ir /= np.sqrt(np.sum(ir**2)) + 1e-9
    size = len(x) + len(ir)
    nfft = 1 << (size - 1).bit_length()
    tail = np.fft.irfft(np.fft.rfft(x, nfft) * np.fft.rfft(ir, nfft), nfft)[:size]
    dry = np.concatenate([x, np.zeros(len(ir))])
    return dry + wet * tail * 0.5


def fit(x: np.ndarray, n: int) -> np.ndarray:
    return x[:n] if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])


def mix(duration: float, *layers: tuple[np.ndarray, float]) -> np.ndarray:
    n = int(duration * SR)
    out = np.zeros(n)
    for layer, gain in layers:
        out += gain * fit(layer, n)
    return out


def finish(x: np.ndarray, fade_out: float = 0.02) -> np.ndarray:
    x = x - np.mean(x)
    k = int(fade_out * SR)
    if k > 0:
        x[-k:] *= np.linspace(1, 0, k)
    peak = np.max(np.abs(x)) + 1e-9
    x = x / peak * 0.89  # -1 dBFS; o volume de cada som fica no AttackSounds
    # corta o silêncio do fim (abaixo de -60 dB)
    loud = np.nonzero(np.abs(x) > 0.001)[0]
    end = min(len(x), (loud[-1] if len(loud) else len(x)) + int(0.01 * SR))
    return x[:end]


# ===== Os sons =====


def whoosh(duration: float, freqs: list[tuple[float, float]], peak: float, body: float, q: float) -> np.ndarray:
    """Ar cortado: ruído rosa por dois passa-banda em série (inclinação forte) com o centro varrendo."""
    n = int(duration * SR)
    raw = pink(duration)
    center = sweep(freqs, n)
    air = bandpass(bandpass(raw, center, q), center, q)
    air = lowpass(air, center * 2.5)
    low = lowpass(lowpass(raw, center * 0.4), center * 0.4)
    env = hump(duration, peak)
    air /= np.max(np.abs(air)) + 1e-9
    low /= np.max(np.abs(low)) + 1e-9
    return (air + body * low) * env


def swing() -> np.ndarray:
    """Soco rápido cortando o ar (jab e direto)."""
    d = 0.22
    return finish(whoosh(d, [(0, 700), (0.45, 2600), (1, 1100)], 0.42, 0.5, 1.3))


def swing_heavy() -> np.ndarray:
    """Golpe largo (gancho e Palma): mais grave e mais cheio."""
    d = 0.32
    x = whoosh(d, [(0, 380), (0.5, 1700), (1, 600)], 0.5, 0.9, 1.0)
    rumble = lowpass(noise(d), 180) * hump(d, 0.5)
    return finish(x + 0.8 * rumble)


def spin() -> np.ndarray:
    """Chute giratório: dois picos (a perna passa duas vezes perto da câmera) e um 'vuum' grave."""
    d = 0.46
    n = int(d * SR)
    raw = pink(d)
    freqs = sweep([(0, 450), (0.3, 1800), (0.5, 800), (0.72, 2100), (1, 600)], n)
    x = np.linspace(0, 1, n)
    env = 0.55 * np.exp(-(((x - 0.3) / 0.13) ** 2)) + 1.0 * np.exp(-(((x - 0.72) / 0.14) ** 2))
    air = lowpass(bandpass(bandpass(raw, freqs, 1.1), freqs, 1.1), freqs * 2.5)
    air /= np.max(np.abs(air)) + 1e-9
    low = lowpass(lowpass(raw, freqs * 0.35), freqs * 0.35)
    low /= np.max(np.abs(low)) + 1e-9
    vuum = tone(sweep([(0, 90), (0.72, 140), (1, 70)], n), d, (1.0, 0.3))
    return finish((air + 0.6 * low + 0.3 * vuum) * env)


def hit(duration: float, body_from: float, body_to: float, body_tau: float, pitch_tau: float, snap_tau: float,
        snap_freq: float, drive: float) -> np.ndarray:
    n = int(duration * SR)
    t = times(duration)
    click = highpass(noise(duration), 2500) * decay(duration, 0.0015, 0.0002)
    body = tone(body_to + (body_from - body_to) * np.exp(-t / pitch_tau), duration, (1.0, 0.25)) * decay(
        duration, body_tau, 0.001
    )
    # o "pá" (estalo médio) é o que se ouve em celular e caixinha de notebook: o grave sozinho some neles
    snap = bandpass(noise(duration), snap_freq, 0.8) * decay(duration, snap_tau * 1.5, 0.0008)
    thwack = bandpass(bandpass(pink(duration), 900, 1.0), 900, 1.0) * decay(duration, body_tau * 0.5, 0.001)
    air = lowpass(noise(duration), 3000) * decay(duration, body_tau * 1.2, 0.002)
    snap /= np.max(np.abs(snap)) + 1e-9
    thwack /= np.max(np.abs(thwack)) + 1e-9
    x = mix(duration, (click, 0.5), (body, 1.0), (snap, 0.55), (thwack, 0.7), (air, 0.1))
    return saturate(x[:n], drive)


def hit_light() -> np.ndarray:
    """Soco que acerta: estalo + corpo grave que cai (o 'pá' de desenho)."""
    return finish(hit(0.3, 240, 75, 0.075, 0.025, 0.02, 1800, 2.5), 0.03)


def hit_barrage() -> np.ndarray:
    """Soco da Rajada: mais curto e seco (13 em 1,3 s; o jogo varia a altura)."""
    return finish(hit(0.17, 280, 95, 0.045, 0.018, 0.012, 2200, 3.0), 0.02)


def hit_heavy() -> np.ndarray:
    """Golpe pesado: estalo, soco, explosão que escurece, sub-grave e tremor de detritos, numa sala curta."""
    d = 1.0
    n = int(d * SR)
    t = times(d)
    crack = highpass(noise(d), 2800) * decay(d, 0.012, 0.0003)
    punch = tone(60 + 220 * np.exp(-t / 0.04), d, (1.0, 0.3)) * decay(d, 0.12, 0.001)
    sub = tone(34 + 60 * np.exp(-t / 0.15), d) * decay(d, 0.35, 0.005)
    blast = lowpass(noise(d), sweep([(0, 7000), (0.15, 1800), (0.6, 300), (1, 200)], n), 0.8) * decay(d, 0.18, 0.001)
    rumble = lowpass(noise(d), 260) * decay(d, 0.45, 0.01)
    debris = np.zeros(n)
    for _ in range(40):  # pedrinhas caindo
        at = int(rng.uniform(0.04, 0.7) * SR)
        size = int(0.006 * SR)
        if at + size < n:
            debris[at : at + size] += rng.uniform(0.3, 1.0) * noise(0.006) * np.exp(-np.arange(size) / (size / 4))
    debris = bandpass(debris, 3200, 0.7) * np.exp(-t / 0.3)
    smack = bandpass(bandpass(pink(d), 1100, 0.9), 1100, 0.9) * decay(d, 0.05, 0.001)
    crack /= np.max(np.abs(crack)) + 1e-9
    blast /= np.max(np.abs(blast)) + 1e-9
    smack /= np.max(np.abs(smack)) + 1e-9
    debris /= np.max(np.abs(debris)) + 1e-9
    x = mix(d, (crack, 0.5), (punch, 1.0), (sub, 0.7), (blast, 0.6), (smack, 0.8), (rumble, 0.3), (debris, 0.25))
    x = saturate(x, 2.0)
    return finish(reverb(x, 0.9, 0.3), 0.15)


def charge() -> np.ndarray:
    """Carga curta (Palma, golpe final da Rajada): energia subindo até o soco (chega ao topo em ~0,12 s)."""
    d = 0.17
    n = int(d * SR)
    x = np.linspace(0, 1, n)
    env = np.clip(x / 0.72, 0, 1) ** 2 * np.clip((1 - x) / 0.28, 0, 1) ** 0.5
    center = sweep([(0, 700), (0.72, 3200), (1, 3500)], n)
    hiss = lowpass(bandpass(bandpass(pink(d), center, 1.4), center, 1.4), center * 2)
    hiss /= np.max(np.abs(hiss)) + 1e-9
    buzz = lowpass(tone(sweep([(0, 300), (0.72, 1200), (1, 1300)], n), d, (1.0, 0.5, 0.33, 0.25)), 3000)
    buzz /= np.max(np.abs(buzz)) + 1e-9
    return finish((0.7 * hiss + 0.6 * buzz) * env, 0.01)


CHORD = (523.25, 659.25, 783.99, 1046.5)  # dó maior (dó5, mi5, sol5, dó6)


def focus_charge() -> np.ndarray:
    """Foco Interior: brilho que sobe uma oitava em 0,45 s (até a explosão de energia)."""
    d = 0.48
    n = int(d * SR)
    x = np.linspace(0, 1, n)
    rise = 2 ** (x * 1.0)
    shimmer = np.zeros(n)
    for k, f in enumerate(CHORD):
        vibrato = 1 + 0.006 * np.sin(2 * np.pi * (5.5 + k) * x * d)
        shimmer += tone(f * rise * vibrato, d, (1.0, 0.2)) / (1 + k * 0.3)
    tremolo = 0.75 + 0.25 * np.sin(2 * np.pi * 18 * x * d)
    env = np.clip(x / 0.93, 0, 1) ** 1.6 * np.clip((1 - x) / 0.07, 0, 1)
    breath = lowpass(bandpass(pink(d), sweep([(0, 1000), (1, 4500)], n), 1.2), 6000)
    breath /= np.max(np.abs(breath)) + 1e-9
    hum = tone(110 * rise, d, (1.0, 0.5))
    return finish((shimmer * tremolo * 0.6 + breath * 0.5 + hum * 0.3) * env, 0.01)


def focus_burst() -> np.ndarray:
    """Foco Interior: 'vuum' grave, sino brilhante em dó maior, brilhos esparsos e ar saindo, numa sala."""
    d = 1.3
    n = int(d * SR)
    t = times(d)
    whoomp = tone(55 + 85 * np.exp(-t / 0.08), d) * decay(d, 0.2, 0.004)
    bell = np.zeros(n)
    for f in CHORD[1:]:
        for ratio, weight, tau in ((1.0, 1.0, 0.7), (2.76, 0.35, 0.3), (5.4, 0.15, 0.12)):
            bell += weight * tone(f * ratio, d) * decay(d, tau, 0.002)
    sparkle = np.zeros(n)
    for _ in range(16):
        at = int(rng.uniform(0.02, 0.85) * SR)
        length = int(0.09 * SR)
        if at + length < n:
            f = rng.uniform(2500, 6500)
            k = np.arange(length) / SR
            sparkle[at : at + length] += np.sin(2 * np.pi * f * k) * np.exp(-k / 0.025) * rng.uniform(0.3, 1.0)
    air = bandpass(noise(d), sweep([(0, 4500), (0.4, 900), (1, 500)], n), 0.9) * decay(d, 0.25, 0.003)
    x = mix(d, (whoomp, 0.9), (bell, 0.35), (sparkle, 0.25), (air, 0.45))
    return finish(reverb(saturate(x, 1.4), 1.4, 0.4, 5000), 0.2)


SOUNDS = {
    "Swing": swing,
    "SwingPesado": swing_heavy,
    "Giro": spin,
    "HitLeve": hit_light,
    "HitRajada": hit_barrage,
    "HitPesado": hit_heavy,
    "Carga": charge,
    "FocoCarga": focus_charge,
    "FocoBurst": focus_burst,
}


def write_wav(path: Path, x: np.ndarray) -> None:
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def spectrogram(path: Path, made: dict[str, np.ndarray]) -> None:
    from PIL import Image, ImageDraw

    rows = []
    for name, x in made.items():
        win = 1024
        hop = 256
        frames = [x[i : i + win] * np.hanning(win) for i in range(0, max(1, len(x) - win), hop)]
        spec = np.abs(np.fft.rfft(np.array(frames), axis=1)).T[:400]  # até ~19 kHz
        db = 20 * np.log10(spec + 1e-6)
        db = np.clip((db - db.max() + 70) / 70, 0, 1)
        img = Image.fromarray((db[::-1] * 255).astype(np.uint8)).resize((max(60, db.shape[1] * 2), 200))
        canvas = Image.new("L", (900, 220), 0)
        canvas.paste(img, (0, 20))
        ImageDraw.Draw(canvas).text((4, 4), f"{name} ({len(x) / SR:.2f} s)", fill=255)
        rows.append(canvas)
    sheet = Image.new("L", (900, 220 * len(rows)))
    for k, row in enumerate(rows):
        sheet.paste(row, (0, 220 * k))
    sheet.save(path)


def main() -> None:
    previews = None
    if "--previas" in sys.argv:
        previews = Path(sys.argv[sys.argv.index("--previas") + 1])
        previews.mkdir(parents=True, exist_ok=True)

    made = {name: make() for name, make in SOUNDS.items()}
    sprite = [np.zeros(int(0.05 * SR))]
    cursor = 0.05
    regions = {}
    for name, x in made.items():
        regions[name] = (cursor, cursor + len(x) / SR)
        sprite.append(x)
        sprite.append(np.zeros(int(GAP * SR)))
        cursor += len(x) / SR + GAP
    full = np.concatenate(sprite)
    write_wav(OUT, full)
    print(f"{OUT} ({len(full) / SR:.2f} s)")
    print("-- trechos (s) para o AttackSounds:")
    for name, (a, b) in regions.items():
        print(f'\t{name} = {{ from = {a - 0.004:.3f}, to = {b + 0.004:.3f} }},')
    if previews:
        for name, x in made.items():
            write_wav(previews / f"{name}.wav", x)
        spectrogram(previews / "espectrograma.png", made)
        print(f"prévias em {previews}")


if __name__ == "__main__":
    main()
