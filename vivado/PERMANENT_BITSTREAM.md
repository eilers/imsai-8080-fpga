# Store the bitstream in the TE0725 flash

This note is the path that keeps a master or client design after power is
removed. It covers the Trenz TE0725-04-21C-1-A module (AMD Artix-7
XC7A15T, Vivado part `xc7a15tcsg324-1`). Generate the bitstream, write it
into the module flash, then power-cycle and confirm that the design comes
up by itself.

Hardware was not programmed while this note was written.

Abbreviations used below:

- **FPGA** = Field Programmable Gate Array
- **JTAG** = Joint Test Action Group, the programming cable interface
- **SPI** = Serial Peripheral Interface
- **SRAM** = Static Random Access Memory. Here it means the FPGA
  configuration latches, which lose their contents when power is removed
- **MCS** = the Intel hexadecimal memory-configuration file that Vivado
  writes with `write_cfgmem`
- **GUI** = graphical user interface
- **Tcl** = Tool Command Language, the Vivado command language
- **XDC** = Xilinx Design Constraints
- **USB** = Universal Serial Bus
- **LED** = light-emitting diode
- **DONE** = the FPGA pin that goes high when configuration has finished
- **CFGBVS** = Configuration Bank Voltage Select
- **VCCO** = I/O (input/output) bank supply voltage
- **TRM** = Technical Reference Manual
- **DIP** = dual in-line package switch
- **UART** = Universal Asynchronous Receiver/Transmitter
- **DNP** = do not populate
- **CMOS** = Complementary Metal-Oxide-Semiconductor
- **CCLK** = configuration clock
- **POC\*** = Power-On Clear, S-100 pin 99, active low
- **DB9** = 9-pin D-sub serial connector
- **FTDI** = Future Technology Devices International, the USB serial
  chip family
- **AMD** = Advanced Micro Devices
- **CFG** = configuration, used here as the schematic sheet title
- **CS** = chip select
- **SCK** = serial clock
- **RAM** = Random Access Memory
- **SIO** = Serial Input/Output
- **ROM** = Read-Only Memory

## Why a normal JTAG program is lost

A normal Hardware Manager **Program Device** writes the `.bit` file into
the FPGA configuration latches. AMD UG470 (7 Series FPGAs Configuration
User Guide, v1.17) states that 7 series FPGA configuration data is stored
in CMOS configuration latches and must be reconfigured after the device
is powered down. Those latches are volatile. Removing the 3.3 V supply
clears them. The next power-up starts with an empty FPGA unless the
bitstream is stored in non-volatile memory and the FPGA is strapped to
load that memory.

The TE0725 TRM states that the module integrates a Xilinx Artix-7 and
32 MByte Flash memory for configuration and operation. The main-components
list names that device **32-MByte Flash memory, U7**. A bitstream that
must survive a power cycle has to be written into that flash. Writing
only the FPGA SRAM is the temporary JTAG path.

## What the TE0725 manual states, and what it leaves out

The current TE0725 TRM (wiki revision v.68, 21 March 2024) states:

- 32 MByte Flash memory for configuration and operation
- 32-MByte Flash memory, U7
- JTAG access through connector JB1, compatible with the XMOD JTAG
  adapter TE0790
- Recommended TE0790 DIP-switch settings: S2-1 ON, S2-2 OFF, S2-3 OFF,
  S2-4 OFF
- Red LED D3 is DONE, active low
- The module needs one 3.3 V supply; a supply of at least 1 A is
  recommended
- TE0790 can in some cases power the module; that is not recommended,
  and TE0790-01 cannot supply enough power

The TRM does not name the flash manufacturer part, the configuration
mode pins, or the boot process. Those facts come from the module
schematic of this order code, `docs/SCH-TE0725-04-21C-1-A.pdf`, sheet
**FPGA CFG**, page 7 of 13, revision 04, dated 18 April 2023. The
TE0725LP manual describes a different module and a different flash.

The schematic sheet shows:

