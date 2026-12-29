# SIO-2 personality and boot ROM (Phase 1, simulation only)

As of: Phase 1. Everything here is tested **only in simulation** (nvc, `./sim/run_cosim.sh`), not in hardware and not synthesized. The pin file (XDC, see abbreviations) and all KiCad files are unchanged.

## Abbreviations

**SIO** = Serial Input/Output (IMSAI serial card; the **SIO-2** has two channels, here only channel 1 is modelled). **UART** = Universal Asynchronous Receiver/Transmitter (device or function for asynchronous serial data). **USART** = Universal Synchronous/Asynchronous Receiver/Transmitter (like UART, additionally synchronous). **8251(A)** = Intel USART device, prototype of the model; according to the manual the SIO-2 carries the 8251, the available datasheet describes the improved version 8251A. **FIFO** = First In, First Out (queue; here a 16-byte receive buffer). **ROM** = Read-Only Memory (fixed-value memory). **RAM** = Random Access Memory (read-write memory). **PHANTOM\*** = S-100 bus line that disables RAM cards for an address range so that a ROM can answer there. **J5** = 2x20 connector of the client board (nets `EXP0..EXP15`). **TXD/RXD** = Transmit/Receive Data (transmit/receive data). **RTS/CTS** = Request/Clear To Send (hardware flow control). **DTR/DSR** = Data Terminal Ready/Data Set Ready (ready lines). **DTE** = Data Terminal Equipment (terminal side of an RS-232 link, for example a PC or terminal; transmits on TXD at pin 2 of the 25-pin connector). **DCE** = Data Circuit-terminating Equipment (device/modem side; receives on pin 2, transmits on pin 3). **RS-232** = serial standard with +/-3 to +/-15 V (EIA standard; **EIA** = Electronic Industries Association). **TTL** = Transistor-Transistor Logic (5 V levels). **PIC-8** = IMSAI card for priority interrupts and clock (Priority Interrupt/Clock board). **SIOC** = IMSAI add-on board with an adjustable clock divider for the SIO. **LED** = light-emitting diode. **VI\*** = Vectored-Interrupt lines of the S-100 bus. **INTA** = Interrupt Acknowledge. **XDC** = Xilinx Design Constraints. **CPU** = Central Processing Unit (here Intel 8080). **TB** = Testbench. **PE/OE/FE** = Parity/Overrun/Framing Error (parity, overrun, and framing error). **TxRDY/RxRDY/TxE** = transmitter ready / receiver has a character / transmitter empty (`TxE` is called TxEMPTY in the datasheet). **SYNDET/BRKDET** = Sync Detect / Break Detect (sync character detected / break detected, the same status bit). **IE** = Interrupt Enable (enable interrupt). **IR/ER** = Internal Reset/Error Reset (bits in the Command instruction). **ANI** = 8080 instruction "AND Immediate" (AND with a constant). **OCR** = Optical Character Recognition (text recognition; the manual is a scan). **PDF** = Portable Document Format. **ASCII** = American Standard Code for Information Interchange. **EOF** = End Of File. **VHDL** = hardware description language. **nvc** = open-source VHDL simulator. **FPGA** = Field Programmable Gate Array (freely programmable logic device). **I2C** = Inter-Integrated Circuit (two-wire bus of clock **SCL** and data **SDA**). **ADP** = Adapter (J5 adapter card). **DMA** = Direct Memory Access (bus access without the CPU). **POC\*** = Power-On Clear (power-on reset line of the S-100 bus). **DB9** = 9-pin D-sub connector. **SBRK** = Send Break (Command bit). **BIOS** = Basic Input/Output System (hardware-near input/output routines of CP/M). **IEEE** = Institute of Electrical and Electronics Engineers (standards body; IEEE 696 is the S-100 standard). Uppercase words such as MOV, MVI, or OUT are assembler instructions of the 8080. **IEEE 696** = IEEE Standard 696-1983 of the S-100 bus (numeric values below, where present there). **MOSFET** = Metal-Oxide-Semiconductor Field-Effect Transistor (here Q16, TN0702N3-G, as a level shifter between bus and FPGA). **Open Collector** = output that can only pull a line low or release it, never drive it high. **wired-OR** = several such outputs share one line (here: low wins, a pull-up otherwise holds it high). **FPGA** = Field Programmable Gate Array. **tPOV** = minimum overlap of PHANTOM\* with the read/write strobe (IEEE 696). **FF** = flip-flop. **CDC** = clock-domain crossing. **DRC** = design rule check. **WNS** = worst negative slack. **WHS** = worst hold slack.

