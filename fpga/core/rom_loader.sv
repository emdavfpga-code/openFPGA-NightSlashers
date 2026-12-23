// rom_loader - APF bridge (clk_74a, 32-bit big-endian) to 16-bit little-endian image words on clk_sys.
// The file is the game's own chips one after the other (Night Slashers MRA). Each word is decrypted here and sent straight to
// its place in memory, so the board sees tiles, sprite rows and program in the layout its memory ports read.
// File, byte offsets:  000000 mbh-01 tiles (DECO74)   200000 mbh-00 tiles (DECO56)   400000 mbh-08, 480000 mbh-09 sprites 2
//   500000 program, 00.f1 and 01.f2 as 32-bit words (DE156)   600000 mbh-10, 680000 mbh-11 samples   700000 mbh-06 sprite plane 5
//   800000 mbh-02, A00000 mbh-03 planes 1-2   A80000 mbh-04, C80000 mbh-05 planes 3-4   D00000 mbh-07 plane 5   D40000 02.l18 sound program
`default_nettype none
module rom_loader (
	input  wire        clk_74a, input wire [31:0] bridge_addr, input wire bridge_wr, input wire [31:0] bridge_wr_data,
	input  wire        dataslot_allcomplete, input wire apf_reset_n, input wire soft_reset_74, input wire pll_locked,
	output reg         boot_done_74 = 1'b0,
	input  wire        clk_sys, input wire sdram_ready,
	output reg         wr_req = 1'b0, output reg [24:1] wr_addr = 24'd0, output reg [15:0] wr_data = 16'd0, input wire wr_ack,
	output reg         run = 1'b0                   // image complete and no reset asked
);
// ------------------------------------------------------------ clk_74a side
wire rom_wr = bridge_wr && (bridge_addr[31:25] == 7'd0);
reg  [2:0]  lock_s = 3'd0; reg [16:0] boot_cnt = 17'd0;
always @(posedge clk_74a) begin
	lock_s <= {lock_s[1:0], pll_locked};
	if (!lock_s[2]) begin boot_cnt <= 17'd0; boot_done_74 <= 1'b0; end
	else if (!boot_cnt[16]) boot_cnt <= boot_cnt + 17'd1;
	else boot_done_74 <= 1'b1;
end
reg  ac_d = 1'b0, fence_pend = 1'b0; wire fifo_full;
wire push_fence = fence_pend && !rom_wr && !fifo_full;
always @(posedge clk_74a) begin
	ac_d <= dataslot_allcomplete;
	if (dataslot_allcomplete && !ac_d) fence_pend <= 1'b1; else if (push_fence) fence_pend <= 1'b0;
end
wire [55:0] fifo_q; wire fifo_empty; reg fifo_rd = 1'b0;
dcfifo #(.intended_device_family("Cyclone V"), .lpm_numwords(256), .lpm_widthu(8), .lpm_width(56), .lpm_showahead("ON"), .lpm_type("dcfifo"),
	.overflow_checking("ON"), .underflow_checking("ON"), .rdsync_delaypipe(4), .wrsync_delaypipe(4), .use_eab("ON")) dl_fifo (
	.wrclk(clk_74a), .wrreq(rom_wr | push_fence), .data(rom_wr ? {1'b0, bridge_addr[24:2], bridge_wr_data} : {1'b1, 55'd0}), .wrfull(fifo_full),
	.rdclk(clk_sys), .rdreq(fifo_rd), .q(fifo_q), .rdempty(fifo_empty),
	.aclr(1'b0), .rdfull(), .wrempty(), .rdusedw(), .wrusedw(), .eccstatus());
// ------------------------------------------------------------ clk_sys side
reg  rst_74 = 1'b1; always @(posedge clk_74a) rst_74 <= ~apf_reset_n | soft_reset_74;
reg  [2:0] rst_s = 3'b111, lock_y = 3'b000, rdy_s = 3'b000;
`include "ns_decrypt.svh"
localparam [3:0] S_NEXT = 0, S_BASE = 1, S_ADDR = 2, S_LOOK = 3, S_LOOK2 = 4, S_KEY = 5, S_BITS = 6, S_SEND = 7;
reg  [3:0] st = S_NEXT; reg rom_loaded = 1'b0, any = 1'b0; reg [1:0] k = 2'd0;      // k: which part of the 32-bit word
reg [24:0] a = 25'd0; reg [31:0] d = 32'd0; reg [23:0] g = 24'd0;                 // file address, data, offset in the section
reg [7:0]  plane5 [0:15]; reg [7:0] p5 = 8'd0; reg last = 1'b0;                    // left half of the tile waits for the right half
(* ramstyle="M10K,no_rw_check" *) reg [17:0] tab [0:4095]; initial $readmemh("ns_tiles.hex", tab);
reg [11:0] tab_a = 12'd0; reg [17:0] tab_m = 18'd0, tab_q = 18'd0; always @(posedge clk_sys) begin tab_m <= tab[tab_a]; tab_q <= tab_m; end
localparam [2:0] T_TILE = 0, T_SPR1 = 1, T_PROG = 2, T_OKI = 3, T_P5 = 4, T_SPR0 = 5, T_SND = 6;
reg [2:0] sec = 3'd0; reg plane = 1'b0; reg [17:0] pa = 18'd0; reg [31:0] pv = 32'd0; reg [15:0] tv = 16'd0;
wire [22:0] w = g[23:1] + {22'd0, k[0]};                                         // 16-bit word in the section
wire [23:0] b = g + {22'd0, k};                                                  // byte in the section (plane 5)
wire [19:0] row = {w[22:5], w[3:0]};                                              // sprite source order: tile, half, row
wire [19:0] ti = {w[18], w[19], w[17:11], tab_q[10:0]};                    // the board swaps the middle quarters; logical word
wire [31:0] pv_out = prog_bits(pa[1:0], pv);
wire [15:0] half = k[0] ? d[15:0] : d[31:16];
wire [7:0]  byt = k[1] ? (k[0] ? d[7:0] : d[15:8]) : (k[0] ? d[23:16] : d[31:24]);
always @(posedge clk_sys) begin
	rst_s <= {rst_s[1:0], rst_74}; lock_y <= {lock_y[1:0], pll_locked}; rdy_s <= {rdy_s[1:0], sdram_ready};
	fifo_rd <= 1'b0;
	if (wr_ack) wr_req <= 1'b0;
	case (st)
	S_NEXT: if (rdy_s[2] && !fifo_empty && !fifo_rd && !wr_req && !wr_ack) begin
			fifo_rd <= 1'b1;
			if (fifo_q[55]) begin rom_loaded <= rom_loaded | any; any <= 1'b0; end         // end of the download
			else begin rom_loaded <= 1'b0; any <= 1'b1; a <= {fifo_q[54:32], 2'b00}; d <= fifo_q[31:0]; k <= 2'd0; st <= S_BASE; end
		end
	S_BASE: begin                                                                       // section, offset in it, sprite plane pair
			plane <= 1'b0; st <= S_ADDR;
			if      (a < 25'h0400000) begin sec <= T_TILE; g <= {3'd0, a[20:0]}; end
			else if (a < 25'h0500000) begin sec <= T_SPR1; g <= {5'd0, a[18:0]}; plane <= a[19]; end
			else if (a < 25'h0600000) begin sec <= T_PROG; g <= {4'd0, a[19:0]}; end
			else if (a < 25'h0700000) begin sec <= T_OKI;  g <= {4'd0, a[19:0]}; end
			else if (a < 25'h0800000) begin sec <= T_P5;   g <= {4'd0, a[19:0]}; end
			else if (a < 25'h0A80000) begin sec <= T_SPR0; g <= {1'b0, a[22:0]}; end
			else if (a < 25'h0D00000) begin sec <= T_SPR0; g <= a[23:0] - 24'hA80000; plane <= 1'b1; end
			else if (a < 25'h0D40000) begin sec <= T_P5;   g <= {4'd1, 2'd0, a[17:0]}; end
			else if (a < 25'h0D50000) begin sec <= T_SND;  g <= {8'd0, a[15:0]}; end
			else st <= S_NEXT;                                                               // past the end: ignored
		end
	S_ADDR: begin tab_a <= {a[21] ? 1'b0 : 1'b1, w[10:0]}; p5 <= plane5[b[3:0]]; pa <= prog_addr(g[19:2]); st <= S_LOOK; end
	S_LOOK: st <= S_LOOK2;
	S_LOOK2: st <= S_KEY;
	S_KEY: begin tv <= half ^ tile_key(tab_q[14:11]); pv <= {d[7:0], d[15:8], d[23:16], d[31:24]} ^ prog_key(pa); st <= S_BITS; end
	S_BITS: begin
			last <= (sec == T_P5) ? (k == 2'd3) : k[0]; st <= S_SEND; wr_req <= 1'b1;
			case (sec)
			T_TILE: begin wr_addr <= {2'd0, 1'b0, a[21], ti[18:0], ti[19]}; wr_data <= tile_bits(tab_q[17:15], tv); end
			T_SPR1: begin wr_addr <= {5'b00100, row[16:0], w[4], plane}; wr_data <= half; end
			T_SPR0: begin wr_addr <= 24'h280000 + {1'b0, row, 1'b0, w[4], plane}; wr_data <= half; end
			T_P5:   begin
					wr_addr <= 24'h280000 + {1'b0, b[23:5], b[3:0]} * 24'd8 + 24'd4; wr_data <= {byt, p5};
					if (!b[4]) begin plane5[b[3:0]] <= byt; wr_req <= 1'b0; end
				end
			T_PROG: begin wr_addr <= {5'h0F, pa, k[0]}; wr_data <= k[0] ? pv_out[31:16] : pv_out[15:0]; end
			T_OKI:  begin wr_addr <= {5'h10, g[19:2], k[0]}; wr_data <= {half[7:0], half[15:8]}; end
			default: begin wr_addr <= {5'h11, 4'd0, g[15:2], k[0]}; wr_data <= {half[7:0], half[15:8]}; end
			endcase
		end
	S_SEND: if (!wr_req && !wr_ack) begin k <= k + 2'd1; st <= last ? S_NEXT : S_ADDR; end
	default: st <= S_NEXT;
	endcase
	run <= ~rst_s[2] & lock_y[2] & rom_loaded;
end
endmodule
`default_nettype wire
