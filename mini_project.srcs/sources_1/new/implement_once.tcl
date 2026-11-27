read_verilog cnn_accelerator_top.v
read_xdc constraints.xdc
synth_design -top cnn_accelerator_top -part xc7a100tcsg324-1

opt_design
place_design
route_design

report_utilization -file utilization.rpt
report_timing_summary -file timing.rpt

write_checkpoint -force impl.dcp

puts "===================================="
puts "SYNTHESIS + IMPLEMENTATION COMPLETE"
puts "Check utilization.rpt and timing.rpt"
puts "===================================="