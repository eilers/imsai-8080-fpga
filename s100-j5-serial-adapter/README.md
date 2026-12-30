# J5 serial adapter for the client card: design specification

Date: 21.12.2026. Status: **design files (KiCad 10 project: schematic and board, Rev. 1) present. ERC (Electrical Rules Check) on 30.12.2026: 0 errors, 0 warnings. DRC (Design Rules Check) on 30.12.2026: 0 errors, 0 warnings. Parts checked against primary datasheets ([datasheet-verification.md](datasheet-verification.md)). Not yet checked in KiCad on screen and not released for manufacture** (section 6). Branch `cursor/adapter-db9-rs232-dbaf`. Audience: Stefan (owner). Rev 2 of the client card has not yet been ordered, according to the owner.

Files in this folder:

| File | Contents |
|---|---|
| [README.md](README.md) | this file: goal, concept, power supply, mechanics, register model, status of the design files, open questions |
| [pin-profile.md](pin-profile.md) | J5 profile "serial v1": pinout, pull-ups, ID-EEPROM format |
| [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv) | the same table in machine-readable form (for VHDL and XDC later) |
| [bom-candidates.md](bom-candidates.md) | historical TTL-module comparison, bill of materials (aligned to schematic Rev. 1) |
| [datasheet-verification.md](datasheet-verification.md) | check against primary datasheets (with page numbers), check for PCBWay, open points with check steps |
| [risks-and-client-board.md](risks-and-client-board.md) | risks, defect list of the client card, current budget |
| [test-plan.md](test-plan.md) | test plan for simulation and hardware, requirements for the hex loader |
| `s100-j5-serial-adapter.kicad_pro/.kicad_sch/.kicad_pcb` | KiCad 10 project (schematic, board 90 x 60 mm), generated with scripts in `tools/` (section 6) |
| `libraries/` | project symbol and footprint for DB9 `J4`, kept because KiCad 10.0.7 no longer ships the 7.48 mm mounting-hole variant |
| `output/` | ERC/DRC reports, netlist, bill of materials (CSV), Gerber and drill data (without ZIP) |
| [sim/](sim/) | board-level simulation of this adapter, including DNP versus fitted population |

Marking in the text: **checked** = evidenced on the repository or with `kicad-cli` 10.0.7/`pcbnew` on this VM. **estimate** = calculated. **unverified** = from memory or not checkable (the source for checking is named).

Abbreviations (first use): **J5** = designation of the 2x20 pin header (shrouded header, 2.54 mm pitch) on the client card, value "Expansion"; **UART** = Universal Asynchronous Receiver/Transmitter (device or function for the asynchronous serial interface); **USB** = Universal Serial Bus; **TTL** = Transistor-Transistor Logic (here: serial levels of 0 V and 3.3 V instead of the +/-12 V of RS-232); **RS-232** = serial interface with +/-3 to +/-15 V; **ESD** = Electrostatic Discharge; **FTDI** = Future Technology Devices International (chip manufacturer; "FTDI pinout" = 6-pin standard connector for USB-serial cables); **FPGA** = Field Programmable Gate Array (programmable logic device); **XDC** = Xilinx Design Constraints (pin assignment for Vivado); **SIO-2** = IMSAI card with two serial channels; **MIO** = IMSAI Multiple Input/Output card; **8251** = Intel UART device; **I2C** = Inter-Integrated Circuit (two-wire bus); **EEPROM** = electrically erasable read-only memory; **LED** = light-emitting diode; **FIFO** = First In First Out (buffer memory); **THT** = Through-Hole Technology; **SMD** = Surface Mounted Device; **DNP** = Do Not Populate; **DB9** = 9-pin D-sub connector; **DCE** = Data Circuit-terminating Equipment (device on the modem side of an RS-232 connection, as the IMSAI SIO-2 is at the computer end); **DTE** = Data Terminal Equipment (terminal device, for example a PC); **ERC/DRC** = Electrical/Design Rules Check (schematic/board check); **PTC** = resettable fuse; **VBUS** = 5 V line of the USB cable; **IDC** = Insulation Displacement Connector (ribbon-cable connector); **ROM** = Read-Only Memory; **PHANTOM*** = S-100 line for switching to boot ROM; **CPU** = Central Processing Unit; **PCBWay** = board manufacturer; **VIH** = input high voltage.

## 1. Goal and decisions of the owner

- Goal: use the IMSAI from a modern PC terminal and load programs as from a paper-tape reader. Phase 1 is simulation only (on hardware there is no CPU yet: the master is a demo; later MPU-A or a dedicated 8080 core).
- Register model: **IMSAI SIO-2-compatible** (8251-like, data and status port), **not** the original MIO model. Scope: one serial port plus a control/status port, no parallel ports, no complete MIO.
- PC connection: DB9 socket `J4` with RS-232 levels through the fitted MAX3232 `U4`. The TTL connector `J2`, its ESD arrays `D5` and `D6`, and the receive paths `R40`, `R44`, and `R45` stay DNP (do not populate). Rationale: architecture decisions [0002](../design/0002-use-the-db9-rs232-port.md) and [0006](../design/0006-leave-the-ttl-connector-unpopulated.md).
- One channel in use (host script sends Intel hex). Reserve pins for channel 2.
- Boot loader: boot-ROM personality with hex loader, active via `PHANTOM*` (FPGA side is not part of this specification).
- The SIO-2 manual is in the repository at `s100-bus-client-fpga/docs/IMSAI SIO2-2_B Manual.pdf`. Port addresses and the DB9 role used here follow that manual (section 5). Register bits that the manual leaves to Intel are taken from the 8251A datasheet.

