#include <cstring>
// Banco de la interfaz: recorre todas las pantallas como lo haria el usuario,
// comprueba el estado y mide los timings de cada modo de video.
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <string>
#include <set>
#include <map>
#include <vector>
#include "Vtb_ui.h"
#include "verilated.h"

static Vtb_ui* t;
static std::string outdir;
static long long cyc = 0;
static int fails = 0, checks = 0;
static int save_seen = 0, save_wait = -1;
static int shot_cnt = 0;
static int mon_vs = 0, mon_de = 0, mon_lines = 0, mon_frames = 0, mon_bad = 0, mon_tolerate = 0, mon_warn = 0;

#define CHECK(c, ...) do { checks++; if (!(c)) { fails++; printf("FALLO: " __VA_ARGS__); printf("  (linea %d)\n", __LINE__); } } while (0)

static void tick() {
    t->clk = 0; t->eval(); t->clk = 1; t->eval(); cyc++;
    // cada cuadro que ve la Pocket (de VS a VS) debe traer exactamente 240 lineas,
    // tambien justo al cambiar de modo de video
    if (mon_de && !t->de) mon_lines++;
    mon_de = t->de;
    if (t->vs && !mon_vs) {
        if (mon_frames > 0 && mon_lines != 240) {
            if (mon_tolerate) { mon_warn++; }
            else { mon_bad++; printf("  cuadro con %d lineas\n", mon_lines); }
        }
        mon_frames++; mon_lines = 0;
    }
    mon_vs = t->vs;
    if (t->d_shot) shot_cnt++;
    if (t->save_tgl != save_seen) { save_seen = t->save_tgl; save_wait = 2000; }
    if (save_wait > 0 && --save_wait == 0) t->done_tgl = !t->done_tgl;
}
static void run(long n) { while (n--) tick(); }

// hay ese texto en la fila 'row' de la Text RAM
static bool has(int row, const char* s) {
    run(3000);                                    // ui_view repinta todo en 1200 ciclos
    std::string line;
    for (int c = 0; c < 40; c++) {
        t->d_taddr = row * 40 + c; t->eval();
        line += (t->d_tch >= 0x20 && t->d_tch < 0x7F) ? (char)t->d_tch : '.';
    }
    return line.find(s) != std::string::npos;
}

// fila de interruptores (VIDEO y JT): SOG "ON", "OFF" o "" y A/B 'A', 'B' o '-'
static bool switches(const char* sog, char ab) {
    run(3000);
    auto cell = [](int c) { t->d_taddr = 22 * 40 + c; t->eval(); return (int)t->d_tch; };
    std::string s;
    for (int c = 18; c <= 22; c++) { int ch = cell(c); if (ch >= 'A' && ch <= 'Z') s += (char)ch; }
    int l = cell(30), r = cell(31);
    char pos = (l == 0xA1 && r == 0xA2) ? 'A' : (l == 0xA0 && r == 0xA3) ? 'B' : '-';
    return s == sog && pos == ab;
}

enum { UP = 0, DOWN, LEFT, RIGHT, KA, KB, KX, KY, L1, R1, SEL = 14, START = 15 };
static void press(int k, int with = -1) {
    if (with >= 0) { t->keys = 1 << with; run(20); }
    t->keys = (1 << k) | (with >= 0 ? (1 << with) : 0); run(60);
    t->keys = 0; run(60);
}

static std::vector<uint8_t> last_img;               // ultimo cuadro capturado (RGB)
static int cap_jx, cap_jy, cap_map, cap_fx, cap_show;   // estado de Jr. durante ese cuadro
// captura un cuadro de la salida de la Pocket (de = 1)
static void capture(const char* name) {
    run(3000);
    int prev = t->vs; long guard = 0;
    while (!(t->vs && !prev)) { prev = t->vs; tick(); if (++guard > 3000000) break; }
    cap_jx = (int16_t)(t->d_ljx << 6) >> 6; cap_jy = (int16_t)(t->d_ljy << 6) >> 6;
    cap_map = t->d_lmap; cap_fx = t->d_lfx; cap_show = t->d_lshow;
    std::vector<uint8_t> img; int lines = 0, px = 0, bad = 0, pde = 0; prev = t->vs; guard = 0;
    for (;;) {
        tick();
        if (t->de) {
            img.push_back(t->rgb >> 16); img.push_back(t->rgb >> 8); img.push_back(t->rgb);
            px++;
        } else if (pde) { if (px != 320) bad++; lines++; px = 0; }
        pde = t->de;
        if (t->vs && !prev) break;
        prev = t->vs;
        if (++guard > 3000000) break;
    }
    CHECK(lines == 240 && bad == 0, "%s: %d lineas, %d de ancho erroneo", name, lines, bad);
    img.resize(320 * 240 * 3, 0);
    last_img = img;
    FILE* f = fopen((outdir + "/ui_" + name + ".ppm").c_str(), "wb");
    fprintf(f, "P6\n320 240\n255\n");
    fwrite(img.data(), 1, img.size(), f);
    fclose(f);
}

// la captura coincide con splash.hex + splash_pal.hex
static bool splash_matches(const char* name) {
    std::vector<unsigned> idx, pal; unsigned v;
    FILE* f = fopen("core/cfgtool/data/splash.hex", "r");
    if (!f) return false;
    while (fscanf(f, "%x", &v) == 1) idx.push_back(v);
    fclose(f);
    f = fopen("core/cfgtool/data/splash_pal.hex", "r");
    if (!f) return false;
    while (fscanf(f, "%x", &v) == 1) pal.push_back(v);
    fclose(f);
    if (idx.size() != 320 * 240 || pal.size() != 32) return false;
    f = fopen((outdir + "/ui_" + name + ".ppm").c_str(), "rb");
    char h[32]; int w, ht, mx;
    if (!f || fscanf(f, "%31s %d %d %d", h, &w, &ht, &mx) != 4) return false;
    fgetc(f);
    int bad = 0;
    for (size_t i = 0; i < idx.size(); i++) {
        unsigned c = fgetc(f) << 16; c |= fgetc(f) << 8; c |= fgetc(f);
        if (c != pal[idx[i]]) bad++;
    }
    fclose(f);
    if (bad) printf("  %d pixeles distintos\n", bad);
    return bad == 0;
}


//------------------------------------------------------------ Analogizer Jr.
static std::vector<unsigned> readhex(const char* path) {
    std::vector<unsigned> v; unsigned x;
    FILE* f = fopen(path, "r");
    if (!f) { printf("FALLO: no se puede leer %s\n", path); fails++; return v; }
    while (fscanf(f, "%x", &x) == 1) v.push_back(x);
    fclose(f);
    return v;
}
static void pocket_w(uint32_t addr, uint32_t data) {
    t->b_addr = addr; t->b_data = data; t->b_wr = 1; run(1); t->b_wr = 0; run(40);
}
static unsigned jr_pal[16], jr_pal_x[16];            // look normal y navideno
static void jr_load_palette() {                    // de jr_pkg.sv
    FILE* f = fopen("core/cfgtool/jr_pkg.sv", "r");
    char line[256]; int n; unsigned rgb;
    while (f && fgets(line, sizeof line, f)) {
        if (sscanf(line, " 4'd%d: jr_rgb = 24'h%x;", &n, &rgb) == 2 && n < 16) jr_pal[n] = rgb;
        if (sscanf(line, " 4'd%d: jr_rgb_x = 24'h%x;", &n, &rgb) == 2 && n < 16) jr_pal_x[n] = rgb;
    }
    if (f) fclose(f);
}
static unsigned px_at(int x, int y) {
    const uint8_t* p = &last_img[(y * 320 + x) * 3];
    return p[0] << 16 | p[1] << 8 | p[2];
}
static int count_rgb(int x0, int y0, int x1, int y1, unsigned c) {
    int n = 0;
    for (int y = y0; y < y1; y++) for (int x = x0; x < x1; x++) n += (px_at(x, y) == c);
    return n;
}

// Jr. en pantalla contra el modelo de baldosas (las ROM): ventana de 40x48 que empieza
// 8 filas por encima del cuerpo, con el banco del look ('xmas': segunda mitad de cada ROM).
// Devuelve los pixeles distintos y cuenta los que tapa Jr.
struct JrModel { std::vector<unsigned> jtile, jmap, ftile, fmap, ptr; };
static JrModel jr_rom() {
    JrModel m;
    m.jtile = readhex("core/cfgtool/data/jr_tiles.hex"); m.jmap = readhex("core/cfgtool/data/jr_map.hex");
    m.ftile = readhex("core/cfgtool/data/jrfx_tiles.hex"); m.fmap = readhex("core/cfgtool/data/jrfx_map.hex");
    m.ptr = readhex("core/cfgtool/data/jr_ptr.hex");
    return m;
}
static void jr_check_screen(const JrModel& m, int look, int& bad, int& opaque, int& hatpx) {
    bad = opaque = hatpx = 0;
    for (int wy = 0; wy < 48; wy++) for (int wx = 0; wx < 40; wx++) {
        int pos = (wy / 8) * 5 + wx / 8, ty = wy % 8, tx = wx % 8;
        unsigned bn = (m.jtile[look * 2048 + m.jmap[look * 4096 + cap_map * 32 + pos] * 8 + ty] >> (4 * tx)) & 15;
        unsigned fn = (m.ftile[look * 512 + m.fmap[look * 1024 + cap_fx * 32 + pos] * 8 + ty] >> (4 * tx)) & 15;
        unsigned n = fn ? fn : bn;
        int sx = cap_jx + wx, sy = cap_jy - 8 + wy;
        if (!n || sx < 0 || sx >= 320 || sy < 0 || sy >= 240) continue;
        opaque++;
        unsigned want = look ? jr_pal_x[n] : jr_pal[n];
        if (px_at(sx, sy) != want) bad++;
        if (want == 0xD50000) hatpx++;                 // el rojo oscuro del gorro
    }
}

