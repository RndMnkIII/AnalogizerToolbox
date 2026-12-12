// n64_pad_map.sv
// Trama N64 (32 bits, MSB = primer bit recibido):
//  [31]A [30]B [29]Z [28]Start [27]Up [26]Down [25]Left [24]Right
//  [23]Reset(L+R+Start, flag del hardware) [22]0 [21]L [20]R [19]C-Up [18]C-Down [17]C-Left [16]C-Right
//  [15:8] X con signo (+ = derecha)   [7:0] Y con signo (+ = arriba)
//
// Salida btn con el orden de p#_btn_state de Analogizer (activo a 1 = pulsado):
//  {ST,SEL,R3,L3,R2,L2,R1,L1,Y,X,B,A,R,L,D,U}  -> bit15 ... bit0
// Mapeo por defecto (EDITAR AQUI si el core necesita otro):
//  A->A  B->B  Start->ST  L->L1  R->R1  Z->L2
//  C-Left->X  C-Up->Y  C-Right->R2  C-Down->R3
//  D-pad U/D/L/R, y el stick se OR-ea al D-pad si pasa STICK_THRESH
module n64_pad_map #(
  parameter integer STICK_THRESH = 40,   // el stick N64 llega a ~ +-80
  parameter integer STICK_AS_DPAD = 1
)(
  input  logic [31:0]        raw,
  input  logic               present,
  output logic [15:0]        btn,
  output logic signed [7:0]  stick_x,
  output logic signed [7:0]  stick_y
);
  wire signed [7:0] sx = raw[15:8];
  wire signed [7:0] sy = raw[7:0];

  wire st_up    = (STICK_AS_DPAD != 0) && (sy >  STICK_THRESH);
  wire st_down  = (STICK_AS_DPAD != 0) && (sy < -STICK_THRESH);
  wire st_left  = (STICK_AS_DPAD != 0) && (sx < -STICK_THRESH);
  wire st_right = (STICK_AS_DPAD != 0) && (sx >  STICK_THRESH);

  wire [15:0] b_raw = {
    raw[28],                      // 15 ST  <- Start
    1'b0,                         // 14 SEL
    raw[18],                      // 13 R3  <- C-Down
    1'b0,                         // 12 L3
    raw[16],                      // 11 R2  <- C-Right
    raw[29],                      // 10 L2  <- Z
    raw[20],                      //  9 R1  <- R
    raw[21],                      //  8 L1  <- L
    raw[19],                      //  7 Y   <- C-Up
    raw[17],                      //  6 X   <- C-Left
    raw[30],                      //  5 B
    raw[31],                      //  4 A
    raw[24] | st_right,           //  3 R
    raw[25] | st_left,            //  2 L
    raw[26] | st_down,            //  1 D
    raw[27] | st_up               //  0 U
  };

  assign btn     = present ? b_raw : 16'd0;
  assign stick_x = present ? sx    : 8'sd0;
  assign stick_y = present ? sy    : 8'sd0;
endmodule
