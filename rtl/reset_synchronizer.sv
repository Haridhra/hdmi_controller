`default_nettype none
module reset_synchronizer #(
    parameter COUNT = 20
) (
    input wire i_clk,
    input wire i_reset_n,
    output reg o_reset_n
);
    // Bring reset_n into this clock domain
    reg [1:0] r_reset_n_metastable;
    reg r_reset_n_stable;
    always @(posedge i_clk) begin
        r_reset_n_metastable[0] <= i_reset_n;
        r_reset_n_metastable[1] <= r_reset_n_metastable[0];
        r_reset_n_stable <= r_reset_n_metastable[1];
    end

    // Wait some number of clock cycles to deassert reset_n_o
    reg [$clog2(COUNT)-1:0] counter;
    always @(posedge i_clk) begin
        if (r_reset_n_stable == 0)
            counter <= COUNT;
        else if (counter == 0)
            counter <= 0;
        else
            counter <= counter - 1;
    end

    // Register reset_n_o
    always @(posedge i_clk)
        o_reset_n <= counter == 0;

endmodule
`default_nettype wire
