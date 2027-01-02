// Musica y efectos de Toolbox 2. YM2151: subgrave, colchon, arpegio con eco, tema, campanas y aire.
// PCM: bajo, acordes, voces, percusion, efectos del menu y la voz de Jr. La cancion es original.
#ifdef HOST
#include "host.h"                                // tools/render_song: el mismo codigo, para oirlo en segundos
#else
#include "hw.h"
static void opm(unsigned r, unsigned v) {
    while (OPM_DATA & 0x80) {}
    OPM_REG = r;
    while (OPM_DATA & 0x80) {}
    OPM_DATA = v;
}
static void pcm_play(unsigned v, const int8_t *a, unsigned len, unsigned step, unsigned l, unsigned r) {
    PCM(v)[0] = (unsigned)a; PCM(v)[1] = (unsigned)a + len; PCM(v)[2] = step; PCM(v)[3] = 1u << 17 | r << 8 | l;
}
#endif
#include "samples.h"
#include "sound.h"

// ------------------------------------------------------------------ timbres
// Operadores en el orden del chip: M1, M2, C1, C2. 'carry' marca los que suenan: son los que llevan el volumen
typedef struct { uint8_t fbcon, carry, pms; uint8_t op[6][4]; } Patch;
enum { BASS, STRINGS, ARP, HERO, BELL, WIND };
static const Patch PATCH[] = {
    [BASS]    = { 0x00 | 4, 0xC, 0x00, { {0x01,0x01,0x01,0x02}, {0x24,0x2C,0x00,0x16}, {0x14,0x14,0x14,0x14}, {0x08,0x08,0x04,0x06}, {0x00,0x00,0x00,0x00}, {0x29,0x29,0x29,0x29} } },
    [STRINGS] = { 0x10 | 4, 0xC, 0x10, { {0x31,0x71,0x01,0x71}, {0x26,0x2C,0x00,0x01}, {0x0A,0x09,0x0B,0x0A}, {0x01,0x01,0x01,0x01}, {0x00,0x00,0x00,0x00}, {0x14,0x14,0x14,0x14} } },
    [ARP]     = { 0x30 | 4, 0xC, 0x00, { {0x01,0x32,0x01,0x71}, {0x20,0x24,0x00,0x03}, {0x1F,0x1F,0x1F,0x1F}, {0x0E,0x0E,0x0B,0x0B}, {0x07,0x07,0x06,0x06}, {0x47,0x47,0x36,0x36} } },
    [HERO]    = { 0x30 | 4, 0xC, 0x20, { {0x01,0x31,0x01,0x71}, {0x1C,0x20,0x00,0x02}, {0x10,0x0F,0x11,0x10}, {0x05,0x05,0x02,0x02}, {0x00,0x00,0x00,0x00}, {0x16,0x16,0x16,0x16} } },
    [BELL]    = { 0x00 | 4, 0xC, 0x00, { {0x07,0x0E,0x02,0x01}, {0x26,0x2E,0x00,0x06}, {0x1F,0x1F,0x1F,0x1F}, {0x0B,0x0E,0x09,0x08}, {0x04,0x06,0x04,0x04}, {0x36,0x46,0x36,0x36} } },
    // solo C2, que en el canal 7 puede ser el generador de ruido: viento de las subidas
    [WIND]    = { 0x00 | 7, 0x8, 0x00, { {0x01,0x01,0x01,0x01}, {0x7F,0x7F,0x7F,0x00}, {0x1F,0x1F,0x1F,0x1F}, {0x00,0x00,0x00,0x00}, {0x00,0x00,0x00,0x00}, {0x08,0x08,0x08,0x08} } },
};
// canales: 0 bajo, 1-3 cuerdas, 4 arpegio y 5 su eco, 6 tema, 7 campanas de los menus y viento
static const struct { uint8_t patch, pan, vol; } CH[8] = {       // pan: 1 izquierda, 2 derecha, 3 centro; vol: atenuacion, 0,75 dB
    { BASS, 3, 3 }, { STRINGS, 1, 13 }, { STRINGS, 3, 15 }, { STRINGS, 2, 13 }, { ARP, 1, 13 }, { ARP, 2, 20 }, { HERO, 3, 12 }, { BELL, 3, 10 } };
static uint8_t patch_of[8], duck;
uint8_t meter[12];

