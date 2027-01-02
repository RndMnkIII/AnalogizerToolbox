"""Guion de botones de la prueba. Escribe un nombre en el teclado en pantalla y cambia botones."""
K = dict(U=1, D=2, L=4, R=8, A=0x10, B=0x20, X=0x40, Y=0x80, L1=0x100, R1=0x200, ST=0x8000, SE=0x4000)
ROWS = ["1234567890", "QWERTYUIOP", "ASDFGHJKL-", "ZXCVBNM.'&"]
pos = [0, 0]


def key(*names):
    for n in names:
        print("key", f"{K[n]:x}")


def go(x, y):
    dx, dy = (x - pos[0] + 5) % 10 - 5, (y - pos[1] + 2) % 4 - 2
    key(*["R" if dx > 0 else "L"] * abs(dx), *["D" if dy > 0 else "U"] * abs(dy))
    pos[:] = [x, y]


lower = False


def write(text):
    global lower
    for c in text:
        if c == " ":
            key("Y")
            continue
        if c.isalpha() and c.islower() != lower:
            key("X")
            lower = not lower
        y = next(i for i, r in enumerate(ROWS) if c.upper() in r)
        go(ROWS[y].index(c.upper()), y)
        key("A")


print("wait 60")
print("shot 1_lista")
key("D", "D", "D", "A")                     # hueco vacio: perfil nuevo
key("A")                                    # cambiar el nombre
key(*["B"] * 11)
write("CRT salon")
print("shot 2_teclado")
key("ST")
key("D", "R", "R", "R")                     # core: Mortal Kombat II
key("D", "R")                               # ajustes propios
key("D", "R", "R", "R")                     # SNES
key("D", "R", "R")                          # YPbPr
key("D", "R")                               # 480i
key("D", "A")                               # mapas: se abre en SNES
key("D", "A")                               # asistente
key("B", "ST", "L1", "B")                   # A <- B, B se salta, X <- L1, Y <- B (repetido)
print("shot 3_asistente")
key("X", "SE")                              # Y <- X y saltar el resto
print("shot 4_mapa_snes")
key("U", "L", "L", "L")                # de SNES a Nintendo 64, hacia atras
key("D", "D", "A")                          # eje X a la cruceta, el Y no
print("shot 5_mapa_n64")
key("B")
print("shot 6_perfil")
print("dump profiles.bin")
key("U", "U", "U", "U", "U")                # al campo Core
key("R", "R", "R", "R")                     # hasta SpaceFish: sin YPbPr, sin 480i
print("shot 7_spacefish")
key("D", "D", "D", "R")                     # Video: de RGBS solo se pasa a RGsB
key("D")                                    # Picture no se puede elegir: salta a Buttons
print("shot 8_spacefish_video")
key("B")
key("R1")
print("shot 9_sonido")
key("D", "A")
print("wait 8")
key("D", "A")
print("wait 20")
key("D", "A")
print("wait 20")