## 2. J5 profile "serial v1" (short form)

Full table with ball, pull-ups, and rationale: [pin-profile.md](pin-profile.md). Pin assignment (J5 pin = 5 + 2 x n) **checked** with `kicad-cli sch export netlist` against the schematic and against the XDC.

| Signal | J5 pin | EXPn | Direction (FPGA) | Short |
|---|---|---|---|---|
| `TXD1` | 5 | EXP0 | out | channel 1 transmit |
| `RXD1` | 7 | EXP1 | in | channel 1 receive |
| `RTS1_N` | 9 | EXP2 | out | channel 1 "can receive" |
| `CTS1_N` | 11 | EXP3 | in | channel 1 "may transmit" (firmware may ignore) |
| `AUX_RSV` | 13 | EXP4 | z | reserve (clock-capable pin), unconnected; name for later `DCD1_N` (port 08h, section 3.7) |
| `DSR1_N` | 15 | EXP5 | in | DSR status input; the fitted DB9 does not wire DTR, and pull-up `R35` holds this line high (not ready) |
| `ADP_OE_N` | 17 | EXP6 | out | core: enable buffers (pull-up on the adapter = disabled) |
| `ADP_INT_N` | 19 | EXP7 | in | attention from the adapter (open drain), unused in v1 |
| `SCL` | 21 | EXP8 | out (od) | core: I2C clock to the ID-EEPROM |
| `SDA` | 23 | EXP9 | io (od) | core: I2C data |
| `LED_TX` | 25 | EXP10 | out | LED transmit |
| `LED_RX` | 27 | EXP11 | out | LED receive |
| `TXD2` | 29 | EXP12 | z | channel 2 (reserved) |
| `RXD2` | 31 | EXP13 | z | channel 2 (reserved) |
| `RTS2_N` | 33 | EXP14 | z | channel 2 (reserved) |
| `CTS2_N` | 35 | EXP15 | z | channel 2 (reserved) |

Pin 1 = `+5V` (adapter v1 does **not** connect it), pin 3 = `+3.3V`, all even pins and 37, 39 = `0V`. Core signals `SCL`, `SDA`, `ADP_OE_N` stay on EXP8, EXP9, EXP6 in **every** future profile, so that the FPGA can recognise every card before it drives outputs.

Check result for the pin numbering: no discrepancy between client schematic, board, XDC, and report. Discrepancies exist only in the documentation (`port-plan.md` speaks of 16 pins; details in [risks-and-client-board.md](risks-and-client-board.md), section 1).

## 3. Concept of the adapter board

### 3.1 Block diagram

```
 Client card                           Adapter board "serial v1"                             PC
 J5 (2x20) --- ribbon cable 1:1 ----> J1 (2x20, "TO CLIENT J5")
                                        |
   +3.3V (pin 3) ------------------+----+--> +3V3_J5 --(C 10uF)--> U1, U2, U3, U4, LEDs, pull-ups
   +5V   (pin 1)  --- not connected (v1)
   0V    (even pins)  -------------------> 0V (continuous ground plane)
                                        |
   EXP0 TXD1  ---[220R]--> U1 (74LVC245, A->B) --[1k]---> HOST_RXD  ---+
   EXP2 RTS1* ---[220R]--> U1             ----[1k]---> HOST_CTS*  ---+--> J2: 6-pin socket (DNP)
   EXP1 RXD1  <--[220R]--- U2 (74LVC245, B->A) <-- R42 -- ROUT1 from U4
   EXP3 CTS1* <--[220R]--- U2             <-- R43 -- ROUT2 from U4
   EXP5 DSR1* <--[220R]--- U2             (R44 DNP: DB9 has no DTR, pull-up R35 holds DSR1* high)
   EXP12..15 (channel 2) --- U1/U2 --- J3 (DNP, reserve)
   EXP6 ADP_OE* ---[220R]--> /OE of U1 and U2 (pull-up 10k to +3V3 = disabled)
   EXP8/EXP9 SCL/SDA <-----> U3 24LC02 ID-EEPROM (address 0x50), 4.7k pull-ups, WP jumper JP2
   EXP10/11 LED_TX/RX ---[330]--> LED D2/D3 --> 0V
   TXD1_H/RTS1_H* --> U4 MAX3232 --> J4 DB9 (RS-232, DCE). J2, D5, D6, R40/R44/R45 DNP.
```

`U1` and `U2` form **protection stage B**: between the PC connection and the FPGA there is a buffered isolation that is supplied only from `+3V3_J5`. Netlist: [bom-candidates.md](bom-candidates.md), section 3.

### 3.2 Protection stages

