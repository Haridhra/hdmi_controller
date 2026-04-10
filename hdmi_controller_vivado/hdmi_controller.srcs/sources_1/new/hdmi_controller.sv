`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 10.04.2026 12:24:41
// Design Name: 
// Module Name: hdmi_controller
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


module hdmi_controller(
    input i_clk,
    input i_reset_n,
    output o_signal
    );

reg r_output_signal;
reg [31:0] r_counter;

always @ (posedge i_clk)
begin
    if (i_reset_n == 1'b0)
    begin
        r_output_signal <= 1'b0;
        r_counter <= 0;
    end
    else
    begin
        r_counter <= r_counter + 1'b1;
        if(r_counter == 100000000)
        begin
            r_output_signal <= ~r_output_signal;
            r_counter <= 0;
        end
    end
end

assign o_signal = r_output_signal;

endmodule
