#!/usr/bin/env python3
"""firmware/samples.h: efectos sintetizados, sacados del mundo del tubo,, y la voz de Analogizer Jr. (espeak-ng).

Necesita numpy, scipy y espeak-ng. El resultado esta en el repositorio: solo hace falta para cambiarlo.
"""
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt

HI = 22050
rng = np.random.default_rng(2151)


def env(x, decay):
    return np.exp(-x / (decay / 1000))


def band(x, lo=None, hi=None, sr=HI):
    if lo:
        x = sosfilt(butter(2, lo, "high", fs=sr, output="sos"), x)
    if hi:
        x = sosfilt(butter(2, hi, "low", fs=sr, output="sos"), x)
    return x


def noise(n):
    return rng.uniform(-1, 1, n)


def room(x, sr, wet=.3, tail=200, dark=5000):
    """Sala grabada en la propia muestra: el hardware no tiene reverberacion."""
    n = int(sr * tail / 1000)
    ir = band(noise(n), 250, min(dark, sr * .45), sr) * np.exp(-np.arange(n) / (sr * tail / 5000))
    w = np.convolve(x, ir)
    x = np.concatenate([x, np.zeros(len(w) - len(x))])
    return x + w * wet * np.abs(x).max() / np.abs(w).max()


def tone(x, f):
    """Seno de frecuencia variable: f en Hz, un valor por muestra."""
    return np.sin(2 * np.pi * np.cumsum(f * np.ones(len(x))) / HI)


def at(n, *parts):
    """Coloca cada trozo en su milisegundo."""
    out = np.zeros(int(HI * n / 1000))
    for ms, p in parts:
        i = int(HI * ms / 1000)
        p = p[:len(out) - i]
        out[i:i + len(p)] += p
    return out


def ms(n):
    return np.arange(int(HI * n / 1000)) / HI


def ring(n, *modes):
    """Golpe: suma de resonancias (Hz, caida en ms, nivel) y un chasquido."""
    x = ms(n)
    return sum(g * np.sin(2 * np.pi * f * x) * env(x, d) for f, d, g in modes) + .5 * band(noise(len(x)), 1500, None, HI) * env(x, 1.2)


def relay():
    """Rele de dos tiempos: el contacto pega y rebota."""
    hit = ring(50, (3150, 5, 1), (1870, 8, .8), (240, 16, .9))
    return room(at(75, (0, hit), (11, .55 * hit), (19, .2 * hit)), HI, .25, 60)


def power():
    """Encendido de un tubo: rele, bobina de desmagnetizado, la alta tension subiendo y la estatica del cristal."""
    x = ms(1050)
    f = 50 * (1 + .012 * np.sin(2 * np.pi * 7 * x))
    ph = 2 * np.pi * np.cumsum(f) / HI
    coil = np.tanh(2.5 * (np.sin(ph) + .7 * np.sin(2 * ph) + .5 * np.sin(4 * ph + 1) + .35 * np.sin(6 * ph)))
    rattle = band(noise(len(x)), 1400, 4200, HI) * np.maximum(np.sin(2 * ph), 0) ** 6
    boom = (coil + 1.3 * rattle) * np.minimum(x / .012, 1) * (env(x, 190) + .12 * env(x, 600))
    whine = .16 * tone(x, 7600 * (1 - np.exp(-x / .28)) + 300) * np.minimum(x / .2, 1) * np.minimum((x[-1] - x) / .5, 1)
    crackle = band(noise(len(x)) * (rng.uniform(size=len(x)) > .992 + .0075 * x / x[-1]), 2000, None, HI) * np.minimum(np.maximum(x - .18, 0) / .1, 1)
    return at(1050, (0, .8 * relay()), (28, boom + whine + .8 * crackle))


def collapse():
    """Apagado: la imagen se encoge a un punto y el cristal chisporrotea."""
    x = ms(380)
    zap = np.tanh(2 * tone(x, 60 + 6800 * np.exp(-x / .045))) * env(x, 75)
    thump = tone(x, 48 + 130 * np.exp(-x / .03)) * env(x, 70)
    crackle = band(noise(len(x)) * (rng.uniform(size=len(x)) > .985 + .014 * x / x[-1]), 2500, None, HI)
    return .8 * zap + .9 * thump + .7 * crackle * np.minimum(x / .05, 1)