| Stage | Contents | Benefit | Cost |
|---|---|---|---|
| A | only resistors (220 ohm FPGA side) and ESD diodes at the PC connection | simple, without active parts | backfeed with the computer unpowered is limited only by resistors (up to about 8 mA per pin, estimate); a fault on the host cable can reach the FPGA pins |
| **B (fitted)** | A plus two 74LVC245 (supplied from `+3V3_J5`), `ADP_OE_N` enable | prevents backfeed into the switched-off computer (Ioff feature, **checked** in the datasheet for SN74LVC245A from TI, see 6.5), keeps the buffers disabled while `ADP_OE_N` is high, limits levels at the FPGA to 3.3 V (input voltage up to 5.5 V according to the TI datasheet **checked**). Phase 1 enables the buffers with `ADP_FORCE_ENABLE`, because the FPGA does not read the ID-EEPROM | two 20-pin devices (Rev. 1: SOIC-20W, see 6.3), about 2 EUR (estimate) |

### 3.3 TTL connector J2 (DNP, not the host path)

The active PC connection is the DB9 in section 3.4. The footprint of `J2` stays on the board, and `J2`, `D5`, and `D6` are DNP (do not populate). Without `J2`, the leftover TTL (Transistor-Transistor Logic) copper has no connector. The receive links `R40`, `R44`, and `R45` stay DNP. Restoring TTL means fitting `J2`, `D5`, `D6`, `R40`, and either `R44` or `R45`, and removing `R42` and `R43`. Do not fit `R40` together with `R42`, and do not fit `R45` together with `R43`. See [0006](../design/0006-leave-the-ttl-connector-unpopulated.md).

`J2` pin order, for identification only: pin 1 GND, pin 2 CTS#, pin 3 VCC, pin 4 TXD, pin 5 RXD, pin 6 RTS# or DTR#. Pin 3 reaches the adapter supply only through jumper `JP1` and diode `D1`, and `JP1` stays open. The historical module comparison is in [bom-candidates.md](bom-candidates.md), section 1. It is not a purchase recommendation for the fitted board.

### 3.4 RS-232 connection via DB9

MAX3232 driver (3.3 V type, SOIC-16) `U4`, charge-pump capacitors `C6` to `C10`, and DB9 socket `J4` are fitted. Connection: `TXD1_H` and `RTS1_H*` (buffer outputs of U1) to `DIN1`/`DIN2`, receivers `ROUT1`/`ROUT2` via the 0 ohm resistors `R42`/`R43` to `RXD1_H`/`CTS1_H*` (U2). The TTL links `R40`, `R44`, and `R45` are **DNP (do not populate)**. `R40` and `R42` must never be fitted together, likewise `R43` and `R45`.

Assignment at the DB9 as **DCE** (Data Circuit-terminating Equipment, modem side, crossed like the computer end of the IMSAI SIO-2, manual p. 9-23, 9-24, 9-29, example p. 9-35): pin 2 TXD (output of the adapter, arrives at PC-RXD), pin 3 RXD (input, comes from PC-TXD), pin 7 RTS line (input, from PC-RTS, on the adapter `CTS1*`), pin 8 CTS line (output, to PC-CTS, on the adapter `RTS1*`), pin 5 ground. Pins 1, 4, 6, 9 (DCD, DTR, DSR, RI) stay unassigned: the MAX3232 has only two drivers and two receivers, both pairs are used for TXD/RXD and RTS/CTS. Therefore `DSR1*` stays high via `R35`; the DSR status bit of the 8251 emulation then reads "not ready". The personality does not block transmit and receive on DSR. `SIO_CTS_ENABLE` is false by default, so a missing CTS does not block transmit.

Charge-pump capacitors 100 nF (for 3.3 V supply according to TI datasheet SLLS410O, Figure 9-1 and Table 9-1, **checked**). The DB9 `J4` is a **socket (female) with DCE assignment**: a PC (DTE, Data Terminal Equipment) is connected with a **straight 1:1 cable** (pin n to pin n; socket at the PC end, plug at the adapter end), a null-modem cable is **not** needed. A USB-RS-232 adapter with a DB9 plug and real RS-232 levels fits directly or via this straight cable. A TTL USB cable has no socket on the fitted board, because `J2` is DNP. The assignment follows the manual, not an independent interpretation of TIA-232; the standard itself is **unverified**. The adapter supplies no ±12 V outside the charge pump: no RS-232 load above 3 kohm.

The FPGA must enable the buffers: bitstream with `ENABLE_SIO2=true` and `ADP_FORCE_ENABLE=true`. Without `ADP_FORCE_ENABLE`, `U1` and `U2` stay disabled, and the DB9 port transfers nothing.

### 3.5 Protection, pull-ups, backfeed

