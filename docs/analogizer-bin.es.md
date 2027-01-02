# Formato de `analogizer.bin`

[English](analogizer-bin.md) · **Español**

`/Assets/analogizer/common/analogizer.bin` es el archivo donde se guardan los ajustes de Analogizer para todos los cores que
los leen. Son 4 bytes: una palabra de 32 bits, con el byte menos significativo primero. Esta página es la referencia para las
herramientas que lo escriben y los cores que lo leen. [`analogizer-bin-vectors.json`](analogizer-bin-vectors.json) trae más de
cien ejemplos (campos, bytes y lo que debe salir) para probarlos.

## Campos

| Bits | Campo | Valores | Desde |
|---|---|---|---|
| 4:0 | Mando SNAC | ver la [lista](#mandos-snac) | |
| 5 | Analogizer activado | 0 no, 1 sí | |
| 9:6 | Asignación de mandos | 0 puerto 1 a P1 · 1 puerto 1 a P2 · 2 puertos 1,2 a P1,P2 · 3 puertos 1,2 a P2,P1 · 4 puertos 1,2 a P3,P4 · 5 puertos 1-4 a P1-P4 | |
| 13:10 | Salida de vídeo | 0 RGBS · 1 RGsB · 2 YPbPr · 3 Y/C NTSC · 4 Y/C PAL · 5-8 scandoubler con scanlines del 0, 25, 50 y 75 % · 9 scandoubler HQ2x | |
| 14 | Apagar la pantalla de la Pocket | 0 no, 1 sí | |
| 15 | OSD en Analogizer | 0 no, 1 sí | |
| 18:16 | Región | 0 auto, si no NTSC · 1 auto, si no PAL · 2 auto, si no otra · 3 NTSC · 4 PAL · 5 otra | |
| 19 | Reservado | | |
| 21:20 | Líneas | 0 nativas · 1 480i/576i · 2 480p/576p | Toolbox 1.1.0 |
| 23:22 | Giro | 0 ninguno · 1 90° a la derecha · 2 90° a la izquierda | Toolbox 1.1.0 |
| 25:24 | Frecuencia de refresco | 0 Auto · 1 original · 2 estándar de la tele | Toolbox 1.2.0 |
| 31:26 | Reservado | | |

## Reglas para las herramientas

- Con Analogizer desactivado, el archivo son cuatro ceros. Sin mando SNAC, la asignación es 0.
- **Parte del archivo que haya y conserva los bits reservados como estén.** Una herramienta que los escriba a 0 borra, sin
  avisar, lo que puso otra más nueva.
- Las líneas y el giro conservan su valor aunque no se apliquen a la salida de vídeo: los cores saben cuándo ignorarlos.
- El valor 3 de líneas, giro y frecuencia está reservado. Se lee como 0.
- **El archivo mide exactamente 4 bytes y no debe crecer.** Muchos cores publicados solo miran los cuatro bits bajos de la
  dirección y tomarían la palabra de 0x10, 0x20... por la configuración, el core de PlayStation apaga Analogizer si no mide
  4, y otros guardan ajustes del menú en +4, +8 y +10h. Los datos nuevos van en un archivo aparte.

## Reglas para los cores

Todo a 0 en los bits 31:19 es un archivo anterior a estas opciones, y tiene que funcionar.

**Las líneas** se aplican a los vídeos 0, 1 y 2. A 50 Hz, 480i significa 576i y 480p significa 576p. 480p y 576p son 31 kHz y
pueden dañar un CRT que solo admita 15 kHz.

**El giro** necesita 480i o 480p. Con líneas nativas se ignora.

**La frecuencia de refresco** se toma al arrancar el core:

| | Líneas nativas | 480i o 480p |
|---|---|---|
| Auto, RGBS y RGsB | original | estándar |
| Auto, YPbPr | **estándar** | **estándar** |
| Auto, Y/C y scandoubler | original | (no existe) |
| Original | original | original |
| Estándar | estándar | estándar |

- La estándar son 60000/1001 Hz (59,94), o 50 Hz si el juego va con tiempos PAL. El core llega a ella cambiando su reloj de
  vídeo o el máster, con el juego en reset.
- Es para juegos que estén cerca: **desde 57 hasta menos de 62 Hz**. Un juego fuera de ese margen se queda en su frecuencia
  original, salvo que el core pueda convertirla repitiendo o saltando cuadros.
- Un core que no llegue a la frecuencia exacta, o que sacrifique algo por ella (velocidad, tono, un cuadro de retardo,
  compatibilidad con algunas teles), lo dice en su documentación.
- Con Analogizer desactivado, la frecuencia es siempre la original.

Con líneas nativas la frecuencia es exacta, pero 240p nunca fue un estándar de emisión: son 262 líneas en vez de 262,5.
Algunas teles modernas no lo aceptan por YPbPr sea cual sea la frecuencia. Lo que esperan es 480i.

## Mandos SNAC

| Código | Mando | Código | Mando |
|---|---|---|---|
| 0x00 | Ninguno | 0x0C | Teclado y ratón PS/2, NES |
| 0x01 | DB15 | 0x0D | Teclado y ratón PS/2, SNES |
| 0x02 | NES | 0x0E | Teclado y ratón PS/2, DB15 |
| 0x03 | SNES | 0x0F | Teclado y ratón PS/2 |
| 0x04 | PC Engine, 2 botones | 0x11 | PlayStation digital |
| 0x05 | PC Engine, 6 botones | 0x13 | PlayStation analógico |
| 0x06 | Multitap de PC Engine | 0x14 | JVS |
| 0x09 | DB15 rápido | 0x15 | Nintendo 64 |
| 0x0B | SNES, A/B y X/Y cambiados | | |
