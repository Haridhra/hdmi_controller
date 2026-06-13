`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03.06.2026 17:50:43
// Design Name: 
// Module Name: debouncer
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
module debouncer #(
    parameter DEBOUNCE_TIME_MS = 20,
    parameter CLOCK_FREQ_HZ = 100000000
) (
    input wire logic i_clk,
    input wire logic i_reset,
    input wire logic i_signal_in,
    output logic o_signal_out
    );

    logic button_sync_signal;

    synchronizer button_sync (
        .i_clk(i_clk),
        .i_reset(i_reset),
        .i_async_signal(i_signal_in),
        .o_sync_signal(button_sync_signal)
    );

    localparam integer DEBOUNCE_CYCLES = (DEBOUNCE_TIME_MS * CLOCK_FREQ_HZ) / 1000;
    logic [$clog2(DEBOUNCE_CYCLES)-1:0] debounce_counter;
    logic signal_stable;

    always_ff @(posedge i_clk) begin : debounce_logic
        if (i_reset) begin
            signal_stable <= 0;
            debounce_counter <= 0;
        end else begin
            if (button_sync_signal != signal_stable) begin
                debounce_counter <= debounce_counter + 1;
                if (debounce_counter == DEBOUNCE_CYCLES - 1) begin
                    signal_stable <= button_sync_signal;
                    debounce_counter <= 0;
                end
            end else begin
                debounce_counter <= 0;
            end
        end
    end

    assign o_signal_out = signal_stable;

endmodule
`default_nettype wire