// Banco de pruebas del core completo.
//
// Usa el periferico REAL del bridge (apf/io_bridge_peripheral.v) y el
// core_bridge_cmd real; este fichero hace de Analogue Pocket hablando por las
// lineas SPI: arranque, carga del slot, comandos Target 0192/0184 sobre un
// "fichero" en memoria, pulsaciones de botones y captura de la imagen.
`timescale 1ns/1ps
`default_nettype none

module tb_core;
    //-------------------------------------------------------------- relojes
    reg clk_74a = 0;
    always #6.734 clk_74a = ~clk_74a;

    //------------------------------------------------------------- bridge SPI
    wire phy_spiclk, phy_spimosi, phy_spimiso;
    reg  phy_spiss = 1;
    reg  h_oe = 0, h_clk = 1, h_mosi = 1, h_miso = 1;
    pullup(phy_spiclk); pullup(phy_spimosi); pullup(phy_spimiso);
    assign phy_spiclk  = h_oe ? h_clk  : 1'bz;
    assign phy_spimosi = h_oe ? h_mosi : 1'bz;
    assign phy_spimiso = h_oe ? h_miso : 1'bz;

    reg         fw_reset_n = 0;
    wire        bridge_endian_little;
    wire [31:0] bridge_addr, bridge_rd_data, bridge_wr_data;
    wire        bridge_rd, bridge_wr;

    io_bridge_peripheral ibs (
        .clk(clk_74a), .reset_n(fw_reset_n), .endian_little(bridge_endian_little),
        .pmp_addr(bridge_addr), .pmp_addr_valid(), .pmp_rd(bridge_rd),
        .pmp_rd_data(bridge_rd_data), .pmp_wr(bridge_wr), .pmp_wr_data(bridge_wr_data),
        .phy_spimosi(phy_spimosi), .phy_spimiso(phy_spimiso),
        .phy_spiclk(phy_spiclk), .phy_spiss(phy_spiss)
    );

    //------------------------------------------------------------------ DUT
    reg  [31:0] cont1_key = 0;
    wire [23:0] video_rgb;
    wire        video_rgb_clock, video_de, video_vs, video_hs;

    // puerto de cartucho: pines de datos con pull-up y 4 mandos N64 modelados
    reg  [31:0] cont2_key = 0, cont3_key = 0, cont4_key = 0;
    wire [7:4]  cart_bk0;
    wire        cart_p30, cart_p31;
    pullup(cart_p30); pullup(cart_p31); pullup(cart_bk0[4]); pullup(cart_bk0[7]);
    n64_pad_model pad0 (.line(cart_p30));
    n64_pad_model pad1 (.line(cart_p31));
    n64_pad_model pad2 (.line(cart_bk0[4]));
    n64_pad_model pad3 (.line(cart_bk0[7]));

    core_top dut (
        .clk_74a(clk_74a), .clk_74b(clk_74a),
        .bridge_endian_little(bridge_endian_little), .bridge_addr(bridge_addr),
        .bridge_rd(bridge_rd), .bridge_rd_data(bridge_rd_data),
        .bridge_wr(bridge_wr), .bridge_wr_data(bridge_wr_data),
        .cont1_key(cont1_key), .cont2_key(cont2_key),
        .cont3_key(cont3_key), .cont4_key(cont4_key),
        .cart_tran_bank0(cart_bk0), .cart_tran_pin30(cart_p30), .cart_tran_pin31(cart_p31),
        .video_rgb(video_rgb), .video_rgb_clock(video_rgb_clock),
        .video_de(video_de), .video_vs(video_vs), .video_hs(video_hs)
    );

    // run.sh acorta en la copia de trabajo los tiempos largos: la espera a la
    // Pocket (4 ms en lugar de 5 s) y el "segundo" de la cuenta atras (20 ms)

    //------------------------------------------------------------ utilidades
    integer errors = 0, checks = 0;
    task check(input cond, input [1023:0] what);
        begin
            checks = checks + 1;
            if (!cond) begin errors = errors + 1; $display("  FALLO: %0s", what); end
        end
    endtask

    //---------------------------------------------------- transacciones SPI
    localparam HP = 40;

    task spi_byte(input [7:0] b);
        integer i;
        begin
            for (i = 3; i >= 0; i = i - 1) begin
                h_clk = 0; h_mosi = b[2*i+1]; h_miso = b[2*i]; #HP;
                h_clk = 1; #HP;
            end
        end
    endtask

    task spi_begin(input [31:0] addr, input write);
        begin
            h_oe = 1; h_clk = 1; phy_spiss = 0; #150;
            spi_byte(addr[31:24]); spi_byte(addr[23:16]); spi_byte(addr[15:8]);
            spi_byte({addr[7:2], 1'b0, write});
        end
    endtask

    task spi_end;
        begin
            #200; phy_spiss = 1; h_oe = 0; #200;
        end
    endtask

    task bus_write(input [31:0] addr, input [31:0] data);
        begin
            spi_begin(addr, 1'b1);
            spi_byte(data[31:24]); spi_byte(data[23:16]); spi_byte(data[15:8]); spi_byte(data[7:0]);
            spi_end;
        end
    endtask

    // una transaccion de lectura tal cual (la APF la recibe desfasada una palabra)
    task bus_read_raw(input [31:0] addr, output [31:0] data);
        integer i;
        begin
            spi_begin(addr, 1'b0);
            h_oe = 0;
            for (i = 15; i >= 0; i = i - 1) begin
                @(posedge phy_spiclk); #1;
                data[2*i+1] = phy_spimosi; data[2*i] = phy_spimiso;
            end
            spi_end;
        end
    endtask

    reg [31:0] block [0:127];
    task bus_read_block(input [31:0] addr, input integer n);
        integer i; reg [31:0] d;
        begin
            bus_read_raw(addr, d);                       // lanza la primera lectura
            for (i = 0; i < n; i = i + 1) begin
                bus_read_raw(addr + 4*(i+1), d);
                block[i] = d;
            end
        end
    endtask

    task reg32(input [31:0] addr, output [31:0] data);
        reg [31:0] d;
        begin bus_read_raw(addr, d); bus_read_raw(addr, data); end
    endtask

    integer since_vs = 100, de_lines = 0, hs_count = 0, frames = 0, last_hs = 0;
    reg rebooting = 0;

    //------------------------------------------------------- "la Pocket"
    reg       persist = 0;
    reg       ver_resumen = 0;        // 1: boot deja el resumen en pantalla
    reg [31:0] opt_v;
    reg [7:0] fbytes [0:127];
    reg       fexists = 0;
    integer   fsize = 0;
    reg [7:0] jbytes [0:127];         // crtcfg.bin (jtcores, slot 11)
    reg       jexists = 0;
    integer   jsize = 0;
    integer   inj_open_jt = -1;       // >=0: error solo al abrir crtcfg.bin
    reg [31:0] wr_slot = 0;

    integer   inj_open = -1, inj_write = -1;   // >=0: devolver ese error
    reg       inj_mute = 0;                    // no contestar
    integer   n_open = 0, n_write = 0;
    reg [2047:0] last_path;

    task host_cmd(input [15:0] cmd, input [31:0] p0, input [31:0] p1);
        reg [31:0] r; integer tries;
        begin
            bus_write(32'hF800_0020, p0);
            bus_write(32'hF800_0024, p1);
            bus_write(32'hF800_0000, {16'h434D, cmd});
            r = 0; tries = 0;
            while (r[31:16] !== 16'h4F4B && tries < 20) begin
                reg32(32'hF800_0000, r); tries = tries + 1;
            end
            check(r[31:16] === 16'h4F4B, "comando host sin respuesta OK");
        end
    endtask

    // atiende como mucho un comando Target; devuelve su numero (0 = ninguno)
    task service_target(output [15:0] cmd);
        reg [31:0] t, slot, p1, p2, p3;
        reg [2:0]  result;
        integer i, n, len;
        reg [7:0]  ch;
        begin
            cmd = 0;
            reg32(32'hF800_1000, t);
            if (t[31:16] === 16'h636D) begin
                cmd = t[15:0];
                if (!(inj_mute && cmd != 16'h0140)) begin
                    bus_write(32'hF800_1000, {16'h6275, cmd});
                    result = 0;
                    case (cmd)
                    16'h0140: ;
                    16'h0192: begin
                        reg32(32'hF800_1020, slot);
                        reg32(32'hF800_1024, p1);
                        check(slot === 32'd10 || slot === 32'd11, "openfile: slot id");
                        bus_read_block(p1, 66);
                        last_path = 0;
                        for (i = 0; i < 256; i = i + 1) begin
                            ch = block[i/4] >> (24 - 8*(i%4));
                            if (ch != 0) last_path = {last_path[2039:0], ch};
                        end
                        check(last_path == (slot === 32'd11 ? "/Assets/jtpatreon/common/crtcfg.bin"
                                                            : "/Assets/analogizer/common/analogizer.bin"),
                              "openfile: ruta incorrecta");
                        check(block[64] === 32'd3, "openfile: flags != 3");
                        check(block[65] === 32'd4, "openfile: tamano != 4");
                        n_open = n_open + 1;
                        if (inj_open >= 0) result = inj_open;
                        else if (slot === 32'd11) begin
                            if (inj_open_jt >= 0) result = inj_open_jt;
                            else begin
                                result = jexists ? 0 : 1;
                                for (i = (jexists ? jsize : 0); i < block[65]; i = i + 1) jbytes[i] = 0;
                                jexists = 1; jsize = block[65];
                            end
                        end else begin
                            result = fexists ? 0 : 1;
                            for (i = (fexists ? fsize : 0); i < block[65]; i = i + 1) fbytes[i] = 0;
                            fexists = 1; fsize = block[65];
                        end
                    end
                    16'h0184: begin
                        reg32(32'hF800_1020, slot);
                        reg32(32'hF800_1024, p1);      // offset en el slot
                        reg32(32'hF800_1028, p2);      // direccion del bridge
                        reg32(32'hF800_102C, p3);      // longitud
                        check((slot === 32'd10 || slot === 32'd11) && p1 === 0 && p3 === 32'd4,
                              "write: parametros");
                        bus_read_block(p2, (p3 + 3) / 4);
                        n_write = n_write + 1;
                        if (inj_write >= 0) result = inj_write;
                        else for (i = 0; i < p3; i = i + 1)
                            if (slot === 32'd11) jbytes[p1 + i] = block[i/4] >> (24 - 8*(i%4));
                            else                 fbytes[p1 + i] = block[i/4] >> (24 - 8*(i%4));
                    end
                    default: check(0, "comando Target inesperado");
                    endcase
                    bus_write(32'hF800_1000, {16'h6F6B, 13'd0, result});
                end
            end
        end
    endtask

    task boot;
        reg [15:0] c; integer i; reg [31:0] r;
        begin
            fw_reset_n = 0; phy_spiss = 1; #300; fw_reset_n = 1; #1000;
            r = 0;
            while (r[15:0] !== 16'd3) begin host_cmd(16'h0000, 0, 0); reg32(32'hF800_0000, r); end
            c = 0;
            for (i = 0; i < 10 && c != 16'h0140; i = i + 1) service_target(c);
            check(c == 16'h0140, "no llego Ready to Run");
            host_cmd(16'h0010, 0, 0);
            if (fexists) begin
                host_cmd(16'h0082, 32'd10, fsize);
                for (i = 0; i < fsize; i = i + 4)
                    bus_write(32'hF700_0000 + i, {fbytes[i], fbytes[i+1], fbytes[i+2], fbytes[i+3]});
            end
            if (jexists) begin
                host_cmd(16'h0082, 32'd11, jsize);
                for (i = 0; i < jsize; i = i + 4)
                    bus_write(32'hF700_1000 + i, {jbytes[i], jbytes[i+1], jbytes[i+2], jbytes[i+3]});
            end
            host_cmd(16'h008F, 0, 0);
            if (persist) begin                  // ajustes guardados: antes de soltar el reset
                bus_write(32'h2000_0000, 32'd2);        // TV 50 Hz
                bus_write(32'h2000_0010, 32'd3);        // VSync PAL
                bus_write(32'h2000_0014, 32'hFFFF_FFF9);// CAL X -7
            end
            host_cmd(16'h0011, 0, 0);
            #20_000;
            check(dut.u_ui.u_menu.info_on === 1'b1, "al arrancar no sale el resumen");
            if (!ver_resumen) press(4);                 // A: al menu
        end
    endtask

    // apaga y vuelve a encender el core (se pierden registros, no el fichero).
    // En la Pocket la FPGA se reconfigura; aqui se pone a cero lo que en la
    // simulacion conservaria el estado.
    task power_cycle;
        begin
            rebooting = 1;
            force dut.mp1.locked = 1'b0;
            dut.icb.reset_n = 1'b0;
            dut.icb.dataslot_allcomplete = 1'b0;
            #3000;                          // cfg_file ya ha borrado "loaded"
            dut.an_cfg_sent = 1'b0;         // como tras reconfigurar la FPGA
            dut.analogizer.analogizer_config = 32'd0;
            force dut.mp1.locked = 1'b1;
            boot;
            frames = 0; rebooting = 0;
        end
    endtask

    //-------------------------------------------------------------- botones
    localparam K_UP = 0, K_DOWN = 1, K_LEFT = 2, K_RIGHT = 3, K_A = 4,
               K_B = 5, K_X = 6, K_Y = 7, K_L1 = 8, K_R1 = 9, K_SEL = 14, K_START = 15;

    task press(input integer k);
        begin cont1_key = 32'd1 << k; #3000; cont1_key = 0; #3000; end
    endtask
    task press_n(input integer k, input integer n);
        integer i; begin for (i = 0; i < n; i = i + 1) press(k); end
    endtask

    // guarda y atiende a la Pocket hasta que el menu deja de estar "saving"
    task save_and_serve;
        reg [15:0] c; integer i;
        begin
            press(K_START);
            for (i = 0; i < 4000 && dut.u_ui.u_menu.saving; i = i + 1) begin
                service_target(c); #2000;
            end
            check(!dut.u_ui.u_menu.saving, "el guardado no termina");
            #600_000;                                   // un refresco de pantalla
        end
    endtask

    //------------------------------------------------- lectura de la Text RAM
    function [319:0] row_text(input integer r);
        integer c;
        begin
            for (c = 0; c < 40; c = c + 1)
                row_text[319 - 8*c -: 8] = dut.u_ui.u_text.textram[r*40 + c][7:0];
        end
    endfunction

    function [7:0] cell_char(input integer r, input integer c);
        cell_char = dut.u_ui.u_text.textram[r*40 + c][7:0];
    endfunction
    function [3:0] cell_pal(input integer r, input integer c);
        cell_pal = dut.u_ui.u_text.textram[r*40 + c][11:8];
    endfunction

    // el texto aparece en la fila r a partir de la columna c
    function has_text(input integer r, input integer c, input [319:0] s);
        integer i, n; reg [7:0] ch;
        begin
            n = 40;
            while (n > 0 && s[8*n-1 -: 8] == 8'h00) n = n - 1;
            has_text = 1;
            for (i = 0; i < n; i = i + 1) begin
                ch = s[8*(n-i)-1 -: 8];
                if (cell_char(r, c+i) !== ch) has_text = 0;
            end
        end
    endfunction

    // cadena presente en cualquier punto de la fila r
    function has(input integer r, input [319:0] s);
        integer c, n;
        begin
            n = 40;
            while (n > 0 && s[8*n-1 -: 8] == 8'h00) n = n - 1;
            has = 0;
            for (c = 0; c <= 40 - n; c = c + 1) if (has_text(r, c, s)) has = 1;
        end
    endfunction

    // paleta de la celda (rr, cc) de la tarjeta de mando del jugador k
    function [3:0] card_pal(input integer k, input integer rr, input integer cc);
        card_pal = cell_pal(9 + 8*(k/2) + rr, 2 + 18*(k%2) + cc);
    endfunction
    function card_title(input integer k, input [319:0] s);
        card_title = has_text(9 + 8*(k/2), 2 + 18*(k%2) + 6, s);
    endfunction

    // pestana, cursor y fichero compuesto
    `define PAGE   dut.u_ui.u_menu.page
    `define CUR    dut.u_ui.u_menu.cur
    `define NOTICE dut.u_ui.u_menu.notice
    `define WORD   dut.u_ui.u_menu.composed

    //------------------------------------------------------------- captura
    integer fd;
    task capture(input [255:0] name);
        integer x, y, lines;
        reg [23:0] line [0:319];
        reg [1023:0] fn;
        integer i;
        begin
            $sformat(fn, "sim_out/%0s.ppm", name);
            fd = $fopen(fn, "wb");
            $fwrite(fd, "P6\n320 240\n255\n");
            @(posedge video_vs);
            for (y = 0; y < 240; y = y + 1) begin
                x = 0;
                @(posedge video_de);
                while (video_de) begin
                    @(negedge video_rgb_clock);
                    if (video_de) begin
                        if (x < 320) line[x] = video_rgb;
                        x = x + 1;
                        @(posedge video_rgb_clock); #1;
                    end
                end
                check(x == 320, "linea de video con ancho distinto de 320");
                for (i = 0; i < 320; i = i + 1)
                    $fwrite(fd, "%c%c%c", line[i][23:16], line[i][15:8], line[i][7:0]);
            end
            $fclose(fd);
        end
    endtask

    // reglas de video de la APF.  Cada cuadro trae siempre 240 lineas; el numero
    // de HS depende del modo (262/263 NTSC, 312/313 PAL) y solo se exige en los
    // cuadros en los que el modo no ha cambiado.
    reg de_q = 0, vs_q = 0;
    reg [6:0] m_q = 0;                     // {retraso del vertical, modo}
    integer m_stable = 0;
    always @(posedge video_rgb_clock) begin
        since_vs <= since_vs + 1;
        de_q <= video_de;
        // cambiar de modo o de retraso vertical deja un cuadro de otra longitud
        m_q <= {dut.u_ui.u_timing.dly, dut.u_ui.u_timing.m};
        if ({dut.u_ui.u_timing.dly, dut.u_ui.u_timing.m} !== m_q) m_stable <= 0;
        if (video_vs) begin
            if (frames > 1 && !rebooting) begin
                check(de_lines == 240, "lineas activas por cuadro != 240");
                if (m_stable > 1) begin
                    if (!(hs_count == 262 || hs_count == 263 || hs_count == 312 || hs_count == 313))
                        $display("   %0d HS (modo %0d, retraso %0d)", hs_count,
                                 dut.u_ui.u_timing.m, dut.u_ui.u_timing.dly);
                    check(hs_count == 262 || hs_count == 263 || hs_count == 312 || hs_count == 313,
                          "HS por cuadro fuera de lo previsto");
                end
            end
            frames <= frames + 1; last_hs <= hs_count; since_vs <= 0; de_lines <= 0; hs_count <= 0;
            m_stable <= m_stable + 1;
        end else begin
            if (video_hs) begin
                if (since_vs < 3) check(0, "HS antes de 3 ciclos tras VS");
                hs_count <= hs_count + 1;
            end
            if (video_de && !de_q) de_lines <= de_lines + 1;
        end
        if (video_de && (video_hs || video_vs)) check(0, "sync durante DE");
        if (!video_de && video_rgb !== 24'd0 && video_rgb !== 24'dx) check(0, "RGB != 0 fuera de DE");
    end

    //----------------------------------- sincronismo compuesto hacia el DAC
    // anchuras (en ciclos de 48 MHz, 8 por punto) de los pulsos bajos del
    // CSYNC que ve el modulo Analogizer
    integer cs_low = 0, n_eq = 0, n_line = 0, n_broad = 0, n_odd = 0;
    reg     cs_count = 0;
    always @(posedge dut.clk_sys48) begin
        if (dut.analogizer.ANALOGIZER_CSYNC === 1'b0) cs_low <= cs_low + 1;
        else begin
            if (cs_low > 0 && cs_count) begin
                if (cs_low >= 108 && cs_low <= 116)      n_eq    <= n_eq + 1;
                else if (cs_low >= 220 && cs_low <= 228) n_line  <= n_line + 1;
                else if (cs_low > 900)                   n_broad <= n_broad + 1;
                else                                     n_odd   <= n_odd + 1;
            end
            cs_low <= 0;
        end
    end

    // lo mismo en el pin: en RGsB e YPbPr el sincronismo sale hacia el DAC por
    // cart_tran_bank3[0] (lo que acaba en el canal verde / Y)
    integer p_low = 0, p_eq = 0, p_line = 0, p_broad = 0, p_odd = 0;
    always @(posedge dut.clk_sys48) begin
        if (dut.cart_tran_bank3[0] === 1'b0) p_low <= p_low + 1;
        else begin
            if (p_low > 0 && cs_count) begin
                if (p_low >= 108 && p_low <= 116)      p_eq    <= p_eq + 1;
                else if (p_low >= 220 && p_low <= 228) p_line  <= p_line + 1;
                else if (p_low > 900)                  p_broad <= p_broad + 1;
                else                                   p_odd   <= p_odd + 1;
            end
            p_low <= 0;
        end
    end

    //----------------------------------- prueba de sprites: lo que sale al DAC
    // periodo (en ciclos de 48 MHz) de los pulsos de sincronismo de linea en el pin
    integer sp_t = 0, sp_fall = 0, sp_period = 0, sp_px = 0, sp_blank_bad = 0;
    reg     sp_q = 1;
    always @(posedge dut.clk_sys48) begin
        sp_t <= sp_t + 1;
        sp_q <= dut.cart_tran_bank3[0];
        if (sp_q === 1'b1 && dut.cart_tran_bank3[0] === 1'b0) begin
            sp_period <= sp_t - sp_fall; sp_fall <= sp_t;
        end
        // durante la prueba: color en la imagen y negro en el borrado a la entrada del DAC
        if (dut.spr_on48 && dut.analogizer.ANALOGIZER_DE === 1'b1 &&
            {dut.analogizer.R_fix, dut.analogizer.G_fix, dut.analogizer.B_fix} != 24'd0)
            sp_px <= sp_px + 1;
        if (dut.spr_on48 && dut.analogizer.ANALOGIZER_DE === 1'b0 &&
            {dut.analogizer.R_fix, dut.analogizer.G_fix, dut.analogizer.B_fix} != 24'd0)
            sp_blank_bad <= sp_blank_bad + 1;
    end
    task sync_window;                    // cuenta los pulsos del pin durante 34 ms
        begin
            cs_count = 0; #100_000;
            p_eq = 0; p_line = 0; p_broad = 0; p_odd = 0; sp_px = 0; sp_blank_bad = 0;
            cs_count = 1; #34_000_000; cs_count = 0;
        end
    endtask

    //------------------------------------------------------------ escenarios
    function [31:0] file_le(input dummy);
        file_le = {fbytes[3], fbytes[2], fbytes[1], fbytes[0]};
    endfunction

    function [31:0] jt_be(input dummy);
        jt_be = {jbytes[0], jbytes[1], jbytes[2], jbytes[3]};
    endfunction

    // formula de la herramienta oficial
    function [31:0] official(input integer ena, input integer blank, input integer osd,
                             input integer snac, input integer asg, input integer video,
                             input integer region);
        official = (region << 16) | (osd << 15) | (blank << 14) | (video << 10) |
                   (asg << 6) | (ena << 5) | snac;
    endfunction

    // un paquete del raton tal como lo entrega el modulo SNAC
    task mouse_packet(input [2:0] btn, input integer dx, input integer dy, input integer dz);
        begin
            @(negedge dut.clk_sys48);
            dut.analogizer.snac.t_mouse_btn = btn;
            dut.analogizer.snac.t_dx = dx;
            dut.analogizer.snac.t_dy = dy;
            dut.analogizer.snac.t_dz = dz;
            dut.analogizer.snac.t_mouse_valid = 1;
            @(negedge dut.clk_sys48);
            dut.analogizer.snac.t_mouse_valid = 0;
        end
    endtask

    reg [15:0] c;
    integer i, k;
    // pulsa y, si sale un aviso, lo acepta con A
    task accept_notice; begin if (`NOTICE != 0) press(K_A); end endtask

    initial begin
        repeat (5) @(posedge clk_74a);

        $display("== 1. Sin fichero: valores por defecto, seleccion y primer guardado");
        ver_resumen = 1; boot; ver_resumen = 0;
        #600_000;
        check(has(4, "analogizer.bin NOT FOUND") && has(17, "Press START to create the file"),
              "resumen sin fichero");
        capture("00_resumen_sin_fichero");
        press(K_A); #600_000;
        check(has(28, "NO FILE: PRESS START"), "estado sin fichero");
        check(has(28, "20000000"), "bytes por defecto");
        check(has(7, "VIDEO OUTPUT") && `PAGE == 0 && `CUR == 0, "pestana y cursor iniciales");
        check(cell_pal(9, 5) == 4, "cursor resaltado en la primera opcion");
        check(dut.analogizer.i_ena === 1'b0 && dut.analogizer.analogizer_config === 32'd0,
              "sin fichero: Analogizer apagado");
        capture("01_sin_fichero");

        press_n(K_DOWN, 3); press(K_A);                  // Y/C NTSC (SOG sigue OFF)
        check(`NOTICE == 0 && `WORD[13:10] == 3, "Y/C NTSC sin aviso");
        press(K_R1); press(K_UP); press(K_A);            // SNAC: N64 (ultima)
        #600_000;
        check(`NOTICE == 1, "aviso al cambiar de mando");
        check(has(11, "NEW SNAC CONTROLLER") && has(14, "Unplug ALL the controllers"), "texto del aviso");
        press(K_A);
        check(`NOTICE == 0 && `WORD[4:0] == 5'h15, "N64 elegido");
        press(K_R1); press_n(K_DOWN, 2); press(K_A);     // puertos 1,2 -> P1,P2
        press(K_R1); press(K_DOWN); press(K_A);          // Auto>PAL
        press(K_R1); press_n(K_DOWN, 2); press(K_A);     // OSD en Analogizer
        #600_000;
        check(has(28, "NO FILE: PRESS START"), "sigue sin fichero");
        save_and_serve;
        check(n_open == 1 && n_write == 1, "un open y un write");
        check(fexists && fsize == 4, "fichero de 4 bytes");
        check(file_le(0) === official(1, 0, 1, 'h15, 2, 3, 1), "bytes = formula oficial");
        check(!jexists, "crtcfg.bin no se toca");
        check(has(28, "SAVED OK - YOU CAN QUIT"), "estado SAVED OK");
        $display("   analogizer.bin = %02x %02x %02x %02x", fbytes[0], fbytes[1], fbytes[2], fbytes[3]);

        $display("== 2. Reinicio: carga del fichero y modificacion");
        power_cycle;
        #600_000;
        check(has(28, "FILE LOADED"), "estado FILE LOADED");
        check(`WORD === official(1, 0, 1, 'h15, 2, 3, 1), "menu premarcado con el fichero");
        check(`CUR == 0, "al arrancar, cursor en la primera opcion");
        check(dut.analogizer.i_ena === 1'b1, "Analogizer activo");
        check(dut.analogizer.analogizer_config[13:10] === 4'd3, "tipo de video 3");
        check(dut.analogizer.PALFLAG === 1'b0, "NTSC");
        check(dut.analogizer.analogizer_config[4:0] === 5'd0 && dut.analogizer.analogizer_config[9:6] === 4'd0 &&
              dut.u_cfg.file_word[4:0] === 5'h15, "SNAC a cero aunque el fichero diga N64");
        press_n(K_DOWN, 9); press(K_A);                  // SC HQ2x (9)
        accept_notice; #600_000;
        check(has(28, "NOT SAVED: PRESS START"), "estado NOT SAVED");
        check(dut.analogizer.analogizer_config[13:10] === 4'd3, "la salida no cambia en caliente");
        save_and_serve;
        check(file_le(0) === official(1, 0, 1, 'h15, 2, 9, 1), "guardado HQ2x");
        check(!jexists, "crtcfg.bin sigue sin crearse");

        $display("== 3. Errores de la Pocket");
        press(K_UP); press(K_A); accept_notice;          // SC 75%
        inj_open = 4; save_and_serve; inj_open = -1;
        check(has(28, "ERROR 4 OPENING FILE"), "error al abrir");
        check(n_write == 2, "tras fallar open no se escribe");
        inj_write = 2; save_and_serve; inj_write = -1;
        check(has(28, "ERROR 2 WRITING FILE"), "error al escribir");
        check(dut.u_cfg.file_word === official(1, 0, 1, 'h15, 2, 9, 1), "file_word sin cambios");
        inj_mute = 1;
        press(K_START);
        #6_000_000;
        check(has(28, "NO REPLY FROM POCKET"), "timeout");
        // la Pocket contesta tarde al comando pendiente: no debe afectar
        inj_mute = 0;
        service_target(c); #20_000;
        save_and_serve;
        check(has(28, "SAVED OK"), "recupera tras errores");
        check(file_le(0) === official(1, 0, 1, 'h15, 2, 8, 1), "guardado SC 75%");
        check(!jexists, "crtcfg.bin no se ha creado");

        $display("== 4. Reglas de la herramienta oficial");
        press(K_R1); press(K_A); accept_notice;          // SNAC: None (primera)
        save_and_serve;
        check(file_le(0) === official(1, 0, 1, 0, 0, 8, 1), "SNAC None => asignacion 0");
        press_n(K_R1, 3); press(K_A);                    // SETUP: desactivar Analogizer
        save_and_serve;
        check(file_le(0) === 32'd0 && !jexists, "Analogizer off => 00 00 00 00, sin tocar crtcfg.bin");

        $display("== 5. Fichero escrito por la herramienta oficial (todas las opciones)");
        {fbytes[3], fbytes[2], fbytes[1], fbytes[0]} = official(1, 1, 0, 'h13, 5, 4, 5);
        fexists = 1; fsize = 4;
        {jbytes[0], jbytes[1], jbytes[2], jbytes[3]} = 32'h8200_3000;   // jtcores: RGBS + SNES
        jexists = 1; jsize = 4;
        ver_resumen = 1; power_cycle; ver_resumen = 0; #600_000;
        check(has(4, "YOUR analogizer.bin") && has(9, "ENABLED"), "resumen del fichero");
        check(has(10, "Y/C PAL") && has(12, "PlayStation analog"), "resumen: video y SNAC");
        check(has(14, "Ports 1-4 to P1-P4") && has(15, "Force other"), "resumen: mandos y region");
        check(has(16, "OFF") && has(17, "OFF") && has(18, "73 51 05 00"), "resumen: LCD, OSD y bytes");
        check(has(20, "RGBS") && has(21, "SNES") && has(22, "82 00 30 00"), "resumen: crtcfg.bin");
        capture("00_resumen_con_fichero");
        press(K_A); #600_000;
        check(has(28, "FILE LOADED"), "cargado");
        check(`WORD === official(1, 1, 0, 'h13, 5, 4, 5), "todas las opciones reflejadas");
        check(dut.analogizer.PALFLAG === 1'b1 && dut.analogizer.analogizer_config[13:10] === 4'd4, "PAL");
        check(dut.u_ui.u_menu.jt_composed === 32'h8200_3000, "crtcfg.bin cargado");
        jexists = 0;

        $display("== 6. El cursor vuelve a la primera opcion al cambiar de pestana");
        press_n(K_DOWN, 3);
        check(`CUR == 3, "cursor baja 3");
        press(K_R1); check(`PAGE == 1 && `CUR == 0, "SNAC: cursor en la primera");
        press(K_DOWN); press(K_L1);
        check(`PAGE == 0 && `CUR == 0, "de vuelta a video: cursor en la primera");

        //----------------------------------------------------------------- PADS
        $display("== 7. Prueba de mandos con N64 (modelos de mando en los pines)");
        pad0.status = 32'h8000_3CEC;      // A, stick +60,-20
        pad1.present = 1'b0;
        pad2.status = 32'h1021_0000;      // Start, L, C-derecha
        pad3.status = 32'h4000_0000;      // B
        {fbytes[3], fbytes[2], fbytes[1], fbytes[0]} = official(1, 0, 0, 'h15, 2, 0, 0);
        fexists = 1; fsize = 4; n_write = 0;
        power_cycle; #600_000;
        press_n(K_R1, 5); #600_000;
        check(`PAGE == 5 && has(7, "PAD TEST"), "pestana PADS");
        check(has(8, "Nintendo 64"), "nombre del mando");
        check(has(26, "A: TEST (UNPLUG SNAC PADS FIRST)"), "aviso de inicio");
        check(card_title(0, "SNAC 1") && card_title(1, "SNAC 2"), "jugadores 1 y 2");
        check(card_title(2, "------") && card_title(3, "------"), "jugadores sin mando");
        check(dut.jb48 === 1'b0 && pad0.cmds_ok == 0 && pad0.cmds_bad == 0, "sin A no se sondea");
        check(dut.analogizer.analogizer_config[4:0] === 5'd0, "sin A: SNAC a cero");

        press(K_A); #600_000;
        check(`NOTICE == 2 && has(11, "BEFORE THE PAD TEST"), "aviso: quitar mandos");
        check(dut.jb48 === 1'b0 && pad0.cmds_ok == 0, "con el aviso aun no se sondea");
        press(K_A); #20_000_000;
        check(dut.jb48 === 1'b1 && dut.analogizer.i_ena === 1'b1, "Joybus activo");
        check(dut.analogizer.analogizer_config[4:0] === 5'd0, "N64 no se pasa al modulo SNAC");
        check(dut.analogizer.analogizer_config[9:6] === 4'd2, "asignacion en el modulo");
        check(pad0.cmds_ok >= 3 && pad0.cmds_bad == 0 && pad0.timing_bad == 0, "comandos Joybus correctos (1)");
        check(pad2.cmds_ok >= 3 && pad2.cmds_bad == 0 && pad3.cmds_bad == 0, "comandos Joybus correctos (3,4)");
        check(has(26, "1 OK  2 --  3 OK  4 OK"), "puertos presentes");
        check(card_pal(0, 4, 14) == 1 && card_pal(0, 5, 13) == 3, "P1: A pulsado, B no");
        check(card_pal(1, 4, 14) != 1 && card_pal(1, 5, 13) != 1, "P2: sin mando");
        check(has(15, "+060,-020"), "stick del puerto 1");
        check(has(28, "SNAC ON: CHECK ADAPTER"), "estado SNAC ON");
        check(has(27, "SELECT + LEFT/RIGHT: leave the test"), "como salir");

        cont3_key = {4'd2, 28'h0000010}; #600_000;          // mando del Dock en cont3, boton A
        check(card_title(2, "DOCK 3") && card_pal(2, 4, 14) == 1, "P3 recibe el mando del Dock");
        press(K_START); press(K_UP); press(K_L1); press(K_R1); #600_000;
        check(n_write == 0 && `PAGE == 5 && dut.u_ui.u_menu.pad_on, "durante la prueba no se navega ni se graba");
        capture("02_pads_n64");
        cont3_key = 0;
        cont1_key = (32'd1 << K_SEL) | (32'd1 << K_LEFT); #3000; cont1_key = 0; #600_000;
        check(`NOTICE == 3 && dut.u_ui.u_menu.pad_on, "al salir pide desenchufar antes");
        press(K_A); #600_000;
        check(`PAGE == 4 && !dut.u_ui.u_menu.pad_on, "A detiene la prueba y sale");
        check(dut.jb48 === 1'b0 && dut.analogizer.analogizer_config[4:0] === 5'd0 &&
              dut.analogizer.analogizer_config[9:6] === 4'd0, "al salir, SNAC apagado");
        #1_000_000; i = pad0.cmds_ok; #12_000_000;
        check(pad0.cmds_ok == i, "al salir no se sigue sondeando");

        $display("== 7b. Adaptador del modulo SNAC (DB15), asignacion cruzada");
        press_n(K_L1, 3); press(K_DOWN); press(K_A);        // SNAC: DB15
        check(`NOTICE == 1, "aviso al pasar de N64 a DB15");
        press(K_A);
        press(K_R1); press_n(K_DOWN, 3); press(K_A);        // asignacion 3: cruzada
        press_n(K_R1, 3); #600_000;
        dut.analogizer.snac.t_p1 = 16'h0010;                // puerto 1: A
        dut.analogizer.snac.t_p2 = 16'h0001;                // puerto 2: arriba
        press(K_A); press(K_A); #600_000;
        check(dut.analogizer.analogizer_config[4:0] === 5'h01 && dut.jb48 === 1'b0, "DB15 en el modulo");
        check(card_title(0, "SNAC 2") && card_title(1, "SNAC 1"), "puertos cruzados");
        check(card_pal(0, 3, 3) == 1 && card_pal(0, 4, 14) == 3, "P1 recibe el puerto 2 (arriba)");
        check(card_pal(1, 4, 14) == 1 && card_pal(1, 3, 3) == 3, "P2 recibe el puerto 1 (A)");
        cont1_key = (32'd1 << K_SEL) | (32'd1 << K_RIGHT); #3000; cont1_key = 0; #3000;
        press(K_A); #600_000;
        check(`PAGE == 6 && dut.analogizer.analogizer_config[4:0] === 5'd0, "salida a la derecha");

        $display("== 7c. Teclado y raton PS/2");
        {fbytes[3], fbytes[2], fbytes[1], fbytes[0]} = official(1, 0, 0, 'h0F, 0, 0, 0);
        power_cycle; #600_000;
        press_n(K_R1, 5); #600_000;
        check(!has(26, "MOUSE"), "sin prueba no se muestra el raton");
        press(K_A); press(K_A); #600_000;
        check(dut.u_ui.u_menu.pad_on && dut.analogizer.analogizer_config[4:0] === 5'h0F, "PS/2 en el modulo");
        check(has(26, "MOUSE --"), "sin raton detectado");
        dut.analogizer.snac.t_ps2 = 8'h1C;
        dut.analogizer.snac.t_ps2_new = 1; #100; dut.analogizer.snac.t_ps2_new = 0; #600_000;
        check(has_text(26, 2, "KEY 1C"), "codigo de tecla");
        dut.analogizer.snac.t_mouse_ready = 1; #600_000;
        check(has_text(26, 2, "KEY 1C  MOUSE X+000 Y+000 W+000  L M R"), "raton listo");
        mouse_packet(3'b001, 50, -20, 1); #600_000;
        check(has_text(26, 2, "KEY 1C  MOUSE X+050 Y-020 W+001  L M R"), "primer paquete");
        check(cell_pal(26, 35) == 1 && cell_pal(26, 37) == 5 && cell_pal(26, 39) == 5, "boton izquierdo");
        mouse_packet(3'b100, 100, -127, -3); #600_000;
        check(has_text(26, 2, "KEY 1C  MOUSE X+127 Y-128 W-002  L M R"), "limites");
        check(cell_pal(26, 35) == 5 && cell_pal(26, 37) == 1 && cell_pal(26, 39) == 5, "boton central");
        capture("03_pads_ps2");
        mouse_packet(3'b010, 5, 5, 0); #600_000;
        check(has_text(26, 2, "KEY 1C  MOUSE X+000 Y+000 W+000"), "boton derecho: a cero");
        check(cell_pal(26, 39) == 1, "boton derecho");
        mouse_packet(3'b000, -7, 9, 0); #600_000;
        dut.analogizer.snac.t_mouse_ready = 0; #600_000;
        check(has(26, "MOUSE --"), "raton desenchufado");
        dut.analogizer.snac.t_mouse_ready = 1; #600_000;
        check(has_text(26, 2, "KEY 1C  MOUSE X+000 Y+000 W+000"), "al volver empieza de cero");
        cont1_key = (32'd1 << K_SEL) | (32'd1 << K_RIGHT); #3000; cont1_key = 0; #3000;
        press(K_A); #600_000;
        check(!dut.u_ui.u_menu.pad_on && !has(26, "MOUSE"), "al salir se quita");
        dut.analogizer.snac.t_mouse_ready = 0;

        //----------------------------------------------------------------- CRT
        $display("== 8. Prueba de video");
        {fbytes[3], fbytes[2], fbytes[1], fbytes[0]} = official(1, 0, 0, 0, 0, 0, 0);
        power_cycle; #600_000;
        press_n(K_L1, 2); #600_000;                         // desde VIDEO, hacia atras
        check(`PAGE == 6 && has(7, "CRT TEST"), "pestana CRT");
        check(has(19, "CORE 240p"), "temporizacion de partida");
        check(has(22, "OUTPUT AS WHEN THE CORE STARTED"), "sin prueba");
        press_n(K_DOWN, 2); press(K_A); #600_000;           // YPbPr: cambia el SOG
        check(`NOTICE == 4 && has(11, "VIDEO MODE CHANGE") && has(14, "Set the SOG switch to") &&
              has(14, "ON") && has(16, "stays at 15 kHz"), "pide el SOG antes");
        check(dut.analogizer.analogizer_config[13:10] === 4'd0, "aun sin cambiar");
        press(K_A); #600_000;
        check(dut.analogizer.analogizer_config[13:10] === 4'd2 && dut.analogizer.i_ena === 1'b1, "modo en caliente");
        check(has(20, "YPbPr component") && has(22, "REVERTS IN"), "cuenta atras");
        press(K_A); #600_000;
        check(!dut.u_ui.u_menu.counting, "confirmado");
        press_n(K_DOWN, 3); press(K_A); #600_000;           // SC 0 %: 31 kHz y SOG OFF
        check(`NOTICE == 4 && has(14, "OFF") && has(16, "changes to 31 kHz") && has(18, "can damage"),
              "pide confirmacion");
        check(dut.analogizer.analogizer_config[13:10] === 4'd2, "aun sin 31 kHz");
        press(K_A); #600_000;
        check(dut.analogizer.analogizer_config[13:10] === 4'd5, "31 kHz tras aceptar");
        #260_000_000;                                       // 10 "segundos" de 20 ms
        check(dut.analogizer.analogizer_config[13:10] === 4'd2, "se deshace solo");
        check(`NOTICE == 4 && has(14, "ON") && has(16, "changes to 15 kHz"), "y avisa de volver");
        press(K_A); #600_000;
        check(`NOTICE == 0, "aviso cerrado");

        // temporizaciones: X = NTSC 240p, 480i, PAL 288p, 576i
        press(K_X); press(K_A); #40_000_000;
        check(has(19, "NTSC 240p") && dut.u_ui.u_timing.m == 1 && last_hs == 262, "NTSC 240p");
        n_eq = 0; n_line = 0; n_broad = 0; n_odd = 0; cs_count = 1; #50_000_000; cs_count = 0;
        check(n_eq >= 30 && n_broad >= 15 && n_line > 700 && n_odd == 0, "CSYNC normalizado en el modulo");
        $display("   pin de sync en YPbPr, NTSC 240p: %0d pulsos de linea, %0d de igualacion, %0d anchos, %0d raros",
                 p_line, p_eq, p_broad, p_odd);
        check(p_eq >= 30 && p_broad >= 15 && p_line > 700 && p_odd == 0, "sync YPbPr normalizado en el pin");
        press(K_X); press(K_A); #60_000_000;
        check(has(19, "NTSC 480i") && dut.u_ui.u_timing.m == 2 && (last_hs == 262 || last_hs == 263), "480i");
        press(K_X); press(K_A); #60_000_000;
        check(has(19, "PAL") && dut.u_ui.u_timing.m == 3 && last_hs == 312, "PAL 288p: 312 lineas");
        press(K_X); press(K_A); #60_000_000;
        check(dut.u_ui.u_timing.m == 4 && (last_hs == 312 || last_hs == 313), "PAL 576i");
        press(K_X); press(K_A); #80_000_000;
        check(dut.u_ui.u_timing.m == 0 && last_hs == 262, "vuelta a la del menu");
        check(!dut.u_ui.u_menu.counting, "A confirma la temporizacion elegida con X");

        press(K_B); #600_000;
        check(dut.u_ui.u_menu.pat_on, "cartas a pantalla completa");
        check(has(27, "YPbPr component") && has(28, "L/R PATTERN"), "rotulo");
        capture("03_barras");
        press(K_B); #600_000;
        check(!dut.u_ui.u_menu.pat_on && `PAGE == 6, "B vuelve al menu");

        press(K_DOWN); press(K_A); press(K_A); press(K_A); press(K_Y); #600_000;    // Y/C NTSC, marcar
        check(dut.u_ui.u_menu.video == 3, "Y marca el modo probado");
        check(has(28, "NOT SAVED: PRESS START"), "queda por grabar");
        press(K_R1); accept_notice; #600_000;
        check(`PAGE == 7 && dut.analogizer.analogizer_config[13:10] === 4'd0 && !dut.u_ui.u_menu.vt_on,
              "al salir vuelve la salida de arranque");

        //----------------------------------------------------------------- GunCon
        $display("== 9. GunCon: ordenes al Analogizer y sincronismo por el puerto link");
        {fbytes[3], fbytes[2], fbytes[1], fbytes[0]} = official(1, 0, 0, 'h11, 0, 0, 0);
        fexists = 1; fsize = 4;
        power_cycle; #600_000;
        press_n(K_R1, 5); #600_000;
        check(`PAGE == 5 && has(26, "Y: G-CON45 GUN TEST"), "pista de la GunCon en PADS");
        check(dut.port_tran_so_dir === 1'b0, "el puerto link, libre");
        press(K_Y); #600_000;
        check(`NOTICE == 5 && has(11, "G-CON45 LIGHT GUN TEST"), "aviso de la GunCon");
        press(K_A); #80_000_000;
        check(dut.u_ui.u_menu.gun_on && has(2, "G-CON45 TEST"), "pantalla de la GunCon");
        check(dut.analogizer.analogizer_config[5:0] === 6'h31, "SNAC PSX activado");
        check(dut.analogizer.analogizer_config[13:10] === 4'd0, "mismo video (RGBS)");
        check(dut.analogizer.snac.i_gun_ena === 1'b1 && dut.analogizer.snac.conf_AB === 1'b1,
              "modo GunCon en el modulo SNAC, conf. B");
        check(dut.u_ui.u_timing.m == 1 && last_hs == 262, "NTSC 240p");
        k = dut.analogizer.snac.t_gun_done; i = 0;
        repeat (6000) begin                       // 100 ms: unos 6 cuadros
            #16_667;
            if (dut.analogizer.snac.t_gun_done !== k[0]) begin k = dut.analogizer.snac.t_gun_done; i = i + 1; end
        end
        check(i >= 5 && i <= 7, "un sondeo por cuadro");
        check(has(4, "STATUS  OK") && has(8, "00200") && has(8, "00100"), "medida en pantalla");
        // el sincronismo del link: colector abierto, activo a nivel bajo
        n_line = 0; n_broad = 0; n_odd = 0;
        for (i = 0; i < 600; i = i + 1) begin
            @(posedge dut.port_tran_so_dir); k = $time;
            check(dut.port_tran_so === 1'b0, "al conducir, SO a cero");
            @(negedge dut.port_tran_so_dir); k = $time - k;
            if (k > 4_500 && k < 4_900) n_line = n_line + 1;        // HSYNC
            else if (k > 50_000 && k < 66_000) n_broad = n_broad + 1; // vertical
            else n_odd = n_odd + 1;
        end
        check(n_line > 570 && n_broad >= 4 && n_odd == 0, "HS xnor VS en el puerto link");
        press(K_B); #600_000;
        check(`NOTICE == 3, "B pide desenchufar");
        press(K_A); #80_000_000;
        check(!dut.u_ui.u_menu.gun_on && `PAGE == 5, "vuelta a PADS");
        check(dut.analogizer.analogizer_config[4:0] === 5'd0, "SNAC a cero al salir");
        check(dut.port_tran_so_dir === 1'b0, "el puerto link, libre otra vez");

        //------------------------------------------------- menu de la Pocket
        $display("== 10. Ajustes del menu de la Pocket (interact.json)");
        begin : opciones
            integer n;
            reg [31:0] def [0:8];
            def[0] = 0; def[1] = 0; def[2] = 0; def[3] = 9; def[4] = 0;
            def[5] = 0; def[6] = 0; def[7] = 204; def[8] = 0;
            for (n = 0; n < 9; n = n + 1) begin
                reg32(32'h2000_0000 + 4*n, opt_v);
                check(opt_v === def[n], "valor de fabrica");
            end
        end
        bus_write(32'h2000_000C, 32'd10);  reg32(32'h2000_000C, opt_v);
        check(opt_v === 32'd10, "escribir y leer VSync NTSC");
        bus_write(32'h2000_000C, 32'd99);  reg32(32'h2000_000C, opt_v);
        check(opt_v === 32'd12, "VSync recortado a 12");
        bus_write(32'h2000_0014, 32'hFFFF_FFEC); reg32(32'h2000_0014, opt_v);
        check(opt_v === 32'hFFFF_FFEC, "calibracion negativa (-20)");
        bus_write(32'h2000_0018, 32'hFFFF_F000); reg32(32'h2000_0018, opt_v);
        check(opt_v === 32'hFFFF_FF80, "calibracion recortada a -128");
        #100_000;
        check($signed(dut.u_opt.cal_x) == -20 && $signed(dut.u_opt.cal_y) == -128 &&
              dut.u_opt.vs_ntsc == 12, "los valores llegan a clk_vid");
        bus_write(32'h2000_0000, 32'd1);
        bus_write(32'h2000_0020, 32'd1);   reg32(32'h2000_000C, opt_v);
        check(opt_v === 32'd9, "restaurar la pistola");
        reg32(32'h2000_0014, opt_v); check(opt_v === 32'd0, "restaurar la calibracion");
        reg32(32'h2000_0000, opt_v); check(opt_v === 32'd1, "restaurar no toca la TV");
        bus_write(32'h2000_0000, 32'd0);

        $display("   con el menu abierto los botones no llegan");
        power_cycle; #600_000;
        host_cmd(16'h00B0, 32'd1, 0);
        press(K_R1); #600_000;
        check(`PAGE == 0, "boton con el menu abierto");
        cont1_key = 32'd1 << K_R1; #3000;
        host_cmd(16'h00B0, 32'd0, 0); #600_000;
        check(`PAGE == 0, "boton mantenido al cerrar el menu");
        cont1_key = 0; #3000;
        press(K_R1); #600_000;
        check(`PAGE == 1, "tras soltar, el boton vuelve a valer");

        $display("   valores guardados puestos antes de soltar el reset");
        persist = 1;
        power_cycle; #80_000_000;
        check(dut.u_ui.u_timing.m == 3 && last_hs == 312, "arranca a 50 Hz");
        press_n(K_R1, 5); #600_000; press(K_Y); #600_000; press(K_A); #80_000_000;
        check(dut.u_ui.u_menu.gun_on && dut.u_ui.u_menu.gun_pal &&
              dut.u_ui.u_menu.gun_vs_dly == 3, "prueba en PAL con el VSync guardado");
        reg32(32'h2000_0014, opt_v);
        check(opt_v === 32'hFFFF_FFF9, "calibracion guardada");
        press(K_UP); #600_000; reg32(32'h2000_0010, opt_v);
        check(opt_v === 32'd4, "la Pocket lee lo cambiado con los botones");
        persist = 0;

        $display("== 11. jtcores: pestana JT, crtcfg.bin por separado");
        {fbytes[3], fbytes[2], fbytes[1], fbytes[0]} = official(1, 0, 0, 'h11, 0, 2, 0);   // YPbPr + PSX
        fexists = 1; fsize = 4; jexists = 0;
        ver_resumen = 1; power_cycle; ver_resumen = 0; #600_000;
        check(has(20, "Not found: save it in the JT tab"), "resumen sin crtcfg.bin");
        press(K_A); #600_000;
        check(has(28, "FILE LOADED"), "en VIDEO no se menciona crtcfg.bin");
        n_open = 0; n_write = 0; save_and_serve;
        check(n_open == 1 && n_write == 1 && !jexists, "START en VIDEO solo graba analogizer.bin");
        press(K_L1); #600_000;
        check(`PAGE == 7 && has(7, "JTCORES") && !has(7, "crtcfg"), "pestana JT");
        check(dut.u_ui.u_menu.jt_vsel == 0 && dut.u_ui.u_menu.jt_ssel == 0,
              "valores propios, no los de VIDEO y SNAC");
        check(has(20, "/Assets/jtpatreon/common/crtcfg.bin") && has(22, "OFF") && !has(27, "save"),
              "ruta a la vista y sin ayuda generica");
        check(has(28, "NO crtcfg.bin: START") && has(28, "82000000"), "estado y bytes sin crtcfg.bin");
        n_open = 0; n_write = 0; save_and_serve;
        check(n_open == 1 && n_write == 1 && jt_be(0) === 32'h8200_0000, "START en JT crea solo crtcfg.bin");
        press_n(K_DOWN, 2); press(K_A); #600_000;        // video: YPbPr
        check(`NOTICE == 4 && has(11, "VIDEO MODE CHANGE") && has(14, "Set the SOG switch to"),
              "JT: avisa del SOG");
        press(K_A);
        press_n(K_DOWN, 17); press(K_A); #600_000;       // SNAC: PlayStation
        save_and_serve;
        check(jt_be(0) === 32'hA081_0000, "crtcfg.bin = a0 81 00 00");
        check(file_le(0) === official(1, 0, 0, 'h11, 0, 2, 0), "analogizer.bin igual");
        check(has(28, "SAVED OK - YOU CAN QUIT"), "guardado");
        press(K_DOWN); press(K_A); accept_notice;        // video: RGBS
        press_n(K_DOWN, 13); press(K_A); #600_000;       // SNAC: SNES
        check(has(22, "OFF") && cell_char(22, 30) === 8'hA1, "interruptores: SOG off, A/B en A");
        capture("04_jtcores");
        inj_open_jt = 3; save_and_serve; inj_open_jt = -1;
        check(has(28, "ERROR 3 ON crtcfg.bin") && jt_be(0) === 32'hA081_0000, "falla crtcfg.bin");
        save_and_serve;
        check(jt_be(0) === 32'h8200_3000, "RGBS + SNES = 82 00 30 00");
        $display("   crtcfg.bin = %02x %02x %02x %02x", jbytes[0], jbytes[1], jbytes[2], jbytes[3]);
        power_cycle; #600_000;
        check(has(28, "FILE LOADED") && dut.u_ui.u_menu.jt_vsel == 0 && dut.u_ui.u_menu.jt_ssel == 3,
              "al volver a arrancar se respetan");
        check(dut.analogizer.analogizer_config[13:10] === 4'd2 && dut.analogizer.i_ena === 1'b1,
              "este core sigue con analogizer.bin");
        press_n(K_R1, 3); press(K_DOWN); press(K_A);     // REG: cambia analogizer.bin
        press_n(K_L1, 4); press(K_DOWN); press(K_A); accept_notice;   // JT: RGsB
        n_open = 0; n_write = 0; save_and_serve;
        check(n_open == 2 && n_write == 2, "cambiados los dos: dos open y dos write");
        check(file_le(0) === official(1, 0, 0, 'h11, 0, 2, 1) && jt_be(0) === 32'hC080_3000,
              "cada uno con lo suyo");

        $display("== 12. Prueba de sprites con el video activo (YPbPr) hasta los pines del DAC");
        press(K_L1); press(K_UP); press(K_A); #30_000_000;   // CRT, ultima opcion
        check(`PAGE == 6 && `CUR == 10 && `NOTICE == 0, "opcion de sprites, sin avisos");
        #30_000_000;
        check(dut.u_ui.u_menu.spr_on === 1'b1 && dut.spr_on48 === 1'b1, "prueba de sprites en marcha");
        // la salida esta a 50 Hz desde la seccion 10: empieza en PAL 288p con el video activo
        check(dut.u_ui.u_menu.spr_sel == 2 && dut.u_ui.u_menu.spr_v == 4'd2, "empieza en PAL 288p con el video activo");
        check(dut.analogizer.analogizer_config[13:10] === 4'd2 && dut.analogizer.i_ena === 1'b1,
              "sigue en YPbPr y con el Analogizer activo");
        sync_window;
        $display("   PAL 288p: eq %0d, linea %0d, anchos %0d, otros %0d; %0d ciclos/linea",
                 p_eq, p_line, p_broad, p_odd, sp_period);
        check(p_odd == 0 && p_eq >= 10 && p_broad >= 5 && p_line > 400, "sincronismo PAL 288p en el pin");
        check(sp_period == 384 * 8, "linea de PAL 288p");
        check(sp_px > 100_000 && sp_blank_bad == 0, "imagen y borrado en PAL 288p");

        press(K_RIGHT); #60_000_000;                           // PAL 576i
        check(dut.u_ui.u_menu.spr_sel == 3 && `NOTICE == 0 && !dut.u_ui.u_menu.counting, "PAL 576i");
        sync_window;
        $display("   PAL 576i: eq %0d, linea %0d, anchos %0d, otros %0d; %0d ciclos/linea",
                 p_eq, p_line, p_broad, p_odd, sp_period);
        check(p_odd == 0 && p_eq >= 10 && p_broad >= 5 && p_line > 400, "sincronismo PAL 576i en el pin");
        check(sp_period == 384 * 8, "linea de PAL 576i");
        check(sp_px > 100_000 && sp_blank_bad == 0, "imagen y borrado en PAL 576i");

        press(K_RIGHT); #60_000_000;                           // NTSC 240p
        check(dut.u_ui.u_menu.spr_sel == 0 && `NOTICE == 0 && !dut.u_ui.u_menu.counting, "NTSC 240p");
        sync_window;
        $display("   NTSC 240p: eq %0d, linea %0d, anchos %0d, otros %0d; %0d ciclos/linea",
                 p_eq, p_line, p_broad, p_odd, sp_period);
        check(p_odd == 0 && p_eq >= 10 && p_broad >= 5 && p_line > 400, "sincronismo NTSC 240p en el pin");
        check(sp_period == 381 * 8, "linea de NTSC 240p");
        check(sp_px > 100_000 && sp_blank_bad == 0, "imagen y borrado en NTSC 240p");

        press(K_RIGHT); #60_000_000;                           // NTSC 480i
        check(dut.u_ui.u_menu.spr_sel == 1 && `NOTICE == 0 && !dut.u_ui.u_menu.counting, "NTSC 480i");
        sync_window;
        $display("   NTSC 480i: eq %0d, linea %0d, anchos %0d, otros %0d; %0d ciclos/linea",
                 p_eq, p_line, p_broad, p_odd, sp_period);
        check(p_odd == 0 && p_eq >= 10 && p_broad >= 5 && p_line > 400, "sincronismo NTSC 480i en el pin");
        check(sp_period == 381 * 8, "linea de NTSC 480i");
        check(sp_px > 100_000 && sp_blank_bad == 0, "imagen y borrado en NTSC 480i");

        press(K_B); #30_000_000;
        check(dut.u_ui.u_menu.spr_on === 1'b0 && dut.spr_on48 === 1'b0 && `NOTICE == 0, "sale de la prueba sin avisos");
        check(dut.analogizer.analogizer_config[13:10] === 4'd2, "el video sigue siendo YPbPr");
        sync_window;
        check(p_odd == 0 && p_line > 400, "vuelve el video del menu");

        $display("%0d comprobaciones, %0d fallos", checks, errors);
        $finish;
    end

    initial if ($test$plusargs("trace")) forever begin
        #100_000;
        $display("t=%0t ss=%b n_open=%0d checks=%0d errors=%0d cfg_state=%0d saving=%b boot=%h", $time,
                 phy_spiss, n_open, checks, errors, dut.u_cfg.st, dut.u_ui.u_menu.saving, dut.icb.host_0);
    end

    initial begin
        #(64'd9_000_000_000);
        $display("TIMEOUT global"); $finish;
    end
endmodule
`default_nettype wire
