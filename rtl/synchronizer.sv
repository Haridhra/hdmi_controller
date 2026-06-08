`timescale 1ns / 1ps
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


module synchronizer(
    input logic i_clk,
    input logic i_rst,
    input logic i_async_signal,
    output logic o_sync_signal
    );

    // Two-stage synchronizer
    logic r_sync_stage1, r_sync_stage2;

    always_ff @(posedge i_clk) begin : synchronizer_logic
        if (i_rst) begin
            r_sync_stage1 <= 0;
            r_sync_stage2 <= 0;
        end else begin
            r_sync_stage1 <= i_async_signal;
            r_sync_stage2 <= r_sync_stage1;
        end
    end

    assign o_sync_signal = r_sync_stage2;

endmodule