- Series resistors: 220 ohm between J1 and the buffers (FPGA side), 330 ohm at the unused TTL inputs, **1 kohm** at the buffer outputs toward the `J2` copper and the MAX3232 inputs.
- ESD diodes `D5` and `D6` (SMD arrays PRTR5V0U2X from Nexperia) sit on the four J2 signal lines and stay DNP with `J2`. The DB9 path is protected by the MAX3232 and the buffers. **ESD** here is protected only against contact/static, not against continuous overvoltage.
- Pull-ups 10 kohm to `+3V3_J5`: `HOST_RXD` (idle level high = mark while U1 is disabled), `HOST_CTS_N`, `RXD1`, `CTS1_N`, `DSR1_N`, `ADP_OE_N`, `ADP_INT_N`.
- **Backfeed** on the fitted DB9 path (see [risks-and-client-board.md](risks-and-client-board.md), A1 to A3): with the computer off, the buffers are high-impedance. `J2`, `R40`, and `R44` are DNP, so a TTL module has no socket and cannot feed `RXD1` or `DSR1_N`. `JP1` stays open. `+5V` of client J5 is not connected on the adapter. Backfeed from a powered RS-232 counterpart into an unpowered adapter is hardware stage H1 and has not been measured. The 74LVC245A have only clamp diodes to ground (TI SCAS218Y, section 7.3.4).

### 3.6 Mechanics, connectors, cable

- **Cable:** 40-wire ribbon cable, sockets (2x20 IDC socket with strain relief) at **both** ends with the **same** side, straight connection pin n to pin n (no crossing, no twist). Suggested length at most 30 cm (estimate: edge time/reflection at 220 ohm uncritical up to over 1 m, but no measured value).
- **J1 on the adapter:** vertical footprint `IDC-Header_2x20_P2.54mm_Vertical`. Client J5 on this branch uses the right-angle footprint `IDC-Header_2x20_P2.54mm_Horizontal`. The ribbon cable joins the two. Mark pin 1 with a triangle and a square pad, label "TO CLIENT J5". Red wire of the ribbon cable = pin 1.
- **Client J5 on this branch:** the client schematic and board use the right-angle footprint `Connector_IDC:IDC-Header_2x20_P2.54mm_Horizontal`. The adapter still connects through a 40-wire ribbon cable, not by stacking the adapter on the client card. Slot spacing is 0.75 inch = 19.05 mm according to IEEE 696-1983, section 4.2.2, printed page 38, minimum 18.80 mm (IEEE = Institute of Electrical and Electronics Engineers). That spacing is **not measured on the IMSAI cage**. A sample of the right-angle header, cable socket, and ribbon cable in the cage has **not** yet been carried out.
- **Client J5 holes and sample:** the J5 holes of the client card stay at 1.1 mm (drill diameter recommended by Würth; J5 = connector of the client card for the adapter). The cage fit should be checked **before** the client card is ordered.
- **Adapter board:** 90 x 60 mm, two-layer, 1.6 mm, four M3 mounting holes (3.2 mm) in the corners with 3.5 mm edge clearance (standoffs). `U1` and `U2` are SOIC-20W, `U4` is SOIC-16, `U3` is DIP-8. The host connector is the DB9 `J4` at the bottom edge. The `J2` footprint stays at the right edge and is DNP.

```
   Top edge (cable to the client card)
 +----------------------------------------------------------+
 | o                  [ J1 2x20, pin 1 left, notch down ] o |
 |   power LED  LED_TX LED_RX        TP0V TP3V3 TP.. TP..    |
 |   [U3 ID]   [U1 245]   [U2 245]   [U4 MAX3232]               |
 |   JP2 WP   JP1                                              |
 | o  J2 (6-pin footprint, DNP)                               o |
 |                                          [J4 DB9, edge]  |
 +----------------------------------------------------------+
```

- **Current budget** (numbers and derivation: [risks-and-client-board.md](risks-and-client-board.md), section 4): the 3.3 V net comes from the 5 V net: `+8V` -> polyfuse 3 A -> L7805 -> `+5V` -> LM1117T-3.3 -> `+3.3V` (from `power.kicad_sch`, checked). Available current for J5 roughly 0.2 to 0.5 A (estimate; the consumption of the TE0725 module is not documented in the repository). Adapter current: about 10 mA base load, at most about 30 mA with RS-232, 0 mA from `+5V`. Budget for each J5 adapter: **100 mA per rail**, until the module current has been measured.

### 3.7 Port 08h of the SIO-2: not implemented, hardware prepared

**Port 08h** is the control port of the SIO-2 card (address bit A3, at board address 00h therefore address 08h; manual p. 9-21, 9-22): interrupt enable, reading of CTS (Clear To Send, permission to send) and Carrier Detect (DCD, Data Carrier Detect, carrier detected). The VHDL personality and the simulation do **not** implement it (decision of the owner: leave it out for now). The hardware keeps the signals reachable so that it can be added later; EXP here denotes the J5 expansion line, VI a vectored-interrupt bus pin (`VI0*..VI7*`), DNP "do not place" (DNP, do not populate). Status, check, and page numbers: [pin-profile.md](pin-profile.md), section 7.

| Signal | Status | Pin/net |
|---|---|---|
| Interrupt | reachable, **not** via J5: FPGA port `f_vi_n[7:0]` on the client card via open-collector stage `Q5..Q12` onto the bus lines `VI0*..VI7*`; `ADP_INT_N` (EXP7) is a different signal (adapter to FPGA) | `F_VI0*..F_VI7*` (J3-48, 47, 43, 41, 38, 39, 42, 40), bus pins 4 to 11 |
| CTS | reachable | `CTS1_N` = EXP3 = J5 pin 11, input, active low |
| Carrier Detect | **not wired** in v1: `J4` pin 1 unassigned, MAX3232 `U4` has no free receiver; EXP4 is reserved as `DCD1_N` (input, active low), still without connection on the adapter (`U2` has a free channel) | `AUX_RSV` = EXP4 = J5 pin 13 |
| Free EXP pins | none left; EXP12..15 stay reserved for channel 2 | - |

