# Serial adapter: part candidates and netlist table

> **Status Rev. 1 (21.12.2026):** sections 2 and 3 are taken from the generated bill of materials and netlist of the schematic (`tools/gen_bom_doc.py`) and match the schematic. The fitted host connection is the DB9 `J4` with MAX3232 `U4`. `R40`, `R44`, and `R45` are DNP (do not populate). Section 1 is a historical comparison of TTL modules for `J2`. It is not the purchase list for the fitted board. Deviations from the first specification: README, section 6.3.

Part of the specification, overview in [README.md](README.md), pin profile in [pin-profile.md](pin-profile.md).

Status: Rev. 1. **Section 1 contains properties from memory**, unless "checked" is stated explicitly; the parts of the schematic (section 2) are checked against primary documents, see [datasheet-verification.md](datasheet-verification.md): PRTR5V0U2X, SN74LVC245A, MAX3232, 24LC02B, FTDI TTL-232R and FT232R, CP2102N.

Abbreviations: **USB** = Universal Serial Bus; **VBUS** = 5 V supply line of the USB cable; **TTL** = Transistor-Transistor Logic (here: 3.3 V levels for serial data, without RS-232 voltages); **RS-232** = serial standard with +/-3 to +/-15 V; **DB9** = 9-pin D-sub connector; **ESD** = Electrostatic Discharge; **THT** = Through-Hole Technology; **SMD** = Surface Mounted Device; **DNP** = Do Not Populate; **FTDI** = Future Technology Devices International (manufacturer of the FT232 chips, here also the name of the 6-pin cable connector); **VCP** = Virtual COM Port (driver); **VCCIO** = supply of the I/O levels of a chip; **PTC** = Positive Temperature Coefficient (resettable fuse); **NC** = not connected.

## 1. USB-UART module: historical comparison, not the fitted host path

The fitted host path is the DB9 in README section 3.4. Buy a USB-RS-232 adapter with real RS-232 levels and a male DB9 plug, or use a straight cable to a PC with a DB9. Do not buy a TTL module for the fitted board. `J2` stays on the adapter, but `R40`, `R44`, and `R45` stay open, so a module on `J2` does not drive the FPGA receive inputs.

The table below is retained only as a record of the earlier TTL comparison. It assumes a module on `J2` and receive links that are now DNP.

| Candidate | Chip | I/O levels | max. baud rate (datasheet, memory) | Backfeed/voltage risk | Driver (Mac, memory) | Note |
|---|---|---|---|---|---|---|
| FTDI-pinout module "FT232RL", 3.3 V | FT232RL | 3.3 V or 5 V by solder bridge (VCCIO) | 3 Mbaud | The bridge often sits on **5 V**: then TXD delivers 5 V. Before use, check the bridge for 3.3 V (multimeter). Pin 3 (VCC) is an **output** (5 V VBUS or 3.3 V). | VCP included in macOS (unverified) | Counterfeit chips known (in 2014 a Windows driver damaged counterfeits, later mitigated). Buy only from a reputable dealer. Unique serial number in the chip: stable device name. |
| FTDI-pinout module "FT231X" | FT231X | 3.3 V (VCCIO separate) | 3 Mbaud | as above, smaller form factor | as above | Somewhat more expensive, good value for money from checked sources. |
| CP2102N module with 6-pin FTDI strip | CP2102N | 3.3 V (internal 3.3 V regulator, `VIO` separate) | 3 Mbaud | Pinout of the modules is **not uniform** (some have `RTS` instead of `DTR`, some a different pin order). Check the pinout before purchase. | Driver needed or now included (**unverified**) | Good for 115200 to 1 Mbaud. Serial number present. |
| CH340C/CH340G module | CH340 | often 5 V (3.3/5 V switch often wired wrongly) | 2 Mbaud (CH340C datasheet), in practice 115200 without trouble | **High risk:** many modules drive 5 V on TXD even when VCC is labelled 3.3 V. Protected by protection stage B (5 V-tolerant buffers), but do not connect without measurement. | Drivers historically problematic on macOS (**unverified**) | Very cheap, no serial number: device name changes with the USB port. |
| FT232H breakout | FT232H | 3.3 V (VCCIO) | up to 12 Mbaud in UART mode | Own pin strip (not FTDI 6-pin). | as FTDI | **Not** intended as a plug-in module. Interesting later for SPI/I2C measurements (MPSSE). |
| FTDI cable TTL-232R-3V3 (cable instead of module) | FT232R in the plug | 3.3 V levels, **but VCC wire carries 5 V (VBUS)** | 3 Mbaud | VCC wire (red) on the 3.3 V cable is still 5 V: **never** connect to `+5V`/`+3.3V` of the adapter | as FTDI | Pin order like `J2` (FTDI datasheet FT_000054, Figure 4.1), but the cable ends in a **socket**: does **not** fit directly into socket strip `J2`, intermediate piece pin header 1x6 needed. Pin 6 = RTS#, then `R45` instead of `R44`. |
| PL2303 modules | PL2303 | non-uniform | - | - | Counterfeits and driver problems widespread | **Not recommended.** |

