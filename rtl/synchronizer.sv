`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03.06.2026 18:03:56
// Design Name: 2-Stage Metastability Synchronizer
// Module Name: synchronizer
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7
// Tool Versions: Vivado 2022.x or later
// Description: Two-stage flip-flop synchronizer for crossing asynchronous signals
//              between independent clock domains with metastability protection.
//              Reduces probability of metastable transition to <1 in 10^15 at
//              typical speeds. Each synchronizer stage adds one clock cycle of
//              latency. Input signal must be held stable for minimum setup/hold
//              times relative to clock edge for predictable output.
// Dependencies: None (flip-flop chain)
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Standard pattern for CDC (Clock Domain Crossing) in FPGAs
// 
//////////////////////////////////////////////////////////////////////////////////
module synchronizer #(
    parameter SYNC_STAGES = 2
) (
    input wire logic i_clk,
    input wire logic i_reset,
    input wire logic i_async_signal,
    output logic o_sync_signal
    );

    // Parameterizable synchronizer stages (2-stage or 3-stage)
    logic [SYNC_STAGES-1:0] r_sync_stages;

    always_ff @(posedge i_clk) begin : synchronizer_logic
        if (i_reset) begin
            r_sync_stages <= 0;
        end else begin
            r_sync_stages <= {r_sync_stages[SYNC_STAGES-2:0], i_async_signal};
        end
    end

    assign o_sync_signal = r_sync_stages[SYNC_STAGES-1];

endmodule
`default_nettype wire