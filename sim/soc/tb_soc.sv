// Toolbox 2: la maquina entera ejecutando el programa. Un guion de botones
// (out/keys.txt: cuadro y botones en hex; "shot nombre"; "end") y se guarda lo que
// saldria por la pantalla (.ppm) y por los altavoces: mix.raw es lo que entrega la mezcla y
// i2s.raw lo que leeria la Pocket en los pines MCLK, LRCK y DAC (estereo, 16 bits).
`timescale 1ns/1ps
module tb_soc;
    reg clk48 = 0, clk6 = 0, rst = 1;
    integer div = 0;
    always #10.4166 begin clk48 = ~clk48; if (clk48) begin div = div + 1; if (div == 4) begin clk6 = ~clk6; div = 0; end end end
    reg [15:0] keys = 0;
    wire       tick, mclk, lrck, dac;
    reg        clk74 = 0;
    always #6.734 clk74 = ~clk74;
    wire signed [15:0] l, r;
    wire [23:0] rgb; wire de, hs, vs, an_vb;
    soc_top #(.FW0("data/fw0.hex"), .FW1("data/fw1.hex"), .FW2("data/fw2.hex"), .FW3("data/fw3.hex"),
              .CHARROM_FILE("ui/charrom.hex"), .PALETTE_FILE("ui/palette.hex"), .TEXTRAM_FILE("ui/textram_init.hex")) dut (
        .clk48(clk48), .rst48(rst), .clk_vid(clk6), .rst_vid(rst), .keys(keys), .aud_tick(tick), .aud_l(l), .aud_r(r),
        .rgb(rgb), .de(de), .hs(hs), .vs(vs), .an_rgb(), .an_hs(), .an_vs(), .an_hblank(), .an_vblank(an_vb), .an_cs_ext(), .an_csync());

    integer fa, fk, fp, frame = 0, n, pk = 0, px = 0, code;
    string cmd, arg, shot = "";
    always @(posedge clk48) begin
        if (tick && !rst) $fwrite(fa, "%c%c%c%c", l[7:0], l[15:8], r[7:0], r[15:8]);
    end
    i2s_out u_i2s (.clk_74a(clk74), .clk48(clk48), .left(l), .right(r), .tick(tick), .mclk(mclk), .lrck(lrck), .dac(dac));
    // receptor I2S: rehace SCLK a partir de MCLK (entre 4) y lee en el flanco de subida
    integer fi, nbit = 99, mc = 0, edges = 0;
    reg [1:0]  rdiv = 0;
    reg        lr_q = 0;
    reg [15:0] word, lw;
    always @(posedge mclk) begin
        rdiv <= rdiv + 1; mc <= mc + 1;
        if (rdiv == 2'd1) begin                          // flanco de subida de SCLK
            lr_q <= lrck;
            if (lrck != lr_q) begin nbit <= 0; edges <= edges + 1; end      // este ciclo es el de retardo
            else if (nbit < 16) begin
                word = {word[14:0], dac}; nbit <= nbit + 1;
                if (nbit == 15 && !rst) begin if (!lrck) lw = word; else $fwrite(fi, "%c%c%c%c", lw[7:0], lw[15:8], word[7:0], word[15:8]); end
            end
        end
    end
    reg [23:0] img [0:76799];
    integer peak = 0;
    always @(posedge clk6) if (de) begin img[px] <= rgb; px <= px + 1; end else if (vs) px <= 0;
    task save(input string name);
        fp = $fopen({"out/", name, ".ppm"}, "wb"); $fwrite(fp, "P6\n320 240\n255\n");
        for (int i = 0; i < 76800; i++) $fwrite(fp, "%c%c%c", img[i][23:16], img[i][15:8], img[i][7:0]);
        $fclose(fp); $display("cuadro %0d: %s.ppm", frame, name);
    endtask
    initial begin
        fa = $fopen("out/mix.raw", "wb"); fi = $fopen("out/i2s.raw", "wb"); fk = $fopen("out/keys.txt", "r");
        repeat (20) @(posedge clk6); rst = 0;
        while (!$feof(fk)) begin
            code = $fscanf(fk, "%s %s\n", cmd, arg);
            if (cmd == "wait") begin n = arg.atoi(); repeat (n) begin @(posedge vs); frame++; end end
            else if (cmd == "key") begin keys = arg.atohex(); repeat (2) begin @(posedge vs); frame++; end keys = 0; repeat (2) begin @(posedge vs); frame++; end end
            else if (cmd == "shot") begin repeat (2) begin @(posedge vs); frame++; end save(arg); end
            else if (cmd == "dump") begin
                fp = $fopen({"out/", arg}, "wb");
                for (int i = 0; i < 2048; i += 4) begin automatic int a = (dut_profiles + i) >> 2;
                    $fwrite(fp, "%c%c%c%c", dut.u_ram.l0.mem[a], dut.u_ram.l1.mem[a], dut.u_ram.l2.mem[a], dut.u_ram.l3.mem[a]); end
                $fclose(fp);
            end
        end
        $fclose(fa); $fclose(fi); $display("fin en el cuadro %0d", frame); $display("LRCK: %0.2f Hz", edges / 2.0 / ($realtime * 1e-9)); $finish;
    end
    integer dut_profiles;
    initial if (!$value$plusargs("profiles=%d", dut_profiles)) dut_profiles = 0;
endmodule
