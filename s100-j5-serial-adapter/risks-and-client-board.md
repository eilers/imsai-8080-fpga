# Risks, check, and defects of the client card at J5

Part of the specification, overview in [README.md](README.md). Only faults, risks, and unknowns. The client card (revision 2) has **not yet been ordered**, according to the owner, but was **not changed** here.

Abbreviations: **J5** = 2x20 expansion connector of the client card ("Client-J5"; the bus master has a different `J5`, 2x08); **FPGA** = Field Programmable Gate Array; **ESD** = Electrostatic Discharge; **PTC** = Positive Temperature Coefficient (resettable fuse); **LDO** = Low Dropout Regulator (linear regulator with small minimum voltage); **FIFO** = First In First Out (buffer memory); **VCCO** = supply of the output drivers of an FPGA bank; **PUDC_B** = pin that determines whether FPGA pins have weak pull-ups during configuration; **TP** = Test Point; **XDC** = Xilinx Design Constraints.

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
| A1 | H | **Backfeed** USB plugged in, S-100 computer off: module TXD (3.3 V) drives via the line into the switched-off FPGA pins, via their protection diodes into the 3.3 V rail (phantom supply) | With 330 ohm series resistor up to about 8 mA per pin (estimate), many pins = tens of mA into an unpowered net. Can disturb boot and load the bank-35 protection diodes. | Protection stage B: 74LVC245 (datasheet feature "Ioff", **unverified**, check before ordering) supplied from `+3V3_J5`: with the computer switched off the buffers are high-impedance. No path from `VCC_HOST` to `+3V3_J5` or `+5V_J5` (only via JP1/D1, default open). |
| A2 | H | **Backfeed** computer on, USB not plugged in: buffer output (3.3 V) drives into the unpowered module chip (protection diode to its VDD) | a few mA, can make the chip start up partially (enumeration problems). | 1 kohm series resistor to the module (R10, R11) and 10 kohm pull-up to `+3V3_J5` instead of to `VCC_HOST` |
| A3 | H | **VBUS on `+5V`/`+3.3V`**: an FTDI cable/module delivers the 5 V VBUS on pin 3. If it is connected to `+5V_J5`, a PC USB port (500 mA) backfeeds the S-100 net, or the 7805 of the computer drives against the USB port | Destruction of one of the two regulators or of a USB port possible | `+5V_J5` on the adapter **not connected**. J2 pin 3 hangs on `+3V3_J5` only via Schottky diode D1 and jumper JP1 (default open). No solder-bridge path to `+5V`. |
| A4 | H | **3.3 V against 5 V**: a module or cable with 5 V levels is plugged onto J2 (CH340 modules, wrongly set FTDI solder bridge) | Without buffers: destruction of the FPGA pins (not 5 V tolerant). | Protection stage B: 74LVC245 inputs tolerate 5.5 V according to the datasheet (**unverified**) at VCC = 3.3 V; J2 inputs additionally with 330 ohm and ESD diode. Measure the TXD level of the module before first plugging in. |
| A5 | H | **Twisted or wrong module** (pin order of the 6-pin modules is not uniform: pin 1 can be GND or DTR) | GND pin meets DTR, VCC meets TXD, and so on. With protection stage B usually without damage, but `VCC_HOST` can put 5 V onto the `HOST_RXD` net (1 kohm and buffer output stand against it) | Labelling GND/CTS/VCC/TXD/RXD/RTS at J2 on the board, pin-1 marking, socket strip polarised (pin 1 square). Check the pinout of the purchased module before plugging in. |
| A6 | H | **Pin 1/pin 3 adjacent**: `+5V` (pin 1) and `+3.3V` (pin 3) lie next to each other in one row (2.54 mm). A defect on the cable or adapter that connects both puts 5 V onto the 3.3 V net of the FPGA module. | Artix-7 bank 35 and module 3.3 V are not 5 V tolerant (limit about 4 V, **unverified**) | Adapter v1 does not connect pin 1. Inspect the cable visually (continuity check between pin 1 and 3 before switching on). Client card: see C3. |
| A7 | M | **Hot-plug of the J5 ribbon cable** with the computer switched on | IDC connectors have no leading ground. When plugging, signal pins can make contact before ground (ESD, ringing). FPGA pins without protection. | Documentation: plug the J5 cable only in the switched-off state. USB plugging is uncritical (buffers). Series resistors 220 ohm. |
| A8 | M | **Ground loop** PC (power-supply protective earth) - USB cable - adapter - ribbon - client card - S-100 power supply | The IMSAI has a metal chassis; the power supply is earthed or not (unknown). Equalising currents run via USB shield and ribbon ground. Disturbances at 115200 baud possible, destruction unlikely. | 22 ground pins on the cable (all 40 wires 1:1). USB isolator as a later option (not in v1, effort and cost, limited to Full-Speed, **unverified**). Operate computer and PC preferably on the same mains branch/same power strip. |
| A9 | M | **115200 baud against 2 MHz 8080**: bit time 8.7 us, character time 86.8 us = 174 cycles of 0.5 us each. An 8080 instruction needs 4 to 18 clocks, on average about 10 (5 us, estimate). Between two characters about 17 instructions therefore fit; a hex loader needs distinctly more. | Characters are lost (overrun) if no buffer and no flow control are present. At 9600 baud (1.04 ms per character, about 200 instructions) uncritical. | FIFO in the FPGA (at least one hex line, thus 64 bytes, better 256), `RTS1_N`, line-by-line acknowledgement by the loader, default 9600 baud. See README, test-plan section. |
| A10 | M | **State of the EXP pins before/during configuration** unknown (`PUDC_B` of the module unchecked, no pull-ups in the XDC) | `TXD1` can send random levels to the PC at switch-on; adapter buffers could be enabled wrongly | `ADP_OE_N` has a pull-up on the adapter (disabled). `HOST_RXD` and `HOST_CTS_N` have a pull-up to `+3V3_J5`. The FPGA holds all `EXPn` as inputs until the ID check. |
| A11 | M | **DTR/RTS when opening the COM port**: operating systems and terminal programs set DTR/RTS on open and close (pyserial sets both active by default) | `DSR1_N` twitches on every open. If that were used as reset, every open would reset the computer. | Use `DSR1_N` only as a status bit (README, questions). |
| A12 | M | **Driver/device name**: chips without a serial number (CH340) get changing device names depending on the USB port (`/dev/cu.usbserial-...`) | Scripts break | Module with serial number (FTDI, CP2102N). |
| A13 | M | **Unverified part data**: Ioff and 5 V tolerance of 74LVC245A, MAX3232 pinout, availability of the DIP version, footprint dimensions, EEPROM type, module pinouts, LED currents | The design can be wrong at individual points | Datasheet check before layout (list in bom-candidates.md) |
| A14 | M | **8251/SIO-2 register behaviour only from memory** | wrongly emulated bits break software, not the hardware | Check the source (README, section "Register model"), cross-check with the z80pack simulator in the repository |
| A15 | N | **Counterfeits** (FT232, CH340 modules with wrong labelling) | Driver problems | reputable dealer |
| A16 | N | **Bank-35 level 3.3 V** rests on a 0 ohm bridge on the module; module schematic not in the repository | wrong bank voltage (for example 2.5 V) makes all level assumptions invalid | before the first connection, measure 3.3 V at an `EXPn` pin when the FPGA drives an output high |

