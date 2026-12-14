# HexLock on FPGA: RTL re-implementation and security review

[Türkçe](BENIOKU.md)

This repository is a Verilog RTL re-implementation of

> B. L. Das, W. Jiang, A. Majumder, "Compact ASIC Design of a Secure Hexadecimal Digital Lock for Consumer Electronics", *IEEE Internet of Things Journal*, vol. 13, no. 15, pp. 34056–34066, Aug. 2026. doi:10.1109/JIOT.2026.3697699

The paper presents a full-custom 180 nm ASIC. Here the same block architecture (paper Fig. 2) is written as synthesizable RTL. It is verified with a self-checking testbench and implemented for the PYNQ-Z2 FPGA (Zynq-7020).

The design has two configurations:

| Parameter | `HARDENED=0`: paper | `HARDENED=1`: hardened |
|---|---|---|
| `EARLY_TERM` | early-mismatch termination | constant-time verification (all 4 nibbles) |
| `ADMIN_CLEAR` | lockout ends when E is re-asserted (paper Sec. IV-D, Event D) | lockout ends only through `admin_clr` or reset |
| `WRITE_PROTECT` | anyone driving WRITE can replace the key | rewriting needs a successful unlock first; the write is atomic |

## Architecture

```
            +-----------+  S1:S0   +------------------+
 E, WRITE ->|  control  |--------->| 4x4 register bank|<- KEY_IN[3:0]
            | (2b ctr)  |  L0..L3  | (one-hot load,   |
            +-----------+          |  4:1 output MUX) |
                 |                 +--------+---------+
                 | go / vact                | K_i
                 v                          v
            +-----------------------------------+
            | verification: XOR-OR + prefix     |--> OUTPUT (unlock)
            | e0=1, e(i+1)=e(i)*S(i), V=e4      |--> verf_pwr (gated domain)
            +-----------------+-----------------+
                              | pass / fail
                              v
                     +-----------------+
                     | false-attempt   |--> ALERT (3 consecutive fails)
                     | counter (2 bit) |
                     +-----------------+
```

| File | Paper section |
|---|---|
| `rtl/hexlock_ctrl.v` | III-B.2 control unit (S1:S0 counter) |
| `rtl/hexlock_regbank.v` | III-B.1 input and register bank (L0–L3, register MUX) |
| `rtl/hexlock_verify.v` | III-B.3 verification block, Eqs. (1)–(3) |
| `rtl/hexlock_failcnt.v` | III-B.4 false-attempt counter |
| `rtl/hexlock_top.v` | Fig. 2 top level, configuration parameters |

**Protocol.** One attempt is E held high for 4 clocks while KEY_IN carries K0, K1, K2, K3. For the paper's example key `AB9E` that is `A, B, 9, E`. With WRITE=1 the window stores the key, with WRITE=0 it verifies it. OUTPUT rises after the 4th clock edge of a matching window.

On an FPGA the paper's power gating cannot be reproduced, so `verf_pwr`, the gated-domain enable from Eq. (1), acts as a clock enable. In simulation it also stands in for the power trace.

## Findings about the paper

1. **Algorithm 1 never unlocks as printed.** It unlocks on `CorrectCount = 3`, but a correct 4-nibble key gives `CorrectCount = 4`, and any mismatch jumps straight to `NextAttempt`. A literal model over all 65 536 keys gives **0 unlocks** (test T5). The RTL follows Eq. (3) (`V_match = e4`) instead.
2. **Early termination leaks the key through power.** The verification domain stays on for (matched-prefix length + 1) cycles. Reading that number per attempt recovers the key one nibble at a time. Test T9 recovers `5F2A` in **36 attempts**, where blind brute force needs 32 768 on average (worst case 64).
3. **The lockout can be bypassed.** In the paper, lockout ends when E is re-asserted (Sec. IV-D, Event D). An attacker can do that too: T9 bypassed the lockout 11 times during the attack. The lockout holds only if E is kept high.
4. **The WRITE pin is unprotected.** Anyone who can drive WRITE can enrol a new key without knowing the old one (T7). Also, if E drops in the middle of a write, the stored key ends up as a mix of old and new nibbles (T8: `AB9E` becomes `129E`).
5. **The reported numbers disagree with each other.** Idle power is 4.76 µW (abstract and conclusion) but 5.86 µW (Sec. V-B.4) and 5.87 µW (Sec. VI-C.1). Active power is 0.15 mW, 0.189 mW and 0.49 mW in different places.

The hardened configuration closes items 2–4. Each attempt then always keeps the verification domain on for 4 cycles. Against random wrong keys the paper's design averages 1.07 cycles, so hardening multiplies verification-domain activity by about **3.75**. In exchange, an attacker gets only 3 attempts and learns nothing from the power trace.

An implementation detail the testbench caught: when E re-assertion clears the lockout and K0 mismatches in the same cycle, the "clear" took priority over the "count", so that failure was lost. `hexlock_failcnt.v` now counts it.

## Verification results

`scripts/run_sim.bat` runs `tb/tb_hexlock.v` in Vivado xsim, once per configuration.

| Test | What it checks | paper | hardened |
|---|---|---|---|
| T0 | waveform scenario (paper Fig. 5) | pass | pass |
| T1 | enrol `AB9E`, correct key unlocks, 4 active cycles | pass | pass |
| T2 | wrong nibble in each position, active cycles | 1/2/3/4 | 4/4/4/4 |
| T3 | lockout after 3 failures, how it ends | E re-assert ends it | only `admin_clr` |
| T4 | non-consecutive failures do not lock out | pass | pass |
| T5 | literal Algorithm 1 | 0 / 65 536 unlocks | 0 / 65 536 unlocks |
| T6 | all 65 536 keys against a reference model (unlock, cycles, counter) | pass | pass |
| T7 | unauthenticated key overwrite | succeeds | blocked |
| T8 | write interrupted after 2 nibbles | key corrupted | old key kept |
| T9 | power side-channel attack | key recovered in 36 tries | stopped after 3, no leak |
| **Total** | | **196 637 checks, 0 errors** | **196 641 checks, 0 errors** |