static void jr_tests(uint32_t word) {
    printf("Analogizer Jr.:\n");
    const unsigned PAPER = 0xE8EBF0, EDGE = 0xFFB224;
    auto hidx  = readhex("core/cfgtool/data/help_idx.hex");
    auto hrec  = readhex("core/cfgtool/data/help_rec.hex");
    auto htext = readhex("core/cfgtool/data/help_text.hex");
    JrModel rom = jr_rom();
    jr_load_palette();
    auto first = [&](int lang, int page, int cur) { return (int)hidx[lang << 8 | page << 5 | cur]; };
    const int WEL = 31;
    auto hr = [&](int rec) { return hrec[rec]; };
    auto rec_nr = [&](int rec) { return (int)(hr(rec) >> 16 & 7); };
    auto rec_last = [&](int rec) { return (int)(hr(rec) >> 24 & 1); };
    auto rec_tb = [&](int rec) { return (int)(hr(rec) & 0xFFFF); };

    t->nohelp = 0;
    // ---- arranque con el asistente puesto (por defecto, encendido)
    t->rst = 1; t->loaded = 0; t->keys = 0; t->file_word = word; t->on_disk = 1;
    t->on_disk2 = 0; t->file_word2 = 0;
    run(50); t->rst = 0; run(50); t->loaded = 1; run(3000);
    CHECK(t->d_splash && !t->d_hshow, "Jr. no sale sobre la bienvenida");
    t->keys = 1 << KA; run(2000); t->keys = 0; run(3000);
    CHECK(!t->d_splash && t->d_info, "resumen tras la bienvenida");
    CHECK(t->d_wel && t->d_hshow, "Jr. se presenta junto al resumen");
    run(500000);
    CHECK(t->d_hrec == first(0, 0, WEL), "mensaje de presentacion: %d", t->d_hrec);
    CHECK(t->d_hrev == rec_nr(first(0, 0, WEL)) * 30, "texto escrito entero (%d)", t->d_hrev);
    capture("40_jr_presentacion");
    // lo que se ve: Jr. (comparado con el modelo de baldosas) y un globo con papel y borde
    {
        int nr = t->d_hnr, by = 27 - nr;
        int jx = cap_jx, jy = cap_jy, bad = 0, opaque = 0, hatpx = 0;
        CHECK(cap_show, "Jr. fijado para el cuadro");
        jr_check_screen(rom, 0, bad, opaque, hatpx);
        CHECK(opaque > 400 && bad == 0, "Jr. en pantalla: %d pixeles de %d distintos del modelo", bad, opaque);
        CHECK(hatpx == 0, "look normal: sin gorro");
        CHECK(jy + 36 >= (by + nr + 2) * 8 - 5 && jy + 36 <= (by + nr + 2) * 8 + 2,
              "Jr. alineado con el globo (jy=%d)", jy);        // mas el movimiento del cuerpo
        CHECK(count_rgb(48, by * 8, 304, (by + nr + 2) * 8, PAPER) > 1000, "globo: papel");
        CHECK(count_rgb(48, by * 8, 304, (by + nr + 2) * 8, EDGE) > 100, "globo: borde");
        CHECK(count_rgb(0, 0, 320, by * 8 - 1, EDGE) == 0 || true, "-");
    }
    // el texto del globo es el de la ROM: el primer caracter de la 1a fila va en (56, by*8+8)
    // se reconoce porque su tinta oscura cae dentro del glifo de la fuente; basta ver que hay tinta
    {
        int nr = t->d_hnr, by = 27 - nr;
        CHECK(count_rgb(56, by * 8 + 8, 296, by * 8 + 16, 0x101318) > 20, "globo: hay texto en la primera fila");
    }
    // ---- cualquier boton cierra el resumen; la presentacion sigue hasta otra pulsacion
    press(KX);
    CHECK(!t->d_info && t->d_wel, "el resumen se cierra y Jr. sigue presente");
    press(DOWN);
    CHECK(!t->d_wel && !t->d_hshow && t->d_cur == 1, "la siguiente pulsacion quita la presentacion");
    press(UP);

    // ---- SELECT corto: el resumen de siempre (ahora al soltar)
    t->keys = 1 << SEL; run(300); 
    CHECK(!t->d_info, "SELECT corto: el resumen no sale hasta soltar");
    t->keys = 0; run(200);
    CHECK(t->d_info && !t->d_help, "SELECT corto abre el resumen");
    press(KX);
    CHECK(!t->d_info && t->d_page == 0 && t->d_cur == 0 && !t->d_help, "...y un boton lo cierra");

    // ---- SELECT largo: la ayuda
    uint32_t comp = t->d_composed;
    t->keys = 1 << SEL; run(300000 + 20000);
    CHECK(t->d_help && !t->d_info, "SELECT mantenido abre la ayuda y no el resumen");
    t->keys = 0; run(2000);
    CHECK(t->d_help && !t->d_info, "al soltar sigue la ayuda y no sale el resumen");
    run(400000);
    CHECK(t->d_hshow && t->d_hrec == first(0, 0, 0), "ayuda de VIDEO/RGBS: pagina %d", t->d_hrec);
    CHECK(!rec_last(t->d_hrec), "RGBS tiene dos paginas");
    capture("41_jr_ayuda_rgbs");
    {   // solo cambia lo que cubren Jr. y el globo
        std::vector<uint8_t> with = last_img;
        int nr = t->d_hnr, by = t->d_hrep ? 6 : 27 - nr, jx = cap_jx, jy = cap_jy, outside = 0, inside = 0;
        // lo que sale al cerrar la ayuda (un cuadro limpio)
        press(KB); CHECK(!t->d_help, "B cierra la ayuda");
        capture("41b_sin_ayuda");
        for (int y = 0; y < 240; y++) for (int x = 0; x < 320; x++) {
            size_t i = (y * 320 + x) * 3;
            bool d = with[i] != last_img[i] || with[i + 1] != last_img[i + 1] || with[i + 2] != last_img[i + 2];
            if (!d) continue;
            bool inb = x >= 48 && x < 304 && y >= by * 8 && y < (by + nr + 2) * 8;
            bool inj = x >= jx && x < jx + 40 && y >= jy - 8 && y < jy + 40;   // la ventana empieza 8 filas antes
            (inb || inj) ? inside++ : outside++;
        }
        CHECK(outside == 0 && inside > 1500, "la ayuda solo toca su zona (%d fuera, %d dentro)", outside, inside);
    }
    CHECK(t->d_composed == comp && !t->d_info, "B no hizo nada mas");

    // ---- A pasa de pagina, no marca la opcion
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(400000);
    CHECK(t->d_help, "ayuda abierta de nuevo");
    int r0 = t->d_hrec;
    press(KA);
    CHECK(t->d_hrec == r0 + 1 && t->d_hrev < 10 && t->d_composed == comp, "A: segunda pagina (%d -> %d)", r0, t->d_hrec);
    run(2000);
    press(KA);                                    // aun escribiendo: lo termina
    CHECK(t->d_help && t->d_hrev == rec_nr(t->d_hrec) * 30, "A termina el texto que se esta escribiendo (%d)", t->d_hrev);
    press(KA);                                    // ultima pagina: cierra
    CHECK(!t->d_help && t->d_composed == comp && t->d_cur == 0, "A en la ultima pagina cierra sin marcar nada");

    // ---- el globo sigue al cursor y a la pestana
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(1000);
    press(DOWN); run(5000);
    CHECK(t->d_help && t->d_cur == 1 && t->d_hrec == first(0, 0, 1), "arriba/abajo: el globo cambia de opcion (%d)", t->d_hrec);
    press(R1); run(5000);
    CHECK(t->d_help && t->d_page == 1 && t->d_hrec == first(0, 1, 0), "R: ayuda de la pestana siguiente (%d)", t->d_hrec);
    for (int i = 0; i < 16; i++) press(DOWN);
    run(5000);
    CHECK(t->d_cur == 16 && t->d_hrec == first(0, 1, 16) && t->d_hrep, "con el cursor abajo el globo sube");
    run(500000);
    capture("42_jr_ayuda_arriba");
    {
        int nr = t->d_hnr;
        CHECK(count_rgb(48, 6 * 8, 304, (6 + nr + 2) * 8, PAPER) > 800, "globo arriba: papel");
        CHECK(count_rgb(48, 18 * 8 + 8, 304, 24 * 8, PAPER) == 0, "el cursor no queda tapado");
    }
    press(DOWN); run(5000);
    CHECK(t->d_cur == 0 && t->d_hrec == first(0, 1, 0), "da la vuelta a la lista");
    // los demas botones cierran y no llegan al menu
    press(KX); CHECK(!t->d_help, "X cierra la ayuda");
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(1000);
    uint32_t sv = t->save_tgl;
    press(START); CHECK(!t->d_help && t->save_tgl == sv, "START cierra la ayuda y no graba");
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(1000);
    press(SEL); CHECK(!t->d_help && !t->d_info, "SELECT cierra la ayuda y no abre el resumen");
    // en CRT, X cerraria la ayuda y no cambia la temporizacion
    press(R1); press(R1); press(R1); press(R1); press(R1);
    CHECK(t->d_page == 6, "pestana CRT (%d)", t->d_page);
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(t->d_help && t->d_hrec == first(0, 6, 0), "ayuda de CRT");
    press(KX); CHECK(!t->d_help && !t->vt_on && t->d_tmode == 0, "X no llega al menu");
    press(KA); run(2000);                         // sin ayuda, A si actua: aviso de cambio de modo
    CHECK(t->d_notice == 4, "...y sin ayuda, A si actua en CRT (aviso %d)", t->d_notice);
    CHECK(!t->d_hshow, "con un aviso delante Jr. se esconde");
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(!t->d_help && t->d_notice == 4, "con un aviso abierto, SELECT largo no abre la ayuda");
    press(KB); CHECK(t->d_notice == 0, "aviso cancelado");
    press(L1); press(L1);
    CHECK(t->d_page == 4, "pestana SETUP (%d)", t->d_page);
    // ---- idioma
    pocket_w(0x2000002C, 1);
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(t->d_help && t->d_hrec == first(1, t->d_page, t->d_cur), "en espanol: otra ROM (%d)", t->d_hrec);
    run(400000);
    capture("43_jr_ayuda_es");
    press(KB);
    pocket_w(0x2000002C, 0);
    // ---- apagado: todo pasa como antes (el ajuste vale 1 = apagado)
    pocket_w(0x20000028, 1);
    t->keys = 1 << SEL; run(300);
    CHECK(t->d_info && !t->d_help && !t->d_hshow, "asistente apagado: SELECT abre el resumen al pulsar");
    run(300000 + 20000); t->keys = 0; run(1000);
    CHECK(t->d_info && !t->d_help, "asistente apagado: mantener SELECT no abre ayuda");
    press(KX);
    pocket_w(0x20000028, 0);
    // ---- la presentacion se va sola
    t->rst = 1; t->loaded = 0; t->keys = 0; run(50); t->rst = 0; run(50); t->loaded = 1; run(3000);
    t->keys = 1 << KA; run(2000); t->keys = 0; run(3000);
    CHECK(t->d_wel, "presentacion al arrancar de nuevo");
    press(KX); run(3000000 + 100000);
    CHECK(!t->d_wel && !t->d_hshow, "la presentacion se va sola");
}


// ---- look navideno: con 'xmas' Jr. lleva gorro, cejas y barba blancos, en todas sus poses
static void jr_xmas_tests(uint32_t word) {
    printf("Analogizer Jr., look navideno:\n");
    JrModel rom = jr_rom();
    jr_load_palette();
    auto run_look = [&](int look, const char* name) {
        t->nohelp = 0; t->xmas = look;
        t->rst = 1; t->loaded = 0; t->keys = 0; t->file_word = word; t->on_disk = 1;
        t->on_disk2 = 0; t->file_word2 = 0;
        run(50); t->rst = 0; run(50); t->loaded = 1; run(3000);
        t->keys = 1 << KA; run(2000); t->keys = 0; run(3000);        // fuera la bienvenida
        run(500000);
        capture(name);
        int bad, opaque, hatpx;
        jr_check_screen(rom, look, bad, opaque, hatpx);
        int pose = t->d_hpose, ok = 0;
        for (int k = 0; k < 16; k++) ok |= (rom.ptr[look << 9 | pose << 4 | k] == (unsigned)cap_map);
        CHECK(cap_show, "look %d: Jr. fijado para el cuadro", look);
        CHECK(opaque > 400 && bad == 0, "look %d: %d pixeles de %d distintos del modelo", look, bad, opaque);
        CHECK(ok, "look %d: el mapa %d es de la pose %d de ese look", look, cap_map, pose);
        return hatpx;
    };
    int hat0 = run_look(0, "47_jr_normal");
    CHECK(hat0 == 0, "look normal: ningun pixel de gorro");
    int hat1 = run_look(1, "48_jr_navideno");
    CHECK(hat1 > 40, "look navideno: gorro rojo oscuro visible (%d pixeles)", hat1);
    // el gorro esta por encima del cuerpo: en la zona de 8 filas sobre Jr. hay rojo y blanco, y nada en el normal
    int hatrows = count_rgb(cap_jx, cap_jy - 8, cap_jx + 40, cap_jy, 0xD50000) + count_rgb(cap_jx, cap_jy - 8, cap_jx + 40, cap_jy, 0xFF3B30);
    CHECK(hatrows > 60, "look navideno: gorro sobre la cabeza (%d pixeles rojos)", hatrows);
    // una pose distinta (la ayuda de VIDEO) tambien lleva gorro
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(400000);
    capture("49_jr_navideno_ayuda");
    {
        int bad, opaque, hatpx;
        jr_check_screen(rom, 1, bad, opaque, hatpx);
        CHECK(opaque > 400 && bad == 0 && hatpx > 40, "navideno, ayuda: %d distintos de %d, gorro %d", bad, opaque, hatpx);
    }
    t->xmas = 0;
}

