// Toolbox 2, prototipo: perfiles por core, teclado en pantalla y prueba de sonido.
#include "glyphs.h"
#include <stdint.h>
#include "cores.h"
#include "hw.h"
#include "sound.h"

// ------------------------------------------------------------------ perfil
// El mismo formato que core_<nombre>.bin (framework/docs/08_button_map_and_profiles.md),
// para grabarlo tal cual.
#define NAME_LEN 24
typedef struct {
    uint32_t map[32];                            // 000
    uint32_t settings;                           // 080
    uint8_t  r0[28];
    char     name[NAME_LEN];                     // 0A0
    uint8_t  r1[8];
    uint8_t  sticks[32];                         // 0C0
    uint8_t  r2[28];
    uint8_t  version[4];                         // 0FC
} Profile;
_Static_assert(sizeof(Profile) == 256, "el perfil mide 256 bytes");
#define NPROF 8
#define IDENTITY 0x76543210u
Profile profiles[NPROF];                         // lo que se graba
static uint8_t core_of[NPROF], used[NPROF];      // lo que no

enum { M_DB15 = 1, M_NES = 2, M_SNES = 4, M_PCE = 8, M_PSX = 16, M_N64 = 32 };
#define NCORES (sizeof CORES / sizeof *CORES)
typedef struct { uint8_t code, kind, axes; const char *name; } Pad;   // axes: cuantos ejes tiene
static const Pad PADS[] = { {0x00,0,0,"None"},{0x01,M_DB15,0,"DB15"},{0x02,M_NES,0,"NES"},{0x03,M_SNES,0,"SNES"},
    {0x04,M_PCE,0,"PC Engine 2"},{0x05,M_PCE,0,"PC Engine 6"},{0x11,M_PSX,4,"PSX digital"},{0x13,M_PSX,4,"PSX analog"},{0x15,M_N64,2,"Nintendo 64"} };
#define NPADS (sizeof PADS / sizeof *PADS)
static const char *const VIDEO[] = { "RGBS","RGsB","YPbPr","Y/C NTSC","Y/C PAL","SVGA 0%","SVGA 25%","SVGA 50%","SVGA 75%","SVGA HQ2x" };
// lineas (bits 21:20) y giro (23:22) se eligen juntos: el giro necesita 480 lineas
static const struct { const char *name; uint8_t lines, turn; } PICTURE[] = { { "Native", 0, 0 }, { "480i", 1, 0 }, { "480p", 2, 0 },
    { "480i, turned right", 1, 1 }, { "480i, turned left", 1, 2 }, { "480p, turned right", 2, 1 }, { "480p, turned left", 2, 2 } };
#define NPIC (sizeof PICTURE / sizeof *PICTURE)
static const char *const BTN[] = { "A","B","X","Y","L1","R1","L2","R2" };
static const uint8_t ICON[] = { G_BTN_A, G_BTN_B, G_BTN_X, G_BTN_Y, G_SH_L1, G_SH_R1, G_SH_L2, G_SH_R2 };
static const char *const AXIS[] = { "Left stick, X", "Left stick, Y", "Right stick, X", "Right stick, Y" };

static unsigned bits(uint32_t w, int at, int n) { return w >> at & ((1u << n) - 1); }
static void setbits(uint32_t *w, int at, int n, unsigned v) { *w = (*w & ~(((1u << n) - 1) << at)) | v << at; }
static unsigned pad_index(const Profile *p) {
    for (unsigned i = 0; i < NPADS; i++) if (PADS[i].code == bits(p->settings, 0, 5)) return i;
    return 0;
}

