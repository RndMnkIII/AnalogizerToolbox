#!/usr/bin/env python3
"""firmware/glyphs.h: codigos de la fuente de Toolbox (gen_ui.py) para el programa en C."""
from pathlib import Path

import gen_ui as g

g.build_charset()
out = ["// Generado por tools/gen_glyphs.py: no editar", "#pragma once"]
out += [f"#define G_{k:<10} 0x{v[0]:02X}   // {len(v)} celda(s)" for k, v in g.NAMES.items()]
out += [f"#define P_{k:<10} {n}" for k, n in g.P.items()]
p = Path(__file__).resolve().parent.parent / "firmware" / "glyphs.h"
p.write_text("\n".join(out) + "\n", newline="\n")
