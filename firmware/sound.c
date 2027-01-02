// Sonido: YM2151 para la musica, PCM para los efectos.
#include "hw.h"
#include "sound.h"

static void opm(unsigned r, unsigned v) {
    while (OPM_DATA & 0x80) {}
    OPM_REG = r;
    while (OPM_DATA & 0x80) {}
    OPM_DATA = v;
}

// Un timbre: conexion y realimentacion, y seis registros por operador (M1, M2, C1, C2)
typedef struct { uint8_t fbcon; uint8_t op[6][4]; } Patch;
static const Patch PIANO = { 0x3C, {            // CON 4: dos parejas, realimentacion 7
    { 0x02, 0x01, 0x01, 0x01 },                 // 40 DT1/MUL
    { 0x24, 0x2A, 0x13, 0x13 },                 // 60 TL: las portadoras, a -14 dB para tocar acordes
    { 0x1F, 0x1F, 0x1F, 0x1F },                 // 80 KS/AR
    { 0x0A, 0x0A, 0x07, 0x07 },                 // A0 D1R
    { 0x04, 0x04, 0x03, 0x03 },                 // C0 D2R
    { 0x37, 0x37, 0x28, 0x28 } } };             // E0 D1L/RR

static void patch(unsigned ch, const Patch *p, unsigned pan) {
    opm(0x20 + ch, pan << 6 | p->fbcon);
    opm(0x38 + ch, 0);
    for (unsigned r = 0; r < 6; r++)
        for (unsigned o = 0; o < 4; o++) opm(0x40 + 0x20 * r + 8 * o + ch, p->op[r][o]);
}
// nota MIDI -> codigo del YM2151 (a 3,58 MHz, KC 4A = la 440)
static void note(unsigned ch, unsigned midi) {
    static const uint8_t CODE[12] = { 0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14 };     // do# .. do
    unsigned n = midi - 13;
    opm(0x08, ch);
    opm(0x28 + ch, (n / 12) << 4 | CODE[n % 12]);
    opm(0x30 + ch, 0);
    opm(0x08, 0x78 | ch);
}

typedef struct { uint8_t at, ch, midi; } Ev;    // cuadro, canal, nota
static const Ev TUNE[] = { {0,0,60},{0,1,48},{8,1,64},{16,2,67},{24,0,72},{24,3,55},{32,1,76},{40,2,79},{48,0,84},{48,3,60},{48,1,72},{48,2,76},{255,0,0} };
static const Ev OK2[]  = { {0,4,76},{6,5,83},{255,0,0} };
static const Ev *song;
static unsigned t;

void tune_start(void) { song = TUNE; t = 0; }
void tune_ok(void)    { song = OK2; t = 0; }
void sound_frame(void) {
    if (!song) return;
    while (song->at == t) { note(song->ch, song->midi); song++; }
    if (song->at == 255) song = 0;
    t++;
}

// Los efectos se calculan al arrancar: ocupan RAM, no sitio en el programa
#define N 900
static int8_t wave[SFX_COUNT][N];
static const uint16_t LEN[SFX_COUNT] = { 260, 420, 900 };

void sfx(unsigned n) {
    static unsigned v;
    unsigned a = (unsigned)wave[n];
    PCM(v)[0] = a;
    PCM(v)[1] = a + LEN[n];
    PCM(v)[2] = 0x0555;                          // 16 kHz
    PCM(v)[3] = 1u << 17 | 180u << 8 | 180u;
    v = (v + 1) & 3;                             // voces 0-3, para que no se corten
}
void tone_side(int side) {
    unsigned a = (unsigned)wave[SFX_BACK];
    PCM(4)[0] = a; PCM(4)[1] = a + N; PCM(4)[2] = 0x0555;
    PCM(4)[3] = 1u << 17 | (side ? 220u << 8 : 220u);
    patch(6, &PIANO, side ? 2 : 1);              // RL: bit 7 derecha, bit 6 izquierda
    note(6, side ? 76 : 69);
}
void sound_init(void) {
    uint32_t r = 0x1234567;
    for (unsigned i = 0; i < N; i++) {
        r ^= r << 13; r ^= r >> 17; r ^= r << 5;
        int e0 = i < 260 ? 260 - (int)i : 0, e1 = i < 420 ? 420 - (int)i : 0, e2 = N - (int)i;
        int sq0 = (i / 5) & 1 ? 90 : -90, sq1 = (i / 9) & 1 ? 70 : -70, sq2 = (i / (14 + i / 60)) & 1 ? 90 : -90;
        wave[SFX_MOVE][i] = (int8_t)(sq0 * e0 / 260);
        wave[SFX_KEY][i]  = (int8_t)((sq1 + (int)(r % 61) - 30) * e1 / 420);
        wave[SFX_BACK][i] = (int8_t)(sq2 * e2 / N);
    }
    for (unsigned c = 0; c < 8; c++) { opm(0x08, c); patch(c, &PIANO, 3); }
}
