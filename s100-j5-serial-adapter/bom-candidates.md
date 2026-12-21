# Seriell-Adapter: Bauteilkandidaten und Netzlisten-Tabelle

> **Stand Rev. 1 (20.12.2026):** Abschnitte 2 und 3 sind aus der erzeugten Stückliste und Netzliste des Schaltplans übernommen (`tools/gen_bom_doc.py`) und entsprechen dem Schaltplan. Abschnitt 1 (Modulvergleich) ist Marktübersicht aus dem Gedächtnis, außer wo ein Datenblatt genannt ist. Abweichungen gegenüber der ersten Spezifikation: README, Abschnitt 6.3.

Teil der Spezifikation, Übersicht in [README.md](README.md), Pinprofil in [pin-profile.md](pin-profile.md).

Stand: Rev. 1. **Abschnitt 1 enthält Eigenschaften aus dem Gedächtnis**, sofern nicht ausdrücklich "geprüft" steht; geprüft gegen Primärdokumente sind die Bauteile des Schaltplans (Abschnitt 2), siehe [datasheet-verification.md](datasheet-verification.md): PRTR5V0U2X, SN74LVC245A, MAX3232, 24LC02B, FTDI TTL-232R und FT232R, CP2102N.

Abkürzungen: **USB** = Universal Serial Bus; **VBUS** = 5-V-Versorgungsleitung des USB-Kabels; **TTL** = Transistor-Transistor-Logik (hier: 3,3-V-Pegel für serielle Daten, ohne RS-232-Spannungen); **RS-232** = serieller Standard mit +/-3 bis +/-15 V; **DB9** = 9-poliger D-Sub-Stecker; **ESD** = Electrostatic Discharge; **THT** = Through-Hole Technology (Durchsteckmontage); **SMD** = Surface Mounted Device; **DNP** = Do Not Populate (nicht bestücken); **FTDI** = Future Technology Devices International (Hersteller der FT232-Chips, hier auch Name des 6-poligen Kabelsteckers); **VCP** = Virtual COM Port (Treiber); **VCCIO** = Versorgung der I/O-Pegel eines Chips; **PTC** = Positive Temperature Coefficient (rücksetzbare Sicherung); **NC** = not connected.

## 1. USB-UART-Modul: Kandidaten im Vergleich

Annahme: Das Modul steckt auf einer 6-poligen Buchsenleiste (FTDI-Pinbelegung, siehe README) und wird nur aus USB versorgt. Die Adapterkarte versorgt es **nicht** (siehe README, Stromversorgung).

