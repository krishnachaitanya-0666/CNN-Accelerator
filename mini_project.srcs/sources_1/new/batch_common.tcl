# batch_common.tcl -- shared procedures. Do NOT run this directly;
# batch_13_34.tcl etc. load it.
#
# Every image is processed at its OWN size (no rounding, no mapping).
# If impl_<H>x<W>.dcp does not exist for that size, it is implemented first.
#
# Before the first batch, run ONCE in a normal Command Prompt in this folder:
#     python get_sizes.py

set ::MIN_SIZE 16
set ::MAX_SIZE 43

# set ::MAKE_PNG 1 before running a batch if you also want output_imgN.png pictures
if {![info exists ::MAKE_PNG]} {
    set ::MAKE_PNG 0
}

proc say {msg} {
    puts $msg
    if {[info exists ::LOGF]} {
        puts $::LOGF $msg
        flush $::LOGF
    }
}

# a simulation snapshot counts as built if its folder holds the kernel files
proc snap_ok {tag} {
    return [expr {[llength [glob -nocomplain "xsim.dir/sim_${tag}/xsimk*"]] > 0}]
}

# size_map.csv lines look like:  image_number,height,width
proc load_size_map {} {
    array unset ::SIZEMAP
    if {![file exists "size_map.csv"]} {
        return 0
    }
    set fh [open "size_map.csv" r]
    while {[gets $fh line] >= 0} {
        set p [split [string trim $line] ","]
        if {[llength $p] == 3} {
            set ::SIZEMAP([lindex $p 0]) [lrange $p 1 2]
        }
    }
    close $fh
    return 1
}

proc get_size {n} {
    if {[info exists ::SIZEMAP($n)]} {
        return $::SIZEMAP($n)
    }
    return ""
}

proc size_ok {h w} {
    return [expr {$h >= $::MIN_SIZE && $h <= $::MAX_SIZE && $w >= $::MIN_SIZE && $w <= $::MAX_SIZE}]
}

# Runs xsim in the background and waits for the result files.
# If xsim does not finish in time, it is killed and tried again.
set ::XSIM_TIMEOUT 180
set ::XSIM_TRIES 2

proc run_xsim {tag n} {
    set done_file "results_img${n}.txt"
    for {set attempt 1} {$attempt <= $::XSIM_TRIES} {incr attempt} {
        file delete -force "output_img${n}.hex" $done_file
        say "  running xsim (try $attempt of $::XSIM_TRIES, waits up to $::XSIM_TIMEOUT s) ..."
        set t0 [clock seconds]
        if {[catch {exec xsim sim_${tag} -R -testplusarg "IFMAP_FILE=ifmap_img${n}.hex" -testplusarg "OUTPUT_FILE=output_img${n}.hex" -testplusarg "RESULTS_FILE=results_img${n}.txt" >& "xsim_img${n}.log" &} pid]} {
            say "  could not start xsim: $pid"
            continue
        }
        set finished 0
        set last_note 0
        while {[clock seconds] - $t0 < $::XSIM_TIMEOUT} {
            after 1000
            if {[file exists $done_file] && [file exists "output_img${n}.hex"]} {
                after 3000
                set finished 1
                break
            }
            set secs [expr {[clock seconds] - $t0}]
            if {$secs - $last_note >= 30} {
                set last_note $secs
                say "    ... still running ($secs s)"
            }
        }
        catch {exec taskkill /F /T /PID [lindex $pid 0]}
        catch {exec taskkill /F /IM xsim.exe}
        catch {exec taskkill /F /IM xsimk.exe}
        if {$finished} {
            say "  xsim finished in [expr {[clock seconds] - $t0 - 3}] s"
            return 1
        }
        say "  xsim did not finish within $::XSIM_TIMEOUT s - stopped it"
    }
    return 0
}

