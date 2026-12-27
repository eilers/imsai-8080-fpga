## client_iob_post_synth.tcl - pack live client strobe registers into the IOB
## (input/output block) after synthesis.
##
## Same rule as vivado/timing_reports.tcl: set IOB TRUE on f_psync_o, f_pdbin_o
## and f_pwr_n_o only when the pad is still driven by a flop. A constant pad
## raises Place 30-722 if IOB is forced TRUE. The default client build leaves
## f_pwr_n_o constant.
##
## Attach this file as STEPS.SYNTH_DESIGN.TCL.POST on the client synth_1 run.
## The design is already open when Vivado sources this script.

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
        puts "client_iob_post_synth.tcl: $p is constant, IOB packing skipped"
        continue
    }
    set_property IOB TRUE [get_ports $p]
    puts "client_iob_post_synth.tcl: IOB TRUE on $p"
}
