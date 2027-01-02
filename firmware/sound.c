// Musica y efectos de Toolbox 2. YM2151: subgrave, colchon, cuerdas a corcheas, tema, campanas y aire.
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
    [ARP]     = { 0x28 | 4, 0xC, 0x00, { {0x01,0x31,0x01,0x71}, {0x1D,0x22,0x00,0x02}, {0x13,0x12,0x14,0x13}, {0x09,0x09,0x09,0x09}, {0x04,0x04,0x04,0x04}, {0x49,0x49,0x49,0x49} } },
    [HERO]    = { 0x30 | 4, 0xC, 0x20, { {0x01,0x31,0x01,0x71}, {0x1C,0x20,0x00,0x02}, {0x10,0x0F,0x11,0x10}, {0x05,0x05,0x02,0x02}, {0x00,0x00,0x00,0x00}, {0x16,0x16,0x16,0x16} } },
    [BELL]    = { 0x00 | 4, 0xC, 0x00, { {0x07,0x0E,0x02,0x01}, {0x26,0x2E,0x00,0x06}, {0x1F,0x1F,0x1F,0x1F}, {0x0B,0x0E,0x09,0x08}, {0x04,0x06,0x04,0x04}, {0x36,0x46,0x36,0x36} } },
    // solo C2, que en el canal 7 puede ser el generador de ruido: viento de las subidas
    [WIND]    = { 0x00 | 7, 0x8, 0x00, { {0x01,0x01,0x01,0x01}, {0x7F,0x7F,0x7F,0x00}, {0x1F,0x1F,0x1F,0x1F}, {0x00,0x00,0x00,0x00}, {0x00,0x00,0x00,0x00}, {0x08,0x08,0x08,0x08} } },
};
// canales: 0 bajo, 1-3 cuerdas, 4 arpegio y 5 su eco, 6 tema, 7 campanas de los menus y viento
static const struct { uint8_t patch, pan, vol; } CH[8] = {       // pan: 1 izquierda, 2 derecha, 3 centro; vol: atenuacion, 0,75 dB
    { BASS, 3, 3 }, { STRINGS, 1, 13 }, { STRINGS, 3, 15 }, { STRINGS, 2, 13 }, { ARP, 1, 12 }, { ARP, 2, 17 }, { HERO, 3, 9 }, { BELL, 3, 10 } };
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
// Electro de pelicula en re menor, 120 pulsos por minuto: 16 pasos por compas, de 8 y 7 cuadros alternos.
//   0-3 entrada   4-11 el bajo despierta   12-19 estribillo robot   20-23 cuerdas solas   24-31 todo junto; vuelve a 4
#define BARS 32
enum { LOOP = 4, DROP = 12, CALM = 20, FINAL = 24 };
typedef struct { uint8_t root, n[3], sample; int8_t semi; } Chord;
static const Chord PROG[4] = { { 38, {57,62,65}, S_MIN, 5 }, { 34, {58,62,65}, S_MAJ, 0 }, { 31, {58,62,67}, S_MIN, -2 }, { 33, {57,60,64}, S_MIN, 0 } };
static const uint16_t STAB[2] = { 0x4949, 0x2449 };                             // acordes troceados: 0 3 6 8 11 14 / 0 3 6 10 13
static const int8_t RIFF[16] = { 0,-1,0,0, -1,0,12,-1, 0,-1,0,0, -1,7,12,-1 }; // el bajo, en semitonos; -1 = silencio
static const uint8_t CELLO[8] = { 0,0,1,0, 2,0,1,0 };                           // cuerdas a corcheas
static const uint8_t HOOK[4][16] = {                                            // lo que canta el robot
    { 62,0,0,65, 0,0,69,0, 67,0,0,65, 0,0,67,0 }, { 65,0,0,0, 0,0,62,0, 0,0,65,0, 0,0,67,0 },
    { 70,0,0,69, 0,0,67,0, 0,0,65,0, 0,0,67,0 }, { 64,0,0,0, 0,0,69,0, 0,0,0,72, 0,0,69,0 } };
static const uint8_t HERO_MEL[] = { 62,8,65,8,  65,12,62,4,  67,8,70,8,  69,16,  74,12,72,4,  70,8,65,8,  67,12,70,4,  69,8,73,8 };
static const uint8_t PUMP[16] = { 20,19,18,16,14,12,10,8,7,6,5,4,3,2,1,1 };    // lo que se aparta todo tras cada bombo
static const uint8_t SWELL[4] = { 9, 13, 15, 16 };                              // lo mismo para las muestras, en dieciseisavos

