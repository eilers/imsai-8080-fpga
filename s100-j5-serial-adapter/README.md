# J5 serial adapter for the client card: design specification

Date: 20.12.2026. Status: **design files (KiCad 10 project: schematic and board, Rev. 1) present, ERC and DRC without findings, parts checked against primary datasheets ([datasheet-verification.md](datasheet-verification.md)), but not yet checked in KiCad on screen and not released for manufacture** (section 6). Branch `rev2-s100-bus-client`. Audience: Stefan (owner). Rev 2 of the client card has not yet been ordered, according to the owner.

Files in this folder:

| File | Contents |
|---|---|
| [README.md](README.md) | this file: goal, concept, power supply, mechanics, register model, status of the design files, open questions |
| [pin-profile.md](pin-profile.md) | J5 profile "serial v1": pinout, pull-ups, ID-EEPROM format |
| [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv) | the same table in machine-readable form (for VHDL and XDC later) |
| [bom-candidates.md](bom-candidates.md) | USB module comparison, bill of materials (aligned to schematic Rev. 1) |
| [datasheet-verification.md](datasheet-verification.md) | check against primary datasheets (with page numbers), check for PCBWay, open points with check steps |
| [risks-and-client-board.md](risks-and-client-board.md) | risks, defect list of the client card, current budget |
| [test-plan.md](test-plan.md) | test plan for simulation and hardware, requirements for the hex loader |
| `s100-j5-serial-adapter.kicad_pro/.kicad_sch/.kicad_pcb` | KiCad 10 project (schematic, board 90 x 60 mm), generated with scripts in `tools/` (section 6) |
| `output/` | ERC/DRC reports, netlist, bill of materials (CSV), Gerber and drill data (without ZIP) |

Marking in the text: **checked** = evidenced on the repository or with `kicad-cli` 10.0.9/`pcbnew` on this VM. **estimate** = calculated. **unverified** = from memory or not checkable (the source for checking is named).

Abbreviations (first use): **J5** = designation of the 2x20 pin header (shrouded header, 2.54 mm pitch) on the client card, value "Expansion"; **UART** = Universal Asynchronous Receiver/Transmitter (device or function for the asynchronous serial interface); **USB** = Universal Serial Bus; **TTL** = Transistor-Transistor Logic (here: serial levels of 0 V and 3.3 V instead of the +/-12 V of RS-232); **RS-232** = serial interface with +/-3 to +/-15 V; **ESD** = Electrostatic Discharge; **FTDI** = Future Technology Devices International (chip manufacturer; "FTDI pinout" = 6-pin standard connector for USB-serial cables); **FPGA** = Field Programmable Gate Array (programmable logic device); **XDC** = Xilinx Design Constraints (pin assignment for Vivado); **SIO-2** = IMSAI card with two serial channels; **MIO** = IMSAI Multiple Input/Output card; **8251** = Intel UART device; **I2C** = Inter-Integrated Circuit (two-wire bus); **EEPROM** = electrically erasable read-only memory; **LED** = light-emitting diode; **FIFO** = First In First Out (buffer memory); **THT** = Through-Hole Technology; **SMD** = Surface Mounted Device; **DNP** = Do Not Populate; **DCE** = Data Circuit-terminating Equipment (device on the modem side of an RS-232 connection, as the IMSAI SIO-2 is at the computer end); **DTE** = Data Terminal Equipment (terminal device, for example a PC); **ERC/DRC** = Electrical/Design Rules Check (schematic/board check); **PTC** = resettable fuse; **VBUS** = 5 V line of the USB cable; **IDC** = Insulation Displacement Connector (ribbon-cable connector); **ROM** = Read-Only Memory; **PHANTOM*** = S-100 line for switching to boot ROM; **CPU** = Central Processing Unit; **PCBWay** = board manufacturer.

## 1. Goal and decisions of the owner

- Goal: use the IMSAI from a modern PC terminal and load programs as from a paper-tape reader. Phase 1 is simulation only (on hardware there is no CPU yet: the master is a demo; later MPU-A or a dedicated 8080 core).
- Register model: **IMSAI SIO-2-compatible** (8251-like, data and status port), **not** the original MIO model. Scope: one serial port plus a control/status port, no parallel ports, no complete MIO.
- PC connection: DB9 socket `J4` with RS-232 levels through the fitted MAX3232 `U4`. The TTL receive paths `R40`, `R44`, and `R45` stay DNP (do not populate), so that a module on `J2` does not overlay the RS-232 path. Rationale: architecture decision [0002](../design/0002-use-the-db9-rs232-port.md).
- One channel in use (host script sends Intel hex). Reserve pins for channel 2.
- Boot loader: boot-ROM personality with hex loader, active via `PHANTOM*` (FPGA side is not part of this specification).
- The manual (621 pages) is not yet in the repository. Everything about SIO-2/8251 register behaviour is therefore **unverified, from memory** (section 5).

