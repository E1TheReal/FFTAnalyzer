module butterfly #(
    parameter WIDTH = 16
)(
    input  wire                     clk,
    input  wire                     rst,
    input  wire signed [WIDTH-1:0]  ar, ai, // Input A (Real, Imag)
    input  wire signed [WIDTH-1:0]  br, bi, // Input B (Real, Imag)
    input  wire signed [WIDTH-1:0]  wr, wi, // Twiddle W (Real, Imag) in Q1.15
    output reg  signed [WIDTH-1:0]  xr, xi, // Output A'
    output reg  signed [WIDTH-1:0]  yr, yi  // Output B'
);

    // Stage 1: Complex Multiplication (B * W)
    reg signed [2*WIDTH-1:0] prod_rr, prod_ii, prod_ri, prod_ir;
    reg signed [WIDTH-1:0]   ar_d1, ai_d1;

    always @(posedge clk) begin
        if (rst) begin
            prod_rr <= 0; prod_ii <= 0;
            prod_ri <= 0; prod_ir <= 0;
            ar_d1   <= 0; ai_d1   <= 0;
        end else begin
            prod_rr <= br * wr;
            prod_ii <= bi * wi;
            prod_ri <= br * wi;
            prod_ir <= bi * wr;
            ar_d1   <= ar;
            ai_d1   <= ai;
        end
    end

    // Scale down Q2.30 to Q1.15 (shift right by 15)
    wire signed [WIDTH-1:0] bw_r = (prod_rr - prod_ii) >>> (WIDTH - 1);
    wire signed [WIDTH-1:0] bw_i = (prod_ri + prod_ir) >>> (WIDTH - 1);

    // Stage 2: Butterfly Addition / Subtraction (with divide-by-2 scaling to prevent overflow)
    always @(posedge clk) begin
        if (rst) begin
            xr <= 0; xi <= 0;
            yr <= 0; yi <= 0;
        end else begin
            xr <= (ar_d1 + bw_r) >>> 1;
            xi <= (ai_d1 + bw_i) >>> 1;
            yr <= (ar_d1 - bw_r) >>> 1;
            yi <= (ai_d1 - bw_i) >>> 1;
        end
    end

endmodule
