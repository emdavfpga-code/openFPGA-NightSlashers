// 128 KB ARM work RAM in the Pocket's 16-bit SRAM, behind a 4 KB write-through cache and a write queue.
// ok: the access on the bus right now is served. It compares the live address, because one stale clock after an
// address change is enough for the CPU to take the old word (block loads on a cache miss). It must not follow the request line, which dips
// between CPU ticks: a write whose ready drops on the tick is issued again, forever. The CPU samples it once per clock enable
// (13 clocks or more), and its address, data and strobes hold still in between.
`default_nettype none
module ns_wram (
	input  wire        clk, input wire clear, output reg clear_done,   // clear: wipe the SRAM and the cache
	input  wire        req, input wire we, input wire [14:0] addr, input wire [3:0] be, input wire [31:0] wdata,
	output reg  [31:0] rdata, output wire ok,
	input  wire        inj_req, input wire [14:0] inj_addr, input wire [31:0] inj_data, output reg inj_ack,   // whole-word write from ns_save
	output reg  [16:0] sram_a, output reg [15:0] sram_dout, input wire [15:0] sram_din,
	output reg         sram_oe, output reg sram_oe_n, output reg sram_we_n, output reg sram_ub_n, output reg sram_lb_n
);
// ---- cache: 1024 words, tag 5 bits
(* ramstyle="M10K,no_rw_check" *) reg [7:0] c0 [0:1023];
(* ramstyle="M10K,no_rw_check" *) reg [7:0] c1 [0:1023];
(* ramstyle="M10K,no_rw_check" *) reg [7:0] c2 [0:1023];
(* ramstyle="M10K,no_rw_check" *) reg [7:0] c3 [0:1023];
(* ramstyle="M10K,no_rw_check" *) reg [5:0] ct [0:1023];
reg [9:0] cwa; reg [3:0] cwe; reg [31:0] cwd; reg twe; reg [5:0] twd;
reg [31:0] cq; reg [5:0] tq;
always @(posedge clk) begin
	if (cwe[0]) c0[cwa] <= cwd[7:0];   if (cwe[1]) c1[cwa] <= cwd[15:8];
	if (cwe[2]) c2[cwa] <= cwd[23:16]; if (cwe[3]) c3[cwa] <= cwd[31:24];
	if (twe) ct[cwa] <= twd;
	cq <= {c3[addr[9:0]], c2[addr[9:0]], c1[addr[9:0]], c0[addr[9:0]]}; tq <= ct[addr[9:0]];
end
// ---- write queue
(* ramstyle="MLAB,no_rw_check" *) reg [50:0] q [0:15];
reg [4:0] qw, qr; wire q_empty = (qw == qr); wire q_full = (qw[3:0]==qr[3:0]) && (qw[4]!=qr[4]);
reg [50:0] q_o; reg q_ov;                       // registered head
// ---- access tracker
wire [51:0] key = {we, addr, we ? be : 4'd0, we ? wdata : 32'd0};
reg [51:0] cur; reg cur_v;                       // access being looked up or served
localparam [2:0] A_IDLE=0, A_LOOK=1, A_CMP=2, A_MISS=3, A_FILL=4, A_DONE=5, A_CLR=6;
reg [2:0] as; reg fill_req; reg fill_done; reg [31:0] fill_d; reg [9:0] clr_i;
wire same = cur_v && (cur == key);
assign ok = (as == A_DONE) && (addr == cur[50:36]) && (!req || same);
wire hit = tq[5] && (tq[4:0] == cur[50:46]);
always @(posedge clk) begin
	cwe <= 0; twe <= 0; inj_ack <= 0;
	if (clear) begin as <= A_CLR; clr_i <= 0; cur_v <= 0; qw <= 0; fill_req <= 0; end
	else case (as)
	A_CLR: begin cwa <= clr_i; twe <= 1; twd <= 0; clr_i <= clr_i + 10'd1; if (&clr_i) as <= A_IDLE; end
	A_IDLE, A_DONE: if (req && !same) begin cur <= key; cur_v <= 1; as <= A_LOOK; end
		else if (inj_req && !inj_ack && !q_full) begin          // between CPU accesses: queue and cache, the served access stays as it is
			q[qw[3:0]] <= {inj_addr, 4'hF, inj_data}; qw <= qw + 5'd1; inj_ack <= 1;
			cwa <= inj_addr[9:0]; cwd <= inj_data; cwe <= 4'hF; twe <= 1; twd <= {1'b1, inj_addr[14:10]};
		end
	A_LOOK: as <= A_CMP;                         // cache output for cur
	A_CMP: if (cur[51]) begin
			if (!q_full) begin
				q[qw[3:0]] <= cur[50:0]; qw <= qw + 5'd1; as <= A_DONE;
				cwa <= cur[45:36]; cwd <= cur[31:0];
				if (hit) cwe <= cur[35:32];
				else if (&cur[35:32]) begin cwe <= 4'hF; twe <= 1; twd <= {1'b1, cur[50:46]}; end
			end
		end else if (hit) begin rdata <= cq; as <= A_DONE; end
		else as <= A_MISS;
	A_MISS: if (q_empty && !q_ov && !fill_done) begin fill_req <= 1; as <= A_FILL; end   // older writes land first
	A_FILL: if (fill_done) begin
			fill_req <= 0; rdata <= fill_d; as <= A_DONE;
			cwa <= cur[45:36]; cwd <= fill_d; cwe <= 4'hF; twe <= 1; twd <= {1'b1, cur[50:46]};
		end
	default: as <= A_IDLE;
	endcase
end
// ---- SRAM pins. Read: 7 clocks (73 ns) per half. Write: 1 setup, 5 active, 1 hold per half.
localparam [2:0] M_IDLE=0, M_RD=1, M_WS=2, M_WA=3, M_WH=4, M_TURN=5;
reg [2:0] ms; reg [2:0] t; reg half; reg clearing; reg [16:0] ca; reg [15:0] din_r;
always @(posedge clk) din_r <= sram_din;
always @(posedge clk) begin
	if (clear) begin
		ms <= M_IDLE; clearing <= 1; ca <= 0; clear_done <= 0; qr <= 0; q_ov <= 0; fill_done <= 0; half <= 0;
		sram_oe <= 0; sram_oe_n <= 1; sram_we_n <= 1; sram_ub_n <= 1; sram_lb_n <= 1;
	end else begin
		if (!fill_req) fill_done <= 0;
		if (!q_ov && !q_empty) begin q_o <= q[qr[3:0]]; q_ov <= 1; qr <= qr + 5'd1; end
		case (ms)
		M_IDLE: if (clearing) begin
				sram_a <= ca; sram_dout <= 0; sram_oe <= 1; {sram_ub_n,sram_lb_n} <= 2'b00; ms <= M_WS;
			end else if (q_ov) begin
				if (!half && q_o[33:32]==0) half <= 1;               // nothing to write in the low half
				else begin
					sram_a <= {1'b0, q_o[50:36], half}; sram_dout <= half ? q_o[31:16] : q_o[15:0]; sram_oe <= 1;
					{sram_ub_n,sram_lb_n} <= half ? ~q_o[35:34] : ~q_o[33:32]; ms <= M_WS;
				end
			end else if (fill_req && !fill_done) begin
				sram_a <= {1'b0, cur[50:36], 1'b0}; sram_oe_n <= 0; {sram_ub_n,sram_lb_n} <= 2'b00; half <= 0; t <= 3'd7; ms <= M_RD;
			end
		M_RD: if (t != 0) t <= t - 3'd1;                              // din_r adds the pin register
			else begin
				t <= 3'd7;
				if (!half) begin fill_d[15:0] <= din_r; half <= 1; sram_a[0] <= 1; end
				else begin fill_d[31:16] <= din_r; half <= 0; fill_done <= 1; sram_oe_n <= 1; {sram_ub_n,sram_lb_n} <= 2'b11; t <= 3'd1; ms <= M_TURN; end
			end
		M_TURN: if (t != 0) t <= t - 3'd1; else ms <= M_IDLE;         // SRAM lets go of the bus
		M_WS: begin sram_we_n <= 0; t <= 3'd4; ms <= M_WA; end
		M_WA: if (t != 0) t <= t - 3'd1; else begin sram_we_n <= 1; ms <= M_WH; end
		M_WH: begin
				sram_oe <= 0; {sram_ub_n,sram_lb_n} <= 2'b11; ms <= M_IDLE;
				if (clearing) begin ca <= ca + 17'd1; if (&ca) begin clearing <= 0; clear_done <= 1; end end
				else if (!half && q_o[35:34]!=0) half <= 1;
				else begin half <= 0; q_ov <= 0; end
			end
		default: ms <= M_IDLE;
		endcase
	end
end
endmodule
`default_nettype wire
