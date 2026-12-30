# J5 profile "serial v1": pinout of the expansion socket

Part of the specification of the serial adapter, overview in [README.md](README.md).
Machine-readable version of the table: [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv).

Abbreviations (explained at first use): **J5** = designation of the 2x20 shrouded header (pin header with protective shroud, 2.54 mm pitch) on the client board, value "Expansion"; **EXP0..EXP15** = the 16 net names of the free FPGA lines; **FPGA** = Field Programmable Gate Array (freely programmable logic device); **UART** = Universal Asynchronous Receiver/Transmitter (function/device for the asynchronous serial interface); **TXD/RXD** = Transmit/Receive Data; **RTS/CTS** = Request/Clear To Send (hardware flow control); **DTR/DSR** = Data Terminal Ready/Data Set Ready (ready lines); **I2C** = Inter-Integrated Circuit (two-wire bus of clock SCL and data SDA); **EEPROM** = Electrically Erasable Programmable Read-Only Memory; **LVCMOS33** = Low-Voltage CMOS at 3.3 V (level standard of the FPGA bank); **XDC** = Xilinx Design Constraints (pin and timing constraints for Vivado); **MRCC** = Multi-Region Clock-Capable (clock-capable FPGA pin); **ESD** = Electrostatic Discharge; **OD** = Open Drain (output pulls only to ground, high is supplied by a pull-up); **DCD** = Data Carrier Detect (carrier detected, modem line); **VI** = Vectored Interrupt (priority interrupt lines `VI0*` to `VI7*` of the S-100 bus); **DNP** = Do Not Populate; **SIO-2** = IMSAI serial card with two 8251; **PIC-8** = IMSAI card for priority interrupt and clock.

## 1. Checked basis (pin numbers)

The pin assignment was checked independently again on this VM: `kicad-cli sch export netlist` (KiCad 10.0.9) on `s100-bus-client/s100-bus-client.kicad_sch`, then evaluation of all nodes of `J5`. Additionally `pcbnew` (Python) on `s100-bus-client.kicad_pcb` for the pad coordinates.

- Pin 1 = `+5V`, pin 3 = `+3.3V`, pins 5, 7, ..., 35 = `EXP0` ... `EXP15` (rule: **J5 pin = 5 + 2 x n**), all even pins 2..40 and pins 37 and 39 = `0V`. This matches the report `j5-mio-sio-discovery.md`; there is **no discrepancy**.
- Per signal: ball and module header come from `s100-bus-client-fpga/te0725_s100_client_rev2.xdc`, lines 134-149 (output of the check script, all 16 lines matching the net in the schematic).
- Position on the board (from `pcbnew`): pin 1 at (75.87 / 30.15) mm, pin 2 at (75.87 / 27.61) mm, pin 39/40 at x = 124.13 mm. The even pins (ground) therefore lie toward the top edge of the board (y = 22.86 mm), the odd pins (signals) toward the middle of the board. The polarising notch of the shroud lies, according to the footprint, on the side of the odd pins, centred (x about 98 to 102 mm); the footprint position is checked, the assignment to the real notch of the purchased connector is **not checked** (manufacturer unknown, there is no part number in the bill of materials).

Naming rule: this document always calls the connector of the client card "Client-J5". The bus master likewise has a `J5` (2x08, CP-A cable adapter) and must not be confused with it.

## 2. The J5 profile concept

A **J5 profile** is a contract between FPGA bitstream and adapter board: it specifies, for all 16 `EXPn` lines, name, direction, active level, idle state, and pull resistors. Each adapter carries its profile in the ID-EEPROM (see section 5). Later adapters (parallel port, PIC-8, MIO-like) get their own profiles, **but must keep the core signals at the same places**, so that the FPGA can identify every card before enabling the outputs:

| Core signal (the same in every profile) | EXPn | J5 pin | Purpose |
|---|---|---|---|
| `SCL` | EXP8 | 21 | I2C clock, ID-EEPROM |
| `SDA` | EXP9 | 23 | I2C data, ID-EEPROM |
| `ADP_OE_N` | EXP6 | 17 | enable of the adapter buffers, active low (adapter pulls to "disabled" via pull-up) |

All remaining 13 lines are profile-dependent. The intended rule is: **all `EXPn` stay inputs (high-impedance) until the ID has been read and the profile is known.** Only then does the FPGA set the profile-correct directions and pull `ADP_OE_N` low. Phase 1 does not read the ID-EEPROM. The serial bitstream enables the buffers with `ADP_FORCE_ENABLE=true`.

