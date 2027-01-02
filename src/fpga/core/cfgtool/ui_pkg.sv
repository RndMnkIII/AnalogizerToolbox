// Generado por tools/gen_ui.py: NO editar a mano.
// Codigos de caracter, paletas y posiciones que comparten pantallas y logica.
`timescale 1ns/1ps
package ui_pkg;
    localparam [3:0] PL_TXT = 4'd0;
    localparam [3:0] PL_AMB = 4'd1;
    localparam [3:0] PL_CYAN = 4'd2;
    localparam [3:0] PL_GREY = 4'd3;
    localparam [3:0] PL_SEL = 4'd4;
    localparam [3:0] PL_LINE = 4'd5;
    localparam [3:0] PL_CHIP = 4'd6;
    localparam [3:0] PL_CHIPC = 4'd7;
    localparam [3:0] PL_RED = 4'd8;
    localparam [3:0] PL_CHIPD = 4'd9;
    localparam [3:0] PL_CYANF = 4'd10;
    localparam [3:0] PL_LOGO = 4'd11;
    localparam [3:0] PL_REDF = 4'd12;
    localparam [3:0] PL_PAPER = 4'd13;
    localparam [3:0] PL_PAPERB = 4'd14;
    localparam [3:0] PL_PAPERR = 4'd15;
    localparam [7:0] CH_FR_H = 8'h01;
    localparam [7:0] CH_FR_V = 8'h02;
    localparam [7:0] CH_FR_TL = 8'h03;
    localparam [7:0] CH_FR_TR = 8'h04;
    localparam [7:0] CH_FR_BL = 8'h05;
    localparam [7:0] CH_FR_BR = 8'h06;
    localparam [7:0] CH_DASH_H = 8'h07;
    localparam [7:0] CH_DASH_V = 8'h08;
    localparam [7:0] CH_CAP_L = 8'h09;
    localparam [7:0] CH_CAP_R = 8'h0A;
    localparam [7:0] CH_CARD_TL = 8'h0B;
    localparam [7:0] CH_CARD_TR = 8'h0C;
    localparam [7:0] CH_CARD_BL = 8'h0D;
    localparam [7:0] CH_CARD_BR = 8'h0E;
    localparam [7:0] CH_RADIO_OFF = 8'h0F;
    localparam [7:0] CH_RADIO_ON = 8'h10;
    localparam [7:0] CH_TOG_ON_0 = 8'h11;
    localparam [7:0] CH_TOG_ON_1 = 8'h12;
    localparam [7:0] CH_TOG_OFF_0 = 8'h13;
    localparam [7:0] CH_TOG_OFF_1 = 8'h14;
    localparam [7:0] CH_BTN_A = 8'h15;
    localparam [7:0] CH_BTN_B = 8'h16;
    localparam [7:0] CH_BTN_X = 8'h17;
    localparam [7:0] CH_BTN_Y = 8'h18;
    localparam [7:0] CH_BTN_1 = 8'h19;
    localparam [7:0] CH_BTN_2 = 8'h1A;
    localparam [7:0] CH_BTN_3 = 8'h1B;
    localparam [7:0] CH_BTN_4 = 8'h1C;
    localparam [7:0] CH_SH_L1_0 = 8'h1D;
    localparam [7:0] CH_SH_L1_1 = 8'h1E;
    localparam [7:0] CH_SH_R1_0 = 8'h1F;
    localparam [7:0] CH_SH_R1_1 = 8'h7F;
    localparam [7:0] CH_SH_L2_0 = 8'h80;
    localparam [7:0] CH_SH_L2_1 = 8'h81;
    localparam [7:0] CH_SH_R2_0 = 8'h82;
    localparam [7:0] CH_SH_R2_1 = 8'h83;
    localparam [7:0] CH_SH_L3_0 = 8'h84;
    localparam [7:0] CH_SH_L3_1 = 8'h85;
    localparam [7:0] CH_SH_R3_0 = 8'h86;
    localparam [7:0] CH_SH_R3_1 = 8'h87;
    localparam [7:0] CH_KEY_L = 8'h88;
    localparam [7:0] CH_KEY_R = 8'h89;
    localparam [7:0] CH_KEY_SEL = 8'h8A;
    localparam [7:0] CH_KEY_START = 8'h8B;
    localparam [7:0] CH_D_U = 8'h8C;
    localparam [7:0] CH_D_D = 8'h8D;
    localparam [7:0] CH_D_L = 8'h8E;
    localparam [7:0] CH_D_R = 8'h8F;
    localparam [7:0] CH_D_C = 8'h90;
    localparam [7:0] CH_I_SAVE = 8'h91;
    localparam [7:0] CH_I_OK = 8'h92;
    localparam [7:0] CH_I_WARN = 8'h93;
    localparam [7:0] CH_I_ERR = 8'h94;
    localparam [7:0] CH_I_INFO = 8'h95;
    localparam [7:0] CH_BAR_ON = 8'h96;
    localparam [7:0] CH_BAR_OFF = 8'h97;
    localparam [7:0] CH_TRI_L = 8'h98;
    localparam [7:0] CH_TRI_R = 8'h99;
    localparam [7:0] CH_ARROW = 8'h9A;
    localparam [7:0] CH_DOT = 8'h9B;
    localparam [7:0] CH_BIG_WARN_0 = 8'h9C;
    localparam [7:0] CH_BIG_WARN_1 = 8'h9D;
    localparam [7:0] CH_BIG_WARN_2 = 8'h9E;
    localparam [7:0] CH_BIG_WARN_3 = 8'h9F;
    localparam [7:0] CH_SW_L0 = 8'hA0;
    localparam [7:0] CH_SW_L1 = 8'hA1;
    localparam [7:0] CH_SW_R0 = 8'hA2;
    localparam [7:0] CH_SW_R1 = 8'hA3;
    localparam [7:0] CH_T_VIDEO_0 = 8'hA4;
    localparam [7:0] CH_T_VIDEO_1 = 8'hA5;
    localparam [7:0] CH_T_VIDEO_2 = 8'hA6;
    localparam [7:0] CH_T_VIDEO_3 = 8'hA7;
    localparam [7:0] CH_T_SNAC_0 = 8'hA8;
    localparam [7:0] CH_T_SNAC_1 = 8'hA9;
    localparam [7:0] CH_T_SNAC_2 = 8'hAA;
    localparam [7:0] CH_T_SNAC_3 = 8'hAB;
    localparam [7:0] CH_T_MAP_0 = 8'hAC;
    localparam [7:0] CH_T_MAP_1 = 8'hAD;
    localparam [7:0] CH_T_MAP_2 = 8'hAE;
    localparam [7:0] CH_T_MAP_3 = 8'hAF;
    localparam [7:0] CH_T_REGION_0 = 8'hB0;
    localparam [7:0] CH_T_REGION_1 = 8'hB1;
    localparam [7:0] CH_T_REGION_2 = 8'hB2;
    localparam [7:0] CH_T_REGION_3 = 8'hB3;
    localparam [7:0] CH_T_SETUP_0 = 8'hB4;
    localparam [7:0] CH_T_SETUP_1 = 8'hB5;
    localparam [7:0] CH_T_SETUP_2 = 8'hB6;
    localparam [7:0] CH_T_SETUP_3 = 8'hB7;
    localparam [7:0] CH_T_PADS_0 = 8'hB8;
    localparam [7:0] CH_T_PADS_1 = 8'hB9;
    localparam [7:0] CH_T_PADS_2 = 8'hBA;
    localparam [7:0] CH_T_PADS_3 = 8'hBB;
    localparam [7:0] CH_T_CRT_0 = 8'hBC;
    localparam [7:0] CH_T_CRT_1 = 8'hBD;
    localparam [7:0] CH_T_CRT_2 = 8'hBE;
    localparam [7:0] CH_T_CRT_3 = 8'hBF;
    localparam [7:0] CH_T_JT_0 = 8'hC0;
    localparam [7:0] CH_T_JT_1 = 8'hC1;
    localparam [7:0] CH_T_JT_2 = 8'hC2;
    localparam [7:0] CH_T_JT_3 = 8'hC3;
    localparam [7:0] CH_LOGO_0 = 8'hC4;
    localparam [7:0] CH_LOGO_1 = 8'hC5;
    localparam [7:0] CH_LOGO_2 = 8'hC6;
    localparam [7:0] CH_LOGO_3 = 8'hC7;
    localparam [7:0] CH_LOGO_4 = 8'hC8;
    localparam [7:0] CH_LOGO_5 = 8'hC9;
    localparam [3:0] OPT_TV = 4'd0;
    localparam [3:0] OPT_STD = 4'd1;
    localparam [3:0] OPT_SYNC = 4'd2;
    localparam [3:0] OPT_VS_NTSC = 4'd3;
    localparam [3:0] OPT_VS_PAL = 4'd4;
    localparam [3:0] OPT_CAL_X = 4'd5;
    localparam [3:0] OPT_CAL_Y = 4'd6;
    localparam [3:0] OPT_LIGHT = 4'd7;
    localparam [3:0] OPT_RESET = 4'd8;
    localparam [3:0] OPT_CAL = 4'd9;
    localparam [3:0] OPT_HELP = 4'd10;
    localparam [3:0] OPT_HLANG = 4'd11;
    localparam [17:0] PAPER666 = 18'h32CF5;
    localparam [4:0] INFO_EN = 5'd8;
    localparam [4:0] INFO_VIDEO = 5'd9;
    localparam [4:0] INFO_LINES = 5'd10;
    localparam [4:0] INFO_SOG = 5'd11;
    localparam [4:0] INFO_SNAC = 5'd12;
    localparam [4:0] INFO_AB = 5'd13;
    localparam [4:0] INFO_PLAYERS = 5'd14;
    localparam [4:0] INFO_REGION = 5'd15;
    localparam [4:0] INFO_LCD = 5'd16;
    localparam [4:0] INFO_OSD = 5'd17;
    localparam [4:0] INFO_BYTES = 5'd18;
    localparam [4:0] INFO_JVIDEO = 5'd20;
    localparam [4:0] INFO_JSNAC = 5'd21;
    localparam [4:0] INFO_JBYTES = 5'd22;
    localparam [4:0] JTP_ROW0 = 5'd9;
    localparam [4:0] JTP_NOTE = 5'd24;
    localparam [4:0] INFO_DIRTY = 5'd24;
    localparam [4:0] SPR_MODE = 5'd9;
    localparam [4:0] SPR_NUM = 5'd11;
    localparam [4:0] SPR_SPEED = 5'd13;
    localparam [4:0] SPR_BG = 5'd15;
    localparam [4:0] SPR_STATE = 5'd17;
    localparam [4:0] SPR_VIDEO = 5'd19;
    localparam [5:0] SPR_COL = 6'd15;
    localparam [4:0] SPR_ITEM = 5'd10;
    localparam [5:0] INFO_COL = 6'd14;
    localparam [5:0] SOG_COL = 6'd28;
    localparam [5:0] AB_COL  = 6'd34;
    localparam [4:0] NT_R0 = 5'd9, NT_R1 = 5'd23;
    localparam [5:0] NT_C0 = 6'd2, NT_C1 = 6'd37;
    // {hay opcion, indice} de la fila 'row' en la pagina 'page'
    function automatic [5:0] row_item(input [2:0] page, input [4:0] row);
        row_item = 6'd0;
        case (page)
            3'd0: case (row)
                5'd9: row_item = {1'b1, 5'd0};
                5'd10: row_item = {1'b1, 5'd1};
                5'd11: row_item = {1'b1, 5'd2};
                5'd13: row_item = {1'b1, 5'd3};
                5'd14: row_item = {1'b1, 5'd4};
                5'd16: row_item = {1'b1, 5'd5};
                5'd17: row_item = {1'b1, 5'd6};
                5'd18: row_item = {1'b1, 5'd7};
                5'd19: row_item = {1'b1, 5'd8};
                5'd20: row_item = {1'b1, 5'd9};
                default: ;
            endcase
            3'd1: case (row)
                5'd8: row_item = {1'b1, 5'd0};
                5'd9: row_item = {1'b1, 5'd1};
                5'd10: row_item = {1'b1, 5'd2};
                5'd11: row_item = {1'b1, 5'd3};
                5'd12: row_item = {1'b1, 5'd4};
                5'd13: row_item = {1'b1, 5'd5};
                5'd14: row_item = {1'b1, 5'd6};
                5'd15: row_item = {1'b1, 5'd7};
                5'd16: row_item = {1'b1, 5'd8};
                5'd17: row_item = {1'b1, 5'd9};
                5'd18: row_item = {1'b1, 5'd10};
                5'd19: row_item = {1'b1, 5'd11};
                5'd20: row_item = {1'b1, 5'd12};
                5'd21: row_item = {1'b1, 5'd13};
                5'd22: row_item = {1'b1, 5'd14};
                5'd23: row_item = {1'b1, 5'd15};
                5'd24: row_item = {1'b1, 5'd16};
                default: ;
            endcase
            3'd2: case (row)
                5'd11: row_item = {1'b1, 5'd0};
                5'd13: row_item = {1'b1, 5'd1};
                5'd15: row_item = {1'b1, 5'd2};
                5'd17: row_item = {1'b1, 5'd3};
                5'd19: row_item = {1'b1, 5'd4};
                5'd21: row_item = {1'b1, 5'd5};
                default: ;
            endcase
            3'd3: case (row)
                5'd9: row_item = {1'b1, 5'd0};
                5'd11: row_item = {1'b1, 5'd1};
                5'd13: row_item = {1'b1, 5'd2};
                5'd15: row_item = {1'b1, 5'd3};
                5'd17: row_item = {1'b1, 5'd4};
                5'd19: row_item = {1'b1, 5'd5};
                default: ;
            endcase
            3'd4: case (row)
                5'd8: row_item = {1'b1, 5'd0};
                5'd9: row_item = {1'b1, 5'd1};
                5'd10: row_item = {1'b1, 5'd2};
                5'd13: row_item = {1'b1, 5'd3};
                5'd14: row_item = {1'b1, 5'd4};
                5'd15: row_item = {1'b1, 5'd5};
                default: ;
            endcase
            3'd6: case (row)
                5'd8: row_item = {1'b1, 5'd0};
                5'd9: row_item = {1'b1, 5'd1};
                5'd10: row_item = {1'b1, 5'd2};
                5'd11: row_item = {1'b1, 5'd3};
                5'd12: row_item = {1'b1, 5'd4};
                5'd13: row_item = {1'b1, 5'd5};
                5'd14: row_item = {1'b1, 5'd6};
                5'd15: row_item = {1'b1, 5'd7};
                5'd16: row_item = {1'b1, 5'd8};
                5'd17: row_item = {1'b1, 5'd9};
                5'd18: row_item = {1'b1, 5'd10};
                default: ;
            endcase
            default: ;
        endcase
    endfunction
    function automatic [4:0] item_row(input [2:0] page, input [4:0] item);
        item_row = 5'd0;
        case (page)
            3'd0: case (item)
                5'd0: item_row = 5'd9;
                5'd1: item_row = 5'd10;
                5'd2: item_row = 5'd11;
                5'd3: item_row = 5'd13;
                5'd4: item_row = 5'd14;
                5'd5: item_row = 5'd16;
                5'd6: item_row = 5'd17;
                5'd7: item_row = 5'd18;
                5'd8: item_row = 5'd19;
                5'd9: item_row = 5'd20;
                default: ;
            endcase
            3'd1: case (item)
                5'd0: item_row = 5'd8;
                5'd1: item_row = 5'd9;
                5'd2: item_row = 5'd10;
                5'd3: item_row = 5'd11;
                5'd4: item_row = 5'd12;
                5'd5: item_row = 5'd13;
                5'd6: item_row = 5'd14;
                5'd7: item_row = 5'd15;
                5'd8: item_row = 5'd16;
                5'd9: item_row = 5'd17;
                5'd10: item_row = 5'd18;
                5'd11: item_row = 5'd19;
                5'd12: item_row = 5'd20;
                5'd13: item_row = 5'd21;
                5'd14: item_row = 5'd22;
                5'd15: item_row = 5'd23;
                5'd16: item_row = 5'd24;
                default: ;
            endcase
            3'd2: case (item)
                5'd0: item_row = 5'd11;
                5'd1: item_row = 5'd13;
                5'd2: item_row = 5'd15;
                5'd3: item_row = 5'd17;
                5'd4: item_row = 5'd19;
                5'd5: item_row = 5'd21;
                default: ;
            endcase
            3'd3: case (item)
                5'd0: item_row = 5'd9;
                5'd1: item_row = 5'd11;
                5'd2: item_row = 5'd13;
                5'd3: item_row = 5'd15;
                5'd4: item_row = 5'd17;
                5'd5: item_row = 5'd19;
                default: ;
            endcase
            3'd4: case (item)
                5'd0: item_row = 5'd8;
                5'd1: item_row = 5'd9;
                5'd2: item_row = 5'd10;
                5'd3: item_row = 5'd13;
                5'd4: item_row = 5'd14;
                5'd5: item_row = 5'd15;
                default: ;
            endcase
            3'd6: case (item)
                5'd0: item_row = 5'd8;
                5'd1: item_row = 5'd9;
                5'd2: item_row = 5'd10;
                5'd3: item_row = 5'd11;
                5'd4: item_row = 5'd12;
                5'd5: item_row = 5'd13;
                5'd6: item_row = 5'd14;
                5'd7: item_row = 5'd15;
                5'd8: item_row = 5'd16;
                5'd9: item_row = 5'd17;
                5'd10: item_row = 5'd18;
                default: ;
            endcase
            default: ;
        endcase
    endfunction
    function automatic [4:0] last_item(input [2:0] page);
        case (page)
            3'd0: last_item = 5'd9;
            3'd1: last_item = 5'd16;
            3'd2: last_item = 5'd5;
            3'd3: last_item = 5'd5;
            3'd4: last_item = 5'd5;
            3'd5: last_item = 5'd0;
            3'd6: last_item = 5'd10;
            3'd7: last_item = 5'd19;
            default: last_item = 5'd0;
        endcase
    endfunction
    // columnas de los remates de la barra del cursor
    function automatic [11:0] bar_cols(input [2:0] page);
        case (page)
            3'd0: bar_cols = {6'd2, 6'd27};
            3'd1: bar_cols = {6'd2, 6'd32};
            3'd2: bar_cols = {6'd2, 6'd23};
            3'd3: bar_cols = {6'd2, 6'd37};
            3'd4: bar_cols = {6'd2, 6'd37};
            3'd5: bar_cols = {6'd2, 6'd37};
            3'd6: bar_cols = {6'd2, 6'd27};
            3'd7: bar_cols = {6'd2, 6'd19};
            default: bar_cols = {6'd2, 6'd37};
        endcase
    endfunction
    // tarjeta de mando: {es boton, bit de cont_key} de la celda (rr, cc)
    function automatic [4:0] pad_cell(input [2:0] rr, input [4:0] cc);
        case ({rr, cc})
            {3'd3, 5'd3}: pad_cell = {1'b1, 4'd0};
            {3'd5, 5'd3}: pad_cell = {1'b1, 4'd1};
            {3'd4, 5'd2}: pad_cell = {1'b1, 4'd2};
            {3'd4, 5'd4}: pad_cell = {1'b1, 4'd3};
            {3'd4, 5'd14}: pad_cell = {1'b1, 4'd4};
            {3'd5, 5'd13}: pad_cell = {1'b1, 4'd5};
            {3'd3, 5'd13}: pad_cell = {1'b1, 4'd6};
            {3'd4, 5'd12}: pad_cell = {1'b1, 4'd7};
            {3'd2, 5'd1}, {3'd2, 5'd2}: pad_cell = {1'b1, 4'd8};
            {3'd2, 5'd15}, {3'd2, 5'd16}: pad_cell = {1'b1, 4'd9};
            {3'd1, 5'd1}, {3'd1, 5'd2}: pad_cell = {1'b1, 4'd10};
            {3'd1, 5'd15}, {3'd1, 5'd16}: pad_cell = {1'b1, 4'd11};
            {3'd6, 5'd1}, {3'd6, 5'd2}: pad_cell = {1'b1, 4'd12};
            {3'd6, 5'd15}, {3'd6, 5'd16}: pad_cell = {1'b1, 4'd13};
            {3'd4, 5'd7}: pad_cell = {1'b1, 4'd14};
            {3'd4, 5'd9}: pad_cell = {1'b1, 4'd15};
            default: pad_cell = 5'd0;
        endcase
    endfunction
endpackage