## 3. Defects of the client card (Rev 2) related to the adapter

Rev 2 is not ordered: everything named below can be fixed on the client card at low cost. **Recommendation "Client" means: change on the client card. "Adapter" means: compensate on the adapter board.** Effort: L = a few minutes to one hour of schematic/layout, M = layout change with reroute of individual lines, H = several hours and change to outline/part placement. Benefit: H = prevents destruction or blockage, M = reduces risk distinctly, L = convenience.

| No. | Defect | Evidence | Option "Client" (effort, benefit) | Option "Adapter" (effort, benefit) | Recommendation |
|---|---|---|---|---|---|
| C1 | **No series resistor, no ESD protection on `EXP0..EXP15`**: all 16 lines hang directly on bank-35 pins (netlist: only `J5` and `J4`/`J3`) | checked | 16 resistors 220 ohm (for example 2 x resistor network 8 isolated, DIP-16, effort M: split 16 lines), optional diode/TVS arrays (SMD, effort M, benefit M). Benefit H: protects the FPGA against everything behind the cable (adapter, cable, hot-plug, ESD). | Resistors (R1..R9) and buffers are already in the design. Protects however only against faults **on** the adapter, not against cable, hot-plug, or foreign adapters. | **Change client**: series resistors 220 ohm. Adapter protection remains in addition. |
| C2 | **Connector J5 mechanically**: vertical 2x20 shrouded header 1.6 mm from the top board edge. Plugged-in cable socket (plug plus socket about 16 to 20 mm height, **estimate**) protrudes beyond the slot spacing of 0.75 inch = 19.05 mm (source: IEEE 696-1983, section 4.2.2, printed page 38: 19.05 mm, minimum 18.80 mm; IEEE = Institute of Electrical and Electronics Engineers; backplane V5 of this project likewise uses 19.05 mm; the earlier value 17.78 mm was wrong; the **value of the IMSAI cage itself is not printed in the available IMSAI manuals**, 19.05 mm is the IEEE value and not a dimension measured on the IMSAI cage). The shrouded header alone (Würth 61204021721, shroud height 9.10 ± 0.15 mm, worst case 9.25 mm) leaves between the top of the shroud and the back of the neighbouring card **19.05 - 1.6 (board) - 9.25 = 8.2 mm** (**7.95 mm** at the IEEE minimum 18.80 mm). The plugged-in cable socket (estimate 16 to 20 mm height) is distinctly higher than the connector alone; the neighbouring slot on the component side is probably not usable. **Unknown** remains the height of cage and lid above the top edge of the card. **Decision of the user:** the J5 holes (J5 = connector of the client card for the adapter) stay at 1.1 mm (drill diameter recommended by Würth). A **sample** of shrouded header, cable socket, and ribbon cable should be fitted in the IMSAI cage **before** the client card is ordered; this test has **not** yet been carried out. The polarising notch lies toward the middle of the board. | `pcbnew`: body y = 24.4 to 33.3 mm, edge y = 22.86 mm | Right-angle shrouded header (`IDC-Header_2x20_P2.54mm_Horizontal` exists in KiCad) at the top edge, plug direction upward out of the card cage. Effort M to H (footprint, holes, labelling, reroute 16 lines, outline check), benefit H for the card cage. | Cannot be compensated. A "flat" cable does not help against the height of the socket. | **Change client**, after a sample of the socket has been measured on the original cage. |
| C3 | **Supply pins unprotected**: one pin each `+5V` (pin 1) and `+3.3V` (pin 3), directly on the nets, no fuse, trace 0.4 mm (net class `Power`), `+5V` and `+3.3V` lie next to each other. | checked (netlist, `.kicad_pro`) | one resettable fuse each (PTC, 250 to 500 mA) in series on pin 1 and pin 3, new nets `J5_5V`/`J5_3V3`. Effort L to M. Benefit M (a cable short otherwise disables module 3.3 V and the 7805; with 5 V on 3.3 V the FPGA is at risk). Voltage drop at the PTC (about 0.5 to 2 ohm) at 40 mA: 20 to 80 mV, tolerable. | PTC F1 on the adapter protects only against faults on the adapter, not against the cable. | **Change client**: PTC. Pin order: a ground pin between pin 1 and pin 3 would prevent a short of 5 V onto 3.3 V, but means reassignment of J5 (effort M, benefit M). Optional. |
| C4 | **No current budget documented**: the specification 0.8 A for `+3.3V` (`.kicad-mcp/project_spec.json`) is not recalculated. The module (XC7A15T, consumption not documented in the repository) loads the same LM1117 (according to the datasheet about 0.8 A, **unverified**) | checked (netlist: module, 6 x 74LVC245A, 74HC595, pull-ups, Q1..Q16) | Measure current at the module or read it from the Vivado power report, then set the budget. Effort L. Benefit M. | Adapter stays under 100 mA (see README). | **Measure**, do not change. Set adapter budget 100 mA per rail until measured. |
| C5 | **No reset, clock, ID, I2C, interrupt pin** | checked | additional pins not possible (all 84 module pins assigned, J5 is the only reserve) | Solved in profile `serial v1`: `ADP_OE_N`, I2C ID, `ADP_INT_N`, `AUX_RSV` from the 16 EXP lines. Cost: fewer signals for payload data. | **Adapter/profile** (done). |
| C6 | **No defined power-on sequence/pull-ups**: the state of the `EXPn` until the end of configuration depends on `PUDC_B` (module schematic not in the repository) | R10 in the report, XDC without pull-ups | Pull-ups/pull-downs on the client card only for the `ADP_OE_N` line (EXP6) would be needed if the state is undefined. Effort L. Benefit M. | Pull-up `ADP_OE_N` on the adapter (in the design). Works for all profiles that keep the core. | **Adapter**. Additionally check `PUDC_B` behaviour (schematic/measurement). |
| C7 | **No test points at J5** (25 TP on the card: 22 on bus/control signals, 3 on `0V`; none on `+3.3V`, `+5V`, `+8V`, or `EXPn`) | checked (netlist, TP1..TP25) | 3 to 4 test points (`+3.3V`, `+5V`, 0V, one EXPn) next to J5. Effort L. Benefit L. | Test points on the adapter (TP1..TP6) | **Adapter** (test points only), client unchanged. |
| C8 | **Designation J5 duplicated** (master/client) | checked | Rename to for example `J6`: touches netlists, `gen_board.py`, and documentation (effort M), benefit L | Documentation rule "Client-J5" and "Master-J5" | **Adapter/documentation**, do not rename. |
| C9 | **XDC without `SLEW`, `DRIVE`, `PULLUP` on `exp`** (Vivado default: 12 mA, fast edge) | XDC lines 134-149 | XDC change (not part of this assignment, belongs to the other editor), effort L. | Series resistors 220 ohm damp | **Adjust XDC later** (see pin-profile.md, section 3.2). |
| C10 | **Documentation outdated** (`port-plan.md` 16-pin, no ERC/DRC evidence for J5, `bom.csv` Rev 1) | report R4, R5 | Effort L | - | **Catch up documentation** before Rev 2 is ordered. |

