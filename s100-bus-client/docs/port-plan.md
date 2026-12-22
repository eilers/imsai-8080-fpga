# Revision 2 of the S-100 client: decisions and port assignment

As of: 21 December 2026. Branch `rev2-s100-bus-client`.

The card is replaced in the directory `s100-bus-client`. Revision 1 remains in the
Git history. The manual excerpts are in
`s100-bus-client/docs/imsai-personalities.md`.

---

## 1. Decisions

The decisions from the consultation:

- **Form factor:** Through-hole components (THT, Through-Hole Technology) are
  exceptionally permitted on the bus-client card. The level shifters `U5` to `U16`
  sit in the SMD package `TSSOP-20` (SMD, Surface Mounted Device,
  surface-mounted; TSSOP, Thin Shrink Small Outline Package). The
  decoupling capacitors `C20` to `C31` on these devices are chip form
  `0603`. The protection at the expansion connector `J5` (IDC connector, Insulation
  Displacement Connector) uses resistors `R21` to `R36` in
  chip form `0402`, protection diodes `D9` to `D24` in package `SOD-523`
  (small diode package), fuses `F2` and `F3`
  in chip form `1206`, and capacitors `C32` and `C33` in
  chip form `0603`. Through-hole remain the transistors `TO-92`, the axial
  resistors, the resistor networks in the SIP package (Single In-line
  Package, single-row), the disc capacitors, the electrolytic capacitors,
  the light-emitting diodes, the shift register `74HC595` in `DIP-16` (DIP, Dual
  In-line Package, dual-row package), the voltage regulators, the fuse
  `F1`, the connectors, and the test points.
- **Address bus:** 16 address lines `A0` to `A15`. Lines `A16` to `A23`
  and `TMA0*` to `TMA3*` remain unassigned.
- **DMA:** The card is an active DMA master (DMA, Direct Memory Access,
  direct memory access) and slave.
- **Operating modes:** All personalities simultaneously on one card, or each
  personality on its own card.
- **Expansion:** Upper pin connector (IDC, Insulation Displacement Connector,
  ribbon-cable connector) only with `3.3 V` signals, `+5 V`, `+3.3 V`, and `0 V`. No
  voltage of `±16 V`. Level conversion is handled by the daughter cards.
- **Configuration:** Port addresses, interrupt connections, and
  personality selection reside in the non-volatile flash memory of the
  TE0725 module. Programming via JTAG (Joint Test Action Group,
  programming interface).
- **PIC-8 timer:** Clock `PHI` (pin 24), as described in the manual.

- **8-way DIP switch:** Omitted. The card no longer has a switch. The
  light-emitting diodes (LEDs) remain as indicators.

Open, because it cannot be derived unambiguously from the decisions:

- **Flash programming in the field:** Whether a configuration change without a
  JTAG programmer should be possible (for example via a bus port).

---

## 2. Source of the pin assignment

The module pins come from `s100-bus-master-fpga/te0725_s100.xdc`. The module
(TE0725) and the pin headers `J3` and `J4` are identical, so I adopt
the assignment for all signals that both cards use in the same way.

**Clarified:** According to schematic `SCH-TE0725-04-21C-1-A.pdf` (pages
7 to 12), the module carries the device `XC7A15T-1CSG324C`. The header of the master constraint file
(`XC7A35T/100T`) is wrong and is corrected in the new project. The
assignments of the pin headers to the nets and balls are checked:

- Pin header `J3` of the card corresponds to module connector `J2` (bank 34).
  All pin numbers in the master file match the schematic
  (`SCH-TE0725-04-21C-1-A.pdf`, page 5). Examples: pin 3 is
  `B34_L24_N` (ball `T8`), pin 29 is `B34_L12_P` (ball `T5`, `PHI`).
- Pin header `J4` corresponds to module connector `J1` (bank 35). Here too
  all pin numbers of the master file match. Example: pin 21 is
  `B35_L16_P` (ball `C2`, `EXP12`).
- All 84 bank assignments (net to ball, pages 10 and 11) match the
  master file.
- Banks 34 and 35 are, according to the schematic, connected via `0 Ω` to `3.3 V`. This confirms
  the assumption for all signals.
- Rechecked on 21 December 2026 against `SCH-TE0725-04-21C-1-A.pdf` pages 5, 10
  and 11: all 84 header pins of the client assignment in section 9 and in
  `te0725_s100_client_rev2.xdc` match the module schematic (header pin to bank
  net, bank net to ball). Each of the 84 pins is assigned; none remains free.
- Clock-capable pins, from the Artix-7 names on pages 10 and 11: `MRCC`
  (Multi-Region Clock Capable) and `SRCC` (Single-Region Clock Capable). Each
  bank brings out four such pairs. `F_PHI` sits on `J3-29`, ball `T5`,
  `IO_L12P_T1_MRCC_34`. `F_CLOCK` sits on `J3-32`, ball `R3`,
  `IO_L11P_T1_SRCC_34`. `F_PINTE` sits on `J3-33`, ball `P4`,
  `IO_L14P_T2_SRCC_34`. The other thirteen clock-capable header pins carry
  ordinary signals; that use is allowed. The current design samples `F_PHI`
  in the 100 MHz domain and does not use `F_CLOCK` or `F_PINTE` as clocks.
- Module connector `J1` pin 36 (`B35_L7_P`, card `J4-36`) is drawn with
  resistor `R28` (100 Ω) to `nRST`, but `R28` is crossed out and not fitted.
  The pin is therefore a normal FPGA I/O and is used as `LS_DO_TX_OE*`.

---

The complete constraint file with this assignment is at
`s100-bus-client-fpga/te0725_s100_client_rev2.xdc`. It contains 84 header pins
plus clock and LED. All ball assignments match the master file where
the pins overlap, and each ball occurs only once.

## 3. S-100 signals and FPGA pins

The pin numbers are the assignment after the pin swap. They match section 9 and `s100-bus-client-fpga/te0725_s100_client_rev2.xdc` (XDC, the pin assignment for Vivado). The signals themselves are the same as on the master card; the pin numbers are not. The pin numbers from before the swap are in the Git history.

