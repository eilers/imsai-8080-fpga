# Risks, check, and defects of the client card at J5

Part of the specification, overview in [README.md](README.md). Only faults, risks, and unknowns. The client card (revision 2) has **not yet been ordered**, according to the owner. On this branch the client schematic and board already contain the J5 protection and the right-angle connector described in section 3. The fitted adapter host path is the DB9. `J2`, `D5`, `D6`, `R40`, `R44`, and `R45` stay DNP (do not populate).

Abbreviations: **J5** = 2x20 expansion connector of the client card ("Client-J5"; the bus master has a different `J5`, 2x08); **FPGA** = Field Programmable Gate Array; **ESD** = Electrostatic Discharge; **PTC** = Positive Temperature Coefficient (resettable fuse); **LDO** = Low Dropout Regulator (linear regulator with small minimum voltage); **FIFO** = First In First Out (buffer memory); **VCCO** = supply of the output drivers of an FPGA bank; **PUDC_B** = pin that determines whether FPGA pins have weak pull-ups during configuration; **TP** = Test Point; **XDC** = Xilinx Design Constraints; **DB9** = 9-pin D-sub connector; **DNP** = Do Not Populate; **RS-232** = serial interface with positive and negative voltages; **TTL** = Transistor-Transistor Logic levels; **USB** = Universal Serial Bus; **DCE** = Data Circuit-terminating Equipment; **DTR** = Data Terminal Ready; **DSR** = Data Set Ready; **RTS** = Request To Send; **CTS** = Clear To Send.

Marking: **checked** = evidenced here on the repository, on `kicad-cli`/`pcbnew` (KiCad 10.0.9 on the VM), or on the simulation. **estimate** = calculation from assumptions. **unverified** = from memory or unchecked.

## 1. Check of the J5 pin numbers (result)

All 40 pins of Client-J5 were read out again with `kicad-cli sch export netlist` and match the report `j5-mio-sio-discovery.md` (pin 1 `+5V`, pin 3 `+3.3V`, odd pins 5..35 `EXP0..EXP15`, all even pins and 37, 39 `0V`). The ball and module-header assignment in `te0725_s100_client_rev2.xdc` (lines 134-149) is likewise 16 of 16 consistent. **Inconsistencies found:**

| No. | Finding | Evidence | Consequence |
|---|---|---|---|
| K1 | `s100-bus-client/docs/port-plan.md` still describes a 16-pin connector; in fact J5 is a 2x20 connector (40 pins, 16 signals) | netlist, `pcbnew` | documentation wrong, hardware is authoritative |
| K2 | The assignment of J5 pin to `EXPn` is in no documentation (only in the schematic and now in `pin-profile.md`) | repository searched | caught up |
| K3 | Name collision `J5` (master 2x08 CP-A adapter, client 2x20 expansion) | report R6 | risk of confusion in conversations and scripts |
| K4 | The assumption in the assignment/report that `kicad-cli` is not installed on the VM does not hold: `kicad-cli` and the Python module `pcbnew` in version 10.0.9 are present (projects were created with 10.0.7, but load) | invocation | checks such as ERC and DRC are in principle possible here (see README, design files) |

## 2. Risks of the adapter

Priority H = can damage hardware, M = causes malfunction or loss of time, N = nuisance.

