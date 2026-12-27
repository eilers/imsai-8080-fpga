## create_projects.tcl - write saved Vivado GUI projects for the master and
## the default revision 2 client.
##
## vivado/timing_reports.tcl synthesizes in memory and does not write a .xpr
## file. This script writes two projects that the Vivado GUI (graphical user
## interface) can open. Source lists, part, tops, constraints and the default
## client generics match vivado/timing_reports.tcl.
##
## Usage:
##   vivado -mode batch -source vivado/create_projects.tcl -tclargs <output-dir>
##
## Writes:
##   <output-dir>/s100_bus_master/s100_bus_master.xpr
##   <output-dir>/s100_bus_client/s100_bus_client.xpr
##
## The projects reference the VHDL (VHSIC Hardware Description Language) and
## XDC (Xilinx Design Constraints) files in this repository. They do not copy
## those files. Testbenches and the revision 1 files s100_client_ram.vhdl and
## te0725_s100_client.xdc are not added.
##
## Part: xc7a15tcsg324-1 (XC7A15T-1CSG324C on the Trenz TE0725).
## Master top: main, constraints s100-bus-master-fpga/te0725_s100.xdc.
## Client top: s100_client_main, constraints
## s100-bus-client-fpga/te0725_s100_client_rev2.xdc.
## Default client generics: ENABLE_RAM=true ENABLE_SIO2=false ENABLE_BOOTROM=false.

set part xc7a15tcsg324-1

if {[llength $argv] < 1} {
    puts "usage: vivado -mode batch -source create_projects.tcl -tclargs <output-dir>"
    exit 2
}

set repo    [file normalize [file join [file dirname [info script]] ..]]
set outroot [file normalize [lindex $argv 0]]
set iob_tcl [file join $repo vivado client_iob_post_synth.tcl]
file mkdir $outroot

proc add_vhdl_2008 {paths} {
    foreach f $paths {
        if {![file exists $f]} {
            puts "error: missing source $f"
            exit 1
        }
        add_files -norecurse $f
        set_property file_type {VHDL 2008} [get_files $f]
    }
}

proc create_one {name top srcs xdc generics post_synth} {
    global part outroot
    set projdir [file join $outroot $name]
    file mkdir $projdir
    create_project -force $name $projdir -part $part
    set_property target_language VHDL [current_project]
    set_property simulator_language VHDL [current_project]
    add_vhdl_2008 $srcs
    if {![file exists $xdc]} {
        puts "error: missing constraints $xdc"
        exit 1
    }
    add_files -fileset constrs_1 -norecurse $xdc
    set_property top $top [current_fileset]
    if {[llength $generics] > 0} {
        set_property generic $generics [get_filesets sources_1]
    }
    update_compile_order -fileset sources_1
    if {$post_synth ne ""} {
        if {![file exists $post_synth]} {
            puts "error: missing post-synthesis Tcl $post_synth"
            exit 1
        }
        add_files -fileset utils_1 -norecurse $post_synth
        set_property STEPS.SYNTH_DESIGN.TCL.POST $post_synth [get_runs synth_1]
    }
    puts "create_projects.tcl: wrote [file join $projdir ${name}.xpr]"
    puts "create_projects.tcl:   part $part top $top xdc $xdc"
    if {[llength $generics] > 0} {
        puts "create_projects.tcl:   generic $generics"
    }
    close_project
}

set master_dir [file join $repo s100-bus-master-fpga]
set master_srcs [list \
    [file join $master_dir s100_pkg.vhdl] \
    [file join $master_dir s100_master.vhdl] \
    [file join $master_dir s100_application.vhdl] \
    [file join $master_dir main.vhdl]]
create_one s100_bus_master main $master_srcs \
    [file join $master_dir te0725_s100.xdc] {} ""

set client_dir [file join $repo s100-bus-client-fpga]
set client_srcs [list \
    [file join $client_dir s100_client_bus_control.vhdl] \
    [file join $client_dir s100_client_dma_cycle.vhdl] \
    [file join $client_dir s100_client_bus_interface.vhdl] \
    [file join $client_dir personality_ram4a4.vhdl] \
    [file join $client_dir s100_slave_sync.vhdl] \
    [file join $client_dir usart8251.vhdl] \
    [file join $client_dir personality_sio2.vhdl] \
    [file join $client_dir bootrom_image_pkg.vhdl] \
    [file join $client_dir personality_bootrom.vhdl] \
    [file join $client_dir s100_client_main.vhdl]]
create_one s100_bus_client s100_client_main $client_srcs \
    [file join $client_dir te0725_s100_client_rev2.xdc] \
    {ENABLE_RAM=true ENABLE_SIO2=false ENABLE_BOOTROM=false} \
    $iob_tcl

puts "create_projects.tcl: done, projects in $outroot"
