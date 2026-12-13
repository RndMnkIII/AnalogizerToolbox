//------------------------------------------------------------------------------
// video_timing.sv - Temporizacion de video de Analogizer Toolbox (6 MHz, 1 px/ciclo)
//
//  mode  nombre      lineas   H total  Fh         Fv
//   0    CORE 240p   262      382      15,71 kHz  59,95 Hz  (la del menu)
//   1    NTSC 240p   262      381      15,75 kHz  60,11 Hz
//   2    NTSC 480i   525 (i)  381      15,75 kHz  59,99 Hz
//   3    PAL  288p   312      384      15,63 kHz  50,08 Hz
//   4    PAL  576i   625 (i)  384      15,63 kHz  50,00 Hz
//
//  Los modos 1..4 generan sincronismo compuesto normalizado (pulsos de
//  igualacion, dientes de sierra en el vertical y, en entrelazado, medio
//  renglon entre campos). Se cuenta en medios renglones ('hl').
//  La interfaz son siempre 320x240: en PAL queda centrada en las 288 lineas.
//  El modo nuevo se aplica al empezar un cuadro.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module video_timing (
    input  wire        clk,
    input  wire        reset,
    input  wire [2:0]  mode,
    // lineas que se adelanta la imagen respecto al sincronismo vertical (0..12);
    // lo usa la prueba de la GunCon.  Se aplica al empezar un cuadro.
    input  wire [3:0]  vs_dly,

    // interfaz (Pocket / Dock y capa de texto)
    output reg  [8:0]  ui_x,         // 0..319
    output reg  [7:0]  ui_y,         // 0..239
    output reg         ui_de,
    output reg         hsync,        // nivel, activo alto
    output reg         vs_apf,       // nivel, en la linea anterior a la ventana

    // salida analogica
    output reg         vsync,        // nivel, activo alto
    output reg         hblank,
    output reg         vblank,
    output reg         cs_ext,       // 1 = usar 'csync' en vez de HS xnor VS
    output reg         csync,        // activo bajo
    output reg         vs_line,      // vertical de 3 lineas enteras (para HS xnor VS)
    output reg  [8:0]  ax,           // columna 0..383
    output reg  [8:0]  al,           // linea visible del campo
    output reg  [9:0]  ay,           // linea del cuadro (par/impar en entrelazado)
    output reg         ilace,
    output reg         pal625,       // 288 lineas visibles
    output reg  [8:0]  x_first,
    output reg  [8:0]  x_last
);
    reg [2:0]  m = 3'd0;
    reg [3:0]  dly = 4'd0;
    reg [8:0]  hcnt = 9'd328;
    reg [10:0] hl = 11'd0;           // medio renglon dentro del cuadro
    reg [10:0] line_hl_r = 11'd0;    // medio renglon en que empezo la linea

    //------------------------------------------------------------ parametros
    wire is_pal  = (m == 3'd3) || (m == 3'd4);
    wire is_ilc  = (m == 3'd2) || (m == 3'd4);

    wire [8:0]  h_total = (m == 3'd0) ? 9'd382 : is_pal ? 9'd384 : 9'd381;
    wire [8:0]  h_ss    = (m == 3'd0) ? 9'd328 : is_pal ? 9'd326 : 9'd327;
    wire [8:0]  h_half  = {1'b0, h_total[8:1]};
    wire [10:0] field_h = (m == 3'd2) ? 11'd525 : (m == 3'd3) ? 11'd624 :
                          (m == 3'd4) ? 11'd625 : 11'd524;
    wire [10:0] frame_h = is_ilc ? {field_h[9:0], 1'b0} : field_h;
    wire [10:0] neq     = (m == 3'd0) ? 11'd0 : is_pal ? 11'd5 : 11'd6;
    wire [10:0] act0    = (m == 3'd0) ? 11'd4 :
                          (is_pal ? 11'd48 : 11'd42) - {6'd0, dly, 1'b0};
    wire [8:0]  n_lines = is_pal ? 9'd288 : 9'd240;
    wire [8:0]  ui_off  = is_pal ? 9'd24 : 9'd0;

    // posicion dentro del renglon, contada desde el flanco de sincronismo
    wire [8:0] lp = (hcnt >= h_ss) ? hcnt - h_ss : hcnt + (h_total - h_ss);
    wire       line_end  = (lp == h_total - 9'd1);
    wire       half_end  = (lp == h_half - 9'd1) || line_end;
    wire       frame_end = line_end && (hl == frame_h - 11'd1);

    wire [8:0] next_ss = (mode == 3'd0) ? 9'd328 :
                         (mode == 3'd3 || mode == 3'd4) ? 9'd326 : 9'd327;

    always @(posedge clk) begin
        if (reset) begin
            m <= 3'd0; dly <= 4'd0; hcnt <= 9'd328; hl <= 11'd0; line_hl_r <= 11'd0;
        end else begin
            if (lp == 9'd0) line_hl_r <= hl;
            if (frame_end) begin
                m    <= (mode <= 3'd4) ? mode : 3'd0;
                dly  <= (vs_dly <= 4'd12) ? vs_dly : 4'd12;
                hl   <= 11'd0;
                hcnt <= (mode <= 3'd4) ? next_ss : 9'd328;
            end else begin
                if (half_end) hl <= hl + 11'd1;
                hcnt <= (hcnt == h_total - 9'd1) ? 9'd0 : hcnt + 9'd1;
            end
        end
    end

    //------------------------------------------------------------- vertical
    wire [10:0] line_hl = (lp == 9'd0) ? hl : line_hl_r;
    wire        field   = is_ilc && (line_hl >= field_h);    // 1 = campo inferior
    wire [10:0] fh      = field ? line_hl - field_h : line_hl;
    wire [10:0] a0f     = act0 + {10'd0, field};
    wire [10:0] rel     = fh - a0f;
    wire        vact    = (fh >= a0f) && (rel < {1'b0, n_lines, 1'b0});
    wire [8:0]  line    = rel[9:1];
    wire        in_ui   = vact && (line >= ui_off) && (line < ui_off + 9'd240);
    wire [8:0]  ui_line = line - ui_off;

    // Pulso de VS hacia la Pocket: un renglon antes de la ventana y siempre
    // dentro del mismo cuadro, asi cada bloque de 240 lineas lleva un solo VS
    // tambien al cambiar de modo. Se cuenta en medios renglones para que en
    // entrelazado el periodo entre campos sea constante (262,5 o 312,5 lineas).
    wire [10:0] vs_hl = act0 + {1'b0, ui_off, 1'b0} - 11'd2;

    //--------------------------------------------------- sincronismo compuesto
    wire        cur_field = is_ilc && (hl >= field_h);
    wire [10:0] fhh  = cur_field ? hl - field_h : hl;        // dentro del campo
    wire        second = (lp >= h_half);
    wire [8:0]  lp2  = second ? lp - h_half : lp;
    wire [8:0]  hlen = second ? h_total - h_half : h_half;
    wire        v_eq    = (fhh < neq) || ((fhh >= (neq << 1)) && (fhh < (neq << 1) + neq));
    wire        v_broad = (fhh >= neq) && (fhh < (neq << 1));
    wire        sync_low = v_eq    ? (lp2 < 9'd14) :
                           v_broad ? (lp2 < hlen - 9'd28) : (lp < 9'd28);

    wire [8:0] x0 = (m == 3'd0) ? 9'd0 : is_pal ? 9'd4 : 9'd2;
    wire [8:0] x1 = (m == 3'd0) ? 9'd319 : is_pal ? 9'd315 : 9'd317;

    // salidas registradas (1 ciclo), coherentes entre si
    always @(posedge clk) begin
        ui_de   <= (hcnt < 9'd320) && in_ui;
        ui_x    <= (hcnt < 9'd320) ? hcnt : 9'd0;
        ui_y    <= in_ui ? ui_line[7:0] : 8'd0;
        hsync   <= (lp < 9'd28);
        vs_apf  <= (fhh == vs_hl) && (lp2 >= 9'd100) && (lp2 < 9'd120);
        vsync   <= (m == 3'd0) ? ((fh[10:1] >= 10'd245) && (fh[10:1] < 10'd248)) : v_broad;
        hblank  <= !((hcnt >= x0) && (hcnt <= x1));
        vblank  <= !vact;
        cs_ext  <= (m != 3'd0);
        csync   <= ~sync_low;
        vs_line <= (fhh >= 11'd6) && (fhh < 11'd12);
        ax      <= hcnt;
        al      <= vact ? line : 9'd0;
        ay      <= vact ? (is_ilc ? {line, field} : {1'b0, line}) : 10'd0;
        ilace   <= is_ilc;
        pal625  <= is_pal;
        x_first <= x0;
        x_last  <= x1;
    end
endmodule
`default_nettype wire