- Flash U7A, part **S25FL256SAGBHI20**, labelled Quad SPI Flash
- SPI nets SPI-CS, SPI-SCK, SPI-DQ0, SPI-DQ1, SPI-DQ2 and SPI-DQ3
- Mode pin M0_0 tied to 3.3 V
- Mode pin M1_0 tied to ground
- Mode pin M2_0 tied to ground
- Jumper J3 marked DNP and **JTAG only Enable**, with R36 5K6
- CFGBVS_0 tied to 3.3 V
- Table 2-1, taken from UG470: Master SPI is M[2:0] = 001, bus width
  x1, x2, x4, CCLK is an output

With M0 high and M1 and M2 low, the straps are Master SPI. Leave J3
unfitted. Fitting and closing that jumper is the schematic's JTAG-only
enable and changes the mode strap.

The Infineon S25FL128S/S25FL256S datasheet ordering table lists model
number **20** under package BHI, and defines sector-type digit **0** as
Uniform 64-KB sectors with Hybrid 4-KB sectors. The density is 256 Mb,
which is 32 MB, matching the TRM.

## Vivado memory part

Vivado 2022.2 on this machine lists these Serial Peripheral Interface
names for that family:

- `s25fl256sxxxxxx0-spi-x1_x2_x4`
- `s25fl256sxxxxxx1-spi-x1_x2_x4`

The trailing `0` is the 64-KB sector model. Use
`s25fl256sxxxxxx0-spi-x1_x2_x4`. The `xxxxxx1` name is the 256-KB
sector model. The `x8` name is the dual-parallel width. The
`s25fl256s-3.3v-qspi-*` names are the later Quad SPI catalogue
entries. UG908 (Vivado Design Suite User Guide: Programming and
Debugging) lists the Artix-7 alias `s25fl256sxxxxxx0` for this 256 Mb,
x1/x2/x4 device.

`write_cfgmem -size` is in megabytes. The flash is 32 MB, so `-size 32`.

## Bitstream settings the current constraint files omit

The configuration properties in both current constraint files are only:

```tcl
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
```

Those two lines match CFGBVS tied to 3.3 V. The files do not set the
Serial Peripheral Interface boot options.

AMD UG470 states that SPI flash densities over 128 Mb need more than
24-bit addressing, and that the software option `spi_32bit_addr`
generates a bitstream that can address those densities. AMD XAPP586
states that `BITSTREAM.CONFIG.SPI_32BIT_ADDR` Yes is required for SPI
devices with storage of 256 Mb and larger. This flash is 256 Mb.

A bitstream generated from the current repository therefore keeps the
AMD default `SPI_32BIT_ADDR` No. Vivado 2022.2 `write_cfgmem` reported
SPI bus width 1 on a master bitstream built from the current master
constraints. Before you generate a bitstream that will be stored in
flash, add these lines to the constraint file of the image you are
building:

- master: `s100-bus-master-fpga/te0725_s100.xdc`
- client revision 2: `s100-bus-client-fpga/te0725_s100_client_rev2.xdc`

```tcl
set_property BITSTREAM.CONFIG.SPI_32BIT_ADDR YES [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 1 [current_design]
```

Bus width 1 matches the width reported for the current master
bitstream and the Master SPI x1 path.
The schematic wires all four data pins, and Master SPI also allows x2
and x4. A quad image needs `SPI_BUSWIDTH 4` and an MCS file written
with `-interface SPIx4`. Vivado 2022.2 refused `-interface SPIx4` on a
master bitstream whose SPI bus width was 1 (`Writecfgmem 68-20`).
Match the MCS interface to the bus width in the bitstream.

In a saved GUI project the same properties are under
**Settings → Bitstream → Configure additional Bitstream Settings**.
Search for SPI. Set 32-bit SPI address to Yes. Then regenerate the
bitstream. Adding the properties after a run marks that run out of
date.

## JTAG adapter

JTAG on this setup works only with the licensed adapter. The working
target was `localhost:3121/xilinx_tcf/Xilinx/TE0000B18166A`, device
`xc7a15t_0`. An unlicensed TE0790 enumerates as FTDI Dual RS232-HS, and
Vivado does not see it.

Power the module from its own 3.3 V supply. The TRM recommends at least
1 A and does not recommend powering the module from the TE0790.

