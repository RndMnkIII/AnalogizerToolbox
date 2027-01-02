import struct
import wave
from pathlib import Path

from PIL import Image

o = Path("out")
for p in sorted(o.glob("*.ppm")):
    Image.open(p).resize((960, 720), Image.NEAREST).save(p.with_suffix(".png"))
d = (o / "audio.raw").read_bytes()
d = d[:len(d) // 4 * 4]
with wave.open(str(o / "audio.wav"), "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000); w.writeframes(d)
s = struct.unpack(f"<{len(d) // 2}h", d)
print(f"audio: {len(s) / 96000:.2f} s, pico izq {max(map(abs, s[::2]))}, der {max(map(abs, s[1::2]))}")
b = (o / "profiles.bin").read_bytes()
for i in range(8):
    p = bytearray(b[256 * i:256 * i + 256])
    if p[0xA0]:
        (o / f"profile{i}.bin").write_bytes(p)
