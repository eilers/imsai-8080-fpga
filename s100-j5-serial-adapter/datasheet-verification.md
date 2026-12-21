# Datasheet check of the serial adapter (Rev. 1)

Date: 20.12.2026. Part of the specification, overview in [README.md](README.md). This document records **what was checked against which primary document (with page)**, what follows from that for the schematic, and what remains **unverified**.

Marking: **checked** = read in the named document (page number = page of the PDF, for all documents used here equal to the printed page number). **derived** = calculation or conclusion from checked statements (including netlist `output/s100-j5-serial-adapter.net`). **unverified** = not checked; steps for checking are in the text and in section 8.

Abbreviations (first use): **ESD** = Electrostatic Discharge; **ERC/DRC** = Electrical/Design Rules Check (schematic/board check of KiCad); **DNP** = Do Not Populate; **IDC** = Insulation Displacement Connector (ribbon-cable connector); **USB** = Universal Serial Bus; **UART** = Universal Asynchronous Receiver/Transmitter (asynchronous serial interface); **LED** = light-emitting diode; **DTE** = Data Terminal Equipment (terminal device, for example a PC); **DCE** = Data Circuit-terminating Equipment (modem-like counterpart); **I2C** = Inter-Integrated Circuit (two-wire bus); **EEPROM** = Electrically Erasable Programmable Read-Only Memory; **BOM** = Bill of Materials; **MPN** = Manufacturer Part Number; **PTH/NPTH** = Plated/Non-Plated Through Hole; **CAM** = Computer Aided Manufacturing (manufacturing preparation at the board manufacturer); **DFM** = Design for Manufacturing (manufacturing check); **VCC** = positive supply voltage; **TTL** = here: serial logic levels 0 V / 3.3 V; **RTS/CTS/DTR/DSR/DCD** = handshake lines (Request/Clear To Send, Data Terminal/Set Ready, Data Carrier Detect); **FPGA** = Field Programmable Gate Array (freely programmable logic device); **XDC** = Xilinx Design Constraints (pin constraints).

## 0. Sources and procurement

| Abbreviation | Document | Procurement on 20.12.2026 |
|---|---|---|
| NXP-ESD | Nexperia PRTR5V0U2X, Product data sheet, 1 April 2023 (v.4) | `assets.nexperia.com` answers `curl` with HTTP 403 (the "PDF" stored by the predecessor was an HTML error page); copy from the Internet Archive (`web.archive.org`) |
| TI-245 | TI SN74LVC245A, SCAS218Y (title page: "Revised December 2026") | `ti.com` |
| TI-232 | TI MAX3232, SLLS410O, June 2021 | `ti.com` |
| MC-02 | Microchip 24AA02/24LC02B, DS21709C (2003) | `ww1.microchip.com` |
| FTDI-K | FTDI TTL-232R Datasheet, Version 2.04, FT_000054 | Internet Archive (direct fetch HTTP 403) |
| FTDI-C | FTDI FT232R Datasheet, Version 2.16, FT_000053 | Internet Archive |
| SL-2102 | Silicon Labs CP2102N Data Sheet, Rev. 1.5 | Internet Archive (direct fetch HTTP 403) |
| SF / AF | SparkFun "Serial Basic Hookup Guide", Adafruit product pages 70 (FTDI cable) and 284 (FTDI Friend) | direct (HTML) |
| WP | Wikipedia "RS-232" and "Null modem" (secondary source; the TIA-232 standard is not freely available, therefore **unverified**) | direct |
| PCBWay | `https://www.pcbway.com/capabilities.html` | direct (HTML) |

## 1. ESD array PRTR5V0U2X (D5, D6; D7, D8 DNP)

**Checked (NXP-ESD):**

