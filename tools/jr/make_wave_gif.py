#!/usr/bin/env python3
"""Animated GIF of Jr. waving for the README (docs/img/jr_wave.gif), from jr_frames.json.
The 8 phases of the 'wave' pose (the arm frame changes every phase, as in the core)."""
import json, os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "docs", "img", "jr_wave.gif")
S = 6                                                   # pixels per pixel

d = json.load(open(os.path.join(HERE, "jr_frames.json")))
W, H = d["w"], d["h"]
keys = list(d["pal"])
idx = {k: i + 1 for i, k in enumerate(keys)}            # index 0: transparent
palette = [255, 0, 255] + [int(d["pal"][k][i:i + 2], 16) for k in keys for i in (1, 3, 5)]
palette += [0] * (768 - len(palette))
pid = next(p["id"] for p in d["poses"] if p["name"] == "wave")
base = {(b["pose"], b["af"], b["blink"], b["talk"]): b["rows"] for b in d["base"]}
fx = {(f["pose"], f["phase"]): f["rows"] for f in d["fx"]}

frames = []
for ph in range(8):
    im = Image.new("P", (W, H), 0)
    im.putpalette(palette)
    px = im.load()
    for rows in (base[(pid, ph & 1, 0, 0)], fx[(pid, ph)]):
        for y, r in enumerate(rows):
            for x, c in enumerate(r):
                if c in idx and y < H and x < W:
                    px[x, y] = idx[c]
    frames.append(im.resize((W * S, H * S), Image.NEAREST))
frames[0].save(OUT, save_all=True, append_images=frames[1:], duration=400, loop=0,
               transparency=0, disposal=2, optimize=False)
print("OK:", OUT)
