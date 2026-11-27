foreach {dcp rpt} {
    impl_41x41.dcp power_img1.rpt
    impl_20x20.dcp power_img2.rpt
    impl_23x23.dcp power_img3.rpt
    impl_36x36.dcp power_img4.rpt
    impl_32x32.dcp power_img5.rpt
    impl_41x41.dcp power_img6.rpt
    impl_30x30.dcp power_img7.rpt
    impl_23x23.dcp power_img8.rpt
    impl_43x43.dcp power_img9.rpt
    impl_16x16.dcp power_img10.rpt
    impl_22x22.dcp power_img11.rpt
} {
    open_checkpoint $dcp
    create_clock -period 10.000 -name clk [get_ports clk]
    report_power -file $rpt
    close_design
}