| FPGA signal | Pin header | S-100 pin | Direction on the card |
|---|---|---|---|
| `F_A0` to `F_A15` | `J3-21` to `J3-24`, `J4-32`, `J3-25` to `J3-27`, `J3-13` to `J3-20` (`A0` to `A3`, `A4`, `A5` to `A7`, `A8` to `A15`) | `A0` pin 79, `A1` 80, `A2` 81, `A3` 31, `A4` 30, `A5` 29, `A6` 82, `A7` 83, `A8` 84, `A9` 34, `A10` 37, `A11` 87, `A12` 33, `A13` 85, `A14` 86, `A15` 32 | Input (slave), output (DMA master) |
| `F_D0` to `F_D7` | `J3-7`, `J3-8`, `J4-40`, `J3-9`, `J4-38`, `J3-10` to `J3-12` (`D0` to `D7`) | Data bus `DO0` to `DO7` and `DI0` to `DI7` | shared, see section 5 |
| `F_PHI` | `J3-29` | 24 | Input |
| `F_pHLDA` | `J3-35` | 26 | Input |
| `F_CLOCK` | `J3-32` | 49 | Input |
| `F_PINTE` | `J3-33` | 28 | Input |
| `F_pSYNC` | `J3-28` | 76 | Input (output via `F_pSYNC_O`, section 4) |
| `F_pDBIN` | `J3-31` | 78 | Input (output via `F_pDBIN_O`, section 4) |
| `F_pWR*` | `J3-34` | 77 | Input (output via `F_pWR_O*`, section 4) |
| `F_sOUT` | `J3-4` | 45 | Input and output |
| `F_sINP` | `J4-44` | 46 | Input and output |
| `F_sMEMR` | `J4-42` | 47 | Input and output |
| `F_sINTA` | `J3-3` | 96 | Input |
| `F_sWO*` | `J4-41` | 97 | Input and output |
| `F_XRDY` | `J4-16` | 3 | Input |
| `F_MWRT` | `J3-37` | 68 | Input only (the pulse is formed by the CP-A, section 8.4) |
| `F_RDY` | `J4-14` | 72 | Open collector (an output that can only pull to ground) |
| `F_INT*` | `J4-18` | 73 | Open collector |
| `F_HOLD*` | `J4-20` | 74 | Open collector |
| `F_VI0*` to `F_VI7*` | `J3-48`, `J3-47`, `J3-43`, `J3-41`, `J3-38`, `J3-39`, `J3-42`, `J3-40` | 4 to 11 | Open collector, bidirectional |
| `F_RESET*` | `J4-22` | 75 | Open collector, bidirectional |
| `F_SLAVE_CLR*` | `J4-24` | 54 | Open collector, bidirectional |
| `F_POC*` | `J4-26` | 99 | Open collector, bidirectional |
| `F_PHANTOM*` | `J3-44` | 67 | Open collector, bidirectional |

Note on the table: The S-100 pin numbers for `A0` to `A15` were checked on
21 December 2026 against the pin list at
`https://wiki.eilers-online.net/H4XPmWDY3UEgT4`. That list follows the
IEEE-696 names. The same numbers are on connector `P1` in
`s100-bus-client/s100-bus-client.kicad_sch`. The other S-100 pin numbers in
this table still come from the manual and from the IEEE-696 sequence.

---

## 4. Newly assigned pins

The pin numbers are the assignment after the pin swap and match section 9.

The new architecture frees 31 pins from the master assignment. Of these,
the seven enables of the level shifters, `F_DSB*`, `F_CDSB*`, and the three
control outputs together occupy 12 pins, the LEDs 3. The remaining 16 go to the
expansion connector (12 + 3 + 16 = 31).

| FPGA signal | Pin header | Function |
|---|---|---|
| `F_DSB_DRV` | `J4-29` | Control line for `ADSB*`, `SDSB*`, and `DODSB*` together (three open-collector switches). In the rest of the text `F_DSB*` |
| `F_CDSB_DRV` | `J4-31` | Control line for `CDSB*` (one open-collector switch). Separate from `F_DSB_DRV` (in the rest of the text `F_CDSB*` and `F_DSB*`), because `CDSB*` is released together with `HOLD*`, the others only after `pHLDA` (section 8.4, E) |
| `F_pSYNC_O`, `F_pDBIN_O`, `F_pWR_O*` | `J4-28`, `J4-30`, `J3-36` | Outputs for the control lines (pSYNC, pDBIN, pWR*). Separate from the inputs so that the receiver never drives against the FPGA output |
| `LS_CTL_TX_OE*` | `J3-30` | Enable of the transmit devices for the control lines. Switched directly from raw `pHLDA` (combinational path, see XDC) |
| `LS_BUS_RX_OE*` | `J4-33` | Enable of the receive devices for address and status (active low) |
| `LS_DMA_TX_OE*` | `J4-35` | Enable of the transmit devices for address and status (DMA master) |
| `LS_DO_RX_OE*` | `J4-34` | Enable of the receive device for `DO0` to `DO7` |
| `LS_DO_TX_OE*` | `J4-36` | Enable of the transmit device for `DO0` to `DO7` (DMA master) |
| `LS_DI_RX_OE*` | `J4-37` | Enable of the receive device for `DI0` to `DI7` (DMA master reads) |
| `LS_DI_TX_OE*` | `J4-39` | Enable of the transmit device for `DI0` to `DI7` (slave reads) |
| `UI_SCK` | `J4-43` | Clock of the shift register for the LEDs |
| `UI_LATCH` | `J4-48` | Latch of the operator data |
| `UI_MOSI` | `J4-47` | Data to the LEDs |
| `EXP0` to `EXP15` | `J4-4`, `J4-8`, `J4-3`, `J4-10`, `J4-12`, `J4-7`, `J4-9`, `J4-11`, `J4-13`, `J4-15`, `J4-17`, `J4-19`, `J4-21`, `J4-23`, `J4-25`, `J4-27` | Expansion connector J5, 3.3 V (16 pins, order `EXP0` to `EXP15`) |

