`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03.06.2026 21:52:28
// Design Name: UART Transmitter with Baud Rate Generator
// Module Name: uart_tx
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7
// Tool Versions: Vivado 2022.x or later
// Description: Synchronous serial transmitter implementing standard UART protocol.
//              Encodes parallel data into serial format with configurable baud rate.
//              State machine includes IDLE, START, DATA (8 iterations), and STOP states.
//              Internal baud rate generator creates timing ticks for bit transmission.
//              Transmits LSB first. Output held high (idle state) except during active
//              transmission. Provides tx_busy flag for flow control.
// Dependencies: None (internal design)
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Fully configurable DATA_WIDTH, BAUD_RATE, and CLOCK_FREQ_HZ
// 
/////////////////////////////////////////////////////////////////////////////////
module uart_tx #(
    parameter DATA_WIDTH = 8,
    parameter CLOCK_FREQ_HZ = 100000000,
    parameter BAUD_RATE = 115200
)(
    input wire logic i_clk,
    input wire logic i_reset,
    input wire logic i_tx_data_in_valid,
    input wire logic [DATA_WIDTH - 1 : 0] i_tx_data_in,
    output logic o_tx,
    output logic o_tx_busy
    );

    // Control signals
    logic baud_enable;

    logic r_baud_tick;
    logic [DATA_WIDTH - 1 : 0] r_tx_shift_reg;
    logic [$clog2(DATA_WIDTH) - 1 : 0] r_tx_bit_count;

    /* ----------------- UART Transmitter FSM ----------------- */
    // Define the transmitter FSM states
    typedef enum logic [1:0] {
        TX_IDLE,
        TX_START,
        TX_DATA,
        TX_STOP
    } uart_tx_fsm_st_e;

    uart_tx_fsm_st_e r_tx_fsm_curr_st; // Sequential state register
    uart_tx_fsm_st_e tx_fsm_next_st; // Combinational next state logic
    
    // Transmitter FSM State Update
    always_ff @( posedge i_clk ) begin : tx_fsm_state_update
        if (i_reset) begin
            // Reset transmitter state
            r_tx_fsm_curr_st <= TX_IDLE;
        end else begin
            r_tx_fsm_curr_st <= tx_fsm_next_st;
        end
    end

    // Transmitter FSM Next State Logic and Output Logic
    logic tx_busy;
    logic load_shift_reg, shift_data_out;
    logic tx_out_bit;

    always_comb begin : tx_fsm_next_state_output_logic

        // Initalise next state to current state
        tx_fsm_next_st = r_tx_fsm_curr_st;

        // Intialise outputs/control signals to default values
        tx_busy = 1'b1; // Assume busy by default, will be deasserted only in idle state
        load_shift_reg = 1'b0;
        shift_data_out = 1'b0;
        baud_enable = 1'b0;
        tx_out_bit = 1'b1; // Idle state, line is high

        // Define next state logic based on current state and inputs
        case (r_tx_fsm_curr_st)

            TX_IDLE: begin
                
                tx_busy = 1'b0; // Not busy in idle state
                tx_out_bit = 1'b1; // Idle state, line is high

                if (i_tx_data_in_valid) begin
                    load_shift_reg = 1'b1;
                    tx_fsm_next_st = TX_START;
                end else begin
                    tx_fsm_next_st = TX_IDLE;
                end

            end

            TX_START: begin

                baud_enable = 1'b1;
                tx_out_bit = 1'b0; // Start bit

                if (r_baud_tick) begin
                    tx_fsm_next_st = TX_DATA;
                end else begin
                    tx_fsm_next_st = TX_START;
                end

            end

            TX_DATA: begin

                tx_out_bit = r_tx_shift_reg[0]; // LSB first
                baud_enable = 1'b1;

                if (r_baud_tick) begin
                    shift_data_out = 1'b1;

                    if (r_tx_bit_count == DATA_WIDTH - 1) begin
                        tx_fsm_next_st = TX_STOP;
                    end else begin
                        tx_fsm_next_st = TX_DATA;
                    end
                end else begin
                    tx_fsm_next_st = TX_DATA;
                end

            end

            TX_STOP: begin

                tx_out_bit = 1'b1; // Stop bit
                baud_enable = 1'b1;

                if (r_baud_tick) begin
                    tx_fsm_next_st = TX_IDLE;
                end

            end

            default: begin
                tx_fsm_next_st = TX_IDLE;
            end
        endcase
    end

    assign o_tx = tx_out_bit;
    assign o_tx_busy = tx_busy;

    /* ----------------- Baud Rate Generator ----------------- */
    localparam BAUD_DIV = CLOCK_FREQ_HZ / BAUD_RATE;

    logic [$clog2(BAUD_DIV)-1 : 0] baud_counter = 0;

    always_ff @(posedge i_clk) begin : baud_rate_generator
        if (i_reset) begin
            baud_counter <= 0;
            r_baud_tick <= 0;
        end else begin
            if (baud_enable == 1'b1) begin
                if (baud_counter == BAUD_DIV - 1) begin
                    baud_counter <= 0;
                    r_baud_tick <= 1;
                end else begin
                    baud_counter <= baud_counter + 1;
                    r_baud_tick <= 0;
                end
            end else begin
                baud_counter <= 0;
                r_baud_tick <= 0;
            end
        end
    end

     /* ----------------- TX Data Shift Register ----------------- */
    always_ff @( posedge i_clk ) begin : tx_shift_register
        if (i_reset) begin
            r_tx_shift_reg <= 0;
            r_tx_bit_count <= 0;
        end else if (load_shift_reg) begin
            r_tx_shift_reg <= i_tx_data_in;
            r_tx_bit_count <= 0;
        end else if (shift_data_out && r_baud_tick) begin
            r_tx_shift_reg <= {1'b0, r_tx_shift_reg[DATA_WIDTH - 1 : 1]};
            r_tx_bit_count <= r_tx_bit_count + 1;
        end
    end

endmodule
`default_nettype wire