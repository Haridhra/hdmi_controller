`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03.06.2026 18:03:56
// Design Name: 
// Module Name: synchronizer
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