// ---- lo que tiene sentido en el core de este perfil (cores.h). Todo lo que se elige pasa por aqui.
static const Core *core_now(int i) { return &CORES[core_of[i]]; }
static unsigned vid(const Profile *p) { return bits(p->settings, 10, 4); }
static int pad_ok(const Core *c, unsigned i) { return !PADS[i].kind || (PADS[i].kind & c->pads); }
static int video_ok(const Core *c, unsigned v) { return v < 10 && (c->video >> v & 1); }
static unsigned pictures(const Core *c, unsigned v) { return v < 3 ? c->picture[v] : 1; }     // mascara; siempre la nativa
static unsigned pic_index(const Profile *p) {
    for (unsigned i = 1; i < NPIC; i++) if (PICTURE[i].lines == bits(p->settings, 20, 2) && PICTURE[i].turn == bits(p->settings, 22, 2)) return i;
    return 0;
}
static void set_pic(Profile *p, unsigned i) { setbits(&p->settings, 20, 2, PICTURE[i].lines); setbits(&p->settings, 22, 2, PICTURE[i].turn); }
// Al cambiar de core o de salida: lo que ya no vale pasa a la opcion mas cercana. Devuelve que se ha cambiado.
static const char *fit(Profile *p, const Core *c) {
    const char *what = "";
    if (!(pictures(c, vid(p)) >> pic_index(p) & 1)) { set_pic(p, 0); what = "Picture set to Native"; }
    if (!video_ok(c, vid(p))) { setbits(&p->settings, 10, 4, 0); set_pic(p, 0); what = "Video set to RGBS for this core"; }
    if (!pad_ok(c, pad_index(p))) { setbits(&p->settings, 0, 5, 0); what = "SNAC set to None for this core"; }
    return what;
}

// Siempre uno a uno: un boton que se salta conserva el suyo y, si otro se lo ha quedado, recibe
// el que queda libre. Lo mismo que one_to_one() de framework/tools/make_analogizer_map.py.
#define SKIPPED 15
static uint32_t one_to_one(const uint8_t chosen[8]) {
    uint8_t taken[8];
    uint32_t m = 0;
    memset(taken, SKIPPED, 8);
    for (int d = 0; d < 8; d++) if (chosen[d] != SKIPPED) taken[chosen[d]] = (uint8_t)d;
    for (unsigned d = 0; d < 8; d++) {
        unsigned src = chosen[d];
        if (src == SKIPPED) for (src = d; taken[src] != SKIPPED;) src = taken[src];
        m |= src << 4 * d;
    }
    return m;
}

// ------------------------------------------------------------------ pantalla
static void put(int x, int y, unsigned c, unsigned pal) { TEXT[y * 40 + x] = pal << 8 | c; }
static int  text(int x, int y, const char *s, unsigned pal) { while (*s) put(x++, y, (uint8_t)*s++, pal); return x; }
static void fill(int x, int y, int w, int h, unsigned c, unsigned pal) {
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) put(x + i, y + j, c, pal);
}
static void frame(int x, int y, int w, int h) {
    fill(x + 1, y + 1, w - 2, h - 2, ' ', P_TXT);
    fill(x + 1, y, w - 2, 1, G_FR_H, P_LINE); fill(x + 1, y + h - 1, w - 2, 1, G_FR_H, P_LINE);
    fill(x, y + 1, 1, h - 2, G_FR_V, P_LINE); fill(x + w - 1, y + 1, 1, h - 2, G_FR_V, P_LINE);
    put(x, y, G_FR_TL, P_LINE); put(x + w - 1, y, G_FR_TR, P_LINE);
    put(x, y + h - 1, G_FR_BL, P_LINE); put(x + w - 1, y + h - 1, G_FR_BR, P_LINE);
}
static int hint(int x, unsigned icon, const char *s) { put(x, 28, icon, P_AMB); return text(x + 2, 28, s, P_GREY) + 2; }

enum { TAB_PROFILES, TAB_SOUND, NTABS };
enum { LIST, EDIT, KEYS, MAPS, WIZARD };
static int tab, view, cur, field, kx, ky, lower, ask, dirty = 1;
static int mpad = 3, mfield, step;               // mando que se esta mapeando, opcion y paso del asistente
static uint8_t chosen[8];
static char buf[NAME_LEN + 1];
static const char *note_txt = "";

