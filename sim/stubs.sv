// Sustitutos SOLO para simulacion (IP de Intel y modulo Analogizer).
`timescale 1ns/1ps
`default_nettype none

module mf_pllbase (
    input  wire refclk, input wire rst,
    output reg  outclk_0, output reg outclk_1, output reg outclk_2,
    output reg  outclk_3, output reg outclk_4, output reg locked
);
    integer n = 0;
    initial begin
        outclk_0 = 0; outclk_1 = 0; outclk_2 = 0; outclk_3 = 0; outclk_4 = 0; locked = 0;
        #500 locked = 1;
    end
    // 48 MHz; el de 6 MHz sale en el mismo paso de tiempo (misma fase, como en el PLL)
    always begin
        #10.417;
        outclk_3 = ~outclk_3;
        if (outclk_3) begin
            n = n + 1;
            if (n % 4 == 0) outclk_0 = ~outclk_0;
        end
    end
    always @(outclk_0) outclk_1 <= #41.667 outclk_0;
endmodule

module mf_datatable (
    input  wire [9:0]  address_a, input wire [9:0] address_b,
    input  wire        clock_a, input wire clock_b,
    input  wire [31:0] data_a, input wire [31:0] data_b,
    input  wire        wren_a, input wire wren_b,
    output reg  [31:0] q_a, output reg [31:0] q_b
);
    reg [31:0] m [0:1023];
    always @(posedge clock_a) begin if (wren_a) m[address_a] <= data_a; q_a <= m[address_a]; end
    always @(posedge clock_b) begin if (wren_b) m[address_b] <= data_b; q_b <= m[address_b]; end
endmodule

