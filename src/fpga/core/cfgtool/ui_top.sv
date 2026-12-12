//------------------------------------------------------------------------------
// ui_top.sv - Pantalla del configurador: temporizacion + menu + dibujo.
// Dominio clk_vid (6 MHz, 1 pixel/ciclo).
//
//   menu_ctrl    estado y botones
//   ui_view      escribe la Text RAM (pantallas de tools/gen_ui.py)
//   video_timing 240p/480i/288p/576i
//   text_layer   pinta la Text RAM
//   test_pattern cartas de ajuste
//   splash_layer pantalla de bienvenida
//
// Hay dos salidas: la de la Pocket/Dock (siempre 320x240) y la analogica, con
// sus propios borrados y sincronismo compuesto.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module ui_top #(
    // rutas relativas a src/fpga (literales: Quartus no siempre concatena cadenas)
    parameter        PAGES_FILE   = "core/cfgtool/data/pages.hex",
    parameter        CHARROM_FILE = "core/cfgtool/data/charrom.hex",
    parameter        PALETTE_FILE = "core/cfgtool/data/palette.hex",
    parameter        TEXTRAM_FILE = "core/cfgtool/data/textram_init.hex",
    parameter [23:0] REPEAT_DELAY = 24'd2_400_000,
    parameter [23:0] REPEAT_RATE  = 24'd600_000,
    parameter [23:0] VT_SECOND    = 24'd6_000_000,  // solo se cambia al simular
    parameter [7:0]  SPLASH_FRAMES = 8'd150         // bienvenida: 2,5 s; 0 = sin ella
)(
    input  wire        clk_vid,
    input  wire        rst,
    input  wire [15:0] keys,

    input  wire        loaded,
    input  wire        on_disk,
    input  wire [31:0] file_word,
    output wire        save_tgl,
    output wire [31:0] save_word,
    input  wire        done_tgl,
    input  wire [1:0]  res_stage,
    input  wire [2:0]  res_code,

    // mandos para PADS (ya sincronizados a clk_vid)
    input  wire [63:0] port_btn,
    input  wire [3:0]  port_present,
    input  wire [63:0] pk_btn,
    input  wire [15:0] pk_type,
    input  wire [63:0] sticks,
    input  wire [7:0]  kbd_code,
    input  wire [31:0] mouse,         // {listo, botones M/R/L, rueda, y, x}

    // ordenes de las pestanas de prueba hacia el Analogizer
    output wire        pad_on,
    output wire [4:0]  snac_sel,
    output wire [3:0]  assign_out,
    output wire        vt_on,
    output wire [3:0]  vt_video,

    // video de la Pocket, registrado en clk_vid; hs/vs activos en alto (nivel)
    output reg  [23:0] rgb,
    output reg         de,
    output reg         hs,
    output reg         vs,

    // video analogico
    output reg  [23:0] an_rgb,
    output reg         an_hs,
    output reg         an_vs,
    output reg         an_hblank,
    output reg         an_vblank,
    output reg         an_cs_ext,     // 1 = usar an_csync
    output reg         an_csync       // activo bajo
);
    wire        inited, ena, screen_on, osd, pat_on, overlay_on, counting;
    wire        arm_sog, arm_31k, out_on, sog_note;
    wire [2:0]  page, region, tmode, pat_sel, notice, err_code;
    wire [4:0]  cur, snac;
    wire [3:0]  assign_sel, assign_eff, video, msg, sec_left, armed, out_video;
    wire [31:0] composed;

    assign snac_sel   = snac;
    assign assign_out = assign_eff;

    //------------------------------------------------------- bienvenida
    // SPLASH_FRAMES cuadros o hasta pulsar un boton.  Mientras dura, el menu no
    // ve los botones; se quita cuando estan sueltos, asi la pulsacion que la
    // salta no hace nada mas.
    wire      t_vs_apf;
    reg       splash = (SPLASH_FRAMES != 8'd0);
    reg       skip   = 1'b0;
    reg [7:0] sp_cnt = 8'd0;
    reg       sp_vs  = 1'b0;
    always @(posedge clk_vid) begin
        sp_vs <= t_vs_apf;
        if (rst) begin
            splash <= (SPLASH_FRAMES != 8'd0); skip <= 1'b0; sp_cnt <= 8'd0;
        end else if (splash) begin
            if (keys != 16'd0) skip <= 1'b1;
            if (t_vs_apf && !sp_vs && sp_cnt != SPLASH_FRAMES) sp_cnt <= sp_cnt + 8'd1;
            if ((skip || sp_cnt == SPLASH_FRAMES) && keys == 16'd0) splash <= 1'b0;
        end
    end
    wire [15:0] menu_keys = splash ? 16'd0 : keys;

    menu_ctrl #(
        .REPEAT_DELAY (REPEAT_DELAY),
        .REPEAT_RATE  (REPEAT_RATE),
        .VT_SECOND    (VT_SECOND)
    ) u_menu (
        .clk(clk_vid), .rst(rst), .keys(menu_keys),
        .loaded(loaded), .on_disk(on_disk), .file_word(file_word),
        .save_tgl(save_tgl), .save_word(save_word),
        .done_tgl(done_tgl), .res_stage(res_stage), .res_code(res_code),
        .inited(inited), .page(page), .cur(cur), .ena(ena), .snac(snac),
        .assign_sel(assign_sel), .assign_eff(assign_eff), .video(video),
        .screen_on(screen_on), .osd(osd), .region(region), .composed(composed),
        .msg(msg), .err_code(err_code),
        .pad_on(pad_on), .vt_on(vt_on), .vt_video(vt_video), .tmode(tmode),
        .pat_on(pat_on), .pat_sel(pat_sel), .overlay_on(overlay_on),
        .counting(counting), .sec_left(sec_left), .armed(armed),
        .arm_sog(arm_sog), .arm_31k(arm_31k), .out_on(out_on), .out_video(out_video),
        .notice(notice), .sog_note(sog_note)
    );

    wire        wr_en;
    wire [10:0] wr_addr;
    wire [15:0] wr_data;

    ui_view #(.PAGES_FILE(PAGES_FILE)) u_view (
        .clk(clk_vid),
        .inited(inited), .page(page), .cur(cur), .ena(ena), .snac(snac),
        .assign_sel(assign_sel), .assign_eff(assign_eff), .video(video),
        .screen_on(screen_on), .osd(osd), .region(region), .composed(composed),
        .msg(msg), .err_code(err_code),
        .pad_on(pad_on), .vt_on(vt_on), .vt_video(vt_video), .tmode(tmode),
        .pat_on(pat_on), .counting(counting), .sec_left(sec_left), .armed(armed),
        .arm_sog(arm_sog), .arm_31k(arm_31k), .out_on(out_on), .out_video(out_video),
        .notice(notice), .sog_note(sog_note),
        .port_btn(port_btn), .port_present(port_present),
        .pk_btn(pk_btn), .pk_type(pk_type), .sticks(sticks), .kbd_code(kbd_code), .mouse(mouse),
        .wr_en(wr_en), .wr_addr(wr_addr), .wr_data(wr_data)
    );

    //------------------------------------------------------------ temporizacion
    wire [8:0] ui_x, ax, al, x_first, x_last;
    wire [7:0] ui_y;
    wire [9:0] ay;
    wire       t_de, t_hs, t_vs, t_hb, t_vb, t_cs_ext, t_cs, t_ilace, t_pal;

    video_timing u_timing (
        .clk(clk_vid), .reset(rst), .mode(tmode),
        .ui_x(ui_x), .ui_y(ui_y), .ui_de(t_de), .hsync(t_hs), .vs_apf(t_vs_apf),
        .vsync(t_vs), .hblank(t_hb), .vblank(t_vb), .cs_ext(t_cs_ext), .csync(t_cs),
        .ax(ax), .al(al), .ay(ay), .ilace(t_ilace), .pal625(t_pal),
        .x_first(x_first), .x_last(x_last)
    );

    wire        x_de, x_hs, x_vs;
    wire [17:0] x_rgb;
    wire [7:0]  x_vpos;

    text_layer #(
        .CHARROM_FILE (CHARROM_FILE),
        .PALETTE_FILE (PALETTE_FILE),
        .TEXTRAM_FILE (TEXTRAM_FILE)
    ) u_text (
        .clk(clk_vid),
        .hpos(ui_x), .vpos(ui_y),
        .de_in(t_de), .hs_in(t_hs), .vs_in(t_vs_apf),
        .hblank_in(1'b0), .vblank_in(1'b0),
        .wr_clk(clk_vid), .wr_en(wr_en), .wr_addr(wr_addr), .wr_data(wr_data),
        .hpos_out(), .vpos_out(x_vpos),
        .de_out(x_de), .hs_out(x_hs), .vs_out(x_vs),
        .hblank_out(), .vblank_out(),
        .rgb_out(x_rgb)
    );

    // las senales analogicas y las coordenadas de las cartas se retrasan lo
    // mismo que la capa de texto (3 ciclos)
    localparam W = 9 + 9 + 10 + 2 + 9 + 9 + 5;
    wire [W-1:0] an_now = {ax, al, ay, t_ilace, t_pal, x_first, x_last,
                           t_vs, t_hb, t_vb, t_cs_ext, t_cs};
    reg  [W-1:0] an_d1, an_d2, an_d3;
    always @(posedge clk_vid) begin
        an_d1 <= an_now; an_d2 <= an_d1; an_d3 <= an_d2;
    end
    wire [8:0] d_ax, d_al, d_x0, d_x1;
    wire [9:0] d_ay;
    wire       d_ilace, d_pal, d_vs, d_hb, d_vb, d_cs_ext, d_cs;
    assign {d_ax, d_al, d_ay, d_ilace, d_pal, d_x0, d_x1,
            d_vs, d_hb, d_vb, d_cs_ext, d_cs} = an_d3;

    //------------------------------------------------------------------ mezcla
    wire [23:0] pat_rgb;
    test_pattern u_pat (
        .sel(pat_sel), .x(d_ax), .al(d_al), .ay(d_ay), .ilace(d_ilace),
        .pal625(d_pal), .x_first(d_x0), .x_last(d_x1), .rgb(pat_rgb)
    );
    wire [23:0] splash_rgb;
    splash_layer u_splash (.clk(clk_vid), .x(ui_x), .y(ui_y), .rgb(splash_rgb));

    // con las cartas en pantalla, las filas de texto 27 y 28 quedan de rotulo
    wire band = overlay_on && x_de && (x_vpos[7:3] == 5'd27 || x_vpos[7:3] == 5'd28);

    // RGB666 -> RGB888 replicando los bits altos
    wire [23:0] text_rgb = {x_rgb[17:12], x_rgb[17:16],
                            x_rgb[11:6],  x_rgb[11:10],
                            x_rgb[5:0],   x_rgb[5:4]};
    wire [23:0] pix = (pat_on && !band) ? pat_rgb : !x_de ? 24'd0 :
                      splash ? splash_rgb : text_rgb;

    always @(posedge clk_vid) begin
        rgb       <= x_de ? pix : 24'd0;
        de        <= x_de;
        hs        <= x_hs;
        vs        <= x_vs;
        an_rgb    <= (!d_hb && !d_vb) ? pix : 24'd0;
        an_hs     <= x_hs;
        an_vs     <= d_vs;
        an_hblank <= d_hb;
        an_vblank <= d_vb;
        an_cs_ext <= d_cs_ext;
        an_csync  <= d_cs;
    end
endmodule
`default_nettype wire
