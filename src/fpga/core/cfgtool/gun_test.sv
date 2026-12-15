//------------------------------------------------------------------------------
// gun_test.sv - Prueba de la GunCon (dominio clk_vid, 6 MHz)
//
//  Recibe un sondeo por cuadro de analogizer/guncon_sio.sv, decide si la
//  medida es valida, la pasa a coordenadas de la interfaz (320x240), lleva la
//  calibracion, las marcas de disparo y las estadisticas, y dibuja los valores
//  (celdas de texto para ui_view) y el punto de mira (sobre la capa de texto).
//
//  Medida de la pistola (psx-spx):
//     X = pulsos de 8 MHz desde el HSYNC    Y = lineas desde el VSYNC
//     X=1 Y=0Ah: sin luz                    X=1 Y=5: luz inesperada
//  Un pixel de 6 MHz son 4/3 pulsos de X.
//
//  Ademas da un pulso 'shot' con la posicion del disparo (coordenadas de la
//  interfaz) cada vez que se aprieta el gatillo sobre la imagen; Analogizer Jr.
//  lo usa para saber si le has dado.  Si el gatillo se aprieta justo cuando la
//  pistola ya no ve luz (apuntando a una zona oscura de la imagen, como el
//  contorno de Jr.), se usa la ultima posicion valida de los ultimos sondeos.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module gun_test (
    input  wire        clk,
    input  wire        on,            // 0: todo a cero
    input  wire        pal,           // temporizacion PAL
    input  wire [3:0]  vs_dly,        // lineas de adelanto de la imagen (0..12)
    input  wire        sync_comp,     // 0: HS xnor VS, 1: compuesto normalizado
    input  wire        arm_req,       // pulso: armar la calibracion
    input  wire        clr_req,       // pulso: borrar marcas y cuentas
    // calibracion guardada (opt_regs) y la que se acaba de medir
    input  wire signed [8:0] cal_x,
    input  wire signed [8:0] cal_y,
    output reg         cal_set,       // pulso: cal_x_new / cal_y_new validos
    output reg  signed [8:0] cal_x_new,
    output reg  signed [8:0] cal_y_new,
    input  wire [7:0]  light,         // gris del fondo (solo se muestra)

    // resultado del SIO (dominio 48 MHz; estable cuando cambia res_tgl)
    input  wire        res_tgl,
    input  wire        res_ok,
    input  wire [7:0]  res_id,
    input  wire        res_port,
    input  wire [15:0] res_btn,       // activos a 0
    input  wire [15:0] res_x,
    input  wire [15:0] res_y,

    // celdas de texto: ui_view pregunta por (row, col)
    input  wire [4:0]  row,
    input  wire [5:0]  col,
    output reg         t_hit,
    output reg  [11:0] t_cell,        // {paleta, caracter}

    // superposicion sobre la salida de la capa de texto
    input  wire [8:0]  hpos,
    input  wire [7:0]  vpos,
    output reg         o_hit,
    output reg  [23:0] o_rgb,

    // disparo sobre la imagen (para Analogizer Jr.)
    output reg         shot,          // pulso de 1 ciclo
    output reg  [8:0]  shot_x,        // 0..319
    output reg  [7:0]  shot_y         // 0..239
);
    import ui_pkg::*;

    localparam [1:0] ST_NOGUN = 2'd0, ST_OK = 2'd1, ST_NOLIGHT = 2'd2, ST_UNEXP = 2'd3;
    localparam signed [18:0] MID_X = 19'sd160, MID_Y = 19'sd120;

    //------------------------------------------------------------- resultado
    reg [2:0] tgl_s = 3'd0;
    always @(posedge clk) tgl_s <= {tgl_s[1:0], res_tgl};
    wire new_res = on && (tgl_s[2] ^ tgl_s[1]);

    reg        ok_r = 1'b0, port_r = 1'b0, seen = 1'b0, s1 = 1'b0, s2 = 1'b0;
    reg [7:0]  id_r = 8'hFF;
    reg [15:0] btn_r = 16'hFFFF, x_r = 16'd0, y_r = 16'd0;
    reg [1:0]  st = ST_NOGUN;
    reg signed [18:0] px0 = 19'sd0, py0 = 19'sd0;

    wire [8:0] x_org = pal ? 9'd77 : 9'd72;                   // HSYNC -> columna 0
    wire [8:0] y_org = (pal ? 9'd45 : 9'd18) - {5'd0, vs_dly}; // VSYNC -> fila 0
    wire signed [18:0] xs = $signed({3'd0, x_r}) - $signed({10'd0, x_org});
    wire signed [20:0] x3 = xs + (xs <<< 1);

    //--------------------------------------------- calibracion, marcas, cuentas
    wire signed [18:0] cal_xw = {{10{cal_x[8]}}, cal_x};
    wire signed [18:0] cal_yw = {{10{cal_y[8]}}, cal_y};
    function automatic signed [8:0] sat(input signed [18:0] v);      // +-128
        sat = (v > 19'sd128) ? 9'sd128 : (v < -19'sd128) ? -9'sd128 : v[8:0];
    endfunction
    initial begin cal_set = 1'b0; cal_x_new = 9'sd0; cal_y_new = 9'sd0; end
    reg        armed = 1'b0;
    reg [3:0]  warm = 4'd0;          // los primeros sondeos no cuentan: al entrar
                                     // cambia el video y la medida aun no vale
    reg        trig_q = 1'b0, a_q = 1'b0, b_q = 1'b0;
    reg [15:0] okc = 16'd0, nlc = 16'd0;
    reg [15:0] minx = 16'hFFFF, maxx = 16'd0, miny = 16'hFFFF, maxy = 16'd0;
    reg [8:0]  mk_x [0:7];
    reg [7:0]  mk_y [0:7];
    reg [7:0]  mk_v = 8'd0;
    reg [2:0]  mk_i = 3'd0;
    reg [8:0]  lk_x = 9'd0;          // ultima posicion valida sobre la imagen
    reg [7:0]  lk_y = 8'd0;
    reg [2:0]  lk_age = 3'd7;        // sondeos desde entonces (7: ninguna)
    initial begin shot = 1'b0; shot_x = 9'd0; shot_y = 8'd0; end

    wire signed [18:0] px = px0 - cal_xw;
    wire signed [18:0] py = py0 - cal_yw;
    wire on_scr = (px >= 19'sd0) && (px < 19'sd320) && (py >= 19'sd0) && (py < 19'sd240);

    wire trig = ok_r && !btn_r[13];          // gatillo
    wire btn_a = ok_r && !btn_r[3];          // boton lateral A
    wire btn_b = ok_r && !btn_r[14];         // boton lateral B

    always @(posedge clk) begin
        cal_set <= 1'b0;
        shot <= 1'b0;
        s1 <= 1'b0;
        s2 <= s1;
        if (new_res) begin
            ok_r <= res_ok; id_r <= res_id; port_r <= res_port;
            btn_r <= res_btn; x_r <= res_x; y_r <= res_y;
            seen <= 1'b1; s1 <= 1'b1;
            if (warm != 4'd8) warm <= warm + 4'd1;
        end
        if (s1) begin
            st  <= !ok_r ? ST_NOGUN : (x_r != 16'd1) ? ST_OK :
                   (y_r == 16'h0005) ? ST_UNEXP : ST_NOLIGHT;
            px0 <= 19'(x3 >>> 2);
            py0 <= $signed({3'd0, y_r}) - $signed({10'd0, y_org});
        end
        if (s2) begin
            trig_q <= trig; a_q <= btn_a; b_q <= btn_b;
            if (btn_a && !a_q) armed <= 1'b1;
            // posicion valida mas reciente y disparo para Analogizer Jr.
            if (st == ST_OK && on_scr) begin
                lk_x <= px[8:0]; lk_y <= py[7:0]; lk_age <= 3'd0;
            end else if (lk_age != 3'd7) lk_age <= lk_age + 3'd1;
            if (trig && !trig_q && !armed) begin
                if (st == ST_OK && on_scr) begin
                    shot <= 1'b1; shot_x <= px[8:0]; shot_y <= py[7:0];
                end else if (st == ST_NOLIGHT && lk_age <= 3'd3) begin
                    shot <= 1'b1; shot_x <= lk_x; shot_y <= lk_y;
                end
            end
            if (st == ST_OK && warm == 4'd8) begin
                if (okc != 16'hFFFF) okc <= okc + 16'd1;
                if (x_r < minx) minx <= x_r;
                if (x_r > maxx) maxx <= x_r;
                if (y_r < miny) miny <= y_r;
                if (y_r > maxy) maxy <= y_r;
            end else if (st == ST_NOLIGHT && warm == 4'd8 && nlc != 16'hFFFF)
                nlc <= nlc + 16'd1;
            if (st == ST_OK) begin
                if (trig && !trig_q) begin
                    if (armed) begin
                        cal_x_new <= sat(px0 - MID_X); cal_y_new <= sat(py0 - MID_Y);
                        cal_set <= 1'b1; armed <= 1'b0;
                    end else if (on_scr) begin
                        mk_x[mk_i] <= px[8:0]; mk_y[mk_i] <= py[7:0];
                        mk_v[mk_i] <= 1'b1; mk_i <= mk_i + 3'd1;
                    end
                end
            end
            if (btn_b && !b_q) begin
                mk_v <= 8'd0; mk_i <= 3'd0; okc <= 16'd0; nlc <= 16'd0;
                minx <= 16'hFFFF; maxx <= 16'd0; miny <= 16'hFFFF; maxy <= 16'd0;
            end
        end
        if (arm_req) armed <= 1'b1;
        if (clr_req || !on) begin
            armed <= 1'b0;
            mk_v <= 8'd0; mk_i <= 3'd0; okc <= 16'd0; nlc <= 16'd0;
            minx <= 16'hFFFF; maxx <= 16'd0; miny <= 16'hFFFF; maxy <= 16'd0;
        end
        if (!on) begin
            seen <= 1'b0; warm <= 4'd0; st <= ST_NOGUN; s1 <= 1'b0; s2 <= 1'b0;
            ok_r <= 1'b0; id_r <= 8'hFF; port_r <= 1'b0; btn_r <= 16'hFFFF;
            x_r <= 16'd0; y_r <= 16'd0; px0 <= 19'sd0; py0 <= 19'sd0;
            trig_q <= 1'b0; a_q <= 1'b0; b_q <= 1'b0;
        end
    end

    //---------------------------------------- binario -> BCD, un valor cada vez
    localparam [3:0] V_X = 4'd0, V_Y = 4'd1, V_PX = 4'd2, V_PY = 4'd3, V_OK = 4'd4,
                     V_NL = 4'd5, V_MINX = 4'd6, V_MAXX = 4'd7, V_MINY = 4'd8,
                     V_MAXY = 4'd9, V_DX = 4'd10, V_DY = 4'd11, V_DLY = 4'd12, V_LIGHT = 4'd13;

    function automatic [19:0] add3(input [19:0] d);
        integer i;
        begin
            for (i = 0; i < 5; i = i + 1)
                add3[4*i +: 4] = (d[4*i +: 4] >= 4'd5) ? d[4*i +: 4] + 4'd3 : d[4*i +: 4];
        end
    endfunction

    function automatic [16:0] signmag(input signed [18:0] v);
        reg [18:0] m;
        begin
            m = v[18] ? 19'(-v) : 19'(v);
            signmag = {v[18], (|m[18:16]) ? 16'hFFFF : m[15:0]};
        end
    endfunction

    reg [3:0]  vi = 4'd0;
    reg [16:0] src;                    // {negativo, modulo}
    always @(*) begin
        case (vi)
            V_X:     src = {1'b0, x_r};
            V_Y:     src = {1'b0, y_r};
            V_PX:    src = signmag(px);
            V_PY:    src = signmag(py);
            V_OK:    src = {1'b0, okc};
            V_NL:    src = {1'b0, nlc};
            V_MINX:  src = {1'b0, (okc == 16'd0) ? 16'd0 : minx};
            V_MAXX:  src = {1'b0, maxx};
            V_MINY:  src = {1'b0, (okc == 16'd0) ? 16'd0 : miny};
            V_MAXY:  src = {1'b0, maxy};
            V_DX:    src = signmag(cal_xw);
            V_DY:    src = signmag(cal_yw);
            V_LIGHT: src = {9'd0, light};
            default: src = {13'd0, vs_dly};
        endcase
    end

    reg [20:0] bcd [0:13];             // {negativo, 5 digitos}
    reg [4:0]  k = 5'd0;
    reg [15:0] bin = 16'd0;
    reg [19:0] dec = 20'd0;
    reg        neg = 1'b0;
    wire [19:0] adj = add3(dec);

    always @(posedge clk) begin
        if (k == 5'd0) begin
            neg <= src[16]; bin <= src[15:0]; dec <= 20'd0; k <= 5'd1;
        end else if (k <= 5'd16) begin
            {dec, bin} <= {adj[18:0], bin, 1'b0};
            k <= k + 5'd1;
        end else begin
            bcd[vi] <= {neg, dec};
            vi <= (vi == V_LIGHT) ? V_X : vi + 4'd1;
            k <= 5'd0;
        end
    end

    //--------------------------------------------------------------- texto
    function automatic [7:0] hexc(input [3:0] n);
        hexc = (n < 4'd10) ? (8'h30 + {4'd0, n}) : (8'h37 + {4'd0, n});
    endfunction

    function automatic [7:0] dig(input [20:0] v, input [2:0] pos);   // 0 = unidades
        dig = {4'h3, v[4*pos +: 4]};
    endfunction

    // caracter i (0 = izquierda) de una cadena de 32
    function automatic [7:0] sch(input [8*32-1:0] s, input [5:0] i);
        sch = s[8*(6'd31 - i) +: 8];
    endfunction

    localparam [8*32-1:0] S_WAIT  = "WAITING                         ";
    localparam [8*32-1:0] S_NOGUN = "NO GUNCON                       ";
    localparam [8*32-1:0] S_OK    = "OK                              ";
    localparam [8*32-1:0] S_NOL   = "NO LIGHT                        ";
    localparam [8*32-1:0] S_UNX   = "UNEXPECTED LIGHT                ";
    localparam [8*32-1:0] S_NTSC  = "NTSC 240p                       ";
    localparam [8*32-1:0] S_PAL   = "PAL  288p                       ";
    localparam [8*32-1:0] S_XNOR  = "HS XNOR VS                      ";
    localparam [8*32-1:0] S_COMP  = "COMPOSITE                       ";
    localparam [8*32-1:0] S_TRIG  = "TRIGGER   A   B                 ";
    localparam [8*32-1:0] S_AIM   = "AIM AT THE TARGET AND SHOOT     ";

    // valor sin signo de 5 digitos en la columna c0
    `define NUM5(v, c0) \
        if (col >= 6'(c0) && col <= 6'((c0) + 4)) begin \
            t_hit = 1'b1; t_cell = {PL_PAPER, dig(bcd[v], 3'(6'((c0) + 4) - col))}; \
        end

    reg [5:0] i;
    always @(*) begin
        t_hit  = 1'b0;
        t_cell = {PL_PAPER, 8'h20};
        i      = 6'd0;
        case (row)
            5'd2: if (col >= 6'd20 && col <= 6'd28) begin
                i = col - 6'd20; t_hit = 1'b1;
                t_cell = {PL_PAPER, sch(pal ? S_PAL : S_NTSC, i)};
            end
            5'd4: if (col >= 6'd11 && col <= 6'd28) begin
                i = col - 6'd11; t_hit = 1'b1;
                t_cell[7:0]  = sch(!seen ? S_WAIT : (st == ST_OK) ? S_OK :
                                   (st == ST_NOLIGHT) ? S_NOL :
                                   (st == ST_UNEXP) ? S_UNX : S_NOGUN, i);
                t_cell[11:8] = (seen && st == ST_OK) ? PL_PAPERB : PL_PAPERR;
            end
            5'd5: begin
                if (col == 6'd8)  begin t_hit = 1'b1; t_cell[7:0] = port_r ? "2" : "1"; end
                if (col == 6'd15) begin t_hit = 1'b1; t_cell[7:0] = hexc(id_r[7:4]); end
                if (col == 6'd16) begin t_hit = 1'b1; t_cell[7:0] = hexc(id_r[3:0]); end
            end
            5'd6: begin
                if (col >= 6'd11 && col <= 6'd20) begin
                    i = col - 6'd11; t_hit = 1'b1;
                    t_cell = {PL_PAPER, sch(sync_comp ? S_COMP : S_XNOR, i)};
                end
                if (col == 6'd31) begin t_hit = 1'b1; t_cell[7:0] = dig(bcd[V_DLY], 3'd1); end
                if (col == 6'd32) begin t_hit = 1'b1; t_cell[7:0] = dig(bcd[V_DLY], 3'd0); end
            end
            5'd8: begin
                `NUM5(V_X, 15)
                `NUM5(V_Y, 24)
            end
            5'd9: begin
                `NUM5(V_PX, 15)
                `NUM5(V_PY, 24)
                if (col == 6'd14) begin t_hit = 1'b1; t_cell[7:0] = bcd[V_PX][20] ? "-" : " "; end
                if (col == 6'd23) begin t_hit = 1'b1; t_cell[7:0] = bcd[V_PY][20] ? "-" : " "; end
                if (t_hit && st != ST_OK) t_cell[7:0] = "-";
            end
            5'd11: begin
                if (col >= 6'd3 && col <= 6'd19) begin
                    i = col - 6'd3; t_hit = 1'b1;
                    t_cell = {PL_PAPER, sch(S_TRIG, i)};
                    if ((i <= 6'd6 && trig) || (i == 6'd10 && btn_a) || (i == 6'd14 && btn_b))
                        t_cell[11:8] = PL_SEL;
                end
                if (col >= 6'd30 && col <= 6'd32) begin
                    t_hit = 1'b1; t_cell[7:0] = dig(bcd[V_LIGHT], 3'(6'd32 - col));
                end
            end
            5'd18: if (armed && col >= 6'd6 && col <= 6'd32) begin
                i = col - 6'd6; t_hit = 1'b1; t_cell = {PL_PAPERR, sch(S_AIM, i)};
            end
            5'd19: begin
                `NUM5(V_OK, 12)
                `NUM5(V_NL, 31)
            end
            5'd20: begin
                `NUM5(V_MINX, 14)
                `NUM5(V_MAXX, 27)
            end
            5'd21: begin
                `NUM5(V_MINY, 14)
                `NUM5(V_MAXY, 27)
            end
            5'd22: begin
                if (col == 6'd11) begin t_hit = 1'b1; t_cell[7:0] = bcd[V_DX][20] ? "-" : "+"; end
                if (col >= 6'd12 && col <= 6'd14) begin
                    t_hit = 1'b1; t_cell[7:0] = dig(bcd[V_DX], 3'(6'd14 - col));
                end
                if (col == 6'd26) begin t_hit = 1'b1; t_cell[7:0] = bcd[V_DY][20] ? "-" : "+"; end
                if (col >= 6'd27 && col <= 6'd29) begin
                    t_hit = 1'b1; t_cell[7:0] = dig(bcd[V_DY], 3'(6'd29 - col));
                end
            end
            default: ;
        endcase
    end
    `undef NUM5

    //-------------------------------------------------------- punto de mira
    function automatic [8:0] absd(input [8:0] a, input [8:0] b);
        absd = (a > b) ? a - b : b - a;
    endfunction

    wire [8:0] v9 = {1'b0, vpos};
    wire [8:0] cx = absd(hpos, px[8:0]);
    wire [8:0] cy = absd(v9, py[8:0]);
    wire [8:0] tx = absd(hpos, 9'd160);
    wire [8:0] ty = absd(v9, 9'd120);

    // Ninguno de los tres pinta el punto central: ahi es donde mira la pistola
    // y tiene que seguir habiendo luz.
    wire cross_hit = (st == ST_OK) && on_scr &&
                     ((cy == 9'd0 && cx >= 9'd3 && cx <= 9'd10) ||
                      (cx == 9'd0 && cy >= 9'd3 && cy <= 9'd10));
    wire aim_hit = armed && (((tx == 9'd7 && ty <= 9'd7) || (ty == 9'd7 && tx <= 9'd7)) ||
                             (ty == 9'd0 && tx >= 9'd3 && tx <= 9'd12) ||
                             (tx == 9'd0 && ty >= 9'd3 && ty <= 9'd12));

    reg       mark_hit;
    reg [8:0] mx, my;
    integer   m;
    always @(*) begin
        mark_hit = 1'b0;
        mx = 9'd0; my = 9'd0;
        for (m = 0; m < 8; m = m + 1) begin
            mx = absd(hpos, mk_x[m]);
            my = absd(v9, {1'b0, mk_y[m]});
            if (mk_v[m] && ((my == 9'd0 && mx >= 9'd1 && mx <= 9'd3) ||
                            (mx == 9'd0 && my >= 9'd1 && my <= 9'd3)))
                mark_hit = 1'b1;
        end
    end

    always @(*) begin
        o_hit = on && (aim_hit || cross_hit || mark_hit);
        o_rgb = aim_hit ? 24'h000000 : cross_hit ? 24'hD00000 : 24'h0038B0;
    end
endmodule
`default_nettype wire
