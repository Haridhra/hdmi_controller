`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03.06.2026 12:48:01
// Design Name: UART Receiver/Transmitter Interface
// Module Name: uart
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7
// Tool Versions: Vivado 2022.x or later
// Description: Wrapper module combining UART receiver and transmitter with integrated
//              loopback mode for testing. Receives serial ASCII data at 115,200 baud
//              and outputs received characters to downstream text processing. Supports
//              full-duplex operation with configurable baud rate and clock frequency.
//              Loopback mode routes RX output directly to TX input for self-test.
// Dependencies: uart_rx, uart_tx
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Configurable parameters for DATA_WIDTH, BAUD_RATE, CLOCK_FREQ_HZ
// 
/////////////////////////////////////////////////////////////////////////////////
module uart #(
    parameter DATA_WIDTH = 8,
    parameter BAUD_RATE = 115200,
    parameter CLOCK_FREQ_HZ = 100000000
) (
    input wire logic i_clk,
    input wire logic i_reset,
    input wire logic i_lpbk_en,
    input wire logic [DATA_WIDTH - 1 : 0] i_tx_data_in,
    input wire logic i_tx_data_valid,
    input wire logic i_rx,
    output logic o_tx,
    output logic [DATA_WIDTH - 1 : 0] o_rx_data_out,
    output logic o_rx_data_valid,
    output logic o_rx_frame_error
    );

    logic [DATA_WIDTH - 1 : 0] rx_data_out;
    logic rx_data_valid;

    // Instantiate UART RX module
    uart_rx #(
        .DATA_WIDTH(DATA_WIDTH),
        .CLOCK_FREQ_HZ(CLOCK_FREQ_HZ),
        .BAUD_RATE(BAUD_RATE)
    ) uart_receiver (
        .i_clk(i_clk),
        .i_reset(i_reset),
        .i_rx(i_rx),
        .o_rx_data_out(rx_data_out), // Unconnected, can be used to output received data if needed
        .o_rx_data_valid(rx_data_valid),
        .o_rx_frame_error(o_rx_frame_error)
    );

    assign o_rx_data_out = rx_data_out;
    assign o_rx_data_valid = rx_data_valid;

    // Instantiate UART TX module
    logic [DATA_WIDTH - 1 : 0] tx_data_in = (i_lpbk_en ? rx_data_out : i_tx_data_in);
    logic tx_data_valid = (i_lpbk_en ? rx_data_valid : i_tx_data_valid);

    uart_tx #(
        .DATA_WIDTH(DATA_WIDTH),
        .CLOCK_FREQ_HZ(CLOCK_FREQ_HZ),
        .BAUD_RATE(BAUD_RATE)
    ) uart_transmitter (
        .i_clk(i_clk),
        .i_reset(i_reset),
        .i_tx_data_in_valid(tx_data_valid),
        .i_tx_data_in(tx_data_in),
        .o_tx(o_tx),
        .o_tx_busy() // Unconnected, can be used for flow control if needed
    );

endmodule
`default_nettype wire