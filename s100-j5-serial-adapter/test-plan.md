# Test plan: serial adapter in simulation and on hardware

Part of the specification, overview in [README.md](README.md). **No VHDL** is written and nothing under `sim/` is changed (other editor). The proposals below are requirements for future files.

Abbreviations: **UART** = Universal Asynchronous Receiver/Transmitter (function/device of the asynchronous serial interface); **FIFO** = First In First Out (buffer memory); **TB** = Testbench (VHDL test environment); **VHDL** = hardware description language; **nvc** = the VHDL simulator used in `sim/run_cosim.sh`; **8N1** = 8 data bits, no parity, 1 stop bit; **CRC** = Cyclic Redundancy Check; **ROM** = Read-Only Memory; **PHANTOM*** = S-100 line that selects another device on the bus (here the boot ROM) instead of RAM; **CR/LF** = carriage return/line feed (ASCII 13/10); **Intel-Hex** = text format for programs (`:LLAAAATT...CC`); **IN/OUT** = 8080 instructions for the input/output range; **SIO-2** = IMSAI card with two serial channels.

## 1. Status and time window of the existing suite (checked)

- The main bench `sim/tb/tb_s100_system.vhdl` has a **watchdog of 500 us** (lines 291 to 295: `wait for 500 us` with `WATCHDOG TIMEOUT at 500 us`).
- One character (8N1 = 10 bits) lasts: 9600 baud = 1.04 ms, 115200 baud = 86.8 us. Even one character at 9600 baud exceeds the watchdog. A 43-character hex line at 115200 baud needs 3.7 ms.
- Consequence: a UART test does **not** fit into the existing bench. Proposal (decision lies with the editor of `sim/`): dedicated bench `tb_s100_serial.vhdl` with its own watchdog (proposal 50 ms) and **accelerated baud rate**: generic `CLKS_PER_BIT` of the UART core (for example 4 to 16 instead of 868 clocks at 100 MHz and 115200 baud), plus the same number as generic `BIT_CLKS` in the UART model. The watchdog stays short enough to find hangs.
- The acceleration is permissible only as long as the clock synchronisation (sampling in the bit centre) in the test matches the production value in function: keep separate in the test plan: (a) fast runs with small `CLKS_PER_BIT` for functional test, (b) **one** run with the real divider 868 for baud-rate accuracy (duration a few ms).
- Platform: `sim/run_cosim.sh` uses `nvc`; on this VM neither `nvc` nor `ghdl` is installed (according to the report, not checked again), so no simulation can be run here.
- J5/`exp` is connected in **no** board model (report, section 4.2; the models lie under `sim/`, they belong to the other editor).

## 2. Simulation

### 2.1 UART counterpart model (`sim/models/`, new file, proposal)

Requirements:

1. Generics: `BIT_CLKS` (clocks per bit), `PARITY` (none/even/odd), `STOP_BITS`.
2. Transmit side: send characters from a constant table or file (Intel-Hex text) onto `RXD1` of the FPGA, optionally with gaps between characters, optionally with intentional framing error and overrun (too fast in succession).
3. Receive side: sample `TXD1` of the FPGA (start-bit edge, centre of each bit), characters into a buffer, report framing error (stop bit not high), compare the result with the expected text.
4. Flow control: read `RTS1_N` of the FPGA and pause transmit; drive `CTS1_N` and `DSR1_N`.
5. Adapter through-wiring: the model hangs directly on the `EXPn` lines according to `pin-profile.md` (EXP0 = `TXD1` and so on). The adapter buffer (74LVC245) and the series resistors are transparent for function and are **not** to be simulated. Pull-up effects only if `ADP_OE_N` stays disabled.
6. ID-EEPROM: simple I2C slave model (address 0x50, read accesses) that delivers the data record from `pin-profile.md`, section 5. Test cases: magic wrong, CRC wrong, no ACK (no adapter), profile number wrong.

### 2.2 Test cases (bus level, via `CYC_IO_READ`/`CYC_IO_WRITE` of the master sequencer)

All port addresses and bit assignments **unverified, from memory** (SIO-2/8251), until the manual is available. Sources see README.

| No. | Test case | Expectation |
|---|---|---|
| S1 | Reset (`RESET*`, `POC*`, `SLAVE_CLR*`): read status | `TxRDY` set (bit 0), `RxRDY` cleared (bit 1), no error bits |
| S2 | Write mode and command byte (8N1, x16, transmit/receive on) | No bus error, UART starts |
| S3 | Write one character (`OUT`) | `TxRDY` falls, `TXD1` shows start bit, 8 data bits (LSB first), stop bit, then `TxRDY` again 1 |
| S4 | Send character from the model, poll `RxRDY`, read | Value matches, `RxRDY` cleared after read (side effect of reading) |
| S5 | Status byte stable during a read cycle: character end falls into a status read cycle | Value does not change in the cycle (see report 2.3, freeze read data) |
| S6 | 16 characters in succession with `RTS1_N` level: FIFO fills, `RTS1_N` goes high at the threshold | no overruns, no character loss when reading at the CPU rate |
| S7 | Framing error (stop bit 0) | `FE` set, cleared by error reset |
| S8 | Overrun: character without reading, FIFO full | `OE` set, oldest or newest character discarded in a defined way (decision open) |
| S9 | `RESET*` in the middle of receive | Receiver goes idle, no half character |
| S10 | Port decoding: access to neighbouring port addresses and memory cycles of the same address | UART does not answer, no bus conflict (data stay high-impedance) |
| S11 | Address `A15..A8` unequal to `A7..A0` (other masters do not place a mirrored address) | only `A7..A0` decides (as the RAM personality) |
| S12 | Hex upload (Intel-Hex, 3 lines, with error line), loader as 8080 program only if a CPU is present; otherwise simulated master cycle | Acknowledgement bytes in the correct order, checksum error reported |
| S13 | ID read: five cases from 2.1 item 6 | With a valid ID: `ADP_OE_N` goes low. Otherwise it stays high |
| S14 | Real baud rate (868 clocks per bit at 100 MHz) | Character arrives after 86.8 us +/- 1 %, no bit error (one run) |
| S15 | Timing: `TXD1` idle level high after reset and while `ADP_OE_N` is high | always high (no twitch) |

