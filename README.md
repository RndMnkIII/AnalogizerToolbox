# Analogizer Configurator (core openFPGA para Analogue Pocket)

Crea y modifica `/Assets/analogizer/common/analogizer.bin` desde la propia Pocket,
sin utilidades externas, y permite probar los mandos y la salida de vídeo.
Sin CPU: todo es SystemVerilog.

## Compilar y empaquetar

1. Abre `src/fpga/ap_core.qpf` en Quartus y compila. Sale
   `src/fpga/output_files/ap_core.rbf`.
2. Empaqueta: `pack.bat` (Windows) o `bash pack.sh` (Linux). Invierte los bits del
   `.rbf` y genera la carpeta `release/` y un `.zip`.
3. Copia el contenido de `release/` a la raíz de la SD.
4. En la Pocket: categoría **Utility**, plataforma **Analogizer Config**.

## Uso

Al arrancar se ve una pantalla de bienvenida (2,5 s; cualquier botón la salta).

| Botón | Acción |
|---|---|
| Izquierda/Derecha, L, R | Cambiar de pestaña |
| Arriba/Abajo | Mover el cursor |
| A | Marcar la opción (o conmutar ON/OFF) |
| **START** | **Grabar los cambios** |
| Analogue → Quit | Salir |

Pestañas: **VIDEO, SNAC, MAP** (qué puerto SNAC va a cada jugador), **REGION,
SETUP, PADS** (probar mandos) y **CRT** (probar vídeo).

**No se graba nada hasta pulsar START.** Si hay cambios sin grabar, abajo aparece
una banda ámbar `NOT SAVED: PRESS START`. Tras grabar se muestra
`SAVED OK - YOU CAN QUIT`. A la derecha se ven los 4 bytes que se graban.

La opción en la que estás aparece sobre una barra ámbar; al cambiar de pestaña,
y al arrancar, está en la primera.

## Interruptores del adaptador

El core muestra un aviso cuando hay que moverlos.

| Mando SNAC | Interruptor A/B |
|---|---|
| DB15, NES, SNES, PC Engine, multitap y modos PS/2 | A |
| PlayStation digital y analógico | B |
| Nintendo 64 | A (**suposición mía**, no figura en documentación oficial) |
| JVS | consulta la documentación del adaptador |

**SOG**: ON solo para RGsB y YPbPr; OFF para el resto.

## Probar mandos (PADS)

1. Con un mando SNAC elegido, pulsa A: el aviso pide desenchufar todo y colocar el
   A/B. Pulsa A y conecta el mando.
2. Se ven los cuatro jugadores, de dónde viene cada uno, los botones pulsados y
   los sticks. Con N64 se indica además qué puertos (1 a 4) responden.
3. Para salir: **SELECT + izquierda/derecha**. Con SNAC activo pide desenchufar el
   mando antes de desactivarlo.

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

- **TV output** es la frecuencia a la que sale el configurador por el Analogizer.
  En Auto va a 60 Hz, salvo con Y/C PAL, que va a 50 Hz (PAL 288p). Con Y/C NTSC
  y con los modos de 31 kHz va siempre a 60 Hz.
- Lo que cambias con los botones en la prueba de la pistola se ve también en el
  menú. **Sin comprobar en la consola:** que la Pocket lo guarde si no llegas a
  abrir el menú antes de salir.
- Con el menú abierto, el configurador ignora los botones.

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

## Probar vídeo (CRT)

| Botón | Acción |
|---|---|
| A | Probar el modo del cursor / confirmarlo |
| X | Cambiar la temporización |
| B | Cartas a pantalla completa (L/R cambia de carta, Y oculta el rótulo) |
| Y | Marcar en el fichero el modo que se está viendo |

Sin confirmar, cada cambio se deshace solo a los 10 s. Los modos de 31 kHz y los
que cambian el SOG piden una segunda pulsación de A. **31 kHz puede dañar un CRT
de solo 15 kHz.** Al salir de la pestaña vuelve la salida de arranque.

| Temporización | H | V | Sincronismo compuesto |
|---|---|---|---|
| CORE 240p (la del menú) | 15,71 kHz | 59,95 Hz | simple |
| NTSC 240p / 480i | 15,75 kHz | 60,11 / 59,99 Hz | con igualación y sierra |
| PAL 288p / 576i | 15,63 kHz | 50,08 / 50,00 Hz | con igualación y sierra |

