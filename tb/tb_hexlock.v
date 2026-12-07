// Self-checking testbench for hexlock_top.
// Run once with HARDENED=0 (paper behavior) and once with HARDENED=1.
// Every task starts and ends just after a falling clock edge; inputs change
// on the falling edge, and the DUT samples them on the rising edge.
`timescale 1ns / 1ps
module tb_hexlock;
    parameter HARDENED = 0;
    localparam EARLY = (HARDENED ? 0 : 1);
    localparam [15:0] KEY_A = 16'hAB9E;   // example key from the paper
    localparam [15:0] KEY_B = 16'h1234;

    reg        clk = 1'b0, rst_n = 1'b0, en = 1'b0, wr = 1'b0, admin_clr = 1'b0;
    reg  [3:0] key_in = 4'h0;
    wire       unlock, alert, verf_pwr;
    wire [1:0] fail_cnt;

    hexlock_top #(.HARDENED(HARDENED)) dut (
        .clk(clk), .rst_n(rst_n), .en(en), .wr(wr), .key_in(key_in),
        .admin_clr(admin_clr), .unlock(unlock), .alert(alert),
        .verf_pwr(verf_pwr), .fail_cnt(fail_cnt)
    );

    always #25 clk = ~clk;   // 50 ns period = 20 MHz, as in the paper's simulations

    integer checks = 0, errors = 0;
    task check(input cond, input [8*72-1:0] msg);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  FAIL @%0t: %0s", $time, msg);
            end
        end
    endtask

    // ---------------- stimulus tasks ----------------
    task do_reset;
        begin
            rst_n = 1'b0; en = 1'b0; wr = 1'b0; admin_clr = 1'b0; key_in = 4'h0;
            repeat (2) @(negedge clk);
            rst_n = 1'b1;
            @(negedge clk);
        end
    endtask

    // write the first n nibbles of k (n = 4: full key), then drop E
    task write_nibbles(input [15:0] k, input integer n);
        integer i;
        begin
            en = 1'b1; wr = 1'b1;
            for (i = 0; i < n; i = i + 1) begin
                key_in = k[15 - 4*i -: 4];
                @(negedge clk);
            end
            en = 1'b0; wr = 1'b0; key_in = 4'h0;
            @(negedge clk);
        end
    endtask

    task write_key(input [15:0] k);
        write_nibbles(k, 4);
    endtask

    // one verification attempt; pwr = clock cycles in which verf_pwr was high.
    // keep_en = 1 leaves E high afterwards (windows run back to back).
    task attempt(input [15:0] k, input keep_en, output ok, output integer pwr);
        integer i;
        begin
            pwr = 0;
            en = 1'b1; wr = 1'b0;
            for (i = 0; i < 4; i = i + 1) begin
                key_in = k[15 - 4*i -: 4];
                #1;
                if (verf_pwr) pwr = pwr + 1;
                @(negedge clk);
            end
            ok = unlock;
            if (!keep_en) begin
                en = 1'b0; key_in = 4'h0;
                @(negedge clk);
            end
        end
    endtask

    task pulse_admin_clr;
        begin
            admin_clr = 1'b1;
            @(negedge clk);
            admin_clr = 1'b0;
        end
    endtask

    // ---------------- reference models ----------------
    function integer exp_pwr(input [15:0] k, input [15:0] r);
        integer c, n;
        begin
            if (!EARLY) exp_pwr = 4;
            else begin
                n = 4;
                for (c = 3; c >= 0; c = c - 1)
                    if (k[15 - 4*c -: 4] != r[15 - 4*c -: 4]) n = c + 1;
                exp_pwr = n;
            end
        end
    endfunction

    // Algorithm 1 exactly as printed (unlock on CorrectCount = 3)
    function alg1_literal(input [15:0] k, input [15:0] r);
        integer c, cc;
        reg stop;
        begin
            cc = 0; stop = 1'b0;
            for (c = 0; c < 4; c = c + 1)
                if (!stop) begin
                    if (k[15 - 4*c -: 4] != r[15 - 4*c -: 4]) stop = 1'b1; // goto NextAttempt
                    else cc = cc + 1;
                end
            alg1_literal = (!stop && cc == 3);
        end
    endfunction

    // ---------------- test body ----------------
    reg ok;
    integer pwr, i, k, fc, lit_unlocks, attempts, lockouts, pos, v, found;
    reg [15:0] secret, known, guess;
    reg blocked, leak_seen;

    initial begin
        $display("==== HexLock testbench, HARDENED=%0d (EARLY_TERM=%0d) ====", HARDENED, EARLY);

        // ---- T0: waveform scenario (paper Fig. 4 / Fig. 5 equivalent) ----
        if (HARDENED) $dumpfile("wave_hardened.vcd");
        else          $dumpfile("wave_paper.vcd");
        $dumpvars(0, tb_hexlock);
        do_reset;
        write_key(KEY_A);                          // Event A: enrollment
        attempt(KEY_A, 0, ok, pwr);                // Event B: correct key
        check(ok == 1'b1, "T0 correct key unlocks");
        attempt(16'h0000, 1, ok, pwr);             // Event C: Key = 0, E held high
        attempt(16'h0000, 1, ok, pwr);
        attempt(16'h0000, 1, ok, pwr);
        check(alert == 1'b1, "T0 ALERT after 3 consecutive failures");
        attempt(KEY_A, 1, ok, pwr);                // E still high -> locked out
        check(ok == 1'b0, "T0 correct key rejected while ALERT and E held");
        en = 1'b0; @(negedge clk);
        if (HARDENED) pulse_admin_clr;             // Event D: lockout cleared
        attempt(KEY_A, 0, ok, pwr);
        check(ok == 1'b1, "T0 works again after lockout termination");
        repeat (2) @(negedge clk);
        $dumpoff;

        // ---- T1: enrollment + correct key ----
        do_reset;
        write_key(KEY_A);
        attempt(KEY_A, 0, ok, pwr);
        check(ok == 1'b1,    "T1 AB9E unlocks");
        check(pwr == 4,      "T1 correct key keeps verification on 4 cycles");
        check(fail_cnt == 0, "T1 fail counter 0");

        // ---- T2: wrong nibble in each position ----
        for (i = 0; i < 4; i = i + 1) begin
            do_reset;
            write_key(KEY_A);
            guess = KEY_A ^ (16'h8000 >> (4*i));   // flip the MSB of nibble i
            attempt(guess, 0, ok, pwr);
            check(ok == 1'b0, "T2 wrong nibble rejected");
            check(pwr == (EARLY ? i + 1 : 4), "T2 active cycles = matched prefix + 1 (early) / 4 (const)");
            check(fail_cnt == 1, "T2 fail counter 1");
        end

        // ---- T3: lockout and how it ends ----
        do_reset;
        write_key(KEY_A);
        for (i = 0; i < 3; i = i + 1) attempt(16'h0000, 0, ok, pwr);   // E toggled each time
        check(alert == 1'b1, "T3 ALERT after 3 failures");
        attempt(KEY_A, 0, ok, pwr);                                   // re-assert E
        if (!HARDENED) begin
            check(ok == 1'b1, "T3 paper: re-asserting E ends the lockout");
            $display("  NOTE: paper mode - lockout lifted by simply re-asserting E (bypass)");
        end else begin
            check(ok == 1'b0 && pwr == 0, "T3 hardened: E re-assert does not end lockout");
            check(alert == 1'b1, "T3 hardened: ALERT still set");
            pulse_admin_clr;
            attempt(KEY_A, 0, ok, pwr);
            check(ok == 1'b1, "T3 hardened: admin_clr ends lockout");
        end

        // ---- T4: success resets the counter (failures must be consecutive) ----
        do_reset;
        write_key(KEY_A);
        attempt(16'h0000, 0, ok, pwr);
        attempt(16'h0000, 0, ok, pwr);
        attempt(KEY_A,    0, ok, pwr);
        check(fail_cnt == 0, "T4 success clears counter");
        attempt(16'h0000, 0, ok, pwr);
        attempt(16'h0000, 0, ok, pwr);
        check(alert == 1'b0 && fail_cnt == 2, "T4 no ALERT for non-consecutive failures");

        // ---- T5: Algorithm 1 as printed vs. this RTL ----
        lit_unlocks = 0;
        for (k = 0; k < 65536; k = k + 1)
            if (alg1_literal(k[15:0], KEY_A)) lit_unlocks = lit_unlocks + 1;
        check(lit_unlocks == 0, "T5 literal Alg.1 (CorrectCount=3) never unlocks");
        $display("METRIC alg1_literal_unlocks=%0d (of 65536 keys, correct key included)", lit_unlocks);

        // ---- T6: exhaustive 16-bit key space with a reference model ----
        do_reset;
        write_key(KEY_A);
        fc = 0;
        for (k = 0; k < 65536; k = k + 1) begin
            if (fc == 3) begin
                if (HARDENED) pulse_admin_clr;   // paper: the attempt's own E edge clears it
                fc = 0;
            end
            attempt(k[15:0], 0, ok, pwr);
            if (k[15:0] == KEY_A) fc = 0; else if (fc < 3) fc = fc + 1;
            check(ok == (k[15:0] == KEY_A),         "T6 unlock iff key matches");
            check(pwr == exp_pwr(k[15:0], KEY_A),   "T6 active-cycle count");
            check(fail_cnt == fc && alert == (fc == 3), "T6 fail counter / ALERT model");
        end
        $display("METRIC exhaustive_keys=65536");

        // ---- T7: write protection ----
        do_reset;
        write_key(KEY_A);                 // first enrollment is always allowed
        write_key(KEY_B);                 // attacker tries to overwrite without unlocking
        attempt(KEY_B, 0, ok, pwr);
        if (!HARDENED) begin
            check(ok == 1'b1, "T7 paper: key overwritten without authentication");
            $display("  NOTE: paper mode - WRITE pin lets anyone replace the key");
        end else begin
            check(ok == 1'b0, "T7 hardened: unauthenticated write ignored");
            attempt(KEY_A, 0, ok, pwr);
            check(ok == 1'b1, "T7 hardened: old key still valid");
            write_key(KEY_B);             // allowed: directly after a successful unlock
            attempt(KEY_B, 0, ok, pwr);
            check(ok == 1'b1, "T7 hardened: authenticated rewrite works");
            attempt(KEY_A, 0, ok, pwr);
            check(ok == 1'b0, "T7 hardened: old key no longer valid");
        end

        // ---- T8: interrupted write (E drops after 2 nibbles) ----
        do_reset;
        write_key(KEY_A);
        if (HARDENED) attempt(KEY_A, 0, ok, pwr);   // open a session
        write_nibbles(KEY_B, 2);                     // "12" written, then E lost
        attempt(KEY_A, 0, ok, pwr);
        if (!HARDENED) begin
            check(ok == 1'b0, "T8 paper: interrupted write corrupts key");
            attempt(16'h129E, 0, ok, pwr);
            check(ok == 1'b1, "T8 paper: stored key is now the mix 129E");
        end else begin
            check(ok == 1'b1, "T8 hardened: atomic write keeps old key");
        end

        // ---- T9: power/timing side-channel attack ----
        do_reset;
        secret = 16'h5F2A;
        write_key(secret);
        known = 16'h0000; attempts = 0; lockouts = 0; blocked = 1'b0; leak_seen = 1'b0;
        for (pos = 0; pos < 4 && !blocked; pos = pos + 1) begin
            found = 0;
            for (v = 0; v < 16 && !found && !blocked; v = v + 1) begin
                guess = known;
                guess[15 - 4*pos -: 4] = v[3:0];
                if (alert) lockouts = lockouts + 1;     // the next E edge clears it (paper)
                attempt(guess, 0, ok, pwr);
                attempts = attempts + 1;
                if (pwr != 0 && pwr != 4) leak_seen = 1'b1;
                if (HARDENED && alert) blocked = 1'b1;
                // the attacker assumes the paper's early termination:
                // a correct nibble keeps the domain on for at least one more cycle
                if (ok || pwr > pos + 1) begin
                    found = 1;
                    known = guess;
                end
            end
            if (!found) blocked = 1'b1;               // no information obtained
        end
        if (!HARDENED) begin
            check(known == secret && ok == 1'b1, "T9 paper: key recovered from power trace");
            check(attempts <= 64, "T9 paper: recovery within 4 x 16 attempts");
            $display("METRIC attack_attempts=%0d lockouts_bypassed=%0d recovered=%h (blind brute force: avg 32768)",
                     attempts, lockouts, known);
        end else begin
            check(blocked && !leak_seen, "T9 hardened: no leak, attack stopped by lockout");
            check(attempts == 3, "T9 hardened: attacker gets exactly 3 tries");
            $display("METRIC attack_attempts=%0d blocked=1 leak_seen=%0d", attempts, leak_seen);
        end

        $display("RESULT HARDENED=%0d checks=%0d errors=%0d %0s",
                 HARDENED, checks, errors, (errors == 0) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
