//------------------------------------------------------------------------------
// jr_layer.sv - Capa de sprites: Analogizer Jr. en una ventana de 40x40 pixeles.
//
// La ventana son 5x5 baldosas de 8x8 a 4 bpp (nibble 0 = transparente) que se
// colocan en cualquier pixel (jx, jy), con signo.  Dos planos: el cuerpo y,
// encima, los efectos (chispas, "?", corazones...).  Un mapa por cuadro dice que
// baldosa va en cada posicion; los datos los genera tools/gen_jr.py.
//
// Mismo retardo que text_layer (3 ciclos) para poder mezclarla con el texto:
//   t   : direccion del mapa            = {mapa, fila*5 + columna}
//   t+1 : baldosa valida                -> direccion de la ROM {baldosa, fila}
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
    input  wire signed [9:0] jx,      // esquina superior izquierda de la ventana
    input  wire signed [9:0] jy,
    input  wire [6:0]  map_idx,
    input  wire [4:0]  fx_idx,
    output reg  [23:0] rgb,
    output reg         op
);
    import jr_pkg::*;

    (* romstyle = "M10K" *) reg [7:0]  bmap   [0:4095];
    (* romstyle = "M10K" *) reg [31:0] btile  [0:2047];
    (* romstyle = "M10K" *) reg [7:0]  fmap   [0:1023];
    (* romstyle = "M10K" *) reg [31:0] ftile  [0:2047];
    initial begin
        $readmemh(MAP_FILE, bmap);
        $readmemh(TILES_FILE, btile);
        $readmemh(FXMAP_FILE, fmap);
        $readmemh(FXTILES_FILE, ftile);
    end

    // ---------------------------------------------------------------- t -> t+1
    wire signed [10:0] dx = $signed({2'b00, x}) - $signed({jx[9], jx});
    wire signed [10:0] dy = $signed({3'b000, y}) - $signed({jy[9], jy});
    wire        in_win = show && !dx[10] && !dy[10] && (dx < 11'sd40) && (dy < 11'sd40);
    wire [2:0]  tc   = dx[5:3];
    wire [2:0]  tr   = dy[5:3];
    wire [4:0]  tpos = {tr, 2'b00} + {2'b00, tr} + {2'b00, tc};      // fila*5 + columna

    reg [7:0] q_bm, q_fm;
    reg [2:0] px1, py1;
    reg       in1;
    always @(posedge clk) begin
        q_bm <= bmap[{map_idx, tpos}];
        q_fm <= fmap[{fx_idx, tpos}];
        px1  <= dx[2:0];
        py1  <= dy[2:0];
        in1  <= in_win;
    end

    // -------------------------------------------------------------- t+1 -> t+2
    reg [31:0] q_bt, q_ft;
    reg [2:0]  px2;
    reg        in2;
    always @(posedge clk) begin
        q_bt <= btile[{q_bm, py1}];
        q_ft <= ftile[{q_fm, py1}];
        px2  <= px1;
        in2  <= in1;
    end

    // -------------------------------------------------------------- t+2 -> t+3
    wire [3:0] bn = q_bt[{px2, 2'b00} +: 4];
    wire [3:0] fn = q_ft[{px2, 2'b00} +: 4];
    wire [3:0] n  = (fn != 4'd0) ? fn : bn;
    always @(posedge clk) begin
        op  <= in2 && (n != 4'd0);
        rgb <= jr_rgb(n);
    end
endmodule
`default_nettype wire