Vivado 2022.2 on this machine is the Flatpak
`com.github.corna.Vivado`. Start it with
`flatpak run com.github.corna.Vivado`. The sandbox must be allowed to
read the repository and the project or output directory. A host
`vivado` binary failed on `libtinfo.so.5`.

## Generate the bitstream

The same flash procedure is used for the master and for the client.
Only the bitstream file changes.

### Saved GUI projects

`vivado/create_projects.tcl` writes:

- `s100_bus_master/s100_bus_master.xpr`, top `main`, constraints
  `s100-bus-master-fpga/te0725_s100.xdc`
- `s100_bus_client/s100_bus_client.xpr`, top `s100_client_main`,
  constraints `s100-bus-client-fpga/te0725_s100_client_rev2.xdc`,
  default generics
  `ENABLE_RAM=true ENABLE_SIO2=false ENABLE_BOOTROM=false`

The projects already saved under
`/var/home/bazzite/Dokumente/Developer/imsai-8080-fpga-vivado-projects/`
still point at the worktree
`/var/home/bazzite/Dokumente/Developer/imsai-8080-fpga-wt-vivado-gui-8252`.
Recreate them from the checkout you intend to build, as described in
[README.md](README.md), or open the existing project only if that
worktree is still the source you want.

GUI steps:

1. Open the master or client `.xpr`.
2. Confirm the constraint file contains the SPI properties above.
3. Run **Generate Bitstream**.
4. Vivado writes the bitstream under the project's `impl_1` run,
   named after the top. The master top is `main`, so the file is
   `s100_bus_master.runs/impl_1/main.bit`. The client top is
   `s100_client_main`, so the file is
   `s100_bus_client.runs/impl_1/s100_client_main.bit`.
   The saved client project on this machine has not been implemented
   yet, so that client `.bit` file is not present until Generate
   Bitstream finishes.

A serial client for the DB9 adapter needs
`ENABLE_SIO2=true` and `ADP_FORCE_ENABLE=true`. Set those generics on
the client project before Generate Bitstream. The flash steps stay the
same.

### Batch build

From the repository root:

```bash
export VIVADO_CMD='flatpak run com.github.corna.Vivado'
vivado/run_vivado.sh --which master --no-parse
vivado/run_vivado.sh --which client --no-parse
# serial client, separate output directory:
# VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" \
#   vivado/run_vivado.sh --which client --out vivado/out_sio2 --no-parse
```

`run_vivado.sh` calls `timing_reports.tcl`, which writes
`vivado/out/master.bit` and `vivado/out/client.bit`. Add the SPI
properties to the XDC files before this run if the bitstream will go
into flash.

## Write the MCS file

`write_cfgmem` turns the `.bit` file into the MCS file that Hardware
Manager programs into flash. Use `-interface SPIx1` when the bitstream
SPI bus width is 1. Use `-interface SPIx4` only after the bitstream was
built with `SPI_BUSWIDTH 4`.

GUI: **Tools → Generate Memory Configuration File**. Format MCS,
interface SPIx1, memory size 32 MB, load the `.bit` file at address 0.

Batch, master example. Change the input and output names for the
client. Save the Tcl block below as
`/var/home/bazzite/Dokumente/Developer/imsai-8080-fpga-vivado-projects/write_flash_mcs.tcl`,
or paste the `write_cfgmem` line into the Vivado Tcl console.

```tcl
# vivado -mode batch -source write_flash_mcs.tcl -tclargs <bit> <mcs>
set bitfile [file normalize [lindex $argv 0]]
set mcsfile [file normalize [lindex $argv 1]]
write_cfgmem -force -format mcs -size 32 -interface SPIx1 \
  -loadbit "up 0x0 $bitfile" $mcsfile
```

```bash
flatpak run com.github.corna.Vivado -mode batch \
  -source /var/home/bazzite/Dokumente/Developer/imsai-8080-fpga-vivado-projects/write_flash_mcs.tcl \
  -tclargs vivado/out/master.bit vivado/out/master.mcs
```

## Program the flash

Programming the flash over JTAG first loads a helper image into the
FPGA, then writes the MCS file through that path. UG908 describes that
indirect path. The helper load replaces whatever design is currently in
the FPGA SRAM.

### GUI

