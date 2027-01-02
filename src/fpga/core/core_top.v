//
// core_top.v - Analogizer Toolbox para Analogue Pocket (RndMnkIII)
//
// Genera /Assets/analogizer/common/analogizer.bin desde un menu en pantalla.
// Sin CPU: cfg_file (carga/grabacion) + ui_top (menu en modo texto) +
// openFPGA_Pocket_Analogizer (solo salida de video; SNAC desactivado).
//
// La lista de puertos es la de la plantilla openFPGA (la instancia apf_top).
//

`default_nettype none

module core_top (
//
// physical connections
//

///////////////////////////////////////////////////
// clock inputs 74.25mhz. not phase aligned, so treat these domains as asynchronous

input   wire            clk_74a, // mainclk1
input   wire            clk_74b, // mainclk1 

///////////////////////////////////////////////////
// cartridge interface
// switches between 3.3v and 5v mechanically
// output enable for multibit translators controlled by pic32

// GBA AD[15:8]
inout   wire    [7:0]   cart_tran_bank2,
output  wire            cart_tran_bank2_dir,

// GBA AD[7:0]
inout   wire    [7:0]   cart_tran_bank3,
output  wire            cart_tran_bank3_dir,

// GBA A[23:16]
inout   wire    [7:0]   cart_tran_bank1,
output  wire            cart_tran_bank1_dir,

// GBA [7] PHI#
// GBA [6] WR#
// GBA [5] RD#
// GBA [4] CS1#/CS#
//     [3:0] unwired
inout   wire    [7:4]   cart_tran_bank0,
output  wire            cart_tran_bank0_dir,

// GBA CS2#/RES#
inout   wire            cart_tran_pin30,
output  wire            cart_tran_pin30_dir,
// when GBC cart is inserted, this signal when low or weak will pull GBC /RES low with a special circuit
// the goal is that when unconfigured, the FPGA weak pullups won't interfere.
// thus, if GBC cart is inserted, FPGA must drive this high in order to let the level translators
// and general IO drive this pin.
output  wire            cart_pin30_pwroff_reset,

// GBA IRQ/DRQ
inout   wire            cart_tran_pin31,
output  wire            cart_tran_pin31_dir,

// infrared
input   wire            port_ir_rx,
output  wire            port_ir_tx,
output  wire            port_ir_rx_disable, 

// GBA link port
inout   wire            port_tran_si,
output  wire            port_tran_si_dir,
inout   wire            port_tran_so,
output  wire            port_tran_so_dir,
inout   wire            port_tran_sck,
output  wire            port_tran_sck_dir,
inout   wire            port_tran_sd,
output  wire            port_tran_sd_dir,
 
///////////////////////////////////////////////////
// cellular psram 0 and 1, two chips (64mbit x2 dual die per chip)

output  wire    [21:16] cram0_a,
inout   wire    [15:0]  cram0_dq,
input   wire            cram0_wait,
output  wire            cram0_clk,
output  wire            cram0_adv_n,
output  wire            cram0_cre,
output  wire            cram0_ce0_n,
output  wire            cram0_ce1_n,
output  wire            cram0_oe_n,
output  wire            cram0_we_n,
output  wire            cram0_ub_n,
output  wire            cram0_lb_n,

output  wire    [21:16] cram1_a,
inout   wire    [15:0]  cram1_dq,
input   wire            cram1_wait,
output  wire            cram1_clk,
output  wire            cram1_adv_n,
output  wire            cram1_cre,
output  wire            cram1_ce0_n,
output  wire            cram1_ce1_n,
output  wire            cram1_oe_n,
output  wire            cram1_we_n,
output  wire            cram1_ub_n,
output  wire            cram1_lb_n,

///////////////////////////////////////////////////
// sdram, 512mbit 16bit

output  wire    [12:0]  dram_a,
output  wire    [1:0]   dram_ba,
inout   wire    [15:0]  dram_dq,
output  wire    [1:0]   dram_dqm,
output  wire            dram_clk,
output  wire            dram_cke,
output  wire            dram_ras_n,
output  wire            dram_cas_n,
output  wire            dram_we_n,

///////////////////////////////////////////////////
// sram, 1mbit 16bit

output  wire    [16:0]  sram_a,
inout   wire    [15:0]  sram_dq,
output  wire            sram_oe_n,
output  wire            sram_we_n,
output  wire            sram_ub_n,
output  wire            sram_lb_n,

///////////////////////////////////////////////////
// vblank driven by dock for sync in a certain mode

input   wire            vblank,

///////////////////////////////////////////////////
// i/o to 6515D breakout usb uart

output  wire            dbg_tx,
input   wire            dbg_rx,

///////////////////////////////////////////////////
// i/o pads near jtag connector user can solder to

output  wire            user1,
input   wire            user2,

///////////////////////////////////////////////////
// RFU internal i2c bus 

inout   wire            aux_sda,
output  wire            aux_scl,

///////////////////////////////////////////////////
// RFU, do not use
output  wire            vpll_feed,


//
// logical connections
//

///////////////////////////////////////////////////
// video, audio output to scaler
output  wire    [23:0]  video_rgb,
output  wire            video_rgb_clock,
output  wire            video_rgb_clock_90,
output  wire            video_de,
output  wire            video_skip,
output  wire            video_vs,
output  wire            video_hs,
    
output  wire            audio_mclk,
input   wire            audio_adc,
output  wire            audio_dac,
output  wire            audio_lrck,

///////////////////////////////////////////////////
// bridge bus connection
// synchronous to clk_74a
output  wire            bridge_endian_little,
input   wire    [31:0]  bridge_addr,
input   wire            bridge_rd,
output  reg     [31:0]  bridge_rd_data,
input   wire            bridge_wr,
input   wire    [31:0]  bridge_wr_data,

///////////////////////////////////////////////////
// controller data
// 
// key bitmap:
//   [0]    dpad_up
//   [1]    dpad_down
//   [2]    dpad_left
//   [3]    dpad_right
//   [4]    face_a
//   [5]    face_b
//   [6]    face_x
//   [7]    face_y
//   [8]    trig_l1
//   [9]    trig_r1
//   [10]   trig_l2
//   [11]   trig_r2
//   [12]   trig_l3
//   [13]   trig_r3
//   [14]   face_select
//   [15]   face_start
//   [31:28] type
// joy values - unsigned
//   [ 7: 0] lstick_x
//   [15: 8] lstick_y
//   [23:16] rstick_x
//   [31:24] rstick_y
// trigger values - unsigned
//   [ 7: 0] ltrig
//   [15: 8] rtrig
//
input   wire    [31:0]  cont1_key,
input   wire    [31:0]  cont2_key,
input   wire    [31:0]  cont3_key,
input   wire    [31:0]  cont4_key,
input   wire    [31:0]  cont1_joy,
input   wire    [31:0]  cont2_joy,
input   wire    [31:0]  cont3_joy,
input   wire    [31:0]  cont4_joy,
input   wire    [15:0]  cont1_trig,
input   wire    [15:0]  cont2_trig,
input   wire    [15:0]  cont3_trig,
input   wire    [15:0]  cont4_trig
    
);

//------------------------------------------------------------------ sin usar
assign port_ir_tx = 0;
assign port_ir_rx_disable = 1;

assign bridge_endian_little = 0;

// port_tran_so: sincronismo de la GunCon (ver la seccion Analogizer)
assign port_tran_si = 1'bz;
assign port_tran_si_dir = 1'b0;
assign port_tran_sck = 1'bz;
assign port_tran_sck_dir = 1'b0;
assign port_tran_sd = 1'bz;
assign port_tran_sd_dir = 1'b0;

assign cram0_a = 'h0;
assign cram0_dq = {16{1'bZ}};
assign cram0_clk = 0;
assign cram0_adv_n = 1;
assign cram0_cre = 0;
assign cram0_ce0_n = 1;
assign cram0_ce1_n = 1;
assign cram0_oe_n = 1;
assign cram0_we_n = 1;
assign cram0_ub_n = 1;
assign cram0_lb_n = 1;

assign cram1_a = 'h0;
assign cram1_dq = {16{1'bZ}};
assign cram1_clk = 0;
assign cram1_adv_n = 1;
assign cram1_cre = 0;
assign cram1_ce0_n = 1;
assign cram1_ce1_n = 1;
assign cram1_oe_n = 1;
assign cram1_we_n = 1;
assign cram1_ub_n = 1;
assign cram1_lb_n = 1;

assign dram_a = 'h0;
assign dram_ba = 'h0;
assign dram_dq = {16{1'bZ}};
assign dram_dqm = 'h0;
assign dram_clk = 'h0;
assign dram_cke = 'h0;
assign dram_ras_n = 'h1;
assign dram_cas_n = 'h1;
assign dram_we_n = 'h1;

assign sram_a = 'h0;
assign sram_dq = {16{1'bZ}};
assign sram_oe_n  = 1;
assign sram_we_n  = 1;
assign sram_ub_n  = 1;
assign sram_lb_n  = 1;

assign dbg_tx = 1'bZ;
assign user1 = 1'bZ;
assign aux_scl = 1'bZ;
assign vpll_feed = 1'bZ;

//------------------------------------------------------------------ relojes
wire clk_vid;       //  6 MHz  pixel
wire clk_vid_90;    //  6 MHz  +90 (DDR de video APF)
wire clk_sys48;     // 48 MHz  Analogizer
wire pll_core_locked;
wire pll_core_locked_s;

mf_pllbase mp1 (
    .refclk   ( clk_74a ),
    .rst      ( 1'b0 ),
    .outclk_0 ( clk_vid ),
    .outclk_1 ( clk_vid_90 ),
    .outclk_2 ( ),
    .outclk_3 ( clk_sys48 ),
    .outclk_4 ( ),
    .locked   ( pll_core_locked )
);
synch_3 s01(pll_core_locked, pll_core_locked_s, clk_74a);

//------------------------------------------------------------------ bridge
wire [31:0] cmd_bridge_rd_data;
wire [31:0] cfg_rd_data;
wire [31:0] opt_rd_data;

always @(*) begin
    casex(bridge_addr)
    32'h1000xxxx: bridge_rd_data <= cfg_rd_data;          // param struct + payload
    32'h2000xxxx: bridge_rd_data <= opt_rd_data;          // ajustes (interact.json)
    32'hF8xxxxxx: bridge_rd_data <= cmd_bridge_rd_data;   // comandos APF
    default:      bridge_rd_data <= 32'd0;
    endcase
end

// comandos host/target
wire        reset_n;
wire        dataslot_requestread;
wire [15:0] dataslot_requestread_id;
wire        dataslot_requestwrite;
wire [15:0] dataslot_requestwrite_id;
wire [31:0] dataslot_requestwrite_size;
wire        dataslot_update;
wire [15:0] dataslot_update_id;
wire [31:0] dataslot_update_size;
wire        dataslot_allcomplete;
wire [31:0] rtc_epoch_seconds, rtc_date_bcd, rtc_time_bcd;
wire        rtc_valid;
wire        savestate_start, savestate_load;
wire        osnotify_inmenu;

wire        target_dataslot_openfile;
wire        target_dataslot_write;
wire        target_dataslot_ack;
wire        target_dataslot_done;
wire [2:0]  target_dataslot_err;
wire [15:0] target_dataslot_id;
wire [31:0] target_dataslot_slotoffset;
wire [31:0] target_dataslot_bridgeaddr;
wire [31:0] target_dataslot_length;
wire [31:0] target_buffer_param_struct;
wire [31:0] datatable_q;

core_bridge_cmd icb (
    .clk                    ( clk_74a ),
    .reset_n                ( reset_n ),

    .bridge_endian_little   ( bridge_endian_little ),
    .bridge_addr            ( bridge_addr ),
    .bridge_rd              ( bridge_rd ),
    .bridge_rd_data         ( cmd_bridge_rd_data ),
    .bridge_wr              ( bridge_wr ),
    .bridge_wr_data         ( bridge_wr_data ),

    .status_boot_done       ( pll_core_locked_s ),
    .status_setup_done      ( pll_core_locked_s ),
    .status_running         ( reset_n ),

    .dataslot_requestread       ( dataslot_requestread ),
    .dataslot_requestread_id    ( dataslot_requestread_id ),
    .dataslot_requestread_ack   ( 1'b1 ),
    .dataslot_requestread_ok    ( 1'b1 ),

    .dataslot_requestwrite      ( dataslot_requestwrite ),
    .dataslot_requestwrite_id   ( dataslot_requestwrite_id ),
    .dataslot_requestwrite_size ( dataslot_requestwrite_size ),
    .dataslot_requestwrite_ack  ( 1'b1 ),
    .dataslot_requestwrite_ok   ( 1'b1 ),

    .dataslot_update            ( dataslot_update ),
    .dataslot_update_id         ( dataslot_update_id ),
    .dataslot_update_size       ( dataslot_update_size ),

    .dataslot_allcomplete   ( dataslot_allcomplete ),

    .rtc_epoch_seconds      ( rtc_epoch_seconds ),
    .rtc_date_bcd           ( rtc_date_bcd ),
    .rtc_time_bcd           ( rtc_time_bcd ),
    .rtc_valid              ( rtc_valid ),

    .savestate_supported    ( 1'b0 ),
    .savestate_addr         ( 32'd0 ),
    .savestate_size         ( 32'd0 ),
    .savestate_maxloadsize  ( 32'd0 ),

    .savestate_start        ( savestate_start ),
    .savestate_start_ack    ( 1'b0 ),
    .savestate_start_busy   ( 1'b0 ),
    .savestate_start_ok     ( 1'b0 ),
    .savestate_start_err    ( 1'b0 ),

    .savestate_load         ( savestate_load ),
    .savestate_load_ack     ( 1'b0 ),
    .savestate_load_busy    ( 1'b0 ),
    .savestate_load_ok      ( 1'b0 ),
    .savestate_load_err     ( 1'b0 ),

    .osnotify_inmenu        ( osnotify_inmenu ),

    .target_dataslot_read       ( 1'b0 ),
    .target_dataslot_write      ( target_dataslot_write ),
    .target_dataslot_getfile    ( 1'b0 ),
    .target_dataslot_openfile   ( target_dataslot_openfile ),

    .target_dataslot_ack        ( target_dataslot_ack ),
    .target_dataslot_done       ( target_dataslot_done ),
    .target_dataslot_err        ( target_dataslot_err ),

    .target_dataslot_id         ( target_dataslot_id ),
    .target_dataslot_slotoffset ( target_dataslot_slotoffset ),
    .target_dataslot_bridgeaddr ( target_dataslot_bridgeaddr ),
    .target_dataslot_length     ( target_dataslot_length ),

    .target_buffer_param_struct ( target_buffer_param_struct ),
    .target_buffer_resp_struct  ( 32'd0 ),

    .datatable_addr         ( 10'd0 ),
    .datatable_wren         ( 1'b0 ),
    .datatable_data         ( 32'd0 ),
    .datatable_q            ( datatable_q )
);

//------------------------------------------------------------------ fichero
wire        cfg_loaded, cfg_on_disk, cfg_on_disk2;
wire [31:0] cfg_file_word, cfg_file_word2;      // analogizer.bin y crtcfg.bin
wire [31:0] cfg_boot_word;
wire        save_tgl, done_tgl;
wire [31:0] save_word, save_word2;
wire [1:0]  save_mask;
wire [1:0]  res_stage;
wire [2:0]  res_code;
wire        res_file;

cfg_file u_cfg (
    .clk                  ( clk_74a ),
    .rst                  ( ~pll_core_locked_s ),
    .bridge_addr          ( bridge_addr ),
    .bridge_rd            ( bridge_rd ),
    .bridge_wr            ( bridge_wr ),
    .bridge_wr_data       ( bridge_wr_data ),
    .rd_data              ( cfg_rd_data ),
    .dataslot_allcomplete ( dataslot_allcomplete ),
    .loaded               ( cfg_loaded ),
    .on_disk              ( cfg_on_disk ),
    .file_word            ( cfg_file_word ),
    .boot_word            ( cfg_boot_word ),
    .on_disk2             ( cfg_on_disk2 ),
    .file_word2           ( cfg_file_word2 ),
    .save_tgl             ( save_tgl ),
    .save_word            ( save_word ),
    .save_word2           ( save_word2 ),
    .save_mask            ( save_mask ),
    .done_tgl             ( done_tgl ),
    .res_stage            ( res_stage ),
    .res_code             ( res_code ),
    .res_file             ( res_file ),
    .ds_openfile          ( target_dataslot_openfile ),
    .ds_write             ( target_dataslot_write ),
    .ds_id                ( target_dataslot_id ),
    .ds_slotoffset        ( target_dataslot_slotoffset ),
    .ds_bridgeaddr        ( target_dataslot_bridgeaddr ),
    .ds_length            ( target_dataslot_length ),
    .ds_param_struct      ( target_buffer_param_struct ),
    .ds_done              ( target_dataslot_done ),
    .ds_err               ( target_dataslot_err )
);

//------------------------------------------------------------------ pantalla
wire        reset_vid_n;
wire [31:0] keys_vid;
synch_3               s02(reset_n, reset_vid_n, clk_vid);
synch_3 #(.WIDTH(32)) s03(cont1_key, keys_vid, clk_vid);

// Con el menu de la Pocket abierto los botones no son de Toolbox; al
// cerrarlo se esperan a que esten sueltos.
wire        inmenu_vid;
synch_3               s19(osnotify_inmenu, inmenu_vid, clk_vid);
reg         keys_hold = 1'b0;
always @(posedge clk_vid) begin
    if (inmenu_vid)                  keys_hold <= 1'b1;
    else if (keys_vid[15:0] == 16'd0) keys_hold <= 1'b0;
end
wire [15:0] menu_keys = (inmenu_vid || keys_hold) ? 16'd0 : keys_vid[15:0];

// ajustes del menu de la Pocket
wire [1:0]  opt_tv, opt_std;
wire        opt_sync, req_tgl;
wire [3:0]  opt_vs_ntsc, opt_vs_pal, req_idx;
wire signed [8:0] opt_cal_x, opt_cal_y;
wire [7:0]  opt_light;
wire        opt_help, opt_hlang;
wire [31:0] req_data;

opt_regs u_opt (
    .clk_74a        ( clk_74a ),
    .bridge_addr    ( bridge_addr ),
    .bridge_wr      ( bridge_wr ),
    .bridge_wr_data ( bridge_wr_data ),
    .rd_data        ( opt_rd_data ),
    .clk_vid        ( clk_vid ),
    .req_tgl        ( req_tgl ),
    .req_idx        ( req_idx ),
    .req_data       ( req_data ),
    .tv             ( opt_tv ),
    .std            ( opt_std ),
    .sync_comp      ( opt_sync ),
    .vs_ntsc        ( opt_vs_ntsc ),
    .vs_pal         ( opt_vs_pal ),
    .cal_x          ( opt_cal_x ),
    .cal_y          ( opt_cal_y ),
    .light          ( opt_light ),
    .help_on        ( opt_help ),
    .help_lang      ( opt_hlang )
);

// resto de mandos de la Pocket / Dock (PADS)
wire [31:0] keys2_vid, keys3_vid, keys4_vid;
synch_3 #(.WIDTH(32)) s06(cont2_key, keys2_vid, clk_vid);
synch_3 #(.WIDTH(32)) s07(cont3_key, keys3_vid, clk_vid);
synch_3 #(.WIDTH(32)) s08(cont4_key, keys4_vid, clk_vid);

// mandos del adaptador SNAC (recogidos en clk_sys48, ver mas abajo)
reg  [63:0] port_btn48 = 64'd0;
reg  [63:0] sticks48 = 64'd0;
reg  [3:0]  present48 = 4'd0;
reg  [7:0]  kbd48 = 8'd0;
wire [63:0] port_btn_vid, sticks_vid;
wire [3:0]  present_vid;
wire [7:0]  kbd_vid;
reg  [31:0] mouse48 = 32'd0;          // {listo, botones M/R/L, rueda, y, x}
wire [31:0] mouse_vid;
synch_3 #(.WIDTH(64)) s11(port_btn48, port_btn_vid, clk_vid);
synch_3 #(.WIDTH(64)) s12(sticks48, sticks_vid, clk_vid);
synch_3 #(.WIDTH(4))  s13(present48, present_vid, clk_vid);
synch_3 #(.WIDTH(8))  s14(kbd48, kbd_vid, clk_vid);
synch_3 #(.WIDTH(32)) s18(mouse48, mouse_vid, clk_vid);

// ordenes de las pestanas de test
wire        pad_on, vt_on;
wire [4:0]  snac_sel;
wire [3:0]  asg_sel, vt_video;

// prueba de sprites por YPbPr
wire        spr_on, spr_pause;
wire [1:0]  spr_mode, spr_speed, spr_bg;
wire [4:0]  spr_num;

// prueba de la GunCon
wire        gun_on, gun_poll_tgl, gun_csync;
wire [3:0]  gun_video;
wire        gun_res_tgl, gun_res_ok, gun_res_port;
wire [7:0]  gun_res_id;
wire [15:0] gun_res_btn, gun_res_x, gun_res_y;

wire [23:0] ui_rgb;
wire        ui_de, ui_hs, ui_vs;
wire [23:0] an_rgb;
wire        an_hs, an_vs, an_hb, an_vb, an_cs_ext, an_csync;

// Look navideno de Analogizer Jr.: del 1 de diciembre al 6 de enero segun la fecha que
// la Pocket manda al arrancar el core (orden 0x0090); ver cfgtool/xmas_date.sv
wire xmas_74, xmas_vid;
xmas_date u_xmas (
    .clk          ( clk_74a ),
    .rtc_valid    ( rtc_valid ),
    .rtc_date_bcd ( rtc_date_bcd ),
    .xmas         ( xmas_74 )
);
synch_3 s_xmas(xmas_74, xmas_vid, clk_vid);

wire reset48_n;
synch_3 s04(reset_n, reset48_n, clk_sys48);
`ifdef TOOLBOX2
// Toolbox 2 (prototipo): la maquina con CPU en lugar de la interfaz en SystemVerilog.
// Todavia no graba ni prueba mandos, asi que esas ordenes quedan quietas.
wire aud_tick;
wire signed [15:0] aud_l, aud_r;
soc_top u_soc (
    .clk48     ( clk_sys48 ),
    .rst48     ( ~reset48_n ),
    .clk_vid   ( clk_vid ),
    .rst_vid   ( ~reset_vid_n ),
    .keys      ( menu_keys ),
    .aud_tick  ( aud_tick ),
    .aud_l     ( aud_l ),
    .aud_r     ( aud_r ),
    .rgb       ( ui_rgb ),
    .de        ( ui_de ),
    .hs        ( ui_hs ),
    .vs        ( ui_vs ),
    .an_rgb    ( an_rgb ),
    .an_hs     ( an_hs ),
    .an_vs     ( an_vs ),
    .an_hblank ( an_hb ),
    .an_vblank ( an_vb ),
    .an_cs_ext ( an_cs_ext ),
    .an_csync  ( an_csync )
);
assign save_tgl = 0;
assign save_word = 0;
assign save_word2 = 0;
assign save_mask = 0;
assign pad_on = 0;
assign snac_sel = 0;
assign asg_sel = 0;
assign vt_on = 0;
assign vt_video = 0;
assign spr_on = 0;
assign spr_mode = 0;
assign spr_num = 0;
assign spr_speed = 0;
assign spr_bg = 0;
assign spr_pause = 0;
assign gun_on = 0;
assign gun_video = 0;
assign gun_poll_tgl = 0;
assign gun_csync = 1;
assign req_tgl = 0;
assign req_idx = 0;
assign req_data = 0;
`else
ui_top u_ui (
    .clk_vid   ( clk_vid ),
    .rst       ( ~reset_vid_n ),
    .keys      ( menu_keys ),
    .loaded    ( cfg_loaded ),
    .on_disk   ( cfg_on_disk ),
    .file_word ( cfg_file_word ),
    .on_disk2  ( cfg_on_disk2 ),
    .file_word2( cfg_file_word2 ),
    .save_tgl  ( save_tgl ),
    .save_word ( save_word ),
    .save_word2( save_word2 ),
    .save_mask ( save_mask ),
    .done_tgl  ( done_tgl ),
    .res_stage ( res_stage ),
    .res_code  ( res_code ),
    .res_file  ( res_file ),
    .port_btn     ( port_btn_vid ),
    .port_present ( present_vid ),
    .pk_btn       ( {keys4_vid[15:0], keys3_vid[15:0], keys2_vid[15:0], keys_vid[15:0]} ),
    .pk_type      ( {keys4_vid[31:28], keys3_vid[31:28], keys2_vid[31:28], keys_vid[31:28]} ),
    .sticks       ( sticks_vid ),
    .kbd_code     ( kbd_vid ),
    .mouse        ( mouse_vid ),
    .pad_on       ( pad_on ),
    .snac_sel     ( snac_sel ),
    .assign_out   ( asg_sel ),
    .vt_on        ( vt_on ),
    .vt_video     ( vt_video ),
    .spr_on       ( spr_on ),
    .spr_mode     ( spr_mode ),
    .spr_num      ( spr_num ),
    .spr_speed    ( spr_speed ),
    .spr_bg       ( spr_bg ),
    .spr_pause    ( spr_pause ),
    .gun_on       ( gun_on ),
    .gun_video    ( gun_video ),
    .gun_poll_tgl ( gun_poll_tgl ),
    .gun_csync    ( gun_csync ),
    .gun_res_tgl  ( gun_res_tgl ),
    .gun_res_ok   ( gun_res_ok ),
    .gun_res_id   ( gun_res_id ),
    .gun_res_port ( gun_res_port ),
    .gun_res_btn  ( gun_res_btn ),
    .gun_res_x    ( gun_res_x ),
    .gun_res_y    ( gun_res_y ),
    .opt_tv       ( opt_tv ),
    .opt_std      ( opt_std ),
    .opt_sync     ( opt_sync ),
    .opt_vs_ntsc  ( opt_vs_ntsc ),
    .opt_vs_pal   ( opt_vs_pal ),
    .opt_cal_x    ( opt_cal_x ),
    .opt_cal_y    ( opt_cal_y ),
    .opt_light    ( opt_light ),
    .opt_help     ( opt_help ),
    .xmas         ( xmas_vid ),
    .opt_hlang    ( opt_hlang ),
    .req_tgl      ( req_tgl ),
    .req_idx      ( req_idx ),
    .req_data     ( req_data ),
    .rgb       ( ui_rgb ),
    .de        ( ui_de ),
    .hs        ( ui_hs ),
    .vs        ( ui_vs ),
    // salida analogica: borrados propios y sincronismo compuesto normalizado
    .an_rgb    ( an_rgb ),
    .an_hs     ( an_hs ),
    .an_vs     ( an_vs ),
    .an_hblank ( an_hb ),
    .an_vblank ( an_vb ),
    .an_cs_ext ( an_cs_ext ),
    .an_csync  ( an_csync )
);
`endif

