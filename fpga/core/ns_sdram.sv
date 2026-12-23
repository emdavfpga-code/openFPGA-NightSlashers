// Pocket SDRAM controller for Night Slashers. One 96 MHz clock, 32M x 16, CL3, burst 1.
// Every access opens a row, reads or writes, and closes it by auto-precharge. A new row can open in
// another bank right after the last READ, while the earlier words are still on their way back.
// Reads carry a tag through the latency pipe, so nothing waits for the data.
`default_nettype none
module ns_sdram #(parameter integer NP = 7, parameter [15:0] INIT_WAIT = 16'd20000) (
	input  wire        clk, input wire init, output reg ready,
	input  wire [15:0] dq_in_pin, output reg [15:0] p_dq, output reg p_oe,
	output reg  [12:0] p_a, output reg [1:0] p_ba, output reg [1:0] p_dqm,
	output wire        nras, output wire ncas, output wire nwe,
	// read ports: level request held until the one-clock done pulse. Port 0 has the highest priority;
	// the last two ports take turns.
	input  wire [NP-1:0]     req,
	input  wire [NP*24-1:0]  addr,           // word address
	input  wire [NP*3-1:0]   len,            // words, 2 to 5
	output reg  [NP-1:0]     done,
	output reg  [79:0]       data,           // word 0 in the low bits, valid with done
	// loader writes
	input  wire        wr_req, input wire [23:0] wr_addr, input wire [15:0] wr_data, output reg wr_ack
);
localparam [2:0] NOP=3'b111, ACT=3'b011, RD=3'b101, WR=3'b100, PRE=3'b010, REF=3'b001, MRS=3'b000;
reg [2:0] cmd = NOP; reg [15:0] dq_out; reg dq_oe; reg [12:0] a; reg [1:0] ba, dqm;
// pin stage: bare registers, so all of them fit in the I/O cells
reg [2:0] p_cmd = NOP; assign {nras,ncas,nwe} = p_cmd;
always @(posedge clk) begin p_cmd <= cmd; p_a <= a; p_ba <= ba; p_dqm <= dqm; p_dq <= dq_out; p_oe <= dq_oe; end
(* useioff = 1 *) reg [15:0] dq_in; always @(posedge clk) dq_in <= dq_in_pin;

// address split: the bank comes from low tile-code bits so neighbouring fetches land in different banks
function [1:0]  f_ba (input [23:0] w); f_ba  = w[8:7]; endfunction
function [9:0]  f_col(input [23:0] w); f_col = {w[11:9], w[6:0]}; endfunction
function [12:0] f_row(input [23:0] w); f_row = {1'b0, w[23:12]}; endfunction

reg [15:0] icnt; reg [9:0] rcnt; reg ref_pend;
reg [3:0] busy [0:3];                      // clocks until the bank may be activated again
wire all_idle = (busy[0]==0) && (busy[1]==0) && (busy[2]==0) && (busy[3]==0);

// request choice, registered one clock ahead of the ACT
reg [NP-1:0] taken; reg turn;
wire [NP-1:0] want = req & ~taken & ~done;
reg [NP-1:0] pick; integer i;
always @* begin
	pick = 0;
	if (want[NP-1] && want[NP-2]) pick[turn ? NP-1 : NP-2] = 1'b1;
	else begin pick[NP-1] = want[NP-1]; pick[NP-2] = want[NP-2]; end
	for (i = NP-3; i >= 0; i = i-1) if (want[i]) begin pick = 0; pick[i] = 1'b1; end
end
reg nx_v, nx_wr; reg [23:0] nx_a; reg [2:0] nx_len, nx_port; reg [15:0] nx_d;
reg [23:0] sel_a; reg [2:0] sel_len, sel_port;
always @* begin
	sel_a = 0; sel_len = 0; sel_port = 0;
	for (i = 0; i < NP; i = i+1) if (pick[i]) begin sel_a = sel_a | addr[i*24 +: 24]; sel_len = sel_len | len[i*3 +: 3]; sel_port = sel_port | i[2:0]; end
end

localparam [2:0] S_NEXT=0, S_RCD1=1, S_RCD2=2, S_XFER=3, S_REFP=4, S_REFW=5;
reg [2:0] st; reg cw; reg [23:0] ca; reg [2:0] cn, cp; reg [15:0] cd; reg [2:0] left; reg [3:0] rw;
// latency pipe: {valid, last, port, word index}
reg [7:0] pipe [0:5]; reg [2:0] widx;
wire pipe_empty = ~(pipe[0][7]|pipe[1][7]|pipe[2][7]|pipe[3][7]|pipe[4][7]|pipe[5][7]);

wire [1:0] cba = f_ba(ca), nba = f_ba(nx_a);
wire go = nx_v && (busy[nba] == 0) && (!nx_wr || pipe_empty);
integer b;
always @(posedge clk) begin
	cmd <= NOP; dq_oe <= 1'b0; dqm <= 2'b00; wr_ack <= 1'b0; done <= 0;
	for (b=0;b<4;b=b+1) if (busy[b] != 0) busy[b] <= busy[b] - 4'd1;
	pipe[0] <= 8'd0; pipe[1] <= pipe[0]; pipe[2] <= pipe[1]; pipe[3] <= pipe[2]; pipe[4] <= pipe[3]; pipe[5] <= pipe[4];
	if (pipe[5][7]) begin
		data[pipe[5][2:0]*16 +: 16] <= dq_in;
		if (pipe[5][6]) begin done[pipe[5][5:3]] <= 1'b1; taken[pipe[5][5:3]] <= 1'b0; end
	end
	if (init) begin
		icnt <= INIT_WAIT; ready <= 0; st <= S_NEXT; nx_v <= 0; taken <= 0; turn <= 0; ref_pend <= 0; rcnt <= 0;
		a <= 0; ba <= 0; rw <= 0; for (b=0;b<4;b=b+1) busy[b] <= 0; for (b=0;b<6;b=b+1) pipe[b] <= 0;
	end else if (!ready) begin
		icnt <= icnt - 16'd1; a <= 0; ba <= 0;
		if (icnt == 16'd700) begin cmd <= PRE; a <= 13'h400; end
		if (icnt < 16'd640 && icnt >= 16'd128 && icnt[5:0] == 0) cmd <= REF;
		if (icnt == 16'd64) begin cmd <= MRS; a <= 13'h030; end           // CL3, burst 1
		if (icnt == 16'd2) ready <= 1'b1;
	end else begin
		rcnt <= rcnt + 10'd1; if (rcnt == 10'd700) begin rcnt <= 0; ref_pend <= 1'b1; end
		// choose the next access as soon as the slot is free
		if (!nx_v && !ref_pend) begin
			if (wr_req && !wr_ack && !(cw && st != S_NEXT)) begin nx_v <= 1; nx_wr <= 1; nx_a <= wr_addr; nx_d <= wr_data; nx_len <= 3'd1; end
			else if (|pick) begin
				nx_v <= 1; nx_wr <= 0; nx_a <= sel_a; nx_len <= sel_len; nx_port <= sel_port;
				taken <= (taken | pick) & ~((pipe[5][7] && pipe[5][6]) ? (1 << pipe[5][5:3]) : 0);
				if (pick[NP-1] | pick[NP-2]) turn <= pick[NP-2];
			end
		end
		case (st)
		S_NEXT: if (go) begin
				cmd <= ACT; ba <= nba; a <= f_row(nx_a);
				ca <= nx_a; cn <= nx_len; cp <= nx_port; cw <= nx_wr; cd <= nx_d; left <= nx_len; widx <= 0; nx_v <= 0;
				st <= S_RCD1;
			end else if (ref_pend && !nx_v && all_idle && pipe_empty) begin
				cmd <= REF; ref_pend <= 0; rw <= 4'd8; st <= S_REFW;
			end
		S_RCD1: st <= S_RCD2;
		S_RCD2: st <= S_XFER;
		S_XFER: begin
				ba <= cba; a <= {2'b00, (left == 3'd1), f_col(ca)};     // A10 on the last word closes the row
				ca[2:0] <= ca[2:0] + 3'd1; left <= left - 3'd1; widx <= widx + 3'd1;
				if (cw) begin cmd <= WR; dq_out <= cd; dq_oe <= 1'b1; wr_ack <= 1'b1; end
				else begin cmd <= RD; pipe[0] <= {1'b1, (left == 3'd1), cp, widx}; end
				if (left == 3'd1) begin busy[cba] <= cw ? 4'd6 : 4'd4; st <= S_NEXT; end
			end
		S_REFW: if (rw == 0) st <= S_NEXT; else rw <= rw - 4'd1;
		default: st <= S_NEXT;
		endcase
	end
end
endmodule
`default_nettype wire
