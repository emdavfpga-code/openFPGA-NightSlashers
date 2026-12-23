// Night Slashers (US) board: MiSTer game logic plus the Pocket memory system, one 96 MHz clock.
`default_nettype none
module ns_board #(parameter [15:0] SD_INIT = 16'd20000) (
	input  wire clk, input wire por,                 // por: power-on, before any download
	input  wire run_in,                              // image loaded, no reset asked
	input  wire clk_74a, input wire [31:0] bridge_addr, input wire bridge_wr, bridge_rd, input wire [31:0] bridge_wr_data,   // save slot
	output wire sv_hit, output wire [31:0] sv_data, input wire dataslot_allcomplete,
	output wire [9:0] datatable_addr, output wire datatable_wren, output wire [31:0] datatable_data, input wire [31:0] datatable_q,
	input  wire pause,
	input  wire frame_sync,                          // starts the raster once
	input  wire [15:0] inp, dsw, input wire [13:0] sys, input wire service,
	input  wire ld_req, input wire [24:1] ld_addr, input wire [15:0] ld_data, output wire ld_ack, output wire sd_ready,
	output reg  ce_pix, output wire [23:0] rgb, output wire hb, vb, output wire signed [15:0] al, ar,
	input  wire [15:0] sd_di, output wire [15:0] sd_do, output wire sd_oe, output wire [12:0] sd_a, output wire [1:0] sd_ba, sd_dqm,
	output wire sd_nras, sd_ncas, sd_nwe,
	output wire [21:16] cr_a, output wire [15:0] cr_do0, cr_do1, input wire [15:0] cr_di0, cr_di1,
	output wire cr_oe, cr_adv_n, cr_ce_n, cr_oe_n, cr_we0_n, cr_we1_n,
	`ifdef VERILATOR
	output wire [31:0] st_miss0, st_miss1, st_cmds, st_ticks, st_wait, output wire st_reset,
