# S-100 Client FPGA

This directory holds the FPGA (Field Programmable Gate Array) image for the
revision 2 S-100 client card. One TE0725 bitstream can present several
IMSAI-style personalities at once. Generics select which personalities are
compiled in. The default image is a 64 KiB (kibibyte, 1024 bytes) RAM
(Random Access Memory) card in the style of the IMSAI RAM 4A-4.

The matching printed-circuit board is in [`../s100-bus-client`](../s100-bus-client/docs/port-plan.md).
The serial adapter that plugs onto expansion header J5 is in
[`../s100-j5-serial-adapter`](../s100-j5-serial-adapter/README.md).

## Abbreviations

**FPGA** = Field Programmable Gate Array. **RAM** = Random Access Memory.
**ROM** = Read-Only Memory. **DMA** = Direct Memory Access (the client
borrows the bus and runs its own cycle). **SIO-2** = IMSAI serial card with
two channels; this image models channel 1. **USART** = Universal
Synchronous/Asynchronous Receiver/Transmitter (here an Intel 8251-style
device in asynchronous mode). **FIFO** = First In, First Out receive buffer.
**PHANTOM\*** = S-100 line that disables RAM so a ROM overlay can answer,
active low. **J5** = 2x20 expansion header on the client card.
**XDC** = Xilinx Design Constraints (pin assignment). **VHDL** = VHSIC
(Very High Speed Integrated Circuit) Hardware Description Language.
**GHDL** = GNU VHDL simulator. **nvc** =
open-source VHDL simulator used by the system co-simulation. **JTAG** =
Joint Test Action Group programming interface. **CP-A** = IMSAI front
panel, revision 4. **MWRT** = Memory Write strobe, pin 68, formed by the
CP-A. **DI** / **DO** = data in (read by the bus master) / data out (written
by the bus master). **HOLD\*** / **pHLDA** = hold request / hold
acknowledge. **IEEE** = Institute of Electrical and Electronics Engineers
(IEEE 696 is the S-100 standard). **LED** = light-emitting diode.
**T1** = first clock period of an S-100 bus cycle. **PINTE** = processor
interrupt enable. **sMEMR** = memory-read status. **sINTA** =
interrupt-acknowledge status. **sOUT** = output-cycle status.
**pDBIN** = processor data-bus-in strobe. **pWR\*** = processor write
strobe, active low. **PHI** = S-100 phase clock. **INT\*** = interrupt
request, active low. **VI\*** = vectored-interrupt line, active low.
**SLAVE_CLR\*** = slave clear, active low. **M1** = 8080 machine-cycle-1
status bit. **CFG** = testbench configuration name.

## VHDL structure

`s100_client_main.vhdl` is the top level. It wires the bus interface, the
selected personalities, the optional DMA test controller, the J5 pins, and
the status LEDs.

```
s100_client_main
 ├─ s100_client_bus_interface
 │    ├─ s100_client_bus_control     slave / DMA ownership and translator enables
 │    └─ s100_client_dma_cycle       one DMA memory read or write
 ├─ personality_ram4a4               64 KiB RAM, port FEh     ENABLE_RAM     (default true)
 ├─ personality_sio2 + usart8251     serial channel 1         ENABLE_SIO2    (default false)
 └─ personality_bootrom
      + bootrom_image_pkg            256-byte hex loader      ENABLE_BOOTROM (default false)
```

`s100_slave_sync.vhdl` is the shared input capture for the RAM, serial,
and boot ROM personalities. Decision
[`../design/0005-share-slave-bus-input-capture.md`](../design/0005-share-slave-bus-input-capture.md)
records that choice.

Read multiplexer priority: DMA status ports, then SIO-2, then boot ROM,
then RAM. Each personality supplies `rd_req` and `rdata`. The multiplexer
forwards exactly one of them to the bus interface. With the default
generics only the RAM personality is active.

## Personalities

### RAM 4A-4 (`personality_ram4a4.vhdl`)

64 KiB covering addresses `0000h` through `FFFFh`. A memory read is armed
from `sMEMR` during T1 so the bus controller can switch the DI driver
before `pDBIN` rises. Interrupt-acknowledge cycles (`sINTA`) are ignored.
A memory write uses pin 68 `MWRT`, which the CP-A forms from `pWR*` and
`sOUT`.

