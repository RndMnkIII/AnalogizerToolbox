//------------------------------------------------------------------------------
// menu_ctrl.sv - Logica de Analogizer Toolbox (dominio clk_vid, 6 MHz)
//
//  * Mantiene los campos de analogizer.bin y los compone como la herramienta
//    oficial (AnalogizerConfigurator).
//  * Y, por separado, los de crtcfg.bin (jtcores, ver jt_pkg.sv) en la pestana
//    JT.  Los dos archivos son independientes: START solo graba el que se ha
//    cambiado, o el de la pestana en la que se esta si le falta.
//  * Al arrancar muestra un resumen de lo que hay en el fichero (info_on);
//    SELECT lo vuelve a abrir desde las pestanas.
//  * Navegacion por pestanas, pruebas (PADS, CRT y GunCon) y avisos modales.
//  El dibujo de todo ello esta en ui_view.sv.
//
//  Formato de analogizer.bin:
//    [4:0] SNAC  [5] enable  [9:6] asignacion  [13:10] video
//    [14] apagar pantalla Pocket  [15] OSD en Analogizer  [18:16] region
//    [21:20] lineas: 0 nativo (240p/288p), 1 480i/576i, 2 480p/576p
//    [23:22] giro: 0 no, 1 90 grados a la derecha (CW), 2 a la izquierda (CCW)
//    [25:24] frecuencia: 0 Auto, 1 la del juego, 2 la de la tele (59,94 / 50 Hz)
//    [19] y [31:26] reservados: se conservan como esten en el archivo
//    Los bits 19 y 31:24 estan reservados y se graban a 0.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module menu_ctrl
#(
    parameter [23:0] REPEAT_DELAY = 24'd2_400_000,  // 0,4 s
    parameter [23:0] REPEAT_RATE  = 24'd600_000,    // 0,1 s
    parameter [23:0] VT_SECOND    = 24'd6_000_000,  // ciclos por segundo
    parameter [3:0]  VT_SECONDS   = 4'd10           // plazo para confirmar un modo
)(
    input  wire        clk,
    input  wire        rst,
    input  wire [15:0] keys,          // cont1_key ya sincronizado a clk

    // estado del fichero (cfg_file; 'loaded' y 'done_tgl' se sincronizan aqui)
    input  wire        loaded,
    input  wire        on_disk,
    input  wire [31:0] file_word,
    input  wire        on_disk2,      // crtcfg.bin
    input  wire [31:0] file_word2,
    output reg         save_tgl,
    output reg  [31:0] save_word,
    output reg  [31:0] save_word2,
    output reg  [1:0]  save_mask,     // que se graba: [0] analogizer, [1] crtcfg
    output wire        unsaved,       // hay cambios del usuario sin grabar
    input  wire        done_tgl,
    input  wire [1:0]  res_stage,
    input  wire [2:0]  res_code,
    input  wire        res_file,      // el error fue en crtcfg.bin

    // estado que dibuja ui_view
    output reg         inited,
    output reg  [2:0]  page,
    output reg  [4:0]  cur,           // opcion resaltada
    output reg         ena,
    output reg  [4:0]  snac,
    output reg  [3:0]  assign_sel,
    output wire [3:0]  assign_eff,
    output reg  [3:0]  video,
    output reg         screen_on,
    output reg         osd,
    output reg  [2:0]  region,
    output reg  [1:0]  lines,         // 0 nativo, 1 480i/576i, 2 480p/576p
    output reg  [1:0]  turn,          // 0 sin giro, 1 CW, 2 CCW
    output reg  [1:0]  rate,          // 0 Auto, 1 la del juego, 2 la de la tele
    output wire [31:0] composed,
    output reg  [3:0]  msg,
    output reg  [2:0]  err_code,

    // resumen del fichero
    output reg         info_on,       // en pantalla
    output reg         disk_ok,       // existe el fichero en la SD
    output reg  [31:0] disk_word,     // y esto es lo que contiene

    // jtcores (crtcfg.bin)
    output reg  [3:0]  jt_vsel,       // 0..8 como analogizer.bin, 9 = sin video
    output reg  [3:0]  jt_ssel,       // 0 = None ... 9 (ver jt_pkg)
    output wire [3:0]  jt_video,      // lo que se grabaria: 0..8, 9 = sin video
    output wire [4:0]  jt_snac,       //                     codigo de jtframe
    output wire [31:0] jt_composed,
    output reg         jt_ok,         // existe crtcfg.bin en la SD
    output reg  [31:0] jt_disk,       // y esto es lo que contiene

    // pruebas
    output reg         pad_on,        // SNAC activo (PADS)
    output reg         vt_on,         // salida de video gobernada por CRT
    output reg  [3:0]  vt_video,
    output reg  [2:0]  tmode,         // temporizacion (ver video_timing.sv)
    output reg         pat_on,        // cartas a pantalla completa
    output reg  [2:0]  pat_sel,
    output reg         overlay_on,
    output reg         counting,
    output reg  [3:0]  sec_left,
    output wire        out_on,        // hay video saliendo por el Analogizer
    output wire [3:0]  out_video,     // y este es su modo

    // avisos modales
    output reg  [2:0]  notice,        // NT_*
    // ... y lo que cuenta el aviso de cambio de modo de video
    output reg  [3:0]  vp_mode,       // modo al que se pasa
    output reg         vp_sog,        // hay que mover el interruptor SOG
    output reg         vp_freq,       // cambia entre 15 y 31 kHz
    output reg         vp_ask,        // 1: A aplica y B cancela; 0: solo informa

    // prueba de sprites (ver sprite_test.sv), con el video que ya sale
    output reg         spr_on,
    output reg  [1:0]  spr_sel,       // 0 NTSC 240p, 1 NTSC 480i, 2 PAL 288p, 3 PAL 576i
    output reg  [4:0]  spr_num,       // sprites, 1..16
    output reg  [1:0]  spr_speed,     // 1..3
    output reg  [1:0]  spr_bg,        // 0 rejilla, 1 barra, 2 negro
    output reg         spr_pause,

    // prueba de la GunCon (ver gun_test.sv)
    output reg         gun_on,
    output wire        gun_pal,       // temporizacion PAL (NTSC si no)
    output wire [3:0]  gun_vs_dly,    // lineas de adelanto de la imagen
    output wire        gun_comp,      // sincronismo del puerto link: compuesto
    output reg         gun_arm,       // pulso: armar la calibracion
    output reg         gun_clr,       // pulso: borrar marcas y cuentas
    output wire [3:0]  gun_video,     // modo de video de la prueba

    // ajustes del menu de la Pocket (opt_regs.sv), ya en clk
    input  wire [1:0]  opt_tv,
    input  wire [1:0]  opt_std,
    input  wire        opt_sync,
    input  wire [3:0]  opt_vs_ntsc,
    input  wire [3:0]  opt_vs_pal,
    // cambios hechos con los botones, hacia opt_regs
    output reg         req_tgl,
    output reg  [3:0]  req_idx,
    output reg  [31:0] req_data,
    // calibracion medida por gun_test
    input  wire        cal_set,
    input  wire signed [8:0] cal_x_new,
    input  wire signed [8:0] cal_y_new,

    output wire [2:0]  tmode_run      // temporizacion que se usa de verdad
);
    import ui_pkg::*;
    import jt_pkg::*;

    localparam [2:0] PG_VIDEO = 3'd0, PG_SNAC = 3'd1, PG_ASSIGN = 3'd2,
                     PG_REGION = 3'd3, PG_GENERAL = 3'd4, PG_PAD = 3'd5,
                     PG_VTEST = 3'd6, PG_JT = 3'd7;

    localparam [2:0] NT_NONE = 3'd0, NT_SNAC = 3'd1, NT_PAD = 3'd2,
                     NT_STOP = 3'd3, NT_VIDEO = 3'd4, NT_GUN = 3'd5;
    localparam [4:0] CUR_SPR = 5'd10;          // opcion de CRT tras los 10 modos

    // La GunCon necesita que la imagen empiece antes en NTSC para que quede
    // tiempo de leerla entre la ultima linea y el sincronismo vertical (los
    // valores de partida estan en opt_regs).
    localparam [3:0] GUN_DLY_MAX = 4'd12;

    localparam [3:0] MSG_LOADING = 4'd0, MSG_LOADED = 4'd1, MSG_NOFILE = 4'd2,
                     MSG_MODIFIED = 4'd3, MSG_SAVING = 4'd4, MSG_SAVED = 4'd5,
                     MSG_ERR_OPEN = 4'd6, MSG_ERR_WRITE = 4'd7, MSG_TIMEOUT = 4'd8,
                     MSG_SNAC_ON = 4'd9, MSG_NOJT = 4'd10, MSG_ERR_JT = 4'd11;

    //------------------------------------------------------------ sincronizadores
    reg [1:0] loaded_sync = 2'd0;
    reg [2:0] done_sync   = 3'd0;
    always @(posedge clk) begin
        loaded_sync <= {loaded_sync[0], loaded};
        done_sync   <= {done_sync[1:0], done_tgl};
    end
    wire loaded_s  = loaded_sync[1];
    wire done_edge = done_sync[2] ^ done_sync[1];

    //------------------------------------------------------------------- estado
    reg        saving = 1'b0;
    reg        just_saved = 1'b0;
    reg [1:0]  err_stage = 2'd0;
    reg        err_file = 1'b0;

    // video con el que arranco el core (lo que sale si no se esta probando nada)
    reg [3:0]  boot_video = 4'd0;
    reg        boot_ena = 1'b0;

    // prueba de video: ultimo estado confirmado, al que se vuelve
    reg        kept_on = 1'b0;
    reg [3:0]  kept_video = 4'd0;
    reg [2:0]  kept_tmode = 3'd0;
    reg [23:0] sec_cnt = 24'd0;

    reg        leave_prev = 1'b0;    // hacia donde se iba al salir de PADS

    initial begin
        save_tgl = 1'b0; save_word = 32'd0; save_word2 = 32'd0; save_mask = 2'd0; inited = 1'b0; page = PG_VIDEO; cur = 5'd0;
        pad_on = 1'b0; vt_on = 1'b0; vt_video = 4'd0; tmode = 3'd0;
        pat_on = 1'b0; pat_sel = 3'd0; overlay_on = 1'b1; counting = 1'b0;
        sec_left = 4'd0;
        notice = NT_NONE; err_code = 3'd0;
        vp_mode = 4'd0; vp_sog = 1'b0; vp_freq = 1'b0; vp_ask = 1'b0;
        gun_on = 1'b0; gun_arm = 1'b0; gun_clr = 1'b0;
        req_tgl = 1'b0; req_idx = 4'd0; req_data = 32'd0;
        info_on = 1'b0; disk_ok = 1'b0; disk_word = 32'd0;
        spr_on = 1'b0; spr_sel = 2'd0; spr_num = 5'd4; spr_speed = 2'd1;
        spr_bg = 2'd0; spr_pause = 1'b0;
        jt_vsel = 4'd0; jt_ssel = 4'd0; jt_ok = 1'b0; jt_disk = 32'd0;
    end

    // interruptor SOG: ON solo en RGsB (1) e YPbPr (2)
    function sog_of(input [3:0] v);
        sog_of = (v == 4'd1) || (v == 4'd2);
    endfunction

    // scandoubler: 31 kHz; el resto, 15 kHz
    function is_31k(input [3:0] v);
        is_31k = (v >= 4'd5);
    endfunction

    assign out_on    = vt_on || boot_ena;
    assign out_video = vt_on ? vt_video : boot_video;
    // la GunCon usa lo que ya se ve en la tele; sin Analogizer, el modo marcado
    assign gun_video = boot_ena ? boot_video : video;
    wire       gun_31k = (gun_video >= 4'd5);
    wire       gun_yc  = (gun_video == 4'd3) || (gun_video == 4'd4);  // fija la region
    wire       psx_type = (snac == 5'h11) || (snac == 5'h13);

    // La interfaz sale a 50 Hz (PAL 288p) si se pide, o sola con Y/C PAL.  No
    // con 31 kHz ni con Y/C NTSC.
    function automatic want50(input [3:0] v, input [1:0] tv);
        want50 = (v < 4'd5) && (v != 4'd3) && ((tv == 2'd2) || (tv == 2'd0 && v == 4'd4));
    endfunction
    wire [3:0] run_v = vt_on ? vt_video : boot_video;
    // tmode 0 es "la del menu": 60 Hz o, si toca, 50 Hz
    assign tmode_run = (tmode == 3'd0 && !gun_on && (vt_on || boot_ena) && want50(run_v, opt_tv))
                       ? 3'd3 : tmode;

    assign gun_pal    = gun_yc ? (gun_video == 4'd4) :
                        (opt_std == 2'd2) || (opt_std == 2'd0 && want50(gun_video, opt_tv));
    assign gun_vs_dly = !gun_on ? 4'd0 : gun_pal ? opt_vs_pal : opt_vs_ntsc;
    assign gun_comp   = opt_sync;
    // ya hay 31 kHz saliendo: cambiar entre modos de 31 kHz no pide confirmacion
    wire       live31 = out_on && (out_video >= 4'd5);
    // modo de partida de X si no se estaba probando nada: nunca 31 kHz a ciegas
    wire [3:0] start_video = (boot_ena || boot_video < 4'd5) ? boot_video : 4'd0;

    // palabra que se grabaria ahora mismo (mismas reglas que la herramienta
    // oficial: Analogizer desactivado -> 0; SNAC = None -> asignacion 0)
    assign assign_eff = (snac == 5'd0) ? 4'd0 : assign_sel;
    reg  [6:0] rsv = 7'd0;            // bits que esta version no conoce: {[31:26], [19]}
    assign composed   = ena ? {rsv[6:1], rate, turn, lines, rsv[0], region, osd, ~screen_on, video, assign_eff, 1'b1, snac}
                            : 32'd0;

    // jtcores: ajustes propios, que no dependen de los de analogizer.bin
    assign jt_video    = jt_vsel;
    assign jt_snac     = jt_code_of(jt_ssel);
    assign jt_composed = {jt_vbits(jt_video), 3'd0, jt_snac, 12'd0};

    // Cada archivo por separado.  *_ref es lo que habia al arrancar o tras la
    // ultima grabacion: si difiere, lo ha cambiado el usuario.  En la pestana
    // propia de un archivo tambien cuenta que la tarjeta difiera (valor que
    // esta version no conoce) o que no exista.
    reg [31:0] a_ref = 32'h0000_0020, j_ref = 32'h8200_0000;
    reg        ref_load = 1'b0;
    wire       a_here  = (page != PG_JT);
    wire       a_touch = (composed != a_ref);
    wire       j_touch = (jt_composed != j_ref);
    wire       a_need  = a_touch || (a_here && disk_ok && composed != disk_word);
    wire       j_need  = j_touch || (!a_here && jt_ok && jt_composed != jt_disk);
    wire       miss    = a_here ? !disk_ok : !jt_ok;    // falta el de esta pestana
    wire       modified = a_need || j_need;
    assign     unsaved  = a_touch || j_touch;

    wire [1:0] need      = {j_need || (!a_here && !jt_ok), a_need || (a_here && !disk_ok)};
    wire [1:0] next_mask = (need != 2'd0) ? need : {!a_here, a_here};   // regrabar

    // lo que se carga de crtcfg.bin (lo desconocido queda en RGBS y None)
    wire [3:0] file_v = jt_vdec(file_word2[31:20]);
    wire [3:0] file_s = jt_sel_of(jt_canon(file_word2[16:12]));
    wire [3:0] init_vsel = (on_disk2 && file_v != JV_UNK) ? file_v : 4'd0;
    wire [3:0] init_ssel = (on_disk2 && file_s != JS_UNK) ? file_s : 4'd0;

    //---------------------------------------------------------- tabla de SNAC
    function [4:0] snac_code(input [4:0] idx);
        case (idx)
            5'd0:  snac_code = 5'h00;  5'd1:  snac_code = 5'h01;
            5'd2:  snac_code = 5'h02;  5'd3:  snac_code = 5'h03;
            5'd4:  snac_code = 5'h04;  5'd5:  snac_code = 5'h05;
            5'd6:  snac_code = 5'h06;  5'd7:  snac_code = 5'h09;
            5'd8:  snac_code = 5'h0B;  5'd9:  snac_code = 5'h0C;
            5'd10: snac_code = 5'h0D;  5'd11: snac_code = 5'h0E;
            5'd12: snac_code = 5'h0F;  5'd13: snac_code = 5'h11;
            5'd14: snac_code = 5'h13;  5'd15: snac_code = 5'h14;
            5'd16: snac_code = 5'h15;  default: snac_code = 5'h00;
        endcase
    endfunction

    //------------------------------------------------------------------ mandos
    reg [15:0] keys_q = 16'd0;
    reg [23:0] rep_cnt = 24'd0;
    reg        rep = 1'b0;
    always @(posedge clk) begin
        keys_q <= keys;
        rep    <= 1'b0;
        if (keys[1:0] == 2'b00 || keys[1:0] != keys_q[1:0]) rep_cnt <= REPEAT_DELAY;
        else if (rep_cnt == 24'd0) begin rep_cnt <= REPEAT_RATE; rep <= 1'b1; end
        else rep_cnt <= rep_cnt - 24'd1;
    end

    wire [15:0] press   = keys & ~keys_q;
    wire k_up    = press[0] | (rep & keys[0]);
    wire k_down  = press[1] | (rep & keys[1]);
    wire k_prev  = press[2] | press[8] | press[10];   // izquierda, L1, L2
    wire k_next  = press[3] | press[9] | press[11];   // derecha,   R1, R2
    wire k_a     = press[4];
    wire k_b     = press[5];
    wire k_x     = press[6];
    wire k_y     = press[7];
    wire k_sel   = press[14];
    wire k_start = press[15];
    wire k_leave = keys[14] && (k_prev || k_next);    // SELECT + izq/der

    wire [4:0] n_last   = last_item(page);
    wire [4:0] cur_next = k_up   ? ((cur == 5'd0) ? n_last : cur - 5'd1)
                                 : ((cur >= n_last) ? 5'd0 : cur + 5'd1);

    wire [2:0] page_prev = page - 3'd1;        // las 8 pestanas, en circulo
    wire [2:0] page_next = page + 3'd1;

    // siguiente temporizacion al pulsar X (con 31 kHz no hay entrelazado)
    wire [3:0] x_video = vt_on ? vt_video : start_video;
    wire [2:0] t_step  = (tmode == 3'd4) ? 3'd0 : tmode + 3'd1;
    wire       t_skip  = (x_video >= 4'd5) && ((t_step == 3'd2) || (t_step == 3'd4));
    wire [2:0] t_new   = !t_skip ? t_step : (t_step == 3'd4) ? 3'd0 : t_step + 3'd1;

    // A en la pestana CRT
    wire [3:0] sel_v    = cur[3:0];
    wire       need_31k = is_31k(sel_v) != live31;                  // 15 <-> 31 kHz
    wire       need_sog = sog_of(sel_v) != (out_on && sog_of(out_video));
    wire       ilace_t  = (tmode == 3'd2) || (tmode == 3'd4);

    // a lo que se vuelve si la prueba no se confirma
    wire       back_on   = kept_on || boot_ena;
    wire [3:0] back_v    = kept_on ? kept_video : boot_video;
    wire       back_sog  = back_on && (sog_of(back_v) != sog_of(vt_video));
    wire       back_freq = back_on && (is_31k(back_v) != is_31k(vt_video));

    wire [3:0] jt_prev  = (jt_vsel == JV_OFF) ? 4'd0 : jt_vsel;

    // Prueba de sprites: sale por el video que ya hay (o RGBS si no hay ninguno;
    // si se esta probando uno sin confirmar, se vuelve antes al confirmado).
    // Los modos van en el orden de X: NTSC 240p, 480i, PAL 288p, 576i.  Con
    // 31 kHz (scandoubler) no hay entrelazado, como en X.
    wire [3:0] spr_v     = counting ? (back_on ? back_v : 4'd0) : (out_on ? out_video : 4'd0);
    wire       spr_31k   = is_31k(spr_v);
    wire [1:0] spr_step1 = k_prev ? spr_sel - 2'd1 : spr_sel + 2'd1;
    wire [1:0] spr_step2 = k_prev ? spr_step1 - 2'd1 : spr_step1 + 2'd1;
    wire [1:0] spr_step  = (spr_31k && spr_step1[0]) ? spr_step2 : spr_step1;

    // abre el aviso de cambio de modo, solo si cambia algo de lo que avisar
    task video_notice(input [3:0] to, input sog_chg, input freq_chg, input ask);
        if (sog_chg || freq_chg) begin
            notice  <= NT_VIDEO;
            vp_mode <= to;
            vp_sog  <= sog_chg;
            vp_freq <= freq_chg;
            vp_ask  <= ask;
        end
    endtask

    // pantalla de sprites: empieza en 240p, o en 288p si el video va a 50 Hz
    task spr_start;
        begin
            spr_on <= 1'b1; spr_pause <= 1'b0;
            spr_sel <= want50(spr_v, opt_tv) ? 2'd2 : 2'd0;
        end
    endtask

    // saca un modo en la pestana CRT, con su plazo para confirmarlo
    task try_video(input [3:0] v);
        begin
            vt_on    <= 1'b1;
            vt_video <= v;
            if (is_31k(v) && ilace_t) tmode <= tmode - 3'd1;
            counting <= 1'b1; sec_cnt <= 24'd0; sec_left <= VT_SECONDS;
        end
    endtask

    //------------------------------------------------------------ control
    always @(posedge clk) begin
        gun_arm <= 1'b0;
        gun_clr <= 1'b0;
        // plazo de la prueba de video: sin confirmacion se vuelve atras
        if (counting) begin
            if (sec_cnt == VT_SECOND - 24'd1) begin
                sec_cnt  <= 24'd0;
                sec_left <= sec_left - 4'd1;
                if (sec_left == 4'd1) begin
                    counting <= 1'b0;
                    vt_on    <= kept_on;
                    vt_video <= kept_video;
                    tmode    <= kept_tmode;
                    // si hay que volver a tocar algo, se avisa
                    if (back_sog || back_freq) begin
                        pat_on <= 1'b0;
                        video_notice(back_v, back_sog, back_freq, 1'b0);
                    end else if (notice == NT_VIDEO) notice <= NT_NONE;
                end
            end else sec_cnt <= sec_cnt + 24'd1;
        end

        // el estandar de la prueba puede cambiar tambien desde el menu de la Pocket
        if (gun_on) tmode <= gun_pal ? 3'd3 : 3'd1;

        if (rst) begin
            inited <= 1'b0; page <= PG_VIDEO; saving <= 1'b0; just_saved <= 1'b0;
            err_stage <= 2'd0; err_code <= 3'd0; disk_ok <= 1'b0;
            err_file <= 1'b0; jt_ok <= 1'b0; jt_vsel <= 4'd0; jt_ssel <= 4'd0;
            ena <= 1'b1; snac <= 5'd0; assign_sel <= 4'd0; video <= 4'd0;
            screen_on <= 1'b1; osd <= 1'b0; region <= 3'd0;
            lines <= 2'd0; turn <= 2'd0; rate <= 2'd0; rsv <= 7'd0;
            cur <= 5'd0;
            boot_video <= 4'd0; boot_ena <= 1'b0;
            pad_on <= 1'b0; vt_on <= 1'b0; vt_video <= 4'd0; tmode <= 3'd0;
            pat_on <= 1'b0; pat_sel <= 3'd0; overlay_on <= 1'b1;
            kept_on <= 1'b0; kept_tmode <= 3'd0; counting <= 1'b0;
            notice <= NT_NONE; vp_ask <= 1'b0;
            gun_on <= 1'b0; info_on <= 1'b0; ref_load <= 1'b0;
            spr_on <= 1'b0; spr_sel <= 2'd0; spr_num <= 5'd4;
            spr_speed <= 2'd1; spr_bg <= 2'd0; spr_pause <= 1'b0;
        end else if (!inited) begin
            if (loaded_s) begin
                inited   <= 1'b1;
                info_on  <= 1'b1;
                ref_load <= 1'b1;
                jt_vsel <= init_vsel;
                jt_ssel <= init_ssel;
                if (on_disk2) begin
                    jt_ok   <= 1'b1;
                    jt_disk <= file_word2;
                end
                if (on_disk) begin
                    disk_ok    <= 1'b1;
                    disk_word  <= file_word;
                    snac       <= file_word[4:0];
                    ena        <= file_word[5];
                    assign_sel <= file_word[9:6];
                    video      <= file_word[13:10];
                    screen_on  <= ~file_word[14];
                    osd        <= file_word[15];
                    region     <= file_word[18:16];
                    lines      <= (file_word[21:20] == 2'd3) ? 2'd0 : file_word[21:20];
                    turn       <= (file_word[23:22] == 2'd3) ? 2'd0 : file_word[23:22];
                    rate       <= (file_word[25:24] == 2'd3) ? 2'd0 : file_word[25:24];
                    rsv        <= {file_word[31:26], file_word[19]};
                    boot_video <= file_word[13:10];
                    boot_ena   <= file_word[5];
                end
            end
        end else if (info_on) begin
            //------------------------------------------ resumen: un boton lo cierra
            if (press != 16'd0) info_on <= 1'b0;   // sin hacer nada mas
        end else if (notice != NT_NONE) begin
            //------------------------------------------ aviso: solo A (y B)
            if (k_a) begin
                notice <= NT_NONE;
                if (notice == NT_PAD) pad_on <= 1'b1;
                if (notice == NT_VIDEO && vp_ask) try_video(vp_mode);
                if (notice == NT_GUN && !gun_31k) begin
                    gun_on <= 1'b1;
                    tmode  <= gun_pal ? 3'd3 : 3'd1;
                end
                if (notice == NT_STOP) begin
                    if (gun_on) begin              // de la GunCon se vuelve a PADS
                        gun_on <= 1'b0; tmode <= 3'd0;
                    end else begin
                        pad_on <= 1'b0;
                        page   <= leave_prev ? page_prev : page_next;
                        cur    <= 5'd0;
                    end
                end
            end else if (k_b && (notice == NT_PAD || notice == NT_STOP || notice == NT_GUN ||
                             (notice == NT_VIDEO && vp_ask))) begin
                notice <= NT_NONE;
            end
        end else if (gun_on) begin
            //------------------------------------------ probando la GunCon
            if (k_b) notice <= NT_STOP;                    // primero desenchufar
            // los ajustes se cambian en opt_regs y vuelven por opt_*
            if (k_up && gun_vs_dly < GUN_DLY_MAX) begin
                req_tgl  <= ~req_tgl;
                req_idx  <= gun_pal ? OPT_VS_PAL : OPT_VS_NTSC;
                req_data <= {28'd0, gun_vs_dly + 4'd1};
            end
            if (k_down && gun_vs_dly != 4'd0) begin
                req_tgl  <= ~req_tgl;
                req_idx  <= gun_pal ? OPT_VS_PAL : OPT_VS_NTSC;
                req_data <= {28'd0, gun_vs_dly - 4'd1};
            end
            if (k_x && !gun_yc) begin
                req_tgl <= ~req_tgl; req_idx <= OPT_STD; req_data <= gun_pal ? 32'd1 : 32'd2;
            end
            if (k_y) begin
                req_tgl <= ~req_tgl; req_idx <= OPT_SYNC; req_data <= {31'd0, ~opt_sync};
            end
            if (k_a)   gun_arm <= 1'b1;
            if (k_sel) begin                       // borrar calibracion y marcas
                gun_clr <= 1'b1;
                req_tgl <= ~req_tgl; req_idx <= OPT_CAL; req_data <= 32'd0;
            end
        end else if (spr_on) begin
            //------------------------------------------ prueba de sprites
            if (k_b)                  spr_on    <= 1'b0;   // el video sigue como estaba
            else if (k_a)             spr_pause <= ~spr_pause;
            else if (k_prev || k_next) spr_sel  <= spr_step;
            if (k_up   && spr_num < 5'd16) spr_num <= spr_num + 5'd1;
            if (k_down && spr_num > 5'd1)  spr_num <= spr_num - 5'd1;
            if (k_x) spr_bg    <= (spr_bg == 2'd2) ? 2'd0 : spr_bg + 2'd1;
            if (k_y) spr_speed <= (spr_speed == 2'd3) ? 2'd1 : spr_speed + 2'd1;
        end else if (pat_on) begin
            //------------------------------------------ cartas a pantalla completa
            if (k_b)    pat_on     <= 1'b0;
            if (k_prev) pat_sel    <= pat_sel - 3'd1;
            if (k_next) pat_sel    <= pat_sel + 3'd1;
            if (k_y)    overlay_on <= ~overlay_on;
            if (k_a && counting) begin
                counting <= 1'b0;
                kept_on <= vt_on; kept_video <= vt_video; kept_tmode <= tmode;
            end
            if (k_x) begin
                if (!vt_on) vt_video <= start_video;
                vt_on <= 1'b1; tmode <= t_new; cur <= {1'b0, x_video};
                counting <= 1'b1; sec_cnt <= 24'd0; sec_left <= VT_SECONDS;
            end
        end else if (pad_on) begin
            //------------------------------------------ probando mandos: solo salir
            if (k_leave) begin
                leave_prev <= k_prev;
                if (snac != 5'd0) begin
                    notice <= NT_STOP;             // primero desenchufar
                end else begin
                    pad_on <= 1'b0;
                    page   <= k_prev ? page_prev : page_next;
                    cur    <= 5'd0;
                end
            end
        end else begin
            if (k_prev || k_next) begin
                page  <= k_prev ? page_prev : page_next;
                cur   <= 5'd0;
                // al salir de CRT la salida vuelve a la de arranque
                if (vt_on && boot_ena)
                    video_notice(boot_video, sog_of(boot_video) != sog_of(vt_video),
                                 is_31k(boot_video) != is_31k(vt_video), 1'b0);
                vt_on <= 1'b0; tmode <= 3'd0;
                kept_on <= 1'b0; kept_tmode <= 3'd0; counting <= 1'b0;
            end else if (k_up || k_down) begin
                cur   <= cur_next;
            end else if (k_a) begin
                if (page == PG_PAD) begin
                    if (snac == 5'd0) pad_on <= 1'b1;
                    else              notice <= NT_PAD;
                end else if (page == PG_VTEST && cur == CUR_SPR) begin // sprites
                    if (counting) begin            // prueba de video sin confirmar: fuera
                        counting <= 1'b0;
                        vt_on <= kept_on; vt_video <= kept_video; tmode <= kept_tmode;
                    end
                    // si al volver al confirmado hay que tocar el SOG o la frecuencia,
                    // solo se avisa (A de nuevo para abrir los sprites)
                    if (counting && (back_sog || back_freq)) begin
                        pat_on <= 1'b0;
                        video_notice(back_v, back_sog, back_freq, 1'b0);
                    end else spr_start;
                end else if (page == PG_VTEST) begin
                    if (counting && sel_v == vt_video) begin           // confirmar
                        counting <= 1'b0;
                        kept_on <= 1'b1; kept_video <= vt_video; kept_tmode <= tmode;
                    end else if (need_31k || need_sog) begin           // preguntar antes
                        video_notice(sel_v, need_sog, need_31k, 1'b1);
                    end else try_video(sel_v);
                end else begin
                    case (page)
                        PG_VIDEO: begin
                            video <= cur[3:0];
                            video_notice(cur[3:0], sog_of(cur[3:0]) != sog_of(video),
                                         is_31k(cur[3:0]) != is_31k(video), 1'b0);
                        end
                        PG_SNAC: begin
                            snac <= snac_code(cur);
                            if (snac_code(cur) != snac && snac_code(cur) != 5'd0)
                                notice <= NT_SNAC;
                        end
                        PG_ASSIGN: assign_sel <= cur[3:0];
                        PG_REGION: region     <= cur[2:0];
                        PG_JT: begin           // columna VIDEO y columna SNAC
                            if (cur < JT_ITEMS) begin
                                jt_vsel <= cur[3:0];
                                if (cur[3:0] != JV_OFF)       // "sin video": nada que mover
                                    video_notice(cur[3:0], sog_of(cur[3:0]) != sog_of(jt_prev),
                                                 is_31k(cur[3:0]) != is_31k(jt_prev), 1'b0);
                            end else jt_ssel <= 4'(cur - JT_ITEMS);
                        end
                        default: begin                                 // PG_GENERAL
                            if (cur == 5'd0)      ena       <= ~ena;
                            else if (cur == 5'd1) screen_on <= ~screen_on;
                            else if (cur == 5'd2) osd       <= ~osd;
                            // lo que no vale con la salida marcada sale en gris y no se cambia
                            else if (cur == 5'd3) begin
                                if (video <= 4'd2) lines <= (lines == 2'd2) ? 2'd0 : lines + 2'd1;
                            end else if (cur == 5'd4) rate <= (rate == 2'd2) ? 2'd0 : rate + 2'd1;
                            else if (video <= 4'd2 && lines != 2'd0)
                                turn <= (turn == 2'd2) ? 2'd0 : turn + 2'd1;
                        end
                    endcase
                    just_saved <= 1'b0;
                    err_stage  <= 2'd0;
                end
            end else if (k_sel) begin
                info_on <= 1'b1;
            end else if (page == PG_PAD && k_y && psx_type) begin
                notice <= NT_GUN;
            end else if (page == PG_VTEST && k_b) begin
                pat_on <= 1'b1;
            end else if (page == PG_VTEST && k_x) begin
                if (!vt_on) vt_video <= start_video;
                vt_on <= 1'b1; tmode <= t_new;
                cur <= {1'b0, x_video};      // el cursor, en el modo que sale: A lo confirma
                counting <= 1'b1; sec_cnt <= 24'd0; sec_left <= VT_SECONDS;
            end else if (page == PG_VTEST && k_y) begin
                video      <= out_video;          // marcar el modo que se ve
                just_saved <= 1'b0;
                err_stage  <= 2'd0;
            end

            if (k_start && !saving) begin
                save_word  <= composed;
                save_word2 <= jt_composed;
                save_mask  <= next_mask;
                save_tgl   <= ~save_tgl;
                saving     <= 1'b1;
                just_saved <= 1'b0;
                err_stage  <= 2'd0;
            end
        end

        if (!rst && inited && done_edge && saving) begin
            saving    <= 1'b0;
            err_stage <= res_stage;    // estables antes de cambiar done_tgl
            err_code  <= res_code;
            err_file  <= res_file;
            // si fallo el segundo, el primero si se grabo
            if (save_mask[0] && (res_stage == 2'd0 || res_file)) begin
                disk_ok    <= 1'b1;
                disk_word  <= save_word;
                a_ref      <= save_word;
            end
            if (save_mask[1] && res_stage == 2'd0) begin
                jt_ok      <= 1'b1;
                jt_disk    <= save_word2;
                j_ref      <= save_word2;
            end
            if (res_stage == 2'd0) just_saved <= 1'b1;
        end

        // ya cargado todo: esto es el punto de partida
        if (!rst && ref_load) begin
            ref_load <= 1'b0;
            a_ref    <= composed;
            j_ref    <= jt_composed;
        end

        if (!rst && cal_set) begin         // disparo de calibracion
            req_tgl  <= ~req_tgl;
            req_idx  <= OPT_CAL;
            req_data <= {7'd0, cal_y_new, 7'd0, cal_x_new};
        end
    end

    //-------------------------------------------------------- linea de estado
    always @(*) begin
        if (!inited)                              msg = MSG_LOADING;
        else if (pad_on && snac != 5'd0)          msg = MSG_SNAC_ON;
        else if (saving)                          msg = MSG_SAVING;
        else if (err_stage == 2'd3)               msg = MSG_TIMEOUT;
        else if (err_stage != 2'd0 && err_file)   msg = MSG_ERR_JT;
        else if (err_stage == 2'd1)               msg = MSG_ERR_OPEN;
        else if (err_stage == 2'd2)               msg = MSG_ERR_WRITE;
        else if (miss)                            msg = a_here ? MSG_NOFILE : MSG_NOJT;
        else if (modified)                        msg = MSG_MODIFIED;
        else if (just_saved)                      msg = MSG_SAVED;
        else                                      msg = MSG_LOADED;
    end
endmodule
`default_nettype wire
