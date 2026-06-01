`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.04.2026 23:19:27
// Design Name: 
// Module Name: hdmi_480p
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

`default_nettype none
module hdmi_480p (
    input wire i_clk,

    input wire i_reset,
    output wire o_reset_led,

    output wire o_led_logic_clk,
    output wire o_led_serial_clk,
    output wire o_led_parallel_clk,

    output wire o_tmds_red_p,
    output wire o_tmds_red_n,
    output wire o_tmds_green_p,
    output wire o_tmds_green_n,
    output wire o_tmds_blue_p,
    output wire o_tmds_blue_n,
    output wire o_tmds_clk_p,
    output wire o_tmds_clk_n
);

// synchronize reset_i to the input oscillator domain
reg r_reset_i_sync, r_reset_i_metastable;
always @(posedge i_clk)
    {r_reset_i_sync, r_reset_i_metastable} <= {r_reset_i_metastable, i_reset};

// Begin with a reset. This signal is only valid in the input oscillator (clk_i) domain.
localparam RESET_TIME = 100;
reg [$clog2(100)-1:0] r_time_to_reset_done = RESET_TIME;
always @(posedge i_clk)
    if (r_reset_i_sync)
        r_time_to_reset_done <= RESET_TIME;
    else if (r_time_to_reset_done == 0)
        r_time_to_reset_done <= 0;
    else
        r_time_to_reset_done <= r_time_to_reset_done - 1;
wire reset_input_oscillator_domain = r_time_to_reset_done != 0;
assign o_reset_led = reset_input_oscillator_domain;

/*
 * Create three clocks for the rest of the design.
 *
 * Notes:
 *  The frequency for any given CLKOUTx is equal to Fclkin1 * CLKFBOUT_MULT / DIVCLK_DIVIDE / CLKOUTx_DIVIDE
 *
 * Reset requirements:
 *  None. RST may be asserted and deasserted asynchronously.
 */
wire clk_logic, clk_parallel, clk_serial, pll_locked;

clk_wiz_0 instance_name
   (
    // Clock out ports
    .clk_out1(clk_logic),     // output clk_out1
    .clk_out2(clk_parallel),     // output clk_out2
    .clk_out3(clk_serial),     // output clk_out3
    // Status and control signals
    .reset(reset_input_oscillator_domain), // input reset
    .locked(pll_locked),       // output locked
   // Clock in ports
    .clk_in1(i_clk)      // input clk_in1
);

/*
 * For each clock, flash an LED at a rate proportional to the clock frequency
 */
reg [24:0]
    r_counter_logic_clk    = 0,
    r_counter_parallel_clk = 0,
    r_counter_serial_clk   = 0;
always @(posedge clk_logic)
    r_counter_logic_clk <= r_counter_logic_clk + 1;
always @(posedge clk_parallel)
    r_counter_parallel_clk <= r_counter_parallel_clk + 1;
always @(posedge clk_serial)
    r_counter_serial_clk <= r_counter_serial_clk + 1;
assign o_led_logic_clk    = r_counter_logic_clk[24];
assign o_led_parallel_clk = r_counter_parallel_clk[24];
assign o_led_serial_clk   = r_counter_serial_clk[24];

/*
 * synchronize the pll_locked signal to the logic clock domain and the parallel (pixel) clock domain
 */
wire reset_logic_domain_n;
reset_synchronizer #(
    .COUNT(50)
) logic_reset_synchronizer (
    .i_clk(clk_logic),
    .i_reset_n(pll_locked),
    .o_reset_n(reset_logic_domain_n)
);
wire reset_logic_domain = ~reset_logic_domain_n;

wire reset_parallel_domain_n;
reset_synchronizer #(
    .COUNT(50)
) parallel_reset_synchronizer (
    .i_clk(clk_parallel),
    .i_reset_n(pll_locked),
    .o_reset_n(reset_parallel_domain_n)
);
wire reset_parallel_domain = ~reset_parallel_domain_n;

/*
 * Generate the horizontal and vertical sync timings
 */
