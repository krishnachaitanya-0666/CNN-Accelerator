# Usage: vivado -mode batch -source implement_per_size.tcl -tclargs <IMG_H> <IMG_W>
set img_h [lindex $argv 0]
set img_w [lindex $argv 1]
set tag   "${img_h}x${img_w}"

read_verilog cnn_accelerator_top.v
synth_design -top cnn_accelerator_top -part xc7a100tcsg324-1 \
    -generic IMG_H=$img_h -generic IMG_W=$img_w

opt_design
place_design
route_design

report_utilization -file "utilization_${tag}.rpt"
write_checkpoint -force "impl_${tag}.dcp"

puts "Done: impl_${tag}.dcp and utilization_${tag}.rpt"