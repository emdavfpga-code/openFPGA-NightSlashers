// ARM program in both PSRAM chips: low halfwords in cram0, high halfwords in cram1, so one access gives 32 bits.
// The core asks for the two halves of a word in turn (request pulse, ready pulse); the second is already here.
`default_nettype none
module ns_prog #(parameter [3:0] RD_CYC = 4'd9, WR_CYC = 4'd8) (
	input  wire        clk, input wire rst, input wire flush,       // flush: game held in reset, cache emptied
	input  wire        req, input wire [19:0] addr, output reg [15:0] rdata, output reg ready,
	input  wire        wr_req, input wire [19:1] wr_addr, input wire [15:0] wr_data, output reg wr_ack,
	output reg  [21:16] cram_a, output reg [15:0] cram_do0, cram_do1, input wire [15:0] cram_di0, cram_di1,
	output reg         cram_oe, output reg cram_adv_n, cram_ce_n, cram_oe_n, output reg cram_we0_n, cram_we1_n
);
localparam [2:0] IDLE=0, ADV=1, HOLD=2, WAIT=3, WE=4, REC=5;
reg [2:0] st; reg [3:0] t; reg wr, pend, half; reg [19:0] ra; reg [31:0] buf_q; reg [19:2] tag; reg tv; reg req_d;
reg [15:0] di0, di1; always @(posedge clk) begin di0 <= cram_di0; di1 <= cram_di1; end
// 8 KB direct-mapped cache, 2048 words, tag = addr[19:13]
(* ramstyle="M10K,no_rw_check" *) reg [31:0] cd [0:2047];
(* ramstyle="M10K,no_rw_check" *) reg [7:0] ct [0:2047];
wire [31:0] buf_h; ns_hold #(32) u_hold(.i(buf_q), .o(buf_h));
reg [31:0] cq; reg [7:0] tq; reg look; reg [10:0] fi; reg fill; reg flush_r;
always @(posedge clk) begin
	flush_r <= flush; fi <= fi + 11'd1;
	if (flush_r) ct[fi] <= 8'd0; else if (fill) ct[tag[12:2]] <= {1'b1, tag[19:13]};
	if (fill) cd[tag[12:2]] <= buf_h;
	cq <= cd[addr[12:2]]; tq <= ct[addr[12:2]];
end
wire [17:0] w = wr_req ? wr_addr[19:2] : ra[19:2];
always @(posedge clk) begin
	ready <= 0; wr_ack <= 0; req_d <= req; fill <= 0; look <= 0;
	if (rst) begin look <= 0; fill <= 0;
		st <= IDLE; pend <= 0; tv <= 0; cram_oe <= 0; cram_adv_n <= 1; cram_ce_n <= 1; cram_oe_n <= 1; cram_we0_n <= 1; cram_we1_n <= 1; wr <= 0;
	end else begin
		if (req & ~req_d) begin
			ra <= addr;
			if (tv && tag == addr[19:2]) begin rdata <= addr[1] ? buf_q[31:16] : buf_q[15:0]; ready <= 1; end
			else look <= 1;
		end
		if (look) begin
			if (tq == {1'b1, ra[19:13]}) begin buf_q <= cq; tag <= ra[19:2]; tv <= 1; rdata <= ra[1] ? cq[31:16] : cq[15:0]; ready <= 1; end
			else pend <= 1;
		end
		case (st)
		IDLE: if ((wr_req && !wr_ack) || pend) begin
				wr <= wr_req; cram_a <= {4'd0, w[17:16]}; cram_do0 <= w[15:0]; cram_do1 <= w[15:0]; cram_oe <= 1;
				cram_ce_n <= 0; cram_adv_n <= 0; tv <= 0; tag <= w; half <= wr_addr[1]; st <= ADV;
			end
		ADV: begin cram_adv_n <= 1; st <= HOLD; end
		HOLD: if (wr) begin
				cram_do0 <= wr_data; cram_do1 <= wr_data; cram_we0_n <= half; cram_we1_n <= ~half; t <= WR_CYC; st <= WE;
			end else begin cram_oe <= 0; cram_oe_n <= 0; t <= RD_CYC; st <= WAIT; end
		WAIT: if (t != 0) t <= t - 4'd1; else begin
				buf_q <= {di1, di0}; fill <= 1; tv <= 1; pend <= 0; ready <= 1; rdata <= ra[1] ? di1 : di0;
				cram_oe_n <= 1; cram_ce_n <= 1; t <= 4'd1; st <= REC;
			end
		WE: if (t != 0) t <= t - 4'd1; else begin cram_we0_n <= 1; cram_we1_n <= 1; cram_ce_n <= 1; wr_ack <= 1; t <= 4'd1; st <= REC; end
		REC: begin cram_oe <= 0; if (t != 0) t <= t - 4'd1; else st <= IDLE; end
		default: st <= IDLE;
		endcase
	end
end
endmodule
// One logic cell per bit: a small extra delay on register-to-memory runs that are otherwise too short for hold.
module ns_hold #(parameter W = 16) (input wire [W-1:0] i, output wire [W-1:0] o);
`ifdef VERILATOR
	assign o = i;
`else
	genvar g; generate for (g = 0; g < W; g = g + 1) begin : b lcell u (.in(i[g]), .out(o[g])); end endgenerate
`endif
endmodule
`default_nettype wire
