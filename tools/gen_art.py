#!/usr/bin/env python3
"""Imagen de plataforma (521x165), icono de autor (36x36) y pantalla de
bienvenida (320x240, en color) del configurador.

Los dos formatos de la Pocket son de 16 bits en escala de grises, guardados
girados 90 grados (antihorario); el brillo va en el primer byte de cada punto
y la Pocket muestra 255 - byte.  Por eso lo que va a la SD no tiene color: los
tonos de la interfaz (ambar, cian...) se traducen a niveles de gris.  La misma
composicion se puede sacar en color (platform_color.png) para usarla fuera de
la Pocket.
Ejecutar:  python3 tools/gen_art.py      (Pillow, numpy y cairocffi)
"""
import math
import os
import sys

import cairocffi as cairo
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.path.join(ROOT, "tools", "fonts", "SpaceGrotesk-Bold.ttf")
W, H = 521, 165

# las dos paletas dan la misma composicion: grises (Pocket) y color (volante)
BARS = [235, 205, 172, 140, 108, 76, 46]
MONO = dict(BG=0, WHITE=238, AMBER=196, CYAN=150, GREY=115, DIM=70, PANEL=38,
            LINE=115, LOGO=238, LED=238, BARS=BARS,
            FOOT=[v * 0.55 for v in BARS[::-1]])
_W, _Y, _C, _G, _M, _R, _B, _K = ((192, 192, 192), (192, 192, 0), (0, 192, 192), (0, 192, 0),
                                  (192, 0, 192), (192, 0, 0), (0, 0, 192), (16, 19, 24))
COLOR = dict(BG=(16, 19, 24), WHITE=(232, 235, 240), AMBER=(255, 178, 36),
             CYAN=(92, 200, 218), GREY=(139, 147, 163), DIM=(68, 75, 89),
             PANEL=(30, 36, 46), LINE=(68, 75, 89), LOGO=(74, 155, 224),
             LED=(240, 82, 72), BARS=[_W, _Y, _C, _G, _M, _R, _B],
             FOOT=[_B, _K, _M, _K, _C, _K, _W])


def canvas(w, h):
    surf = cairo.ImageSurface(cairo.FORMAT_A8, w, h)
    return surf, cairo.Context(surf)


def to_array(surf):
    surf.flush()
    st = surf.get_stride()
    a = np.frombuffer(bytes(surf.get_data()), np.uint8).reshape(surf.get_height(), st)
    return a[:, : surf.get_width()].copy()


class Art:
    """Lienzo RGB: cada forma se rasteriza como mascara y se mezcla.  Un color
    puede ser un nivel de gris o una terna (r, g, b)."""

    def __init__(self, w, h, bg=0):
        self.w, self.h = w, h
        self.a = np.empty((h, w, 3), np.float32)
        self.a[:] = bg

    def paint(self, draw, value):
        surf, cr = canvas(self.w, self.h)
        draw(cr)
        self.blend(to_array(surf).astype(np.float32) / 255.0, value)

    def blend(self, m, value):
        m = m[..., None]
        self.a = self.a * (1 - m) + np.asarray(value, np.float32) * m

    def rrect(self, x, y, w, h, r, value, stroke=None):
        def d(cr):
            cr.new_sub_path()
            cr.arc(x + w - r, y + r, r, -math.pi / 2, 0)
            cr.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
            cr.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
            cr.arc(x + r, y + r, r, math.pi, 1.5 * math.pi)
            cr.close_path()
            if stroke:
                cr.set_line_width(stroke)
                cr.stroke()
            else:
                cr.fill()
        self.paint(d, value)

    def circle(self, x, y, r, value):
        def d(cr):
            cr.arc(x, y, r, 0, 2 * math.pi)
            cr.fill()
        self.paint(d, value)

    def poly(self, pts, value):
        def d(cr):
            cr.move_to(*pts[0])
            for p in pts[1:]:
                cr.line_to(*p)
            cr.close_path()
            cr.fill()
        self.paint(d, value)

    def text(self, x, y, s, size, value, track=0.0, width=None):
        """(x, y) = esquina superior izquierda de las mayusculas.
        Con 'width' se reparte el interletraje para ocupar ese ancho."""
        f = ImageFont.truetype(FONT, size)
        top = f.getbbox("H")[1]
        if width is not None and len(s) > 1:
            track = (width - sum(f.getlength(c) for c in s)) / (len(s) - 1)
        layer = Image.new("L", (self.w, self.h), 0)
        dr = ImageDraw.Draw(layer)
        cx = x
        for c in s:
            dr.text((cx, y - top), c, font=f, fill=255)
            cx += f.getlength(c) + track
        self.blend(np.asarray(layer, np.float32) / 255.0, value)
        return cx - track

    def image(self):
        return np.clip(self.a + 0.5, 0, 255).astype(np.uint8)


