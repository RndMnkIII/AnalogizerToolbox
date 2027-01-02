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


def room(x, sr, wet=.3, tail=450, dark=5000):
    """Reverberacion grabada en la propia muestra: el hardware no tiene, y es lo que da profundidad."""
    n = int(sr * tail / 1000)
    ir = band(noise(n), 250, dark, sr) * np.exp(-np.arange(n) / (sr * tail / 5000))
    w = np.convolve(x, ir)
    x = np.concatenate([x, np.zeros(len(w) - len(x))])
    return x + w * wet * np.abs(x).max() / np.abs(w).max()


def saws(x, f, n=7, width=.011):
    """Diente de sierra de n voces desafinadas."""
    return sum(2 * ((f * (1 + width * (k / (n - 1) * 2 - 1)) * x + rng.uniform()) % 1) - 1 for k in range(n)) / n


def hz(midi):
    return 440 * 2 ** ((midi - 69) / 12)


def kick():
    """Redondo y corto, sin distorsion ni chasquido."""
    x = t(210)
    return sweep(x, 150, 47, 22) * env(x, 85) * np.minimum(x / .002, 1)


def clap():
    """Entre chasquido de dedos y palmada, con sala."""
    x = t(70)
    e = sum(env(np.maximum(x - d, 0), 4) * (x >= d) for d in (0, .009)) + .7 * env(np.maximum(x - .016, 0), 18) * (x >= .016)
    return room(band(noise(len(x)), 1300, 4200) * e, R, .35, 130)


def shaker():
    x = t(60)
    return band(noise(len(x)), 4800, 7600) * np.minimum(x / .012, 1) * env(x, 16)


def chord(notes):
    """Acorde de dientes de sierra con el filtro cerrandose: el golpe del house melodico."""
    sr, n = 48000, int(48000 * .55)
    x = np.arange(n) / sr
    a = sum(saws(x, hz(m)) for m in notes)
    out, zi, sos = np.zeros(n), np.zeros((2, 2)), None
    for i in range(0, n, 240):
        cut = 800 + 5600 * np.exp(-x[i] / .13)
        sos = butter(4, cut, "low", fs=sr, output="sos")
        out[i:i + 240], zi = sosfilt(sos, a[i:i + 240], zi=zi)
    out *= np.minimum(x / .004, 1) * np.exp(-x / .3)
    return room(resample_poly(out, 1, 3), R, .4, 420)


def vox():
    """Una voz que no dice nada: 'ah' que se cierra en 'oh'. Nota base: si 4 (71)."""
    sr, n = 48000, int(48000 * .42)
    x = np.arange(n) / sr
    f = hz(71) * (1 + .004 * np.sin(2 * np.pi * 5.2 * x) * np.minimum(x / .2, 1) - .03 * np.exp(-x / .018))
    src = sum(2 * ((np.cumsum(f) / sr * d + p) % 1) - 1 for d, p in ((.996, .1), (1, .5), (1.004, .8))) + .12 * noise(n)
    out = 0
    for (f0, f1), q, g in (((820, 520), 130, 1), ((1250, 900), 150, .7), ((2750, 2600), 220, .3), ((3600, 3500), 300, .18)):
        one = [sosfilt(butter(1, [c - q / 2, c + q / 2], "band", fs=sr, output="sos"), src) for c in (f0, f1)]
        mix = np.minimum(x / .25, 1)
        out = out + g * (one[0] * (1 - mix) + one[1] * mix)
    out *= np.minimum(x / .018, 1) * np.exp(-np.maximum(x - .12, 0) / .11)
    return room(resample_poly(out, 1, 3), R, .4, 380)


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
    car = sum(2 * ((hz(n) * c * x + rng.uniform()) % 1) - 1 for n in notes for c in (0.991, 0.996, 1, 1.004, 1.009)) / len(notes)
    car = car + 0.5 * noise(len(a))
    edge = np.geomspace(140, 7200, 21)
    low = butter(2, 38, "low", fs=sr, output="sos")
    out = 0
    for lo, hi in zip(edge, edge[1:]):
        bp = butter(3, [lo, hi], "band", fs=sr, output="sos")
        out = out + sosfilt(bp, car) * np.maximum(sosfilt(low, np.abs(sosfilt(bp, a))), 0) * (hi / 900) ** 0.35
    out = resample_poly(out, 11025, sr)
    out = band(out, 120, None, 11025)
    return room(np.tanh(1.8 * out / np.abs(out).max()), 11025, .35, 500)


S = [("KICK", kick(), R), ("CLAP", clap(), R), ("HAT", shaker(), R), ("OPENHAT", .8 * hat(38, 110), R), ("TOM", tom(), R),
     ("MOVE", marimba(880), R), ("KEY", key(), R), ("BACK", back(), R),
     ("V_HELLO", voice("Analogizer!", 135), 11025), ("V_SAVED", voice("Got it!"), 11025), ("V_NO", voice("Oh oh!"), 11025),
     ("VOC_NAME", vocoder("Analogizer", (50, 57, 60, 65, 69, 72)), 11025),          # re menor septima
     ("MAJ", chord((58, 65, 70, 72, 74)), R), ("MIN", chord((57, 64, 67, 69, 72)), R),   # si bemol con novena; la menor septima
     ("VOX", vox(), R)]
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
