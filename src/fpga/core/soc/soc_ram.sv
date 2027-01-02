//------------------------------------------------------------------------------
// soc_ram.sv - 128 KB: programa, datos y muestras. Dos puertos, un reloj.
//   A  solo lectura   (instrucciones y PCM)
//   B  lectura/escritura con habilitacion por byte   (datos)
// Una memoria por byte, para que Quartus las infiera en M10K con su contenido.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps
module soc_ram #(parameter FILE0 = "", FILE1 = "", FILE2 = "", FILE3 = "") (
    input  wire        clk,
    input  wire [14:0] a_addr,
    output wire [31:0] a_q,
    input  wire [14:0] b_addr,
    input  wire [3:0]  b_we,
    input  wire [31:0] b_d,
    output wire [31:0] b_q
);
    soc_ram_lane #(.FILE(FILE0)) l0 (clk, a_addr, a_q[7:0],   b_addr, b_we[0], b_d[7:0],   b_q[7:0]);
    soc_ram_lane #(.FILE(FILE1)) l1 (clk, a_addr, a_q[15:8],  b_addr, b_we[1], b_d[15:8],  b_q[15:8]);
    soc_ram_lane #(.FILE(FILE2)) l2 (clk, a_addr, a_q[23:16], b_addr, b_we[2], b_d[23:16], b_q[23:16]);
    soc_ram_lane #(.FILE(FILE3)) l3 (clk, a_addr, a_q[31:24], b_addr, b_we[3], b_d[31:24], b_q[31:24]);
endmodule

module soc_ram_lane #(parameter FILE = "") (
    input  wire        clk,
    input  wire [14:0] a_addr,
    output reg  [7:0]  a_q,
    input  wire [14:0] b_addr,
    input  wire        b_we,
    input  wire [7:0]  b_d,
    output reg  [7:0]  b_q
);
    (* ramstyle = "M10K, no_rw_check" *) reg [7:0] mem [0:32767];
    initial $readmemh(FILE, mem);
    always @(posedge clk) a_q <= mem[a_addr];
    always @(posedge clk) begin
        if (b_we) mem[b_addr] <= b_d;
        b_q <= mem[b_addr];
    end
endmodule
`default_nettype wire
