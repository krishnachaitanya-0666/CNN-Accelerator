open_checkpoint impl.dcp
proc do_power {img_num} {
	reset_switching_activity -all
	read_saif "switching_img${img_num}.saif"
	report_power -file "power_img${img_num}.rpt"
	puts "Done power_img${img_num}.rpt"
}
