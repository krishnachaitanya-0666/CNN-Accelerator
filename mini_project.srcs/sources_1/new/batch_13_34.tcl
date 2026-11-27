# batch_13_34.tcl -- images 13 to 34
# Run from the Vivado Tcl shell:   source batch_13_34.tcl
set ::PROJ_DIR "C:/Users/CHAITU/Mini_project/mini_project.srcs/sources_1/new"
cd $::PROJ_DIR
source batch_common.tcl

# image numbers only - each picture's size is read from the .jpg itself
run_batch 13_34 {
    13 14 15 16 17 18 19 20 21 22 23
    24 25 26 27 28 29 30 31 32 33 34
}
