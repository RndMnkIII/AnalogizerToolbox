//------------------------------------------------------------------------------
// help_ctrl.sv - Control de la ayuda de Analogizer Jr. (dominio clk_vid)
//
//  * SELECT mantenido ~1 s en una pestana abre la ayuda de la opcion bajo el
//    cursor.  SELECT corto sigue siendo "ver el resumen", pero ahora se entrega
//    al soltar (este modulo lo retiene y lo reinyecta como un pulso).
//  * Con la ayuda abierta: arriba/abajo y izquierda/derecha (y L/R) siguen
//    moviendo el cursor y el globo cambia de opcion; A pasa a la pagina siguiente
//    (o cierra en la ultima; si el texto aun se esta escribiendo, lo termina);
//    B, X, Y, START y SELECT cierran, y el boton no llega al menu.
//  * Al arrancar, Jr. se presenta con un globo (la tecla que hay que mantener)
//    junto al resumen y unos segundos despues de cerrarlo.
//  * Con 'en' = 0 (opcion del menu de la Pocket) los botones pasan sin tocar.
//  * En la prueba de la GunCon, SELECT mantenido llama a Jr. igual que en las
//    pestanas (su mensaje es la ayuda de la prueba).  Si le das con el gatillo
//    ('hit', lo calcula assist_top), se asusta y dice que no le dispares durante
//    unos segundos.  Arriba/abajo siguen ajustando el retraso vertical.
//
//  Salidas para las capas: pose, filas y direccion del texto de la pagina, y los
//  caracteres ya escritos (maquina de escribir).
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module help_ctrl #(
    parameter [25:0] HOLD     = 26'd6_000_000,    // SELECT mantenido: 1 s
    parameter [23:0] TYPE_CYC = 24'd80_000,       // un caracter cada 13 ms
    parameter [27:0] WEL_CYC  = 28'd36_000_000,   // la presentacion dura 6 s tras el resumen
    parameter [24:0] HIT_CYC  = 25'd18_000_000,   // el susto dura 3 s
    parameter        IDX_FILE = "core/cfgtool/data/help_idx.hex",
    parameter        REC_FILE = "core/cfgtool/data/help_rec.hex"
)(
    input  wire        clk,
    input  wire        rst,
    input  wire [15:0] keys,
    output wire [15:0] keys_out,
    input  wire        en,
    input  wire        lang,                      // 0 ingles, 1 espanol

    // contexto (de menu_ctrl y ui_top)
    input  wire        inited,
    input  wire        info_on,
    input  wire [2:0]  notice,
    input  wire        pad_on,
    input  wire        gun_on,
    input  wire        pat_on,
    input  wire        splash,
    input  wire [2:0]  page,
    input  wire [4:0]  cur,
    input  wire        hit,                       // pulso: un disparo ha dado a Jr.

    // para las capas
    output wire        show,
    output wire        talking,
    output wire [4:0]  pose,
    output wire [2:0]  nr,
    output wire [15:0] tbase,
    output reg  [7:0]  revealed,
    output wire        at_top,                    // globo arriba (el cursor esta abajo)
    output wire        help_on,                   // para pruebas
    output wire        wel_on,
    output wire        hit_on                     // el susto esta en marcha
);
    import ui_pkg::*;
    import help_pkg::*;

    localparam [15:0] SWAL = 16'hC0F0;            // A B X Y SELECT START
    localparam [1:0]  S_IDLE = 2'd0, S_TIME = 2'd1, S_WAIT = 2'd2;

    (* romstyle = "M10K" *) reg [15:0] idxrom [0:511];
    (* romstyle = "M10K" *) reg [31:0] recrom [0:(1 << HELP_REC_AW) - 1];
    initial begin
        $readmemh(IDX_FILE, idxrom);
        $readmemh(REC_FILE, recrom);
    end

    wire ctx_ok  = inited && !splash && notice == 3'd0 && !pad_on && !gun_on && !pat_on;
    wire tab_ctx = ctx_ok && !info_on;
    // la prueba de la GunCon (pad_on sigue puesto: se entra desde PADS)
    wire gctx    = inited && !splash && notice == 3'd0 && gun_on && !pat_on;
    wire hctx    = tab_ctx || gctx;                // donde se puede abrir la ayuda

    reg  [15:0] kq = 16'd0;
    always @(posedge clk) kq <= keys;
    wire [15:0] press = keys & ~kq;

    reg        m_help = 1'b0, m_wel = 1'b0, welcomed = 1'b0, m_hit = 1'b0;
    reg [24:0] hcnt = 25'd0;
    reg [1:0]  ss = S_IDLE;
    reg [25:0] hold = 26'd0;
    reg [1:0]  pulse = 2'd0;
    reg [15:0] swallow = 16'd0;
    assign help_on = m_help;
    assign wel_on  = m_wel;
    assign hit_on  = m_hit;

    //---------------------------------------------------------- pagina actual
    reg  [9:0]  rec = 10'd0;
    initial revealed = 8'd0;
    reg  [15:0] q_idx;
    reg  [31:0] q_rec;
    always @(posedge clk) begin
        q_idx <= idxrom[{lang, (m_help && !gctx) ? page : 3'd0,
                         m_hit ? HELP_HIT : !m_help ? HELP_WELCOME : gctx ? HELP_GUN : cur}];
        q_rec <= recrom[rec[HELP_REC_AW-1:0]];
    end
    assign tbase = q_rec[15:0];
    assign nr    = q_rec[18:16];
    assign pose  = q_rec[23:19];
    wire   last  = q_rec[24];

    wire [7:0] total = {nr, 5'b00000} - {4'b0000, nr, 1'b0};            // nr*30
    wire       done  = (revealed >= total);

    //---------------------------------------------------------------- eventos
    wire start_hold = en && hctx && !m_help && press[14];
    wire ev_close   = m_help && hctx && (press[15] | press[14] | press[7] | press[6] | press[5]);
    wire ev_a       = m_help && hctx && press[4];
    wire hit_ev     = en && hit && m_help && gctx;
    wire ev_a_close = ev_a && done && last;
    wire close_now  = ev_close | ev_a_close;

    // los botones que ve menu_ctrl
    wire [15:0] mask  = (m_help ? SWAL : 16'd0) | swallow;
    wire        blk14 = (ss != S_IDLE) || start_hold;
    assign keys_out = !en ? keys :
                      ((keys & ~mask & ~(blk14 ? 16'h4000 : 16'h0000)) | (pulse != 2'd0 ? 16'h4000 : 16'h0000));

    //----------------------------------------------- cuando hay que cambiar de mensaje
    reg [2:0] page_q = 3'd0; reg [4:0] cur_q = 5'd0; reg mh_q = 1'b0, mw_q = 1'b0, lang_q = 1'b0, mt_q = 1'b0;
    reg [2:0] ldw = 3'd0;
    wire chg = (page != page_q) || (cur != cur_q) || (m_help != mh_q) || (m_wel != mw_q) || (lang != lang_q)
            || (m_hit != mt_q) || hit_ev;

    reg [23:0] tcnt = 24'd0;
    reg [27:0] wcnt = 28'd0;

    always @(posedge clk) begin
        page_q <= page; cur_q <= cur; mh_q <= m_help; mw_q <= m_wel; lang_q <= lang; mt_q <= m_hit;
        if (pulse != 2'd0) pulse <= pulse - 2'd1;
        swallow <= (swallow & keys) | (close_now ? (keys & SWAL) : 16'd0);

        if (rst || !en) begin
            ss <= S_IDLE; m_help <= 1'b0; m_wel <= 1'b0; m_hit <= 1'b0; pulse <= 2'd0; swallow <= 16'd0;
            if (rst) welcomed <= 1'b0;
        end else begin
            //---------------------------------------------- SELECT corto o largo
            case (ss)
                S_IDLE: if (start_hold) begin ss <= S_TIME; hold <= 26'd0; end
                S_TIME: if (!keys[14]) begin ss <= S_IDLE; pulse <= 2'd2; end         // corto: al menu
                        else if (!hctx) ss <= S_WAIT;
                        else if (hold == HOLD) begin
                            ss <= S_WAIT; m_help <= 1'b1; m_wel <= 1'b0;
                        end else hold <= hold + 26'd1;
                S_WAIT: if (!keys[14]) ss <= S_IDLE;
                default: ss <= S_IDLE;
            endcase

            //---------------------------------------------------- cerrar
            if (m_help && (!hctx || close_now)) m_help <= 1'b0;

            //---------------------------------------------------- susto (GunCon)
            if (hit_ev) begin m_hit <= 1'b1; hcnt <= 25'd0; end
            else if (!m_help) m_hit <= 1'b0;
            else if (m_hit) begin
                if (hcnt == HIT_CYC) m_hit <= 1'b0; else hcnt <= hcnt + 25'd1;
            end

            //------------------------------------------------ presentacion
            if (!welcomed && inited && !splash) begin
                welcomed <= 1'b1; m_wel <= 1'b1; wcnt <= 28'd0;
            end
            if (m_wel) begin
                if (!info_on && !splash) wcnt <= wcnt + 28'd1;
                if ((press != 16'd0 && !info_on && ctx_ok) || wcnt == WEL_CYC) m_wel <= 1'b0;
            end
        end

        //-------------------------------------------------- pagina y maquina de escribir
        if (chg) ldw <= 3'd3;
        else if (ldw != 3'd0) begin
            ldw <= ldw - 3'd1;
            if (ldw == 3'd1) begin rec <= q_idx[9:0]; revealed <= 8'd0; tcnt <= 24'd0; end
        end else if (ev_a && !done) revealed <= total;
        else if (ev_a && !last) begin rec <= rec + 10'd1; revealed <= 8'd0; tcnt <= 24'd0; end
        else if (show && !done) begin
            if (tcnt == TYPE_CYC - 24'd1) begin tcnt <= 24'd0; revealed <= revealed + 8'd1; end
            else tcnt <= tcnt + 24'd1;
        end
    end

    assign show    = en && ((m_help && hctx) || (m_wel && ctx_ok));
    assign talking = show && !done;

    //------------------------------------------------------------- colocacion
    // Abajo, salvo que la opcion marcada quede tapada: entonces arriba.
    wire [4:0] irow = item_row(page, cur);
    wire [4:0] thr  = 5'd27 - {2'b00, nr};
    assign at_top = m_help && !gctx && (irow + 5'd1 >= thr);
endmodule
`default_nettype wire
