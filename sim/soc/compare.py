"""Compara el sonido de la maquina simulada con el de tools/render_song, por tramos de un segundo."""
import sys
import wave

import numpy as np


def env(f, n=240):
    w = wave.open(f)
    x = np.abs(np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, 2).astype(float).mean(1))
    return x[:len(x) // n * n].reshape(-1, n).mean(1)


a, b = env(sys.argv[1]), env(sys.argv[2])
best = []
for i in range(300, min(len(a), len(b)) - 260, 200):
    r = [(np.corrcoef(a[i:i + 200], b[i + k:i + k + 200])[0, 1], k * 5) for k in range(-50, 50)]
    best.append(max(r))
c, d = [x[0] for x in best], [x[1] for x in best]
print(f"CPU frente a render: {len(best)} tramos, parecido medio {np.mean(c):.3f}, peor {min(c):.3f}, desfase de {min(d)} a {max(d)} ms")