The mapping of `EXP0` to `EXP15` onto the pin row of expansion connector J5
(IDC, Insulation Displacement Connector, ribbon-cable connector) is in schematic
`s100-bus-client/debug.kicad_sch` and in `s100-j5-serial-adapter/pin-profile.md`.

Pins with an open-collector output need a pull-up to `+3.3 V` in the FPGA
(`PULLUP true` in the constraint file) and a resistor on the bus. The
enable inputs of the level shifters (OE*) need a pull-up to `+3.3 V`
so that all devices remain switched off while the configuration is loading.

---

## 5. Level conversion

The scheme follows the principle from `s100-bus-master`: receive direction with
`74LVC245A` (3.3 V, fixed to receive), transmit direction with `74ACT245` (5 V, fixed
to transmit). Direction and enable are separate per device.

Critical points:

- **Shared FPGA pins:** Lines `F_A0` to `F_A15`, `F_D0` to `F_D7`,
  and the status lines are touched at the same time by a receive device (output) and a
  transmit device (input). Receive and transmit must never be active at the same time.
  The FPGA logic must ensure this before the enable lines are switched.
- **Data line:** `F_D0` to `F_D7` are driven by two receive devices
  (`DO` and `DI`). Both must never be active at the same time.
- **Delay:** When the direction changes, a dead time must be planned
  in which both enables are inactive.
- **Control lines (pSYNC, pDBIN, pWR*):** Dedicated receivers (`74LVC245A`, always
  enabled) supply the inputs `F_pSYNC`, `F_pDBIN`, `F_pWR*`. Dedicated transmitters
  (`74ACT245`, enable `LS_CTL_TX_OE*`) receive the outputs `F_pSYNC_O`,
  `F_pDBIN_O`, `F_pWR_O*`. The transmitter inputs need idle levels (pSYNC and pDBIN
  low, pWR* high) in case `LS_CTL_TX_OE*` becomes active before the FPGA output.
- **Always-enabled receivers:** `pHLDA`, `PHI`, `RDY`, and `XRDY` come through
  receivers without shutdown. The state machine needs them also during the handover.
- **Status lines sM1, sHLTA, sINTA, sSTACK:** The transmitters of these four lines
  hang on `LS_DMA_TX_OE*`. Their inputs are tied to ground (`0 V`); the card
  drives them low in DMA. Without a driver, the motherboard terminator would sit at about
  2.7 V, which a card reads as “true”. sM1 in particular would affect the STOP switch of the
  CP-A. The card never drives `pHLDA`, pin 25, and `MWRT`.

---

## 6. Controls

- Eight light-emitting diodes are addressed via a shift register (`74HC595`, DIP-16).
  Three FPGA pins are required (`UI_SCK`, `UI_LATCH`, `UI_MOSI`).
- The DIP switch and the input shift register (`74HC165`) are omitted.

---

## 7. Critical review of this planning

Only errors, risks, and unchecked points:

- **Pin numbers of the module:** The assignment comes from the master constraint file.
  The device is `XC7A15T-1CSG324C`. The header of the master file incorrectly names
  `XC7A35T/100T`. The assignment of the pin headers to the balls is checked (section 2).
- **JTAG and flash configuration:** Deferred on request. The configuration
  will be handled later.
- **Direction change:** The shared data lines require FPGA logic
  that interlocks direction and enable. An error there leads to shorts
  between outputs. The logic is in `s100_client_bus_control.vhdl`
  (profiles, break-before-make, and the combinational `DI` enable from
  `pDBIN`). `./simulate_bus_control.sh` passed on 21 December 2026 for
  `pHLDA` 0, 200, and 400 ns after the `PHI` edge. On 22 December 2026
  Vivado 2022.2 measured `f_pdbin` to `ls_di_tx_oe_n` and `f_phlda` to
  `ls_di_tx_oe_n` under 12 ns on every client build. `f_phlda` to
  `ls_ctl_tx_oe_n` had no path on the `DMA_CTRL_EN=false` images, because
  `ls_ctl_tx_oe_n` was constant 1. The `DMA_CTRL_EN=true` client measured
  that path at 9.886 ns. See `vivado/REMAINING_CHECKS.md`. Remaining check:
  the oscilloscope measurement of the handover gap on the installed master.
- **Levels of the expansion:** The daughter cards convert the levels. Connector
  `J5` (IDC, Insulation Displacement Connector) already carries `+5 V` on pin 1
  through fuse `F2` (Bourns `MF-NSMF025/24X`, hold 0.25 A, trip 0.5 A) and
  `+3.3 V` on pin 3 through fuse `F3`. The serial adapter leaves pin 1
  unconnected, because that board runs from `+3.3 V`. Later daughter cards
  that need 5 V can take it from pin 1. Open: the current budget. The 7805
  also feeds the LM1117 that supplies the TE0725 module, and the module
  current is not measured. After the card is built, measure that current and
  the 7805 temperature with a known `J5` load, then set a limit for each rail.
- **Manual statements:** The port addresses of the MIO, PIC-8, and RAM 4A-4 are in the
  manual in part supported only by text recognition (see
  `imsai-personalities.md`).


---

## 8. Timing check: bus handover and slave read

As of 10 December 2026. Clock cycle `tcy` = 500 ns at 2 MHz (S-100 `CLOCK`, `PHI`).

### 8.1 Source situation of the S-100 values

There are two different text versions. Their values differ from each other.

- **Published standard IEEE 696-1983** (`IEEE_696_1983.pdf`, scan): Table 8
  (read/write cycle, PDF page 34, printed page 36) and Table 9
  (bus handover, PDF page 35, printed page 37). Handover states: PDF pages 25 and 26.
- **Draft text** (`ieee696spec.pdf`, 43 pages, transcription without columns and without
  legend): Table 4 (PDF pages 42 and 43) and Table 5 (PDF page 43).
  The values of Table 5 are not readable there (garbled). The same rows
  appear readable in the book “IEEE S-100 Standard” (`Interfacing-S100.PDF`, PDF page 333,
  printed page 317, Table 5).