## 2. J5 profile "serial v1" (short form)

Full table with ball, pull-ups, and rationale: [pin-profile.md](pin-profile.md). Pin assignment (J5 pin = 5 + 2 x n) **checked** with `kicad-cli sch export netlist` against the schematic and against the XDC.

| Signal | J5 pin | EXPn | Direction (FPGA) | Short |
|---|---|---|---|---|
| `TXD1` | 5 | EXP0 | out | channel 1 transmit |
| `RXD1` | 7 | EXP1 | in | channel 1 receive |
| `RTS1_N` | 9 | EXP2 | out | channel 1 "can receive" |
| `CTS1_N` | 11 | EXP3 | in | channel 1 "may transmit" (firmware may ignore) |
| `AUX_RSV` | 13 | EXP4 | z | reserve (clock-capable pin), unconnected; name for later `DCD1_N` (port 08h, section 3.7) |
| `DSR1_N` | 15 | EXP5 | in | host terminal ready (DTR of the PC) |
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
   EXP2 RTS1* ---[220R]--> U1             ----[1k]---> HOST_CTS*  ---+--> J2: 6-pin socket
   EXP1 RXD1  <--[220R]--- U2 (74LVC245, B->A) <-- R42 -- ROUT1 from U4
   EXP3 CTS1* <--[220R]--- U2             <-- R43 -- ROUT2 from U4
   EXP5 DSR1* <--[220R]--- U2             (R44 DNP: DB9 has no DTR, pull-up R35 holds DSR1* high)
   EXP12..15 (channel 2) --- U1/U2 --- J3 (DNP, reserve)
   EXP6 ADP_OE* ---[220R]--> /OE of U1 and U2 (pull-up 10k to +3V3 = disabled)
   EXP8/EXP9 SCL/SDA <-----> U3 24LC02 ID-EEPROM (address 0x50), 4.7k pull-ups
   EXP10/11 LED_TX/RX ---[330]--> LED D2/D3 --> 0V
   TXD1_H/RTS1_H* --> U4 MAX3232 --> J4 DB9 (RS-232, DCE). J2 stays fitted, R40/R44/R45 open.