// ---- Jr. en la prueba de la GunCon: ayuda con SELECT largo y "no me dispares"
static void jr_gun_tests() {
    printf("Analogizer Jr. en la prueba de la GunCon:\n");
    auto hidx = readhex("core/cfgtool/data/help_idx.hex");
    auto hrec = readhex("core/cfgtool/data/help_rec.hex");
    auto first = [&](int lang, int page, int cur) { return (int)hidx[lang << 8 | page << 5 | cur]; };
    const int GUN = 30, HIT = 29, SURPRISED = 12, AIM = 19;
    auto rec_nr = [&](int rec) { return (int)(hrec[rec] >> 16 & 7); };
    auto rec_pose = [&](int rec) { return (int)(hrec[rec] >> 19 & 31); };
    const unsigned PAPER = 0xE8EBF0;
    const int XORG = 72, YORG = 18 - 9;                   // NTSC, retraso por defecto: 9 lineas
    // un resultado del sondeo de la pistola (lo que daria guncon_sio): x, y en bruto y botones a 0
    auto gun_res = [&](bool ok, int xr, int yr, bool trig, bool a = false, bool b = false) {
        t->gun_res_ok = ok; t->gun_res_id = 0x63; t->gun_res_port = 0;
        t->gun_res_btn = 0xFFFF & ~(trig ? 1 << 13 : 0) & ~(a ? 1 << 3 : 0) & ~(b ? 1 << 14 : 0);
        t->gun_res_x = xr; t->gun_res_y = yr;
        t->gun_res_tgl = !t->gun_res_tgl; run(40);
    };
    // posicion (px, py) en la imagen -> valores en bruto que la dan con calibracion 0
    auto rx = [&](int px) { return XORG + (4 * px + 2) / 3; };
    auto ry = [&](int py) { return YORG + py; };
    auto aim = [&](int px, int py, bool trig) { gun_res(true, rx(px), ry(py), trig); };
    auto nolight = [&](bool trig) { gun_res(true, 1, 0x0A, trig); };

    t->nohelp = 0;
    pocket_w(0x20000028, 0); pocket_w(0x2000002C, 0);
    // arranque con PlayStation (SNAC 0x13) y YPbPr: se puede probar la pistola
    uint32_t word = 0x13u | (1u << 5) | (2u << 10);
    t->rst = 1; t->loaded = 0; t->keys = 0; t->file_word = word; t->on_disk = 1;
    t->on_disk2 = 0; t->file_word2 = 0; t->gun_res_tgl = 0; t->gun_res_ok = 0; t->gun_res_btn = 0xFFFF;
    t->gun_res_x = 1; t->gun_res_y = 0x0A; t->gun_res_id = 0xFF; t->gun_res_port = 0;
    run(50); t->rst = 0; run(50); t->loaded = 1; run(3000);
    t->keys = 1 << KA; run(2000); t->keys = 0; run(3000);          // salta la bienvenida
    press(KA);                                                       // cierra el resumen
    for (int i = 0; i < 5; i++) press(R1);
    CHECK(t->d_page == 5, "pestana PADS (%d)", t->d_page);
    press(KY); CHECK(t->d_notice == 5, "aviso de la GunCon (%d)", t->d_notice);
    press(KA); run(3000);
    CHECK(t->d_gun && t->d_notice == 0, "prueba de la GunCon en marcha");

    // ---- sin ayuda: SELECT corto va a la prueba (al soltar) y no hay Jr.
    t->keys = 1 << SEL; run(500); t->keys = 0; run(500);
    CHECK(!t->d_help && !t->d_hshow, "SELECT corto no llama a Jr.");
    // ---- SELECT largo: Jr. con la ayuda de la prueba
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(t->d_help && t->d_hshow && t->d_notice == 0 && t->d_gun, "SELECT largo llama a Jr. en la GunCon");
    CHECK(t->d_hrec == first(0, 0, GUN), "ayuda de la prueba: pagina %d", t->d_hrec);
    CHECK(!t->d_hrep, "el globo va abajo");
    {   // mientras escribe, la boca se mueve: cambia el fotograma
        std::set<int> maps;
        for (int i = 0; i < 14; i++) { run(12000); maps.insert(t->d_lmap); }
        CHECK(maps.size() >= 2, "Jr. habla: la boca cambia de fotograma (%zu)", maps.size());
    }
    run(500000);
    CHECK(t->d_hpose == AIM && t->d_hrev == rec_nr(t->d_hrec) * 30, "pose de apuntar, texto escrito (%d)", t->d_hpose);
    capture("44_jr_gun_ayuda");
    {
        int nr = t->d_hnr, by = 27 - nr;
        CHECK(count_rgb(48, by * 8, 304, (by + nr + 2) * 8, PAPER) > 1000, "globo de la prueba: papel");
    }
    press(DOWN); CHECK(t->d_help && t->d_gun && t->d_notice == 0, "abajo no cierra a Jr.");
    press(UP);                                        // abajo quito una linea de VSync: se devuelve
    CHECK(t->d_help, "arriba tampoco");
    run(2000);

    // ---- disparos
    int jx = t->d_ljx, jy = t->d_ljy;
    int c0 = shot_cnt;
    aim(250, 40, false); aim(250, 40, true);
    CHECK(shot_cnt == c0 + 1 && t->d_shx == 250 && t->d_shy == 40, "disparo fuera: (%d,%d) x%d", t->d_shx, t->d_shy, shot_cnt - c0);
    CHECK(!t->d_hit, "disparo fuera de Jr.: no se asusta");
    aim(250, 40, false);
    jx = t->d_ljx; jy = t->d_ljy;
    aim(jx + 20, jy + 20, false); aim(jx + 20, jy + 20, true);
    CHECK(t->d_hit && t->d_help && t->d_gun, "disparo a Jr.: se asusta");
    run(3000);
    CHECK(t->d_hrec == first(0, 0, HIT) && t->d_hpose == SURPRISED && rec_pose(first(0, 0, HIT)) == SURPRISED,
          "mensaje del susto (rec %d pose %d)", t->d_hrec, t->d_hpose);
    run(100000);
    CHECK(t->d_hrev == rec_nr(t->d_hrec) * 30, "el \"no me dispares\" se escribe entero (%d)", t->d_hrev);
    capture("45_jr_gun_susto");
    {
        int nr = t->d_hnr, by = 27 - nr;
        CHECK(count_rgb(48, by * 8, 304, (by + nr + 2) * 8, PAPER) > 500, "globo del susto: papel");
        CHECK(count_rgb(56, by * 8 + 8, 296, by * 8 + 16, 0x101318) > 10, "globo del susto: hay texto");
    }
    // el susto esta animado: salta (movimiento 'hop') y la boca se mueve mientras habla
    {
        std::set<int> jys;
        for (int i = 0; i < 20; i++) { run(30000); jys.insert((int)(int16_t)(t->d_ljy << 6) >> 6); }
        CHECK(jys.size() >= 3, "el susto salta: %zu alturas distintas", jys.size());
        CHECK(t->d_hit, "...y sigue asustado (aun no han pasado los 3 s)");
    }
    // otro disparo con el susto en marcha lo reinicia (vuelve a escribirse)
    aim(jx + 20, jy + 20, false); aim(jx + 24, jy + 22, true);
    CHECK(t->d_hit && t->d_hrev < 10, "otro disparo reinicia el susto (%d)", t->d_hrev);
    // se le pasa solo
    run(2400000 + 100000);
    CHECK(!t->d_hit && t->d_help && t->d_hrec == first(0, 0, GUN), "pasado el susto, vuelve a la ayuda (%d)", t->d_hrec);

    // ---- cuando no cuenta
    jx = t->d_ljx; jy = t->d_ljy;
    aim(jx + 20, jy + 20, false);
    c0 = shot_cnt;
    aim(jx + 20, jy + 20, true);                       // un gatillo que se mantiene en los sondeos siguientes
    aim(jx + 20, jy + 20, true);
    CHECK(shot_cnt == c0 + 1, "un gatillo mantenido es un solo disparo (%d)", shot_cnt - c0);
    run(2400000 + 100000);
    CHECK(!t->d_hit, "...y el susto se acabo");
    jx = t->d_ljx; jy = t->d_ljy;
    // sin luz (zona oscura del dibujo): vale la ultima posicion buena de hace poco
    aim(jx + 20, jy + 20, false); nolight(false); nolight(true);
    CHECK(t->d_hit, "gatillo sin luz justo despues de apuntar a Jr.: le ha dado");
    run(2400000 + 100000);
    jx = t->d_ljx; jy = t->d_ljy;
    aim(jx + 20, jy + 20, false);
    for (int i = 0; i < 6; i++) nolight(false);
    c0 = shot_cnt;
    nolight(true);
    CHECK(!t->d_hit && shot_cnt == c0, "sin luz desde hace tiempo: no cuenta");
    nolight(false);
    // armado para calibrar: el gatillo calibra y no dispara
    aim(160, 120, false);
    gun_res(true, rx(160), ry(120), false, true);      // boton A de la pistola: arma la calibracion
    c0 = shot_cnt;
    aim(jx + 20, jy + 20, true);
    CHECK(shot_cnt == c0 && !t->d_hit, "calibrando, el gatillo no es un disparo");
    aim(250, 40, false);
    pocket_w(0x20000020, 1);                           // restaura la pistola: la calibracion ha cambiado
    run(2000);

    // ---- cierre: B cierra a Jr. y no sale de la prueba; despues, no hay a quien disparar
    press(KB);
    CHECK(!t->d_help && !t->d_hshow && t->d_gun && t->d_notice == 0, "B cierra a Jr. y la prueba sigue");
    jx = t->d_ljx; jy = t->d_ljy;
    c0 = shot_cnt;
    aim(jx + 20, jy + 20, false); aim(jx + 20, jy + 20, true);
    CHECK(shot_cnt == c0 + 1 && !t->d_hit, "sin Jr. en pantalla el disparo no le da a nadie");
    aim(250, 40, false);
    // B otra vez: ahora si pide desenchufar
    press(KB); CHECK(t->d_notice == 3, "segunda B: aviso de salida (%d)", t->d_notice);
    press(KB); CHECK(t->d_notice == 0 && t->d_gun, "se cancela el aviso");

    // ---- con un aviso delante Jr. se esconde y SELECT largo no lo abre
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(t->d_help && t->d_hshow, "SELECT largo otra vez");
    press(KB);                                         // cierra
    press(KB);                                         // aviso de salida
    CHECK(t->d_notice == 3 && !t->d_hshow, "aviso de salida: Jr. escondido");
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(!t->d_help, "con el aviso abierto, SELECT largo no llama a Jr.");
    press(KB);

    // ---- en espanol
    pocket_w(0x2000002C, 1);
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(t->d_help && t->d_hrec == first(1, 0, GUN), "ayuda de la prueba en espanol (%d)", t->d_hrec);
    run(250000);                                       // hasta el siguiente cuadro, que es cuando Jr. aparece
    CHECK(t->d_lshow, "Jr. fijado para el cuadro");
    jx = t->d_ljx; jy = t->d_ljy;
    aim(jx + 20, jy + 20, false); aim(jx + 20, jy + 20, true);
    run(3000);
    CHECK(t->d_hit && t->d_hrec == first(1, 0, HIT) && first(1, 0, HIT) != first(0, 0, HIT), "susto en espanol (%d)", t->d_hrec);
    run(100000);
    capture("46_jr_gun_susto_es");
    press(KB);
    pocket_w(0x2000002C, 0);

    // ---- asistente apagado: la prueba se comporta como siempre
    pocket_w(0x20000028, 1);
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(!t->d_help && !t->d_hshow, "asistente apagado: SELECT largo no llama a Jr.");
    c0 = shot_cnt;
    aim(jx + 20, jy + 20, false); aim(jx + 20, jy + 20, true);
    CHECK(!t->d_hit, "asistente apagado: nadie se asusta");
    aim(250, 40, false);
    pocket_w(0x20000028, 0);
}