| Quantity | Standard 1983 (Tab. 8/9) | Draft/book (Tab. 4/5) | Interpretation |
|---|---|---|---|
| pHLDA until ADSB*, SDSB*, DODSB* low (`tSET`) | at least 0 | at least 30 ns | at least 30 ns |
| Both masters drive control lines (`tOV`) | at least 0.4 tcy | at least 0.5 tcy | at least 0.5 tcy = 250 ns |
| Hold time address, status, data (`tDH`) | 0.2 tcy, measured from strobe end until CDSB* rising | 0.2 tcy | 0.2 tcy = 100 ns |
| HOLD* rising until ADSB*, SDSB*, DODSB* high (`tREL`) | at most 1.0 tcy | not specified | at most 500 ns |
| φ rising until CDSB* edge (`tφCDSB`) | 0 to 0.3 tcy | only “relative to φ” | 0 to 150 ns |
| Slave DI active after pDBIN high | 10 to 70 ns | 10 to 25 + 0.1 tcy = 75 ns | at most 70 ns |
| Slave DI high-impedance after pDBIN low | at most 70 ns | 25 + 0.1 tcy = 75 ns | at most 70 ns |
| Addresses stable before pSTVAL* low (`tAST`) | 70 ns | 70 ns | 70 ns |
| pSTVAL* low until pDBIN high (`tSTDB`) | at least 20 ns | 20 ns | 20 ns |

Levels in XS I (both masters drive them): `pSYNC` low, `pSTVAL*` high,
`pDBIN` low, `pWR*` high, `pHLDA` high. This is in the draft on PDF page 33
(section 2.8.2.3.4) and in the 1983 standard as Table 7 (PDF page 26).

The order in XS II differs: the 1983 standard begins with the
release of CDSB* **and** HOLD*; the remaining disable signals follow. The
draft releases CDSB* first, the remaining disable signals and HOLD* at the end.
Decision: We follow the published 1983 standard. This matches the
description in the Eilers wiki (XFERI/XFERII: on return, first XFERII*, then
HOLD*, last XFERI*). The adaptations to the front panel CP-A Rev 4 and the own
bus master are in section 8.4.

Abbreviations: ADSB* = Address Disable, SDSB* = Status Disable, DODSB* = Data Out
Disable, CDSB* = Control Output Disable (all active low); pDBIN = read strobe of the
master; pSTVAL* = status valid; pSYNC = start of a bus cycle; pWR* = write strobe;
pHLDA = hold acknowledge of the CPU; XS I and XS II = handover states one and two;
DI = data to the CPU (Data In); φ = system clock `PHI`.

### 8.2 Component values

| Quantity | Value | Source |
|---|---|---|
| 8080A data setup time to φ2 during DBIN | 150 ns | Intel 8080A, column 8080A |
| 8080A bus high-impedance after HOLD | up to 120 ns | Intel 8080A, column 8080A |
| 74LVC245A propagation delay `tpd`, 3.3 V | at most 6.3 ns | Datasheet (statement by Stefan) |
| 74LVC245A disable time, 3.3 V, 85 °C | at most 7.5 ns | TI SN74LVC245A |
| 74ACT245 enable `tPZH`, 5 V, 85 °C | 11 ns (ACT table) | onsemi 74ACT245 |
| 74ACT245 disable `tPHZ`, 5 V, 85 °C | 11 ns (ACT table) | onsemi 74ACT245 |
| Artix-7 `-1`: CLK to OQ / to TQ | 0.48 ns / 0.56 ns | DS181 v1.22, Table 24 “OSERDES Switching Characteristic” (confirmed by Stefan) |
| Artix-7 `-1`: output buffer `LVCMOS33`, slew rate fast, 12 mA (`TIOOP`) | 2.93 ns | DS181 v1.22, Table 17 |
| Artix-7 `-1`: output buffer `LVCMOS33`, slow, 8 mA | 3.90 ns | DS181 v1.22, Table 17 |
| Artix-7 `-1`, XC7A15T: clock input to output pin (`TICKOF`, standard `SSTL15` fast) | 6.61 ns | DS181 v1.22, Tables 39 and 40 |
| Artix-7: `TIOOP` for `SSTL15` fast | 1.45 ns | DS181 v1.22, Table 17 |

Deviation from the statement of 10 December 2026 (confirmed by Stefan as a mix-up of the table): Stefan named for the 74ACT245 `tPZH` = 9 ns
and `tPHZ` = 10 ns. In the same datasheet these values are in the table for type
**AC**. In the table for type **ACT** (5 V, −40 to 85 °C) they are 11 ns
and 11 ns. The device is the ACT type because its input accepts the 3.3 V levels of the FPGA.
Calculation uses the ACT values. With 9 ns the results below would be
2 ns better.

The Artix-7 values 0.48 ns and 0.56 ns belong to the output serializer (OSERDES) and
apply only to its register. The output buffer and the clock tree are not
included. For the path from the FPGA clock input to the pin, `TICKOF` from
Tables 39 and 40 applies (6.61 ns, measured with `SSTL15`), corrected by the difference of the
output buffers: 6.61 + (2.93 − 1.45) = **8.09 ns** for `LVCMOS33`, fast, 12 mA.
With the slow edge (8 mA) it would be 9.06 ns. The datasheet is version 1.22
(Farnell copy). A newer version may differ and must be cross-checked.

### 8.3 Findings

Status as of 21 December 2026. The hardware checks that are still open are steps in [commissioning.md](commissioning.md).

1. **Disable order.** Closed. `s100_client_bus_control.vhdl` asserts ADSB*, SDSB*, and DODSB* first, waits 250 ns, then asserts CDSB* on the rising edge of PHI. The give-back follows the 1983 order. Finding 7 recorded the same correction; this item had been left at the older text.