`endif
	output wire [16:0] sr_a, output wire [15:0] sr_do, input wire [15:0] sr_di, output wire sr_oe, sr_oe_n, sr_we_n, sr_ub_n, sr_lb_n
);
wire wram_ready, run, ee_ld, ee_wr, inj_req, inj_ack; wire [5:0] ee_idx, ee_wa; wire [15:0] ee_data, ee_gen, ee_wd; wire [14:0] inj_addr; wire [31:0] inj_data;
reg [16:0] reset_hold_cnt = 17'h1FFFF;
always @(posedge clk) if (!run || !wram_ready) reset_hold_cnt <= 17'h1FFFF; else if (reset_hold_cnt != 0) reset_hold_cnt <= reset_hold_cnt - 17'd1;
reg reset = 1; always @(posedge clk) reset <= (reset_hold_cnt != 0);
reg wclr = 1; reg run_d = 0; always @(posedge clk) begin run_d <= run; wclr <= por | (run & ~run_d); end   // wipe work RAM at each start
wire paused_safe;

// ---- raster, 442 x 269 at 96/14 MHz
reg [3:0] pix_c = 0; reg [9:0] hcnt = 0, vcnt = 0; reg synced = 0;
always @(posedge clk) begin
	if (por) synced <= 0; else if (frame_sync) synced <= 1;
	if (por || (frame_sync && !synced)) begin pix_c <= 0; ce_pix <= 0; hcnt <= 0; vcnt <= 0; end
	else begin
		ce_pix <= (pix_c == 13); pix_c <= (pix_c == 13) ? 4'd0 : pix_c + 4'd1;
		if (ce_pix) begin
			if (hcnt == 441) begin hcnt <= 0; vcnt <= (vcnt == 268) ? 10'd0 : vcnt + 10'd1; end
			else hcnt <= hcnt + 10'd1;
		end
	end
end
wire [9:0] render_x = (hcnt == 441) ? 10'd0 : hcnt + 10'd1;
wire [8:0] render_y = vcnt[8:0] + 9'd1;
assign hb = ~(hcnt < 320), vb = ~((vcnt >= 8) && (vcnt < 248));

// pixel, taken just before ce_pix so the colour pipeline has its full pixel time
wire [23:0] rgb_w; reg [23:0] rgb_out_q; always @(posedge clk) if (pix_c == 13) rgb_out_q <= rgb_w;
assign rgb = rgb_out_q;

// ---- sound clock enables, same ratios as MiSTer
reg [1:0] huc_c; reg ce_huc; reg [4:0] ym_c; reg ce_ym, ce_ym_p1, ym_t; reg [6:0] o0_c; reg ce_oki0; reg [5:0] o1_c; reg ce_oki1;
always @(posedge clk) begin
	ce_huc<=0; ce_ym<=0; ce_ym_p1<=0; ce_oki0<=0; ce_oki1<=0;
	if (reset) begin huc_c<=0; ym_c<=0; ym_t<=0; o0_c<=0; o1_c<=0; end
	else if (!paused_safe) begin
		huc_c <= huc_c+2'd1; ce_huc <= (huc_c==3);
		if (ym_c==26) begin ym_c<=0; ce_ym<=1; ce_ym_p1<=ym_t; ym_t<=~ym_t; end else ym_c<=ym_c+5'd1;
		if (o0_c==94) begin o0_c<=0; ce_oki0<=1; end else o0_c<=o0_c+7'd1;
		if (o1_c==47) begin o1_c<=0; ce_oki1<=1; end else o1_c<=o1_c+6'd1;
	end
end

wire [23:0] ma, f0a, f1a, b1a; wire mrq, f0q, f1q, b1q, f0v, f1v, b1v, mrdy; wire [15:0] md; wire [31:0] f0d, f1d, b1d;
wire [27:0] s0r,p4r,s1r,txr,o0r,o1r; wire s0q,p4q,s1q,txq,o0q,o1q,s0k,p4k,s1k,txk,o0k,o1k; wire [31:0] s0d,p4d,s1d,txd,o0d,o1d;
wire [14:0] wa, aa; wire wrq, wwe, wok; wire [3:0] wb; wire [31:0] wd, wq;
wire snd_we; wire [14:0] snd_wa; wire [15:0] snd_wd;
(* ramstyle="M10K,no_rw_check" *) reg [15:0] snd_rom [0:32767]; reg [15:0] aq;
always @(posedge clk) begin if (snd_we) snd_rom[snd_wa] <= snd_wd; aq <= snd_rom[aa]; end

ns_save u_save (.clk_74a(clk_74a), .bridge_addr(bridge_addr), .bridge_wr(bridge_wr), .bridge_rd(bridge_rd), .bridge_wr_data(bridge_wr_data),
	.rd_hit(sv_hit), .rd_data(sv_data), .dataslot_allcomplete(dataslot_allcomplete),
	.datatable_addr(datatable_addr), .datatable_wren(datatable_wren), .datatable_data(datatable_data), .datatable_q(datatable_q),
	.clk(clk), .run_in(run_in), .run_out(run), .dsw(dsw), .ee_ld(ee_ld), .ee_idx(ee_idx), .ee_data(ee_data), .ee_gen(ee_gen), .ee_wr(ee_wr), .ee_wa(ee_wa), .ee_wd(ee_wd),
	.wr_req(wrq), .wr_we(wwe), .wr_addr(wa), .wr_be(wb), .wr_data(wd), .inj_req(inj_req), .inj_addr(inj_addr), .inj_data(inj_data), .inj_ack(inj_ack));
ns_wram u_wram (.inj_req(inj_req), .inj_addr(inj_addr), .inj_data(inj_data), .inj_ack(inj_ack), .clk(clk), .clear(wclr), .clear_done(wram_ready), .req(wrq), .we(wwe), .addr(wa), .be(wb), .wdata(wd), .rdata(wq), .ok(wok),
	.sram_a(sr_a), .sram_dout(sr_do), .sram_din(sr_di), .sram_oe(sr_oe), .sram_oe_n(sr_oe_n), .sram_we_n(sr_we_n), .sram_ub_n(sr_ub_n), .sram_lb_n(sr_lb_n));
ns_mem #(.SD_INIT(SD_INIT)) u_mem (.clk(clk), .por(por), .rst(reset), .sd_ready(sd_ready),
	.ld_req(ld_req), .ld_addr(ld_addr), .ld_data(ld_data), .ld_ack(ld_ack), .snd_we(snd_we), .snd_wa(snd_wa), .snd_wd(snd_wd),
	.f0_req(f0q), .f1_req(f1q), .b1_req(b1q), .f0_addr(f0a), .f1_addr(f1a), .b1_addr(b1a), .f0_data(f0d), .f1_data(f1d), .b1_data(b1d),
	.f0_valid(f0v), .f1_valid(f1v), .b1_valid(b1v),
	.tx_req(txq), .s0_req(s0q), .p4_req(p4q), .s1_req(s1q), .o0_req(o0q), .o1_req(o1q),
	.tx_addr(txr), .s0_addr(s0r), .p4_addr(p4r), .s1_addr(s1r), .o0_addr(o0r), .o1_addr(o1r),
	.tx_data(txd), .s0_data(s0d), .p4_data(p4d), .s1_data(s1d), .o0_data(o0d), .o1_data(o1d),
	.tx_ack(txk), .s0_ack(s0k), .p4_ack(p4k), .s1_ack(s1k), .o0_ack(o0k), .o1_ack(o1k),
	.pr_req(mrq), .pr_addr(ma), .pr_data(md), .pr_ready(mrdy),
	.sd_di(sd_di), .sd_do(sd_do), .sd_oe(sd_oe), .sd_a(sd_a), .sd_ba(sd_ba), .sd_dqm(sd_dqm), .sd_nras(sd_nras), .sd_ncas(sd_ncas), .sd_nwe(sd_nwe),
	.cr_a(cr_a), .cr_do0(cr_do0), .cr_do1(cr_do1), .cr_di0(cr_di0), .cr_di1(cr_di1), .cr_oe(cr_oe), .cr_adv_n(cr_adv_n), .cr_ce_n(cr_ce_n),
	.cr_oe_n(cr_oe_n), .cr_we0_n(cr_we0_n), .cr_we1_n(cr_we1_n));

nightslashers_top game (
	.clk(clk), .reset(reset), .pause(pause),
	.ss_save(1'b0), .ss_load(1'b0), .ss_slot(4'd0),
	.inputs_port(inp), .system_port({sys[13:2],vb,1'b1,sys[1:0]}), .dsw_port(dsw),
	.region_xm(1'b1), .region_us(1'b1), .violence(dsw[4]), .service_req(service),
	.main_rom_addr(ma), .main_rom_is_opcode(), .main_rom_req(mrq), .main_rom_rdata(md), .main_rom_ready(mrdy),
	.tilerom_addr(), .tilerom_region_id(), .tilerom_req(), .tilerom_data(32'd0), .tilerom_valid(1'b0),
	.tilerom2_addr(), .tilerom2_region_id(), .tilerom2_req(), .tilerom2_data(32'd0), .tilerom2_valid(1'b0),
	.tilerom_fg0_addr(f0a), .tilerom_fg0_region_id(), .tilerom_fg0_req(f0q), .tilerom_fg0_data(f0d), .tilerom_fg0_valid(f0v),
	.tilerom_fg1_addr(f1a), .tilerom_fg1_region_id(), .tilerom_fg1_req(f1q), .tilerom_fg1_data(f1d), .tilerom_fg1_valid(f1v),
	.tilerom_bg1_addr(b1a), .tilerom_bg1_req(b1q), .tilerom_bg1_data(b1d), .tilerom_bg1_valid(b1v),
	.tilerom_bg1_p4_req(), .tilerom_bg1_p4_data(8'd0), .tilerom_bg1_p4_valid(1'b0),
	.ioctl_download(1'b0), .ioctl_wr(1'b0), .ioctl_addr(27'd0), .ioctl_dout(16'd0),
	.ioctl_addr_raw(27'd0), .ioctl_dout_raw(16'd0), .ioctl_wr_raw(1'b0), .ioctl_index(16'd0), .ioctl_wait(),
	.render_x(render_x), .render_y({1'b0,render_y}), .hblank_in(hb), .vblank_in(vb),
	.ce_pix(ce_pix), .ce_audio(1'b0), .ce_huc(ce_huc), .ce_ym(ce_ym), .ce_ym_p1(ce_ym_p1), .ce_oki0(ce_oki0), .ce_oki1(ce_oki1),
	.ce_audio_cnt_in(4'd0), .ce_ym_cnt_in(5'd0), .ce_ym_toggle_in(1'b0), .ce_oki0_cnt_in(7'd0), .ce_oki1_cnt_in(6'd0),
	.ce_audio_cnt_load(), .ce_ym_cnt_load(), .ce_ym_toggle_load(), .ce_oki0_cnt_load(), .ce_oki1_cnt_load(), .ce_cnt_load_wr(),
	.osd_sel_fm(4'd0), .osd_sel_oki0(4'd0), .osd_sel_oki1(4'd0),
	.rgb_out(rgb_w), .audio_l(al), .audio_r(ar), .paused_safe(paused_safe),
	.DDRAM_CLK(clk), .DDRAM_BUSY(1'b0), .DDRAM_BURSTCNT(), .DDRAM_ADDR(), .DDRAM_DOUT(64'd0), .DDRAM_DOUT_READY(1'b0),
	.DDRAM_RD(), .DDRAM_DIN(), .DDRAM_BE(), .DDRAM_WE(),
	.layer_bg0_en(1'b1), .layer_bg1_en(1'b1), .layer_spr_en(1'b1), .layer_fg0_en(1'b1), .layer_fg1_en(1'b1),
	.osd_bg0_swap_hl(1'b0), .osd_bg0_brev8(1'b1), .osd_bg0_nibsw(1'b0), .osd_bg0_bs_ab(1'b1),
	.osd_bg1_swap_hl(1'b0), .osd_bg1_brev8(1'b1), .osd_bg1_nibsw(1'b0), .osd_bg1_bs_ab(1'b1),
	.osd_fg0_swap_hl(1'b1), .osd_fg0_brev8(1'b1), .osd_fg0_nibsw(1'b0), .osd_fg0_bs_ab(1'b1),
	.osd_fg1_swap_hl(1'b1), .osd_fg1_brev8(1'b1), .osd_fg1_nibsw(1'b0), .osd_fg1_bs_ab(1'b1),
	.osd_spr_swap_hl(1'b0), .osd_spr_brev8(1'b0), .osd_spr_nibsw(1'b0), .osd_spr_bs_ab(1'b1),
	.osd_spr_msb_first(1'b0), .osd_spr_half_inv(1'b0), .osd_spr_half_eff_inv(1'b0), .osd_spr_row_inv(1'b0), .osd_spr_plane_inv(1'b0),
	.osd_spr_p4_off(1'b0), .osd_spr_p4_lane(1'b0), .osd_spr_p4_brev8(1'b0), .osd_cpu_speed(2'd0),
	.osd_spr_p0_src(2'd0), .osd_spr_p1_src(2'd1), .osd_spr_p2_src(2'd2), .osd_spr_p3_src(2'd3), .osd_spr_chip_filter(2'd0),
	.osd_spr_w_swap_pos(1'b0), .osd_spr_w_offset_first(1'b0), .osd_spr_w_code_swap(1'b0), .osd_spr_w_offset(4'sd0),
	.osd_bg1_p4_byte_pos(2'd0), .osd_bg1_p4_brev8(1'b1), .osd_bg1_p4_bit_shift(1'b0),
	.ee_ld(ee_ld), .ee_idx(ee_idx), .ee_data(ee_data), .ee_gen(ee_gen), .ee_wr(ee_wr), .ee_wa(ee_wa), .ee_wd(ee_wd),
	.ext_wram_req(wrq), .ext_wram_ok(wok), .ext_wram_addr(wa), .ext_wram_we(wwe), .ext_wram_be(wb), .ext_wram_wdata(wd), .ext_wram_rdata(wq),
	.ext_arom_addr(aa), .ext_arom_data(aq),
	.ext_spr0_addr(s0r), .ext_spr0_req(s0q), .ext_spr0_data(s0d), .ext_spr0_ack(s0k),
	.ext_p4_addr(p4r), .ext_p4_req(p4q), .ext_p4_data(p4d), .ext_p4_ack(p4k),
	.ext_spr1_addr(s1r), .ext_spr1_req(s1q), .ext_spr1_data(s1d), .ext_spr1_ack(s1k),
	.ext_txt_addr(txr), .ext_txt_req(txq), .ext_txt_data(txd), .ext_txt_ack(txk),
	.ext_oki0_addr(o0r), .ext_oki0_req(o0q), .ext_oki0_data(o0d), .ext_oki0_ack(o0k),
	.ext_oki1_addr(o1r), .ext_oki1_req(o1q), .ext_oki1_data(o1d), .ext_oki1_ack(o1k)
);
`ifdef VERILATOR
// gate 3 and 4 counters
reg [31:0] miss0 = 0, miss1 = 0, sd_cmds = 0; reg [31:0] cpu_ticks = 0, cpu_wait = 0;
always @(posedge clk) if (!reset) begin
	if (game.u_sprites.hbl_rise && !vb && game.u_sprites.fill == 0 && !game.u_sprites.done_ok) miss0 <= miss0 + 1;
	if (game.u_sprites_c1.hbl_rise && !vb && game.u_sprites_c1.fill == 0 && !game.u_sprites_c1.done_ok) miss1 <= miss1 + 1;
	if (!(sd_nras & sd_ncas & sd_nwe)) sd_cmds <= sd_cmds + 1;
	if (game.u_maincpu.ce_d2) begin cpu_ticks <= cpu_ticks + 1; if (!game.u_maincpu.system_rdy) cpu_wait <= cpu_wait + 1; end
