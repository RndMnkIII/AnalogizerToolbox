#pragma once
#include <stdint.h>
enum { SFX_MOVE, SFX_KEY, SFX_BACK, SFX_COUNT };
void sound_init(void);
void sound_frame(void);              // una vez por cuadro: hace avanzar la melodia
void tune_start(void);               // sintonia, FM
void tune_ok(void);                  // dos notas, FM
void sfx(unsigned n);                // PCM
void tone_side(int side);            // prueba: 0 izquierda, 1 derecha
