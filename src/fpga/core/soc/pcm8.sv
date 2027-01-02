//------------------------------------------------------------------------------
// pcm8.sv - 8 voces PCM de 8 bits con signo, mezcladas a 48 kHz.
//
// Registros por voz (4 palabras):
//   0  inicio (byte)            1  fin (byte, sin incluir)
//   2  paso 4.12: 0x1000 = 48 kHz, 0x0555 = 16 kHz
//   3  [7:0] volumen izq. [15:8] volumen der. [16] bucle [17] sonar; escribirla arranca
//      la voz desde el inicio, o la para si [17] = 0
//
// Una sola multiplicadora recorre las voces en cada muestra. La memoria la
// presta la RAM del programa: un byte por voz y muestra.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps
module pcm8 (
    input  wire        clk,
    input  wire        rst,
    input  wire        tick,                 // un pulso por muestra (48 kHz)
    input  wire        wr,
    input  wire [4:0]  wr_addr,              // {voz, registro}
    input  wire [31:0] wr_data,
    output wire [7:0]  busy,                 // voces sonando
    output reg         mem_req,
    output reg  [16:0] mem_addr,
    input  wire        mem_ack,              // mem_data valido en este ciclo
    input  wire [7:0]  mem_data,
    output reg  signed [15:0] left, right
);
    (* ramstyle = "MLAB, no_rw_check" *) reg [16:0] r_start [0:7];
    (* ramstyle = "MLAB, no_rw_check" *) reg [16:0] r_end   [0:7];
    (* ramstyle = "MLAB, no_rw_check" *) reg [15:0] r_step  [0:7];
    (* ramstyle = "MLAB, no_rw_check" *) reg [16:0] r_ctl   [0:7];
    (* ramstyle = "MLAB, no_rw_check" *) reg [28:0] r_pos   [0:7];     // 17.12
    reg [7:0] on = 8'd0, kick = 8'd0;
    assign busy = on | kick;

    wire [2:0] wv = wr_addr[4:2];
    always @(posedge clk) if (wr) case (wr_addr[1:0])
        2'd0: r_start[wv] <= wr_data[16:0];
        2'd1: r_end[wv]   <= wr_data[16:0];
        2'd2: r_step[wv]  <= wr_data[15:0];
        2'd3: r_ctl[wv]   <= wr_data[16:0];
    endcase

    localparam [2:0] IDLE = 0, LOAD = 1, CHECK = 2, FETCH = 3, MUL_L = 4, MUL_R = 5, NEXT = 6, DONE = 7;
    reg [2:0]  st = IDLE, v = 3'd0;
    reg [16:0] s_start, s_end;
    reg [15:0] s_step;
    reg [16:0] s_ctl;
    reg [28:0] pos;
    reg signed [7:0]  smp;
    reg signed [19:0] acc_l, acc_r;
    wire [7:0] vol = st == MUL_L ? s_ctl[7:0] : s_ctl[15:8];
    wire signed [16:0] prod = smp * $signed({1'b0, vol});              // +-128 * 255

    function automatic signed [15:0] sat(input signed [19:0] x);
        sat = x > 20'sd32767 ? 16'sh7FFF : x < -20'sd32768 ? 16'sh8000 : x[15:0];
    endfunction

    always @(posedge clk) begin
        mem_req <= 1'b0;
        case (st)
            IDLE: if (tick) begin v <= 3'd0; acc_l <= 20'sd0; acc_r <= 20'sd0; st <= LOAD; end
            LOAD: begin
                s_start <= r_start[v]; s_end <= r_end[v]; s_step <= r_step[v]; s_ctl <= r_ctl[v];
                pos <= kick[v] ? {r_start[v], 12'd0} : r_pos[v];
                if (kick[v]) begin kick[v] <= 1'b0; on[v] <= 1'b1; end
                st <= (kick[v] || on[v]) ? CHECK : NEXT;
            end
            CHECK:
                if (pos[28:12] >= s_end) begin
                    if (s_ctl[16] && s_start < s_end) pos <= {s_start, 12'd0};
                    else begin on[v] <= 1'b0; st <= NEXT; end
                end else begin mem_req <= 1'b1; mem_addr <= pos[28:12]; st <= FETCH; end
            FETCH: begin
                mem_req <= !mem_ack;
                if (mem_ack) begin smp <= mem_data; st <= MUL_L; end
            end
            MUL_L: begin acc_l <= acc_l + prod; st <= MUL_R; end
            MUL_R: begin acc_r <= acc_r + prod; r_pos[v] <= pos + {13'd0, s_step}; st <= NEXT; end
            NEXT: if (v == 3'd7) st <= DONE; else begin v <= v + 3'd1; st <= LOAD; end
            DONE: begin left <= sat(acc_l); right <= sat(acc_r); st <= IDLE; end
        endcase
        // las ordenes de la CPU mandan
        if (wr && wr_addr[1:0] == 2'd3) begin kick[wv] <= wr_data[17]; if (!wr_data[17]) on[wv] <= 1'b0; end
        if (rst) begin st <= IDLE; on <= 8'd0; kick <= 8'd0; left <= 16'sd0; right <= 16'sd0; end
    end
    initial begin left = 16'sd0; right = 16'sd0; mem_req = 1'b0; end
endmodule
`default_nettype wire