// salida a la pantalla del Pocket / Dock: HS y VS son pulsos de un ciclo
reg        ui_hs_q, ui_vs_q;
reg [23:0] apf_rgb;
reg        apf_de, apf_hs, apf_vs;
always @(posedge clk_vid) begin
    ui_hs_q <= ui_hs;
    ui_vs_q <= ui_vs;
    apf_rgb <= ui_rgb;
    apf_de  <= ui_de;
    apf_hs  <= ui_hs & ~ui_hs_q;
    apf_vs  <= ui_vs & ~ui_vs_q;
end

assign video_rgb_clock    = clk_vid;
assign video_rgb_clock_90 = clk_vid_90;
assign video_rgb          = apf_rgb;
assign video_de           = apf_de;
assign video_skip         = 1'b0;
assign video_hs           = apf_hs;
assign video_vs           = apf_vs;

//------------------------------------------------------------------ Analogizer
// Modulo de Xain'd Sleena (carpeta ../analogizer, con las entradas i_jb_* para
// N64 anadidas). Toma su configuracion de escrituras de bridge en 0xF7xx_xxxx:
// aqui se le escribe la palabra que toca en cada momento:
//   * normal: la de arranque con SNAC y asignacion a cero, para que no active
//     ningun mando. Cambiar de modo sin querer podria mandar 31 kHz a un CRT de
//     15 kHz, por eso no se actualiza al grabar. Sin fichero, desactivado.
//   * PADS: ademas el SNAC y la asignacion elegidos. N64 (0x15) NO se le
//     pasa: sus pines los lleva n64_snac_4p por las entradas i_jb_*.
//   * CRT: ademas el modo que se esta probando.
//   * GunCon: SNAC PSX (conf. B) y el modo de video que ya se estaba viendo;
//     el sincronismo para la pistola sale ademas por el puerto link.
//   * Sprites: el mismo video que ya salia (RGBS si no habia ninguno), pero lo
//     genera sprite_test.sv en lugar del menu.

