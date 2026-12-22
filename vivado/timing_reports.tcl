## timing_reports.tcl - synthesis, implementation and timing reports for one FPGA.
##
## Vivado 2022.2 is installed on Stefan's Bazzite machine as Flathub package
## com.github.corna.Vivado. The documented start is
## flatpak run com.github.corna.Vivado. On 22 December 2026 this script ran for
## the master, the default client, and the SIO-2 client configurations.
## report_io, DRC, and CDC results are in vivado/REMAINING_CHECKS.md.
##
## Usage (normally called by vivado/run_vivado.sh):
##   vivado -mode batch -source vivado/timing_reports.tcl \
##          -tclargs <master|client> <output-dir> [--timesim] [--synth-only] \
##                   [--generic NAME=VALUE ...]
##
## --generic NAME=VALUE (client only, repeatable) overrides a top-level generic.
## The client always starts from the default configuration
## ENABLE_RAM=true ENABLE_SIO2=false ENABLE_BOOTROM=false; a --generic option
## replaces the value of the same name or adds a further generic (for example
## --generic ENABLE_SIO2=true for the serial configuration). run_vivado.sh builds
## these options from the environment variable VIVADO_GENERICS. Boolean values are
## written true/false. The 22 December 2026 runs accepted the default client
## generics ENABLE_RAM true ENABLE_SIO2 false ENABLE_BOOTROM false, and the
## SIO-2 generics ENABLE_SIO2=true and ADP_FORCE_ENABLE=true.
##
## Writes into <output-dir>:
##   <which>_timing_summary.rpt     report_timing_summary after route
##   <which>_timing_paths.rpt       report_timing for the paths that show the pad
##                                  buffers; read by vivado/parse_timing_reports.py
##   <which>_clock_interaction.rpt  report_clock_interaction
##   <which>_cdc.rpt                report_cdc
##   <which>_check_timing.rpt       check_timing (unconstrained ports and paths)
##   <which>_utilization.rpt        report_utilization
##   <which>_drc.rpt                report_drc (after route; <which>_drc_synth.rpt after synthesis)
##   <which>_io.rpt                 report_io (pin, IOSTANDARD, pull type, drive, slew per port)
##   <which>_methodology.rpt        report_methodology
##   <which>_post_route.dcp         checkpoint
##   <which>.bit                    bitstream after route
##   with --timesim:  <which>_timesim.vhd, <which>_slow.sdf, <which>_fast.sdf
##
## Part: XC7A15T-1CSG324C on the Trenz TE0725 module.

set part xc7a15tcsg324-1

if {[llength $argv] < 2} {
    puts "usage: vivado -mode batch -source timing_reports.tcl -tclargs <master|client> <output-dir> \[--timesim\] \[--synth-only\] \[--generic NAME=VALUE ...\]"
    exit 2
}
set which  [lindex $argv 0]
set outdir [file normalize [lindex $argv 1]]
set want_timesim    [expr {[lsearch -exact $argv --timesim] >= 0}]
set want_synth_only [expr {[lsearch -exact $argv --synth-only] >= 0}]

## Generic overrides given on the command line (--generic NAME=VALUE).
set generic_overrides [dict create]
for {set i 2} {$i < [llength $argv]} {incr i} {
    set a [lindex $argv $i]
    if {$a eq "--generic"} {
        incr i
        set kv [lindex $argv $i]
        if {![regexp {^([A-Za-z_][A-Za-z0-9_]*)=(.+)$} $kv -> gname gval]} {
            puts "error: --generic needs NAME=VALUE, got '$kv'"
            exit 2
        }
        dict set generic_overrides $gname $gval
    } elseif {$a ne "--timesim" && $a ne "--synth-only"} {
        puts "error: unknown option '$a'"
        exit 2
    }
}

set repo [file normalize [file join [file dirname [info script]] ..]]

