// video_out - game raster (clk_sys, 96/14 MHz pixel enable) to the Pocket scaler. clk_vid is clk_sys/14 from the
// same PLL and both rasters are 442 x 269, so they never drift. board_go tells the board where to start its raster.
// Pixels cross through a line buffer that the writer enters about nine pixels ahead of the reader.
`default_nettype none

module video_out (
    input  wire        clk_sys,
    input  wire        clk_vid,
    input  wire        board_reset,
    input  wire        ce_pixel,
    input  wire [23:0] rgb,
    input  wire        hb,
    input  wire        vb,
    input  wire  [2:0] scaler_slot,
    output reg         board_go = 1'b0,    // one clk_sys pulse per frame

    output reg  [23:0] video_rgb,
    output reg         video_de,
    output reg         video_hs,
    output reg         video_vs,
    output wire        video_skip
);

assign video_skip = 1'b0;

localparam [8:0] H_TOTAL = 9'd442, V_TOTAL = 9'd269;
localparam [8:0] V_ACT = 9'd12, H_ACT = 9'd60, WIDTH = 9'd320, HEIGHT = 9'd240;
localparam [8:0] V_BOARD = 9'd8;            // first visible line of the board raster

// ---------------------------------------------------------------- write side
reg [23:0] line [0:511];
reg  [8:0] wx = 9'd0;
reg        go = 1'b0;                   // set on clk_vid below
reg  [2:0] go_s = 3'b000;
wire       act = ce_pixel && !hb && !vb;
always @(posedge clk_sys) begin
    if (act) line[wx] <= rgb;
    if (board_reset)   wx <= 9'd0;
    else if (ce_pixel) wx <= (hb || vb) ? 9'd0 : wx + 9'd1;
    go_s     <= {go_s[1:0], go};
    board_go <= go_s[1] & ~go_s[2];
end

// ----------------------------------------------------------------- read side
reg  [1:0] blank_s = 2'b11;
reg  [8:0] h = 9'd0, v = 9'd0;
reg [23:0] q = 24'd0;
reg        de_1 = 1'b0;
reg  [2:0] slot_1 = 3'd0, slot = 3'd0;
wire       de_0 = (h >= H_ACT) && (h < H_ACT + WIDTH) && (v >= V_ACT) && (v < V_ACT + HEIGHT);

always @(posedge clk_vid) begin
    go      <= (h == H_ACT - 9'd10) && (v == V_ACT - V_BOARD);
    blank_s <= {blank_s[0], board_reset};
    slot_1  <= scaler_slot;
    if (h == 9'd0) slot <= slot_1;

    if (h == H_TOTAL - 9'd1) begin
        h <= 9'd0;
        v <= (v == V_TOTAL - 9'd1) ? 9'd0 : v + 9'd1;
    end else h <= h + 9'd1;

    q    <= line[h - H_ACT];
    de_1 <= de_0;

    video_vs  <= (h == 9'd1) && (v == 9'd0);
    video_hs  <= (h == 9'd6);
    video_de  <= de_1;
    video_rgb <= de_1     ? (blank_s[1] ? 24'd0 : q) :
                 video_de ? {8'd0, slot, 13'd0}      : 24'd0;   // scaler slot word after each line
end

endmodule
`default_nettype wire
