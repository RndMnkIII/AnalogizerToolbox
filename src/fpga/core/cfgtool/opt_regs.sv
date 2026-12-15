//------------------------------------------------------------------------------
// opt_regs.sv - Ajustes del menu de la Pocket (dist/.../interact.json)
//
//  El valor bueno vive aqui, en clk_74a.  La Pocket lo escribe (al arrancar, con
//  lo que tenia guardado, y desde su menu) y lo lee mientras el menu esta
//  abierto; los cambios hechos con los botones llegan desde clk_vid con req_tgl.
//  No se pone a cero con el reset del core: la Pocket escribe los valores antes
//  de soltarlo.
//
//    0x20000000 TV       0 auto (50 Hz si el video es Y/C PAL), 1 60 Hz, 2 50 Hz
//    0x20000004 STD      prueba GunCon: 0 como la tele, 1 NTSC, 2 PAL
//    0x20000008 SYNC     puerto link: 0 HS xnor VS, 1 compuesto
//    0x2000000C VS_NTSC  lineas de adelanto del vertical, 0..12 (9)
//    0x20000010 VS_PAL   idem, 0..12 (0)
//    0x20000014 CAL_X    calibracion, -128..128 pixeles
//    0x20000018 CAL_Y    idem
//    0x2000001C LIGHT    gris del fondo de la prueba, 64..255 (204)
//    0x20000020 RESET    escribir 1: ajustes de la pistola de fabrica (TV no)
//    0x20000028 HELP     asistente Jr.: 0 encendido, 1 apagado (0). Va al reves a proposito:
//                        si la Pocket escribe un 0 por no tener el ajuste guardado (de una version
//                        anterior, por ejemplo), el asistente queda encendido
//    0x2000002C HLANG    idioma del asistente: 0 ingles, 1 espanol (0)
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module opt_regs (
    input  wire        clk_74a,
    input  wire [31:0] bridge_addr,
    input  wire        bridge_wr,
    input  wire [31:0] bridge_wr_data,
    output reg  [31:0] rd_data,

    // dominio clk_vid: peticiones del menu en pantalla y copia de los ajustes
    input  wire        clk_vid,
    input  wire        req_tgl,        // cambia: req_idx y req_data son validos
    input  wire [3:0]  req_idx,        // OPT_* de ui_pkg
    input  wire [31:0] req_data,       // OPT_CAL: {7'b0, y, 7'b0, x}
    output reg  [1:0]  tv,
    output reg  [1:0]  std,
    output reg         sync_comp,
    output reg  [3:0]  vs_ntsc,
    output reg  [3:0]  vs_pal,
    output reg  signed [8:0] cal_x,
    output reg  signed [8:0] cal_y,
    output reg  [7:0]  light,
    output reg         help_on,        // asistente Jr. (por defecto, encendido)
    output reg         help_lang       // 0 ingles, 1 espanol
);
    import ui_pkg::*;

    localparam [3:0] VS_NTSC_DEF = 4'd9, VS_PAL_DEF = 4'd0, VS_MAX = 4'd12;
    localparam [7:0] LIGHT_DEF = 8'd204, LIGHT_MIN = 8'd64;

    reg [1:0] r_tv = 2'd0, r_std = 2'd0;
    reg       r_sync = 1'b0;
    reg [3:0] r_vsn = VS_NTSC_DEF, r_vsp = VS_PAL_DEF;
    reg signed [8:0] r_calx = 9'sd0, r_caly = 9'sd0;
    reg [7:0] r_light = LIGHT_DEF;
    reg       r_hoff = 1'b0, r_hlang = 1'b0;

    function automatic [1:0] to3(input [31:0] v);             // 0..2
        to3 = (v > 32'd2) ? 2'd2 : v[1:0];
    endfunction
    function automatic [3:0] to_vs(input [31:0] v);
        to_vs = (v > {28'd0, VS_MAX}) ? VS_MAX : v[3:0];
    endfunction
    function automatic signed [8:0] to_cal(input signed [31:0] v);
        to_cal = (v > 32'sd128) ? 9'sd128 : (v < -32'sd128) ? -9'sd128 : v[8:0];
    endfunction
    function automatic [7:0] to_light(input [31:0] v);
        to_light = (v > 32'd255) ? 8'd255 : (v < {24'd0, LIGHT_MIN}) ? LIGHT_MIN : v[7:0];
    endfunction

    //------------------------------------------------- un solo puerto de escritura
    reg [2:0]  tgl_s = 3'd0;
    reg        pend = 1'b0;
    reg [3:0]  p_idx = 4'd0;
    reg [31:0] p_data = 32'd0;
    wire       req_edge = tgl_s[2] ^ tgl_s[1];

    wire        hit   = (bridge_addr[31:8] == 24'h200000) && (bridge_addr[7:6] == 2'b00) &&
                        (bridge_addr[1:0] == 2'b00);
    wire        br_we = bridge_wr && hit;
    wire        we    = br_we || pend;                 // la Pocket va primero
    wire [3:0]  wi    = br_we ? bridge_addr[5:2] : p_idx;
    wire [31:0] wd    = br_we ? bridge_wr_data : p_data;

    always @(posedge clk_74a) begin
        tgl_s <= {tgl_s[1:0], req_tgl};
        if (pend && !br_we) pend <= 1'b0;
        if (req_edge) begin pend <= 1'b1; p_idx <= req_idx; p_data <= req_data; end

        if (we) begin
            case (wi)
                OPT_TV:      r_tv    <= to3(wd);
                OPT_STD:     r_std   <= to3(wd);
                OPT_SYNC:    r_sync  <= (wd != 32'd0);
                OPT_VS_NTSC: r_vsn   <= to_vs(wd);
                OPT_VS_PAL:  r_vsp   <= to_vs(wd);
                OPT_CAL_X:   r_calx  <= to_cal(wd);
                OPT_CAL_Y:   r_caly  <= to_cal(wd);
                OPT_LIGHT:   r_light <= to_light(wd);
                OPT_HELP:    r_hoff  <= (wd != 32'd0);
                OPT_HLANG:   r_hlang <= (wd != 32'd0);
                OPT_RESET:   if (wd != 32'd0) begin
                    r_std <= 2'd0; r_sync <= 1'b0; r_vsn <= VS_NTSC_DEF; r_vsp <= VS_PAL_DEF;
                    r_calx <= 9'sd0; r_caly <= 9'sd0; r_light <= LIGHT_DEF;
                end
                OPT_CAL: if (!br_we) begin             // solo desde el core
                    r_calx <= $signed(wd[8:0]); r_caly <= $signed(wd[24:16]);
                end
                default: ;
            endcase
        end
    end

    //------------------------------------------------------- lectura de la Pocket
    always @(*) begin
        rd_data = 32'd0;
        if (hit) case (bridge_addr[5:2])
            OPT_TV:      rd_data = {30'd0, r_tv};
            OPT_STD:     rd_data = {30'd0, r_std};
            OPT_SYNC:    rd_data = {31'd0, r_sync};
            OPT_VS_NTSC: rd_data = {28'd0, r_vsn};
            OPT_VS_PAL:  rd_data = {28'd0, r_vsp};
            OPT_CAL_X:   rd_data = {{23{r_calx[8]}}, r_calx};
            OPT_CAL_Y:   rd_data = {{23{r_caly[8]}}, r_caly};
            OPT_LIGHT:   rd_data = {24'd0, r_light};
            OPT_HELP:    rd_data = {31'd0, r_hoff};
            OPT_HLANG:   rd_data = {31'd0, r_hlang};
            default:     rd_data = 32'd0;
        endcase
    end

    //------------------------------------------------------------- copia a clk_vid
    // los ajustes cambian muy de tarde en tarde: se aceptan cuando dos muestras
    // seguidas coinciden, asi no se ve nunca un valor a medias
    wire [40:0] bus = {r_tv, r_std, r_sync, r_vsn, r_vsp, r_calx, r_caly, r_light, r_hoff, r_hlang};
    reg  [40:0] s1 = 41'd0, s2 = 41'd0, s3 = 41'd0;
    reg         help_off = 1'b0;
    reg  [2:0]  age = 3'd0;            // no copiar antes de tener muestras de verdad

    initial begin
        tv = 2'd0; std = 2'd0; sync_comp = 1'b0; vs_ntsc = VS_NTSC_DEF;
        vs_pal = VS_PAL_DEF; cal_x = 9'sd0; cal_y = 9'sd0; light = LIGHT_DEF;
        help_on = 1'b1; help_lang = 1'b0;
    end

    always @(posedge clk_vid) begin
        s1 <= bus; s2 <= s1; s3 <= s2;
        if (age != 3'd4) age <= age + 3'd1;
        else if (s2 == s3) begin
            {tv, std, sync_comp, vs_ntsc, vs_pal, cal_x, cal_y, light, help_off, help_lang} <= s3;
            help_on <= ~s3[1];
        end
    end
endmodule
`default_nettype wire
