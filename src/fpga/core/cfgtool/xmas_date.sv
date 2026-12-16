//------------------------------------------------------------------------------
// xmas_date.sv - Look navideno de Analogizer Jr.: lo decide la fecha de la Pocket.
//
// La Pocket manda su fecha al core UNA vez, al arrancarlo (orden 0x0090 del puente,
// "Real-time Clock Data"; core_bridge_cmd la deja en rtc_date_bcd y da un pulso en
// rtc_valid).  La fecha viene en BCD como AAAAMMDD (por ejemplo 0x20261216).
// El look navideno va del 1 de diciembre al 6 de enero, ambos incluidos.  Si la
// Pocket no manda la fecha, Jr. se queda con el look normal.
//
// 'xmas' no cambia durante la sesion, asi que basta sincronizarlo con 2 o 3 flip-flops
// (synch_3) para llevarlo al reloj de video.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module xmas_date (
    input  wire        clk,
    input  wire        rtc_valid,         // pulso: llega la fecha
    input  wire [31:0] rtc_date_bcd,      // AAAAMMDD en BCD
    output reg         xmas = 1'b0
);
    wire [7:0] mo = rtc_date_bcd[15:8];   // mes en BCD
    wire [7:0] dd = rtc_date_bcd[7:0];    // dia en BCD
    always @(posedge clk) if (rtc_valid)
        xmas <= (mo == 8'h12) ||                                       // diciembre
                (mo == 8'h01 && dd >= 8'h01 && dd <= 8'h06);           // 1 a 6 de enero
endmodule
`default_nettype wire