2. **Slave read via the state machine is too slow.** Closed in the FPGA. `ls_di_tx_oe_n` follows the raw `pDBIN` pin. Vivado 2022.2, build with DMA, 21 December 2026: pad to pad `f_pdbin` to `ls_di_tx_oe_n` is 9.633 ns against the 12 ns constraint. The chain 6.3 ns + 9.633 ns + 11 ns is about 27 ns, against 70 ns.

3. **Interval pHLDA to DSB.** Closed in the controller. `C_HLDA_WAIT` is 4 clocks, 40 ns, after the synchronized pHLDA.

4. **Hold time.** Closed. The cycle generator keeps address, status, and data for 100 ns after T3 (`C_HOLD`). `pWR*` rises 30 ns before the end of T3, so the hold after `pWR*` is about 130 ns. The controller then keeps the drivers for another 100 ns (`C_STROBE_HOLD`), including on reset.

5. **Vivado encoding.** Read from the synthesis log. A Vivado 2022.2 synthesis-only client run on commit `53efd41`, with `ENABLE_SIO2=true`, `ADP_FORCE_ENABLE=true`, and `DMA_CTRL_EN=true`, exited 0. `client_vivado.log` records these FSM (Finite State Machine) encodings: `own_reg` in `s100_client_bus_control` one-hot, `state_reg` in `s100_client_dma_cycle` one-hot, `ui_state_reg` in `s100_client_main` one-hot, `rx_state_reg` and `tx_state_reg` in `usart8251` sequential, and `gen_dma_ctrl.dma_sm_reg` in `s100_client_main` sequential. `prof` is requested as `one_hot` in the VHDL (VHSIC Hardware Description Language; VHSIC = Very High Speed Integrated Circuit) source, but Vivado did not infer or encode `prof` as an FSM, so that attribute is unconfirmed.

6. **Output buffer of the FPGA.** Partly closed. `SLEW FAST` and `DRIVE 12` are set on `f_psync_o`, `f_pdbin_o`, `f_pwr_n_o`, `ls_di_tx_oe_n`, and `ls_ctl_tx_oe_n`. The other translator enables and the address and data pads still use the Vivado default. Crosstalk at the translators is a hardware check.

7. **The controller does not meet the rules from section 8.4.** Closed with `s100_client_bus_control.vhdl`, see 8.5.

### 8.4 Compatibility with the front panel CP-A Rev 4 and the own bus master

I read “TP-A Rev 4” as the IMSAI front panel CP-A Rev 4 (control panel; in the repository
`imsai_cp-a/`). Sources: netlist of schematic `imsai_cp-a/imsai_cp-a.kicad_sch`
(exported with `kicad-cli`), `s100-bus-master/MANUAL.md`, and
`s100-bus-master-fpga/s100_master.vhdl` (bus master, counterpart for our card).

**What the counterpart actually does**

1. The CP-A has no connection to ADSB*, SDSB*, DODSB*, or CDSB*. In the schematic there
   are no nets for this. It sees only levels on pSYNC, pDBIN, pWR*, sOUT, sINP, DO5,
   PHI2, POC*, and addresses A8 to A15.
2. **The CP-A generates MWRT (Memory Write) itself.** From the
   netlist: gate U25 forms `WR_OR_DEP = pWR* active OR DEPOSIT` and
   `MWRT = WR_OR_DEP AND NOT sOUT`. The repository schematic names U25 as a 7400.
   The fitted CP-A has U25 marked 74LS00, read on 21 December 2026. Driver U24
   (8T97) has its enable permanently at ground. The chain has four stages. Consequences:
   - Every low pulse on pWR*, including a glitch during a bus change, writes to
     memory as long as sOUT is low.
   - MWRT ends after the propagation delay of those four stages. With the fitted
     U25 = 74LS00 and U24 = N8T97, the datasheet maximum at 25 °C is 58 ns
     (`sim/docs/timing-sources.md`, section 5.2, variant B). The schematic 7400
     case is 65 ns. The hold time of address and data after pWR* must cover this
     delay plus the hold time of the memory card.
3. The STOP switch waits for pSYNC high and DO5 high (instruction-fetch cycle) and then
   pulls XRDY low. DO5 is bit M1 in the 8080 status word.
4. The bus master (`s100_master.vhdl`):
   - It accepts HOLD* in `ST_IDLE` and at the rising PHI edge that ends T3, and sets
     pHLDA on that edge. It does not accept HOLD* in T1, T2, or a wait state.
     If the CP-A holds it via XRDY in a wait state, HOLD* is not served until RUN
     is pressed and that cycle has finished. That matches the 8080, which recognises
     HOLD in T2 or TW only when READY is active, and IEEE 696-1983 section 2.3.3.6,
     which enters the hold state after BS3. The master testbench checks this.
   - pHLDA turns the data-output driver off. Address, status, and strobes share
     one enable, so that enable stays on after pHLDA until ADSB*, SDSB*, or CDSB*
     falls. Both masters then drive the idle control lines together for IEEE 696
     tOV. The client asserts those disable lines only after the 250 ns overlap,
     because an earlier ADSB* would release pSYNC through the shared enable.
     DODSB* low turns `do_enable` off. The strobes are not separately switchable
     (`LS_BUS_OE*`, MANUAL.md lines 289 to 291).
   - pHLDA, PHI, CLOCK, PWAIT, and PINTE remain driven.
   - As soon as it sees HOLD* high (two flip-flops, then rising PHI edge), it takes
     pHLDA back and drives again, provided no disable line is low.
5. The IMSAI assignment differs from the standard (MANUAL.md, table “The lines an IMSAI
   uses differently”): pin 25 is Φ1, not pSTVAL*. MWRT (pin 68) comes from the CP-A. The
   pins 20, 21, 53, 70, and 71 are driven by the CP-A.

**Rules for this card**

