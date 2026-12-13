//------------------------------------------------------------------------------
// cfg_file.sv - Carga y guardado de los dos ficheros de configuracion
//
//   A  /Assets/analogizer/common/analogizer.bin   (data slot 10)
//   B  /Assets/jtpatreon/common/crtcfg.bin        (data slot 11, jtcores)
//
// Todo en el dominio clk_74a (el del bridge de la APF).
//
// CARGA : cada data slot (data.json) apunta a su LOAD_ADDR. Si el fichero
//         existe, la Pocket lo escribe ahi antes del "all complete". Si no, no
//         llega ninguna escritura y 'on_disk'/'on_disk2' quedan a 0.
// GRABACION (al cambiar save_tgl), primero A y despues B:
//         1) Target 0192 "Open new file into data slot" (crear + redimensionar
//            a 4 bytes). La Pocket lee la ruta/flags/tamano de PARAM_ADDR.
//         2) Target 0184 "Data slot write": la Pocket lee 4 bytes de PAYLOAD_ADDR.
//         Al primer error se para; res_file dice en que fichero fue.
//
// Lecturas del bridge: el dato se registra con el pulso 'bridge_rd', igual que
// hace core_bridge_cmd.v. La APF lee con una palabra de desfase (ver cabecera de
// io_bridge_peripheral.v): un mux combinacional devolveria la palabra siguiente.
//
// Con bridge_endian_little = 0 el byte 0 de un fichero viaja en [31:24].
// analogizer.bin es una palabra little-endian (de ahi swap()); crtcfg.bin es
// big-endian y va tal cual.
//------------------------------------------------------------------------------
`default_nettype none
`timescale 1ns/1ps

