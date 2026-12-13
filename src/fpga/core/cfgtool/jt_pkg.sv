//------------------------------------------------------------------------------
// jt_pkg.sv - Formato de crtcfg.bin, la configuracion Analogizer de los jtcores
//
// /Assets/jtpatreon/common/crtcfg.bin: 4 bytes, el primero es el mas alto.
//   [31:20] video: 31 salida analogica, 30 bypass, 29 YPbPr, 28 Y/C, 27 PAL,
//                  25 sincronismo compuesto, 23 SOG, 22:21 scanlines,
//                  20 scandoubler
//   [16:12] tipo de mando SNAC (el bit 16 pone el adaptador en configuracion B)
// El resto de bits no se usa.  No hay region, asignacion de jugadores, LCD ni
// OSD: jtframe asigna los jugadores segun van pulsando.
//
// Fuentes: jotego/jtcores (jtframe_pocket_base.sv, jtframe/bin/jtcrtcfg.py) y
// mattpannella/pocket-plugin-jotego-analogizer-config.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

package jt_pkg;
    // Modo de video "jt": 0..8 son los mismos que en analogizer.bin
    localparam [3:0] JV_OFF = 4'd9, JV_UNK = 4'd15;
    // Pestana JT: opciones por columna
    localparam [4:0] JT_ITEMS = 5'd10;
    localparam [3:0] JS_UNK = 4'd15;    // mando que no esta en la columna SNAC

    function automatic [11:0] jt_vbits(input [3:0] v);
        case (v)
            4'd0:    jt_vbits = 12'h820;    // RGBS
            4'd1:    jt_vbits = 12'hC08;    // RGsB
            4'd2:    jt_vbits = 12'hA08;    // YPbPr
            4'd3:    jt_vbits = 12'h900;    // Y/C NTSC
            4'd4:    jt_vbits = 12'h980;    // Y/C PAL
            4'd5:    jt_vbits = 12'h801;    // scandoubler 0 %
            4'd6:    jt_vbits = 12'h803;    // 25 %
            4'd7:    jt_vbits = 12'h805;    // 50 %
            4'd8:    jt_vbits = 12'h807;    // 75 %
            default: jt_vbits = 12'h000;    // sin video
        endcase
    endfunction

    function automatic [3:0] jt_vdec(input [11:0] b);
        case (b)
            12'h820: jt_vdec = 4'd0;
            12'hC08: jt_vdec = 4'd1;
            12'hA08: jt_vdec = 4'd2;
            12'h900: jt_vdec = 4'd3;
            12'h980: jt_vdec = 4'd4;
            12'h801: jt_vdec = 4'd5;
            12'h803: jt_vdec = 4'd6;
            12'h805: jt_vdec = 4'd7;
            12'h807: jt_vdec = 4'd8;
            12'h000: jt_vdec = JV_OFF;
            default: jt_vdec = JV_UNK;
        endcase
    endfunction

    // los cuatro codigos de PlayStation leen aqui los mismos botones (jtframe no
    // usa los sticks); la herramienta oficial de los jtcores escribe 0x10
    function automatic [4:0] jt_canon(input [4:0] code);
        jt_canon = (code >= 5'h10 && code <= 5'h13) ? 5'h10 : code;
    endfunction

    // indice en la columna SNAC (0 = None)
    function automatic [3:0] jt_sel_of(input [4:0] code);
        case (code)
            5'h00:   jt_sel_of = 4'd0;
            5'h01:   jt_sel_of = 4'd1;
            5'h02:   jt_sel_of = 4'd2;
            5'h03:   jt_sel_of = 4'd3;
            5'h04:   jt_sel_of = 4'd4;
            5'h05:   jt_sel_of = 4'd5;
            5'h06:   jt_sel_of = 4'd6;
            5'h09:   jt_sel_of = 4'd7;
            5'h0B:   jt_sel_of = 4'd8;
            5'h10:   jt_sel_of = 4'd9;
            default: jt_sel_of = JS_UNK;
        endcase
    endfunction

    function automatic [4:0] jt_code_of(input [3:0] sel);
        case (sel)
            4'd1:    jt_code_of = 5'h01;
            4'd2:    jt_code_of = 5'h02;
            4'd3:    jt_code_of = 5'h03;
            4'd4:    jt_code_of = 5'h04;
            4'd5:    jt_code_of = 5'h05;
            4'd6:    jt_code_of = 5'h06;
            4'd7:    jt_code_of = 5'h09;
            4'd8:    jt_code_of = 5'h0B;
            4'd9:    jt_code_of = 5'h10;
            default: jt_code_of = 5'h00;    // None
        endcase
    endfunction

    // El mando de jtframe que corresponde a un tipo SNAC de analogizer.bin
    // (0 si no lo hay: PS/2, JVS y N64).  Solo se usa para avisar de que hay
    // que cambiar de mando al pasar a un jtcore.
    function automatic [4:0] jt_equiv(input [4:0] snac);
        case (jt_canon(snac))
            5'h01, 5'h02, 5'h03, 5'h04, 5'h05, 5'h06, 5'h09, 5'h0B, 5'h10:
                     jt_equiv = jt_canon(snac);
            default: jt_equiv = 5'h00;
        endcase
    endfunction
endpackage
`default_nettype wire
