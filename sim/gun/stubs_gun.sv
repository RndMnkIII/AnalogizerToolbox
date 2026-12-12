// El teclado PS/2 esta en VHDL (Verilator no lo lee); en esta prueba no se usa.
module ps2_keyboard #(parameter clk_freq = 48_000_000, parameter debounce_counter_size = 8) (
    input  wire       clk,
    input  wire       ps2_clk,
    input  wire       ps2_data,
    output wire       ps2_code_new,
    output wire [7:0] ps2_code
);
    assign ps2_code_new = 1'b0;
    assign ps2_code = 8'h00;
endmodule
