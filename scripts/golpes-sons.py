"""Sons dos golpes do Lutador (pedido do designer em 12/12: som nos golpes; sem pacote pago).

2ª versão: a 1ª, toda sintetizada, "parecia bateria virtual" (o corpo do soco era uma senoide que cai de tom, a
receita do bumbo eletrônico). Agora o corpo de cada som vem de GRAVAÇÕES CC0 (domínio público) do Kenney, em
lobby1-claude-code/modelos/animacoes/sons-cc0 (com as licenças), montadas em camadas aqui: soco gravado + estalo de couro
+ (nos pesados) pancada grave no corpo, pedras e sopro de ar, numa sala curta; o "vuuush" é pano gravado com ar
turbulento por cima. O par do Foco Interior (o único aprovado na 1ª versão) fica exatamente como era: sons-aprovados/.
Os socos desta 2ª versão também foram reprovados ("quero um soco mais realista"): o jogo agora toca, para o soco que
acerta, gravações da biblioteca Pro Sound Effects licenciada pelo Roblox (ver client/AttackSounds). Daqui o jogo usa só
o "vuuush", a Carga e o Foco; os socos continuam no arquivo (tirar = gerar e subir de novo, trocando os trechos).

Todos os sons saem num arquivo só (GolpesSons.wav), separados por silêncio: o jogo toca cada trecho pelo PlaybackRegion
do AudioPlayer (client/AttackSounds), sorteando entre as tomadas de cada som. Um upload serve para todos: áudio não
aceita versão nova e o Open Cloud limita os uploads por mês (10 sem verificação de identidade).

Uso:
    python scripts/golpes-sons.py                 # gera o arquivo e imprime a tabela do AttackSounds
    python scripts/golpes-sons.py --previas DIR   # também grava cada tomada em DIR e uma SEQUÊNCIA dos golpes no tempo
                                                  # do jogo (sequencia.wav), para ouvir antes de subir

Precisa de numpy e PyAV (lê os OGG). Mono, 48 kHz, 16 bits.
"""

from __future__ import annotations

import sys
import wave
from pathlib import Path

import av
import numpy as np

SR = 48000
GAP = 0.3  # silêncio entre os sons no arquivo (s)
ROOT = Path(__file__).resolve().parent.parent
ANIM = ROOT / "lobby1-claude-code" / "modelos" / "animacoes"
OUT = ANIM / "GolpesSons.wav"
CC0 = ANIM / "sons-cc0"
APPROVED = ANIM / "sons-aprovados"

rng = np.random.default_rng(1212)

# Volume no jogo (0 a 3) dos sons aprovados: ficam como estão.
FIXED_VOLUMES = {"FocoCarga": 0.55, "FocoBurst": 0.75}
# Os outros saem destes alvos: volume PERCEBIDO no jogo (ponderação A), em dB, comparado ao do FocoBurst. O pesado é o
# mais forte dos socos; o "vuuush" fica abaixo do soco que acerta; a Rajada (13 socos seguidos) fica baixa.
LEVELS = {
    "HitPesado": -0.5,
    "HitLeve": -2.5,
    "Giro": -4.5,
    "Carga": -5.5,
    "HitRajada": -5.5,
    "SwingPesado": -5.5,
    "Swing": -7.0,
}
REFERENCE = "FocoBurst"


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


def wobble(n: int, rate: float, depth: float) -> np.ndarray:
    """Variação lenta e aleatória em volta de 1 (turbulência do ar)."""
    points = max(4, int(n / SR * rate) + 3)
    knots = 1 + depth * rng.uniform(-1, 1, points)
    return np.interp(np.linspace(0, points - 1, n), np.arange(points), knots)


def saturate(x: np.ndarray, drive: float) -> np.ndarray:
    return np.tanh(drive * x) / np.tanh(drive)


def normalize(x: np.ndarray) -> np.ndarray:
    return x / (np.max(np.abs(x)) + 1e-9)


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


def place(duration: float, *layers: tuple[np.ndarray, float, float]) -> np.ndarray:
    """Mistura camadas (sinal, início em s, ganho) numa faixa de 'duration' s."""
    out = np.zeros(int(duration * SR))
    for signal, start, gain in layers:
        a = int(start * SR)
        b = min(len(out), a + len(signal))
        if b > a:
            out[a:b] += gain * signal[: b - a]
    return out


