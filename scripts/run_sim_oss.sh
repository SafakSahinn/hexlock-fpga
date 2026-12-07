#!/usr/bin/env bash
# Cross-checks the design with open-source tools (independent of Vivado):
#   1. Icarus Verilog runs the same self-checking testbench in both configurations.
#   2. Verilator lints the RTL with all warnings enabled.
#   3. Yosys synthesizes the RTL to generic gates and to Xilinx 7-series cells.
# Usage (from the repository root, e.g. inside WSL): bash scripts/run_sim_oss.sh
set -euo pipefail
RTL="rtl/hexlock_ctrl.v rtl/hexlock_regbank.v rtl/hexlock_verify.v rtl/hexlock_failcnt.v rtl/hexlock_top.v"
mkdir -p sim_oss

echo "== Icarus Verilog $(iverilog -V 2>&1 | head -1 | cut -d' ' -f4)"
for H in 0 1; do
  iverilog -g2005 -Wall -P tb_hexlock.HARDENED=$H -s tb_hexlock -o sim_oss/tb_h$H.vvp $RTL tb/tb_hexlock.v
  (cd sim_oss && vvp -n tb_h$H.vvp > iverilog_h$H.log)
  grep -E '^(RESULT|METRIC|NOTE|FAIL)' sim_oss/iverilog_h$H.log | sed "s/^/[H=$H] /"
done

echo "== Verilator $(verilator --version | cut -d' ' -f2) lint (-Wall)"
verilator --lint-only -Wall --top-module hexlock_top $RTL 2>&1 | tee sim_oss/verilator_lint.log
echo "lint warnings: $(grep -c '^%Warning' sim_oss/verilator_lint.log || true)"

echo "== Yosys $(yosys -V | cut -d' ' -f2)"
for H in 0 1; do
  yosys -q -p "read_verilog $RTL; chparam -set HARDENED $H hexlock_top; synth -top hexlock_top -flatten; abc -g simple; opt_clean; tee -o sim_oss/yosys_gates_h$H.txt stat" >/dev/null
  yosys -q -p "read_verilog $RTL; chparam -set HARDENED $H hexlock_top; synth_xilinx -top hexlock_top -flatten; tee -o sim_oss/yosys_xilinx_h$H.txt stat" >/dev/null
  echo "[H=$H] generic: $(grep -m1 -i 'cells' sim_oss/yosys_gates_h$H.txt | xargs)  | xilinx: $(grep -E 'LUT|FD' sim_oss/yosys_xilinx_h$H.txt | xargs)"
done
