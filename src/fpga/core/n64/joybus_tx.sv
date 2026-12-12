// joybus_tx.sv
// Transmisor Joybus de un byte de comando + bit de stop.
// Open-drain emulado: la FPGA solo "tira a 0" (drive_low=1 -> pin como salida con valor 0)
// o "suelta" (drive_low=0 -> pin como entrada). El nivel alto lo pone el pull-up del SNAC N64.
//
// Codificacion (celda de 4 us, MSB primero):
//   bit 1: 1 us bajo + 3 us alto
//   bit 0: 3 us bajo + 1 us alto
//   stop : 1 us bajo y se suelta el bus
module joybus_tx #(
  parameter integer CLK_HZ = 48_000_000
)(
  input  logic       clk,
  input  logic       rst,
  input  logic       start,      // pulso de 1 ciclo (se ignora si busy)
  input  logic [7:0] cmd,
  output logic       busy,
  output logic       drive_low,  // registrado: 1 = linea a 0, 0 = liberada
  output logic       tx_done     // pulso: bus YA liberado tras el stop bit
);
  function automatic integer ticks(input integer ns);
    ticks = ((CLK_HZ/1000)*(ns/100) + 5000)/10000;   // sin desbordar 32 bits (ns multiplo de 100)
  endfunction

  localparam integer T1 = ticks(1000);
  localparam integer T3 = ticks(3000);
  localparam integer T4 = ticks(4000);

  typedef enum logic [1:0] {S_IDLE, S_BIT, S_STOP} tx_st_t;
  tx_st_t      st   = S_IDLE;
  logic [15:0] cnt  = 16'd0;
  logic [7:0]  sh   = 8'd0;
  logic [2:0]  bitn = 3'd0;
  logic        done_p = 1'b0, done_d = 1'b0;

  wire want_low = (st == S_BIT)  ? (sh[7] ? (cnt < T1) : (cnt < T3)) :
                  (st == S_STOP) ? (cnt < T1) : 1'b0;

  initial begin drive_low = 1'b0; busy = 1'b0; tx_done = 1'b0; end

  always_ff @(posedge clk) begin
    drive_low <= want_low & ~rst;
    done_p    <= 1'b0;
    done_d    <= done_p;
    tx_done   <= done_d;          // 2 ciclos tras la liberacion visible del bus
    if (tx_done) busy <= 1'b0;

    if (rst) begin
      st <= S_IDLE; cnt <= 16'd0; busy <= 1'b0; bitn <= 3'd0; sh <= 8'd0;
    end else begin
      case (st)
        S_IDLE: if (start && !busy) begin
          sh <= cmd; bitn <= 3'd0; cnt <= 16'd0; busy <= 1'b1; st <= S_BIT;
        end
        S_BIT: begin
          if (cnt == T4-1) begin
            cnt  <= 16'd0;
            sh   <= {sh[6:0], 1'b0};
            bitn <= bitn + 3'd1;
            if (bitn == 3'd7) st <= S_STOP;
          end else cnt <= cnt + 16'd1;
        end
        S_STOP: begin
          if (cnt == T1-1) begin
            cnt <= 16'd0; st <= S_IDLE; done_p <= 1'b1;
          end else cnt <= cnt + 16'd1;
        end
        default: st <= S_IDLE;
      endcase
    end
  end
endmodule