def channel():
    """Cambio de canal: una rafaga de nieve que barre hacia arriba."""
    x = ms(210)
    n, out = noise(len(x)), np.zeros(len(x))
    lo = bd = 0.
    for i, v in enumerate(n):
        k = 2 * np.sin(np.pi * (500 + 7500 * (x[i] / x[-1]) ** 1.6) / HI)
        k = min(k, 1.2)
        lo += k * bd
        bd += k * (v - lo - .5 * bd)
        out[i] = bd
    return out * np.sin(np.pi * np.minimum(x / x[-1], 1)) ** 1.5


def lock():
    """La imagen pierde el sincronismo, se retuerce y engancha."""
    x = ms(330)
    loose = env(x, 75)
    f = 1046 * (1 + .55 * loose * np.sin(2 * np.pi * 17 * x) + .25 * loose * np.sin(2 * np.pi * 41 * x))
    a = np.tanh(1.5 * tone(x, f)) * (.35 + .65 * (np.sin(2 * np.pi * 60 * x) > -.4 - 2 * (1 - loose)))
    return (a * .7 + .9 * band(noise(len(x)), 1500, None, HI) * loose ** 1.5) * np.minimum(x / .004, 1) * np.minimum((x[-1] - x) / .12, 1)


def hold():
    """Imagen rodando: no vale."""
    x = ms(330)
    buzz = 2 * ((118 * x) % 1) - 1 + 2 * ((125 * x) % 1) - 1
    bars = (np.sin(2 * np.pi * (11 - 9 * x) * x) > -.25).astype(float)
    bars = np.convolve(bars, np.ones(72) / 72, "same")
    return band(np.tanh(1.4 * buzz), 90, 3200, HI) * bars * np.minimum((x[-1] - x) / .08, 1)


def plug():
    """Un conector que entra: roce, tope y clic."""
    x = ms(70)
    scrape = .35 * band(noise(len(x)), 1800, 6500, HI) * (x / x[-1]) ** 2 * (.6 + .4 * np.sin(2 * np.pi * 130 * x))
    return room(at(150, (0, scrape), (66, ring(80, (155, 24, 1.3), (980, 10, .6), (2600, 5, .7))), (84, .6 * ring(30, (3900, 4, 1), (2200, 5, .5)))), HI, .25, 60)


def disk():
    """Cabezal escribiendo: saltos cortos e irregulares."""
    parts, t0 = [], 0
    for gap, f, g in ((0, 820, 1), (38, 1010, .7), (31, 900, .8), (31, 1120, .6), (62, 820, 1), (27, 960, .7), (27, 1060, .7), (27, 1180, .6), (70, 700, 1)):
        t0 += gap
        parts.append((t0, g * ring(40, (f, 9, 1), (f * 2.3, 5, .6), (190, 14, .7))))
    return room(at(390, *parts), HI, .2, 60)


def typed():
    """Tecla mecanica: baja y sube."""
    return at(80, (0, ring(35, (2700, 3, 1), (1250, 6, .6), (330, 10, .7))), (46, .35 * ring(25, (3600, 3, 1), (1700, 4, .5))))


def tick():
    return ring(22, (2350, 3.5, 1), (4700, 2, .4))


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


S = [("TICK", tick(), HI), ("TYPE", typed(), HI), ("RELAY", relay(), HI), ("CHANNEL", channel(), HI), ("PLUG", plug(), HI),
     ("LOCK", lock(), HI), ("HOLD", hold(), HI), ("DISK", disk(), HI), ("COLLAPSE", collapse(), HI), ("POWER", power(), HI),
     ("V_HELLO", voice("Analogizer!", 135), 11025), ("V_SAVED", voice("Got it!"), 11025), ("V_NO", voice("Oh oh!"), 11025)]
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
