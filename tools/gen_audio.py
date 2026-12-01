#!/usr/bin/env python3
"""Sintetiza todos os sons do Project Vortex (nenhum asset de terceiros).

    python tools/gen_audio.py            grava os .wav em assets/audio/ e imprime a tabela de níveis
    python tools/gen_audio.py --check    só confere os arquivos que já existem (pico, RMS, espectro)

Tudo é ruído moldado e senoides amortecidas, com semente fixa: rodar de novo gera os mesmos
arquivos, byte a byte. Mono, 16 bits, 32 kHz.

Os sons contínuos (rugido, vento, chuva) são montados no domínio da frequência com fase
aleatória: o sinal é periódico no comprimento do arquivo, então o laço fecha sem emenda e sem
crossfade. Os envelopes lentos também têm um número inteiro de ciclos.

Depois de gerar, reimporte: godot --path . --headless --import
"""
import os
import sys
import wave

import numpy as np

RATE = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")


def db(x):
    return 20.0 * np.log10(max(float(x), 1e-12))


def shaped_noise(rng, seconds, gain_of_freq):
    """Ruído periódico com o espectro de amplitude dado por gain_of_freq(f em Hz)."""
    n = int(seconds * RATE)
    freqs = np.fft.rfftfreq(n, 1.0 / RATE)
    mag = gain_of_freq(freqs)
    mag[0] = 0.0
    phase = rng.uniform(0.0, 2.0 * np.pi, freqs.size)
    x = np.fft.irfft(mag * np.exp(1j * phase), n)
    return x / (np.sqrt(np.mean(x * x)) + 1e-12)


def band(freqs, lo, hi, slope_lo=4.0, slope_hi=4.0):
    """Passa-faixa suave: sobe com f^slope_lo até lo, cai com f^-slope_hi depois de hi."""
    f = np.maximum(freqs, 1e-3)
    return 1.0 / np.sqrt(1.0 + (lo / f) ** (2.0 * slope_lo)) / np.sqrt(1.0 + (f / hi) ** (2.0 * slope_hi))


def pink(freqs):
    return 1.0 / np.sqrt(np.maximum(freqs, 20.0))


def lfo(rng, seconds, lo, hi, depth):
    """Envelope lento periódico (média 1, desvio ~depth), com conteúdo entre lo e hi Hz."""
    x = shaped_noise(rng, seconds, lambda f: ((f >= lo) & (f <= hi)).astype(float))
    return np.maximum(1.0 + depth * x, 0.05)


def normalize(x, rms_db=None, peak_db=-3.0):
    """Leva o sinal ao RMS pedido e segura os picos com um joelho suave (tanh) abaixo de peak_db."""
    x = x - np.mean(x)
    if rms_db is not None:
        x = x * (10.0 ** (rms_db / 20.0) / (np.sqrt(np.mean(x * x)) + 1e-12))
    ceiling = 10.0 ** (peak_db / 20.0)
    if rms_db is None:
        return x * (ceiling / (np.max(np.abs(x)) + 1e-12))
    return np.tanh(x / ceiling) * ceiling


def fade(x, t_in, t_out):
    n_in = max(int(t_in * RATE), 1)
    n_out = max(int(t_out * RATE), 1)
    x = x.copy()
    x[:n_in] *= np.linspace(0.0, 1.0, n_in) ** 2
    x[-n_out:] *= np.linspace(1.0, 0.0, n_out) ** 2
    return x


def burst(rng, seconds, lo, hi, decay, attack=0.002):
    """Estalo: ruído em faixa com ataque curto e queda exponencial."""
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    x = shaped_noise(rng, seconds, lambda f: band(f, lo, hi, 2.0, 2.0))
    return x * np.minimum(t / attack, 1.0) * np.exp(-t / decay)