## Sources and check status

* **IMSAI SIO-2 Manual** (chapter 9, "SIO 2 Rev. 3", 60 PDF pages, scanned): in the repository at `s100-bus-client-fpga/docs/IMSAI SIO2-2_B Manual.pdf`. Cited as "IMSAI SIO-2 Manual, page X, section Y". Page references below are the printed page numbers; PDF page = printed number + 6 from page 9-20 (9-36 is PDF page 42), 9-1 to 9-5 are PDF pages 3 to 7, 9A-n is PDF page 44 + n. The bills of materials (PDF pages 17 to 21) and the photographs carry no printed number. Read with OCR; the key pages (9-21, 9-23, 9-24, 9-30, 9-35, 9-36, 9A-14) additionally checked as images. The PDF contains **no schematic** of the SIO-2 (only photographs, placement drawings, bills of materials): statements that only the schematic supports (polarity of the control port, RESET wiring, pin assignment of baud socket B11) are listed below as open.
* For programming the 8251 the manual itself refers to the Intel manual (page 9-20, section User Guide). The register bits therefore come from the **Intel 8251A datasheet** (order no. 205222-002, Nov. 1986): <https://mark-ogden.uk/files/intel/publications/205222-002%208251A%20Programmable%20Communication%20Interface-Nov86.pdf> (freely available, not in the repository). Cross-check of the status bits in the Intel Peripheral Design Handbook 1979 (bitsavers.org). Note: the manual and the bill of materials name the **8251** (not 8251A); a datasheet of the 8251 without "A" was not evaluated.

## Structure

```
s100_client_main (generics select personalities)
 ├─ s100_client_bus_interface   (unchanged)
 ├─ personality_ram4a4          (RAM, port FEh)      ENABLE_RAM  (default true)
 ├─ personality_sio2            + usart8251          ENABLE_SIO2 (default false)
 └─ personality_bootrom         + bootrom_image_pkg  ENABLE_BOOTROM (default false)
```

Read multiplexer (priority): DMA > SIO-2 > boot ROM > RAM. Each personality supplies `rd_req` and `rdata`; the multiplexer forwards exactly one to `slave_rd_req/slave_rdata`. With the default generics only the RAM personality is active and the behaviour is as before (the existing system test run still yields 71 checks per stage).

Common input conditioning: `s100_slave_sync.vhdl` (2-FF synchronizer, controlled by `bus_rx_valid/do_rx_valid`). The RAM, serial, and boot ROM personalities all instantiate that block; see [design decision 0005](../../design/0005-share-slave-bus-input-capture.md).

## Registers (channel 1)

Base `SIO_BASE_PORT` (default 02h, must be even) = data port of channel 1 = board address 00h + 2. The manual confirms this scheme: address bit A0 selects control/data (C/D of the 8251, 1 = control), A1 selects channel A, A2 channel B, A3 the control port of the card, A4..A7 are the board address by jumper (sockets C7/D6); the card occupies 16 ports (IMSAI SIO-2 Manual, page 9-1 section Functional Description; page 9-20 and 9-21 section User Guide / SIO Board Addressing; page 9-33 and 9-34 section Board Address Selection; file `s100-bus-client-fpga/docs/IMSAI SIO2-2_B Manual.pdf`). The sample program (page 9-36, section Sample sequence) uses `OUT 03h`, `IN 03h`, `IN 02h`, `OUT 02h` and lets `ANI 02h` (RxRDY) mask.

| Port | Read | Write | Status |
|---|---|---|---|
| Base (02h) | Receive data (head of the FIFO, removes the character) | Transmit data | Manual page 9-20/9-21/9-36 |
| Base+1 (03h) | Status | Mode command (first write after reset), then Command instructions | Manual page 9-20/9-21/9-36 |
| 04h / 05h | not assigned (channel 2, data/control) | not assigned | Manual page 9-20/9-21; **not implemented** |
| 08h | not assigned (control port of the card) | not assigned | Manual page 9-21/9-22; **not implemented**, see Interrupt |

Control port 08h according to the manual (page 9-21 section SIO Control I/O Bit Definitions): read b0, b1, b4, b5 always 1, b2 = Carrier Detect A, b3 = CTS A, b6 = Carrier Detect B, b7 = CTS B; write b0 = interrupt enable A, b1 = Carrier Detect A, b4 = interrupt enable B, b5 = Carrier Detect B. The manual justifies this by saying that CTS cannot be read via the 8251 itself (page 9-22).

