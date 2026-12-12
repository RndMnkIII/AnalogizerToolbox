//------------------------------------------------------------------------------
// splash_layer.sv - Pantalla de bienvenida: imagen de 320x240 y 32 colores en
// ROM (generada por tools/gen_art.py).  Misma latencia que text_layer (3 ciclos)
// para poder mezclarlas directamente.  Ocupa unos 38 bloques M10K.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module splash_layer #(
    parameter IMG_FILE = "core/cfgtool/data/splash.hex",
    parameter PAL_FILE = "core/cfgtool/data/splash_pal.hex"
)(
    input  wire        clk,
    input  wire [8:0]  x,            // 0..319
    input  wire [7:0]  y,            // 0..239
    output reg  [23:0] rgb
);
    (* romstyle = "M10K" *) reg [4:0] img [0:320*240-1];
    reg [23:0] pal [0:31];
    initial begin
        $readmemh(IMG_FILE, img);
        $readmemh(PAL_FILE, pal);
    end

    reg [16:0] addr;
    reg [4:0]  q;
    always @(posedge clk) begin
        addr <= {1'b0, y, 8'd0} + {3'd0, y, 6'd0} + {8'd0, x};   // y*320 + x
        q    <= img[addr];
        rgb  <= pal[q];
    end
endmodule
`default_nettype wire