static void header(void) {
    fill(0, 0, 40, 30, ' ', P_TXT);
    for (int i = 0; i < 6; i++)  put(1 + i % 3, 1 + i / 3, G_LOGO + i, P_LOGO);
    for (int i = 0; i < 28; i++) put(5 + i % 14, 1 + i / 14, G_TITLE + i, P_TXT);
    text(20, 1, "TOOLBOX", P_AMB); text(28, 1, "2", P_CYAN); text(20, 2, "prototype", P_GREY);
    static const char *const T[] = { " PROFILES ", " SOUND " };
    put(1, 4, G_KEY_L, P_GREY);
    int x = 3;
    for (int i = 0; i < NTABS; i++) x = text(x, 4, T[i], i == tab ? P_SEL : P_CHIP) + 1;
    put(x, 4, G_KEY_R, P_GREY);
    fill(0, 5, 40, 1, G_FR_H, P_LINE);
}
static void draw_list(void) {
    text(1, 7, "CORE PROFILES", P_CYAN);
    for (int i = 0; i < NPROF; i++) {
        Profile *p = &profiles[i];
        int y = 9 + 2 * i, sel = i == cur;
        if (sel) { put(1, y, G_CAP_L, P_AMB); fill(2, y, 36, 1, ' ', P_SEL); put(38, y, G_CAP_R, P_AMB); }
        if (!used[i]) { text(2, y, "empty", sel ? P_SEL : P_LINE); continue; }
        text(2, y, p->name, sel ? P_SEL : P_TXT);
        int x = text(4, y + 1, CORES[core_of[i]].name, P_GREY);
        if (p->settings & 32) {
            x = text(x + 1, y + 1, PADS[pad_index(p)].name, P_CYAN);
            text(x + 1, y + 1, VIDEO[bits(p->settings, 10, 4)], P_AMB);
        } else text(x + 1, y + 1, "common settings", P_LINE);
    }
    int x = hint(1, G_BTN_A, "Edit");
    if (used[cur]) { x = hint(x, G_BTN_X, "Copy"); hint(x, G_BTN_Y, ask ? "Press again to delete" : "Delete"); }
}

enum { F_NAME, F_CORE, F_OWN, F_PAD, F_VIDEO, F_LINES, F_MAPS, NF };
static void row(int f, int y, const char *label, const char *val, int on) {
    int sel = field == f;
    text(2, y, label, P_GREY);
    if (sel) { put(13, y, G_TRI_L, P_AMB); fill(14, y, 25, 1, ' ', P_SEL); }
    text(15, y, val, sel ? P_SEL : on ? P_TXT : P_LINE);
}
static int custom(const Profile *p, unsigned t) { return p->map[t] || p->sticks[t]; }
static int selectable(int f) {                   // el cursor no para donde no hay nada que elegir
    const Profile *p = &profiles[cur];
    if (f < F_PAD || f > F_LINES) return 1;
    return (p->settings & 32) && (f != F_LINES || pictures(core_now(cur), vid(p)) != 1);
}
static void draw_edit(void) {
    Profile *p = &profiles[cur];
    const Core *c = core_now(cur);
    int own = (p->settings & 32) != 0;
    text(1, 7, "EDIT PROFILE", P_CYAN);
    int x = text(15, 7, "core_", P_LINE); x = text(x, 7, c->file, P_LINE); text(x, 7, ".bin", P_LINE);
    row(F_NAME, 9, "Name", p->name, 1);
    row(F_CORE, 11, "Core", c->name, 1);
    row(F_OWN, 13, "Settings", own ? "For this core" : "Common to all cores", 1);
    row(F_PAD, 14, "SNAC", PADS[pad_index(p)].name, own);
    row(F_VIDEO, 15, "Video", VIDEO[bits(p->settings, 10, 4)], own);
    row(F_LINES, 16, "Picture", PICTURE[pic_index(p)].name, own && pictures(c, vid(p)) != 1);
    row(F_MAPS, 18, "Buttons", "Map controllers", 1);
    int y = 20;
    for (unsigned i = 1; i < NPADS; i++) if (pad_ok(c, i) && custom(p, PADS[i].code) && y < 25) { put(15, y, G_I_OK, P_AMB); text(17, y++, PADS[i].name, P_GREY); }
    if (y == 20) text(15, y, "all with default map", P_LINE);
    if (c->reads < 3) { put(2, 25, G_I_WARN, P_RED); text(4, 25, "Needs a core update to read profiles", P_RED); }
    if (*note_txt) text(2, 26, note_txt, P_AMB);
    x = field == F_NAME ? hint(1, G_BTN_A, "Rename") : field == F_MAPS ? hint(1, G_BTN_A, "Open") : hint(1, G_D_L, "Change");
    hint(x, G_BTN_B, "Back");
}