- Pinout SOT143B (Table 2, p. 2): **1 = GND, 2 = I/O 1, 3 = I/O 2, 4 = VCC**. Package according to Table 3 (p. 2): 4 terminals, 1.9 mm pitch, 2.9 x 1.3 x 1 mm. The sketch shows, in top view, pin 1 bottom left, pin 2 bottom right, pin 3 top right, pin 4 top left.
- Symbol (p. 2): two diode pairs (I/O to GND and to VCC) and an additional diode between VCC (pin 4) and GND (pin 1).
- Limits (Table 5, p. 3): reverse working voltage VRWM **5.5 V**; ESD **+/-8 kV contact discharge according to IEC 61000-4-2**; -40 to 85 degrees C. Characteristics (Table 6, p. 4): breakdown voltage VBR 6 to 9 V; forward voltage 0.7 V typical; reverse current at 3 V typically under 1 nA, at most 100 nA; capacitance I/O to GND **1 pF typical, 1.5 pF maximum**; I/O to I/O 0.6 pF; supply pin to GND 16 pF; clamp voltage 17 V typical at 2.5 A (8/20 µs).
- Open supply pin: p. 1: "additional ESD protection diode to ensure signal line protection even if no supply voltage is available"; p. 6: the additional diode between GND and VCC "prevents charging of the supply". An explicit statement "pin 4 may stay open" does **not** exist; the case "no supply voltage" is however named as a design case.

**Assignment KiCad against datasheet (derived, measured on the project):** symbol `Power_Protection:PRTR5V0U2X` has pin 1 GND, 2 I/O1, 3 I/O2, 4 VCC. In footprint `Package_TO_SOT_SMD:SOT-143`, pad 1 is the wide pad, numbering 1-2-3-4 runs counter-clockwise as in the sketch. **Matches, no error.** Netlist: `D5` pad 1 `0V`, pad 2 `HOST_CTS*`, pad 3 `HOST_TXD`, pad 4 open. `D6` pad 1 `0V`, pad 2 `HOST_RXD`, pad 3 `HOST_P6`, pad 4 open. Labelling in the schematic and in the board fields was changed from "datasheet not checked" to "checked".

**Assessment of the open pin 4 (derived):** this is the operation without supply named in the datasheet. The signal line is limited downward by the lower diode (forward voltage 0.7 V), upward via the upper diode and the additional diode (VBR 6 to 9 V plus forward voltage). In operation, leakage current (at most 100 nA) and capacitance (1.5 pF) are uncritical. **VCC to `+3V3_J5`** would clamp more tightly (about 4 V), but with a 5 V module would drive current into the rail and backfeed with the client card switched off, thus opening exactly the path that the adapter is meant to avoid. **VCC to GND** would be wrong (clamp at 0.7 V). **Decision: leave open** (unchanged). The datasheet gives no separate clamp voltage for the open pin; whether 8 kV at the pin leads to input levels that the following 330 ohm/1 kohm and the buffers survive is **unverified** (check: IEC 61000-4-2 test on the assembled board, dispensable for home use).

**Suitability on 3.3 V lines:** yes, VRWM 5.5 V also applies for 5 V modules. The array does not protect against continuous overvoltage above 5.5 V.

## 2. MAX3232 (U4, fitted) and DB9 (J4, fitted)

**Checked (TI-232):**

