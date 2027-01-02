#!/usr/bin/env python3
"""Ejemplos de analogizer.bin que toda herramienta y todo core deben dar por iguales.

    python3 tools/gen_vectors.py     -> docs/analogizer-bin-vectors.json

Cada linea lleva los campos, los 4 bytes del archivo y lo que debe salir ("out") en un core
que admita las tres opciones de imagen. El formato esta en docs/analogizer-bin.es.md.
"""
import json
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "docs" / "analogizer-bin-vectors.json"


def word(snac=0, assign=0, video=0, blank=0, osd=0, region=0, lines=0, turn=0, rate=0, enable=1):
    if not enable:
        return 0
    return (snac | enable << 5 | (assign if snac else 0) << 6 | video << 10 | blank << 14 | osd << 15
            | region << 16 | lines << 20 | turn << 22 | rate << 24)


def out(video=0, lines=0, turn=0, rate=0, **_):
    """Lo que vale de verdad: (lineas, giro, frecuencia, kHz)."""
    lines = lines if video <= 2 else 0
    turn = turn if lines else 0
    std = rate == 2 or (rate == 0 and (video == 2 or lines > 0))
    return {"lines": lines, "turn": turn, "rate": "standard" if std else "original",
            "khz": 31 if video >= 5 or lines == 2 else 15}


def main():
    cases = [dict(enable=0)]
    for video in range(10):
        for lines in range(3):
            for rate in range(3):
                cases.append(dict(video=video, lines=lines, rate=rate))
    cases += [dict(video=2, lines=n, turn=t, rate=r) for n in range(3) for t in (1, 2) for r in range(3)]
    cases += [dict(snac=0x15, assign=5, video=2, lines=2, turn=2, rate=0, blank=1, osd=1, region=5),
              dict(snac=0x13, assign=2, video=0, lines=1, turn=1, rate=1, region=4),
              dict(snac=0x03, assign=3, video=4, rate=2, region=3)]
    rows = []
    for c in cases:
        w = word(**c)
        full = {k: c.get(k, d) for k, d in (("enable", 1), ("snac", 0), ("assign", 0), ("video", 0), ("blank", 0),
                                            ("osd", 0), ("region", 0), ("lines", 0), ("turn", 0), ("rate", 0))}
        row = {"bytes": " ".join(f"{b:02X}" for b in w.to_bytes(4, "little")), **full}
        row["out"] = out(**c) if full["enable"] else None
        rows.append("    " + json.dumps(row))
    OUT.write_text('{\n  "format": 2,\n  "vectors": [\n' + ",\n".join(rows) + "\n  ]\n}\n", newline="\n")
    print(f"{OUT.name}: {len(rows)} ejemplos")


if __name__ == "__main__":
    main()