## 3. Profile "serial v1" (profile number 0x01)

View: **FPGA**. Direction "out" = FPGA drives, "in" = FPGA reads. Levels: 3.3 V LVCMOS33 (bank 35, not 5 V tolerant). Active-low signals carry the suffix `_N` (repository convention for VHDL ports, for example `f_reset_n`; in the schematic as `*`).

| Signal (VHDL) | J5 pin | EXPn | Direction (FPGA) | Active | FPGA ball | Module header | Description |
|---|---|---|---|---|---|---|---|
| `TXD1` | 5 | EXP0 | out | high (idle high = mark) | K2 | J4-4 | channel 1, transmit data |
| `RXD1` | 7 | EXP1 | in | idle high | H2 | J4-8 | channel 1, receive data |
| `RTS1_N` | 9 | EXP2 | out | low | K1 | J4-3 | channel 1: FPGA can receive (to host CTS) |
| `CTS1_N` | 11 | EXP3 | in | low | F4 | J4-10 | channel 1: host allows transmit (v1: firmware may ignore) |
| `AUX_RSV` | 13 | EXP4 | z (reserved) | - | E3 | J4-12 | reserve, clock-capable pin (MRCC), v1 not connected; reserved as name for later **`DCD1_N`** (Data Carrier Detect, input, active low), see section 7 |
| `DSR1_N` | 15 | EXP5 | in | low | G2 | J4-7 | channel 1: DSR status input. The fitted DB9 does not wire DTR. `R44` is DNP, and pull-up `R35` holds the line high, so the 8251 DSR bit reads not-ready |
| `ADP_OE_N` | 17 | EXP6 | out | low | F3 | J4-9 | core: enable buffers |
| `ADP_INT_N` | 19 | EXP7 | in (open drain on the adapter) | low | D3 | J4-11 | attention/interrupt from the adapter, unused in v1 |
| `SCL` | 21 | EXP8 | out (emulate open drain) | - | J3 | J4-13 | core: I2C clock |
| `SDA` | 23 | EXP9 | in/out (emulate open drain) | - | G1 | J4-15 | core: I2C data |
| `LED_TX` | 25 | EXP10 | out | high | E1 | J4-17 | LED transmit |
| `LED_RX` | 27 | EXP11 | out | high | D2 | J4-19 | LED receive |
| `TXD2` | 29 | EXP12 | z (reserved) | high | C2 | J4-21 | channel 2 (later) |
| `RXD2` | 31 | EXP13 | z (reserved) | high | A1 | J4-23 | channel 2 (later) |
| `RTS2_N` | 33 | EXP14 | z (reserved) | low | B3 | J4-25 | channel 2 (later) |
| `CTS2_N` | 35 | EXP15 | z (reserved) | low | A3 | J4-27 | channel 2 (later) |
| `+5V` | 1 | - | - | - | - | - | supply from the client card (7805), adapter v1 **does not connect it** |
| `+3.3V` | 3 | - | - | - | - | - | supply from the client card (LM1117) |
| `0V` | 2, 4, ..., 40, 37, 39 | - | - | - | - | - | ground (22 pins) |

VHDL adoption (later, not part of this assignment): `exp(0)` = `TXD1` and so on as slices of a 16-bit vector; the order `EXP0..EXP15` matches the XDC (`exp[0]` to `exp[15]`).

### 3.1 Rationale of the assignment

- **Order:** channel-1 signals first (pin 5..15). Core signals stand in the middle (pin 17..23). LEDs and channel 2 at the back. Between all signal conductors there is a ground conductor in the ribbon cable (even pins); that is the standard wiring of a ribbon cable.
- **Modem lines:** `RTS1_N`/`CTS1_N` are justified: an 8080 at 2 MHz can keep up at 115200 baud only with a buffer and pauses (README, section "Risks"), `RTS1_N` reports "buffer full" to the host. The fitted DB9 wires RTS and CTS. It does not wire DTR, DSR, DCD, or RI, because the MAX3232 has only two drivers and two receivers. `DSR1_N` therefore stays high through `R35`. The DSR bit is bit 7 of the 8251 status register (Intel 8251A datasheet). `DCD` has no channel-1 use in v1, but EXP4 stays reserved for a later SIO-2 control port 08h (section 7).
- **Two LEDs:** driven by the FPGA (330 ohm, about 4.2 mA for a red and 0.9 mA for a green LED, see adapter README), independent of buffers.
- **Clock-capable pins:** EXP3 and EXP4 are MRCC. EXP3 carries `CTS1_N` in v1. EXP4 stays unused in v1 (`AUX_RSV`) and is reserved for `DCD1_N` (section 7); thus **no** pin is left free as reserve for an external clock. A baud-rate clock from 100 MHz needs no external clock.
- **Reserve:** v1 uses all 16 lines (15 assigned, 1 reserve). EXP4 is the only free line and is reserved for `DCD1_N`. A further signal (for example a second channel DSR) is not available without a profile change.

