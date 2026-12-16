#!/usr/bin/env python3
"""Genera los datos de Analogizer Jr. (la mascota) para el Toolbox.

    python3 tools/gen_jr.py          (no necesita Node ni Pillow)

Entrada:  tools/jr/jr_frames.json  (salida de tools/jr/export_frames.js, que a su
          vez sale del motor de la guia web: tools/jr/jr.js)
Salidas (src/fpga/core/cfgtool/data/ y src/fpga/core/cfgtool/jr_pkg.sv):

    jr_tiles.hex   baldosas 8x8 a 4 bpp del cuerpo (8 palabras de 32 bits por baldosa;
                   el pixel x de la fila va en los bits [4x+3:4x]; 0 = transparente)
    jr_map.hex     mapas de 5x6 baldosas (ventana de 40x48), 32 entradas por mapa
    jr_ptr.hex     {look, pose, brazo, parpadeo, boca} -> mapa
    jrfx_*.hex     lo mismo para los efectos (chispas, "?", corazones...), que van
                   encima del cuerpo y cambian con una fase de 0 a 7
    jr_pkg.sv      paleta, poses y tipo de movimiento de cada una

Cada fotograma es una ventana de 5x6 baldosas; las baldosas repetidas se guardan una
sola vez.

Hay dos "looks" (bit 'xmas'): el normal y el navideno (gorro de Papa Noel, cejas y barba
blancas, del 1 de diciembre al 6 de enero). Cada uno tiene su banco de baldosas y mapas:
el normal va en la primera mitad de cada fichero y el navideno en la segunda. La ventana
tiene 8 filas de pixeles por encima del cuerpo para el gorro; en el look normal estan
vacias.

Paleta: 15 colores + transparente (4 bpp, llena). El look navideno necesita un rojo
oscuro mas, asi que usa el hueco del cian ('c', que solo tiene la barra de la tele de la
pose "Pantalla") y esa barra se dibuja en azul cielo ('s'); ver jr_rgb_x.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "src" / "fpga" / "core" / "cfgtool" / "data"
PKG = ROOT / "src" / "fpga" / "core" / "cfgtool" / "jr_pkg.sv"
SRC = ROOT / "tools" / "jr" / "jr_frames.json"

MOTIONS = ["bob", "breathe", "sway", "hop", "shake", "droop"]   # ver jr_anim.sv
WIN_W = 40                                                    # ventana: 5 x 6 baldosas
WIN_H = 48
TPW = 5
TPH = 6
UP = 8                                                        # filas de la ventana por encima del cuerpo (el gorro)


def load():
    return json.loads(SRC.read_text())


def window(rows, w, top):
    """Ventana de 40x48 de un fotograma: 'top' filas vacias arriba (el cuerpo empieza
    en la fila UP, y los fotogramas navidenos traen XTOP filas del gorro por encima)."""
    rows = ["." * WIN_W] * top + [r.ljust(WIN_W, ".") for r in rows]
    return rows + ["." * WIN_W] * (WIN_H - len(rows))


def tiles_of(rows, w, top):
    """30 baldosas (tuplas de 8 cadenas) de un fotograma, por filas."""
    g = window(rows, w, top)
    out = []
    for ty in range(TPH):
        for tx in range(TPW):
            out.append(tuple(g[ty * 8 + y][tx * 8:tx * 8 + 8] for y in range(8)))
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
    xtop = d["xtop"]
    letters = [c for c in d["pal"] if c != "H"]            # los 15 colores del look normal
    assert len(letters) == 15, letters
    nib = {".": 0}
    nib.update({c: i + 1 for i, c in enumerate(letters)})
    # look navideno: el hueco del cian ('c') pasa a ser el rojo oscuro del gorro ('H'),
    # y lo unico cian (la barra de la tele de la pose "Pantalla") se dibuja en azul cielo
    nibx = dict(nib)
    nibx["H"] = nib["c"]
    nibx["c"] = nib["s"]

    poses = d["poses"]
    npose = len(poses)
    assert npose <= 32

    banks = {}                                            # look (0 normal, 1 navideno) -> (base, fx)
    frames = {}
    for look, kb, kf, top in ((0, "base", "fx", UP), (1, "xbase", "xfx", UP - xtop)):
        base, fx = Bank(), Bank()
        fx.map([fx.tiles[0]] * (TPW * TPH))              # el mapa 0 de los efectos es el vacio
        banks[look] = (base, fx, top)
        frames[look] = (
            {(b["pose"], b["af"], b["blink"], b["talk"]): b["rows"] for b in d[kb]},
            {(f["pose"], f["phase"]): f["rows"] for f in d[kf]})

    ptr = [0] * 1024
    fptr = [0] * 512
    for look in (0, 1):
        base, fx, top = banks[look]
        base_frames, fx_frames = frames[look]
        for p in poses:
            pid = p["id"]
            for af in (0, 1):
                for bl in (0, 1):
                    for tk in range(4):
                        a = af if af < p["armFrames"] else 0
                        b = bl if p["canBlink"] else 0
                        t = tk % p["talkFrames"]
                        rows = base_frames[(pid, a, b, t)]
                        ptr[look << 9 | pid << 4 | af << 3 | bl << 2 | tk] = base.map(tiles_of(rows, w, top))
        # claves sin pose: la primera
        for k in range(npose << 4, 512):
            ptr[look << 9 | k] = ptr[look << 9 | (k & 15)]
        for p in poses:
            if p["hasFx"]:
                for ph in range(8):
                    fptr[look << 8 | p["id"] << 3 | ph] = fx.map(tiles_of(fx_frames[(p["id"], ph)], w, top))
        assert len(base.tiles) <= 256 and len(base.maps) <= 128, (look, len(base.tiles), len(base.maps))
        assert len(fx.tiles) <= 64 and len(fx.maps) <= 32, (look, len(fx.tiles), len(fx.maps))

    def tile_words(bank, n, nb):
        out = []
        for k in range(n):
            t = bank.tiles[k] if k < len(bank.tiles) else tuple("." * 8 for _ in range(8))
            for row in t:
                v = 0
                for x, c in enumerate(row):
                    v |= nb[c] << (4 * x)
                out.append(f"{v:08X}")
        return out

    def map_words(bank, nmaps):
        out = []
        for k in range(nmaps):
            m = bank.maps[k] if k < len(bank.maps) else (0,) * (TPW * TPH)
            out += [f"{v:02X}" for v in m] + ["00"] * (32 - TPW * TPH)
        return out

    def write(name, lines, depth):
        lines = list(lines) + ["0" * len(lines[0])] * (depth - len(lines))
        (DATA / name).write_text("\n".join(lines) + "\n", newline="\n")

    (b0, f0, _), (b1, f1, _) = banks[0], banks[1]
    # primera mitad: look normal; segunda: look navideno
    write("jr_tiles.hex", tile_words(b0, 256, nib) + tile_words(b1, 256, nibx), 2 * 256 * 8)
    write("jr_map.hex", map_words(b0, 128) + map_words(b1, 128), 2 * 128 * 32)
    ptr_words = [f"{v:02X}" for v in ptr]
    fptr_words = [f"{v:02X}" for v in fptr]
    write("jr_ptr.hex", ptr_words, 1024)
    write("jrfx_tiles.hex", tile_words(f0, 64, nib) + tile_words(f1, 64, nibx), 2 * 64 * 8)
    write("jrfx_map.hex", map_words(f0, 32) + map_words(f1, 32), 2 * 32 * 32)
    write("jrfx_ptr.hex", fptr_words, 512)

    # ---- comprobacion: lo que queda en los ficheros reproduce cada fotograma de la web,
    # en los dos looks (se decodifican las palabras hex que se acaban de escribir)
    inv = {0: {v: k for k, v in nib.items()},
           1: {v: k for k, v in nib.items() if k != "c"}}
    inv[1][nib["c"]] = "H"                            # en el look navideno ese hueco es el rojo oscuro
    tw = [tile_words(b0, 256, nib), tile_words(b1, 256, nibx)]
    mw = [map_words(b0, 128), map_words(b1, 128)]
    ftw = [tile_words(f0, 64, nib), tile_words(f1, 64, nibx)]
    fmw = [map_words(f0, 32), map_words(f1, 32)]

    def render(look, fxbank, mapidx):
        tws, mws = (ftw, fmw) if fxbank else (tw, mw)
        grid = [["."] * WIN_W for _ in range(WIN_H)]
        for pos in range(TPW * TPH):
            ty, tx = divmod(pos, TPW)
            tid = int(mws[look][mapidx * 32 + pos], 16)
            for y in range(8):
                word = int(tws[look][tid * 8 + y], 16)
                for x in range(8):
                    grid[ty * 8 + y][tx * 8 + x] = inv[look][word >> (4 * x) & 15]
        return ["".join(r) for r in grid]

    for look in (0, 1):
        base, fx, top = banks[look]
        base_frames, fx_frames = frames[look]
        def want(rows):                               # la barra cian de la tele se guarda como azul cielo
            return [r.replace("c", "s") if look else r for r in window(rows, w, top)]
        for key, rows in base_frames.items():
            got = render(look, False, int(ptr_words[look << 9 | key[0] << 4 | key[1] << 3 | key[2] << 2 | key[3]], 16))
            assert got == want(rows), (look, key)
        for key, rows in fx_frames.items():
            assert render(look, True, int(fptr_words[look << 8 | key[0] << 3 | key[1]], 16)) == want(rows), (look, "fx", key)

    # ---- jr_pkg.sv
    pal = d["pal"]
    L = ["// Generado por tools/gen_jr.py: NO editar a mano.",
         "// Paleta y poses de Analogizer Jr. (ver jr_anim.sv, jr_layer.sv).",
         "`timescale 1ns/1ps",
         "package jr_pkg;"]
    for p in poses:
        L.append(f"    localparam [4:0] JR_{p['name'].upper()} = 5'd{p['id']};")
    L.append(f"    localparam int JR_BASE_TILES = {len(b0.tiles)}, JR_BASE_MAPS = {len(b0.maps)};")
    L.append(f"    localparam int JR_FX_TILES = {len(f0.tiles)}, JR_FX_MAPS = {len(f0.maps)};")
    L.append(f"    localparam int JR_XMAS_TILES = {len(b1.tiles)}, JR_XMAS_MAPS = {len(b1.maps)};")
    L.append(f"    localparam int JR_XMAS_FX_TILES = {len(f1.tiles)}, JR_XMAS_FX_MAPS = {len(f1.maps)};")
    L.append(f"    localparam int JR_WIN_W = {WIN_W}, JR_WIN_H = {WIN_H}, JR_UP = {UP};   // ventana y filas por encima del cuerpo")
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
    L.append("    // lo mismo para el look navideno: el hueco del cian lleva el rojo oscuro del gorro")
    L.append("    function automatic [23:0] jr_rgb_x(input [3:0] n);")
    L.append("        case (n)")
    for i, c in enumerate(letters):
        col = pal["H"] if c == "c" else pal[c]
        L.append(f"            4'd{i + 1}: jr_rgb_x = 24'h{col[1:].upper()};")
    L.append("            default: jr_rgb_x = 24'h000000;")
    L.append("        endcase")
    L.append("    endfunction")
    L.append("endpackage")
    PKG.write_text("\n".join(L) + "\n", newline="\n")

    print(f"{npose} poses | normal: {len(b0.tiles)} baldosas, {len(b0.maps)} mapas, efectos {len(f0.tiles)}/{len(f0.maps)} | "
          f"navideno: {len(b1.tiles)} baldosas, {len(b1.maps)} mapas, efectos {len(f1.tiles)}/{len(f1.maps)}")


if __name__ == "__main__":
    main()
