## timing_reports.tcl - synthesis, implementation and timing reports for one FPGA.
##
## NOT EXECUTED. Vivado is not installed on the machine where this file was
## written. The commands follow the Vivado Tcl reference from memory; check the
## switch names against your Vivado version before relying on the result.
##
## Usage (normally called by vivado/run_vivado.sh):
##   vivado -mode batch -source vivado/timing_reports.tcl \
##          -tclargs <master|client> <output-dir> [--timesim] [--synth-only]
##
## Writes into <output-dir>:
##   <which>_timing_summary.rpt     report_timing_summary after route
##   <which>_timing_paths.rpt       report_timing for the paths that show the pad
##                                  buffers; read by vivado/parse_timing_reports.py
##   <which>_clock_interaction.rpt  report_clock_interaction
##   <which>_cdc.rpt                report_cdc
##   <which>_check_timing.rpt       check_timing (unconstrained ports and paths)
##   <which>_utilization.rpt        report_utilization
##   <which>_post_route.dcp         checkpoint
##   with --timesim:  <which>_timesim.vhd, <which>_slow.sdf, <which>_fast.sdf
##
## Part: XC7A15T-1CSG324C on the Trenz TE0725 module.

set part xc7a15tcsg324-1

if {[llength $argv] < 2} {
    puts "usage: vivado -mode batch -source timing_reports.tcl -tclargs <master|client> <output-dir> \[--timesim\] \[--synth-only\]"
    exit 2
}
set which  [lindex $argv 0]
set outdir [file normalize [lindex $argv 1]]
set want_timesim    [expr {[lsearch -exact $argv --timesim] >= 0}]
set want_synth_only [expr {[lsearch -exact $argv --synth-only] >= 0}]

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
    }
    client {
        set top  s100_client_main
        set dir  [file join $repo s100-bus-client-fpga]
        set srcs [list s100_client_bus_control.vhdl s100_client_dma_cycle.vhdl \
                       s100_client_bus_interface.vhdl personality_ram4a4.vhdl \
                       s100_client_main.vhdl]
        set xdc  te0725_s100_client_rev2.xdc
        set p2p_from {f_pdbin f_phlda}
        set p2p_to   {ls_di_tx_oe_n ls_ctl_tx_oe_n}
    }
    default {
        puts "error: first argument must be master or client, got '$which'"
        exit 2
    }
}

file mkdir $outdir
set prefix [file join $outdir $which]

foreach f $srcs {
    read_vhdl -vhdl2008 [file join $dir $f]
}
read_xdc [file join $dir $xdc]

## ---------------------------------------------------------------- synthesis
synth_design -top $top -part $part
write_checkpoint -force ${prefix}_post_synth.dcp
report_utilization -file ${prefix}_utilization_synth.rpt
if {$want_synth_only} {
    report_timing_summary -delay_type min_max -file ${prefix}_timing_summary.rpt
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

## Paths with a pad buffer at the start or the end. min_max prints every path
## twice: "Max at Slow Process Corner" and "Min at Fast Process Corner". The
## parser takes the IBUF/OBUF cell delays from these blocks. -unconstrained
## lists paths that the XDC does not constrain; without it a port that has no
## set_input_delay/set_output_delay would not appear at all.
set rpt ${prefix}_timing_paths.rpt
file delete -force $rpt
report_timing -from [all_inputs]    -to [all_registers] -delay_type min_max \
    -max_paths 200 -unique_pins -unconstrained -append -file $rpt
report_timing -from [all_registers] -to [all_outputs]   -delay_type min_max \
    -max_paths 200 -unique_pins -unconstrained -append -file $rpt
report_timing -from [get_ports $p2p_from] -to [get_ports $p2p_to] \
    -delay_type min_max -max_paths 50 -unique_pins -append -file $rpt

## ----------------------------------------------------- timing simulation
if {$want_timesim} {
    write_vhdl -mode timesim -force ${prefix}_timesim.vhd
    write_sdf  -mode timesim -process_corner slow -force ${prefix}_slow.sdf
    write_sdf  -mode timesim -process_corner fast -force ${prefix}_fast.sdf
}

puts "timing_reports.tcl: $which done, reports in $outdir"