def modes(rng, seconds, freqs, decays, amps):
    """Soma de senoides amortecidas (os modos de uma tábua, de um vidro)."""
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    for f, d, a in zip(freqs, decays, amps):
        x += a * np.sin(2.0 * np.pi * f * t + rng.uniform(0, 2 * np.pi)) * np.exp(-t / d)
    return x


def place(dst, src, at_seconds, gain=1.0):
    i = int(at_seconds * RATE)
    n = min(src.size, dst.size - i)
    if n > 0:
        dst[i:i + n] += src[:n] * gain


# ---- sons contínuos ------------------------------------------------------------------

def tornado_rumble(rng):
    # grave contínuo, 25 a 110 Hz: o "trem de carga" sentido de longe (o espectro medido de
    # tornados concentra energia abaixo de ~100 Hz; a forma exata aqui é estimativa)
    s = 10.0
    x = shaped_noise(rng, s, lambda f: band(f, 28.0, 95.0, 3.0, 2.5) * pink(f))
    return normalize(x * lfo(rng, s, 0.1, 1.6, 0.22), rms_db=-17.0)


def tornado_roar(rng):
    # médio-grave, 90 a 900 Hz, com batimento irregular de 5 a 13 Hz (o rugido de perto)
    s = 10.0
    x = shaped_noise(rng, s, lambda f: band(f, 90.0, 700.0, 2.0, 1.5) * pink(f))
    chug = lfo(rng, s, 5.0, 13.0, 0.16) * lfo(rng, s, 0.1, 1.2, 0.2)
    return normalize(x * chug, rms_db=-18.0)


def wind_low(rng):
    # vento no ouvido: sopro largo de 80 a 600 Hz que sobe e desce devagar
    s = 12.0
    x = shaped_noise(rng, s, lambda f: band(f, 80.0, 420.0, 2.0, 1.2) * pink(f))
    return normalize(x * lfo(rng, s, 0.08, 0.9, 0.3), rms_db=-19.0)


def wind_high(rng):
    # assobio de vento forte: três faixas estreitas entre 500 Hz e 2,6 kHz que se alternam
    s = 12.0
    x = np.zeros(int(s * RATE))
    for centre in (620.0, 1150.0, 2100.0):
        tone = shaped_noise(rng, s, lambda f, c=centre: band(f, c * 0.8, c * 1.25, 5.0, 5.0))
        x += tone * lfo(rng, s, 0.08, 0.7, 0.55) ** 2
    x += 0.5 * shaped_noise(rng, s, lambda f: band(f, 400.0, 3000.0, 1.5, 1.5) * pink(f))
    return normalize(x, rms_db=-21.0)


def rain(rng):
    # chiado de chuva (2 a 9 kHz) mais os pingos próximos (estalos curtos em tempos aleatórios)
    s = 8.0
    n = int(s * RATE)
    x = shaped_noise(rng, s, lambda f: band(f, 1800.0, 9000.0, 1.5, 2.0))
    x += 0.5 * shaped_noise(rng, s, lambda f: band(f, 250.0, 1200.0, 2.0, 2.0) * pink(f) * 30.0)
    drops = np.zeros(n)
    for _ in range(900):
        d = burst(rng, 0.012, rng.uniform(1500.0, 5000.0), 9000.0, rng.uniform(0.001, 0.004), 0.0003)
        i = rng.integers(0, n)
        idx = (i + np.arange(d.size)) % n   # dá a volta: o laço continua sem emenda
        drops[idx] += d * rng.uniform(0.3, 1.0)
    x = x + 0.35 * drops / (np.sqrt(np.mean(drops * drops)) + 1e-12)
    return normalize(x * lfo(rng, s, 0.1, 0.8, 0.08), rms_db=-21.0)


# ---- trovão ------------------------------------------------------------------------------

