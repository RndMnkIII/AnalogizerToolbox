// Musica y efectos de Toolbox 2. YM2151: bajo, cuerdas, arpegio con eco, tema, campanas y viento.
// PCM: bateria, efectos del menu, la voz de Jr. y el vocoder. La cancion es original.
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
    [BASS]    = { 0x38 | 4, 0xC, 0x00, { {0x01,0x31,0x01,0x72}, {0x15,0x18,0x00,0x06}, {0x1F,0x1F,0x1F,0x1F}, {0x06,0x06,0x04,0x04}, {0x03,0x03,0x02,0x02}, {0x2C,0x2C,0x2D,0x2D} } },
    [STRINGS] = { 0x30 | 4, 0xC, 0x20, { {0x31,0x72,0x01,0x71}, {0x1E,0x26,0x00,0x01}, {0x0C,0x0B,0x0D,0x0C}, {0x02,0x02,0x01,0x01}, {0x00,0x00,0x00,0x00}, {0x15,0x15,0x15,0x15} } },
    [ARP]     = { 0x38 | 4, 0xC, 0x00, { {0x01,0x32,0x01,0x72}, {0x1C,0x22,0x00,0x05}, {0x1F,0x1F,0x1F,0x1F}, {0x0E,0x0F,0x0B,0x0C}, {0x06,0x06,0x05,0x05}, {0x49,0x49,0x3A,0x3A} } },
    [HERO]    = { 0x30 | 4, 0xC, 0x30, { {0x01,0x31,0x01,0x71}, {0x1A,0x1E,0x00,0x02}, {0x10,0x0F,0x11,0x10}, {0x05,0x05,0x03,0x03}, {0x00,0x00,0x00,0x00}, {0x17,0x17,0x17,0x17} } },
    [BELL]    = { 0x00 | 4, 0xC, 0x00, { {0x07,0x0E,0x02,0x01}, {0x26,0x2E,0x00,0x06}, {0x1F,0x1F,0x1F,0x1F}, {0x0B,0x0E,0x09,0x08}, {0x04,0x06,0x04,0x04}, {0x36,0x46,0x36,0x36} } },
    // solo C2, que en el canal 7 puede ser el generador de ruido: viento de las subidas
    [WIND]    = { 0x00 | 7, 0x8, 0x00, { {0x01,0x01,0x01,0x01}, {0x7F,0x7F,0x7F,0x00}, {0x1F,0x1F,0x1F,0x1F}, {0x00,0x00,0x00,0x00}, {0x00,0x00,0x00,0x00}, {0x08,0x08,0x08,0x08} } },
};
// canales: 0 bajo, 1-3 cuerdas, 4 arpegio y 5 su eco, 6 tema, 7 campanas de los menus y viento
static const struct { uint8_t patch, pan, vol; } CH[8] = {       // pan: 1 izquierda, 2 derecha, 3 centro; vol: atenuacion, 0,75 dB
    { BASS, 3, 4 }, { STRINGS, 1, 15 }, { STRINGS, 3, 17 }, { STRINGS, 2, 15 }, { ARP, 1, 9 }, { ARP, 2, 19 }, { HERO, 3, 6 }, { BELL, 3, 10 } };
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
// Electro oscuro en re menor, 128 pulsos por minuto: 16 pasos por compas, 7 cuadros por paso.
//   0-3 entrada   4-7 entra el bombo   8-11 subida   12-19 caida   20-27 tema   28-31 calma; vuelve a 8
#define STEP 7
#define BARS 32
enum { LOOP = 8, DROP = 12, THEME = 20, CALM = 28 };
typedef struct { uint8_t root, n[3]; } Chord;
static const Chord Dm = { 26, {57,62,65} }, Bb = { 22, {58,62,65} }, C = { 24, {55,60,64} }, Gm = { 31, {58,62,67} }, A = { 33, {57,61,64} }, F = { 29, {57,60,65} };
static const Chord *const PROG[8] = { &Dm,&Dm,&Bb,&C, &Dm,&F,&Gm,&A };
static const uint8_t SEQ[16] = { 0,3,1,2, 3,0,4,2, 0,3,1,5, 4,2,3,1 };          // 0-2 el acorde, 3-5 una octava arriba
static const uint16_t BASS_ON = 0xEEEE, BASS_DROP = 0xB6DB;                      // un bit por paso
static const uint16_t STAB_1 = 0x2449, STAB_2 = 0xA449;                          // acordes cortados de la caida
static const uint8_t HERO_MEL[] = {                                             // nota y duracion en pasos; 0 = silencio
    62,12,65,4,  69,16,  70,8,69,4,65,4,  67,12,64,4,   62,8,69,8,  72,12,69,4,  70,6,69,2,67,8,  69,8,73,8 };