Status (manual: RxRDY = bit 1, page 9-36; remaining bits datasheet, Figure 13): b0 TxRDY, b1 RxRDY, b2 TxE, b3 PE, b4 OE, b5 FE, b6 BRKDET, b7 DSR (1 when `DSR1_N` is low). Mode (datasheet Figure 8; example `CAh` = 2 stop bits, no parity, 7 data bits, x16, manual page 9-36): b1:0 clock factor (01 x1, 10 x16, 11 x64), b3:2 data bits 5..8, b4 parity on, b5 even, b7:6 stop bits (01 = 1, 10 = 1.5, 11 = 2). Command (datasheet Figure 12; example `27h` = TxEN, DTR, RxE, RTS, manual page 9-36): b0 TxEN, b1 DTR, b2 RxE, b3 send break, b4 reset errors (ER), b5 RTS, b6 internal reset (IR, back to the Mode command), b7 Hunt (EH, ignored). Synchronous operation is **not** implemented.

Reset: After RESET\* the first write to port 03h is the Mode command; the sample program of the manual (page 9-36, "Reset IMSAI 8080 before running") writes Mode and Command directly, without preamble bytes. The software sequence `00h 00h 00h 40h` (three zero bytes, then IR) comes from the datasheet (note "Internal Reset on Power-up") and is not in the manual; the model accepts both.

Changes compared with the first version (8251A datasheet): Status bit RxRDY follows the RxRDY pin and is always 0 when RxE = 0 (the character remains readable in the FIFO and becomes visible again after RxE = 1); BRKDET appears only when RxD stays low for two consecutive character times (start, data, parity, one stop bit per character, second stop bit sampled in the middle) and ends as soon as RxD is high again. The first character of a break (00h with FE) is stored as before.

Deviations from the real 8251 (intentional): 16-byte FIFO instead of a single register (when the FIFO is full the new character is discarded and OE is set; the real device overwrites the old one); PE/FE/OE are sticky until error reset; RTS is additionally controlled automatically by the FIFO (hysteresis: off from 12 characters, on again at 8); CTS (generic `SIO_CTS_ENABLE`, default off = like "CTS permanently enabled" according to manual page 9-29) blocks only the **start** of a character. The baud rate does not come from a clock input, but from `SIO_BAUD_DIV` (system clocks per baud clock; one bit time lasts `SIO_BAUD_DIV` x clock factor clocks). This matches the real card: its baud clock is fixed at 16 x baud rate; according to the manual the rates of the table apply only at x16 (page 9-27, 9-35). 651 at 100 MHz yields exactly 9600 baud; the real card divides the 2 MHz clock by 13 (153.8 kHz = 16 x 9615 baud, page 9-5 section SIO Theory of Operation); `SIO_BAUD_DIV` = 650 would reproduce this clock exactly. The real card reaches at most 9600 baud asynchronously (page 9-1, 9-2); the generic allows more (the J5 profile names up to 115200 baud).

Baud rates of the SIO-2 (jumpers in socket B11, channel A on pin 12, channel B on pin 11; pin 1 = 9600, 2 = 4800, 3 = 2400, 4 = 1200, 5 = 600, 6 = 300, 7 = 150, 8 = 110 baud at x16; synchronous 16 times that): manual page 9A-10 and 9A-14 (socket A5 of the SIOC, "arranged identically with B11"), examples page 9-35 (110 baud = pin 8, 1200 baud = pin 4). 110 baud is produced by dividing the 2400-baud line by 11 and 2 (page 9-5). Any other rates (15 Hz to 56 kHz clock) via the SIOC board (page 9A-1, 9A-10).

Interrupt: `int_req[7:0]` (one bit, `SIO_INT_LINE`) pulls the corresponding `VI*` line (open collector) on `SIO_INT_ON_RX` (RxRDY) or `SIO_INT_ON_TX` (TxRDY). INTA is not answered (no RST vector); software must service the interrupt itself via polling status/handler. This matches the manual as far as it goes: the SIO-2 itself does not answer INTA; the priority logic is on the PIC-8 (page 9-1). The manual knows **more** than the model: four OR-combined sources TxRDY, TxEMPTY, RxRDY, and SYNDET, enableable per channel by a control-port bit (b0/b4), routed by jumper in socket D3 to any of the lines VI0..VI7 (page 9-5, 9-21, 9-22, 9-30, 9-31). TxRDY and RxRDY drop when the function is disabled by the Command byte (the model does this via pins `txrdy_pin`/`rxrdy_pin`); TxEMPTY drops only by writing a character (not modelled).

## J5 profile "serial v1" (top-level port `exp`, XDC unchanged)

