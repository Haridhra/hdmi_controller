`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.04.2026 11:35:21
// Design Name: 
// Module Name: tmds_encoder_dvi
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

module tmds_encoder_dvi(
    input i_pix_clk,
    input i_rst,
    input [7:0] i_data_in,
    input [1:0] i_ctrl_in, // spec requires red control signals be held low
    input i_de,
    output reg [9:0] o_tmds
    );

    // All variables within function are treated as automatic (non-static, i.e each call gets its own copy of the variable)
    function automatic [3:0] count_ones(input [7:0] data);
        automatic int count = 0;
        for (int i = 0; i < 8; i = i + 1) begin
            count = count + data[i];
        end
        return count;
    endfunction

    // Transition minimizing encoding
    wire [3:0] num_ones = count_ones(i_data_in);
    wire use_xnor = (num_ones > 4'd4) || (num_ones == 4'd4 && i_data_in[0] == 1'b0);
    wire [8:0] q_m = {~use_xnor, q_m[6:0] ^ i_data_in[7:1] ^ {7{use_xnor}}, i_data_in[0]};

    // DC balancing
    reg [3:0] r_balance_acc;

    wire [3:0] balance = count_ones(q_m[7:0]) - 4'd4;
    wire balance_sign_eq = (balance[3] == r_balance_acc[3]);
    // If balance is zero, or the accumulated balance is zero, then invert_q_m is the inverse of the 9th bit of q_m.
    // Otherwise, it is determined by whether the sign of the current balance matches the sign of the accumulated balance.
    wire invert_q_m = (balance==0 || r_balance_acc==0) ? ~q_m[8] : balance_sign_eq;
    // Calculate the new balance accumulator value. If invert_q_m is true, we will be inverting the bits of q_m[7:0], which will flip the sign of the balance, so we subtract the balance increment. Otherwise, we add it.
    wire [3:0] balance_acc_inc = balance - ({q_m[8] ^ ~balance_sign_eq} & ~(balance==0 || r_balance_acc==0));
    wire [3:0] balance_acc_new = invert_q_m ? r_balance_acc-balance_acc_inc : r_balance_acc+balance_acc_inc;
    wire [9:0] tmds_data = {invert_q_m, q_m[8], q_m[7:0] ^ {8{invert_q_m}}};

    reg [9:0] tmds_code;

    always @(*) begin
        case (i_ctrl_in)
            2'b00: tmds_code = 10'b1101010100;
            2'b01: tmds_code = 10'b0010101011;
            2'b10: tmds_code = 10'b0101010100;
            2'b11: tmds_code = 10'b1010101011;
            default: tmds_code = 10'b0; // Should never happen
        endcase
    end

    always @(posedge i_pix_clk) begin
        if (i_rst) begin
            o_tmds <= 10'b0;
            r_balance_acc <= 4'b0;
        end else begin
            o_tmds <= i_de ? tmds_data : tmds_code;
            r_balance_acc <= i_de ? balance_acc_new : 4'h0;
        end
    end

endmodule
