// Banco de sprite_test.sv.  Todo se mide sobre las muestras que tomaria el
// Analogizer: una por flanco de subida de ce_pix.
#include "Vsprite_test.h"
#include "verilated.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

static int checks = 0, fails = 0;
#define CHECK(c, ...) do { ++checks; if (!(c)) { ++fails; \
    printf("  FALLO: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

struct Px { uint64_t t; uint32_t rgb; bool hb, vb, cs; };

struct Sim {
    Vsprite_test top;
    uint64_t t = 0;
    bool ce_q = false;
    uint32_t last_rgb = 0; bool last_hb = 1, last_vb = 1, last_cs = 1;
    int unstable = 0;            // datos que cambian con ce_pix alto
    void tick(std::vector<Px>* v) {
        top.clk = 0; top.eval();
        top.clk = 1; top.eval();
        ++t;
        if (top.ce_pix && !ce_q) {
            if (v) v->push_back({t, top.rgb, (bool)top.hblank, (bool)top.vblank, (bool)top.csync});
            last_rgb = top.rgb; last_hb = top.hblank; last_vb = top.vblank; last_cs = top.csync;
        } else if (top.ce_pix && (top.rgb != last_rgb || top.hblank != last_hb ||
                                  top.vblank != last_vb || top.csync != last_cs)) {
            ++unstable;
        }
        ce_q = top.ce_pix;
    }
};

struct Mode { const char* name; int mode, htotal, lines, field_lines, clks, active_off; bool prog; double fh, fv; };
static const Mode MODES[] = {
    {"480i", 0, 381, 480, 240, 8, 53, false, 15748.0, 59.99},
    {"480p", 1, 381, 480, 480, 4, 54, true,  31496.0, 59.99},
    {"576i", 2, 384, 576, 288, 8, 59, false, 15625.0, 50.00},
    {"576p", 3, 384, 576, 576, 4, 59, true,  31250.0, 50.00},
};

static void save(const std::string& path, const std::vector<uint32_t>& img, int w, int h) {
    FILE* f = fopen(path.c_str(), "wb");
    fprintf(f, "P6\n%d %d\n255\n", w, h);
    for (uint32_t c : img) { fputc(c >> 16, f); fputc(c >> 8, f); fputc(c, f); }
    fclose(f);
}

// Analiza las muestras: sincronismo, activo, negro en el borrado y cuadro
static void analyse(const Mode& m, const std::vector<Px>& v, const std::string& out) {
    const int half = m.htotal / 2;
    bool clk_ok = true, black_ok = true;
    for (size_t i = 1; i < v.size(); ++i) if (v[i].t - v[i - 1].t != (uint64_t)m.clks) clk_ok = false;
    for (const Px& p : v) if ((p.hb || p.vb) && p.rgb) black_ok = false;
    CHECK(clk_ok, "%s: un pixel no dura %d ciclos", m.name, m.clks);
    CHECK(black_ok, "%s: hay color durante el borrado", m.name);

    // pulsos bajos de csync: {inicio (muestra), ancho}
    std::vector<std::pair<size_t, int>> pulses;
    for (size_t i = 1; i < v.size(); ++i)
        if (!v[i].cs && v[i - 1].cs) {
            size_t j = i;
            while (j < v.size() && !v[j].cs) ++j;
            if (j < v.size()) pulses.push_back({i, int(j - i)});
        }
    auto is_broad = [&](int w) { return w > half / 2; };
    // comienzo de cada vertical: primer pulso ancho de cada grupo
    std::vector<size_t> vsync;
    size_t last_broad = 0;
    int nbroad = 0, neq = 0, nhs = 0;
    std::vector<int> broad_counts;
    for (size_t k = 0; k < pulses.size(); ++k) {
        auto [i, w] = pulses[k];
        if (is_broad(w)) {
            if (vsync.empty() || i - last_broad > size_t(4 * m.htotal)) {
                if (!vsync.empty()) broad_counts.push_back(nbroad);
                vsync.push_back(i); nbroad = 0;
            }
            last_broad = i; ++nbroad;
        }
        if (w == 14) ++neq;
        else if (w == 28) ++nhs;
        else CHECK(w == (m.prog ? m.htotal - 28 : half - 28) || w == (m.htotal - half) - 28,
                   "%s: pulso de %d px", m.name, w);
    }
    CHECK(vsync.size() >= 4, "%s: solo %zu verticales", m.name, vsync.size());
    if (vsync.size() < 4) return;
    for (int c : broad_counts) CHECK(c == (m.lines == 480 ? 6 : 5), "%s: %d pulsos anchos", m.name, c);
    CHECK(m.prog ? neq == 0 : neq > 0, "%s: igualacion %d", m.name, neq);

    // periodo de linea entre pulsos normales consecutivos (por pareja)
    int bad_line = 0;
    for (size_t k = 1; k < pulses.size(); ++k)
        if (pulses[k].second == 28 && pulses[k - 1].second == 28 &&
            pulses[k].first - pulses[k - 1].first != size_t(m.htotal)) ++bad_line;
    CHECK(bad_line == 0, "%s: %d lineas con periodo distinto de %d px", m.name, bad_line, m.htotal);

    double tv = double(v[vsync[2]].t - v[vsync[0]].t) / 48e6 / 2.0;      // media de 2
    double fh = 48e6 / (double(m.htotal) * m.clks);
    int hl_per_v = int(double(v[vsync[1]].t - v[vsync[0]].t) / m.clks * 2.0 / m.htotal + 0.5);
    CHECK(std::abs(1.0 / tv - m.fv) < 0.01, "%s: Fv %.3f", m.name, 1.0 / tv);
    CHECK(std::abs(fh - m.fh) < 1.0, "%s: Fh %.1f", m.name, fh);

    // lineas activas entre dos verticales y su posicion respecto al vertical
    int tops[2] = {0, 0};
    std::vector<std::vector<size_t>> fields;
    for (int f = 0; f < 2; ++f) {
        std::vector<size_t> starts;
        for (size_t i = vsync[f]; i < vsync[f + 1]; ++i) {
            bool a = !v[i].hb && !v[i].vb;
            bool b = !v[i - 1].hb && !v[i - 1].vb;
            if (a && !b) starts.push_back(i);
        }
        CHECK((int)starts.size() == m.field_lines, "%s: %zu lineas activas, esperadas %d",
              m.name, starts.size(), m.field_lines);
        for (size_t s : starts) {
            int n = 0;
            while (s + n < v.size() && !v[s + n].hb) ++n;
            if (n != 320) { CHECK(false, "%s: linea activa de %d px", m.name, n); break; }
        }
        if (!starts.empty()) tops[f] = int(starts[0] - vsync[f]);
        fields.push_back(starts);
        // cada linea activa empieza active_off pixeles despues del flanco de sincronismo
        for (size_t s : starts) {
            size_t j = s;
            while (j > 0 && !(v[j - 1].cs && !v[j].cs)) --j;
            if (int(s - j) != m.active_off) { CHECK(false, "%s: porche %zu", m.name, s - j); break; }
        }
    }

    // cuadro: en entrelazado, el campo cuya imagen empieza antes (respecto a su
    // vertical) es el de arriba; la diferencia debe ser media linea
    std::vector<uint32_t> img(320 * m.lines, 0x00FF00);
    if (!m.prog) {
        CHECK(std::abs(std::abs(tops[0] - tops[1]) - half) <= 1,
              "%s: los campos no se separan media linea (%d / %d)", m.name, tops[0], tops[1]);
        CHECK(hl_per_v == (m.lines == 480 ? 525 : 625), "%s: %d medias lineas por campo", m.name, hl_per_v);
    }
    for (int f = 0; f < (m.prog ? 1 : 2); ++f) {
        int par = m.prog ? 0 : (tops[f] > tops[f ^ 1] ? 1 : 0);
        for (size_t k = 0; k < fields[f].size(); ++k) {
            int y = m.prog ? int(k) : int(2 * k) + par;
            for (int x = 0; x < 320 && y < m.lines; ++x) img[y * 320 + x] = v[fields[f][k] + x].rgb;
        }
    }
    save(out, img, 320, m.lines);
    printf("  %-5s Fh %.3f kHz  Fv %.2f Hz  %d px/linea (320 activos)  %d lineas/%s  pixel %d MHz\n",
           m.name, fh / 1000.0, 1.0 / tv, m.htotal, m.field_lines, m.prog ? "cuadro" : "campo", 48 / m.clks);
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    std::string dir = argc > 1 ? argv[1] : ".";
    for (const Mode& m : MODES) {
        Sim s;
        auto& d = s.top;
        d.on = 0; d.mode = m.mode; d.num = 6; d.speed = 2; d.bg = 0; d.pause = 0; d.sec = 0; d.xmas = 0;
        for (int i = 0; i < 40; ++i) s.tick(nullptr);
        d.on = 1;
        const uint64_t frame = uint64_t(m.htotal) * m.clks * (m.prog ? m.lines == 480 ? 525 : 625
                                                                    : m.lines == 480 ? 525 : 625);
        // primero un rato para que los sprites se separen de la posicion inicial
        for (uint64_t i = 0; i < frame * 12; ++i) s.tick(nullptr);
        d.pause = 1;                              // quieto: los dos campos del mismo cuadro
        for (uint64_t i = 0; i < frame * 2; ++i) s.tick(nullptr);
        std::vector<Px> v;
        v.reserve(frame * 5 / m.clks);
        for (uint64_t i = 0; i < frame * 4; ++i) s.tick(&v);
        CHECK(s.unstable == 0, "%s: datos inestables con ce_pix alto (%d)", m.name, s.unstable);
        analyse(m, v, dir + "/spr_" + m.name + ".ppm");

        if (m.mode == 1) {                        // 16 sprites a 31 kHz: el peor caso
            d.num = 16; d.bg = 2; d.sec = 7;
            for (uint64_t i = 0; i < frame * 2; ++i) s.tick(nullptr);
            std::vector<Px> w;
            for (uint64_t i = 0; i < frame * 4; ++i) s.tick(&w);
            analyse(m, w, dir + "/spr_480p_x16.ppm");
        }
    }
    // cambio de modo y movimiento en marcha
    {
        Sim s;
        auto& d = s.top;
        d.on = 0; d.mode = 0; d.num = 4; d.speed = 1; d.bg = 1; d.pause = 0; d.sec = 0; d.xmas = 1;
        for (int i = 0; i < 40; ++i) s.tick(nullptr);
        d.on = 1;
        const uint64_t frame = 381ull * 8 * 525;
        for (uint64_t i = 0; i < frame * 20; ++i) s.tick(nullptr);
        for (int md : {2, 1, 3, 0}) {
            d.mode = md;
            for (uint64_t i = 0; i < frame * 2; ++i) s.tick(nullptr);   // entra en el cuadro siguiente
            std::vector<Px> w;
            for (uint64_t i = 0; i < frame * 3; ++i) s.tick(&w);
            analyse(MODES[md], w, dir + "/spr_cambio_" + MODES[md].name + ".ppm");
        }
    }
    printf("%d comprobaciones, %d fallos\n", checks, fails);
    return fails ? 1 : 0;
}
