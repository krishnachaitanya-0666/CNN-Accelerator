# batch_79_100.tcl -- images 79 to 100
# Run from the Vivado Tcl shell:   source batch_79_100.tcl
set ::PROJ_DIR "C:/Users/CHAITU/Mini_project/mini_project.srcs/sources_1/new"
cd $::PROJ_DIR
source batch_common.tcl

# image numbers only - each picture's size is read from the .jpg itself
run_batch 79_100 {
    79 80 81 82 83 84 85 86 87 88 89
    90 91 92 93 94 95 96 97 98 99 100
}
