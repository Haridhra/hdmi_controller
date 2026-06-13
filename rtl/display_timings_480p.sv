`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.04.2026 11:34:45
// Design Name: 480p@60Hz Display Timing Generator
// Module Name: display_timings_480p
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7
// Tool Versions: Vivado 2022.x or later
// Description: Generates horizontal and vertical synchronization signals for 640×480@60Hz
//              (DVI/HDMI standard 480p). Maintains independent X and Y pixel counters:
//              - Horizontal: 0-799 pixels (640 active + timing blanking)
//              - Vertical: 0-524 lines (480 active + timing blanking)
//              Outputs hsync/vsync pulses, data enable flag, and current pixel
//              coordinates (x, y) for video rendering pipeline.
// Dependencies: None (combinational + sequential logic)
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Timing parameters coded for 25MHz pixel clock. Sync polarity:negative
// 
/////////////////////////////////////////////////////////////////////////////////
module display_timings_480p #(
    parameter CORDW = 16
) (
    input wire logic i_pix_clk,                      // pixel clock
    input wire logic i_reset,                          // reset
    output logic o_hsync,                       // horizontal sync
    output logic o_vsync,                       // vertical sync
    output logic o_de,                          // data enable (low in blanking intervals)
    // output logic o_frame,                       // high at start of frame
    // output logic o_line,                        // high at start of active line
    output logic [CORDW - 1: 0] o_cord_x,       // horizontal screen position
    output logic [CORDW - 1: 0] o_cord_y        // vertical screen position
);

    logic [CORDW - 1:0] r_cord_x = 0, r_cord_y = 0;

    always @(posedge i_pix_clk) begin
        if (i_reset) begin
            r_cord_x <= 0;
            r_cord_y <= 0;
        end else begin
            r_cord_x <= (r_cord_x == 799) ? 0 : r_cord_x + 1; // Total horizontal pixels is 800 (640 active + 16 front porch + 48 sync pulse + 96 back porch)
            if (r_cord_x == 799) //  Increment vertical coordinate at end of horizontal line
                r_cord_y <= (r_cord_y == 524) ? 0 : r_cord_y + 1; // Total vertical lines is 525 (480 active + 10 front porch + 2 sync pulse + 33 back porch)
        end
    end

    always_comb begin : hdmi_control_signals
        o_hsync = (r_cord_x >= 656 && r_cord_x < 752); // Hsync pulse is 96 pixels wide, starting at pixel 656 (640 + 16 front porch)
        o_vsync = (r_cord_y >= 490 && r_cord_y < 492); // Vsync pulse is 2 lines wide, starting at line 490 (480 + 10 front porch)
        o_de    = (r_cord_x < 640 && r_cord_y < 480); // Active Area of display is 640x480
    end

    assign o_cord_x = r_cord_x;
    assign o_cord_y = r_cord_y;

endmodule
`default_nettype wire