The earlier recommendation to buy an FT232RL, FT231X, or CP2102N module does not apply to the fitted board. The host connection is a USB-RS-232 adapter with real RS-232 levels. The 74LVC245A inputs tolerate 5.5 V according to TI datasheet SCAS218Y, checked in [datasheet-verification.md](datasheet-verification.md). That tolerance does not make a TTL module the host connection. With `R40` and `R44` open, a module on `J2` does not drive `RXD1` or `DSR1_N`.

<!-- generated:begin -->

## 2. Bill of materials (generated from `output/s100-j5-serial-adapter-bom.csv`)

The schematic is authoritative. The Candidate column names the type and package; datasheet checks are in [datasheet-verification.md](datasheet-verification.md). All resistors and capacitors are 0805 (except `C1`). Manufacturer part numbers (MPN) and availability are **not checked**.

| Reference | Value | Footprint | Quantity | Population | Candidate / note |
|---|---|---|---|---|---|
| C1 | 10u/10V | `Capacitor_THT:CP_Radial_D5.0mm_P2.00mm` | 1 | fitted | Radial electrolytic 10 uF / 10 V, 5 mm diameter (bulk, limit inrush on plug-in) |
| C2, C3, C4, C5, C6, C7, C8, C9, C10 | 100n | `Capacitor_SMD:C_0805_2012Metric` | 9 | fitted | Ceramic capacitor 0805, X7R, 16 V |
| D1 | 1N5819 | `Diode_THT:D_DO-41_SOD81_P7.62mm_Horizontal` | 1 | fitted | 1N5819 (DO-41) or any 1 A Schottky |
| D2 | LED green | `LED_THT:LED_D3.0mm` | 1 | fitted | LED 3 mm green, low current |
| D3 | LED yellow | `LED_THT:LED_D3.0mm` | 1 | fitted | LED 3 mm yellow, low current |
| D4 | LED red | `LED_THT:LED_D3.0mm` | 1 | fitted | LED 3 mm red, low current |
| D5, D6 | PRTR5V0U2X | `Package_TO_SOT_SMD:SOT-143` | 2 | fitted | PRTR5V0U2X (Nexperia, SOT143B; pin 1 GND, 2 I/O1, 3 I/O2, 4 VCC) - datasheet of 1 April 2023 checked, VCC pin left open on purpose |
| D7, D8 | PRTR5V0U2X | `Package_TO_SOT_SMD:SOT-143` | 2 | DNP (do not populate) | PRTR5V0U2X (Nexperia, SOT143B; pin 1 GND, 2 I/O1, 3 I/O2, 4 VCC) - datasheet of 1 April 2023 checked, VCC pin left open on purpose - not fitted |
| H1, H2, H3, H4 | M3 | `MountingHole:MountingHole_3.2mm_M3` | 4 | fitted | M3 screw / spacer |
| J1 | TO CLIENT J5 (IDC 2x20) | `Connector_IDC:IDC-Header_2x20_P2.54mm_Vertical` | 1 | fitted | Box header 2x20, 2.54 mm, vertical, with polarising notch (any maker) |
| J2 | USB-UART MODULE (FTDI 6-pin) | `Connector_PinSocket_2.54mm:PinSocket_1x06_P2.54mm_Vertical` | 1 | fitted | Socket strip 1x6, 2.54 mm, THT, vertical |
| J3 | CH2 UART (DNP) | `Connector_PinSocket_2.54mm:PinSocket_1x06_P2.54mm_Vertical` | 1 | DNP (do not populate) | Socket strip 1x6, 2.54 mm, THT (channel 2 option, not fitted) |
| J4 | DB9 FEMALE (RS-232 DCE) | `s100-j5:DSUB-9_Female_Horizontal_P2.77x2.84mm_EdgePinOffset4.94mm_Housed_MountingHolesOffset7.48mm` | 1 | fitted | D-Sub 9 female socket, right angle, housed, with M3 mounting holes |
| JP1 | VCC_HOST | `Connector_PinHeader_2.54mm:PinHeader_1x02_P2.54mm_Vertical` | 1 | fitted | Pin header 1x2 + jumper shunt (not fitted by default) |
| JP2 | WP | `Connector_PinHeader_2.54mm:PinHeader_1x02_P2.54mm_Vertical` | 1 | fitted | Pin header 1x2 + jumper shunt (not fitted by default) |
| R1, R2, R3, R4, R5, R6, R7, R8, R9, R27 | 220 | `Resistor_SMD:R_0805_2012Metric` | 10 | fitted | Chip resistor 0805, 1 %, thick film |
| R10, R11 | 1k | `Resistor_SMD:R_0805_2012Metric` | 2 | fitted | Chip resistor 0805, 1 %, thick film |
| R12, R13, R20, R21, R22 | 330 | `Resistor_SMD:R_0805_2012Metric` | 5 | fitted | Chip resistor 0805, 1 %, thick film |
| R14, R15, R16, R17, R18, R19, R30, R31, R32, R38, R39, R46, R47, R53 | 10k | `Resistor_SMD:R_0805_2012Metric` | 14 | fitted | Chip resistor 0805, 1 %, thick film |
| R23, R24 | 4k7 | `Resistor_SMD:R_0805_2012Metric` | 2 | fitted | Chip resistor 0805, 1 %, thick film |
| R25, R26 | 100 | `Resistor_SMD:R_0805_2012Metric` | 2 | fitted | Chip resistor 0805, 1 %, thick film |
| R33, R34, R35, R36, R37 | 47k | `Resistor_SMD:R_0805_2012Metric` | 5 | fitted | Chip resistor 0805, 1 %, thick film |
| R40, R44, R45 | 0R | `Resistor_SMD:R_0805_2012Metric` | 3 | DNP (do not populate) | Chip resistor 0805, 1 %, thick film |
| R42, R43 | 0R | `Resistor_SMD:R_0805_2012Metric` | 2 | fitted | Chip resistor 0805, 1 %, thick film |
| R48, R49 | 1k | `Resistor_SMD:R_0805_2012Metric` | 2 | DNP (do not populate) | Chip resistor 0805, 1 %, thick film |
| R50, R51 | 330 | `Resistor_SMD:R_0805_2012Metric` | 2 | DNP (do not populate) | Chip resistor 0805, 1 %, thick film |
| TP1 | TP 0V | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | fitted | Test pad / hook |
| TP2 | TP +3V3_J5 | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | fitted | Test pad / hook |
| TP3 | TP TXD1 | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | fitted | Test pad / hook |
| TP4 | TP RXD1 | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | fitted | Test pad / hook |
| TP5 | TP SCL | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | fitted | Test pad / hook |
| TP6 | TP SDA | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | fitted | Test pad / hook |
| TP7 | TP BUF_OE* | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | fitted | Test pad / hook |
| U1, U2 | 74LVC245A | `Package_SO:SOIC-20W_7.5x12.8mm_P1.27mm` | 2 | fitted | SN74LVC245ADWR (TI, SOIC-20W) - datasheet checked; other makers 74LVC245A |
| U3 | 24LC02B | `Package_DIP:DIP-8_W7.62mm` | 1 | fitted | 24LC02B-I/P (Microchip, DIP-8) - datasheet checked; DIP availability not checked |
| U4 | MAX3232 | `Package_SO:SOIC-16_3.9x9.9mm_P1.27mm` | 1 | fitted | MAX3232 (TI MAX3232DR, SOIC-16) - datasheet checked |