| EXP | Signal | Direction | | EXP | Signal | Direction |
|---|---|---|---|---|---|---|
| 0 | TXD1 | out | | 8 | SCL | Hi-Z (Phase 1) |
| 1 | RXD1 | in | | 9 | SDA | Hi-Z (Phase 1) |
| 2 | RTS1_N | out | | 10 | LED_TX | out |
| 3 | CTS1_N | in | | 11 | LED_RX | out |
| 4 | reserved | Hi-Z | | 12..15 | reserved | Hi-Z |
| 5 | DSR1_N | in | | 6 | ADP_OE_N | Hi-Z (safe default) |
| 7 | ADP_INT_N | in (unused) | | | | |

`ADP_OE_N` remains Hi-Z (the adapter pulls it to "disabled" via a pull-up); only `ADP_FORCE_ENABLE = true` drives low. Reading the adapter ID over I2C is not part of Phase 1. Without `ENABLE_SIO2` all 16 lines are Hi-Z.

Polarity and RS-232 according to the manual: The 8251 inputs DSR and CTS are active low (datasheet: status bit b7 = 1 when the DSR pin is low; CTS low permits transmission); `DSR1_N`/`CTS1_N` in the J5 profile are likewise active low, so the model matches pin for pin. The SIO-2 uses RS-232 receivers 75189 and drivers 75188 (bill of materials, PDF pages 18 and 20; page 9-5, section SIO Theory of Operation); the inversion RS-232 "ON" (positive) = pin low is confirmed indirectly: the manual achieves "CTS permanently enabled" with +5 V on the RS-232 side (page 9-29, section Jumper Socket A3/B8), although the 8251 pin is active low. Connector pinout of the SIO-2 (page 9-23, section SIO Board I/O Pin Definitions; 25-pin EIA connector / 26-pin ribbon connector): 2 BA TXD (ribbon 3), 3 BB RXD (5), 4 CA RTS (7), 5 CB CTS (9), 6 CC DSR (11), 7 AB signal ground (13), 8 CF Carrier Detect (15), 20 CD DTR (14), 15 DB and 17 DD transmit/receive clock (4, 8); TTL levels for DTR, DSR, data out, and data in lie on free pins (the TTL lines are marked inverted there). With jumper sockets A3 (channel A) and B8 (channel B) the card can be wired as the "terminal end" (jumpers straight through, TXD on pin 2, corresponding to DTE) or as the "computer end" (pairs TXD/RXD, RTS/CTS, DTR/DSR swapped, TXD on pin 3, corresponding to DCE) (page 9-24, 9-29); the example on page 9-35 shows the crossed variant. The manual does not use the terms DTE/DCE; the assignment is inferred from the pin description. The J5 profile brings out neither DTR nor Carrier Detect (`dtr_n` remains open).

## Boot ROM

256 bytes at 0000h..00FFh (`ROM_BASE`), active after RESET\*/POC\*. The image is generated from `bootrom/hexloader.asm` with the own two-pass assembler `bootrom/asm8080.py` (`bootrom/build_bootrom.py`, check with `--check`; cross-checked with `z80dasm`). Current image: 207 bytes occupied, sum 29759, XOR 93 (in `bootrom_image_pkg.vhdl`, generated, checked in).

The end of the overlay is an `OUT FDh` (`DISABLE_PORT`), executed by the loader from a 5-byte trampoline in RAM (FFF0h). The internal RAM personality is additionally masked per address via `phantom_ovl` (RAM outside the window remains readable and writable so that the loader can fill RAM).

### PHANTOM\* driver (bus line pin 67)

**Hardware path (checked from the KiCad netlist export of the client board, nothing changed):** Bus pin 67 (net `PHANTOM*`) -> Q16 drain (TN0702N3-G, gate at +3.3 V, source at net `F_PHANTOM*`) -> J3-44 and RN2 pin 3 (10 kOhm to +3.3 V) -> FPGA pin L1 (`B34_L1_P`), XDC port `f_phantom_n` (`LVCMOS33`, `PULLUP true`). Q16 is a non-inverting, bidirectional pass MOSFET: FPGA pin `'0'` pulls the bus line low, `'Z'` releases it (idle state high via RN2 and the FPGA pull-up; the bus line itself hangs on the backplane pull-up). Before configuration the FPGA pins are high-impedance, so the line is released. The FPGA reads back its own drive action (feedback). The front panel hangs on PHANTOM\* only with an input (U16, function unverified); the master FPGA never drives PHANTOM\*.

**Behaviour (`DRIVE_BUS_PHANTOM`/`BOOTROM_DRIVE_PHANTOM`, now default true; without `ENABLE_BOOTROM` the line is never touched):**

