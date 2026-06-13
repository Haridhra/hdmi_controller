`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 09.06.2026 00:03:18
// Design Name: Text Buffer Manager with Cursor Control
// Module Name: text_terminal
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7
// Tool Versions: Vivado 2022.x or later
// Description: Manages text buffer (80×30 characters) with automatic cursor control
//              and scrolling. Receives ASCII characters via i_cursor_din with valid
//              strobe. Processes control characters (CR: 0x0D, LF: 0x0A, BS: 0x08)
//              for cursor movement and line scrolling. Maintains cursor position
//              (column 0-79, row 0-29) and generates dual-port RAM write addresses
//              and data for text storage. Supports wraparound scrolling when cursor
//              reaches bottom of display.
// Dependencies: None (memory control only)
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Character RAM must be instantiated externally as blk_mem_gen
// 
/////////////////////////////////////////////////////////////////////////////////
module text_terminal #(
    parameter DATA_WIDTH = 8
) (
    input wire logic i_clk,
    input wire logic i_reset,
    input wire logic [DATA_WIDTH - 1 : 0] i_cursor_din,
    input wire logic i_cursor_din_valid,
    output logic [6:0] o_cursor_col,
    output logic [4:0] o_cursor_row,
    output logic [11:0] o_cursor_addr,
    output logic [11:0] o_text_wr_addr,
    output logic [DATA_WIDTH - 1 : 0] o_text_out,
    output logic o_text_valid
    );

    function automatic [11:0] cursor_to_addr(
    input [4:0] row,
    input [6:0] col
    );
        cursor_to_addr = (row << 6) + (row << 4) + col; // row * 80 + column
    endfunction

    localparam byte ASCII_CR = 8'h0D;
    localparam byte ASCII_LF = 8'h0A;
    localparam byte ASCII_BS = 8'h08;

    always_ff @( posedge i_clk ) begin : cursor_management

        o_text_out <= o_text_out; // default every cycle unless assigned otherwise
        o_text_valid <= 1'b0; // default every cycle unless assigned otherwise

        if (i_reset) begin
            o_cursor_row <= 0;
            o_cursor_col <= 0;
            o_text_wr_addr <= 0;
            o_text_out <= 0;
            o_text_valid <= 1'b0;
        end else if (i_cursor_din_valid) begin
            case (i_cursor_din)

                ASCII_CR: begin // CR
                    o_cursor_col <= 0;

                    // LF
                    if (o_cursor_row < 29) begin
                        o_cursor_row <= o_cursor_row + 1;
                    end else begin
                        o_cursor_row <= 0;
                    end
                end

                ASCII_LF: begin // LF
                    // if (o_cursor_row < 29) begin
                    //     o_cursor_row <= o_cursor_row + 1;
                    // end else begin
                    //     o_cursor_row <= 0;
                    // end
                end

                ASCII_BS: begin // Backspace

                    if (!(o_cursor_col == 0 && o_cursor_row == 0)) begin // If not start of screen space
                        if (o_cursor_col == 0) begin // If column is 0 but row is non zero, move one row up and to the last column
                            o_cursor_row <= o_cursor_row - 1;
                            o_cursor_col <= 79;
                            // Move text write address to prev position
                            o_text_wr_addr <= cursor_to_addr((o_cursor_row - 1), 79);
                        end else begin // If column is non zero, just move to previous column
                            o_cursor_col <= o_cursor_col - 1;
                            o_text_wr_addr <= cursor_to_addr(o_cursor_row, (o_cursor_col - 1)); // Move text write address to prev position

                        end

                        o_text_out <= " "; // Clear character
                        o_text_valid <= 1'b1;
                        
                    end

                end

                default: begin
                    o_text_wr_addr <= o_cursor_addr;
                    o_text_out <= i_cursor_din;
                    o_text_valid <= 1'b1;

                    if (o_cursor_col == 79) begin
                        o_cursor_col <= 0;

                        if (o_cursor_row == 29) begin
                            o_cursor_row <= 0;
                        end else begin
                            o_cursor_row <= o_cursor_row + 1;
                        end
                    end else begin
                        o_cursor_col <= o_cursor_col + 1;
                    end
                end        

            endcase

        end else begin
            o_text_valid <= 1'b0;
        end

    end

    // cursor_addr = (row * 80) + column
    always_comb begin : cursor_address_computation
        o_cursor_addr  = cursor_to_addr(o_cursor_row, o_cursor_col);
    end

endmodule
`default_nettype wire