// Musica y efectos de Toolbox 2. YM2151: bajo, acordes, arpegio, melodia con eco y campanas.
// PCM: bateria, efectos del menu y la voz de Jr. La cancion es original, en la menor.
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
enum { BASS, PAD, PLUCK, LEAD, BELL };
static const Patch PATCH[] = {
    [BASS]  = { 0x30 | 4, 0xC, 0x00, { {0x01,0x00,0x01,0x00}, {0x19,0x1E,0x00,0x04}, {0x1F,0x1F,0x1F,0x1F}, {0x0D,0x0B,0x05,0x05}, {0x04,0x04,0x02,0x02}, {0x49,0x49,0x2A,0x2A} } },
    [PAD]   = { 0x28 | 4, 0xC, 0x20, { {0x31,0x72,0x01,0x01}, {0x26,0x2C,0x00,0x02}, {0x0E,0x0D,0x0D,0x0D}, {0x04,0x04,0x02,0x02}, {0x00,0x00,0x00,0x00}, {0x14,0x14,0x15,0x15} } },
    [PLUCK] = { 0x18 | 4, 0xC, 0x00, { {0x02,0x05,0x01,0x01}, {0x22,0x30,0x00,0x08}, {0x1F,0x1F,0x1F,0x1F}, {0x10,0x12,0x0C,0x0D}, {0x06,0x08,0x06,0x06}, {0x58,0x58,0x38,0x38} } },
    [LEAD]  = { 0x38 | 4, 0xC, 0x40, { {0x01,0x32,0x01,0x71}, {0x1B,0x25,0x00,0x04}, {0x15,0x14,0x16,0x15}, {0x07,0x07,0x04,0x04}, {0x01,0x01,0x01,0x01}, {0x26,0x26,0x27,0x27} } },
    [BELL]  = { 0x00 | 4, 0xC, 0x00, { {0x07,0x0E,0x02,0x01}, {0x26,0x2E,0x00,0x06}, {0x1F,0x1F,0x1F,0x1F}, {0x0B,0x0E,0x09,0x08}, {0x04,0x06,0x04,0x04}, {0x36,0x46,0x36,0x36} } },
};
// canales: 0 bajo, 1-3 acorde, 4 arpegio, 5 melodia, 6 su eco, 7 campanas de los menus
static const struct { uint8_t patch, pan, vol; } CH[8] = {       // pan: 1 izquierda, 2 derecha, 3 centro; vol: atenuacion, 0,75 dB
    { BASS, 3, 12 }, { PAD, 1, 17 }, { PAD, 3, 19 }, { PAD, 2, 17 }, { PLUCK, 2, 9 }, { LEAD, 3, 2 }, { LEAD, 1, 15 }, { BELL, 3, 10 } };
static uint8_t patch_of[8], duck;
uint8_t meter[12];

