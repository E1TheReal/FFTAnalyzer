function [7:0] bit_reverse;
    input [7:0] in;
    integer i;
    begin
        for (i = 0; i < 8; i = i + 1)
            bit_reverse[i] = in[7 - i];
    end
endfunction