// ---- mapas de un mando: elegir mando, asistente de botones, ejes y volver al mapa por defecto
enum { MF_PAD, MF_MAP, MF_AXIS, MF_RESET = MF_AXIS + 4, NMF };
static int axes_of(unsigned pad) { return core_now(cur)->sticks ? PADS[pad].axes : 0; }
static int mf_shown(int f) { return f < MF_AXIS || f == MF_RESET || f - MF_AXIS < axes_of((unsigned)mpad); }
static void icon(int x, int y, unsigned b, unsigned pal) { put(x, y, ICON[b], pal); if (b == 5) put(x + 1, y, 0x7F, pal); else if (b > 3) put(x + 1, y, ICON[b] + 1u, pal); }
static void mrow(int f, int y, const char *label, unsigned pal) {
    int sel = mfield == f && view == MAPS;
    if (sel) { put(1, y, G_CAP_L, P_AMB); fill(2, y, 21, 1, ' ', P_SEL); put(23, y, G_CAP_R, P_AMB); }
    text(2, y, label, sel ? P_SEL : pal);
}
static void draw_maps(void) {
    Profile *p = &profiles[cur];
    const Pad *d = &PADS[mpad];
    uint32_t m = p->map[d->code] ? p->map[d->code] : IDENTITY;
    unsigned ax = p->sticks[d->code];
    text(1, 7, "CONTROLLER MAP", P_CYAN); text(17, 7, p->name, P_LINE);
    mrow(MF_PAD, 9, d->name, P_TXT); put(25, 9, G_TRI_L, P_AMB); put(26, 9, G_TRI_R, P_AMB);
    text(28, 9, custom(p, d->code) ? "custom" : "default", custom(p, d->code) ? P_AMB : P_GREY);
    mrow(MF_MAP, 11, "Map the buttons", P_TXT);
    int na = axes_of((unsigned)mpad);
    if (na) text(2, 13, "Sticks that move the d-pad", P_GREY);
    for (int i = 0; i < na; i++) {
        mrow(MF_AXIS + i, 14 + i, AXIS[i], P_TXT);
        if (ax & 128) { int on = ax >> i & 1; for (int k = 0; k < 2; k++) put(25 + k, 14 + i, (on ? G_TOG_ON : G_TOG_OFF) + k, on ? P_AMB : P_LINE); }
        else text(25, 14 + i, "as the core", P_LINE);
    }
    mrow(MF_RESET, 19, "Back to default", custom(p, d->code) ? P_TXT : P_LINE);
    text(1, 21, "core", P_GREY); text(1, 24, "controller", P_GREY);
    for (unsigned i = 0; i < 8; i++) {
        unsigned src = bits(m, 4 * (int)i, 4);
        icon(2 + 4 * (int)i, 22, i, P_TXT); icon(2 + 4 * (int)i, 25, src, src != i ? P_AMB : P_GREY);
        put(2 + 4 * (int)i, 23, G_FR_V, src != i ? P_AMB : P_LINE);
    }
    if (*note_txt && view == MAPS) text(2, 27, note_txt, P_AMB);
    if (view != MAPS) return;
    int x = mfield == MF_PAD ? hint(1, G_D_L, "Controller") : hint(1, G_BTN_A, mfield == MF_MAP ? "Start" : mfield == MF_RESET ? "Reset" : "Yes / no");
    hint(x, G_BTN_B, "Back");
}
static void draw_wizard(void) {
    frame(3, 10, 34, 17);
    text(5, 11, "MAP THE BUTTONS", P_CYAN); text(22, 11, PADS[mpad].name, P_GREY);
    text(5, 13, "For the core's button", P_TXT); icon(27, 13, (unsigned)step, P_AMB);
    text(5, 14, "press one on the controller", P_TXT);
    for (int i = 0; i < 8; i++) {
        int x = 6 + 16 * (i / 4), y = 16 + i % 4;
        icon(x, y, (unsigned)i, i == step ? P_AMB : i < step ? P_TXT : P_LINE);
        put(x + 3, y, G_TRI_L, i == step ? P_AMB : P_LINE);
        if (i == step) text(x + 5, y, "?", P_AMB);
        else if (i < step) { if (chosen[i] == SKIPPED) text(x + 5, y, "skipped", P_GREY); else icon(x + 5, y, chosen[i], P_TXT); }
    }
    if (*note_txt) { put(5, 21, G_I_WARN, P_RED); text(7, 21, note_txt, P_RED); }
    put(5, 23, G_KEY_START, P_AMB); text(7, 23, "Skip", P_GREY); put(13, 23, G_KEY_SEL, P_AMB); text(15, 23, "Skip the rest", P_GREY);
    put(5, 25, G_D_L, P_AMB); text(7, 25, "Previous", P_GREY); put(17, 25, G_D_D, P_AMB); text(19, 25, "Cancel", P_GREY);
}

