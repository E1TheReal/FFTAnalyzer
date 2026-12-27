#!/bin/bash
# Generate the twiddle ROM, build and run the testbench.
set -e
python3 generate_twiddle_factors.py > twiddle.hex
iverilog -g2012 -o fft_sim fft256_spectrum.sv butterfly.sv fft_addr_gen.sv tb_fft256_spectrum_test.sv
vvp fft_sim
