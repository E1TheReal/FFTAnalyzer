`timescale 1ns/1ps
module tb_compare;
    logic clk = 0, rst = 1, sample_valid = 0;
    logic signed [23:0] sample_data = 0;
    wire sample_ready, busy, frame_done, spectrum_valid;
    logic [6:0] read_bin = 0;
    wire [23:0] read_magnitude;
    logic [23:0] mem [0:255];
    integer n, k, f;
    always #5 clk = ~clk;
    fft256_spectrum dut (.*);
    initial begin
        $readmemh("frame.hex", mem);
        repeat (5) @(negedge clk); rst = 0;
        for (n = 0; n < 256; n = n + 1) begin
            @(negedge clk); while (!sample_ready) @(negedge clk);
            sample_data = mem[n]; sample_valid = 1;
            @(negedge clk); sample_valid = 0;
        end
        wait (frame_done); @(negedge clk);
        f = $fopen("mags.txt", "w");
        for (k = 0; k < 128; k = k + 1) begin
            read_bin = k; #1; $fwrite(f, "%0d\n", read_magnitude);
        end
        $fclose(f); $finish;
    end
endmodule
