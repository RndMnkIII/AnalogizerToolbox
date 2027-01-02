// Oir la cancion sin simular la CPU: el sound.c de verdad, compilado para el PC, tocando el jt51 de verdad.
// Uso: render cuadros salida.raw [accion@cuadro ...]   (say0, say1, say2, ok, move, key, back, stop)
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include "Vjt51.h"
extern "C" {
#include "sound.h"
void opm(unsigned r, unsigned v);
void pcm_play(unsigned v, const int8_t *a, unsigned len, unsigned step, unsigned l, unsigned r);
}
static Vjt51 *m; static FILE *out; static bool ph; static double acc;
static struct { const int8_t *a; double pos, len, step; int l, r; } V[8];
static int volF = 0xC0, volP = 0xC0;
static int sat(int x) { return x > 32767 ? 32767 : x < -32768 ? -32768 : x; }
static void clk() {
    m->cen = 1; m->cen_p1 = ph; ph = !ph;
    m->clk = 1; m->eval(); m->clk = 0; m->eval();
    acc += 48000.0 / 3579545.0;
    if (acc >= 1) { acc -= 1;
        int l = 0, r = 0;
        for (auto &v : V) if (v.a) { int s = v.a[(int)v.pos]; l += s * v.l; r += s * v.r; v.pos += v.step; if (v.pos >= v.len) v.a = nullptr; }
        int16_t o[2] = { (int16_t)sat(((int16_t)m->xleft * volF + sat(l) * volP) >> 8), (int16_t)sat(((int16_t)m->xright * volF + sat(r) * volP) >> 8) };
        fwrite(o, 2, 2, out); }
}
static long used;
static void wr(int a0, unsigned d) { m->cs_n = m->wr_n = 0; m->a0 = a0; m->din = d; clk(); clk(); m->cs_n = m->wr_n = 1; used += 2; while (m->dout & 0x80) { clk(); used++; } }
void opm(unsigned r, unsigned v) { wr(0, r); wr(1, v); }
void pcm_play(unsigned v, const int8_t *a, unsigned len, unsigned step, unsigned l, unsigned r) { V[v] = { a, 0, (double)len, step / 4096.0, (int)l, (int)r }; }
int main(int c, char **v) {
    m = new Vjt51; out = fopen(v[2], "wb"); int n = atoi(v[1]); long worst = 0;
    m->rst = 1; m->cs_n = m->wr_n = 1; for (int i = 0; i < 2000; i++) clk(); m->rst = 0; for (int i = 0; i < 200; i++) clk();
    sound_init(); song_play(1);
    for (int f = 0; f < n; f++) {
        for (int i = 3; i < c; i++) { char *at = strchr(v[i], '@'); if (at && atoi(at + 1) == f) {
            if (!strncmp(v[i], "say", 3)) say(v[i][3] - '0'); else if (!strncmp(v[i], "ok", 2)) tune_ok(); else if (!strncmp(v[i], "move", 4)) sfx(SFX_MOVE);
            else if (!strncmp(v[i], "key", 3)) sfx(SFX_KEY); else if (!strncmp(v[i], "back", 4)) sfx(SFX_BACK); else if (!strncmp(v[i], "stop", 4)) song_play(0); } }
        used = 0; sound_frame(); if (used > worst) worst = used;
        while (used < 59708) { clk(); used++; }                 // 3,58 MHz / 59,95 Hz
    }
    fclose(out); printf("cuadro mas cargado: %.2f ms de 16,7\n", worst / 3579.545);
}
