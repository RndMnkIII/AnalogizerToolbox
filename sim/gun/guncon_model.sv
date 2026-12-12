//------------------------------------------------------------------------------
// guncon_model.sv - Modelo de GunCon (G-Con45) para la simulacion
//
//  Como la real, no sabe nada del video: solo recibe el sincronismo compuesto
//  y "ve" cuando el haz pasa por donde apunta.  Mide
//     X = pulsos de 8 MHz desde el ultimo HSYNC
//     Y = lineas desde el VSYNC
//  y contesta al sondeo 01 42 ... con 63 5A botones X Y.
//  Sin luz en todo el cuadro: X=1, Y=0Ah.
//
//  La separacion de sincronismos es una idealizacion (el chip real no esta
//  documentado): VSYNC = el sincronismo pasa mas de 10 us activo; HSYNC =
//  flanco de bajada que llega tras mas de 20 us en reposo.
//------------------------------------------------------------------------------
`timescale 1ns/1ps

module guncon_model (
    input  wire       csync_n,      // lo que llega por el cable de sincronismo
    input  wire       beam,         // pulso: el haz esta en el punto apuntado
    input  wire [7:0] beam_level,   // brillo de ese punto
    // puerto PSX
    input  wire       sck,
    input  wire       cmd,
    input  wire       att_n,
    output reg        dat,
    output reg        ack_n
);
    bit        plugged = 1'b1;
    bit        aiming = 1'b1;       // 0: apuntando fuera de la pantalla
    int        opt_x = 0;           // retardo propio de la pistola (pulsos X)
    int        opt_y = 0;           // y en lineas
    bit        trigger = 0, btn_a = 0, btn_b = 0;

    // medida
    realtime   t_fall = 0, t_rise = 0, t_hs = 0, t_vs = 0;
    bit        vs_found = 0, lit = 0;
    int        rep_x = 1, rep_y = 10;          // lo que se contesta
    int        frames = 0;

    realtime   t_line = 63500.0;               // se mide: NTSC 63,5 us, PAL 64 us

    always @(negedge csync_n) begin
        t_fall = $realtime;
        if (t_fall - t_rise > 20000.0) begin
            if (t_fall - t_hs > 60000.0 && t_fall - t_hs < 67000.0) t_line = t_fall - t_hs;
            t_hs = t_fall;
            // el vertical termina cuando vuelve a haber lineas normales
            if (vs_found && t_fall - t_vs > 300000.0) vs_found = 0;
        end
    end
    // VSYNC: mas de 10 us activo (no hay otro flanco de bajada en ese tiempo)
    always @(negedge csync_n) begin : vsync_det
        realtime t0;
        t0 = $realtime;
        #10000;
        if (!csync_n && t_fall == t0 && !vs_found) begin
            vs_found = 1;
            t_vs = t0;
            frames++;
            if (!lit) begin rep_x = 1; rep_y = 10; end
            lit = 0;
        end
    end
    always @(posedge csync_n) t_rise = $realtime;

    always @(posedge beam) begin
        if (aiming && beam_level >= 8'h66 && t_vs > 0) begin   // hasta el 1er VSYNC, nada
            lit   = 1;
            rep_x = int'($floor(($realtime - t_hs) / 125.0)) + opt_x;
            rep_y = int'((t_hs - t_vs) / t_line) + opt_y;   // redondea
        end
    end

    //------------------------------------------------------------- puerto PSX
    byte unsigned reply [0:8];
    byte unsigned got [0:8];
    int  nbyte = 0;
    int  errors = 0;
    int  polls = 0;
    realtime t_att = 0, t_att_end = 0, t_sck = 0;
    realtime sck_min = 1e9, sck_max = 0;

    initial begin dat = 1'b1; ack_n = 1'b1; end

    function automatic void load();
        shortint unsigned b;
        b = 16'hFFFF;
        if (btn_a)   b[3]  = 0;
        if (trigger) b[13] = 0;
        if (btn_b)   b[14] = 0;
        reply[0] = 8'hFF; reply[1] = 8'h63; reply[2] = 8'h5A;
        reply[3] = b[7:0]; reply[4] = b[15:8];
        reply[5] = rep_x[7:0]; reply[6] = rep_x[15:8];
        reply[7] = rep_y[7:0]; reply[8] = rep_y[15:8];
    endfunction

    event ack_req;
    always @(ack_req) begin
        #5000 ack_n = 1'b0;
        #3000 ack_n = 1'b1;
    end

    int bitn = 0;
    byte unsigned rxb = 0;
    bit active = 0;

    always @(negedge att_n) begin
        t_att = $realtime; nbyte = 0; bitn = 0; active = plugged;
        if (plugged) load();
    end
    always @(posedge att_n) begin
        t_att_end = $realtime; dat = 1'b1; ack_n = 1'b1;
        if (active && nbyte == 9) begin
            polls++;
            if (got[0] != 8'h01 || got[1] != 8'h42) begin
                errors++;
                $display("modelo: orden rara %02x %02x", got[0], got[1]);
            end
        end
        active = 0;
    end

    always @(negedge sck) if (!att_n) begin
        if (bitn == 0 && nbyte == 0 && $realtime - t_att < 20000.0) begin
            errors++; $display("modelo: primer reloj demasiado pronto");
        end
        if (bitn != 0) begin
            if ($realtime - t_sck < sck_min) sck_min = $realtime - t_sck;
            if ($realtime - t_sck > sck_max) sck_max = $realtime - t_sck;
        end
        t_sck = $realtime;
        if (active && nbyte < 9) dat = reply[nbyte][bitn];
    end

    always @(posedge sck) if (!att_n) begin
        rxb[bitn] = cmd;
        if (bitn == 7) begin
            bitn = 0;
            if (nbyte < 9) got[nbyte] = rxb;
            nbyte++;
            if (active && nbyte < 9) -> ack_req;
        end else bitn++;
    end
endmodule