// El wrapper openFPGA_Pocket_Analogizer es el REAL (asi se prueban sus pines);
// lo que se sustituye es lo que lleva dentro. Este SNAC entrega los botones que
// le ponga el banco de pruebas y mueve los pines como el real en conf. A.
module openFPGA_Pocket_Analogizer_SNAC #(parameter MASTER_CLK_FREQ=50_000_000)
(
    input wire i_clk, //Core Master Freq.
    input wire i_rst, //Core general reset
    input wire conf_AB, //0 conf. A(default), 1 conf. B (see graph above)
    input wire [4:0] game_cont_type, //0-15 Conf. A, 16-31 Conf. B
    //input wire [2:0] game_cont_sample_rate, //0 compatibility mode (slowest), 1 normal mode, 2 fast mode, 3 superfast mode
        //PSX rumble interface joy1, joy2
    input [1:0] i_VIB_SW1,  //  Vibration SW  VIB_SW[0] Small Moter OFF 0:ON  1:
                                //VIB_SW[1] Bic Moter   OFF 0:ON  1(Dualshook Only)
	input [7:0] i_VIB_DAT1,  //  Vibration(Bic Moter)Data   8'H00-8'HFF (Dualshook Only)
    input [1:0] i_VIB_SW2,
	input [7:0] i_VIB_DAT2,  
    output wire [15:0] p1_btn_state,
    output wire [31:0] p1_joy_state,
    output wire [15:0] p2_btn_state,
    output wire [31:0] p2_joy_state,
    output wire [15:0] p3_btn_state,
    output wire [15:0] p4_btn_state,
    output wire busy,    
    //SNAC Pocket cartridge port interface (see graph above)   
    output wire [7:4] CART_BK0_OUT,
    input  wire [7:4] CART_BK0_IN,
    output wire CART_BK0_DIR, 
    output wire [7:6] CART_BK1_OUT_P76,
    output wire CART_PIN30_OUT,
    input  wire CART_PIN30_IN,
    output wire CART_PIN30_DIR, 
    output wire CART_PIN31_OUT,
    input  wire CART_PIN31_IN,
    output wire CART_PIN31_DIR,
    //debug
    output wire [3:0] DBG_TX,
    output wire o_stb,

    //PS/2 Keyboard interface decoded
    output wire  o_ps2_code_new,
    output wire [7:0] o_ps2_code,

    //PS/2 Mouse interface decoded
    output wire              o_mouse_valid,
    output wire [2:0]        o_mouse_btn,
    output wire signed [8:0] o_mouse_dx,
    output wire signed [8:0] o_mouse_dy,
    output wire signed [4:0] o_mouse_dz,
    output wire              o_mouse_ready,

    //GunCon (el maestro SIO y los pines se prueban en sim/gun)
    input  wire              i_gun_ena,
    input  wire              i_gun_poll_tgl,
    output wire              o_gun_done_tgl,
    output wire              o_gun_ok,
    output wire [7:0]        o_gun_id,
    output wire              o_gun_port,
    output wire [15:0]       o_gun_btn,
    output wire [15:0]       o_gun_x,
    output wire [15:0]       o_gun_y
);
    reg        t_gun_done = 0;
    reg [15:0] t_gun_x = 16'd200, t_gun_y = 16'd100;
    // responde a cada peticion como una GunCon en el puerto 1
    always @(i_gun_poll_tgl) if (i_gun_ena) #2000 t_gun_done = ~t_gun_done;
    assign o_gun_done_tgl = t_gun_done;
    assign o_gun_ok = 1'b1;
    assign o_gun_id = 8'h63;
    assign o_gun_port = 1'b0;
    assign o_gun_btn = 16'hFFFF;
    assign o_gun_x = t_gun_x;
    assign o_gun_y = t_gun_y;
    reg [15:0] t_p1 = 0, t_p2 = 0, t_p3 = 0, t_p4 = 0;
    reg [31:0] t_j1 = 32'h80808080, t_j2 = 32'h80808080;
    reg        t_ps2_new = 0;
    reg [7:0]  t_ps2 = 0;
    reg        t_mouse_ready = 0, t_mouse_valid = 0;
    reg [2:0]  t_mouse_btn = 0;
    reg signed [8:0] t_dx = 0, t_dy = 0;
    reg signed [4:0] t_dz = 0;
    wire ps2 = (game_cont_type >= 5'h0C && game_cont_type <= 5'h0F);
    assign o_mouse_ready = t_mouse_ready & ps2;
    assign o_mouse_valid = t_mouse_valid & ps2;
    assign o_mouse_btn = t_mouse_btn;
    assign o_mouse_dx = t_dx;
    assign o_mouse_dy = t_dy;
    assign o_mouse_dz = t_dz;
    wire on = (game_cont_type != 5'd0);
    assign p1_btn_state = on ? t_p1 : 16'd0;
    assign p2_btn_state = on ? t_p2 : 16'd0;
    assign p3_btn_state = on ? t_p3 : 16'd0;
    assign p4_btn_state = on ? t_p4 : 16'd0;
    assign p1_joy_state = t_j1;
    assign p2_joy_state = t_j2;
    assign CART_BK0_OUT = 4'b0000;
    assign CART_BK0_DIR = 1'b0;
    assign CART_BK1_OUT_P76 = 2'b00;
    assign CART_PIN30_OUT = 1'b1;
    assign CART_PIN30_DIR = 1'b1;
    assign CART_PIN31_OUT = 1'b0;
    assign CART_PIN31_DIR = 1'b0;
    assign o_ps2_code_new = t_ps2_new;
    assign o_ps2_code = t_ps2;
endmodule

module vga_out (
    input wire clk, input wire ypbpr_en, input wire csync, input wire de,
    input wire [23:0] din, output wire [23:0] dout, output wire csync_o, output wire de_o
);
    assign dout = din; assign csync_o = csync; assign de_o = de;
endmodule

module yc_out_legacy (
    input wire clk, input wire PAL_EN, input wire [39:0] PHASE_INC,
    input wire [26:0] COLORBURST_RANGE, input wire [4:0] MULFLAG, input wire [4:0] CHRADD,
    input wire [4:0] CHRMUL, input wire hsync, input wire vsync, input wire csync,
    output wire [23:0] dout, input wire [23:0] din,
    output wire hsync_o, output wire vsync_o, output wire csync_o
);
    assign dout = din; assign csync_o = csync;
endmodule

module scandoubler_2 #(parameter LENGTH = 320, parameter HALF_DEPTH = 0) (
    input wire clk_vid, input wire hq2x, input wire ce_pix, input wire hs_in,
    input wire vs_in, input wire hb_in, input wire vb_in,
    input wire [7:0] r_in, input wire [7:0] g_in, input wire [7:0] b_in,
    output wire ce_pix_out, output wire hs_out, output wire vs_out, output wire hb_out,
    output wire vb_out, output wire [7:0] r_out, output wire [7:0] g_out, output wire [7:0] b_out
);
endmodule

module scanlines_analogizer #(parameter V2 = 0) (
    input wire clk, input wire [1:0] scanlines, input wire [23:0] din,
    input wire hs_in, input wire vs_in, input wire de_in, input wire ce_in,
    output wire [23:0] dout, output wire hs_out, output wire vs_out,
    output wire de_out, output wire ce_out
);
endmodule
`default_nettype wire
