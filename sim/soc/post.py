import struct
import wave
from pathlib import Path

from PIL import Image

o = Path("out")
for p in sorted(o.glob("*.ppm")):
    Image.open(p).resize((960, 720), Image.NEAREST).save(p.with_suffix(".png"))
def raw(name):
    d = (o / name).read_bytes()
    return d[:len(d) // 4 * 4]


d, m = raw("i2s.raw"), raw("mix.raw")
with wave.open(str(o / "audio.wav"), "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000); w.writeframes(d)
s = struct.unpack(f"<{len(d) // 2}h", d)
print(f"audio: {len(s) / 96000:.2f} s, pico izq {max(map(abs, s[::2]))}, der {max(map(abs, s[1::2]))}, a tope {sum(abs(x) >= 32767 for x in s)}")
# lo que sale por los pines tiene que ser, muestra a muestra, lo que entrega la mezcla (con su retardo fijo)
ok = [k for k in range(4) if d[:len(m) // 8 * 4] == m[4 * k:4 * k + len(m) // 8 * 4] and any(d)]
ok = [k for k in ok if d[:len(m) - 4 * k - 16] == m[4 * k:len(m) - 16]] or [k for k in range(-4, 0) if d[-4 * k:len(m) - 16] == m[:len(m) - 16 + 4 * k]]
print("I2S: identico a la mezcla" if ok else "I2S: DISTINTO de la mezcla")
if not ok:
    raise SystemExit(1)
b = (o / "profiles.bin").read_bytes()
for i in range(8):
    p = bytearray(b[256 * i:256 * i + 256])
    if p[0xA0]:
        (o / f"profile{i}.bin").write_bytes(p)
