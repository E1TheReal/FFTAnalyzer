`timescale 1ns/1ps

module tb_fft256_spectrum;

    logic clk = 1'b0;
    logic rst = 1'b1;

    logic sample_valid = 1'b0;
    logic signed [23:0] sample_data = '0;
    logic sample_ready;
    logic busy;
    logic frame_done;
    logic spectrum_valid;

    logic [6:0] read_bin = '0;
    logic [23:0] read_magnitude;

    integer k;
    integer peak_bin;
    logic [23:0] peak_magnitude;

    // 100 MHz simulation clock (10 ns period).
    always #5 clk = ~clk;

    fft256_spectrum dut (
        .clk             (clk),
        .rst             (rst),
        .sample_valid    (sample_valid),
        .sample_data     (sample_data),
        .sample_ready    (sample_ready),
        .busy            (busy),
        .frame_done      (frame_done),
        .spectrum_valid  (spectrum_valid),
        .read_bin        (read_bin),
        .read_magnitude  (read_magnitude)
    );

    // Send one 256-sample sine-wave frame at an exact FFT-bin frequency.
    // The real-valued sine is generated only in simulation; hardware supplies
    // signed PCM samples from the microphone.
    task automatic send_tone_frame(input integer tone_bin);
        integer n;
        real sample_value;
        begin
            $display("");
            $display("Sending 256-sample tone at FFT bin %0d...", tone_bin);

            for (n = 0; n < 256; n = n + 1) begin
                @(negedge clk);
                while (sample_ready !== 1'b1)
                    @(negedge clk);

                sample_value = 2500000.0 *
                    $sin(6.283185307179586 * tone_bin * n / 256.0);

                sample_data  = $rtoi(sample_value);
                sample_valid = 1'b1;

                // One sample_valid pulse, accepted on the next rising edge.
                @(negedge clk);
                sample_valid = 1'b0;
            end

            // Wait for all eight FFT stages to finish.
            wait (frame_done === 1'b1);
            @(negedge clk);

            // Find the largest positive-frequency magnitude.
            peak_bin = 0;
            peak_magnitude = 0;

            for (k = 0; k < 128; k = k + 1) begin
                read_bin = k[6:0];
                #1;
                if (read_magnitude > peak_magnitude) begin
                    peak_magnitude = read_magnitude;
                    peak_bin = k;
                end
            end

            $display("Expected peak bin : %0d", tone_bin);
            $display("Detected peak bin : %0d", peak_bin);
            $display("Peak magnitude    : %0d", peak_magnitude);

            if (peak_bin != tone_bin)
                $fatal(1, "FAIL: expected bin %0d, detected bin %0d",
                       tone_bin, peak_bin);

            if (peak_magnitude == 0)
                $fatal(1, "FAIL: FFT returned zero magnitude");

            $display("PASS: dominant frequency detected at bin %0d",
                     peak_bin);
        end
    endtask

    initial begin
        $dumpfile("tb_fft256_spectrum.vcd");
        $dumpvars(0, tb_fft256_spectrum);

        // Reset the DUT.
        repeat (5) @(negedge clk);
        rst = 1'b0;

        // Test two different frequencies using FFT bin numbers.
        // No note names or pitch table are involved.
        send_tone_frame(5);
        send_tone_frame(23);

        $display("");
        $display("ALL FFT TESTS PASSED.");
        $finish;
    end

    // Stop the simulation if the FFT gets stuck.
    initial begin
        #2000000;
        $fatal(1, "TIMEOUT: FFT did not complete");
    end

endmodule