## 4. Risks (short form, details in [risks-and-client-board.md](risks-and-client-board.md))

1. **Backfeed** with a powered RS-232 counterpart and the adapter supply off. Countermeasure: buffers from `+3V3_J5`, `JP1` open, `+5V` of client J5 not connected. Stage H1 has not been measured.
2. **TTL connector `J2` is DNP.** `D5`, `D6`, `R40`, `R44`, and `R45` stay DNP as well. The host connection is the DB9 with real RS-232 levels.
3. **Client J5 on this branch** has 220 ohm series resistors `R21` to `R36`, ESD diodes `D9` to `D24` (TPD1E05U06DYA), and PTC fuses `F2` and `F3` on the supply pins. The connector footprint is the right-angle `IDC-Header_2x20_P2.54mm_Horizontal`. The cage fit of header, socket, and cable is still untested. Hot-plug of the ribbon cable remains forbidden.
4. **115200 baud against an 8080 at 2 MHz**: about 17 instructions per character (estimate), FIFO in the FPGA and line acknowledgement needed; default 9600 baud.
5. **Confusion of the two J5** (master 2x08, client 2x20) in documentation and conversations.
6. **Unverified datasheet statements** (Ioff, 5 V tolerance, MAX3232 pinout, module data): check before layout.
7. **Ground loop** PC/power supply/chassis; USB isolator as a later option.
8. **`J2`, `D5`, and `D6` stay DNP.** Module orientation matters only if the TTL path is later restored.
9. **Backfeed on the fitted DB9 path.** With `R40` and `R44` open, a TTL module cannot feed `RXD1` or `DSR1_N`. The earlier calculation in `tools/backfeed_estimate.py` assumes those resistors fitted and does not describe this population. Backfeed from a powered RS-232 counterpart into an unpowered adapter is hardware stage H1 and has not been measured.
10. **New in Rev. 1: ESD arrays with open supply pin** (PRTR5V0U2X): the datasheet states "protection even without supply voltage" (p. 1), but gives no clamp voltage for the open pin; decision "leave open" justified in datasheet-verification.md, section 1.
11. **New in Rev. 1: autorouter.** Traces are not optimised by hand (length 2 m, detours, 58 signal vias); DRC-clean, but the on-screen check in KiCad is still outstanding.
12. **New in Rev. 1: mixed SOIC/DIP packages.** The owner has allowed SOIC/TSSOP; hand soldering of SOIC-20W and 0805 is feasible, but not checked for availability.

## 5. Register model SIO-2 (8251-like): only what the adapter and the test concept need

The SIO-2 manual is in the repository: `s100-bus-client-fpga/docs/IMSAI SIO2-2_B Manual.pdf`. The MIO manual is `s100-bus-client-fpga/docs/IMSAI MIO Manual.pdf`. The personality notes in `s100-bus-client-fpga/docs/sio2-personality.md` record the manual check. The manual names the 8251 and refers register programming to Intel. The bit assignments below follow the Intel 8251A datasheet, as recorded there.

| Point | Statement | Source |
|---|---|---|
| Port addresses (SIO-2, channel A) | data port 02h, status/control port 03h at board address 00h (channel B: 04h/05h). Control port 08h exists on the original card and is not implemented in this personality | IMSAI SIO-2 manual, pages 9-20, 9-21, 9-36 |
| Read status (8251) | bit 0 `TxRDY`, bit 1 `RxRDY`, bit 2 `TxEMPTY`, bit 3 `PE` (parity), bit 4 `OE` (overrun), bit 5 `FE` (framing error), bit 6 `SYNDET/BRK`, bit 7 `DSR`. On the fitted DB9, DSR stays not-ready because DTR is not wired | Intel 8251A datasheet; manual page 9-36 for `RxRDY` bit 1 |
| Read data | reading clears `RxRDY`. Status read has no side effect | Intel 8251A datasheet |
| Write control port (8251) | after reset first the mode byte, then the command byte. Internal reset by command bit 6. Mode 0x4E = 8N1, divider 16. Command 0x37 = transmit/receive on, `DTR`, `RTS`, reset errors | Intel 8251A datasheet. The manual sample on page 9-36 uses mode `CAh` and command `27h` |
| Baud rate | on the SIO-2 by jumpers/divider on the card, not by program. This FPGA model uses a fixed generic baud rate | IMSAI SIO-2 manual, pages 9-5 and 9A-10 |
| Difference from the MIO | MIO uses a classic UART with status via the control port and jumpers. The owner chose the SIO-2 model | IMSAI MIO manual in the repository |

## 6. Design files (KiCad 10): status Rev. 1

**Marking:** **checked** = evidenced with `kicad-cli` 10.0.7 or `pcbnew` on this VM. **unverified** = not checked. The schematic and board were **not** viewed in the KiCad editor on screen. Gerber files were opened in KiCad GerbView (section 6.4).

### 6.1 Files and generation