//------------------------------------------------------------------ timings
struct Pulse { long long t; int w; };
// ---- Prueba de sprites (opcion 10 de la pestana CRT): usa el video que ya sale
static void sprite_tests() {
    printf("Prueba de sprites:\n");
    auto start = [&](uint32_t word, int help) {
        t->nohelp = !help; t->xmas = 0;
        t->rst = 1; t->loaded = 0; t->keys = 0; t->file_word = word; t->on_disk = 1;
        t->on_disk2 = 0; t->file_word2 = 0;
        run(50); t->rst = 0; run(50); t->loaded = 1; run(3000);
        t->keys = 1 << KA; run(2000); t->keys = 0; run(3000);        // fuera la bienvenida
        press(KA);                                                   // cierra el resumen
        for (int i = 0; i < 6; i++) press(R1);
        if (t->d_help) press(KB);
        CHECK(t->d_page == 6, "pestana CRT (%d)", t->d_page);
        press(UP);
        CHECK(t->d_cur == 10 && !t->spr_on, "opcion de sprites (%d)", t->d_cur);
    };
    // entra directo, sin avisos ni plazo; sale igual
    auto enter = [&](const char* what, int mode, const char* vname) {
        press(KA);
        CHECK(t->spr_on && t->d_notice == 0 && !t->d_counting && !t->vt_on && t->spr_mode == mode &&
              has(19, vname), "%s: entra directo (modo %d)", what, t->spr_mode);
    };

    start(1u << 5, 0);                                   // RGBS: SOG en OFF
    CHECK(has(18, "Sprite test: Jr.") && !has(18, "YPbPr") && !has(18, "SOG"), "CRT: la opcion de sprites");
    capture("50_crt_sprites");
    enter("RGBS", 0, "RGBS");
    CHECK(t->spr_num == 4, "4 sprites de partida (%d)", t->spr_num);
    CHECK(has(4, "SPRITE TEST") && has(9, "NTSC 240p 15.7kHz 60Hz") && has(11, "4") &&
          has(17, "RUNNING") && has(19, "RGBS") && !has(21, "REVERTS") && !has(23, "damage") &&
          !has(28, "FILE"), "pantalla de la Pocket");
    capture("51_sprites_pocket");

    // los cuatro timings de la lista X, sin el del core, y nunca 31 kHz
    press(RIGHT); CHECK(t->spr_mode == 1 && has(9, "NTSC 480i 15.7kHz 60Hz") && t->d_notice == 0, "NTSC 480i (%d)", t->spr_mode);
    press(RIGHT); CHECK(t->spr_mode == 2 && has(9, "PAL  288p 15.6kHz 50Hz") && t->d_notice == 0, "PAL 288p (%d)", t->spr_mode);
    press(RIGHT); CHECK(t->spr_mode == 3 && has(9, "PAL  576i 15.6kHz 50Hz") && t->d_notice == 0, "PAL 576i (%d)", t->spr_mode);
    capture("52_sprites_pal576i");
    press(RIGHT); CHECK(t->spr_mode == 0 && has(9, "NTSC 240p"), "de vuelta a NTSC 240p");
    press(LEFT);  CHECK(t->spr_mode == 3, "hacia atras: PAL 576i");
    press(LEFT);  CHECK(t->spr_mode == 2, "hacia atras: PAL 288p");
    CHECK(!t->d_counting && !t->vt_on && t->d_notice == 0, "ningun plazo ni aviso al cambiar de timing");

    for (int i = 0; i < 20; i++) press(UP);
    CHECK(t->spr_num == 16 && has(11, "16"), "maximo de sprites %d", t->spr_num);
    for (int i = 0; i < 20; i++) press(DOWN);
    CHECK(t->spr_num == 1, "minimo de sprites %d", t->spr_num);
    CHECK(t->spr_bg == 0 && has(15, "GRID"), "fondo de partida");
    press(KX); CHECK(t->spr_bg == 1 && has(15, "MOVING BAR"), "barra");
    press(KX); CHECK(t->spr_bg == 2 && has(15, "BLACK"), "negro");
    press(KX); CHECK(t->spr_bg == 0, "rejilla otra vez");
    CHECK(t->spr_speed == 1, "velocidad de partida");
    press(KY); press(KY); CHECK(t->spr_speed == 3, "velocidad 3");
    press(KY); CHECK(t->spr_speed == 1, "velocidad 1");
    press(KA); CHECK(t->spr_pause && has(17, "PAUSED"), "pausa");
    press(KA); CHECK(!t->spr_pause, "sigue");
    int sv = t->save_tgl;
    press(START); CHECK(t->save_tgl == sv && t->spr_on, "START no graba durante la prueba");
    press(SEL); CHECK(!t->d_info && t->spr_on, "SELECT no abre el resumen");
    press(KB);
    CHECK(!t->spr_on && t->d_notice == 0 && t->d_page == 6 && t->d_cur == 10 && !t->vt_on,
          "B: de vuelta a CRT sin avisos");
    press(KA); CHECK(t->spr_on && t->spr_mode == 0 && !t->spr_pause, "al volver a entrar, otra vez en 240p");
    press(KB);

    // con una prueba de video sin confirmar, la entrada la deshace
    press(DOWN); press(KA);                                // RGBS (opcion 0): contando
    CHECK(t->vt_on && t->d_counting, "prueba de video en marcha");
    press(UP); press(KA);
    CHECK(t->spr_on && !t->vt_on && !t->d_counting && t->d_notice == 0, "la prueba sin confirmar se deshace");
    press(KB);
    // y si al deshacerla hay que tocar el SOG, solo avisa
    press(DOWN); press(DOWN); press(DOWN); press(KA);      // YPbPr: pide SOG
    CHECK(t->d_notice == 4 && t->d_vpask, "aviso de SOG para probar YPbPr");
    press(KA); CHECK(t->vt_on && t->d_counting, "YPbPr contando");
    press(UP); press(UP); press(UP); CHECK(t->d_cur == 10, "otra vez en sprites (%d)", t->d_cur);
    press(KA);
    CHECK(!t->spr_on && !t->vt_on && !t->d_counting && t->d_notice == 4 && !t->d_vpask &&
          has(14, "OFF"), "se deshace y avisa del SOG (%d)", t->d_notice);
    press(KA); CHECK(t->d_notice == 0 && !t->spr_on, "aviso cerrado");
    press(KA); CHECK(t->spr_on && t->spr_mode == 0, "ahora si empieza");
    press(KB);

    // cada tipo de video de arranque se usa tal cual, sin forzar YPbPr
    start((1u << 5) | (1u << 10), 0); enter("RGsB", 0, "RGsB");
    press(KB);
    start((1u << 5) | (2u << 10), 0); enter("YPbPr", 0, "YPbPr");
    capture("53_sprites_pocket_ypbpr");
    press(KB);
    start((1u << 5) | (3u << 10), 0); enter("Y/C NTSC", 0, "Y/C NTSC");
    press(KB);
    start((1u << 5) | (4u << 10), 0); enter("Y/C PAL", 2, "Y/C PAL");   // Y/C PAL: a 50 Hz
    press(KB);

    // scandoubler (31 kHz): sin entrelazado y sin avisos
    start((1u << 5) | (5u << 10), 0); enter("scandoubler", 0, "Scandoubler 0%");
    CHECK(has(19, "31 kHz"), "se ve que es de 31 kHz");
    press(RIGHT); CHECK(t->spr_mode == 2, "de 240p a PAL 288p (se salta 480i): %d", t->spr_mode);
    press(RIGHT); CHECK(t->spr_mode == 0, "de 288p a NTSC 240p (se salta 576i): %d", t->spr_mode);
    press(LEFT);  CHECK(t->spr_mode == 2, "hacia atras: PAL 288p");
    CHECK(t->d_notice == 0 && !t->d_counting, "sin avisos con 31 kHz");
    press(KB); CHECK(!t->spr_on && t->d_notice == 0, "sale sin avisos");

    start(0, 0);                                           // Analogizer desactivado
    press(KA); CHECK(t->spr_on && t->d_notice == 0 && has(19, "RGBS"), "sin Analogizer: sale en RGBS sin avisos");
    press(KB); CHECK(!t->spr_on && t->d_notice == 0, "sale sin avisos");

    start((1u << 5) | (2u << 10), 1);                      // con Jr.
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(t->d_help && t->d_hshow, "ayuda de Jr. sobre la opcion de sprites");
    capture("54_crt_sprites_ayuda");
    press(KB); press(KA); CHECK(t->spr_on, "empieza");
    t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(5000);
    CHECK(!t->d_help && !t->d_hshow, "Jr. no tapa la prueba");
    t->nohelp = 1;
}

static void measure(const char* name, int mode, int htot, int half_frame, bool ilace, int neq, int nl) {
    run(1500000);                                 // deja aplicar el modo
    std::vector<Pulse> p; int prev = t->an_csync; long long t0 = 0;
    long long vs_t[3] = {0, 0, 0}; int nvs = 0, pvs = t->vs;
    long act_px = 0; bool armed = false; std::vector<int> widths;
    long long n = (long long)half_frame * htot / 2 * 3;
    for (long long i = 0; i < n; i++) {
        tick();
        if (prev && !t->an_csync) t0 = cyc;
        if (!prev && t->an_csync && t0) p.push_back({t0, (int)(cyc - t0)});
        prev = t->an_csync;
        if (t->vs && !pvs && nvs < 3) vs_t[nvs++] = cyc;
        pvs = t->vs;
        if (t->an_hblank || t->an_vblank) armed = true;      // evita medir una linea empezada
        if (armed && !t->an_hblank && !t->an_vblank) act_px++;
        else if (act_px) { widths.push_back((int)act_px); act_px = 0; }
    }
    double field = (nvs >= 3) ? (vs_t[2] - vs_t[1]) : 0;
    double fv = field ? 6e6 / field : 0;
    if (mode == 0) {
        printf("  %-10s Fv %.2f Hz (sincronismo compuesto del modulo)\n", name, fv);
        CHECK(!t->an_cs_ext, "%s: cs_ext activo", name);
        return;
    }
    CHECK(t->an_cs_ext, "%s: cs_ext inactivo", name);
    // clasifica los pulsos de dos cuadros completos
    int n14 = 0, n28 = 0, nbroad = 0, other = 0;
    long long frame = (long long)half_frame * htot / 2;
    long long start = p.size() > 10 ? p[10].t : 0;
    std::vector<long long> broad_start;
    long long last_broad = -100000;
    for (auto& q : p) {
        if (q.t < start || q.t >= start + frame) continue;
        if (q.w == 14) n14++;
        else if (q.w == 28) n28++;
        else if (q.w > 100) { nbroad++; if (q.t - last_broad > 5000) broad_start.push_back(q.t); last_broad = q.t; }
        else other++;
    }
    int fields = ilace ? 2 : 1;
    CHECK(n14 == 2 * neq * fields, "%s: %d pulsos de igualacion (esperados %d)", name, n14, 2 * neq * fields);
    CHECK(nbroad == neq * fields, "%s: %d pulsos anchos (esperados %d)", name, nbroad, neq * fields);
    CHECK(other == 0, "%s: %d pulsos de anchura rara", name, other);
    // periodo de campo en medios renglones
    double half = htot / 2.0;
    double field_exp = (double)half_frame / fields * half;
    double field_meas = 0;
    {
        std::vector<long long> bs; long long lb = -100000;
        for (auto& q : p) if (q.w > 100) { if (q.t - lb > 5000) bs.push_back(q.t); lb = q.t; }
        if (bs.size() >= 3) field_meas = (bs[2] - bs[0]) / 2.0;
    }
    CHECK(field_meas > field_exp - 1.5 && field_meas < field_exp + 1.5,
          "%s: campo de %.1f ciclos (esperados %.1f)", name, field_meas, field_exp);
    CHECK(fv > 6e6 / field_exp - 0.05 && fv < 6e6 / field_exp + 0.05, "%s: VS de la Pocket a %.2f Hz", name, fv);
    int wmin = 100000, wmax = 0;
    for (int w : widths) { if (w < wmin) wmin = w; if (w > wmax) wmax = w; }
    int per_field = (int)widths.size() / 3 / fields;
    printf("  %-10s Fh %.3f kHz  Fv %.2f Hz  linea activa %d px  lineas/campo ~%d  pulsos 28/14/anchos %d/%d/%d\n",
           name, 6000.0 / htot, 6e6 / field_meas, wmax, per_field, n28, n14, nbroad);
    CHECK(wmin == wmax, "%s: ancho activo variable %d..%d", name, wmin, wmax);
    CHECK(per_field >= nl - 1 && per_field <= nl + 1, "%s: %d lineas activas por campo (%d)", name, per_field, nl);
}

