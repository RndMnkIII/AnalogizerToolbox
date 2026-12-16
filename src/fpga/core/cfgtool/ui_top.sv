//------------------------------------------------------------------------------
// ui_top.sv - Pantalla de Analogizer Toolbox: temporizacion + menu + dibujo.
// Dominio clk_vid (6 MHz, 1 pixel/ciclo).
//
//   menu_ctrl    estado y botones
//   ui_view      escribe la Text RAM (pantallas de tools/gen_ui.py)
//   video_timing 240p/480i/288p/576i
//   text_layer   pinta la Text RAM
//   test_pattern cartas de ajuste
//   splash_layer pantalla de bienvenida
//   gun_test     prueba de la GunCon (valores y punto de mira)
//   assist_top   Analogizer Jr.: ayuda con SELECT mantenido y globo de texto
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
    parameter [7:0]  SPLASH_FRAMES = 8'd150,        // bienvenida: 2,5 s; 0 = sin ella
    // Analogizer Jr. (solo se cambian al simular)
    parameter [25:0] HELP_HOLD        = 26'd6_000_000,   // SELECT mantenido: 1 s
    parameter [23:0] HELP_TYPE        = 24'd80_000,      // un caracter cada 13 ms
    parameter [27:0] HELP_WELCOME_CYC = 28'd36_000_000,  // presentacion: 6 s tras el resumen
    parameter [24:0] HELP_HIT_CYC     = 25'd18_000_000,  // GunCon: el susto de Jr. dura 3 s
    parameter [23:0] JR_TICK          = 24'd300_000      // marca de animacion: 50 ms
)(
    input  wire        clk_vid,
    input  wire        rst,
    input  wire [15:0] keys,

    input  wire        loaded,
    input  wire        on_disk,
    input  wire [31:0] file_word,
    input  wire        on_disk2,      // crtcfg.bin (jtcores)
    input  wire [31:0] file_word2,
    output wire        save_tgl,
    output wire [31:0] save_word,
    output wire [31:0] save_word2,
    output wire [1:0]  save_mask,     // [0] analogizer.bin, [1] crtcfg.bin
    input  wire        done_tgl,
    input  wire [1:0]  res_stage,
    input  wire [2:0]  res_code,
    input  wire        res_file,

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

    // prueba de sprites por YPbPr (sprite_test.sv, en core_top)
    output wire        spr_on,
    output wire [1:0]  spr_mode,      // {PAL, progresivo}
    output wire [4:0]  spr_num,
    output wire [1:0]  spr_speed,
    output wire [1:0]  spr_bg,
    output wire        spr_pause,
    output wire [3:0]  spr_sec,       // cuenta atras en curso (0 = ninguna)

    // prueba de la GunCon: ordenes al SIO y resultado (dominio 48 MHz)
    output wire        gun_on,
    output wire [3:0]  gun_video,
    output reg         gun_poll_tgl,  // cambia al acabar la zona de imagen
    output reg         gun_csync,     // sincronismo para la pistola (activo bajo)
    input  wire        gun_res_tgl,
    input  wire        gun_res_ok,
    input  wire [7:0]  gun_res_id,
    input  wire        gun_res_port,
    input  wire [15:0] gun_res_btn,
    input  wire [15:0] gun_res_x,
    input  wire [15:0] gun_res_y,

    // ajustes del menu de la Pocket (opt_regs.sv, ya en clk_vid)
    input  wire [1:0]  opt_tv,
    input  wire [1:0]  opt_std,
    input  wire        opt_sync,
    input  wire [3:0]  opt_vs_ntsc,
    input  wire [3:0]  opt_vs_pal,
    input  wire signed [8:0] opt_cal_x,
    input  wire signed [8:0] opt_cal_y,
    input  wire [7:0]  opt_light,
    input  wire        opt_help,      // asistente Jr. activado
    input  wire        xmas,          // look navideno de Jr. (fecha de la Pocket, ver xmas_date)
    input  wire        opt_hlang,     // 0 ingles, 1 espanol
    output wire        req_tgl,       // cambios hechos con los botones
    output wire [3:0]  req_idx,
    output wire [31:0] req_data,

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
    wire        out_on, info_on, disk_ok, vp_sog, vp_freq, vp_ask;
    wire [31:0] disk_word;
    wire [2:0]  page, region, tmode, pat_sel, notice, err_code;
    wire [4:0]  cur, snac;
    wire [3:0]  assign_sel, assign_eff, video, msg, sec_left, out_video, vp_mode;
    wire [31:0] composed, jt_composed, jt_disk;
    wire [3:0]  jt_vsel, jt_ssel, jt_video;
    wire [4:0]  jt_snac;
    wire        jt_ok, unsaved;
    wire        vp_31k;
    wire [1:0]  spr_sel;

    wire        gun_pal, gun_comp, gun_arm, gun_clr, gun_hit, gun_ovl;
    wire        cal_set;
    wire signed [8:0] cal_x_new, cal_y_new;
    wire [2:0]  tmode_run;
    wire [3:0]  gun_vs_dly;
    wire [4:0]  gun_row;
    wire [5:0]  gun_col;
    wire [11:0] gun_cell;
    wire [23:0] gun_rgb;

    assign spr_mode   = {spr_sel[0], spr_sel[1]};
    assign spr_sec    = (spr_on && counting) ? sec_left : 4'd0;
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
    // Jr. retiene SELECT para distinguir el toque corto (resumen) del largo (ayuda);
    // con el asistente desactivado los botones pasan tal cual.
    wire [15:0] hkeys;
    wire [15:0] menu_keys = splash ? 16'd0 : hkeys;

    menu_ctrl #(
        .REPEAT_DELAY (REPEAT_DELAY),
        .REPEAT_RATE  (REPEAT_RATE),
        .VT_SECOND    (VT_SECOND)
    ) u_menu (
        .clk(clk_vid), .rst(rst), .keys(menu_keys),
        .loaded(loaded), .on_disk(on_disk), .file_word(file_word),
        .on_disk2(on_disk2), .file_word2(file_word2),
        .save_tgl(save_tgl), .save_word(save_word), .save_word2(save_word2),
        .save_mask(save_mask), .unsaved(unsaved),
        .done_tgl(done_tgl), .res_stage(res_stage), .res_code(res_code), .res_file(res_file),
        .jt_vsel(jt_vsel), .jt_ssel(jt_ssel), .jt_video(jt_video), .jt_snac(jt_snac),
        .jt_composed(jt_composed), .jt_ok(jt_ok), .jt_disk(jt_disk),
        .inited(inited), .page(page), .cur(cur), .ena(ena), .snac(snac),
        .assign_sel(assign_sel), .assign_eff(assign_eff), .video(video),
        .screen_on(screen_on), .osd(osd), .region(region), .composed(composed),
        .msg(msg), .err_code(err_code),
        .info_on(info_on), .disk_ok(disk_ok), .disk_word(disk_word),
        .pad_on(pad_on), .vt_on(vt_on), .vt_video(vt_video), .tmode(tmode),
        .pat_on(pat_on), .pat_sel(pat_sel), .overlay_on(overlay_on),
        .counting(counting), .sec_left(sec_left), .out_on(out_on), .out_video(out_video),
        .notice(notice), .vp_mode(vp_mode), .vp_sog(vp_sog), .vp_freq(vp_freq), .vp_ask(vp_ask),
        .vp_31k(vp_31k), .spr_on(spr_on), .spr_sel(spr_sel), .spr_num(spr_num),
        .spr_speed(spr_speed), .spr_bg(spr_bg), .spr_pause(spr_pause),
        .gun_on(gun_on), .gun_pal(gun_pal), .gun_vs_dly(gun_vs_dly), .gun_comp(gun_comp),
        .gun_arm(gun_arm), .gun_clr(gun_clr), .gun_video(gun_video),
        .opt_tv(opt_tv), .opt_std(opt_std), .opt_sync(opt_sync),
        .opt_vs_ntsc(opt_vs_ntsc), .opt_vs_pal(opt_vs_pal),
        .req_tgl(req_tgl), .req_idx(req_idx), .req_data(req_data),
        .cal_set(cal_set), .cal_x_new(cal_x_new), .cal_y_new(cal_y_new),
        .tmode_run(tmode_run)
    );

    wire        wr_en;
    wire [10:0] wr_addr;
    wire [15:0] wr_data;

    //------------------------------------------------------- Analogizer Jr.
    wire [23:0] jr_rgb;
    wire        jr_op;
    wire        g_shot;                                // disparo de la GunCon sobre la imagen
    wire [8:0]  g_shot_x;
    wire [7:0]  g_shot_y;
    wire        fstart = t_vs_apf && !sp_vs;          // una vez por cuadro, en el vertical
    wire [8:0]  ui_x_w;
    wire [7:0]  ui_y_w;
    assist_top #(
        .HOLD(HELP_HOLD), .TYPE_CYC(HELP_TYPE), .WEL_CYC(HELP_WELCOME_CYC), .HIT_CYC(HELP_HIT_CYC), .TICK(JR_TICK)
    ) u_assist (
        .clk(clk_vid), .rst(rst), .keys(keys), .keys_out(hkeys),
        .en(opt_help), .lang(opt_hlang),
        .inited(inited), .info_on(info_on), .notice(notice), .pad_on(pad_on),
        .gun_on(gun_on), .pat_on(pat_on || spr_on), .xmas(xmas), .splash(splash), .page(page), .cur(cur),
        .shot(g_shot), .shot_x(g_shot_x), .shot_y(g_shot_y), .fstart(fstart), .x(ui_x_w), .y(ui_y_w), .rgb(jr_rgb), .op(jr_op)
    );

    ui_view #(.PAGES_FILE(PAGES_FILE)) u_view (
        .clk(clk_vid),
        .inited(inited), .page(page), .cur(cur), .ena(ena), .snac(snac),
        .assign_sel(assign_sel), .assign_eff(assign_eff), .video(video),
        .screen_on(screen_on), .osd(osd), .region(region), .composed(composed),
        .msg(msg), .err_code(err_code),
        .info_on(info_on), .disk_ok(disk_ok), .disk_word(disk_word),
        .jt_vsel(jt_vsel), .jt_ssel(jt_ssel), .jt_video(jt_video), .jt_snac(jt_snac),
        .jt_composed(jt_composed), .jt_ok(jt_ok), .jt_disk(jt_disk), .unsaved(unsaved),
        .pad_on(pad_on), .vt_on(vt_on), .vt_video(vt_video), .tmode(tmode_run),
        .pat_on(pat_on), .counting(counting), .sec_left(sec_left), .out_on(out_on), .out_video(out_video),
        .notice(notice), .vp_mode(vp_mode), .vp_sog(vp_sog), .vp_freq(vp_freq), .vp_ask(vp_ask),
        .vp_31k(vp_31k), .spr_on(spr_on), .spr_sel(spr_sel), .spr_num(spr_num),
        .spr_speed(spr_speed), .spr_bg(spr_bg), .spr_pause(spr_pause),
        .gun_on(gun_on), .gun_31k(gun_video >= 4'd5),
        .gun_row(gun_row), .gun_col(gun_col), .gun_hit(gun_hit), .gun_cell(gun_cell),
        .port_btn(port_btn), .port_present(port_present),
        .pk_btn(pk_btn), .pk_type(pk_type), .sticks(sticks), .kbd_code(kbd_code), .mouse(mouse),
        .wr_en(wr_en), .wr_addr(wr_addr), .wr_data(wr_data)
    );

    //------------------------------------------------------------ temporizacion
    wire [8:0] ui_x, ax, al, x_first, x_last;
    wire [7:0] ui_y;
    assign ui_x_w = ui_x;
    assign ui_y_w = ui_y;
    wire [9:0] ay;
    wire       t_de, t_hs, t_vs, t_hb, t_vb, t_cs_ext, t_cs, t_ilace, t_pal, t_vsl;

    video_timing u_timing (
        .clk(clk_vid), .reset(rst), .mode(tmode_run), .vs_dly(gun_vs_dly),
        .vs_line(t_vsl),
        .ui_x(ui_x), .ui_y(ui_y), .ui_de(t_de), .hsync(t_hs), .vs_apf(t_vs_apf),
        .vsync(t_vs), .hblank(t_hb), .vblank(t_vb), .cs_ext(t_cs_ext), .csync(t_cs),
        .ax(ax), .al(al), .ay(ay), .ilace(t_ilace), .pal625(t_pal),
        .x_first(x_first), .x_last(x_last)
    );

    wire        x_de, x_hs, x_vs;
    wire [17:0] x_rgb;
    wire [7:0]  x_vpos;
    wire [8:0]  x_hpos;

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
        .hpos_out(x_hpos), .vpos_out(x_vpos),
        .de_out(x_de), .hs_out(x_hs), .vs_out(x_vs),
        .hblank_out(), .vblank_out(),
        .rgb_out(x_rgb)
    );

    // las senales analogicas y las coordenadas de las cartas se retrasan lo
    // mismo que la capa de texto (3 ciclos)
    localparam W = 9 + 9 + 10 + 2 + 9 + 9 + 6;
    wire [W-1:0] an_now = {ax, al, ay, t_ilace, t_pal, x_first, x_last,
                           t_vs, t_hb, t_vb, t_cs_ext, t_cs, t_vsl};
    reg  [W-1:0] an_d1, an_d2, an_d3;
    always @(posedge clk_vid) begin
        an_d1 <= an_now; an_d2 <= an_d1; an_d3 <= an_d2;
    end
    wire [8:0] d_ax, d_al, d_x0, d_x1;
    wire [9:0] d_ay;
    wire       d_ilace, d_pal, d_vs, d_hb, d_vb, d_cs_ext, d_cs, d_vsl;
    assign {d_ax, d_al, d_ay, d_ilace, d_pal, d_x0, d_x1,
            d_vs, d_hb, d_vb, d_cs_ext, d_cs, d_vsl} = an_d3;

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
    // en la prueba de la GunCon el gris del fondo (lo que ve la pistola) se
    // ajusta desde el menu de la Pocket
    wire gun_paper = gun_on && notice == 3'd0 && x_rgb == ui_pkg::PAPER666;
    wire [23:0] pix_ui = (pat_on && !band) ? pat_rgb : !x_de ? 24'd0 :
                         splash ? splash_rgb :
                         (gun_ovl && notice == 3'd0) ? gun_rgb :
                         gun_paper ? {3{opt_light}} : text_rgb;
    // Jr. y su globo van encima de todo (assist_top solo los muestra en las pestanas)
    wire [23:0] pix = (jr_op && x_de && !splash) ? jr_rgb : pix_ui;

    //------------------------------------------------------------------ GunCon
    gun_test u_gun (
        .clk(clk_vid), .on(gun_on), .pal(gun_pal), .vs_dly(gun_vs_dly),
        .sync_comp(gun_comp), .arm_req(gun_arm), .clr_req(gun_clr),
        .cal_x(opt_cal_x), .cal_y(opt_cal_y), .cal_set(cal_set),
        .cal_x_new(cal_x_new), .cal_y_new(cal_y_new), .light(opt_light),
        .res_tgl(gun_res_tgl), .res_ok(gun_res_ok), .res_id(gun_res_id),
        .res_port(gun_res_port), .res_btn(gun_res_btn), .res_x(gun_res_x),
        .res_y(gun_res_y),
        .row(gun_row), .col(gun_col), .t_hit(gun_hit), .t_cell(gun_cell),
        .hpos(x_hpos), .vpos(x_vpos), .o_hit(gun_ovl), .o_rgb(gun_rgb),
        .shot(g_shot), .shot_x(g_shot_x), .shot_y(g_shot_y)
    );

    // Se lee la pistola al acabar la ultima linea de la interfaz: el haz ya ha
    // pasado por toda la imagen y todavia no ha llegado el vertical.
    reg de_q = 1'b0;
    initial begin gun_poll_tgl = 1'b0; gun_csync = 1'b1; end
    always @(posedge clk_vid) begin
        de_q <= t_de;
        if (gun_on && de_q && !t_de && ui_y == 8'd239) gun_poll_tgl <= ~gun_poll_tgl;
    end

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
        // GunCon: HS xnor VS (como el core PlayStation) o el compuesto de la tele
        gun_csync <= !gun_on ? 1'b1 : gun_comp ? d_cs : ~(x_hs ^ d_vsl);
    end
endmodule
`default_nettype wire
