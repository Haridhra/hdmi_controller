`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04.06.2026 00:03:22
// Design Name: 
// Module Name: uart_rx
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


module uart_rx #(
    parameter DATA_WIDTH = 8,
    parameter BAUD_RATE = 115200,
    parameter CLOCK_FREQ_HZ = 100000000
) (
    input i_clk,
    input i_reset,
    input i_rx,
    output [DATA_WIDTH-1:0] o_rx_data_out,
    output o_rx_data_valid,
    output o_rx_frame_error
    );


    /* ----------------- RX Input Synchronization ----------------- */
    logic rx_synced;
    synchronizer rx_input_synchronizer (
        .i_clk(i_clk),
        .i_rst(i_reset),
        .i_async_signal(i_rx),
        .o_sync_signal(rx_synced)
    );

    /* ----------------- RX Falling Edge Detection ----------------- */
    logic rx_falling_edge;
    edge_detector #(
        .EDGE_TYPE("FALLING")
    ) rx_falling_edge_detector (
        .i_clk(i_clk),
        .i_rst(i_reset),
        .i_signal_in(rx_synced),
        .o_edge_detected(rx_falling_edge)
    );

    // Parameters for bit timing
    localparam BAUD_DIV = CLOCK_FREQ_HZ / BAUD_RATE;
    localparam BAUD_HALF = BAUD_DIV / 2;

    // Control signals
    logic [$clog2(BAUD_DIV) - 1 : 0] bit_timing_counter;
    logic baud_tick;
    logic [$clog2(DATA_WIDTH) - 1 : 0] rx_bit_count; // To count the number of bits received
    logic bit_timing_counter_en;
    logic bit_timing_counter_reset;
    logic shift_data_in;
    logic reset_shift_reg;
    logic set_rx_error_flag;
    logic clear_rx_error_flag;
    logic latch_received_data;

    /* ----------------- UART Receiver FSM ----------------- */
    // Define the receiver FSM states
    typedef enum logic [1:0] {
        ST_RX_IDLE,
        ST_RX_START_VERIFY,
        ST_RX_DATA,
        ST_RX_STOP
    } uart_rx_fsm_st_e;

    uart_rx_fsm_st_e rx_fsm_curr_st; // Sequential state register
    uart_rx_fsm_st_e rx_fsm_next_st; // Combinational next state logic

    // Receiver FSM State Update
    always_ff @( posedge i_clk ) begin : rx_fsm_state_update
        if (i_reset) begin
            // Reset receiver state
            rx_fsm_curr_st <= ST_RX_IDLE;
        end else begin
            rx_fsm_curr_st <= rx_fsm_next_st;
        end
    end

    // Receiver FSM Next State Logic and Output Logic

    always_comb begin : rx_fsm_next_state_output_logic

        // Initialise next state to current state (to avoid latches)
        rx_fsm_next_st = rx_fsm_curr_st;

        // Intialize outputs/control signals to default values
        bit_timing_counter_en = 1'b1; // bit timing enabled by default, will be disabled in idle state
        bit_timing_counter_reset = 1'b0; // Default to not resetting counter, will be set in specific states as needed
        shift_data_in = 1'b0; // Default to not shifting data, will be set in data state when it's time to sample the bit
        set_rx_error_flag = 1'b0; // Default to no error, will be set in stop bit state if invalid stop bit is detected
        clear_rx_error_flag = 1'b0; // Default to not clearing error, can be set in idle state to clear any previous errors when starting a new reception
        reset_shift_reg = 1'b0; // Default to not resetting shift register, will be set in idle state to prepare for new reception
        latch_received_data = 1'b0; // Default to not latching data, will be set in stop bit state when valid data has been received


        case (rx_fsm_curr_st)

            ST_RX_IDLE: begin
                // Wait for start bit (rx line goes low)
                if (rx_falling_edge == 1) begin
                    bit_timing_counter_en = 1'b1; // Start bit timing
                    reset_shift_reg = 1'b1; // Clear shift register and bit count at the start of a new reception
                    clear_rx_error_flag = 1'b1; // Clear any previous error flags when a new start bit is detected
                    rx_fsm_next_st = ST_RX_START_VERIFY;
                end else begin
                    bit_timing_counter_en = 1'b0; // Keep counter disabled in idle state
                    rx_fsm_next_st = ST_RX_IDLE;
                end

            end

            ST_RX_START_VERIFY: begin

                // Wait for 0.5 bit time and check if rx line is still low to confirm valid start bit
                if (bit_timing_counter == BAUD_HALF - 1) begin
                    if (rx_synced == 0) begin
                        // Valid start bit detected, reset counter and move to data reception state
                        // Counter is reset so that it starts counting for the first data bit immediately
                        // and we can sample the next bit when full timer expires at the middle of the bit period
                        bit_timing_counter_reset = 1'b1;
                        rx_fsm_next_st = ST_RX_DATA;
                    end else begin
                        // False start bit, return to idle
                        rx_fsm_next_st = ST_RX_IDLE;
                    end
                end

            end

            ST_RX_DATA: begin

                // Sample data bits at the middle of each bit period
                // Counter was reset at the half bit time after start bit verification, so it will reach the full bit time count at the middle of the first/following data bits
                if (baud_tick == 1'b1) begin
                    shift_data_in = 1'b1; // Shift in the current bit to the shift register
                    if (rx_bit_count == DATA_WIDTH - 1) begin
                        // Last data bit has been received, move to stop bit state
                        rx_fsm_next_st = ST_RX_STOP;
                    end else begin
                        // More data bits to receive, stay in data state
                        rx_fsm_next_st = ST_RX_DATA;
                    end
                end

            end

            ST_RX_STOP: begin
                // Wait for one bit period to receive the stop bit
                if (baud_tick == 1'b1) begin
                    if (rx_synced == 1) begin
                        // Valid stop bit received, return to idle state (could add error checking for stop bit here)
                        latch_received_data = 1'b1; // This signal can be used to indicate that valid data has been received and can be latched/output by another process
                    end else begin
                        // Invalid stop bit, set an error flag and return to idle
                        set_rx_error_flag = 1'b1; // This flag can be used to indicate a framing error due to invalid stop bit
                    end
                    // Stop bit received or frame error, return to idle state
                    rx_fsm_next_st = ST_RX_IDLE;
                end else begin
                    rx_fsm_next_st = ST_RX_STOP;
                end

            end

            default: begin

            end
        endcase

    end

    /* ----------------- Bit Timing Counter ----------------- */
    always_ff @( posedge i_clk ) begin : bit_timing_counter_update
        if (i_reset) begin
            baud_tick <= 1'b0;
            bit_timing_counter <= 0;
        end else if (bit_timing_counter_en) begin
            if (bit_timing_counter_reset) begin
                bit_timing_counter <= 0;
                baud_tick <= 1'b0;
            end else begin
                if (bit_timing_counter == BAUD_DIV - 1) begin
                    baud_tick <= 1'b1;
                    bit_timing_counter <= 0;
                end else begin
                    baud_tick <= 1'b0;
                    bit_timing_counter <= bit_timing_counter + 1;
                end
            end
        end else begin
            bit_timing_counter <= 0; // Reset counter when not enabled to avoid stale counts
            baud_tick <= 1'b0;
        end
    end

    /* ----------------- RX Data Shift Register ----------------- */
    logic [DATA_WIDTH-1 : 0] rx_shift_reg;

    always_ff @( posedge i_clk ) begin : rx_shift_register
        if (i_reset) begin
            rx_shift_reg <= 0;
            rx_bit_count <= 0;
        end else if (reset_shift_reg) begin
            rx_shift_reg <= 0;
            rx_bit_count <= 0; // Reset bit count when returning to idle state for next reception
        end else if (shift_data_in) begin
            // Transmitter sends LSB first, so we shift in the new bit at the MSB side and shift the existing bits to the right
            rx_shift_reg <= {rx_synced, rx_shift_reg[DATA_WIDTH - 1 : 1]}; // Shift in the new bit from rx line
            rx_bit_count <= rx_bit_count + 1; // Increment bit count
        end
    end

    /* ----------------- RX Data Output and Valid Signal ----------------- */
    logic [DATA_WIDTH-1 : 0] rx_data_out;
    logic rx_data_valid;

    always_ff @( posedge i_clk ) begin : rx_data_output
        if (i_reset) begin
            rx_data_out <= 0;
            rx_data_valid <= 0;
        end else if (latch_received_data) begin
            rx_data_out <= rx_shift_reg; // Latch the received data to output register when valid data is received
            rx_data_valid <= 1; // Set data valid signal when new data is latched
        end else begin
            rx_data_out <= rx_data_out; // Hold the last received data (could also be set to 0 or some default value if desired)
            rx_data_valid <= 0; // Clear data valid signal when not latching new data
        end
    end

    assign o_rx_data_out = rx_data_out; // Output the received data (could be registered if needed)
    assign o_rx_data_valid = rx_data_valid;

    /* ----------------- RX Error Flag ----------------- */
    logic rx_error_flag;

    always_ff @( posedge i_clk ) begin : rx_frame_error_detector
        if (i_reset) begin
            rx_error_flag <= 0;
        end else begin
            if (set_rx_error_flag) begin
                rx_error_flag <= 1; // Set error flag when an invalid stop bit is detected
            end else if (clear_rx_error_flag) begin
                rx_error_flag <= 0; // Clear error flag at the start of a new reception
            end
        end
    end

    assign o_rx_frame_error = rx_error_flag;

endmodule
