// HexLock - input and register bank (paper Sec. III-B.1)
// 4 x 4-bit reference-key registers K0..K3. The one-hot load lines L0..L3
// come from decoding S1:S0, so only the selected register is written in each
// cycle of a write window. The register MUX returns the selected nibble to
// the verification block.
//
// ATOMIC_WRITE = 0 (paper): every nibble is written straight into the live
//                register. If E drops halfway through a write, the stored
//                key is left as a mix of old and new nibbles.
// ATOMIC_WRITE = 1 (hardened): K0..K2 go to a shadow register, and all
//                16 bits are committed together in the K3 cycle.
`timescale 1ns / 1ps
module hexlock_regbank #(
    parameter ATOMIC_WRITE = 0
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       we,        // a write window is active this cycle
    input  wire [1:0] sel,       // S1:S0
    input  wire [3:0] key_in,
    output wire [3:0] load,      // L3..L0, one-hot
    output reg  [3:0] kref_nib   // selected stored nibble
);
    reg [3:0] k0, k1, k2, k3;

    assign load = we ? (4'b0001 << sel) : 4'b0000;

    generate
        if (ATOMIC_WRITE == 0) begin : g_direct
            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    k0 <= 4'h0; k1 <= 4'h0; k2 <= 4'h0; k3 <= 4'h0;
                end else begin
                    if (load[0]) k0 <= key_in;
                    if (load[1]) k1 <= key_in;
                    if (load[2]) k2 <= key_in;
                    if (load[3]) k3 <= key_in;
                end
            end
        end else begin : g_atomic
            reg [11:0] shadow;
            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    shadow <= 12'h000;
                    k0 <= 4'h0; k1 <= 4'h0; k2 <= 4'h0; k3 <= 4'h0;
                end else begin
                    if (load[0]) shadow[3:0]  <= key_in;
                    if (load[1]) shadow[7:4]  <= key_in;
                    if (load[2]) shadow[11:8] <= key_in;
                    if (load[3]) begin
                        k0 <= shadow[3:0];
                        k1 <= shadow[7:4];
                        k2 <= shadow[11:8];
                        k3 <= key_in;
                    end
                end
            end
        end
    endgenerate

    // 4:1 register output MUX driven by S1:S0
    always @(*) begin
        case (sel)
            2'd0:    kref_nib = k0;
            2'd1:    kref_nib = k1;
            2'd2:    kref_nib = k2;
            default: kref_nib = k3;
        endcase
    end
endmodule