static void volume(unsigned ch, unsigned att) {
    const Patch *p = &PATCH[patch_of[ch]];
    for (unsigned o = 0; o < 4; o++) if (p->carry >> o & 1) {
        unsigned tl = p->op[1][o] + att;
        opm(0x60 + 8 * o + ch, tl > 127 ? 127 : tl);
    }
}
static void bright(unsigned ch, int dark) {   // cuanto modulan M1 y M2: es el "filtro" de un timbre FM
    for (unsigned o = 0; o < 2; o++) { int tl = PATCH[patch_of[ch]].op[1][o] + dark; opm(0x60 + 8 * o + ch, tl < 0 ? 0u : tl > 127 ? 127u : (unsigned)tl); }
}
static void patch(unsigned ch, unsigned n, unsigned pan) {
    const Patch *p = &PATCH[n];
    patch_of[ch] = (uint8_t)n;
    opm(0x20 + ch, pan << 6 | p->fbcon);
    opm(0x38 + ch, p->pms);
    for (unsigned r = 0; r < 6; r++)
        for (unsigned o = 0; o < 4; o++) opm(0x40 + 0x20 * r + 8 * o + ch, p->op[r][o]);
    volume(ch, CH[ch].vol);
}
static void off(unsigned ch) { opm(0x08, ch); }
// nota MIDI -> codigo del YM2151 (a 3,58 MHz, KC 4A = la 440). kf: afinacion fina, en 1/64 de semitono
static void on(unsigned ch, unsigned midi, unsigned kf) {
    static const uint8_t CODE[12] = { 0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14 };     // do# .. do
    unsigned n = midi - 13;
    off(ch);
    opm(0x28 + ch, (n / 12) << 4 | CODE[n % 12]);
    opm(0x30 + ch, kf << 2);
    opm(0x08, 0x78 | ch);
    meter[ch] = 15;
}
static void hit(unsigned v, unsigned s, unsigned step, unsigned l, unsigned r) {
    pcm_play(v, SAMPLE_DATA + SAMPLE[s].at, SAMPLE[s].len, step ? step : SAMPLE[s].step, l, r);
}

// ------------------------------------------------------------------ cancion
// Re menor, 129 pulsos por minuto: 16 pasos por compas, 7 cuadros por paso.
//   0-3 entrada   4-7 entra el bajo   8-15 estribillo   16-19 respiro   20-27 estribillo con tema   28-31 variacion; vuelve a 4
#define STEP 7
#define BARS 32
enum { LOOP = 4, DROP = 8, CALM = 16, FINAL = 20, TWIST = 28 };
typedef struct { uint8_t root, n[3], sample; int8_t semi; } Chord;
#ifndef SONG_B                                   // A: disco filtrado, con el sol mayor que lo abre
static const Chord PROG[4] = { { 38, {57,62,65}, S_MIN, 5 }, { 41, {57,60,65}, S_MAJ, -5 }, { 36, {55,60,64}, S_MAJ, 2 }, { 31, {55,59,62}, S_MAJ, -3 } };
static const int8_t RIFF[2][16] = { { 0,-1,0,12, -1,0,-1,7, 0,-1,12,-1, 0,7,12,-1 }, { 0,-1,0,12, -1,0,-1,12, -1,0,12,-1, 7,-1,12,7 } };
static const uint8_t HOOK[4][16] = {
    { 62,0,65,69, 0,0,67,0, 65,0,0,67, 69,0,0,0 }, { 62,0,65,69, 0,0,67,0, 65,0,0,60, 62,0,0,0 },
    { 60,0,64,67, 0,0,69,0, 67,0,0,64, 67,0,0,0 }, { 71,0,69,67, 0,0,69,0, 71,0,0,74, 0,0,72,0 } };
static const uint16_t STAB[2] = { 0x4924, 0x9252 };                             // a contratiempo: 2 5 8 11 14 / 1 4 6 9 12 15
#else                                            // B: epico y oscuro, bajo a galope
static const Chord PROG[4] = { { 38, {57,62,65}, S_MIN, 5 }, { 34, {58,62,65}, S_MAJ, 0 }, { 41, {57,60,65}, S_MAJ, -5 }, { 36, {55,60,64}, S_MAJ, 2 } };
static const int8_t RIFF[2][16] = { { 0,-1,0,0, 12,-1,0,0, 0,-1,0,0, 12,-1,7,12 }, { 0,-1,0,0, 12,-1,0,0, 7,-1,0,0, 12,-1,12,7 } };
static const uint8_t HOOK[4][16] = {
    { 69,0,0,69, 0,0,74,0, 0,0,72,0, 69,0,67,0 }, { 70,0,0,70, 0,0,74,0, 0,0,72,0, 70,0,65,0 },
    { 69,0,0,69, 0,0,72,0, 0,0,69,0, 65,0,67,0 }, { 67,0,0,67, 0,0,72,0, 0,0,74,0, 76,0,72,0 } };