### 3.2 Levels, series resistors, pull-ups

Applies to **all** lines: bank 35 is set to 3.3 V according to the repository (bridge on the TE0725 module, according to `port-plan.md`; **module schematic not in the repository, not checked**). On this branch the client card has 220 ohm series resistors `R21` to `R36` and ESD diodes `D9` to `D24` on the `EXPn` lines, and PTC fuses `F2` and `F3` on the J5 supply pins. The connector footprint is `IDC-Header_2x20_P2.54mm_Horizontal`. `PULLUP true` is already set in `s100-bus-client-fpga/te0725_s100_client_rev2.xdc` for `exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`, `exp[8]`, and `exp[9]`. Vivado 2022.2 `report_io` on 22 December 2026 showed those pull-ups. Hardware was not checked. `DRIVE` and `SLEW` on the expansion outputs are still unset.

| Signal | Measure on the adapter | FPGA (client XDC) |
|---|---|---|
| `TXD1`, `RTS1_N`, `TXD2`, `RTS2_N` | 220 ohm in series directly at the buffer input (U2). No pull-up needed (buffer is disabled while `ADP_OE_N` is high) | `LVCMOS33`, proposal `SLEW SLOW`, `DRIVE 4` (unverified, Vivado default is 12 mA fast) |
| `RXD1`, `CTS1_N`, `DSR1_N` | 220 ohm at the buffer output (`U2`) and 10 kohm pull-up to `+3.3V` (defined state with the buffer disabled: mark/inactive) | `PULLUP true` is set on `exp[1]`, `exp[3]`, and `exp[5]`. Vivado 2022.2 `report_io` on 22 December 2026 showed those pull-ups. |
| `RXD2`, `CTS2_N` | 220 ohm at the buffer output (`U2`) and 10 kohm pull-up to `+3.3V` (defined state with the buffer disabled: mark/inactive) | The client XDC does not set `PULLUP` on `exp[13]` or `exp[15]`. `report_io` recorded `PULLUP` only on `exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`, `exp[8]`, and `exp[9]`. |
| `ADP_OE_N` | 10 kohm pull-up to `+3.3V` on the adapter (disabled while the FPGA is not configured or does not recognise a valid adapter), 220 ohm series resistor to the buffer pin `OE` | normal output |
| `ADP_INT_N` | 10 kohm pull-up to `+3.3V` on the adapter, open-drain source | `PULLUP true` |
| `SCL`, `SDA` | 4.7 kohm pull-up to `+3.3V` on the adapter, 100 ohm in series at the EEPROM | output only 0/Z (open-drain emulation), `PULLUP true` for operation without adapter |
| `LED_TX`, `LED_RX` | 330 ohm in series to the LED to `0V` | normal output |
| `AUX_RSV` (later `DCD1_N`) | not connected (test pad optional) | input (high-impedance, no driver) |

### 3.3 Which signals may stay open ("unconnected on the adapter")

| State | Effect | Safe? |
|---|---|---|
| No adapter plugged in (all EXPn open) | FPGA inputs float without pull-up. With `PULLUP true`, `RXD1`, `CTS1_N`, `DSR1_N`, `ADP_INT_N`, `SCL`, `SDA` are defined. The I2C ID read returns no ACK = "no adapter". | yes, if the FPGA leaves all `EXPn` as inputs until then |
| `AUX_RSV`, channel-2 signals open | v1 never drives them (input/Z) | yes |
| `CTS1_N`, `DSR1_N` open on the adapter | pull-up on the adapter: inactive. Firmware must not force `CTS1_N` | yes |
| `ADP_INT_N` open | pull-up: no event | yes |
| `SCL`/`SDA` open | no EEPROM = no ACK. Adapter without ID stays disabled (`ADP_OE_N` high) | yes, but then the adapter uses nothing |
| `ADP_OE_N` open (not connected) | adapter stays disabled because of the pull-up | yes (fail-safe) |
| `+5V` (pin 1) open | v1 does not need it | yes (intentional) |
| `0V` pins | **never** open: connect at least pin 2 (and all others) through | no |

## 4. Electrical limits per direction