* Active low, only `'0'` or `'Z'`, never `'1'` (`od()` at top level). PHANTOM\* is pulled as long as the overlay is active, the bus is in slave mode, and the address lies in the window 0000h..00FFh, for read **and** write cycles (IEEE 696: memory slaves must be disabled for both when PHANTOM\* is low) and also for I/O cycles with a window address.
* PHANTOM\* is driven from a falling-edge register. The window decode still uses the second address synchronizer stage. While the overlay is active, the bus is in slave mode, and the address is in the window, that register pulls the line on the falling clock edge of the same 10 ns cycle. A register (`hold_r`) keeps the line low after the address leaves the window, until the strobe has ended. The drive is released on RESET\*/POC\*, outside slave mode (DMA/HOLD), and after `OUT FDh`. SLAVE\_CLR\* changes nothing. The overlay mask `phantom_ovl` is decoded from the same second address stage and is already in the FPGA clock, so the RAM applies it without a second synchronizer.
* The release after the window is held until the strobe end plus synchronizer plus one clock (strobe hold). Reason: IEEE 696 requires tPOV = 30 ns overlap also after the strobe; the master previously held the address after pDBIN for only 0 ns when a cycle followed without a pause (IEEE tDBAS: 50 ns; the previously named “about 10 ns” were the interval of the next PHANTOM\* edge to the strobe end, see `sim/docs/timing-sources.md` section 3a). Since `RD_HOLD_NS` = 70 ns in `s100_master.vhdl` it holds address and status 70 ns after pDBIN low. The strobe hold remains (decision: keep it until it has been measured on the setup); it also covers masters whose address changes earlier.
* `OUT FDh`: PHANTOM\* is released still during the pWR\* pulse of the cycle (simulation: about 40 ns after the falling pWR\* edge); from then on the other card answers.
* `EXT_PHANTOM_SELECT` is ignored as long as the FPGA itself drives (otherwise feedback).

**IEEE 696 values and assumptions:** tPOV = 30 ns (Table 8/Figure 15, printed pp. 36-37), tAST 70 ns, tSTDB 20 ns, tDBAS 50 ns, tWRASD 100 ns. From this **derived** (not in the standard): address valid until PHANTOM\* low at most about 60 ns (90 ns minus 30 ns tPOV; the testbench budget). The pull-up value named in the standard text (360 ohm?) is not reliably readable from the text, **unverified**. Assumption: the RC rise time of the pull-up and the delay of Q16 are modelled in the simulation only as a fixed transit time.

**Timing of the simulation (TYP/MIN/MAX/SETUP\_WC/HOLD\_WC, bus side):** After the falling-edge drive register, TIMING MAX and TIMING SETUP\_WC at client phase 3000 ps measured address to PHANTOM\* low at 59.047 ns, inside the 60 ns budget. A rising-edge drive register measured 64.047 ns and missed that budget. The earlier combinational drive measured 54.062 ns. The earlier 10..44 ns range was measured before the second address synchronizer stage. No tPOV overlap violation was reported on the falling-edge drive. **Not modelled:** rise time through pull-up RC, backplane delays, input stage of the other cards.

**Measuring on the hardware (all open):**

1. Time from address valid (A15..A8) until PHANTOM\* low at bus pin 67, with various cards/backplanes. To be measured are the delays through the two-flop address synchronizer, the window decode, the falling-edge drive register, Q16, and the fall time.
2. Rise time (release) of PHANTOM\* through the pull-up against the line capacitance, until a foreign card is enabled again; comparison with the start of the next cycle.
3. Overlap with other cards: PHANTOM\* must be low at least 30 ns before the strobe and remain low 30 ns after the strobe; also the time from cycle start after RESET\* until the first assertion (first instruction fetch).
4. Behaviour with a real RAM card in the same slot range and with the front panel plugged in: Does the card disable read and write, does the data bus remain free of conflicts, does the front panel (U16) change anything?
5. Initial state at power-on: the line remains released before/during configuration and in reset (oscilloscope on pin 67 at power-on).

Loader protocol (mode 8N1 x16, ASCII, hex digits uppercase): Loader sends `>` (ready). Host sends Intel Hex lines; for each good record the loader answers `.`. Errors: `C` checksum, `A` address below 0100h, `T` record type not 00/01. EOF record (01): address not equal to 0000h = start address, loader switches the overlay off and jumps; 0000h = only `K` and wait for the next file. Limits: no check against stack (FFE0h) and trampoline; no extended address records.

## Generics (top level)

