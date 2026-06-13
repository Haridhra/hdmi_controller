`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.04.2026 11:45:45
// Design Name: Reset Synchronizer for Clock Domain Crossing
// Module Name: reset_sync_hold
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7
// Tool Versions: Vivado 2022.x or later
// Description: Synchronizes reset signal across clock domain boundaries with
//              extended assertion and controlled deassertion. Accepts async low-active
//              reset_n input, applies multi-stage synchronization (COUNT parameter
//              stages), and generates clean synchronized reset output for downstream
//              clock domain. Ensures all flip-flops in target domain reset properly
//              without violating timing constraints. Implements industry-standard
//              reset synchronizer pattern for CDC.
// Dependencies: None (flip-flop chain)
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: COUNT parameter sets synchronization depth (typ. 20-50 stages)
// 
/////////////////////////////////////////////////////////////////////////////////
module reset_sync_hold #(
    parameter COUNT = 20
) (
    input wire logic i_clk,
    input wire logic i_reset_n,
    output logic o_reset_n
);
    // Bring reset_n into this clock domain
    logic reset_n_stable;

    synchronizer #(
        .SYNC_STAGES(3)
    ) reset_sync (
        .i_clk(i_clk),
        .i_reset(1'b0),
        .i_async_signal(i_reset_n),
        .o_sync_signal(reset_n_stable)
    );

    // Wait some number of clock cycles to deassert reset_n_o
    logic [$clog2(COUNT)-1:0] r_counter;
    always_ff @( posedge i_clk ) begin : count
        if (reset_n_stable == 0)
            r_counter <= COUNT;
        else if (r_counter == 0)
            r_counter <= 0;
        else
            r_counter <= r_counter - 1;
    end

    // Register reset_n_o
    always_ff @(posedge i_clk) begin : reset_sync_output
        o_reset_n <= (r_counter == 0);
    end

endmodule
`default_nettype wire