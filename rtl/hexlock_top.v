// HexLock - top level (paper Fig. 2)
// RTL/FPGA implementation of:
//   B. L. Das, W. Jiang, A. Majumder, "Compact ASIC Design of a Secure
//   Hexadecimal Digital Lock for Consumer Electronics", IEEE IoT Journal,
//   vol. 13, no. 15, 2026.
//
// Protocol: one attempt = E held high for 4 clocks while KEY_IN carries the
// nibbles K0, K1, K2, K3 in that order (for key AB9E: A, B, 9, E).
// With WRITE = 1 the window stores the key; with WRITE = 0 it verifies it.
// OUTPUT (unlock) rises after the 4th clock edge of a matching window and
// stays high until the next window begins.
//
// Parameters (HARDENED = 0 reproduces the paper's behavior):
//   EARLY_TERM    1: early-mismatch termination (paper)
//                 0: constant-time verification (closes the timing/power leak)
//   ADMIN_CLEAR   0: re-asserting E ends the lockout (paper, Sec. IV-D Event D)
//                 1: only the admin_clr input (or a reset) ends it
//   WRITE_PROTECT 0: anyone who can drive WRITE may overwrite the key (paper)
//                 1: the key may be (re)written only right after a successful
//                    unlock, or once at first enrollment after reset; the
//                    write is also atomic
//
// Deliberate correction of Algorithm 1: the paper unlocks on
// "CorrectCount = 3", but a correct 4-nibble key yields CorrectCount = 4, so
// the lock as printed could never open. This RTL unlocks when all four
// nibbles match (V_match = e_4, Eq. (3)), which is what the text and Fig. 5
// describe.
`timescale 1ns / 1ps
module hexlock_top #(
    parameter HARDENED      = 0,
    parameter EARLY_TERM    = (HARDENED ? 0 : 1),
    parameter ADMIN_CLEAR   = (HARDENED ? 1 : 0),
    parameter WRITE_PROTECT = (HARDENED ? 1 : 0)
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       en,        // E
    input  wire       wr,        // WRITE
    input  wire [3:0] key_in,    // KEY_IN, one nibble per cycle
    input  wire       admin_clr, // lockout clear (used only when ADMIN_CLEAR = 1)
    output reg        unlock,    // OUTPUT
    output wire       alert,     // ALERT
    output wire       verf_pwr,  // gated verification-domain enable (power proxy)
    output wire [1:0] fail_cnt
);
    // ---------------- lockout gating ----------------
    reg  en_d;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) en_d <= 1'b0;
        else        en_d <= en;
    wire en_rise = en & ~en_d;

    wire alert_q;
    wire lock_clear = (ADMIN_CLEAR != 0) ? admin_clr : (en_rise & alert_q);
    wire go         = en & ~(alert_q & ~lock_clear);

    // ---------------- write protection ----------------
    reg  key_set, session;
    wire wr_ok = (WRITE_PROTECT != 0) ? (session | ~key_set) : 1'b1;
    wire wact  = go &  wr & wr_ok;   // write window
    wire vact  = go & ~wr;           // verification window

    // ---------------- blocks ----------------
    wire [1:0] sel;
    wire       first, last;
    hexlock_ctrl u_ctrl (
        .clk(clk), .rst_n(rst_n), .go(go),
        .sel(sel), .first(first), .last(last)
    );

    // load / match_nib are observation-only (waveforms, Fig. 3); not used by the top logic.
    /* verilator lint_off UNUSEDSIGNAL */
    wire [3:0] load;
    wire match_nib;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [3:0] kref_nib;
    hexlock_regbank #(.ATOMIC_WRITE(WRITE_PROTECT)) u_bank (
        .clk(clk), .rst_n(rst_n), .we(wact), .sel(sel), .key_in(key_in),
        .load(load), .kref_nib(kref_nib)
    );

    wire pass, fail;
    hexlock_verify #(.EARLY_TERM(EARLY_TERM)) u_verf (
        .clk(clk), .rst_n(rst_n), .vact(vact), .first(first), .last(last),
        .key_in(key_in), .kref_nib(kref_nib),
        .match_nib(match_nib), .verf_pwr(verf_pwr), .pass(pass), .fail(fail)
    );

    hexlock_failcnt u_fail (
        .clk(clk), .rst_n(rst_n), .fail(fail), .pass(pass),
        .clear(lock_clear), .cnt(fail_cnt), .alert(alert_q)
    );
    assign alert = alert_q;

    // ---------------- output + session state ----------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            unlock  <= 1'b0;
            key_set <= 1'b0;
            session <= 1'b0;
        end else begin
            if (pass)                unlock <= 1'b1;
            else if (go && first)    unlock <= 1'b0;

            if (wact && last)        key_set <= 1'b1;

            if (pass)                                session <= 1'b1;
            else if (fail || alert_q || (wact && last)) session <= 1'b0;
        end
    end
endmodule
