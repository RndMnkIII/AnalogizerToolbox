# Analogizer Toolbox (core openFPGA para Analogue Pocket)

[English](README.md) · **Español**

<p align="center"><img src="docs/img/banner.png" width="521" alt="Banner de Analogizer Toolbox"></p>

Es la compañera para la Pocket de la app de escritorio
[Analogizer Configurator](https://github.com/RndMnkIII/AnalogizerConfigurator):
los mismos ajustes, sin necesidad de ordenador.

Configura Analogizer desde la propia Pocket, sin utilidades externas, y permite
probar los mandos y la salida de vídeo. Maneja dos archivos de configuración,
cada uno con sus propios ajustes. Sin CPU: todo es SystemVerilog.

| Archivo | Quién lo lee |
|---|---|
| `/Assets/analogizer/common/analogizer.bin` | los cores compatibles con Analogizer |
| `/Assets/jtpatreon/common/crtcfg.bin` | los cores de Jotego (jtcores) |

Contenido:
[instalación](#instalación) ·
[instrucciones de uso](#instrucciones-de-uso) ·
[jtcores](#cores-de-jotego-jtcores) ·
[probar mandos](#probar-mandos-pads) ·
[probar vídeo](#probar-vídeo-crt) ·
[pistola G-Con45](#probar-la-pistola-g-con45-guncon) ·
[Analogizer Jr.](#analogizer-jr-asistente-de-ayuda) ·
[novedades](#novedades) ·
[problemas frecuentes](#problemas-frecuentes) ·
[para desarrolladores](#para-desarrolladores) ·
[agradecimientos](#agradecimientos)

## Instalación

1. Descarga `RndMnkIII.AnalogizerToolbox.zip` de la
   [última release](https://github.com/RndMnkIII/AnalogizerToolbox/releases/latest) y descomprímelo
   (o genera tú la carpeta `release/`: mira
   [compilar y empaquetar](#compilar-y-empaquetar)).
2. Copia su contenido (`Assets`, `Cores`, `Platforms`) a la raíz de la SD.
   Comprueba que quedan las carpetas `/Assets/analogizer/common/` y
   `/Assets/jtpatreon/common/`: ahí se graban los archivos. Si copias a mano y no
   existen, créalas. (El zip lleva un texto pequeño en cada una para que cualquier descompresor las cree.)
   **Combina las carpetas, no las reemplaces** (Finder de macOS
   las reemplaza si no se le indica otra cosa): en `jtpatreon` hay archivos de
   los jtcores.
3. En la Pocket: categoría **Utility**, plataforma **Analogizer Toolbox**.

Si ya tenías un `analogizer.bin` o un `crtcfg.bin` (por ejemplo, creados con las
herramientas oficiales), no hace falta borrarlos: el core los lee y parte de
ellos.

## Instrucciones de uso

Lo normal son cuatro pasos:

1. Abre el core y mira qué hay guardado.
2. Elige las opciones en las pestañas. Los jtcores tienen la suya (**JT**),
   independiente de las demás.
3. Pulsa **START** para grabar lo que hayas cambiado.
4. Sal con **Analogue → Quit**.

### 1. Al arrancar: lo que hay guardado

Tras la pantalla de bienvenida (2,5 s; cualquier botón la salta) aparece un
resumen de `analogizer.bin` tal como está en la tarjeta:

| Línea | Qué indica |
|---|---|
| `Analogizer` | `ENABLED`, o `DISABLED (not used)` si el archivo lo desactiva |
| `Video` | Salida de vídeo guardada |
| `Picture` | Líneas en la tele (nativo, 480i/576i o 480p/576p), el giro si lo hay y la frecuencia de refresco (`AUTO`, `ORIG` o `TV STD`) |
| `SOG switch` | Posición en la que debe estar el interruptor SOG del adaptador |
| `SNAC` | Tipo de mando SNAC |
| `A/B switch` | Posición del interruptor A/B para ese mando |
| `Players` | Qué puerto SNAC va a cada jugador (`-` sin mando SNAC) |
| `Region` | Región para los cores que la usan |
| `Pocket LCD` | Pantalla de la Pocket encendida (`ON`) o apagada |
| `Core OSD` | OSD del core también en la salida Analogizer |
| `File bytes` | Los 4 bytes del archivo, en hexadecimal |
| `JTCORES` | Vídeo, SNAC y bytes de `crtcfg.bin`, o `Not found` si no existe |

Si `analogizer.bin` no existe se ve `analogizer.bin NOT FOUND` y los pasos para
crearlo. **No se escribe nada en la tarjeta hasta que pulses START en
el menú.**

Pulsa cualquier botón para entrar en el menú. Desde cualquier pestaña,
**SELECT** vuelve al resumen. El resumen enseña siempre lo de la tarjeta, no lo
que estás editando: si tienes cambios pendientes, lo avisa abajo.

### 2. Elegir las opciones

| Botón | Acción |
|---|---|
| Izquierda/Derecha, L, R | Cambiar de pestaña |
| Arriba/Abajo | Mover el cursor |
| A | Marcar la opción (en SETUP, conmutar ON/OFF o pasar al valor siguiente) |
| SELECT | Ver lo que hay guardado (mantenido ~1 s: [Jr. explica la opción](#analogizer-jr-asistente-de-ayuda)) |
| **START** | **Grabar los cambios** |
| Analogue → Quit | Salir |

La opción en la que estás aparece sobre una barra ámbar; la marcada lleva el
círculo relleno. Mover el cursor no cambia nada: hay que pulsar A.

| Pestaña | Qué se elige |
|---|---|
| **VIDEO** | RGBS, RGsB, YPbPr, Y/C NTSC, Y/C PAL o scandoubler (0, 25, 50, 75 % y HQ2x, a 31 kHz) |
| **SNAC** | Mando del puerto SNAC: ninguno, DB15, NES, SNES, PC Engine (2 y 6 botones, multitap), DB15 Fast, SNES con A/B↔X/Y, teclado y ratón PS/2 (cuatro combinaciones), PlayStation digital o analógico, placa JVS o Nintendo 64 |
| **MAP** | Qué puerto SNAC recibe cada jugador (P1 a P4) |
| **REG** | Región: autodetectar (con NTSC, PAL u otra si no se puede) o forzar una |
| **SETUP** | Activar Analogizer, mantener encendida la pantalla de la Pocket, OSD del core en Analogizer y la [imagen en la tele](#imagen-en-la-tele): líneas, frecuencia de refresco y giro |
| **PADS** | [Probar mandos](#probar-mandos-pads) (no cambia el archivo) |
| **CRT** | [Probar modos de vídeo](#probar-vídeo-crt) (solo cambia el archivo si pulsas Y y luego START) |
| **JT** | Ajustes propios de los [jtcores](#cores-de-jotego-jtcores) (`crtcfg.bin`) |

<a id="imagen-en-la-tele"></a>
**Picture on TV**, en SETUP, es para los cores que lo admiten:

| Opción | Valores | Necesita |
|---|---|---|
| Lines on TV | `NATIVE`, `480i/576i`, `480p/576p` | RGBS, RGsB o YPbPr |
| Refresh rate | `AUTO`, `ORIGINAL`, `TV STANDARD` (59,94 Hz, 50 Hz en PAL) | |
| Turn picture | `OFF`, `90 CW`, `90 CCW` (pone de pie los juegos verticales) | 480 líneas |

- `AUTO` enseña lo que elige: la estándar de la tele con YPbPr y con 480 líneas, y la original del juego con lo demás. Los
  monitores RGB y los CRT suelen admitir frecuencias raras; una tele por YPbPr, muchas veces no.
- Lo que no se aplica a la salida de vídeo elegida sale en gris, con el motivo, y A no lo cambia.
- `RESULT` resume la señal. Debajo sale un aviso si es de 31 kHz, si la tele puede no aceptar la frecuencia o si los juegos
  pueden ir algo más rápidos.
- Los cores toman la frecuencia al arrancar.

### 3. Grabar

Si hay cambios sin grabar, abajo aparece una banda ámbar
`NOT SAVED: PRESS START`. Pulsa **START** y espera a `SAVED OK - YOU CAN QUIT`.

START solo escribe lo necesario:

- El archivo cuyos ajustes hayas cambiado. Si has cambiado los dos, graba los
  dos: primero `analogizer.bin` y después `crtcfg.bin`.
- Además, el de la pestaña en la que estás si todavía no existe: en **JT** es
  `crtcfg.bin`; en las demás, `analogizer.bin`.
- Si no hay nada pendiente, vuelve a grabar el de la pestaña en la que estás.

A la derecha de esa línea se ven los 4 bytes de `analogizer.bin` (en la pestaña
JT, los de `crtcfg.bin`).

Si desactivas **Enable Analogizer**, `analogizer.bin` se graba como cuatro ceros y
el resto de sus opciones no se guardan. `crtcfg.bin` no cambia: para los jtcores
se usa `Video off` en la pestaña JT.

### 4. Salir y usar los otros cores

Sal con **Analogue → Quit**. Los cores compatibles leen su archivo al arrancar. Antes de encender el CRT o conectar mandos, deja los
interruptores del adaptador como indica el resumen.

### Interruptores del adaptador

El core muestra un aviso cuando hay que moverlos.

| Mando SNAC | Interruptor A/B |
|---|---|
| DB15, NES, SNES, PC Engine, multitap y modos PS/2 | A |
| PlayStation digital y analógico | B |
| Nintendo 64 | A (**suposición mía**, no figura en documentación oficial) |
| JVS | consulta la documentación del adaptador |

**SOG**: ON solo para RGsB y YPbPr; OFF para el resto.

Si el modo que eliges en **VIDEO** o **JT** obliga a mover el interruptor SOG o a
pasar entre 15 y 31 kHz, sale una ventana que lo recuerda.

**Desenchufa los mandos antes de cambiar de tipo SNAC** y conecta el nuevo
después de ajustar el interruptor A/B.

## Cores de Jotego (jtcores)

Los jtcores no leen `analogizer.bin`: usan `crtcfg.bin`, con otro formato y con
menos opciones. La pestaña **JT** tiene sus propios ajustes, que **no dependen de
los de las otras pestañas**:

| Columna | Opciones |
|---|---|
| VIDEO | RGBS, RGsB, YPbPr, Y/C NTSC, Y/C PAL, scandoubler 0, 25, 50 o 75 %, `Video off` |
| SNAC | ninguno, DB15, NES, SNES, PC Engine (2 y 6 botones, multitap), DB15 Fast, SNES swap, PlayStation |

Debajo de las dos columnas aparecen la ruta del archivo en la tarjeta SD
(`/Assets/jtpatreon/common/crtcfg.bin`) y, en la fila `SWITCHES`, las posiciones
de SOG y A/B que necesita lo que has elegido.

- Cambiar algo en VIDEO o SNAC no cambia nada en JT, ni al revés.
- Sin `crtcfg.bin`, la pestaña empieza en RGBS y sin SNAC, y el archivo no se
  crea hasta que grabes desde ella o cambies algo en ella.
- Un `crtcfg.bin` que ya tuvieras se muestra tal cual. Un código de PlayStation
  analógico aparece como `PlayStation` (los jtcores no usan los sticks).
- Si el archivo tiene un valor que Toolbox no conoce, se muestra RGBS o
  sin SNAC, y solo se sustituye si grabas desde la pestaña JT.
- No hay HQ2x, PS/2, JVS, Nintendo 64, región, asignación de jugadores, apagado
  del LCD ni OSD. El primer mando que se pulsa es el jugador 1.
- El adaptador es el mismo para todos los cores: antes de arrancar un jtcore, pon
  los interruptores como indica esta pestaña y conecta el mando que corresponda.
  Si en la pestaña SNAC tienes teclado o ratón PS/2, o mandos de N64, JT pide
  además que los desenchufes.
- PlayStation necesita un jtcore reciente: el soporte entró en jtframe en octubre
  de 2025.

## Probar mandos (PADS)

1. Con un mando SNAC elegido, pulsa A: el aviso pide desenchufar todo y colocar el
   A/B. Pulsa A y conecta el mando.
2. Se ven los cuatro jugadores, de dónde viene cada uno, los botones pulsados y
   los sticks. Con N64 se indica además qué puertos (1 a 4) responden.
3. Para salir: **SELECT + izquierda/derecha**. Con SNAC activo pide desenchufar el
   mando antes de desactivarlo.

Sin mando SNAC, la misma pantalla sirve para los mandos de la Pocket y del Dock.

### Teclado y ratón PS/2

Con los tipos SNAC **PS/2 kbd+mouse** (0x0C a 0x0F) hace falta el adaptador PS/2
(`hardware/PS2_Keyboard_and_Mouse_SNAC_Adapter` del repositorio `Analogizer`) y
el interruptor A/B en **A**. Durante la prueba, la fila inferior muestra:

- `KEY`: el último código de tecla recibido (hexadecimal).
- `MOUSE`: recorrido acumulado en X e Y, rueda (de −128 a +127) y botones L, M y
  R. El botón derecho pone los contadores a cero. `MOUSE --` indica que no se ha
  detectado ratón; se puede enchufar en cualquier momento.

| Señal | Pin del cartucho |
|---|---|
| KCLK / KDAT | pin30 / bank0[7] |
| MCLK / MDAT | pin31 / bank0[5] |
| Dato del mando (tipos 0x0C a 0x0E) | bank0[4] |

## Probar vídeo (CRT)

| Botón | Acción |
|---|---|
| A | Probar el modo del cursor / confirmarlo |
| X | Cambiar la temporización |
| B | Cartas a pantalla completa (L/R cambia de carta, Y oculta el rótulo) |
| Y | Marcar en el menú el modo que se está viendo (se graba con START) |

Sin confirmar, cada cambio se deshace solo a los 10 s: si la pantalla se queda en
negro, espera. Si un modo obliga a mover el interruptor SOG o a pasar entre 15
y 31 kHz, antes sale la ventana **VIDEO MODE CHANGE** con lo que hay que
ajustar: A aplica el modo y B lo cancela. La ventana sale también cuando el
cambio se deshace (por tiempo o al salir de la pestaña). **31 kHz puede dañar un
CRT de solo 15 kHz.** Al salir de la pestaña vuelve la salida de arranque.

| Temporización | H | V | Sincronismo compuesto |
|---|---|---|---|
| CORE 240p (la del menú) | 15,71 kHz | 59,95 Hz | simple |
| NTSC 240p / 480i | 15,75 kHz | 60,11 / 59,99 Hz | con igualación y sierra |
| PAL 288p / 576i | 15,63 kHz | 50,08 / 50,00 Hz | con igualación y sierra |

Con scandoubler no hay entrelazado. Para comprobar YPbPr: selecciónalo, pon SOG en
ON, pulsa X hasta NTSC o PAL y usa las barras y la rejilla (el recuadro central
de rayas alternas sirve para ver el entrelazado).

### Prueba de sprites

La última opción de la lista CRT, **Sprite test: Jr.**, mueve copias de Analogizer
Jr. por la salida del Analogizer (la pantalla de la Pocket muestra los ajustes).
Usa el tipo de vídeo que ya está activo (RGBS, RGsB, YPbPr, Y/C o scandoubler; RGBS
si el Analogizer estaba apagado), así que no cambia el tipo, el interruptor SOG ni
la frecuencia: ponlos antes, por ejemplo con la prueba de vídeo. Si hay una prueba
de vídeo sin confirmar, al entrar en la de sprites se deshace.

| Botón | Acción |
|---|---|
| Izquierda / Derecha | Timing: NTSC 240p, NTSC 480i, PAL 288p, PAL 576i |
| Arriba / Abajo | Número de sprites, de 1 a 16 |
| A | Pausa |
| X | Fondo: rejilla con recuadro de entrelazado, barra móvil, negro |
| Y | Velocidad, de 1 a 3 píxeles por campo |
| B | Volver a la pestaña CRT |

Empieza en NTSC 240p (PAL 288p si la salida está a 50 Hz o es Y/C PAL). Son los
timings de la tecla X de la prueba de vídeo, sin CORE 240p. Con el scandoubler
(31 kHz) se saltan los entrelazados.

| Timing | H | V | Activo | Reloj de píxel |
|---|---|---|---|---|
| NTSC 240p / 480i | 15,75 kHz | 60,11 / 59,99 Hz | 320 x 240 / 480 | 6 MHz |
| PAL 288p / 576i | 15,63 kHz | 50,08 / 50,00 Hz | 320 x 288 / 576 | 6 MHz |

La imagen es la misma en los cuatro: en 240p y 288p cada línea se dibuja el doble
de alta, así que los sprites, el texto y la rejilla conservan su tamaño. El
recuadro de líneas alternas sirve para ver el entrelazado (en los progresivos solo
son rayas).

## Probar la pistola G-Con45 (GunCon)

Necesita:

- La pistola en el puerto SNAC con el adaptador PlayStation, A/B en **B**.
- El cable de sincronismo por el **puerto link**, el mismo montaje que con el core
  PlayStation de Analogizer (SO en colector abierto; el pull-up lo pone el
  adaptador).
- Un **CRT a 15 kHz**. No vale con LCD ni con los modos de 31 kHz.

En la pestaña SNAC elige **PSX**, ve a **PADS**, pulsa **Y** y acepta el aviso con
**A**. La pantalla pasa a fondo claro (la pistola necesita luz) con el estado, los
valores crudos de la pistola, la posición calculada en la imagen (320x240), un
punto de mira rojo, las marcas azules de los disparos y los extremos medidos.

| Control | Acción |
|---|---|
| Gatillo | Marcar el disparo (8 marcas) o cerrar la calibración |
| Botón A de la pistola, o A de la Pocket | Calibrar: dispara al centro de la diana |
| Botón B de la pistola | Borrar marcas y estadísticas |
| Arriba/Abajo | Líneas que se adelanta la imagen al VSYNC (0 a 12) |
| X | NTSC / PAL (fijado si la salida es Y/C); queda guardado como ajuste |
| Y | Sincronismo del puerto link: `HS XNOR VS` o `COMPOSITE` |
| SELECT | Borrar calibración y marcas |
| B | Salir (pide desenchufar la pistola) |

La salida de vídeo es la que ya estaba usando el core (o la marcada en VIDEO si
arrancó sin Analogizer). La calibración, el retraso, el sincronismo y NTSC/PAL se
conservan como ajustes del menú de la Pocket. `LIGHT` es el gris del fondo: bájalo
desde el menú para ver con cuánta luz deja de verlo la pistola en tu CRT.

Cosas a tener en cuenta:

- **NTSC:** cada lectura de la pistola tarda unos 0,47 ms y tiene que caber entre
  la última línea y el VSYNC. Por eso la imagen se adelanta 9 líneas, como en el
  core PlayStation. Por debajo de +7 la lectura se solapa con el vertical. En el
  CRT la imagen sube esas líneas y las de arriba pueden quedar ocultas.
- El separador de sincronismos y la cuenta de líneas del chip de la pistola no
  están documentados: el desplazamiento fijo se quita calibrando. En PAL con
  `COMPOSITE` puede haber 1 línea de diferencia.
- `HS XNOR VS` es la opción por defecto, la que usa el core PlayStation.
  `COMPOSITE` está para experimentar.

## Analogizer Jr. (asistente de ayuda)

Jr. es la mascota en pixel art de la guía de Analogizer, ahora dentro del core. Se
dibuja encima del menú, con un globo de texto para cada mensaje, en la pantalla de
la Pocket y en la salida analógica del Analogizer.

| Qué | Cómo |
|---|---|
| Conocerlo | Tras el resumen del arranque, un globo dice qué pulsar. Cualquier botón lo quita; si no haces nada se va solo a los 6 s de cerrar el resumen. Solo sale una vez cada vez que arranca el core |
| Ayuda de la opción bajo el cursor | **Mantén SELECT cerca de 1 segundo** en cualquier pestaña |
| Resumen (como antes) | Pulsa SELECT brevemente. Ahora se abre al soltar el botón |
| Con él abierto | Arriba/Abajo, Izquierda/Derecha, L y R siguen moviendo el cursor o la pestaña y el globo los sigue. **A** enseña el resto del texto, luego la página siguiente y lo cierra en la última. B, X, Y, START y SELECT lo cierran y no hacen nada más |
| Apagarlo | Menú de la Pocket: **Jr. assistant** en Off. Con Off, Toolbox se comporta exactamente como antes |
| Idioma | Menú de la Pocket: **Jr. language**, English o Spanish |
| Look navideño | Del **1 de diciembre al 6 de enero** lleva gorro de Papá Noel, con cejas y barba blancas. El core toma la fecha de la Pocket al arrancar, así que no hay nada que configurar. Si la Pocket no da fecha, se queda con su aspecto de siempre |

- No sale sobre la pantalla de bienvenida, un aviso, las cartas de ajuste ni la
  prueba de mandos. Sí sale en las pestañas y en la prueba de la GunCon.
- Los textos solo dicen lo que dicen este README y las pantallas. Donde algo es una
  suposición (por ejemplo, el interruptor A/B del adaptador de Nintendo 64), el
  texto lo dice.
- **Prueba de la GunCon:** mantén SELECT y Jr. explica los controles de la prueba.
  Dispárale con la pistola: pone cara de sorpresa y dice *¡No me dispares!* durante
  3 segundos. Cuenta como acierto si el disparo cae en su cuerpo (con 2 píxeles de
  margen). Si la pistola no ve luz porque apuntas a una parte oscura de su dibujo,
  se usa la última buena posición de las lecturas anteriores. Mientras está
  abierto, A, B, X, Y, START y SELECT del mando lo cierran en vez de actuar
  (Arriba/Abajo siguen cambiando las líneas de VSync); los botones de la pistola
  funcionan como siempre. **Sin probar con una pistola real.**

## Ajustes en el menú de la Pocket

En el menú del core de la Pocket hay estos ajustes (`interact.json`). No van en
`analogizer.bin`: los guarda la Pocket para este core.

| Ajuste | Valores | De fábrica |
|---|---|---|
| TV output | Auto, 60 Hz, 50 Hz | Auto |
| Gun test standard | As TV output, NTSC, PAL | As TV output |
| Gun link sync | HS XNOR VS, Composite | HS XNOR VS |
| Gun VSync NTSC / PAL | 0 a 12 líneas | 9 / 0 |
| Gun calibration X / Y | -128 a 128 píxeles | 0 |
| Gun screen light | 64 a 255 (gris del fondo de la prueba) | 204 |
| Gun: restore defaults | devuelve a fábrica todo lo de la pistola | |
| Jr. assistant | On, Off | On |
| Jr. language | English, Spanish | English |

- **TV output** es la frecuencia a la que sale Toolbox por el Analogizer.
  En Auto va a 60 Hz, salvo con Y/C PAL, que va a 50 Hz (PAL 288p). Con Y/C NTSC
  y con los modos de 31 kHz va siempre a 60 Hz.
- Lo que cambias con los botones en la prueba de la pistola se ve también en el
  menú. **Sin comprobar en la consola:** que la Pocket lo guarde si no llegas a
  abrir el menú antes de salir.
- Con el menú abierto, Toolbox ignora los botones.

## Novedades

**1.2.0**
- **Refresh rate** (Auto, original, estándar de la tele) en la pestaña SETUP, en los bits 24 y 25 de `analogizer.bin`.
- SETUP junta líneas, frecuencia y giro, pone en gris lo que no se aplica y enseña la señal resultante.
- Al grabar ya no se borran los bits de `analogizer.bin` que esta versión no conoce.
- El formato tiene su propia [referencia](docs/analogizer-bin.es.md), con ejemplos para otras herramientas y cores.

**1.1.0** (01/01/2027)
- **Lines on TV** (nativo, 480i/576i, 480p/576p) y **Turn picture** (90° CW o CCW) en la pestaña SETUP, guardados en
  los bits 20 a 23 de `analogizer.bin`. Solo los usan los cores que los implementan.

**1.0.6** (19/12/2026)
- La **prueba de sprites** ahora funciona con el tipo de vídeo activo (RGBS, RGsB, YPbPr, Y/C o scandoubler),
  no solo YPbPr, y usa los timings de la tecla X de la prueba de vídeo sin CORE 240p: **NTSC 240p, NTSC 480i,
  PAL 288p y PAL 576i**. Desaparecen los modos 480p/576p (31 kHz) y con ellos los avisos y la cuenta atrás
  de 10 s. La opción pasa a llamarse *Sprite test: Jr.*

**1.0.5** (16/12/2026)
- **Prueba de sprites** en la pestaña CRT: Analogizer Jr. rebotando en 480i, 576i, 480p y 576p por YPbPr.
- La compilación ya no falla por un hold de 0,045 ns en los sincronizadores de 48 a 6 MHz (ahora quedan
  fuera de la comprobación de hold, y el log lista las rutas que no cumplen).
- Jr. y su globo se comprueban también en la salida analógica en NTSC 240p, NTSC 480i, PAL 288p y PAL 576i.
  El core no cambia: ya se dibujaban bien en los cuatro.

**1.0.4** (16/12/2026)
- **Look navideño de Analogizer Jr.**: del 1 de diciembre al 6 de enero lleva gorro de Papá Noel,
  con cejas y barba blancas, en todas sus poses. La fecha la da la Pocket al arrancar el core.
  Para verlo fuera de temporada, cambia la fecha en los ajustes de la Pocket y arranca el core de nuevo.

**1.0.3** (15/12/2026)
- **Jr. assistant** viene en On por defecto: en la 1.0.2 podía arrancar en Off. El ajuste se guarda
  ahora al revés y es uno nuevo, así que si lo habías puesto en Off en la 1.0.2, vuelve a ponerlo.
- Las carpetas `Assets` vuelven a estar en el zip: cada una lleva un texto pequeño, porque
  algunos descompresores se saltan las carpetas vacías.
- Ahora se presenta como *Analogizer Jr.* (antes: solo *Jr.*).
- El README da el crédito a Juan Carlos Pastor por el diseño de Analogizer Jr.

**1.0.2** (15/12/2026)
- **Analogizer Jr.**, un asistente de ayuda dentro del core ([cómo funciona](#analogizer-jr-asistente-de-ayuda)):
  mantén SELECT cerca de 1 segundo en cualquier pestaña y te explica la opción bajo el
  cursor en un globo de texto; se presenta tras el resumen del arranque.
- En la prueba de la G-Con45 también se le puede llamar, y si le disparas dice *¡No me dispares!*
- Dos ajustes nuevos en el menú de la Pocket: **Jr. assistant** (On/Off, por defecto On) y
  **Jr. language** (English/Spanish, por defecto English). Con el asistente en Off, Toolbox
  se comporta como antes.
- SELECT corto abre el resumen al soltar el botón (antes lo abría al pulsarlo).
- La tipografía tiene los acentos del español y los signos ¿ ¡.

**1.0.1** (14/12/2026)
- Los avisos fijos de 31 kHz en VIDEO y CRT solo salen cuando hay un modo de 31 kHz
  resaltado, elegido o en salida.
- Sale una ventana **VIDEO MODE CHANGE** cuando un modo mueve el interruptor SOG o pasa de
  15 a 31 kHz o al revés. En CRT pregunta antes de aplicarlo y sustituye a la segunda
  pulsación de A; en VIDEO, JT, al agotarse el tiempo y al salir de la pestaña es un recordatorio.

**1.0.0**: primera versión.

## Problemas frecuentes

| Lo que ves | Qué pasa | Qué hacer |
|---|---|---|
| `analogizer.bin NOT FOUND` o `NO FILE: PRESS START` | Aún no existe el archivo | Elige las opciones y pulsa START |
| Cambié algo en VIDEO o SNAC y el jtcore sigue igual | Son archivos independientes | Cámbialo también en la pestaña JT |
| `NOT SAVED: PRESS START` | Hay cambios sin grabar | Pulsa START antes de salir |
| `ERROR n OPENING FILE` / `ERROR n WRITING FILE` | La Pocket ha devuelto el error `n` | Comprueba que existe `/Assets/analogizer/common/` y que la SD tiene sitio y se puede escribir; vuelve a pulsar START |
| `NO crtcfg.bin: START` | Aún no existe el archivo de los jtcores | Pulsa START en la pestaña JT |
| `ERROR n ON crtcfg.bin` | `crtcfg.bin` no se ha grabado (`analogizer.bin` sí, si también estaba pendiente) | Comprueba que existe `/Assets/jtpatreon/common/` y pulsa START otra vez |
| `NO REPLY FROM POCKET` | No ha contestado en 5 s | Pulsa START otra vez; si se repite, sal y abre el core de nuevo |
| `UNKNOWN (0x..)` en el resumen | El archivo tiene un valor que esta versión no conoce | Para sustituirlo, marca otra opción en su pestaña y graba |
| `DISABLED (not used)` | El archivo tiene Analogizer desactivado | SETUP → Enable Analogizer → START |
| Nada en el CRT al arrancar | La salida analógica usa lo guardado: sin archivo o desactivado, está apagada | Mira la pantalla de la Pocket y prueba un modo en CRT |
| Marqué otro modo de vídeo y la tele sigue igual | El modo marcado se aplica la próxima vez que se abre el core | Graba, sal y vuelve a entrar; o pruébalo en CRT |
| El mando SNAC no responde en PADS | Interruptor o conexión | Revisa el A/B, sal de la prueba, y repítela conectando el mando cuando lo pida |

## Comportamiento de Toolbox

- Su salida analógica usa la configuración con la que arrancó (salvo en CRT).
- El menú va a 60 Hz, o a 50 Hz según **TV output**.
- No apaga la pantalla de la Pocket aunque se marque esa opción.
- El SNAC solo se activa en la pestaña PADS (y en la prueba de la GunCon).

## Formato de `analogizer.bin`

4 bytes, little-endian:

| Bits | Campo |
|---|---|
| 4:0 | Mando SNAC (0x15 = N64) |
| 5 | Analogizer activado |
| 9:6 | Asignación de mandos |
| 13:10 | Salida de vídeo |
| 14 | Apagar la pantalla de la Pocket |
| 15 | OSD en Analogizer |
| 18:16 | Región |
| 19 | Reservado |
| 21:20 | Líneas: 0 nativo (240p/288p), 1 480i/576i, 2 480p/576p, 3 reservado |
| 23:22 | Giro: 0 sin giro, 1 90° a la derecha (CW), 2 90° a la izquierda (CCW), 3 reservado |
| 25:24 | Frecuencia de refresco: 0 Auto, 1 original, 2 estándar de la tele (59,94 Hz, 50 Hz en PAL), 3 reservado |
| 31:26 | Reservado |

La referencia completa, con las reglas para herramientas y cores, está en [docs/analogizer-bin.es.md](docs/analogizer-bin.es.md),
y hay [más de cien ejemplos](docs/analogizer-bin-vectors.json) para probar cualquier programa que lea o escriba el archivo.

Con Analogizer desactivado se graban cuatro ceros; con SNAC en `None` la asignación es 0. Los bits reservados se graban como
estuvieran en el archivo.

## Formato de `crtcfg.bin` (jtcores)

4 bytes, el primero es el más alto:

| Bits | Campo |
|---|---|
| 31 | Salida analógica activada |
| 30, 29, 28, 27 | Bypass, YPbPr, Y/C, PAL |
| 25, 23 | Sincronismo compuesto, SOG |
| 22:21, 20 | Scanlines, scandoubler |
| 16:12 | Mando SNAC (el bit 16 pone el adaptador en configuración B) |

Ejemplo: RGBS con mando SNES es `82 00 30 00`. Sacado del código de
[jtcores](https://github.com/jotego/jtcores) (`jtframe_pocket_base.sv`,
`bin/jtcrtcfg.py`) y contrastado con
[pocket-plugin-jotego-analogizer-config](https://github.com/mattpannella/pocket-plugin-jotego-analogizer-config).

## Avisos de compatibilidad

- **Teclado PS/2 y jtcores:** en configuración A, jtframe
  (`jtframe_analogizer.v`) usa siempre el pin 30 del cartucho como salida, y con
  el adaptador PS/2 esa línea es el reloj del teclado. **Desenchufa el teclado y
  el ratón PS/2 antes de abrir un jtcore.**
- **N64 y jtcores:** el código 0x15 no existe en jtframe, que lo tomaría como
  configuración B. Toolbox nunca lo escribe en `crtcfg.bin`; aun así,
  desenchufa los mandos N64 antes de abrir un jtcore.
- **N64 (0x15):** el módulo Analogizer de los repositorios que he revisado no
  implementa N64. Un core sin soporte que use `conf_AB = (tipo >= 16)` (como el
  de Xain'd Sleena) tratará 0x15 como configuración B y pondrá el **pin 31 del
  cartucho como salida**. No conectes mandos N64 con un core que no los soporte.
- **Scanlines 75 % y HQ2x (tipos 8 y 9):** el repositorio oficial `Analogizer`
  (commit f76fa6c) los trata como RGBS y RGsB. Xain'd Sleena los trata como
  scandoubler. Lo que salga depende de cada core.
- **31 kHz:** en simulación, el scandoubler del módulo deja negras las 2 últimas
  columnas de las 320.

## Para desarrolladores

### Compilar y empaquetar

1. Abre `src/fpga/ap_core.qpf` en Quartus y compila. Sale
   `src/fpga/output_files/ap_core.rbf`.
2. Empaqueta: `pack.bat` (Windows) o `bash pack.sh` (Linux). Invierte los bits del
   `.rbf` y genera la carpeta `release/` y un `.zip`.

### Compilar en GitHub

No hace falta Quartus en tu equipo: `.github/workflows/build.yml` compila y empaqueta el core
con Quartus en un contenedor Docker en cada subida a `main` (salvo cambios en ficheros `.md`),
en cada pull request o a mano desde la pestaña *Actions*. Descarga el artefacto
`AnalogizerToolbox-sd` de la ejecución; dentro está el `.zip` que se descomprime en la raíz de
la SD. Al subir una etiqueta como `v1.0.2` se publica además ese `.zip` como release. También lo hace una subida a `main` cuya
`version` de `core.json` aún no tiene release: crea `v<versión>` con las notas de
`.github/release-notes/<versión>.md`. Para sacar una versión: sube la versión, añade ese
fichero de notas y fusiona. La ejecución falla si no se cumplen los tiempos.

### Estructura

```
src/fpga/core/core_top.v              interfaz APF, bridge, mandos y salidas
src/fpga/core/cfgtool/cfg_file.sv     carga y guardado (comandos 0192 y 0184)
src/fpga/core/cfgtool/jt_pkg.sv       formato de crtcfg.bin
src/fpga/core/cfgtool/menu_ctrl.sv    estado del menu, resumen, avisos y pruebas
src/fpga/core/cfgtool/ui_view.sv      dibujo de las pantallas
src/fpga/core/cfgtool/ui_top.sv       union de menu, vista y temporizacion
src/fpga/core/cfgtool/video_timing.sv 240p, NTSC y PAL
src/fpga/core/cfgtool/test_pattern.sv cartas
src/fpga/core/cfgtool/sprite_test.sv  prueba de sprites: su propio video NTSC 240p/480i y PAL 288p/576i a 48 MHz
src/fpga/core/cfgtool/splash_layer.sv pantalla de bienvenida
src/fpga/core/cfgtool/gun_test.sv     prueba de la GunCon
src/fpga/core/cfgtool/opt_regs.sv     ajustes del menu de la Pocket (interact.json)
src/fpga/core/cfgtool/assist_top.sv   Analogizer Jr.: une los cuatro modulos siguientes
src/fpga/core/cfgtool/help_ctrl.sv    botones de Jr. (SELECT largo), mensaje, maquina de escribir, acierto de la GunCon
src/fpga/core/cfgtool/jr_anim.sv      fotograma y movimiento de Jr.
src/fpga/core/cfgtool/jr_layer.sv     capa de sprites (ventana de 40x48, baldosas de 4 bpp, dos looks)
src/fpga/core/cfgtool/xmas_date.sv    fecha de la Pocket -> look navideño (1 dic a 6 ene)
src/fpga/core/cfgtool/bubble_layer.sv globo de texto y su contenido
src/fpga/core/cfgtool/jr_pkg.sv, help_pkg.sv, data/  generados por tools/gen_jr.py y gen_help.py
src/fpga/analogizer/guncon_sio.sv     sondeo de la GunCon (SIO de PSX)
src/fpga/core/cfgtool/ui_pkg.sv, data/  generados por tools/gen_ui.py
src/fpga/core/n64/                    lectura de 4 mandos N64 (Joybus)
src/fpga/analogizer/                  modulo Analogizer (ver abajo)
tools/gen_ui.py, font8.py             pantallas, caracteres y colores (Pillow)
tools/gen_jr.py, tools/jr/            fotogramas de Jr., a partir del jr.js de la guia (mantener las dos copias iguales);
                                      make_wave_gif.py hace docs/img/jr_wave.gif
tools/gen_help.py, help_texts.py      textos de Jr., en ingles y espanol
tools/gen_art.py                      plataforma, icono y bienvenida (cairocffi)
tools/logo_shape.py                   simbolo de Analogizer, comun a los dos generadores
tools/fonts/                          Space Grotesk (licencia OFL)
dist/                                 JSON e imagenes del core
sim/ui/run_ui.sh                      prueba de la interfaz y los timings
sim/run.sh                            simulacion del core completo
sim/mouse/run.sh                      prueba del raton PS/2 con el modulo SNAC real
sim/gun/run.sh                        prueba de la GunCon con un modelo de pistola
sim/xmas/run.sh                       regla de la fecha del look navideño
sim/sprite/run_sprite.sh              prueba de sprites: timings y un cuadro de cada modo
```

Las imágenes de la Pocket son en escala de grises: ahí no puede haber color.

### Módulo Analogizer usado

Es la carpeta `src/fpga/analogizer` de `Analogizer_openFPGA-XaindSleena`
(commit 8b3421b), con estos cambios:

- En `openFPGA_Pocket_Analogizer.v`, las entradas `i_jb_*` (pines de datos como
  colector abierto, para N64) e `i_csync_ext*` (sincronismo compuesto de fuera,
  para NTSC y PAL). Con ambas a 0 se comporta como el original.
- `ps2_mouse.sv`, nuevo, instanciado en el módulo SNAC: inicializa el ratón,
  detecta la rueda y el enchufado en caliente, y abandona si no hay ratón para no
  dejar ocupado el bank0.
- `guncon_sio.sv`, nuevo, instanciado en el módulo SNAC: con `i_gun_ena` sustituye
  al controlador PSX en los mismos pines.
- Retirados los ficheros que no se usaban (`csync.v`, `sync_fix.v`, `uart_tx.v`,
  `scanlines.v`, `scandoubler.v`, `yc_out.sv`) y el código comentado.

La carpeta del repositorio oficial (commit f76fa6c) no compila: en `hq2x.sv` a
`hq2x_buf` le falta su `endmodule`.

Algunos módulos de terceros de esa carpeta son GPL: revisa las cabeceras antes de
publicar el repositorio.

### Verificación

Todo en simulación, con Verilator 5:

- **Interfaz y timings** (`sim/ui/run_ui.sh`): 594 comprobaciones sin fallos. Con
  Jr. apagado las pantallas son idénticas, píxel a píxel, a las de antes de
  tenerlo; con él encendido, el banco comprueba el sprite contra el modelo de
  baldosas, el globo, los botones (SELECT largo y corto, A, B, cursor), el idioma,
  el acierto de la GunCon y los ajustes del menú de la Pocket. Los dos looks de
  Jr. (normal y navideño) se comprueban píxel a píxel contra los datos de baldosas.
- **Fecha navideña** (`sim/xmas/run.sh`): 15 comprobaciones sin fallos: 30 nov no;
  1 dic, 24 dic, 1 ene y 6 ene sí; 7 ene no; sin fecha de la Pocket, no cambia.
- **Prueba de sprites** (`sim/sprite/run_sprite.sh`): 764 comprobaciones sin fallos:
  frecuencias de línea y campo, pulsos de sincronismo, porches, media línea entre
  campos (entrelazados), cuadros idénticos (progresivos), negro en el borrado,
  16 sprites y cambio de timing en marcha. **Compila con Quartus y cumple tiempos
  (compilación de la 1.0.6: setup +2,54 ns, hold +0,30 ns); aún no se ha probado en una pantalla.**
- **Core completo** (`sim/run.sh`): 2803 comprobaciones sin fallos, con el
  periférico de bridge y el `core_bridge_cmd` de la APF, un anfitrión simulado y
  modelos de mando N64. El PLL, la tabla de datos y el módulo SNAC son sustitutos.
- **Ratón PS/2** (`sim/mouse/run.sh`): 126 comprobaciones sin fallos, con el
  módulo SNAC real y un modelo de ratón (el teclado es un sustituto).
- **GunCon** (`sim/gun/run.sh`): 132 comprobaciones sin fallos, con la interfaz,
  el módulo SNAC real y un modelo de pistola que mide el haz a partir del
  sincronismo del puerto link: el punto de mira cae donde apunta (±1 px). El
  modelo es una idealización; **falta probar con la pistola de verdad**.
- **Salida analógica** con el módulo Analogizer real (sin SNAC), leyendo los pines
  con la pantalla del menú: RGBS y RGsB idénticos píxel a píxel; YPbPr y Y/C con
  la luminancia correcta (el color no se ha medido); scandoubler y HQ2x a 31,4 kHz.

- **jtcores**: los dos archivos se guardan, por separado y juntos, y se vuelven a
  leer en la simulación del core, y los bytes de `crtcfg.bin` coinciden con los de las herramientas que
  ya existen. **No se ha probado con ningún jtcore.** Tampoco está confirmado en
  una Pocket que dejar `jtpatreon` como plataforma del core funcione como dice la
  documentación, ni si la Pocket crea las carpetas que falten.

**La versión 1.0.4 compila con Quartus Prime Lite 21.1 y cumple tiempos (GitHub Actions). Las pruebas en
hardware siguen en curso.**

## Agradecimientos

<p align="center"><img src="docs/img/jr_wave.gif" width="144" alt="Analogizer Jr. saludando"></p>

**Analogizer Jr.**, la mascota y asistente de ayuda, es un personaje diseñado por Juan Carlos Pastor
([@Denymetanol](https://github.com/Denymetanol)). ¡Gracias!

## Licencia

GPL-3.0, ver [LICENSE](LICENSE). Algunos ficheros vienen de otros proyectos y conservan su
propia licencia, indicada en su cabecera. La fuente Space Grotesk va bajo la SIL Open Font
License ([tools/fonts/OFL.txt](tools/fonts/OFL.txt)).
