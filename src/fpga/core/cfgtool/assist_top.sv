//------------------------------------------------------------------------------
// assist_top.sv - Analogizer Jr. dentro del core: ayuda contextual con globo.
//
//   help_ctrl     botones (SELECT largo), mensaje, maquina de escribir
//   jr_anim       fotograma y movimiento de Jr.
//   jr_layer      capa de sprites (Jr., 40x48; con 'xmas', el look navideno)
//   bubble_layer  capa del globo y su texto
//
// Va entre los botones y menu_ctrl, y sobre la imagen de ui_top.  Las capas dan
// 'op' (hay pixel suyo) y 'rgb' con el mismo retardo que text_layer (3 ciclos).
// La posicion, el mapa y el mensaje se fijan una vez por cuadro ('fstart'), asi
// no hay cuadros a medias.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module assist_top #(
    parameter [25:0] HOLD     = 26'd6_000_000,
    parameter [23:0] TYPE_CYC = 24'd80_000,
    parameter [27:0] WEL_CYC  = 28'd36_000_000,
    parameter [24:0] HIT_CYC  = 25'd18_000_000,
    parameter [23:0] TICK     = 24'd300_000
)(
    input  wire        clk,
    input  wire        rst,
    input  wire [15:0] keys,
    output wire [15:0] keys_out,
    input  wire        en,
    input  wire        lang,
    input  wire        inited,
    input  wire        info_on,
    input  wire [2:0]  notice,
    input  wire        pad_on,
    input  wire        gun_on,
    input  wire        pat_on,
    input  wire        xmas,              // look navideno de Jr. (1 dic - 6 ene, lo decide xmas_date)
    input  wire        splash,
    input  wire [2:0]  page,
    input  wire [4:0]  cur,
    input  wire        shot,              // GunCon: disparo sobre la imagen (pulso)
    input  wire [8:0]  shot_x,
    input  wire [7:0]  shot_y,
    input  wire        fstart,            // pulso una vez por cuadro (en el borrado vertical)
    input  wire [8:0]  x,
    input  wire [7:0]  y,
    output wire [23:0] rgb,
    output wire        op
);
    localparam signed [9:0] JX0 = 10'sd2;         // ventana de Jr.: a la izquierda del globo
    localparam [5:0]        BX  = 6'd6;           // el globo empieza en la columna 6

    wire        show, talking, at_top, help_on, wel_on, hit_on;
    wire        hit;
    wire [4:0]  pose;
    wire [2:0]  nr;
    wire [15:0] tbase;
    wire [7:0]  revealed;

    help_ctrl #(.HOLD(HOLD), .TYPE_CYC(TYPE_CYC), .WEL_CYC(WEL_CYC), .HIT_CYC(HIT_CYC)) u_ctrl (
        .clk(clk), .rst(rst), .keys(keys), .keys_out(keys_out), .en(en), .lang(lang),
        .inited(inited), .info_on(info_on), .notice(notice), .pad_on(pad_on),
        .gun_on(gun_on), .pat_on(pat_on), .splash(splash), .page(page), .cur(cur),
        .hit(hit), .show(show), .talking(talking), .pose(pose), .nr(nr), .tbase(tbase),
        .revealed(revealed), .at_top(at_top), .help_on(help_on), .wel_on(wel_on),
        .hit_on(hit_on)
    );

    wire [6:0] map_idx;
    wire [4:0] fx_idx;
    wire signed [3:0] mx, my;
    jr_anim #(.TICK(TICK)) u_anim (
        .clk(clk), .pose(pose), .talking(talking), .xmas(xmas),
        .map_idx(map_idx), .fx_idx(fx_idx), .mx(mx), .my(my)
    );

    // posicion del globo: abajo (acaba en la fila 28) o arriba (desde la fila 6)
    wire [4:0] by_now = at_top ? 5'd6 : (5'd27 - {2'b00, nr});
    // Jr. se alinea con el globo: los pies con su borde inferior (la imagen ocupa
    // las filas 6 a 35 de la ventana) o la cabeza con su borde superior
    wire signed [9:0] jy_now = at_top ? ($signed({1'b0, by_now, 3'b000}) - 10'sd6 + $signed({{6{my[3]}}, my}))
                                      : ($signed({1'b0, by_now + {2'b00, nr} + 5'd2, 3'b000}) - 10'sd36 + $signed({{6{my[3]}}, my}));
    wire signed [9:0] jx_now = JX0 + $signed({{6{mx[3]}}, mx});

    reg        l_show = 1'b0, l_xmas = 1'b0;
    reg signed [9:0] l_jx = 10'sd0, l_jy = 10'sd0;
    reg [6:0]  l_map = 7'd0;
    reg [4:0]  l_fx = 5'd0, l_by = 5'd0;
    reg [2:0]  l_nr = 3'd2;
    reg [15:0] l_tbase = 16'd0;
    always @(posedge clk) if (fstart) begin
        l_show <= show; l_xmas <= xmas; l_jx <= jx_now; l_jy <= jy_now; l_map <= map_idx; l_fx <= fx_idx;
        l_by <= by_now; l_nr <= nr; l_tbase <= tbase;
    end

    // GunCon: un disparo da a Jr. si cae en su cuerpo (sin el margen vacio de los lados
    // y de arriba, y sin el gorro), con 2 pixeles de holgura
    wire signed [11:0] ax  = $signed({3'b000, shot_x});
    wire signed [11:0] ay  = $signed({4'b0000, shot_y});
    wire signed [11:0] jx12 = {{2{l_jx[9]}}, l_jx};
    wire signed [11:0] jy12 = {{2{l_jy[9]}}, l_jy};
    wire in_body = (ax >= jx12 + 12'sd4) && (ax < jx12 + 12'sd36) &&
                   (ay >= jy12 + 12'sd4) && (ay < jy12 + 12'sd37);
    assign hit = shot && l_show && in_body;

    wire [23:0] j_rgb, b_rgb;
    wire        j_op, b_op;
    jr_layer u_jr (
        .clk(clk), .x(x), .y(y), .show(l_show), .jx(l_jx), .jy(l_jy), .xmas(l_xmas),
        .map_idx(l_map), .fx_idx(l_fx), .rgb(j_rgb), .op(j_op)
    );
    bubble_layer u_bub (
        .clk(clk), .x(x), .y(y), .show(l_show), .bx(BX), .by(l_by), .nr(l_nr),
        .tbase(l_tbase), .revealed(revealed), .rgb(b_rgb), .op(b_op)
    );
    assign op  = j_op | b_op;
    assign rgb = b_op ? b_rgb : j_rgb;
endmodule
`default_nettype wire
