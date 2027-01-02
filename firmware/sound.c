// Efectos de Toolbox 2. Cada uno mezcla muestras (PCM) con notas del YM2151, puestas en una cola por cuadros.
// Los sonidos salen del mundo del tubo: desmagnetizado, reles, nieve, sincronismo, conectores, cabezales.
#ifdef HOST
#include "host.h"                                // tools/render_sound: el mismo codigo, para oirlo en segundos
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
enum { GLASS, HAZE, BUZZ, BELL };
static const Patch PATCH[] = {
    // cristal: ataque seco y cola larga
    [GLASS] = { 0x00 | 4, 0xC, 0x00, { {0x07,0x0E,0x01,0x02}, {0x2A,0x34,0x00,0x08}, {0x1F,0x1F,0x1F,0x1F}, {0x0F,0x11,0x0D,0x0E}, {0x0B,0x0D,0x0A,0x0B}, {0x35,0x46,0x35,0x46} } },
    // niebla: entra despacio, para el encendido
    [HAZE]  = { 0x10 | 4, 0xC, 0x20, { {0x31,0x72,0x01,0x71}, {0x22,0x2A,0x00,0x02}, {0x08,0x08,0x09,0x08}, {0x03,0x03,0x02,0x02}, {0x02,0x02,0x02,0x02}, {0x14,0x14,0x14,0x14} } },
    // zumbido: los errores
    [BUZZ]  = { 0x38 | 4, 0xC, 0x00, { {0x01,0x31,0x01,0x71}, {0x12,0x16,0x00,0x02}, {0x1F,0x1F,0x1F,0x1F}, {0x08,0x08,0x0A,0x0A}, {0x04,0x04,0x08,0x08}, {0x2A,0x2A,0x2A,0x2A} } },
    [BELL]  = { 0x00 | 4, 0xC, 0x00, { {0x07,0x0E,0x02,0x01}, {0x26,0x2E,0x00,0x06}, {0x1F,0x1F,0x1F,0x1F}, {0x0B,0x0E,0x09,0x08}, {0x04,0x06,0x04,0x04}, {0x36,0x46,0x36,0x36} } },
};
// canales: 0-3 cristal (se turnan), 4-6 niebla o zumbido, 7 la prueba de altavoces
static uint8_t patch_of[8];
uint8_t meter[12];