| No. | Prio | Risk | Assessment | Countermeasure in the design |
|---|---|---|---|---|
| A1 | H | **Backfeed** with a powered RS-232 counterpart and the adapter supply off: the MAX3232 receivers can feed the unpowered adapter rail | Not measured. Hardware stage H1. | Protection stage B: 74LVC245A supplied from `+3V3_J5`. With the computer switched off the buffers are high-impedance (Ioff checked in TI SCAS218Y). |
| A2 | H | **Backfeed** computer on, RS-232 counterpart unpowered: adapter outputs drive into the counterpart | Current is limited by the MAX3232 and the cable. Not measured. | Use a counterpart that tolerates RS-232 levels. Do not connect a TTL cable to `J4`. |
| A3 | H | **USB supply of the host adapter**: a USB-RS-232 adapter is powered from the PC. Its RS-232 pins must not be tied to `+5V` or `+3.3V` of the client card | A supply short can damage a regulator or the USB port | `+5V` of client J5 is not connected on the adapter. `J2` is DNP. `J2` pin 3 would reach `+3V3_J5` only through `JP1` and `D1`, and `JP1` stays open. |
| A4 | H | **Wrong host levels**: a TTL cable is plugged into `J4`, or a USB adapter delivers TTL instead of RS-232 | The MAX3232 expects RS-232 levels. TTL levels are not a valid mark or space on `J4`. | Use a USB-RS-232 adapter with real RS-232 levels. `J2` is DNP, so a TTL cable has no socket on the fitted board. |
| A5 | H | **Wrong cable**: a null-modem cable is used between the PC and `J4` | TXD and RXD, and RTS and CTS, are crossed twice, so the link stays silent | `J4` is a female DB9 wired as DCE. Use a straight cable, or plug a USB-RS-232 adapter with a male DB9 directly into `J4`. |
| A6 | H | **Pin 1/pin 3 adjacent**: `+5V` (pin 1) and `+3.3V` (pin 3) lie next to each other in one row (2.54 mm). A defect on the cable or adapter that connects both puts 5 V onto the 3.3 V net of the FPGA module. | Artix-7 bank 35 and module 3.3 V are not 5 V tolerant (limit about 4 V, **unverified**) | Adapter v1 does not connect pin 1. Inspect the cable visually (continuity check between pin 1 and 3 before switching on). Client card: see C3. |
| A7 | M | **Hot-plug of the J5 ribbon cable** with the computer switched on | IDC connectors have no leading ground. When plugging, signal pins can make contact before ground (ESD, ringing). | Plug the J5 cable only with the computer switched off. The client card on this branch has 220 ohm series resistors and ESD diodes on the `EXPn` lines. The adapter adds its own 220 ohm resistors and buffers. |
| A8 | M | **Ground loop** PC (power-supply protective earth) - USB cable - adapter - ribbon - client card - S-100 power supply | The IMSAI has a metal chassis; the power supply is earthed or not (unknown). Equalising currents run via USB shield and ribbon ground. Disturbances at 115200 baud possible, destruction unlikely. | 22 ground pins on the cable (all 40 wires 1:1). USB isolator as a later option (not in v1, effort and cost, limited to Full-Speed, **unverified**). Operate computer and PC preferably on the same mains branch/same power strip. |
| A9 | M | **115200 baud against 2 MHz 8080**: bit time 8.7 us, character time 86.8 us = 174 cycles of 0.5 us each. An 8080 instruction needs 4 to 18 clocks, on average about 10 (5 us, estimate). Between two characters about 17 instructions therefore fit; a hex loader needs distinctly more. | Characters are lost (overrun) if no buffer and no flow control are present. At 9600 baud (1.04 ms per character, about 200 instructions) uncritical. | FIFO in the FPGA (at least one hex line, thus 64 bytes, better 256), `RTS1_N`, line-by-line acknowledgement by the loader, default 9600 baud. See README, test-plan section. |
| A10 | M | **State of the EXP pins before/during configuration** unknown (`PUDC_B` of the module unchecked). The client XDC sets `PULLUP true` on `exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`, `exp[8]`, and `exp[9]`. Vivado 2022.2 `report_io` on 22 December 2026 showed those pull-ups. Those XDC pull-ups do not define the pin state before configuration ends. | `TXD1` can send random levels to the PC at switch-on; adapter buffers could be enabled wrongly | `ADP_OE_N` has a pull-up on the adapter (disabled). `HOST_RXD` and `HOST_CTS_N` have a pull-up to `+3V3_J5`. The FPGA holds all `EXPn` as inputs until the ID check. |
| A11 | M | **DTR/RTS when opening the COM port**: operating systems and terminal programs set DTR/RTS on open and close | On the fitted DB9, DTR is not wired, so `DSR1_N` does not follow DTR. RTS is wired to `CTS1_N`. | `DSR1_N` stays a status bit and reads not-ready. `SIO_CTS_ENABLE` defaults to false. Do not use DTR as a computer reset. |
| A12 | M | **Driver/device name** of the USB-RS-232 adapter depends on the operating system and the USB port | Scripts that hard-code a device name break | Pass the port name to the host script. Prefer an adapter whose operating-system driver is known to work. |
| A13 | M | **Unverified mechanical fit**: DB9 footprint against the purchased socket, LED type, manufacturer part numbers | The assembled board can fail to fit or to light as assumed | Check the purchased DB9 against the footprint before ordering. Datasheet checks already done are in [datasheet-verification.md](datasheet-verification.md). |
| A14 | M | **8251/SIO-2 register behaviour** is described from the manual now in the repository and from the 8251A datasheet. Hardware has not confirmed the personality | wrongly emulated bits break software, not the hardware | Recheck against `s100-bus-client-fpga/docs/IMSAI SIO2-2_B Manual.pdf` before relying on software that uses the status bits |
| A15 | N | **USB-RS-232 adapter quality**: some USB adapters use TTL levels or omit handshake lines | The DB9 link stays silent or the levels are wrong | Buy an adapter specified for RS-232 levels, and check idle voltage on pin 2 of `J4` in stage H0 |
| A16 | N | **Bank-35 level 3.3 V** rests on a 0 ohm bridge on the module; module schematic not in the repository | wrong bank voltage (for example 2.5 V) makes all level assumptions invalid | before the first connection, measure 3.3 V at an `EXPn` pin when the FPGA drives an output high |