![paper mode waveform](docs/wave_paper.png)
![hardened mode waveform](docs/wave_hardened.png)

## FPGA implementation (xc7z020clg400-1, Vivado 2026.1, out of context)

| | paper | hardened | paper's ASIC (SCL 180 nm) |
|---|---|---|---|
| LUT / FF | 26 / 23 | 25 / 36 | full custom, 0.35 mm² core |
| Fmax | 295.6 MHz | 291.4 MHz | 83.3 MHz |
| Dynamic power @ 20 MHz | < 1 mW | < 1 mW | 0.15–0.49 mW active |
| Static power | 103 mW (whole Zynq device) | 103 mW | 4.76–5.87 µW idle |

Notes:

- Fmax is the logic-only figure from an out-of-context run (no I/O delays).
- Vivado does not report dynamic power below 1 mW.
- The FPGA's static power is about 20 000 times the ASIC's idle power. This supports the paper's main argument: for an always-on lock, an ASIC beats an FPGA by a wide margin. The FPGA is useful here as a prototyping and verification platform.

Full reports are in `syn/reports/`.

![Placement on the xc7z020 fabric](docs/device_placement.png)

Placement after P&R: the design uses 10 (paper) / 13 (hardened) of the 13 300 slices. `write_device_image` is not supported for Zynq parts, so `syn/images.tcl` dumps the placement to CSV and `scripts/plot_device.py` draws it. The same script exports the post-synthesis schematics: `docs/schematic_paper.png`, `docs/schematic_hardened.png`.

## Cross-check with open-source tools

To show that the results do not depend on one vendor's tool, the same RTL and testbench were also run with three independent open-source tools (`scripts/run_sim_oss.sh`, run under WSL 2 / Ubuntu).

| Check | Tool | paper | hardened |
|---|---|---|---|
| Self-checking testbench (T0–T9) | Icarus Verilog 12.0 | 196 637 checks, 0 errors | 196 641 checks, 0 errors |
| Same testbench | Vivado xsim 2026.1 | 196 637 checks, 0 errors | 196 641 checks, 0 errors |
| Lint, all warnings (`-Wall`) | Verilator 5.032 | 0 warnings | 0 warnings |
| Flip-flops (7-series) | Yosys 0.52 `synth_xilinx` / Vivado | 23 / 23 | 36 / 36 |
| LUTs (7-series) | Yosys 0.52 `synth_xilinx` / Vivado | 32 / 26 | 40 / 25 |
| Generic gates + FFs | Yosys 0.52 `synth` + `abc -g simple` | 106 cells | 148 cells |

- Both simulators print the same check counts, metrics and attack results, so the verification result is not specific to xsim.
- Verilator first flagged two observation-only signals (`load`, `match_nib`) that are wired out for the waveforms but not used by the top logic. They are now waived explicitly in `rtl/hexlock_top.v`; the logic is unchanged.
- The register counts agree exactly. Yosys uses more LUTs because its 7-series mapping is less aggressive than Vivado's; the Vivado figures remain the reference.

## ASIC implementation (open-source flow, SkyWater SKY130A)

The same RTL was also taken from RTL to GDS with OpenLane (Yosys, OpenROAD, Magic, Netgen) and the open SKY130A 130 nm PDK, under WSL 2 (`asic/run_openlane.sh`, `asic/config.json`). Clock 50 ns (20 MHz, the paper's simulation clock), die 110 × 110 µm.

| | paper | hardened |
|---|---|---|
| Standard cells (after synthesis) | 94 | 142 |
| Cell area | 1 245 µm² | 1 831 µm² |
| Magic DRC / Netgen LVS / antenna | 0 / 0 / 0 | 0 / 0 / 0 |
| Timing at 20 MHz | met | met |
| Total power at 20 MHz (OpenSTA, default activity) | 86.9 µW | 100 µW |
| Leakage | 1.4 nW | 1.9 nW |

![SKY130 layout, hardened](docs/asic_layout_hardened.png)

- The paper's chip is a 180 nm full-custom design; this is 130 nm standard cells. Area and power are therefore not directly comparable; they only give a sense of scale.
- GDS files are in `asic/gds/`; `asic/render_gds.py` renders them with KLayout.

## Report

A short IEEE conference-style report (aim, architecture, the problems found while implementing from the paper and their fixes, verification, FPGA results, and a comparison of the paper's 180 nm full-custom chip with our SKY130 ASIC) is in `report/`:

- English: [`report/hexlock_report.pdf`](report/hexlock_report.pdf)
- Turkish: [`report/hexlock_rapor.pdf`](report/hexlock_rapor.pdf)

Build with `pdflatex` from inside `report/`.

## How to run

Requires Vivado (2026.1 used here; any recent version should work).

```bat
scripts\run_sim.bat                          :: simulation, both configurations
python scripts\plot_wave.py sim\wave_paper.vcd docs\wave_paper.png "title"
cd syn && vivado -mode batch -source build.tcl   :: synthesis + P&R + reports
```

Open-source cross-check (Linux or WSL with `iverilog`, `verilator`, `yosys`):

```sh
bash scripts/run_sim_oss.sh
```

## License

MIT. The paper itself is © IEEE and is not included.
