#pragma once
#include <stdint.h>
// Efectos. En MOVE y PLUG, los bits 8 en adelante dicen la altura: la posicion en la lista, el paso del asistente
enum { SFX_POWER, SFX_MOVE, SFX_ENTER, SFX_BACK, SFX_TAB, SFX_TYPE, SFX_ERASE, SFX_SWITCH, SFX_LOCK, SFX_PLUG, SFX_ERROR, SFX_SAVE, SFX_DELETE, NSFX };
enum { SAY_HELLO, SAY_SAVED, SAY_NO };
void sound_init(void);
void sound_frame(void);              // una vez por cuadro (60 Hz)
void sfx(unsigned n);
void say(unsigned n);                // la voz de Jr.
void tone_side(int side);            // prueba: 0 izquierda, 1 derecha
extern uint8_t meter[12];            // nivel de cada canal para la pantalla: 8 FM, golpes, aire, maquina, voz