## 3. Defects of the client card (Rev 2) related to the adapter

Rev 2 is not ordered. On this branch the client schematic and board already implement C1, C2, and C3. The rows below record that state. The cage fit is still untested. **Recommendation "Client" means: change on the client card. "Adapter" means: compensate on the adapter board.** Effort: L = a few minutes to one hour of schematic/layout, M = layout change with reroute of individual lines, H = several hours and change to outline/part placement. Benefit: H = prevents destruction or blockage, M = reduces risk distinctly, L = convenience.

| No. | Defect | Evidence | Option "Client" (effort, benefit) | Option "Adapter" (effort, benefit) | Recommendation |
|---|---|---|---|---|---|
| C1 | **Series resistors and ESD protection on `EXP0..EXP15`**: on this branch the client schematic has 220 ohm resistors `R21` to `R36` and diodes `D9` to `D24` (TPD1E05U06DYA) | schematic `s100-bus-client/debug.kicad_sch` | Already in the Rev 2 design on this branch | Adapter resistors and buffers remain in addition | Done in the design. Not yet built. |
| C2 | **Connector J5 mechanically**: on this branch the footprint is `Connector_IDC:IDC-Header_2x20_P2.54mm_Horizontal`. Slot spacing 0.75 inch = 19.05 mm according to IEEE 696-1983 is **not measured on the IMSAI cage**. A sample of header, cable socket, and ribbon cable in the cage has **not** been carried out. | board footprint on `s100-bus-client.kicad_pcb` | Right-angle connector is already the footprint on this branch | Cannot be compensated on the adapter | Fit a sample in the cage before ordering. |
| C3 | **Supply pins**: on this branch `F2` and `F3` sit in series with J5 pin 1 and pin 3, nets `J5_5V` and `J5_3V3`. `+5V` and `+3.3V` still lie next to each other. | schematic references `F2` and `F3` | PTC fuses are already in the design | The adapter does not connect `+5V` | Done in the design. Not yet built. |
| C4 | **No current budget documented**: the specification 0.8 A for `+3.3V` (`.kicad-mcp/project_spec.json`) is not recalculated. The module (XC7A15T, consumption not documented in the repository) loads the same LM1117 (according to the datasheet about 0.8 A, **unverified**) | checked (netlist: module, 6 x 74LVC245A, 74HC595, pull-ups, Q1..Q16) | Measure current at the module or read it from the Vivado power report, then set the budget. Effort L. Benefit M. | Adapter stays under 100 mA (see README). | **Measure**, do not change. Set adapter budget 100 mA per rail until measured. |
| C5 | **No reset, clock, ID, I2C, interrupt pin** | checked | additional pins not possible (all 84 module pins assigned, J5 is the only reserve) | Solved in profile `serial v1`: `ADP_OE_N`, I2C ID, `ADP_INT_N`, `AUX_RSV` from the 16 EXP lines. Cost: fewer signals for payload data. | **Adapter/profile** (done). |
| C6 | **No defined power-on sequence/pull-ups**: the state of the `EXPn` until the end of configuration depends on `PUDC_B` (module schematic not in the repository) | R10 in the report. The client XDC sets `PULLUP true` on `exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`, `exp[8]`, and `exp[9]`. Vivado 2022.2 `report_io` on 22 December 2026 showed those pull-ups. Those XDC pull-ups do not define the pin state before configuration ends. | Pull-ups/pull-downs on the client card only for the `ADP_OE_N` line (EXP6) would be needed if the state is undefined. Effort L. Benefit M. | Pull-up `ADP_OE_N` on the adapter (in the design). Works for all profiles that keep the core. | **Adapter**. Additionally check `PUDC_B` behaviour (schematic/measurement). |
| C7 | **No test points at J5** (25 TP on the card: 22 on bus/control signals, 3 on `0V`; none on `+3.3V`, `+5V`, `+8V`, or `EXPn`) | checked (netlist, TP1..TP25) | 3 to 4 test points (`+3.3V`, `+5V`, 0V, one EXPn) next to J5. Effort L. Benefit L. | Test points on the adapter (TP1..TP6) | **Adapter** (test points only), client unchanged. |
| C8 | **Designation J5 duplicated** (master/client) | checked | Rename to for example `J6`: touches netlists, `gen_board.py`, and documentation (effort M), benefit L | Documentation rule "Client-J5" and "Master-J5" | **Adapter/documentation**, do not rename. |
| C9 | **XDC `PULLUP` is set on `exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`, `exp[8]`, and `exp[9]`**. Vivado 2022.2 `report_io` on 22 December 2026 showed those pull-ups. `SLEW` and `DRIVE` on `exp` are still unset (Vivado default: 12 mA, fast edge) | client XDC expansion pins | `DRIVE`/`SLEW` still open. Hardware was not checked. | Series resistors 220 ohm damp | **`PULLUP` is in the client XDC.** `DRIVE`/`SLEW` remain open (see pin-profile.md, section 3.2). |
| C10 | **Documentation outdated** (`port-plan.md` 16-pin, no ERC/DRC evidence for J5, `bom.csv` Rev 1) | report R4, R5 | Effort L | - | **Catch up documentation** before Rev 2 is ordered. |

