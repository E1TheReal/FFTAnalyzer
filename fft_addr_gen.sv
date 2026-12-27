module fft_addr_gen (
    input  wire [2:0] stage,       // 0 to 7
    input  wire [6:0] bfly_idx,    // 0 to 127
    output wire [7:0] addr_a,
    output wire [7:0] addr_b,
    output wire [6:0] twiddle_addr
);

    // Mask to split bfly_idx into upper and lower bits around the stage bit
    wire [7:0] mask = (8'd1 << stage) - 8'd1;
    wire [7:0] upper = ({1'b0, bfly_idx} & ~mask) << 1;
    wire [7:0] lower = ({1'b0, bfly_idx} &  mask);

    assign addr_a = upper | lower;
    assign addr_b = addr_a | (8'd1 << stage);

    // Twiddle index uses the lower 'stage' bits shifted to the MSB
    assign twiddle_addr = (bfly_idx & mask[6:0]) << (3'd7 - stage);

endmodule
