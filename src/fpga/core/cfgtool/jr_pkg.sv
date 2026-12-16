// Generado por tools/gen_jr.py: NO editar a mano.
// Paleta y poses de Analogizer Jr. (ver jr_anim.sv, jr_layer.sv).
`timescale 1ns/1ps
package jr_pkg;
    localparam [4:0] JR_IDLE = 5'd0;
    localparam [4:0] JR_WAVE = 5'd1;
    localparam [4:0] JR_LISTEN = 5'd2;
    localparam [4:0] JR_THINK = 5'd3;
    localparam [4:0] JR_SEARCH = 5'd4;
    localparam [4:0] JR_EXPLAIN = 5'd5;
    localparam [4:0] JR_IDEA = 5'd6;
    localparam [4:0] JR_THUMBS = 5'd7;
    localparam [4:0] JR_POINT = 5'd8;
    localparam [4:0] JR_HAPPY = 5'd9;
    localparam [4:0] JR_CHEER = 5'd10;
    localparam [4:0] JR_WINK = 5'd11;
    localparam [4:0] JR_SURPRISED = 5'd12;
    localparam [4:0] JR_CONFUSED = 5'd13;
    localparam [4:0] JR_SORRY = 5'd14;
    localparam [4:0] JR_LOVE = 5'd15;
    localparam [4:0] JR_SLEEP = 5'd16;
    localparam [4:0] JR_PAD = 5'd17;
    localparam [4:0] JR_CRT = 5'd18;
    localparam [4:0] JR_AIM = 5'd19;
    localparam int JR_BASE_TILES = 205, JR_BASE_MAPS = 108;
    localparam int JR_FX_TILES = 31, JR_FX_MAPS = 23;
    localparam int JR_XMAS_TILES = 210, JR_XMAS_MAPS = 108;
    localparam int JR_XMAS_FX_TILES = 37, JR_XMAS_FX_MAPS = 22;
    localparam int JR_WIN_W = 40, JR_WIN_H = 48, JR_UP = 8;   // ventana y filas por encima del cuerpo
    localparam [2:0] MO_BOB = 3'd0;
    localparam [2:0] MO_BREATHE = 3'd1;
    localparam [2:0] MO_SWAY = 3'd2;
    localparam [2:0] MO_HOP = 3'd3;
    localparam [2:0] MO_SHAKE = 3'd4;
    localparam [2:0] MO_DROOP = 3'd5;
    // {parpadea, movimiento[2:0]} de cada pose
    function automatic [3:0] pose_info(input [4:0] pose);
        case (pose)
            5'd0: pose_info = {1'b1, 3'd0};
            5'd1: pose_info = {1'b1, 3'd0};
            5'd2: pose_info = {1'b1, 3'd0};
            5'd3: pose_info = {1'b1, 3'd1};
            5'd4: pose_info = {1'b1, 3'd0};
            5'd5: pose_info = {1'b1, 3'd0};
            5'd6: pose_info = {1'b1, 3'd0};
            5'd7: pose_info = {1'b1, 3'd0};
            5'd8: pose_info = {1'b1, 3'd0};
            5'd9: pose_info = {1'b0, 3'd2};
            5'd10: pose_info = {1'b0, 3'd3};
            5'd11: pose_info = {1'b0, 3'd2};
            5'd12: pose_info = {1'b1, 3'd3};
            5'd13: pose_info = {1'b1, 3'd4};
            5'd14: pose_info = {1'b1, 3'd5};
            5'd15: pose_info = {1'b0, 3'd2};
            5'd16: pose_info = {1'b0, 3'd1};
            5'd17: pose_info = {1'b1, 3'd0};
            5'd18: pose_info = {1'b1, 3'd0};
            5'd19: pose_info = {1'b1, 3'd0};
            default: pose_info = 4'd0;
        endcase
    endfunction
    // color 4 bpp -> RGB888 (0 = transparente, no se usa)
    function automatic [23:0] jr_rgb(input [3:0] n);
        case (n)
            4'd1: jr_rgb = 24'h0B0905;
            4'd2: jr_rgb = 24'hFFC10E;
            4'd3: jr_rgb = 24'hFF9800;
            4'd4: jr_rgb = 24'hFFE94A;
            4'd5: jr_rgb = 24'hFFFFFF;
            4'd6: jr_rgb = 24'hFF5A5F;
            4'd7: jr_rgb = 24'hFF3B30;
            4'd8: jr_rgb = 24'h2F6BFF;
            4'd9: jr_rgb = 24'hFF7EB6;
            4'd10: jr_rgb = 24'h8FD8FF;
            4'd11: jr_rgb = 24'hAEB7C9;
            4'd12: jr_rgb = 24'h5D667A;
            4'd13: jr_rgb = 24'h38E0E0;
            4'd14: jr_rgb = 24'hFF55D6;
            4'd15: jr_rgb = 24'h3BD67F;
            default: jr_rgb = 24'h000000;
        endcase
    endfunction
    // lo mismo para el look navideno: el hueco del cian lleva el rojo oscuro del gorro
    function automatic [23:0] jr_rgb_x(input [3:0] n);
        case (n)
            4'd1: jr_rgb_x = 24'h0B0905;
            4'd2: jr_rgb_x = 24'hFFC10E;
            4'd3: jr_rgb_x = 24'hFF9800;
            4'd4: jr_rgb_x = 24'hFFE94A;
            4'd5: jr_rgb_x = 24'hFFFFFF;
            4'd6: jr_rgb_x = 24'hFF5A5F;
            4'd7: jr_rgb_x = 24'hFF3B30;
            4'd8: jr_rgb_x = 24'h2F6BFF;
            4'd9: jr_rgb_x = 24'hFF7EB6;
            4'd10: jr_rgb_x = 24'h8FD8FF;
            4'd11: jr_rgb_x = 24'hAEB7C9;
            4'd12: jr_rgb_x = 24'h5D667A;
            4'd13: jr_rgb_x = 24'hD50000;
            4'd14: jr_rgb_x = 24'hFF55D6;
            4'd15: jr_rgb_x = 24'h3BD67F;
            default: jr_rgb_x = 24'h000000;
        endcase
    endfunction
endpackage
