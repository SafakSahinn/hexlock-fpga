# Exports pictures of the implemented design (device placement + schematic)
# for both configurations into docs/.
# Usage (from the repository root):  vivado -mode gui -source syn/images.tcl
# (the schematic is drawn by the GUI; the window closes itself when done)
# write_device_image is not supported for Zynq parts, so the placement is dumped
# to CSV instead and drawn by scripts/plot_device.py.
set part xc7z020clg400-1
set root [file normalize [file dirname [info script]]/..]
set srcs [glob $root/rtl/*.v]

foreach cfg {0 1} {
    set name [expr {$cfg ? "hardened" : "paper"}]
    create_project -in_memory -part $part
    read_verilog $srcs
    synth_design -top hexlock_top -part $part -mode out_of_context -generic HARDENED=$cfg
    create_clock -name clk -period 4.000 [get_ports clk]
    opt_design
    place_design
    route_design
    set fh [open $root/syn/reports/placement_${name}.csv w]
    puts $fh "site,x,y,type,used,cells"
    foreach s [get_sites -filter {SITE_TYPE =~ SLICE*}] {
        set c [get_cells -quiet -of_objects $s]
        puts $fh "$s,[get_property RPM_X $s],[get_property RPM_Y $s],[get_property SITE_TYPE $s],[expr {[llength $c] > 0}],[llength $c]"
    }
    close $fh
    catch {show_schematic [get_cells]}
    catch {write_schematic -force -format pdf -orientation landscape -scope all $root/docs/schematic_${name}.pdf} e2
    puts "IMG schematic $name: $e2"
    close_project
}
exit
