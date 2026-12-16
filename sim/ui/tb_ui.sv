// Envoltorio para probar solo la interfaz (ui_top) con Verilator.
`timescale 1ns/1ps
module tb_ui (
    input  wire        clk, rst,
    input  wire [15:0] keys,
    input  wire        loaded, on_disk,
    input  wire [31:0] file_word,
    input  wire        on_disk2,          // crtcfg.bin
    input  wire [31:0] file_word2,
    output wire        save_tgl,
    output wire [31:0] save_word, save_word2,
    output wire [1:0]  save_mask,
    input  wire        done_tgl,
    input  wire [1:0]  res_stage,
    input  wire [2:0]  res_code,
    input  wire        res_file,
    output wire [31:0] d_jt,
    output wire [3:0]  d_jt_vsel, d_jt_ssel,
    input  wire [63:0] port_btn,
    input  wire [3:0]  port_present,
    input  wire [63:0] pk_btn,
    input  wire [15:0] pk_type,
    input  wire [63:0] sticks,
    input  wire [7:0]  kbd_code,
    input  wire [31:0] mouse,
    output wire [23:0] rgb, an_rgb,
    output wire        de, hs, vs, an_hs, an_vs, an_hblank, an_vblank, an_cs_ext, an_csync,
    output wire        pad_on, vt_on,
    output wire [4:0]  snac_sel,
    output wire [3:0]  assign_out, vt_video,
    // prueba de sprites
    output wire        spr_on, spr_pause,
    output wire [1:0]  spr_mode, spr_speed, spr_bg,
    output wire [4:0]  spr_num,
    output wire [3:0]  spr_sec,
    output wire [2:0]  d_page, d_notice, d_tmode,
    output wire [4:0]  d_cur,
    output wire [31:0] d_composed,
    output wire [3:0]  d_vpmode, d_msg,
    output wire        d_vpask,
    output wire        d_counting, d_pat, d_splash,
    // ajustes del menu de la Pocket
    input  wire [31:0] b_addr, b_data,
    input  wire        b_wr,
    output wire [2:0]  d_trun,
    // resumen del fichero y lectura de la Text RAM
    output wire        d_info, d_disk_ok,
    input  wire [10:0] d_taddr,
    output wire [7:0]  d_tch,
    // Analogizer Jr.
    input  wire        nohelp,            // 1: asistente apagado (la regresion de siempre)
    input  wire        xmas,              // 1: look navideno de Jr.
    output wire        d_help, d_wel, d_hshow, d_htalk,
    output wire [9:0]  d_hrec,
    output wire [7:0]  d_hrev,
    output wire [4:0]  d_hpose,
    output wire [2:0]  d_hnr,
    output wire        d_hrep,
    output wire [9:0]  d_ljx, d_ljy,
    output wire [6:0]  d_lmap,
    output wire [4:0]  d_lfx, d_lby,
    output wire        d_lshow,
    // prueba de la GunCon: resultado del SIO inyectado a mano y disparos que ve Jr.
    input  wire        gun_res_tgl, gun_res_ok, gun_res_port,
    input  wire [7:0]  gun_res_id,
    input  wire [15:0] gun_res_btn, gun_res_x, gun_res_y,
    output wire        d_gun, d_hit, d_shot,
    output wire [8:0]  d_shx,
    output wire [7:0]  d_shy
);
    assign d_info    = u_ui.u_menu.info_on;
    assign d_disk_ok = u_ui.u_menu.disk_ok;
    assign d_tch     = u_ui.u_text.textram[d_taddr][7:0];
    wire [1:0]  opt_tv, opt_std;
    wire        opt_sync, req_tgl;
    wire [3:0]  opt_vs_ntsc, opt_vs_pal, req_idx;
    wire signed [8:0] opt_cal_x, opt_cal_y;
    wire [7:0]  opt_light;
    wire        opt_help, opt_hlang;
    wire [31:0] req_data;
    opt_regs u_opt (
        .clk_74a(clk), .bridge_addr(b_addr), .bridge_wr(b_wr), .bridge_wr_data(b_data),
        .rd_data(), .clk_vid(clk), .req_tgl(req_tgl), .req_idx(req_idx),
        .req_data(req_data), .tv(opt_tv), .std(opt_std), .sync_comp(opt_sync),
        .vs_ntsc(opt_vs_ntsc), .vs_pal(opt_vs_pal), .cal_x(opt_cal_x), .cal_y(opt_cal_y),
        .light(opt_light), .help_on(opt_help), .help_lang(opt_hlang)
    );
    assign d_trun = u_ui.tmode_run;

    ui_top #(.VT_SECOND(24'd600_000), .HELP_HOLD(26'd300_000), .HELP_TYPE(24'd1_500),
            .HELP_WELCOME_CYC(28'd3_000_000), .HELP_HIT_CYC(25'd2_400_000),
            .JR_TICK(24'd20_000)) u_ui (
        .clk_vid(clk), .rst(rst), .keys(keys), .loaded(loaded), .on_disk(on_disk),
        .file_word(file_word), .save_tgl(save_tgl), .save_word(save_word),
        .on_disk2(on_disk2), .file_word2(file_word2), .save_word2(save_word2),
        .save_mask(save_mask),
        .done_tgl(done_tgl), .res_stage(res_stage), .res_code(res_code), .res_file(res_file),
        .port_btn(port_btn), .port_present(port_present), .pk_btn(pk_btn),
        .pk_type(pk_type), .sticks(sticks), .kbd_code(kbd_code), .mouse(mouse),
        .pad_on(pad_on), .snac_sel(snac_sel), .assign_out(assign_out),
        .vt_on(vt_on), .vt_video(vt_video),
        .spr_on(spr_on), .spr_mode(spr_mode), .spr_num(spr_num), .spr_speed(spr_speed),
        .spr_bg(spr_bg), .spr_pause(spr_pause), .spr_sec(spr_sec),
        .opt_tv(opt_tv), .opt_std(opt_std), .opt_sync(opt_sync),
        .opt_vs_ntsc(opt_vs_ntsc), .opt_vs_pal(opt_vs_pal), .opt_cal_x(opt_cal_x),
        .opt_cal_y(opt_cal_y), .opt_light(opt_light),
        .opt_help(opt_help & ~nohelp), .opt_hlang(opt_hlang), .xmas(xmas),
        .gun_res_tgl(gun_res_tgl), .gun_res_ok(gun_res_ok), .gun_res_id(gun_res_id),
        .gun_res_port(gun_res_port), .gun_res_btn(gun_res_btn), .gun_res_x(gun_res_x),
        .gun_res_y(gun_res_y),
        .req_tgl(req_tgl), .req_idx(req_idx), .req_data(req_data),
        .rgb(rgb), .de(de), .hs(hs), .vs(vs),
        .an_rgb(an_rgb), .an_hs(an_hs), .an_vs(an_vs), .an_hblank(an_hblank),
        .an_vblank(an_vblank), .an_cs_ext(an_cs_ext), .an_csync(an_csync)
    );
    assign d_page     = u_ui.u_menu.page;
    assign d_notice   = u_ui.u_menu.notice;
    assign d_tmode    = u_ui.u_menu.tmode;
    assign d_cur      = u_ui.u_menu.cur;
    assign d_composed = u_ui.u_menu.composed;
    assign d_vpmode   = u_ui.u_menu.vp_mode;
    assign d_vpask    = u_ui.u_menu.vp_ask;
    assign d_msg      = u_ui.u_menu.msg;
    assign d_counting = u_ui.u_menu.counting;
    assign d_pat      = u_ui.u_menu.pat_on;
    assign d_splash   = u_ui.splash;
    assign d_jt       = u_ui.u_menu.jt_composed;
    assign d_jt_vsel  = u_ui.u_menu.jt_vsel;
    assign d_jt_ssel  = u_ui.u_menu.jt_ssel;
    assign d_help     = u_ui.u_assist.u_ctrl.m_help;
    assign d_wel      = u_ui.u_assist.u_ctrl.m_wel;
    assign d_hshow    = u_ui.u_assist.u_ctrl.show;
    assign d_htalk    = u_ui.u_assist.u_ctrl.talking;
    assign d_hrec     = u_ui.u_assist.u_ctrl.rec;
    assign d_hrev     = u_ui.u_assist.u_ctrl.revealed;
    assign d_hpose    = u_ui.u_assist.u_ctrl.pose;
    assign d_hnr      = u_ui.u_assist.u_ctrl.nr;
    assign d_hrep     = u_ui.u_assist.u_ctrl.at_top;
    assign d_ljx      = u_ui.u_assist.l_jx;
    assign d_ljy      = u_ui.u_assist.l_jy;
    assign d_lmap     = u_ui.u_assist.l_map;
    assign d_lfx      = u_ui.u_assist.l_fx;
    assign d_lby      = u_ui.u_assist.l_by;
    assign d_lshow    = u_ui.u_assist.l_show;
    assign d_gun      = u_ui.gun_on;
    assign d_hit      = u_ui.u_assist.u_ctrl.m_hit;
    assign d_shot     = u_ui.g_shot;
    assign d_shx      = u_ui.g_shot_x;
    assign d_shy      = u_ui.g_shot_y;
endmodule