Port `FEh` implements RAM 4A-4 write protection for 64 blocks of 1 KiB.
All blocks start unprotected after `RESET*`,
`POC*` (Power-On Clear), or `SLAVE_CLR*`. A write into a protected block
is ignored and can pull `INT*` low. `PHANTOM*` disables RAM read and
write for the cycle. The boot ROM overlay mask does the same for
addresses `0000h` through `00FFh` while that overlay is active, so the
loader can still write RAM outside the window.

RAM contents survive reset. Clearing 64 KiB in flip-flops would prevent
block-RAM inference, and real S-100 RAM cards retain undefined data after
reset. Details of the original card are in
[`../s100-bus-client/docs/imsai-personalities.md`](../s100-bus-client/docs/imsai-personalities.md).

### SIO-2 (`personality_sio2.vhdl`, `usart8251.vhdl`)

Channel 1 of an IMSAI SIO-2 style USART. Default ports are `02h` (data)
and `03h` (control/status). This image implements channel 1 only.
Serial pins use J5 profile "serial v1". A DB9 (9-pin D-sub) adapter
needs `ENABLE_SIO2=true` and `ADP_FORCE_ENABLE=true` so the adapter
buffers turn on.

Register map, J5 pinout, intentional deviations from a real 8251, and
open hardware checks are in [`docs/sio2-personality.md`](docs/sio2-personality.md).

### Boot ROM (`personality_bootrom.vhdl`, `bootrom_image_pkg.vhdl`)

256-byte overlay at `0000h` through `00FFh`, active after `RESET*` or
`POC*`. The image is an Intel hex loader that talks to the SIO-2 ports.
`OUT FDh` ends the overlay. While the overlay is active the personality
can pull `PHANTOM*` low (open collector, `'0'` or `'Z'`) so other memory
cards step aside. `SLAVE_CLR*` leaves the overlay state unchanged.

The image is generated from [`bootrom/hexloader.asm`](bootrom/hexloader.asm)
by `python3 bootrom/build_bootrom.py`. The generated package is committed,
so a bitstream build does not need Python. `build_bootrom.py --check`
fails if the committed image is stale.

## Bus ownership and DMA

In slave mode the card receives address, status, and DO, and drives DI
only for a selected read. `s100_client_bus_control.vhdl` owns the
translator enables and the hand-over lines `HOLD*`, `pHLDA`, `ADSB*`
(address disable), `SDSB*` (status disable), `DODSB*` (data-out disable),
and `CDSB*` (control disable). The sequence follows IEEE 696 and is
compatible with the IMSAI CP-A and this project's bus master. Details are
in [`../s100-bus-client/docs/port-plan.md`](../s100-bus-client/docs/port-plan.md),
sections 8.4 and 8.5.

`s100_client_dma_cycle.vhdl` runs one memory read or write with the 8080
status word on `DO0` through `DO7` (read `82h`, write `00h`, M1 = 0).
The optional test controller behind `DMA_CTRL_EN` uses ports `F8h`
through `FBh`. The default image leaves `DMA_CTRL_EN` false, so those
ports are ignored and the card never asserts `HOLD*`. Hardware checks
are in [`../s100-bus-client/docs/commissioning.md`](../s100-bus-client/docs/commissioning.md).

## Clock, reset, and pins

The TE0725 oscillator is 100 MHz. S-100 inputs are asynchronous to that
clock. Address, data, and status pass two-flop synchronizers. Sampling
is gated by `bus_rx_valid` and `do_rx_valid` so the 20 ns
break-before-make window of the translators does not feed `'Z'` into
those synchronizers.

`RESET*` and `POC*` pass a two-flop synchronizer and then reset the bus
interface. In slave mode the translator profile goes off on the next
clock, which releases the DI driver. A DMA owner leaves through the
give-back sequence so a running write strobe ends with valid address
and data. `SLAVE_CLR*` resets the RAM and SIO-2 personalities.

Open-collector bus lines (`INT*`, `HOLD*`, `VI0*` through `VI7*`,
`PHANTOM*`) are driven only as `'0'` or `'Z'`. Unused `VI*` lines stay
released. Without `ENABLE_SIO2`, all 16 J5 pins stay high-impedance.

Eight status LEDs are shifted out through a 74HC595 on `ui_sck`,
`ui_mosi`, and `ui_latch`. From bit 7 down to bit 0 they show DMA ready,
slave mode, `POC*` asserted, RAM interrupt, write-protect active, RAM
write, RAM read, and `PINTE`. The module LED is a heartbeat.

## Generics

