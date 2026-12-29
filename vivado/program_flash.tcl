## program_flash.tcl - turn one bitstream into a memory file and, unless
## asked to stop there, write that file into the TE0725 flash.
##
## The flash on TE0725-04-21C-1-A is the Infineon S25FL256SAGBHI20,
## 256 Mbit (32 MB). Vivado 2022.2 names it
## s25fl256sxxxxxx0-spi-x1_x2_x4. The module schematic straps Master SPI
## (Serial Peripheral Interface), so this script writes an SPIx1 memory
## file. The bitstream must already contain
## BITSTREAM.CONFIG.SPI_32BIT_ADDR YES and BITSTREAM.CONFIG.SPI_BUSWIDTH 1.
## Those properties are in the master and revision 2 client constraint
## files. Rebuild the bitstream after those lines are present.
##
## Usage, normally through vivado/program_flash.sh:
##   vivado -mode batch -source vivado/program_flash.tcl -tclargs \
##       <bitstream.bit> <output.mcs> <program|mcs-only> \
##       <hw-server-url> <hw-target-or-auto>
##
## <hw-target-or-auto> is a full Hardware Manager target, or the word auto.
## auto opens the only connected target. A Joint Test Action Group (JTAG)
## program of the .bit file is not this script: that load is lost at
## power-off. This script writes the on-module flash.

if {[llength $argv] != 5} {
    puts "usage: vivado -mode batch -source program_flash.tcl -tclargs <bitstream.bit> <output.mcs> <program|mcs-only> <hw-server-url> <hw-target-or-auto>"
    exit 2
}

set bitfile   [file normalize [lindex $argv 0]]
set mcsfile   [file normalize [lindex $argv 1]]
set action    [lindex $argv 2]
set server    [lindex $argv 3]
set targetarg [lindex $argv 4]
set cfgmem_name s25fl256sxxxxxx0-spi-x1_x2_x4

if {$action ni {program mcs-only}} {
    puts "error: action must be program or mcs-only, got '$action'"
    exit 2
}
if {![file exists $bitfile]} {
    puts "error: missing bitstream $bitfile"
    exit 1
}

file mkdir [file dirname $mcsfile]
puts "program_flash.tcl: memory file $mcsfile from $bitfile"
puts "program_flash.tcl: the bitstream must have been built with SPI_32BIT_ADDR YES and SPI_BUSWIDTH 1"
write_cfgmem -force -format mcs -size 32 -interface SPIx1 \
    -loadbit "up 0x0 $bitfile" $mcsfile
puts "program_flash.tcl: wrote $mcsfile"

if {$action eq "mcs-only"} {
    puts "program_flash.tcl: mcs-only, flash was not programmed"
    exit 0
}

load_features labtools
open_hw_manager
connect_hw_server -url $server
set targets [get_hw_targets]
if {[llength $targets] == 0} {
    puts "error: no JTAG target on $server"
    puts "error: an unlicensed TE0790 enumerates as a Future Technology Devices International Dual RS232-HS device and Vivado does not open it"
    exit 1
}

if {$targetarg eq "auto"} {
    if {[llength $targets] != 1} {
        puts "error: more than one JTAG target; set HW_TARGET to one of:"
        foreach t $targets {
            puts "  $t"
        }
        exit 2
    }
    set target [lindex $targets 0]
} else {
    set target $targetarg
    if {[lsearch -exact $targets $target] < 0} {
        puts "error: HW_TARGET '$target' is not open on $server"
        puts "error: open targets:"
        foreach t $targets {
            puts "  $t"
        }
        exit 1
    }
}

puts "program_flash.tcl: target $target"
open_hw_target $target
set devices [get_hw_devices -filter {PART =~ xc7a15t*}]
if {[llength $devices] == 0} {
    set devices [get_hw_devices]
}
if {[llength $devices] != 1} {
    puts "error: expected one xc7a15t device, found: $devices"
    exit 1
}
current_hw_device [lindex $devices 0]
refresh_hw_device [current_hw_device]
puts "program_flash.tcl: device [current_hw_device]"

set parts [get_cfgmem_parts $cfgmem_name]
if {[llength $parts] == 0} {
    puts "error: Vivado has no configuration memory part $cfgmem_name"
    exit 1
}

foreach old [get_hw_cfgmems -quiet] {
    delete_hw_cfgmem $old
}
create_hw_cfgmem -hw_device [current_hw_device] [lindex $parts 0]
set cfgmem [current_hw_cfgmem]
set_property PROGRAM.FILE $mcsfile $cfgmem
set_property PROGRAM.ADDRESS_RANGE {use_file} $cfgmem
set_property PROGRAM.ERASE 1 $cfgmem
set_property PROGRAM.BLANK_CHECK 1 $cfgmem
set_property PROGRAM.CFG_PROGRAM 1 $cfgmem
set_property PROGRAM.VERIFY 1 $cfgmem

set helper [get_property PROGRAM.HW_CFGMEM_BITFILE [current_hw_device]]
puts "program_flash.tcl: load flash helper, then program $cfgmem_name"
create_hw_bitstream -hw_device [current_hw_device] $helper
program_hw_devices [current_hw_device]
program_hw_cfgmem -hw_cfgmem $cfgmem
boot_hw_device [current_hw_device]
puts "program_flash.tcl: flash programmed and the FPGA was asked to reload"
puts "program_flash.tcl: switch the module power off and on, and do not use Program Device, to confirm the design stays"
close_hw_target
close_hw_manager