Overall recommendation: C1, C2, and C3 are already in the client design on this branch. Before ordering Rev 2, fit a sample of the right-angle header, cable socket, and ribbon cable in the IMSAI cage. The card has not been ordered.

## 4. Current budget (numbers)

Source of the net structure: `power.kicad_sch` and netlist. `+8V` -> polyfuse F1 3 A -> L7805 (U1, heatsink HS1) -> `+5V` -> LM1117T-3.3 (U2) -> `+3.3V`. The 3.3 V net therefore hangs **behind** the 7805 (cascade): current on `+3.3V` also flows through the 7805.

Loads according to the netlist (checked: which parts hang on which rail; currents are estimates from datasheet values from memory):

| Rail | Consumer | Current (estimate) |
|---|---|---|
| `+3.3V` | TE0725 module (XC7A15T), pins J3/J4 5, 6, 45, 46 | not documented in the repository, roughly 0.2 to 0.5 A, **unverified; measure** |
| `+3.3V` | 6 x 74LVC245A, 74HC595, 16 pull-ups of the open-collector stages, resistor networks | a few 10 mA |
| `+3.3V` | 8 LED via 74HC595 with 470 ohm | up to 22 mA |
| `+5V` | 6 x 74ACT245, input LM1117 (carries the 3.3 V load as well), R10 | own load about 50 to 100 mA plus the entire 3.3 V current |
| Limits | LM1117: according to the datasheet about 0.8 A; 7805: 1.5 A absolute, but thermally limited; F1: 3 A | polyfuse (3 A) does not protect the 7805 (too high), only the feed line |