static void volume(unsigned ch, unsigned att) {
    const Patch *p = &PATCH[patch_of[ch]];
    for (unsigned o = 0; o < 4; o++) if (p->carry >> o & 1) {
        unsigned tl = p->op[1][o] + att;
        opm(0x60 + 8 * o + ch, tl > 127 ? 127 : tl);
    }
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
// 4 compases de entrada y luego A (8) y B (8) en bucle. 16 pasos por compas, 7 cuadros por paso: 129 pulsos por minuto
#define STEP 7
typedef struct { uint8_t root, n[3]; } Chord;    // bajo, y tres notas en el registro medio
static const Chord Am = { 33, {57,60,64} }, F = { 29, {57,60,65} }, C = { 36, {55,60,64} }, G = { 31, {55,59,62} }, Em = { 28, {55,59,64} }, E = { 28, {56,59,64} };
static const Chord *const BARS[20] = { &Am,&F,&C,&G,  &Am,&F,&C,&G, &Am,&F,&G,&Em,  &F,&G,&Am,&C, &F,&G,&E,&E };
// melodia: nota y duracion en pasos; 0 = silencio
static const uint8_t MEL_A[] = { 76,6,74,2,72,4,69,4,  72,6,74,2,69,8,  67,4,72,4,76,6,74,2,  74,12,0,4,
                                 76,6,79,2,81,4,76,4,  77,6,76,2,72,8,  74,4,71,4,74,4,79,4,  76,14,0,2 };
static const uint8_t MEL_B[] = { 81,3,79,3,77,2,76,4,77,4,  79,3,77,3,74,2,71,8,  72,3,76,3,81,2,84,8,  83,4,79,4,76,8,
                                 81,3,79,3,77,2,81,4,84,4,  86,3,83,3,79,2,83,8,  80,4,83,4,88,8,  86,2,84,2,83,4,80,8 };
static const uint8_t ARP[16] = { 0,1,2,4, 2,1,3,2, 0,2,4,2, 5,4,2,1 };          // 0-2 el acorde, 3-5 una octava arriba
static const uint16_t KICK_A = 0x0501, KICK_B = 0x4541, BASS_ON = 0xDDDD;       // un bit por paso

static uint8_t playing, tick, step, bar, mel_len, echo_note[3];
static const uint8_t *mel;
static uint8_t seed = 1;

static void melody(void) {
    if (bar < 4) return;
    if (step == 0 && bar == 4)  mel = MEL_A;
    if (step == 0 && bar == 12) mel = MEL_B;
    uint8_t now = 255;                           // 255: sigue la nota anterior
    if (!mel_len) { now = *mel++; mel_len = *mel++; if (now) on(5, now, 0); else off(5); }
    mel_len--;
    uint8_t e = echo_note[step % 3];             // el eco llega tres pasos despues, mas bajo y algo desafinado
    echo_note[step % 3] = now;
    if (e == 0) off(6); else if (e != 255) on(6, e, 5);
}
static void row(void) {
    const Chord *c = BARS[bar];
    int fill = (bar == 3 || bar == 11 || bar == 19) && step >= 8;
    if (step == 0) for (unsigned i = 0; i < 3; i++) on(1 + i, c->n[i], i == 2 ? 3 : 0);
    if (step == 15) for (unsigned i = 1; i < 4; i++) off(i);
    if (bar >= 1 && BASS_ON >> step & 1) on(0, c->root + ((step & 3) == 2 ? 12u : 0u), 0);
    else off(0);
    unsigned a = ARP[step];
    volume(4, CH[4].vol + (step & 3 ? 6u : 0u));
    on(4, c->n[a % 3] + (a >= 3 ? 24u : 12u), 0);
    melody();
    seed = (uint8_t)(seed * 5 + 77);
    if (bar >= 2) {
        unsigned h = (step & 3) == 0 ? 70 : (step & 1) ? 26u + (seed >> 4) : 48;
        if (step == 14) hit(6, S_OPENHAT, 0, 46, 60); else hit(6, S_HAT, 0, h, h + 10);
        meter[10] = (uint8_t)(h / 5);
    }
    if (bar >= 3 || (bar == 2 && step == 0)) {
        if ((bar & 1 ? KICK_B : KICK_A) >> step & 1) { hit(4, S_KICK, 0, 105, 105); meter[8] = 15; }
        if (fill) {
            static const uint8_t T[8] = { 1,0,1,1, 1,0,1,1 };
            if (T[step - 8]) { hit(5, S_TOM, 1900 - 110 * (step - 8u), 60 + 8 * (15u - step), 60 + 8 * (step - 8u)); meter[9] = 13; }
        } else if (step == 4 || step == 12) { hit(5, S_SNARE, 0, 115, 115); meter[9] = 15; }
    }
    if (++step == 16) { step = 0; if (++bar == 20) bar = 4; }
}
void song_play(int p) {
    for (unsigned c = 0; c < 7; c++) off(c);
    playing = (uint8_t)p; tick = step = bar = mel_len = 0;
    echo_note[0] = echo_note[1] = echo_note[2] = 255;
}
int song_on(void) { return playing; }

// ------------------------------------------------------------------ efectos
static uint8_t bell_at, sv;
void tune_ok(void) { bell_at = 1; }
void sfx(unsigned n) {
    static const uint8_t WHAT[] = { S_MOVE, S_KEY, S_BACK };
    static const uint16_t NOTE[4] = { 1365, 1532, 1624, 1823 };                 // la, si, do, re: suben al moverse deprisa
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
    on(7, side ? 76 : 69, 0);
    hit(2, S_TOM, 0, side ? 0 : 160, side ? 160 : 0);
}
void sound_frame(void) {
    for (unsigned i = 0; i < 12; i++) if (meter[i]) meter[i]--;
    if (duck) {                                  // Jr. habla: los canales que mas suenan bajan 9 dB
        static const uint8_t LOUD[] = { 0, 4, 5 };
        duck--;
        for (unsigned i = 0; i < 3; i++) volume(LOUD[i], CH[LOUD[i]].vol + (duck ? 12u : 0u));
        if (duck > 6) meter[11] = (uint8_t)(8 + (duck * 7 & 7));
    }
    if (bell_at) {                               // la menor subiendo
        static const uint8_t N[4] = { 76, 81, 84, 88 };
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
