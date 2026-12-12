// Sustituto del teclado (es VHDL y Verilator no lo compila).  No emite codigos.
`timescale 1ns/1ps
module ps2_keyboard #(parameter clk_freq = 50_000_000, parameter debounce_counter_size = 8)(
    input  wire       clk, ps2_clk, ps2_data,
    output wire       ps2_code_new,
    output wire [7:0] ps2_code
);
    assign ps2_code_new = 1'b0;
    assign ps2_code     = 8'h00;
endmodule
