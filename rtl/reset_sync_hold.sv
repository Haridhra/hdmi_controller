`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.04.2026 11:45:45
// Design Name: 
// Module Name: reset_sync_hold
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