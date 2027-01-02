//------------------------------------------------------------------------------
// ui_view.sv - Dibujo de la interfaz sobre la Text RAM (dominio clk_vid)
//
// Recorre sin parar las 40x30 celdas: lee la pantalla fija de la ROM (generada
// por tools/gen_ui.py) y le superpone lo que depende del estado. Un refresco
// completo son 1200 ciclos (0,2 ms), no hace falta redibujar solo lo que cambia.
//
// Paginas de la ROM: 0..6 pestanas, 7 mensajes de estado, 8..12 avisos,
// 13 prueba de la GunCon (sus valores los pone gun_test.sv), 14 resumen del
// fichero, 15 resumen cuando el fichero no existe, 16 pestana JT y 17 prueba
// de sprites.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module ui_view
#(
    parameter PAGES_FILE = "pages.hex"
)(
    input  wire        clk,

    // estado (menu_ctrl)
    input  wire        inited,
    input  wire [2:0]  page,
    input  wire [4:0]  cur,
    input  wire        ena,
    input  wire [4:0]  snac,
    input  wire [3:0]  assign_sel,
    input  wire [3:0]  assign_eff,
    input  wire [3:0]  video,
    input  wire        screen_on,
    input  wire        osd,
    input  wire [2:0]  region,
    input  wire [1:0]  lines,         // 0 nativo, 1 480i/576i, 2 480p/576p
    input  wire [1:0]  turn,          // 0 sin giro, 1 CW, 2 CCW
    input  wire [1:0]  rate,          // 0 Auto, 1 la del juego, 2 la de la tele
    input  wire [31:0] composed,
    input  wire [3:0]  msg,
    input  wire [2:0]  err_code,
    input  wire        info_on,       // resumen de analogizer.bin
    input  wire        disk_ok,
    input  wire [31:0] disk_word,
    input  wire [3:0]  jt_vsel,       // jtcores: opcion elegida en cada columna
    input  wire [3:0]  jt_ssel,
    input  wire [3:0]  jt_video,      // ... y lo que se grabaria
    input  wire [4:0]  jt_snac,
    input  wire [31:0] jt_composed,
    input  wire        jt_ok,         // crtcfg.bin
    input  wire [31:0] jt_disk,
    input  wire        unsaved,       // cambios del usuario sin grabar
    input  wire        pad_on,
    input  wire        vt_on,
    input  wire [3:0]  vt_video,
    input  wire [2:0]  tmode,
    input  wire        pat_on,
    input  wire        counting,
    input  wire [3:0]  sec_left,
    input  wire        out_on,
    input  wire [3:0]  out_video,
    input  wire [2:0]  notice,
    input  wire [3:0]  vp_mode,       // aviso de cambio de modo de video
    input  wire        vp_sog,
    input  wire        vp_freq,
    input  wire        vp_ask,
    input  wire        spr_on,        // prueba de sprites
    input  wire [1:0]  spr_sel,       // 0 NTSC 240p, 1 NTSC 480i, 2 PAL 288p, 3 PAL 576i
    input  wire [4:0]  spr_num,
    input  wire [1:0]  spr_speed,
    input  wire [1:0]  spr_bg,
    input  wire        spr_pause,
    input  wire [3:0]  spr_vid,       // tipo de video con el que sale
    input  wire        gun_on,
    input  wire        gun_31k,       // el modo marcado no vale para la GunCon

    // celdas de la prueba de la GunCon (gun_test.sv)
    output wire [4:0]  gun_row,
    output wire [5:0]  gun_col,
    input  wire        gun_hit,
    input  wire [11:0] gun_cell,

    // mandos (ya en clk)
    input  wire [63:0] port_btn,      // puertos 1..4 del adaptador SNAC
    input  wire [3:0]  port_present,  // solo N64
    input  wire [63:0] pk_btn,        // cont1..cont4 de la Pocket / Dock
    input  wire [15:0] pk_type,       // campo 'type' de cada cont
    input  wire [63:0] sticks,        // 4 x {y, x} con signo, arriba = positivo
    input  wire [7:0]  kbd_code,
    input  wire [31:0] mouse,         // {listo, botones M/R/L, rueda, y, x}

    // escritura de la Text RAM
    output reg         wr_en,
    output reg  [10:0] wr_addr,
    output reg  [15:0] wr_data
);
    import ui_pkg::*;
    import jt_pkg::*;

    localparam [2:0] PG_VIDEO = 3'd0, PG_SNAC = 3'd1, PG_ASSIGN = 3'd2,
                     PG_REGION = 3'd3, PG_GENERAL = 3'd4, PG_PAD = 3'd5,
                     PG_VTEST = 3'd6, PG_JT = 3'd7;
    localparam [4:0] ROM_MSG = 5'd7;
    localparam [2:0] NT_NONE = 3'd0, NT_SNAC = 3'd1, NT_PAD = 3'd2,
                     NT_VIDEO = 3'd4, NT_GUN = 3'd5;
    localparam [4:0] ROM_GUN = 5'd13, ROM_INFO = 5'd14, ROM_NOFILE = 5'd15,
                     ROM_JT = 5'd16, ROM_SPR = 5'd17;
    localparam [3:0] NONE = 4'hF;
    localparam [4:0] STATUS_ROW = 5'd28;

    //---------------------------------------------------------------- tablas
    // {valido, indice en la lista SNAC}
    function automatic [5:0] snac_index(input [4:0] code);
        case (code)
            5'h00: snac_index = {1'b1, 5'd0};   5'h01: snac_index = {1'b1, 5'd1};
            5'h02: snac_index = {1'b1, 5'd2};   5'h03: snac_index = {1'b1, 5'd3};
            5'h04: snac_index = {1'b1, 5'd4};   5'h05: snac_index = {1'b1, 5'd5};
            5'h06: snac_index = {1'b1, 5'd6};   5'h09: snac_index = {1'b1, 5'd7};
            5'h0B: snac_index = {1'b1, 5'd8};   5'h0C: snac_index = {1'b1, 5'd9};
            5'h0D: snac_index = {1'b1, 5'd10};  5'h0E: snac_index = {1'b1, 5'd11};
            5'h0F: snac_index = {1'b1, 5'd12};  5'h11: snac_index = {1'b1, 5'd13};
            5'h13: snac_index = {1'b1, 5'd14};  5'h14: snac_index = {1'b1, 5'd15};
            5'h15: snac_index = {1'b1, 5'd16};  default: snac_index = 6'd0;
        endcase
    endfunction

    // interruptor A/B del adaptador: 0 da igual, 1 A, 2 B, 3 sin documentar
    function automatic [1:0] ab_of(input [4:0] code);
        case (code)
            5'h00:        ab_of = 2'd0;
            5'h10, 5'h11, 5'h12, 5'h13: ab_of = 2'd2;
            5'h14:        ab_of = 2'd3;
            default:      ab_of = 2'd1;
        endcase
    endfunction

    // puertos de mando de cada tipo de adaptador
    function automatic [2:0] nports(input [4:0] code);
        case (code)
            5'h01, 5'h02, 5'h03, 5'h09, 5'h0B, 5'h0E, 5'h11, 5'h13: nports = 3'd2;
            5'h04, 5'h05, 5'h0C, 5'h0D:                             nports = 3'd1;
            5'h06, 5'h15:                                           nports = 3'd4;
            default:                                                nports = 3'd0;
        endcase
    endfunction

    // de donde recibe cada jugador: {es_SNAC, indice de puerto}
    function automatic [2:0] route(input [1:0] pl, input [3:0] asg, input [2:0] np);
        begin
            route = {1'b0, pl};
            if (np != 3'd0) begin
                case (asg)
                    4'd0: if (pl == 2'd0) route = {1'b1, 2'd0};
                    4'd1: if (pl == 2'd1) route = {1'b1, 2'd0};
                    4'd2: if (!pl[1])     route = {1'b1, pl};
                    4'd3: if (!pl[1])     route = {1'b1, pl ^ 2'd1};
                    4'd4: if (pl[1])      route = {1'b1, pl & 2'd1};
                    4'd5:                 route = {1'b1, pl};
                    default: ;
                endcase
            end
        end
    endfunction

    // "+000" .. "-128"
    function automatic [31:0] sdec(input [7:0] v);
        reg [7:0] m, r, t;
        begin
            m = v[7] ? (~v + 8'd1) : v;
            r = (m >= 8'd100) ? m - 8'd100 : m;
            t = (r >= 8'd90) ? 8'd9 : (r >= 8'd80) ? 8'd8 : (r >= 8'd70) ? 8'd7 :
                (r >= 8'd60) ? 8'd6 : (r >= 8'd50) ? 8'd5 : (r >= 8'd40) ? 8'd4 :
                (r >= 8'd30) ? 8'd3 : (r >= 8'd20) ? 8'd2 : (r >= 8'd10) ? 8'd1 : 8'd0;
            sdec[31:24] = v[7] ? "-" : "+";
            sdec[23:16] = (m >= 8'd100) ? "1" : "0";
            sdec[15:8]  = 8'h30 + t;
            sdec[7:0]   = 8'h30 + (r - t * 8'd10);
        end
    endfunction

    function automatic [7:0] hexc(input [3:0] n);
        hexc = (n < 4'd10) ? (8'h30 + {4'd0, n}) : (8'h37 + {4'd0, n});
    endfunction

    // textos variables: 38 caracteres, el indice 0 es el de la izquierda
    localparam [8*38-1:0] T_COUNT  = "A: KEEP IT - REVERTS IN    s          ";
    localparam [8*38-1:0] T_KEPT   = "KEPT WHILE YOU STAY IN THIS TAB       ";
    localparam [8*38-1:0] T_BOOT   = "OUTPUT AS WHEN THE CORE STARTED       ";
    localparam [8*38-1:0] T_OFF    = "ANALOGIZER OFF: A TURNS IT ON         ";
    localparam [8*38-1:0] T_VOFF   = "OFF (Analogizer disabled)             ";
    localparam [8*38-1:0] T_SOGNOW = "SOG SWITCH NOW                        ";
    localparam [8*38-1:0] T_PKEEP  = "A: KEEP (REVERTS IN   s)   B: BACK    ";
    localparam [8*38-1:0] T_PHELP  = "L/R PATTERN  X TIMING  Y HIDE  B BACK ";
    localparam [8*38-1:0] T_LEAVE  = "SELECT + LEFT/RIGHT: leave the test   ";
    localparam [8*38-1:0] T_TESTPK = "A: TEST THE POCKET / DOCK PADS        ";
    localparam [8*38-1:0] T_TESTSN = "A: TEST (UNPLUG SNAC PADS FIRST)      ";
    localparam [8*38-1:0] T_TESTGC = "A: PAD TEST    Y: G-CON45 GUN TEST    ";
    localparam [8*38-1:0] T_GUN31K = "31 kHz OUTPUT: PICK A 15 kHz MODE     ";
    localparam [8*38-1:0] T_VPSET  = "Set the SOG switch to                 ";
    localparam [8*38-1:0] T_VPKEEP = "SOG switch stays                      ";
    localparam [8*38-1:0] T_VPTO31 = "Scan rate changes to 31 kHz           ";
    localparam [8*38-1:0] T_VPTO15 = "Scan rate changes to 15 kHz           ";
    localparam [8*38-1:0] T_VPAT31 = "Scan rate stays at 31 kHz             ";
    localparam [8*38-1:0] T_VPAT15 = "Scan rate stays at 15 kHz             ";
    localparam [8*38-1:0] T_VPDMG  = "31 kHz can damage a 15 kHz CRT        ";
    localparam [8*38-1:0] T_VPBACK = "Use a 15 kHz capable screen           ";
    localparam [8*38-1:0] T_PLUG   = "NOW PLUG THE CONTROLLER INTO SNAC     ";
    localparam [8*38-1:0] T_PRESS  = "PRESS BUTTONS ON THE POCKET / DOCK    ";
    localparam [8*38-1:0] T_NOPAD  = "THIS ADAPTER TYPE HAS NO GAME PADS    ";
    localparam [8*38-1:0] T_PS2M   = "KEY     MOUSE X     Y     W      L M R";
    localparam [8*38-1:0] T_PS2N   = "KEY     MOUSE -- (plug it in any time)";
    localparam [8*38-1:0] T_DOCS   = "(JVS: see the adapter documentation)  ";
    localparam [8*38-1:0] T_DIRTY  = "THE MENU HAS CHANGES NOT SAVED YET    ";
    localparam [8*38-1:0] T_UNK    = "UNKNOWN (0x??)                        ";
    localparam [8*38-1:0] T_ENA    = "ENABLED                               ";
    localparam [8*38-1:0] T_DIS    = "DISABLED (not used)                   ";
    localparam [8*38-1:0] T_JPS2   = "UNPLUG PS/2 KBD/MOUSE FOR jtcores     ";
    localparam [8*38-1:0] T_JN64   = "UNPLUG THE N64 PADS FOR jtcores       ";
    localparam [8*38-1:0] T_JVOFF  = "Video off                             ";
    localparam [8*38-1:0] T_NOJT   = "Not found: save it in the JT tab      ";
    localparam [8*38-1:0] T_JTSEEN = "crtcfg.bin found: see the JT tab      ";
    localparam [8*38-1:0] T_S240P  = "NTSC 240p 15.7kHz 60Hz                ";
    localparam [8*38-1:0] T_S480I  = "NTSC 480i 15.7kHz 60Hz                ";
    localparam [8*38-1:0] T_S288P  = "PAL  288p 15.6kHz 50Hz                ";
    localparam [8*38-1:0] T_S576I  = "PAL  576i 15.6kHz 50Hz                ";
    localparam [8*38-1:0] T_V0 = "RGBS                                  ";
    localparam [8*38-1:0] T_V1 = "RGsB  (SOG switch ON)                 ";
    localparam [8*38-1:0] T_V2 = "YPbPr  (SOG switch ON)                ";
    localparam [8*38-1:0] T_V3 = "Y/C NTSC                              ";
    localparam [8*38-1:0] T_V4 = "Y/C PAL                               ";
    localparam [8*38-1:0] T_V5 = "Scandoubler 0%  (31 kHz)              ";
    localparam [8*38-1:0] T_V6 = "Scandoubler 25%  (31 kHz)             ";
    localparam [8*38-1:0] T_V7 = "Scandoubler 50%  (31 kHz)             ";
    localparam [8*38-1:0] T_V8 = "Scandoubler 75%  (31 kHz)             ";
    localparam [8*38-1:0] T_V9 = "Scandoubler HQ2x  (31 kHz)            ";
    localparam [8*38-1:0] T_SGRID  = "GRID + INTERLACE BOX                  ";
    localparam [8*38-1:0] T_SBAR   = "MOVING BAR                            ";
    localparam [8*38-1:0] T_SBLACK = "BLACK                                 ";
    localparam [8*38-1:0] T_SRUN   = "RUNNING                               ";
    localparam [8*38-1:0] T_SPAUSE = "PAUSED                                ";

    // SETUP, imagen en la tele: valores (columna 22) y avisos del resultado
    localparam [8*38-1:0] T_NOFMT  = "RGB/YPbPr only                        ";
    localparam [8*38-1:0] T_NO480  = "needs 480 lines                       ";
    localparam [8*38-1:0] T_RAUTOG = "AUTO>ORIGINAL                         ";
    localparam [8*38-1:0] T_RAUTOS = "AUTO>TV STD                           ";
    localparam [8*38-1:0] T_RGAME  = "ORIGINAL                              ";
    localparam [8*38-1:0] T_RSTD   = "TV STANDARD                           ";
    localparam [8*38-1:0] T_HGAME  = "game's rate                           ";
    localparam [8*38-1:0] T_HSTD   = "59.94/50 Hz                           ";
    localparam [8*38-1:0] T_L31K   = "31 kHz can damage a 15 kHz only CRT   ";
    localparam [8*38-1:0] T_LRATE  = "The TV may not accept this rate       ";
    localparam [8*38-1:0] T_LFAST  = "Some games run slightly faster        ";

    // lineas (9) y giro (6): valores de SETUP y del resumen
    function automatic [7:0] lines_c(input [1:0] v, input [5:0] i);
        reg [8*9-1:0] s;
        begin
            s = (v == 2'd0) ? "NATIVE   " : (v == 2'd1) ? "480i/576i" :
                (v == 2'd2) ? "480p/576p" : "UNKNOWN  ";
            lines_c = (i <= 6'd8) ? s[8*(6'd8 - i) +: 8] : 8'h20;
        end
    endfunction
    function automatic [7:0] turn_c(input [1:0] v, input [5:0] i);
        reg [8*6-1:0] s;
        begin
            s = (v == 2'd0) ? "OFF   " : (v == 2'd1) ? "90 CW " :
                (v == 2'd2) ? "90 CCW" : "??    ";
            turn_c = (i <= 6'd5) ? s[8*(6'd5 - i) +: 8] : 8'h20;
        end
    endfunction
    function automatic [7:0] rate_c(input [1:0] v, input [5:0] i);      // resumen (6)
        reg [8*6-1:0] s;
        begin
            s = (v == 2'd0) ? "AUTO  " : (v == 2'd1) ? "ORIG  " :
                (v == 2'd2) ? "TV STD" : "??    ";
            rate_c = (i <= 6'd5) ? s[8*(6'd5 - i) +: 8] : 8'h20;
        end
    endfunction

    localparam [8*17-1:0] TM0 = "CORE 240p 59.95Hz", TM1 = "NTSC 240p 60.11Hz",
                          TM2 = "NTSC 480i 59.99Hz", TM3 = "PAL  288p 50.08Hz",
                          TM4 = "PAL  576i 50.00Hz";

    function automatic [7:0] txt(input [8*38-1:0] s, input [5:0] i);    // i = 0..37
        txt = s[8*(6'd37 - i) +: 8];
    endfunction

    wire [8*17-1:0] tm_name = (tmode == 3'd1) ? TM1 : (tmode == 3'd2) ? TM2 :
                              (tmode == 3'd3) ? TM3 : (tmode == 3'd4) ? TM4 : TM0;
    function automatic [7:0] tmc(input [8*17-1:0] s, input [5:0] i);    // i = 0..16
        tmc = s[8*(6'd16 - i) +: 8];
    endfunction

    // etiqueta SOG de 5 celdas: {paleta, caracter}
    function automatic [11:0] sog_chip(input [2:0] i, input on);
        case (i)
            3'd0:    sog_chip = {on ? PL_AMB : PL_CHIPC, CH_CAP_L};
            3'd1:    sog_chip = {on ? PL_SEL : PL_CHIPD, on ? 8'h20 : 8'h4F};  // " " / O
            3'd2:    sog_chip = {on ? PL_SEL : PL_CHIPD, on ? 8'h4F : 8'h46};  // O / F
            3'd3:    sog_chip = {on ? PL_SEL : PL_CHIPD, on ? 8'h4E : 8'h46};  // N / F
            default: sog_chip = {on ? PL_AMB : PL_CHIPC, CH_CAP_R};
        endcase
    endfunction

    // interruptor A/B de 4 celdas: "A [palanca] B"
    function automatic [11:0] ab_graphic(input [1:0] i, input [1:0] ab);
        if (ab == 2'd1 || ab == 2'd2) begin
            case (i)
                2'd0:    ab_graphic = {(ab == 2'd1) ? PL_AMB : PL_LINE, 8'h41};     // A
                2'd1:    ab_graphic = {PL_GREY, (ab == 2'd1) ? CH_SW_L1 : CH_SW_L0};
                2'd2:    ab_graphic = {PL_GREY, (ab == 2'd2) ? CH_SW_R1 : CH_SW_R0};
                default: ab_graphic = {(ab == 2'd2) ? PL_AMB : PL_LINE, 8'h42};     // B
            endcase
        end else begin
            ab_graphic = {PL_GREY, (i == 2'd1 || i == 2'd2) ? ((ab == 2'd3) ? 8'h3F : 8'h2D) : 8'h20};
        end
    endfunction

    //----------------------------------------------------------- etapa 0: ROM
    (* romstyle = "M10K" *) reg [15:0] pages [0:18*2048-1];
    initial $readmemh(PAGES_FILE, pages);

    reg [5:0]  col = 6'd0;
    reg [4:0]  row = 5'd0;
    reg [10:0] cell_i = 11'd0;

    wire [5:0] sn_now = snac_index(snac);

    // campos del fichero, para el resumen
    wire [4:0] f_snac   = disk_word[4:0];
    wire       f_ena    = disk_word[5];
    wire [3:0] f_asg    = disk_word[9:6];
    wire [3:0] f_video  = disk_word[13:10];
    wire [2:0] f_region = disk_word[18:16];
    wire [5:0] f_sn     = snac_index(f_snac);
    wire       info_fields = info_on && disk_ok && f_ena;

    // crtcfg.bin en el resumen
    wire [3:0] jf_v     = jt_vdec(jt_disk[31:20]);
    wire [4:0] jf_s     = jt_canon(jt_disk[16:12]);
    wire       jf_known = (jt_sel_of(jf_s) != JS_UNK);

    // posicion de un codigo de jtframe en la lista SNAC (PlayStation: digital)
    function automatic [4:0] jt_sidx(input [4:0] code);
        reg [5:0] i;
        begin
            i = snac_index(code);
            jt_sidx = (code == 5'h10) ? 5'd13 : i[4:0];
        end
    endfunction
    wire       in_box = (notice != NT_NONE) && (row >= NT_R0) && (row <= NT_R1) &&
                        (col >= NT_C0) && (col <= NT_C1);

    // textos que se copian de otra pantalla (mando, modo de video, mensajes)
    reg        copy;
    reg [4:0]  cp_page;
    reg [4:0]  cp_row;
    reg [5:0]  cp_col;
    always @(*) begin
        copy = 1'b0; cp_page = 5'd0; cp_row = row; cp_col = col;
        if (pat_on) begin
            if (row == 5'd27 && col >= 6'd2 && col <= 6'd20) begin
                copy = 1'b1; cp_page = {2'd0, PG_VIDEO};
                cp_row = item_row(PG_VIDEO, {1'b0, out_video}); cp_col = col + 6'd3;
            end
        end else if (in_box) begin
            copy = 1'b1; cp_page = ROM_MSG + {2'd0, notice};
            if (notice == NT_VIDEO && vp_mode <= 4'd9 && row == 5'd12 &&
                col >= 6'd8 && col <= 6'd27) begin
                cp_page = {2'd0, PG_VIDEO};
                cp_row  = item_row(PG_VIDEO, {1'b0, vp_mode}); cp_col = col - 6'd3;
            end
            if ((notice == NT_SNAC || notice == NT_PAD) && row == 5'd12 &&
                col >= 6'd8 && col <= 6'd34) begin
                cp_page = {2'd0, PG_SNAC};
                cp_row  = item_row(PG_SNAC, sn_now[4:0]); cp_col = col - 6'd3;
            end
        end else if (gun_on || spr_on) begin
            copy = 1'b0;                              // pantalla entera aparte
        end else if (info_on) begin
            // los nombres salen de las listas de cada pestana (columna 5)
            cp_col = col - (INFO_COL - 6'd5);
            if (info_fields && col >= INFO_COL) begin
                if (row == INFO_VIDEO && f_video <= 4'd9 && col < INFO_COL + 6'd19) begin
                    copy = 1'b1; cp_page = {2'd0, PG_VIDEO};
                    cp_row = item_row(PG_VIDEO, {1'b0, f_video});
                end
                if (row == INFO_SNAC && f_sn[5] && col < INFO_COL + 6'd23) begin
                    copy = 1'b1; cp_page = {2'd0, PG_SNAC};
                    cp_row = item_row(PG_SNAC, f_sn[4:0]);
                end
                if (row == INFO_PLAYERS && f_snac != 5'd0 && f_asg <= 4'd5 &&
                    col < INFO_COL + 6'd18) begin
                    copy = 1'b1; cp_page = {2'd0, PG_ASSIGN};
                    cp_row = item_row(PG_ASSIGN, {1'b0, f_asg});
                end
                if (row == INFO_REGION && f_region <= 3'd5 && col < INFO_COL + 6'd23) begin
                    copy = 1'b1; cp_page = {2'd0, PG_REGION};
                    cp_row = item_row(PG_REGION, {2'd0, f_region});
                end
            end
            if (disk_ok && jt_ok && col >= INFO_COL) begin
                if (row == INFO_JVIDEO && jf_v <= 4'd8 && col < INFO_COL + 6'd19) begin
                    copy = 1'b1; cp_page = {2'd0, PG_VIDEO};
                    cp_row = item_row(PG_VIDEO, {1'b0, jf_v});
                end
                if (row == INFO_JSNAC && jf_known && col < INFO_COL + 6'd23) begin
                    copy = 1'b1; cp_page = {2'd0, PG_SNAC};
                    cp_row = item_row(PG_SNAC, jt_sidx(jf_s));
                end
            end
        end else if (row == STATUS_ROW) begin
            if (col >= 6'd1 && col <= 6'd28) begin
                copy = 1'b1; cp_page = ROM_MSG; cp_row = {1'b0, msg}; cp_col = col - 6'd1;
            end
        end else if (page == PG_PAD && row == 5'd8 && col >= 6'd8 && col <= 6'd32) begin
            copy = 1'b1; cp_page = {2'd0, PG_SNAC};
            cp_row = item_row(PG_SNAC, sn_now[4:0]); cp_col = col - 6'd3;
        end else if (page == PG_VTEST && row == 5'd20 && out_on &&
                     col >= 6'd11 && col <= 6'd33) begin
            copy = 1'b1; cp_page = {2'd0, PG_VIDEO};
            cp_row = item_row(PG_VIDEO, {1'b0, out_video}); cp_col = col - 6'd6;
        end
    end
    wire [10:0] cp_cell  = ({6'd0, cp_row} << 5) + ({6'd0, cp_row} << 3) + {5'd0, cp_col};
    wire [4:0]  tab_page = (page == PG_JT) ? ROM_JT : {2'd0, page};
    wire [15:0] rom_addr = copy    ? {cp_page, cp_cell} :
                           gun_on  ? {ROM_GUN, cell_i}  :
                           spr_on  ? {ROM_SPR, cell_i}  :
                           info_on ? {disk_ok ? ROM_INFO : ROM_NOFILE, cell_i} :
                                     {tab_page, cell_i};

    reg [15:0] q;
    reg [5:0]  col_q;
    reg [4:0]  row_q;
    reg [10:0] cell_q;
    reg [2:0]  page_q;
    reg        box_q;
    reg        gun_q;
    reg        spr_q;
    reg        info_q;
    reg        valid_q = 1'b0;

    always @(posedge clk) begin
        q       <= pages[rom_addr];
        col_q   <= col;
        row_q   <= row;
        cell_q  <= cell_i;
        page_q  <= page;
        box_q   <= in_box;
        gun_q   <= gun_on;
        spr_q   <= spr_on;
        info_q  <= info_on;
        valid_q <= 1'b1;

        if (col == 6'd39) begin
            col <= 6'd0;
            row <= (row == 5'd29) ? 5'd0 : row + 5'd1;
        end else begin
            col <= col + 6'd1;
        end
        cell_i <= (col == 6'd39 && row == 5'd29) ? 11'd0 : cell_i + 11'd1;
    end

    assign gun_row = row_q;
    assign gun_col = col_q;

    //------------------------------------------------------- listas y cursor
    // en la pestana JT la columna (VIDEO o SNAC) la da la mitad de la pantalla
    wire        jt_tab   = (page_q == PG_JT);
    wire        jt_right = jt_tab && (col_q >= 6'd20);
    wire        jt_row   = (row_q >= JTP_ROW0) && (row_q < JTP_ROW0 + JT_ITEMS);
    wire [4:0]  jt_n     = row_q - JTP_ROW0;
    wire [5:0]  it      = jt_tab ? (jt_row ? {1'b1, jt_right ? jt_n + JT_ITEMS : jt_n} : 6'd0)
                                 : row_item(page_q, row_q);
    wire        is_item = it[5];
    wire [4:0]  item    = it[4:0];
    wire [11:0] bars    = bar_cols(page_q);
    wire [5:0]  bar0    = jt_right ? 6'd21 : bars[11:6];
    wire [5:0]  bar1    = jt_right ? 6'd37 : bars[5:0];
    wire [5:0]  radio_col = jt_right ? 6'd22 : 6'd3;
    wire        on_cur  = is_item && inited && (item == cur);

    reg [4:0] sel_idx;
    reg       sel_ok;
    always @(*) begin
        case (page_q)
            PG_VIDEO, PG_VTEST: begin sel_idx = {1'b0, video};      sel_ok = (video <= 4'd9); end
            PG_SNAC:            begin sel_idx = sn_now[4:0];        sel_ok = sn_now[5]; end
            PG_ASSIGN:          begin sel_idx = {1'b0, assign_sel}; sel_ok = (assign_sel <= 4'd5); end
            PG_REGION:          begin sel_idx = {2'd0, region};     sel_ok = (region <= 3'd5); end
            default:            begin sel_idx = 5'd0;               sel_ok = 1'b0; end
        endcase
    end
    wire is_sel = jt_tab ? (jt_n == {1'b0, jt_right ? jt_ssel : jt_vsel})
                         : sel_ok && (item == sel_idx);

    // lineas y giro solo valen con RGBS, RGsB e YPbPr; el giro, ademas, con 480 lineas
    wire lines_use  = ena && (video <= 4'd2);
    wire turn_use   = lines_use && (lines != 2'd0);
    // Auto: la frecuencia de la tele con YPbPr y con 480 lineas; la del juego con lo demas
    wire rate_std   = (rate == 2'd2) || (rate == 2'd0 && (video == 4'd2 || turn_use));
    wire res_31k    = (video >= 4'd5) || (turn_use && lines == 2'd2);

    wire general_on = (item == 5'd0) ? ena : (item == 5'd1) ? screen_on : (item == 5'd2) ? osd :
                      (item == 5'd3) ? (lines_use && lines != 2'd0) :
                      (item == 5'd4) ? rate_std : (turn_use && turn != 2'd0);

    //------------------------------------------------------ tarjetas de mandos
    wire       card_area = (page_q == PG_PAD) && (row_q >= 5'd9) && (row_q <= 5'd24) &&
                           (col_q >= 6'd2) && (col_q <= 6'd37);
    wire       crow = (row_q >= 5'd17);
    wire       ccol = (col_q >= 6'd20);
    wire [4:0] rr5  = row_q - (crow ? 5'd17 : 5'd9);
    wire [5:0] cc6  = col_q - (ccol ? 6'd20 : 6'd2);
    wire [2:0] rr   = rr5[2:0];
    wire [4:0] cc   = cc6[4:0];
    wire [1:0] pl   = {crow, ccol};

    wire [2:0] np      = nports(snac);
    wire [2:0] rt      = route(pl, assign_eff, np);
    wire       is_snac = rt[2];
    wire [1:0] port    = rt[1:0];
    wire [3:0] ptype   = pk_type[{pl, 2'd0} +: 4];
    wire       active  = is_snac ? ({1'b0, port} < np)
                                 : (ptype >= 4'd1 && ptype <= 4'd3);
    wire [15:0] btn = (!pad_on || !active) ? 16'd0 :
                      is_snac ? port_btn[{port, 4'd0} +: 16] : pk_btn[{pl, 4'd0} +: 16];
    wire [4:0] pc = pad_cell(rr, cc);

    reg [47:0] src;                  // 6 caracteres: origen del jugador
    always @(*) begin
        if (is_snac) src = {"SNAC ", 8'h31 + {6'd0, port}};
        else case (ptype)
            4'd1:       src = "POCKET";
            4'd2, 4'd3: src = {"DOCK ", 8'h31 + {6'd0, pl}};
            4'd4:       src = "KEYB  ";
            4'd5:       src = "MOUSE ";
            default:    src = "------";
        endcase
    end

    wire [4:0] ti_card = cc - 5'd2;                       // titulo: cols 2..12
    wire       psx_an  = (snac == 5'h13);
    wire       st_on   = pad_on && is_snac && active &&
                         (psx_an || (snac == 5'h15 && port_present[port]));
    wire       st_l    = (rr == 3'd6);
    wire       st_r    = (rr == 3'd1) && psx_an;
    wire [15:0] st_v   = sticks[{st_r ? (port | 2'd2) : port, 4'd0} +: 16];
    wire [31:0] st_x   = sdec(st_v[7:0]);
    wire [31:0] st_y   = sdec(st_v[15:8]);

    wire [31:0] ms_x = sdec(mouse[7:0]);
    wire [31:0] ms_y = sdec(mouse[15:8]);
    wire [31:0] ms_w = sdec(mouse[23:16]);

    //------------------------------------------------- pestana JT: notas
    wire       m_ps2   = (snac >= 5'h0C) && (snac <= 5'h0F);
    wire       m_n64   = (snac == 5'h15);
    wire       jv_sog  = (jt_video == 4'd1) || (jt_video == 4'd2);
    // PS/2 y N64 estan enchufados elija lo que se elija para los jtcores
    wire       jt_warn = ena && (m_ps2 || m_n64);

    //------------------------------------------------- linea de estado: bytes
    wire [5:0] hx = col_q - 6'd31;                        // 0..7
    reg  [3:0] nib;
    always @(*) begin
        case (hx[2:0])
            3'd0:    nib = composed[7:4];
            3'd1:    nib = composed[3:0];
            3'd2:    nib = composed[15:12];
            3'd3:    nib = composed[11:8];
            3'd4:    nib = composed[23:20];
            3'd5:    nib = composed[19:16];
            3'd6:    nib = composed[31:28];
            default: nib = composed[27:24];
        endcase
        // crtcfg.bin es big-endian: en la pestana JT, sus bytes
        if (page_q == PG_JT) nib = jt_composed[{~hx[2:0], 2'd0} +: 4];
    end

    //------------------------------------------------- resumen: valores
    wire [5:0] vi    = col_q - INFO_COL;                  // columna dentro del valor
    wire       f_sog = (f_video == 4'd1) || (f_video == 4'd2);

    // valor que no esta en las listas: "UNKNOWN (0xNN)"
    reg        unk;
    reg  [7:0] unk_v;
    always @(*) begin
        unk = 1'b0; unk_v = 8'd0;
        case (row_q)
            INFO_VIDEO:   begin unk = f_video > 4'd9;  unk_v = {4'd0, f_video}; end
            INFO_SNAC:    begin unk = !f_sn[5];        unk_v = {3'd0, f_snac};  end
            INFO_PLAYERS: begin unk = f_snac != 5'd0 && f_asg > 4'd5; unk_v = {4'd0, f_asg}; end
            INFO_REGION:  begin unk = f_region > 3'd5; unk_v = {5'd0, f_region}; end
            INFO_JVIDEO:  begin unk = jf_v == JV_UNK;   unk_v = jt_disk[31:24]; end
            INFO_JSNAC:   begin unk = !jf_known;        unk_v = {3'd0, jt_disk[16:12]}; end
            default: ;
        endcase
    end

    // "xx xx xx xx": los 4 bytes en el orden del fichero
    wire [1:0] fb_n    = (vi < 6'd3) ? 2'd0 : (vi < 6'd6) ? 2'd1 : (vi < 6'd9) ? 2'd2 : 2'd3;
    wire [5:0] fb_pos  = vi - {3'd0, fb_n, 1'b0} - {4'd0, fb_n};      // vi - 3*n
    wire [7:0] fb_byte = disk_word[{fb_n, 3'd0} +: 8];
    wire [7:0] jb_byte = jt_disk[{~fb_n, 3'd0} +: 8];                 // big-endian

    //---------------------------------------------------------------- mezcla
    wire [7:0] sec_t = (sec_left >= 4'd10) ? "1" : " ";
    wire [7:0] sec_u = 8'h30 + {4'd0, (sec_left >= 4'd10) ? sec_left - 4'd10 : sec_left};
    wire       out_sog = out_on && (out_video == 4'd1 || out_video == 4'd2);
    wire       sog_file = (video == 4'd1) || (video == 4'd2);
    // los avisos de 31 kHz solo salen cuando vienen a cuento
    wire       cur_31k  = (cur >= 5'd5) && (cur <= 5'd9);        // cursor encima
    wire       sel_31k  = (video >= 4'd5) && (video <= 4'd9);    // modo marcado
    wire       now_31k  = out_on && (out_video >= 4'd5);         // ya esta saliendo

    reg [7:0] ch;
    reg [3:0] pal;
    reg [5:0] ti;          // indice dentro de la cadena que se este escribiendo
    reg [11:0] pc12;
    always @(*) begin
        ch   = q[7:0];
        pal  = q[11:8];
        ti   = 6'd0;
        pc12 = 12'd0;

        if (pat_on) begin
            //-------------------------------- rotulo sobre las cartas (27 y 28)
            ch = " "; pal = PL_TXT;
            if (row_q == 5'd27) begin
                if (col_q >= 6'd2 && col_q <= 6'd20) begin ch = q[7:0]; pal = PL_AMB; end
                if (col_q >= 6'd22 && col_q <= 6'd38) begin
                    ti = col_q - 6'd22; ch = tmc(tm_name, ti);
                end
            end
            if (row_q == 5'd28 && col_q >= 6'd1 && col_q <= 6'd38) begin
                ti = col_q - 6'd1;
                ch = counting ? txt(T_PKEEP, ti) : txt(T_PHELP, ti);
                if (counting && col_q == 6'd21) ch = sec_t;
                if (counting && col_q == 6'd22) ch = sec_u;
            end

        end else if (box_q) begin
            //-------------------------------- campos variables de los avisos
            if ((notice == NT_SNAC || notice == NT_PAD)) begin
                if (row_q == 5'd12 && col_q >= 6'd8 && col_q <= 6'd34) pal = PL_CYAN;
                if (row_q == 5'd16 && col_q >= 6'd29 && col_q <= 6'd32) begin
                    ti = col_q - 6'd29;
                    {pal, ch} = ab_graphic(ti[1:0], ab_of(snac));
                end
                if (row_q == 5'd17 && ab_of(snac) == 2'd3 && col_q >= 6'd6 && col_q <= 6'd33) begin
                    ti = col_q - 6'd6; ch = txt(T_DOCS, ti); pal = PL_GREY;
                end
            end
            if (notice == NT_GUN && gun_31k && row_q == 5'd19 && col_q >= 6'd4 && col_q <= 6'd35) begin
                ti = col_q - 6'd4; ch = txt(T_GUN31K, ti); pal = PL_RED;
            end
            if (notice == NT_VIDEO) begin
                if (row_q == 5'd12 && col_q >= 6'd8 && col_q <= 6'd27) pal = PL_CYAN;
                if (row_q == 5'd14) begin
                    if (col_q >= 6'd4 && col_q <= 6'd25) begin
                        ti = col_q - 6'd4; ch = txt(vp_sog ? T_VPSET : T_VPKEEP, ti);
                        pal = vp_sog ? PL_TXT : PL_GREY;
                    end
                    if (col_q >= 6'd27 && col_q <= 6'd31) begin
                        ti = col_q - 6'd27;
                        {pal, ch} = sog_chip(ti[2:0], vp_mode == 4'd1 || vp_mode == 4'd2);
                    end
                end
                if (row_q == 5'd16 && col_q >= 6'd4 && col_q <= 6'd34) begin
                    ti = col_q - 6'd4;
                    ch = txt(vp_freq ? ((vp_mode >= 4'd5) ? T_VPTO31 : T_VPTO15)
                                     : ((vp_mode >= 4'd5) ? T_VPAT31 : T_VPAT15), ti);
                    pal = vp_freq ? PL_TXT : PL_GREY;
                end
                if (row_q == 5'd18 && vp_freq && col_q >= 6'd4 && col_q <= 6'd35) begin
                    ti = col_q - 6'd4;
                    ch = txt((vp_mode >= 4'd5) ? T_VPDMG : T_VPBACK, ti);
                    pal = (vp_mode >= 4'd5) ? PL_RED : PL_AMB;
                end
                // solo informa: "A OK" en lugar de "A apply  B cancel"
                if (!vp_ask && row_q == 5'd21 && col_q >= 6'd8 && col_q <= 6'd24)
                    ch = (col_q == 6'd8) ? "O" : (col_q == 6'd9) ? "K" : " ";
            end

        end else if (gun_q) begin
            if (gun_hit) {pal, ch} = gun_cell;

        end else if (spr_q) begin
            //-------------------------------- valores de la prueba de sprites
            if (col_q >= SPR_COL && col_q <= 6'd37) begin
                ti = col_q - SPR_COL;
                case (row_q)
                    SPR_MODE: begin
                        ch = txt((spr_sel == 2'd0) ? T_S240P : (spr_sel == 2'd1) ? T_S480I :
                                 (spr_sel == 2'd2) ? T_S288P : T_S576I, ti);
                        pal = PL_AMB;
                    end
                    SPR_NUM: begin
                        // 1..16, pegado a la izquierda
                        if (ti == 6'd0) ch = (spr_num >= 5'd10) ? "1" : 8'h30 + {3'd0, spr_num};
                        if (ti == 6'd1) ch = (spr_num >= 5'd10) ? 8'h30 + {3'd0, spr_num - 5'd10} : 8'h20;
                        pal = PL_TXT;
                    end
                    SPR_SPEED: begin
                        if (ti == 6'd0) ch = 8'h30 + {6'd0, spr_speed};
                        pal = PL_TXT;
                    end
                    SPR_BG: begin
                        ch = txt((spr_bg == 2'd0) ? T_SGRID : (spr_bg == 2'd1) ? T_SBAR : T_SBLACK, ti);
                        pal = PL_TXT;
                    end
                    SPR_STATE: begin
                        ch = txt(spr_pause ? T_SPAUSE : T_SRUN, ti);
                        pal = spr_pause ? PL_AMB : PL_TXT;
                    end
                    SPR_VIDEO: begin
                        case (spr_vid)
                            4'd0:    ch = txt(T_V0, ti);
                            4'd1:    ch = txt(T_V1, ti);
                            4'd2:    ch = txt(T_V2, ti);
                            4'd3:    ch = txt(T_V3, ti);
                            4'd4:    ch = txt(T_V4, ti);
                            4'd5:    ch = txt(T_V5, ti);
                            4'd6:    ch = txt(T_V6, ti);
                            4'd7:    ch = txt(T_V7, ti);
                            4'd8:    ch = txt(T_V8, ti);
                            default: ch = txt(T_V9, ti);
                        endcase
                        pal = PL_AMB;
                    end
                    default: ;
                endcase
            end

        end else if (info_q) begin
            //-------------------------------- resumen de analogizer.bin
            if (disk_ok && col_q >= INFO_COL && col_q <= 6'd37) begin
                ti = vi;
                case (row_q)
                    INFO_EN: begin
                        ch  = f_ena ? txt(T_ENA, ti) : txt(T_DIS, ti);
                        pal = f_ena ? PL_AMB : PL_RED;
                    end
                    INFO_VIDEO, INFO_SNAC, INFO_PLAYERS, INFO_REGION: begin
                        if (!f_ena || (row_q == INFO_PLAYERS && f_snac == 5'd0)) begin
                            ch = (vi == 6'd0) ? "-" : " "; pal = PL_GREY;
                        end else if (unk) begin
                            ch = txt(T_UNK, ti); pal = PL_RED;
                            if (vi == 6'd11) ch = hexc(unk_v[7:4]);
                            if (vi == 6'd12) ch = hexc(unk_v[3:0]);
                        end
                    end
                    INFO_LINES: begin          // "480i/576i 90 CCW TV STD"
                        if (!f_ena) begin ch = (vi == 6'd0) ? "-" : " "; pal = PL_GREY; end
                        else begin
                            ch = " "; pal = (f_video <= 4'd2) ? PL_TXT : PL_GREY;
                            if (vi <= 6'd8) ch = lines_c(disk_word[21:20], vi);
                            else if (disk_word[23:22] != 2'd0) begin
                                if (vi >= 6'd10 && vi <= 6'd15) ch = turn_c(disk_word[23:22], vi - 6'd10);
                            end
                            if (vi >= 6'd17 && vi <= 6'd22) begin
                                ch = rate_c(disk_word[25:24], vi - 6'd17); pal = PL_TXT;
                            end
                        end
                    end
                    INFO_SOG: begin
                        if (!f_ena) begin ch = (vi == 6'd0) ? "-" : " "; pal = PL_GREY; end
                        else if (vi <= 6'd4) {pal, ch} = sog_chip(vi[2:0], f_sog);
                    end
                    INFO_AB: begin
                        if (!f_ena || ab_of(f_snac) == 2'd0) begin
                            ch = (vi == 6'd0) ? "-" : " "; pal = PL_GREY;
                        end else if (vi <= 6'd3) begin
                            {pal, ch} = ab_graphic(vi[1:0], ab_of(f_snac));
                        end
                    end
                    INFO_LCD, INFO_OSD: begin
                        if (!f_ena) begin
                            ch = (vi == 6'd0) ? "-" : " "; pal = PL_GREY;
                        end else begin
                            if ((row_q == INFO_LCD) ? !disk_word[14] : disk_word[15])
                                ch = (vi == 6'd0) ? "O" : (vi == 6'd1) ? "N" : " ";
                            else
                                ch = (vi == 6'd0) ? "O" : (vi <= 6'd2) ? "F" : " ";
                            pal = PL_TXT;
                        end
                    end
                    INFO_BYTES: begin
                        if (vi <= 6'd10) begin
                            ch  = (fb_pos == 6'd0) ? hexc(fb_byte[7:4]) :
                                  (fb_pos == 6'd1) ? hexc(fb_byte[3:0]) : 8'h20;
                            pal = PL_GREY;
                        end
                    end
                    INFO_JVIDEO: begin
                        if (unk) begin
                            ch = txt(T_UNK, ti); pal = PL_RED;
                            if (vi == 6'd11) ch = hexc(unk_v[7:4]);
                            if (vi == 6'd12) ch = hexc(unk_v[3:0]);
                        end else if (jf_v == JV_OFF) begin
                            ch = txt(T_JVOFF, ti); pal = PL_TXT;
                        end
                    end
                    INFO_JSNAC: begin
                        if (unk) begin
                            ch = txt(T_UNK, ti); pal = PL_RED;
                            if (vi == 6'd11) ch = hexc(unk_v[7:4]);
                            if (vi == 6'd12) ch = hexc(unk_v[3:0]);
                        end
                    end
                    INFO_JBYTES: begin
                        if (vi <= 6'd10) begin
                            ch  = (fb_pos == 6'd0) ? hexc(jb_byte[7:4]) :
                                  (fb_pos == 6'd1) ? hexc(jb_byte[3:0]) : 8'h20;
                            pal = PL_GREY;
                        end
                    end
                    default: ;
                endcase
            end
            // sin crtcfg.bin: fuera los rotulos de sus campos
            if (disk_ok && !jt_ok && col_q >= 6'd3 && col_q <= 6'd37 &&
                (row_q == INFO_JVIDEO || row_q == INFO_JSNAC || row_q == INFO_JBYTES)) begin
                ti = col_q - 6'd3;
                ch = (row_q == INFO_JVIDEO) ? txt(T_NOJT, ti) : 8'h20; pal = PL_GREY;
            end
            if (!disk_ok && jt_ok && row_q == INFO_JBYTES && col_q >= 6'd4 && col_q <= 6'd37) begin
                ti = col_q - 6'd4; ch = txt(T_JTSEEN, ti); pal = PL_CYAN;
            end
            if (row_q == INFO_DIRTY && unsaved && col_q >= 6'd3 && col_q <= 6'd36) begin
                ti = col_q - 6'd3; ch = txt(T_DIRTY, ti); pal = PL_AMB;
            end

        end else begin
            //-------------------------------- cursor de las listas
            if (on_cur && page_q != PG_PAD) begin
                if (col_q == bar0)      begin ch = CH_CAP_L; pal = PL_AMB; end
                else if (col_q == bar1) begin ch = CH_CAP_R; pal = PL_AMB; end
                else if (col_q > bar0 && col_q < bar1) pal = PL_SEL;
            end
            //-------------------------------- opcion marcada
            if (is_item && col_q == radio_col && page_q != PG_GENERAL &&
                !(page_q == PG_VTEST && item == SPR_ITEM)) begin
                ch  = is_sel ? CH_RADIO_ON : CH_RADIO_OFF;
                pal = on_cur ? PL_SEL : is_sel ? PL_AMB : PL_GREY;
            end

            case (page_q)
                PG_VIDEO, PG_JT: begin
                    if (row_q == 5'd22) begin
                        if (col_q >= 6'd18 && col_q <= 6'd22 &&
                            !(jt_tab && jt_video == JV_OFF)) begin
                            ti = col_q - 6'd18;
                            {pal, ch} = sog_chip(ti[2:0], jt_tab ? jv_sog : sog_file);
                        end
                        if (col_q >= 6'd29 && col_q <= 6'd32) begin
                            ti = col_q - 6'd29;
                            {pal, ch} = ab_graphic(ti[1:0], ab_of(jt_tab ? jt_snac : snac));
                        end
                    end
                    // "31 kHz needs an SVGA capable screen"
                    if (!jt_tab && row_q == 5'd24 && !cur_31k && !sel_31k &&
                        col_q >= 6'd3 && col_q <= 6'd37) ch = " ";
                    if (jt_tab && row_q == JTP_NOTE && jt_warn &&
                        col_q >= 6'd2 && col_q <= 6'd37) begin
                        ti = col_q - 6'd2; ch = txt(m_ps2 ? T_JPS2 : T_JN64, ti); pal = PL_AMB;
                    end
                end

                PG_GENERAL: begin
                    if (is_item && (col_q == 6'd4 || col_q == 6'd5)) begin
                        if (col_q == 6'd4) ch = general_on ? CH_TOG_ON_0 : CH_TOG_OFF_0;
                        else               ch = general_on ? CH_TOG_ON_1 : CH_TOG_OFF_1;
                        pal = on_cur ? PL_SEL : general_on ? PL_AMB : PL_GREY;
                    end
                    if (is_item && item >= 5'd3 && col_q >= 6'd22 && col_q <= 6'd36) begin
                        ti = col_q - 6'd22;
                        case (item)
                            5'd3:    ch = (video > 4'd2) ? txt(T_NOFMT, ti) : lines_c(lines, ti);
                            5'd4:    ch = (rate == 2'd1) ? txt(T_RGAME, ti) : (rate == 2'd2) ? txt(T_RSTD, ti) :
                                          rate_std ? txt(T_RAUTOS, ti) : txt(T_RAUTOG, ti);
                            default: ch = (video > 4'd2) ? txt(T_NOFMT, ti) :
                                          (lines == 2'd0) ? txt(T_NO480, ti) : turn_c(turn, ti);
                        endcase
                        if (!on_cur) pal = (item == 5'd3 ? lines_use : item == 5'd4 ? ena : turn_use) ? PL_AMB : PL_GREY;
                    end
                    // lo que va a salir: "480p/576p 59.94/50 Hz 31 kHz", y su aviso
                    if (row_q == 5'd17 && col_q >= 6'd10 && col_q <= 6'd36) begin
                        pal = PL_TXT; ti = col_q - 6'd10;
                        if (!ena)               ch = (ti == 6'd0) ? "-" : " ";
                        else if (ti <= 6'd8)    ch = lines_c(lines_use ? lines : 2'd0, ti);
                        else if (ti >= 6'd10 && ti <= 6'd20)
                                                ch = rate_std ? txt(T_HSTD, ti - 6'd10) : txt(T_HGAME, ti - 6'd10);
                        else if (ti == 6'd22)   ch = res_31k ? "3" : "1";
                        else if (ti == 6'd23)   ch = res_31k ? "1" : "5";
                        else if (ti == 6'd24)   ch = "k";
                        else if (ti == 6'd25)   ch = "H";
                        else if (ti == 6'd26)   ch = "z";
                        else                    ch = " ";
                    end
                    if (row_q == 5'd18 && ena && col_q >= 6'd3 && col_q <= 6'd37) begin
                        ti = col_q - 6'd3;
                        if (res_31k)                           begin ch = txt(T_L31K, ti);  pal = PL_RED;  end
                        else if (video == 4'd2 && !rate_std)   begin ch = txt(T_LRATE, ti); pal = PL_AMB;  end
                        else if (rate_std)                     begin ch = txt(T_LFAST, ti); pal = PL_GREY; end
                    end
                    if (row_q == 5'd22 && col_q >= 6'd10 && col_q <= 6'd14) begin
                        ti = col_q - 6'd10; {pal, ch} = sog_chip(ti[2:0], sog_file);
                    end
                    if (row_q == 5'd22 && col_q >= 6'd26 && col_q <= 6'd29) begin
                        ti = col_q - 6'd26; {pal, ch} = ab_graphic(ti[1:0], ab_of(snac));
                    end
                end

                PG_PAD: begin
                    if (card_area) begin
                        if (pc[4])
                            pal = btn[pc[3:0]] ? PL_AMB : active ? PL_GREY : PL_LINE;
                        if (rr == 3'd4 && cc == 5'd3)          // centro de la cruceta
                            pal = active ? PL_GREY : PL_LINE;
                        if (rr == 3'd0 && cc >= 5'd2 && cc <= 5'd12) begin
                            pal = active ? PL_AMB : PL_GREY;
                            case (ti_card)
                                5'd1:    ch = "P";
                                5'd2:    ch = 8'h31 + {6'd0, pl};
                                5'd4:    ch = src[47:40];
                                5'd5:    ch = src[39:32];
                                5'd6:    ch = src[31:24];
                                5'd7:    ch = src[23:16];
                                5'd8:    ch = src[15:8];
                                5'd9:    ch = src[7:0];
                                default: ch = " ";
                            endcase
                        end
                        if (st_on && (st_l || st_r) && cc >= 5'd5 && cc <= 5'd13) begin
                            pal = PL_CYAN;
                            case (cc)
                                5'd5:    ch = st_x[31:24];
                                5'd6:    ch = st_x[23:16];
                                5'd7:    ch = st_x[15:8];
                                5'd8:    ch = st_x[7:0];
                                5'd9:    ch = ",";
                                5'd10:   ch = st_y[31:24];
                                5'd11:   ch = st_y[23:16];
                                5'd12:   ch = st_y[15:8];
                                default: ch = st_y[7:0];
                            endcase
                        end
                    end
                    if (row_q == 5'd26 && col_q >= 6'd2) begin
                        ti = col_q - 6'd2;
                        if (!pad_on) begin
                            ch  = (snac == 5'd0) ? txt(T_TESTPK, ti) :
                                  (snac == 5'h11 || snac == 5'h13) ? txt(T_TESTGC, ti) :
                                  txt(T_TESTSN, ti);
                            pal = PL_AMB;
                        end else if (snac == 5'h15) begin           // puertos N64
                            ch = " "; pal = PL_CYAN;
                            case (ti)
                                6'd0: ch = "P"; 6'd1: ch = "O"; 6'd2: ch = "R";
                                6'd3: ch = "T"; 6'd4: ch = "S";
                                6'd7:  ch = "1";  6'd13: ch = "2";
                                6'd19: ch = "3";  6'd25: ch = "4";
                                6'd9, 6'd10:  begin ch = port_present[0] ? ((ti == 6'd9)  ? "O" : "K") : "-"; pal = port_present[0] ? PL_CYAN : PL_LINE; end
                                6'd15, 6'd16: begin ch = port_present[1] ? ((ti == 6'd15) ? "O" : "K") : "-"; pal = port_present[1] ? PL_CYAN : PL_LINE; end
                                6'd21, 6'd22: begin ch = port_present[2] ? ((ti == 6'd21) ? "O" : "K") : "-"; pal = port_present[2] ? PL_CYAN : PL_LINE; end
                                6'd27, 6'd28: begin ch = port_present[3] ? ((ti == 6'd27) ? "O" : "K") : "-"; pal = port_present[3] ? PL_CYAN : PL_LINE; end
                                default: ;
                            endcase
                        end else if (snac >= 5'h0C && snac <= 5'h0F) begin  // con teclado PS/2
                            ch = mouse[27] ? txt(T_PS2M, ti) : txt(T_PS2N, ti); pal = PL_CYAN;
                            if (ti == 6'd4) ch = hexc(kbd_code[7:4]);
                            if (ti == 6'd5) ch = hexc(kbd_code[3:0]);
                            if (mouse[27]) begin
                                case (ti)
                                    6'd15: ch = ms_x[31:24]; 6'd16: ch = ms_x[23:16];
                                    6'd17: ch = ms_x[15:8];  6'd18: ch = ms_x[7:0];
                                    6'd21: ch = ms_y[31:24]; 6'd22: ch = ms_y[23:16];
                                    6'd23: ch = ms_y[15:8];  6'd24: ch = ms_y[7:0];
                                    6'd27: ch = ms_w[31:24]; 6'd28: ch = ms_w[23:16];
                                    6'd29: ch = ms_w[15:8];  6'd30: ch = ms_w[7:0];
                                    6'd33: pal = mouse[24] ? PL_AMB : PL_LINE;   // L
                                    6'd35: pal = mouse[26] ? PL_AMB : PL_LINE;   // M
                                    6'd37: pal = mouse[25] ? PL_AMB : PL_LINE;   // R
                                    default: ;
                                endcase
                            end
                        end else begin
                            ch  = (snac == 5'd0) ? txt(T_PRESS, ti) :
                                  (np == 3'd0)   ? txt(T_NOPAD, ti) : txt(T_PLUG, ti);
                            pal = PL_CYAN;
                        end
                    end
                    if (row_q == 5'd27 && pad_on) begin
                        ch = " "; pal = PL_AMB;
                        if (col_q >= 6'd2) begin ti = col_q - 6'd2; ch = txt(T_LEAVE, ti); end
                    end
                end

                PG_VTEST: begin
                    if (is_item && col_q == 6'd26 && vt_on && item == {1'b0, vt_video}) begin
                        ch = CH_TRI_R; pal = on_cur ? PL_SEL : PL_CYAN;
                    end
                    if (row_q == 5'd19 && col_q >= 6'd14 && col_q <= 6'd30) begin
                        ti = col_q - 6'd14; ch = tmc(tm_name, ti); pal = PL_TXT;
                    end
                    if (row_q == 5'd20 && !out_on && col_q >= 6'd11 && col_q <= 6'd36) begin
                        ti = col_q - 6'd11; ch = txt(T_VOFF, ti); pal = PL_GREY;
                    end
                    if (row_q == 5'd22 && col_q >= 6'd3 && col_q <= 6'd36) begin
                        ti = col_q - 6'd3;
                        if (counting) begin
                            ch = txt(T_COUNT, ti); pal = PL_AMB;
                            if (col_q == 6'd27) ch = sec_t;
                            if (col_q == 6'd28) ch = sec_u;
                        end
                        else if (vt_on)  begin ch = txt(T_KEPT, ti); pal = PL_CYAN; end
                        else if (out_on) begin ch = txt(T_BOOT, ti); pal = PL_GREY; end
                        else             begin ch = txt(T_OFF,  ti); pal = PL_GREY; end
                    end
                    if (row_q == 5'd23 && counting && col_q >= 6'd3 && col_q <= 6'd22) begin
                        ti  = col_q - 6'd3;
                        ch  = (ti < {1'b0, sec_left, 1'b0}) ? CH_BAR_ON : CH_BAR_OFF;
                        pal = (ti < {1'b0, sec_left, 1'b0}) ? PL_AMB : PL_LINE;
                    end
                    // "31 kHz can damage a 15 kHz only CRT"
                    if (row_q == 5'd26 && !cur_31k && !now_31k &&
                        col_q >= 6'd3 && col_q <= 6'd37) ch = " ";
                    if (row_q == 5'd24) begin
                        if (col_q >= 6'd3 && col_q <= 6'd16) begin
                            ti = col_q - 6'd3; ch = txt(T_SOGNOW, ti); pal = PL_CYAN;
                        end
                        if (col_q >= 6'd18 && col_q <= 6'd22) begin
                            ti = col_q - 6'd18; {pal, ch} = sog_chip(ti[2:0], out_sog);
                        end
                    end
                end

                default: ;
            endcase

            //-------------------------------- linea de estado
            if (row_q == STATUS_ROW) begin
                if ((msg == 4'd6 || msg == 4'd7 || msg == 4'd11) && col_q == 6'd10)
                    ch = 8'h30 + {5'd0, err_code};       // codigo de error de la APF
                if (inited && col_q >= 6'd31 && col_q <= 6'd38) begin
                    ch  = hexc(nib);
                    pal = PL_GREY;
                end
            end
        end
    end

    always @(posedge clk) begin
        wr_en   <= valid_q;
        wr_addr <= cell_q;
        wr_data <= {4'd0, pal, ch};
    end
endmodule
`default_nettype wire