module cfg_file #(
    parameter [15:0] SLOT_ID       = 16'd10,
    parameter [31:0] LOAD_ADDR     = 32'hF700_0000,
    parameter [31:0] PARAM_ADDR    = 32'h1000_0000,
    parameter [31:0] PAYLOAD_ADDR  = 32'h1000_1000,
    parameter [15:0] SLOT_ID2      = 16'd11,
    parameter [31:0] LOAD_ADDR2    = 32'hF700_1000,
    parameter [31:0] PARAM_ADDR2   = 32'h1000_0200,
    parameter [31:0] PAYLOAD_ADDR2 = 32'h1000_1100,
    parameter [31:0] TIMEOUT       = 32'd371_250_000   // 5 s a 74,25 MHz
)(
    input  wire        clk,                 // clk_74a
    input  wire        rst,

    // bridge APF
    input  wire [31:0] bridge_addr,
    input  wire        bridge_rd,
    input  wire        bridge_wr,
    input  wire [31:0] bridge_wr_data,
    output reg  [31:0] rd_data,             // respuesta para 0x1000_xxxx
    input  wire        dataslot_allcomplete,

    // estado tras el arranque
    output reg         loaded,              // la APF termino de cargar los slots
    output reg         on_disk,             // file_word refleja el fichero de la SD
    output reg  [31:0] file_word,           // analogizer.bin: cargada o grabada
    output reg  [31:0] boot_word,           // la de arranque (0 si no hay fichero)
    output reg         on_disk2,
    output reg  [31:0] file_word2,          // crtcfg.bin ([31:24] = primer byte)

    // peticion de guardado (viene del dominio de video)
    input  wire        save_tgl,            // cada cambio = una peticion
    input  wire [31:0] save_word,           // estables antes de cambiar save_tgl
    input  wire [31:0] save_word2,
    input  wire [1:0]  save_mask,           // [0] analogizer.bin, [1] crtcfg.bin
    output reg         done_tgl,            // cada cambio = guardado terminado
    output reg  [1:0]  res_stage,           // 0 OK, 1 error al abrir, 2 al escribir, 3 timeout
    output reg  [2:0]  res_code,            // codigo devuelto por la APF
    output reg         res_file,            // fichero del ultimo comando: 0 A, 1 B

    // comandos Target (core_bridge_cmd)
    output reg         ds_openfile,
    output reg         ds_write,
    output wire [15:0] ds_id,
    output wire [31:0] ds_slotoffset,
    output wire [31:0] ds_bridgeaddr,
    output wire [31:0] ds_length,
    output wire [31:0] ds_param_struct,
    input  wire        ds_done,
    input  wire [2:0]  ds_err
);
    reg sel = 1'b0;                          // fichero en curso
    assign ds_id           = sel ? SLOT_ID2      : SLOT_ID;
    assign ds_slotoffset   = 32'd0;
    assign ds_bridgeaddr   = sel ? PAYLOAD_ADDR2 : PAYLOAD_ADDR;
    assign ds_length       = 32'd4;
    assign ds_param_struct = sel ? PARAM_ADDR2   : PARAM_ADDR;

    function [31:0] swap(input [31:0] w);
        swap = {w[7:0], w[15:8], w[23:16], w[31:24]};
    endfunction

    //---------------------------------------------------------------- carga
    initial begin
        loaded = 1'b0; on_disk = 1'b0; on_disk2 = 1'b0;
        file_word = 32'd0; file_word2 = 32'd0; boot_word = 32'd0;
    end

    //---------------------------------------------------------------- guardado
    localparam [2:0] S_IDLE = 3'd0, S_OPEN = 3'd1, S_OPEN_W = 3'd2,
                     S_WR = 3'd3, S_WR_W = 3'd4, S_END = 3'd5;

    reg [2:0]  st = S_IDLE;
    reg [2:0]  tgl_sync = 3'd0;
    reg [31:0] payload = 32'd0;
    reg [31:0] payload2 = 32'd0;
    reg [1:0]  mask = 2'd0;
    reg [31:0] timer = 32'd0;
    reg        done_q = 1'b0;

    wire save_req  = tgl_sync[2] ^ tgl_sync[1];
    wire done_rise = ds_done & ~done_q;   // 'done' queda alto hasta el siguiente comando

    initial begin
        done_tgl = 1'b0; res_stage = 2'd0; res_code = 3'd0; res_file = 1'b0;
        ds_openfile = 1'b0; ds_write = 1'b0;
    end

    always @(posedge clk) begin
        tgl_sync    <= {tgl_sync[1:0], save_tgl};
        done_q      <= ds_done;
        ds_openfile <= 1'b0;
        ds_write    <= 1'b0;

        if (rst) begin
            st       <= S_IDLE;
            loaded   <= 1'b0;
            on_disk  <= 1'b0;
            on_disk2 <= 1'b0;
        end else begin
            // Carga inicial: solo se admite antes del primer "all complete"
            if (bridge_wr && !loaded && bridge_addr == LOAD_ADDR) begin
                file_word <= swap(bridge_wr_data);
                on_disk   <= 1'b1;
            end
            if (bridge_wr && !loaded && bridge_addr == LOAD_ADDR2) begin
                file_word2 <= bridge_wr_data;
                on_disk2   <= 1'b1;
            end
            if (dataslot_allcomplete && !loaded) begin
                loaded    <= 1'b1;
                boot_word <= on_disk ? file_word : 32'd0;
            end

            case (st)
            S_IDLE: if (save_req) begin
                        payload     <= save_word;
                        payload2    <= save_word2;
                        mask        <= save_mask;
                        sel         <= !save_mask[0];
                        ds_openfile <= 1'b1;
                        timer       <= 32'd0;
                        st          <= S_OPEN;
                    end
            S_OPEN: st <= S_OPEN_W;
            S_OPEN_W: begin
                        timer <= timer + 32'd1;
                        if (done_rise) begin
                            if (ds_err <= 3'd1) begin        // 0 abierto, 1 creado+abierto
                                st <= S_WR;
                            end else begin
                                res_stage <= 2'd1; res_code <= ds_err; st <= S_END;
                            end
                        end else if (timer >= TIMEOUT) begin
                            res_stage <= 2'd3; res_code <= 3'd0; st <= S_END;
                        end
                    end
            S_WR:   begin
                        ds_write <= 1'b1;
                        timer    <= 32'd0;
                        st       <= S_WR_W;
                    end
            S_WR_W: begin
                        timer <= timer + 32'd1;
                        if (done_rise) begin
                            res_code  <= ds_err;
                            res_stage <= (ds_err == 3'd0) ? 2'd0 : 2'd2;
                            st        <= S_END;
                            if (ds_err == 3'd0) begin
                                if (!sel) begin
                                    file_word <= payload;
                                    on_disk   <= 1'b1;
                                    if (mask[1]) begin       // ahora el segundo
                                        sel         <= 1'b1;
                                        ds_openfile <= 1'b1;
                                        timer       <= 32'd0;
                                        st          <= S_OPEN;
                                    end
                                end else begin
                                    file_word2 <= payload2;
                                    on_disk2   <= 1'b1;
                                end
                            end
                        end else if (timer >= TIMEOUT) begin
                            res_stage <= 2'd3; res_code <= 3'd0; st <= S_END;
                        end
                    end
            S_END:  begin
                        res_file <= sel;
                        done_tgl <= ~done_tgl;   // res_* estables
                        st       <= S_IDLE;
                    end
            default: st <= S_IDLE;
            endcase
        end
    end

    //---------------------------------------------------------------- lecturas
    // Param struct del comando 0192: ruta (256 bytes) + flags + tamano.
    initial rd_data = 32'd0;

    always @(posedge clk) begin
        if (bridge_rd) begin
            case (bridge_addr)
                // "/Assets/analogizer/common/analogizer.bin"
                PARAM_ADDR + 32'h000: rd_data <= 32'h2F41_7373; // "/Ass"
                PARAM_ADDR + 32'h004: rd_data <= 32'h6574_732F; // "ets/"
                PARAM_ADDR + 32'h008: rd_data <= 32'h616E_616C; // "anal"
                PARAM_ADDR + 32'h00C: rd_data <= 32'h6F67_697A; // "ogiz"
                PARAM_ADDR + 32'h010: rd_data <= 32'h6572_2F63; // "er/c"
                PARAM_ADDR + 32'h014: rd_data <= 32'h6F6D_6D6F; // "ommo"
                PARAM_ADDR + 32'h018: rd_data <= 32'h6E2F_616E; // "n/an"
                PARAM_ADDR + 32'h01C: rd_data <= 32'h616C_6F67; // "alog"
                PARAM_ADDR + 32'h020: rd_data <= 32'h697A_6572; // "izer"
                PARAM_ADDR + 32'h024: rd_data <= 32'h2E62_696E; // ".bin" (resto = 0)
                PARAM_ADDR + 32'h100: rd_data <= 32'd3;         // flags: crear + redimensionar
                PARAM_ADDR + 32'h104: rd_data <= 32'd4;         // tamano deseado
                PAYLOAD_ADDR:         rd_data <= swap(payload);
                // "/Assets/jtpatreon/common/crtcfg.bin"
                PARAM_ADDR2 + 32'h000: rd_data <= 32'h2F41_7373; // "/Ass"
                PARAM_ADDR2 + 32'h004: rd_data <= 32'h6574_732F; // "ets/"
                PARAM_ADDR2 + 32'h008: rd_data <= 32'h6A74_7061; // "jtpa"
                PARAM_ADDR2 + 32'h00C: rd_data <= 32'h7472_656F; // "treo"
                PARAM_ADDR2 + 32'h010: rd_data <= 32'h6E2F_636F; // "n/co"
                PARAM_ADDR2 + 32'h014: rd_data <= 32'h6D6D_6F6E; // "mmon"
                PARAM_ADDR2 + 32'h018: rd_data <= 32'h2F63_7274; // "/crt"
                PARAM_ADDR2 + 32'h01C: rd_data <= 32'h6366_672E; // "cfg."
                PARAM_ADDR2 + 32'h020: rd_data <= 32'h6269_6E00; // "bin"
                PARAM_ADDR2 + 32'h100: rd_data <= 32'd3;
                PARAM_ADDR2 + 32'h104: rd_data <= 32'd4;
                PAYLOAD_ADDR2:         rd_data <= payload2;
                default:               rd_data <= 32'd0;
            endcase
        end
    end
endmodule
`default_nettype wire