| Generic | Default | Meaning |
|---|---|---|
| `ENABLE_RAM` / `ENABLE_SIO2` / `ENABLE_BOOTROM` | true / false / false | Personalities |
| `SIO_BASE_PORT` | 02h | Data port, status +1 |
| `SIO_BAUD_DIV`, `SIO_FIFO_DEPTH` | 651, 16 | Baud divider, FIFO depth (16..64) |
| `SIO_CTS_ENABLE` | false | CTS blocks the transmit start |
| `SIO_INT_LINE`, `SIO_INT_ON_RX`, `SIO_INT_ON_TX` | 0, false, false | Interrupt |
| `SIO_LED_STRETCH` | 5 000 000 | LED stretch in clocks (50 ms) |
| `ADP_FORCE_ENABLE` | false | Drive `ADP_OE_N` low |
| `BOOTROM_DRIVE_PHANTOM` | true | Drive the PHANTOM\* line (open collector, low only); takes effect only with `ENABLE_BOOTROM` |

The generics are also passed through by the behavioural model `client_board_behav` and by the board generator (`sim/board_gen/gen_board.py`).

## Tests

`sim/tb/tb_s100_sio2.vhdl`, five configurations (`CFG`) in three stages (BEHAV, STRUCT, TIMING; TIMING additionally with corner values): `FAST` (RAM+SIO+ROM, baud divider 8, CTS, interrupt), `LOADER` (divider 16, phantom driver), `REAL_BAUD` (divider 651, ADP forced), `SIO_ONLY`, `PHANTOM` (RAM off, boot ROM with driver plus a second memory card `sim/models/s100_mem_card_model.vhdl`, which answers only when PHANTOM\* is high). `LOADER` also runs in TIMING with the corners MIN/MAX/SETUP\_WC and contains the same PHANTOM\* monitors.. Each run has a watchdog (12 ms, loader 80 ms), bus monitors (stuck contact, DI valid <= 70 ns, DI release, `exp` pins) with minimum coverage.

| Scenario | Checks |
|---|---|
| S0 | J5 pins after reset, `ADP_OE_N` Hi-Z, unassigned ports |
| P | PHANTOM\* driver (`PHANTOM` only): (a) only the ROM answers in 0000h..00FFh as long as PHANTOM\* is low, also for back-to-back cycles and 200 mixed read cycles; (b) after `OUT FDh` (also with window address 00FDh) PHANTOM\* is released in the pWR\* pulse and the other card answers at all 256 window addresses; writes land there; (c) no bus conflict (data bus never X/driven twice); (d) PHANTOM\* released in RESET\*/POC\* and with the overlay switched off, also with a window address on the bus; (e) timing monitor: assertion <= 60 ns after address, release no earlier than tPOV = 30 ns after the strobe, assertion in time before the strobe. A further monitor reports every low on PHANTOM\* when `ENABLE_BOOTROM=false`/driver off. |
| S1 | ROM image byte for byte plus checksum, window masking, RAM regression, ROM off, external PHANTOM\* |
| S2 | Status after reset, DSR, **sample program of the manual (page 9-36: without preamble bytes Mode `CAh`, Command `27h`, 7N2 echo via port 02h/03h)**, Mode/Command sequence, TxEN disable |
| S3/S4 | Transmit frame and baud time (edge grid), 7E1/8O1/8N2/5N1/7O2, parity |
| S5/S6 | Receive, RxRDY (status bit follows RxE, character remains readable), loopback (pattern, burst) |
| S7 | PE, FE, BRKDET (18 bit times low: no BRKDET, 42: BRKDET), sticky flags, error reset, send break |
| S8 | FIFO order, RTS hysteresis, overrun OE |
| S9 | CTS disable only at frame start |
| S10 | Character arrival during a status/data read cycle (3 x 60 time offsets, incl. empty FIFO) |
| S11/S12 | Back-to-back cycles (ROM->SIO, SIO->ROM, RAM->ROM), polling with 13.5 us per round (2 MHz clock) |
| S13 | Interrupt on VI3\*, polarity, disable |
| S14 | RESET\*/SLAVE_CLR\* behaviour |
| R | Divider 651 = 9600 baud within 0.1 % |
| L | 8080 model executes the loader from ROM, hex file from the terminal model, error replies (`C`, `A`, `T`), flow control, loaded test program prints `PASS` |