static uint8_t playing, tick, step, bar, mel_len, pump = 255, wind;
static const uint8_t *mel;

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
    int full = (bar >= DROP && bar < CALM) || bar >= FINAL, gap = bar == DROP - 1 || bar == FINAL - 1;
    int calm = bar >= CALM && bar < FINAL, beat = (step & 3) == 0, stop = gap && step >= 8;
    unsigned swell = bar >= 4 && !calm ? SWELL[step & 3] : 16u;

    // cuerdas: el acorde tenido, y encima un ostinato a corcheas que no para
    if (step == 0) for (unsigned i = 0; i < 3; i++) { bright(1 + i, calm ? -8 : full ? -2 : 4); on(1 + i, c->n[i] + (calm || bar >= FINAL ? 12u : 0u), i * 2); }
    if (step == 0 && calm) for (unsigned i = 1; i < 6; i++) volume(i, CH[i].vol - 7u);           // solas, suben
    if (beat) { int open = full || calm ? -4 : 16 - bar; bright(4, open); bright(5, open + 6); }
    if (!(step & 1) && !stop) {
        unsigned n = c->n[CELLO[step >> 1]];
        on(4, n, 0); on(5, n + 12u, 3);
    } else { off(4); off(5); }

    // bajo: la muestra da el cuerpo y el YM2151 el subgrave. Oscuro al principio, abierto en los estribillos
    if (bar >= 2 && !calm && !stop) {
        if (RIFF[step] >= 0) {
            unsigned l = (full ? 120u : 50u + bar * 7u) * swell / 16u;
            if (duck) l /= 2u;
            chop(5, full || (bar >= 8 && step >= 12) ? S_GROWL : S_DARK, 0, 65535, c->root + RIFF[step] - 38, l, l);
        }
        if (step == 0 && bar >= 4) on(0, c->root, 0);
    } else off(0);

    // acordes de house filtrado
    if (full && STAB[bar & 1] >> step & 1) {
        unsigned l = (duck ? 50u : 100u) * swell / 16u;
        chop(2, c->sample, 0, 65535, c->semi, step & 2 ? l : l * 3 / 4, step & 2 ? l * 3 / 4 : l);
    }

    // tema, solo en el ultimo estribillo
    if (bar == FINAL && step == 0) { mel = HERO_MEL; mel_len = 0; }
    if (bar >= FINAL) { if (!mel_len) { on(6, *mel++ + 12u, 0); mel_len = *mel++; } mel_len--; }
    else off(6);

    // percusion: acompana, no manda
    if (bar >= 4 && !calm && beat && !stop) { hit(4, S_KICK, 0, 100, 100); meter[8] = 12; pump = 0; }
    if (bar >= 8 && !calm && !gap) {
        if (step == 4 || step == 12) { hit(6, S_CLAP, 0, 40, 40); meter[9] = 9; }
        else if ((step & 3) == 2) { hit(6, S_OPENHAT, 0, 20, 20); meter[10] = 7; }
        else if (full && step & 1) { hit(6, S_HAT, 0, step & 2 ? 11 : 17, step & 2 ? 17 : 11); meter[10] = 4; }
    }

    // aire: el ruido del YM2151, subiendo despacio hacia cada estribillo
    unsigned to = bar < DROP ? DROP : FINAL;
    if (bar == to - 2u && step == 0 && !wind) { patch(7, WIND, 3); wind = 1; opm(0x08, 0x78 | 7); }
    if (wind) {
        unsigned n = (bar & 1) * 16u + step;
        if (bar < to && bar + 2u >= to) { opm(0x0F, 0x80 | (31u - n * 26u / 32u)); volume(7, 62u - n * 30u / 32u); meter[7] = (uint8_t)(n / 3); }
        else { opm(0x0F, 0); off(7); patch(7, CH[7].patch, CH[7].pan); wind = 0; }
    }

    // el robot: dice el nombre, lo tartamudea antes de cada estribillo y canta la melodia
    if (stop && !duck) { if (step != 15) chop(7, S_VOC_NAME, 0, step < 12 ? 2600 : 1300, step < 12 ? 0 : (int)step - 12, 130, 130); }
    else if (step == 0 && (bar == DROP || bar == DROP + 4 || bar == CALM || bar == FINAL)) chop(7, S_VOC_NAME, 0, 65535, 0, 160, 160);
    else if (full && (bar & 3) && HOOK[bar & 3][step]) {
        unsigned l = (bar >= FINAL ? 90u : 120u) * swell / 16u;
        chop(7, S_TALK, 0, 65535, HOOK[bar & 3][step] - 65, step & 4 ? l : l * 7 / 8, step & 4 ? l * 7 / 8 : l);
    }

    if (++step == 16) { step = 0; if (++bar == BARS) bar = LOOP; }
}
void song_play(int p) {
    for (unsigned c = 0; c < 7; c++) off(c);
    if (wind) { opm(0x0F, 0); off(7); patch(7, CH[7].patch, CH[7].pan); wind = 0; }
    playing = (uint8_t)p; tick = step = bar = mel_len = 0; pump = 255;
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
    if (playing) { if (!tick) row(); if (++tick >= (step & 1 ? 8 : 7)) tick = 0; }
}
void sound_init(void) {
    for (unsigned c = 0; c < 8; c++) { off(c); patch(c, CH[c].patch, CH[c].pan); }
    opm(0x18, 0xC4);                             // vibrato: triangulo a unos 5 Hz
    opm(0x1B, 2);
    opm(0x19, 0x80 | 24);
}
