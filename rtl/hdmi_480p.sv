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

// /*
//  * Generate the video stream, which in this case is just a random stream of data from 3 LFSRs
//  */
// localparam COLOR_WIDTH = 8;
// wire [COLOR_WIDTH-1:0] red, green, blue;

// lfsr #(
//     .WIDTH(10),
//     .SEED(10'h3f7)
// ) red_stream (
//     .clk_i(clk_parallel),
//     .rst_i(reset_parallel_domain),
//     .next_i(1'b1),
//     .output_o(red)
// );
// lfsr #(
//     .WIDTH(10),
//     .SEED(10'h010)
// ) green_stream (
//     .clk_i(clk_parallel),
//     .rst_i(reset_parallel_domain),
//     .next_i(1'b1),
//     .output_o(green)
// );
// lfsr #(
//     .WIDTH(10),
//     .SEED(10'h1ae)
// ) blue_stream (
//     .clk_i(clk_parallel),
//     .rst_i(reset_parallel_domain),
//     .next_i(1'b1),
//     .output_o(blue)
// );

localparam COLOR_WIDTH = 8;
reg [COLOR_WIDTH-1:0] red, green, blue;

// always @(posedge clk_parallel) begin
//     if (data_enable) begin
//         red <= x_coordinate[7:0];
//         green <= y_coordinate[7:0];
//         blue <= (x_coordinate[7:0] - y_coordinate[7:0]);
//     end else begin
//         red <= 0;
//         green <= 0;
//         blue <= 0;
//     end
// end

// always @(posedge clk_parallel) begin
//     if (data_enable) begin
//         // H display
//         if (x_coordinate >= 100 && x_coordinate < 140 && y_coordinate >= 80 && y_coordinate < 400) begin
//             red <= 8'hFF; green <= 8'hFF; blue <= 8'hFF; // Left Vertical
//         end else if (x_coordinate >= 500 && x_coordinate < 540 && y_coordinate >= 80 && y_coordinate < 400) begin
//             red <= 8'hFF; green <= 8'hFF; blue <= 8'hFF; // Right Vertical
//         end else if (x_coordinate >= 100 && x_coordinate < 540 && y_coordinate >= 220 && y_coordinate < 260) begin
//             red <= 8'hFF; green <= 8'hFF; blue <= 8'hFF; // Middle Horizontal
//         end else begin
//             red <= 0; green <= 0; blue <= 0; // Blue
//         end
//     end else begin
//         // Outside active video
//         red <= 0;
//         green <= 0;
//         blue <= 0;
//     end
// end

wire [8*16-1:0] FONT_H = 128'h00424242427E42424242420000000000;

wire font_bitmap_set;
assign font_bitmap_set = FONT_H[((15 - y_coordinate[3:0]) << 3) + (7 - x_coordinate[2:0])];

// assign led_logic_clk_o = font_bitmap_set;

always @(posedge clk_parallel) begin
    if (data_enable) begin
        // H display
        red <= font_bitmap_set ? 8'hFF : 8'h00;
        green <= font_bitmap_set ? 8'hFF : 8'h00;
        blue <= font_bitmap_set ? 8'hFF : 8'h00;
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
    .i_de(data_enable),
    .o_tmds(symbol_red)
);
tmds_encoder_dvi encode_green (
    .i_pix_clk(clk_parallel),
    .i_rst(reset_parallel_domain),
    .i_data_in(green),
    .i_ctrl_in(2'b0), // spec requires green control signals be held low
    .i_de(data_enable),
    .o_tmds(symbol_green)
);
tmds_encoder_dvi encode_blue (
    .i_pix_clk(clk_parallel),
    .i_rst(reset_parallel_domain),
    .i_data_in(blue),
    .i_ctrl_in({vsync,hsync}), // spec requires blue control signals be tied to hsync+vsync
    .i_de(data_enable),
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