Models: `sim/models/uart_terminal_model.vhdl` (terminal/UART, checks edge grid, error frames), `sim/models/cpu8080_model.vhdl` (8080 subset: NOP HLT XCHG PCHL RLC RRC MOV MVI LXI INX DCX DAD INR DCR ADD SUB ANA XRA ORA CMP ADI SUI ANI XRI ORI CPI JMP/Jcc CALL RET IN OUT LDA STA LDAX STAX PUSH POP; unknown opcodes abort with `failure`; controls the master sequencer as bus master). Runtime of the full suite: about 181 s, 89 runs (exit 0; 82 gating runs, three known finding runs, not gating, remain red).

## Comparison with the SIO-2 manual and the 8251A datasheet

Short form of the citations: "Manual p. X" = "IMSAI SIO-2 Manual, page X, section Y" (file `s100-bus-client-fpga/docs/IMSAI SIO2-2_B Manual.pdf`; section Y is in the table); "DB" = Intel 8251A datasheet 205222-002 (source see above).

### Confirmed (manual or datasheet)

| Item | Evidence |
|---|---|
| Channel-1 ports 02h (data) / 03h (control/status), A0 = C/D, A1 = channel A | Manual p. 9-20/9-21 (User Guide, SIO Board Addressing), sample program p. 9-36 (Sample sequence); board address 00h corresponds to the example "0-" on p. 9-35 (Example Jumpers) |
| Chip 8251 (two per card, channels A and B) | Manual p. 9-1 (Functional Description), bill of materials (PDF page 20) |
| RxRDY = status bit 1 | Manual p. 9-36 (`ANI 02h`, "mask out all but receiver ready") |
| Mode `CAh` = 7 data bits, 2 stop bits, no parity, x16; Command `27h` = TxEN, DTR, RxE, RTS | Manual p. 9-36 and DB Figure 8/12 |
| Further Mode, Command, and status bits (TxRDY b0, TxE b2, PE b3, OE b4, FE b5, SYNDET/BRKDET b6, DSR b7; EH, IR, RTS, ER, SBRK, RxE, DTR, TxEN) | DB Figure 8, 12, 13 (the manual refers to Intel for this, p. 9-20) |
| After RESET\* first the Mode command, no software reset sequence needed | Manual p. 9-36; sequence 00h 00h 00h 40h and IR (Command b6) according to DB "Internal Reset on Power-up" |
| Status bit TxRDY = buffer empty, without TxEN/CTS masking; DSR b7 = 1 when DSR pin low; CTS low permits transmission | DB Figure 13 with Note 1, pin description |
| CTS is not readable via the 8251; control port mirrors CTS/Carrier Detect | Manual p. 9-22 (User Guide) |
| Baud clock fixed 16 x baud rate, rates apply for x16; 2 MHz / 13 | Manual p. 9-5 (SIO Theory of Operation), p. 9-27 |
| Baud table 9600/4800/2400/1200/600/300/150/110 | Manual p. 9A-10, p. 9A-14 (SIOC, socket A5 "identical with B11"), examples p. 9-35 |
| Channel 1 wireable as terminal/computer end (DTE/DCE), connector pinout | Manual p. 9-23, 9-24, 9-29 |
| DSR/CTS active low at the 8251 pin, RS-232 receivers invert | DB; manual p. 9-29 (CTS permanently enabled via +5 V), 75188/75189 according to the bill of materials (PDF pages 18, 20) |
| INTA is not answered by the SIO-2 (priority logic on PIC-8), line by jumper to VI0..VI7 | Manual p. 9-1, 9-30, 9-31 |
| TxRDY/RxRDY interrupts drop when the function is disabled | Manual p. 9-21 |

### Still open (neither confirmed nor refuted)

