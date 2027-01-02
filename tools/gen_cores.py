#!/usr/bin/env python3
"""firmware/cores.h a partir de docs/data/cores.json del repo Analogizer: lo que puede hacer cada core.

    python3 tools/gen_cores.py ../analogizer/docs/data/cores.json

Solo entran los cores con "caps". Toolbox no deja elegir nada que no este aqui. Los campos que este programa no
conoce se dejan pasar; un "caps_version" distinto, no.
"""
import json
import sys
from pathlib import Path

PADS = {"db15": 1, "nes": 2, "snes": 4, "pce": 8, "psx": 16, "n64": 32}
VIDEO = {"rgbs": 0x001, "rgsb": 0x002, "ypbpr": 0x004, "yc": 0x018, "sd": 0x1E0, "hq2x": 0x200}      # codigos 13:10
PICTURE = {"480i": 0x02, "480p": 0x04, "480i+rot": 0x18, "480p+rot": 0x60}      # indices de PICTURE[] en main.c; 0 = nativa
READS = {"none": 0, "settings": 1, "lines": 2, "profile": 3}


def mask(names, table):
    return sum({table[n] for n in names if n in table})


j = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
if j.get("caps_version") != 1:
    sys.exit("caps_version no es 1: hay que revisar este programa")
rows = []
for c in j["cores"]:
    k = c.get("caps")
    if not k:
        continue
    name = c["name"].split(" / ")[0].split(" (")[0].replace("XaindSleena", "Xain'd Sleena").replace("MiraxPocket", "Mirax")
    if len(name) > 24:
        sys.exit(f"nombre demasiado largo: {name}")
    some = k.get("some_games", [])
    pic = [mask(k.get("picture", {}).get(v, []), PICTURE) | 1 for v in ("rgbs", "rgsb", "ypbpr")]
    rows.append(f'    {{ "{name}", "{k["id"]}", {mask(c["snac"], PADS):#04x}, {READS.get(c["reads"], 0)}, {int(k.get("sticks", True))}, '
                f'{mask(k["video"], VIDEO):#05x}, {mask(some, VIDEO):#05x}, {{ {", ".join(f"{p:#04x}" for p in pic)} }}, {mask(some, PICTURE):#04x} }},')
rows.sort(key=str.lower)
out = ["// Generado por tools/gen_cores.py a partir de docs/data/cores.json (repo Analogizer): no editar", "#pragma once",
       "typedef struct {", "    const char *name, *file;", "    uint8_t  pads, reads, sticks;", "    uint16_t video, video_some;          // un bit por codigo de salida",
       "    uint8_t  picture[3], picture_some;   // un bit por opcion de PICTURE[], para RGBS, RGsB e YPbPr", "} Core;",
       "static const Core CORES[] = {", *rows, "};"]
(Path(__file__).resolve().parent.parent / "firmware" / "cores.h").write_text("\n".join(out) + "\n", newline="\n")
print(len(rows), "cores")
