//------------------------------------------------------------------------------
// tb_mouse.sv - Modulo SNAC real del Analogizer + modelo de raton PS/2.
// Comprueba inicializacion, paquetes, conexion en caliente y que, sin raton, las
// lineas compartidas (bank0) quedan libres.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module tb_mouse;
    reg clk = 0;
    always #10.417 clk = ~clk;                    // 48 MHz

    reg        rst = 1;
    reg  [4:0] snac = 5'h00;

    wire [7:4] bk0_out;
    wire       bk0_dir, p31_out, p31_dir, ready, valid;
    wire [2:0] btn;
    wire signed [8:0] dx, dy;
    wire signed [4:0] dz;
    wire [15:0] p1, p2;

    //------------------------------------------------------- lineas
    reg  dev_clk_low = 0, dev_dat_low = 0;
    reg  db15_data = 1;
    wire host_clk_low = p31_dir & ~p31_out;
    wire host_dat_low = bk0_dir & ~bk0_out[5];
    wire mclk = ~(host_clk_low | dev_clk_low);
    wire mdat = ~(host_dat_low | dev_dat_low);
    wire [7:4] bk0_in = bk0_dir ? bk0_out : {1'b1, 1'b1, mdat, db15_data};

    openFPGA_Pocket_Analogizer_SNAC #(.MASTER_CLK_FREQ(48_000_000)) u_snac (
        .i_clk(clk), .i_rst(rst), .conf_AB(1'b0), .game_cont_type(snac),
        .i_VIB_SW1(2'b0), .i_VIB_DAT1(8'h0), .i_VIB_SW2(2'b0), .i_VIB_DAT2(8'h0),
        .p1_btn_state(p1), .p1_joy_state(), .p2_btn_state(p2), .p2_joy_state(),
        .p3_btn_state(), .p4_btn_state(), .busy(),
        .CART_BK0_OUT(bk0_out), .CART_BK0_IN(bk0_in), .CART_BK0_DIR(bk0_dir),
        .CART_BK1_OUT_P76(), .CART_PIN30_OUT(), .CART_PIN30_IN(1'b1), .CART_PIN30_DIR(),
        .CART_PIN31_OUT(p31_out), .CART_PIN31_IN(mclk), .CART_PIN31_DIR(p31_dir),
        .DBG_TX(), .o_stb(), .o_ps2_code_new(), .o_ps2_code(),
        .o_mouse_valid(valid), .o_mouse_btn(btn), .o_mouse_dx(dx), .o_mouse_dy(dy),
        .o_mouse_dz(dz), .o_mouse_ready(ready)
    );

    //------------------------------------------------------- raton (dispositivo)
    bit plugged = 0, wheel = 1, streaming = 0;
    string log_cmds = "";
    int errors = 0, checks = 0;
    `define CHECK(c, m) begin checks++; if (!(c)) begin errors++; $display("FALLO: %s", m); end end

    localparam HALF = 40_000;                     // 12,5 kHz

    task automatic dev_bit(input bit v);
        dev_dat_low = ~v; #(HALF/2);
        dev_clk_low = 1;  #(HALF);
        dev_clk_low = 0;  #(HALF/2);
    endtask

    task automatic dev_send(input [7:0] b);
        dev_bit(0);
        for (int i = 0; i < 8; i++) dev_bit(b[i]);
        dev_bit(~(^b));
        dev_bit(1);
        `CHECK(!host_clk_low, "el host corta el ultimo bit del raton")
        dev_dat_low = 0;
        #200_000;
    endtask

    task automatic dev_receive(output [7:0] b, output bit par_ok);
        bit [9:0] r;
        for (int i = 0; i < 10; i++) begin        // 8 datos, paridad, stop
            dev_clk_low = 1; #(HALF);
            dev_clk_low = 0; #(HALF/2);
            r[i] = mdat;                          // se muestrea con el reloj alto
            #(HALF/2);
        end
        dev_dat_low = 1; #(HALF/2);               // ACK
        dev_clk_low = 1; #(HALF);
        dev_clk_low = 0; #(HALF/2);
        dev_dat_low = 0;
        b = r[7:0];
        par_ok = ^r[8:0] && r[9];
    endtask

    // atiende peticiones de envio del host
    reg [7:0] c;
    bit ok;
    always begin
        // peticion: DAT a 0 (start) con el reloj ya suelto
        wait (plugged && host_dat_low && !host_clk_low);
        begin
            #30_000;
            if (host_dat_low) begin
                dev_receive(c, ok);
                `CHECK(ok, "paridad o stop incorrectos en un comando")
                log_cmds = {log_cmds, $sformatf("%02x ", c)};
                #300_000;
                dev_send(8'hFA);
                case (c)
                    8'hFF: begin streaming = 0; #5_000_000; dev_send(8'hAA); dev_send(8'h00); end
                    8'hF2: dev_send(wheel ? 8'h03 : 8'h00);
                    8'hF4: streaming = 1;
                    default: ;
                endcase
            end
        end
    end

    int n_pkts = 0;
    always @(posedge clk) if (valid) n_pkts++;

    task automatic wait_ready(input int ms);
        for (int i = 0; i < ms * 10 && !ready; i++) #100_000;
        #1_000_000;                               // el modelo termina su ultimo byte
    endtask

    task automatic packet(input [7:0] b0, b1, b2, b3);
        int n0 = n_pkts;
        dev_send(b0); dev_send(b1); dev_send(b2);
        if (wheel) dev_send(b3);
        #1_000_000;
        `CHECK(n_pkts == n0 + 1, $sformatf("paquetes %0d, esperado %0d", n_pkts, n0 + 1))
    endtask

    // vigila que, fuera de la inicializacion, el banco compartido sea entrada
    bit watch_idle = 0;
    int drive_while_idle = 0;
    always @(posedge clk) if (watch_idle && (bk0_dir || p31_dir)) drive_while_idle++;

    int tx_tries = 0;
    always @(posedge host_clk_low) tx_tries++;

    realtime t0;
    int low_time = 0;
    always @(posedge clk) if (bk0_dir) low_time++;

    initial begin
        repeat (20) @(posedge clk);
        rst = 0;

        // 1) otro tipo de SNAC: el raton no toca las lineas
        snac = 5'h01;
        watch_idle = 1;
        #3_000_000;
        `CHECK(drive_while_idle == 0, "conduce las lineas con un SNAC que no es PS/2")
        watch_idle = 0;

        // 2) PS/2 sin raton: tres intentos, suelta las lineas y se queda quieto
        snac = 5'h0E; tx_tries = 0; low_time = 0;
        #(64'd3_200_000_000);
        `CHECK(tx_tries == 3, $sformatf("intentos sin raton: %0d", tx_tries))
        `CHECK(!ready, "listo sin raton")
        `CHECK(low_time < 48 * 70_000, $sformatf("banco conducido %0d ciclos", low_time))
        $display("sin raton: banco conducido %0.1f ms en 3,2 s", low_time / 48_000.0);
        watch_idle = 1;
        #100_000_000;
        `CHECK(drive_while_idle == 0 && tx_tries == 3, "sigue conduciendo sin raton")
        watch_idle = 0;

        // 3) se enchufa un raton con rueda: se anuncia con AA 00
        plugged = 1; log_cmds = "";
        dev_send(8'hAA); dev_send(8'h00);
        wait_ready(200);
        `CHECK(ready, "no se inicializa al enchufarlo")
        `CHECK(log_cmds == "ff f3 c8 f3 64 f3 50 f2 f3 64 f4 ", {"comandos: ", log_cmds})
        $display("comandos: %s", log_cmds);
        watch_idle = 1;
        packet(8'h09, 8'h05, 8'h03, 8'h00);                  // izq, +5, +3
        `CHECK(btn == 3'b001 && dx == 5 && dy == 3 && dz == 0, $sformatf("p1 %b %0d %0d %0d", btn, dx, dy, dz))
        packet(8'h3E, 8'hFB, 8'hFD, 8'h0F);                  // der+centro, -5, -3, rueda -1
        `CHECK(btn == 3'b110 && dx == -5 && dy == -3 && dz == -1, $sformatf("p2 %b %0d %0d %0d", btn, dx, dy, dz))
        packet(8'h08, 8'h00, 8'h00, 8'h01);
        `CHECK(btn == 0 && dx == 0 && dy == 0 && dz == 1, "p3")
        // un byte suelto no descuadra los paquetes siguientes
        dev_send(8'h08); #40_000_000;
        packet(8'h08, 8'h07, 8'h00, 8'h00);
        `CHECK(dx == 7 && dy == 0, $sformatf("tras resincronizar %0d %0d", dx, dy))
        `CHECK(drive_while_idle == 0, "conduce las lineas durante el envio de datos")
        watch_idle = 0;

        // 4) se cambia por un raton sin rueda (AA 00 en caliente)
        wheel = 0; streaming = 0; log_cmds = "";
        dev_send(8'hAA); dev_send(8'h00);
        #40_000_000;
        wait_ready(200);
        `CHECK(ready && log_cmds == "ff f3 c8 f3 64 f3 50 f2 f3 64 f4 ", {"reinicio: ", log_cmds})
        packet(8'h0A, 8'h02, 8'h04, 8'h00);
        `CHECK(btn == 3'b010 && dx == 2 && dy == 4 && dz == 0, $sformatf("sin rueda %b %0d %0d %0d", btn, dx, dy, dz))

        // 5) conectado desde el principio
        snac = 5'h00; #1_000_000;
        `CHECK(!ready, "sigue listo fuera de PS/2")
        wheel = 1; log_cmds = "";
        snac = 5'h0F;
        wait_ready(200);
        `CHECK(ready, "no se inicializa al activar el SNAC")
        packet(8'h18, 8'hFF, 8'h01, 8'h00);
        `CHECK(dx == -1 && dy == 1, "p tras reactivar")

        $display("%0d comprobaciones, %0d fallos", checks, errors);
        $finish;
    end

    initial begin #(64'd60_000_000_000); $display("TIMEOUT"); $finish; end
endmodule