A. **The client does not drive MWRT, including during DMA.** On this IMSAI the
   CP-A is the one generator of MWRT. IEEE 696-1983 section 2.2.9.5 requires that
   MWRT is generated at only one point, from the bus signals pWR* and sOUT.
   During DMA the client drives pWR* and holds sOUT low; the CP-A still forms
   MWRT from those bus levels. A second driver on pin 68 would fight U24.
   The client schematic matches this: `U11` is a 74LVC245A strapped to receive,
   `f_mwrt` is an input, and there is no transmit path to pin 68. Also never
   driven: pHLDA, pin 25, and pins 20, 21, 53, 70, 71.

B. **Write in DMA:** The card drives pWR* and holds sOUT low. The
   memory-write pulse is formed by the CP-A. The fitted CP-A has `U25` = 74LS00.
   The hold-critical delay from `pWR*` rising to MWRT falling is at most 58 ns
   at 25 °C, with `U24` = N8T97. The client hold of about 130 ns after `pWR*`
   covers that delay. The 100 ns IEEE minimum remains the lower bound.

C. **Status word:** In the DMA cycle the card places the same 8080 status word
   on DO0 to DO7 during pSYNC as the master (table in MANUAL.md). Bit DO5 (M1) remains
   0. Otherwise the STOP switch of the CP-A holds the DMA cycle. The status lines
   sM1 (pin 44), sHLTA (pin 48), sINTA (pin 96), and sSTACK (pin 98) are driven low by the card in
   DMA (section 5). Without a driver, the motherboard terminator pulls them during the
   handover to about 2.7 V, which is “true”. The lamp and analyser check is
   commissioning step 5. It has not been run on hardware.

D. **XS I (takeover):** The master keeps the shared address, status, and strobe
   enable on after pHLDA. It drops that enable when ADSB*, SDSB*, or CDSB* falls.
   DO still releases on pHLDA. The client drives the idle control lines while the
   master still drives them, for the IEEE 696 Table 9 tOV minimum. The card
   enables the control lines from pHLDA with preset idle levels (pSYNC low,
   pDBIN low, pWR* high). The oscilloscope measurement is commissioning step 6.
   It has not been run.

E. **XS I and XS II, order (confirmed, implemented this way in VHDL):**
   XS I: HOLD* low. After pHLDA the client drives the control lines. The master
   keeps its shared address, status, and strobe enable on. After the 250 ns
   overlap and the next rising PHI edge, ADSB*, SDSB*, DODSB*, and CDSB* go low
   together. The client then waits 8 clocks before it enables the address, status,
   and DO drivers, so the master disable on the HOLD_WC corner finishes first.
   XS II:
   1. Strobe end, then 100 ns hold time (`C_STROBE_HOLD`, also on reset).
   2. Switch off own address, status, and DO drivers and wait 30 ns. The master
      drives again at the earliest about 30 ns (estimate) after HOLD* high.
   3. Release HOLD* and CDSB* together (start of XS II according to the 1983 standard).
   4. Wait until pHLDA is low (at most 450 ns). ADSB*, SDSB*, and DODSB* remain
      low until then. They keep the master off the bus.
   5. Release ADSB*, SDSB*, and DODSB*. Drive own control lines for another 270 ns after
      pHLDA low (`C_CTL_HOLD` = 27 clocks), then switch off (end of XS II). IEEE 696
      Table 9 tOV is a minimum overlap of 200 ns at 2 MHz. The extra 70 ns covers
      the pad and synchronizer delay, so the measured bus overlap stays at least
      200 ns. In that overlap both sides drive the idle levels (pSYNC low, pDBIN
      low, pWR* high) at the same time. The IMSAI master starts the next cycle on
      the following PHI edge, 500 ns after pHLDA falls, so the hold ends before
      that cycle.
   This sequence meets the 1983 standard, the wiki, and the master. It avoids both
   sides driving address or status.

F. **HOLD* without a reply:** The correct IMSAI behaviour is that the processor
   finishes the current cycle and only then grants the bus. While STOP holds XRDY
   low, the cycle stays in a wait state and pHLDA stays low. The client keeps
   HOLD* asserted for as long as its DMA request stays asserted; the 100 µs limit
   `C_TIMEOUT` starts only after that request is withdrawn. Releasing HOLD* before
   a late grant would leave pSYNC and pDBIN floating. The master is not changed
   for the STOP case. The 8080 also recognises HOLD in the HALT state.
   `s100_master.vhdl` grants HOLD* after the halt cycle, and returns to HALT
   when HOLD* is released if the halt cycle has already run. If halt rises
   while the bus is held, the halt cycle runs after HOLD* is released.
   The master testbench checks both orders. The present demo never executes HLT.

G. **Reset in the cycle:** This is a required behaviour, and the finding is that
   an early switch-off would write memory. A reset during the write pulse switches
   the drivers off only after the strobe end and the hold time (`O_X2_HOLD`).
   Otherwise address or data could change while `pWR*` is still low, and the CP-A
   would form MWRT from that pulse. The controller and the bus-control test follow
   this rule.

### 8.5 Implementation status and evidence

Files in `s100-bus-client-fpga/`: `s100_client_bus_control.vhdl` (handover),
`s100_client_dma_cycle.vhdl` (cycle: status word 82h read, 00h write, sMEMR,
sWO*, sOUT, and sINP low, M1 = 0), `s100_client_bus_interface.vhdl` (pin level),
`tb_s100_client_dma.vhdl` (testbench with a model of the master, of the CP-A gate
for MWRT, of a memory card, and of the level shifters), `simulate_bus_control.sh`.
The test runs with pHLDA 0, 200, and 400 ns after the PHI edge and with resets at
65 instants in XS I and XS II. 16 mutants (deliberately inserted faults) are
all detected. Re-run on 21 December 2026: all three grant delays printed
"Test passed".

Not demonstrated on hardware:
- The gap from D on the installed master (commissioning step 6).
- Status lamps and status pins during DMA (commissioning step 5).

The Vivado synthesis log of commit `53efd41` records the FSM encodings named in finding 5. `prof` was not inferred as an FSM, so its `one_hot` attribute is unconfirmed.

The Vivado run of 21 December 2026 measured the pad paths named in finding 2.
The CP-A delay used for the hold time is the 74LS00 maximum of 58 ns from
`sim/docs/timing-sources.md`, not a measurement on the fitted panel. U25 on that
panel is marked 74LS00.