static const char KEYMAP[4][11] = { "1234567890", "QWERTYUIOP", "ASDFGHJKL-", "ZXCVBNM.'&" };
static char key_at(int x, int y) { char c = KEYMAP[y][x]; return lower && c >= 'A' && c <= 'Z' ? c + 32 : c; }
static void draw_keys(void) {
    frame(3, 11, 34, 15);
    text(5, 12, "Profile name", P_CYAN);
    unsigned n = slen(buf);
    for (int i = 0; i < NAME_LEN; i++) put(6 + i, 14, (unsigned)i < n ? (uint8_t)buf[i] : '_', (unsigned)i < n ? P_TXT : (unsigned)i == n ? P_AMB : P_LINE);
    for (int y = 0; y < 4; y++) for (int x = 0; x < 10; x++) {
        int sel = x == kx && y == ky, px = 5 + 3 * x, py = 16 + 2 * y;
        put(px, py, sel ? G_CAP_L : ' ', sel ? P_AMB : P_TXT);
        put(px + 1, py, (uint8_t)key_at(x, y), sel ? P_SEL : P_TXT);
        put(px + 2, py, sel ? G_CAP_R : ' ', sel ? P_AMB : P_TXT);
    }
    int x = 5;
    static const struct { uint8_t icon; const char *s; } H[] = { {G_BTN_A,"Key"},{G_BTN_B,"Del"},{G_BTN_X,"aA"},{G_BTN_Y,"Space"},{G_KEY_START,"OK"} };
    for (int i = 0; i < 5; i++) { put(x, 24, H[i].icon, P_AMB); x = text(x + 1, 24, H[i].s, P_GREY) + 1; }
}

