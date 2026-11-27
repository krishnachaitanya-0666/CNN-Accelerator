# Usage: vivado -mode batch -source power_size.tcl -tclargs <IMG_H> <IMG_W>
# Vectorless power report for one implemented size -> power_size_<H>x<W>.rpt
set h [lindex $argv 0]
set w [lindex $argv 1]

open_checkpoint "impl_${h}x${w}.dcp"
create_clock -period 10.000 -name clk [get_ports clk]
report_power -file "power_size_${h}x${w}.rpt"
close_design