| Kandidat | Chip | I/O-Pegel | max. Baudrate (Datenblatt, Gedächtnis) | Rückspeise-/Spannungsrisiko | Treiber (Mac, Gedächtnis) | Bemerkung |
|---|---|---|---|---|---|---|
| FTDI-Pinout-Modul "FT232RL", 3,3 V | FT232RL | 3,3 V oder 5 V per Lötbrücke (VCCIO) | 3 Mbaud | Die Brücke sitzt oft auf **5 V**: dann liefert TXD 5 V. Vor Einsatz Brücke auf 3,3 V prüfen (Multimeter). Pin 3 (VCC) ist ein **Ausgang** (5 V VBUS oder 3,3 V). | VCP in macOS enthalten (unverifiziert) | Gefälschte Chips bekannt (2014 beschädigte ein Windows-Treiber Fälschungen, später entschärft). Nur bei seriösem Händler kaufen. Eindeutige Seriennummer im Chip: stabiler Gerätename. |
| FTDI-Pinout-Modul "FT231X" | FT231X | 3,3 V (VCCIO getrennt) | 3 Mbaud | wie oben, kleinere Bauform | wie oben | Etwas teurer, gutes Preis-Leistungs-Verhältnis bei geprüften Quellen. |
| CP2102N-Modul mit 6-Pin-FTDI-Leiste | CP2102N | 3,3 V (intern 3,3-V-Regler, `VIO` getrennt) | 3 Mbaud | Pinbelegung der Module ist **nicht einheitlich** (manche haben `RTS` statt `DTR`, manche andere Pin-Reihenfolge). Vor dem Kauf Pinout prüfen. | Treiber nötig oder inzwischen enthalten (**unverifiziert**) | Gut für 115200 bis 1 Mbaud. Seriennummer vorhanden. |
| CH340C/CH340G-Modul | CH340 | oft 5 V (Umschalter 3,3/5 V häufig falsch verdrahtet) | 2 Mbaud (CH340C Datenblatt), in der Praxis 115200 problemlos | **Hohes Risiko:** viele Module treiben 5 V an TXD, auch wenn VCC als 3,3 V beschriftet ist. Mit der Schutzstufe B (Puffer 5-V-tolerant) abgesichert, aber nicht ohne Messung anschließen. | Treiber historisch problematisch auf macOS (**unverifiziert**) | Sehr günstig, keine Seriennummer: Gerätename wechselt mit dem USB-Port. |
| FT232H-Breakout | FT232H | 3,3 V (VCCIO) | bis 12 Mbaud im UART-Modus | Eigene Pinleiste (nicht FTDI-6-Pin). | wie FTDI | **Nicht** als Steckmodul vorgesehen. Interessant später für SPI/I2C-Messungen (MPSSE). |
| FTDI-Kabel TTL-232R-3V3 (Kabel statt Modul) | FT232R im Stecker | 3,3 V Pegel, **aber VCC-Ader führt 5 V (VBUS)** | 3 Mbaud | VCC-Ader (rot) bei 3,3-V-Kabel trotzdem 5 V: **nie** mit `+5V`/`+3.3V` des Adapters verbinden | wie FTDI | Pinreihenfolge wie `J2` (FTDI-Datenblatt FT_000054, Bild 4.1), aber das Kabel endet in einer **Buchse**: passt **nicht** direkt in die Buchsenleiste `J2`, Zwischenstück Stiftleiste 1x6 nötig. Pin 6 = RTS#, dann `R45` statt `R44`. |
| PL2303-Module | PL2303 | uneinheitlich | - | - | Fälschungen und Treiberprobleme verbreitet | **Nicht empfohlen.** |

Empfehlung in Kurzform: **FT232RL oder FT231X (seriöser Händler) bzw. CP2102N** im 6-poligen FTDI-Format. Weil das Modul steckbar ist, können beide Typen gekauft und getestet werden. CH340 nur mit Messung des TXD-Pegels.

Hinweis zu **Rückspeisung**: Sie hängt nicht vom Chiptyp ab, sondern von der Verschaltung auf der Adapterkarte (README, Abschnitt "Rückspeisung"). Wegen des 3,3-V-Pufferbausteins zwischen Modul und J5 ist ein Modul mit 5-V-Pegel (CH340 falsch gebrückt) an den Eingängen (`HOST_TXD`, `HOST_P6`) abgesichert (die 74LVC-Eingänge vertragen 5,5 V, geprüft ist das **nicht**: Datenblatt SN74LVC245A prüfen), nicht aber die Ausgangsleitungen zum Modul (1 kOhm in Reihe, Pull-ups nach `+3.3V`).

<!-- generated:begin -->

## 2. Stückliste (erzeugt aus `output/s100-j5-serial-adapter-bom.csv`)

Maßgeblich ist der Schaltplan. Die Spalte "Kandidat" nennt Typ und Gehäuse; Datenblattprüfung siehe [datasheet-verification.md](datasheet-verification.md). Alle Widerstände und Kondensatoren 0805 (außer `C1`). Herstellernummern (MPN) und Lieferbarkeit sind **nicht geprüft**.

