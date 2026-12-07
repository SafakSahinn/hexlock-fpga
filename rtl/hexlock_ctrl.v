// HexLock - control unit (paper Sec. III-B.2)
// 2-bit nibble-select counter S1:S0. It advances one step per clock while
// the lock is active (go = E and not locked out) and returns to nibble 0
// whenever go drops, so every assertion of E opens a fresh 4-cycle window.
// When E is held high, windows follow back to back (the counter wraps).
`timescale 1ns / 1ps
module hexlock_ctrl (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       go,
    output reg  [1:0] sel,    // S1:S0
    output wire       first,  // cycle 0 of a window (nibble K0)
    output wire       last    // cycle 3 of a window (nibble K3)
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)   sel <= 2'd0;
        else if (!go) sel <= 2'd0;
        else          sel <= sel + 2'd1;
    end

    assign first = (sel == 2'd0);
    assign last  = (sel == 2'd3);
endmodule
