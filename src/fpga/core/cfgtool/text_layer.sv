//------------------------------------------------------------------------------
// text_layer.sv
// Capa de texto tipo mosaico 8x8, glyphs 4bpp con paleta propia por celda.
//
//   Rejilla        : 40 col x 30 fil  = 1200 celdas  (320x240 / 8)
//   Text RAM        : 1200 x 16b  {4'b0, pal[3:0], char[7:0]}  (dual-clock)
//   Char ROM (4bpp) : 256 char x 8 filas x (8px*4b = 32b)      (init hex)
//   Paleta          : 16 pal x 16 colores x 18b (R6 G6 B6)     (init hex, ROM)
//
// Pipeline de 3 etapas (latencia L=3), con las senales de sincronismo y la
// posicion propagadas en paralelo para salir perfectamente alineadas:
//   t   : direccion Text RAM     = row*COLS + col
//   t+1 : {char,pal} valido      -> direccion Char ROM = {char, py}
//   t+2 : fila glyph valida      -> nibble = fila[sub*4 +:4]; dir Paleta={pal,nibble}
//   t+3 : color 18b valido en rgb_out, junto a de/hs/vs/... _out
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module text_layer #(
    parameter int COLS          = 40,
    parameter int ROWS          = 30,
    parameter     CHARROM_FILE  = "char_rom.hex",
    parameter     PALETTE_FILE  = "palette.hex",
    parameter     TEXTRAM_FILE  = "textram.hex"
)(
    input  wire        clk,          // 6 MHz video clock (lectura)
    // temporizacion de entrada (dominio video)
    input  wire [8:0]  hpos,
    input  wire [7:0]  vpos,
    input  wire        de_in,
    input  wire        hs_in,
    input  wire        vs_in,
    input  wire        hblank_in,
    input  wire        vblank_in,
    // puerto de escritura Text RAM (dominio CPU/bridge, reloj independiente)
    input  wire        wr_clk,
    input  wire        wr_en,
    input  wire [10:0] wr_addr,      // 0..COLS*ROWS-1
    input  wire [15:0] wr_data,
    // salidas alineadas (dominio video, t+3)
    output reg  [8:0]  hpos_out,
    output reg  [7:0]  vpos_out,
    output reg         de_out,
    output reg         hs_out,
    output reg         vs_out,
    output reg         hblank_out,
    output reg         vblank_out,
    output reg  [17:0] rgb_out       // {R6,G6,B6}
);
    localparam int NCELLS = COLS*ROWS;

    // ------------------------------------------------------------------ memorias
    (* ramstyle = "M10K" *) reg [15:0] textram [0:NCELLS-1];
    (* romstyle = "M10K" *) reg [31:0] charrom [0:256*8-1];
    (* romstyle = "M10K" *) reg [17:0] palette [0:16*16-1];

    initial begin
        $readmemh(TEXTRAM_FILE, textram);
        $readmemh(CHARROM_FILE, charrom);
        $readmemh(PALETTE_FILE, palette);
    end

    // escritura Text RAM (dominio wr_clk)
    always @(posedge wr_clk)
        if (wr_en) textram[wr_addr] <= wr_data;

    // ------------------------------------------------------------- direccionado
    wire [5:0] col = hpos[8:3];        // 0..39
    wire [4:0] row = vpos[7:3];        // 0..29
    wire [2:0] sub = hpos[2:0];        // pixel dentro de celda (0=izq)
    wire [2:0] py  = vpos[2:0];        // fila dentro de celda
    wire [10:0] text_addr = row*COLS + col;

    // --------------------------------------------------- etapa 0->1 : Text RAM
    reg  [15:0] q_text;
    reg  [2:0]  sub_s1, py_s1;
    reg         de_s1, hs_s1, vs_s1, hb_s1, vb_s1;
    reg  [8:0]  hpos_s1; reg [7:0] vpos_s1;

    always @(posedge clk) begin
        q_text  <= textram[text_addr];
        sub_s1  <= sub;  py_s1 <= py;
        de_s1   <= de_in; hs_s1 <= hs_in; vs_s1 <= vs_in;
        hb_s1   <= hblank_in; vb_s1 <= vblank_in;
        hpos_s1 <= hpos; vpos_s1 <= vpos;
    end

    wire [7:0] char_s1 = q_text[7:0];
    wire [3:0] pal_s1  = q_text[11:8];
    wire [10:0] char_addr = {char_s1, py_s1};

    // --------------------------------------------------- etapa 1->2 : Char ROM
    reg  [31:0] q_char;
    reg  [3:0]  pal_s2;
    reg  [2:0]  sub_s2;
    reg         de_s2, hs_s2, vs_s2, hb_s2, vb_s2;
    reg  [8:0]  hpos_s2; reg [7:0] vpos_s2;

    always @(posedge clk) begin
        q_char  <= charrom[char_addr];
        pal_s2  <= pal_s1;
        sub_s2  <= sub_s1;
        de_s2   <= de_s1; hs_s2 <= hs_s1; vs_s2 <= vs_s1;
        hb_s2   <= hb_s1; vb_s2 <= vb_s1;
        hpos_s2 <= hpos_s1; vpos_s2 <= vpos_s1;
    end

    // nibble (indice de color 4bpp) del pixel actual
    wire [3:0] nib = q_char[{sub_s2, 2'b00} +: 4];
    wire [7:0] pal_addr = {pal_s2, nib};

    // --------------------------------------------------- etapa 2->3 : Paleta
    always @(posedge clk) begin
        rgb_out    <= palette[pal_addr];
        de_out     <= de_s2; hs_out <= hs_s2; vs_out <= vs_s2;
        hblank_out <= hb_s2; vblank_out <= vb_s2;
        hpos_out   <= hpos_s2; vpos_out <= vpos_s2;
    end
endmodule
`default_nettype wire
