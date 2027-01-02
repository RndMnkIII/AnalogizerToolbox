// La maquina de Toolbox 2 vista desde C. El mapa esta en soc_top.sv.
#pragma once
#include <stdint.h>
#define TEXT    ((volatile uint32_t *)0x10000000)
#define IO      ((volatile uint32_t *)0x20000000)
#define IO_KEYS   IO[0]
#define IO_FRAME  IO[1]
#define IO_USEC   IO[2]
#define IO_VOLUME IO[3]
#define OPM_REG   IO[4]
#define OPM_DATA  IO[5]
#define PCM_BUSY  IO[6]
#define PCM(v)  ((volatile uint32_t *)(0x20000080 + 16 * (v)))

enum { K_UP = 1, K_DOWN = 2, K_LEFT = 4, K_RIGHT = 8, K_A = 0x10, K_B = 0x20, K_X = 0x40, K_Y = 0x80,
       K_L1 = 0x100, K_R1 = 0x200, K_SELECT = 0x4000, K_START = 0x8000 };

void *memset(void *d, int c, unsigned n);
void *memcpy(void *d, const void *s, unsigned n);
unsigned slen(const char *s);
