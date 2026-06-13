`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03.06.2026 18:10:38
// Design Name: Rising/Falling/Both Edge Detector
// Module Name: edge_detector
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7
// Tool Versions: Vivado 2022.x or later
// Description: Detects rising, falling, or both types of transitions on input signal.
//              Uses one-cycle delay to detect change: strobes output for exactly
//              one clock cycle when transition detected. Three modes selectable via
//              EDGE_TYPE parameter: "RISING" (low→high), "FALLING" (high→low),
//              "BOTH" (either direction). Output is asserted only for single cycle
//              on detected edge, useful for triggering state machines.
// Dependencies: None (flip-flop + XOR logic)
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Essential for synchronous edge-triggered logic in FPGAs
// 
/////////////////////////////////////////////////////////////////////////////////
module edge_detector #(
    parameter EDGE_TYPE = "RISING" // Options: "RISING", "FALLING", "BOTH"
)(
    input wire logic i_clk,
    input wire logic i_reset,
    input wire logic i_signal_in,
    output logic o_edge_detected
    );

    logic r_signal_in_d1r;

    always_ff @( posedge i_clk ) begin : delay_input_signal
        if (i_reset) begin
            r_signal_in_d1r <= 0;
        end else begin
            r_signal_in_d1r <= i_signal_in;
        end
    end

    generate
        if (EDGE_TYPE == "RISING") begin
            assign o_edge_detected = i_signal_in & ~r_signal_in_d1r;
        end else if (EDGE_TYPE == "FALLING") begin
            assign o_edge_detected = ~i_signal_in & r_signal_in_d1r;
        end else if (EDGE_TYPE == "BOTH") begin
            assign o_edge_detected = i_signal_in ^ r_signal_in_d1r;
        end else begin
            initial begin
                $error("Invalid EDGE_TYPE parameter value. Use 'RISING', 'FALLING', or 'BOTH'.");
            end
        end
    endgenerate

endmodule
`default_nettype wire