Overall recommendation: **Before ordering Rev 2, consider three changes on the client card:** (C1) 220 ohm series resistors, (C2) right-angle connector at the top edge, (C3) PTC on pin 1 and pin 3. Everything else can be compensated on the adapter or in the profile. The decision lies with the owner and is to be coordinated with the editor of the client card (file and layout conflicts).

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
| E1 | 47 kohm pull-ups (`R33` to `R37`) on the PC-side buffer inputs lead to `+3V3_J5`. A 5 V module with the client card switched off feeds current back into `+3V3_J5` via them | schematic; current **estimate** (about 0.1 mA per line, 2 lines) | Effect on the client 3.3 V regulator not measured. Decision open (README section 7) |
| E2 | ESD arrays PRTR5V0U2X with open supply pin | schematic | Datasheet was not checked (downloaded file was not a PDF) |
| E3 | Module orientation at J2 (board edge) and pin order | board | **unverified**, check the module to scale before ordering |
| E4 | Autorouter: long traces (2009 mm total), 58 signal vias, part of the ground planes is cut by traces (connected by vias) | `pcbnew` evaluation | DRC clean; return-current paths not investigated, uncritical at 115200 baud (estimate) |
| E5 | Footprints in the libraries do not automatically match the purchased parts (shrouded header, socket strip, DB9 with housing, LEDs) | only KiCad standard footprints | Check dimensions against the part datasheets, especially DB9 (housing edge assumed flush with the board edge) |
| E6 | Channel 2 (`J3`, `D7`/`D8`, `R48` to `R51`) is DNP (do not populate); the buffer pins of channel 2 are nevertheless wired (outputs open, inputs pulled up with 47 kohm) | schematic | Not a fault, but never tested |
| E7 | Programming of the ID-EEPROM: `WP` lies via `R53` fixed on `+3V3_J5` (write-protected), writing only with `R53` removed and `R52` fitted | schematic | Programming procedure not yet described in the test plan |
