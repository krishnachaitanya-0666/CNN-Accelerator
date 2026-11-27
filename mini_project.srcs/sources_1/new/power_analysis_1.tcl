# Usage: vivado -mode batch -source power_analysis.tcl -tclargs <saif_file> <power_file> <img_h> <img_w>
set saif_file  [lindex $argv 0]
set power_file [lindex $argv 1]
set img_h      [lindex $argv 2]
set img_w      [lindex $argv 3]
set tag        "${img_h}x${img_w}"

open_checkpoint "impl_${tag}.dcp"
read_saif -strip_path cnn_accelerator_tb_image/uut $saif_file
report_power -file $power_file
close_design