1. Open Hardware Manager and connect to the licensed target.
2. Confirm the device is `xc7a15t_0`.
3. Right-click the hardware target and choose **Add Configuration
   Memory Device**.
4. Select `s25fl256sxxxxxx0-spi-x1_x2_x4`.
5. When asked to program the configuration memory now, choose OK.
6. Set Configuration file to the `.mcs` file.
7. Set Address Range to Configuration File Only.
8. Enable Erase, Blank Check, Program and Verify.
9. Leave unused-pin pull at the dialog default unless you have a
   reason to change it.
10. Click OK and wait until erase, program and verify finish.

**Program Device** of the `.bit` file writes the FPGA SRAM. That path
leaves U7 unchanged.

### Batch

Save this Tcl outside the repository, or paste it into the Hardware
Manager Tcl console. Replace the MCS path. The serial in the target
name is the adapter that worked on this machine; use the serial of the
licensed adapter that is plugged in.

```tcl
open_hw_manager
connect_hw_server -url localhost:3121
open_hw_target localhost:3121/xilinx_tcf/Xilinx/TE0000B18166A
current_hw_device [get_hw_devices xc7a15t_0]
refresh_hw_device [current_hw_device]

set cfgmem_part [lindex [get_cfgmem_parts {s25fl256sxxxxxx0-spi-x1_x2_x4}] 0]
create_hw_cfgmem -hw_device [current_hw_device] $cfgmem_part
set cfgmem [current_hw_cfgmem]

set_property PROGRAM.FILE {/absolute/path/to/master.mcs} $cfgmem
set_property PROGRAM.ADDRESS_RANGE {use_file} $cfgmem
set_property PROGRAM.ERASE 1 $cfgmem
set_property PROGRAM.BLANK_CHECK 1 $cfgmem
set_property PROGRAM.CFG_PROGRAM 1 $cfgmem
set_property PROGRAM.VERIFY 1 $cfgmem

create_hw_bitstream -hw_device [current_hw_device] \
  [get_property PROGRAM.HW_CFGMEM_BITFILE [current_hw_device]]
program_hw_devices [current_hw_device]
program_hw_cfgmem -hw_cfgmem $cfgmem
boot_hw_device [current_hw_device]
```

`boot_hw_device` asks the FPGA to reload from flash without a power
cycle. The power-cycle check below is the one that shows the design
survives removal of power.

## Power-cycle and confirm

1. Close Hardware Manager, or at least stop any JTAG program.
2. Switch the module 3.3 V supply off, wait, then switch it on.
3. Leave Program Device unused on this power-up.
4. Confirm that red LED D3, DONE active low, goes dark. A lit D3 means
   configuration did not finish.
5. Master: after the FPGA has loaded, the processor-board bring-up in
   [s100-bus-master/MANUAL.md](../s100-bus-master/MANUAL.md) expects
   POC* to stay low for 20 ms and then the address lamps to count.
6. Client: the checks in
   [s100-bus-client/docs/commissioning.md](../s100-bus-client/docs/commissioning.md)
   still apply. The client must answer in its address window after the
   power cycle, loaded from flash.

If D3 stays lit, check that J3 is unfitted, that the MCS interface
matches the bitstream SPI bus width, that the memory part is
`s25fl256sxxxxxx0-spi-x1_x2_x4`, and that the bitstream was generated
with `SPI_32BIT_ADDR YES`.

## Sources

- Trenz TE0725 TRM, wiki v.68, 21 March 2024:
  https://wiki.trenz-electronic.de/display/PD/TE0725+TRM
- Module schematic `docs/SCH-TE0725-04-21C-1-A.pdf`, sheet FPGA CFG
- AMD UG470 v1.17, configuration latches, Master SPI, SPI densities
  over 128 Mb
- AMD XAPP586, `BITSTREAM.CONFIG.SPI_32BIT_ADDR`
- AMD UG908 2022.2, configuration-memory programming and Artix-7
  memory table
- AMD UG835 2022.2, `write_cfgmem`, `create_hw_cfgmem`,
  `program_hw_cfgmem`, `boot_hw_device`
- Infineon S25FL128S/S25FL256S datasheet, ordering information for
  model number 20
- Vivado 2022.2 `get_cfgmem_parts` on this machine
