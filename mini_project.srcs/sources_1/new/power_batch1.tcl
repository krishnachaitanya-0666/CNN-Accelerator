# ---- edit if your testbench top / instance name is different ----
set strip cnn_accelerator_tb_image/uut
# -----------------------------------------------------------------

# {saif_file  checkpoint  report_file}
set jobs {
    {img1.saif   impl_18x18.dcp  power_img1.rpt}
    {img2.saif   impl_20x20.dcp  power_img2.rpt}
    {img3.saif   impl_23x23.dcp  power_img3.rpt}
    {img4.saif   impl_36x36.dcp  power_img4.rpt}
    {img5.saif   impl_32x32.dcp  power_img5.rpt}
    {img6.saif   impl_41x41.dcp  power_img6.rpt}
    {img7.saif   impl_30x30.dcp  power_img7.rpt}
    {img8.saif   impl_23x23.dcp  power_img8.rpt}
    {img9.saif   impl_43x43.dcp  power_img9.rpt}
    {img10.saif  impl_16x16.dcp  power_img10.rpt}
    {img11.saif  impl_22x22.dcp  power_img11.rpt}
}

foreach job $jobs {
    lassign $job saif dcp rpt
    puts "=============== $saif with $dcp ==============="

    if {![file exists $saif]} { puts "SKIPPED: $saif not found"; continue }
    if {![file exists $dcp]}  { puts "SKIPPED: $dcp not found";  continue }
    if {[file size $saif] < 2000} { puts "SKIPPED: $saif is nearly empty (capture failed)"; continue }

    if {[catch {open_checkpoint $dcp} err]} { puts "SKIPPED: cannot open $dcp : $err"; continue }

    reset_switching_activity -all
    if {[catch {read_saif $saif -strip_path $strip} err]} {
        puts "WARNING: read_saif failed for $saif : $err"
    }
    if {[catch {report_power -file $rpt} err]} {
        puts "WARNING: report_power failed : $err"
    } else {
        puts "WROTE $rpt"
    }
    catch {close_design}
}
puts "ALL DONE"