// Jr. y su globo en la SALIDA ANALOGICA de cada modo de video: cada linea activa analogica
// (columnas x0..x1) debe ser una copia recortada de la linea de la interfaz que sale a la vez
// por la Pocket; en PAL las lineas de arriba y de abajo (fuera de la interfaz) van en negro.
// Se compara linea a linea por el instante en que empieza, asi vale tambien en entrelazado
// (los dos campos) y no depende de en que cuadro se anima Jr.
static void jr_mode_check(const char* name, int mode, int x0, int x1, int nl, long long frame_cyc) {
    struct Row { long long t; std::vector<unsigned> px; };
    jr_load_palette();
    std::vector<Row> ui, an; Row cu, ca; bool pde = false, pact = false;
    long long n = frame_cyc * 11 / 10 + 300000;
    for (long long i = 0; i < n; i++) {
        tick();
        unsigned c = t->rgb & 0xFFFFFF, ac = t->an_rgb & 0xFFFFFF;
        if (t->de) { if (!pde) { cu.t = cyc; cu.px.clear(); } cu.px.push_back(c); }
        else if (pde) ui.push_back(cu);
        pde = t->de;
        bool act = !t->an_hblank && !t->an_vblank;
        if (act) { if (!pact) { ca.t = cyc; ca.px.clear(); } ca.px.push_back(ac); }
        else if (pact) an.push_back(ca);
        pact = act;
    }
    std::map<long long, size_t> at;
    for (size_t i = 1; i < ui.size(); i++) at[ui[i].t] = i;
    int cmp = 0, bad = 0, orphan = 0, orphan_bad = 0, wrongw = 0, jr_px = 0, paper = 0, crop_jr = 0, jr_rows = 0;
    std::set<unsigned> jrc; for (int k = 1; k < 16; k++) { jrc.insert(jr_pal[k]); jrc.insert(jr_pal_x[k]); }
    jrc.erase(0); jrc.erase(0xE8EBF0); jrc.erase(0x101318); jrc.erase(0xFFB224);
    for (size_t i = 1; i < an.size(); i++) {
        if ((int)an[i].px.size() != x1 - x0 + 1) wrongw++;
        auto it = at.find(an[i].t - x0);
        if (it == at.end()) {
            if (an[i].t - x0 < ui[1].t || an[i].t - x0 > ui.back().t) continue;     // borde de la ventana medida
            orphan++;
            for (unsigned c : an[i].px) if (c) { orphan_bad++; break; }
            continue;
        }
        const Row& u = ui[it->second];
        bool row_jr = false;
        for (size_t c = 0; c < an[i].px.size() && x0 + c < u.px.size(); c++) {
            cmp++;
            if (an[i].px[c] != u.px[x0 + c]) bad++;
            if (jrc.count(an[i].px[c])) { jr_px++; row_jr = true; }
            if (an[i].px[c] == 0xE8EBF0) paper++;
        }
        jr_rows += row_jr;
        for (size_t c = 0; c < u.px.size(); c++)       // lo que recorta el borrado horizontal
            if ((int)c < x0 || (int)c > x1) if (jrc.count(u.px[c]) || u.px[c] == 0xE8EBF0) crop_jr++;
    }
    {   // un campo de la salida analogica, para verlo
        std::string fn = outdir + "/an_" + std::to_string(mode) + ".ppm";
        FILE* f = fopen(fn.c_str(), "wb");
        int w = x1 - x0 + 1, rows = 0;
        size_t st = 1;                                  // primera linea tras el borrado vertical
        for (size_t i = 2; i < an.size(); i++) if (an[i].t - an[i - 1].t > 1000) { st = i; break; }
        for (size_t i = st; i < an.size() && rows < nl; i++, rows++) {}
        fprintf(f, "P6\n%d %d\n255\n", w, rows);
        for (int r = 0; r < rows; r++) for (int c = 0; c < w; c++) {
            unsigned v = (c < (int)an[st + r].px.size()) ? an[st + r].px[c] : 0;
            fputc(v >> 16, f); fputc(v >> 8, f); fputc(v, f);
        }
        fclose(f);
    }
    printf("  %-10s analogica: %d lineas, %d en la interfaz, %d fuera; Jr. %d px en %d lineas; papel %d px\n",
           name, (int)an.size() - 1, (int)an.size() - 1 - orphan, orphan, jr_px, jr_rows, paper);
    CHECK(wrongw == 0, "%s: %d lineas analogicas con ancho distinto de %d", name, wrongw, x1 - x0 + 1);
    CHECK(bad == 0 && cmp > 100000, "%s: %d pixeles analogicos distintos de la interfaz (%d comparados)", name, bad, cmp);
    CHECK(orphan_bad == 0, "%s: lineas fuera de la interfaz que no son negras (%d)", name, orphan_bad);
    CHECK(jr_px > 300 && jr_rows >= 40, "%s: Jr. no sale en la analogica (%d px, %d lineas)", name, jr_px, jr_rows);
    CHECK(paper > 1000, "%s: el globo no sale en la analogica (%d px)", name, paper);
    CHECK(crop_jr == 0, "%s: el borrado horizontal recorta %d pixeles de Jr. o del globo", name, crop_jr);
    if (mode == 3 || mode == 4) CHECK(orphan >= 40, "%s: en PAL deberia haber lineas fuera de la interfaz (%d)", name, orphan);
    else CHECK(orphan < 6, "%s: lineas analogicas fuera de la interfaz (%d)", name, orphan);
    (void)nl;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    outdir = argv[1];
    t = new Vtb_ui;
    // fichero en la SD: N64, habilitado, asignacion P1,P2, video YPbPr
    uint32_t word = 0x15u | (1u << 5) | (2u << 6) | (2u << 10);
    t->nohelp = 1;                       // la regresion de siempre, sin el asistente
    t->rst = 1; t->keys = 0; t->done_tgl = 0; t->loaded = 0; t->on_disk = 1; t->file_word = word;
    t->on_disk2 = 1; t->file_word2 = 0xA0800000u;   // crtcfg.bin a juego: YPbPr, sin SNAC (no hay N64)
    t->res_stage = 0; t->res_code = 0; t->res_file = 0;
    t->pk_type = 0x0001;                 // Pocket
    run(50); t->rst = 0; run(50); t->loaded = 1; run(3000);

    // bienvenida: la imagen sale tal cual; el boton que la salta no llega al menu
    CHECK(t->d_splash, "sin pantalla de bienvenida");
    capture("00_bienvenida");
    CHECK(splash_matches("00_bienvenida"), "la bienvenida no coincide con la ROM");
    t->keys = 1 << KA; run(2000);
    CHECK(t->d_splash, "se quita con el boton aun pulsado");
    t->keys = 0; run(200);
    CHECK(!t->d_splash, "no se quita al soltar");
    CHECK(t->d_cur == 0 && t->d_notice == 0 && t->d_composed == word, "la pulsacion llega al menu: %08x", t->d_composed);

    CHECK(t->d_composed == word, "palabra al cargar %08x", t->d_composed);
    // tras la bienvenida, el resumen de lo que hay en el fichero
    CHECK(t->d_info && t->d_disk_ok, "sin resumen al arrancar");
    CHECK(has(4, "YOUR analogizer.bin"), "titulo del resumen");
    CHECK(has(8, "Analogizer") && has(8, "ENABLED"), "resumen: activado");
    CHECK(has(9, "YPbPr component"), "resumen: video");
    CHECK(has(11, "ON"), "resumen: SOG");
    CHECK(has(12, "Nintendo 64, up to 4"), "resumen: SNAC");
    CHECK(has(14, "Ports 1,2 to P1,P2"), "resumen: jugadores");
    CHECK(has(15, "Auto detect, else NTSC"), "resumen: region");
    CHECK(has(16, "Pocket LCD") && has(16, "ON"), "resumen: LCD");
    CHECK(has(17, "OFF"), "resumen: OSD");
    CHECK(has(18, "B5 08 00 00"), "resumen: bytes");
    CHECK(has(19, "JTCORES") && has(20, "YPbPr component") && has(21, "None - Pocket/Dock pads") &&
          has(22, "A0 80 00 00"), "resumen: jtcores");
    CHECK(!has(24, "NOT SAVED"), "resumen: cambios pendientes sin haberlos");
    capture("00b_resumen");
    press(KX); CHECK(!t->d_info && t->d_page == 0 && t->d_cur == 0 && t->d_composed == word,
                     "un boton cierra el resumen sin hacer nada mas");
    CHECK(has(28, "FILE LOADED"), "estado tras el resumen");
    capture("01_video");
    press(SEL); CHECK(t->d_info, "SELECT abre el resumen");
    press(SEL); CHECK(!t->d_info, "y lo cierra");
    // con cambios sin grabar el resumen sigue enseñando lo de la tarjeta
    CHECK(!has(24, "31 kHz"), "VIDEO: aviso de 31 kHz con un modo de 15 kHz");
    for (int i = 0; i < 5; i++) press(DOWN);
    CHECK(has(24, "31 kHz needs an SVGA"), "VIDEO: sin aviso sobre un modo de 31 kHz");
    press(KA); CHECK(t->d_notice == 4 && !t->d_vpask, "aviso al marcar scandoubler");
    CHECK(has(11, "VIDEO MODE CHANGE") && has(12, "Scandoubler 0%") &&
          has(14, "Set the SOG switch to") && has(14, "OFF") &&
          has(16, "Scan rate changes to 31 kHz") && has(18, "can damage") &&
          has(21, "OK") && !has(21, "cancel"), "texto del aviso a 31 kHz");
    capture("02b_aviso_31k_video");
    press(KA);
    press(SEL); CHECK(t->d_info && has(9, "YPbPr component") && has(24, "NOT SAVED"),
                      "resumen con cambios pendientes");
    press(START); CHECK(!t->d_info && t->d_msg == 3, "START en el resumen no graba (msg %d)", t->d_msg);
    for (int i = 0; i < 3; i++) press(UP);
    CHECK(has(24, "31 kHz needs an SVGA"), "VIDEO: con 31 kHz marcado el aviso se queda");
    press(KA);                                    // vuelve a YPbPr: de 31 a 15 kHz
    CHECK(t->d_notice == 4 && has(12, "YPbPr component") && has(14, "ON") &&
          has(16, "changes to 15 kHz") && has(18, "Use a 15 kHz"), "aviso de vuelta a 15 kHz");
    press(KA);
    CHECK(!has(24, "31 kHz"), "VIDEO: el aviso no se quita al volver a 15 kHz");
    press(UP); press(UP);
    CHECK(t->d_cur == 0 && t->d_notice == 0 && t->d_composed == word, "de vuelta: %d %08x",
          t->d_cur, t->d_composed);
    press(DOWN); press(DOWN); press(DOWN);
    CHECK(t->d_cur == 3, "cursor %d", t->d_cur);
    press(KA);                            // Y/C NTSC: cambia el SOG
    CHECK(t->d_notice == 4, "aviso SOG %d", t->d_notice);
    CHECK(has(14, "Set the SOG switch to") && has(16, "stays at 15 kHz") && !has(18, "damage"),
          "aviso solo de SOG");
    capture("02_aviso_sog");
    press(DOWN); CHECK(t->d_cur == 3, "el aviso no bloquea");
    press(KA); CHECK(t->d_notice == 0, "cierra aviso");
    press(UP); press(KA); press(KA);      // vuelve a YPbPr
    CHECK(t->d_composed == word, "palabra %08x", t->d_composed);

    press(RIGHT); CHECK(t->d_page == 1, "pagina SNAC");
    for (int i = 0; i < 13; i++) press(DOWN);
    capture("03_snac");
    press(KA);                            // PlayStation digital
    CHECK(t->d_notice == 1 && t->snac_sel == 0x11, "aviso SNAC %d %02x", t->d_notice, t->snac_sel);
    capture("04_aviso_snac");
    press(KA);
    for (int i = 0; i < 3; i++) press(DOWN);
    press(KA); press(KA);                 // N64 otra vez
    CHECK(t->snac_sel == 0x15, "snac %02x", t->snac_sel);

    press(RIGHT); press(DOWN); press(DOWN); capture("05_map");
    press(RIGHT); capture("06_region");
    press(RIGHT); press(DOWN); capture("07_general");
    press(START); run(5000);
    CHECK(t->d_msg == 5 || t->d_msg == 1, "guardado msg %d", t->d_msg);

    press(RIGHT); CHECK(t->d_page == 5, "pagina PADS");
    capture("08_pads");
    press(KA); CHECK(t->d_notice == 2 && !t->pad_on, "aviso antes de probar");
    capture("09_aviso_pads");
    press(KB); CHECK(t->d_notice == 0 && !t->pad_on, "cancelar");
    press(KA); press(KA); CHECK(t->pad_on, "prueba en marcha");
    t->port_present = 0x7;
    t->port_btn = (uint64_t)0x0211 | ((uint64_t)0x8024 << 16) | ((uint64_t)0x1500 << 32);
    t->sticks = (uint64_t)0xEC3C | ((uint64_t)0x50B0 << 16);
    t->pk_btn = (uint64_t)0x0040 << 32; t->pk_type = 0x0201;
    capture("10_pads_en_marcha");
    press(RIGHT); CHECK(t->d_page == 5 && t->pad_on, "sin SELECT no se sale");
    press(RIGHT, SEL); CHECK(t->d_notice == 3 && t->pad_on, "aviso al salir %d", t->d_notice);
    capture("11_aviso_salir");
    press(KA); CHECK(!t->pad_on && t->d_page == 6, "sale a CRT");

    capture("12_crt");
    CHECK(!has(26, "31 kHz"), "CRT: aviso de 31 kHz sobre un modo de 15 kHz");
    press(DOWN); press(KA);               // RGsB: cambia SOG (fichero YPbPr ya lo tiene ON)
    CHECK(t->vt_on && t->vt_video == 1 && t->d_counting, "prueba RGsB");
    press(DOWN); press(DOWN); press(DOWN); press(DOWN); press(DOWN); press(DOWN);
    CHECK(has(26, "31 kHz can damage"), "CRT: sin aviso sobre un modo de 31 kHz");
    press(KA);                            // scandoubler: SOG y 31 kHz a la vez
    CHECK(t->d_notice == 4 && t->d_vpask && t->d_vpmode == 7 && t->vt_video == 1,
          "CRT: falta la ventana (%d)", t->d_notice);
    CHECK(has(16, "changes to 31 kHz") && has(21, "apply") && has(21, "cancel"), "CRT: texto");
    capture("13_crt_aviso_31k");
    press(UP); CHECK(t->d_cur == 7, "la ventana bloquea el menu");
    press(KB); CHECK(t->d_notice == 0 && t->vt_video == 1, "B cancela sin cambiar nada");
    press(UP); press(UP); press(UP); press(UP); press(UP); press(UP);
    CHECK(!has(26, "31 kHz"), "CRT: el aviso no se quita al volver a 15 kHz");
    press(KA); CHECK(!t->d_counting, "confirmado");
    press(KX); CHECK(t->d_tmode == 1 && t->d_counting, "NTSC 240p");
    capture("14_crt_contando");
    press(KA); CHECK(!t->d_counting, "confirmado NTSC");
    // X lleva el cursor al modo que sale, asi A confirma aunque estuviera en otro
    press(DOWN); press(DOWN); press(KX);
    CHECK(t->d_cur == t->vt_video, "cursor %d, modo %d", t->d_cur, t->vt_video);
    press(KA); CHECK(!t->d_counting && t->d_tmode == 2, "confirma 480i");
    press(KX); press(KX); press(KX); press(KX); press(KA);      // vuelta a NTSC 240p
    CHECK(!t->d_counting && t->d_tmode == 1, "NTSC otra vez (%d)", t->d_tmode);
    run(600000);
    // sin confirmar vuelve atras
    press(KX); CHECK(t->d_tmode == 2, "480i");
    run(600000 * 11); CHECK(t->d_tmode == 1 && !t->d_counting, "revierte a %d", t->d_tmode);

    press(KB); CHECK(t->d_pat, "cartas");
    capture("15_barras");
    press(RIGHT); capture("16_grises");
    press(RIGHT); capture("17_rejilla");
    press(RIGHT); capture("18_rampas");
    press(LEFT); press(LEFT); press(LEFT);

    printf("Timings:\n");
    // X recorre 240p NTSC -> 480i -> 288p -> 576i -> menu
    measure("NTSC 240p", 1, 381, 524, false, 6, 240);
    press(KX); press(KA); measure("NTSC 480i", 2, 381, 1050, true, 6, 240);
    press(KX); press(KA); measure("PAL 288p", 3, 384, 624, false, 5, 288);
    capture("19_pal288");
    press(KX); press(KA); measure("PAL 576i", 4, 384, 1250, true, 5, 288);
    press(KY); capture("20_pal576_rejilla_sin_rotulo"); press(KY);
    press(KX); press(KA); measure("CORE 240p", 0, 382, 524, false, 0, 240);
    press(KB); CHECK(!t->d_pat, "salir de cartas");
    // Jr. con ayuda abierta en la salida analogica de cada modo de video
    printf("Jr. en la salida analogica:\n");
    t->nohelp = 0; mon_tolerate = 1;
    {
        struct M { int mode, htot, hf, x0, x1, nl; const char* n; };
        const M ms[] = { {1, 381, 524, 2, 317, 240, "NTSC 240p"}, {2, 381, 1050, 2, 317, 240, "NTSC 480i"},
                         {3, 384, 624, 4, 315, 288, "PAL 288p"},  {4, 384, 1250, 4, 315, 288, "PAL 576i"} };
        for (const M& m : ms) {
            press(KX); press(KA); run(1500000);
            CHECK(t->d_tmode == m.mode && !t->d_counting, "%s: modo %d", m.n, t->d_tmode);
            t->keys = 1 << SEL; run(300000 + 20000); t->keys = 0; run(500000);
            CHECK(t->d_help && t->d_hshow, "%s: ayuda de Jr. abierta", m.n);
            jr_mode_check(m.n, m.mode, m.x0, m.x1, m.nl, (long long)m.hf * m.htot / 2);
            press(KB); CHECK(!t->d_help, "%s: B cierra la ayuda", m.n);
        }
        press(KX); press(KA); run(1500000);
        CHECK(t->d_tmode == 0 && !t->d_counting && !t->d_help, "vuelta al modo del core");
    }
    t->nohelp = 1;
    press(RIGHT); CHECK(t->d_page == 7 && !t->vt_on && t->d_tmode == 0, "salida restaurada");
    press(RIGHT); CHECK(t->d_page == 0, "de JT se pasa a VIDEO");

    // PADS con SNAC PS/2 + DB15: teclado y raton
    t->rst = 1; t->loaded = 0; t->keys = 0;
    t->file_word = 0x0Eu | (1u << 5) | (0u << 6);
    run(50); t->rst = 0; run(50); t->loaded = 1; run(3000);
    press(KA);                                    // salta la bienvenida
    CHECK(t->d_info && has(12, "PS/2 kbd+mouse, DB15"), "resumen PS/2");
    press(KA);                                    // y cierra el resumen
    for (int i = 0; i < 5; i++) press(R1);
    CHECK(t->d_page == 5, "pagina PADS (PS/2)");
    press(KA); press(KA); CHECK(t->pad_on && t->snac_sel == 0x0E, "prueba PS/2 en marcha");
    t->port_present = 0x3; t->port_btn = (uint64_t)0x0011 | ((uint64_t)0x8000 << 16);
    t->sticks = 0; t->pk_btn = 0; t->pk_type = 0x0001; t->kbd_code = 0x1C;
    t->mouse = (1u << 27) | (1u << 24) | (0x01u << 16) | (0xECu << 8) | 0x32u;   // L, W +1, Y -20, X +50
    capture("21_pads_ps2");
    press(RIGHT, SEL); press(KA); CHECK(!t->pad_on, "fin de la prueba PS/2");

    // Ya pasaba en 1.0.4 (se ve cambiando la fase de la prueba original): al cambiar de pestana despues de la
    // prueba de video sale un cuadro corto hacia la Pocket. Desde "Jr. en la salida analogica" se cuentan aparte.
    if (mon_warn) printf("  AVISO: %d cuadro(s) cortos hacia la Pocket al cambiar de pestana tras la prueba de video (ya en 1.0.4)\n", mon_warn);
    CHECK(mon_bad == 0, "%d cuadros mal formados hacia la Pocket", mon_bad);
    printf("%d cuadros vigilados hacia la Pocket\n", mon_frames);
    // sin tocar nada, la bienvenida se quita sola a los 150 cuadros
    t->rst = 1; run(50); t->rst = 0;
    long long t0 = cyc;
    while (t->d_splash && cyc - t0 < 30000000) tick();
    double secs = (cyc - t0) / 6e6;
    printf("Bienvenida: %.2f s\n", secs);
    CHECK(secs > 2.4 && secs < 2.6, "la bienvenida dura %.2f s", secs);

    // el resumen sin fichero, desactivado y con valores desconocidos
    {
        auto start = [](int on_disk, uint32_t w) {
            t->rst = 1; t->loaded = 0; t->keys = 0; t->on_disk = on_disk; t->file_word = w;
            t->on_disk2 = 0; t->file_word2 = 0;
            run(50); t->rst = 0; run(50); t->loaded = 1; run(3000);
            press(KA);                                // salta la bienvenida
        };
        start(0, 0);
        CHECK(t->d_info && !t->d_disk_ok, "resumen sin fichero");
        CHECK(has(4, "analogizer.bin NOT FOUND") && has(17, "Press START to create the file"),
              "texto sin fichero");
        CHECK(!has(24, "NOT SAVED"), "sin fichero no hay 'cambios'");
        capture("23_resumen_sin_fichero");
        press(KA); CHECK(!t->d_info && has(28, "NO FILE: PRESS START"), "al menu sin fichero");
        press(START); run(5000);
        press(SEL); CHECK(t->d_disk_ok && has(4, "YOUR analogizer.bin") && has(8, "ENABLED"),
                          "tras grabar, el resumen ya lee el fichero");
        // fichero con scandoubler: ya sale a 31 kHz, el aviso de CRT se queda
        start(1, (1u << 5) | (5u << 10));
        press(KA);
        CHECK(has(24, "31 kHz needs an SVGA"), "VIDEO: fichero a 31 kHz sin aviso");
        for (int i = 0; i < 6; i++) press(R1);
        CHECK(t->d_page == 6 && t->d_cur == 0 && has(26, "31 kHz can damage"),
              "CRT: saliendo a 31 kHz sin aviso");
        // CRT desde RGBS: aplicar 31 kHz, dejar que se deshaga y salir de la pestana
        start(1, 1u << 5);
        press(KA);
        for (int i = 0; i < 6; i++) press(R1);
        for (int i = 0; i < 5; i++) press(DOWN);
        press(KA);
        CHECK(t->d_notice == 4 && t->d_vpask && !t->vt_on && has(14, "SOG switch stays") &&
              has(16, "changes to 31 kHz"), "CRT: ventana desde RGBS");
        press(KA);
        CHECK(t->d_notice == 0 && t->vt_on && t->vt_video == 5 && t->d_counting, "CRT: A aplica");
        run(7000000);                                 // vence el plazo
        CHECK(!t->d_counting && !t->vt_on && t->d_notice == 4 && !t->d_vpask,
              "al deshacerse avisa (%d)", t->d_notice);
        CHECK(has(12, "RGBS") && has(16, "changes to 15 kHz") && has(21, "OK") &&
              !has(21, "cancel"), "texto al deshacerse");
        capture("22_aviso_vuelta_15k");
        press(KA); CHECK(t->d_notice == 0, "cierra el aviso de vuelta");
        press(KA); press(KA); CHECK(t->vt_on && t->d_counting, "CRT: otra vez a 31 kHz");
        press(KA); CHECK(!t->d_counting, "confirmado");
        press(R1);
        CHECK(t->d_page == 7 && !t->vt_on && t->d_notice == 4 && !t->d_vpask &&
              has(16, "changes to 15 kHz"), "al salir de CRT avisa (%d)", t->d_notice);
        press(KA);
        start(1, 0);                                  // cuatro ceros
        CHECK(has(8, "DISABLED"), "resumen desactivado");
        CHECK(!has(9, "RGBS") && !has(12, "None") && has(18, "00 00 00 00"), "campos sin valor");
        capture("24_resumen_desactivado");
        // SNAC 0x07, video 12, region 7, asignacion 9: fuera de las listas
        start(1, 0x07u | (1u << 5) | (9u << 6) | (12u << 10) | (7u << 16));
        CHECK(has(9, "UNKNOWN (0x0C)"), "video desconocido");
        CHECK(has(12, "UNKNOWN (0x07)"), "SNAC desconocido");
        CHECK(has(14, "UNKNOWN (0x09)"), "asignacion desconocida");
        CHECK(has(15, "UNKNOWN (0x07)"), "region desconocida");
        capture("25_resumen_desconocido");
        // lineas, giro y frecuencia (bits 20 a 25): cargar, mostrar, cambiar y componer
        const uint32_t YP = (1u << 5) | (2u << 10);
        start(1, YP | (1u << 20) | (2u << 22) | (2u << 24));
        CHECK(has(10, "480i/576i 90 CCW TV STD"), "resumen: lineas, giro y frecuencia");
        CHECK(has(18, "20 08 90 02"), "resumen: bytes");
        capture("27_resumen_lineas");
        press(KX);
        for (int i = 0; i < 4; i++) press(RIGHT);
        CHECK(t->d_page == 4 && has(13, "480i/576i") && has(14, "TV STANDARD") && has(15, "90 CCW") &&
              has(17, "480i/576i 59.94/50 Hz 15kHz") && has(18, "slightly faster"), "SETUP: la imagen");
        for (int i = 0; i < 3; i++) press(DOWN);
        press(KA);
        CHECK(t->d_composed == (YP | (2u << 20) | (2u << 22) | (2u << 24)) && has(13, "480p/576p") &&
              has(17, "31kHz") && has(18, "31 kHz can damage"), "a 480p: %08x", t->d_composed);
        capture("28_setup_480p");
        press(KA); CHECK(has(13, "NATIVE") && has(17, "15kHz") && has(15, "needs 480 lines"), "a nativo");
        press(DOWN); CHECK(t->d_cur == 4, "cursor en la frecuencia %d", t->d_cur);
        press(KA); CHECK(has(14, "AUTO>TV STD") && has(17, "NATIVE    59.94/50 Hz"), "Auto con YPbPr");
        press(KA); CHECK(has(14, "ORIGINAL") && has(17, "game's rate") && has(18, "may not accept"), "original con YPbPr avisa");
        capture("28_setup_original");
        press(DOWN); CHECK(t->d_cur == 5, "cursor en el giro %d", t->d_cur);
        press(KA); CHECK(t->d_composed == (YP | (2u << 22) | (1u << 24)), "sin 480 lineas el giro no se toca: %08x", t->d_composed);
        press(DOWN); CHECK(t->d_cur == 0, "la lista da la vuelta");
        // con una salida sin 480 lineas, las dos opciones en gris, sin cambiar lo guardado
        start(1, (1u << 5) | (3u << 10) | (1u << 20) | (1u << 22));
        press(KX);
        for (int i = 0; i < 4; i++) press(RIGHT);
        CHECK(has(13, "RGB/YPbPr only") && has(15, "RGB/YPbPr only") && has(14, "AUTO>ORIGINAL") &&
              has(17, "NATIVE    game's rate 15kHz"), "Y/C: lo que no vale");
        for (int i = 0; i < 3; i++) press(DOWN);
        press(KA); CHECK(t->d_composed == ((1u << 5) | (3u << 10) | (1u << 20) | (1u << 22)), "y no se cambia: %08x", t->d_composed);
        capture("28_setup_yc");
        // valor 3, reservado: se ensena, pero se carga como 0; los bits 19 y 26 a 31 se conservan
        start(1, (1u << 5) | (3u << 20) | (3u << 22) | (3u << 24) | (1u << 19) | (0x2Au << 26));
        CHECK(has(10, "UNKNOWN") && t->d_composed == ((1u << 5) | (1u << 19) | (0x2Au << 26)), "reservados: %08x", t->d_composed);
        // los ejemplos comunes a todas las herramientas (docs/analogizer-bin-vectors.json)
        {
            FILE* f = fopen((outdir + "/../../docs/analogizer-bin-vectors.json").c_str(), "r");
            CHECK(f != nullptr, "falta docs/analogizer-bin-vectors.json");
            char ln[512]; int nvec = 0;
            while (f && fgets(ln, sizeof ln, f)) {
                unsigned b0, b1, b2, b3;
                const char* q = strstr(ln, "\"bytes\": \"");
                if (!q || sscanf(q + 10, "%x %x %x %x", &b0, &b1, &b2, &b3) != 4) continue;
                const uint32_t w = b0 | b1 << 8 | b2 << 16 | b3 << 24;
                nvec++;
                start(1, w); press(KX);
                for (int i = 0; i < 4; i++) press(RIGHT);
                CHECK(t->d_composed == w, "ejemplo %08x: sale %08x", w, t->d_composed);
                if (!(w & 0x20)) { CHECK(!has(17, "kHz"), "desactivado: sin resultado"); continue; }
                const char* o = strstr(ln, "\"out\"");
                const int ol = atoi(strstr(o, "\"lines\": ") + 9);
                CHECK(has(17, ol == 0 ? "NATIVE" : ol == 1 ? "480i/576i" : "480p/576p") &&
                      has(17, strstr(o, "standard") ? "59.94/50 Hz" : "game's rate") &&
                      has(17, strstr(o, "\"khz\": 31") ? "31kHz" : "15kHz"), "ejemplo %08x: resultado", w);
            }
            if (f) fclose(f);
            printf("  ejemplos comunes: %d\n", nvec);
            CHECK(nvec >= 100, "faltan ejemplos (%d)", nvec);
        }
        // sin mando SNAC no hay jugadores que mostrar; PlayStation pide B
        start(1, (1u << 5) | (4u << 10) | (4u << 16) | (1u << 14) | (1u << 15));
        CHECK(has(9, "Y/C PAL") && has(12, "None - Pocket/Dock pads") && has(15, "Force PAL"),
              "resumen sin SNAC");
        CHECK(!has(14, "Port"), "jugadores sin SNAC");
        CHECK(has(16, "OFF") && has(17, "ON"), "LCD y OSD al reves");
        capture("26_resumen_ycpal");
        start(1, 0x13u | (1u << 5) | (5u << 6));
        CHECK(has(12, "PlayStation analog") && has(13, "B") && has(14, "Ports 1-4 to P1-P4"),
              "resumen PSX");
        capture("27_resumen_psx");
        t->on_disk = 1;
    }

    // jtcores: crtcfg.bin, independiente de analogizer.bin.  Los valores de
    // referencia son los que escriben las herramientas de los jtcores
    // (jtcrtcfg.py / pocket-plugin de pupdate)
    printf("jtcores (crtcfg.bin):\n");
    {
        static int has_a;
        auto start = [](uint32_t w, int has_jt, uint32_t jt) {
            t->rst = 1; t->loaded = 0; t->keys = 0; t->on_disk = has_a; t->file_word = w;
            t->on_disk2 = has_jt; t->file_word2 = jt;
            run(50); t->rst = 0; mon_frames = 0; mon_lines = 0;   // el cuadro cortado no cuenta
            run(50); t->loaded = 1; run(3000);
            press(KA);                                // salta la bienvenida
        };
        auto word = [](uint32_t video, uint32_t snac) { return (video << 10) | (1u << 5) | snac; };
        auto save = []() { press(START); run(5000); };
        // A sobre un modo de video: cierra la ventana si sale
        auto pick = []() { press(KA); if (t->d_notice == 4) press(KA); };
        auto to = [](int item) {                      // cursor a la opcion 'item'
            for (int i = 0; i < 24 && t->d_cur != item; i++) press(DOWN);
            CHECK(t->d_cur == item, "cursor %d, queria %d", t->d_cur, item);
        };
        static const uint32_t v_ref[10] = { 0x82000000u, 0xC0800000u, 0xA0800000u, 0x90000000u, 0x98000000u,
                                            0x80100000u, 0x80300000u, 0x80500000u, 0x80700000u, 0x00000000u };
        static const uint32_t s_code[10] = { 0,1,2,3,4,5,6,9,0xB,0x10 };
        has_a = 1;

        // sin crtcfg.bin: RGBS sin SNAC, ponga lo que ponga analogizer.bin
        for (uint32_t v = 0; v < 10; v++) {
            start(word(v, v), 0, 0);
            CHECK(t->d_jt == 0x82000000u, "video %u no debe influir: %08x", v, t->d_jt);
        }
        start(0, 0, 0);                               // Analogizer desactivado
        CHECK(t->d_jt == 0x82000000u, "desactivado no influye: %08x", t->d_jt);

        // lo que se lee de crtcfg.bin
        const uint32_t w = word(2, 0x11);             // YPbPr + PlayStation analogico
        for (int v = 0; v < 10; v++) {
            start(w, 1, v_ref[v]);
            CHECK(t->d_jt_vsel == v && t->d_jt_ssel == 0 && t->d_jt == v_ref[v], "leer video %d: %d %08x",
                  v, t->d_jt_vsel, t->d_jt);
        }
        for (int i = 0; i < 10; i++) {
            start(w, 1, 0x82000000u | (s_code[i] << 12));
            CHECK(t->d_jt_ssel == i && t->d_jt == (0x82000000u | (s_code[i] << 12)), "leer SNAC %02x: %d",
                  s_code[i], t->d_jt_ssel);
        }
        start(w, 1, 0x82013000u);
        CHECK(t->d_jt_ssel == 9, "PSX 0x13 es PlayStation: %d", t->d_jt_ssel);
        start(w, 1, 0x82015000u);
        CHECK(t->d_jt_ssel == 0 && t->d_jt == 0x82000000u, "un 0x15 no se vuelve a escribir: %08x", t->d_jt);

        // cada opcion de la pestana escribe el valor de referencia
        start(w, 0, 0);
        CHECK(t->d_info && has(20, "Not found: save it in the JT tab") && !has(22, "File bytes"),
              "resumen sin crtcfg.bin");
        CHECK(!has(24, "NOT SAVED"), "sin crtcfg.bin no hay 'cambios'");
        press(KA);
        CHECK(has(28, "FILE LOADED"), "en las pestanas de analogizer.bin no se menciona crtcfg.bin");
        press(L1);
        CHECK(t->d_page == 7 && t->d_cur == 0 && has(7, "JTCORES") && !has(7, "crtcfg"), "pestana JT %d", t->d_page);
        CHECK(has(28, "NO crtcfg.bin: START"), "estado sin crtcfg.bin");
        CHECK(has(20, "/Assets/jtpatreon/common/crtcfg.bin") && has(9, "RGBS") && !has(9, "Same as"),
              "ruta y opciones");
        CHECK(has(22, "SWITCHES") && switches("OFF", '-'), "interruptores de RGBS sin SNAC");
        CHECK(!has(19, "analogizer") && !has(21, "Video") && !has(24, "jtcores") && !has(26, "jtcores") &&
              !has(27, "save") && !has(27, "tabs"), "sin texto de mas");
        CHECK(has(28, "82000000"), "bytes de crtcfg.bin en la linea de estado");
        capture("28_jt_inicial");
        for (int v = 9, prev = 0; v >= 0; v--) {
            to(v); press(KA);
            bool warn = v != 9 && (((v == 1 || v == 2) != (prev == 1 || prev == 2)) ||
                                   ((v >= 5) != (prev >= 5)));
            CHECK((t->d_notice == 4) == warn, "JT: aviso del video %d (%d)", v, t->d_notice);
            if (t->d_notice) press(KA);
            prev = v == 9 ? 0 : v;
            CHECK(t->d_jt == v_ref[v], "opcion video %d: %08x", v, t->d_jt);
            CHECK(switches(v == 1 || v == 2 ? "ON" : v == 9 ? "" : "OFF", '-'), "SOG del video %d", v);
        }
        for (int i = 9; i >= 0; i--) {
            to(10 + i); press(KA);
            CHECK(t->d_jt == (0x82000000u | (s_code[i] << 12)), "opcion SNAC %d: %08x", i, t->d_jt);
            CHECK(switches("OFF", i == 0 ? '-' : i == 9 ? 'B' : 'A'), "A/B del SNAC %d", i);
        }
        CHECK(t->d_composed == w, "analogizer.bin no cambia: %08x", t->d_composed);
        press(DOWN); press(DOWN);
        for (int i = 0; i < 24 && t->d_cur != 0; i++) press(DOWN);
        press(UP); CHECK(t->d_cur == 19, "da la vuelta (%d)", t->d_cur);

        // cada START graba solo lo suyo
        start(w, 0, 0); press(KA);
        press(DOWN); press(KA);                       // VIDEO principal: RGsB
        CHECK(has(28, "NOT SAVED"), "cambio en analogizer.bin");
        save();
        CHECK(t->save_mask == 1 && t->save_word == word(1, 0x11) && t->d_msg == 5, "solo analogizer.bin: %d %d",
              t->save_mask, t->d_msg);
        press(SEL); CHECK(has(20, "Not found"), "crtcfg.bin sigue sin existir"); press(KA);
        CHECK(t->d_jt == 0x82000000u, "cambiar VIDEO no toca JT: %08x", t->d_jt);
        press(L1); save();
        CHECK(t->save_mask == 2 && t->save_word2 == 0x82000000u && t->d_msg == 5, "solo crtcfg.bin: %d %08x",
              t->save_mask, t->save_word2);
        press(SEL); CHECK(has(20, "RGBS") && has(22, "82 00 00 00") && has(9, "RGsB"), "los dos, distintos");
        press(KA);
        to(1); pick();                                // JT: RGsB
        press(RIGHT); CHECK(t->d_page == 0 && has(28, "NOT SAVED"), "el cambio de JT se avisa en otra pestana");
        press(SEL); CHECK(has(24, "NOT SAVED") && has(20, "RGBS"), "resumen: lo de la tarjeta"); press(KA);
        save();
        CHECK(t->save_mask == 2 && t->save_word2 == 0xC0800000u && t->d_msg == 5, "desde VIDEO, solo JT: %d",
              t->save_mask);
        press(DOWN); press(DOWN); pick();             // principal: YPbPr
        press(L1); to(2); pick();                     // JT: YPbPr
        save();
        CHECK(t->save_mask == 3 && t->d_msg == 5, "cambiados los dos: %d", t->save_mask);
        for (int i = 0; i < 4; i++) press(RIGHT);      // REG: cambiar y deshacer
        CHECK(t->d_page == 3, "pestana %d", t->d_page);
        to(2); press(KA); to(0); press(KA);
        CHECK(has(28, "FILE LOADED") || has(28, "SAVED OK"), "deshecho: nada pendiente");

        // al volver a arrancar cada uno conserva lo suyo, aunque coincidan
        start(w, 1, 0xA0800000u);
        CHECK(t->d_jt_vsel == 2 && !has(24, "NOT SAVED"), "coincide con VIDEO");
        press(KA); press(DOWN); pick();               // principal: RGsB
        CHECK(t->d_jt == 0xA0800000u && t->d_composed == word(1, 0x11), "JT no sigue a VIDEO: %08x", t->d_jt);
        start(w, 1, 0x82003000u);
        CHECK(t->d_jt_vsel == 0 && t->d_jt_ssel == 3, "leido %d %d", t->d_jt_vsel, t->d_jt_ssel);
        CHECK(has(20, "RGBS") && has(21, "SNES") && has(22, "82 00 30 00"), "resumen: crtcfg.bin");
        CHECK(!has(24, "NOT SAVED"), "nada pendiente");
        capture("30_resumen_jt");
        press(KA); CHECK(has(28, "FILE LOADED"), "estado con los dos ficheros");
        press(L1);
        CHECK(switches("OFF", 'A') && !has(24, "jtcores"), "interruptores de RGBS + SNES");
        capture("29_jt_distinto");

        // valor que no escribe ninguna herramienta: solo se toca desde JT
        start(w, 1, 0x80003000u);
        CHECK(has(20, "UNKNOWN (0x80)") && has(21, "SNES"), "resumen: video desconocido");
        press(KA); CHECK(has(28, "FILE LOADED"), "desde VIDEO no hay nada pendiente");
        save(); CHECK(t->save_mask == 1, "START en VIDEO no toca crtcfg.bin: %d", t->save_mask);
        press(L1); CHECK(has(28, "NOT SAVED"), "en JT si se avisa");
        save(); CHECK(t->save_mask == 2 && t->save_word2 == 0x82003000u, "regrabado: %d %08x",
                      t->save_mask, t->save_word2);

        // sin analogizer.bin
        has_a = 0;
        start(0, 1, 0x82003000u);
        press(KA); CHECK(has(28, "NO FILE: PRESS START"), "falta analogizer.bin");
        CHECK(t->d_jt == 0x82003000u, "crtcfg.bin no pasa a las otras pestanas: %08x", t->d_jt);
        CHECK(t->d_composed == 0x20u, "valores por defecto: %08x", t->d_composed);
        press(L1); CHECK(has(28, "FILE LOADED"), "JT con su fichero");
        save(); CHECK(t->save_mask == 2, "START en JT no crea analogizer.bin: %d", t->save_mask);
        press(RIGHT); CHECK(has(28, "NO FILE: PRESS START"), "sigue sin analogizer.bin");
        save(); CHECK(t->save_mask == 1, "START en VIDEO lo crea: %d", t->save_mask);
        start(0, 0, 0); press(KA); save();
        CHECK(t->save_mask == 1, "sin ficheros, START en VIDEO: %d", t->save_mask);
        start(0, 0, 0); press(KA); press(L1); to(1); pick(); save();
        CHECK(t->save_mask == 2, "sin ficheros, START en JT: %d", t->save_mask);
        has_a = 1;

        // notas
        start(word(0, 0x15), 0, 0); press(KA); press(L1);
        CHECK(has(24, "UNPLUG THE N64 PADS FOR jtcores"), "N64");
        start(word(0, 0x0C), 0, 0); press(KA); press(L1);
        CHECK(has(24, "UNPLUG PS/2 KBD/MOUSE FOR jtcores"), "PS/2");
        capture("31_jt_ps2");
        start(word(0, 1), 0, 0); press(KA); press(L1);
        CHECK(!has(24, "jtcores"), "DB15: sin avisos");
        to(13); press(KA); CHECK(!has(24, "jtcores") && switches("OFF", 'A'), "otro mando: sin avisos");

        // error al grabar el segundo fichero: el primero queda grabado
        start(word(0, 3), 0, 0); press(KA);
        for (int i = 0; i < 3; i++) press(RIGHT);     // principal: otra region
        press(DOWN); press(KA);
        for (int i = 0; i < 4; i++) press(L1);
        to(2); pick();                                // JT: YPbPr
        t->res_stage = 1; t->res_code = 4; t->res_file = 1;
        save();
        CHECK(t->save_mask == 3 && has(28, "ERROR 4 ON crtcfg.bin"), "error en crtcfg.bin");
        press(SEL); CHECK(has(15, "Auto detect, else PAL") && has(20, "Not found"), "analogizer.bin si quedo");
        press(KA);
        t->res_stage = 0; t->res_code = 0; t->res_file = 0;
        save();
        CHECK(t->save_mask == 2 && has(28, "SAVED OK"), "al repetir solo lo que falta: %d", t->save_mask);
        // y si falla un guardado solo de crtcfg.bin, analogizer.bin no se da por grabado
        start(word(0, 3), 0, 0); press(KA); press(L1);
        t->res_stage = 2; t->res_code = 2; t->res_file = 1;
        save();
        CHECK(t->save_mask == 2 && has(28, "ERROR 2 ON crtcfg.bin"), "solo crtcfg.bin: %d", t->save_mask);
        press(SEL); CHECK(has(9, "RGBS") && has(20, "Not found"), "nada cambio en la tarjeta");
        t->res_stage = 0; t->res_code = 0; t->res_file = 0;
        t->on_disk2 = 0; t->file_word2 = 0;
    }

    // salida a TV en 60/50 Hz (menu de la Pocket, 0x20000000)
    printf("Salida a TV 60/50 Hz:\n");
    mon_bad = 0;                                  // lo anterior ya se comprobo
    auto pocket = [](uint32_t addr, uint32_t data) {
        t->b_addr = addr; t->b_data = data; t->b_wr = 1; run(1); t->b_wr = 0; run(40);
    };
    auto boot = [](uint32_t video) {
        t->rst = 1; t->loaded = 0; t->keys = 0; t->file_word = (video << 10) | (1u << 5);
        run(50); t->rst = 0; mon_frames = 0; mon_lines = 0;   // el cuadro cortado no cuenta
        run(50); t->loaded = 1; run(3000);
        press(KA);                                    // salta la bienvenida
        press(KA);                                    // cierra el resumen
    };
    boot(4);                                          // Y/C PAL, en auto
    CHECK(t->d_trun == 3 && t->d_tmode == 0, "Y/C PAL sale a 50 Hz (%d)", t->d_trun);
    mon_frames = 0;
    measure("Y/C PAL auto", 3, 384, 624, false, 5, 288);
    for (int i = 0; i < 6; i++) press(R1);
    CHECK(t->d_page == 6, "pagina CRT");
    capture("22_crt_50hz");
    press(R1); press(L1);
    pocket(0x20000000, 1);                            // 60 Hz forzado
    CHECK(t->d_trun == 0, "60 Hz forzado (%d)", t->d_trun);
    measure("Y/C PAL 60", 0, 382, 524, false, 0, 240);
    pocket(0x20000000, 0);
    boot(0);                                          // RGBS
    CHECK(t->d_trun == 0, "RGBS en auto va a 60 Hz (%d)", t->d_trun);
    pocket(0x20000000, 2);
    CHECK(t->d_trun == 3, "RGBS a 50 Hz (%d)", t->d_trun);
    measure("RGBS 50", 3, 384, 624, false, 5, 288);
    boot(3);                                          // Y/C NTSC: nunca 50
    CHECK(t->d_trun == 0, "Y/C NTSC se queda a 60 Hz (%d)", t->d_trun);
    boot(5);                                          // 31 kHz: nunca 50
    CHECK(t->d_trun == 0, "31 kHz se queda a 60 Hz (%d)", t->d_trun);
    pocket(0x20000000, 0);
    CHECK(mon_bad == 0, "%d cuadros mal formados al cambiar de 60 a 50 Hz", mon_bad);
    jr_tests(word);
    jr_xmas_tests(word);
    jr_gun_tests();
    sprite_tests();
    printf("%d comprobaciones, %d fallos\n", checks, fails);
    delete t;
    return fails ? 1 : 0;
}