| Item | Reason / check source |
|---|---|
| Channel 2 (04h/05h) and control port 08h (interrupt enable, CTS, Carrier Detect) | The manual describes them (p. 9-21/9-22); the model **does not reproduce them**. The polarity of the CTS/Carrier bits in the control port is not in the text, only in the missing schematic |
| Interrupt sources TxEMPTY and SYNDET, enable by control-port bit | Not modelled (see Interrupt above); VI\* polarity not in the manual (S-100: active low) |
| RESET\* connection of the 8251 | Only suggested by the sample program (p. 9-36); no schematic in the PDF |
| 8251 (manual) versus 8251A (datasheet) | BRKDET and the inhibit of status update on read are 8251A features (DB); datasheet of the 8251 without "A" not evaluated |
| Switching off TxEN/CTS during a transmission | DB: the USART still transmits the previously written data; the model transmits only the current character, a buffered character waits |
| Pin assignment of baud socket B11 | The manual refers to the schematic (missing in the PDF); the assignment is established only indirectly (SIOC socket A5, examples p. 9-35); pin 14 (75 baud) exists according to p. 9A-14 only on the SIOC socket |
| The manual contradicts itself | Maximum synchronous rate 56 000 baud (p. 9-1) versus 38 400 baud (p. 9-2); upper address in memory mode "hex FF or octal 376" (p. 9-20) versus FEh (p. 9-1, 9-4, 9-21, 9-34). Both do not affect the code (memory mode and synchronous mode are not implemented) |
| Memory mode (memory-mapped, upper address FEh, socket D6) | Not implemented (p. 9-1, 9-4, 9-34) |
| DB9 connector of the J5 adapter | Fitted: DCE (Data Circuit-terminating Equipment, modem side), crossed like the computer end of the SIO-2 (p. 9-23, 9-24, 9-29, example p. 9-35); a straight cable connects the adapter to a PC (adapter README, section 3.4). DTR/DSR/DCD are not assigned on the DB9 (MAX3232 has only two drivers/receivers). The buffers need `ADP_FORCE_ENABLE=true`. |
| Actual monitor commands/memory map that presuppose the SIO-2 (e.g. IMSAI monitor, CP/M BIOS) | CP/M IMSAI BIOS sources, z80pack |
| PHANTOM\* driver times (address -> low, release, RC rise, overlap tPOV = 30 ns) on the real bus | Measurement (see section PHANTOM\* driver), IEEE 696 Table 8/Figure 15 |
| Derived budget "address -> PHANTOM\* low <= 60 ns" and pull-up value (360 ohm?) | Check IEEE 696 in the original, backplane schematic |
| Behaviour of real RAM cards (do they disable read and write when PHANTOM\* is low, how fast?) and function of U16 in the front panel | Datasheets/schematics of the cards, measurement |
| Port FDh as overlay disable | Freely chosen, not provided in the manual; the card occupies 16 ports from its board address, FDh collides only at board address F0h |
| Timing of TxRDY/TxE against the real device (clock delays up to 28 clocks according to DB), behaviour on a Mode change | DB (AC characteristics), comparison with z80pack |

## Risks

* The RAM personality is selected by generics. The clock-domain-crossing fix also changed the address and data capture in `personality_ram4a4.vhdl`. The system test run and the RAM part of S1/S14 check the default generics.
* PHANTOM\* driver: timing against real cards unverified (see measurement list). Cards with a fast strobe or without disable on write cycles can collide with the overlay (data-bus conflict between ROM and RAM card, or RAM overwritten by accident).
* PHANTOM\* is driven from a falling-edge register whose input is the window decode of the second address synchronizer stage. A metastable first stage is resolved by that second stage before the window decode. The pin changes only on a clock edge.
* The driver can never pull the bus high (only `'0'`/`'Z'`), and without `ENABLE_BOOTROM` the line remains released; both are checked in the simulation. In slave mode off (DMA) it is not driven.
* The simulation master held the address after pDBIN for only 0 ns on a following cycle without a pause (IEEE tDBAS: 50 ns); fixed in `s100_master.vhdl` (hold now 70 ns, gating monitor `rd_hold_mon`). The strobe hold in the client remains until it has been measured on the setup.
* A Vivado 2022.2 implementation of the SIO-2 client (`ENABLE_SIO2=true`, `ADP_FORCE_ENABLE=true`) was rerun on 22 December 2026 after the DMA clock-domain-crossing fix. Timing at 100 MHz was met: WNS +0.256 ns, WHS +0.023 ns. The optional SIO-2 plus boot ROM build also met timing, WHS +0.059 ns. CDC-1 Critical was zero on both builds. DRC reported no `RTSTAT-10`. DRC and `report_io` results are in `vivado/REMAINING_CHECKS.md`. New paths at top level (`exp`) are covered in the XDC by `set_false_path` on `exp[*]`.
* Simulation only; the loader is 8080 machine code, untested against real hardware or z80pack.

## XDC notes

* `PULLUP true` is already set in `te0725_s100_client_rev2.xdc` for `exp[1]` (RXD1), `exp[3]` (CTS1_N), `exp[5]` (DSR1_N), `exp[7]` (ADP_INT_N), `exp[8]` (SCL), and `exp[9]` (SDA). Vivado 2022.2 `report_io` on 22 December 2026 showed those pull-ups. Hardware was not checked.
* `exp[6]` (`ADP_OE_N`) has no FPGA pull-up. The adapter holds that line high.
* `DRIVE 8` and `SLEW SLOW` for `exp[0]`, `exp[2]`, `exp[10]`, and `exp[11]` are still not set. Those pins use the Vivado default.
