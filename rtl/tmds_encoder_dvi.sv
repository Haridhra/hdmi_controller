`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.04.2026 11:35:21
// Design Name: TMDS 8b/10b Encoder (DVI/HDMI Compliant)
// Module Name: tmds_encoder_dvi
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7
// Tool Versions: Vivado 2022.x or later
// Description: Encodes 8-bit pixel data into 10-bit TMDS symbols per DVI/HDMI
//              specification. Implements two-stage encoding:
//              1. Transition Minimizing Encoding (TME): Selects XOR or XNOR based
//                 on one-count to minimize bit transitions (reduces EMI)
//              2. DC Balancing: Tracks cumulative disparity and inverts output
//                 if imbalance exceeds threshold (±8 bits)
//              Handles control data insertion during blanking intervals.
// Dependencies: None (combinational + sequential logic)
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Generates 10-bit TMDS symbol for 1-bit serialization downstream
// 
/////////////////////////////////////////////////////////////////////////////////
module tmds_encoder_dvi(
    input wire logic i_pix_clk,
    input wire logic i_reset,
    input wire logic [7:0] i_data_in,
    input wire logic [1:0] i_ctrl_in, // spec requires red control signals be held low
    input wire logic i_de,
    output logic [9:0] o_tmds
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
    logic [3:0] num_ones;
    logic use_xnor;
    logic [8:0] q_m;

    always_comb begin : transition_minimizing
        num_ones = count_ones(i_data_in);
        use_xnor = (num_ones > 4'd4) || (num_ones == 4'd4 && i_data_in[0] == 1'b0);
        q_m = {~use_xnor, q_m[6:0] ^ i_data_in[7:1] ^ {7{use_xnor}}, i_data_in[0]};
    end
    

    // DC balancing
    logic [3:0] r_balance_acc;
    logic [3:0] balance, balance_acc_inc, balance_acc_new;
    logic balance_sign_eq, invert_q_m;
    logic [9:0] tmds_data;

    always_comb begin : dc_balancing
        balance = count_ones(q_m[7:0]) - 4'd4;
        balance_sign_eq = (balance[3] == r_balance_acc[3]);
        // If balance is zero, or the accumulated balance is zero, then invert_q_m is the inverse of the 9th bit of q_m.
        // Otherwise, it is determined by whether the sign of the current balance matches the sign of the accumulated balance.
        invert_q_m = (balance==0 || r_balance_acc==0) ? ~q_m[8] : balance_sign_eq;
        // Calculate the new balance accumulator value. If invert_q_m is true, we will be inverting the bits of q_m[7:0], which will flip the sign of the balance, so we subtract the balance increment. Otherwise, we add it.
        balance_acc_inc = balance - ({q_m[8] ^ ~balance_sign_eq} & ~(balance==0 || r_balance_acc==0));
        balance_acc_new = invert_q_m ? r_balance_acc-balance_acc_inc : r_balance_acc+balance_acc_inc;
        tmds_data = {invert_q_m, q_m[8], q_m[7:0] ^ {8{invert_q_m}}};
    end  

    logic [9:0] tmds_code;

    always_comb begin : tmds_ctrl_code
        case (i_ctrl_in)
            2'b00: tmds_code = 10'b1101010100;
            2'b01: tmds_code = 10'b0010101011;
            2'b10: tmds_code = 10'b0101010100;
            2'b11: tmds_code = 10'b1010101011;
            default: tmds_code = 10'b0; // Should never happen
        endcase
    end

    logic [9:0] r_tmds_output;

    always_ff @( posedge i_pix_clk ) begin : tmds_balance_acc
        if (i_reset) begin
            r_tmds_output <= 10'b0;
            r_balance_acc <= 4'b0;
        end else begin
            r_tmds_output <= i_de ? tmds_data : tmds_code;
            r_balance_acc <= i_de ? balance_acc_new : 4'h0;
        end
    end

    assign o_tmds = r_tmds_output;

endmodule
`default_nettype wire