def thunder(rng, near):
    # perto: estalo seco e largo, depois o ronco; longe: só o ronco, mais grave e arrastado
    # (o ar absorve os agudos e os caminhos de comprimentos diferentes espalham o som no tempo)
    s = 5.5 if near else 7.5
    n = int(s * RATE)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    top = 420.0 if near else 150.0
    body = shaped_noise(rng, s, lambda f: band(f, 30.0, top, 2.0, 1.6) * pink(f))
    env = np.zeros(n)
    # o ronco é uma sequência de chegadas (cada trecho do canal), cada uma com a sua queda
    for _ in range(9 if near else 6):
        at = rng.uniform(0.0, 1.6 if near else 2.6)
        rise = rng.uniform(0.02, 0.08) if near else rng.uniform(0.15, 0.5)
        fall = rng.uniform(0.5, 1.4) if near else rng.uniform(1.0, 2.2)
        d = np.maximum(t - at, 0.0)
        env += rng.uniform(0.4, 1.0) * (1.0 - np.exp(-d / rise)) * np.exp(-d / fall) * (t >= at)
    x += body * env
    if near:
        place(x, burst(rng, 0.5, 150.0, 6000.0, 0.07, 0.001), 0.0, 1.6)
        place(x, burst(rng, 0.4, 100.0, 3000.0, 0.09, 0.002), 0.11, 1.0)
        place(x, burst(rng, 0.4, 100.0, 2500.0, 0.1, 0.002), 0.27, 0.7)
    return normalize(fade(x, 0.002 if near else 0.25, 1.5), peak_db=-2.0)


# ---- eventos --------------------------------------------------------------------------------

def wood_crack(rng):
    # madeira partindo: 2 a 5 estalos em sequência, cada um um clique largo mais os modos da tábua
    s = 0.5
    x = np.zeros(int(s * RATE))
    at = 0.0
    for k in range(rng.integers(2, 6)):
        f0 = rng.uniform(260.0, 900.0)
        fr = f0 * np.array([1.0, 2.76, 5.4, 8.9])   # razões dos modos de flexão de uma barra livre
        hit = burst(rng, 0.12, 700.0, 6500.0, rng.uniform(0.004, 0.012), 0.0005)
        hit = hit + 0.5 * modes(rng, 0.12, fr, [0.03, 0.018, 0.01, 0.006], [1.0, 0.6, 0.35, 0.2])
        place(x, hit, at, rng.uniform(0.5, 1.0) * (1.0 if k == 0 else 0.7))
        at += rng.uniform(0.015, 0.09)
    return normalize(fade(x, 0.0005, 0.08), peak_db=-3.0)


def impact(rng):
    # pancada surda: peça pesada batendo no chão ou numa parede
    s = 0.7
    n = int(s * RATE)
    t = np.arange(n) / RATE
    f = 55.0 + 60.0 * np.exp(-t / 0.04) + rng.uniform(-8.0, 8.0)
    thump = np.sin(2.0 * np.pi * np.cumsum(f) / RATE) * np.exp(-t / 0.13)
    x = thump + 0.6 * burst(rng, s, 60.0, 700.0, 0.05, 0.001) + 0.25 * burst(rng, s, 400.0, 3000.0, 0.02, 0.0005)
    place(x, burst(rng, 0.2, 200.0, 2000.0, 0.03, 0.001), rng.uniform(0.06, 0.16), 0.3)
    return normalize(fade(x, 0.0005, 0.2), peak_db=-3.0)


def glass(rng):
    # vidro estilhaçando: estalo inicial e uma chuva de cacos (senoides agudas curtas)
    s = 0.9
    n = int(s * RATE)
    x = np.zeros(n)
    place(x, burst(rng, 0.2, 1500.0, 12000.0, 0.02, 0.0003), 0.0, 1.2)
    for _ in range(70):
        at = rng.exponential(0.12)
        if at > s - 0.1:
            continue
        f0 = rng.uniform(2200.0, 9500.0)
        shard = modes(rng, 0.09, [f0, f0 * rng.uniform(1.4, 1.9)], [rng.uniform(0.006, 0.03), 0.008], [1.0, 0.5])
        place(x, shard, at, rng.uniform(0.15, 0.6) * np.exp(-at / 0.3))
    x += 0.4 * burst(rng, s, 3000.0, 12000.0, 0.18, 0.002)
    return normalize(fade(x, 0.0003, 0.2), peak_db=-4.0)


