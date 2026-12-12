// n64_snac_4p.sv
// Controlador de 4 mandos N64 sin tri-estado (la union con los pines la hacen core_top y las
// entradas i_jb_* del modulo openFPGA_Pocket_Analogizer).
//
// Canales y pines del Analogizer (arnes N64, config. A):
//   canal 0 (DATA1) -> cart_tran_pin30      dir propio  -> grupo A
//   canal 1 (DATA2) -> cart_tran_pin31      dir propio  -> grupo B
//   canal 2 (DATA3) -> cart_tran_bank0[4]  \ dir comun  -> grupo C (lockstep: mismo comando a la vez)
//   canal 3 (DATA4) -> cart_tran_bank0[7]  /
//
// Polling automatico: cada trama lanza el comando 0x01 (status) a los tres grupos a la vez;
// cada canal tiene su propio receptor, asi que cada mando responde con su propia temporizacion.
// oe_* = 1 significa "pin como salida con valor 0" (tira de la linea); 0 = entrada (suelta).
module n64_snac_4p #(
  parameter integer CLK_HZ       = 48_000_000,
  parameter integer POLL_HZ      = 250,    // sondeo periodico (>= 1/(trama+gap) ~ 4 kHz como maximo)
  parameter integer MISS_MAX     = 4,      // tramas sin respuesta seguidas antes de dar el mando por ausente
  parameter integer GAP_US       = 30,     // silencio minimo entre tramas
  parameter integer RESP_TO_US   = 60,
  parameter integer STICK_THRESH = 40,
  parameter integer STICK_AS_DPAD = 1
)(
  input  logic         clk,
  input  logic         rst,
  input  logic         ena,         // 0 = no toca el bus (todos los oe a 0)
  input  logic [3:0]   port_en,     // habilita cada canal
  input  logic         poll,        // disparo externo opcional (p.ej. vsync); el timer interno sigue activo

  output logic         oe_p30,      // grupo A
  output logic         oe_p31,      // grupo B
  output logic         oe_bank0,    // grupo C (canales 2 y 3)
  input  logic [3:0]   line,        // lectura de los 4 pines: {bank0[7], bank0[4], pin31, pin30}

  output wire [127:0]  o_raw,       // 4 x 32 bits crudos
  output wire [63:0]   o_btn,       // 4 x 16 bits mapeados (orden p#_btn_state)
  output wire [31:0]   o_stick_x,   // 4 x 8 bits con signo
  output wire [31:0]   o_stick_y,
  output wire [3:0]    o_present,   // mando detectado
  output wire [3:0]    o_valid      // pulso al llegar una trama nueva
);
  localparam integer POLL_TICKS = CLK_HZ / POLL_HZ;
  localparam integer GAP_TICKS  = ((CLK_HZ/1000)*GAP_US + 500)/1000;

  logic start = 1'b0;
  wire  txrst = rst | ~ena;     // una trama cortada por ena=0 no se reanuda a medias
  wire  start_a = start & port_en[0];
  wire  start_b = start & port_en[1];
  wire  start_c = start & (port_en[2] | port_en[3]);

  wire [2:0] tx_busy;
  wire       done_a, done_b, done_c;
  wire       drv_a, drv_b, drv_c;
  localparam [7:0] CMD_STATUS = 8'h01;

  joybus_tx #(.CLK_HZ(CLK_HZ)) tx_a (.clk(clk), .rst(txrst), .start(start_a), .cmd(CMD_STATUS),
    .busy(tx_busy[0]), .drive_low(drv_a), .tx_done(done_a));
  joybus_tx #(.CLK_HZ(CLK_HZ)) tx_b (.clk(clk), .rst(txrst), .start(start_b), .cmd(CMD_STATUS),
    .busy(tx_busy[1]), .drive_low(drv_b), .tx_done(done_b));
  joybus_tx #(.CLK_HZ(CLK_HZ)) tx_c (.clk(clk), .rst(txrst), .start(start_c), .cmd(CMD_STATUS),
    .busy(tx_busy[2]), .drive_low(drv_c), .tx_done(done_c));

  assign oe_p30   = ena & drv_a;
  assign oe_p31   = ena & drv_b;
  assign oe_bank0 = ena & drv_c;

  wire [3:0] arm = {done_c & port_en[3], done_c & port_en[2], done_b & port_en[1], done_a & port_en[0]};
  wire [3:0] rx_valid, rx_fail, rx_busy;
  wire [31:0] rx_data [0:3];

  // --- planificador -----------------------------------------------------------
  logic [31:0] ptimer = 32'd0;
  logic        pend   = 1'b0;
  logic [15:0] gap    = 16'd0;
  logic [3:0]  wmask  = 4'd0;       // canales de los que se espera resultado en la trama en curso
  logic        busy_q = 1'b0;
  wire         busy_any = (|wmask) | (|tx_busy);

  always_ff @(posedge clk) begin
    start  <= 1'b0;
    busy_q <= busy_any;
    if (rst | ~ena) begin
      ptimer <= 32'd0; pend <= 1'b0; gap <= 16'd0; wmask <= 4'd0;
    end else begin
      if (ptimer >= POLL_TICKS-1) begin ptimer <= 32'd0; pend <= 1'b1; end
      else ptimer <= ptimer + 32'd1;
      if (poll) pend <= 1'b1;

      if (busy_q & ~busy_any) gap <= GAP_TICKS[15:0];
      else if (gap != 16'd0)  gap <= gap - 16'd1;

      if (start) wmask <= port_en;
      else       wmask <= wmask & port_en & ~(rx_valid | rx_fail);   // un canal deshabilitado en caliente deja de contar

      if (pend && !busy_any && !start && gap == 16'd0 && (|port_en)) begin
        start <= 1'b1;
        pend  <= 1'b0;
      end
    end
  end

  // --- 4 canales ---------------------------------------------------------------
  genvar i;
  generate
    for (i = 0; i < 4; i = i + 1) begin : ch
      joybus_rx #(.CLK_HZ(CLK_HZ), .RESP_TO_US(RESP_TO_US)) rx (
        .clk(clk), .rst(rst | ~ena), .arm(arm[i]), .line(line[i]),
        .busy(rx_busy[i]), .valid(rx_valid[i]), .fail(rx_fail[i]), .data(rx_data[i]));

      logic [31:0] d    = 32'd0;
      logic        pres = 1'b0;
      logic        vld  = 1'b0;
      logic [7:0]  miss = 8'd0;

      always_ff @(posedge clk) begin
        vld <= 1'b0;
        if (rst | ~ena | ~port_en[i]) begin
          d <= 32'd0; pres <= 1'b0; miss <= 8'd0;
        end else if (rx_valid[i]) begin
          d <= rx_data[i]; pres <= 1'b1; miss <= 8'd0; vld <= 1'b1;
        end else if (rx_fail[i]) begin
          if (miss >= MISS_MAX-1) begin pres <= 1'b0; d <= 32'd0; end
          else miss <= miss + 8'd1;
        end
      end

      wire [15:0]        m_btn;
      wire signed [7:0]  m_sx, m_sy;
      n64_pad_map #(.STICK_THRESH(STICK_THRESH), .STICK_AS_DPAD(STICK_AS_DPAD)) map (
        .raw(d), .present(pres), .btn(m_btn), .stick_x(m_sx), .stick_y(m_sy));

      assign o_raw[i*32 +: 32]   = d;
      assign o_btn[i*16 +: 16]   = m_btn;
      assign o_stick_x[i*8 +: 8] = m_sx;
      assign o_stick_y[i*8 +: 8] = m_sy;
      assign o_present[i]        = pres;
      assign o_valid[i]          = vld;
    end
  endgenerate
endmodule