Abbreviations: A/S/DO = address, status, and data output (Data Out); DMA = Direct Memory
Access (memory access without the processor); NAND = AND gate with inverted output;
OSERDES = output serializer in the FPGA; XDC = file with pin and level assignment for
Vivado; STOP, RUN = switches on the CP-A; XRDY = wait signal of the front panel (pin 3).

**Open check points for Stefan**

1. Done: There is still no memory card. The status word on DO is needed for the CP-A
   (M1 = 0) and remains (C).
2. Hardware, not yet run: commissioning steps 5 and 6 (status lines during DMA,
   and the oscilloscope measurement of the take-over gap).
3. Done: the fitted CP-A has `U25` marked 74LS00. The hold time uses that part,
   maximum 58 ns at 25 °C with `U24` = N8T97. The delay itself is still a
   datasheet calculation, not a measurement.
4. The expansion connector now has only 16 instead of 21 pins (section 4).
5. Done: the master accepts HOLD* in HALT. See 8.4 F.

## 9. Pin assignment after the pin swap (current)

The tables in sections 3 and 4 name the same pin numbers in short form. The following table is the complete assignment. It corresponds to file `s100-bus-client-fpga/te0725_s100_client_rev2.xdc` (constraint file of the FPGA, XDC) and schematic `s100-bus-client/fpga.kicad_sch`. The reassignment ensures that the signals that belong to one level shifter lie on pin positions of the pin header that are as close as possible to that level shifter. `F_PHI`, `F_CLOCK`, and `F_PINTE` keep the clock-capable pins of the master assignment (`MRCC`, Multi-Region Clock Capable, and `SRCC`, Single-Region Clock Capable). The check against `SCH-TE0725-04-21C-1-A.pdf` is in section 2.

Note: `Ball` is the designation of the connection point on the FPGA. `B34` and `B35` are the banks of the FPGA. Both operate at 3.3 V. A note `MRCC` or `SRCC` marks a clock-capable pin.

