// Envoltorio para probar solo la interfaz (ui_top) con Verilator.
`timescale 1ns/1ps
module tb_ui (
    input  wire        clk, rst,
    input  wire [15:0] keys,
    input  wire        loaded, on_disk,
    input  wire [31:0] file_word,
    output wire        save_tgl,
    output wire [31:0] save_word,
    input  wire        done_tgl,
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
    output wire [2:0]  d_page, d_notice, d_tmode,
    output wire [4:0]  d_cur,
    output wire [31:0] d_composed,
    output wire [3:0]  d_armed, d_msg,
    output wire        d_counting, d_pat, d_splash
);
    ui_top #(.VT_SECOND(24'd600_000)) u_ui (
        .clk_vid(clk), .rst(rst), .keys(keys), .loaded(loaded), .on_disk(on_disk),
        .file_word(file_word), .save_tgl(save_tgl), .save_word(save_word),
        .done_tgl(done_tgl), .res_stage(2'd0), .res_code(3'd0),
        .port_btn(port_btn), .port_present(port_present), .pk_btn(pk_btn),
        .pk_type(pk_type), .sticks(sticks), .kbd_code(kbd_code), .mouse(mouse),
        .pad_on(pad_on), .snac_sel(snac_sel), .assign_out(assign_out),
        .vt_on(vt_on), .vt_video(vt_video),
        .rgb(rgb), .de(de), .hs(hs), .vs(vs),
        .an_rgb(an_rgb), .an_hs(an_hs), .an_vs(an_vs), .an_hblank(an_hblank),
        .an_vblank(an_vblank), .an_cs_ext(an_cs_ext), .an_csync(an_csync)
    );
    assign d_page     = u_ui.u_menu.page;
    assign d_notice   = u_ui.u_menu.notice;
    assign d_tmode    = u_ui.u_menu.tmode;
    assign d_cur      = u_ui.u_menu.cur;
    assign d_composed = u_ui.u_menu.composed;
    assign d_armed    = u_ui.u_menu.armed;
    assign d_msg      = u_ui.u_menu.msg;
    assign d_counting = u_ui.u_menu.counting;
    assign d_pat      = u_ui.u_menu.pat_on;
    assign d_splash   = u_ui.splash;
endmodule
