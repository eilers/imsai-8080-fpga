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

- `s100_client_ram.vhdl` — top-level design and 64 KiB RAM controller
- `te0725_s100_client.xdc` — TE0725 pin constraints

The constraints deliberately leave unused S-100 pins unconstrained.  Add pins
only after the corresponding client-card schematic and level-shifter channel
exist.

## Simulation

`tb_s100_client_ram.vhdl` writes a byte, reads it back, and checks that an
output-port write (`sOUT` high) does not change the RAM. `./simulate.sh` runs
it with GHDL (GNU VHDL simulator): a local `ghdl` if installed, otherwise the
Docker image `ghdl/ghdl`. The bench does not test `RESET*` and `POC*`.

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
