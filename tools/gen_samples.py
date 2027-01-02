#!/usr/bin/env python3
"""firmware/samples.h: bateria y efectos sintetizados, y la voz de Analogizer Jr. (espeak-ng).

Necesita numpy, scipy y espeak-ng. El resultado esta en el repositorio: solo hace falta para cambiarlo.
"""
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt

R = 16000
rng = np.random.default_rng(2151)


def t(ms):
    return np.arange(int(R * ms / 1000)) / R


def env(x, decay):
    return np.exp(-x / (decay / 1000))


def band(x, lo=None, hi=None, sr=R):
    if lo:
        x = sosfilt(butter(2, lo, "high", fs=sr, output="sos"), x)
    if hi:
        x = sosfilt(butter(2, hi, "low", fs=sr, output="sos"), x)
    return x


def noise(n):
    return rng.uniform(-1, 1, n)


def sweep(x, f0, f1, decay):
    f = f1 + (f0 - f1) * np.exp(-x / (decay / 1000))
    return np.sin(2 * np.pi * np.cumsum(f) / R)


def kick():
    x = t(230)
    return np.tanh(3.2 * sweep(x, 330, 46, 20) * env(x, 95)) + 0.35 * band(noise(len(x)), 1800) * env(x, 3)


def clap():
    x = t(230)
    e = sum(env(np.maximum(x - d, 0), 5) * (x >= d) for d in (0, .011, .022)) + 1.1 * env(np.maximum(x - .032, 0), 60) * (x >= .032)
    return np.tanh(1.8 * band(noise(len(x)), 900, 5200) * e)


def crash():
    x = t(750)
    metal = sum(np.sign(np.sin(2 * np.pi * f * x)) for f in (2110, 2957, 3511, 4231, 5347, 6317)) / 6
    return band(0.5 * metal + noise(len(x)), 2600) * env(x, 230)


def snare():
    x = t(190)
    body = sweep(x, 330, 180, 15) * env(x, 38)
    return np.tanh(1.6 * (0.7 * body + 0.9 * band(noise(len(x)), 1100, 7000) * env(x, 55)))


def hat(decay, ms):
    x = t(ms)
    metal = sum(np.sign(np.sin(2 * np.pi * f * x)) for f in (3110, 4327, 5211, 6133, 7079)) / 5
    return band(0.6 * metal + 0.7 * noise(len(x)), 5200) * env(x, decay)


def tom():
    x = t(210)
    return np.tanh(1.6 * sweep(x, 210, 105, 45) * env(x, 85)) + 0.12 * band(noise(len(x)), 900, 4000) * env(x, 18)


def marimba(f, decay=45, ms=110):
    x = t(ms)
    return np.sin(2 * np.pi * f * x) * env(x, decay) + 0.35 * np.sin(2 * np.pi * 3.93 * f * x) * env(x, decay / 4)


def key():
    x = t(45)
    return band(noise(len(x)), 1800, 6000) * env(x, 4) + 0.6 * np.sin(2 * np.pi * 420 * x) * env(x, 9)


def back():
    x = t(150)
    return np.tanh(1.5 * sweep(x, 620, 190, 50) * env(x, 60))


def voice(text, speed=150, pitch=78):
    """Voz de robot pequeno: espeak-ng agudo, con un anillo suave y recortada."""
    with tempfile.TemporaryDirectory() as d:
        f = f"{d}/v.wav"
        subprocess.run(["espeak-ng", "-v", "en-us", "-s", str(speed), "-p", str(pitch), "-a", "180", "-w", f, text], check=True)
        with wave.open(f) as w:
            sr, a = w.getframerate(), np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768
    a = resample_poly(a, 11025, sr)
    a = band(a, 250, 5000, 11025)
    n = np.arange(len(a)) / 11025
    a = a * (0.72 + 0.28 * np.sign(np.sin(2 * np.pi * 55 * n)))
    on = np.nonzero(np.abs(a) > 0.02 * np.abs(a).max())[0]
    a = a[on[0]:on[-1]]
    a /= np.abs(a).max()
    return np.tanh(2.4 * a)


def vocoder(text, notes, speed=115, pitch=45):
    """La voz de espeak-ng abre y cierra 20 bandas de un acorde de dientes de sierra."""
    with tempfile.TemporaryDirectory() as d:
        f = f"{d}/v.wav"
        subprocess.run(["espeak-ng", "-v", "en-us", "-s", str(speed), "-p", str(pitch), "-a", "180", "-w", f, text], check=True)
        with wave.open(f) as w:
            sr, a = w.getframerate(), np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768
    on = np.nonzero(np.abs(a) > 0.02 * np.abs(a).max())[0]
    a = a[on[0]:on[-1]]
    a = np.concatenate([a, np.zeros(int(sr * .05))])
    x = np.arange(len(a)) / sr
    car = sum(2 * ((440 * 2 ** ((n - 69) / 12) * c * x) % 1) - 1 for n in notes for c in (0.996, 1.004)) / len(notes)
    car = car + 0.35 * noise(len(a))
    edge = np.geomspace(140, 7200, 21)
    low = butter(2, 38, "low", fs=sr, output="sos")
    out = 0
    for lo, hi in zip(edge, edge[1:]):
        bp = butter(3, [lo, hi], "band", fs=sr, output="sos")
        out = out + sosfilt(bp, car) * np.maximum(sosfilt(low, np.abs(sosfilt(bp, a))), 0) * (hi / 900) ** 0.35
    out = resample_poly(out, 11025, sr)
    out = band(out, 120, None, 11025)
    return np.tanh(3.0 * out / np.abs(out).max())


S = [("KICK", kick(), R), ("SNARE", snare(), R), ("CLAP", clap(), R), ("CRASH", crash(), R), ("HAT", hat(16, 50), R), ("OPENHAT", hat(75, 190), R), ("TOM", tom(), R),
     ("MOVE", marimba(880), R), ("KEY", key(), R), ("BACK", back(), R),
     ("V_HELLO", voice("Analogizer!", 135), 11025), ("V_SAVED", voice("Got it!"), 11025), ("V_NO", voice("Oh oh!"), 11025),
     ("VOC_NAME", vocoder("Analogizer", (50, 57, 62, 65, 69)), 11025),              # re menor
     ("VOC_KHZ", vocoder("fifteen kilohertz", (46, 53, 58, 62, 65), 125), 11025)]      # si bemol
out = ["// Generado por tools/gen_samples.py: no editar", "#pragma once", "#include <stdint.h>"]
data, rows = [], []
for name, a, sr in S:
    a = a / np.abs(a).max()
    k = min(len(a), 60)
    a[-k:] *= np.linspace(1, 0, k)
    b = np.round(a * 126).astype(int)
    rows.append((name, len(data), len(b), round(sr / 48000 * 4096)))
    data += list(b)
out += ["enum { " + ", ".join("S_" + r[0] for r in rows) + " };",
        "static const struct { uint32_t at; uint16_t len, step; } SAMPLE[] = { " + ", ".join(f"{{ {a}, {n}, {s} }}" for _, a, n, s in rows) + " };",
        f"static const int8_t SAMPLE_DATA[{len(data)}] = {{"]
out += ["    " + ",".join(map(str, data[i:i + 32])) + "," for i in range(0, len(data), 32)] + ["};"]
(Path(__file__).resolve().parent.parent / "firmware" / "samples.h").write_text("\n".join(out) + "\n", newline="\n")
for r in rows:
    print(r)
print("total", len(data))