end
// DECO104 reads: when the CPU takes the data (its tick) it must already have been steady for three clocks.
// pr_lat counts reads that hit the chip's latch, pr_lbad those where the CPU did not get the latched word.
integer pr_n = 0, pr_bad = 0, pr_lat = 0, pr_lbad = 0; reg [47:0] pr_q = 0; reg pr_h = 0, pr_hd = 0; reg [15:0] pr_lv = 0;
always @(posedge clk) if (!reset) begin
	pr_q <= {pr_q[31:0], game.prot_cpu_rd};
	if (game.u_prot.u_base.latch_hit_w) begin pr_h <= 1; pr_lv <= game.u_prot.u_base.latch_data; end
	if (game.u_maincpu.system_rdy) begin
		pr_h <= 0;
		if (game.ns_is_prot && !game.arm_we) begin
			pr_n <= pr_n + 1; if (pr_q != {3{game.prot_cpu_rd}}) pr_bad <= pr_bad + 1;
			if (pr_h) begin pr_lat <= pr_lat + 1; if (pr_lv != game.prot_cpu_rd) begin pr_lbad <= pr_lbad + 1; if (pr_lbad < 5) $display("P latch a=%h want %h got %h", game.aa, pr_lv, game.prot_cpu_rd); end end
		end
	end