proc run_batch {name images} {
    set ::LOGF [open "batch_${name}_log.txt" w]
    set t0 [clock seconds]
    set simmed {}
    set ok {}
    set failed {}
    say "===== Batch $name : [llength $images] images ====="

    if {![load_size_map]} {
        say "STOP: size_map.csv not found. In a normal Command Prompt, in this folder, run:  python get_sizes.py"
        close $::LOGF
        unset ::LOGF
        return
    }

    say "stopping any leftover simulator processes ..."
    catch {exec taskkill /F /IM xsim.exe}
    catch {exec taskkill /F /IM xsimk.exe}

    # ---------- phase 0: implement every size of this batch that has no implementation yet ----------
    set pairs {}
    foreach n $images {
        set info [get_size $n]
        if {$info == ""} {
            continue
        }
        set h [lindex $info 0]
        set w [lindex $info 1]
        if {![size_ok $h $w]} {
            continue
        }
        set pair [list $h $w]
        if {[lsearch -exact $pairs $pair] < 0} {
            lappend pairs $pair
        }
    }
    set missing {}
    foreach pair $pairs {
        if {![file exists "impl_[lindex $pair 0]x[lindex $pair 1].dcp"]} {
            lappend missing $pair
        }
    }
    say "sizes in this batch: [llength $pairs]   still to implement: [llength $missing]"

    set bad {}
    foreach pair $missing {
        set h [lindex $pair 0]
        set w [lindex $pair 1]
        set tag "${h}x${w}"
        say "implementing ${tag} ... (takes several minutes)"
        catch {exec cmd /c vivado -mode batch -source implement_per_size.tcl -tclargs $h $w} res
        if {[file exists "impl_${tag}.dcp"]} {
            say "implemented ${tag}"
        } else {
            say "FAILED implementation of ${tag} (see vivado.log in this folder)"
            lappend bad $pair
        }
    }

    say "running xvlog ..."
    catch {exec xvlog cnn_accelerator_top.v cnn_accelerator_tb_image.v} res
    say "xvlog finished"

    # ---------- phase 1: image -> hex -> simulation ----------
    foreach n $images {
        if {![file exists "img${n}.jpg"]} {
            say "FAILED img$n : img${n}.jpg not found"
            lappend failed $n
            continue
        }
        set info [get_size $n]
        if {$info == ""} {
            say "FAILED img$n : not in size_map.csv (run: python get_sizes.py)"
            lappend failed $n
            continue
        }
        set h [lindex $info 0]
        set w [lindex $info 1]
        set tag "${h}x${w}"
        say "--- img$n : ${tag} ---"

        if {![size_ok $h $w]} {
            say "FAILED img$n : size ${tag} is outside the $::MIN_SIZE-$::MAX_SIZE range the design works for"
            lappend failed $n
            continue
        }
        if {[lsearch -exact $bad [list $h $w]] >= 0 || ![file exists "impl_${tag}.dcp"]} {
            say "FAILED img$n : no implementation for ${tag}"
            lappend failed $n
            continue
        }

        if {![snap_ok $tag]} {
            say "  elaborating sim_${tag} (xelab) ..."
            catch {file delete -force "xsim.dir/sim_${tag}"}
            catch {exec xelab cnn_accelerator_tb_image -s sim_${tag} -generic_top IMG_H=$h -generic_top IMG_W=$w -L unisims_ver -L simprims_ver -L unimacro_ver --debug typical} res
            if {![snap_ok $tag] && ![string match "*Built simulation snapshot*" $res]} {
                say "FAILED img$n : elaboration of sim_${tag} failed"
                lappend failed $n
                continue
            }
        }

        file delete -force "ifmap_img${n}.hex" "output_img${n}.hex" "results_img${n}.txt"

        say "  converting image to hex ..."
        catch {exec python image_to_hex.py "img${n}.jpg" "ifmap_img${n}.hex" $h $w} res
        if {![file exists "ifmap_img${n}.hex"]} {
            say "FAILED img$n : image_to_hex.py failed : $res"
            lappend failed $n
            continue
        }

        if {![run_xsim $tag $n]} {
            say "FAILED img$n : xsim did not finish for size ${tag} (details in xsim_img${n}.log)"
            lappend failed $n
            continue
        }

        if {$::MAKE_PNG} {
            say "  making output_img${n}.png ..."
            catch {exec python hex_to_img.py $n} res
        }

        say "img$n simulated OK"
        lappend simmed [list $n $h $w]
        set fh [open "sizes_used.csv" a]
        puts $fh "$n,$h,$w"
        close $fh
    }

    # ---------- phase 2: power reports ----------
    # Vectorless power depends only on the implemented design (its size),
    # so each size is analysed once and its report is copied to every image of that size.
    say "===== power reports ====="
    set done_pairs {}
    foreach item $simmed {
        set pair [list [lindex $item 1] [lindex $item 2]]
        if {[lsearch -exact $done_pairs $pair] < 0} {
            lappend done_pairs $pair
        }
    }

    foreach pair $done_pairs {
        set h [lindex $pair 0]
        set w [lindex $pair 1]
        set tag "${h}x${w}"
        set rpt "power_size_${tag}.rpt"
        if {![file exists $rpt]} {
            say "computing power for ${tag} ..."
            if {[catch {
                open_checkpoint "impl_${tag}.dcp"
                create_clock -period 10.000 -name clk [get_ports clk]
                report_power -file $rpt
                close_design
            } err]} {
                say "FAILED power for ${tag} : $err"
                catch {close_design}
            }
        }
        if {![file exists $rpt]} {
            continue
        }
        foreach item $simmed {
            if {[lindex $item 1] == $h && [lindex $item 2] == $w} {
                set n [lindex $item 0]
                file copy -force $rpt "power${n}.rpt"
                lappend ok $n
            }
        }
    }

    foreach item $simmed {
        set n [lindex $item 0]
        if {[lsearch -exact $ok $n] < 0} {
            lappend failed $n
        }
    }

    set mins [expr {([clock seconds] - $t0) / 60.0}]
    say "===== Batch $name finished in [format %.1f $mins] min ====="
    say "OK     : [llength $ok] images"
    say "FAILED : [llength $failed] images  $failed"
    say "Log saved to batch_${name}_log.txt"
    close $::LOGF
    unset ::LOGF
}