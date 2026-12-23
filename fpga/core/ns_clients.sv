// Bridges between the MiSTer core's memory ports and ns_sdram.
`default_nettype none
// Tile layer: request toggles, 32-bit answer with a one-clock valid. One 2-word read.
module ns_tile_port #(parameter [23:0] BASE = 0, parameter integer LEVEL = 0) (
	input  wire clk, rst, input wire req, input wire [23:0] byte_addr,
	output reg [31:0] data, output reg valid,
	output reg m_req, output reg [23:0] m_addr, input wire m_done, input wire [79:0] m_data
);
reg prev; reg start;
always @(posedge clk) begin
	valid <= 0; prev <= req; start <= (req ^ prev) & ~rst;
	if (rst) begin m_req <= 0; end
	else begin
		if (start) begin m_req <= 1; m_addr <= BASE + {4'd0, byte_addr[19:1], 1'b0}; end   // one word pair per tile byte pair
		if (m_done) begin m_req <= 0; data <= m_data[31:0]; valid <= 1; end
	end
end
endmodule

// Toggle request/acknowledge client (text, samples): 32-bit aligned read.
module ns_toggle_port #(parameter [23:0] BASE = 0, parameter [23:0] MASK = 24'hFFFFFF) (
	input  wire clk, rst, input wire req, input wire [27:0] byte_addr,
	output reg [31:0] data, output reg ack,
	output reg m_req, output reg [23:0] m_addr, input wire m_done, input wire [79:0] m_data
);
always @(posedge clk)
	if (rst) begin m_req <= 0; ack <= req; end
	else if (m_done) begin m_req <= 0; data <= m_data[31:0]; ack <= req; end
	else if (req != ack && !m_req) begin m_req <= 1; m_addr <= BASE + ({byte_addr[24:2], 1'b0} & MASK); end
endmodule

// Sprite rows. The engine asks for {tile, row, half} and, on chip 0, for the fifth plane of the same half.
// One burst brings the whole row, and every request for that row is answered from it.
module ns_row_port #(parameter [23:0] BASE = 0, parameter integer FIVE = 1) (
	input  wire clk, rst,
	input  wire req, input wire [27:0] byte_addr, output reg [31:0] data, output reg ack,           // DDR offset 0x400000 / 0xC00000
	input  wire p_req, input wire [27:0] p_addr, output reg [31:0] p_data, output reg p_ack,        // DDR offset 0xA00000
	output reg m_req, output reg [23:0] m_addr, input wire m_done, input wire [79:0] m_data
);
// tile codes past the end of the ROM wrap, as in MAME
function [15:0] wrap(input [15:0] c);
	wrap = FIVE ? ((c[15:13] >= 3'd5) ? {c[15:13]-3'd5, c[12:0]} : c) : {3'd0, c[12:0]};
endfunction
wire [27:0] off  = byte_addr - (FIVE ? 28'h0400000 : 28'h0C00000);
wire [27:0] poff = p_addr - 28'h0A00000;                         // {tile, half, row}
reg [19:0] row; reg row_v; reg [79:0] q;
reg s_v, p_v; reg [19:0] s_row, p_row; reg s_half, p_half;        // registered requests
always @(posedge clk) begin
	s_v <= (req != ack);     s_row <= {wrap(off[22:7]), off[6:3]};              s_half <= off[2];
	p_v <= (p_req != p_ack) && FIVE; p_row <= {wrap(poff[20:5]), poff[3:0]};    p_half <= poff[4];
	if (rst) begin m_req <= 0; row_v <= 0; ack <= req; p_ack <= p_req; s_v <= 0; p_v <= 0; end
	else begin
		if (m_done) begin m_req <= 0; q <= m_data; row_v <= 1; end
		else if (!m_req) begin
			if (s_v && req != ack) begin
				if (row_v && row == s_row) begin data <= s_half ? q[63:32] : q[31:0]; ack <= req; s_v <= 0; end
				else begin m_req <= 1; row <= s_row; row_v <= 0; m_addr <= FIVE ? BASE + {1'b0, s_row, 3'b000} : BASE + {2'b00, s_row, 2'b00}; end
			end
			if (p_v && p_req != p_ack && row_v && row == p_row) begin p_data <= {4{p_half ? q[79:72] : q[71:64]}}; p_ack <= p_req; p_v <= 0; end
		end
	end
end
endmodule
`default_nettype wire
