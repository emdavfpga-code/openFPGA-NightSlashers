// All external memory for the Night Slashers core. Image map: tools/build_nslasher_rom.py
`default_nettype none
module ns_mem #(parameter [15:0] SD_INIT = 16'd20000) (
	input  wire clk, input wire por, input wire rst,                // rst: game clients only
	output wire sd_ready,
	// loader: 16-bit words, byte address inside the image
	input  wire ld_req, input wire [24:1] ld_addr, input wire [15:0] ld_data, output reg ld_ack,
	output reg  snd_we, output reg [14:0] snd_wa, output reg [15:0] snd_wd,
	// tiles
	input  wire f0_req, f1_req, b1_req, input wire [23:0] f0_addr, f1_addr, b1_addr,
	output wire [31:0] f0_data, f1_data, b1_data, output wire f0_valid, f1_valid, b1_valid,
	// former DDR3 clients
	input  wire tx_req, s0_req, p4_req, s1_req, o0_req, o1_req, input wire [27:0] tx_addr, s0_addr, p4_addr, s1_addr, o0_addr, o1_addr,
	output wire [31:0] tx_data, s0_data, p4_data, s1_data, o0_data, o1_data, output wire tx_ack, s0_ack, p4_ack, s1_ack, o0_ack, o1_ack,
	// ARM program
	input  wire pr_req, input wire [23:0] pr_addr, output wire [15:0] pr_data, output wire pr_ready,
	// SDRAM
	input  wire [15:0] sd_di, output wire [15:0] sd_do, output wire sd_oe, output wire [12:0] sd_a, output wire [1:0] sd_ba, sd_dqm,
	output wire sd_nras, sd_ncas, sd_nwe,
	// PSRAM pair
	output wire [21:16] cr_a, output wire [15:0] cr_do0, cr_do1, input wire [15:0] cr_di0, cr_di1,
	output wire cr_oe, cr_adv_n, cr_ce_n, cr_oe_n, cr_we0_n, cr_we1_n
);
localparam [23:0] TILES2=24'h000000, TILES1=24'h100000, SPR1=24'h200000, SPR0=24'h280000, OKI0=24'h800000, OKI1=24'h840000;  // word addresses
// ports, highest priority first: samples, tiles, text, sprites (the two sprite ports take turns)
localparam integer N = 8;
wire [N-1:0] rq, dn; wire [N*24-1:0] ad; wire [79:0] q;
wire [N*3-1:0] ln = {3'd5, 3'd4, 3'd2, 3'd2, 3'd2, 3'd2, 3'd2, 3'd2};
wire sd_wreq, sd_wack, pr_wreq, pr_wack;
wire is_prog = (ld_addr[24:20] == 5'h0F), is_snd = (ld_addr[24:20] == 5'h11);
reg [1:0] ls;                       // 0 idle, 1 SDRAM, 2 PSRAM
assign sd_wreq = (ls == 2'd1), pr_wreq = (ls == 2'd2);
always @(posedge clk) begin
	ld_ack <= 0; snd_we <= 0;
	if (por) ls <= 0;
	else case (ls)
	2'd0: if (ld_req && !ld_ack) begin
			if (is_snd) begin snd_we <= 1; snd_wa <= ld_addr[15:1]; snd_wd <= ld_data; ld_ack <= 1; end
			else ls <= is_prog ? 2'd2 : 2'd1;
		end
	2'd1: if (sd_wack) begin ls <= 0; ld_ack <= 1; end
	default: if (pr_wack) begin ls <= 0; ld_ack <= 1; end
	endcase
end
ns_sdram #(.NP(N), .INIT_WAIT(SD_INIT)) u_sd (.clk(clk), .init(por), .ready(sd_ready), .dq_in_pin(sd_di), .p_dq(sd_do), .p_oe(sd_oe),
	.p_a(sd_a), .p_ba(sd_ba), .p_dqm(sd_dqm), .nras(sd_nras), .ncas(sd_ncas), .nwe(sd_nwe),
	.req(rq), .addr(ad), .len(ln), .done(dn), .data(q), .wr_req(sd_wreq), .wr_addr(ld_addr), .wr_data(ld_data), .wr_ack(sd_wack));
ns_toggle_port #(.BASE(OKI0), .MASK(24'h03FFFF)) c0 (.clk(clk), .rst(rst), .req(o0_req), .byte_addr(o0_addr), .data(o0_data), .ack(o0_ack), .m_req(rq[0]), .m_addr(ad[0*24 +: 24]), .m_done(dn[0]), .m_data(q));
ns_toggle_port #(.BASE(OKI1), .MASK(24'h03FFFF)) c1 (.clk(clk), .rst(rst), .req(o1_req), .byte_addr(o1_addr), .data(o1_data), .ack(o1_ack), .m_req(rq[1]), .m_addr(ad[1*24 +: 24]), .m_done(dn[1]), .m_data(q));
ns_tile_port #(.BASE(TILES2)) c2 (.clk(clk), .rst(rst), .req(f0_req), .byte_addr(f0_addr), .data(f0_data), .valid(f0_valid), .m_req(rq[2]), .m_addr(ad[2*24 +: 24]), .m_done(dn[2]), .m_data(q));
ns_tile_port #(.BASE(TILES2)) c3 (.clk(clk), .rst(rst), .req(f1_req), .byte_addr(f1_addr), .data(f1_data), .valid(f1_valid), .m_req(rq[3]), .m_addr(ad[3*24 +: 24]), .m_done(dn[3]), .m_data(q));
ns_tile_port #(.BASE(TILES1)) c4 (.clk(clk), .rst(rst), .req(b1_req), .byte_addr(b1_addr), .data(b1_data), .valid(b1_valid), .m_req(rq[4]), .m_addr(ad[4*24 +: 24]), .m_done(dn[4]), .m_data(q));
ns_toggle_port #(.BASE(TILES1), .MASK(24'h00FFFF)) c5 (.clk(clk), .rst(rst), .req(tx_req), .byte_addr(tx_addr), .data(tx_data), .ack(tx_ack), .m_req(rq[5]), .m_addr(ad[5*24 +: 24]), .m_done(dn[5]), .m_data(q));
ns_row_port #(.BASE(SPR1), .FIVE(0)) c6 (.clk(clk), .rst(rst), .req(s1_req), .byte_addr(s1_addr), .data(s1_data), .ack(s1_ack), .p_req(1'b0), .p_addr(28'd0), .p_data(), .p_ack(), .m_req(rq[6]), .m_addr(ad[6*24 +: 24]), .m_done(dn[6]), .m_data(q));
ns_row_port #(.BASE(SPR0), .FIVE(1)) c7 (.clk(clk), .rst(rst), .req(s0_req), .byte_addr(s0_addr), .data(s0_data), .ack(s0_ack), .p_req(p4_req), .p_addr(p4_addr), .p_data(p4_data), .p_ack(p4_ack), .m_req(rq[7]), .m_addr(ad[7*24 +: 24]), .m_done(dn[7]), .m_data(q));
ns_prog u_pr (.clk(clk), .rst(por), .flush(rst), .req(pr_req & ~rst), .addr(pr_addr[19:0]), .rdata(pr_data), .ready(pr_ready),
	.wr_req(pr_wreq), .wr_addr(ld_addr[19:1]), .wr_data(ld_data), .wr_ack(pr_wack),
	.cram_a(cr_a), .cram_do0(cr_do0), .cram_do1(cr_do1), .cram_di0(cr_di0), .cram_di1(cr_di1), .cram_oe(cr_oe), .cram_adv_n(cr_adv_n),
	.cram_ce_n(cr_ce_n), .cram_oe_n(cr_oe_n), .cram_we0_n(cr_we0_n), .cram_we1_n(cr_we1_n));
endmodule
`default_nettype wire
