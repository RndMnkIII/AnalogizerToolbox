# -*- coding: utf-8 -*-
"""Textos de la ayuda de Analogizer Jr. (en ingles y en espanol).

Cada opcion de cada pestana tiene una lista de paginas (pose, ingles, espanol).
Solo se dice lo que esta en el README o en las pantallas del Toolbox; lo que es
una suposicion se dice como tal (por ejemplo, el interruptor A/B del Nintendo 64).

No hay mayusculas con acento: la fuente de 8x8 no tiene sitio para ellas, asi que
ninguna frase debe empezar por una (ni llevar "Ñ" o "Á").  tools/gen_help.py
rompe las lineas a 30 columnas, admite hasta 5 lineas por pagina y avisa si algo
no cabe o lleva un caracter que la fuente no tiene.
"""
from gen_ui import VIDEO_MODES, SNAC_TYPES, ASSIGNS, REGIONS, JT_VIDEO, JT_SNAC

SOG_ON = {1, 2}                              # RGsB, YPbPr (el resto: OFF)


def sog(en_on):
    return ("Set the SOG switch to ON." if en_on else "Set the SOG switch to OFF.",
            "Pon el interruptor SOG en ON." if en_on else "Pon el interruptor SOG en OFF.")


def build():
    h = {}
    # ------------------------------------------------------------ bienvenida
    h[("WELCOME", 0)] = [("wave",
        "Hi, I'm Analogizer Jr.! Press any button for the menu. There, hold SELECT on an option and I'll explain it.",
        "¡Hola, soy Analogizer Jr.! Pulsa cualquier botón para el menú. Allí, mantén SELECT sobre una opción y te la explico.")]

    # ------------------------------------------------------------------ VIDEO
    vtxt = {}
    vtxt[0] = ("RGBS: red, green and blue with a separate sync. " + sog(False)[0],
               "RGBS: rojo, verde y azul con sincronismo aparte. " + sog(False)[1])
    vtxt[1] = ("RGsB: sync on green. " + sog(True)[0] + " A window reminds you when you mark it.",
               "RGsB: sincronismo en el verde. " + sog(True)[1] + " Al marcarlo, una ventana te lo recuerda.")
    vtxt[2] = ("YPbPr component video. " + sog(True)[0] + " Check it on the CRT tab with the bars and the grid.",
               "Vídeo por componentes YPbPr. " + sog(True)[1] + " Compruébalo en la pestaña CRT con las barras y la rejilla.")
    vtxt[3] = ("Y/C NTSC (S-Video). " + sog(False)[0] + " The menu runs at 60 Hz with this mode.",
               "Y/C NTSC (S-Video). " + sog(False)[1] + " El menú va a 60 Hz con este modo.")
    vtxt[4] = ("Y/C PAL (S-Video). SOG switch OFF. With this mode the menu runs at 50 Hz (PAL 288p).",
               "Y/C PAL (S-Video). Interruptor SOG en OFF. Con este modo el menú va a 50 Hz (PAL 288p).")
    for n, pct in zip(range(5, 9), ("0%", "25%", "50%", "75%")):
        vtxt[n] = (f"Scandoubler {pct}: 31 kHz output. SOG switch OFF. 31 kHz can damage a CRT that only does 15 kHz.",
                   f"Scandoubler {pct}: salida a 31 kHz. Interruptor SOG en OFF. 31 kHz puede dañar un CRT que solo admita 15 kHz.")
    vtxt[9] = ("Scandoubler HQ2x: 31 kHz output. SOG switch OFF. 31 kHz can damage a CRT that only does 15 kHz.",
               "Scandoubler HQ2x: salida a 31 kHz. Interruptor SOG en OFF. 31 kHz puede dañar un CRT que solo admita 15 kHz.")
    assert len(vtxt) == len(VIDEO_MODES)
    p_scan = ("idea", "With the scandoubler there is no interlacing.",
              "Con el scandoubler no hay entrelazado.")
    for n in range(10):
        pose = "surprised" if n >= 5 else "explain"
        pages = [(pose,) + vtxt[n]]
        if n == 0:
            pages.append(("idea", "Press A to mark an option. Nothing is written to the card until you press START.",
                          "Pulsa A para marcar una opción. No se escribe nada en la tarjeta hasta que pulses START."))
        if n >= 5:
            pages.append(p_scan)
        h[("VIDEO", n)] = pages

    # ------------------------------------------------------------------- SNAC
    tip = ("point", "Unplug the controllers before changing the SNAC type, and plug in the new one after setting the A/B switch.",
           "Desenchufa los mandos antes de cambiar el tipo de SNAC y enchufa el nuevo después de poner el interruptor A/B.")
    ab = lambda pos: (f"Set the A/B switch to {pos}.", f"Pon el interruptor A/B en {pos}.")
    sn = {}
    sn[0] = ("No SNAC controller: you play with the Pocket and Dock pads.",
             "Sin mando SNAC: juegas con los mandos de la Pocket y del Dock.")
    sn[1] = ("DB15 Neo Geo / Arcade controller. " + ab("A")[0], "Mando DB15 Neo Geo / Arcade. " + ab("A")[1])
    sn[2] = ("NES controller. " + ab("A")[0], "Mando de NES. " + ab("A")[1])
    sn[3] = ("SNES controller. " + ab("A")[0], "Mando de SNES. " + ab("A")[1])
    sn[4] = ("PC Engine pad with 2 buttons. " + ab("A")[0], "Mando de PC Engine de 2 botones. " + ab("A")[1])
    sn[5] = ("PC Engine pad with 6 buttons. " + ab("A")[0], "Mando de PC Engine de 6 botones. " + ab("A")[1])
    sn[6] = ("PC Engine multitap. " + ab("A")[0], "Multitap de PC Engine. " + ab("A")[1])
    sn[7] = ("DB15 Fast. " + ab("A")[0], "DB15 Fast. " + ab("A")[1])
    sn[8] = ("SNES controller with A,B swapped with X,Y. " + ab("A")[0],
             "Mando de SNES con A,B intercambiados con X,Y. " + ab("A")[1])
    for n, (opt_en, opt_es) in zip(range(9, 12), (("NES 1P", "NES 1P"), ("SNES 1P", "SNES 1P"), ("DB15 2P", "DB15 2P"))):
        sn[n] = (f"PS/2 keyboard and mouse with the {opt_en} option. Needs the PS/2 adapter; A/B switch to A.",
                 f"Teclado y ratón PS/2 con la opción {opt_es}. Necesita el adaptador PS/2 y el interruptor A/B en A.")
    sn[12] = ("PS/2 keyboard and mouse only. Needs the PS/2 adapter; A/B switch to A.",
              "Solo teclado y ratón PS/2. Necesita el adaptador PS/2 y el interruptor A/B en A.")
    sn[13] = ("PlayStation digital pad. " + ab("B")[0] + " The G-Con45 gun test needs PlayStation here: see PADS.",
              "Mando digital de PlayStation. " + ab("B")[1] + " La prueba de la G-Con45 necesita PlayStation aquí: mira PADS.")
    sn[14] = ("PlayStation analog pad. " + ab("B")[0] + " PADS shows the sticks.",
              "Mando analógico de PlayStation. " + ab("B")[1] + " PADS muestra los sticks.")
    sn[15] = ("JVS board (RS485/RS232). For the A/B switch, check the adapter's documentation.",
              "Placa JVS (RS485/RS232). Para el interruptor A/B, consulta la documentación del adaptador.")
    sn[16] = ("Nintendo 64 pads, up to 4. A/B switch to A is only an assumption: no official documentation says so.",
              "Mandos de Nintendo 64, hasta 4. El interruptor A/B en A es solo una suposición: ninguna documentación oficial lo dice.")
    assert len(sn) == len(SNAC_TYPES)
    for n in range(17):
        pose = "confused" if n == 16 else "explain"
        pages = [(pose,) + sn[n]]
        if 9 <= n <= 12:
            pages.append(("idea", "In PADS the bottom row shows KEY (last key code) and MOUSE (travel, wheel and buttons).",
                          "En PADS la fila inferior muestra KEY (último código de tecla) y MOUSE (recorrido, rueda y botones)."))
        if n == 16:
            pages.append(("idea", "In PADS you also see which ports (1 to 4) answer.",
                          "En PADS ves también qué puertos (1 a 4) responden."))
        pages.append(tip)
        h[("SNAC", n)] = pages

    # -------------------------------------------------------------------- MAP
    mp = [("Port 1 to P1: SNAC port 1 goes to player 1.", "Puerto 1 a P1: el puerto SNAC 1 va al jugador 1."),
          ("Port 1 to P2: SNAC port 1 goes to player 2.", "Puerto 1 a P2: el puerto SNAC 1 va al jugador 2."),
          ("Ports 1,2 to P1,P2: port 1 goes to player 1 and port 2 to player 2.",
           "Puertos 1,2 a P1,P2: el puerto 1 va al jugador 1 y el 2 al jugador 2."),
          ("Ports 1,2 swapped: port 1 goes to player 2 and port 2 to player 1.",
           "Puertos 1,2 cruzados: el puerto 1 va al jugador 2 y el 2 al jugador 1."),
          ("Ports 1,2 to P3,P4: port 1 goes to player 3 and port 2 to player 4.",
           "Puertos 1,2 a P3,P4: el puerto 1 va al jugador 3 y el 2 al jugador 4."),
          ("Ports 1-4 to P1-P4: each SNAC port goes to the player with the same number.",
           "Puertos 1-4 a P1-P4: cada puerto SNAC va al jugador con su mismo número.")]
    assert len(mp) == len(ASSIGNS)
    for n, (en, es) in enumerate(mp):
        h[("MAP", n)] = [("explain", en, es),
                         ("idea", "The numbers show which SNAC port feeds each player. The summary lists them as Players.",
                          "Los números indican qué puerto SNAC alimenta a cada jugador. El resumen los muestra como Players.")]

    # -------------------------------------------------------------------- REG
    rg = [("Auto detect the region; if it cannot be detected, use NTSC.",
           "Detecta la región; si no puede, usa NTSC."),
          ("Auto detect the region; if it cannot be detected, use PAL.",
           "Detecta la región; si no puede, usa PAL."),
          ("Auto detect the region; if it cannot be detected, use the other region.",
           "Detecta la región; si no puede, usa la otra región."),
          ("Force NTSC (60 Hz).", "Fuerza NTSC (60 Hz)."),
          ("Force PAL (50 Hz).", "Fuerza PAL (50 Hz)."),
          ("Force the other region. What that means depends on each core.",
           "Fuerza la otra región. Lo que significa depende de cada core.")]
    assert len(rg) == len(REGIONS)
    for n, (en, es) in enumerate(rg):
        h[("REG", n)] = [("explain", en, es),
                         ("idea", "Only the cores that support region selection use it.",
                          "Solo la usan los cores que permiten elegir la región.")]

    # ------------------------------------------------------------------ SETUP
    h[("SETUP", 0)] = [("explain",
        "Enable Analogizer. If you turn it off, analogizer.bin is written as four zeroes and its other options are not stored.",
        "Activar Analogizer. Si lo apagas, analogizer.bin se escribe con cuatro ceros y no se guardan sus demás opciones."),
        ("idea", "Press A to switch it ON or OFF.", "Pulsa A para pasar de ON a OFF.")]
    h[("SETUP", 1)] = [("explain",
        "Keep the Pocket screen on. If you turn it off, the LCD is blank while the core is in use.",
        "Mantener encendida la pantalla de la Pocket. Si lo apagas, el LCD queda en blanco mientras se usa el core."),
        ("idea", "The Toolbox itself never blanks the Pocket screen.", "El propio Toolbox nunca apaga la pantalla de la Pocket.")]
    h[("SETUP", 2)] = [("explain",
        "Show the core's OSD on the Analogizer output too, when the core supports it.",
        "Muestra el OSD del core también en la salida del Analogizer, si el core lo permite.")]
    h[("SETUP", 3)] = [("explain",
        "Lines on TV, for RGBS, RGsB and YPbPr. NATIVE is the game's own picture: 240p, or 288p in PAL. Press A to change it.",
        "Líneas en la tele, para RGBS, RGsB e YPbPr. NATIVE es la imagen propia del juego: 240p, o 288p en PAL. Pulsa A para cambiarla."),
        ("idea", "480i is for a 15 kHz TV that dislikes 240p. PAL games come out as 576i.",
         "480i es para una tele de 15 kHz que no admita bien 240p. Los juegos PAL salen en 576i."),
        ("surprised", "480p and 576p are 31 kHz. They can damage a CRT that only does 15 kHz.",
         "480p y 576p son 31 kHz. Pueden dañar un CRT que solo admita 15 kHz."),
        ("idea", "Only the cores that support it use it. The others show their native picture.",
         "Solo lo usan los cores que lo admiten. Los demás sacan su imagen nativa.")]
    h[("SETUP", 4)] = [("explain",
        "Refresh rate. Arcade games run at their own rate, and some TVs want exactly 59.94 Hz, or 50 Hz in PAL.",
        "Frecuencia de refresco. Cada arcade va a la suya y algunas teles quieren justo 59,94 Hz, o 50 Hz en PAL."),
        ("idea", "AUTO picks the TV standard for YPbPr and for 480i or 480p, and the game's original rate for the rest.",
         "AUTO elige la estándar de la tele con YPbPr y con 480i o 480p, y la original del juego con lo demás."),
        ("surprised", "With TV STANDARD some games run slightly faster. With ORIGINAL, a TV on YPbPr may not show a picture.",
         "Con TV STANDARD algunos juegos van algo más rápidos. Con ORIGINAL, una tele por YPbPr puede no dar imagen."),
        ("idea", "Cores take it when they start, and only those that support it.",
         "Los cores la aplican al arrancar, y solo los que la admiten.")]
    h[("SETUP", 5)] = [("explain",
        "Turn the picture 90 degrees, so vertical games stand upright on a horizontal TV. CW is clockwise, CCW the other way.",
        "Gira la imagen 90 grados, para ver de pie los juegos verticales en una tele horizontal. CW es a la derecha y CCW a la izquierda."),
        ("idea", "It needs 480i or 480p in Lines on TV, and a core that supports it. It adds one frame of delay.",
         "Necesita 480i o 480p en Lines on TV y un core que lo admita. Añade un cuadro de retardo.")]

    # ------------------------------------------------------------------- PADS
    h[("PADS", 0)] = [
        ("pad", "Controller test: it shows the four players, where each one comes from, the buttons pressed and the sticks.",
         "Prueba de mandos: muestra los cuatro jugadores, de dónde viene cada uno, los botones pulsados y los sticks."),
        ("idea", "Press A to start. With a SNAC controller, a notice asks you to unplug everything and set the A/B switch.",
         "Pulsa A para empezar. Con un mando SNAC, un aviso te pide desenchufar todo y poner el interruptor A/B."),
        ("point", "To leave, press SELECT + left or right. For the light gun, choose PlayStation on SNAC and press Y here.",
         "Para salir, pulsa SELECT + izquierda o derecha. Para la pistola, elige PlayStation en SNAC y pulsa Y aquí.")]

    # -------------------------------------------------------------------- CRT
    for n in range(10):
        pose = "surprised" if n >= 5 else "crt"
        h[("CRT", n)] = [(pose,) + vtxt[n],
            ("idea", "Press A to try the mode. If you do not confirm it, it is undone after 10 s: if the screen goes black, wait.",
             "Pulsa A para probar el modo. Si no lo confirmas, se deshace a los 10 s: si la pantalla se queda en negro, espera."),
            ("point", "X changes the timing. B shows full-screen test patterns. Y marks the mode you see; START saves it.",
             "X cambia la temporización. B muestra cartas de ajuste a pantalla completa. Y marca el modo que ves; START lo guarda.")]

    h[("CRT", 10)] = [
        ("cheer", "Jr. bouncing on the video type you have on: NTSC 240p/480i or PAL 288p/576i.",
         "Jr. rebotando con el tipo de vídeo que tengas: NTSC 240p/480i o PAL 288p/576i."),
        ("point", "Left/right: timing. Up/down: sprites. A pauses, X background, Y speed, B leaves.",
         "Izq./der.: timing. Arriba/abajo: sprites. A pausa, X fondo, Y velocidad, B sale.")]

    # --------------------------------------------------------------------- JT
    jt_note = ("idea", "This tab is independent: changing VIDEO or SNAC on the other tabs changes nothing here.",
               "Esta pestaña es independiente: cambiar VIDEO o SNAC en las otras no cambia nada aquí.")
    jv = ["RGBS", "RGsB", "YPbPr", "Y/C NTSC", "Y/C PAL", "scandoubler 0%", "scandoubler 25%",
          "scandoubler 50%", "scandoubler 75%"]
    for n, name in enumerate(jv):
        en = f"jtcores video: {name}. "
        es = f"Vídeo de los jtcores: {name}. "
        en += sog(n in SOG_ON)[0]
        es += sog(n in SOG_ON)[1]
        if n >= 5:
            en += " 31 kHz can damage a CRT that only does 15 kHz."
            es += " 31 kHz puede dañar un CRT que solo admita 15 kHz."
        h[("JT", n)] = [("surprised" if n >= 5 else "explain", en, es), jt_note]
    h[("JT", 9)] = [("explain", "Video off: the jtcores do not use the Analogizer video output. Saved in crtcfg.bin.",
                     "Video off: los jtcores no usan la salida de vídeo del Analogizer. Se guarda en crtcfg.bin."), jt_note]
    jt_sw = ("point", "Before starting a jtcore, set the switches as this tab shows and plug in the matching pad.",
             "Antes de arrancar un jtcore, pon los interruptores como indica esta pestaña y enchufa el mando que toca.")
    js = [("none", "jtcores: no SNAC controller.", "jtcores: sin mando SNAC."),
          ("DB15", "jtcores controller: DB15. ", "Mando de los jtcores: DB15. "),
          ("NES", "jtcores controller: NES. ", "Mando de los jtcores: NES. "),
          ("SNES", "jtcores controller: SNES. ", "Mando de los jtcores: SNES. "),
          ("PCE2", "jtcores controller: PC Engine, 2 buttons. ", "Mando de los jtcores: PC Engine, 2 botones. "),
          ("PCE6", "jtcores controller: PC Engine, 6 buttons. ", "Mando de los jtcores: PC Engine, 6 botones. "),
          ("PCEM", "jtcores controller: PC Engine multitap. ", "Mando de los jtcores: multitap de PC Engine. "),
          ("DB15F", "jtcores controller: DB15 Fast. ", "Mando de los jtcores: DB15 Fast. "),
          ("SNESS", "jtcores controller: SNES with A,B swapped with X,Y. ", "Mando de los jtcores: SNES con A,B cruzados con X,Y. "),
          ("PSX", "jtcores controller: PlayStation. ", "Mando de los jtcores: PlayStation. ")]
    for n, (key, en, es) in enumerate(js):
        if n == 0:
            h[("JT", 10)] = [("explain", en, es), jt_sw]
            continue
        pos = ab("B" if key == "PSX" else "A")
        pages = [("explain", en + pos[0], es + pos[1])]
        if key == "PSX":
            pages.append(("idea", "PlayStation needs a recent jtcore: support arrived in jtframe in October 2025.",
                          "PlayStation necesita un jtcore reciente: el soporte llegó a jtframe en octubre de 2025."))
        pages.append(jt_sw)
        h[("JT", 10 + n)] = pages
    assert len(jv) + 1 == len(JT_VIDEO) and len(js) == len(JT_SNAC)

    # --------------------------------------------- prueba de la GunCon (SELECT largo)
    # Los datos son los del README (tabla de controles de la prueba).  Con Jr. abierto,
    # A, B, X, Y, SELECT y START cierran el globo y no llegan a la prueba; arriba y abajo
    # siguen ajustando las lineas de VSync.
    h[("GUN", 0)] = [
        ("aim", "The trigger marks a shot (8 marks). The gun's A button calibrates: shoot the centre of the target.",
         "El gatillo marca un disparo (8 marcas). El botón A de la pistola calibra: dispara al centro de la diana."),
        ("explain", "The gun's B button clears marks and statistics. On the pad, up and down change the VSync lines while I am here.",
         "El botón B de la pistola borra marcas y estadísticas. En el mando, arriba y abajo cambian las líneas de VSync mientras yo esté aquí."),
        ("point", "Close me with B to use the rest: X is NTSC/PAL, Y the link sync, SELECT clears the calibration, B leaves.",
         "Ciérrame con B para usar el resto: X es NTSC/PAL, Y el sincronismo del puerto link, SELECT borra la calibración, B sale."),
        ("wink", "Bored of marks? Try shooting me. Go on, I dare you!",
         "¿Aburrido de las marcas? Prueba a dispararme. ¡Venga, a que no te atreves!")]
    # le das con el gatillo
    h[("HIT", 0)] = [("surprised", "Don't shoot me!", "¡No me dispares!")]
    return h


if __name__ == "__main__":
    h = build()
    print(len(h), "opciones,", sum(len(v) for v in h.values()), "paginas")
