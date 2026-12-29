# S-100 Client FPGA

This is the FPGA image for the S-100 client card.  The first image is a
64 KiB memory card that occupies addresses `0000` through `FFFF`.

## Bus behaviour

The card responds only to memory cycles:

- A read is selected by `sMEMR` and `pDBIN`.  The card enables its `DI0` through
  `DI7` driver only for that read.
- A write is selected by `pWR*` low while `sOUT` is low.  The byte is sampled
  from `DO0` through `DO7`.
- `RESET*` and `POC*` immediately disable the `DI` driver.  They do not clear
  RAM: clearing 64 KiB in flip-flops would prevent normal block-RAM inference,
  and real S-100 RAM cards retain undefined data after reset.

All S-100 inputs are asynchronous to the TE0725 100 MHz oscillator.  The
implementation synchronizes control strobes before acting on them.  At 6 MHz
the response leaves more than 100 ns of the `pDBIN` interval after the
two-stage synchronizer and the break-before-make data turn-around.

## Build inputs

Revision 2 uses these implementation inputs:

- `s100_client_main.vhdl` — top-level design of the revision 2 client card
- `te0725_s100_client_rev2.xdc` — TE0725 pin constraints of revision 2

The revision 1 files `s100_client_ram.vhdl` and `te0725_s100_client.xdc` are
not the client image.

A JTAG (Joint Test Action Group) program of the client bitstream lasts
until the module power is removed. To store that bitstream in the
TE0725 flash, follow
[`../vivado/PERMANENT_BITSTREAM.md`](../vivado/PERMANENT_BITSTREAM.md).

The constraints deliberately leave unused S-100 pins unconstrained. Add pins
only after the corresponding client-card schematic and level-shifter channel
exist.

## Simulation

`./simulate.sh` runs the revision 2 bus-control and DMA bench
(`simulate_bus_control.sh`) with GHDL (GNU VHDL simulator). The revision 1
RAM bench `tb_s100_client_ram.vhdl` is not the client image.

## Revision 2: bus hand-over and DMA (direct memory access)

Revision 2 adds the master side. It is described in
`../s100-bus-client/docs/port-plan.md`, sections 8.4 and 8.5. The step-by-step
hardware checks are in `../s100-bus-client/docs/commissioning.md`.

- `s100_client_bus_control.vhdl` — ownership of the bus (HOLD*, pHLDA, ADSB*,
  SDSB*, DODSB*, CDSB*) and the level-translator enables, compatible with the
  IMSAI CP-A front panel and the own bus master.
- `s100_client_dma_cycle.vhdl` — one memory read or write cycle with the 8080
  status word on DO0..DO7 (read 82h, write 00h, M1 = 0).
- `s100_client_bus_interface.vhdl` — pin-level wrapper of both.
- `te0725_s100_client_rev2.xdc` — pin constraints of revision 2.
- `tb_s100_client_dma.vhdl`, `tb_tri_buf.vhdl`, `simulate_bus_control.sh` —
  testbench with models of the bus master, the CP-A write gate, a memory card
  and the level translators. `./simulate_bus_control.sh` runs three variants
  of the master's grant timing and passes only if all three print
  "Test passed". Timing values in the models are estimates, not measurements.