Con scandoubler no hay entrelazado. Para comprobar YPbPr: selecciónalo, pon SOG en
ON, pulsa X hasta NTSC o PAL y usa las barras y la rejilla (el recuadro central
de rayas alternas sirve para ver el entrelazado).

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

Mismas reglas que la herramienta oficial: con Analogizer desactivado se graban
cuatro ceros; con SNAC en `None` la asignación es 0.

## Avisos de compatibilidad

- **N64 (0x15):** el módulo Analogizer de los repositorios que he revisado no
  implementa N64. Un core sin soporte que use `conf_AB = (tipo >= 16)` (como el
  de Xain'd Sleena) tratará 0x15 como configuración B y pondrá el **pin 31 del
  cartucho como salida**. No conectes mandos N64 con un core que no los soporte.
- **Scanlines 75 % y HQ2x (tipos 8 y 9):** el repositorio oficial `Analogizer`
  (commit f76fa6c) los trata como RGBS y RGsB. Xain'd Sleena los trata como
  scandoubler. Lo que salga depende de cada core.
- **31 kHz:** en simulación, el scandoubler del módulo deja negras las 2 últimas
  columnas de las 320.

## Comportamiento del configurador

- Su salida analógica usa la configuración con la que arrancó (salvo en CRT). Un
  modo marcado en VIDEO se aplica la próxima vez que se abre. Sin fichero, la
  salida analógica está apagada hasta que pruebes un modo en CRT.
- El menú va a 60 Hz. Si lo guardado es Y/C PAL, el menú sale como PAL60.
- No apaga la pantalla de la Pocket aunque se marque esa opción.
- El SNAC solo se activa en la pestaña PADS (y en la prueba de la GunCon).

## Estructura

```
src/fpga/core/core_top.v              interfaz APF, bridge, mandos y salidas
src/fpga/core/cfgtool/cfg_file.sv     carga y guardado (comandos 0192 y 0184)
src/fpga/core/cfgtool/menu_ctrl.sv    estado del menu, avisos y pruebas
src/fpga/core/cfgtool/ui_view.sv      dibujo de las pantallas
src/fpga/core/cfgtool/ui_top.sv       union de menu, vista y temporizacion
src/fpga/core/cfgtool/video_timing.sv 240p, NTSC y PAL
src/fpga/core/cfgtool/test_pattern.sv cartas
src/fpga/core/cfgtool/splash_layer.sv pantalla de bienvenida
src/fpga/core/cfgtool/gun_test.sv     prueba de la GunCon
src/fpga/core/cfgtool/opt_regs.sv     ajustes del menu de la Pocket (interact.json)
src/fpga/analogizer/guncon_sio.sv     sondeo de la GunCon (SIO de PSX)
src/fpga/core/cfgtool/ui_pkg.sv, data/  generados por tools/gen_ui.py
src/fpga/core/n64/                    lectura de 4 mandos N64 (Joybus)
src/fpga/analogizer/                  modulo Analogizer (ver abajo)
tools/gen_ui.py, font8.py             pantallas, caracteres y colores (Pillow)
tools/gen_art.py                      plataforma, icono y bienvenida (cairocffi)
tools/logo_shape.py                   simbolo de Analogizer, comun a los dos generadores
tools/fonts/                          Space Grotesk (licencia OFL)
dist/                                 JSON e imagenes del core
sim/ui/run_ui.sh                      prueba de la interfaz y los timings
sim/run.sh                            simulacion del core completo
sim/mouse/run.sh                      prueba del raton PS/2 con el modulo SNAC real
sim/gun/run.sh                        prueba de la GunCon con un modelo de pistola
```

Las imágenes de la Pocket son en escala de grises: ahí no puede haber color.

## Módulo Analogizer usado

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

## Verificación

Todo en simulación, con Verilator 5:

- **Interfaz y timings** (`sim/ui/run_ui.sh`): 121 comprobaciones sin fallos.
- **Core completo** (`sim/run.sh`): 1922 comprobaciones sin fallos, con el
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

**No está compilado en Quartus ni probado en una Pocket, en un CRT ni con mandos.**
