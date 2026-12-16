//------------------------------------------------------------------------------
// jr_layer.sv - Capa de sprites: Analogizer Jr. en una ventana de 40x48 pixeles.
//
// La ventana son 5x6 baldosas de 8x8 a 4 bpp (nibble 0 = transparente).  (jx, jy)
// (con signo) es donde va el cuerpo; la ventana empieza JR_UP = 8 filas mas arriba,
// para el gorro del look navideno (en el normal esas filas estan vacias).  Dos
// planos: el cuerpo y, encima, los efectos (chispas, "?", corazones...).  Un mapa por
// cuadro dice que baldosa va en cada posicion; los datos los genera tools/gen_jr.py.
//
// Dos looks ('xmas'): el normal y el navideno (gorro, cejas y barba blancos, del 1 de
// diciembre al 6 de enero, lo decide xmas_date).  Cada uno tiene su banco de baldosas y
// de mapas, en la segunda mitad de cada ROM; la paleta cambia un color (jr_rgb_x).
//
// Mismo retardo que text_layer (3 ciclos) para poder mezclarla con el texto:
//   t   : direccion del mapa            = {look, mapa, fila*5 + columna}
//   t+1 : baldosa valida                -> direccion de la ROM {look, baldosa, fila}
//   t+2 : fila de 8 pixeles valida      -> nibble del pixel; paleta
//   t+3 : rgb y 'op' (hay pixel) validos
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module jr_layer #(
    parameter TILES_FILE   = "core/cfgtool/data/jr_tiles.hex",
    parameter MAP_FILE     = "core/cfgtool/data/jr_map.hex",
    parameter FXTILES_FILE = "core/cfgtool/data/jrfx_tiles.hex",
    parameter FXMAP_FILE   = "core/cfgtool/data/jrfx_map.hex"
)(
    input  wire        clk,
    input  wire [8:0]  x,             // 0..319
    input  wire [7:0]  y,             // 0..239
    input  wire        show,
    input  wire signed [9:0] jx,      // donde va el cuerpo (la ventana empieza 8 filas antes)
    input  wire signed [9:0] jy,
    input  wire        xmas,          // look navideno
    input  wire [6:0]  map_idx,
    input  wire [4:0]  fx_idx,
    output reg  [23:0] rgb,
    output reg         op
);
    import jr_pkg::*;

    // la primera mitad de cada ROM es el look normal y la segunda el navideno
    (* romstyle = "M10K" *) reg [7:0]  bmap   [0:8191];     // {look, mapa(7), pos(5)}
    (* romstyle = "M10K" *) reg [31:0] btile  [0:4095];     // {look, baldosa(8), fila(3)}
    (* romstyle = "M10K" *) reg [7:0]  fmap   [0:2047];     // {look, mapa(5), pos(5)}
    (* romstyle = "M10K" *) reg [31:0] ftile  [0:1023];     // {look, baldosa(6), fila(3)}
    initial begin
        $readmemh(MAP_FILE, bmap);
        $readmemh(TILES_FILE, btile);
        $readmemh(FXMAP_FILE, fmap);
        $readmemh(FXTILES_FILE, ftile);
    end

    // ---------------------------------------------------------------- t -> t+1
    wire signed [10:0] dx = $signed({2'b00, x}) - $signed({jx[9], jx});
    wire signed [10:0] dy = $signed({3'b000, y}) - $signed({jy[9], jy}) + 11'sd8;
    wire        in_win = show && !dx[10] && !dy[10] && (dx < 11'sd40) && (dy < 11'sd48);
    wire [2:0]  tc   = dx[5:3];
    wire [2:0]  tr   = dy[5:3];
    wire [4:0]  tpos = {tr, 2'b00} + {2'b00, tr} + {2'b00, tc};      // fila*5 + columna

    reg [7:0] q_bm, q_fm;
    reg [2:0] px1, py1;
    reg       in1, xm1;
    always @(posedge clk) begin
        q_bm <= bmap[{xmas, map_idx, tpos}];
        q_fm <= fmap[{xmas, fx_idx, tpos}];
        px1  <= dx[2:0];
        py1  <= dy[2:0];
        in1  <= in_win;
        xm1  <= xmas;
    end

    // -------------------------------------------------------------- t+1 -> t+2
    reg [31:0] q_bt, q_ft;
    reg [2:0]  px2;
    reg        in2, xm2;
    always @(posedge clk) begin
        q_bt <= btile[{xm1, q_bm, py1}];
        q_ft <= ftile[{xm1, q_fm[5:0], py1}];
        px2  <= px1;
        in2  <= in1;
        xm2  <= xm1;
    end

    // -------------------------------------------------------------- t+2 -> t+3
    wire [3:0] bn = q_bt[{px2, 2'b00} +: 4];
    wire [3:0] fn = q_ft[{px2, 2'b00} +: 4];
    wire [3:0] n  = (fn != 4'd0) ? fn : bn;
    always @(posedge clk) begin
        op  <= in2 && (n != 4'd0);
        rgb <= xm2 ? jr_rgb_x(n) : jr_rgb(n);
    end
endmodule
`default_nettype wire