- Pinout SOIC-16 (Table 5-1, p. 3): 1 C1+, 2 V+, 3 C1-, 4 C2+, 5 C2-, 6 V-, 7 DOUT2, 8 RIN2, 9 ROUT2, 10 DIN2, 11 DIN1, 12 ROUT1, 13 RIN1, 14 DOUT1, 15 GND, 16 VCC. Netlist `U4`: 11 `TXD1_H`, 10 `RTS1_H*`, 12 `RS_R1OUT`, 9 `RS_R2OUT`, 14 `RS_TXD`, 7 `RS_RTS`, 13 `RS_RXD`, 8 `RS_CTS`, 1/3 `CP_C1P`/`CP_C1N`, 4/5 `CP_C2P`/`CP_C2N`, 2 `CP_VP`, 6 `CP_VN`, 15 `0V`, 16 `+3V3_J5`. **Matches.**
- Capacitors (Figure 9-1, p. 11; Table 9-1, p. 12): at VCC = 3.3 V (3 V to 3.6 V) **C1 to C4 each 0.1 µF**; C3 from V+ to VCC **or GND** (footnote p. 11); ceramic without polarity permitted; decoupling capacitor 0.1 µF at VCC. Schematic: `C6` (C1+ to C1-), `C7` (C2+ to C2-), `C8` (V+ to 0V), `C9` (V- to 0V), `C10` (VCC), all 100 nF X7R 16 V, as in the datasheet. V+ reaches at most 7 V, V- at most -7 V (Table 6.1, p. 4): 16 V ceramic is sufficient. **Matches.**
- Drivers and receivers **invert** (Tables 8-1 and 8-2, p. 10: DIN = L gives DOUT = H, DIN = H gives DOUT = L; RIN = L gives ROUT = H, RIN open gives ROUT = H). That RS-232 "H" at the connector means a positive voltage is evidenced only in WP (**standard unverified**). Wiring (derived): `TXD1_H` on DIN1 gives the inverted signal at DOUT1 (`RS_TXD`) (idle high = mark gives negative voltage); `RTS1_H*` (active low) on DIN2 gives positive voltage = RTS active at DOUT2 (`RS_RTS`); `RS_RXD` (RIN1) gives at ROUT1 `RS_R1OUT` the logic level to `RXD1_H` (via `R42`, fitted); `RS_CTS` (RIN2) gives at ROUT2 `CTS1_H*` (via `R43`, fitted). The TTL links `R40`, `R44`, and `R45` are DNP (do not populate).
- `DIN` inputs never float (derived): `TXD1_H`/`RTS1_H*` lie via `R10`/`R11` (1 kohm) on `HOST_RXD`/`HOST_CTS*` with the pull-ups `R19`/`R32` (10 kohm), even when the buffers are disabled.

**DB9 `J4`** (symbol `DE9_Receptacle_MountingHoles`, footprint `DSUB-9_Female_Horizontal_P2.77x2.84mm_EdgePinOffset4.94mm_Housed_MountingHolesOffset7.48mm`): **socket (female) with DCE assignment**, requirement: crossed like the computer end of the IMSAI SIO-2 (manual p. 9-23 connector assignment, p. 9-24 and 9-29 jumpers: terminal end straight = DTE, computer end crossed = DCE, example p. 9-35). Assignment: pin 2 TXD (output, `RS_TXD` from DOUT1, arrives at PC-RXD), pin 3 RXD (input, `RS_RXD` on RIN1, comes from PC-TXD), pin 5 ground, pin 7 RTS line (input, `RS_CTS` on RIN2, from PC-RTS), pin 8 CTS line (output, `RS_RTS` from DOUT2, to PC-CTS); pins 1, 4, 6, 9 (DCD, DTR, DSR, RI) **not connected** (netlist: `unconnected-(J4-Pad1/4/6/9)`). The manual also crosses DTR/DSR and supplies Carrier Detect at the computer end; the MAX3232 has only two drivers and two receivers (both pairs are used), therefore these lines are missing and the counterpart must be set to 3-wire or RTS/CTS operation. A **straight 1:1 cable** (pin n to pin n) thus connects a PC (DTE) to the adapter; a null-modem cable is not needed. The footprint was changed from plug (male) to socket (female), because a DCE device is connected to the male end of a straight cable; the socket variant is mirror-symmetric to the plug variant at the outer housing edge and therefore lies with the same outline at the same place (origin pin 1 from x = 60.0 to x = 71.08 mm). **unverified:** pinout against the TIA-232 standard (the assignment follows the manual), mechanical fit of the purchased socket (check the datasheet of the specifically purchased DB9 against the footprint).

## 3. USB-UART module on J2 (FTDI order)

**Checked (FTDI-K):** cables TTL-232R-5V and TTL-232R-3V3, 6-pin 0.1 inch connector (Figure 4.1, p. 11; Table 4.1, p. 11 and 12): **1 GND (black), 2 CTS# (brown, input), 3 VCC (red, output), 4 TXD (orange, output), 5 RXD (yellow, input), 6 RTS# (green, output)**. TTL-232R-**3V3**: "operates at +3.3V levels (signals only, VCC = +5V)" (p. 11). Output level high at least **2.2 V** at 3 mA, typically 2.8 V; input threshold 1.0 to 1.5 V (Table 4.5, p. 13).