localparam COORD_WIDTH = 16;
wire [COORD_WIDTH-1:0] x_coordinate, y_coordinate;
wire hsync, vsync, data_enable, frame, line;
display_timings_480p #(
    .CORDW(COORD_WIDTH)
) display_timings (
    .i_pix_clk(clk_parallel),   // pixel clock
    .i_rst(reset_parallel_domain), // reset
    .o_hsync(hsync),    // horizontal sync
    .o_vsync(vsync),    // vertical sync
    .o_de(data_enable),       // data enable (low in blanking intervals)
    // .o_frame(frame),    // high at start of frame
    // .o_line(line),     // high at start of active line
    .o_cord_x(x_coordinate),       // horizontal screen position
    .o_cord_y(y_coordinate)        // vertical screen position
);

reg [COORD_WIDTH - 1:0] r_x_coordinate_d1r, r_x_coordinate_d2r, r_y_coordinate_d1r, r_y_coordinate_d2r;
reg r_data_enable_d1r, r_data_enable_d2r;
reg r_hsync_d1r, r_hsync_d2r, r_vsync_d1r, r_vsync_d2r;

always @(posedge clk_parallel) begin
    if (reset_parallel_domain) begin
        r_x_coordinate_d1r <= 0;
        r_x_coordinate_d2r <= 0;
        r_y_coordinate_d1r <= 0;
        r_y_coordinate_d2r <= 0;
        r_data_enable_d1r <= 0;
        r_data_enable_d2r <= 0;
        r_hsync_d1r <= 0;
        r_hsync_d2r <= 0;
        r_vsync_d1r <= 0;
        r_vsync_d2r <= 0;
    end
    else begin
        r_x_coordinate_d1r <= x_coordinate;
        r_x_coordinate_d2r <= r_x_coordinate_d1r;
        r_y_coordinate_d1r <= y_coordinate;
        r_y_coordinate_d2r <= r_y_coordinate_d1r;
        r_data_enable_d1r <= data_enable;
        r_data_enable_d2r <= r_data_enable_d1r;
        r_hsync_d1r <= hsync;
        r_hsync_d2r <= r_hsync_d1r;
        r_vsync_d1r <= vsync;
        r_vsync_d2r <= r_vsync_d1r;
    end
end

reg [7:0] text_buf [0:29][0:79];

integer row, col;

initial begin
    // Clear screen
    for (row = 0; row < 30; row = row + 1)
        for (col = 0; col < 80; col = col + 1)
            text_buf[row][col] = " ";

    // Row 0
    text_buf[0][0]  = "W";
    text_buf[0][1]  = "a";
    text_buf[0][2]  = "k";
    text_buf[0][3]  = "e";
    text_buf[0][4]  = " ";
    text_buf[0][5]  = "u";
    text_buf[0][6]  = "p";
    text_buf[0][7]  = ",";
    text_buf[0][8]  = " ";
    text_buf[0][9]  = "N";
    text_buf[0][10] = "e";
    text_buf[0][11] = "o";
    text_buf[0][12] = ".";
    text_buf[0][13] = ".";
    text_buf[0][14] = ".";

    // Row 1
    text_buf[1][0]  = "T";
    text_buf[1][1]  = "h";
    text_buf[1][2]  = "e";
    text_buf[1][3]  = " ";
    text_buf[1][4]  = "M";
    text_buf[1][5]  = "a";
    text_buf[1][6]  = "t";
    text_buf[1][7]  = "r";
    text_buf[1][8]  = "i";
    text_buf[1][9]  = "x";
    text_buf[1][10] = " ";
    text_buf[1][11] = "h";
    text_buf[1][12] = "a";
    text_buf[1][13] = "s";
    text_buf[1][14] = " ";
    text_buf[1][15] = "y";
    text_buf[1][16] = "o";
    text_buf[1][17] = "u";
    text_buf[1][18] = ".";
    text_buf[1][19] = ".";
    text_buf[1][20] = ".";

    // Row 2
    text_buf[2][0]  = "F";
    text_buf[2][1]  = "o";
    text_buf[2][2]  = "l";
    text_buf[2][3]  = "l";
    text_buf[2][4]  = "o";
    text_buf[2][5]  = "w";
    text_buf[2][6]  = " ";
    text_buf[2][7]  = "t";
    text_buf[2][8]  = "h";
    text_buf[2][9]  = "e";
    text_buf[2][10] = " ";
    text_buf[2][11] = "w";
    text_buf[2][12] = "h";
    text_buf[2][13] = "i";
    text_buf[2][14] = "t";
    text_buf[2][15] = "e";
    text_buf[2][16] = " ";
    text_buf[2][17] = "r";
    text_buf[2][18] = "a";
    text_buf[2][19] = "b";
    text_buf[2][20] = "b";
    text_buf[2][21] = "i";
    text_buf[2][22] = "t";
    text_buf[2][23] = ".";