switch -exact -- $which {
    master {
        set top  main
        set dir  [file join $repo s100-bus-master-fpga]
        ## compile order: package first
        set srcs [list s100_pkg.vhdl s100_master.vhdl s100_application.vhdl main.vhdl]
        set xdc  te0725_s100.xdc
        ## Pin-to-pin paths with their own limits in the XDC
        set p2p_from {f_ssw_dsb_n}
        set p2p_to   {f_d[*]}
        set generics [dict create]
    }
    client {
        set top  s100_client_main
        set dir  [file join $repo s100-bus-client-fpga]
        ## Same file set and order as sim/run_cosim.sh. All personalities are read
        ## whatever the generics say, because the generics select them at elaboration.
        set srcs [list s100_client_bus_control.vhdl s100_client_dma_cycle.vhdl \
                       s100_client_bus_interface.vhdl personality_ram4a4.vhdl \
                       s100_slave_sync.vhdl usart8251.vhdl personality_sio2.vhdl \
                       bootrom_image_pkg.vhdl personality_bootrom.vhdl \
                       s100_client_main.vhdl]
        ## Default configuration (RAM 4A-4 personality only).
        set generics [dict create ENABLE_RAM true ENABLE_SIO2 false ENABLE_BOOTROM false]
        set xdc  te0725_s100_client_rev2.xdc
        set p2p_from {f_pdbin f_phlda}
        set p2p_to   {ls_di_tx_oe_n ls_ctl_tx_oe_n}
    }
    default {
        puts "error: first argument must be master or client, got '$which'"
        exit 2
    }
}

foreach {gname gval} $generic_overrides {
    dict set generics $gname $gval
}
if {$which eq "master" && [dict size $generics] > 0} {
    puts "error: --generic is only supported for the client top level"
    exit 2
}
set generic_args {}
foreach {gname gval} $generics {
    lappend generic_args -generic ${gname}=${gval}
}
puts "timing_reports.tcl: top $top, generics: [expr {[dict size $generics] ? $generics : {(none)}}]"

file mkdir $outdir
set prefix [file join $outdir $which]

foreach f $srcs {
    read_vhdl -vhdl2008 [file join $dir $f]
}
read_xdc [file join $dir $xdc]

## ---------------------------------------------------------------- synthesis
synth_design -top $top -part $part {*}$generic_args
## Pack live strobe registers into the IOB so clock-pin to pad can meet 9 ns.
## Skip constant pads: IOB TRUE on those raises Place 30-722.
if {$which eq "client"} {
    foreach p {f_psync_o f_pdbin_o f_pwr_n_o} {
        set obufs [get_cells -quiet -of_objects [get_nets -of_objects [get_ports $p]] -filter {REF_NAME =~ OBUF*}]
        if {[llength $obufs] == 0} {
            continue
        }
        set inet [get_nets -quiet -of_objects [get_pins -quiet [lindex $obufs 0]/I]]
        if {$inet eq ""} {
            continue
        }
        set ntype [get_property TYPE $inet]
        if {$ntype eq "GROUND" || $ntype eq "POWER"} {
            puts "timing_reports.tcl: $p is constant, IOB packing skipped"
            continue
        }
        set_property IOB TRUE [get_ports $p]
        puts "timing_reports.tcl: IOB TRUE on $p"
    }
}
write_checkpoint -force ${prefix}_post_synth.dcp
report_utilization -file ${prefix}_utilization_synth.rpt
## FSM encoding is printed by synthesis, not by the timing reports. Copy those
## lines out of vivado.log when the log is beside the run.
set fsm_rpt ${prefix}_fsm_encoding.rpt
set fsm_fd [open $fsm_rpt w]
puts $fsm_fd "FSM encoding lines from the synthesis log."
puts $fsm_fd "VHDL attribute fsm_encoding is a request. These lines are what synthesis chose."
set fsm_log ""
foreach cand [list vivado.log [file join $outdir vivado.log] [file join [pwd] vivado.log]] {
    if {[file exists $cand]} {
        set fsm_log $cand
        break
    }
}
if {$fsm_log eq ""} {
    puts $fsm_fd "vivado.log was not found. The encoding was not read."
} else {
    set log_fd [open $fsm_log r]
    set fsm_hits 0
    while {[gets $log_fd line] >= 0} {
        if {[string match -nocase "*FSM*" $line] || [string match -nocase "*fsm_encoding*" $line]} {
            puts $fsm_fd $line
            incr fsm_hits
        }
    }
    close $log_fd
    puts $fsm_fd "lines matched: $fsm_hits"
    puts $fsm_fd "log: $fsm_log"
}
close $fsm_fd
puts "timing_reports.tcl: wrote $fsm_rpt"
## Optional reports: a failure to run one of them is printed, not fatal.
proc try_report {label script} {
    if {[catch {uplevel 1 $script} msg]} {
        puts "WARNING: $label failed: $msg"
    }
}
try_report drc_synth     {report_drc -file ${prefix}_drc_synth.rpt}
try_report io_synth      {report_io  -file ${prefix}_io_synth.rpt}
if {$want_synth_only} {
    report_timing_summary -delay_type min_max -report_unconstrained -file ${prefix}_timing_summary.rpt
    check_timing -verbose -file ${prefix}_check_timing.rpt
    exit 0
}

