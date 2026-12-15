#!/usr/bin/env python3
"""Genera los datos de Analogizer Jr. (la mascota) para el Toolbox.

    python3 tools/gen_jr.py          (no necesita Node ni Pillow)

Entrada:  tools/jr/jr_frames.json  (salida de tools/jr/export_frames.js, que a su
          vez sale del motor de la guia web: tools/jr/jr.js)
Salidas (src/fpga/core/cfgtool/data/ y src/fpga/core/cfgtool/jr_pkg.sv):

    jr_tiles.hex   baldosas 8x8 a 4 bpp del cuerpo (8 palabras de 32 bits por baldosa;
                   el pixel x de la fila va en los bits [4x+3:4x]; 0 = transparente)
    jr_map.hex     mapas de 5x5 baldosas (ventana de 40x40), 32 entradas por mapa
    jr_ptr.hex     {pose, brazo, parpadeo, boca} -> mapa
    jrfx_*.hex     lo mismo para los efectos (chispas, "?", corazones...), que van
                   encima del cuerpo y cambian con una fase de 0 a 7
    jr_pkg.sv      paleta, poses y tipo de movimiento de cada una

Cada fotograma es una ventana de 5x5 baldosas; las baldosas repetidas se guardan una
sola vez.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "src" / "fpga" / "core" / "cfgtool" / "data"
PKG = ROOT / "src" / "fpga" / "core" / "cfgtool" / "jr_pkg.sv"
SRC = ROOT / "tools" / "jr" / "jr_frames.json"

MOTIONS = ["bob", "breathe", "sway", "hop", "shake", "droop"]   # ver jr_anim.sv
WIN = 40                                                      # ventana: 5 x 5 baldosas
TPW = 5


def load():
    return json.loads(SRC.read_text())


def tiles_of(rows, w):
    """25 baldosas (tuplas de 8 cadenas) de un fotograma, por filas."""
    rows = list(rows) + ["." * w] * (WIN - len(rows))
    rows = [r.ljust(WIN, ".") for r in rows]
    out = []
    for ty in range(TPW):
        for tx in range(TPW):
            out.append(tuple(rows[ty * 8 + y][tx * 8:tx * 8 + 8] for y in range(8)))
    return out


class Bank:
    """Baldosas y mapas sin repetir."""

    def __init__(self):
        self.tiles = [tuple("." * 8 for _ in range(8))]   # la 0 es transparente
        self.tidx = {self.tiles[0]: 0}
        self.maps = []
        self.midx = {}

    def tile(self, t):
        if t not in self.tidx:
            self.tidx[t] = len(self.tiles)
            self.tiles.append(t)
        return self.tidx[t]

    def map(self, tiles):
        m = tuple(self.tile(t) for t in tiles)
        if m not in self.midx:
            self.midx[m] = len(self.maps)
            self.maps.append(m)
        return self.midx[m]


def main():
    d = load()
    w, h = d["w"], d["h"]
    letters = list(d["pal"].keys())
    assert len(letters) == 15, letters
    nib = {".": 0}
    nib.update({c: i + 1 for i, c in enumerate(letters)})

    poses = d["poses"]
    npose = len(poses)
    assert npose <= 32

    base, fx = Bank(), Bank()
    # el mapa 0 de los efectos es el vacio
    fx.map([fx.tiles[0]] * 25)

    base_frames = {(b["pose"], b["af"], b["blink"], b["talk"]): b["rows"] for b in d["base"]}
    fx_frames = {(f["pose"], f["phase"]): f["rows"] for f in d["fx"]}

    ptr = [0] * 512
    for p in poses:
        pid = p["id"]
        for af in (0, 1):
            for bl in (0, 1):
                for tk in range(4):
                    a = af if af < p["armFrames"] else 0
                    b = bl if p["canBlink"] else 0
                    t = tk % p["talkFrames"]
                    rows = base_frames[(pid, a, b, t)]
                    ptr[pid << 4 | af << 3 | bl << 2 | tk] = base.map(tiles_of(rows, w))
    # claves sin pose: la primera
    for k in range(npose << 4, 512):
        ptr[k] = ptr[k & 15]
    fptr = [0] * 256
    for p in poses:
        if p["hasFx"]:
            for ph in range(8):
                fptr[p["id"] << 3 | ph] = fx.map(tiles_of(fx_frames[(p["id"], ph)], w))

    assert len(base.tiles) <= 256 and len(base.maps) <= 128, (len(base.tiles), len(base.maps))
    assert len(fx.tiles) <= 256 and len(fx.maps) <= 32, (len(fx.tiles), len(fx.maps))

    def tile_words(bank):
        out = []
        for t in bank.tiles:
            for row in t:
                v = 0
                for x, c in enumerate(row):
                    v |= nib[c] << (4 * x)
                out.append(f"{v:08X}")
        return out

    def map_words(bank, nmaps):
        out = []
        for k in range(nmaps):
            m = bank.maps[k] if k < len(bank.maps) else (0,) * 25
            out += [f"{v:02X}" for v in m] + ["00"] * 7
        return out

    def write(name, lines, depth):
        lines = list(lines) + ["0" * len(lines[0])] * (depth - len(lines))
        (DATA / name).write_text("\n".join(lines) + "\n", newline="\n")

    write("jr_tiles.hex", tile_words(base), 256 * 8)
    write("jr_map.hex", map_words(base, 128), 128 * 32)
    write("jr_ptr.hex", [f"{v:02X}" for v in ptr], 512)
    write("jrfx_tiles.hex", tile_words(fx), 256 * 8)
    write("jrfx_map.hex", map_words(fx, 32), 32 * 32)
    write("jrfx_ptr.hex", [f"{v:02X}" for v in fptr], 256)

    # ---- comprobacion: lo guardado reproduce cada fotograma de la web
    def render(bank, mapidx, w_=w):
        grid = [["."] * WIN for _ in range(WIN)]
        m = bank.maps[mapidx]
        for pos, tid in enumerate(m):
            ty, tx = divmod(pos, TPW)
            for y in range(8):
                for x in range(8):
                    grid[ty * 8 + y][tx * 8 + x] = bank.tiles[tid][y][x]
        return ["".join(r) for r in grid[:h]]

    for key, rows in base_frames.items():
        assert render(base, ptr[key[0] << 4 | key[1] << 3 | key[2] << 2 | key[3]]) == \
            [r.ljust(WIN, ".") for r in rows], key
    for key, rows in fx_frames.items():
        assert render(fx, fptr[key[0] << 3 | key[1]]) == [r.ljust(WIN, ".") for r in rows], key

    # ---- jr_pkg.sv
    pal = d["pal"]
    L = ["// Generado por tools/gen_jr.py: NO editar a mano.",
         "// Paleta y poses de Analogizer Jr. (ver jr_anim.sv, jr_layer.sv).",
         "`timescale 1ns/1ps",
         "package jr_pkg;"]
    for p in poses:
        L.append(f"    localparam [4:0] JR_{p['name'].upper()} = 5'd{p['id']};")
    L.append(f"    localparam int JR_BASE_TILES = {len(base.tiles)}, JR_BASE_MAPS = {len(base.maps)};")
    L.append(f"    localparam int JR_FX_TILES = {len(fx.tiles)}, JR_FX_MAPS = {len(fx.maps)};")
    for n, m in enumerate(MOTIONS):
        L.append(f"    localparam [2:0] MO_{m.upper()} = 3'd{n};")
    L.append("    // {parpadea, movimiento[2:0]} de cada pose")
    L.append("    function automatic [3:0] pose_info(input [4:0] pose);")
    L.append("        case (pose)")
    for p in poses:
        mo = MOTIONS.index(p["motion"])
        L.append(f"            5'd{p['id']}: pose_info = {{1'b{int(p['canBlink'])}, 3'd{mo}}};")
    L.append("            default: pose_info = 4'd0;")
    L.append("        endcase")
    L.append("    endfunction")
    L.append("    // color 4 bpp -> RGB888 (0 = transparente, no se usa)")
    L.append("    function automatic [23:0] jr_rgb(input [3:0] n);")
    L.append("        case (n)")
    for i, c in enumerate(letters):
        L.append(f"            4'd{i + 1}: jr_rgb = 24'h{pal[c][1:].upper()};")
    L.append("            default: jr_rgb = 24'h000000;")
    L.append("        endcase")
    L.append("    endfunction")
    L.append("endpackage")
    PKG.write_text("\n".join(L) + "\n", newline="\n")

    print(f"{npose} poses | cuerpo: {len(base.tiles)} baldosas, {len(base.maps)} mapas | "
          f"efectos: {len(fx.tiles)} baldosas, {len(fx.maps)} mapas")


if __name__ == "__main__":
    main()