end

reg [7:0] r_ascii_code;

wire [6:0] char_x = x_coordinate >> 3;
wire [5:0] char_y = y_coordinate >> 4;

always @(posedge clk_parallel) begin
    if (reset_parallel_domain)
        r_ascii_code <= " "; // ASCII code for space character
    else if (char_x < 80 && char_y < 30)
        r_ascii_code <= text_buf[char_y][char_x];
    else
        r_ascii_code <= " "; // ASCII code for space character
end

reg [7:0] glyph_bits;

blk_mem_gen_0 font_rom (
  .clka(clk_parallel),    // input wire clka
  .ena(1'b1),      // input wire ena
  .addra({r_ascii_code, r_y_coordinate_d1r[3:0]}),  // input wire [11 : 0] addra
  .douta(glyph_bits)  // output wire [7 : 0] douta
);

localparam COLOR_WIDTH = 8;
reg [COLOR_WIDTH-1:0] red, green, blue;

wire font_bitmap_set;
assign font_bitmap_set = glyph_bits[7 - r_x_coordinate_d2r[2:0]]; // x_coordinate[2:0] gives the pixel's horizontal position within the character cell, which we use to index into the glyph bits

always @(posedge clk_parallel) begin
    if (r_data_enable_d2r) begin
        // Display the font pixel if the corresponding bit in the glyph bitmap is set, otherwise display black
        red <= font_bitmap_set ? 8'd00 : 8'h00;
        green <= font_bitmap_set ? 8'd255 : 8'h00;
        blue <= font_bitmap_set ? 8'd65 : 8'h00;
    end else begin
        // Outside active video
        red <= 0;
        green <= 0;
        blue <= 0;
    end
end

/*
 * Encode the pixel data using the method described in the DVI spec
 */
wire [9:0] symbol_red, symbol_green, symbol_blue;
tmds_encoder_dvi encode_red (
    .i_pix_clk(clk_parallel),
    .i_rst(reset_parallel_domain),
    .i_data_in(red),
    .i_ctrl_in(2'b0), // spec requires red control signals be held low
    .i_de(r_data_enable_d2r),
    .o_tmds(symbol_red)
);
tmds_encoder_dvi encode_green (
    .i_pix_clk(clk_parallel),
    .i_rst(reset_parallel_domain),
    .i_data_in(green),
    .i_ctrl_in(2'b0), // spec requires green control signals be held low
    .i_de(r_data_enable_d2r),
    .o_tmds(symbol_green)
);
tmds_encoder_dvi encode_blue (
    .i_pix_clk(clk_parallel),
    .i_rst(reset_parallel_domain),
    .i_data_in(blue),
    .i_ctrl_in({r_vsync_d2r,r_hsync_d2r}), // spec requires blue control signals be tied to hsync+vsync
    .i_de(r_data_enable_d2r),
    .o_tmds(symbol_blue)
);

/*
 * Serialize and buffer the DVI signals
 */
serializer #(
    .OBUFDS_IOSTANDARD("TMDS_33")
) serdes (
    .i_parallel_clk(clk_parallel),
    .i_serial_clk(clk_serial),
    .i_clocks_stable(pll_locked),

    .i_symbol_red(symbol_red),
    .i_symbol_green(symbol_green),
    .i_symbol_blue(symbol_blue),

    .o_tmds_red_p(o_tmds_red_p),
    .o_tmds_red_n(o_tmds_red_n),
    .o_tmds_green_p(o_tmds_green_p),
    .o_tmds_green_n(o_tmds_green_n),
    .o_tmds_blue_p(o_tmds_blue_p),
    .o_tmds_blue_n(o_tmds_blue_n),
    .o_tmds_clk_p(o_tmds_clk_p),
    .o_tmds_clk_n(o_tmds_clk_n)
);

endmodule
`default_nettype wire