static const uint8_t PUMP[14] = { 22,20,17,14,12,10,8,6,5,4,3,2,1,1 };         // lo que baja todo tras cada bombo

static uint8_t playing, tick, step, bar, mel_len, pump = 255, echo[3], wind;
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
    const Chord *c = PROG[bar & 7];
    int drop = bar >= DROP && bar < CALM, build = bar >= LOOP && bar < DROP, last = bar == DROP - 1;
    int beat = (step & 3) == 0;

    // cuerdas: una nota larga por compas. En la caida, los mismos canales dan acordes cortados y brillantes
    if (bar >= DROP && bar < THEME) {
        unsigned hits = bar & 1 ? STAB_2 : STAB_1;
        if (step == 0) for (unsigned i = 0; i < 3; i++) { bright(1 + i, -14 + (bar & 2 ? 0 : 4)); volume(1 + i, CH[1 + i].vol - 11u); }
        for (unsigned i = 0; i < 3; i++) {
            if (hits >> step & 1) { on(1 + i, c->n[i] + 12u, i * 3); }
            else if (!(hits >> ((step + 15u) & 15u) & 1)) off(1 + i);              // dos pasos y se corta
        }
    } else if (step == 0) for (unsigned i = 0; i < 3; i++) { bright(1 + i, bar == CALM ? 2 : bar >= THEME ? -4 : 0); on(1 + i, c->n[i] + (bar >= THEME ? 12u : 0u), i * 2); }

    // arpegio con eco a tres pasos, al otro lado. El timbre se va abriendo hasta la caida
    int open = bar < DROP ? 30 - (bar * 16 + step) * 26 / (DROP * 16) : bar < CALM ? -4 : 12 + (bar - CALM) * 5;
    if (bar >= LOOP && bar < DROP) open = 20 - ((bar - LOOP) * 16 + step) * 22 / 64;
    if (beat) { bright(4, open); bright(5, open + 8); }
    unsigned a = SEQ[step], e = echo[step % 3];
    echo[step % 3] = (uint8_t)(c->n[a % 3] + (a >= 3 ? 12u : 0u));
    if (!last || step < 12) on(4, echo[step % 3], 0); else off(4);
    if (e) on(5, e, 4);

    // bajo
    if (bar >= 4 && bar < CALM && !(last && step >= 8)) {
        if (beat) bright(0, drop ? (bar & 1 ? -5 : 0) : 24 - (bar - 4) * 2);
        if ((drop ? BASS_DROP : BASS_ON) >> step & 1) on(0, c->root + 12u + (drop && (step == 7 || step == 15) ? 12u : 0u), 0); else off(0);
    } else off(0);

    // tema
    if (bar == THEME && step == 0) { mel = HERO_MEL; mel_len = 0; }
    if (bar >= THEME && bar < CALM) { if (!mel_len) { on(6, *mel++ + 12u, 0); mel_len = *mel++; } mel_len--; }
    else off(6);

    // bateria
    if (bar >= 4 && bar < CALM && beat && !(last && step >= 8)) { hit(4, S_KICK, 0, 150, 150); meter[8] = 15; pump = 0; }
    if ((drop || build) && !last && (step == 4 || step == 12)) { hit(5, S_CLAP, 0, 110, 110); meter[9] = 14; }
    if (last && (step < 8 ? !(step & 1) : 1)) { hit(5, S_SNARE, 1365 + 40 * step, 30 + 7 * step, 30 + 7 * step); meter[9] = 14; }      // redoble
    if (bar >= 6 && bar < CALM && !last) {
        if ((step & 3) == 2) { hit(6, S_OPENHAT, 0, 62, 62); meter[10] = 13; }
        else if (drop) { hit(6, S_HAT, 0, step & 1 ? 22 : 40, step & 1 ? 40 : 22); meter[10] = 6; }
    }
    if (step == 0 && (bar == DROP || bar == THEME || bar == CALM)) hit(6, S_CRASH, 0, 100, 100);

    // viento: el ruido del YM2151, subiendo dos compases
    if (bar == DROP - 2 && step == 0 && !wind) { patch(7, WIND, 3); wind = 1; opm(0x08, 0x78 | 7); }
    if (wind) {
        unsigned n = (bar - (DROP - 2)) * 16u + step;
        if (n < 32) { opm(0x0F, 0x80 | (31u - n * 30u / 32u)); volume(7, 52u - n * 38u / 32u); meter[7] = (uint8_t)(n / 2); }
        else { opm(0x0F, 0); off(7); patch(7, CH[7].patch, CH[7].pan); wind = 0; }
    }

    // voces. El vocoder dice el nombre en re menor; la subida lo trocea cada vez mas deprisa
    if (step == 0 && (bar == DROP || bar == DROP + 4 || bar == THEME + 4)) chop(7, S_VOC_NAME, 0, 65535, 0, 150, 150);
    if (drop && bar % 4 == 3 && (step == 8 || step == 11 || step == 14)) chop(7, S_VOC_NAME, 0, 1500, step == 14 ? 3 : 0, step == 11 ? 90 : 170, step == 11 ? 170 : 90);
    if (bar == CALM && step == 0) chop(7, S_VOC_NAME, 0, 65535, -12, 150, 150);
    if (bar == CALM + 2 && step == 0) chop(7, S_VOC_KHZ, 0, 65535, 0, 150, 150);
    if (build && !duck) {
        if (bar == LOOP + 2 && !(step & 3)) chop(3, S_V_HELLO, 0, 1300, 0, 150, 150);
        if (last && step < 8 && !(step & 1)) chop(3, S_V_HELLO, 0, 1300, step / 2, 170, 170);
        if (last && step == 8) chop(3, S_V_HELLO, 0, 65535, 0, 230, 230);        // y el nombre entero, en el silencio antes de la caida
    }
    if (++step == 16) { step = 0; if (++bar == BARS) bar = LOOP; }
}
void song_play(int p) {
    for (unsigned c = 0; c < 7; c++) off(c);
    if (wind) { opm(0x0F, 0); off(7); patch(7, CH[7].patch, CH[7].pan); wind = 0; }
    playing = (uint8_t)p; tick = step = bar = mel_len = 0; pump = 255;
    echo[0] = echo[1] = echo[2] = 0;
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
    sv = (uint8_t)((sv + 1) % 3);                                               // voces 0-2; la 3 es de Jr.
}
void say(unsigned n) {
    hit(3, S_V_HELLO + n, 0, 230, 230);
    duck = (uint8_t)(SAMPLE[S_V_HELLO + n].len * 60u / 11025u + 6u);
    meter[11] = 15;
}
void tone_side(int side) {
    opm(0x20 + 7, (side ? 2u : 1u) << 6 | PATCH[BELL].fbcon);
    on(7, side ? 74 : 69, 0);
    hit(2, S_TOM, 0, side ? 0 : 160, side ? 160 : 0);
}
void sound_frame(void) {
    for (unsigned i = 0; i < 12; i++) if (meter[i]) meter[i]--;
    if (duck) { duck--; if (duck > 6) meter[11] = (uint8_t)(8 + (duck * 7 & 7)); }
    if (playing) {                               // bombeo: todo se aparta en cada bombo, y tambien cuando habla Jr.
        static uint8_t shown = 255;
        uint8_t att = (uint8_t)((pump < sizeof PUMP ? PUMP[pump] : 0) + (duck ? 10 : 0));
        if (pump < 255) pump++;
        if (att != shown) for (unsigned ch = 0; ch < 7; ch++) {
            unsigned stab = ch >= 1 && ch <= 3 && bar >= DROP && bar < THEME;     // los acordes de la caida, mas fuertes y con menos bombeo
            volume(ch, CH[ch].vol - (stab ? 11u : 0u) + (stab || ch == 6 ? att / 3u : ch >= 4 ? att / 2u : att));
        }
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
