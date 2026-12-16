//------------------------------------------------------------------------------
// tb_gun.sv - Prueba de la GunCon de principio a fin: ui_top (menu, video y
// gun_test) + modulo SNAC real del Analogizer + modelo de la pistola, que mide
// el haz con el sincronismo del puerto link y ve el brillo que hay en pantalla.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module tb_gun;
    reg clk48 = 0, clk_vid = 0, rst = 1;
    always #10.416667 clk48 = ~clk48;
    initial begin #10.416667; forever #83.333333 clk_vid = ~clk_vid; end

    reg [15:0] keys = 0;
    reg [31:0] file_word = 32'h0000_0031;      // Analogizer activo, SNAC PSX, RGBS

    wire        gun_on, gun_poll_tgl, gun_csync;
    wire [3:0]  gun_video;
    wire        res_tgl, res_ok, res_port;
    wire [7:0]  res_id;
    wire [15:0] res_btn, res_x, res_y;
    wire [23:0] rgb, an_rgb;
    wire        de, hs, vs;

    // ajustes del menu de la Pocket: el bridge va a 74,25 MHz
    reg clk74 = 0;
    always #6.734007 clk74 = ~clk74;
    reg  [31:0] b_addr = 0, b_data = 0;
    reg         b_wr = 0;
    wire [31:0] b_rd, req_data;
    wire [1:0]  opt_tv, opt_std;
    wire        opt_sync, req_tgl;
    wire [3:0]  opt_vs_ntsc, opt_vs_pal, req_idx;
    wire signed [8:0] opt_cal_x, opt_cal_y;
    wire [7:0]  opt_light;
    opt_regs u_opt (
        .clk_74a(clk74), .bridge_addr(b_addr), .bridge_wr(b_wr), .bridge_wr_data(b_data),
        .rd_data(b_rd), .clk_vid(clk_vid), .req_tgl(req_tgl), .req_idx(req_idx),
        .req_data(req_data), .tv(opt_tv), .std(opt_std), .sync_comp(opt_sync),
        .vs_ntsc(opt_vs_ntsc), .vs_pal(opt_vs_pal), .cal_x(opt_cal_x), .cal_y(opt_cal_y),
        .light(opt_light)
    );

    ui_top #(.SPLASH_FRAMES(8'd0)) u_ui (
        .clk_vid(clk_vid), .rst(rst), .keys(keys),
        .loaded(1'b1), .on_disk(1'b1), .file_word(file_word), .on_disk2(1'b0), .file_word2(32'd0),
        .save_tgl(), .save_word(), .save_word2(), .save_mask(), .done_tgl(1'b0), .res_stage(2'd0), .res_code(3'd0),
        .res_file(1'b0),
        .port_btn(64'd0), .port_present(4'd0), .pk_btn(64'd0), .pk_type(16'h0001),
        .sticks(64'd0), .kbd_code(8'd0), .mouse(32'd0),
        .pad_on(), .snac_sel(), .assign_out(), .vt_on(), .vt_video(),
        .gun_on(gun_on), .gun_video(gun_video), .gun_poll_tgl(gun_poll_tgl),
        .gun_csync(gun_csync), .gun_res_tgl(res_tgl), .gun_res_ok(res_ok),
        .gun_res_id(res_id), .gun_res_port(res_port), .gun_res_btn(res_btn),
        .gun_res_x(res_x), .gun_res_y(res_y),
        .opt_tv(opt_tv), .opt_std(opt_std), .opt_sync(opt_sync),
        .opt_vs_ntsc(opt_vs_ntsc), .opt_vs_pal(opt_vs_pal), .opt_cal_x(opt_cal_x),
        .opt_cal_y(opt_cal_y), .opt_light(opt_light),
        .opt_help(1'b0), .opt_hlang(1'b0), .xmas(1'b0),
        .req_tgl(req_tgl), .req_idx(req_idx), .req_data(req_data),
        .rgb(rgb), .de(de), .hs(hs), .vs(vs),
        .an_rgb(an_rgb), .an_hs(), .an_vs(), .an_hblank(), .an_vblank(),
        .an_cs_ext(), .an_csync()
    );

    // pines del cartucho (conf. B)
    wire [7:6] bk1;
    wire       p30, p31, dat, ack_n;
    wire [7:4] bk0_in = {dat, ack_n, 2'b11};

    openFPGA_Pocket_Analogizer_SNAC #(.MASTER_CLK_FREQ(48_000_000)) u_snac (
        .i_clk(clk48), .i_rst(rst), .conf_AB(1'b1),
        .game_cont_type(gun_on ? 5'h11 : 5'h00),
        .i_VIB_SW1(2'b00), .i_VIB_DAT1(8'h00), .i_VIB_SW2(2'b00), .i_VIB_DAT2(8'h00),
        .p1_btn_state(), .p1_joy_state(), .p2_btn_state(), .p2_joy_state(),
        .p3_btn_state(), .p4_btn_state(), .busy(),
        .CART_BK0_OUT(), .CART_BK0_IN(bk0_in), .CART_BK0_DIR(),
        .CART_BK1_OUT_P76(bk1), .CART_PIN30_OUT(p30), .CART_PIN30_IN(1'b1),
        .CART_PIN30_DIR(), .CART_PIN31_OUT(p31), .CART_PIN31_IN(1'b1), .CART_PIN31_DIR(),
        .DBG_TX(), .o_stb(), .o_ps2_code_new(), .o_ps2_code(),
        .o_mouse_valid(), .o_mouse_btn(), .o_mouse_dx(), .o_mouse_dy(), .o_mouse_dz(),
        .o_mouse_ready(),
        .i_gun_ena(gun_on), .i_gun_poll_tgl(gun_poll_tgl), .o_gun_done_tgl(res_tgl),
        .o_gun_ok(res_ok), .o_gun_id(res_id), .o_gun_port(res_port),
        .o_gun_btn(res_btn), .o_gun_x(res_x), .o_gun_y(res_y)
    );

    // puerto link: colector abierto con pull-up
    wire link = !(gun_on && !gun_csync);

    // el haz: pixel que se esta pintando en la salida analogica
    reg [8:0] hq = 0;
    reg [7:0] vq = 0;
    reg       dq = 0;
    always @(posedge clk_vid) begin hq <= u_ui.x_hpos; vq <= u_ui.x_vpos; dq <= u_ui.x_de; end
    int  aim_x = 100, aim_y = 60;
    wire beam = dq && (hq == 9'(aim_x)) && (vq == 8'(aim_y));

    int gun_at = 0;                              // puerto donde esta enchufada
    guncon_model gun (
        .csync_n(link), .beam(beam), .beam_level(an_rgb[15:8]),
        .sck(p30), .cmd(p31), .att_n(gun_at ? bk1[7] : bk1[6]),
        .dat(dat), .ack_n(ack_n)
    );

    //------------------------------------------------------------- utilidades
    int checks = 0, errors = 0;
    task automatic check(input bit ok, input string what);
        checks++;
        if (!ok) begin errors++; $display("  FALLO: %s", what); end
    endtask

    // la Pocket escribe y lee un ajuste (direcciones de interact.json)
    task automatic pocket(input [31:0] addr, input int data);
        @(posedge clk74); b_addr <= addr; b_data <= data; b_wr <= 1;
        @(posedge clk74); b_wr <= 0;
        repeat (50) @(posedge clk_vid);
    endtask
    task automatic pocket_rd(input [31:0] addr, output int data);
        @(posedge clk74); b_addr <= addr;
        @(posedge clk74); @(posedge clk74); data = int'($signed(b_rd));
    endtask

    task automatic frames(input int n);
        repeat (n) @(posedge u_ui.t_vs_apf);
    endtask

    task automatic press(input int b);
        @(posedge clk_vid) keys[b] <= 1'b1;
        repeat (3000) @(posedge clk_vid);
        keys[b] <= 1'b0;
        repeat (3000) @(posedge clk_vid);
    endtask

    function automatic int px();  return int'($signed(u_ui.u_gun.px));  endfunction
    function automatic int py();  return int'($signed(u_ui.u_gun.py));  endfunction
    function automatic int st();  return int'(u_ui.u_gun.st);           endfunction
    function automatic bit near_(input int a, input int b, input int tol);
        return (a - b <= tol) && (b - a <= tol);
    endfunction

    task automatic aim(input int x, input int y, input string tag, input int tol_y = 0);
        aim_x = x; aim_y = y; gun.aiming = 1;
        frames(4);
        check(st() == 1, $sformatf("%s: sin lectura en (%0d,%0d), estado %0d", tag, x, y, st()));
        check(near_(px(), x, 1) && near_(py(), y, tol_y),
              $sformatf("%s: apunta (%0d,%0d) y sale (%0d,%0d)", tag, x, y, px(), py()));
    endtask

    // texto escrito en la Text RAM
    function automatic string cells(input int row, input int col, input int n);
        string s = "";
        for (int i = 0; i < n; i++)
            s = {s, string'(u_ui.u_text.textram[row * 40 + col + i][7:0])};
        return s;
    endfunction

    // margen entre el final de la lectura y el siguiente vertical
    realtime last_end = 0, min_margin = 1e9;
    always @(posedge link) if (gun.vs_found && gun.t_att_end != last_end && gun.t_vs > gun.t_att_end) begin
        last_end = gun.t_att_end;
        if (gun.t_vs - gun.t_att_end < min_margin) min_margin = gun.t_vs - gun.t_att_end;
    end
    int overlaps = 0;                            // lecturas pisadas por el vertical
    always @(posedge gun.vs_found) if (!(bk1[6] && bk1[7])) overlaps++;

    string outdir = "out";
    task automatic capture(input string name);
        int f, x, y;
        @(posedge vs); @(negedge vs);
        f = $fopen({outdir, "/", name, ".ppm"}, "wb");
        $fwrite(f, "P6\n320 240\n255\n");
        x = 0;
        while (x < 320 * 240) begin
            @(posedge clk_vid);
            if (de) begin $fwrite(f, "%c%c%c", rgb[23:16], rgb[15:8], rgb[7:0]); x++; end
        end
        $fclose(f);
    endtask

    //------------------------------------------------------------------ guion
    int i, c0, v0, v1;
    initial begin
        if (!$value$plusargs("out=%s", outdir)) outdir = "out";
        repeat (20) @(posedge clk_vid);
        rst = 0;
        frames(2);
        press(4);                                // cierra el resumen de arranque

        $display("== Entrada desde PADS");
        press(2); press(2); press(2);            // izquierda tres veces: JT, CRT, PADS
        check(u_ui.page == 3'd5, "no esta en PADS");
        frames(1);
        check(cells(26, 2, 34) == "A: PAD TEST    Y: G-CON45 GUN TEST", {"pista de PADS: ", cells(26, 2, 34)});
        press(7);                                // Y
        check(u_ui.notice == 3'd5, "no sale el aviso de la GunCon");
        check(!gun_on && link, "antes de aceptar no debe haber sincronismo en el link");
        press(5);                                // B: cancelar
        check(u_ui.notice == 3'd0 && !gun_on, "B no cancela");
        press(7); press(4);                      // Y, A
        check(gun_on, "no arranca la prueba");
        check(u_ui.gun_vs_dly == 4'd9 && u_ui.tmode == 3'd1, "NTSC con vertical +9");

        $display("== NTSC: punto de mira");
        aim(100, 60, "ntsc");
        aim(5, 10, "ntsc arriba izquierda");
        aim(312, 230, "ntsc abajo derecha");
        aim(30, 190, "ntsc abajo izquierda");
        aim(300, 100, "ntsc derecha");
        check(res_port == 1'b0 && res_id == 8'h63, "puerto 1, ID 63");
        frames(8);
        check(u_ui.u_gun.maxy <= 16'd250 && u_ui.u_gun.miny >= 16'd18,
              $sformatf("Y cruda fuera de rango: %0d..%0d", u_ui.u_gun.miny, u_ui.u_gun.maxy));
        frames(1);
        check(cells(4, 11, 3) == "OK ", {"estado en pantalla: ", cells(4, 11, 8)});
        check(cells(5, 15, 2) == "63", "ID en pantalla");
        aim(100, 60, "ntsc");
        frames(1);
        check(cells(9, 14, 6) == $sformatf(" %05d", px()), {"X en pantalla: ", cells(9, 14, 6)});
        check(cells(9, 23, 6) == $sformatf(" %05d", py()), {"Y en pantalla: ", cells(9, 23, 6)});
        check(cells(8, 15, 5) == $sformatf("%05d", gun.rep_x), {"X cruda: ", cells(8, 15, 5)});

        $display("== Sin luz");
        gun.aiming = 0;
        frames(4);
        check(st() == 2, $sformatf("sin luz: estado %0d", st()));
        check(cells(4, 11, 8) == "NO LIGHT", {"texto sin luz: ", cells(4, 11, 8)});
        check(cells(9, 14, 6) == "------", "sin luz no hay coordenadas");

        $display("== Calibracion");
        gun.opt_x = 12; gun.opt_y = 3; gun.aiming = 1;
        aim_x = 80; aim_y = 60; frames(4);
        check(near_(px(), 89, 1) && py() == 63, $sformatf("desviada: (%0d,%0d)", px(), py()));
        gun.btn_a = 1; frames(3); gun.btn_a = 0; frames(2);
        check(u_ui.u_gun.armed, "el boton A de la pistola no arma la calibracion");
        frames(1);
        check(cells(18, 6, 27) == "AIM AT THE TARGET AND SHOOT", "falta el texto de calibracion");
        aim_x = 160; aim_y = 120; frames(4);
        check(st() == 1, "con la diana en pantalla se sigue viendo luz");
        gun.trigger = 1; frames(3); gun.trigger = 0; frames(2);
        check(!u_ui.u_gun.armed, "el disparo no cierra la calibracion");
        check(near_(int'($signed(u_ui.u_gun.cal_x)), 9, 1) && int'($signed(u_ui.u_gun.cal_y)) == 3,
              $sformatf("correccion (%0d,%0d)", $signed(u_ui.u_gun.cal_x), $signed(u_ui.u_gun.cal_y)));
        check(u_ui.u_gun.mk_v == 8'd0, "el disparo de calibrar no deja marca");
        aim(80, 60, "calibrada");
        aim(240, 180, "calibrada");

        $display("== Marcas");
        aim(60, 60, "marca 1");
        gun.trigger = 1; frames(3); gun.trigger = 0; frames(2);
        aim(250, 100, "marca 2");
        gun.trigger = 1; frames(3); gun.trigger = 0; frames(2);
        check(u_ui.u_gun.mk_v == 8'b11, $sformatf("marcas %b", u_ui.u_gun.mk_v));
        check(near_(u_ui.u_gun.mk_x[0], 60, 1) && u_ui.u_gun.mk_y[0] == 60, "posicion marca 1");
        check(near_(u_ui.u_gun.mk_x[1], 250, 1) && u_ui.u_gun.mk_y[1] == 100, "posicion marca 2");
        aim(130, 180, "con marcas en pantalla");
        aim(250, 100, "apuntando a una marca");
        aim(200, 180, "tercera posicion");
        capture("22_guncon_ntsc");
        gun.btn_a = 1; frames(3); gun.btn_a = 0;
        aim_x = 160; aim_y = 120; frames(4);
        capture("23_guncon_calibrar");
        gun.trigger = 1; frames(3); gun.trigger = 0; frames(2);
        gun.btn_b = 1; frames(3); gun.btn_b = 0; frames(2);
        check(u_ui.u_gun.mk_v == 8'd0, "el boton B no borra las marcas");
        press(14);                               // SELECT
        check(int'($signed(u_ui.u_gun.cal_x)) == 0, "SELECT no borra la calibracion");
        press(4);                                // A de la Pocket
        check(u_ui.u_gun.armed, "A de la Pocket no arma la calibracion");
        press(14);
        check(!u_ui.u_gun.armed, "SELECT no desarma");
        gun.opt_x = 0; gun.opt_y = 0;

        $display("== Retraso vertical");
        press(0); press(0);                      // arriba: +11
        check(u_ui.gun_vs_dly == 4'd11, "arriba no suma");
        aim(100, 60, "vertical +11");
        press(0); press(0); press(0);
        check(u_ui.gun_vs_dly == 4'd12, "el maximo es 12");
        aim(312, 230, "vertical +12");
        repeat (5) press(1);
        check(u_ui.gun_vs_dly == 4'd7, "abajo no resta");
        aim(100, 60, "vertical +7");
        aim(312, 236, "vertical +7 abajo");
        press(0); press(0);
        $display("   margen minimo de lectura antes del vertical: %0.0f us", min_margin / 1000.0);
        check(overlaps == 0, $sformatf("%0d lecturas pisadas por el vertical", overlaps));

        $display("== Sincronismo compuesto");
        press(7);                                // Y
        check(u_ui.gun_comp == 1'b1, "Y no cambia el sincronismo");
        aim(100, 60, "ntsc compuesto");
        aim(312, 230, "ntsc compuesto abajo");
        press(7);

        $display("== PAL");
        press(6);                                // X
        check(u_ui.gun_pal && u_ui.tmode == 3'd3 && u_ui.gun_vs_dly == 4'd0, "X no pasa a PAL");
        aim(100, 60, "pal");
        aim(5, 10, "pal arriba");
        aim(312, 236, "pal abajo");
        aim(160, 3, "pal borde superior");
        press(7);
        // el vertical PAL normalizado empieza a media linea: hasta 1 linea de
        // diferencia, que se quita calibrando
        aim(100, 60, "pal compuesto", 1);
        press(7);
        press(6);
        check(!u_ui.gun_pal && u_ui.gun_vs_dly == 4'd9, "X no vuelve a NTSC");
        aim(100, 60, "de vuelta a ntsc");

        $display("== Ajustes del menu de la Pocket");
        pocket(32'h2000_000C, 11);
        frames(2);
        check(u_ui.gun_vs_dly == 4'd11, "VSync NTSC desde la Pocket");
        aim(100, 60, "pocket vs 11");
        frames(1);
        check(cells(6, 31, 2) == "11", {"VSYNC en pantalla: ", cells(6, 31, 2)});
        pocket(32'h2000_0004, 2);                // PAL
        frames(3);
        check(u_ui.gun_pal && u_ui.tmode == 3'd3 && u_ui.gun_vs_dly == 4'd0, "estandar PAL desde la Pocket");
        aim(100, 60, "pocket pal");
        pocket(32'h2000_0004, 0);
        frames(3);
        check(!u_ui.gun_pal && u_ui.tmode == 3'd1, "estandar como la tele");
        pocket(32'h2000_001C, 90);               // menos de 66h: la pistola no ve
        frames(4);
        check(st() == 2, $sformatf("fondo a 90: estado %0d", st()));
        check(cells(11, 30, 3) == "090", {"brillo en pantalla: ", cells(11, 30, 3)});
        pocket(32'h2000_001C, 130);
        aim(100, 60, "fondo a 130");
        pocket(32'h2000_001C, 10);
        pocket_rd(32'h2000_001C, v0);
        check(v0 == 64, $sformatf("brillo minimo %0d", v0));
        pocket(32'h2000_0014, -20);              // calibracion negativa
        pocket(32'h2000_0018, 500);              // se recorta
        pocket_rd(32'h2000_0014, v0); pocket_rd(32'h2000_0018, v1);
        check(v0 == -20 && v1 == 128, $sformatf("calibracion leida %0d,%0d", v0, v1));
        check(int'($signed(u_ui.u_gun.cal_x)) == -20, "calibracion negativa en la prueba");
        frames(2);
        check(cells(22, 11, 4) == "-020", {"DX en pantalla: ", cells(22, 11, 4)});
        pocket(32'h2000_0020, 1);                // restablecer
        frames(2);
        pocket_rd(32'h2000_000C, v0); pocket_rd(32'h2000_001C, v1);
        check(v0 == 9 && v1 == 204 && u_ui.gun_vs_dly == 4'd9, "restablecer");
        check(int'($signed(u_ui.u_gun.cal_x)) == 0 && int'($signed(u_ui.u_gun.cal_y)) == 0,
              "restablecer borra la calibracion");
        aim(100, 60, "tras restablecer");

        $display("== Lo cambiado con los botones se lee y se conserva");
        press(0);                                // +10
        press(7);                                // compuesto
        pocket_rd(32'h2000_000C, v0); pocket_rd(32'h2000_0008, v1);
        check(v0 == 10 && v1 == 1, $sformatf("la Pocket lee %0d, %0d", v0, v1));
        gun.opt_x = 12; gun.opt_y = 3;
        press(4); aim_x = 160; aim_y = 120; frames(4);
        gun.trigger = 1; frames(3); gun.trigger = 0; frames(2);
        pocket_rd(32'h2000_0014, v0); pocket_rd(32'h2000_0018, v1);
        check(near_(v0, 9, 1) && near_(v1, 3, 1), $sformatf("calibracion guardada %0d,%0d", v0, v1));
        press(5); press(4);                      // salir de la prueba
        check(!gun_on, "no sale para probar la persistencia");
        press(7); press(4);                      // volver a entrar
        check(gun_on && u_ui.gun_vs_dly == 4'd10 && u_ui.gun_comp, "no conserva retraso y sincronismo");
        aim(100, 60, "calibracion conservada", 1);
        gun.opt_x = 0; gun.opt_y = 0;
        pocket(32'h2000_0020, 1);
        frames(2);
        aim(100, 60, "de fabrica");

        $display("== Puerto 2, sin pistola");
        gun_at = 1;
        frames(40);
        check(res_port == 1'b1 && res_ok, "no encuentra la pistola en el puerto 2");
        aim(100, 60, "puerto 2");
        frames(1);
        check(cells(5, 8, 1) == "2", "puerto en pantalla");
        gun.plugged = 0;
        frames(4);
        check(st() == 0 && !res_ok, "sin pistola");
        check(cells(4, 11, 9) == "NO GUNCON", {"texto sin pistola: ", cells(4, 11, 9)});
        gun.plugged = 1; gun_at = 0;
        frames(40);
        check(res_ok && res_port == 1'b0, "no vuelve al puerto 1");

        check(gun.errors == 0, "errores de protocolo");
        check(gun.sck_min > 3900.0 && gun.sck_max < 4100.0,
              $sformatf("reloj SIO %0.0f..%0.0f ns", gun.sck_min, gun.sck_max));
        $display("   %0d sondeos completos, reloj %0.0f ns, cada lectura %0.0f us",
                 gun.polls, gun.sck_min, (gun.t_att_end - gun.t_att) / 1000.0);

        $display("== Salida");
        press(5);                                // B
        check(u_ui.notice == 3'd3 && gun_on, "B no pide desenchufar");
        press(5);
        check(u_ui.notice == 3'd0 && gun_on, "B en el aviso no se queda");
        press(5); press(4);
        check(!gun_on && u_ui.page == 3'd5 && u_ui.tmode == 3'd0, "no sale a PADS");
        frames(2);
        c0 = gun.polls;
        frames(3);
        check(gun.polls == c0 && link && bk1[6] == 1'b0, "sigue sondeando o tirando del link");

        $display("== 31 kHz: no se permite");
        rst = 1; file_word = 32'h0000_1431;      // video 5 (31 kHz)
        repeat (20) @(posedge clk_vid); rst = 0; frames(2);
        press(4);                                // cierra el resumen de arranque
        press(2); press(2); press(2); press(7);  // JT, CRT, PADS; Y
        check(u_ui.notice == 3'd5, "aviso con 31 kHz");
        frames(1);
        check(cells(19, 4, 13) == "31 kHz OUTPUT", {"texto 31 kHz: ", cells(19, 4, 20)});
        press(4);
        check(!gun_on, "con 31 kHz no debe arrancar");

        $display("%0d comprobaciones, %0d fallos", checks, errors);
        $finish;
    end

    initial begin #60000000000.0; $display("tiempo agotado"); $finish; end
endmodule
