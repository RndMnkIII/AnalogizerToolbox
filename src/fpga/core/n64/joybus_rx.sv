// joybus_rx.sv
// Receptor Joybus de 32 bits por canal. La FPGA no tiene reloj del mando:
// se mide a partir de cada flanco de bajada y se muestrea a 2 us (punto medio
// entre el bit 1 -> 1 us bajo y el bit 0 -> 3 us bajo), asi tolera deriva de reloj.
module joybus_rx #(
  parameter integer CLK_HZ     = 48_000_000,
  parameter integer RESP_TO_US = 60,   // espera maxima al primer flanco tras el comando
  parameter integer BIT_TO_US  = 12    // hueco maximo entre bits dentro de la trama
)(
  input  logic        clk,
  input  logic        rst,
  input  logic        arm,      // pulso: empezar a escuchar (bus ya liberado)
  input  logic        line,     // lectura cruda del pin
  output logic        busy,
  output logic        valid,    // pulso: data actualizado
  output logic        fail,     // pulso: timeout (mando ausente o trama truncada)
  output logic [31:0] data
);
  function automatic integer ticks(input integer ns);
    ticks = ((CLK_HZ/1000)*(ns/100) + 5000)/10000;   // sin desbordar 32 bits (ns multiplo de 100)
  endfunction

  localparam integer T2     = ticks(2000);
  localparam integer T_RESP = ticks(RESP_TO_US*1000);
  localparam integer T_BIT  = ticks(BIT_TO_US*1000);

  logic s1 = 1'b1, s2 = 1'b1, s3 = 1'b1;       // sincronizador 2FF + historial
  always_ff @(posedge clk) begin
    s1 <= line; s2 <= s1; s3 <= s2;
  end
  wire fall = s3 & ~s2;

  typedef enum logic [1:0] {R_IDLE, R_FIRST, R_SAMP, R_NEXT} rx_st_t;
  rx_st_t      st  = R_IDLE;
  logic [31:0] sh  = 32'd0;
  logic [5:0]  n   = 6'd0;
  logic [15:0] cnt = 16'd0;

  initial begin busy = 1'b0; valid = 1'b0; fail = 1'b0; data = 32'd0; end

  always_ff @(posedge clk) begin
    valid <= 1'b0;
    fail  <= 1'b0;
    if (rst) begin
      st <= R_IDLE; busy <= 1'b0; cnt <= 16'd0; n <= 6'd0;
    end else begin
      case (st)
        R_IDLE: if (arm) begin
          st <= R_FIRST; busy <= 1'b1; cnt <= 16'd0; n <= 6'd0;
        end
        R_FIRST: begin
          if (fall) begin cnt <= 16'd0; st <= R_SAMP; end
          else if (cnt == T_RESP) begin fail <= 1'b1; busy <= 1'b0; st <= R_IDLE; end
          else cnt <= cnt + 16'd1;
        end
        R_SAMP: begin
          if (cnt == T2) begin
            sh  <= {sh[30:0], s2};
            n   <= n + 6'd1;
            cnt <= 16'd0;
            if (n == 6'd31) begin
              data <= {sh[30:0], s2}; valid <= 1'b1; busy <= 1'b0; st <= R_IDLE;
            end else st <= R_NEXT;
          end else cnt <= cnt + 16'd1;
        end
        R_NEXT: begin
          if (fall) begin cnt <= 16'd0; st <= R_SAMP; end
          else if (cnt == T_BIT) begin fail <= 1'b1; busy <= 1'b0; st <= R_IDLE; end
          else cnt <= cnt + 16'd1;
        end
        default: st <= R_IDLE;
      endcase
    end
  end
endmodule