static int snd, fx;
enum { SN_FX, SN_JR, SN_LEFT, SN_RIGHT, SN_VOLM, SN_VOLE, NSND };
static const char *const SND[] = { "", "Jr.'s voice", "Left channel", "Right channel", "Synth volume", "Sample volume" };
static const char *const FXN[NSFX] = { "Degauss", "Glass tick", "Enter", "Back", "Channel hop", "Key", "Erase", "Relay", "Sync lock", "Connector", "Rolling", "Disk write", "Tube off" };
static void draw_sound(void) {
    text(1, 7, "SOUND", P_CYAN); text(8, 7, "the CRT effects kit", P_LINE);
    for (int i = 0; i < NSND; i++) {
        int y = 9 + 2 * i, sel = i == snd;
        if (sel) { put(1, y, G_CAP_L, P_AMB); fill(2, y, 18, 1, ' ', P_SEL); put(20, y, G_CAP_R, P_AMB); }
        text(2, y, i == SN_FX ? FXN[fx] : SND[i], sel ? P_SEL : P_TXT);
        if (i == SN_FX) { text(16, y, "/13", sel ? P_SEL : P_LINE); put(14, y, fx >= 9 ? '1' : ' ', sel ? P_SEL : P_LINE); put(15, y, (uint8_t)('0' + (fx + 1) % 10), sel ? P_SEL : P_LINE); }
        if (i >= SN_VOLM) {
            unsigned v = (IO_VOLUME >> (i == SN_VOLM ? 0 : 8) & 255) / 32;
            for (unsigned k = 0; k < 8; k++) put(25 + (int)k, y, k < v ? G_BAR_ON : G_BAR_OFF, k < v ? P_AMB : P_LINE);
        }
    }
    text(25, 16, "FM", P_GREY); text(34, 16, "PCM", P_GREY);
    text(2, 25, "YM2151, 8 channels + PCM, 8 voices", P_GREY);
    if (snd < SN_VOLM) hint(1, G_BTN_A, snd == SN_FX ? "Play   </> Choose" : "Play"); else hint(1, G_D_L, "Change");
}
static void draw_meters(void) {                  // en cada cuadro, solo lo que cambia
    static const uint8_t X[12] = { 25, 26, 27, 28, 29, 30, 31, 32, 34, 35, 36, 37 };
    for (int i = 0; i < 12; i++) for (int k = 0; k < 8; k++) {
        int lit = 2 * k < meter[i];
        put(X[i], 15 - k, lit ? G_BAR_ON : ' ', k > 5 ? P_RED : i < 8 ? P_CYAN : P_AMB);
    }
}
static void draw(void) {
    header();
    if (tab == TAB_SOUND) draw_sound();
    else if (view == LIST) draw_list();
    else if (view >= MAPS) { draw_maps(); if (view == WIZARD) draw_wizard(); }
    else { draw_edit(); if (view == KEYS) draw_keys(); }
}

// ------------------------------------------------------------------ logica
static void new_profile(int i, const char *name, unsigned core) {
    memset(&profiles[i], 0, sizeof *profiles);
    memcpy(profiles[i].name, name, slen(name));
    memcpy(profiles[i].version, "AM\1", 4);                                      // version 1.0
    core_of[i] = (uint8_t)core; used[i] = 1;
}
static unsigned cycle(unsigned v, int d, unsigned n) { return (v + n + (unsigned)d) % n; }
static int supported(unsigned pad) { return pad_ok(core_now(cur), pad); }

