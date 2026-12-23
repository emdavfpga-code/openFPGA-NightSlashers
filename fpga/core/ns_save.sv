// Save slot: the game's settings EEPROM (128 bytes) and its high score table (80 bytes of work RAM), 256-byte file.
// The arcade board loses its scores at power-off; here they are captured as the CPU writes them, and written back
// into work RAM once the game has set up its default table after a start or reset.
// File, big-endian words: 0 "NSL1" (scores valid), 1 {1, dsw the settings belong to}, 2..33 EEPROM, 34..53 scores.
// Settings: the saved EEPROM is used only if the Pocket menu settings (dsw) are the ones it was saved with; if the
// player changed them since, or the saved block fails the game's own checksum (the game will not start on a bad one), they are written into the EEPROM instead. So the last change wins, wherever it was made.
`default_nettype none
module ns_save #(parameter [15:0] SLOT_ID = 16'd2, parameter [4:0] FALLBACK_POS = 5'd1) (
	// Pocket side
	input  wire        clk_74a, input wire [31:0] bridge_addr, input wire bridge_wr, bridge_rd, input wire [31:0] bridge_wr_data,
	output reg         rd_hit, output wire [31:0] rd_data, input wire dataslot_allcomplete,
	output reg   [9:0] datatable_addr, output reg datatable_wren, output wire [31:0] datatable_data, input wire [31:0] datatable_q,
	// board side
	input  wire        clk, input wire run_in, output reg run_out, input wire [15:0] dsw,
	output reg         ee_ld, output reg [5:0] ee_idx, output reg [15:0] ee_data, input wire [15:0] ee_gen,   // EEPROM contents before the start
	input  wire        ee_wr, input wire [5:0] ee_wa, input wire [15:0] ee_wd,                               // the game writes its EEPROM
	input  wire        wr_req, wr_we, input wire [14:0] wr_addr, input wire [3:0] wr_be, input wire [31:0] wr_data,   // work RAM bus, watched
	output reg         inj_req, output reg [14:0] inj_addr, output reg [31:0] inj_data, input wire inj_ack    // work RAM write
);
localparam [31:0] MAGIC = 32'h4E534C31; localparam [14:0] SC0 = 15'h0011; localparam [4:0] SCN = 5'd20;   // 0x100044, 20 words
// ------------------------------------------------------------ 64 x 32 RAM, one port per clock
reg [5:0] b_a; reg b_we; reg [31:0] b_d; reg [5:0] a_a; reg [3:0] a_be; reg a_we; reg [31:0] a_d; wire [31:0] a_q;
`ifdef VERILATOR
reg [31:0] m [0:63]; reg [31:0] aq, bq; assign a_q = aq; assign rd_data = bq; integer i; initial for (i=0;i<64;i=i+1) m[i] = 0;
always @(posedge clk) begin if (a_we) for (i=0;i<4;i=i+1) if (a_be[i]) m[a_a][8*i+:8] <= a_d[8*i+:8]; aq <= m[a_a]; end
always @(posedge clk_74a) begin if (b_we) m[b_a] <= b_d; bq <= m[b_a]; end
`else
altsyncram #(.operation_mode("BIDIR_DUAL_PORT"), .width_a(32), .widthad_a(6), .numwords_a(64), .width_byteena_a(4),
	.width_b(32), .widthad_b(6), .numwords_b(64), .width_byteena_b(1), .outdata_reg_a("UNREGISTERED"), .outdata_reg_b("UNREGISTERED"),
	.address_reg_b("CLOCK1"), .indata_reg_b("CLOCK1"), .wrcontrol_wraddress_reg_b("CLOCK1"), .ram_block_type("M10K"), .byte_size(8),
	.read_during_write_mode_mixed_ports("DONT_CARE"), .power_up_uninitialized("FALSE"), .intended_device_family("Cyclone V"), .lpm_type("altsyncram")) ram (
	.clock0(clk), .address_a(a_a), .wren_a(a_we), .byteena_a(a_be), .data_a(a_d), .q_a(a_q),
	.clock1(clk_74a), .address_b(b_a), .wren_b(b_we), .data_b(b_d), .q_b(rd_data), .byteena_b(1'b1),
	.aclr0(1'b0), .aclr1(1'b0), .addressstall_a(1'b0), .addressstall_b(1'b0), .clocken0(1'b1), .clocken1(1'b1), .clocken2(1'b1), .clocken3(1'b1),
	.rden_a(1'b1), .rden_b(1'b1), .eccstatus());
`endif
// ------------------------------------------------------------ Pocket side
wire sel = (bridge_addr[31:8] == 24'h500000);
always @(posedge clk_74a) begin
	b_we <= bridge_wr && sel; b_d <= bridge_wr_data;
	if ((bridge_wr || bridge_rd) && sel) b_a <= bridge_addr[7:2];
	if (bridge_rd) rd_hit <= sel;
end
// The Pocket writes back the size in its data slot table, 0 when there was no file: set it to 256
localparam [2:0] D_IDLE = 0, D_ADDR = 1, D_WAIT = 2, D_CMP = 3, D_WR = 4;
reg [2:0] dst = D_IDLE; reg [4:0] pos = 5'd0; reg [1:0] lat = 2'd0; reg allc_d = 1'b0;
assign datatable_data = 32'd256;
always @(posedge clk_74a) begin
	allc_d <= dataslot_allcomplete; datatable_wren <= 1'b0;
	case (dst)
	D_IDLE: if (dataslot_allcomplete && !allc_d) begin pos <= 5'd0; dst <= D_ADDR; end
	D_ADDR: begin datatable_addr <= {4'd0, pos, 1'b0}; lat <= 2'd0; dst <= D_WAIT; end
	D_WAIT: begin lat <= lat + 2'd1; if (lat == 2'd2) dst <= D_CMP; end
	D_CMP:  if (datatable_q == {16'd0, SLOT_ID}) dst <= D_WR;
	        else if (&pos) begin pos <= FALLBACK_POS; dst <= D_WR; end
	        else begin pos <= pos + 5'd1; dst <= D_ADDR; end
	D_WR:   begin datatable_addr <= {4'd0, pos, 1'b1}; datatable_wren <= 1'b1; dst <= D_IDLE; end
	default: dst <= D_IDLE;
	endcase
end
// ------------------------------------------------------------ board side
// watched bus, registered first so the CPU's own paths see one register load and nothing more
reg w_v = 0; reg [14:0] w_a; reg [3:0] w_be; reg [31:0] w_d; reg s_v = 0, s_last = 0; reg [4:0] s_i; reg [3:0] s_be; reg [31:0] s_d;
wire [14:0] w_o = w_a - SC0;
always @(posedge clk) begin
	w_v <= wr_req && wr_we; w_a <= wr_addr; w_be <= wr_be; w_d <= wr_data;
	s_v <= w_v && (w_o < {10'd0, SCN}); s_last <= w_v && (w_o == {10'd0, SCN} - 15'd1) && (w_d != 32'd0); s_i <= w_o[4:0]; s_be <= w_be; s_d <= w_d;
end
localparam [3:0] OFF = 0, HDR = 1, CHK = 2, COPY = 3, HDR2 = 4, WTAB = 5, SETTLE = 6, INJ = 7, MARK = 8, PLAY = 9;   // in order: the board runs from WTAB on
reg [3:0] st = OFF; reg [2:0] c = 0; reg [6:0] n = 0; reg [15:0] dly = 0; reg [19:0] wt = 0; reg have = 0, eok = 0; reg [15:0] dsw_r = 0; reg [15:0] sum = 0, eew, w30 = 0;
reg ep = 0; reg [5:0] ep_a; reg [15:0] ep_d;                        // game's EEPROM write waiting for the port
wire cap = (st == PLAY) || (!have && (st == WTAB || st == SETTLE));   // table writes go into the save
always @(posedge clk) begin
	a_we <= 0; ee_ld <= 0; run_out <= run_in && (st >= WTAB);
	if (ee_wr) begin ep <= 1; ep_a <= ee_wa; ep_d <= ee_wd; end
	if (!run_in) begin st <= OFF; wt <= 0; c <= 0; n <= 0; inj_req <= 0; ep <= 0; end
	else case (st)
	OFF:  begin a_a <= 6'd0; dsw_r <= dsw; have <= 0; eok <= 0; wt <= wt + 20'd1; if (&wt) st <= HDR; end   // 11 ms: the Pocket sends its menu settings around the start
	HDR:  begin c <= c + 3'd1;                                          // address, RAM, look: two clocks after a_a changes
			if (c == 2) begin have <= (a_q == MAGIC); a_a <= 6'd1; end
			if (c == 5) begin eok <= (a_q == {16'd1, dsw_r}); c <= 0; sum <= 0; st <= CHK; end
		end
	CHK:  begin c <= c + 3'd1;                                          // words 0-31: marker, sum of all bytes (swapped) in 30, the inverse of the sum in 31
			if (c == 0) a_a <= 6'd2 + {2'd0, n[4:1]};
			if (c == 3) eew <= n[0] ? a_q[15:0] : a_q[31:16];
			if (c == 4) begin
				sum <= sum + {8'd0, eew[15:8]} + {8'd0, eew[7:0]};
				if (n == 7'd30) w30 <= eew;
				if ((n == 7'd16 && eew != 16'h3032) || (n == 7'd17 && eew != 16'h584D) || (n == 7'd31 && eew != ~{w30[7:0], w30[15:8]})) eok <= 0;
			end
			if (c == 6) begin c <= 0; n <= n + 7'd1; if (n == 7'd31) begin n <= 0; if (w30 != {sum[7:0], sum[15:8]}) eok <= 0; st <= COPY; end end
		end
	COPY: begin c <= c + 3'd1;
			if (c == 0) begin a_a <= 6'd2 + {2'd0, n[4:1]}; ee_idx <= n[5:0]; end           // the checked half fills both
			if (c == 3) ee_data <= !eok ? ee_gen : n[0] ? a_q[15:0] : a_q[31:16];
			if (c == 4) begin ee_ld <= 1; a_we <= 1; a_a <= 6'd2 + {1'b0, n[5:1]}; a_be <= n[0] ? 4'b0011 : 4'b1100; a_d <= {ee_data, ee_data}; end
			if (c == 6) begin c <= 0; n <= n + 7'd1; if (n == 7'd63) st <= HDR2; end
		end
	HDR2: begin a_a <= 6'd1; a_be <= 4'hF; a_d <= {16'd1, dsw_r}; a_we <= 1; st <= WTAB; end
	WTAB: if (s_last) begin dly <= 0; st <= SETTLE; end                  // last word of the game's default table
	SETTLE: begin dly <= dly + 16'd1; if (&dly) begin n <= 0; c <= 0; a_a <= 6'd34; st <= have ? INJ : MARK; end end
	INJ:  if (inj_req) begin if (inj_ack) begin inj_req <= 0; n <= n + 7'd1; c <= 0; a_a <= 6'd35 + n[5:0]; if (n == {2'd0, SCN} - 7'd1) st <= MARK; end end
		else begin c <= c + 3'd1; if (c == 3) begin inj_req <= 1; inj_addr <= SC0 + {8'd0, n}; inj_data <= a_q; end end
	MARK: begin a_a <= 6'd0; a_be <= 4'hF; a_d <= MAGIC; a_we <= 1; have <= 1; st <= PLAY; end
	default: ;
	endcase
	if (run_in && (st == WTAB || st == PLAY || (st == SETTLE && !(&dly)))) begin
		if (cap && s_v) begin a_a <= 6'd34 + {1'b0, s_i}; a_be <= s_be; a_d <= s_d; a_we <= 1; end
		else if (ep && !ee_wr) begin a_a <= 6'd2 + {1'b0, ep_a[5:1]}; a_be <= ep_a[0] ? 4'b0011 : 4'b1100; a_d <= {ep_d, ep_d}; a_we <= 1; ep <= 0; end
	end
end
endmodule
`default_nettype wire