// ordenes del menu (clk_vid -> clk_74a): se aceptan cuando llevan quietas 8 ciclos
wire [20:0] ctl_vid = {spr_on, gun_on, gun_video, pad_on, vt_on, snac_sel, asg_sel, vt_video};
wire [20:0] ctl_sync;
synch_3 #(.WIDTH(21)) s09(ctl_vid, ctl_sync, clk_74a);

reg [20:0] ctl_q = 21'd0;
reg [20:0] ctl = 21'd0;
reg [2:0]  ctl_cnt = 3'd0;
always @(posedge clk_74a) begin
    ctl_q <= ctl_sync;
    if (ctl_sync != ctl_q)   ctl_cnt <= 3'd0;
    else if (ctl_cnt != 3'd7) ctl_cnt <= ctl_cnt + 3'd1;
    else                      ctl <= ctl_q;
end

wire       t_spr  = ctl[20];
wire       t_gun  = ctl[19];
wire [3:0] t_gvid = ctl[18:15];
wire       t_pad  = ctl[14];
wire       t_vt   = ctl[13];
wire [4:0] t_snac = ctl[12:8];
wire [3:0] t_asg  = ctl[7:4];
wire [3:0] t_vid  = ctl[3:0];

wire       t_n64   = t_pad && (t_snac == 5'h15);
wire       t_ena   = t_spr | t_gun | t_vt | (t_pad && (t_snac != 5'd0)) | cfg_boot_word[5];
wire [3:0] t_video = t_gun ? t_gvid : t_vt ? t_vid :
                     cfg_boot_word[5] ? cfg_boot_word[13:10] : 4'd0;
wire [4:0] t_type  = t_gun ? 5'h11 : (t_pad && !t_n64) ? t_snac : 5'd0;
wire [31:0] an_word = {cfg_boot_word[31:14], t_video, (t_pad ? t_asg : 4'd0), t_ena, t_type};

reg        an_cfg_sent = 1'b0;
reg        an_cfg_wr   = 1'b0;
reg [31:0] an_cfg_data = 32'd0;
reg        an_pal74    = 1'b0;
reg        jb74        = 1'b0;
reg        pad74       = 1'b0;
always @(posedge clk_74a) begin
    an_cfg_wr <= 1'b0;
    if (cfg_loaded && (!an_cfg_sent || an_word != an_cfg_data)) begin
        an_cfg_sent <= 1'b1;
        an_cfg_wr   <= 1'b1;
        an_cfg_data <= an_word;
    end
    an_pal74 <= (t_video == 4'd4);
    jb74     <= cfg_loaded && t_n64;
    pad74    <= cfg_loaded && t_pad;
end

wire an_ena, an_pal, jb48, pad48;
synch_3 s05(an_cfg_data[5], an_ena, clk_sys48);
synch_3 s15(an_pal74, an_pal, clk_sys48);
synch_3 s16(jb74, jb48, clk_sys48);
synch_3 s17(pad74, pad48, clk_sys48);

// mandos N64: Joybus, hasta 4, sondeo a 250 Hz
wire        n64_p30, n64_p31, n64_bk0;
wire [63:0] n64_btn;
wire [31:0] n64_sx, n64_sy;
wire [3:0]  n64_present;

n64_snac_4p #(.CLK_HZ(48_000_000)) u_n64 (
    .clk       ( clk_sys48 ),
    .rst       ( ~reset48_n ),
    .ena       ( jb48 ),
    .port_en   ( 4'b1111 ),
    .poll      ( 1'b0 ),
    .oe_p30    ( n64_p30 ),
    .oe_p31    ( n64_p31 ),
    .oe_bank0  ( n64_bk0 ),
    .line      ( {cart_tran_bank0[7], cart_tran_bank0[4], cart_tran_pin31, cart_tran_pin30} ),
    .o_raw     ( ),
    .o_btn     ( n64_btn ),
    .o_stick_x ( n64_sx ),
    .o_stick_y ( n64_sy ),
    .o_present ( n64_present ),
    .o_valid   ( )
);

// lo que entrega el adaptador, para PADS
wire [15:0] sn_p1, sn_p2, sn_p3, sn_p4;
wire [31:0] sn_j1, sn_j2;                    // {ry, rx, ly, lx}, centro 0x80
wire        ps2_new;
wire [7:0]  ps2_code;
wire        mouse_valid, mouse_ready;
wire [2:0]  mouse_btn;
wire signed [8:0] mouse_dx, mouse_dy;
wire signed [4:0] mouse_dz;

// recorrido acumulado del raton, limitado a -128..+127 (boton derecho: a cero)
reg  [7:0]  mouse_x = 8'd0, mouse_y = 8'd0, mouse_w = 8'd0;
reg  [2:0]  mouse_b = 3'd0;

function [7:0] mouse_add(input [7:0] acc, input signed [8:0] d);
    reg signed [9:0] s;
    begin
        s = $signed(acc) + d;
        mouse_add = (s > 10'sd127) ? 8'h7F : (s < -10'sd128) ? 8'h80 : s[7:0];
    end
endfunction

always @(posedge clk_sys48) begin
    if (!pad48 || !mouse_ready) begin
        mouse_x <= 8'd0; mouse_y <= 8'd0; mouse_w <= 8'd0; mouse_b <= 3'd0;
    end else if (mouse_valid) begin
        mouse_b <= mouse_btn;
        mouse_x <= mouse_btn[1] ? 8'd0 : mouse_add(mouse_x, mouse_dx);
        mouse_y <= mouse_btn[1] ? 8'd0 : mouse_add(mouse_y, mouse_dy);
        mouse_w <= mouse_btn[1] ? 8'd0 : mouse_add(mouse_w, mouse_dz);
    end
    mouse48 <= {4'd0, pad48 & mouse_ready, mouse_b, mouse_w, mouse_y, mouse_x};
end

// sticks PSX a {y, x} con signo y arriba positivo, como los de N64
function [15:0] psx_stick(input [15:0] yx);
    psx_stick = {(yx[15:8] == 8'h00) ? 8'h7F : 8'h80 - yx[15:8], yx[7:0] ^ 8'h80};
endfunction

always @(posedge clk_sys48) begin
    port_btn48 <= jb48 ? n64_btn : {sn_p4, sn_p3, sn_p2, sn_p1};
    present48  <= jb48 ? n64_present : 4'd0;
    sticks48   <= jb48 ? {n64_sy[31:24], n64_sx[31:24], n64_sy[23:16], n64_sx[23:16],
                          n64_sy[15:8],  n64_sx[15:8],  n64_sy[7:0],   n64_sx[7:0]}
                       : {psx_stick(sn_j2[31:16]), psx_stick(sn_j1[31:16]),
                          psx_stick(sn_j2[15:0]),  psx_stick(sn_j1[15:0])};
    if (!pad48)       kbd48 <= 8'd0;
    else if (ps2_new) kbd48 <= ps2_code;
end

// pulso de pixel (6 MHz) en el dominio de 48 MHz: el modulo muestrea el video
// en su flanco de subida, tres ciclos despues de que cambie
reg       pix_t = 1'b0;
reg [1:0] pix_s = 2'b00;
reg       an_ce_pix = 1'b0;
always @(posedge clk_vid) pix_t <= ~pix_t;
always @(posedge clk_sys48) begin
    pix_s     <= {pix_s[0], pix_t};
    an_ce_pix <= pix_s[1] ^ pix_s[0];
end

//------------------------------------------------------------- prueba de sprites
// Genera su propio video (NTSC 240p/480i, PAL 288p/576i) en clk_sys48.  Las
// ordenes vienen de clk_vid (mismo PLL, relojes analizados juntos).
reg        spr_on48 = 1'b0, spr_pause48 = 1'b0;
reg [1:0]  spr_mode48 = 2'd0, spr_speed48 = 2'd1, spr_bg48 = 2'd0;
reg [4:0]  spr_num48 = 5'd4;
always @(posedge clk_sys48) begin
    spr_on48    <= spr_on;
    spr_mode48  <= spr_mode;
    spr_num48   <= spr_num;
    spr_speed48 <= spr_speed;
    spr_bg48    <= spr_bg;
    spr_pause48 <= spr_pause;
end
wire xmas48;
synch_3 s_xmas48(xmas_74, xmas48, clk_sys48);

wire        spr_ce, spr_hs, spr_vs, spr_hb, spr_vb, spr_cs;
wire [23:0] spr_rgb;
sprite_test u_sprites (
    .clk    ( clk_sys48 ),
    .on     ( spr_on48 ),
    .mode   ( spr_mode48 ),
    .num    ( spr_num48 ),
    .speed  ( spr_speed48 ),
    .bg     ( spr_bg48 ),
    .pause  ( spr_pause48 ),
    .xmas   ( xmas48 ),
    .ce_pix ( spr_ce ),
    .rgb    ( spr_rgb ),
    .hs     ( spr_hs ),
    .vs     ( spr_vs ),
    .hblank ( spr_hb ),
    .vblank ( spr_vb ),
    .csync  ( spr_cs )
);

// lo que entra al Analogizer: el menu o la prueba de sprites
wire [23:0] az_rgb = spr_on48 ? spr_rgb : an_rgb;
wire        az_hs  = spr_on48 ? spr_hs  : an_hs;
wire        az_vs  = spr_on48 ? spr_vs  : an_vs;
wire        az_hb  = spr_on48 ? spr_hb  : an_hb;
wire        az_vb  = spr_on48 ? spr_vb  : an_vb;
wire        az_cse = spr_on48 ? 1'b1    : an_cs_ext;
wire        az_cs  = spr_on48 ? spr_cs  : an_csync;
wire        az_ce  = spr_on48 ? spr_ce  : an_ce_pix;

// fase de subportadora (Fsc / 48 MHz * 2^40) y ventana del burst para Y/C
localparam [39:0] CHROMA_NTSC = 40'd81994830195;    // 3,579545 MHz
localparam [39:0] CHROMA_PAL  = 40'd101558653516;   // 4,433619 MHz
localparam [26:0] COLORBURST  = {7'd50, 10'd171, 10'd158};

// Sincronismo para la GunCon por el puerto link: SO en colector abierto (el
// adaptador pone la resistencia de pull-up), como en el core PlayStation.
wire gun_sync_low = gun_on && !gun_csync;
assign port_tran_so     = gun_sync_low ? 1'b0 : 1'bz;
assign port_tran_so_dir = gun_sync_low;

openFPGA_Pocket_Analogizer #(
    .MASTER_CLK_FREQ         ( 48_000_000 ),
    .LINE_LENGTH             ( 320 ),
    .ADDRESS_ANALOGIZER_CONFIG( 8'hF7 )
) analogizer (
    .clk_74a           ( clk_74a ),
    .i_clk             ( clk_sys48 ),
    .i_rst_apf         ( ~reset48_n ),
    .i_rst_core        ( ~reset48_n ),
    .i_ena             ( an_ena ),
    .i_jb_ena          ( jb48 ),
    .i_jb_pin30_low    ( n64_p30 ),
    .i_jb_pin31_low    ( n64_p31 ),
    .i_jb_bank0_low    ( n64_bk0 ),

    .video_clk         ( clk_sys48 ),
    .R                 ( az_rgb[23:16] ),
    .G                 ( az_rgb[15:8] ),
    .B                 ( az_rgb[7:0] ),
    .Hblank            ( az_hb ),
    .Vblank            ( az_vb ),
    .Hsync             ( az_hs ),
    .Vsync             ( az_vs ),
    .i_csync_ext_ena   ( az_cse ),
    .i_csync_ext       ( az_cs ),

    .bridge_endian_little      ( 1'b1 ),            // la palabra va ya en orden
    .bridge_addr               ( 32'hF700_0000 ),
    .bridge_rd                 ( 1'b0 ),
    .analogizer_bridge_rd_data ( ),
    .bridge_wr                 ( an_cfg_wr ),
    .bridge_wr_data            ( an_cfg_data ),

    .analogizer_ena_out        ( ),
    .snac_game_cont_type_out   ( ),
    .snac_cont_assignment_out  ( ),
    .analogizer_video_type_out ( ),
    .SC_fx_out                 ( ),
    .pocket_blank_screen_out   ( ),
    .analogizer_osd_out        ( ),

    .CHROMA_PHASE_INC  ( an_pal ? CHROMA_PAL : CHROMA_NTSC ),
    .COLORBURST_RANGE  ( COLORBURST ),
    .CHROMA_ADD        ( 5'd0 ),
    .CHROMA_MUL        ( 5'd0 ),
    .PALFLAG           ( an_pal ),

    .ce_pix            ( az_ce ),
    .scandoubler       ( 1'b1 ),

    .p1_btn_state      ( sn_p1 ),
    .p1_joy_state      ( sn_j1 ),
    .p2_btn_state      ( sn_p2 ),
    .p2_joy_state      ( sn_j2 ),
    .p3_btn_state      ( sn_p3 ),
    .p4_btn_state      ( sn_p4 ),
    .i_VIB_SW1         ( 2'b00 ),
    .i_VIB_DAT1        ( 8'h00 ),
    .i_VIB_SW2         ( 2'b00 ),
    .i_VIB_DAT2        ( 8'h00 ),
    .busy              ( ),

    .cart_tran_bank2         ( cart_tran_bank2 ),
    .cart_tran_bank2_dir     ( cart_tran_bank2_dir ),
    .cart_tran_bank3         ( cart_tran_bank3 ),
    .cart_tran_bank3_dir     ( cart_tran_bank3_dir ),
    .cart_tran_bank1         ( cart_tran_bank1 ),
    .cart_tran_bank1_dir     ( cart_tran_bank1_dir ),
    .cart_tran_bank0         ( cart_tran_bank0 ),
    .cart_tran_bank0_dir     ( cart_tran_bank0_dir ),
    .cart_tran_pin30         ( cart_tran_pin30 ),
    .cart_tran_pin30_dir     ( cart_tran_pin30_dir ),
    .cart_pin30_pwroff_reset ( cart_pin30_pwroff_reset ),
    .cart_tran_pin31         ( cart_tran_pin31 ),
    .cart_tran_pin31_dir     ( cart_tran_pin31_dir ),

    .DBG_TX            ( ),
    .o_stb             ( ),
    .o_ps2_code_new    ( ps2_new ),
    .o_ps2_code        ( ps2_code ),
    .o_mouse_valid     ( mouse_valid ),
    .o_mouse_btn       ( mouse_btn ),
    .i_gun_ena         ( gun_on ),
    .i_gun_poll_tgl    ( gun_poll_tgl ),
    .o_gun_done_tgl    ( gun_res_tgl ),
    .o_gun_ok          ( gun_res_ok ),
    .o_gun_id          ( gun_res_id ),
    .o_gun_port        ( gun_res_port ),
    .o_gun_btn         ( gun_res_btn ),
    .o_gun_x           ( gun_res_x ),
    .o_gun_y           ( gun_res_y ),
    .o_mouse_dx        ( mouse_dx ),
    .o_mouse_dy        ( mouse_dy ),
    .o_mouse_dz        ( mouse_dz ),
    .o_mouse_ready     ( mouse_ready )
);

//------------------------------------------------------------------ audio
// I2S en silencio (MCLK 12,288 MHz, SCLK = MCLK/4, LRCK = 48 kHz)
reg  [21:0] audgen_accum = 22'd0;
reg         audgen_mclk = 1'b0;
localparam [20:0] CYCLE_48KHZ = 21'd122880 * 2;

always @(posedge clk_74a) begin
    audgen_accum <= audgen_accum + CYCLE_48KHZ;
    if (audgen_accum >= 21'd742500) begin
        audgen_mclk  <= ~audgen_mclk;
        audgen_accum <= audgen_accum - 21'd742500 + CYCLE_48KHZ;
    end
end

reg  [1:0] aud_mclk_divider = 2'd0;
wire       audgen_sclk = aud_mclk_divider[1] /* synthesis keep */;
always @(posedge audgen_mclk) aud_mclk_divider <= aud_mclk_divider + 1'b1;

reg [4:0] audgen_lrck_cnt = 5'd0;
reg       audgen_lrck = 1'b0;
always @(negedge audgen_sclk) begin
    audgen_lrck_cnt <= audgen_lrck_cnt + 1'b1;
    if (audgen_lrck_cnt == 31) audgen_lrck <= ~audgen_lrck;
end

assign audio_mclk = audgen_mclk;
assign audio_lrck = audgen_lrck;
`ifdef TOOLBOX2
// La muestra se guarda en clk_sys48 justo despues de cada flanco de LRCK y se carga en el registro
// de desplazamiento un ciclo de SCLK mas tarde (325 ns): para entonces lleva tiempo quieta.
// I2S: el bit mas alto sale un SCLK despues del cambio de LRCK; LRCK a 0 es el canal izquierdo.
reg  [2:0]  lr48 = 3'd0;
reg  [15:0] i2s_hold = 16'd0, i2s_r = 16'd0;
always @(posedge clk_sys48) begin
    lr48 <= {lr48[1:0], audgen_lrck};
    if (lr48[2] && !lr48[1]) begin i2s_hold <= aud_l; i2s_r <= aud_r; end
    if (!lr48[2] && lr48[1]) i2s_hold <= i2s_r;
end
assign aud_tick = lr48[2] && !lr48[1];
reg  [15:0] i2s_sh = 16'd0;
always @(negedge audgen_sclk) i2s_sh <= (audgen_lrck_cnt == 5'd0) ? i2s_hold : {i2s_sh[14:0], 1'b0};
assign audio_dac = i2s_sh[15];
`else
assign audio_dac  = 1'b0;
`endif

endmodule
`default_nettype wire