| File / folder | Contents |
|---|---|
| `s100-j5-serial-adapter.kicad_pro` | project: net classes `Default` (0.25 mm, via 0.8/0.4 mm), `Power` and `GND` (0.4 mm), clearance 0.2 mm; minimum values track/clearance 0.127 mm, copper-to-edge clearance 0.5 mm, hole clearance 0.25 mm, text at least 0.8 mm with 0.15 mm stroke width (taken over from the client project) |
| `s100-j5-serial-adapter.kicad_sch` | schematic, sheet A1, 88 symbols, nets via global labels, ground `0V`, supply `+3V3_J5` |
| `s100-j5-serial-adapter.kicad_pcb` | board 90 x 60 mm, 2 layers, 1.6 mm, corners with 2 mm radius, four M3 holes (not plated) 3.5 mm from the edge |
| `sym-lib-table`, `fp-lib-table` | KiCad standard libraries plus the project library `s100-j5` under `libraries/` |
| `libraries/s100-j5.kicad_sym` | symbol `DE9_Receptacle_MountingHoles`, shield pin `0` |
| `libraries/s100-j5.pretty/` | footprint `DSUB-9_Female_Horizontal_P2.77x2.84mm_EdgePinOffset4.94mm_Housed_MountingHolesOffset7.48mm` |
| `tools/` | Python scripts that generate schematic and board: `make_pcb.sh` (overall flow), `gen_schematic.py`, `gen_pcb.py` (part placement, nets, outline, labelling, ground planes), `route_pcb.py` (autorouter Freerouting 2.6.0 via Specctra DSN/SES), `finish_pcb.py` (ground vias, plane fill, designators), `export_outputs.sh`, `check_profile.py` (comparison of J1 against the CSV), `drc_summary.py`, `render.sh` |
| `output/` | `erc_report.txt`, `drc_report.txt`, netlist `.net`, `s100-j5-serial-adapter-bom.csv`, `gerber/` (Gerber, drill files, drill maps; no ZIP file) |

The scripts are the source. **After a change in the KiCad editor** the scripts diverge; then maintain only the KiCad files. Running `tools/make_pcb.sh` again regenerates schematic **and** board (all hand changes are lost). Freerouting (Java program) is not in the repository; invocation via environment variable `FREEROUTING`.

### 6.2 Circuit (Rev. 1)