```

`U1` and `U2` form **protection stage B**: between the PC connection and the FPGA there is a buffered isolation that is supplied only from `+3V3_J5`. Netlist: [bom-candidates.md](bom-candidates.md), section 3.

### 3.2 Protection stages

| Stage | Contents | Benefit | Cost |
|---|---|---|---|
| A | only resistors (220 ohm FPGA side) and ESD diodes at the PC connection | simple, without active parts | backfeed with the computer unpowered is limited only by resistors (up to about 8 mA per pin, estimate); 5 V modules at the TTL connector threaten the FPGA pins |
| **B (recommended)** | A plus two 74LVC245 (supplied from `+3V3_J5`), `ADP_OE_N` enable | prevents backfeed into the switched-off computer (Ioff feature, **checked** in the datasheet for SN74LVC245A from TI, see 6.5), disables lines until adapter recognition, limits levels at the FPGA to 3.3 V (input voltage up to 5.5 V according to the TI datasheet **checked**) | two 20-pin devices (Rev. 1: SOIC-20W, see 6.3), about 2 EUR (estimate) |

### 3.3 USB-UART module

The active PC connection is the DB9 in section 3.4. `J2` stays on the board, but `R40`, `R44`, and `R45` are DNP (do not populate): a TTL module on `J2` does not transmit into the FPGA. The following assignment applies only if these three resistors are later fitted again and `R42`/`R43` are removed.

Selection and comparison: [bom-candidates.md](bom-candidates.md), section 1. Short recommendation: **module with FTDI pinout (FT232RL or FT231X, 3.3 V) or CP2102N**. All modules are supplied **only from USB**. The adapter board does not supply them.

- **Levels:** set the module to 3.3 V signal levels (solder bridge/jumper on the module), check with a multimeter at TXD **before** the module is plugged into J2.
- **Pinout J2** (6-pin socket strip, FTDI standard, pin 1 = GND, pin 1 square pad and triangle):

| J2 pin | Signal (view of the PC/cable) | Wire in the FTDI cable | Connection on the adapter |
|---|---|---|---|
| 1 | GND | black | `0V` |
| 2 | CTS# (input of the PC) | brown | `HOST_CTS_N` from `RTS1_N` |
| 3 | VCC (output of the module, 3.3 V or 5 V) | red | **only** `VCC_HOST` (JP1/D1), never `+5V` |
| 4 | TXD (output of the PC) | orange | to `RXD1` (via U2) |
| 5 | RXD (input of the PC) | yellow | from `TXD1` (via U1) |
| 6 | RTS# or DTR# (output of the PC, depending on the module) | green (RTS#) | 0 ohm resistor `R44`: to `DSR1_N` (default, "DTR") or `R45`: to `CTS1_N` ("RTS") |

Name crossing: the FTDI cable names signals from the view of the PC. `TXD` of the cable (pin 4) goes to `RXD1` of the FPGA, `RXD` of the cable (pin 5) comes from `TXD1` of the FPGA. See the netlist.

The pin order of the 6-pin modules is **not uniform** (pin 1 can be GND or DTR, some modules swap CTS and RTS). Check the pinout before purchase, leave the module plugged in only if the labelling matches J2. The FTDI cable TTL-232R-3V3 has the same order (FTDI datasheet FT_000054, Figure 4.1 and Table 4.1: GND, CTS#, VCC, TXD, RXD, RTS#), 3.3 V signal levels, but 5 V on the red VCC wire. **It does not plug directly into J2:** the cable ends in a **socket** (Adafruit product 70: "6-pin socket"), `J2` is likewise a socket strip. An intermediate piece is needed (pin header 1x6 on both sides) or `J2` is fitted as a pin header (footprint not changed for that). Because of the 5 V on pin 3: pin 3 is connected to the adapter only via `JP1`/`D1` (default open), the diode blocks 5 V. **Never plug in the module and the cable at the same time.** Pin 6 on the FTDI cable is RTS#: then fit `R45` instead of `R44`.

### 3.4 RS-232 connection via DB9

MAX3232 driver (3.3 V type, SOIC-16) `U4`, charge-pump capacitors `C6` to `C10`, and DB9 socket `J4` are fitted. Connection: `TXD1_H` and `RTS1_H*` (buffer outputs of U1) to `DIN1`/`DIN2`, receivers `ROUT1`/`ROUT2` via the 0 ohm resistors `R42`/`R43` to `RXD1_H`/`CTS1_H*` (U2). The TTL links `R40`, `R44`, and `R45` are **DNP (do not populate)**. `R40` and `R42` must never be fitted together, likewise `R43` and `R45`.

Assignment at the DB9 as **DCE** (Data Circuit-terminating Equipment, modem side, crossed like the computer end of the IMSAI SIO-2, manual p. 9-23, 9-24, 9-29, example p. 9-35): pin 2 TXD (output of the adapter, arrives at PC-RXD), pin 3 RXD (input, comes from PC-TXD), pin 7 RTS line (input, from PC-RTS, on the adapter `CTS1*`), pin 8 CTS line (output, to PC-CTS, on the adapter `RTS1*`), pin 5 ground. Pins 1, 4, 6, 9 (DCD, DTR, DSR, RI) stay unassigned: the MAX3232 has only two drivers and two receivers, both pairs are used for TXD/RXD and RTS/CTS. Therefore `DSR1*` stays high via `R35`; the DSR status bit of the 8251 emulation then reads "not ready". The personality does not block transmit and receive on DSR. `SIO_CTS_ENABLE` is false by default, so a missing CTS does not block transmit.

Charge-pump capacitors 100 nF (for 3.3 V supply according to TI datasheet SLLS410O, Figure 9-1 and Table 9-1, **checked**). The DB9 `J4` is a **socket (female) with DCE assignment**: a PC (DTE, Data Terminal Equipment) is connected with a **straight 1:1 cable** (pin n to pin n; socket at the PC end, plug at the adapter end), a null-modem cable is **not** needed. A USB-RS-232 adapter with a DB9 plug and real RS-232 levels fits directly or via this straight cable. A TTL USB cable on `J2` does not reach the FPGA while `R40` is missing. The assignment follows the manual, not an independent interpretation of TIA-232; the standard itself is **unverified**. The adapter supplies no ±12 V outside the charge pump: no RS-232 load above 3 kohm.

The FPGA must enable the buffers: bitstream with `ENABLE_SIO2=true` and `ADP_FORCE_ENABLE=true`. Without `ADP_FORCE_ENABLE`, `U1` and `U2` stay disabled, and the DB9 port transfers nothing.

### 3.5 Protection, pull-ups, backfeed

- Series resistors: 220 ohm between J1 and the buffers (FPGA side), 330 ohm at the PC inputs, **1 kohm** at the outputs to the module (limits current into an unpowered module to about 3 mA, estimate).
- ESD diodes (two SMD arrays PRTR5V0U2X from Nexperia, supply pin 4 left open on purpose; datasheet of 1 April 2023 checked) on the four J2 signal lines. **ESD** here is protected only against contact/static, not against continuous overvoltage.
- Pull-ups 10 kohm to `+3V3_J5`: `HOST_RXD` (idle level high = mark to the PC while U1 is disabled), `HOST_CTS_N`, `RXD1`, `CTS1_N`, `DSR1_N`, `ADP_OE_N`, `ADP_INT_N`. The pull-up on TXD (`HOST_RXD`) goes deliberately to `+3V3_J5`, **not** to `VCC_HOST` (module voltage can be 5 V).
- **Backfeed** (see [risks-and-client-board.md](risks-and-client-board.md), A1 to A3): (1) USB on, computer off: buffers without supply are high-impedance, no path to `+3V3_J5`. (2) Computer on, USB disconnected: 1 kohm in front of the module. (3) `VCC_HOST` (J2 pin 3) can be connected to the 3.3 V net only via **jumper JP1 and Schottky diode D1** (anode `+3V3_J5`, cathode `VCC_HOST`), default **open**. JP1 is closed only for modules that take their I/O voltage from the target system (for example a module with level-supply pin `VCCIO`). `+5V_J5` (J1 pin 1) is **not connected anywhere** on the adapter; there is no link to it. USB VBUS therefore reaches neither of the two J5 supply rails. The path "via protection diodes of the buffers" does **not** exist: the 74LVC245A have only clamp diodes to ground (TI SCAS218Y, section 7.3.4); backfeed current flows only via the pull-ups (section 4, item 9).

### 3.6 Mechanics, connectors, cable

- **Cable:** 40-wire ribbon cable, sockets (2x20 IDC socket with strain relief) at **both** ends with the **same** side, straight connection pin n to pin n (no crossing, no twist). Suggested length at most 30 cm (estimate: edge time/reflection at 220 ohm uncritical up to over 1 m, but no measured value).
- **J1 on the adapter:** the same footprint as client J5 (`IDC-Header_2x20_P2.54mm_Vertical`), so that the polarising notch lies the same way relative to pin 1 (on the client **checked**: notch on the side of the odd pins). Mark pin 1 with a triangle and a square pad, label "TO CLIENT J5". Red wire of the ribbon cable = pin 1.
- **Why not plug on directly:** the connector stands vertically on the client card. An adapter board parallel to the client card would block the neighbouring slot (0.75 inch = 19.05 mm according to IEEE 696-1983, section 4.2.2, printed page 38, minimum 18.80 mm; IEEE = Institute of Electrical and Electronics Engineers; the earlier value 17.78 mm was wrong; **not measured on the IMSAI cage**, the IMSAI manuals do not print the value, backplane V5 of this project likewise uses 19.05 mm). Calculation for the connector alone (Würth 61204021721, shroud worst case 9.25 mm): 19.05 - 1.6 - 9.25 = 8.2 mm clearance to the neighbouring card (7.95 mm at 18.80 mm); cage and lid height above the top edge of the card remain unknown. But the plugged-in **cable socket** as well (estimate 16 to 20 mm height above the client card) can interfere with the neighbouring slot (defect C2 in [risks-and-client-board.md](risks-and-client-board.md): recommended solution is a right-angle connector on the client card).
- **Client J5 holes and sample:** the J5 holes of the client card stay at 1.1 mm (drill diameter recommended by Würth; J5 = connector of the client card for the adapter). A sample of shrouded header, cable socket, and ribbon cable should be fitted in the IMSAI cage **before** the client card is ordered; this test has **not** yet been carried out.
- **Adapter board (proposal):** 90 x 60 mm, two-layer, 1.6 mm, four M3 mounting holes (3.2 mm) in the corners with 3.5 mm edge clearance (standoffs). Dimensions **estimate**: J1 housing 58.5 x 8.9 mm (from footprint), two DIP-20 each about 27 x 9 mm, DIP-16, DIP-8, socket strip 15 mm, module lies flat on J2 with the USB connector overhanging the edge. Without DB9, 80 x 50 mm also works.

```
   Top edge (cable to the client card)
 +----------------------------------------------------------+
 | o                  [ J1 2x20, pin 1 left, notch down ] o |
 |   power LED  LED_TX LED_RX        TP0V TP3V3 TP.. TP..    |
 |   [U3 ID]   [U1 245]   [U2 245]   [U4 MAX3232]               |
 |   JP1                                                     |
 | o  J2 (6-pin socket, TTL receive open)                     o |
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

