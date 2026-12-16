// tb_xmas.sv - Prueba de xmas_date: el look navideno va del 1 de dic al 6 de ene.
`timescale 1ns/1ps
module tb_xmas;
    reg clk = 0; always #5 clk = ~clk;
    reg rtc_valid = 0; reg [31:0] date = 0; wire xmas;
    xmas_date dut (.clk(clk), .rtc_valid(rtc_valid), .rtc_date_bcd(date), .xmas(xmas));
    int fails = 0, n = 0;

    // un pulso de rtc_valid de un ciclo; se cambia 1 ns despues del flanco para no pisar el muestreo
    task automatic pulse(input [31:0] d);
        date = d; rtc_valid = 1; @(posedge clk); #1; rtc_valid = 0; @(posedge clk); #1;
    endtask

    task automatic send(input [31:0] d, input bit expect_xmas, input string what);
        // cada prueba parte del valor contrario, para ver que la salida cambia de verdad
        pulse(expect_xmas ? 32'h20260615 : 32'h20261225);
        if (xmas !== !expect_xmas) begin fails++; $display("FALLO: la preparacion de '%s' no dejo xmas=%0d", what, !expect_xmas); end
        pulse(d);
        n++;
        if (xmas !== expect_xmas) begin fails++; $display("FALLO: %s (%08h) esperaba %0d y da %0d", what, d, expect_xmas, xmas); end
    endtask

    initial begin
        #1;
        n++; if (xmas !== 1'b0) begin fails++; $display("FALLO: arranca con xmas=%0d", xmas); end
        // sin pulso de rtc_valid la salida no se mueve aunque cambie la fecha
        date = 32'h20261224; repeat (4) @(posedge clk); #1;
        n++; if (xmas !== 1'b0) begin fails++; $display("FALLO: sin rtc_valid xmas cambia"); end
        send(32'h20261130, 0, "30 nov");
        send(32'h20261201, 1, "1 dic");
        send(32'h20261224, 1, "24 dic");
        send(32'h20261231, 1, "31 dic");
        send(32'h20270101, 1, "1 ene");
        send(32'h20270106, 1, "6 ene");
        send(32'h20270107, 0, "7 ene");
        send(32'h20270131, 0, "31 ene");
        send(32'h20260615, 0, "15 jun");
        send(32'h20261031, 0, "31 oct");
        send(32'h20261101, 0, "1 nov");
        send(32'h20250112, 0, "12 ene (no es dic)");
        send(32'h20251201, 1, "1 dic de otro ano");
        $display("%0d comprobaciones, %0d fallos", n, fails);
        $finish;
    end
endmodule