| Referenz | Wert | Footprint | Anzahl | Bestückung | Kandidat / Hinweis |
|---|---|---|---|---|---|
| C1 | 10u/10V | `Capacitor_THT:CP_Radial_D5.0mm_P2.00mm` | 1 | bestückt | Radial electrolytic 10 uF / 10 V, 5 mm diameter (bulk, limit inrush on plug-in) |
| C2, C3, C4, C5 | 100n | `Capacitor_SMD:C_0805_2012Metric` | 4 | bestückt | Ceramic capacitor 0805, X7R, 16 V |
| C6, C7, C8, C9, C10 | 100n | `Capacitor_SMD:C_0805_2012Metric` | 5 | DNP (nicht bestückt) | Ceramic capacitor 0805, X7R, 16 V |
| D1 | 1N5819 | `Diode_THT:D_DO-41_SOD81_P7.62mm_Horizontal` | 1 | bestückt | 1N5819 (DO-41) or any 1 A Schottky |
| D2 | LED green | `LED_THT:LED_D3.0mm` | 1 | bestückt | LED 3 mm green, low current |
| D3 | LED yellow | `LED_THT:LED_D3.0mm` | 1 | bestückt | LED 3 mm yellow, low current |
| D4 | LED red | `LED_THT:LED_D3.0mm` | 1 | bestückt | LED 3 mm red, low current |
| D5, D6 | PRTR5V0U2X | `Package_TO_SOT_SMD:SOT-143` | 2 | bestückt | PRTR5V0U2X (Nexperia, SOT143B; pin 1 GND, 2 I/O1, 3 I/O2, 4 VCC) - datasheet of 1 April 2023 checked, VCC pin left open on purpose |
| D7, D8 | PRTR5V0U2X | `Package_TO_SOT_SMD:SOT-143` | 2 | DNP (nicht bestückt) | PRTR5V0U2X (Nexperia, SOT143B; pin 1 GND, 2 I/O1, 3 I/O2, 4 VCC) - datasheet of 1 April 2023 checked, VCC pin left open on purpose - not fitted |
| H1, H2, H3, H4 | M3 | `MountingHole:MountingHole_3.2mm_M3` | 4 | bestückt | M3 screw / spacer |
| J1 | TO CLIENT J5 (IDC 2x20) | `Connector_IDC:IDC-Header_2x20_P2.54mm_Vertical` | 1 | bestückt | Box header 2x20, 2.54 mm, vertical, with polarising notch (any maker) |
| J2 | USB-UART MODULE (FTDI 6-pin) | `Connector_PinSocket_2.54mm:PinSocket_1x06_P2.54mm_Vertical` | 1 | bestückt | Socket strip 1x6, 2.54 mm, THT, vertical |
| J3 | CH2 UART (DNP) | `Connector_PinSocket_2.54mm:PinSocket_1x06_P2.54mm_Vertical` | 1 | DNP (nicht bestückt) | Socket strip 1x6, 2.54 mm, THT (channel 2 option, not fitted) |
| J4 | DB9 FEMALE (RS-232 DCE, DNP) | `Connector_Dsub:DSUB-9_Female_Horizontal_P2.77x2.84mm_EdgePinOffset4.94mm_Housed_MountingHolesOffset7.48mm` | 1 | DNP (nicht bestückt) | D-Sub 9 female socket, right angle, housed, with M3 mounting holes (not fitted) |
| JP1 | VCC_HOST | `Connector_PinHeader_2.54mm:PinHeader_1x02_P2.54mm_Vertical` | 1 | bestückt | Pin header 1x2 + jumper shunt (not fitted by default) |
| R1, R2, R3, R4, R5, R6, R7, R8, R9, R27 | 220 | `Resistor_SMD:R_0805_2012Metric` | 10 | bestückt | Chip resistor 0805, 1 %, thick film |
| R10, R11 | 1k | `Resistor_SMD:R_0805_2012Metric` | 2 | bestückt | Chip resistor 0805, 1 %, thick film |
| R12, R13, R20, R21, R22 | 330 | `Resistor_SMD:R_0805_2012Metric` | 5 | bestückt | Chip resistor 0805, 1 %, thick film |
| R14, R15, R16, R17, R18, R19, R30, R31, R32, R38, R39, R46, R47 | 10k | `Resistor_SMD:R_0805_2012Metric` | 13 | bestückt | Chip resistor 0805, 1 %, thick film |
| R23, R24 | 4k7 | `Resistor_SMD:R_0805_2012Metric` | 2 | bestückt | Chip resistor 0805, 1 %, thick film |
| R25, R26 | 100 | `Resistor_SMD:R_0805_2012Metric` | 2 | bestückt | Chip resistor 0805, 1 %, thick film |
| R33, R34, R35, R36, R37 | 47k | `Resistor_SMD:R_0805_2012Metric` | 5 | bestückt | Chip resistor 0805, 1 %, thick film |
| R40, R44, R53 | 0R | `Resistor_SMD:R_0805_2012Metric` | 3 | bestückt | Chip resistor 0805, 1 %, thick film |
| R42, R43, R45, R52 | 0R | `Resistor_SMD:R_0805_2012Metric` | 4 | DNP (nicht bestückt) | Chip resistor 0805, 1 %, thick film |
| R48, R49 | 1k | `Resistor_SMD:R_0805_2012Metric` | 2 | DNP (nicht bestückt) | Chip resistor 0805, 1 %, thick film |
| R50, R51 | 330 | `Resistor_SMD:R_0805_2012Metric` | 2 | DNP (nicht bestückt) | Chip resistor 0805, 1 %, thick film |
| TP1 | TP 0V | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | bestückt | Test pad / hook |
| TP2 | TP +3V3_J5 | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | bestückt | Test pad / hook |
| TP3 | TP TXD1 | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | bestückt | Test pad / hook |
| TP4 | TP RXD1 | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | bestückt | Test pad / hook |
| TP5 | TP SCL | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | bestückt | Test pad / hook |
| TP6 | TP SDA | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | bestückt | Test pad / hook |
| TP7 | TP BUF_OE* | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` | 1 | bestückt | Test pad / hook |
| U1, U2 | 74LVC245A | `Package_SO:SOIC-20W_7.5x12.8mm_P1.27mm` | 2 | bestückt | SN74LVC245ADWR (TI, SOIC-20W) - datasheet checked; other makers 74LVC245A |
| U3 | 24LC02B | `Package_DIP:DIP-8_W7.62mm` | 1 | bestückt | 24LC02B-I/P (Microchip, DIP-8) - datasheet checked; DIP availability not checked |
| U4 | MAX3232 | `Package_SO:SOIC-16_3.9x9.9mm_P1.27mm` | 1 | DNP (nicht bestückt) | MAX3232 (TI MAX3232DR, SOIC-16) - datasheet checked; not fitted |

## 3. Netzliste (erzeugt aus `output/s100-j5-serial-adapter.net`)

Nicht verbundene Anschlüsse (je ein Pin, "nicht verbunden"-Markierung) sind nicht aufgeführt. Namen: Masse `0V`, aktiv-tiefe Signale mit `*`; Endung `_F` = FPGA-Seite der Puffer, `_H` = Host-Seite.

| Netz | Anschlüsse (Bauteil.Pin) |
|---|---|
| `0V` | C1.2, C2.2, C3.2, C4.2, C5.2, C8.2, C9.2, C10.2, D2.1, D3.1, D4.1, D5.1, D6.1, D7.1, D8.1, J1.10, J1.12, J1.14, J1.16, J1.18, J1.2, J1.20, J1.22, J1.24, J1.26, J1.28, J1.30, J1.32, J1.34, J1.36, J1.37, J1.38, J1.39, J1.4, J1.40, J1.6, J1.8, J2.1, J3.1, J4.0, J4.5, R52.1, TP1.1, U1.1, U1.10, U1.11, U1.12, U1.13, U1.14, U2.1, U2.10, U2.11, U2.12, U2.13, U3.1, U3.2, U3.3, U3.4, U4.15 |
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
| `WP` | R52.2, R53.2, U3.7 |

<!-- generated:end -->
