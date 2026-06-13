`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 10.06.2026 23:44:59
// Design Name: Asynchronous Dual-Clock FIFO with Gray-Code CDC
// Module Name: fifo
// Project Name: HDMI Text Terminal
// Target Devices: Xilinx Artix-7 (Block RAM)
// Tool Versions: Vivado 2022.x or later
// Description: Asynchronous FIFO for safe data transfer between independent
//              clock domains. Implements gray-code synchronization on read/write
//              pointers to prevent metastability issues during domain crossing.
//              Single-port memory with independent read and write ports operating
//              in separate clock domains. Uses 2-stage synchronizer chains for
//              gray-coded pointers. Configurable depth (default 8 entries) and
//              data width. Provides empty/full/valid flags.
// Dependencies: None (internal design with Block RAM)
// Revision: 0.02 - Cleaned to SystemVerilog best practices
// Additional Comments: Gray-code prevents data corruption during CDC transitions
// 
/////////////////////////////////////////////////////////////////////////////////
module fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH = 8
) (
    input wire logic i_wr_reset,
    input wire logic i_wr_clk,
    input wire logic i_wr_en,
    input wire logic [DATA_WIDTH - 1 : 0] i_wr_din,
    input wire logic i_rd_reset,
    input wire logic i_rd_clk,
    input wire logic i_rd_en,
    output logic [DATA_WIDTH - 1 : 0] o_rd_dout,
    output logic o_rd_valid,
    output logic [$clog2(DEPTH) : 0] o_rd_ptr,
    output logic [$clog2(DEPTH) : 0] o_wr_ptr,
    output logic o_full,
    output logic o_empty
    );

    localparam ADDR_WIDTH = $clog2(DEPTH);

    logic [ADDR_WIDTH : 0] r_rd_ptr, r_rd_ptr_gray, r_wr_ptr, r_wr_ptr_gray;
    logic [ADDR_WIDTH : 0] rd_ptr_next, rd_ptr_next_gray, wr_ptr_next, wr_ptr_next_gray;

    logic [ADDR_WIDTH:0] r_wr_ptr_gray_rd_clk_sync1, r_wr_ptr_gray_rd_clk_sync2;
    logic [ADDR_WIDTH:0] r_rd_ptr_gray_wr_clk_sync1, r_rd_ptr_gray_wr_clk_sync2;

    logic [ADDR_WIDTH - 1 : 0] rd_addr, wr_addr;

    logic r_full, r_empty;
    logic full_next, empty_next;

    logic rd_fire, wr_fire;

    // Read pointer
    always_ff @( posedge i_rd_clk or posedge i_rd_reset ) begin : rd_ptr_empty_state_update
        if (i_rd_reset) begin
            r_rd_ptr <= 0;
            r_rd_ptr_gray <= 0;
            r_empty <= 1;
        end else begin
            r_rd_ptr <= rd_ptr_next;
            r_rd_ptr_gray <= rd_ptr_next_gray;
            r_empty <= empty_next;
        end
    end

    assign o_rd_ptr = r_rd_ptr;
    assign o_empty = r_empty;

    always_comb begin : rd_fire_logic
        rd_fire = i_rd_en && (!r_empty);
    end

    always_comb begin : rd_ptr_next_state_output_logic
        rd_ptr_next = r_rd_ptr + rd_fire;
        rd_ptr_next_gray = rd_ptr_next ^ (rd_ptr_next >> 1);
    end

    // Compute empty_next flag
    always_comb begin : empty_next_output_logic
        empty_next = (rd_ptr_next_gray == r_wr_ptr_gray_rd_clk_sync2);
    end

    // Sync the r_rd_ptr_gray to write clk domain to use while computing full_next in write clk domain
    always_ff @( posedge i_wr_clk or posedge i_wr_reset ) begin : rd_ptr_gray_synchronizer
        if (i_wr_reset) begin
            r_rd_ptr_gray_wr_clk_sync1 <= 0;
            r_rd_ptr_gray_wr_clk_sync2 <= 0;
        end else begin
            r_rd_ptr_gray_wr_clk_sync1 <= r_rd_ptr_gray;
            r_rd_ptr_gray_wr_clk_sync2 <= r_rd_ptr_gray_wr_clk_sync1;
        end
    end

    // Writer pointer
    always_ff @( posedge i_wr_clk or posedge i_wr_reset ) begin : wr_ptr_empty_state_update
        if (i_wr_reset) begin
            r_wr_ptr <= 0;
            r_wr_ptr_gray <= 0;
            r_full <= 0;
        end else begin
            r_wr_ptr <= wr_ptr_next;
            r_wr_ptr_gray <= wr_ptr_next_gray;
            r_full <= full_next;
        end
    end

    assign o_wr_ptr = r_wr_ptr;
    assign o_full = r_full;

    always_comb begin : wr_fire_logic
        wr_fire = i_wr_en && (!r_full);
    end

    always_comb begin : wr_ptr_next_state_output_logic
        wr_ptr_next = r_wr_ptr + wr_fire;
        wr_ptr_next_gray = wr_ptr_next ^ (wr_ptr_next >> 1);
    end

    // Compute full_next flag
    always_comb begin : full_next_output_logic
        full_next = (wr_ptr_next_gray[ADDR_WIDTH : ADDR_WIDTH - 1] == (~r_rd_ptr_gray_wr_clk_sync2[ADDR_WIDTH : ADDR_WIDTH - 1]))
                    && (wr_ptr_next_gray[ADDR_WIDTH - 2 : 0] == r_rd_ptr_gray_wr_clk_sync2[ADDR_WIDTH - 2 : 0]);
    end

    // Sync the r_wr_ptr_gray to read clk domain to use while computing empty_next in read clk domain
    always_ff @( posedge i_rd_clk or posedge i_rd_reset ) begin : wr_ptr_gray_synchronizer
        if (i_rd_reset) begin
            r_wr_ptr_gray_rd_clk_sync1 <= 0;
            r_wr_ptr_gray_rd_clk_sync2 <= 0;
        end else begin
            r_wr_ptr_gray_rd_clk_sync1 <= r_wr_ptr_gray;
            r_wr_ptr_gray_rd_clk_sync2 <= r_wr_ptr_gray_rd_clk_sync1;
        end
    end

    // Get memory read/write address from the pointers
    always_comb begin : mem_addr__logic
        rd_addr = r_rd_ptr[ADDR_WIDTH-1:0];
        wr_addr = r_wr_ptr[ADDR_WIDTH-1:0];
    end

    // Memory
    fifo_memory_bram fifo_memory (
        .clka(i_wr_clk),    // input wire clka
        .ena(wr_fire),      // input wire ena
        .wea(wr_fire),      // input wire [0 : 0] wea
        .addra(wr_addr),  // input wire [2 : 0] addra
        .dina(i_wr_din),    // input wire [7 : 0] dina
        .clkb(i_rd_clk),    // input wire clkb
        .enb(rd_fire),      // input wire enb
        .addrb(rd_addr),  // input wire [2 : 0] addrb
        .doutb(o_rd_dout)  // output wire [7 : 0] doutb
    );

    // Read output valid
    logic r_rd_valid_d1r;

    always_ff @( posedge i_rd_clk or posedge i_rd_reset) begin : mem_read
        if (i_rd_reset) begin
            r_rd_valid_d1r <= 0;
        end else begin
            r_rd_valid_d1r <= rd_fire;
        end
    end

    assign o_rd_valid = r_rd_valid_d1r;

endmodule
`default_nettype wire