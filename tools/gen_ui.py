#!/usr/bin/env python3
"""Genera TODA la interfaz grafica: juego de caracteres, paleta, pantallas y el
paquete SystemVerilog con los codigos y posiciones que usa la logica.

    python3 tools/gen_ui.py          (necesita Pillow)

Salidas (src/fpga/core/cfgtool/):
    data/charrom.hex       256 caracteres 8x8 a 4 bpp
    data/palette.hex       16 paletas x 16 colores RGB666
    data/pages.hex         16 pantallas de 2048 palabras {0000, pal[3:0], car[7:0]}
    data/textram_init.hex  pantalla en blanco
    ui_pkg.sv              constantes compartidas con el RTL
Los colores salen del cartel de Analogizer-FPGA (fondo casi negro, ambar y cian)
y los titulos usan su tipografia, Space Grotesk (tools/fonts, licencia OFL).
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

import logo_shape
from font8 import glyph as font_glyph

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "src" / "fpga" / "core" / "cfgtool"
TTF = ROOT / "tools" / "fonts" / "SpaceGrotesk-Bold.ttf"

COLS, ROWS, PAGE = 40, 30, 2048

# ------------------------------------------------------------------ colores
BG    = (0x10, 0x13, 0x18)
INK   = (0x10, 0x13, 0x18)
WHITE = (0xE8, 0xEB, 0xF0)
AMBER = (0xFF, 0xB2, 0x24)
CYAN  = (0x5C, 0xC8, 0xDA)
GREY  = (0x8B, 0x93, 0xA3)
LINE  = (0x44, 0x4B, 0x59)
CHIP  = (0x2C, 0x33, 0x40)
RED   = (0xF0, 0x52, 0x48)
BLUE  = (0x4A, 0x9B, 0xE0)
# pantalla de la GunCon: fondo claro (la pistola necesita luz; minimo 0x666666)
PAPER = (0xC8, 0xCC, 0xD4)
NAVY  = (0x0E, 0x34, 0x80)
BLOOD = (0x9C, 0x0C, 0x0C)

# nombre, fondo, tinta, acento
PALETTES = [
    ("TXT",   BG,    WHITE, AMBER),   # 0 texto
    ("AMB",   BG,    AMBER, WHITE),   # 1 ambar
    ("CYAN",  BG,    CYAN,  AMBER),   # 2 cian
    ("GREY",  BG,    GREY,  GREY),    # 3 secundario
    ("SEL",   AMBER, INK,   INK),     # 4 barra del cursor / relleno ambar
    ("LINE",  BG,    LINE,  GREY),    # 5 marcos y botones sin pulsar
    ("CHIP",  CHIP,  WHITE, AMBER),   # 6 texto sobre etiqueta gris
    ("CHIPC", BG,    CHIP,  CHIP),    # 7 remates de la etiqueta gris
    ("RED",   BG,    RED,   WHITE),   # 8
    ("CHIPD", CHIP,  GREY,  GREY),    # 9 etiqueta apagada
    ("CYANF", CYAN,  INK,   INK),     # 10 relleno cian
    ("LOGO",  BG,    BLUE,  WHITE),   # 11
    ("REDF",  RED,   WHITE, WHITE),   # 12 relleno rojo
    ("PAPER", PAPER, INK,   BLOOD),   # 13 texto de la pantalla de la GunCon
    ("PAPERB", PAPER, NAVY, BLOOD),   # 14
    ("PAPERR", PAPER, BLOOD, NAVY),   # 15
]
P = {name: n for n, (name, *_) in enumerate(PALETTES)}


def mix(a, b, t):
    return tuple(int(round(b[i] + (a[i] - b[i]) * t)) for i in range(3))


def palette_colors(bg, fg, acc):
    """0 fondo, 1..3 tinta al 100/66/33 %, 4..6 acento al 100/66/33 %."""
    c = [bg, fg, mix(fg, bg, 2 / 3), mix(fg, bg, 1 / 3),
         acc, mix(acc, bg, 2 / 3), mix(acc, bg, 1 / 3)]
    return c + [fg] * (16 - len(c))


# ------------------------------------------------------------------ dibujo
SS = 8  # sobremuestreo para el suavizado


class Canvas:
    """Lienzo de w x h caracteres con dos capas (tinta y acento) suavizadas."""

    def __init__(self, w=1, h=1):
        self.w, self.h = w, h
        size = (w * 8 * SS, h * 8 * SS)
        self.layers = [Image.new("L", size, 0), Image.new("L", size, 0)]
        self.d = [ImageDraw.Draw(i) for i in self.layers]

    @staticmethod
    def _s(*v):
        return [c * SS for c in v]

    def rrect(self, x0, y0, x1, y1, r, layer=0, fill=255):
        self.d[layer].rounded_rectangle(self._s(x0, y0, x1, y1), r * SS, fill=fill)

    def rect(self, x0, y0, x1, y1, layer=0, fill=255):
        x0, y0, x1, y1 = self._s(x0, y0, x1, y1)
        self.d[layer].rectangle([x0, y0, x1 - 1, y1 - 1], fill=fill)

    def disc(self, cx, cy, r, layer=0, fill=255):
        self.d[layer].ellipse(self._s(cx - r, cy - r, cx + r, cy + r), fill=fill)

    def poly(self, pts, layer=0, fill=255):
        self.d[layer].polygon([(x * SS, y * SS) for x, y in pts], fill=fill)

    def line(self, pts, width, layer=0, fill=255):
        self.d[layer].line([(x * SS, y * SS) for x, y in pts], fill=fill,
                           width=int(width * SS), joint="curve")

    def pixels(self, x, y, art, layer=0, fill=255):
        """Letras de pixel sin suavizar ('#'); fill=0 las recorta."""
        for j, row in enumerate(art.split()):
            for i, ch in enumerate(row):
                if ch == '#':
                    self.rect(x + i, y + j, x + i + 1, y + j + 1, layer, fill)

    def tiles(self):
        """Lista (por filas) de caracteres 8x8 con indices de color."""
        cov = [l.resize((self.w * 8, self.h * 8), Image.BOX).load() for l in self.layers]
        out = []
        for ty in range(self.h):
            for tx in range(self.w):
                g = [[0] * 8 for _ in range(8)]
                for y in range(8):
                    for x in range(8):
                        a = round(cov[0][tx * 8 + x, ty * 8 + y] * 3 / 255)
                        b = round(cov[1][tx * 8 + x, ty * 8 + y] * 3 / 255)
                        if b and b >= a:
                            g[y][x] = (0, 6, 5, 4)[b]
                        elif a:
                            g[y][x] = (0, 3, 2, 1)[a]
                out.append(g)
        return out


# letras de 3x5 para los botones
MINI = {
    'A': ".#. #.# ### #.# #.#", 'B': "##. #.# ##. #.# ##.",
    'X': "#.# #.# .#. #.# #.#", 'Y': "#.# #.# .#. .#. .#.",
    'L': "#.. #.. #.. #.. ###", 'R': "##. #.# ##. #.# #.#",
    '1': ".#. ##. .#. .#. ###", '2': "##. ..# .#. #.. ###",
    '3': "##. ..# .#. ..# ##.", '4': "#.# #.# ### ..# ..#",
}

# ------------------------------------------------------------- caracteres
CHARS = [None] * 256
NAMES = {}
# letras con acento y signos de apertura (solo las usa el globo de Jr.): codigos fijos
ACCENT_CODES = {"\u00e1": 0xF0, "\u00e9": 0xF1, "\u00ed": 0xF2, "\u00f3": 0xF3, "\u00fa": 0xF4,
                "\u00f1": 0xF5, "\u00fc": 0xF6, "\u00bf": 0xF7, "\u00a1": 0xF8}
_free = [c for c in list(range(0x01, 0x20)) + [0x7F] + list(range(0x80, 0x100))
         if c not in ACCENT_CODES.values()]


def add(name, tiles):
    codes = []
    for g in tiles:
        code = _free.pop(0)
        CHARS[code] = g
        codes.append(code)
    NAMES[name] = codes
    return codes


def build_charset():
    CHARS[0] = [[0] * 8 for _ in range(8)]
    for c in range(0x20, 0x7F):
        CHARS[c] = font_glyph(chr(c))
    for ch, code in ACCENT_CODES.items():
        CHARS[code] = font_glyph(ch)

    # marco fino de esquinas redondeadas (linea por el centro del caracter)
    def frame(name, seg):
        c = Canvas()
        seg(c)
        add(name, c.tiles())

    frame("FR_H", lambda c: c.rect(0, 3, 8, 4))
    frame("FR_V", lambda c: c.rect(3, 0, 4, 8))
    for name, cx, cy in (("FR_TL", 8, 8), ("FR_TR", -1, 8), ("FR_BL", 8, -1), ("FR_BR", -1, -1)):
        c = Canvas()
        ccx, ccy = (8.0 if cx == 8 else -1.0), (8.0 if cy == 8 else -1.0)
        c.disc(ccx, ccy, 5.0)
        c.disc(ccx, ccy, 4.0, fill=0)
        add(name, c.tiles())
    frame("DASH_H", lambda c: c.rect(1, 3, 6, 4))
    frame("DASH_V", lambda c: c.rect(3, 1, 4, 6))

    # remates de las etiquetas y de la barra del cursor
    c = Canvas(); c.rrect(1, 0, 13, 8, 3.5); add("CAP_L", c.tiles())
    c = Canvas(); c.rrect(-5, 0, 7, 8, 3.5); add("CAP_R", c.tiles())
    # esquinas de la pestana activa
    for name, box in (("CARD_TL", (0, 1, 16, 16)), ("CARD_TR", (-8, 1, 8, 16)),
                      ("CARD_BL", (0, -8, 16, 7)), ("CARD_BR", (-8, -8, 8, 7))):
        c = Canvas(); c.rrect(*box, 4); add(name, c.tiles())

    # botones de opcion y conmutadores
    c = Canvas(); c.disc(4, 4, 3.6); c.disc(4, 4, 2.4, fill=0); add("RADIO_OFF", c.tiles())
    c = Canvas(); c.disc(4, 4, 3.6); c.disc(4, 4, 2.4, fill=0); c.disc(4, 4, 1.6, layer=1); add("RADIO_ON", c.tiles())
    c = Canvas(2, 1); c.rrect(0.5, 0.5, 15.5, 7.5, 3.5); c.disc(11.8, 4, 2.6, fill=0); add("TOG_ON", c.tiles())
    c = Canvas(2, 1); c.rrect(0.5, 0.5, 15.5, 7.5, 3.5); c.disc(4.2, 4, 2.6, fill=0)
    add("TOG_OFF", c.tiles())

    # botones redondos con letra o numero
    for ch in "ABXY1234":
        c = Canvas(); c.disc(4, 4, 4.1); c.pixels(2.5 if False else 3, 2, MINI[ch].replace('#', '#'), fill=0)
        add("BTN_" + ch, c.tiles())
    # gatillos y sticks: 16x8
    for label in ("L1", "R1", "L2", "R2", "L3", "R3"):
        c = Canvas(2, 1)
        c.rrect(0.5, 0.5, 15.5, 7.5, 2.5)
        c.pixels(4, 1, MINI[label[0]], fill=0)
        c.pixels(9, 1, MINI[label[1]], fill=0)
        add("SH_" + label, c.tiles())
    for label in ("L", "R"):
        c = Canvas(); c.rrect(0, 0.5, 8, 7.5, 2); c.pixels(3, 1, MINI[label], fill=0); add("KEY_" + label, c.tiles())
    c = Canvas(); c.rrect(0, 1.5, 8, 6.5, 2.4); c.rect(2, 3.5, 6, 4.5, fill=0); add("KEY_SEL", c.tiles())
    c = Canvas(); c.disc(4, 4, 4.1); c.pixels(2, 2, ".##. #### #### .##.", fill=0); add("KEY_START", c.tiles())

    # cruceta
    c = Canvas(); c.rrect(1, 0.5, 7, 12, 2); c.poly([(4, 2), (6, 5), (2, 5)], fill=0); add("D_U", c.tiles())
    c = Canvas(); c.rrect(1, -4, 7, 7.5, 2); c.poly([(4, 6), (2, 3), (6, 3)], fill=0); add("D_D", c.tiles())
    c = Canvas(); c.rrect(0.5, 1, 12, 7, 2); c.poly([(2, 4), (5, 2), (5, 6)], fill=0); add("D_L", c.tiles())
    c = Canvas(); c.rrect(-4, 1, 7.5, 7, 2); c.poly([(6, 4), (3, 6), (3, 2)], fill=0); add("D_R", c.tiles())
    c = Canvas(); c.rect(0, 1, 8, 7); c.rect(1, 0, 7, 8); c.disc(4, 4, 1.5, fill=0); add("D_C", c.tiles())

    # iconos de la linea de estado
    c = Canvas(); c.rrect(0.5, 0.5, 7.5, 7.5, 1); c.rect(2, 0.5, 6, 3, fill=0); c.rect(4, 1, 5, 2.5); c.rect(2, 4.5, 6, 7.5, fill=0); add("I_SAVE", c.tiles())
    c = Canvas(); c.line([(1, 4.2), (3.2, 6.2), (7, 1.8)], 1.6); add("I_OK", c.tiles())
    c = Canvas(); c.poly([(4, 0.3), (8, 7.6), (0, 7.6)]); c.rect(3.5, 3, 4.5, 5.2, fill=0); c.rect(3.5, 6, 4.5, 7, fill=0); add("I_WARN", c.tiles())
    c = Canvas(); c.disc(4, 4, 4); c.line([(2.3, 2.3), (5.7, 5.7)], 1.2, fill=0); c.line([(5.7, 2.3), (2.3, 5.7)], 1.2, fill=0); add("I_ERR", c.tiles())
    c = Canvas(); c.disc(4, 4, 4); c.rect(3.5, 3.4, 4.5, 6.6, fill=0); c.rect(3.5, 1.4, 4.5, 2.6, fill=0); add("I_INFO", c.tiles())

    # barra de progreso, flechas y puntos de presencia
    c = Canvas(); c.rrect(0.5, 1, 7.5, 7, 1.5); add("BAR_ON", c.tiles())
    c = Canvas(); c.rrect(0.5, 1, 7.5, 7, 1.5); c.rrect(1.5, 2, 6.5, 6, 1, fill=0); add("BAR_OFF", c.tiles())
    c = Canvas(); c.poly([(1.5, 4), (6, 0.8), (6, 7.2)]); add("TRI_L", c.tiles())
    c = Canvas(); c.poly([(6.5, 4), (2, 0.8), (2, 7.2)]); add("TRI_R", c.tiles())
    c = Canvas(); c.rect(0, 3.5, 5, 4.5); c.poly([(8, 4), (4, 1), (4, 7)]); add("ARROW", c.tiles())
    c = Canvas(); c.disc(4, 4, 2.6); add("DOT", c.tiles())

    # aviso grande 16x16
    c = Canvas(2, 2); c.poly([(8, 0.5), (15.8, 14.8), (0.2, 14.8)]); c.rrect(7, 5, 9, 10.5, 1, fill=0); c.disc(8, 12.5, 1.2, fill=0)
    add("BIG_WARN", c.tiles())

    # interruptor de dos posiciones: ranura de 16 px con la palanca a un lado
    for name, x0, knob in (("SW_L0", 0, False), ("SW_L1", 0, True), ("SW_R0", -8, False), ("SW_R1", -8, True)):
        c = Canvas()
        c.rrect(x0 + 0.3, 1, x0 + 15.7, 7, 3)
        c.rrect(x0 + 1.3, 2, x0 + 14.7, 6, 2, fill=0)
        if knob:
            kx = 0.3 if x0 == 0 else 0.0
            c.rrect(kx, 0, kx + 7.7, 8, 2.5, layer=1)
        add(name, c.tiles())

    build_tab_icons()
    build_logo_title()


def build_tab_icons():
    # VIDEO: monitor CRT
    c = Canvas(2, 2); c.rrect(0.5, 2, 15.5, 13, 2.5); c.rrect(2, 3.5, 11.5, 11.5, 2, fill=0)
    c.disc(13.5, 5, 0.9, fill=0); c.disc(13.5, 8, 0.9, fill=0); c.rect(3, 13, 5, 15); c.rect(11, 13, 13, 15)
    add("T_VIDEO", c.tiles())
    # SNAC: mando
    c = Canvas(2, 2); c.rrect(0.5, 4, 15.5, 12, 4); c.disc(3.8, 10, 3.2); c.disc(12.2, 10, 3.2)
    c.rect(3, 7.5, 7, 8.7, fill=0); c.rect(4.4, 6.1, 5.6, 10.1, fill=0)
    c.disc(11, 6.8, 0.9, fill=0); c.disc(12.8, 8.6, 0.9, fill=0); c.line([(8, 4), (8, 1)], 1.2)
    add("T_SNAC", c.tiles())
    # MAP: dos puertos que se cruzan hacia dos jugadores
    c = Canvas(2, 2)
    c.line([(3, 3.5), (6, 3.5), (10, 12), (13, 12)], 1.6); c.line([(3, 12), (6, 12), (10, 3.5), (13, 3.5)], 1.6)
    for y in (3.5, 12):
        c.disc(2.6, y, 2.4); c.poly([(16, y), (11.6, y - 3), (11.6, y + 3)])
    add("T_MAP", c.tiles())
    # REGION: globo
    c = Canvas(2, 2); c.disc(8, 8, 7.4); c.disc(8, 8, 6.2, fill=0); c.rect(1, 7.4, 15, 8.6)
    c.d[0].ellipse(Canvas._s(4.6, 1, 11.4, 15), outline=255, width=int(1.2 * SS))
    add("T_REGION", c.tiles())
    # SETUP: engranaje
    c = Canvas(2, 2)
    for k in range(8):
        a = k * math.pi / 4
        c.line([(8, 8), (8 + 7.2 * math.cos(a), 8 + 7.2 * math.sin(a))], 3)
    c.disc(8, 8, 5.2); c.disc(8, 8, 2.3, fill=0)
    add("T_SETUP", c.tiles())
    # PADS: cruceta y botones
    c = Canvas(2, 2); c.rrect(0.5, 5.5, 8.5, 9.5, 0.8); c.rrect(2.5, 3.5, 6.5, 11.5, 0.8)
    for cx, cy in ((12.4, 3.6), (10.2, 7.5), (14.6, 7.5), (12.4, 11.4)):
        c.disc(cx, cy, 1.7)
    add("T_PADS", c.tiles())
    # CRT: pantalla con barras
    c = Canvas(2, 2); c.rrect(0.5, 1.5, 15.5, 14, 3); c.rrect(1.8, 2.8, 14.2, 12.7, 2, fill=0)
    for x in (3.5, 7, 10.5):
        c.rect(x, 4.5, x + 2, 11)
    add("T_CRT", c.tiles())
    # JT (jtcores): palanca de recreativa
    c = Canvas(2, 2); c.disc(8, 4, 3.6); c.rect(7, 6, 9, 12); c.rrect(1, 11, 15, 15.5, 2)
    c.disc(3.8, 13.2, 1.1, fill=0); add("T_JT", c.tiles())


def build_logo_title():
    # marca: el simbolo de Analogizer en 24x16, con el corte ensanchado
    c = Canvas(3, 2)
    c.poly(logo_shape.points(0, 0, 24, widen=0.03))
    add("LOGO", c.tiles())
    # rotulo ANALOGIZER a 16 px de alto con la tipografia del cartel
    text = "ANALOGIZER"
    size = 19
    font = ImageFont.truetype(str(TTF), size * SS)
    l, t, r, b = font.getbbox(text)
    wchars = math.ceil((r - l) / SS / 8)
    c = Canvas(wchars, 2)
    c.d[0].text((-l, (16 * SS - (b - t)) // 2 - t), text, font=font, fill=255)
    add("TITLE", c.tiles())


# --------------------------------------------------------------- pantallas
class Screen:
    def __init__(self):
        self.w = [0] * (COLS * ROWS)

    def set(self, row, col, code, pal="TXT"):
        self.w[row * COLS + col] = (P[pal] << 8) | code

    def text(self, row, col, s, pal="TXT"):
        assert 0 <= col and col + len(s) <= COLS, (row, col, s)
        for i, ch in enumerate(s):
            self.set(row, col + i, ord(ch), pal)

    def glyph(self, row, col, name, pal="TXT", n=None):
        codes = NAMES[name]
        for i, code in enumerate(codes if n is None else [codes[n]]):
            self.set(row, col + i, code, pal)

    def block(self, row, col, name, pal="TXT"):
        """Grafico de 2 filas: la primera mitad de los codigos arriba."""
        codes = NAMES[name]
        half = len(codes) // 2
        for j in range(2):
            for i in range(half):
                self.set(row + j, col + i, codes[j * half + i], pal)

    def frame(self, r0, c0, r1, c1, pal="LINE", dashed=False):
        h, v = ("DASH_H", "DASH_V") if dashed else ("FR_H", "FR_V")
        for c in range(c0 + 1, c1):
            self.glyph(r0, c, h, pal)
            self.glyph(r1, c, h, pal)
        for r in range(r0 + 1, r1):
            self.glyph(r, c0, v, pal)
            self.glyph(r, c1, v, pal)
        self.glyph(r0, c0, "FR_TL", pal)
        self.glyph(r0, c1, "FR_TR", pal)
        self.glyph(r1, c0, "FR_BL", pal)
        self.glyph(r1, c1, "FR_BR", pal)

    def chip(self, row, col, text, kind="grey"):
        """Etiqueta redondeada; ocupa len(text)+2 columnas."""
        cap, body = {"grey": ("CHIPC", "CHIP"), "dim": ("CHIPC", "CHIPD"),
                     "amber": ("AMB", "SEL"), "cyan": ("CYAN", "CYANF"),
                     "red": ("RED", "REDF")}[kind]
        self.glyph(row, col, "CAP_L", cap)
        self.text(row, col + 1, text, body)
        self.glyph(row, col + 1 + len(text), "CAP_R", cap)


# pestana: etiqueta, columna de la etiqueta, icono, columna del icono
TABS = [("VIDEO", 2, "T_VIDEO", 3), ("SNAC", 8, "T_SNAC", 9), ("MAP", 13, "T_MAP", 13),
        ("REG", 17, "T_REGION", 17), ("SETUP", 21, "T_SETUP", 22),
        ("PADS", 27, "T_PADS", 28), ("CRT", 32, "T_CRT", 32), ("JT", 36, "T_JT", 36)]

TITLES = ["VIDEO OUTPUT", "SNAC CONTROLLER", "SNAC TO POCKET PLAYERS", "REGION",
          "GENERAL SETTINGS", "PAD TEST", "CRT TEST", "JTCORES"]

VIDEO_MODES = [
    "RGBS", "RGsB  sync on green", "YPbPr component",
    "Y/C NTSC  S-Video", "Y/C PAL   S-Video",
    "Scandoubler 0%", "Scandoubler 25%", "Scandoubler 50%", "Scandoubler 75%", "Scandoubler HQ2x",
]
VIDEO_SOG = [False, True, True] + [False] * 7
SNAC_TYPES = [  # etiqueta, posicion del interruptor A/B
    ("None - Pocket/Dock pads", ""), ("DB15 Neo Geo / Arcade", "A"), ("NES", "A"), ("SNES", "A"),
    ("PC Engine 2 buttons", "A"), ("PC Engine 6 buttons", "A"), ("PC Engine Multitap", "A"),
    ("DB15 Fast", "A"), ("SNES swap A,B <> X,Y", "A"),
    ("PS/2 kbd+mouse, NES 1P", "A"), ("PS/2 kbd+mouse, SNES 1P", "A"),
    ("PS/2 kbd+mouse, DB15 2P", "A"), ("PS/2 kbd+mouse only", "A"),
    ("PlayStation digital", "B"), ("PlayStation analog", "B"),
    ("JVS RS485/RS232 board", "?"), ("Nintendo 64, up to 4", "A"),
]
ASSIGNS = [  # etiqueta, puerto SNAC que recibe cada jugador P1..P4
    ("Port 1 to P1", (1, 0, 0, 0)), ("Port 1 to P2", (0, 1, 0, 0)),
    ("Ports 1,2 to P1,P2", (1, 2, 0, 0)), ("Ports 1,2 swapped", (2, 1, 0, 0)),
    ("Ports 1,2 to P3,P4", (0, 0, 1, 2)), ("Ports 1-4 to P1-P4", (1, 2, 3, 4)),
]
REGIONS = ["Auto detect, else NTSC", "Auto detect, else PAL", "Auto detect, else other",
           "Force NTSC", "Force PAL", "Force other (per core)"]

# fila de cada opcion por pagina y columnas de la barra del cursor (remates)
ITEM_ROWS = [
    [9, 10, 11, 13, 14, 16, 17, 18, 19, 20],
    list(range(8, 25)),
    [11, 13, 15, 17, 19, 21],
    [9, 11, 13, 15, 17, 19],
    [8, 10, 12, 14, 16],
    [],
    list(range(8, 19)),     # 10 modos de video y la prueba de sprites
    [],                     # JT: dos columnas, las resuelve ui_view.sv
]
SPR_ITEM = 10                                 # opcion de CRT: prueba de sprites
BAR = [(2, 27), (2, 32), (2, 23), (2, 37), (2, 37), (2, 37), (2, 27), (2, 19)]
SOG_COL = 28                                  # etiqueta "SOG ON/OFF": 9 columnas
AB_COL = 34                                   # etiqueta A/B de la lista SNAC
SLOT_COLS = (25, 28, 31, 34)                  # casillas P1..P4 de la asignacion


def header(s, page):
    s.block(1, 1, "LOGO", "LOGO")
    s.block(1, 5, "TITLE", "TXT")
    s.text(1, 32, "TOOLBOX", "AMB")
    s.text(2, 24, "ANALOGUE POCKET", "GREY")
    for n, (label, col, icon, icol) in enumerate(TABS):
        active = n == page
        if active:
            c0, c1 = col - 1, col + len(label)
            for row in (3, 4, 5):
                for c in range(c0, c1 + 1):
                    s.text(row, c, " ", "SEL")
            for row, c, name in ((3, c0, "CARD_TL"), (3, c1, "CARD_TR"), (5, c0, "CARD_BL"), (5, c1, "CARD_BR")):
                s.glyph(row, c, name, "AMB")
        s.block(3, icol, icon, "SEL" if active else "GREY")
        s.text(5, col, label, "SEL" if active else "GREY")
    s.frame(7, 1, 25, 38)
    s.text(7, 3, f" {TITLES[page]} ", "AMB")


def sog_mark(s, row, on):
    """Posicion del interruptor SOG que pide el modo (cols SOG_COL..+7)."""
    if on:
        s.glyph(row, SOG_COL, "DOT", "AMB")
        s.text(row, SOG_COL + 1, "SOG ON", "AMB")
    else:
        s.text(row, SOG_COL + 1, "SOG off", "LINE")


def help_keys(s, items):
    """Fila 27: parejas (graficos, texto)."""
    col = 2
    for glyphs, label in items:
        for name in glyphs:
            s.glyph(27, col, name, "CYAN" if name.startswith("BTN") or name == "KEY_START" else "GREY")
            col += len(NAMES[name])
        s.text(27, col + 1, label, "GREY")
        col += len(label) + 3


def build_pages():
    pages = []
    for page in range(7):
        s = Screen()
        header(s, page)
        pages.append(s)

    # ---- VIDEO
    s = pages[0]
    for row, txt in ((8, "15 kHz  RGB / COMPONENT"), (12, "15 kHz  Y/C"), (15, "31 kHz  RGBHV (SVGA)")):
        s.text(row, 3, txt, "CYAN")
    for n, row in enumerate(ITEM_ROWS[0]):
        s.text(row, 5, VIDEO_MODES[n])
        sog_mark(s, row, VIDEO_SOG[n])
    s.text(22, 3, "SWITCHES", "AMB")
    s.text(22, 14, "SOG", "GREY")
    s.text(22, 25, "A/B", "GREY")
    s.text(24, 3, "31 kHz needs an SVGA capable screen", "GREY")

    # ---- SNAC
    s = pages[1]
    s.text(7, AB_COL - 1, " A/B ", "AMB")
    for n, row in enumerate(ITEM_ROWS[1]):
        label, ab = SNAC_TYPES[n]
        s.text(row, 5, label)
        if ab:
            s.text(row, AB_COL + 1, ab, {"A": "GREY", "B": "AMB", "?": "LINE"}[ab])
    s.text(26, 3, "A/B = slide switch on the adapter", "GREY")

    # ---- ASIGNACION
    s = pages[2]
    s.text(9, 3, "SNAC PORT", "CYAN")
    for k, col in enumerate(SLOT_COLS):
        s.text(9, col, f"P{k + 1}", "CYAN")
    for n, row in enumerate(ITEM_ROWS[2]):
        label, slots = ASSIGNS[n]
        s.text(row, 5, label)
        for k, port in enumerate(slots):
            if port:
                s.chip(row, SLOT_COLS[k] - 1 + 0, str(port), "amber")
            else:
                s.glyph(row, SLOT_COLS[k], "DOT", "LINE")
    s.text(23, 3, "Number = SNAC port of that player", "GREY")

    # ---- REGION
    s = pages[3]
    for n, row in enumerate(ITEM_ROWS[3]):
        s.text(row, 5, REGIONS[n])
        hz = {3: "60 Hz", 4: "50 Hz"}.get(n)
        if hz:
            s.chip(row, 30, hz, "grey")
    s.block(22, 3, "T_REGION", "CYAN")
    s.text(22, 6, "Used by the cores that support", "GREY")
    s.text(23, 6, "region selection.", "GREY")

    # ---- GENERAL
    s = pages[4]
    # los valores de las dos ultimas (columna SETUP_VCOL) los pone ui_view.sv
    for row, label, sub in ((8, "Enable Analogizer", "Off: the file is all zeroes"),
                            (10, "Keep the Pocket screen on", "Off: LCD blank while in use"),
                            (12, "Core OSD on Analogizer output", "When the core supports it"),
                            (14, "Lines on TV", "RGBS/RGsB/YPbPr, if supported"),
                            (16, "Turn picture", "Vertical games: 480 lines only")):
        s.text(row, 7, label)
        s.text(row + 1, 7, sub, "GREY")
    s.frame(18, 3, 23, 36)
    s.text(18, 5, " SWITCHES FOR YOUR SETTINGS ", "CYAN")
    s.text(20, 5, "SOG", "GREY")
    s.text(22, 5, "A/B", "GREY")

    # ---- PAD TEST
    s = pages[5]
    s.text(8, 3, "SNAC", "CYAN")
    for k in range(4):
        r0, c0 = 9 + 8 * (k // 2), 2 + 18 * (k % 2)
        s.frame(r0, c0, r0 + 7, c0 + 17)
        for rr, cc, name in PAD_CELLS:
            s.set(r0 + rr, c0 + cc, NAMES[name[0]][name[1]], "LINE")
    help_keys(s, [(["BTN_A"], "start the test")])

    # ---- CRT TEST
    s = pages[6]
    for n, row in enumerate(ITEM_ROWS[6][:SPR_ITEM]):
        s.text(row, 5, VIDEO_MODES[n])
        sog_mark(s, row, VIDEO_SOG[n])
    row = ITEM_ROWS[6][SPR_ITEM]
    s.glyph(row, 3, "TRI_R", "CYAN")
    s.text(row, 5, "Sprite test: Jr.", "CYAN")
    s.text(19, 3, "TIMING", "CYAN")
    s.glyph(19, 11, "TRI_L", "AMB")
    s.glyph(19, 33, "TRI_R", "AMB")
    s.glyph(19, 36, "BTN_X", "CYAN")
    s.text(20, 3, "OUTPUT", "CYAN")
    s.text(26, 3, "31 kHz can damage a 15 kHz only CRT", "AMB")
    help_keys(s, [(["BTN_A"], "try"), (["BTN_X"], "timing"), (["BTN_B"], "patterns"), (["BTN_Y"], "mark")])
    return pages


# ----------------------------------------------------------- pestana jtcores
# dos columnas de 10 opciones, independientes de las de analogizer.bin
JT_VIDEO = ["RGBS", "RGsB", "YPbPr", "Y/C NTSC", "Y/C PAL",
            "Scandbl. 0%", "Scandbl. 25%", "Scandbl. 50%", "Scandbl. 75%", "Video off"]
JT_SNAC = ["None", "DB15", "NES", "SNES", "PCE 2 buttons",
           "PCE 6 buttons", "PCE Multitap", "DB15 Fast", "SNES swap", "PlayStation"]
JT_ROW0 = 9                  # fila de la primera opcion
JT_PATH = "/Assets/jtpatreon/common/crtcfg.bin"
JT_NOTE = 24                 # aviso: desenchufar PS/2 o N64


def build_jt_page():
    s = Screen()
    header(s, 7)
    s.text(8, 5, "VIDEO", "CYAN")
    s.text(8, 24, "SNAC", "CYAN")
    for col, names in ((5, JT_VIDEO), (24, JT_SNAC)):
        assert len(names) == 10 and max(map(len, names)) <= 14
        for n, label in enumerate(names):
            s.text(JT_ROW0 + n, col, label)
    s.text(20, 3, JT_PATH, "GREY")
    s.text(22, 3, "SWITCHES", "AMB")
    s.text(22, 14, "SOG", "GREY")
    s.text(22, 25, "A/B", "GREY")
    return s


# celdas de cada tarjeta de mando: (fila, columna, (grafico, trozo))
# el orden de los grupos coincide con los bits de cont_key
PAD_BUTTONS = [
    ("D_U", [(3, 3)]), ("D_D", [(5, 3)]), ("D_L", [(4, 2)]), ("D_R", [(4, 4)]),
    ("BTN_A", [(4, 14)]), ("BTN_B", [(5, 13)]), ("BTN_X", [(3, 13)]), ("BTN_Y", [(4, 12)]),
    ("SH_L1", [(2, 1), (2, 2)]), ("SH_R1", [(2, 15), (2, 16)]),
    ("SH_L2", [(1, 1), (1, 2)]), ("SH_R2", [(1, 15), (1, 16)]),
    ("SH_L3", [(6, 1), (6, 2)]), ("SH_R3", [(6, 15), (6, 16)]),
    ("KEY_SEL", [(4, 7)]), ("KEY_START", [(4, 9)]),
]
PAD_CELLS = [(rr, cc, (name, i)) for name, cells in PAD_BUTTONS for i, (rr, cc) in enumerate(cells)]
PAD_CELLS.append((4, 3, ("D_C", 0)))

# ------------------------------------------------------- mensajes de estado
MESSAGES = [  # texto, estilo, icono
    ("LOADING...", "GREY", "I_INFO"),
    ("FILE LOADED", "CYAN", "I_OK"),
    ("NO FILE: PRESS START", "amber", "I_WARN"),
    ("NOT SAVED: PRESS START", "amber", "I_SAVE"),
    ("SAVING...", "AMB", "I_SAVE"),
    ("SAVED OK - YOU CAN QUIT", "cyan", "I_OK"),
    ("ERROR ? OPENING FILE", "red", "I_ERR"),
    ("ERROR ? WRITING FILE", "red", "I_ERR"),
    ("NO REPLY FROM POCKET", "red", "I_ERR"),
    ("SNAC ON: CHECK ADAPTER", "amber", "I_WARN"),
    ("NO crtcfg.bin: START", "amber", "I_WARN"),
    ("ERROR ? ON crtcfg.bin", "red", "I_ERR"),
]


def build_messages():
    """Fila i = mensaje i: col 0 icono, col 2 remate, 3.. texto, remate."""
    s = Screen()
    for i, (txt, style, icon) in enumerate(MESSAGES):
        assert len(txt) <= 23
        pal = {"amber": "AMB", "cyan": "CYAN", "red": "RED"}.get(style, style)
        s.glyph(i, 0, icon, pal)
        if style.islower():
            s.chip(i, 2, txt, style)
        else:
            s.text(i, 3, txt, style)
    return s


# ------------------------------------------------------------------ avisos
NT_ROWS, NT_COLS = (9, 23), (2, 37)


def notice(title, lines, buttons):
    s = Screen()
    for r in range(NT_ROWS[0], NT_ROWS[1] + 1):
        for c in range(NT_COLS[0], NT_COLS[1] + 1):
            s.text(r, c, " ")
    s.frame(NT_ROWS[0], NT_COLS[0], NT_ROWS[1], NT_COLS[1], "AMB", dashed=True)
    s.block(11, 5, "BIG_WARN", "AMB")
    s.text(11, 8, title, "AMB")
    for row, step, text in lines:
        if step:
            s.glyph(row, 4, f"BTN_{step}", "AMB")
        s.text(row, 6, text)
    col = 6
    for btn, label in buttons:
        s.glyph(21, col, f"BTN_{btn}", "CYAN")
        s.text(21, col + 2, label)
        col += len(label) + 6
    return s


def build_notices():
    n_snac = notice("NEW SNAC CONTROLLER", [
        (14, "1", "Unplug ALL the controllers"),
        (16, "2", "Set the A/B switch to"),
        (18, "3", "Plug the new one afterwards")], [("A", "OK")])
    n_pad = notice("BEFORE THE PAD TEST", [
        (14, "1", "Unplug ALL the controllers"),
        (16, "2", "Set the A/B switch to"),
        (18, "3", "Press A, then plug the pad")], [("A", "apply"), ("B", "cancel")])
    n_stop = notice("LEAVING THE PAD TEST", [
        (14, "1", "Unplug the controller"),
        (16, "", "from the SNAC port."),
        (18, "2", "Then press A to stop SNAC")], [("A", "stop"), ("B", "stay")])
    # los detalles (modo, SOG, frecuencia) y los botones los escribe ui_view.sv
    n_video = notice("VIDEO MODE CHANGE", [], [("A", "apply"), ("B", "cancel")])
    n_gun = notice("G-CON45 LIGHT GUN TEST", [
        (13, "1", "Set the A/B switch to B"),
        (15, "2", "Sync cable: link port to gun"),
        (17, "3", "Plug the gun into SNAC"),
        (19, "", "Needs a CRT at 15 kHz")], [("A", "start"), ("B", "cancel")])
    return [n_snac, n_pad, n_stop, n_video, n_gun]


# ------------------------------------------------- resumen de analogizer.bin
# fila de cada campo; los valores (col INFO_COL) los pone ui_view.sv
INFO_ROWS = [("EN", 8, "Analogizer"), ("VIDEO", 9, "Video"), ("LINES", 10, "Lines"), ("SOG", 11, "SOG switch"),
             ("SNAC", 12, "SNAC"), ("AB", 13, "A/B switch"), ("PLAYERS", 14, "Players"),
             ("REGION", 15, "Region"), ("LCD", 16, "Pocket LCD"), ("OSD", 17, "Core OSD"),
             ("BYTES", 18, "File bytes"),
             # crtcfg.bin (jtcores)
             ("JVIDEO", 20, "Video"), ("JSNAC", 21, "SNAC"), ("JBYTES", 22, "File bytes")]
INFO_JHDR = 19                             # rotulo de la parte de los jtcores
INFO_COL = 14
INFO_DIRTY_ROW = 24                        # aviso de cambios sin grabar


def info_screen(title, box):
    s = Screen()
    s.block(1, 1, "LOGO", "LOGO")
    s.block(1, 5, "TITLE", "TXT")
    s.text(1, 32, "TOOLBOX", "AMB")
    s.text(2, 24, "ANALOGUE POCKET", "GREY")
    s.text(4, 3, title, "AMB")
    s.text(5, 3, "/Assets/analogizer/common/", "GREY")
    s.frame(7, 1, 23, 38)
    s.text(7, 3, f" {box} ", "AMB")
    s.glyph(26, 3, "BTN_A", "CYAN")
    s.text(26, 5, "or any button: open the menu")
    s.glyph(27, 3, "KEY_SEL", "GREY")
    s.text(27, 5, "in the menu: back to this screen", "GREY")
    return s


def build_info_pages():
    """Pagina con el contenido del fichero y pagina para cuando no existe."""
    found = info_screen("YOUR analogizer.bin", "SAVED ON THE SD CARD")
    for _, row, label in INFO_ROWS:
        found.text(row, 3, label, "CYAN")
    found.text(INFO_JHDR, 3, "JTCORES jtpatreon/common/crtcfg.bin", "AMB")
    none = info_screen("analogizer.bin NOT FOUND", "NOTHING SAVED YET")
    none.block(9, 4, "BIG_WARN", "AMB")
    none.text(9, 8, "There are no saved settings")
    none.text(10, 8, "on this SD card yet.")
    for row, step, text in ((13, "1", "Press A to open the menu"),
                            (15, "2", "Choose your settings"),
                            (17, "3", "Press START to create the file")):
        none.glyph(row, 4, f"BTN_{step}", "AMB")
        none.text(row, 6, text)
    none.text(20, 4, "Nothing is written until you", "GREY")
    none.text(21, 4, "press START.", "GREY")
    return [found, none]


# ------------------------------------------------------------ prueba GunCon
def build_gun_page():
    """Parte fija de la pantalla; los valores los escribe gun_test.sv."""
    s = Screen()
    for r in range(ROWS):
        for c in range(COLS):
            s.text(r, c, " ", "PAPER")
    s.text(2, 3, "G-CON45 TEST", "PAPERB")
    for row, col, txt in ((4, 3, "STATUS"), (5, 3, "PORT"), (5, 12, "ID"),
                          (6, 3, "SYNC"), (6, 24, "VSYNC +"),
                          (8, 3, "RAW"), (8, 12, "X"), (8, 21, "Y"),
                          (9, 3, "SCREEN"), (9, 12, "X"), (9, 21, "Y"),
                          (19, 3, "SAMPLES"), (19, 22, "NO LIGHT"),
                          (20, 3, "RAW X MIN"), (20, 22, "MAX"),
                          (21, 3, "RAW Y MIN"), (21, 22, "MAX"),
                          (22, 3, "CAL  DX"), (22, 22, "DY"), (11, 24, "LIGHT")):
        s.text(row, col, txt, "PAPERB")
    s.text(24, 3, "GUN  TRIGGER mark  A cal  B clear", "PAPER")
    s.text(25, 3, "PAD  A cal  SELECT reset  B exit", "PAPER")
    s.text(26, 3, "     UP/DOWN vsync  X 50/60  Y sync", "PAPER")
    return s


# --------------------------------------------------------- prueba de sprites
# filas de los valores que escribe ui_view.sv, a partir de la columna SPR_COL
SPR_ROWS = {"MODE": 9, "NUM": 11, "SPEED": 13, "BG": 15, "STATE": 17, "VIDEO": 19}
SPR_COL = 15


def build_sprite_page():
    """Pantalla de la Pocket mientras los sprites salen por el Analogizer."""
    s = Screen()
    s.block(1, 1, "LOGO", "LOGO")
    s.block(1, 5, "TITLE", "TXT")
    s.text(1, 32, "TOOLBOX", "AMB")
    s.text(2, 24, "ANALOGUE POCKET", "GREY")
    s.text(4, 3, "SPRITE TEST", "AMB")
    s.text(5, 3, "Look at the Analogizer screen", "GREY")
    s.frame(7, 1, 24, 38)
    s.text(7, 3, " ANALOGIZER OUTPUT ", "AMB")
    for key, label in (("MODE", "TIMING"), ("NUM", "SPRITES"), ("SPEED", "SPEED"),
                       ("BG", "BACKGROUND"), ("STATE", "MOTION"), ("VIDEO", "VIDEO")):
        s.text(SPR_ROWS[key], 4, label, "CYAN")
    s.text(26, 2, "LEFT/RIGHT timing  UP/DOWN sprites", "GREY")
    help_keys(s, [(["BTN_A"], "pause"), (["BTN_B"], "back"), (["BTN_X"], "backgnd"), (["BTN_Y"], "speed")])
    return s


def write_sprfont():
    """Fuente de 1 bpp (128 caracteres) para el rotulo de sprite_test.sv."""
    with (OUT / "data" / "sprfont.hex").open("w", newline="\n") as f:
        for g in CHARS[:128]:
            g = g or [[0] * 8 for _ in range(8)]
            for row in g:
                f.write(f"{sum(1 << x for x, v in enumerate(row) if v):02X}\n")


# ----------------------------------------------------------------- salidas
def write_charrom():
    with (OUT / "data" / "charrom.hex").open("w", newline="\n") as f:
        for g in CHARS:
            g = g or [[0] * 8 for _ in range(8)]
            for row in g:
                f.write(f"{sum(v << (4 * x) for x, v in enumerate(row)):08X}\n")


def write_palette():
    with (OUT / "data" / "palette.hex").open("w", newline="\n") as f:
        for name, bg, fg, acc in PALETTES:
            for r, g, b in palette_colors(bg, fg, acc):
                f.write(f"{(r >> 2) << 12 | (g >> 2) << 6 | (b >> 2):05X}\n")


def write_pages(pages):
    with (OUT / "data" / "pages.hex").open("w", newline="\n") as f:
        for s in pages:
            for w in s.w + [0] * (PAGE - len(s.w)):
                f.write(f"{w:04X}\n")
    (OUT / "data" / "textram_init.hex").write_text("0000\n" * (COLS * ROWS), newline="\n")


def write_package():
    lines = [
        "// Generado por tools/gen_ui.py: NO editar a mano.",
        "// Codigos de caracter, paletas y posiciones que comparten pantallas y logica.",
        "`timescale 1ns/1ps",
        "package ui_pkg;",
    ]
    for name, n in P.items():
        if not name.startswith("T1"):
            lines.append(f"    localparam [3:0] PL_{name} = 4'd{n};")
    for name, codes in NAMES.items():
        if name == "TITLE":
            continue
        for i, c in enumerate(codes):
            suffix = f"_{i}" if len(codes) > 1 else ""
            lines.append(f"    localparam [7:0] CH_{name}{suffix} = 8'h{c:02X};")
    # ajustes del menu de la Pocket (opt_regs.sv): direccion = 0x20000000 + 4*indice
    for n, name in enumerate(("TV", "STD", "SYNC", "VS_NTSC", "VS_PAL", "CAL_X", "CAL_Y",
                              "LIGHT", "RESET", "CAL", "HELP", "HLANG")):   # CAL: X e Y a la vez (interno)
        lines.append(f"    localparam [3:0] OPT_{name} = 4'd{n};")
    r, gr, b = (v >> 2 for v in PAPER)   # fondo de la prueba tal como sale de la paleta
    lines.append(f"    localparam [17:0] PAPER666 = 18'h{r << 12 | gr << 6 | b:05X};")
    for name, row, _ in INFO_ROWS:
        lines.append(f"    localparam [4:0] INFO_{name} = 5'd{row};")
    for name, val in (("ROW0", JT_ROW0), ("NOTE", JT_NOTE)):
        lines.append(f"    localparam [4:0] JTP_{name} = 5'd{val};")
    lines.append(f"    localparam [4:0] INFO_DIRTY = 5'd{INFO_DIRTY_ROW};")
    for name, row in SPR_ROWS.items():
        lines.append(f"    localparam [4:0] SPR_{name} = 5'd{row};")
    lines.append(f"    localparam [5:0] SPR_COL = 6'd{SPR_COL};")
    lines.append(f"    localparam [4:0] SPR_ITEM = 5'd{SPR_ITEM};")
    lines.append(f"    localparam [5:0] INFO_COL = 6'd{INFO_COL};")
    lines.append(f"    localparam [5:0] SOG_COL = 6'd{SOG_COL};")
    lines.append(f"    localparam [5:0] AB_COL  = 6'd{AB_COL};")
    lines.append(f"    localparam [4:0] NT_R0 = 5'd{NT_ROWS[0]}, NT_R1 = 5'd{NT_ROWS[1]};")
    lines.append(f"    localparam [5:0] NT_C0 = 6'd{NT_COLS[0]}, NT_C1 = 6'd{NT_COLS[1]};")
    # opcion <-> fila
    lines.append("    // {hay opcion, indice} de la fila 'row' en la pagina 'page'")
    lines.append("    function automatic [5:0] row_item(input [2:0] page, input [4:0] row);")
    lines.append("        row_item = 6'd0;")
    lines.append("        case (page)")
    for pg, rows in enumerate(ITEM_ROWS):
        if rows:
            lines.append(f"            3'd{pg}: case (row)")
            for n, r in enumerate(rows):
                lines.append(f"                5'd{r}: row_item = {{1'b1, 5'd{n}}};")
            lines.append("                default: ;")
            lines.append("            endcase")
    lines.append("            default: ;")
    lines.append("        endcase")
    lines.append("    endfunction")
    lines.append("    function automatic [4:0] item_row(input [2:0] page, input [4:0] item);")
    lines.append("        item_row = 5'd0;")
    lines.append("        case (page)")
    for pg, rows in enumerate(ITEM_ROWS):
        if rows:
            lines.append(f"            3'd{pg}: case (item)")
            for n, r in enumerate(rows):
                lines.append(f"                5'd{n}: item_row = 5'd{r};")
            lines.append("                default: ;")
            lines.append("            endcase")
    lines.append("            default: ;")
    lines.append("        endcase")
    lines.append("    endfunction")
    lines.append("    function automatic [4:0] last_item(input [2:0] page);")
    lines.append("        case (page)")
    for pg, rows in enumerate(ITEM_ROWS):
        n = len(JT_VIDEO) + len(JT_SNAC) if pg == 7 else len(rows)
        lines.append(f"            3'd{pg}: last_item = 5'd{max(n - 1, 0)};")
    lines.append("            default: last_item = 5'd0;")
    lines.append("        endcase")
    lines.append("    endfunction")
    lines.append("    // columnas de los remates de la barra del cursor")
    lines.append("    function automatic [11:0] bar_cols(input [2:0] page);")
    lines.append("        case (page)")
    for pg, (c0, c1) in enumerate(BAR):
        lines.append(f"            3'd{pg}: bar_cols = {{6'd{c0}, 6'd{c1}}};")
    lines.append("            default: bar_cols = {6'd2, 6'd37};")
    lines.append("        endcase")
    lines.append("    endfunction")
    lines.append("    // tarjeta de mando: {es boton, bit de cont_key} de la celda (rr, cc)")
    lines.append("    function automatic [4:0] pad_cell(input [2:0] rr, input [4:0] cc);")
    lines.append("        case ({rr, cc})")
    for bit, (name, cells) in enumerate(PAD_BUTTONS):
        keys = ", ".join(f"{{3'd{r}, 5'd{c}}}" for r, c in cells)
        lines.append(f"            {keys}: pad_cell = {{1'b1, 4'd{bit}}};")
    lines.append("            default: pad_cell = 5'd0;")
    lines.append("        endcase")
    lines.append("    endfunction")
    lines.append("endpackage")
    (OUT / "ui_pkg.sv").write_text("\n".join(lines) + "\n", newline="\n")


def main():
    build_charset()
    pages = (build_pages() + [build_messages()] + build_notices() + [build_gun_page()]
             + build_info_pages() + [build_jt_page(), build_sprite_page()])
    write_charrom()
    write_sprfont()
    write_palette()
    write_pages(pages)
    write_package()
    used = sum(c is not None for c in CHARS)
    print(f"{used} caracteres, {len(pages)} pantallas")
    return pages


if __name__ == "__main__":
    main()
