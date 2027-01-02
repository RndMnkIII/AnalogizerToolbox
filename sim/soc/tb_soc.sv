// Toolbox 2: la maquina entera ejecutando el programa. Un guion de botones
// (out/keys.txt: cuadro y botones en hex; "shot nombre"; "end") y se guarda lo que
// saldria por la pantalla (.ppm) y por los altavoces (audio.raw, 48 kHz estereo 16 bits).
`timescale 1ns/1ps
module tb_soc;
    reg clk48 = 0, clk6 = 0, rst = 1;
    integer div = 0, t48 = 0;
    always #10.4166 begin clk48 = ~clk48; if (clk48) begin div = div + 1; if (div == 4) begin clk6 = ~clk6; div = 0; end end end
    reg [15:0] keys = 0;
    reg        tick = 0;
    wire signed [15:0] l, r;
    wire [23:0] rgb; wire de, hs, vs, an_vb;
    soc_top #(.FW0("data/fw0.hex"), .FW1("data/fw1.hex"), .FW2("data/fw2.hex"), .FW3("data/fw3.hex"),
              .CHARROM_FILE("ui/charrom.hex"), .PALETTE_FILE("ui/palette.hex"), .TEXTRAM_FILE("ui/textram_init.hex")) dut (
        .clk48(clk48), .rst48(rst), .clk_vid(clk6), .rst_vid(rst), .keys(keys), .aud_tick(tick), .aud_l(l), .aud_r(r),
        .rgb(rgb), .de(de), .hs(hs), .vs(vs), .an_rgb(), .an_hs(), .an_vs(), .an_hblank(), .an_vblank(an_vb), .an_cs_ext(), .an_csync());

    integer fa, fk, fp, frame = 0, n, pk = 0, px = 0, code;
    string cmd, arg, shot = "";
    always @(posedge clk48) begin
        t48 <= t48 == 999 ? 0 : t48 + 1; tick <= t48 == 999;
        if (t48 == 998 && !rst) $fwrite(fa, "%c%c%c%c", l[7:0], l[15:8], r[7:0], r[15:8]);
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
        fa = $fopen("out/audio.raw", "wb"); fk = $fopen("out/keys.txt", "r");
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
        $fclose(fa); $display("fin en el cuadro %0d", frame); $finish;
    end
    integer dut_profiles;
    initial if (!$value$plusargs("profiles=%d", dut_profiles)) dut_profiles = 0;
endmodule