end
final $display("DECO104 reads taken %0d, not settled %0d, latch reads %0d, latch wrong %0d", pr_n, pr_bad, pr_lat, pr_lbad);
integer tr_from = 0, tr_n = 0; reg [31:0] tk = 0; reg irq_d = 0;
initial begin if (!$value$plusargs("trfrom=%d", tr_from)) tr_from = 0; if (!$value$plusargs("trn=%d", tr_n)) tr_n = 0; end
always @(posedge clk) if (!reset && game.u_maincpu.ce_d2) begin
	tk <= tk + 1;
	irq_d <= game.arm_irq; if (irq_d != game.arm_irq && tr_n != 0) $display("I %0d irq=%b vb=%b vcnt=%0d", tk, game.arm_irq, vb, vcnt);
	if (tk >= tr_from && tk < tr_from + tr_n && !(game.aa >= 26'h9dc && game.aa <= 26'h9f0) && game.aa != 26'h100000) $display("T %0d a=%h r%b w%b rdy=%b d=%h wd=%h st=%0d", tk, game.aa, game.arm_req, game.arm_we, game.arm_ready, game.arm_rdata, game.arm_wdata, game.rom_st);
end
// +scene=prefix keeps a captured sprite list in both render buffers
reg [7:0] sc0l [0:2047], sc0h [0:2047], sc1l [0:2047], sc1h [0:2047]; string sc; reg sc_on = 0; reg hb_d = 0; integer si;
initial if ($value$plusargs("scene=%s", sc)) begin sc_on = 1; $readmemh({sc,"_0_lo.hex"}, sc0l); $readmemh({sc,"_0_hi.hex"}, sc0h); $readmemh({sc,"_1_lo.hex"}, sc1l); $readmemh({sc,"_1_hi.hex"}, sc1h); end
always @(posedge clk) begin hb_d <= hb; if (sc_on && hb && !hb_d) for (si = 0; si < 2048; si = si + 1) begin
	game.spr1_buf_lo[si] = sc0l[si]; game.spr1_buf_hi[si] = sc0h[si]; game.spr2_buf_lo[si] = sc1l[si]; game.spr2_buf_hi[si] = sc1h[si]; end end
assign st_miss0 = miss0; assign st_miss1 = miss1; assign st_cmds = sd_cmds; assign st_ticks = cpu_ticks; assign st_wait = cpu_wait; assign st_reset = reset;
`endif
endmodule
`default_nettype wire