## 3. Netlist (generated from `output/s100-j5-serial-adapter.net`)

Unconnected pins (one pin each, marked unconnected) are omitted. Names: ground is `0V`, active-low signals end in `*`; suffix `_F` is the FPGA side of the buffers, `_H` is the host side.

| Net | Connections (part.pin) |
|---|---|
| `0V` | C1.2, C2.2, C3.2, C4.2, C5.2, C8.2, C9.2, C10.2, D2.1, D3.1, D4.1, D5.1, D6.1, D7.1, D8.1, J1.10, J1.12, J1.14, J1.16, J1.18, J1.2, J1.20, J1.22, J1.24, J1.26, J1.28, J1.30, J1.32, J1.34, J1.36, J1.37, J1.38, J1.39, J1.4, J1.40, J1.6, J1.8, J2.1, J3.1, J4.0, J4.5, JP2.1, TP1.1, U1.1, U1.10, U1.11, U1.12, U1.13, U1.14, U2.1, U2.10, U2.11, U2.12, U2.13, U3.1, U3.2, U3.3, U3.4, U4.15 |
| `+3V3_J5` | C1.1, C2.1, C3.1, C4.1, C5.1, C10.1, D1.2, J1.3, R14.1, R15.1, R16.1, R17.1, R18.1, R19.1, R22.1, R23.1, R24.1, R30.1, R31.1, R32.1, R33.1, R34.1, R35.1, R36.1, R37.1, R38.1, R39.1, R46.1, R47.1, R53.1, TP2.1, U1.20, U2.20, U3.8, U4.16 |
| `ADP_INT*` | J1.19, R18.2 |
| `ADP_OE*` | J1.17, R27.1 |
| `BUF_OE*` | R14.2, R27.2, TP7.1, U1.19, U2.19 |
| `CP_C1N` | C6.2, U4.3 |
| `CP_C1P` | C6.1, U4.1 |
| `CP_C2N` | C7.2, U4.5 |
| `CP_C2P` | C7.1, U4.4 |
| `CP_VN` | C9.1, U4.6 |
| `CP_VP` | C8.1, U4.2 |
| `CTS1*` | J1.11, R6.2 |
| `CTS1_F*` | R6.1, R16.2, U2.5 |
| `CTS1_H*` | R34.2, R43.2, R45.2, U2.15 |
| `CTS2*` | J1.35, R9.2 |
| `CTS2_F*` | R9.1, R31.2, U2.2 |
| `CTS2_H*` | R37.2, R51.2, U2.18 |
| `DSR1*` | J1.15, R7.2 |
| `DSR1_F*` | R7.1, R17.2, U2.4 |
| `DSR1_H*` | R35.2, R44.2, U2.16 |
| `HOST2_CTS*` | D7.2, J3.2, R49.2 |
| `HOST2_RTS*` | D8.3, J3.6, R51.1 |
| `HOST2_RXD` | D8.2, J3.5, R48.2 |
| `HOST2_TXD` | D7.3, J3.4, R50.1 |
| `HOST_CTS*` | D5.2, J2.2, R11.2, R32.2 |
| `HOST_P6` | D6.3, J2.6, R13.1 |
| `HOST_P6_S` | R13.2, R44.1, R45.1 |
| `HOST_RXD` | D6.2, J2.5, R10.2, R19.2 |
| `HOST_TXD` | D5.3, J2.4, R12.1 |
| `HOST_TXD_S` | R12.2, R40.1 |
| `LED_PWR_A` | D4.2, R22.2 |
| `LED_RX` | J1.27, R21.1 |
| `LED_RX_A` | D3.2, R21.2 |
| `LED_TX` | J1.25, R20.1 |
| `LED_TX_A` | D2.2, R20.2 |
| `RS_CTS` | J4.7, U4.8 |
| `RS_R1OUT` | R42.1, U4.12 |
| `RS_R2OUT` | R43.1, U4.9 |
| `RS_RTS` | J4.8, U4.7 |
| `RS_RXD` | J4.3, U4.13 |
| `RS_TXD` | J4.2, U4.14 |
| `RTS1*` | J1.9, R2.1 |
| `RTS1_F*` | R2.2, R39.2, U1.17 |
| `RTS1_H*` | R11.1, U1.3, U4.10 |
| `RTS2*` | J1.33, R4.1 |
| `RTS2_F*` | R4.2, R47.2, U1.15 |
| `RTS2_H*` | R49.1, U1.5 |
| `RXD1` | J1.7, R5.2, TP4.1 |
| `RXD1_F` | R5.1, R15.2, U2.6 |
| `RXD1_H` | R33.2, R40.2, R42.2, U2.14 |
| `RXD2` | J1.31, R8.2 |
| `RXD2_F` | R8.1, R30.2, U2.3 |
| `RXD2_H` | R36.2, R50.2, U2.17 |
| `SCL` | J1.21, R25.1, TP5.1 |
| `SCL_U` | R23.2, R25.2, U3.6 |
| `SDA` | J1.23, R26.1, TP6.1 |
| `SDA_U` | R24.2, R26.2, U3.5 |
| `TXD1` | J1.5, R1.1, TP3.1 |
| `TXD1_F` | R1.2, R38.2, U1.18 |
| `TXD1_H` | R10.1, U1.2, U4.11 |
| `TXD2` | J1.29, R3.1 |
| `TXD2_F` | R3.2, R46.2, U1.16 |
| `TXD2_H` | R48.1, U1.4 |
| `VCC_D` | D1.1, JP1.1 |
| `VCC_HOST` | J2.3, JP1.2 |
| `WP` | JP2.2, R53.2, U3.7 |

<!-- generated:end -->
