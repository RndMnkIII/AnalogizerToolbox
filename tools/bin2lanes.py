#!/usr/bin/env python3
"""Reparte un binario en cuatro .hex de 32768 bytes, uno por byte de la palabra (soc_ram.sv)."""
import sys
from pathlib import Path

d = Path(sys.argv[1]).read_bytes()
if len(d) > 131072:
    sys.exit(f"el programa ocupa {len(d)} bytes y hay 131072")
d = d.ljust(131072, b"\0")
for n in range(4):
    Path(f"{sys.argv[2]}{n}.hex").write_text("\n".join(f"{b:02X}" for b in d[n::4]) + "\n", newline="\n")
