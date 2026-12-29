# Store the FPGA program in the module flash

A Vivado **Program Device** loads the Field Programmable Gate Array
(FPGA) and is gone after the power is switched off. The Trenz
TE0725-04-21C-1-A keeps the program in its 32 MB flash, Infineon
S25FL256SAGBHI20. The module schematic straps Master Serial Peripheral
Interface (SPI), mode pins M[2:0] = 001. Leave jumper J3 unfitted
(marked "JTAG only Enable" and do not populate).

Rebuild the bitstream once before the first flash write. The master
and revision 2 client constraint files set the two properties this
flash needs: 32-bit SPI addresses, and SPI bus width 1. An older
bitstream does not contain those properties.

The same steps apply to the master bitstream and to the client
bitstream. Only the `.bit` file changes. This note was written without
programming the board.

Abbreviations: **JTAG** = Joint Test Action Group, the programming
cable; **MCS** = the memory file Vivado writes for the flash;
**LED** = light-emitting diode; **DONE** = the FPGA pin that goes high
when configuration has finished.

## By hand in Vivado

1. Generate the bitstream (master top `main`, or client top
   `s100_client_main`). A batch build writes `vivado/out/master.bit`
   and `vivado/out/client.bit`. A saved graphical user interface (GUI)
   project writes the file under that project's `impl_1` run, named
   after the top.
2. Open Hardware Manager and connect the licensed adapter. The device
   is `xc7a15t_0`. An unlicensed TE0790 shows up as a Future Technology
   Devices International (FTDI) Dual RS232-HS serial device, and Vivado
   does not open it. The adapter that worked here was
   `localhost:3121/xilinx_tcf/Xilinx/TE0000B18166A`.
3. **Tools → Generate Memory Configuration File**. Format MCS, interface
   SPIx1, size 32 MB, load the `.bit` file upward from address 0.
4. Right-click the hardware target, **Add Configuration Memory Device**,
   and select `s25fl256sxxxxxx0-spi-x1_x2_x4`.
5. Program that memory with the MCS file. Address range: the file only.
   Enable Erase, Blank Check, Program, and Verify.
6. Switch the module 3.3 V supply off, then on. Do not use Program
   Device. The red DONE LED D3 (active low) goes dark, and the design
   runs.

## By script

From the repository root, with the Flatpak Vivado:

```bash
export VIVADO_CMD='flatpak run com.github.corna.Vivado'
vivado/program_flash.sh path/to/main.bit
```

The script writes `main.mcs` next to the bitstream, programs the flash,
and asks the FPGA to reload. `--mcs-only` writes the memory file and
does not touch the board. `--mcs FILE` chooses the memory-file path.
If more than one cable is connected, set `HW_TARGET` to the full target
name.

```bash
vivado/program_flash.sh --mcs-only path/to/s100_client_main.bit
HW_TARGET=localhost:3121/xilinx_tcf/Xilinx/TE0000B18166A \
  vivado/program_flash.sh path/to/main.bit
```

Then switch the module power off and on, and leave Program Device
unused. D3 goes dark and the design runs.
