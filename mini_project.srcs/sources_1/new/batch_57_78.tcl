# batch_57_78.tcl -- images 57 to 78
# Run from the Vivado Tcl shell:   source batch_57_78.tcl
set ::PROJ_DIR "C:/Users/CHAITU/Mini_project/mini_project.srcs/sources_1/new"
cd $::PROJ_DIR
source batch_common.tcl

# image numbers only - each picture's size is read from the .jpg itself
run_batch 57_78 {
    57 58 59 60 61 62 63 64 65 66 67
    68 69 70 71 72 73 74 75 76 77 78
}