1. **Backfeed** (USB on, computer off; computer on, USB off). Countermeasure: buffers from `+3V3_J5`, 1 kohm, no connection of VBUS/`VCC_HOST` to `+5V`/`+3.3V` without diode and jumper.
2. **Wrong levels/pin order** at the TTL connector (CH340 modules with 5 V, swapped module). Countermeasure: measure before plugging in, 5 V-tolerant buffer inputs (unverified), labelling.
3. **Client J5 without any protection** (no resistor, no ESD diode, no pull-up, no fuse element, `+5V` next to `+3.3V`). On hot-plug and on cable or adapter faults the FPGA is affected directly.
4. **115200 baud against an 8080 at 2 MHz**: about 17 instructions per character (estimate), FIFO in the FPGA and line acknowledgement needed; default 9600 baud.
5. **Confusion of the two J5** (master 2x08, client 2x20) in documentation and conversations.
6. **Unverified datasheet statements** (Ioff, 5 V tolerance, MAX3232 pinout, module data): check before layout.
7. **Ground loop** PC/power supply/chassis; USB isolator as a later option.
8. **New in Rev. 1: module orientation.** J2 sits at the board edge, pin 1 (GND) at the top. Whether the chosen module lies with the USB plug outward or over the card depends on its pin order (unverified).
9. **New in Rev. 1: backfeed via the 47 kohm pull-ups.** A 5 V module on a running computer can, with the client card switched off, feed about 0.26 mA into `+3V3_J5` via `R33`/`R35` (and the pull-up of the remaining lines) (calculation `tools/backfeed_estimate.py`: 106 µA per module output; rail floats to about 1.7 V, `D4` glows faintly; not measured). A 3.3 V module feeds about 0.17 mA.
10. **New in Rev. 1: ESD arrays with open supply pin** (PRTR5V0U2X): the datasheet states "protection even without supply voltage" (p. 1), but gives no clamp voltage for the open pin; decision "leave open" justified in datasheet-verification.md, section 1.
11. **New in Rev. 1: autorouter.** Traces are not optimised by hand (length 2 m, detours, 58 signal vias); DRC-clean, but the on-screen check in KiCad is still outstanding.
12. **New in Rev. 1: mixed SOIC/DIP packages.** The owner has allowed SOIC/TSSOP; hand soldering of SOIC-20W and 0805 is feasible, but not checked for availability.

