`timescale 1ns/1ps
// Modelo de mando N64 open-drain: decodifica el comando midiendo la duracion de cada
// pulso bajo del host y, si esta presente, responde con 'status' (32 bits) + stop bit.
// Tambien verifica la temporizacion del host (+-10 % en la parte baja, 4 us +-5 % por celda).
module n64_pad_model (inout line);
  reg [31:0] status  = 32'h0;
  reg        present = 1'b1;
  reg        jitter  = 1'b0;     // 1: bit 3.68..4.32 us y latencia de respuesta 2..5 us
  integer    seed    = 1;

  integer cmds_ok = 0, cmds_bad = 0, timing_bad = 0, responses = 0;

  reg drv = 1'b0;
  assign line = drv ? 1'b0 : 1'bz;

  real t_fall, t_prev, dur, bitns, resp, j;
  reg [8:0] rx;
  integer n, i;

  initial begin
    #1;
    forever begin
      rx = 9'd0;
      t_prev = -1.0e9;
      n = 0;
      while (n < 9) begin
        @(negedge line); t_fall = $realtime;
        if ((t_fall - t_prev) > 8000.0) begin n = 0; rx = 9'd0; end   // silencio largo: trama nueva
        else if ((t_fall - t_prev) < 3800.0 || (t_fall - t_prev) > 4200.0) timing_bad = timing_bad + 1;
        t_prev = t_fall;
        @(posedge line); dur = $realtime - t_fall;
        if (dur > 900.0 && dur < 1100.0)        rx = {rx[7:0], 1'b1};
        else if (dur > 2700.0 && dur < 3300.0)  rx = {rx[7:0], 1'b0};
        else begin rx = {rx[7:0], 1'b0}; timing_bad = timing_bad + 1; end
        n = n + 1;
      end

      if (rx[8:1] == 8'h01 && rx[0] == 1'b1) cmds_ok = cmds_ok + 1;
      else                                    cmds_bad = cmds_bad + 1;

      if (present && rx[8:1] == 8'h01 && rx[0] == 1'b1) begin
        j = 1.0; resp = 3000.0;
        if (jitter) begin
          j    = 0.92 + 0.16 * (($random(seed) & 1023) / 1023.0);
          resp = 2000.0 + 3000.0 * (($random(seed) & 1023) / 1023.0);
        end
        bitns = 4000.0 * j;
        #(resp);
        for (i = 31; i >= 0; i = i - 1) begin
          drv = 1'b1;
          if (status[i]) #(bitns * 0.25); else #(bitns * 0.75);
          drv = 1'b0;
          if (status[i]) #(bitns * 0.75); else #(bitns * 0.25);
        end
        drv = 1'b1; #(bitns * 0.25); drv = 1'b0;   // stop bit
        responses = responses + 1;
      end
    end
  end
endmodule