def hail_hit(rng):
    # pedra de granizo num telhado ou no chão duro: toque seco e curto
    x = burst(rng, 0.09, 900.0, 5000.0, 0.006, 0.0003)
    x += 0.5 * modes(rng, 0.09, [rng.uniform(500.0, 1100.0)], [0.012], [1.0])
    return normalize(fade(x, 0.0003, 0.03), peak_db=-6.0)


SOUNDS = [
    ("tornado_rumble", tornado_rumble, 1, True),
    ("tornado_roar", tornado_roar, 1, True),
    ("wind_low", wind_low, 1, True),
    ("wind_high", wind_high, 1, True),
    ("rain", rain, 1, True),
    ("thunder_near", lambda r: thunder(r, True), 2, False),
    ("thunder_far", lambda r: thunder(r, False), 2, False),
    ("wood_crack", wood_crack, 4, False),
    ("impact", impact, 3, False),
    ("glass", glass, 2, False),
    ("hail_hit", hail_hit, 2, False),
]


def write_wav(path, x):
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def read_wav(path):
    with wave.open(path, "rb") as w:
        rate = w.getframerate()
        data = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32768.0
        if w.getnchannels() > 1:
            data = data.reshape(-1, w.getnchannels()).mean(axis=1)
    return data, rate


def report(name, x, rate, loop):
    """Pico, RMS, amostras no teto, centroide e a energia por faixa (o que não dá para ouvir daqui)."""
    peak = np.max(np.abs(x))
    rms = np.sqrt(np.mean(x * x))
    clipped = int(np.sum(np.abs(x) >= 0.999))
    spec = np.abs(np.fft.rfft(x)) ** 2
    freqs = np.fft.rfftfreq(x.size, 1.0 / rate)
    total = np.sum(spec) + 1e-20
    centroid = np.sum(freqs * spec) / total
    edges = [0, 100, 500, 2000, 8000, rate / 2 + 1]
    bands = [100.0 * np.sum(spec[(freqs >= a) & (freqs < b)]) / total for a, b in zip(edges[:-1], edges[1:])]
    seam = ""
    if loop:
        # salto na emenda do laço comparado com o salto típico entre amostras vizinhas
        step = np.sqrt(np.mean(np.diff(x) ** 2)) + 1e-12
        seam = " emenda %.1f×" % (abs(x[0] - x[-1]) / step)
    print("%-18s %5.2f s  pico %6.1f dBFS  RMS %6.1f dBFS  no teto %d  centroide %5.0f Hz  <100 %2.0f%% · 100-500 %2.0f%% · 0,5-2k %2.0f%% · 2-8k %2.0f%% · >8k %2.0f%%%s" % (
        name, x.size / rate, db(peak), db(rms), clipped, centroid, *bands, seam))
    return clipped == 0 and peak < 0.999


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    check_only = "--check" in sys.argv
    os.makedirs(OUT, exist_ok=True)
    ok = True
    loops = {name: loop for name, _, _, loop in SOUNDS}
    if not check_only:
        for index, (name, make, count, loop) in enumerate(SOUNDS):
            for k in range(count):
                rng = np.random.default_rng(2199 + index * 100 + k)
                suffix = "" if count == 1 else "_%d" % (k + 1)
                write_wav(os.path.join(OUT, name + suffix + ".wav"), make(rng))
    for file in sorted(os.listdir(OUT)):
        if not file.endswith(".wav"):
            continue
        x, rate = read_wav(os.path.join(OUT, file))
        base = file[:-4].rstrip("0123456789").rstrip("_")
        ok = report(file[:-4], x, rate, loops.get(base, False)) and ok
    print("ÁUDIO: %s" % ("sem clipping" if ok else "CLIPPING"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
