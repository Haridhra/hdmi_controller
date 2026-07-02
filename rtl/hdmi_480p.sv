`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.04.2026 23:19:27
// Design Name: HDMI 480p Text Terminal Controller
// Module Name: hdmi_480p
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Arty A7-35T (xc7a35ticsg324-1L)
// Tool Versions: Vivado 2022.x or later
// Description: Top-level module integrating the complete HDMI terminal design.
//              Generates three clock domains (logic: 100MHz, pixel/parallel: 25MHz,
//              serial: 125MHz DDR for 250 Mbps per TMDS lane) using a PLL. Manages
//              reset synchronization across domains, instantiates UART interface for
//              text input, coordinates display timing with text rendering pipeline, and
//              produces DVI-compliant 480p60 TMDS outputs.
//              Includes LED indicators for clock domain health monitoring and UART loopback
//              capability for testing.
// Dependencies: uart, display_timings_480p, text_terminal, tmds_encoder_dvi, serializer,
//              synchronizer, debouncer, edge_detector, reset_synchronizer, clk_wiz_0 (PLL IP),
//              font ROM, text buffer RAM
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Complete documentation in README.md
// 
/////////////////////////////////////////////////////////////////////////////////
module hdmi_480p #(
    parameter DATA_WIDTH = 8,
    parameter BAUD_RATE = 115200,
    parameter CLOCK_FREQ_HZ = 100000000
) (
    input wire logic i_clk, 
    input wire logic i_reset_n,

    input wire logic i_lpbk_en, 
    input wire logic i_rx,

    output logic o_tx,
    // output logic [DATA_WIDTH - 1 : 0] o_rx_data_out,
    // output logic o_rx_data_valid,

    output logic o_reset_led,

    output logic o_led_logic_clk,
    output logic o_led_serial_clk,
    output logic o_led_parallel_clk,

    output logic o_tmds_red_p,
    output logic o_tmds_red_n,
    output logic o_tmds_green_p,
    output logic o_tmds_green_n,
    output logic o_tmds_blue_p,
    output logic o_tmds_blue_n,
    output logic o_tmds_clk_p,
    output logic o_tmds_clk_n
);

    // synchronize reset_i to the input oscillator domain
    logic reset_i_sync; // Active high reset - synchronized output of inverted i_reset_n (Active low input port reset)
    synchronizer reset_sync (
        .i_clk(i_clk),
        .i_reset(1'b0),
        .i_async_signal(~i_reset_n),
        .o_sync_signal(reset_i_sync)
    );

    // Begin with a reset. This signal is only valid in the input oscillator (clk_i) domain.
    localparam RESET_TIME = 100;
    logic [$clog2(100)-1:0] r_time_to_reset_done = RESET_TIME;
    always_ff @(posedge i_clk) begin : reset_counter
        if (reset_i_sync)
            r_time_to_reset_done <= RESET_TIME;
        else if (r_time_to_reset_done == 0)
            r_time_to_reset_done <= 0;
        else
            r_time_to_reset_done <= r_time_to_reset_done - 1;
    end
    logic reset_input_oscillator_domain = r_time_to_reset_done != 0;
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
    logic clk_logic, clk_parallel, clk_serial, pll_locked;

    clk_wiz_0 clk_gen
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
    * synchronize the pll_locked signal to the logic clock domain and the parallel (pixel) clock domain
    */
    logic reset_logic_domain_n;
    reset_sync_hold #(
        .COUNT(50)
    ) logic_reset_synchronizer (
        .i_clk(clk_logic),
        .i_reset_n(pll_locked),
        .o_reset_n(reset_logic_domain_n)
    );
    logic reset_logic_domain = ~reset_logic_domain_n;

    logic reset_parallel_domain_n;
    reset_sync_hold #(
        .COUNT(50)
    ) parallel_reset_synchronizer (
        .i_clk(clk_parallel),
        .i_reset_n(pll_locked),
        .o_reset_n(reset_parallel_domain_n)
    );
    logic reset_parallel_domain = ~reset_parallel_domain_n;

    /*
    * For each clock, flash an LED at a rate proportional to the clock frequency
    */
    logic [24:0]
        r_counter_logic_clk    = 0,
        r_counter_parallel_clk = 0,
        r_counter_serial_clk   = 0;

    always_ff @(posedge clk_logic) begin : clk_logic_counter
        r_counter_logic_clk <= r_counter_logic_clk + 1;
    end
    always_ff @(posedge clk_parallel) begin : clk_parallel_counter
        r_counter_parallel_clk <= r_counter_parallel_clk + 1;
    end
    always_ff @(posedge clk_serial) begin : clk_serial_counter
        r_counter_serial_clk <= r_counter_serial_clk + 1;
    end
    assign o_led_logic_clk    = r_counter_logic_clk[24];
    assign o_led_parallel_clk = r_counter_parallel_clk[24];
    assign o_led_serial_clk   = r_counter_serial_clk[24];

    // Handle Loopback enable - synchronize and debounce
    logic lpbk_en_stable;
    debouncer #(
        .DEBOUNCE_TIME_MS(20),
        .CLOCK_FREQ_HZ(CLOCK_FREQ_HZ)
    ) lpbk_debounce (
        .i_clk(clk_logic),
        .i_reset(reset_logic_domain),
        .i_signal_in(i_lpbk_en),
        .o_signal_out(lpbk_en_stable)
    );

    // Instantiate UART
    logic [DATA_WIDTH - 1 : 0] uart_rx_data;
    logic uart_rx_valid;

    uart #(
        .DATA_WIDTH(DATA_WIDTH),
        .BAUD_RATE(BAUD_RATE),
        .CLOCK_FREQ_HZ(CLOCK_FREQ_HZ)
    ) uart_inst (
        .i_clk(clk_logic),
        .i_reset(reset_logic_domain),
        .i_lpbk_en(lpbk_en_stable),
        .i_tx_data_in(8'h00),
        .i_tx_data_valid(1'b0),
        .i_rx(i_rx),
        .o_tx(o_tx),
        .o_rx_data_out(uart_rx_data),
        .o_rx_data_valid(uart_rx_valid),
        .o_rx_frame_error()
    );

    // assign o_rx_data_out = uart_rx_data;
    // assign o_rx_data_valid = uart_rx_valid;

    /*
    * Generate the horizontal and vertical sync timings
    */
    localparam COORD_WIDTH = 16;
    logic [COORD_WIDTH-1:0] x_coordinate, y_coordinate;
    logic hsync, vsync, data_enable;
    // logic frame, line;
    display_timings_480p #(
        .CORDW(COORD_WIDTH)
    ) display_timings (
        .i_pix_clk(clk_parallel),   // pixel clock
        .i_reset(reset_parallel_domain), // reset
        .o_hsync(hsync),    // horizontal sync
        .o_vsync(vsync),    // vertical sync
        .o_de(data_enable),       // data enable (low in blanking intervals)
        // .o_frame(frame),    // high at start of frame
        // .o_line(line),     // high at start of active line
        .o_cord_x(x_coordinate),       // horizontal screen position
        .o_cord_y(y_coordinate)        // vertical screen position
    );

    // Text Rendering Pipeline
    // Cycle N - Compute column and row position, and derive the video_rd_addr (text buffer read address)
    // Cycle N + 1 - text_buf output is valid, ascii read from text buffer is applied as address to font_rom
    // Cycle N + 2 - font_rom glyph row output is valid
    // Cycle N + 3 - glyph bits are used

    logic [6:0] column = x_coordinate >> 3;
    logic [4:0] row = y_coordinate >> 4;

    logic [COORD_WIDTH - 1:0] r_x_coordinate_d1r, r_x_coordinate_d2r, r_x_coordinate_d3r, r_y_coordinate_d1r, r_y_coordinate_d2r;
    // logic [COORD_WIDTH - 1:0] r_y_coordinate_d3r;
    logic r_data_enable_d1r, r_data_enable_d2r, r_data_enable_d3r;
    logic r_hsync_d1r, r_hsync_d2r, r_hsync_d3r, r_vsync_d1r, r_vsync_d2r, r_vsync_d3r;
    logic [6:0] r_column_d1r, r_column_d2r, r_column_d3r;
    logic [4:0] r_row_d1r, r_row_d2r, r_row_d3r;

    always_ff @(posedge clk_parallel) begin : delay_signals
        if (reset_parallel_domain) begin
            r_x_coordinate_d1r <= 0;
            r_x_coordinate_d2r <= 0;
            r_x_coordinate_d3r <= 0;
            r_y_coordinate_d1r <= 0;
            r_y_coordinate_d2r <= 0;
            // r_y_coordinate_d3r <= 0;
            r_data_enable_d1r <= 0;
            r_data_enable_d2r <= 0;
            r_data_enable_d3r <= 0;
            r_hsync_d1r <= 0;
            r_hsync_d2r <= 0;
            r_hsync_d3r <= 0;
            r_vsync_d1r <= 0;
            r_vsync_d2r <= 0;
            r_vsync_d3r <= 0;
            r_column_d1r <= 0;
            r_column_d2r <= 0;
            r_column_d3r <= 0;
            r_row_d1r <= 0;
            r_row_d2r <= 0;
            r_row_d3r <= 0;
        end
        else begin
            r_x_coordinate_d1r <= x_coordinate;
            r_x_coordinate_d2r <= r_x_coordinate_d1r;
            r_x_coordinate_d3r <= r_x_coordinate_d2r;
            r_y_coordinate_d1r <= y_coordinate;
            r_y_coordinate_d2r <= r_y_coordinate_d1r;
            // r_y_coordinate_d3r <= r_y_coordinate_d2r;
            r_data_enable_d1r <= data_enable;
            r_data_enable_d2r <= r_data_enable_d1r;
            r_data_enable_d3r <= r_data_enable_d2r;
            r_hsync_d1r <= hsync;
            r_hsync_d2r <= r_hsync_d1r;
            r_hsync_d3r <= r_hsync_d2r;
            r_vsync_d1r <= vsync;
            r_vsync_d2r <= r_vsync_d1r;
            r_vsync_d3r <= r_vsync_d2r;
            r_column_d1r <= column;
            r_column_d2r <= r_column_d1r;
            r_column_d3r <= r_column_d2r;
            r_row_d1r <= row;
            r_row_d2r <= r_row_d1r;
            r_row_d3r <= r_row_d2r;
        end
    end

    // UART RX Data FIFO
    logic fifo_empty, fifo_full;
    logic fifo_rd_en, fifo_wr_en;

    assign fifo_rd_en = !fifo_empty;
    assign fifo_wr_en = uart_rx_valid && (!fifo_full);

    logic [DATA_WIDTH-1:0] fifo_data_out;
    logic fifo_data_valid;

    fifo #(
        .DATA_WIDTH(8),
        .DEPTH(8)
    ) uart_rx_fifo (
        .i_wr_reset(reset_logic_domain),
        .i_wr_clk(clk_logic),
        .i_wr_en(fifo_wr_en),
        .i_wr_din(uart_rx_data),
        .i_rd_reset(reset_parallel_domain),
        .i_rd_clk(clk_parallel),
        .i_rd_en(fifo_rd_en),
        .o_rd_dout(fifo_data_out),
        .o_rd_valid(fifo_data_valid),
        .o_rd_ptr(),
        .o_wr_ptr(),
        .o_full(fifo_full),
        .o_empty(fifo_empty)
    );

    logic [11:0] video_rd_addr = (row << 6) + (row << 4) + column;
    logic [11:0] text_buf_wr_addr, cursor_position_addr;
    logic [DATA_WIDTH - 1 : 0] text_buf_wr_data, text_buf_out;
    logic text_buf_we;
    logic [6:0] cursor_col;
    logic [4:0] cursor_row;

    text_terminal #(
        .DATA_WIDTH(8)
    ) text_terminal_inst (
        .i_clk(clk_parallel),
        .i_reset(reset_parallel_domain),
        .i_cursor_din(fifo_data_out),
        .i_cursor_din_valid(fifo_data_valid),
        .o_cursor_col(cursor_col),
        .o_cursor_row(cursor_row),
        .o_cursor_addr(cursor_position_addr),
        .o_text_wr_addr(text_buf_wr_addr),
        .o_text_out(text_buf_wr_data),
        .o_text_valid(text_buf_we)
    );

    text_buf_bram text_buf (
        .clka(clk_parallel),    // input wire clka
        .ena(text_buf_we),      // input wire ena
        .wea(text_buf_we),      // input wire [0 : 0] wea
        .addra(text_buf_wr_addr),  // input wire [11 : 0] addra
        .dina(text_buf_wr_data),    // input wire [7 : 0] dina
        .clkb(clk_parallel),    // input wire clkb
        .enb(~reset_parallel_domain),      // input wire enb
        .addrb(video_rd_addr),  // input wire [11 : 0] addrb
        .doutb(text_buf_out)  // output wire [7 : 0] doutb
    );

    logic [7:0] r_ascii_code;

    always_ff @(posedge clk_parallel) begin : get_ascii_from_text_buf
        if (reset_parallel_domain)
            r_ascii_code <= " "; // ASCII code for space character
        else if (r_column_d1r < 80 && r_row_d1r < 30)
            r_ascii_code <= text_buf_out;
        else
            r_ascii_code <= " "; // ASCII code for space character
    end

    logic [7:0] glyph_bits;

    font_glyph_rom font_rom (
        .clka(clk_parallel),    // input wire clka
        .ena(~reset_parallel_domain),      // input wire ena
        .addra({r_ascii_code, r_y_coordinate_d2r[3:0]}),  // input wire [11 : 0] addra
        .douta(glyph_bits)  // output wire [7 : 0] douta
    );

    localparam COLOR_WIDTH = 8;
    logic [COLOR_WIDTH-1:0] r_red, r_green, r_blue;

    logic cursor_active = (r_column_d3r == cursor_col) && (r_row_d3r == cursor_row);
    logic font_bitmap_set = cursor_active ? ~glyph_bits[7 - r_x_coordinate_d3r[2:0]] : 
                                           glyph_bits[7 - r_x_coordinate_d3r[2:0]]; // x_coordinate[2:0] gives the pixel's horizontal position within the character cell, which we use to index into the glyph bits
    

    always_ff @(posedge clk_parallel) begin : drive_rgb_for_pixel
        if (r_data_enable_d3r) begin
            r_red <= (font_bitmap_set) ? 8'd0 : 8'h00;
            r_green <= (font_bitmap_set) ? 8'd255 : 8'h00;
            r_blue <= (font_bitmap_set) ? 8'd65 : 8'h00;
        end else begin
            // Outside active video
            r_red <= 0;
            r_green <= 0;
            r_blue <= 0;
        end
    end

    /*
    * Encode the pixel data using the method described in the DVI spec
    */
    logic [9:0] symbol_red, symbol_green, symbol_blue;
    tmds_encoder_dvi encode_red (
        .i_pix_clk(clk_parallel),
        .i_reset(reset_parallel_domain),
        .i_data_in(r_red),
        .i_ctrl_in(2'b0), // spec requires red control signals be held low
        .i_de(r_data_enable_d3r),
        .o_tmds(symbol_red)
    );
    tmds_encoder_dvi encode_green (
        .i_pix_clk(clk_parallel),
        .i_reset(reset_parallel_domain),
        .i_data_in(r_green),
        .i_ctrl_in(2'b0), // spec requires green control signals be held low
        .i_de(r_data_enable_d3r),
        .o_tmds(symbol_green)
    );
    tmds_encoder_dvi encode_blue (
        .i_pix_clk(clk_parallel),
        .i_reset(reset_parallel_domain),
        .i_data_in(r_blue),
        .i_ctrl_in({r_vsync_d3r,r_hsync_d3r}), // spec requires blue control signals be tied to hsync+vsync
        .i_de(r_data_enable_d3r),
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