static const uint16_t STAB[2] = { 0x2449, 0x4489 };                             // 0 3 6 10 13 / 0 3 7 10 14
#endif
static const uint8_t ARPEGGIO[16] = { 0,1,2,3, 1,2,4,3, 2,1,3,2, 5,3,4,2 };     // 0-2 el acorde, 3-5 una octava arriba
static const uint8_t PUMP[16] = { 20,19,18,16,14,12,10,8,7,6,5,4,3,2,1,1 };    // lo que se aparta todo tras cada bombo
static const uint8_t SWELL[4] = { 9, 13, 15, 16 };                              // lo mismo para las muestras, en dieciseisavos

static uint8_t playing, tick, step, bar, pump = 255, echo[3], wind;

// un trozo de una muestra, con otra altura: semitonos respecto a la original
static void chop(unsigned v, unsigned s, unsigned from, unsigned len, int semi, unsigned l, unsigned r) {
    static const uint16_t UP[12] = { 4096,4340,4598,4871,5161,5468,5793,6137,6502,6889,7298,7732 };
    unsigned st = SAMPLE[s].step;
    int o = 0;
    while (semi < 0) { semi += 12; o++; }
    st = (st * UP[semi % 12] >> 12) << semi / 12 >> o;
    pcm_play(v, SAMPLE_DATA + SAMPLE[s].at + from, from + len > SAMPLE[s].len ? SAMPLE[s].len - from : len, st, l, r);
    meter[11] = 15;
}
static void row(void) {
    const Chord *c = &PROG[bar & 3];
    int full = (bar >= DROP && bar < CALM) || bar >= FINAL, calm = bar >= CALM && bar < FINAL, twist = bar >= TWIST;
    int gap = bar == DROP - 1 || bar == FINAL - 1, stop = gap && step >= 12, beat = (step & 3) == 0;
    unsigned swell = bar >= 4 && !calm ? SWELL[step & 3] : 16u;
    int rise = bar < DROP ? (bar * 16 + step) : calm ? ((bar - CALM) * 32 + step * 2) : 128;       // 0-128: el filtro hacia el estribillo

    // colchon
    if (step == 0) for (unsigned i = 0; i < 3; i++) { bright(1 + i, calm ? -6 : full ? -4 : 4); on(1 + i, c->n[i] + (calm || bar >= FINAL ? 12u : 0u), i * 2); }
    if (step == 0 && calm) for (unsigned i = 1; i < 6; i++) volume(i, CH[i].vol - 6u);           // solo, sube

    // arpegio brillante con eco a tres pasos, al otro lado; el timbre se abre hacia el estribillo
    if (beat) { int open = 22 - rise * 28 / 128; bright(4, open); bright(5, open + 6); }
    unsigned k = ARPEGGIO[step], e = echo[step % 3];
    echo[step % 3] = (uint8_t)(stop ? 0u : c->n[k % 3] + (k >= 3 ? 24u : 12u));
    if (echo[step % 3]) on(4, echo[step % 3], 0); else off(4);
    if (e) on(5, e, 3);

    // bajo: la muestra da el cuerpo y el YM2151 el subgrave
    int r = RIFF[bar & 1][step];
    if (bar >= 4 && !calm && !stop) {
        if (r >= 0) {
            unsigned l = (full ? 118u : 95u) * swell / 16u;
            chop(5, full || bar >= DROP - 2 ? S_GROWL : S_DARK, 0, 65535, c->root + r - 38, duck ? l / 2u : l, duck ? l / 2u : l);
        }
        if (step == 0) on(0, c->root, 0);
    } else off(0);

    // acordes a contratiempo: lo que hace mover la cabeza
    if (!stop && STAB[bar & 1] >> step & 1 && (bar >= 2 || step >= 8)) {
        unsigned l = (full ? 96u : 20u + (unsigned)rise / 3u) * (calm ? 16u : swell) / 16u;
        if (duck) l /= 2u;
        chop(2, c->sample, 0, 65535, c->semi, step & 2 ? l : l * 2 / 3, step & 2 ? l * 2 / 3 : l);
    }

    // el robot canta el gancho, sin palabras; en el segundo estribillo lo dobla el YM2151 una octava arriba.
    // El nombre solo se oye una vez, al arrancar (say)
    static const uint8_t FILL[4] = { 62, 65, 69, 74 };                              // remate antes de cada estribillo
    unsigned t = stop ? FILL[step & 3] : full && !(twist && step >= 8 && bar & 1) ? HOOK[bar & 3][step] : 0u;
    if (t) { unsigned l = 125u * swell / 16u; chop(7, S_TALK, 0, 65535, (int)t - 65, step & 4 ? l : l * 7 / 8, step & 4 ? l * 7 / 8 : l); }
    if (twist && bar & 1 && step >= 8) chop(7, S_TALK, 0, 1500, RIFF[1][step] >= 0 ? RIFF[1][step] - 3 : 4, step & 1 ? 120 : 50, step & 1 ? 50 : 120);
    unsigned h = bar >= FINAL || calm ? HOOK[bar & 3][step] : 0u;
    if (h && !stop) on(6, h + 12u, 0); else if (stop || (!calm && bar < FINAL)) off(6);

    // percusion: acompana, no manda
    if (bar >= 4 && !calm && beat && !stop) { hit(4, S_KICK, 0, 104, 104); meter[8] = 12; pump = 0; }
    if (bar >= 6 && !calm && !stop) {
        if (step == 4 || step == 12) { hit(6, S_CLAP, 0, 42, 42); meter[9] = 9; }
        else if ((step & 3) == 2) { hit(6, S_OPENHAT, 0, 24, 24); meter[10] = 7; }
        else if (step & 1) { hit(6, S_HAT, 0, step & 2 ? 13 : 20, step & 2 ? 20 : 13); meter[10] = 4; }
    }

    // aire: el ruido del YM2151, subiendo hacia cada estribillo
    unsigned to = bar < DROP ? DROP : FINAL;
    if (bar == to - 2u && step == 0 && !wind) { patch(7, WIND, 3); wind = 1; opm(0x08, 0x78 | 7); }
    if (wind) {
        unsigned n = (bar & 1) * 16u + step;
        if (bar < to && bar + 2u >= to) { opm(0x0F, 0x80 | (31u - n * 28u / 32u)); volume(7, 58u - n * 30u / 32u); meter[7] = (uint8_t)(n / 3); }
        else { opm(0x0F, 0); off(7); patch(7, CH[7].patch, CH[7].pan); wind = 0; }
    }

    if (++step == 16) { step = 0; if (++bar == BARS) bar = LOOP; }
}
void song_play(int p) {
    for (unsigned c = 0; c < 7; c++) off(c);
    if (wind) { opm(0x0F, 0); off(7); patch(7, CH[7].patch, CH[7].pan); wind = 0; }
    playing = (uint8_t)p; tick = step = bar = echo[0] = echo[1] = echo[2] = 0; pump = 255;
}
int song_on(void) { return playing; }