Connection in `gen_board.py`/`client_board_*`: the `exp` lines would have to be brought out as a port of the client board models (see report 4.3). That concerns files under `sim/` and does not belong to this assignment.

## 3. Hardware

| Stage | Setup | Check | Passed if |
|---|---|---|---|
| H0 | Adapter alone, laboratory supply 3.3 V on J1 pin 3 and ground, **no** client card, no TTL module on J2 | Current (target under 30 mA with MAX3232), idle level at J4 pin 2 negative (mark), I2C read: ACK on address 0x50 | Voltages, RS-232 idle level, and ID valid |
| H1 | Backfeed check: DB9 counterpart on, adapter 3.3 V off | Voltage at `TP2` and current from the counterpart into the adapter rail | no appreciable backfeed via the MAX3232 receivers |
| H2 | Loop: jumper between J4 pin 2 and pin 3 (TXD to RXD) | Terminal program via a USB-RS-232 adapter with real RS-232 levels, 9600 8N1 | Echo correct |
| H3 | Adapter on client card (J5 cable), FPGA test image with echo `RXD1` to `TXD1` | Terminal: echo at 9600 and 115200 | no character loss at 1000 characters |
| H4 | As H3 with flow control `RTS1_N` | Long text (100 kB) by script, FPGA reads slowly | no loss with active RTS handshake, with loss without (shows that FIFO and flow control are needed) |
| H5 | Hex upload with `pyserial` (below) against an FPGA test image with "hex-line checker" (still without CPU) | Acknowledgements, checksum error detected | all lines acknowledged |
| H6 | With real or future CPU: boot ROM via `PHANTOM*`, loader, program start | see section 4 | Test program runs |

Measuring equipment: multimeter, logic analyser with at least 4 channels (test points TP3..TP6), USB current meter.

### 3.1 `pyserial` script (requirements, no code in the repository)

- Parameters: port (Mac: the device name of the USB-RS-232 adapter, often `/dev/cu.usbserial-*`), baud rate 9600, file (`.hex`), line delay.
- Sequence per line: send line (`:LLAAAATT...CC` plus `\r`), wait for **acknowledgement character** (for example `.`), timeout 1 s, then retry at most 3 times. Error character `?` aborts.
- After the last line (type 01 end of file) wait for the start message. Then display program output.
- Create the object first without a port (`serial.Serial()`), set `dtr=False` and `rts=False`, only then assign `port` and call `open()` (pyserial otherwise switches DTR/RTS on at open; the operating system can also set DTR briefly at open, unverified; `DSR1_N` then twitches, see risk A11).
- Optional mode without acknowledgement (pure playback with fixed character pause, for example 2 ms per character not needed at 9600 baud).
- Software stock usable from the repository: `simulator/` contains `tapes/*.hex` (according to the report, paper-tape library of the web frontend). Check that the files contain pure 16-bit addresses (type 00/01).

## 4. Requirements of the boot ROM/hex loader on the serial interface

(The FPGA side of the boot ROM is not part of this assignment.)

1. **Status query:** query only by polling (`IN status`, bit test, branch). No interrupts needed. Status byte must be stable during a read cycle.
2. **Reading the data port clears `RxRDY`**, writing resets `TxRDY`. The behaviour matches the 8251 model (unverified).
3. **Minimum commands:** reset/initialise the interface (on the 8251: three zero bytes, reset command 0x40, mode byte, command byte), then poll. Values (unverified, from memory): mode 0x4E (8N1, divider 16), command 0x37 (transmit/receive on, `DTR`, `RTS` active, reset errors).
4. **Baud rate:** fixed in the FPGA (generic), not programmable by the loader. The original SIO-2 sets the rate via jumpers (unverified).
5. **Buffering:** at least one hex line (for 16-byte records 43 characters plus CR/LF), thus **FIFO with 64 bytes** (better 256), `RTS1_N` to high from about 3/4 full. Rationale: see risk A9 (at 115200 baud the 8080 has only about 17 instructions per character left, estimate).
6. **Acknowledgement per line:** the loader sends one character after each valid line (for example `.`), on checksum error `?`. The host waits for that. This makes the upload independent of the computing speed of the 8080. Throughput: one line with 16 bytes plus acknowledgement needs about 4 ms at 115200 baud plus USB latency (1 to 16 ms), giving roughly 1 to 4 kB/s (estimate). An 8 kB program thus needs a few seconds.
7. **Hex formats:** type 00 (data), type 01 (end, start address optional via a dedicated line or command `G aaaa`). Types 02, 04, 05 not needed (16-bit addresses).
8. **Switching off the boot ROM:** the loader must switch off `PHANTOM*` (output to a control port, still to be defined) before it jumps into the loaded program. Description belongs in the specification of the boot-ROM personality.
9. **Echo:** sending characters back one by one is optional (slows down). Recommendation: no echo during hex loading, echo in terminal mode.
10. **Error bits:** the loader checks `OE`, `FE`, `PE` and reports `?` instead of silently losing characters.
11. **Timing at start:** the loader announces itself after reset with a text line (for example `IMSAI>`), so that a terminal program immediately sees a visible sign of life.