**Checked (SF, AF):** SparkFun Serial Basic: labelling "DTR / RXI / TXO / VCC / CTS / GND", "mimics the common DTR/RX/TX/VCC/CTS/GND pinout found on hundreds of FTDI-to-USB derivatives"; DTR output, VCC 3.3 V (default) or 5 V. Adafruit FTDI Friend (product 284): "By default ... matches our FTDI cables. The 6th pin is RTS", levels 3.3 V, supply 5 V, DTR selectable. Adafruit FTDI cable (product 70): "6-pin **socket** at the end".

**Conclusions:**

| Point | Result |
|---|---|
| Name direction (derived) | The names on J2 apply from the view of the module: pin 4 `TXD` = **output of the module**, goes via `R12` (330 ohm), `R40` (0 ohm) to U2 and `RXD1`; pin 5 `RXD` = **input of the module**, comes from `TXD1` via U1 and `R10` (1 kohm). Pin 2 `CTS#` = input of the module, fed by `RTS1*` (U1, `R11`). Pin 6 = output of the module (`R13`, then `R44` to `DSR1*` or `R45` to `CTS1*`). **Matches.** |
| Pin 6 | FTDI cable and Adafruit default: **RTS#**; SparkFun and many breakouts: **DTR#**. Population: `R44` (default, DTR to `DSR1*`) or `R45` (RTS to `CTS1*`). In firmware v1, `CTS1*` is optional; with the FTDI cable and `R44`, RTS# arrives as "DSR", which is harmless as long as the firmware does not evaluate it as hardware handshake. |
| Module with pin header | Modules with a **male pin header** in FTDI order (SparkFun Serial Basic/FTDI Basic with soldered-in strip, Adafruit FTDI Friend, commercially available FT232RL/CP2102/CH340 modules with 6 pins) plug in directly. **unverified per module:** hold the labelling on the purchased module against the silkscreen of J2; the order is not standardised. |
| **FTDI cable** | **Not directly pluggable**: the cable ends in a socket (AF product 70), `J2` is likewise a socket strip. The previous statement "fits directly into the 6-pin socket strip" was **wrong** and is corrected. Remedy: pin header 1x6 as an intermediate piece, or fit `J2` as a pin header (footprint **not** changed for that). |
| Supply | `VCC_HOST` (J2 pin 3) hangs on the 3.3 V net only via `JP1` (default open) and `D1` (1N5819, anode on `+3V3_J5`, cathode on `JP1`). Without the jumper, pin 3 is a pure measurement input (the module feeds it itself: 3.3 V or 5 V). With the jumper, the adapter supplies a module with its own level input (VIO) with 3.3 V minus the forward voltage of the diode; a module with 5 V on pin 3 blocks the diode (cathode 5 V, anode 3.3 V). **Matches** as intended. The diode voltage at small current (about 0.2 to 0.3 V for 1N5819) is an **estimate**, not evidenced from a datasheet. |
| Levels CP2102N (SL-2102, Table 3.1, p. 10; Table 3.7, p. 13) | VDD 3.0 to 3.6 V, **VIO 1.71 V to VDD**; input high at least VIO - 0.6 V; output high at least VIO - 0.7 V at 4.75 mA; input current at VIO < VIN < VIO + 2 V at most 150 µA. At VIO = 3.0 V and an input with 3.3 V (U1 output) this is permitted (the current is limited by 1 kohm). |
| Levels FT232R (FTDI-C) | VCCIO 1.8 to 5.25 V (Table 5.2, p. 15); output high at 3.3 V at least 2.1 V at 1 mA (Table 5.4, p. 16), at 5 V at least 3.2 V at 2 mA (Table 5.3, p. 15); input threshold 1.0 to 1.5 V; **inputs with internal 200 kohm pull-up to VCCIO** (p. 8 and 11). The input threshold of the 74LVC245A (2.0 V) lies below VOH of all three modules at small current (margin at least 0.1 V for the FT232R, 0.2 V for the TTL-232R-3V3, each at nominal load 1 to 3 mA, which does not flow here). Safe, but **unverified on the assembled board** (oscilloscope on `RXD1`). |
| Silkscreen | Present: pin 1 square, all six names from the view of the module (GND CTS# VCC TXD RXD DTR#), short text "USB-UART module (FTDI order)". Missing: note "3.3 V I/O", `R44`/`R45` choice DTR/RTS, plug direction. Not added (space next to `TP5` tight, not an error). |

## 4. 74LVC245A (U1, U2)

**Checked (TI-245):**

- Pinout (Table 4-1, p. 3): 1 DIR, 2 to 9 A1 to A8, 10 GND, 11 to 18 B8 to B1, 19 OE (active low), 20 VCC. Truth table (Table 7-1, p. 11): **OE = L and DIR = L: B to A**; DIR = H: A to B; OE = H: all outputs high-impedance. Section 7.1 (p. 9): "To establish the high-impedance state during power up or power down, tie the OE pin to VCC through a pull-up resistor"; "Typically, a 10 kOhm resistor is sufficient."
- **Direction per group (derived, netlist):** `U1` DIR = `0V` (B to A): B side (pins 18, 17, 16, 15) = FPGA side `TXD1_F`, `RTS1_F*`, `TXD2_F`, `RTS2_F*` (outputs of the FPGA); A side (pins 2, 3, 4, 5) = host side `TXD1_H`, `RTS1_H*`, `TXD2_H`, `RTS2_H*`. **Correct.** `U2` DIR = `0V` (B to A): B side (pins 18 to 14) = host side `CTS2_H*`, `RXD2_H`, `DSR1_H*`, `CTS1_H*`, `RXD1_H` (inputs of the adapter); A side (pins 2 to 6) = FPGA side `CTS2_F*`, `RXD2_F`, `DSR1_F*`, `CTS1_F*`, `RXD1_F`. **Correct.** `ADP_INT*` (J1 pin 19) hangs on the adapter only on `R18` (10 kohm to `+3V3_J5`), thus without a driver; `SCL`/`SDA` run directly to the EEPROM (no unidirectional buffer).
- **Enable and default state (derived):** `BUF_OE*` (pin 19 of both devices) lies via `R14` (10 kohm) on `+3V3_J5` = outputs high-impedance, until the FPGA pulls `ADP_OE*` (J1 pin 17) low via `R27` (220 ohm). **Safe default state, value matches the datasheet.** `TP7` lies on `BUF_OE*`.
- **Unused pins:** unused inputs must lie on VCC or GND (footnote Table 5.3, p. 5; sections 7.3.3, p. 10, and 8.2.1.2, p. 13). Netlist: `U1` pins 11 to 14 and `U2` pins 11 to 13 (unused B inputs) on `0V`, **in order**. Unused outputs may stay open (section 8.2.1.3, p. 13): `U1` pins 6 to 9 and `U2` pins 7 to 9 open, with "not connected" marker.
- **5 V tolerance and backfeed:** input voltage 0 to **5.5 V** at VCC 1.65 to 3.6 V (Table 5.3, p. 5), absolute 6.5 V (Table 5.1, p. 4); inputs and outputs have only **negative** clamp diodes, none to VCC (section 7.3.4, p. 10). Partially powered down (VCC = 0 V): Ioff at most **+/-1 µA at 25 degrees C, +/-10 µA at 85 degrees C** at 5.5 V (Table 5.5, p. 6; section 7.3.2, p. 10). Output current +/-24 mA at 3 V (p. 5); VOL at most 0.55 V at 24 mA; VOH at least 2.2 V at -24 mA (-40 to 85 degrees C) (p. 6). **Consequence:** the backfeed path "via the buffer protection diodes" previously named in `README.md` **does not exist**; current flows only via the pull-up resistors.
- **Backfeed with the client card switched off (newly calculated, `tools/backfeed_estimate.py`, estimate):** assumption: PC and module on, module outputs high. Paths to `+3V3_J5`: module TXD via `R12` (330 ohm), `R40` (0 ohm), and `R33` (47 kohm); module pin 6 via `R13`, `R44`, and `R35` (47 kohm); module inputs (`HOST_RXD`, `HOST_CTS*`) via `R19`/`R32` (10 kohm) into the 200 kohm pull-ups of the module (FT232R type). Result: per module output 5 V / 47.33 kohm = **106 µA** (3.3 V: 70 µA); sum for a 5 V module **259 µA**, if the client card holds the rail at 0 V; if the rail floats, it rises to about **1.7 V** (3.3 V module: 1.65 V) and about 170 µA still flow (3.3 V module: 85 µA); `D4` (red, `R22` 330 ohm, newly calculated with 330 ohm) glows faintly. With a module whose inputs pull hard (10 kohm) to 5 V (not an FT232R), up to 0.5 mA would be added (assumption). **Assessment:** uncritical for the parts (Ioff applies at 0 V), but real: *the power LED glows with the client card switched off*. **unverified:** behaviour of the 74LVC245A at a rail voltage between 0 and 1.65 V (below the minimum VCC, "Data retention" only from 1.5 V, Table 5.3) and behaviour of the client rail `+3.3V` with the card switched off. Check: card off, module on, measure voltage at `TP2`.

## 5. LEDs (D2 TX green, D3 RX yellow, D4 power red)

**Signals (derived):** `LED_TX` (EXP10, J1 pin 25) and `LED_RX` (EXP11, J1 pin 27) come **directly from the FPGA** (outputs, `te0725_s100_client_rev2.xdc` lines 167 and 168: `E1`, `D2`, LVCMOS33) via `R20`/`R21` (330 ohm) to the anodes, cathodes to `0V`. `D4` lies via `R22` (330 ohm) on `+3V3_J5`. The drive strength is not in the XDC (Vivado default for LVCMOS33: 12 mA, **unverified**); the series resistor limits the current far below that.

**Calculation (estimate, forward voltages are usual experience values, the bill of materials does not specify a concrete LED):** I = (3.3 V - Vf) / R:

| LED type (Vf at a few mA) | 1 kohm | 680 ohm | 470 ohm | 330 ohm |
|---|---|---|---|---|
| red, AlGaInP (1.8 V) | 1.5 mA | 2.2 mA | 3.2 mA | 4.5 mA |
| yellow (2.0 V) | 1.3 mA | 1.9 mA | 2.8 mA | 3.9 mA |
| green GaP/AlGaInP (2.1 V) | 1.2 mA | 1.8 mA | 2.6 mA | 3.6 mA |
| **green InGaN (3.0 V)** | **0.3 mA** | 0.4 mA | 0.6 mA | 0.9 mA |

**Decision (owner): `R20`, `R21`, `R22` are 330 ohm** (previously 1 kohm; the other 1 kohm resistors are unchanged). Current at 3.3 V: red LED (Vf 1.9 V assumed) (3.3 V - 1.9 V) / 330 ohm = **4.2 mA**; green LED (Vf 3.0 V assumed, InGaN) (3.3 V - 3.0 V) / 330 ohm = **0.9 mA**. The LED type is still not specified. The table above shows the columns for other resistor values as a comparison.

## 6. ID-EEPROM 24LC02B (U3)

**Checked (MC-02):** pinout PDIP-8 (p. 1, table p. 11): 1 A0, 2 A1, 3 A2, 4 VSS, 5 SDA, 6 SCL, 7 WP, 8 VCC. **A0, A1, A2 are "Not Connected"** ("not used by the 24XX02", p. 1 and p. 11). Control byte `1010` plus **three "don't care" bits** (p. 6): the device answers on **0x50 to 0x57**; no other I2C participant may lie in this range. `WP` to VCC blocks writing in the entire memory, reading free (p. 11): `R53` (0 ohm, fitted) to `+3V3_J5` = protected; `R52` (to `0V`, DNP) = writable. **Matches.** VCC 2.5 to 5.5 V (24LC02B), **clock up to 400 kHz** (table on p. 1; Table 1-2, no. 1, p. 3); the earlier note "100 kHz" was too strict. Levels (Table 1-1, p. 2): VIH 0.7 VCC (2.31 V at 3.3 V), VIL 0.3 VCC (0.99 V), VOL at most 0.40 V at 3 mA (at VCC = 2.5 V). Rise time (Table 1-2, no. 4, p. 3): at most 300 ns at 2.5 to 5.5 V. Pull-up note (p. 11): "typical 10 kOhm for 100 kHz, 2 kOhm for 400 kHz".

**Circuit (derived):**

- `SDA`/`SCL` go **without a buffer** via `R26`/`R25` (100 ohm) to the EEPROM, the pull-ups `R24`/`R23` (4.7 kohm to `+3V3_J5`) lie on the EEPROM side (`SDA_U`/`SCL_U`). **Correct** (SDA is bidirectional and must not run through a unidirectional buffer). Because of the 100 ohm, the FPGA receives the EEPROM low level undistorted; when the FPGA drives, 0.07 V drop across 100 ohm at the pull-up current (0.7 mA) (against VIL 0.99 V).
- Rise time: 0.8473 x R x C (30 to 70 percent, definition of the I2C specification, **not checked**) with 4.7 kohm and estimated 100 pF about 0.4 µs: sufficient for 100 kHz, too slow for 400 kHz (300 ns) (would need C under about 75 pF). **Recommendation:** operate I2C at most 100 kHz (profile loader). The total capacitance is **unverified** (measurement at `TP5`/`TP6`).

## 7. Manufacturing check for PCBWay (Rev. 1)

PCBWay statements (page "capabilities", 20.12.2026; normal process, outer layer 35 µm): track/clearance **>= 5/6 mil (0.127/0.152 mm)**; drill 0.15 to 6.0 mm (under 0.2 mm surcharge); annular ring **>= 0.15 mm (6 mil)**; hole spacing component hole **>= 16 mil (0.406 mm)**, via (<= 0.45 mm) **>= 11 mil (0.28 mm)**; hole tolerance **PTH +/-0.08 mm, NPTH +/-0.05 mm**; track to board edge **>= 0.25 mm** (routing); solder-mask opening **>= 2 mil** (table no. 23), solder-mask bridge green **>= 4 mil (0.10 mm)**; text: stroke width **>= 0.15 mm**, height **>= 0.8 mm**, ratio 1:5 best; SMD pad width >= 12 mil (0.3 mm); size up to 600 x 1200 mm, thickness 0.2 to 3.2 mm, outline tolerance +/-0.2 mm.

Geometry of the board (measured with `pcbnew` and `kicad-cli pcb drc`):

| Check point | Board | Result |
|---|---|---|
| Dimension, thickness, layers | 90 x 60 mm (coordinates 100 to 190 / 80 to 140), 1.6 mm, 2 layers | in order |
| Track width | 0.25 mm (475 pieces), 0.40 mm (82 pieces) | in order |
| Copper/copper clearance | net class 0.2 mm; DRC 0 violations | in order (>= 0.152 mm) |
| Holes | via 0.4 mm drill / 0.8 mm pad (161 pieces); PTH 1.0 mm (70), 0.8 mm (10), 0.9 mm (6), 1.1 mm (2), 3.2 mm (2, J4 mounting holes); NPTH 3.2 mm (4, mounting) | in order |
| Annular ring | via 0.20 mm; PTH smallest value **0.30 mm** (J4, pad 1.6 mm / drill 1.0 mm) | in order (>= 0.15 mm) |
| Hole spacing | smallest spacing component hole to component hole 1.20 mm; via involved 0.68 mm (edge to edge) | in order |
| Pin-header hole | drill 1.0 mm minus 0.08 mm = 0.92 mm; pin 0.64 mm square has diagonal 0.905 mm | in order, reserve only **0.015 mm** (KiCad default; if pins bind, drill 1.05 mm) |
| Copper to edge | rule 0.5 mm, DRC without violation | in order (>= 0.25 mm) |
| Solder-mask bridge | DRC with minimum bridge 0.1016 mm and opening expansion 0.05 mm: 0 violations (proof of check effect: with test value 0.9 mm the same run reports 199 bridges) | in order |
| Solder-mask opening | board file: expansion `0` (opening = pad), minimum bridge `0` | **Note:** PCBWay names "opening >= 2 mil" (0.05 mm). Whether CAM preparation adds 0.05 mm is **unverified**. A value of 0.05 mm is possible after DRC without bridge violation, **not changed** (decision open) |
| Silk text | 76 texts 0.8 mm / 0.15 mm stroke; 10 texts 1.0 mm / 0.15 mm; 16 texts 0.9 mm / 0.18 mm; 1 text 1.0 mm / 0.18 mm; 1 text 1.2 mm / 0.2 mm | in order (ratio 1 : 5 to 1 : 5.3) |
| Silk lines | 352 lines, all 0.15 mm | in order |
| Silk over pad | Gerber generated with `--subtract-soldermask`; DRC `silk_over_copper` 0 | in order |
| Silk at the edge | outline of DB9 `J4` (socket): the silk lines (0.15 mm wide) run from y = 129.44 to y = 139.92 and thus end at the lower board edge (edge at y = 140, line end 139.995): at x = 150.055 and x = 181.025 (KiCad coordinates, corner points (150.06 / 139.92) and (181.03 / 129.44)) they meet the edge, **but do not cross it**; DRC without violation. The housing of the DB9, by contrast, intentionally protrudes over the edge: F.Fab outline to y = 146.55 (previously with plug 146.38) and F.Courtyard rectangle x = 149.53 to 181.53, y = 128.91 to 147.09 (previously to 146.94), thus about 7.1 mm (previously 6.9 mm) over the edge; pads and mounting holes lie within the board (pad copper to y = 135.84, mounting pads to y = 134.50) | **Note**, harmless (the housing part outside protrudes over the board, as with every right-angle D-sub); the socket lies 0.15 mm deeper outside than the plug, otherwise unchanged |
| Silk title lines | texts at (145.0 / 81.8) and (145.0 / 83.55) fall below the 0.15 mm clearance with a tightened rule | **Note**, purely cosmetic |
| References only on F.Fab (not in the assembly print) | 8 of 88 parts (previously 9; `R26` now stands rotated on the silk): `R44` (131.0 / 129.5), `R35` (132.5 / 124.5), `R36` (135.0 / 124.5), `D3` (150.1 / 108.5), `R48` (163.0 / 125.0, DNP), `R11` (160.5 / 125.0), `R38` (156.0 / 105.0), `R22` (147.6 / 116.0) (KiCad coordinates, part centre) | Note, see below |

**References only on F.Fab:** this layer does not go into the manufacturing files for the assembly print. For assembly by PCBWay, bill of materials and placement file suffice (references are in the bill of materials); for hand soldering the labelling is missing; for that use the schematic plan or `output/s100-j5-serial-adapter-bom.csv`. Proposal (not implemented): loosen the layout (reroute needed).

**Not checked (unverified):** (1) Gerber files in a Gerber viewer (only geometry checked in `pcbnew`/`kicad-cli`; PCBWay offers an online viewer, locally `gerbv`); (2) the DFM check of PCBWay on upload; (3) MPN for the assembly service (bill of materials contains only general descriptions).

## 8. Open points (unverified) and how to check them

| No. | Point | Check steps |
|---|---|---|
| 1 | Clamp behaviour of the ESD array with open VCC pin at 8 kV | Ask Nexperia application support or IEC 61000-4-2 test; dispensable for home use |
| 2 | USB-RS-232 adapter and straight DB9 cable | Adapter must deliver real RS-232 levels, not TTL; cable 1:1, plug at the adapter end into socket `J4` |
| 3 | DB9 assignment against the TIA-232 standard and fit of the purchased connector | Standard (paid) or datasheet of the purchased DB9 |
| 4 | LED type and brightness | Datasheet of the purchased LED (Vf and luminous intensity at 2 mA) |
| 5 | Behaviour of rail `+3V3_J5` with the client card switched off | Measurement at `TP2` with the module plugged in |
| 6 | Level `RXD1` (VOH of the module against VIH 2.0 V) | Oscilloscope on `TP4` |
| 7 | I2C rise time and clock | Oscilloscope on `TP5`/`TP6`, clock at most 100 kHz |
| 8 | Solder-mask expansion, Gerber view, MPN for assembly | Wait for PCBWay upload and DFM report |