// Recorrer la lista de cores no estropea nada: cada uno se ajusta desde lo que el usuario queria, y
// al volver a un core que lo admite, reaparece.
static uint32_t wanted;
static void change(Profile *p, int d) {
    uint32_t *s = &p->settings;
    const Core *c = core_now(cur);
    note_txt = "";
    if (field == F_CORE) { core_of[cur] = (uint8_t)cycle(core_of[cur], d, NCORES); p->settings = wanted; note_txt = fit(p, core_now(cur)); return; }
    if (field == F_OWN) { *s ^= 32; fit(p, c); }
    else if (field == F_PAD) { unsigned i = pad_index(p); do i = cycle(i, d, NPADS); while (!pad_ok(c, i)); setbits(s, 0, 5, PADS[i].code); }
    else if (field == F_VIDEO) {
        unsigned v = vid(p);
        do v = cycle(v, d, 10); while (!video_ok(c, v));
        setbits(s, 10, 4, v);
        note_txt = fit(p, c);
        if (c->video_some >> v & 1) note_txt = "Not in every game of this core";
        else if (v >= 5) note_txt = "31 kHz: not for 15 kHz CRTs";
    } else if (field == F_LINES) {
        unsigned i = pic_index(p), m = pictures(c, vid(p));
        do i = cycle(i, d, NPIC); while (!(m >> i & 1));
        set_pic(p, i);
        if (c->picture_some >> i & 1) note_txt = "Not in every game of this core";
        else if (PICTURE[i].lines == 2) note_txt = "31 kHz: not for 15 kHz CRTs";
    }
    wanted = *s;
}
static void maps_input(uint32_t k, int dx, int dy) {
    Profile *p = &profiles[cur];
    unsigned t = PADS[mpad].code;
    if (dy) { do mfield = (int)cycle((unsigned)mfield, dy, NMF); while (!mf_shown(mfield)); note_txt = ""; sfx(SFX_MOVE | (unsigned)mfield << 8); }
    if (dx && mfield == MF_PAD) { do mpad = (int)cycle((unsigned)mpad, dx, NPADS); while (!mpad || !supported((unsigned)mpad)); sfx(SFX_SWITCH); }
    if (k & K_A) {
        note_txt = "";
        if (mfield == MF_MAP) { memset(chosen, SKIPPED, 8); step = 0; view = WIZARD; sfx(SFX_ENTER); }
        else if (mfield == MF_RESET) { p->map[t] = 0; p->sticks[t] = 0; note_txt = "Default map"; sfx(SFX_DELETE); }
        else if (mfield >= MF_AXIS) { p->sticks[t] = (uint8_t)((p->sticks[t] | 128) ^ (1u << (mfield - MF_AXIS))); sfx(SFX_SWITCH); }
    }
    if (k & K_B) { view = EDIT; note_txt = ""; sfx(SFX_BACK); }
}
static void wizard_input(uint32_t k) {
    static char msg[32];
    note_txt = "";
    if (k & K_DOWN) { view = MAPS; sfx(SFX_BACK); return; }                       // cancelar: no cambia nada
    if (k & K_LEFT) { if (step) chosen[--step] = SKIPPED; sfx(SFX_BACK); return; }
    if (k & K_SELECT) step = 8;
    else if (k & K_START) { chosen[step++] = SKIPPED; sfx(SFX_MOVE | (unsigned)step << 8); }
    else for (unsigned b = 0; b < 8; b++) if (k >> (4 + b) & 1) {
        for (int i = 0; i < step; i++) if (chosen[i] == b) {
            memset(msg, 0, sizeof msg);
            memcpy(msg, BTN[b], slen(BTN[b])); memcpy(msg + slen(msg), " is already used for ", 21); memcpy(msg + slen(msg), BTN[i], slen(BTN[i]));
            note_txt = msg; sfx(SFX_ERROR); return;
        }
        sfx(SFX_PLUG | (unsigned)step << 8); chosen[step++] = (uint8_t)b;
        break;
    }
    if (step == 8) { profiles[cur].map[PADS[mpad].code] = one_to_one(chosen); view = MAPS; note_txt = "Map saved in the profile"; sfx(SFX_SAVE); }
}
static void input(uint32_t k) {
    Profile *p = &profiles[cur];
    int dx = (k & K_RIGHT) ? 1 : (k & K_LEFT) ? -1 : 0, dy = (k & K_DOWN) ? 1 : (k & K_UP) ? -1 : 0;
    if (view < KEYS && (k & (K_L1 | K_R1))) { tab = (int)cycle((unsigned)tab, k & K_R1 ? 1 : -1, NTABS); sfx(SFX_TAB | (k & K_R1 ? 0u : 256u)); return; }
    if (tab == TAB_SOUND) {
        if (dy) { snd = (int)cycle((unsigned)snd, dy, NSND); sfx(SFX_MOVE | (unsigned)snd << 8); }
        if (dx && snd == SN_FX) { fx = (int)cycle((unsigned)fx, dx, NSFX); sfx((unsigned)fx); }              // elegir ya es oirlo
        if (dx && snd >= SN_VOLM) {
            int sh = snd == SN_VOLM ? 0 : 8, v = (int)(IO_VOLUME >> sh & 255) + 32 * dx;
            v = v < 0 ? 0 : v > 255 ? 255 : v & ~31;
            IO_VOLUME = (IO_VOLUME & ~(255u << sh)) | (unsigned)v << sh; sfx(SFX_ENTER);
        }
        if (k & K_A) {
            static uint8_t n;
            if (snd == SN_FX) sfx((unsigned)fx);
            else if (snd == SN_JR) { say(n); n = (uint8_t)((n + 1) % 3); }
            else if (snd < SN_VOLM) tone_side(snd - SN_LEFT);
        }
        return;
    }
    if (view == MAPS) { maps_input(k, dx, dy); return; }
    if (view == WIZARD) { wizard_input(k); return; }
    if (view == LIST) {
        if (dy) { cur = (int)cycle((unsigned)cur, dy, NPROF); ask = 0; sfx(SFX_MOVE | (unsigned)cur << 8); }
        if (k & K_A) {
            if (!used[cur]) { new_profile(cur, "New profile", 0); sfx(SFX_PLUG); } else sfx(SFX_ENTER);
            view = EDIT; field = 0; ask = 0; wanted = p->settings; note_txt = "";
        }
        if (k & K_X && used[cur]) for (int i = 0; i < NPROF; i++) if (!used[i]) { profiles[i] = *p; used[i] = 1; core_of[i] = core_of[cur]; cur = i; sfx(SFX_SAVE); break; }
        if (k & K_Y && used[cur]) { if (ask) { used[cur] = 0; ask = 0; sfx(SFX_DELETE); } else { ask = 1; sfx(SFX_SWITCH); } }
    } else if (view == EDIT) {
        if (dy) { do field = (int)cycle((unsigned)field, dy, NF); while (!selectable(field)); sfx(SFX_MOVE | (unsigned)field << 8); }
        if (dx) { change(p, dx); sfx(field >= F_VIDEO && field != F_MAPS ? SFX_LOCK : SFX_SWITCH); }
        if (k & K_A && field == F_MAPS) {
            view = MAPS; mfield = MF_PAD; note_txt = ""; sfx(SFX_ENTER);
            mpad = p->settings & 32 ? (int)pad_index(p) : mpad;                   // se abre por el mando del perfil
            while (!mpad || !supported((unsigned)mpad)) mpad = (int)cycle((unsigned)mpad, 1, NPADS);
        }
        if (k & K_A && field == F_NAME) { memset(buf, 0, sizeof buf); memcpy(buf, p->name, NAME_LEN); kx = ky = lower = 0; view = KEYS; sfx(SFX_ENTER); }
        if (k & K_B) { view = LIST; sfx(SFX_BACK); }
    } else {
        unsigned n = slen(buf);
        if (dx) kx = (int)cycle((unsigned)kx, dx, 10);
        if (dy) ky = (int)cycle((unsigned)ky, dy, 4);
        if (dx || dy) sfx(SFX_MOVE | (unsigned)(kx + ky) << 8);
        if (k & K_X) { lower ^= 1; sfx(SFX_SWITCH); }
        if (k & (K_A | K_Y) && n < NAME_LEN) { buf[n] = k & K_A ? key_at(kx, ky) : ' '; sfx(SFX_TYPE); }
        if (k & K_B && n) { buf[n - 1] = 0; sfx(SFX_ERASE); }
        if (k & K_START) { if (n) { memcpy(p->name, buf, NAME_LEN); sfx(SFX_SAVE); } view = EDIT; }
    }
}