- **J1** (shrouded header 2x20, like client J5): profile "serial v1" exactly according to [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv), **checked** by `tools/check_profile.py` (40 pins, 0 discrepancies). Pin 1 (`+5V`) and pin 13 (`AUX_RSV`) are not connected (no-connect flag), pin 3 = `+3V3_J5`, even pins as well as 37 and 39 = `0V`.
- **FPGA side:** `R1` to `R9` 220 ohm in series on every signal; channel-1 outputs to the buffer, channel-1 inputs from the buffer; `ADP_OE*` via `R27` (220 ohm) to `BUF_OE*`, `R14` 10 kohm pull-up (default = buffers disabled); `ADP_INT*` with pull-up `R18`.
- **Buffers:** `U1` (FPGA to PC) and `U2` (PC to FPGA), each 74LVC245A in SOIC-20W package, **both with DIR = 0V (direction B to A)**; on `U1` the B pins are the FPGA side and the A pins the PC side, on `U2` the reverse. Unused inputs lie on `0V`, unused outputs stay open. 100 nF per device (`C3`, `C4`). Channel 2 is wired through U1/U2 as far as `J3`.
- **PC side:** `J2` (socket strip 1x6, FTDI order GND, CTS#, VCC, TXD, RXD, DTR#, **DNP**), ESD arrays `D5`, `D6` (PRTR5V0U2X, supply pin open, **DNP**), 1 kohm (`R10`, `R11`) at the module inputs, 330 ohm (`R12`, `R13`) at the module outputs. **47 kohm** pull-ups (`R33` to `R37`) at the PC-side buffer inputs, `R19`/`R32` 10 kohm on the module input lines.
- **Choice of RS-232 instead of TTL** with 0 ohm resistors: `R42`/`R43` (RS-232 receivers to `RXD1` and `CTS1*`, fitted), `R40` (TXD of the module to `RXD1`, **DNP (do not populate)**), `R44` (DTR# to `DSR1*`, **DNP (do not populate)**), `R45` (RTS# to `CTS1*`, **DNP (do not populate)**). **Never fit `R40` and `R42` together, never fit `R43` and `R45` together.**
- **`VCC_HOST` (J2 pin 3):** reachable only via `JP1` and Schottky diode `D1` (1N5819, anode `+3V3_J5`, cathode to JP1), default **open**. `+5V` of client J5 is not connected anywhere.
- **ID-EEPROM:** `U3` 24LC02B (DIP-8, address 0x50 to 0x57, because A0 to A2 are not connected; no other I2C participant in this range), 100 ohm series resistors `R25`/`R26`, **pull-ups 4.7 kohm on the EEPROM side** (`R23`/`R24`), `WP` pulled up by `R53` (10 kohm) to `+3V3_J5` = write-protected. Jumper `JP2` shorts `WP` to `0V` for programming. Leave `JP2` open in normal use. Microchip recommends a write-protect pull-up of 10 kohm or less.
- **LEDs:** `D2` green (`LED_TX`), `D3` yellow (`LED_RX`), `D4` red (power), each **330 ohm** (`R20`, `R21`, `R22`): at 3.3 V, with a red LED (Vf 1.9 V) (3.3 V - 1.9 V) / 330 ohm = 4.2 mA flows and with a green LED (Vf 3.0 V) (3.3 V - 3.0 V) / 330 ohm = 0.9 mA (forward voltages assumed, LED type not specified).
- **RS-232 fitted:** `U4` (MAX3232, SOIC-16), `C6` to `C10`, `J4` (DB9 socket, DCE, right-angle, at the bottom edge).
- **Options (DNP, do not populate):** `J2`, `D5`/`D6`, `J3` (channel 2, 1x6), `D7`/`D8`, `R48` to `R51`, TTL links `R40`/`R44`/`R45`. Test points `TP1` to `TP7`.
- All 3.3 V parts hang on `+3V3_J5`; `C1` 10 uF electrolytic plus `C2` 100 nF at the input.

### 6.3 Deviations from the specification in sections 3 to 4 and in `bom-candidates.md`

The schematic is authoritative from now on; the designators in `bom-candidates.md` (for example `R40`/`R41`, `SJ1`) are **obsolete**, the generated bill of materials `output/s100-j5-serial-adapter-bom.csv` replaces sections 3 and 4 there.

1. **Packages:** `U1`/`U2` SOIC-20W (not DIP-20), `U3` DIP-8, `U4` SOIC-16 (not DIP-16), resistors/capacitors 0805. Reason: smaller, hand-solderable, allowed by the owner (SOIC/TSSOP); a DIP-20 would be about 25 mm long. 74LVC245A is available according to TI datasheet SCAS218Y in DW (SOIC-20), PW (TSSOP-20), and N (PDIP-20); **chosen DW (SOIC-20W)**, hand-solderable. The level shifters of the client card sit in TSSOP-20 packages. Through-hole parts are permitted on the client card as an exception. The checked-in bill of materials `s100-bus-client/bom/bom.csv` is an older export and still names DIP-20.
2. **Solder bridges** (`SJ1`, `SJ2`) are replaced by **0 ohm resistors** (easier to change and visible in the bill of materials).
3. **Pull-ups:** in addition to the 10 kohm on the FPGA-side pins, every PC-side input line has a **47 kohm** pull-up to `+3V3_J5` (instead of a single one at the module TXD); the pull-ups at the module inputs are 10 kohm.
4. **I2C pull-ups** (4.7 kohm) lie on the EEPROM side of the 100 ohm resistors (for space reasons), not at the J1 connector.
5. **ESD arrays** have the supply pin open (`VCC` not connected).
6. **Board:** instead of the sketch in 3.6, `J1` sits at the top edge, `J2` (module) at the right edge, `J3` at the left edge, `J4` (DB9) at the bottom edge. The pin-1 side of the module lies at the top.

### 6.4 Check result (Rev. 1)

- **ERC** (`kicad-cli sch erc --severity-all`, KiCad 10.0.7, 30.12.2026, re-run after `J2`/`D5`/`D6` were marked DNP): 0 errors, 0 warnings. The LED symbols `D2` to `D4` were refreshed from the installed `Device` library. `J4` uses the project library `s100-j5`, which keeps symbol `DE9_Receptacle_MountingHoles` with shield pin `0` and the 7.48 mm mounting-hole footprint. The current KiCad names `DE9_Socket_MountingHoles` and `DSUB-9_Socket_...` with 4.94 mm mounting-hole offset are not used, because that change would move the holes. Deliberately switched off are `four_way_junction`, `simulation_model_issue`, and `footprint_filter`.
- **DRC** (`kicad-cli pcb drc --all-track-errors --severity-all --schematic-parity`, KiCad 10.0.7, 30.12.2026, re-run after `J2`/`D5`/`D6` were marked DNP): 0 errors, 0 warnings. 0 unconnected pads. Schematic parity reports 0 footprint errors. On 30.12.2026 the 72 footprints that differed from the installed libraries were updated from those libraries. Placement, nets, field values, and the solid zone connections on the `0V` pads were kept. Silk stroke was restored to 0.15 mm. Through-hole pad 1 on `U3`, `C1`, and `D1` is now rounded rectangle; the other through-hole pads on those parts and on `J2`, `J3`, `JP1`, and `JP2` are now circular. Pad position, size, and drill are unchanged.
- **Schematic versus PCB flags** (`tools/compare_sch_pcb.py`, 30.12.2026, after `J2`/`D5`/`D6` were marked DNP): 88 references. Value, footprint, DNP (Do Not Populate), exclude-from-BOM (bill of materials), exclude-from-position-file, and pad nets match. Mounting holes `H1` to `H4` and test pads `TP1` to `TP7` stay in the bill of materials and are excluded from the position file. `R42` is fitted on both sides, as required by the DB9 host path. DNP on both sides: `D5`, `D6`, `D7`, `D8`, `J2`, `J3`, `R40`, `R44`, `R45`, `R48`, `R49`, `R50`, `R51`.
- **Board:** 678 track segments (577 of 0.25 mm, 101 of 0.40 mm), 77 signal vias plus 111 ground vias (0.8/0.4 mm), 88 parts, ground planes on both layers. DRC reports 0 unconnected pads.
- **Autorouter:** the routing comes from Freerouting 2.6.0, total length **2095.8 mm** (measured with `pcbnew`; many detours), 77 signal vias. The `WP` net was edited by hand after `JP2` replaced `R52`. For UART at most 115200 baud and I2C 100 kHz this is no problem; terminations/impedance are not designed.
- Manufacturing data (Gerber, drill data) lie in `output/gerber/`. Geometry notes are in [datasheet-verification.md](datasheet-verification.md), section 7. On 30.12.2026 the exported layers were opened in KiCad GerbView: outline 90 x 60 mm, copper, silk, mask, paste, and drill files loaded. Drill counts match the board (188 vias of 0.4 mm, plated holes as in section 7, 4 unplated 3.2 mm mounting holes). **Not uploaded to PCBWay.**

### 6.5 What still has to be checked (unverified)

1. **USB-RS-232 adapter and straight DB9 cable.** The adapter must deliver real RS-232 levels. `J2` stays DNP, so a TTL module is not a host connection.
2. **PRTR5V0U2X** (SOT143B): pinout (pin 1 = GND, 2/3 = I/O, 4 = VCC) and footprint assignment are **checked** against the Nexperia datasheet of 1 April 2023. **Unverified** remains the clamp voltage with the supply pin open (not in the datasheet).
3. **MAX3232** (SOIC-16): pinout and capacitor values **checked** against TI SLLS410O (matches). **Unverified:** DB9 pinout against the TIA-232 standard (the assignment follows the IMSAI SIO-2 manual) and the fit of the purchased DB9 socket.
4. **Availability** of the parts (bill of materials, column "Candidate part") and MPN for an assembly service: not checked.
   Further open points with check steps: [datasheet-verification.md](datasheet-verification.md), section 8 (module pinout, LED type, rail with the client card switched off, I2C clock).
5. **SIO-2/8251 behaviour** (section 5): the manual is in the repository. Hardware behaviour of the personality has not been tested.
6. 74LVC245A: **checked** in TI datasheet SCAS218Y: Ioff current at most 1 uA at 25 degrees, 10 uA up to 85 degrees, and 20 uA up to 125 degrees (5.5 V on input or output, VCC = 0 V), input voltage 0 to 5.5 V in operation (6.5 V absolute), VCC 1.65 to 3.6 V, input high from 2 V at 3.3 V supply. The statements in 3.2 on Ioff and 5 V tolerance are therefore now **evidenced** (only for SN74LVC245A from TI; other manufacturers not checked).

### 6.6 Board simulation

On 30.12.2026, after `J2`, `D5`, and `D6` were marked DNP, `bash sim/run_adapter_sim.sh` ran the schematic/PCB compare, the logic checks, and the ngspice direct-current decks. All of those checks passed, including EEPROM `WP` with `JP2` open and closed. With `JP2` open and the datasheet input leakage of 1 µA, `WP` is 3.290 V, above VIH 2.31 V. Results: [sim/results.md](sim/results.md). This run does not replace the hardware tests in [test-plan.md](test-plan.md).

## 7. Open questions to the owner (only real decisions)

1. **Host connection:** decided. Use the DB9 with a USB-RS-232 adapter that delivers real RS-232 levels. Leave `J2`, `D5`, `D6`, `R40`, `R44`, and `R45` DNP. A TTL module is not required.
2. **RS-232 stage (MAX3232, DB9):** decided and implemented: fitted, DCE (crossed like the computer end of the SIO-2, straight cable to the PC). TTL connector `J2`, ESD arrays `D5`/`D6`, and receive links `R40`/`R44`/`R45` stay DNP (do not populate). See architecture decisions [0002](../design/0002-use-the-db9-rs232-port.md) and [0006](../design/0006-leave-the-ttl-connector-unpopulated.md).
3. **Protection stage:** decided and implemented. `U1` and `U2` are 74LVC245A buffers, enabled by `ADP_OE_N`.
4. **Adapter size:** decided and implemented. The board is 90 x 60 mm with the DB9 at the bottom edge.
5. **Client card J5:** on this branch the schematic already has 220 ohm series resistors, ESD diodes, PTC fuses, and the right-angle connector. Still open: the cage fit of header, socket, and cable before the client card is ordered, and the owner statement that Rev 2 has not yet been ordered.
6. **Channel 2:** decided for v1. Socket `J3` is on the board and DNP. Channel 2 has no function in v1.
7. **DSR:** decided for the fitted DB9. DTR is not wired. `R35` holds `DSR1_N` high, so the status bit reads not-ready. The personality does not block transfer on DSR. A computer reset from DTR is not used.
8. **Backfeed on the fitted path:** measure hardware stage H1. The older 47 kohm calculation applies only if a TTL module is connected through `R40` and `R44`.
9. **`J2` orientation:** not needed while `J2` stays DNP.
10. **Manual:** the SIO-2 PDF is at `s100-bus-client-fpga/docs/IMSAI SIO2-2_B Manual.pdf`. Hardware tests of the register model are still open.
