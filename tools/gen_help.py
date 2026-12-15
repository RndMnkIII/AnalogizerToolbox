#!/usr/bin/env python3
"""Genera la ROM de ayuda de Analogizer Jr. a partir de tools/help_texts.py.

    python3 tools/gen_help.py

Salidas (src/fpga/core/cfgtool/):
    data/help_text.hex   caracteres de todos los globos (8 bits; el codigo de la fuente)
    data/help_rec.hex    una palabra por pagina:
                         [15:0] direccion del texto  [18:16] filas  [23:19] pose
                         [24] ultima pagina de ese mensaje
    data/help_idx.hex    {idioma, pestana, opcion} -> primera pagina de su mensaje
                         (en la pestana 0, la opcion 31 es el mensaje de bienvenida, la 30 la ayuda
                         de la prueba de la GunCon y la 29 el susto al darle con la pistola)
    help_pkg.sv          tamanos de las memorias

Cada pagina son 'filas' lineas de 30 caracteres seguidas (sin separadores).  Las
paginas con el mismo texto se guardan una sola vez.
"""
import json
import textwrap
from pathlib import Path

import gen_ui
import help_texts
from gen_ui import ACCENT_CODES, ITEM_ROWS, JT_SNAC, JT_VIDEO

ROOT = Path(__file__).resolve().parent.parent
CORE = ROOT / "src" / "fpga" / "core" / "cfgtool"
DATA = CORE / "data"
COLS, MAXROWS = 30, 5
TABS = {"VIDEO": 0, "SNAC": 1, "MAP": 2, "REG": 3, "SETUP": 4, "PADS": 5, "CRT": 6, "JT": 7}
WELCOME_CUR = 31
GUN_CUR, HIT_CUR = 30, 29                   # mensajes de la prueba de la GunCon (pestana 0)
SPECIAL = ("WELCOME", "GUN", "HIT")


def items_of(page):
    n = len(JT_VIDEO) + len(JT_SNAC) if page == 7 else len(ITEM_ROWS[page])
    return max(n, 1)


def encode(line):
    out = []
    for ch in line:
        if ch in ACCENT_CODES:
            out.append(ACCENT_CODES[ch])
        elif 0x20 <= ord(ch) <= 0x7E:
            out.append(ord(ch))
        else:
            raise SystemExit(f"caracter que la fuente no tiene: {ch!r} en {line!r}")
    return out


def main():
    gen_ui.build_charset()                      # por si ACCENT_CODES hiciera falta antes
    poses = {p["name"]: p["id"] for p in json.loads((ROOT / "tools/jr/jr_frames.json").read_text())["poses"]}
    texts = help_texts.build()
    for page, count in ((TABS[k], items_of(TABS[k])) for k in TABS):
        for n in range(count):
            key = next(k for k, v in TABS.items() if v == page)
            assert (key, n) in texts, f"falta el texto de {key} {n}"
    for key, n in texts:
        if key not in SPECIAL:
            assert n < items_of(TABS[key]), f"sobra {key} {n}"

    text = bytearray()
    block_at = {}
    recs = []                                   # (tbase, nr, pose, last)
    idx = [0] * 512
    stats = {"pages": 0, "longest": 0}

    def block(lines):
        nr = max(2, len(lines))
        data = bytes(c for ln in lines for c in encode(ln.ljust(COLS))) + bytes([0x20] * COLS * (nr - len(lines)))
        if data not in block_at:
            block_at[data] = len(text)
            text.extend(data)
        return block_at[data], nr

    def message(lang, key, page, cur):
        pages = texts[(key, cur)]
        first = len(recs)
        for i, p in enumerate(pages):
            pose, en, es = p
            s = en if lang == 0 else es
            lines = textwrap.wrap(s, COLS, break_long_words=False)
            assert len(lines) <= MAXROWS, f"{key} {cur} ({'en' if lang == 0 else 'es'}): {len(lines)} lineas: {s!r}"
            stats["longest"] = max(stats["longest"], len(lines))
            base, nr = block(lines)
            recs.append((base, nr, poses[pose], int(i == len(pages) - 1)))
            stats["pages"] += 1
        return first

    for lang in (0, 1):
        for key, page in TABS.items():
            for cur in range(items_of(page)):
                idx[lang << 8 | page << 5 | cur] = message(lang, key, page, cur)
            for cur in range(items_of(page), 31):          # opciones que no existen: la ultima
                idx[lang << 8 | page << 5 | cur] = idx[lang << 8 | page << 5 | items_of(page) - 1]
        assert items_of(0) < HIT_CUR                # las opciones reales no pisan los mensajes especiales
        idx[lang << 8 | HIT_CUR] = message(lang, "HIT", 0, 0)
        idx[lang << 8 | GUN_CUR] = message(lang, "GUN", 0, 0)
        idx[lang << 8 | WELCOME_CUR] = message(lang, "WELCOME", 0, 0)

    taw = max(8, (len(text) - 1).bit_length())
    raw = max(4, (len(recs) - 1).bit_length())
    assert len(text) <= 1 << 16 and len(recs) <= 1 << 10
    words = [f"{c:02X}" for c in text] + ["20"] * ((1 << taw) - len(text))
    (DATA / "help_text.hex").write_text("\n".join(words) + "\n", newline="\n")
    rec_words = [f"{(last << 24 | pose << 19 | nr << 16 | base):08X}" for base, nr, pose, last in recs]
    rec_words += ["00000000"] * ((1 << raw) - len(recs))
    (DATA / "help_rec.hex").write_text("\n".join(rec_words) + "\n", newline="\n")
    (DATA / "help_idx.hex").write_text("\n".join(f"{v:04X}" for v in idx) + "\n", newline="\n")
    (CORE / "help_pkg.sv").write_text("\n".join([
        "// Generado por tools/gen_help.py: NO editar a mano.",
        "`timescale 1ns/1ps",
        "package help_pkg;",
        f"    localparam int HELP_TEXT_AW = {taw};   // {len(text)} caracteres",
        f"    localparam int HELP_REC_AW  = {raw};    // {len(recs)} paginas",
        f"    localparam [4:0] HELP_WELCOME = 5'd{WELCOME_CUR};   // opcion de la pestana 0",
        f"    localparam [4:0] HELP_GUN     = 5'd{GUN_CUR};   // ayuda de la prueba de la GunCon",
        f"    localparam [4:0] HELP_HIT     = 5'd{HIT_CUR};   // \"no me dispares\"",
        "endpackage", ""]), newline="\n")
    print(f"{len(recs)} paginas, {len(text)} caracteres de texto ({len(block_at)} bloques), "
          f"maximo {stats['longest']} lineas")


if __name__ == "__main__":
    main()