| FPGA port (XDC) | Net in the schematic | Pin header | Ball | Bank pin | Note |
|---|---|---|---|---|---|
| `f_sinta` | `F_sINTA` | `J3-3` | `T8` | `B34_L24_N` | sINTA |
| `f_sout` | `F_sOUT` | `J3-4` | `R8` | `B34_L24_P` | sOUT |
| `f_d[0]` | `F_D0` | `J3-7` | `V9` | `B34_L21_N` |  |
| `f_d[1]` | `F_D1` | `J3-8` | `U9` | `B34_L21_P` |  |
| `f_d[3]` | `F_D3` | `J3-9` | `N6` | `B34_L18_N` |  |
| `f_d[5]` | `F_D5` | `J3-10` | `M6` | `B34_L18_P` |  |
| `f_d[6]` | `F_D6` | `J3-11` | `U6` | `B34_L22_N` |  |
| `f_d[7]` | `F_D7` | `J3-12` | `U7` | `B34_L22_P` |  |
| `f_a[8]` | `F_A8` | `J3-13` | `V6` | `B34_L20_N` |  |
| `f_a[9]` | `F_A9` | `J3-14` | `V7` | `B34_L20_P` |  |
| `f_a[10]` | `F_A10` | `J3-15` | `T6` | `B34_L23_N` |  |
| `f_a[11]` | `F_A11` | `J3-16` | `R7` | `B34_L23_P` |  |
| `f_a[12]` | `F_A12` | `J3-17` | `V4` | `B34_L10_N` |  |
| `f_a[13]` | `F_A13` | `J3-18` | `V5` | `B34_L10_P` |  |
| `f_a[14]` | `F_A14` | `J3-19` | `R6` | `B34_L19_P` |  |
| `f_a[15]` | `F_A15` | `J3-20` | `R5` | `B34_L19_N` |  |
| `f_a[0]` | `F_A0` | `J3-21` | `U4` | `B34_L8_P` |  |
| `f_a[1]` | `F_A1` | `J3-22` | `U3` | `B34_L8_N` |  |
| `f_a[2]` | `F_A2` | `J3-23` | `V2` | `B34_L9_N` |  |
| `f_a[3]` | `F_A3` | `J3-24` | `U2` | `B34_L9_P` |  |
| `f_a[5]` | `F_A5` | `J3-25` | `V1` | `B34_L7_N` |  |
| `f_a[6]` | `F_A6` | `J3-26` | `U1` | `B34_L7_P` |  |
| `f_a[7]` | `F_A7` | `J3-27` | `N5` | `B34_L13_P` | MRCC |
| `f_psync` | `F_pSYNC` | `J3-28` | `P5` | `B34_L13_N` | MRCC, pSYNC |
| `f_phi` | `None` | `J3-29` | `T5` | `B34_L12_P` | MRCC, Phase II clock (PIC-8 timer) |
| `ls_ctl_tx_oe_n` | `LS_CTL_TX_OE*` | `J3-30` | `T4` | `B34_L12_N` | MRCC |
| `f_pdbin` | `F_pDBIN` | `J3-31` | `T3` | `B34_L11_N` | SRCC, pDBIN |
| `f_clock` | `None` | `J3-32` | `R3` | `B34_L11_P` | SRCC, CLOCK 2 MHz |
| `f_pinte` | `None` | `J3-33` | `P4` | `B34_L14_P` | SRCC, PINTE |
| `f_pwr_n` | `F_pWR*` | `J3-34` | `P3` | `B34_L14_N` | SRCC, pWR* |
| `f_phlda` | `F_pHLDA` | `J3-35` | `N4` | `B34_L16_N` | pHLDA (DMA grant) |
| `f_pwr_n_o` | `F_pWR_O*` | `J3-36` | `M4` | `B34_L16_P,` |  |
| `f_mwrt` | `F_MWRT` | `J3-37` | `T1` | `B34_L17_N,` | MWRT, input only (the CP-A creates MWRT) |
| `f_vi_n[4]` | `F_VI4*` | `J3-38` | `R1` | `B34_L17_P` |  |
| `f_vi_n[5]` | `F_VI5*` | `J3-39` | `R2` | `B34_L15_N,` |  |
| `f_vi_n[7]` | `F_VI7*` | `J3-40` | `P2` | `B34_L15_P,` |  |
| `f_vi_n[3]` | `F_VI3*` | `J3-41` | `N1` | `B34_L3_N,` |  |
| `f_vi_n[6]` | `F_VI6*` | `J3-42` | `N2` | `B34_L3_P` |  |
| `f_vi_n[2]` | `F_VI2*` | `J3-43` | `M1` | `B34_L1_N,` |  |
| `f_phantom_n` | `F_PHANTOM*` | `J3-44` | `L1` | `B34_L1_P,` | PHANTOM* |
| `f_vi_n[1]` | `F_VI1*` | `J3-47` | `M3` | `B34_L4_P` |  |
| `f_vi_n[0]` | `F_VI0*` | `J3-48` | `M2` | `B34_L4_N` |  |
| `exp[2]` | `EXP2` | `J4-3` | `K1` | `B35_L23_N` |  |
| `exp[0]` | `EXP0` | `J4-4` | `K2` | `B35_L23_P` |  |
| `exp[5]` | `EXP5` | `J4-7` | `G2` | `B35_L15_N` |  |
| `exp[1]` | `EXP1` | `J4-8` | `H2` | `B35_L15_P` |  |
| `exp[6]` | `EXP6` | `J4-9` | `F3` | `B35_L13_N` | MRCC |
| `exp[3]` | `EXP3` | `J4-10` | `F4` | `B35_L13_P` | MRCC |
| `exp[7]` | `EXP7` | `J4-11` | `D3` | `B35_L12_N` | MRCC |
| `exp[4]` | `EXP4` | `J4-12` | `E3` | `B35_L12_P` | MRCC |
| `exp[8]` | `EXP8` | `J4-13` | `J3` | `B35_L22_P,` |  |
| `f_rdy` | `F_RDY` | `J4-14` | `J2` | `B35_L22_N,` | RDY |
| `exp[9]` | `EXP9` | `J4-15` | `G1` | `B35_L17_N,` |  |
| `f_xrdy` | `F_XRDY` | `J4-16` | `H1` | `B35_L17_P` | XRDY |
| `exp[10]` | `EXP10` | `J4-17` | `E1` | `B35_L18_N,` |  |
| `f_int_n` | `F_INT*` | `J4-18` | `F1` | `B35_L18_P,` | INT* |
| `exp[11]` | `EXP11` | `J4-19` | `D2` | `B35_L14_N` | SRCC |
| `f_hold_n` | `F_HOLD*` | `J4-20` | `E2` | `B35_L14_P` | SRCC HOLD* |
| `exp[12]` | `EXP12` | `J4-21` | `C2` | `B35_L16_P` |  |
| `f_reset_n` | `F_RESET*` | `J4-22` | `C1` | `B35_L16_N` | RESET* |
| `exp[13]` | `EXP13` | `J4-23` | `A1` | `B35_L9_N` |  |
| `f_slave_clr_n` | `F_SLAVE_CLR*` | `J4-24` | `B1` | `B35_L9_P` | SLAVE_CLR* |
| `exp[14]` | `EXP14` | `J4-25` | `B3` | `B35_L10_P` |  |
| `f_poc_n` | `F_POC*` | `J4-26` | `B2` | `B35_L10_N` | POC* |
| `exp[15]` | `EXP15` | `J4-27` | `A3` | `B35_L8_N` |  |
| `f_psync_o` | `F_pSYNC_O` | `J4-28` | `A4` | `B35_L8_P` |  |
| `f_dsb_drv` | `F_DSB_DRV` | `J4-29` | `D4` | `B35_L11_N` | SRCC |
| `f_pdbin_o` | `F_pDBIN_O` | `J4-30` | `D5` | `B35_L11_P` | SRCC |
| `f_cdsb_drv` | `F_CDSB_DRV` | `J4-31` | `A5` | `B35_L3_N` |  |
| `f_a[4]` | `F_A4` | `J4-32` | `A6` | `B35_L3_P` |  |
| `ls_bus_rx_oe_n` | `LS_BUS_RX_OE*` | `J4-33` | `B6` | `B35_L2_N` |  |
| `ls_do_rx_oe_n` | `LS_DO_RX_OE*` | `J4-34` | `B7` | `B35_L2_P` |  |
| `ls_dma_tx_oe_n` | `LS_DMA_TX_OE*` | `J4-35` | `B4` | `B35_L7_N` |  |
| `ls_do_tx_oe_n` | `LS_DO_TX_OE*` | `J4-36` | `C4` | `B35_L7_P` | module `R28` to `nRST` is not fitted |
| `ls_di_rx_oe_n` | `LS_DI_RX_OE*` | `J4-37` | `C5` | `B35_L1_N,` |  |
| `f_d[4]` | `F_D4` | `J4-38` | `C6` | `B35_L1_P,` |  |
| `ls_di_tx_oe_n` | `LS_DI_TX_OE*` | `J4-39` | `E5` | `B35_L5_N,` |  |
| `f_d[2]` | `F_D2` | `J4-40` | `E6` | `B35_L5_P,` |  |
| `f_swo_n` | `F_sWO*` | `J4-41` | `D7` | `B35_L6_N` | sWO* |
| `f_smemr` | `F_sMEMR` | `J4-42` | `E7` | `B35_L6_P` | sMEMR |
| `ui_sck` | `UI_SCK` | `J4-43` | `G6` | `B35_L19_P` |  |
| `f_sinp` | `F_sINP` | `J4-44` | `F6` | `B35_L19_N` | sINP |
| `ui_mosi` | `UI_MOSI` | `J4-47` | `C7` | `B35_L4_N` |  |
| `ui_latch` | `UI_LATCH` | `J4-48` | `D8` | `B35_L4_P` |  |
