// Night Slashers (US) - Analogue Pocket openFPGA top level. GPL-3.0
//   Game logic: Umberto Parisi (rmonic79), NightSlashers_MiSTer. Pocket wrapper and memory system: EmDav.
`default_nettype none

module core_top (
input   wire            clk_74a,
input   wire            clk_74b,

inout   wire    [7:0]   cart_tran_bank2,
output  wire            cart_tran_bank2_dir,
inout   wire    [7:0]   cart_tran_bank3,
output  wire            cart_tran_bank3_dir,
inout   wire    [7:0]   cart_tran_bank1,
output  wire            cart_tran_bank1_dir,
inout   wire    [7:4]   cart_tran_bank0,
output  wire            cart_tran_bank0_dir,
inout   wire            cart_tran_pin30,
output  wire            cart_tran_pin30_dir,
output  wire            cart_pin30_pwroff_reset,
inout   wire            cart_tran_pin31,
output  wire            cart_tran_pin31_dir,

input   wire            port_ir_rx,
output  wire            port_ir_tx,
output  wire            port_ir_rx_disable,

inout   wire            port_tran_si,
output  wire            port_tran_si_dir,
inout   wire            port_tran_so,
output  wire            port_tran_so_dir,
inout   wire            port_tran_sck,
output  wire            port_tran_sck_dir,
inout   wire            port_tran_sd,
output  wire            port_tran_sd_dir,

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

output  wire    [12:0]  dram_a,
output  wire    [1:0]   dram_ba,
inout   wire    [15:0]  dram_dq,
output  wire    [1:0]   dram_dqm,
output  wire            dram_clk,
output  wire            dram_cke,
output  wire            dram_ras_n,
output  wire            dram_cas_n,
output  wire            dram_we_n,

output  wire    [16:0]  sram_a,
inout   wire    [15:0]  sram_dq,
output  wire            sram_oe_n,
output  wire            sram_we_n,
output  wire            sram_ub_n,
output  wire            sram_lb_n,

input   wire            vblank,

output  wire            dbg_tx,
input   wire            dbg_rx,
output  wire            user1,
input   wire            user2,
inout   wire            aux_sda,
output  wire            aux_scl,
output  wire            vpll_feed,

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

output  wire            bridge_endian_little,
input   wire    [31:0]  bridge_addr,
input   wire            bridge_rd,
output  reg     [31:0]  bridge_rd_data,
input   wire            bridge_wr,
input   wire    [31:0]  bridge_wr_data,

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

// ---------------------------------------------------------------- safe tie-offs
assign port_ir_tx = 1'b0;
assign port_ir_rx_disable = 1'b1;
assign bridge_endian_little = 1'b0;
assign cart_tran_bank3 = 8'hzz;  assign cart_tran_bank3_dir = 1'b0;
assign cart_tran_bank2 = 8'hzz;  assign cart_tran_bank2_dir = 1'b0;
assign cart_tran_bank1 = 8'hzz;  assign cart_tran_bank1_dir = 1'b0;
assign cart_tran_bank0 = 4'hf;   assign cart_tran_bank0_dir = 1'b1;
assign cart_tran_pin30 = 1'b0;   assign cart_tran_pin30_dir = 1'bz;
assign cart_pin30_pwroff_reset = 1'b0;
assign cart_tran_pin31 = 1'bz;   assign cart_tran_pin31_dir = 1'b0;
assign port_tran_so = 1'bz;      assign port_tran_so_dir = 1'b0;
assign port_tran_si = 1'bz;      assign port_tran_si_dir = 1'b0;
assign port_tran_sck = 1'bz;     assign port_tran_sck_dir = 1'b0;
assign port_tran_sd = 1'bz;      assign port_tran_sd_dir = 1'b0;

assign dbg_tx = 1'bZ; assign user1 = 1'bZ; assign aux_scl = 1'bZ; assign vpll_feed = 1'bZ;

// ---------------------------------------------------------------- clocks
wire clk_sys, clk_vid, clk_vid_90, clk_sdo, pll_core_locked;     // 96 MHz, 6.857 MHz, 6.857 MHz 90 deg, 96 MHz ~214 deg
mf_pllbase mp1 ( .refclk(clk_74a), .rst(1'b0), .outclk_0(clk_sys), .outclk_1(), .outclk_2(clk_vid), .outclk_3(clk_vid_90), .outclk_4(clk_sdo), .locked(pll_core_locked) );

altddio_out #(
    .extend_oe_disable("OFF"), .intended_device_family("Cyclone V"), .invert_output("OFF"),
    .lpm_hint("UNUSED"), .lpm_type("altddio_out"), .oe_reg("UNREGISTERED"), .power_up_high("OFF"), .width(1)
) sdramclk_ddr (
    .datain_h(1'b1), .datain_l(1'b0), .outclock(clk_sdo), .dataout(dram_clk),
    .aclr(1'b0), .aset(1'b0), .oe(1'b1), .outclocken(1'b1), .sclr(1'b0), .sset(1'b0)
);
assign dram_cke = 1'b1;

reg [3:0] por_cnt = 4'd0; reg por_rst = 1'b1; reg [2:0] lock_s = 3'b000;
always @(posedge clk_sys) begin
    lock_s <= {lock_s[1:0], pll_core_locked};
    if (!lock_s[2]) begin por_cnt <= 4'd0; por_rst <= 1'b1; end
    else if (por_rst) begin if (por_cnt == 4'd15) por_rst <= 1'b0; else por_cnt <= por_cnt + 4'd1; end
end

// ---------------------------------------------------------------- APF bridge commands
wire        reset_n;
wire [31:0] cmd_bridge_rd_data;
wire        ld_boot_done;
wire        status_boot_done  = ld_boot_done;
wire        status_setup_done = ld_boot_done;
wire        status_running    = reset_n;

wire        dataslot_requestread;      wire [15:0] dataslot_requestread_id;
wire        dataslot_requestwrite;     wire [15:0] dataslot_requestwrite_id;  wire [31:0] dataslot_requestwrite_size;
wire        dataslot_update;           wire [15:0] dataslot_update_id;        wire [31:0] dataslot_update_size;
wire        dataslot_allcomplete;
wire [31:0] rtc_epoch_seconds, rtc_date_bcd, rtc_time_bcd;  wire rtc_valid;
wire        savestate_start, savestate_load;
wire        savestate_start_ack, savestate_start_busy, savestate_start_ok, savestate_start_err;
wire        savestate_load_ack, savestate_load_busy, savestate_load_ok, savestate_load_err;
wire        osnotify_inmenu;
wire        target_dataslot_ack, target_dataslot_done;  wire [2:0] target_dataslot_err;
wire [31:0] target_buffer_param_struct, target_buffer_resp_struct;
wire  [9:0] datatable_addr;  wire datatable_wren;  wire [31:0] datatable_data, datatable_q;

core_bridge_cmd icb (
    .clk ( clk_74a ), .reset_n ( reset_n ),
    .bridge_endian_little ( bridge_endian_little ),
    .bridge_addr ( bridge_addr ), .bridge_rd ( bridge_rd ), .bridge_rd_data ( cmd_bridge_rd_data ),
    .bridge_wr ( bridge_wr ), .bridge_wr_data ( bridge_wr_data ),
    .status_boot_done ( status_boot_done ), .status_setup_done ( status_setup_done ), .status_running ( status_running ),
    .dataslot_requestread ( dataslot_requestread ), .dataslot_requestread_id ( dataslot_requestread_id ),
    .dataslot_requestread_ack ( 1'b1 ), .dataslot_requestread_ok ( 1'b1 ),
    .dataslot_requestwrite ( dataslot_requestwrite ), .dataslot_requestwrite_id ( dataslot_requestwrite_id ),
    .dataslot_requestwrite_size ( dataslot_requestwrite_size ),
    .dataslot_requestwrite_ack ( 1'b1 ), .dataslot_requestwrite_ok ( 1'b1 ),
    .dataslot_update ( dataslot_update ), .dataslot_update_id ( dataslot_update_id ), .dataslot_update_size ( dataslot_update_size ),
    .dataslot_allcomplete ( dataslot_allcomplete ),
    .rtc_epoch_seconds ( rtc_epoch_seconds ), .rtc_date_bcd ( rtc_date_bcd ), .rtc_time_bcd ( rtc_time_bcd ), .rtc_valid ( rtc_valid ),
    .savestate_supported ( 1'b0 ), .savestate_addr ( 32'd0 ), .savestate_size ( 32'd0 ), .savestate_maxloadsize ( 32'd0 ),
    .savestate_start ( savestate_start ), .savestate_start_ack ( savestate_start_ack ), .savestate_start_busy ( savestate_start_busy ),
    .savestate_start_ok ( savestate_start_ok ), .savestate_start_err ( savestate_start_err ),
    .savestate_load ( savestate_load ), .savestate_load_ack ( savestate_load_ack ), .savestate_load_busy ( savestate_load_busy ),
    .savestate_load_ok ( savestate_load_ok ), .savestate_load_err ( savestate_load_err ),
    .osnotify_inmenu ( osnotify_inmenu ),
    .target_dataslot_read ( 1'b0 ), .target_dataslot_write ( 1'b0 ),
    .target_dataslot_getfile ( 1'b0 ), .target_dataslot_openfile ( 1'b0 ),
    .target_dataslot_ack ( target_dataslot_ack ), .target_dataslot_done ( target_dataslot_done ), .target_dataslot_err ( target_dataslot_err ),
    .target_dataslot_id ( 16'd0 ), .target_dataslot_slotoffset ( 32'd0 ),
    .target_dataslot_bridgeaddr ( 32'd0 ), .target_dataslot_length ( 32'd0 ),
    .target_buffer_param_struct ( target_buffer_param_struct ), .target_buffer_resp_struct ( target_buffer_resp_struct ),
    .datatable_addr ( datatable_addr ), .datatable_wren ( datatable_wren ),
    .datatable_data ( datatable_data ), .datatable_q ( datatable_q )
);


// ---------------------------------------------------------------- menu settings (0x200000xx)
// The board keeps its settings in an EEPROM; the core writes dsw into it at a reset if dsw changed (ns_save.sv).
reg        set_full = 1'b0, set_pause = 1'b1;
reg [15:0] dsw = 16'h0621, soft_rst = 16'd0;      // [2:0] lives [4] violence [5] demo sound [6] free play [7] start cost
reg  [7:0] svc = 8'd0;                            // [8] credits per player [11:9] difficulty [13:12] life [15:14] players
reg        cmd_rd_hit = 1'b0, set_rd_hit = 1'b0; wire sv_hit; wire [31:0] sv_data;
reg  [3:0] set_rd_data = 4'd0;
always @(posedge clk_74a) begin
    if (|soft_rst) soft_rst <= soft_rst - 16'd1;
    if (|svc)      svc      <= svc - 8'd1;
    if (bridge_wr && bridge_addr[31:8] == 24'h200000) case (bridge_addr[7:0])
        8'h00: set_full   <= bridge_wr_data[0];
        8'h08: set_pause  <= bridge_wr_data[0];
        8'h0C: soft_rst   <= 16'hFFFF;
        8'h04: svc        <= 8'hFF;
        8'h10: dsw[11:9]  <= bridge_wr_data[2:0];
        8'h14: dsw[2:0]   <= bridge_wr_data[2:0];
        8'h18: dsw[13:12] <= bridge_wr_data[1:0];
        8'h1C: dsw[6]     <= bridge_wr_data[0];
        8'h20: dsw[5]     <= bridge_wr_data[0];
        8'h24: dsw[4]     <= bridge_wr_data[0];
        8'h28: dsw[15:14] <= bridge_wr_data[1:0];
        default: ;
    endcase
    if (bridge_rd) begin
        cmd_rd_hit <= (bridge_addr[31:24] == 8'hF8);
        set_rd_hit <= (bridge_addr[31:8] == 24'h200000);
        case (bridge_addr[7:0])
            8'h00:   set_rd_data <= {3'd0, set_full};
            8'h08:   set_rd_data <= {3'd0, set_pause};
            8'h10:   set_rd_data <= {1'd0, dsw[11:9]};
            8'h14:   set_rd_data <= {1'd0, dsw[2:0]};
            8'h18:   set_rd_data <= {2'd0, dsw[13:12]};
            8'h1C:   set_rd_data <= {3'd0, dsw[6]};
            8'h20:   set_rd_data <= {3'd0, dsw[5]};
            8'h24:   set_rd_data <= {3'd0, dsw[4]};
            8'h28:   set_rd_data <= {2'd0, dsw[15:14]};
            default: set_rd_data <= 4'd0;
        endcase
    end
    bridge_rd_data <= cmd_rd_hit ? cmd_bridge_rd_data : set_rd_hit ? {28'd0, set_rd_data} : sv_hit ? sv_data : 32'h0;
end

reg  [1:0] pause_s = 2'b00, svc_s = 2'b00, full_s = 2'b00;
reg [15:0] dsw_1 = 16'h0621, dsw_s = 16'h0621, k1_1 = 0, k1 = 0, k2_1 = 0, k2 = 0, k3_1 = 0, k3 = 0;
always @(posedge clk_sys) begin
    pause_s <= {pause_s[0], osnotify_inmenu & set_pause}; svc_s <= {svc_s[0], |svc}; full_s <= {full_s[0], set_full};
    dsw_1 <= dsw; dsw_s <= dsw_1;
    k1_1 <= cont1_key[15:0]; k1 <= k1_1; k2_1 <= cont2_key[15:0]; k2 <= k2_1; k3_1 <= cont3_key[15:0]; k3 <= k3_1;
end

// ---------------------------------------------------------------- controls (active low at the board)
// Pocket keys: [0]up [1]down [2]left [3]right [4]A [5]B [6]X [7]Y [14]Select [15]Start
// B attack, A jump, X or Y special. Board byte: {start or coin, special, jump, attack, right, left, down, up}
function [6:0] pad(input [15:0] k); pad = ~{k[6] | k[7], k[4], k[5], k[3], k[2], k[1], k[0]}; endfunction
reg [15:0] in_p = 16'hFFFF; reg [13:0] in_s = 14'h3FFF;
always @(posedge clk_sys) begin
    in_p <= {~k2[15], pad(k2), ~k1[15], pad(k1)};
    in_s <= {~k3[14], pad(k3), 4'hF, ~k2[14], ~k1[14]};
end

// ---------------------------------------------------------------- ROM loader and board
wire ld_req, ld_ack, run, sd_ready, board_go, core_ce, core_hb, core_vb; wire [24:1] ld_addr; wire [15:0] ld_data;
wire [23:0] core_rgb; wire signed [15:0] audio_l, audio_r;
rom_loader u_ldr ( .clk_74a(clk_74a), .bridge_addr(bridge_addr), .bridge_wr(bridge_wr), .bridge_wr_data(bridge_wr_data),
    .dataslot_allcomplete(dataslot_allcomplete), .apf_reset_n(reset_n), .soft_reset_74(|soft_rst), .pll_locked(pll_core_locked), .boot_done_74(ld_boot_done),
    .clk_sys(clk_sys), .sdram_ready(sd_ready), .wr_req(ld_req), .wr_addr(ld_addr), .wr_data(ld_data), .wr_ack(ld_ack), .run(run) );

wire [15:0] sd_do, cr_do0, cr_do1, sr_do; wire sd_oe, cr_oe, cr_adv_n, cr_ce_n, cr_oe_n, sr_oe; wire [21:16] cr_a;
assign dram_dq  = sd_oe ? sd_do : 16'hZZZZ;
assign sram_dq  = sr_oe ? sr_do : 16'hZZZZ;
assign cram0_dq = cr_oe ? cr_do0 : 16'hZZZZ;
assign cram1_dq = cr_oe ? cr_do1 : 16'hZZZZ;
assign cram0_a = cr_a;          assign cram1_a = cr_a;
assign cram0_adv_n = cr_adv_n;  assign cram1_adv_n = cr_adv_n;
assign cram0_ce0_n = cr_ce_n;   assign cram1_ce0_n = cr_ce_n;
assign cram0_oe_n = cr_oe_n;    assign cram1_oe_n = cr_oe_n;
assign cram0_ce1_n = 1'b1;      assign cram1_ce1_n = 1'b1;
assign cram0_clk = 1'b0;        assign cram1_clk = 1'b0;
assign cram0_cre = 1'b0;        assign cram1_cre = 1'b0;
assign {cram0_ub_n, cram0_lb_n, cram1_ub_n, cram1_lb_n} = 4'b0000;

ns_board board ( .clk(clk_sys), .por(por_rst), .run_in(run), .pause(pause_s[1]), .frame_sync(board_go),
    .inp(in_p), .dsw(dsw_s), .sys(in_s), .service(svc_s[1]),
    .clk_74a(clk_74a), .bridge_addr(bridge_addr), .bridge_wr(bridge_wr), .bridge_rd(bridge_rd), .bridge_wr_data(bridge_wr_data), .sv_hit(sv_hit), .sv_data(sv_data),
    .dataslot_allcomplete(dataslot_allcomplete), .datatable_addr(datatable_addr), .datatable_wren(datatable_wren), .datatable_data(datatable_data), .datatable_q(datatable_q),
    .ld_req(ld_req), .ld_addr(ld_addr), .ld_data(ld_data), .ld_ack(ld_ack), .sd_ready(sd_ready),
    .ce_pix(core_ce), .rgb(core_rgb), .hb(core_hb), .vb(core_vb), .al(audio_l), .ar(audio_r),
    .sd_di(dram_dq), .sd_do(sd_do), .sd_oe(sd_oe), .sd_a(dram_a), .sd_ba(dram_ba), .sd_dqm(dram_dqm), .sd_nras(dram_ras_n), .sd_ncas(dram_cas_n), .sd_nwe(dram_we_n),
    .cr_a(cr_a), .cr_do0(cr_do0), .cr_do1(cr_do1), .cr_di0(cram0_dq), .cr_di1(cram1_dq), .cr_oe(cr_oe), .cr_adv_n(cr_adv_n), .cr_ce_n(cr_ce_n),
    .cr_oe_n(cr_oe_n), .cr_we0_n(cram0_we_n), .cr_we1_n(cram1_we_n),
    .sr_a(sram_a), .sr_do(sr_do), .sr_di(sram_dq), .sr_oe(sr_oe), .sr_oe_n(sram_oe_n), .sr_we_n(sram_we_n), .sr_ub_n(sram_ub_n), .sr_lb_n(sram_lb_n) );

// ---------------------------------------------------------------- video and audio out
video_out u_vout ( .clk_sys(clk_sys), .clk_vid(clk_vid), .board_reset(por_rst), .board_go(board_go),
    .ce_pixel(core_ce), .rgb(core_rgb), .hb(core_hb), .vb(core_vb), .scaler_slot({2'b00, full_s[1]}),
    .video_rgb(video_rgb), .video_de(video_de), .video_hs(video_hs), .video_vs(video_vs), .video_skip(video_skip) );
assign video_rgb_clock = clk_vid;
assign video_rgb_clock_90 = clk_vid_90;
audio_out u_aout ( .clk_sys(clk_sys), .clk_74a(clk_74a), .in_l(audio_l), .in_r(audio_r),
    .audio_mclk(audio_mclk), .audio_lrck(audio_lrck), .audio_dac(audio_dac) );
endmodule
`default_nettype wire