## 5. Register model SIO-2 (8251-like): only what the adapter and the test concept need

**Everything in this section is unverified, from memory.** The manual is not in the repository.

| Point | Assumption (from memory) | Check by |
|---|---|---|
| Port addresses (SIO-2, channel A) | data port 02h, status/control port 03h (channel B: 04h/05h). The SIO-2 also has ports for baud rate/interrupt, details unknown | IMSAI manual (SIO-2 pages), comparison with `simio.c`/`imsai-sio` in z80pack (`simulator/` in the repository) |
| Read status (8251) | bit 0 `TxRDY`, bit 1 `RxRDY`, bit 2 `TxEMPTY`, bit 3 `PE` (parity), bit 4 `OE` (overrun), bit 5 `FE` (framing error), bit 6 `SYNDET/BRK`, bit 7 `DSR` | Intel 8251A datasheet |
| Read data | reading clears `RxRDY`. Status read has no side effect | Intel 8251A datasheet, manual |
| Write control port (8251) | after reset first the mode byte, then the command byte. Internal reset by command bit 6. Mode 0x4E = 8N1, divider 16. Command 0x37 = transmit/receive on, `DTR`, `RTS`, reset errors | Intel 8251A datasheet |
| Baud rate | on the SIO-2 by jumpers/divider on the card, not by program | manual (SIO-2) |
| Difference from the MIO | MIO uses a classic UART (TMS 6011/AY-5-1013 family) with status via the control port `CTL` and jumpers; source of the statement: report `j5-mio-sio-discovery.md` (web, not in the repository). The owner deliberately chose the SIO-2 model | MIO manual, 76h.org |