- **FPGA to adapter** (`TXD1`, `RTS1_N`, `ADP_OE_N`, `LED_*`): output voltage 3.3 V, current limited via 220 ohm/330 ohm/1 kohm (less than 15 mA in the fault case of a short to ground on the buffer side: 3.3 V / 220 ohm = 15 mA).
- **Adapter to FPGA** (`RXD1`, `CTS1_N`, `DSR1_N`, `ADP_INT_N`): buffer output 3.3 V via 220 ohm, highest level 3.3 V (buffer is supplied from the J5 3.3 V rail, so it can never be higher). That is the core of the protection idea.
- **Bidirectional open-drain** (`SDA`): FPGA and EEPROM pull to ground. High is supplied by the 4.7 kohm pull-up on the adapter board.
- **Edge times:** traces on the client card 79 to 98 mm, ribbon cable according to recommendation at most 30 cm. UART at 115200 baud (bit time 8.7 us) and I2C at 100 kHz are uncritical for that. Fast clocks (SPI above 20 MHz) are **not** designed for this path.

## 5. Identification: ID-EEPROM (I2C address 0x50)

Proposal (format not yet adopted): 24xx02 (256 bytes), address 7 bit 0x50 (A0, A1, A2 to ground). The write-protect pin (WP) is pulled up to `+3.3V` by `R53` (protected). Jumper `JP2` connects `WP` to `0V` when programming. Default: `JP2` open, protected.

| Offset | Length | Contents |
|---|---|---|
| 0x00 | 4 | Magic `4A 35 49 44` = ASCII `J5ID` |
| 0x04 | 1 | Format version of the entry (1) |
| 0x05 | 1 | Profile number (0x01 = serial v1; 0x02 parallel, 0x03 PIC-8, 0x04 MIO-like are only placeholders, not yet defined) |
| 0x06 | 1 | Profile revision (v1 = 1) |
| 0x07 | 1 | Hardware revision of the adapter |
| 0x08 | 2 | Features (bit 0 channel 1, bit 1 channel 2 fitted, bit 2 RS-232 fitted, bit 3 buffer stage present, bit 4 `DSR1_N` wired to the host). For the fitted DB9 population bits 0, 2, and 3 are set, value `0x000D`. Channel 2 and host DSR are not present. The byte order of this 2-byte field is not specified here |
| 0x0A | 2 | Reserved (0) |
| 0x0C | 4 | Serial number |
| 0x10 | 1 | Checksum CRC-8 (polynomial 0x07, start value 0) over bytes 0x00..0x0F |

The FPGA does not read the ID-EEPROM in phase 1. The adapter works when the bitstream sets `ADP_FORCE_ENABLE=true`, which holds `ADP_OE_N` low after reset. Both `ENABLE_SIO2` and `ADP_FORCE_ENABLE` default to false. `R53` holds the EEPROM write-protected while `JP2` is open. Close `JP2` only to program the EEPROM. Pull-up effect of the FPGA before configuration is still open (`PUDC_B` of the module unchecked). `ADP_OE_N` is held disabled by a pull-up on the adapter.

## 6. Decisions already taken for the fitted DB9

- `DSR1_N` is a status bit only. The fitted DB9 does not receive DTR from the PC, and DSR does not reset the computer.
- `CTS1_N` evaluation is the generic `SIO_CTS_ENABLE`, default false. A missing CTS does not block transmit.

## 7. Port 08h (SIO-2 control port): prepared, not implemented

**Decision of the owner:** port 08h of the SIO-2 (at board address 00h) is **left out for now** in the VHDL personality. Neither VHDL (`personality_sio2.vhdl`, `usart8251.vhdl`, `s100_client_main.vhdl`) nor the simulation contains registers, interrupt enables, TxEMPTY, or SYNDET of this port; there is no test scenario for it. The hardware keeps the signals needed for it reachable, so that the port can later be added without a new board. Pinout, ball assignment (XDC), and profile stay unchanged.

What the manual (IMSAI SIO-2 Rev. 3, printed page numbers, PDF page = printed page + 6) says about the port, only as a reference: address bit A3 selects the control port (p. 9-21, 9-22). Read: bit 2/6 = Carrier Detect channel A/B, bit 3/7 = CTS channel A/B, bits 0, 1, 4, 5 always 1 (p. 9-21, 9-22). Write: bit 0/4 = interrupt enable channel A/B, bit 1/5 = Carrier Detect output channel A/B, bits 2, 3, 6, 7 without function (p. 9-21, 9-22). The interrupt arises from OR of TxRDY, TxEMPTY, RxRDY, and SYNDET (p. 9-21, 9-22).

