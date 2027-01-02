#pragma once
#include <stdint.h>
enum { SFX_MOVE, SFX_KEY, SFX_BACK };
enum { SAY_HELLO, SAY_SAVED, SAY_NO };
void sound_init(void);
void sound_frame(void);              // una vez por cuadro (60 Hz)
void song_play(int on);
int  song_on(void);
void tune_ok(void);                  // cuatro campanas, sin parar la cancion
void sfx(unsigned n);
void say(unsigned n);                // la voz de Jr.; mientras habla, la musica baja
void tone_side(int side);            // prueba: 0 izquierda, 1 derecha
extern uint8_t meter[12];            // nivel de cada canal para la pantalla: 8 FM, bombo, caja, platos, voz
