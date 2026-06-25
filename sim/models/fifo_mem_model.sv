`timescale 1ns / 1ps
`default_nettype none
//////////////////////////////////////////////////////////////////////////////////
// Simulation-only behavioral model of the Xilinx "fifo_memory_bram" IP.
//
// Simple Dual Port Block RAM:
//   - Port A: write-only  (clka / ena / wea / addra / dina)
//   - Port B: read-only   (clkb / enb / addrb / doutb)
//
// Read latency: 1 clock cycle. The address presented at a clkb rising edge is
// captured, and the corresponding data appears on doutb from the NEXT cycle
// (modeled with a non-blocking assignment so the new value is not observable
// until after the edge). This matches the real IP behavior.
//
// Port names/widths mirror the IP instantiation in rtl/fifo.sv so this file can
// be substituted in directly for cocotb/Verilator simulation.
//////////////////////////////////////////////////////////////////////////////////
module fifo_memory_bram #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 8
) (
    input  wire logic                       clka,
    input  wire logic                       ena,
    input  wire logic [0:0]                 wea,
    input  wire logic [$clog2(DEPTH)-1:0]   addra,
    input  wire logic [DATA_WIDTH-1:0]      dina,
    input  wire logic                       clkb,
    input  wire logic                       enb,
    input  wire logic [$clog2(DEPTH)-1:0]   addrb,
    output      logic [DATA_WIDTH-1:0]      doutb
);

    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Write port (A)
    always_ff @(posedge clka) begin
        if (ena && wea[0])
            mem[addra] <= dina;
    end

    // Read port (B) - registered output => 1 cycle read latency
    always_ff @(posedge clkb) begin
        if (enb)
            doutb <= mem[addrb];
    end

endmodule
`default_nettype wire