static void patch(unsigned ch, unsigned n, unsigned pan, unsigned att) {      // pan: 1 izquierda, 2 derecha, 3 centro; att: 0,75 dB
    const Patch *p = &PATCH[n];
    opm(0x20 + ch, pan << 6 | p->fbcon);
    if (patch_of[ch] != n + 1u) {
        patch_of[ch] = (uint8_t)(n + 1u);
        opm(0x38 + ch, p->pms);
        for (unsigned r = 0; r < 6; r++) if (r != 1)
            for (unsigned o = 0; o < 4; o++) opm(0x40 + 0x20 * r + 8 * o + ch, p->op[r][o]);
    }
    for (unsigned o = 0; o < 4; o++) { unsigned tl = p->op[1][o] + (p->carry >> o & 1 ? att : 0u); opm(0x60 + 8 * o + ch, tl > 127 ? 127 : tl); }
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

// ------------------------------------------------------------------ cola
typedef struct { uint8_t wait, kind, a, b, l, r; } Event;
enum { E_PCM, E_GLASS, E_HAZE, E_BUZZ, E_OFF, E_SAY };
static Event q[24];
static unsigned qn;
static uint8_t glass, pv;
static void run(const Event *e);
static void later(unsigned wait, unsigned kind, unsigned a, unsigned b, unsigned l, unsigned r) {
    Event e = { (uint8_t)(wait - 1u), (uint8_t)kind, (uint8_t)a, (uint8_t)b, (uint8_t)l, (uint8_t)r };
    if (!wait) run(&e);                          // sin espera: suena ya, no en el cuadro siguiente
    else if (qn < sizeof q / sizeof *q) q[qn++] = e;
}
// muestra a, con la altura b (64 = la suya; 128, una octava arriba)
static void pcm(unsigned wait, unsigned s, unsigned pitch, unsigned l, unsigned r) { later(wait, E_PCM, s, pitch, l, r); }
// nota de cristal, con su eco al otro lado
static void ping(unsigned wait, unsigned midi, unsigned att, unsigned echo) {
    later(wait, E_GLASS, midi, 0, att, echo ? 1u : 3u);
    if (echo) { later(wait + 7u, E_GLASS, midi, 3, att + 12u, 2); later(wait + 14u, E_GLASS, midi, 0, att + 22u, 1); }
}
static void run(const Event *e) {
    static const uint8_t KIND[] = { 8, 8, 8, 9, 8, 9, 10, 10, 10, 10, 11, 11, 11 };    // que medidor mueve cada muestra
    switch (e->kind) {
    case E_PCM:   pcm_play(pv, SAMPLE_DATA + SAMPLE[e->a].at, SAMPLE[e->a].len, SAMPLE[e->a].step * e->b / 64u, e->l, e->r);
                  pv = (uint8_t)((pv + 1) % 7); meter[KIND[e->a]] = 15; break;      // voces 0-6; la 7 es de Jr.
    case E_GLASS: patch(glass, GLASS, e->r, e->l); on(glass, e->a, e->b); glass = (glass + 1) & 3; break;
    case E_HAZE:  patch(e->b, HAZE, e->r, e->l); on(e->b, e->a, e->b * 2u); break;
    case E_BUZZ:  patch(e->b, BUZZ, e->r, e->l); on(e->b, e->a, 0); break;
    case E_OFF:   off(e->a); break;
    default:      say(e->a); break;
    }
}

// ------------------------------------------------------------------ efectos
static const uint8_t SCALE[16] = { 93, 91, 88, 86, 84, 81, 79, 76, 74, 72, 69, 67, 64, 62, 60, 57 };     // pentatonica, bajando por la lista
void sfx(unsigned n) {
    unsigned arg = n >> 8;
    static uint8_t turn;
    turn++;
    switch (n & 255) {
    case SFX_POWER:
        pcm(0, S_POWER, 64, 190, 190);
        later(22, E_HAZE, 50, 4, 8, 3); later(30, E_HAZE, 57, 5, 10, 1); later(38, E_HAZE, 64, 6, 12, 2);      // re, la, mi: abierto
        ping(52, 86, 12, 1); later(62, E_SAY, SAY_HELLO, 0, 0, 0);
        for (unsigned c = 4; c < 7; c++) later(120, E_OFF, c, 0, 0, 0);
        break;
    case SFX_MOVE:   pcm(0, S_TICK, 60 + (turn & 3) * 3, 80, 80); ping(0, SCALE[arg & 15], 15, 0); break;
    case SFX_ENTER:  pcm(0, S_RELAY, 76, 90, 90); ping(0, 76, 10, 0); ping(4, 83, 8, 1); break;
    case SFX_BACK:   pcm(0, S_TICK, 40, 110, 110); ping(0, 83, 14, 0); ping(4, 76, 12, 0); break;
    case SFX_TAB:    // la nieve cruza de un lado al otro
        pcm(0, S_CHANNEL, 64, arg ? 30 : 130, arg ? 130 : 30); pcm(4, S_CHANNEL, 74, arg ? 120 : 20, arg ? 20 : 120); pcm(9, S_RELAY, 64, 70, 70); break;
    case SFX_TYPE:   { static const uint8_t P[4] = { 64, 70, 60, 67 }; pcm(0, S_TYPE, P[turn & 3], 120, 120); break; }
    case SFX_ERASE:  pcm(0, S_TYPE, 46, 120, 120); pcm(2, S_COLLAPSE, 150, 40, 40); break;
    case SFX_SWITCH: pcm(0, S_RELAY, 64, 120, 120); break;
    case SFX_LOCK:   pcm(0, S_RELAY, 58, 100, 100); pcm(2, S_LOCK, 64, 90, 90); ping(18, 84, 14, 1); break;
    case SFX_PLUG:   pcm(0, S_PLUG, 64, 150, 150); ping(4, SCALE[11 - (arg & 7)], 8, 0); ping(7, SCALE[11 - (arg & 7)] + 12u, 14, 0); break;
    case SFX_ERROR:
        pcm(0, S_HOLD, 64, 130, 130);
        later(0, E_BUZZ, 45, 4, 10, 1); later(0, E_BUZZ, 46, 5, 10, 2); later(14, E_OFF, 4, 0, 0, 0); later(14, E_OFF, 5, 0, 0, 0); break;
    case SFX_SAVE:   pcm(0, S_DISK, 64, 130, 110); ping(8, 74, 8, 0); ping(13, 81, 8, 0); ping(18, 88, 8, 0); ping(24, 90, 6, 1); break;
    case SFX_DELETE: pcm(0, S_COLLAPSE, 64, 170, 170); ping(3, 62, 12, 0); break;
    }
}
void say(unsigned n) {
    const unsigned s = S_V_HELLO + n;
    pcm_play(7, SAMPLE_DATA + SAMPLE[s].at, SAMPLE[s].len, SAMPLE[s].step, 200, 200);
    meter[11] = 15;
}
void tone_side(int side) { patch(7, BELL, side ? 2 : 1, 8); on(7, side ? 74 : 69, 0); pcm(0, S_PLUG, 64, side ? 0 : 160, side ? 160 : 0); }
void sound_frame(void) {
    for (unsigned i = 0; i < 12; i++) if (meter[i]) meter[i]--;
    unsigned k = 0, n = qn;
    Event now[24];
    unsigned m = 0;
    for (unsigned i = 0; i < n; i++) if (q[i].wait) { q[i].wait--; q[k++] = q[i]; } else now[m++] = q[i];
    qn = k;
    for (unsigned i = 0; i < m; i++) run(&now[i]);
}
void sound_init(void) {
    for (unsigned c = 0; c < 8; c++) off(c);
    opm(0x18, 0xB8);                             // vibrato lento, para la niebla
    opm(0x1B, 2);
    opm(0x19, 0x80 | 24);
}
