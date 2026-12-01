#!/usr/bin/env python3
"""Confere uma gravação da saída de áudio feita com `--audio-dump=<wav>`.

    python tools/check_audio_dump.py logs/mix.wav

Imprime, em janelas de 4 s (as mesmas das linhas PERF/SOM), o pico e o RMS em dBFS, as
amostras no teto e a energia por faixa de frequência. É o que valida a mixagem sem ouvir:
o limitador do Master tem de segurar o pico abaixo de 0 dBFS e nada pode ficar colado no teto.
Sai com código 1 se houver clipping.
"""
import sys
import wave

import numpy as np


def db(x):
    return 20.0 * np.log10(max(float(x), 1e-9))


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    path = sys.argv[1]
    with wave.open(path, "rb") as w:
        rate = w.getframerate()
        channels = w.getnchannels()
        width = w.getsampwidth()
        raw = w.readframes(w.getnframes())
    if width != 2:
        print("esperava 16 bits, veio %d" % (width * 8))
        return 2
    x = np.frombuffer(raw, dtype="<i2").astype(float) / 32768.0
    x = x.reshape(-1, channels)
    seconds = x.shape[0] / rate
    print("%s: %.1f s, %d Hz, %d canais" % (path, seconds, rate, channels))
    edges = [0, 100, 500, 2000, 8000, rate / 2 + 1]
    window = int(4 * rate)
    clipped_total = 0
    for start in range(0, x.shape[0], window):
        seg = x[start:start + window]
        if seg.shape[0] < rate:
            break
        mono = seg.mean(axis=1)
        peak = np.max(np.abs(seg))
        rms = np.sqrt(np.mean(seg * seg))
        clipped = int(np.sum(np.abs(seg) >= 0.999))
        clipped_total += clipped
        spec = np.abs(np.fft.rfft(mono)) ** 2
        freqs = np.fft.rfftfreq(mono.size, 1.0 / rate)
        total = np.sum(spec) + 1e-20
        bands = [100.0 * np.sum(spec[(freqs >= a) & (freqs < b)]) / total for a, b in zip(edges[:-1], edges[1:])]
        side = db(np.sqrt(np.mean(seg[:, 0] ** 2))) - db(np.sqrt(np.mean(seg[:, -1] ** 2)))
        print("  %5.1f-%5.1f s  pico %6.1f dBFS  RMS %6.1f dBFS  no teto %4d  E-D %+5.1f dB  <100 %2.0f%% · 100-500 %2.0f%% · 0,5-2k %2.0f%% · 2-8k %2.0f%% · >8k %2.0f%%" % (
            start / rate, (start + seg.shape[0]) / rate, db(peak), db(rms), clipped, side, *bands))
    peak = np.max(np.abs(x))
    rms = np.sqrt(np.mean(x * x))
    # amostras seguidas iguais no valor máximo = topo achatado (clipping de verdade)
    flat = int(np.sum((np.abs(x[1:]) >= 0.999) & (x[1:] == x[:-1])))
    print("TOTAL pico %.1f dBFS · RMS %.1f dBFS · amostras no teto %d · topo achatado %d -> %s" % (
        db(peak), db(rms), clipped_total, flat, "sem clipping" if clipped_total == 0 else "CLIPPING"))
    return 0 if clipped_total == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
