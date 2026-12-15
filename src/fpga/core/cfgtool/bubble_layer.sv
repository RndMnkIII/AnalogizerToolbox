//------------------------------------------------------------------------------
// bubble_layer.sv - Capa del globo de texto de Analogizer Jr.
//
// Un globo es una caja de 32 celdas de ancho y (filas + 2) de alto, con el rabo a
// la izquierda (hacia Jr.).  Dentro caben 30 caracteres por fila; el texto sale
// de la ROM de ayuda (help_text.hex) y se va descubriendo con 'revealed' (maquina
// de escribir).  El marco se dibuja por posicion, sin ROM: papel, borde ambar.
// El texto usa la misma fuente que la interfaz (charrom.hex), con tinta oscura.
//
// Mismo retardo que text_layer (3 ciclos):
//   t   : celda del globo, direccion del texto
//   t+1 : caracter valido     -> direccion de la fuente {car, fila}
//   t+2 : fila del glifo      -> pixel
//   t+3 : rgb y 'op' validos
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module bubble_layer #(
    parameter TEXT_FILE    = "core/cfgtool/data/help_text.hex",
    parameter CHARROM_FILE = "core/cfgtool/data/charrom.hex"
)(
    input  wire        clk,
    input  wire [8:0]  x,
    input  wire [7:0]  y,
    input  wire        show,
    input  wire [5:0]  bx,            // columna (celda) del borde izquierdo
    input  wire [4:0]  by,            // fila (celda) del borde superior
    input  wire [2:0]  nr,            // filas de texto, 2..5
    input  wire [15:0] tbase,         // texto de esta pagina en la ROM
    input  wire [7:0]  revealed,      // caracteres ya escritos
    output reg  [23:0] rgb,
    output reg         op
);
    import help_pkg::*;

    localparam [23:0] PAPER = 24'hE8EBF0, INK = 24'h101318, EDGE = 24'hFFB224;

    localparam [3:0] K_NONE = 4'd0, K_TXT = 4'd1, K_TL = 4'd2, K_T = 4'd3, K_TR = 4'd4,
                     K_L = 4'd5, K_R = 4'd6, K_BL = 4'd7, K_B = 4'd8, K_BR = 4'd9, K_TAIL = 4'd10;

    (* romstyle = "M10K" *) reg [7:0]  text    [0:(1 << HELP_TEXT_AW) - 1];
    (* romstyle = "M10K" *) reg [31:0] charrom [0:256*8-1];
    initial begin
        $readmemh(TEXT_FILE, text);
        $readmemh(CHARROM_FILE, charrom);
    end

    // ------------------------------------------------------------------ t
    wire [5:0] cx = x[8:3];
    wire [4:0] cy = y[7:3];
    wire signed [7:0] rc = $signed({2'b00, cx}) - $signed({2'b00, bx});    // columna en el globo
    wire signed [6:0] rr = $signed({2'b00, cy}) - $signed({2'b00, by});    // fila en el globo
    wire signed [6:0] last_r = $signed({4'b0000, nr}) + 7'sd1;
    wire box  = show && rc >= 0 && rc <= 8'sd31 && rr >= 0 && rr <= last_r;
    wire is_l = (rc == 8'sd0),  is_r = (rc == 8'sd31);
    wire is_t = (rr == 7'sd0),  is_b = (rr == last_r);
    wire [2:0] tail_row = (nr + 3'd1) >> 1;

    reg [3:0] kind;
    always @(*) begin
        if (!box)        kind = K_NONE;
        else if (is_t)   kind = is_l ? K_TL : is_r ? K_TR : K_T;
        else if (is_b)   kind = is_l ? K_BL : is_r ? K_BR : K_B;
        else if (is_l)   kind = (rr[2:0] == tail_row) ? K_TAIL : K_L;
        else if (is_r)   kind = K_R;
        else             kind = K_TXT;
    end

    wire [2:0]  r   = rr[2:0] - 3'd1;                        // fila de texto 0..4
    wire [4:0]  c   = rc[4:0] - 5'd1;                        // columna de texto 0..29
    wire [7:0]  idx = {r, 5'b00000} - {4'b0000, r, 1'b0} + {3'b000, c};     // r*30 + c
    wire [15:0] taddr = tbase + {8'd0, idx};

    reg [7:0] q_ch;
    reg [3:0] kind1;
    reg [2:0] px1, py1;
    reg       rv1;
    always @(posedge clk) begin
        q_ch  <= text[taddr[HELP_TEXT_AW-1:0]];
        kind1 <= kind;
        px1   <= x[2:0];
        py1   <= y[2:0];
        rv1   <= (idx < revealed);
    end

    // ---------------------------------------------------------------- t+1
    reg [31:0] q_gl;
    reg [3:0]  kind2;
    reg [2:0]  px2, py2;
    reg        rv2;
    always @(posedge clk) begin
        q_gl  <= charrom[{q_ch, py1}];
        kind2 <= kind1;
        px2   <= px1;
        py2   <= py1;
        rv2   <= rv1;
    end

    // ---------------------------------------------------------------- t+2
    // 0 = transparente, 1 = papel, 2 = borde
    function automatic [1:0] edge_px(input [3:0] k, input [2:0] xx, input [2:0] yy);
        reg [2:0] ox;
        begin
            edge_px = 2'd0;
            case (k)
                K_T:  edge_px = (yy < 3'd3) ? 2'd0 : (yy == 3'd3) ? 2'd2 : 2'd1;
                K_B:  edge_px = (yy < 3'd4) ? 2'd1 : (yy == 3'd4) ? 2'd2 : 2'd0;
                K_L:  edge_px = (xx < 3'd3) ? 2'd0 : (xx == 3'd3) ? 2'd2 : 2'd1;
                K_R:  edge_px = (xx < 3'd4) ? 2'd1 : (xx == 3'd4) ? 2'd2 : 2'd0;
                K_TL: edge_px = (xx < 3'd3 || yy < 3'd3 || (xx == 3'd3 && yy == 3'd3)) ? 2'd0 :
                                (xx == 3'd3 || yy == 3'd3) ? 2'd2 : 2'd1;
                K_TR: edge_px = (xx > 3'd4 || yy < 3'd3 || (xx == 3'd4 && yy == 3'd3)) ? 2'd0 :
                                (xx == 3'd4 || yy == 3'd3) ? 2'd2 : 2'd1;
                K_BL: edge_px = (xx < 3'd3 || yy > 3'd4 || (xx == 3'd3 && yy == 3'd4)) ? 2'd0 :
                                (xx == 3'd3 || yy == 3'd4) ? 2'd2 : 2'd1;
                K_BR: edge_px = (xx > 3'd4 || yy > 3'd4 || (xx == 3'd4 && yy == 3'd4)) ? 2'd0 :
                                (xx == 3'd4 || yy == 3'd4) ? 2'd2 : 2'd1;
                K_TAIL: begin             // flecha hacia la izquierda: punta en (0, 3)
                    ox = (yy <= 3'd3) ? (3'd3 - yy) : (yy >= 3'd6) ? 3'd3 : (yy - 3'd3);
                    edge_px = (xx < ox) ? 2'd0 : (xx == ox) ? 2'd2 : 2'd1;
                end
                default: ;
            endcase
        end
    endfunction

    wire [3:0] gn  = q_gl[{px2, 2'b00} +: 4];
    wire [1:0] ep  = edge_px(kind2, px2, py2);
    wire       txt = (kind2 == K_TXT);
    always @(posedge clk) begin
        if (txt) begin
            op  <= 1'b1;
            rgb <= (gn != 4'd0 && rv2) ? INK : PAPER;
        end else begin
            op  <= (kind2 != K_NONE) && (ep != 2'd0);
            rgb <= (ep == 2'd2) ? EDGE : PAPER;
        end
    end
endmodule
`default_nettype wire
