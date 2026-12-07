// HexLock - false-attempt counter (paper Sec. III-B.4)
// 2-bit saturating synchronous counter. It counts up on each rejected
// attempt and asserts ALERT on the third consecutive failure. A successful
// attempt resets it to zero, and so does a lockout clear (whose source the
// top level selects).
`timescale 1ns / 1ps
module hexlock_failcnt (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       fail,
    input  wire       pass,
    input  wire       clear,
    output reg  [1:0] cnt,
    output wire       alert
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)                    cnt <= 2'd0;
        else if (pass)                 cnt <= 2'd0;
        // a failure in the same cycle as the clear (early termination on
        // nibble K0 right after E is re-asserted) must still be counted
        else if (clear)                cnt <= fail ? 2'd1 : 2'd0;
        else if (fail && cnt != 2'd3)  cnt <= cnt + 2'd1;
    end

    assign alert = (cnt == 2'd3);
endmodule