Sources that would check the assumptions (none in the repository): IMSAI SIO-2 manual (possibly contained in the announced 621-page PDF, **unknown**), Intel 8251A datasheet, z80pack source code (`imsaisim`, present in the `simulator/` Docker image of the repository, but only as an emulation), AY-5-1013A datasheet (MIO only).

## 6. Design files (KiCad 10): status Rev. 1

**Marking:** **checked** = evidenced with `kicad-cli` 10.0.9 or `pcbnew` on this VM. **unverified** = not checked. The files were **not** viewed in the KiCad editor on screen (no graphical interface on the VM); visual inspection was done only via SVG images from `kicad-cli`.

### 6.1 Files and generation

| File / folder | Contents |
|---|---|
| `s100-j5-serial-adapter.kicad_pro` | project: net classes `Default` (0.25 mm, via 0.8/0.4 mm), `Power` and `GND` (0.4 mm), clearance 0.2 mm; minimum values track/clearance 0.127 mm, copper-to-edge clearance 0.5 mm, hole clearance 0.25 mm, text at least 0.8 mm with 0.15 mm stroke width (taken over from the client project) |
| `s100-j5-serial-adapter.kicad_sch` | schematic, sheet A1, 88 symbols, nets via global labels, ground `0V`, supply `+3V3_J5` |
| `s100-j5-serial-adapter.kicad_pcb` | board 90 x 60 mm, 2 layers, 1.6 mm, corners with 2 mm radius, four M3 holes (not plated) 3.5 mm from the edge |
| `sym-lib-table`, `fp-lib-table` | only KiCad standard libraries (symbols and footprints), **no** dedicated library needed (no `*.pretty` folder in the project) |
| `tools/` | Python scripts that generate schematic and board: `make_pcb.sh` (overall flow), `gen_schematic.py`, `gen_pcb.py` (part placement, nets, outline, labelling, ground planes), `route_pcb.py` (autorouter Freerouting 2.6.0 via Specctra DSN/SES), `finish_pcb.py` (ground vias, plane fill, designators), `export_outputs.sh`, `check_profile.py` (comparison of J1 against the CSV), `drc_summary.py`, `render.sh` |
| `output/` | `erc_report.txt`, `drc_report.txt`, netlist `.net`, `s100-j5-serial-adapter-bom.csv`, `gerber/` (Gerber, drill files, drill maps; no ZIP file) |

The scripts are the source. **After a change in the KiCad editor** the scripts diverge; then maintain only the KiCad files. Running `tools/make_pcb.sh` again regenerates schematic **and** board (all hand changes are lost). Freerouting (Java program) is not in the repository; invocation via environment variable `FREEROUTING`.

### 6.2 Circuit (Rev. 1)

