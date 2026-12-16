//------------------------------------------------------------------------------
// sprite_test.sv - Prueba de sprites para YPbPr: Analogizer Jr. rebotando en
// 480i, 480p, 576i y 576p.  Dominio clk de 48 MHz; solo sale por el Analogizer.
//
//  mode  nombre  pixel   H total  Fh         Fv        lineas activas
//   0    480i     6 MHz  381      15,75 kHz  59,99 Hz  480 (2 campos de 240)
//   1    480p    12 MHz  381      31,50 kHz  59,99 Hz  480
//   2    576i     6 MHz  384      15,63 kHz  50,00 Hz  576 (2 campos de 288)
//   3    576p    12 MHz  384      31,25 kHz  50,00 Hz  576
//
// Siempre 320 pixeles activos (26,7 µs en 31 kHz, 53,3 µs en 15 kHz).  Las
// coordenadas son de CUADRO (320 x 480 o 320 x 576) en los cuatro modos, asi la
// imagen tiene la misma geometria en entrelazado y en progresivo y solo cambia
// la forma de barrerla.  Sincronismo compuesto para SYNC del DAC (activo bajo):
// igualacion, dientes de sierra y medio renglon en entrelazado; pulsos anchos
// durante el vertical en progresivo.
//
// Sprites: hasta 16 Jr. de 40 x 96 (la ventana de 40x48 con cada fila doble),
// pintados en un doble buffer de linea: mientras se ve una linea se prepara la
// siguiente.  Se mueven una vez por campo (entrelazado) o cuadro (progresivo).
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module sprite_test #(
    parameter TILES_FILE = "core/cfgtool/data/jr_tiles.hex",
    parameter MAP_FILE   = "core/cfgtool/data/jr_map.hex",
    parameter PTR_FILE   = "core/cfgtool/data/jr_ptr.hex",
    parameter FONT_FILE  = "core/cfgtool/data/sprfont.hex"
)(
    input  wire        clk,           // 48 MHz
    input  wire        on,
    input  wire [1:0]  mode,          // {PAL, progresivo}
    input  wire [4:0]  num,           // sprites, 1..16
    input  wire [1:0]  speed,         // 1..3 pixeles por campo
    input  wire [1:0]  bg,            // 0 rejilla, 1 barra movil, 2 negro
    input  wire        pause,
    input  wire [3:0]  sec,           // cuenta atras para confirmar (0 = ninguna)
    input  wire        xmas,

    output reg         ce_pix,
    output reg  [23:0] rgb,
    output reg         hs,
    output reg         vs,
    output reg         hblank,
    output reg         vblank,
    output reg         csync          // activo bajo
);
    import jr_pkg::*;

    //----------------------------------------------------------- parametros
    // el modo, el numero de sprites, etc. se fijan al empezar un cuadro
    reg [1:0] m = 2'd0;
    reg [4:0] n_spr = 5'd4;
    reg [1:0] spd = 2'd1;
    reg [1:0] bgr = 2'd0;
    reg       xm  = 1'b0;
    wire      prog = m[0];
    wire      pal  = m[1];

    wire [8:0]  h_total = pal ? 9'd384 : 9'd381;
    wire [8:0]  h_half  = {1'b0, h_total[8:1]};
    wire [8:0]  h_a0    = pal ? 9'd59 : prog ? 9'd54 : 9'd53;   // sinc 28 + porche
    wire [10:0] frame_hl = pal ? 11'd1250 : 11'd1050;           // medios renglones
    wire [10:0] field_hl = {1'b0, frame_hl[10:1]};
    wire [10:0] neq      = pal ? 11'd5 : 11'd6;
    wire [9:0]  n_lines  = pal ? 10'd576 : 10'd480;             // lineas de cuadro

    //----------------------------------------------------------- reloj de pixel
    reg  [2:0] pc = 3'd0;
    wire [2:0] pc_last = prog ? 3'd3 : 3'd7;
    wire       pxe = (pc == pc_last);                           // ultimo ciclo del pixel

    //----------------------------------------------------------- contadores
    reg [8:0]  hcnt = 9'd0;
    reg [10:0] hl   = 11'd0;         // medio renglon en curso
    reg [10:0] hl_ls = 11'd0;        // medio renglon en que empezo la linea
    wire       line_end = (hcnt == h_total - 9'd1);
    wire       frame_end = line_end && (hl == frame_hl - 11'd1);

    // linea visible que empieza en el medio renglon 't': {valida, y de cuadro}
    function automatic [10:0] act_of(input [10:0] t, input p, input l625,
                                     input [10:0] fld, input [9:0] nl);
        reg        f;
        reg [10:0] fh, a0, rel;
        begin
            if (p) begin
                rel = {1'b0, t[10:1]} - (l625 ? 11'd44 : 11'd36);
                if ({1'b0, t[10:1]} >= (l625 ? 11'd44 : 11'd36) && rel < {1'b0, nl})
                    act_of = {1'b1, rel[9:0]};
                else act_of = 11'd0;
            end else begin
                f   = (t >= fld);
                fh  = f ? t - fld : t;
                a0  = (l625 ? 11'd48 : 11'd42) + {10'd0, f};
                rel = fh - a0;
                // dos medios renglones por linea de campo; cada campo tiene nl/2
                if (fh >= a0 && rel < {1'b0, nl})
                    act_of = {1'b1, rel[9:1], f};
                else act_of = 11'd0;
            end
        end
    endfunction

    // Registradas: solo cambian al empezar una linea, que arranca en el borrado.
    wire [10:0] nx_hl = (hl_ls + 11'd2 >= frame_hl) ? hl_ls + 11'd2 - frame_hl : hl_ls + 11'd2;
    reg         vact = 1'b0;         // la linea en curso es visible
    reg  [9:0]  fy = 10'd0;          // y su fila en el cuadro
    reg  [10:0] a_nxt = 11'd0;       // lo mismo para la siguiente
    always @(posedge clk) begin
        {vact, fy} <= act_of(hl_ls, prog, pal, field_hl, n_lines);
        a_nxt      <= act_of(nx_hl, prog, pal, field_hl, n_lines);
    end

    reg line_start = 1'b0;           // primer ciclo de cada linea
    always @(posedge clk) begin
        line_start <= 1'b0;
        if (!on) begin
            pc <= 3'd0; hcnt <= 9'd0; hl <= 11'd0; hl_ls <= 11'd0;
            m <= mode; n_spr <= num; spd <= speed; bgr <= bg; xm <= xmas;
        end else if (!pxe) begin
            pc <= pc + 3'd1;
        end else begin
            pc <= 3'd0;
            if (line_end) begin
                hcnt <= 9'd0;
                line_start <= 1'b1;
                if (frame_end) begin
                    hl <= 11'd0; hl_ls <= 11'd0;
                    m <= mode; n_spr <= num; spd <= speed; bgr <= bg; xm <= xmas;
                end else begin
                    hl <= hl + 11'd1; hl_ls <= hl + 11'd1;
                end
            end else begin
                hcnt <= hcnt + 9'd1;
                if (hcnt == h_half - 9'd1) hl <= hl + 11'd1;
            end
        end
    end

    //----------------------------------------------------------- sincronismo
    wire        fld_now = (hl >= field_hl);
    wire [10:0] fhh  = fld_now ? hl - field_hl : hl;
    wire        second = (hcnt >= h_half);
    wire [8:0]  lp2  = second ? hcnt - h_half : hcnt;
    wire [8:0]  hlen = second ? h_total - h_half : h_half;
    wire        v_eq    = (fhh < neq) || ((fhh >= (neq << 1)) && (fhh < (neq << 1) + neq));
    wire        v_broad = (fhh >= neq) && (fhh < (neq << 1));
    wire        v_prog  = (hl_ls[10:1] < (pal ? 10'd5 : 10'd6));
    wire        sync_low = prog ? (v_prog ? (hcnt < h_total - 9'd28) : (hcnt < 9'd28))
                                : v_eq    ? (lp2 < 9'd14)
                                : v_broad ? (lp2 < hlen - 9'd28)
                                :           (hcnt < 9'd28);

    //----------------------------------------------------------- movimiento
    // una vez por campo/cuadro, al entrar en el borrado vertical
    reg        nxt_req = 1'b0;       // segundo ciclo de cada linea: 'vact' ya es la nueva
    reg        vact_q = 1'b0;
    wire       vb_enter = nxt_req && vact_q && !vact;
    always @(posedge clk) if (nxt_req) vact_q <= vact;

    reg [8:0]  sx [0:15];
    reg [9:0]  sy [0:15];
    reg [15:0] xneg = 16'b1010_0110_0101_1010;
    reg [15:0] yneg = 16'b0011_0101_1001_0110;
    integer i;
    initial begin
        for (i = 0; i < 16; i = i + 1) begin
            sx[i] = 9'((i * 67 + 8) % 281);
            sy[i] = 10'((i * 97 + 40) % 385);
        end
    end

    reg        upd = 1'b0;
    reg [3:0]  mi  = 4'd0;
    reg [11:0] fcnt = 12'd0;           // campos/cuadros
    reg [8:0]  barx = 9'd0;

    wire [8:0]  vx = {7'd0, spd} + {8'd0, mi[1]};
    wire [9:0]  vy = {8'd0, spd} + {9'd0, mi[0]};          // los impares, filas impares
    wire [9:0]  x_max = 10'd280;                           // 320 - 40
    wire [10:0] y_max = {1'b0, n_lines} - 11'd96;
    wire [9:0]  x_up = {1'b0, sx[mi]} + {1'b0, vx};
    wire [10:0] y_up = {1'b0, sy[mi]} + {1'b0, vy};

    always @(posedge clk) begin
        if (vb_enter) begin
            if (!pause) begin
                fcnt <= fcnt + 12'd1;
                upd  <= 1'b1;
                mi   <= 4'd0;
                barx <= (barx >= 9'd318) ? 9'd0 : barx + 9'd2;
            end
        end
        if (upd) begin
            if (xneg[mi]) begin
                if (sx[mi] <= vx) begin sx[mi] <= 9'd0; xneg[mi] <= 1'b0; end
                else sx[mi] <= sx[mi] - vx;
            end else begin
                if (x_up >= x_max) begin sx[mi] <= x_max[8:0]; xneg[mi] <= 1'b1; end
                else sx[mi] <= x_up[8:0];
            end
            if (yneg[mi]) begin
                if (sy[mi] <= vy) begin sy[mi] <= 10'd0; yneg[mi] <= 1'b0; end
                else sy[mi] <= sy[mi] - vy;
            end else begin
                if (y_up >= y_max) begin sy[mi] <= y_max[9:0]; yneg[mi] <= 1'b1; end
                else sy[mi] <= y_up[9:0];
            end
            mi <= mi + 4'd1;
            if (mi == 4'd15) upd <= 1'b0;
        end
    end

    //----------------------------------------------------------- motor de sprites
    (* romstyle = "M10K" *) reg [7:0]  ptr   [0:1023];   // {look, pose, brazo, parpadeo, boca}
    (* romstyle = "M10K" *) reg [7:0]  bmap  [0:8191];   // {look, mapa(7), pos(5)}
    (* romstyle = "M10K" *) reg [31:0] btile [0:4095];   // {look, baldosa(8), fila(3)}
    initial begin
        $readmemh(PTR_FILE, ptr);
        $readmemh(MAP_FILE, bmap);
        $readmemh(TILES_FILE, btile);
    end

    function automatic [4:0] pose_of(input [2:0] k);
        case (k)
            3'd0: pose_of = JR_WAVE;
            3'd1: pose_of = JR_CHEER;
            3'd2: pose_of = JR_HAPPY;
            3'd3: pose_of = JR_THUMBS;
            3'd4: pose_of = JR_IDLE;
            3'd5: pose_of = JR_LOVE;
            3'd6: pose_of = JR_POINT;
            default: pose_of = JR_WINK;
        endcase
    endfunction

    localparam [2:0] R_IDLE = 3'd0, R_CHK = 3'd1, R_PTR = 3'd2, R_MAP = 3'd3,
                     R_TILE = 3'd4, R_PIX = 3'd5;
    reg [2:0]  rs = R_IDLE;
    reg [3:0]  s = 4'd0;              // sprite
    reg [2:0]  col = 3'd0;            // columna de baldosas 0..4
    reg [2:0]  px = 3'd0;             // pixel dentro de la baldosa
    reg [5:0]  row = 6'd0;            // fila del sprite 0..47
    reg [9:0]  r_fy = 10'd0;          // linea que se prepara
    reg        bank = 1'b0;           // banco que se ve; se pinta en el otro

    wire [10:0] dy = {1'b0, r_fy} - {1'b0, sy[s]};
    wire        visible = !dy[10] && (dy < 11'd96);

    wire [4:0]  pose = pose_of(s[2:0]);
    wire [11:0] ft = fcnt + {4'd0, s, 4'd0};             // desfase por sprite
    wire        arm = ft[4];                             // brazos: cambian cada 16 campos
    wire [3:0]  pinfo = pose_info(pose);                 // {parpadea, movimiento}
    wire        blink = (ft[7:0] < 8'd8) && pinfo[3];

    wire [9:0]  ptr_addr = {xm, pose, arm, blink, 2'b00};
    reg  [7:0]  q_ptr, q_map;
    reg  [31:0] q_tile;
    wire [4:0]  tpos = {row[5:3], 2'b00} + {2'b00, row[5:3]} + {2'b00, col};  // fila*5 + col
    always @(posedge clk) begin
        q_ptr  <= ptr[ptr_addr];
        q_map  <= bmap[{xm, q_ptr[6:0], tpos}];
        q_tile <= btile[{xm, q_map, row[2:0]}];
    end

    wire [3:0] nib = q_tile[{px, 2'b00} +: 4];
    wire [9:0] wx  = {1'b0, sx[s]} + {4'd0, col, 3'd0} + {7'd0, px};
    wire       rwe = (rs == R_PIX) && (nib != 4'd0) && (wx < 10'd320);

    wire next_sprite = (rs == R_CHK && !visible) || (rs == R_PIX && px == 3'd7 && col == 3'd4);

    always @(posedge clk) begin
        nxt_req <= line_start;            // un ciclo despues, con hl_ls ya nuevo
        if (!on) begin
            rs <= R_IDLE; bank <= 1'b0; nxt_req <= 1'b0;
        end else if (line_start) begin
            bank <= ~bank;
            rs   <= R_IDLE;
        end else if (nxt_req) begin
            if (a_nxt[10]) begin r_fy <= a_nxt[9:0]; s <= 4'd0; rs <= R_CHK; end
        end else begin
            case (rs)
                R_CHK:  if (visible) begin row <= dy[6:1]; col <= 3'd0; rs <= R_PTR; end
                R_PTR:  rs <= R_MAP;
                R_MAP:  rs <= R_TILE;
                R_TILE: begin px <= 3'd0; rs <= R_PIX; end
                R_PIX:  begin
                    px <= px + 3'd1;
                    if (px == 3'd7 && col != 3'd4) begin col <= col + 3'd1; rs <= R_PTR; end
                end
                default: ;
            endcase
            if (next_sprite) begin
                if ({1'b0, s} + 5'd1 >= n_spr) rs <= R_IDLE;
                else begin s <= s + 4'd1; rs <= R_CHK; end
            end
        end
    end

    //----------------------------------------------------------- bufers de linea
    // Dentro de cada pixel (4 u 8 ciclos): 0 posicion, 1 lectura de bufer y
    // fuente, 2 se retiene el sprite, 3 se borra lo leido, ultimo: sale.
    reg         h_act = 1'b0;
    reg  [8:0]  dx = 9'd0;
    always @(posedge clk) begin
        h_act <= (hcnt >= h_a0) && (hcnt < h_a0 + 9'd320);
        dx    <= (hcnt >= h_a0) ? hcnt - h_a0 : 9'd0;
    end
    wire        clr   = on && vact && h_act && (pc == 3'd3);   // borrar lo ya leido

    (* ramstyle = "M10K, no_rw_check" *) reg [3:0] lb0 [0:511];
    (* ramstyle = "M10K, no_rw_check" *) reg [3:0] lb1 [0:511];
    initial for (i = 0; i < 512; i = i + 1) begin lb0[i] = 4'd0; lb1[i] = 4'd0; end

    wire        we0 = bank ? rwe : clr;          // bank = 0: se ve lb0, se pinta lb1
    wire        we1 = bank ? clr : rwe;
    wire [8:0]  wa0 = bank ? wx[8:0] : dx;
    wire [8:0]  wa1 = bank ? dx : wx[8:0];
    reg  [3:0]  q0, q1;
    always @(posedge clk) begin
        if (we0) lb0[wa0] <= bank ? nib : 4'd0;
        q0 <= lb0[dx];
    end
    always @(posedge clk) begin
        if (we1) lb1[wa1] <= bank ? 4'd0 : nib;
        q1 <= lb1[dx];
    end

    // el pixel leido se retiene antes de que el borrado cambie la salida de la RAM
    reg [3:0] spix = 4'd0;
    always @(posedge clk) if (pc == 3'd2) spix <= bank ? q1 : q0;

    //----------------------------------------------------------- rotulo
    function automatic [7:0] sch(input [255:0] str, input [4:0] k);   // cadena de 32
        sch = str[8 * (5'd31 - k) +: 8];
    endfunction

    wire [8:0] tx = dx - 9'd24;
    wire [9:0] ty = fy - 10'd32;
    wire       in_text = (dx >= 9'd24) && (dx < 9'd296) && (fy >= 10'd32) && (fy < 10'd48);
    wire [5:0] tc = tx[8:3];                      // 0..33
    // ultima cifra de la cuenta atras y del numero de sprites (ambos 0..16)
    wire [7:0] sec_digit = 8'h30 + {4'd0, (sec >= 4'd10) ? sec - 4'd10 : sec};
    wire [7:0] num_digit = 8'h30 + {3'd0, (n_spr >= 5'd10) ? n_spr - 5'd10 : n_spr};

    wire [255:0] s_mode = (m == 2'd0) ? "NTSC 480i 15.7kHz 60Hz          " :
                          (m == 2'd1) ? "NTSC 480p 31.5kHz 60Hz          " :
                          (m == 2'd2) ? "PAL  576i 15.6kHz 50Hz          " :
                                        "PAL  576p 31.3kHz 50Hz          ";
    reg [7:0] tchar;
    always @(*) begin
        tchar = " ";
        if (tc < 6'd22) tchar = sch(s_mode, tc[4:0]);
        else if (sec != 4'd0) begin                        // "A:KEEP nn"
            case (tc)
                6'd24: tchar = "A";
                6'd25: tchar = ":";
                6'd26: tchar = "K";
                6'd27: tchar = "E";
                6'd28: tchar = "E";
                6'd29: tchar = "P";
                6'd31: tchar = (sec >= 4'd10) ? "1" : sec_digit;
                6'd32: tchar = (sec >= 4'd10) ? sec_digit : " ";
                default: ;
            endcase
        end else begin                                     // "JR x nn" / "PAUSE"
            case (tc)
                6'd24: tchar = pause ? "P" : "J";
                6'd25: tchar = pause ? "A" : "R";
                6'd26: tchar = pause ? "U" : " ";
                6'd27: tchar = pause ? "S" : "x";
                6'd28: tchar = pause ? "E" : " ";
                6'd29: tchar = pause ? " " : (n_spr >= 5'd10) ? "1" : num_digit;
                6'd30: tchar = (!pause && n_spr >= 5'd10) ? num_digit : " ";
                default: ;
            endcase
        end
    end

    (* romstyle = "M10K" *) reg [7:0] font [0:1023];          // 128 caracteres, 1 bpp
    initial $readmemh(FONT_FILE, font);
    reg [7:0] q_font;
    always @(posedge clk) q_font <= font[{tchar[6:0], ty[3:1]}];
    wire text_on = in_text && q_font[tx[2:0]];

    //----------------------------------------------------------- fondo y mezcla
    wire [9:0] cy0 = {1'b0, n_lines[9:1]} - 10'd32;
    wire border = (dx == 9'd0) || (dx == 9'd319) || (fy < 10'd2) || (fy >= n_lines - 10'd2);
    wire grid   = (dx[4:0] == 5'd0) || (fy[4:1] == 4'd0);
    wire box    = (dx >= 9'd128) && (dx < 9'd192) && (fy >= cy0) && (fy < cy0 + 10'd64);
    wire bar    = (dx >= barx) && (dx < barx + 9'd4);

    reg [23:0] back;
    always @(*) begin
        case (bgr)
            2'd0:    back = border ? 24'hFF0000 :
                            box    ? (fy[0] ? 24'hFFFFFF : 24'h000000) :
                            grid   ? 24'h808080 : 24'h182030;
            2'd1:    back = border ? 24'hFF0000 : bar ? 24'hFFFFFF : 24'h000000;
            default: back = 24'h000000;
        endcase
    end

    wire [23:0] spr_rgb = xm ? jr_rgb_x(spix) : jr_rgb(spix);
    wire [23:0] pix = text_on ? 24'hFFFFFF : (spix != 4'd0) ? spr_rgb : back;

    // todo sale registrado a la vez, al acabar cada pixel
    always @(posedge clk) begin
        ce_pix <= on && (pc >= (prog ? 3'd1 : 3'd3)) && (pc != pc_last);
        if (!on) begin
            rgb <= 24'd0; hs <= 1'b0; vs <= 1'b0; hblank <= 1'b1; vblank <= 1'b1; csync <= 1'b1;
        end else if (pxe) begin
            rgb    <= (h_act && vact) ? pix : 24'd0;
            hs     <= (hcnt < 9'd28);
            vs     <= prog ? v_prog : v_broad;
            hblank <= !h_act;
            vblank <= !vact;
            csync  <= ~sync_low;
        end
    end
endmodule
`default_nettype wire
