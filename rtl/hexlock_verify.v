// HexLock - verification block (paper Sec. III-B.3, Eqs. (1)-(3))
// Each cycle compares one nibble with 4 parallel XORs and an OR reduction:
//     S_i = AND_b NOT(D_i[b] XOR K_i[b])
// Prefix enable: e_0 = 1, e_{i+1} = e_i * S_i, V_match = e_4.
//
// EARLY_TERM = 1 (paper): the gated verification domain stays on only while
//     the prefix still matches (Eq. (1): VDD_verf = !WRITE & BIT_MATCH & E).
//     The first mismatching nibble ends the attempt, and the failure is
//     reported in that same cycle.
// EARLY_TERM = 0 (hardened, constant time): all four nibbles are always
//     compared, and pass or fail is decided only in cycle 3. The number of
//     active cycles therefore no longer depends on how much of the key
//     matched.
//
// verf_pwr is the enable of the gated domain. On an ASIC it drives the power
// switch; here it serves as a clock enable and as a stand-in for the
// verification block's power trace.
`timescale 1ns / 1ps
module hexlock_verify #(
    parameter EARLY_TERM = 1
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       vact,      // a verification window is active this cycle
    input  wire       first,
    input  wire       last,
    input  wire [3:0] key_in,    // D_i : nibble entered by the user
    input  wire [3:0] kref_nib,  // K_i : stored nibble
    output wire       match_nib, // S_i  (BIT MATCH OP)
    output wire       verf_pwr,
    output wire       pass,      // one-cycle event: whole key matched
    output wire       fail       // one-cycle event: attempt rejected
);
    reg  e_q;
    wire e_in   = first ? 1'b1 : e_q;   // e_i
    wire e_next = e_in & match_nib;     // e_{i+1}

    assign match_nib = ~|(key_in ^ kref_nib);   // XOR array + OR reduction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)    e_q <= 1'b0;
        else if (vact) e_q <= e_next;
    end

    generate
        if (EARLY_TERM != 0) begin : g_early
            assign verf_pwr = vact & e_in;
            assign fail     = vact & e_in & ~match_nib;
            assign pass     = vact & last & e_next;
        end else begin : g_const
            assign verf_pwr = vact;
            assign fail     = vact & last & ~e_next;
            assign pass     = vact & last &  e_next;
        end
    endgenerate
endmodule