static unsigned find(const char *file) {
    for (unsigned i = 0; i < NCORES; i++) {
        const char *a = CORES[i].file, *b = file;
        while (*a && *a == *b) a++, b++;
        if (*a == *b) return i;
    }
    return 0;
}

int main(void) {
    uint32_t old = 0, f = IO_FRAME, rep = 0;
    new_profile(0, "Salon N64", find("worldrally"));
    profiles[0].settings = 0x20 | 0x15 | 2 << 6 | 2 << 10 | 1 << 20;            // N64, YPbPr 480i
    profiles[0].sticks[0x15] = 0x81;                                             // solo el eje X, como World Rally
    new_profile(1, "Arcade stick", find("neogeo"));
    profiles[1].settings = 0x20 | 0x01 | 2 << 6;
    new_profile(2, "X Board", find("segaxboard"));
    sound_init();
    sfx(SFX_POWER);
    for (;;) {
        while (IO_FRAME == f) {}
        f = IO_FRAME;
        sound_frame();
        uint32_t k = IO_KEYS, hit = k & ~old;
        rep = (k & 15) && k == old ? rep + 1 : 0;                               // la cruceta se repite
        if (rep > 20 && rep % 5 == 0) hit |= k & 15;
        old = k;
        if (hit) { input(hit); dirty = 1; }
        if (dirty) { draw(); dirty = 0; }
        if (tab == TAB_SOUND) draw_meters();
    }
}