## ---------------------------------------------------------- implementation
opt_design
place_design
route_design
write_checkpoint -force ${prefix}_post_route.dcp

## ------------------------------------------------------------------ reports
report_timing_summary -delay_type min_max -max_paths 20 -report_unconstrained \
    -file ${prefix}_timing_summary.rpt
report_utilization -file ${prefix}_utilization.rpt
report_clock_interaction -delay_type min_max -file ${prefix}_clock_interaction.rpt
report_cdc -details -file ${prefix}_cdc.rpt
check_timing -verbose -file ${prefix}_check_timing.rpt
try_report drc         {report_drc -file ${prefix}_drc.rpt}
try_report io          {report_io  -file ${prefix}_io.rpt}
try_report methodology {report_methodology -file ${prefix}_methodology.rpt}

## Paths with a pad buffer at the start or the end. min_max prints every path
## twice: "Max at Slow Process Corner" and "Min at Fast Process Corner". The
## parser takes the IBUF/OBUF cell delays from these blocks. Vivado 2022.2
## report_timing has no -unconstrained switch: unconstrained paths are included
## by default, and -no_report_unconstrained hides them. False-path I/O is
## reported separately with -user_ignored so the pad buffers still appear.
set rpt ${prefix}_timing_paths.rpt
file delete -force $rpt
report_timing -from [all_inputs]    -to [all_registers] -delay_type min_max \
    -max_paths 200 -unique_pins -append -file $rpt
report_timing -from [all_registers] -to [all_outputs]   -delay_type min_max \
    -max_paths 200 -unique_pins -append -file $rpt
report_timing -from [all_inputs]    -to [all_registers] -delay_type min_max \
    -max_paths 200 -unique_pins -user_ignored -append -file $rpt
report_timing -from [all_registers] -to [all_outputs]   -delay_type min_max \
    -max_paths 200 -unique_pins -user_ignored -append -file $rpt
report_timing -from [get_ports $p2p_from] -to [get_ports $p2p_to] \
    -delay_type min_max -max_paths 50 -unique_pins -append -file $rpt

write_bitstream -force ${prefix}.bit

## ----------------------------------------------------- timing simulation
if {$want_timesim} {
    write_vhdl -mode timesim -force ${prefix}_timesim.vhd
    write_sdf  -mode timesim -process_corner slow -force ${prefix}_slow.sdf
    write_sdf  -mode timesim -process_corner fast -force ${prefix}_fast.sdf
}

puts "timing_reports.tcl: $which done, reports in $outdir"