- **J1** (shrouded header 2x20, like client J5): profile "serial v1" exactly according to [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv), **checked** by `tools/check_profile.py` (40 pins, 0 discrepancies). Pin 1 (`+5V`) and pin 13 (`AUX_RSV`) are not connected (no-connect flag), pin 3 = `+3V3_J5`, even pins as well as 37 and 39 = `0V`.
- **FPGA side:** `R1` to `R9` 220 ohm in series on every signal; channel-1 outputs to the buffer, channel-1 inputs from the buffer; `ADP_OE*` via `R27` (220 ohm) to `BUF_OE*`, `R14` 10 kohm pull-up (default = buffers disabled); `ADP_INT*` with pull-up `R18`.
- **Buffers:** `U1` (FPGA to PC) and `U2` (PC to FPGA), each 74LVC245A in SOIC-20W package, **both with DIR = 0V (direction B to A)**; on `U1` the B pins are the FPGA side and the A pins the PC side, on `U2` the reverse. Unused inputs lie on `0V`, unused outputs stay open. 100 nF per device (`C3`, `C4`). Channel 2 is wired through U1/U2 as far as `J3`.
- **PC side:** `J2` (socket strip 1x6, FTDI order GND, CTS#, VCC, TXD, RXD, DTR#), ESD arrays `D5`, `D6` (PRTR5V0U2X, supply pin open), 1 kohm (`R10`, `R11`) at the module inputs, 330 ohm (`R12`, `R13`) at the module outputs. **47 kohm** pull-ups (`R33` to `R37`) at the PC-side buffer inputs, `R19`/`R32` 10 kohm on the module input lines.
- **Choice of RS-232 instead of TTL** with 0 ohm resistors: `R42`/`R43` (RS-232 receivers to `RXD1` and `CTS1*`, fitted), `R40` (TXD of the module to `RXD1`, **DNP (do not populate)**), `R44` (DTR# to `DSR1*`, **DNP (do not populate)**), `R45` (RTS# to `CTS1*`, **DNP (do not populate)**). **Never fit `R40` and `R42` together, never fit `R43` and `R45` together.**
- **`VCC_HOST` (J2 pin 3):** reachable only via `JP1` and Schottky diode `D1` (1N5819, anode `+3V3_J5`, cathode to JP1), default **open**. `+5V` of client J5 is not connected anywhere.
- **ID-EEPROM:** `U3` 24LC02B (DIP-8, address 0x50 to 0x57, because A0 to A2 are not connected; no other I2C participant in this range), 100 ohm series resistors `R25`/`R26`, **pull-ups 4.7 kohm on the EEPROM side** (`R23`/`R24`), `WP` via `R53` (0 ohm, fitted) to `+3V3_J5` = write-protected; `R52` (0 ohm, DNP (do not populate)) to `0V` for programming.
- **LEDs:** `D2` green (`LED_TX`), `D3` yellow (`LED_RX`), `D4` red (power), each **330 ohm** (`R20`, `R21`, `R22`): at 3.3 V, with a red LED (Vf 1.9 V) (3.3 V - 1.9 V) / 330 ohm = 4.2 mA flows and with a green LED (Vf 3.0 V) (3.3 V - 3.0 V) / 330 ohm = 0.9 mA (forward voltages assumed, LED type not specified).
- **RS-232 fitted:** `U4` (MAX3232, SOIC-16), `C6` to `C10`, `J4` (DB9 socket, DCE, right-angle, at the bottom edge).
- **Options (DNP, do not populate):** `J3` (channel 2, 1x6), `D7`/`D8`, `R48` to `R51`, TTL links `R40`/`R44`/`R45`. Test points `TP1` to `TP7`.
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

- **ERC** (`kicad-cli sch erc --severity-all`, KiCad 10.0.9 on this VM, 21.12.2026): 0 errors, 5 warnings. Three warnings `lib_symbol_mismatch` on the LED symbols `D2` to `D4`, plus `lib_symbol_issues` and `footprint_link_issues` on `J4`, because this KiCad installation no longer carries the symbol `DE9_Receptacle_MountingHoles` and the footprint `DSUB-9_Female_Horizontal_...` under those names. The embedded geometry of schematic and board is unchanged. Deliberately switched off are `four_way_junction`, `simulation_model_issue`, and `footprint_filter`.
- **DRC** (`kicad-cli pcb drc --all-track-errors --severity-all --schematic-parity`): 0 errors, 73 warnings, all `lib_footprint_mismatch` or `lib_footprint_issues` against the libraries installed here. 0 unconnected pads, 0 discrepancies between schematic and board. The earlier run with 0 warnings arose with the library state of that time.
- **Board:** 557 track segments (0.25 mm signal, 0.4 mm supply), 58 signal vias plus 103 ground vias (0.8/0.4 mm), 88 parts, ground planes on both layers with stitching vias on a 5 mm grid; copper areas on `0V` form one continuous net on both layers (script checked, DRC reports no isolated islands).
- **Autorouter:** the routing comes from Freerouting 2.6.0, total length **2009 mm** (measured with `pcbnew`; many detours), 58 signal vias. It is **electrically (DRC) in order, but not optimised by hand**. For UART at most 115200 baud and I2C 100 kHz this is no problem; terminations/impedance are not designed.
- Manufacturing data (Gerber, drill data) lie in `output/gerber/`. **Checked against the published PCBWay manufacturing limits** (page "capabilities", result and measured values in [datasheet-verification.md](datasheet-verification.md), section 7): no violation; notes: solder-mask expansion 0 (PCBWay names opening >= 2 mil), pin-hole reserve 0.015 mm, 8 references only on the fab layer. **Not uploaded to PCBWay**; the Gerber files were not viewed in a Gerber viewer.

### 6.5 What still has to be checked (unverified)

1. **Pinout and order of the actual USB-UART module** against J2 (pin 1 at the top, GND), and the position of the module USB plug (J2 lies at the right edge; does the module fit outward, or does it lie over the card?).
2. **PRTR5V0U2X** (SOT143B): pinout (pin 1 = GND, 2/3 = I/O, 4 = VCC) and footprint assignment are **checked** against the Nexperia datasheet of 1 April 2023. **Unverified** remains the clamp voltage with the supply pin open (not in the datasheet).
3. **MAX3232** (SOIC-16): pinout and capacitor values **checked** against TI SLLS410O (matches). **Unverified:** DB9 pinout against the TIA-232 standard (the assignment follows the IMSAI SIO-2 manual) and the fit of the purchased DB9 socket.
4. **Availability** of the parts (bill of materials, column "Candidate part") and MPN for an assembly service: not checked.
   Further open points with check steps: [datasheet-verification.md](datasheet-verification.md), section 8 (module pinout, LED type, rail with the client card switched off, I2C clock).
5. **SIO-2/8251 behaviour** (section 5): still unverified (manual missing).
6. 74LVC245A: **checked** in TI datasheet SCAS218Y: Ioff current at most 1 uA at 25 degrees, 10 uA up to 85 degrees, and 20 uA up to 125 degrees (5.5 V on input or output, VCC = 0 V), input voltage 0 to 5.5 V in operation (6.5 V absolute), VCC 1.65 to 3.6 V, input high from 2 V at 3.3 V supply. The statements in 3.2 on Ioff and 5 V tolerance are therefore now **evidenced** (only for SN74LVC245A from TI; other manufacturers not checked).

## 7. Open questions to the owner (only real decisions)

1. **USB module:** (a) 6-pin FTDI-pinout module with FT232RL or FT231X, (b) 6-pin module with CP2102N, (c) CH340 module, (d) only a TTL pin header, no module intended. **Recommendation: (a) or (b), buy and test both** (a plug-in module makes the type interchangeable). CH340 only with level measurement. Effect: pinout J2, protection stage.
2. **RS-232 stage (MAX3232, DB9):** decided and implemented: fitted, DCE (crossed like the computer end of the SIO-2, straight cable to the PC). TTL receive via `R40`/`R44`/`R45` stays DNP (do not populate). See architecture decision [0002](../design/0002-use-the-db9-rs232-port.md).
3. **Protection stage:** (a) only resistors and ESD, (b) additionally two 74LVC245 buffers. **Recommendation (b)**, because the client card has no protection of its own. Check the datasheet first (Ioff, 5 V inputs, DIP availability).
4. **Adapter size/mounting:** (a) 90 x 60 mm with DB9 space, (b) 80 x 50 mm without DB9, (c) smaller card without channel-2 connector. **Recommendation (a)** if question 2 is (a) or (b); otherwise (b).
5. **Change client card J5 now?** (a) series resistors 220 ohm (C1), right-angle connector at the edge (C2), and PTC on pin 1 and 3 (C3), (b) only series resistors, (c) change nothing and compensate everything on the adapter. **Recommendation (a)** before ordering Rev 2. Coordinate with the editor of the client card.
6. **Channel 2:** (a) only reserve pins, (b) additionally provide socket strip J3 (DNP) on the adapter. **Recommendation (b)** (cheap, but without function in v1).
7. **Evaluation of the DTR signal (`DSR1_N`):** (a) only status bit, (b) additionally reset of the computer (Arduino trick). **Recommendation (a)**, because opening a COM port moves DTR (risk A11).
8. **Backfeed via the 47 kohm pull-ups (risk E1):** (a) leave as is (only 5 V modules affected, current under 0.5 mA, estimate), (b) put the pull-ups on `VCC_HOST` (then additionally 5 V module voltage at the buffer, worse), (c) omit the 47 kohm pull-ups (inputs float without a module). **Recommendation (a)**, measure later.
9. **Module orientation at the edge (J2):** (a) as now at the right edge, module overhangs outward, (b) move J2 inward and let the module lie over the card. Depends on the pin order of the purchased module. **Recommendation (a), first take the module in hand.**
10. **Manual:** please place the PDF in the repository (name the path). The register statements in section 5 and test cases S1 to S11 depend on it.