| Generic | Default | Meaning |
|---|---|---|
| `ENABLE_RAM` / `ENABLE_SIO2` / `ENABLE_BOOTROM` | true / false / false | Personality selection |
| `ENABLE_PORT_FE` / `ENABLE_WP_INT` | true / true | RAM 4A-4 port `FEh` and write-protect interrupt |
| `DMA_CTRL_EN` | false | I/O-triggered DMA test controller on ports `F8h`..`FBh` |
| `SIO_BASE_PORT` | `02h` | SIO-2 data port; control/status is the next port |
| `SIO_BAUD_DIV` / `SIO_FIFO_DEPTH` | 651 / 16 | Clocks per baud tick (9600 baud at x16 and 100 MHz); FIFO depth |
| `SIO_CTS_ENABLE` | false | Clear To Send blocks the start of a transmit character |
| `SIO_INT_LINE` / `SIO_INT_ON_RX` / `SIO_INT_ON_TX` | 0 / false / false | Optional interrupt on one `VI*` line |
| `SIO_LED_STRETCH` | 5 000 000 | J5 activity LED stretch in clocks (50 ms) |
| `ADP_FORCE_ENABLE` | false | Drive J5 `ADP_OE_N` low so the serial adapter buffers turn on |
| `BOOTROM_DRIVE_PHANTOM` | true | Pull `PHANTOM*` while the boot overlay is active; used only with `ENABLE_BOOTROM` |
| `UI_CLK_DIV` | 20 | 74HC595 shift clock divider (2.5 MHz at 100 MHz) |

`SIO_BASE_PORT` must not collide with RAM port `FEh` or, when DMA is
enabled, with ports `F8h` through `FBh`.

## Build

Revision 2 implementation inputs:

- `s100_client_main.vhdl` and the personality and bus files listed above
- `te0725_s100_client_rev2.xdc` — TE0725 pin constraints of revision 2

Vivado 2022.2 builds are described in [`../vivado/README.md`](../vivado/README.md).
The default client generics there are `ENABLE_RAM=true ENABLE_SIO2=false ENABLE_BOOTROM=false`.
Override them with `VIVADO_GENERICS`, for example:

```bash
VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --out vivado/out_sio2
```

A JTAG program of the client bitstream lasts until the module power is
removed. To store that bitstream in the TE0725 flash, follow
[`../vivado/PERMANENT_BITSTREAM.md`](../vivado/PERMANENT_BITSTREAM.md).

The revision 1 files `s100_client_ram.vhdl`, `te0725_s100_client.xdc`,
and `tb_s100_client_ram.vhdl` remain in this directory as unused
leftovers of the earlier RAM-only image.

## Simulation

`./simulate.sh` runs two GHDL benches:

1. `./simulate_bus_control.sh` — DMA hand-over against models of the bus
   master, the CP-A write gate, a memory card, and the level translators.
   Three grant timings (`pHLDA` 0, 200, and 400 ns after the `PHI` edge)
   must each print `Test passed`. Timing values in those models are
   estimates.
2. `tb_s100_client_top.vhdl` — top-level slave checks with `CFG=RAM`,
   `CFG=SIO2`, and `CFG=BOOTROM`. Each configuration must print
   `Test passed`.

The system co-simulation, including the SIO-2 and boot ROM suite
`sim/tb/tb_s100_sio2.vhdl`, lives in [`../sim/README.md`](../sim/README.md)
and uses nvc. `./sim/run_suite.sh` runs the GHDL benches and then that
co-simulation.

## Related documents

| Document | Contents |
|---|---|
| [`docs/sio2-personality.md`](docs/sio2-personality.md) | SIO-2 registers, J5 profile, boot ROM, PHANTOM\* driver, tests |
| [`../s100-bus-client/docs/port-plan.md`](../s100-bus-client/docs/port-plan.md) | Revision 2 pin plan, translator enables, DMA hand-over |
| [`../s100-bus-client/docs/commissioning.md`](../s100-bus-client/docs/commissioning.md) | Hardware bring-up of the client card |
| [`../s100-bus-client/docs/imsai-personalities.md`](../s100-bus-client/docs/imsai-personalities.md) | IMSAI RAM 4A-4 port `FEh` behaviour |
| [`../s100-j5-serial-adapter/pin-profile.md`](../s100-j5-serial-adapter/pin-profile.md) | J5 profile "serial v1" |
| [`../vivado/README.md`](../vivado/README.md) | Vivado builds, generics, timing reports |