def logo(art, x, y, s, value, hole):
    """La 'A' triangular con su barra, en un cuadrado de lado s."""
    u = s / 16.0
    P = lambda *q: [(x + px * u, y + py * u) for px, py in q]
    art.poly(P((8, 0.6), (15.6, 12.4), (0.4, 12.4)), value)
    art.poly(P((8, 6.2), (11.2, 11.0), (4.8, 11.0)), hole)
    art.poly(P((0.4, 13.6), (15.6, 13.6), (15.6, 15.8), (0.4, 15.8)), value)


def crt(art, x, y, c):
    """Monitor de tubo con carta de barras y lineas de barrido."""
    art.rrect(x + 14, y + 122, 18, 8, 2, c["DIM"])             # patas
    art.rrect(x + 104, y + 122, 18, 8, 2, c["DIM"])
    art.rrect(x, y, 136, 124, 14, c["PANEL"])
    art.rrect(x + 1, y + 1, 134, 122, 13, c["AMBER"], stroke=2)
    sx, sy, sw, sh = x + 11, y + 10, 114, 88
    screen = Art(art.w, art.h)
    bw = sw / 7.0
    for i in range(7):
        screen.rrect(sx + i * bw, sy, bw + 0.6, 66, 0.01, c["BARS"][i])
        screen.rrect(sx + i * bw, sy + 66, bw + 0.6, 22, 0.01, c["FOOT"][i])
    for row in range(sy + 1, sy + sh, 3):                      # barrido
        screen.a[row] *= 0.55
    mask = Art(art.w, art.h)
    mask.rrect(sx, sy, sw, sh, 9, 255)
    m = mask.a / 255.0
    art.a = art.a * (1 - m) + screen.a * m
    art.rrect(sx - 1, sy - 1, sw + 2, sh + 2, 10, c["LINE"], stroke=1.5)
    art.circle(x + 22, y + 111, 5, c["GREY"])                  # mandos del frontal
    art.circle(x + 39, y + 111, 5, c["GREY"])
    art.circle(x + 58, y + 111, 2.2, c["LED"])
    for i in range(6):
        art.rrect(x + 78 + i * 8, y + 105, 3, 12, 1.5, c["DIM"])


def gamepad(art, x, y, c):
    """Mando generico (84x46)."""
    for gx in (x + 17, x + 67):
        art.circle(gx, y + 26, 17, c["BG"])                    # recorte sobre el fondo
    art.rrect(x + 14, y + 6, 56, 32, 10, c["BG"])
    for gx in (x + 17, x + 67):
        art.circle(gx, y + 26, 15, c["AMBER"])
    art.rrect(x + 16, y + 9, 52, 27, 8, c["AMBER"])
    art.rrect(x + 10, y + 21, 17, 6, 1.5, c["BG"])             # cruceta
    art.rrect(x + 15.5, y + 15.5, 6, 17, 1.5, c["BG"])
    for dx, dy in ((66, 17), (66, 31), (59, 24), (73, 24)):
        art.circle(x + dx, y + dy, 3.6, c["BG"])
    art.rrect(x + 33, y + 20, 8, 4, 2, c["BG"])
    art.rrect(x + 44, y + 20, 8, 4, 2, c["BG"])


def platform_art(c=MONO):
    art = Art(W, H, c["BG"])
    logo(art, 12, 36, 62, c["LOGO"], c["BG"])
    art.text(86, 16, "FOR ANALOGUE POCKET", 13, c["CYAN"], track=1.6)
    end = art.text(84, 38, "ANALOGIZER", 48, c["WHITE"])
    art.text(86, 82, "CONFIGURATOR", 23, c["AMBER"], width=end - 88)
    art.rrect(86, 108, 236, 2, 1, c["DIM"])
    chips(art, 14, 123, c, CHIPS)
    crt(art, 377, 16, c)

    def cable(cr):
        cr.set_line_width(2.4)
        cr.move_to(342, 119)
        cr.curve_to(342, 98, 362, 122, 379, 108)
        cr.stroke()

    art.paint(cable, c["GREY"])
    gamepad(art, 300, 114, c)
    img = art.image()
    return img if c is COLOR else img[..., 0]


def icon_art():
    # 36x36 en blanco y negro puros
    art = Art(36, 36)
    logo(art, 2, 2, 32, 255, 0)
    return np.where(art.image()[..., 0] >= 128, 255, 0).astype(np.uint8)