def presence(x: np.ndarray, center: float, gain: float) -> np.ndarray:
    """Realce do "pá" (0,6 a 2,5 kHz): o alto-falante do celular quase não toca o grave, então é esta faixa que se ouve."""
    return x + gain * bandpass(x, center, 0.8)


def shelf(x: np.ndarray, freq: float, gain_db: float) -> np.ndarray:
    """Muda o volume de tudo abaixo de 'freq' (transição de freq/2 a freq*2), pela FFT: sem mexer na fase. A FFT tem o
    dobro do tamanho: sem a folga, o fim do som dá a volta e estala no começo."""
    n = 2 * len(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    t = np.clip((np.log2(np.maximum(f, 1)) - np.log2(freq / 2)) / 2, 0, 1)
    return np.fft.irfft(np.fft.rfft(x, n) * 10 ** (gain_db * (1 - t) / 20), n)[: len(x)]


def a_weighting(f: np.ndarray) -> np.ndarray:
    f2 = f**2
    ra = (12194**2 * f2**2) / ((f2 + 20.6**2) * np.sqrt((f2 + 107.7**2) * (f2 + 737.9**2)) * (f2 + 12194**2) + 1e-30)
    return ra * 10**0.1  # 0 dB em 1 kHz


def perceived(x: np.ndarray) -> float:
    """Volume percebido (dB): o maior RMS em janelas de 50 ms, com a ponderação A (o grave quase não conta)."""
    weighted = np.fft.irfft(np.fft.rfft(x) * a_weighting(np.fft.rfftfreq(len(x), 1 / SR)), len(x))
    win = int(0.05 * SR)
    best = max(np.sqrt(np.mean(weighted[i : i + win] ** 2)) for i in range(0, max(1, len(x) - win), win // 2))
    return 20 * np.log10(best + 1e-12)


def finish(x: np.ndarray, fade_out: float = 0.02) -> np.ndarray:
    x = x - np.mean(x)
    loud = np.nonzero(np.abs(x) > np.max(np.abs(x)) * 0.001)[0]  # corta o silêncio do fim (abaixo de -60 dB)
    end = min(len(x), (loud[-1] if len(loud) else len(x)) + int(0.01 * SR))
    x = x[:end]
    k = min(len(x), int(fade_out * SR))
    if k > 0:
        x[-k:] *= np.linspace(1, 0, k)
    return x / (np.max(np.abs(x)) + 1e-9) * 0.89  # -1 dBFS; o volume de cada som fica no AttackSounds


# ===== Gravações =====


def load_ogg(name: str) -> np.ndarray:
    container = av.open(str(CC0 / f"{name}.ogg"))
    resampler = av.AudioResampler(format="flt", layout="mono", rate=SR)
    chunks = []
    for frame in container.decode(container.streams.audio[0]):
        for out in resampler.resample(frame):
            chunks.append(out.to_ndarray().reshape(-1))
    for out in resampler.resample(None):
        chunks.append(out.to_ndarray().reshape(-1))
    container.close()
    return np.concatenate(chunks).astype(float)


def load_wav(path: Path) -> np.ndarray:
    with wave.open(str(path)) as w:
        assert w.getframerate() == SR and w.getnchannels() == 1
        return np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768


def onset(x: np.ndarray, threshold: float = 0.03) -> np.ndarray:
    """Começa 2 ms antes do primeiro ponto acima de 'threshold' do pico (tira o silêncio da frente)."""
    first = int(np.argmax(np.abs(x) > np.max(np.abs(x)) * threshold))
    return normalize(x[max(0, first - int(0.002 * SR)) :])


def peak_time(x: np.ndarray) -> float:
    smooth = np.convolve(np.abs(x), np.ones(480) / 480, mode="same")
    return int(np.argmax(smooth)) / SR


def pitch(x: np.ndarray, factor: float) -> np.ndarray:
    """Muda a altura reamostrando (factor > 1 = mais agudo e mais curto; < 1 = mais grave e maior)."""
    positions = np.arange(0, len(x) - 1, factor)
    return np.interp(positions, np.arange(len(x)), x)


def cut(x: np.ndarray, duration: float, fade: float) -> np.ndarray:
    y = x[: int(duration * SR)].copy()
    k = min(len(y), int(fade * SR))
    y[-k:] *= np.linspace(1, 0, k) ** 2
    return y


def slap() -> np.ndarray:
    """Estalo de couro: o começo do dropLeather, só os agudos."""
    x = onset(load_ogg("dropLeather"), 0.2)
    return normalize(cut(highpass(x[: int(0.04 * SR)], 1500), 0.035, 0.02))


def air_puff(duration: float, center: float, tau: float) -> np.ndarray:
    return normalize(bandpass(pink(duration), center, 0.9)) * decay(duration, tau, 0.002)


def turbulent_air(duration: float, freqs: list[tuple[float, float]], envelope: np.ndarray) -> np.ndarray:
    """Ar cortado com turbulência: ruído rosa por dois passa-banda em série; o centro e o volume oscilam ao acaso."""
    n = int(duration * SR)
    center = sweep(freqs, n) * wobble(n, 40, 0.18)
    raw = pink(duration)
    air = lowpass(bandpass(bandpass(raw, center, 1.2), center, 1.2), center * 2.5)
    low = lowpass(lowpass(raw, center * 0.4), center * 0.4)
    mixed = normalize(air) + 0.5 * normalize(low)
    return mixed * envelope[:n] * wobble(n, 60, 0.3)


# ===== Os sons =====


def hit_light(take: int) -> np.ndarray:
    """Soco que acerta (jab e direto): soco gravado + estalo de couro + um sopro curto, numa sala pequena."""
    core = cut(onset(load_ogg(f"impactPunch_medium_00{take}")), 0.42, 0.2)
    x = place(0.45, (core, 0, 1.0), (slap(), 0.001, 0.35), (air_puff(0.15, 1800, 0.03), 0, 0.12))
    return finish(reverb(saturate(presence(x, 1700, 1.2), 1.3), 0.35, 0.12), 0.04)


def hit_barrage(take: int, factor: float) -> np.ndarray:
    """Soco da Rajada: mais curto e seco (13 em 1,3 s)."""
    core = cut(pitch(onset(load_ogg(f"impactPunch_medium_00{take}")), factor), 0.17, 0.05)
    x = place(0.18, (core, 0, 1.0), (slap(), 0.001, 0.25))
    return finish(saturate(presence(x, 1800, 1.0), 1.4), 0.03)


def hit_heavy() -> np.ndarray:
    """Golpe pesado: soco gravado mais grave e dobrado, pancada funda no corpo, estalo, pedras rolando e um sopro de
    ar que escurece (a onda de choque), numa sala."""
    d = 1.1
    n = int(d * SR)
    core = pitch(onset(load_ogg("impactPunch_heavy_001")), 0.86)
    double = pitch(onset(load_ogg("impactPunch_heavy_000")), 0.95)
    body = pitch(onset(load_ogg("impactSoft_heavy_001")), 0.8)
    debris = lowpass(onset(load_ogg("impactMining_000")), 6000)
    blast = normalize(lowpass(pink(d), sweep([(0, 7000), (0.15, 2000), (0.5, 400), (1, 250)], n), 0.8))
    blast *= decay(d, 0.14, 0.002)
    x = place(
        d,
        (core, 0, 1.0),
        (double, 0.004, 0.45),
        (body, 0, 0.6),
        (slap(), 0.001, 0.4),
        (debris, 0.025, 0.3),
        (blast, 0, 0.3),
    )
    x = cut(x, d, 0.3)  # as camadas acabam juntas, sem corte seco (estalava aos 1,1 s)
    # O grave enche o teto do arquivo e quase não se ouve (no celular, nada): abaixo de 70 Hz sai; abaixo de 150, -4 dB.
    x = shelf(highpass(presence(x, 1400, 0.9), 70), 150, -4)
    return finish(reverb(saturate(x, 2.2), 1.0, 0.3), 0.15)


def swing(cloth: str) -> np.ndarray:
    """Soco rápido cortando o ar: manga de pano gravada + ar turbulento, com os dois picos juntos."""
    d = 0.26
    air = turbulent_air(d, [(0, 600), (0.45, 1900), (1, 900)], hump(d, 0.45))
    rustle = onset(load_ogg(cloth))
    start = max(0.0, 0.45 * d - peak_time(rustle))
    return finish(place(d + 0.15, (air, 0, 0.6), (rustle, start, 0.8)), 0.04)


def swing_heavy() -> np.ndarray:
    """Golpe largo (gancho): pano mais grave e ar mais cheio."""
    d = 0.36
    air = turbulent_air(d, [(0, 350), (0.5, 1300), (1, 500)], hump(d, 0.5))
    rustle = pitch(onset(load_ogg("cloth1")), 0.85)
    start = max(0.0, 0.5 * d - peak_time(rustle))
    return finish(place(d + 0.2, (air, 0, 0.7), (rustle, start, 0.8)), 0.05)


def spin() -> np.ndarray:
    """Chute giratório: dois picos (a perna passa duas vezes), cada um com o seu pano."""
    d = 0.48
    x = np.linspace(0, 1, int(d * SR))
    envelope = 0.55 * np.exp(-(((x - 0.3) / 0.13) ** 2)) + 1.0 * np.exp(-(((x - 0.72) / 0.14) ** 2))
    air = turbulent_air(d, [(0, 450), (0.3, 1700), (0.5, 800), (0.72, 2000), (1, 600)], envelope)
    first = onset(load_ogg("cloth3"))
    second = onset(load_ogg("cloth1"))
    return finish(
        place(
            d + 0.2,
            (air, 0, 0.7),
            (first, max(0.0, 0.3 * d - peak_time(first)), 0.45),
            (second, max(0.0, 0.72 * d - peak_time(second)), 0.8),
        ),
        0.05,
    )


CHORD = (523.25, 659.25, 783.99, 1046.5)  # dó maior (dó5, mi5, sol5, dó6): o mesmo do Foco


def charge() -> np.ndarray:
    """Carga da Palma e do golpe final da Rajada: a mesma família do brilho do Foco (aprovado), curta, chegando ao
    topo em ~0,12 s (quando o soco sai)."""
    d = 0.2
    n = int(d * SR)
    x = np.linspace(0, 1, n)
    rise = 1.5 * 2 ** (x * 0.8)
    shimmer = np.zeros(n)
    for k, f in enumerate(CHORD):
        vibrato = 1 + 0.006 * np.sin(2 * np.pi * (5.5 + k) * x * d)
        shimmer += tone(f * rise * vibrato, d, (1.0, 0.2)) / (1 + k * 0.3)
    tremolo = 0.75 + 0.25 * np.sin(2 * np.pi * 24 * x * d)
    env = np.clip(x / 0.62, 0, 1) ** 1.6 * np.clip((1 - x) / 0.38, 0, 1) ** 0.7
    breath = normalize(lowpass(bandpass(pink(d), sweep([(0, 1500), (1, 5000)], n), 1.2), 6000))
    return finish((shimmer * tremolo * 0.6 + breath * 0.45) * env, 0.01)


# Cada som e as suas tomadas (o jogo sorteia uma por vez, sem repetir a anterior).
SOUNDS: dict[str, list] = {
    "Swing": [lambda: swing("cloth4"), lambda: swing("cloth2")],
    "SwingPesado": [swing_heavy],
    "Giro": [spin],
    "HitLeve": [lambda: hit_light(0), lambda: hit_light(1), lambda: hit_light(3)],
    "HitRajada": [lambda: hit_barrage(2, 1.06), lambda: hit_barrage(4, 1.1), lambda: hit_barrage(0, 1.14)],
    "HitPesado": [hit_heavy],
    "Carga": [charge],
    "FocoCarga": [lambda: load_wav(APPROVED / "FocoCarga.wav")],
    "FocoBurst": [lambda: load_wav(APPROVED / "FocoBurst.wav")],
}


def write_wav(path: Path, x: np.ndarray) -> None:
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def speed(x: np.ndarray, factor: float) -> np.ndarray:
    """O PlaybackSpeed do jogo (altura e duração juntas)."""
    return pitch(x, factor)


def game_volumes(made: dict[str, list[np.ndarray]]) -> dict[str, float]:
    """Volume no jogo de cada som: os aprovados ficam; os outros atingem o alvo de LEVELS (média das tomadas)."""
    level = {name: float(np.mean([perceived(x) for x in takes])) for name, takes in made.items()}
    reference = level[REFERENCE] + 20 * np.log10(FIXED_VOLUMES[REFERENCE])
    volumes = dict(FIXED_VOLUMES)
    for name, target in LEVELS.items():
        volumes[name] = round(10 ** ((reference + target - level[name]) / 20), 2)
        if volumes[name] > 1.0:
            print(f"AVISO: {name} precisa de volume {volumes[name]} (> 1): realce o som no arquivo em vez disso")
    return volumes


def sequence(made: dict[str, list[np.ndarray]], volumes: dict[str, float]) -> np.ndarray:
    """Os golpes na ordem e no tempo do jogo (marcadores das animações), com os volumes do jogo: para ouvir antes de
    subir. Combo, Palma, Chute, Foco e Rajada."""
    events: list[tuple[float, str, int, float]] = []  # (tempo, som, tomada, velocidade)
    t = 0.3
    for k, (whoosh, hit, at) in enumerate([("Swing", "HitLeve", 0.085), ("Swing", "HitLeve", 0.09), ("SwingPesado", "HitPesado", 0.135)]):
        events.append((t, whoosh, k % 2, rng.uniform(0.94, 1.08)))
        events.append((t + at, hit, k % 3, rng.uniform(0.94, 1.1) if hit == "HitLeve" else 1.06))
        t += 0.6
    t += 1.2
    events += [(t + 0.02, "Carga", 0, 1.0), (t + 0.145, "HitPesado", 0, 1.0)]  # Palma
    t += 1.8
    events += [(t, "Giro", 0, 0.98), (t + 0.22, "HitPesado", 0, 1.18)]  # Chute
    t += 1.8
    events += [(t + 0.1, "FocoCarga", 0, 1.0), (t + 0.52, "FocoBurst", 0, 1.0)]  # Foco
    t += 3.0
    for k in range(12):  # Rajada
        events.append((t + 0.1 + k * 0.1, "HitRajada", k % 3, rng.uniform(0.9, 1.15)))
    events += [(t + 1.33, "Carga", 0, 1.0), (t + 1.42, "HitPesado", 0, 0.99)]
    total = np.zeros(int((t + 3.5) * SR))
    for at, name, take, factor in events:
        clip = speed(made[name][take % len(made[name])], factor) * volumes[name]
        a = int(at * SR)
        b = min(len(total), a + len(clip))
        total[a:b] += clip[: b - a]
    return total / max(1.0, np.max(np.abs(total)) / 0.95)


def main() -> None:
    previews = None
    if "--previas" in sys.argv:
        previews = Path(sys.argv[sys.argv.index("--previas") + 1])
        previews.mkdir(parents=True, exist_ok=True)

    made = {name: [make() for make in takes] for name, takes in SOUNDS.items()}
    volumes = game_volumes(made)
    sprite = [np.zeros(int(0.05 * SR))]
    cursor = 0.05
    regions: dict[str, list[tuple[float, float]]] = {}
    for name, takes in made.items():
        for x in takes:
            regions.setdefault(name, []).append((cursor, cursor + len(x) / SR))
            sprite.append(x)
            sprite.append(np.zeros(int(GAP * SR)))
            cursor += len(x) / SR + GAP
    full = np.concatenate(sprite)
    write_wav(OUT, full)
    print(f"{OUT} ({len(full) / SR:.2f} s)")
    print("-- SOUNDS para o client/AttackSounds:")
    for name, spans in regions.items():
        takes = ", ".join(f"NumberRange.new({a - 0.004:.3f}, {b + 0.004:.3f})" for a, b in spans)
        print(f"\t{name} = {{ volume = {volumes[name]}, takes = {{ {takes} }} }},")
    if previews:
        for name, takes in made.items():
            for k, x in enumerate(takes, start=1):
                write_wav(previews / f"{name}{k if len(takes) > 1 else ''}.wav", x)
        write_wav(previews / "sequencia.wav", sequence(made, volumes))
        print(f"prévias em {previews}")


if __name__ == "__main__":
    main()
