//------------------------------------------------------------------------------
// jr_anim.sv - Animacion de Analogizer Jr.: reloj de 50 ms, movimiento del cuerpo,
// parpadeo, boca al hablar, brazos de dos cuadros y fase de los efectos.
//
// Los tiempos salen de la guia web (tools/jr/jr.js), ajustados a periodos que
// caben en 6,4 s (128 marcas de 50 ms):
//   cuerpo   bob 1,6 s | breathe 3,2 s | sway 1,6 s | hop 1,6 s | shake 3,2 s | droop 3,2 s
//   brazos   cambian cada 0,4 s;  efectos: 8 fases de 0,4 s
//   parpadeo cada 2,2 a 5,4 s (al azar), 150 ms
//   boca     un cuadro cada 100 ms mientras habla ('talking')
// Salidas: mapa del cuerpo y de los efectos (indices de jr_map/jrfx_map) y el
// desplazamiento (mx, my) en pixeles.  El que las usa las fija una vez por cuadro.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module jr_anim #(
    parameter [23:0] TICK       = 24'd300_000,        // 50 ms a 6 MHz
    parameter        PTR_FILE   = "core/cfgtool/data/jr_ptr.hex",
    parameter        FXPTR_FILE = "core/cfgtool/data/jrfx_ptr.hex"
)(
    input  wire        clk,
    input  wire [4:0]  pose,
    input  wire        talking,
    input  wire        xmas,             // look navideno (segunda mitad de las ROM)
    output wire [6:0]  map_idx,
    output wire [4:0]  fx_idx,
    output reg  signed [3:0] mx,
    output reg  signed [3:0] my
);
    import jr_pkg::*;

    (* romstyle = "M10K" *) reg [7:0] ptr  [0:1023];     // {look, pose, brazo, parpadeo, boca}
    (* romstyle = "M10K" *) reg [7:0] fptr [0:511];      // {look, pose, fase}
    initial begin
        $readmemh(PTR_FILE, ptr);
        $readmemh(FXPTR_FILE, fptr);
    end

    //---------------------------------------------------------------- reloj
    reg [23:0] tc = 24'd0;
    reg [6:0]  t  = 7'd0;                 // marca de 50 ms, vuelve a 0 cada 6,4 s
    wire       tick = (tc == TICK - 24'd1);
    always @(posedge clk) begin
        if (tick) begin tc <= 24'd0; t <= t + 7'd1; end
        else tc <= tc + 24'd1;
    end
    wire [2:0] ph = t[5:3];               // fase de 0,4 s

    //------------------------------------------------------------- parpadeo
    reg [15:0] lfsr = 16'hACE1;
    always @(posedge clk) lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
    wire [3:0] pinfo = pose_info(pose);
    wire       can_blink = pinfo[3];
    reg [6:0]  bwait = 7'd30;
    reg [1:0]  blen  = 2'd0;
    reg        blink = 1'b0;
    always @(posedge clk) if (tick) begin
        if (blen != 2'd0) begin
            blen <= blen - 2'd1;
            if (blen == 2'd1) blink <= 1'b0;
        end else if (bwait == 7'd0) begin
            blink <= 1'b1; blen <= 2'd3;
            bwait <= 7'd44 + {1'b0, lfsr[5:0]};
        end else bwait <= bwait - 7'd1;
    end

    //---------------------------------------------------------------- boca
    reg [1:0] tk = 2'd0;
    always @(posedge clk) begin
        if (!talking) tk <= 2'd0;
        else if (tick && t[0]) tk <= tk + 2'd1;
    end

    //---------------------------------------------------------- fotograma
    reg [7:0] q_ptr, q_fptr;
    always @(posedge clk) begin
        q_ptr  <= ptr[{xmas, pose, ph[0], blink & can_blink, tk}];
        q_fptr <= fptr[{xmas, pose, ph}];
    end
    assign map_idx = q_ptr[6:0];
    assign fx_idx  = q_fptr[4:0];

    //------------------------------------------------------------ movimiento
    wire [2:0] mo = pinfo[2:0];
    wire [4:0] u5 = t[4:0];
    wire [5:0] u6 = t[5:0];
    always @(*) begin
        mx = 4'sd0; my = 4'sd0;
        case (mo)
            MO_BOB:     my = t[4] ? -4'sd1 : 4'sd0;
            MO_BREATHE: my = t[5] ? -4'sd1 : 4'sd0;
            MO_SWAY:    mx = (t[4:3] == 2'd1) ? 4'sd1 : (t[4:3] == 2'd3) ? -4'sd1 : 4'sd0;
            MO_HOP:     my = (u5 < 5'd5)  ? 4'sd0 : (u5 < 5'd10) ? -4'sd3 :
                             (u5 < 5'd15) ? -4'sd5 : (u5 < 5'd20) ? -4'sd3 : 4'sd0;
            MO_SHAKE:   mx = (u6 == 6'd2 || u6 == 6'd3 || u6 == 6'd6 || u6 == 6'd7) ? -4'sd1 :
                             (u6 == 6'd4 || u6 == 6'd5 || u6 == 6'd8 || u6 == 6'd9) ? 4'sd1 : 4'sd0;
            MO_DROOP:   my = t[5] ? 4'sd2 : 4'sd1;
            default: ;
        endcase
    end
endmodule
`default_nettype wire