def chips(art, x, y, c, labels, column=False):
    f = ImageFont.truetype(FONT, 13)
    for label, hot in labels:
        w = int(f.getlength(label)) + 18
        h = 22 if column else 24
        if hot:
            art.rrect(x, y, w, h, 6, c["AMBER"])
            art.text(x + 9, y + h // 2 - 5, label, 13, c["BG"])
        else:
            art.rrect(x, y, w, h, 6, c["PANEL"])
            art.rrect(x + .5, y + .5, w - 1, h - 1, 6, c["LINE"], stroke=1)
            art.text(x + 9, y + h // 2 - 5, label, 13, c["WHITE"])
        if column:
            y += h + 5
        else:
            x += w + 7


CHIPS = (("RGBS", 1), ("YPbPr", 0), ("Y/C", 0), ("VGA", 0), ("SNAC", 1))


def splash_palette():
    """32 colores: los planos, sus mezclas con el fondo (suavizado) y las barras
    normales y oscurecidas por el barrido."""
    c = COLOR
    bg = np.array(c["BG"], float)
    pal = [c[k] for k in ("BG", "WHITE", "AMBER", "CYAN", "GREY", "LINE", "PANEL", "LOGO", "LED")]
    for k, steps in (("WHITE", 2), ("AMBER", 2), ("CYAN", 2), ("LOGO", 2), ("GREY", 1)):
        for i in range(1, steps + 1):
            pal.append(tuple(bg + (np.array(c[k]) - bg) * i / (steps + 1)))
    pal += c["BARS"]
    pal += [tuple(v * 0.55 for v in b) for b in c["BARS"]]
    assert len(pal) == 32
    return np.array(np.round(pal), np.int32)


def splash_art():
    """Indices de paleta (240 x 320) de la pantalla de bienvenida."""
    c, w, h = COLOR, 320, 240
    art = Art(w, h, c["BG"])
    font = lambda n: ImageFont.truetype(FONT, n)

    def centered(y, s, size, value, track=0.0):
        width = sum(font(size).getlength(ch) for ch in s) + track * (len(s) - 1)
        art.text(round((w - width) / 2), y, s, size, value, track=track)

    centered(12, "FOR ANALOGUE POCKET", 11, c["CYAN"], 2.0)
    tw = sum(font(38).getlength(ch) for ch in "ANALOGIZER")
    x = round((w - (46 + 10 + tw)) / 2)
    logo(art, x, 32, 46, c["LOGO"], c["BG"])
    art.text(x + 56, 33, "ANALOGIZER", 38, c["WHITE"])
    art.text(x + 57, 65, "CONFIGURATOR", 17, c["AMBER"], width=tw - 2)
    art.rrect(x + 57, 84, tw - 2, 2, 1, c["DIM"])
    crt(art, 96, 93, c)

    def cable(cr):
        cr.set_line_width(2.4)
        cr.move_to(68, 184)
        cr.curve_to(68, 163, 84, 188, 98, 172)
        cr.stroke()

    art.paint(cable, c["GREY"])
    gamepad(art, 26, 179, c)
    chips(art, 248, 93, c, CHIPS, column=True)
    centered(228, "PRESS ANY BUTTON", 10, c["GREY"], 1.5)

    pal = splash_palette()
    img = art.image().astype(np.int32)
    return np.argmin(((img[:, :, None, :] - pal[None, None]) ** 2).sum(axis=3), axis=2)


def save_splash(folder):
    idx, pal = splash_art(), splash_palette()
    with open(os.path.join(folder, "splash.hex"), "w", newline="\n") as f:
        f.write("".join(f"{v:02x}\n" for v in idx.ravel()))
    with open(os.path.join(folder, "splash_pal.hex"), "w", newline="\n") as f:
        f.write("".join(f"{r:02x}{g:02x}{b:02x}\n" for r, g, b in pal))
    return pal[idx].astype(np.uint8)


def save_bin(path, shown):
    """'shown' es la imagen tal como la pinta la Pocket (filas x columnas)."""
    rot = np.rot90(255 - shown, 1)                 # 90 grados antihorario
    out = np.zeros(rot.shape + (2,), np.uint8)
    out[..., 0] = rot
    out.tofile(path)


def load_bin(path, w, h):
    a = np.fromfile(path, np.uint8).reshape(w, h, 2)
    return np.rot90(255 - a[..., 0], -1)


if __name__ == "__main__":
    plat = os.path.join(ROOT, "dist", "Platforms", "_images", "analogizercfg.bin")
    icon = os.path.join(ROOT, "dist", "Cores", "RndMnkIII.AnalogizerCfg", "icon.bin")
    p, i = platform_art(), icon_art()
    save_bin(plat, p)
    save_bin(icon, i)
    assert np.array_equal(load_bin(plat, W, H), p) and np.array_equal(load_bin(icon, 36, 36), i)
    splash = save_splash(os.path.join(ROOT, "src", "fpga", "core", "cfgtool", "data"))
    if len(sys.argv) > 1:                          # vistas previas en PNG
        Image.fromarray(load_bin(plat, W, H)).save(os.path.join(sys.argv[1], "platform.png"))
        Image.fromarray(platform_art(COLOR)).save(os.path.join(sys.argv[1], "platform_color.png"))
        Image.fromarray(splash).save(os.path.join(sys.argv[1], "splash.png"))
        Image.fromarray(load_bin(icon, 36, 36)).resize((144, 144), Image.NEAREST).save(
            os.path.join(sys.argv[1], "icon.png"))
    print(f"{plat}: {os.path.getsize(plat)} bytes\n{icon}: {os.path.getsize(icon)} bytes")
