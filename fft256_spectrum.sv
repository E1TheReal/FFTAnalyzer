// 256-point FFT spectrum analyser.
//
// Built from the repository's blocks:
//   butterfly.sv       - 2-stage pipelined complex multiply + add/subtract
//   fft_addr_gen.sv    - butterfly addresses and twiddle index
//   bit_reverse.vh     - input reordering
//   twiddle.hex        - generated with: python3 generate_twiddle_factors.py > twiddle.hex
//
// Operation:
//   1. Accept 256 samples (sample_valid / sample_ready handshake), store them
//      in bit-reversed order. Only the top 16 bits of sample_data are used.
//   2. Run 8 stages x 128 butterflies in place. Every stage halves the values,
//      so the spectrum is scaled by 1/256: a tone of amplitude A shows up as
//      a magnitude of A/2 (A measured in the 16-bit sample_data[23:8] units).
//   3. Compute the magnitude sqrt(re^2 + im^2) of bins 0..127.
//   4. Raise frame_done for one clock; spectrum_valid stays high until the
//      first sample of the next frame is accepted.
//
// read_magnitude is an ASYNCHRONOUS read of the magnitude table
// (read_bin -> read_magnitude with no clock), as the testbench expects.

module fft256_spectrum #(
    parameter TWIDDLE_FILE = "twiddle.hex"
)(
    input  wire                clk,
    input  wire                rst,

    input  wire                sample_valid,
    input  wire signed [23:0]  sample_data,
    output wire                sample_ready,

    output wire                busy,
    output reg                 frame_done,      // one-clock pulse
    output reg                 spectrum_valid,  // level

    input  wire [6:0]          read_bin,
    output wire [23:0]         read_magnitude
);

    `include "bit_reverse.vh"

    //------------------------------------------------------------------------
    // Memories

    reg signed [15:0] mre [0:255];      // real parts   (in place)
    reg signed [15:0] mim [0:255];      // imaginary parts
    reg        [31:0] tw_rom  [0:127];  // {wr, wi}, Q1.15
    reg        [23:0] mag_mem [0:127];  // output spectrum

    initial $readmemh(TWIDDLE_FILE, tw_rom);

    assign read_magnitude = mag_mem [read_bin];

    //------------------------------------------------------------------------
    // Controller

    localparam [3:0] S_CAP  = 4'd0,   // collect samples
                     S_RD   = 4'd1,   // read butterfly operands
                     S_B1   = 4'd2,   // butterfly pipeline stage 1
                     S_B2   = 4'd3,   // butterfly pipeline stage 2
                     S_WR   = 4'd4,   // write results back
                     S_MRD  = 4'd5,   // read one bin
                     S_MSQ0 = 4'd6,   // square and add
                     S_MSQ  = 4'd7,   // square root, 16 iterations
                     S_MWR  = 4'd8;   // store magnitude

    reg [3:0] state;
    reg [7:0] cnt;                    // sample counter / bin counter
    reg [2:0] stage;
    reg [6:0] bfly;

    assign sample_ready = (state == S_CAP);
    assign busy         = (state != S_CAP);

    wire [7:0] addr_a, addr_b;
    wire [6:0] tw_addr;

    fft_addr_gen u_addr (
        .stage        (stage),
        .bfly_idx     (bfly),
        .addr_a       (addr_a),
        .addr_b       (addr_b),
        .twiddle_addr (tw_addr)
    );

    reg  signed [15:0] ar, ai, br, bi, wr, wi;
    wire signed [15:0] xr, xi, yr, yi;

    butterfly #(.WIDTH (16)) u_bf (
        .clk (clk), .rst (rst),
        .ar (ar), .ai (ai),
        .br (br), .bi (bi),
        .wr (wr), .wi (wi),
        .xr (xr), .xi (xi),
        .yr (yr), .yi (yi)
    );

    // Magnitude (square root by digit-by-digit method)

    reg signed [15:0] sr, si;
    reg        [31:0] q_num, q_res, q_bit;
    reg        [3:0]  q_it;

    always @(posedge clk)
        if (rst)
        begin
            state          <= S_CAP;
            cnt            <= 8'd0;
            stage          <= 3'd0;
            bfly           <= 7'd0;
            frame_done     <= 1'b0;
            spectrum_valid <= 1'b0;
        end
        else
        begin
            frame_done <= 1'b0;

            case (state)

            S_CAP:
                if (sample_valid)
                begin
                    mre [bit_reverse (cnt)] <= sample_data [23:8];
                    mim [bit_reverse (cnt)] <= 16'sd0;
                    spectrum_valid          <= 1'b0;

                    if (cnt == 8'd255)
                    begin
                        cnt   <= 8'd0;
                        stage <= 3'd0;
                        bfly  <= 7'd0;
                        state <= S_RD;
                    end
                    else
                        cnt <= cnt + 8'd1;
                end

            S_RD:
            begin
                ar <= mre [addr_a];  ai <= mim [addr_a];
                br <= mre [addr_b];  bi <= mim [addr_b];
                wr <= tw_rom [tw_addr] [31:16];
                wi <= tw_rom [tw_addr] [15:0];
                state <= S_B1;
            end

            S_B1: state <= S_B2;
            S_B2: state <= S_WR;

            S_WR:
            begin
                mre [addr_a] <= xr;  mim [addr_a] <= xi;
                mre [addr_b] <= yr;  mim [addr_b] <= yi;

                if (bfly == 7'd127)
                begin
                    bfly <= 7'd0;

                    if (stage == 3'd7)
                    begin
                        cnt   <= 8'd0;
                        state <= S_MRD;
                    end
                    else
                    begin
                        stage <= stage + 3'd1;
                        state <= S_RD;
                    end
                end
                else
                begin
                    bfly  <= bfly + 7'd1;
                    state <= S_RD;
                end
            end

            S_MRD:
            begin
                sr    <= mre [cnt];
                si    <= mim [cnt];
                state <= S_MSQ0;
            end

            S_MSQ0:
            begin
                q_num <= sr * sr + si * si;
                q_res <= 32'd0;
                q_bit <= 32'h4000_0000;
                q_it  <= 4'd0;
                state <= S_MSQ;
            end

            S_MSQ:
            begin
                if (q_num >= q_res + q_bit)
                begin
                    q_num <= q_num - (q_res + q_bit);
                    q_res <= (q_res >> 1) + q_bit;
                end
                else
                    q_res <= q_res >> 1;

                q_bit <= q_bit >> 2;
                q_it  <= q_it + 4'd1;

                if (q_it == 4'd15)
                    state <= S_MWR;
            end

            S_MWR:
            begin
                mag_mem [cnt [6:0]] <= {8'd0, q_res [15:0]};

                if (cnt == 8'd127)
                begin
                    cnt            <= 8'd0;
                    frame_done     <= 1'b1;
                    spectrum_valid <= 1'b1;
                    state          <= S_CAP;
                end
                else
                begin
                    cnt   <= cnt + 8'd1;
                    state <= S_MRD;
                end
            end

            default: state <= S_CAP;

            endcase
        end

endmodule