Available current for J5 (estimate): 0.8 A minus module (0.2 to 0.5 A) minus rest of the card (about 0.1 A) = **about 0.2 to 0.5 A**, but only one wire on the cable (AWG28 about 0.5 A, estimate) and one 0.4 mm trace. **Fixed budget for a J5 adapter: at most 100 mA from `+3.3V` and 100 mA from `+5V`**, until the module has been measured.

Heat (estimate): 7805 with about 8 V input (S-100 nominal value, often higher in the real device, unverified): at 0.6 A total current (3.3 V load 0.5 A, 5 V load 0.1 A) about (8-5) V x 0.6 A = 1.8 W; at 11 V about 3.6 W. LM1117: (5-3.3) V x 0.5 A about 0.85 W. Adapter v1 (40 mA) increases this by about 0.12 W. Note: with a heavily loaded rail, `+8V` can fall below 7 V (linear regulator needs about 2 V headroom), unverified.

Adapter consumption from `+3.3V` (estimate):

| State | Current |
|---|---|
| Base load (2 buffers idle, EEPROM idle, power LED, pull-ups) | about 5 to 10 mA |
| plus 2 activity LEDs, EEPROM read, all pull-ups low | about 15 mA |
| plus MAX3232 with load (DB9 fitted) | about 25 to 30 mA |
| JP1 closed (module supplied via `VCC_HOST`, if a module needs that) | additionally module current 20 to 50 mA (datasheet) |
| `+5V` | **0 mA** (pin 1 not connected) |

Conclusion: adapter v1 stays under the 100 mA budget, with JP1 open under 30 mA.

## 5. New risks from schematic and board Rev. 1 (20.12.2026)

Only findings from the design; details and check status: [README.md](README.md), section 6.

| No. | Finding | Evidence | Consequence / measure |
|---|---|---|---|
| E1 | 47 kohm pull-ups (`R33` to `R37`) on the PC-side buffer inputs lead to `+3V3_J5`. With `R40` and `R44` open, a TTL module cannot feed those pull-ups through the receive links | schematic | The older module backfeed calculation does not describe the fitted population. Measure stage H1 for the RS-232 counterpart. |
| E2 | ESD arrays PRTR5V0U2X with open supply pin | schematic | Datasheet of 1 April 2023 checked. Clamp voltage with the supply pin open remains unverified. |
| E3 | The `J2` footprint remains at the board edge. `J2`, `D5`, and `D6` are DNP | board | No module purchase is required for the DB9 path. |
| E4 | Autorouter: long traces (2095.8 mm total on 30.12.2026), 77 signal vias, part of the ground planes is cut by traces (connected by vias) | `pcbnew` evaluation | DRC reports 0 unconnected pads; return-current paths not investigated, uncritical at 115200 baud (estimate) |
| E5 | Footprints in the libraries do not automatically match the purchased parts (shrouded header, socket strip, DB9 with housing, LEDs) | only KiCad standard footprints | Check dimensions against the part datasheets, especially DB9 (housing edge assumed flush with the board edge) |
| E6 | Channel 2 (`J3`, `D7`/`D8`, `R48` to `R51`) is DNP (do not populate); the buffer pins of channel 2 are nevertheless wired (outputs open, inputs pulled up with 47 kohm) | schematic | Not a fault, but never tested |
| E7 | Programming of the ID-EEPROM: `WP` is pulled up by `R53` (write-protected). Writing needs the `JP2` shunt fitted | schematic | Procedure is in [test-plan.md](test-plan.md), section 3.2. It has not been run on hardware. The FPGA does not read the ID in phase 1. |
