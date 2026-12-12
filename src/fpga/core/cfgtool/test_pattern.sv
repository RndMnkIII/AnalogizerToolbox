//------------------------------------------------------------------------------
// test_pattern.sv - Cartas de ajuste (combinacional, RGB888)
//   0 barras de color (75 % arriba, 100 % abajo)
//   1 escala de grises + niveles cercanos al negro y al blanco
//   2 rejilla con borde rojo; el recuadro central alterna linea a linea
//     (en 480i/576i se ve parpadear: confirma que hay entrelazado)
//   3 rampas R, G, B y blanco
//   4 blanco   5 rojo   6 verde   7 azul
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module test_pattern (
    input  wire [2:0]  sel,
    input  wire [8:0]  x,            // columna (reloj de 6 MHz)
    input  wire [8:0]  al,           // linea del campo
    input  wire [9:0]  ay,           // linea del cuadro
    input  wire        ilace,
    input  wire        pal625,       // 288 lineas en vez de 240
    input  wire [8:0]  x_first,
    input  wire [8:0]  x_last,
    output reg  [23:0] rgb
);
    wire [8:0] nl = pal625 ? 9'd288 : 9'd240;
    wire [8:0] h2 = pal625 ? 9'd144 : 9'd120;     // mitad
    wire [8:0] q1 = pal625 ? 9'd72  : 9'd60;      // cuarto

    // barra de color (0..7), cada una de 40 pixeles: blanco, amarillo, cian,
    // verde, magenta, rojo, azul y negro
    wire [2:0] bar = (x < 9'd40)  ? 3'd0 : (x < 9'd80)  ? 3'd1 :
                     (x < 9'd120) ? 3'd2 : (x < 9'd160) ? 3'd3 :
                     (x < 9'd200) ? 3'd4 : (x < 9'd240) ? 3'd5 :
                     (x < 9'd280) ? 3'd6 : 3'd7;
    wire [7:0] lvl = (al < h2 + q1) ? 8'hBF : 8'hFF;

    // 16 escalones de gris de 20 pixeles: x / 20 = (x * 205) >> 12 para x < 320
    wire [17:0] m_step = x * 9'd205;
    wire [3:0]  step   = m_step[15:12];
    wire [7:0]  ramp   = m_step[15:8];             // rampa 0..255

    // parches de 40 pixeles en x = 40, 100, 160 y 220
    wire p0 = (x >= 9'd40)  && (x < 9'd80);
    wire p1 = (x >= 9'd100) && (x < 9'd140);
    wire p2 = (x >= 9'd160) && (x < 9'd200);
    wire p3 = (x >= 9'd220) && (x < 9'd260);

    reg [7:0] g;
    always @(*) begin
        if (al < h2) g = {step, step};
        else if (al < h2 + q1) begin
            g = 8'd0;
            if (al >= h2 + 9'd12 && al < h2 + q1 - 9'd12)
                g = p0 ? 8'd8 : p1 ? 8'd16 : p2 ? 8'd24 : p3 ? 8'd32 : 8'd0;
        end else begin
            g = 8'd255;
            if (al >= h2 + q1 + 9'd6 && al < nl - 9'd28)
                g = p0 ? 8'd247 : p1 ? 8'd239 : p2 ? 8'd231 : p3 ? 8'd223 : 8'd255;
        end
    end

    wire border = (x == x_first) || (x == x_last) || (al == 9'd0) || (al == nl - 9'd1);
    wire grid   = (x[3:0] == 4'd0) || (ilace ? (ay[4:1] == 4'd0) : (al[3:0] == 4'd0));
    wire box    = (x >= 9'd128) && (x < 9'd192) && (al >= h2 - 9'd24) && (al < h2 + 9'd24);
    wire stripe = ilace ? ay[0] : al[0];

    always @(*) begin
        case (sel)
            3'd0: rgb = { bar[1] ? 8'd0 : lvl, bar[2] ? 8'd0 : lvl, bar[0] ? 8'd0 : lvl };
            3'd1: rgb = {g, g, g};
            3'd2: rgb = border ? 24'hFF0000 :
                        box    ? (stripe ? 24'hFFFFFF : 24'h000000) :
                        grid   ? 24'hFFFFFF : 24'h000000;
            3'd3: rgb = (al < q1)      ? {ramp, 16'd0} :
                        (al < h2)      ? {8'd0, ramp, 8'd0} :
                        (al < h2 + q1) ? {16'd0, ramp} : {ramp, ramp, ramp};
            3'd4: rgb = 24'hFFFFFF;
            3'd5: rgb = 24'hFF0000;
            3'd6: rgb = 24'h00FF00;
            default: rgb = 24'h0000FF;
        endcase
    end
endmodule
`default_nettype wire
