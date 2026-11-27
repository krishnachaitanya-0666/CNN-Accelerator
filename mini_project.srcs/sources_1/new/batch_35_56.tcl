# batch_35_56.tcl -- images 35 to 56
# Run from the Vivado Tcl shell:   source batch_35_56.tcl
set ::PROJ_DIR "C:/Users/CHAITU/Mini_project/mini_project.srcs/sources_1/new"
cd $::PROJ_DIR
source batch_common.tcl

# image numbers only - each picture's size is read from the .jpg itself
run_batch 35_56 {
    35 36 37 38 39 40 41 42 43 44 45
    46 47 48 49 50 51 52 53 54 55 56
}