// ------------------------------------------------------------------ efectos
static uint8_t bell_at, sv;
void tune_ok(void) { bell_at = 1; }
void sfx(unsigned n) {
    static const uint8_t WHAT[] = { S_MOVE, S_KEY, S_BACK };
    static const uint16_t NOTE[4] = { 1823, 2169, 2435, 2732 };                 // re, fa, sol, la: suben al moverse deprisa
    static uint8_t k;
    hit(sv, WHAT[n], n == SFX_MOVE ? NOTE[k++ & 3] : 0, 110, 110);
    sv ^= 1;                                                                    // voces 0 y 1; la 2 es de los acordes y la 3, de Jr.
}
void say(unsigned n) {
    hit(3, S_V_HELLO + n, 0, 230, 230);
    duck = (uint8_t)(SAMPLE[S_V_HELLO + n].len * 60u / 11025u + 6u);
    meter[11] = 15;
}
void tone_side(int side) {
    opm(0x20 + 7, (side ? 2u : 1u) << 6 | PATCH[BELL].fbcon);
    on(7, side ? 74 : 69, 0);
    hit(1, S_TOM, 0, side ? 0 : 160, side ? 160 : 0);
}
void sound_frame(void) {
    for (unsigned i = 0; i < 12; i++) if (meter[i]) meter[i]--;
    if (duck) { duck--; if (duck > 6) meter[11] = (uint8_t)(8 + (duck * 7 & 7)); }
    if (playing) {                               // bombeo: todo se aparta en cada bombo, y tambien cuando habla Jr.
        static uint8_t shown = 255;
        uint8_t att = (uint8_t)((pump < sizeof PUMP ? PUMP[pump] : 0) + (duck ? 10 : 0));
        if (pump < 255) pump++;
        if (att != shown) for (unsigned ch = 0; ch < 7; ch++) volume(ch, CH[ch].vol + (ch == 6 ? att / 3u : ch >= 4 ? att / 2u : att));
        shown = att;
    }
    if (bell_at && !wind) {                      // re menor subiendo
        static const uint8_t N[4] = { 74, 77, 81, 86 };
        if (bell_at == 1) opm(0x20 + 7, 3 << 6 | PATCH[BELL].fbcon);
        if (bell_at % 4 == 1) on(7, N[bell_at / 4], 0);
        if (++bell_at > 16) bell_at = 0;
    }
    if (playing) { if (!tick) row(); if (++tick == STEP) tick = 0; }
}
void sound_init(void) {
    for (unsigned c = 0; c < 8; c++) { off(c); patch(c, CH[c].patch, CH[c].pan); }
    opm(0x18, 0xC4);                             // vibrato: triangulo a unos 5 Hz
    opm(0x1B, 2);
    opm(0x19, 0x80 | 24);
}
