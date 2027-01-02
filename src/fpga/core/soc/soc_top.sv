//------------------------------------------------------------------------------
// soc_top.sv - Toolbox 2 (prototipo): la maquina.
//
//   CPU   VexRiscv RV32IM, cache de instrucciones de 2 KB, 48 MHz
//   RAM   128 KB para programa, datos y muestras
//   Video capa de texto 40x30 de Toolbox 1.x (text_layer) y sus tiempos
//   Audio YM2151 (jt51) + 8 voces PCM (pcm8)
//
// Mapa de memoria (palabras de 32 bits):
//   0000_0000  RAM
//   1000_0000  texto: una palabra por celda, {paleta[11:8], caracter[7:0]}; solo escritura
//   2000_0000  R  botones del mando 1 (formato de la Pocket)
//   2000_0004  R  cuadros desde el arranque
//   2000_0008  R  microsegundos
//   2000_000C  RW volumen {PCM[15:8], FM[7:0]}
//   2000_0010  W  YM2151: registro      2000_0014  W dato  R estado ([7] ocupado)
//   2000_0018  R  voces PCM sonando
//   2000_0080  W  pcm8: 8 voces x 4 registros
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps
module soc_top #(
    parameter FW0 = "core/soc/data/fw0.hex", FW1 = "core/soc/data/fw1.hex",
              FW2 = "core/soc/data/fw2.hex", FW3 = "core/soc/data/fw3.hex",
    parameter CHARROM_FILE = "core/cfgtool/data/charrom.hex",
    parameter PALETTE_FILE = "core/cfgtool/data/palette.hex",
    parameter TEXTRAM_FILE = "core/cfgtool/data/textram_init.hex"
)(
    input  wire        clk48, rst48,
    input  wire        clk_vid, rst_vid,
    input  wire [15:0] keys,                 // clk_vid
    input  wire        aud_tick,             // clk48, un pulso por muestra de 48 kHz
    output reg  signed [15:0] aud_l, aud_r,
    // como ui_top
    output reg  [23:0] rgb,
    output reg         de, hs, vs,
    output reg  [23:0] an_rgb,
    output reg         an_hs, an_vs, an_hblank, an_vblank, an_cs_ext, an_csync
);
    //---------------------------------------------------------------------- CPU
    // 340 us de reset: el YM2151 guarda su estado en registros de desplazamiento de 32 pasos
    // que solo avanzan con su reloj, y hay que vaciarlos enteros
    reg [1:0]  rst_s = 2'b11;
    reg [14:0] rst_cnt = 15'd0;
    always @(posedge clk48) begin
        rst_s <= {rst_s[0], rst48};
        if (rst_s[1]) rst_cnt <= 15'd0;
        else if (!rst_cnt[14]) rst_cnt <= rst_cnt + 15'd1;
    end
    wire rst = !rst_cnt[14];

    wire        ic, is, dc, ds, dwe;
    wire [29:0] ia, da;
    wire [31:0] iq, dd, ram_q;
    wire [3:0]  dsel;
    reg         iack = 1'b0, dack = 1'b0;
    reg  [31:0] io_q = 32'd0;
    reg         d_ram = 1'b0;
    VexRiscv u_cpu (
        .externalResetVector(32'd0), .timerInterrupt(1'b0), .softwareInterrupt(1'b0), .externalInterruptArray(32'd0),
        .iBusWishbone_CYC(ic), .iBusWishbone_STB(is), .iBusWishbone_ACK(iack), .iBusWishbone_WE(), .iBusWishbone_ADR(ia),
        .iBusWishbone_DAT_MISO(iq), .iBusWishbone_DAT_MOSI(), .iBusWishbone_SEL(), .iBusWishbone_ERR(1'b0),
        .iBusWishbone_CTI(), .iBusWishbone_BTE(),
        .dBusWishbone_CYC(dc), .dBusWishbone_STB(ds), .dBusWishbone_ACK(dack), .dBusWishbone_WE(dwe), .dBusWishbone_ADR(da),
        .dBusWishbone_DAT_MISO(d_ram ? ram_q : io_q), .dBusWishbone_DAT_MOSI(dd), .dBusWishbone_SEL(dsel),
        .dBusWishbone_ERR(1'b0), .dBusWishbone_CTI(), .dBusWishbone_BTE(),
        .clk(clk48), .reset(rst)
    );

    //---------------------------------------------------------------------- RAM
    // puerto A: el PCM pasa delante de las instrucciones (como mucho 8 bytes por muestra)
    wire        p_req;
    wire [16:0] p_addr;
    reg         p_ack = 1'b0;
    reg  [1:0]  p_lane = 2'd0;
    wire        p_go = p_req && !p_ack;
    wire        d_go = dc && ds && !dack;
    wire [3:0]  region = da[29:26];
    wire        d_wr = d_go && dwe;
    soc_ram #(.FILE0(FW0), .FILE1(FW1), .FILE2(FW2), .FILE3(FW3)) u_ram (
        .clk(clk48), .a_addr(p_go ? p_addr[16:2] : ia[14:0]), .a_q(iq),
        .b_addr(da[14:0]), .b_we((d_wr && region == 4'd0) ? dsel : 4'd0), .b_d(dd), .b_q(ram_q)
    );
    always @(posedge clk48) begin
        p_ack  <= p_go;
        p_lane <= p_addr[1:0];
        iack   <= ic && is && !iack && !p_go && !rst;
        dack   <= d_go && !rst;
        d_ram  <= region == 4'd0;
    end

    //---------------------------------------------------------------------- E/S
    reg [15:0] k1 = 16'd0, k2 = 16'd0;
    reg [2:0]  vb_s = 3'd0;
    reg [31:0] frames = 32'd0, usec = 32'd0;
    reg [5:0]  usdiv = 6'd0;
    reg [15:0] vol = 16'hC0C0;
    wire       t_vb;
    wire       io_wr  = d_wr && region == 4'd2;
    wire       pcm_wr = io_wr && da[5];
    wire [7:0] fm_dout, p_busy;
    reg        fm_pend = 1'b0;
    always @(posedge clk48) begin
        k1 <= keys; k2 <= k1;
        vb_s <= {vb_s[1:0], t_vb};
        if (vb_s[1] && !vb_s[2]) frames <= frames + 32'd1;
        usdiv <= usdiv == 6'd47 ? 6'd0 : usdiv + 6'd1;
        if (usdiv == 6'd47) usec <= usec + 32'd1;
        if (io_wr && da[5:0] == 6'd3) vol <= dd[15:0];
        case (da[2:0])
            3'd0: io_q <= {16'd0, k2};
            3'd1: io_q <= frames;
            3'd2: io_q <= usec;
            3'd3: io_q <= {16'd0, vol};
            3'd5: io_q <= {24'd0, fm_dout[7] | fm_pend, fm_dout[6:0]};
            3'd6: io_q <= {24'd0, p_busy};
            default: io_q <= 32'd0;
        endcase
        if (rst) begin frames <= 32'd0; usec <= 32'd0; end
    end

    //-------------------------------------------------------------------- audio
    // 3,579545 MHz a partir de 48 MHz; cen_p1 es uno de cada dos
    reg [16:0] fm_acc = 17'd0;               // no para durante el reset
    reg        fm_cen = 1'b0, fm_cen2 = 1'b0, fm_ph = 1'b0;
    always @(posedge clk48) begin
        fm_cen <= 1'b0; fm_cen2 <= 1'b0;
        if (fm_acc + 17'd7159 >= 17'd96000) begin            // 3,5795 / 48 = 7159 / 96000
            fm_acc <= fm_acc + 17'd7159 - 17'd96000;
            fm_cen <= 1'b1; fm_cen2 <= fm_ph; fm_ph <= ~fm_ph;
        end else fm_acc <= fm_acc + 17'd7159;
    end
    wire signed [15:0] fm_l, fm_r, pcm_l, pcm_r;
    // jt51 solo marca 'ocupado' si la escritura coincide con cen_p1: se mantiene hasta entonces
    reg       fm_a0 = 1'b0;
    reg [7:0] fm_d = 8'd0;
    always @(posedge clk48) begin
        if (fm_cen2) fm_pend <= 1'b0;
        if (io_wr && da[5:1] == 5'd2) begin fm_pend <= 1'b1; fm_a0 <= da[0]; fm_d <= dd[7:0]; end
        if (rst) fm_pend <= 1'b0;
    end
    jt51 u_fm (
        .rst(rst), .clk(clk48), .cen(fm_cen), .cen_p1(fm_cen2), .cs_n(~fm_pend), .wr_n(~fm_pend), .a0(fm_a0),
        .din(fm_d), .dout(fm_dout), .ct1(), .ct2(), .irq_n(), .sample(), .left(), .right(), .xleft(fm_l), .xright(fm_r)
    );
    pcm8 u_pcm (
        .clk(clk48), .rst(rst), .tick(aud_tick), .wr(pcm_wr), .wr_addr(da[4:0]), .wr_data(dd), .busy(p_busy),
        .mem_req(p_req), .mem_addr(p_addr), .mem_ack(p_ack), .mem_data(iq[{p_lane, 3'b000} +: 8]), .left(pcm_l), .right(pcm_r)
    );
    // mezcla con una multiplicadora: FM izq, FM der, PCM izq, PCM der
    reg [2:0] mx = 3'd0;
    reg signed [25:0] ml, mr;
    reg signed [24:0] mp;
    wire signed [15:0] ms = mx == 3'd0 ? fm_l : mx == 3'd1 ? fm_r : mx == 3'd2 ? pcm_l : pcm_r;
    wire signed [8:0]  mv = $signed({1'b0, mx[1] ? vol[15:8] : vol[7:0]});
    function automatic signed [15:0] sat(input signed [25:0] x);
        sat = x > 26'sd8388607 ? 16'sh7FFF : x < -26'sd8388608 ? 16'sh8000 : x[23:8];
    endfunction
    always @(posedge clk48) begin
        mp <= ms * mv;
        if (aud_tick) begin mx <= 3'd0; ml <= 26'sd0; mr <= 26'sd0; end
        else if (mx != 3'd6) mx <= mx + 3'd1;
        case (mx)
            3'd1: ml <= 26'(mp);
            3'd2: mr <= 26'(mp);
            3'd3: ml <= ml + 26'(mp);
            3'd4: mr <= mr + 26'(mp);
            3'd5: begin aud_l <= sat(ml); aud_r <= sat(mr); end
            default: ;
        endcase
        if (rst) begin aud_l <= 16'sd0; aud_r <= 16'sd0; end
    end

    //-------------------------------------------------------------------- video
    wire [8:0] ui_x;
    wire [7:0] ui_y;
    wire       t_de, t_hs, t_vsa, t_vs, t_hb, t_cse, t_cs;
    video_timing u_timing (
        .clk(clk_vid), .reset(rst_vid), .mode(3'd0), .vs_dly(4'd0), .vs_line(), .ui_x(ui_x), .ui_y(ui_y), .ui_de(t_de),
        .hsync(t_hs), .vs_apf(t_vsa), .vsync(t_vs), .hblank(t_hb), .vblank(t_vb), .cs_ext(t_cse), .csync(t_cs),
        .ax(), .al(), .ay(), .ilace(), .pal625(), .x_first(), .x_last()
    );
    wire        x_de, x_hs, x_vs;
    wire [17:0] x;
    text_layer #(.CHARROM_FILE(CHARROM_FILE), .PALETTE_FILE(PALETTE_FILE), .TEXTRAM_FILE(TEXTRAM_FILE)) u_text (
        .clk(clk_vid), .hpos(ui_x), .vpos(ui_y), .de_in(t_de), .hs_in(t_hs), .vs_in(t_vsa), .hblank_in(1'b0), .vblank_in(1'b0),
        .wr_clk(clk48), .wr_en(d_wr && region == 4'd1), .wr_addr(da[10:0]), .wr_data(dd[15:0]),
        .hpos_out(), .vpos_out(), .de_out(x_de), .hs_out(x_hs), .vs_out(x_vs), .hblank_out(), .vblank_out(), .rgb_out(x)
    );
    reg [4:0] d1, d2, d3;                    // lo que tarda la capa de texto
    wire [23:0] pix = {x[17:12], x[17:16], x[11:6], x[11:10], x[5:0], x[5:4]};
    always @(posedge clk_vid) begin
        d1 <= {t_vs, t_hb, t_vb, t_cse, t_cs}; d2 <= d1; d3 <= d2;
        rgb <= x_de ? pix : 24'd0; de <= x_de; hs <= x_hs; vs <= x_vs;
        an_rgb <= (!d3[3] && !d3[2]) ? pix : 24'd0;
        an_hs <= x_hs;
        {an_vs, an_hblank, an_vblank, an_cs_ext, an_csync} <= d3;
    end
endmodule
`default_nettype wire