| Signal | Reachable? | Path (net, part, pin) | Direction, active level | Change by this preparation |
|---|---|---|---|---|
| Interrupt output (`VI0*` to `VI7*`) | **yes**, not via J5 | Client card: FPGA port `f_vi_n[7:0]` at `J3-48, J3-47, J3-43, J3-41, J3-38, J3-39, J3-42, J3-40` (balls `M2, M3, M1, N1, R1, R2, N2, P2`) to net `F_VI0*..F_VI7*`, via `Q5..Q12` (open-collector stage) onto `VI0*..VI7*` at bus pins 4 to 11 (`P1`) | FPGA drives (open collector), active low | none (netlist of the client card checked, see below) |
| CTS (Clear To Send, permission to send from the host) | **yes** | `CTS1_N` = EXP3 = J5 pin 11 = ball `F4`; on the adapter `J1-11`, `R6` (220 ohm), `U2` (buffer host to FPGA), `CTS1_H*`; source: MAX3232 receiver via `R43` (fitted). Module pin 6 via `R45` stays DNP (do not populate). Without a counterpart, pull-up `R34` holds the input high. See README 3.4 | input, active low | none |
| Carrier Detect (`DCD1_N`) | **no, not wired in v1**; pin EXP4 is reserved for it | `J1-13` = EXP4 = ball `E3` has **no connection** on the adapter (net `unconnected-(J1-Pin_13-Pad13)`). `J4` pin 1 (DB9 DCD) is likewise unconnected, and `U4` (MAX3232) has only two receivers, both used (RXD, CTS), thus **no free RS-232 receiver** for DCD | reserved: input (FPGA), active low | Only the name reservation (`AUX_RSV` stays in the CSV, see below); **no** schematic or board change |
| Free EXP pins | **none left free** | After the reservation of EXP4, all 16 lines are assigned or reserved (EXP12..15 = channel 2, `ADP_INT_N` EXP7 = attention adapter to FPGA) | - | - |

Notes on the rows:

- **Interrupt:** the interrupt of port 08h would go onto the bus lines `VI0*..VI7*` (IMSAI path: jumper in socket D3 selects the line, p. 9-30, 9-31; channel output A = pin 12, B = pin 13 of the socket, p. 9-30). That is **not** `ADP_INT_N` (EXP7, direction adapter to FPGA, unused in v1) and needs no new J5 pin. The FPGA pads already exist (`f_vi_n`, XDC lines 94 to 102); the existing personality uses only one line of them via its generics for RxRDY/TxRDY. **Nothing** is missing on the client card. The manual says that the card works together with the PIC-8 (p. 9-1) and that all 8 priority lines appear at socket D3 (p. 9-31); who answers INTA is **not** stated in the checked manual text of these pages (assumption of the project: the PIC-8).
- **CTS:** the manual reads CTS via the control port because the 8251 does not deliver the CTS state via a register (p. 9-22). The FPGA already has `CTS1_N` at pin EXP3; bit 3 of port 08h would need only a read path in the VHDL. The manual polarity of bit 3 is **not in the manual text** (the bit is named only "Clear To Send").
- **Carrier Detect:** the manual names Carrier Detect at the connector (EIA 25-pin no. 8, name CF, ribbon pin 15, p. 9-23) and in the control port (p. 9-21, 9-22). Whether the SIO-2 reads the signal or outputs it itself is decided by jumper `BJ` (p. 9-22, 9-29, 9-31). An **output** (write bit 1/5) would need a path FPGA to host; with EXP4 and the input buffer `U2` only **reading** (input) is prepared. Active level of bits 2 and 6 and of the channel level at the connector: **not in the manual text**.
- **How EXP4 becomes reachable later (not implemented):** `U2` has a free channel (A6 = pin 7 with B6 = pin 13, B input lies on 0V). A new adapter layout needs for that (a) `J1-13` via 220 ohm to `U2` pin 7, (b) `DCD1_H*` on `U2` pin 13 with 47 kohm pull-up to `+3V3_J5`, (c) a DCD source: an RS-232 device with more than two receivers or a second receiver device at DB9 pin 1 (not selected, not checked). The schematic and the board are **not** changed for that now. `J4` is a female DB9 wired as DCE. Pin 1 (DCD) stays unconnected.
- **FPGA side:** `exp(4)` stays high-impedance, a port is not renamed, the XDC stays unchanged (ball `E3`).
- **See also:** README, section 3.7.
