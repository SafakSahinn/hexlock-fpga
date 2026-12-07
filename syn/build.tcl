# Out-of-context synthesis + place & route of hexlock_top for the PYNQ-Z2
# device (xc7z020clg400-1), in both configurations.
# Usage (from the repository root):  vivado -mode batch -source syn/build.tcl
set part xc7z020clg400-1
set root [file normalize [file dirname [info script]]/..]
set out  $root/syn/reports
file mkdir $out
set srcs [glob $root/rtl/*.v]

foreach cfg {0 1} {
    set name [expr {$cfg ? "hardened" : "paper"}]
    create_project -in_memory -part $part
    read_verilog $srcs
    synth_design -top hexlock_top -part $part -mode out_of_context -generic HARDENED=$cfg
    # tight clock to find Fmax (4 ns = 250 MHz)
    create_clock -name clk -period 4.000 [get_ports clk]
    opt_design
    place_design
    route_design
    report_utilization       -file $out/${name}_utilization.rpt
    report_timing_summary    -file $out/${name}_timing.rpt
    set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
    set fmax [expr {1000.0 / (4.000 - $wns)}]
    # power at 20 MHz, the paper's simulation clock, default toggle rates
    create_clock -name clk -period 50.000 [get_ports clk]
    report_power             -file $out/${name}_power_20MHz.rpt
    set p [report_power -return_string]
    regexp {Total On-Chip Power \(W\)\s*\|\s*([0-9.]+)} $p -> ptot
    regexp {Dynamic \(W\)\s*\|\s*([0-9.]+)} $p -> pdyn
    set lut [llength [get_cells -hier -filter {PRIMITIVE_GROUP == LUT}]]
    set ff  [llength [get_cells -hier -filter {PRIMITIVE_GROUP == FLOP_LATCH}]]
    set fh [open $out/summary.txt a]
    puts $fh [format "%-9s LUT=%d FF=%d WNS@4ns=%.3f Fmax=%.1fMHz Ptotal@20MHz=%sW Pdyn=%sW" \
              $name $lut $ff $wns $fmax $ptot $pdyn]
    close $fh
    close_project
}
