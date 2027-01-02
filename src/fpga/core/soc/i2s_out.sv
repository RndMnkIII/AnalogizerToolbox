//------------------------------------------------------------------------------
// i2s_out.sv - Salida de audio hacia la Pocket: MCLK 12,288 MHz, LRCK 48 kHz, 16 bits.
// Los relojes salen de clk_74a como en la plantilla de Analogue. 'tick' pide una muestra (clk48).
//
// La muestra se guarda en clk48 justo despues de cada flanco de LRCK y se carga en el registro de
// desplazamiento un ciclo de SCLK mas tarde (325 ns): para entonces lleva tiempo quieta.
// El bit mas alto sale un SCLK despues del cambio de LRCK; LRCK a 0 es el canal izquierdo.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps
module i2s_out (
    input  wire        clk_74a,
    input  wire        clk48,
    input  wire signed [15:0] left, right,
    output wire        tick,
    output wire        mclk, lrck, dac
);
    reg  [21:0] accum = 22'd0;
    reg         mclk_r = 1'b0;
    localparam [20:0] CYCLE_48KHZ = 21'd122880 * 2;
    always @(posedge clk_74a) begin
        accum <= accum + CYCLE_48KHZ;
        if (accum >= 21'd742500) begin
            mclk_r <= ~mclk_r;
            accum  <= accum - 21'd742500 + CYCLE_48KHZ;
        end
    end
    reg  [1:0] div = 2'd0;
    wire       sclk = div[1] /* synthesis keep */;
    always @(posedge mclk_r) div <= div + 1'b1;
    reg [4:0] cnt = 5'd0;
    reg       lr = 1'b0;
    reg [15:0] sh = 16'd0;

    reg [2:0]  lr48 = 3'd0;
    reg [15:0] hold = 16'd0, hold_r = 16'd0;
    always @(posedge clk48) begin
        lr48 <= {lr48[1:0], lr};
        if (lr48[2] && !lr48[1]) begin hold <= left; hold_r <= right; end
        if (!lr48[2] && lr48[1]) hold <= hold_r;
    end
    assign tick = lr48[2] && !lr48[1];

    always @(negedge sclk) begin
        cnt <= cnt + 1'b1;
        if (cnt == 5'd31) lr <= ~lr;
        sh <= (cnt == 5'd0) ? hold : {sh[14:0], 1'b0};
    end
    assign mclk = mclk_r;
    assign lrck = lr;
    assign dac  = sh[15];
endmodule
`default_nettype wire
