# Seriell-Adapter: Bauteilkandidaten und Netzlisten-Tabelle

> **Stand Rev. 1 (20.12.2026):** Die Bezeichner und Gehäuse in diesem Dokument sind **überholt**. Maßgeblich sind `s100-j5-serial-adapter.kicad_sch` und die erzeugte Stückliste `output/s100-j5-serial-adapter-bom.csv`. Abweichungen: README, Abschnitt 6.3.

Teil der Spezifikation, Übersicht in [README.md](README.md), Pinprofil in [pin-profile.md](pin-profile.md).

Stand: Entwurf. **Alle Bauteileigenschaften sind aus dem Gedächtnis angegeben und vor der Bestellung am Datenblatt zu prüfen**, sofern nicht ausdrücklich "geprüft" steht. Geprüft ist nur: die Footprint-Namen und Symbolnamen (Abschnitt 4) existieren in der KiCad-10.0.9-Bibliothek auf dieser VM.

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
| FTDI-Kabel TTL-232R-3V3 (Kabel statt Modul) | FT232R im Stecker | 3,3 V Pegel, **aber VCC-Ader führt 5 V (VBUS)** | 3 Mbaud | VCC-Ader (rot) bei 3,3-V-Kabel trotzdem 5 V: **nie** mit `+5V`/`+3.3V` des Adapters verbinden | wie FTDI | Passt direkt in die 6-polige Buchsenleiste. |
| PL2303-Module | PL2303 | uneinheitlich | - | - | Fälschungen und Treiberprobleme verbreitet | **Nicht empfohlen.** |

Empfehlung in Kurzform: **FT232RL oder FT231X (seriöser Händler) bzw. CP2102N** im 6-poligen FTDI-Format. Weil das Modul steckbar ist, können beide Typen gekauft und getestet werden. CH340 nur mit Messung des TXD-Pegels.

Hinweis zu **Rückspeisung**: Sie hängt nicht vom Chiptyp ab, sondern von der Verschaltung auf der Adapterkarte (README, Abschnitt "Rückspeisung"). Wegen des 3,3-V-Pufferbausteins zwischen Modul und J5 ist ein Modul mit 5-V-Pegel (CH340 falsch gebrückt) an den Eingängen (`HOST_TXD`, `HOST_P6`) abgesichert (die 74LVC-Eingänge vertragen 5,5 V, geprüft ist das **nicht**: Datenblatt SN74LVC245A prüfen), nicht aber die Ausgangsleitungen zum Modul (1 kOhm in Reihe, Pull-ups nach `+3.3V`).

## 2. Bauteilliste mit Kandidaten (Bestückungsvarianten)

Konvention wie auf der Client-Karte: Masse heißt `0V`, aktiv-tiefe Signale mit `*`. Größe der Karte siehe README. **Die Footprint-Spalte nennt Kandidaten aus der KiCad-Standardbibliothek; sie sind auf Existenz geprüft, nicht auf die Maße des konkret gekauften Bauteils.**

| Referenz | Bauteil | Wert / Typ | Footprint-Kandidat | Bestückung | Bemerkung |
|---|---|---|---|---|---|
| J1 | Stiftleiste mit Schutzkragen 2x20 ("TO CLIENT J5") | 2,54 mm, vertikal | `Connector_IDC:IDC-Header_2x20_P2.54mm_Vertical` | immer | Pin 1 und Pin-1-Dreieck wie Client-J5. Kabel 1:1. Teilenummer offen. |
| J2 | Buchsenleiste 1x6 ("HOST UART, FTDI-Pinout") | 2,54 mm | `Connector_PinSocket_2.54mm:PinSocket_1x06_P2.54mm_Vertical` | immer | Pin 1 = GND. Wahlweise rechtwinklig (Modul liegt flach). Reihenfolge GND, CTS#, VCC, TXD, RXD, RTS#/DTR#. |
| J3 | Buchsenleiste 1x6 ("CH2 UART") | wie J2 | wie J2 | DNP | Kanal-2-Reserve. Nicht in v1 aktiv (siehe Profil). |
| J4 | D-Sub 9 Stecker, 90 Grad | DB9 male, DTE-Belegung | `Connector_Dsub:DSUB-9_Male_Horizontal_P2.77x2.84mm_EdgePinOffset4.94mm_Housed_MountingHolesOffset7.48mm` | DNP (RS-232-Option) | Offset und Befestigung am gekauften Teil prüfen. |
| JP1 | Stiftleiste 1x2 mit Steckbrücke | - | `Connector_PinHeader_2.54mm:PinHeader_1x02_P2.54mm_Vertical` | immer, Brücke offen | Verbindet `+3V3_J5` über D1 mit J2-Pin 3. Standard offen. |
| SJ1 | Lötbrücke 3-Pad (Mitte = J2-Pin 6) | - | `Connector_PinHeader_2.54mm:PinHeader_1x03_P2.54mm_Vertical` oder Lötpads | immer | Stellung "DTR" (Standard, nach `DSR1_N`) oder "RTS" (nach `CTS1_N`). |
| SJ2 | Lötbrücke 3-Pad (WP-Pin) | - | wie SJ1 | immer | EEPROM geschützt/beschreibbar. Standard geschützt. |
| U1 | 74LVC245, Richtung FPGA nach Host (DIR=High) | SN74LVC245A | `Package_DIP:DIP-20_W7.62mm` (oder `Package_SO:SOIC-20W_7.5x12.8mm_P1.27mm`) | Schutzstufe B | Nur wenn DIP-Version beschaffbar ist. Die Client-Karte nutzt denselben Typ. |
| U2 | 74LVC245, Richtung Host nach FPGA (DIR=Low) | SN74LVC245A | wie U1 | Schutzstufe B | |
| U3 | ID-EEPROM | 24LC02 (oder 24AA02, 24C02) | `Package_DIP:DIP-8_W7.62mm` | optional | Adresse 0x50, WP über SJ2. |
| U4 | RS-232-Treiber | MAX3232 (3,3 V) | `Package_DIP:DIP-16_W7.62mm` | DNP | Pinbelegung vor Layout am Datenblatt prüfen. |
| D1 | Schottky-Diode | 1N5819 (THT) oder SS14 (SMD) | `Diode_THT:D_DO-41_SOD81_P10.16mm_Horizontal` oder `Diode_SMD:D_SOD-123` (SS14 ist SMA, Footprint prüfen) | immer | Anode `+3V3_J5`, Kathode `VCC_HOST` (J2-Pin 3, über JP1). |
| D2 | LED grün 3 mm | LED TX | `LED_THT:LED_D3.0mm` | immer | Anode über R20 an `LED_TX_A`, Kathode `0V`. |
| D3 | LED gelb 3 mm | LED RX | wie D2 | immer | |
| D4 | LED rot 3 mm | Betriebsanzeige `+3V3_J5` | wie D2 | immer | über 1 kOhm nach `0V`. |
| D5, D6 | ESD-Schutzdioden 2-Leitung | PRTR5V0U2X oder USBLC6-2SC6 | SMD (SOT-143B/SOT-23-6, Footprint noch wählen) | Schutzstufe B (empfohlen) | An den vier Leitungen von J2 (TXD, RXD, CTS#, Pin 6). THT-Alternative gibt es kaum. |
| R1, R2, R3, R4 | Serienwiderstand FPGA-Ausgang | 220 Ohm | `Resistor_THT:R_Axial_DIN0207_L6.3mm_D2.5mm_P10.16mm_Horizontal` | immer | zwischen J1 (TXD1, RTS1_N, TXD2, RTS2_N) und U1-A. |
| R5, R6, R7, R8, R9 | Serienwiderstand am U2-Ausgang | 220 Ohm | wie R1 | immer | RXD1, CTS1_N, DSR1_N, RXD2, CTS2_N nach J1. |
| R10, R11 | Serienwiderstand Host-Ausgang | 1 kOhm | wie R1 | immer | von U1-B nach `HOST_RXD` und `HOST_CTS_N` (Ruhestrom bei unversorgtem Modul begrenzen). |
| R12, R13 | Serienwiderstand Host-Eingang | 330 Ohm | wie R1 | immer | von J2-Pin 4 und Pin 6 nach U2-B. |
| R14 bis R19 | Pull-up | 10 kOhm nach `+3V3_J5` | wie R1 (oder SIL-Netzwerk) | immer | in dieser Reihenfolge an `ADP_OE_N_J` (R14), `RXD1_J` (R15), `CTS1_N_J` (R16), `DSR1_N_J` (R17), `ADP_INT_N_J` (R18), `HOST_RXD` (R19). Weitere Pull-ups für `RXD2_J`, `CTS2_N_J`, `HOST_CTS_N`: R30, R31, R32 (gleicher Typ). |
| R20, R21, R22 | LED-Vorwiderstand | 1 kOhm | wie R1 | immer | etwa 1,3 mA bei grüner LED (Vf etwa 2 V, unverifiziert). |
| R23, R24 | I2C-Pull-up | 4,7 kOhm nach `+3V3_J5` | wie R1 | immer | `SCL`, `SDA`. |
| R25, R26 | I2C-Serienwiderstand | 100 Ohm | wie R1 | immer | vor U3 (Schutz). |
| R27 | Serienwiderstand Puffer-OE | 220 Ohm | wie R1 | immer | zwischen `ADP_OE_N_J` und `BUF_OE_N` (U1/U2 Pin 19). |
| R40, R41 | 0-Ohm-Auswahl TTL | 0 Ohm | wie R1 | Standard bestückt | `HOST_TXD` und `RTS#`-Zweig an U2 (TTL-Quelle). |
| R42, R43 | 0-Ohm-Auswahl RS-232 | 0 Ohm | wie R1 | DNP | `RS_R1OUT`/`RS_R2OUT` an U2 (alternativ zu R40/R41, **niemals beide**). |
| C1 | Elko 10 uF | 10 uF/10 V | `Capacitor_THT:CP_Radial_D5.0mm_P2.00mm` | immer | an `+3V3_J5` am Steckereingang, höchstens 10 uF (Einschaltstrom beim Stecken). |
| C2 bis C6 | Keramik 100 nF | 100 nF | `Capacitor_THT:C_Disc_D5.0mm_W2.5mm_P5.00mm` | immer | je IC einer (U1, U2, U3, U4) plus 1 am Eingang. |
| C7 bis C11 | Keramik 100 nF (Ladungspumpe MAX3232) | 100 nF | wie C2 | DNP | C1+/C1-, C2+/C2-, V+/V- nach Datenblatt. |
| F1 | optional PTC | 250 mA haltend | Footprint offen | DNP | in Reihe mit `+3V3_J5`, schützt die Client-Karte vor einem Fehler auf dem Adapter. Spannungsabfall am PTC einrechnen. |
| TP1..TP6 | Prüfpunkte | `0V`, `+3V3_J5`, `TXD1_A`, `RXD1_A`, `SDA`, `SCL` | `TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm` (Name vor Layout prüfen) | immer | Logikanalysator-Haken. |
| H1..H4 | Montagebohrung 3,2 mm | M3 | `MountingHole:MountingHole_3.2mm_M3` | immer | Ecken, 3,5 mm Abstand zum Rand. |

Sonderfall: Schutzstufe A (nur Widerstände): U1 und U2 entfallen, 0-Ohm-Brücken ersetzen sie. Schutzstufe B (Standard): Puffer bestückt. Siehe README, Abschnitt "Schutzstufen".

## 3. Netzliste (Ebene Bauteil-Pin nach Netz)

Namen: Netze des Adapters ohne Präfix. Netzname `+3V3_J5` ist das 3,3-V-Netz am Stecker `J1` (Pin 3). Der Name `+5V_J5` bleibt auf J1-Pin 1 **ohne weitere Verbindung** (Schaltplansymbol "nicht verbunden").

### 3.1 Stecker J1 (Client-J5, 1:1 zum Kabel)

| J1-Pin | Netz | | J1-Pin | Netz |
|---|---|---|---|---|
| 1 | `+5V_J5` (NC) | | 2, 4, ..., 40, 37, 39 | `0V` |
| 3 | `+3V3_J5` | | | |
| 5 | `TXD1_J` | | 21 | `SCL_J` |
| 7 | `RXD1_J` | | 23 | `SDA_J` |
| 9 | `RTS1_N_J` | | 25 | `LED_TX_J` |
| 11 | `CTS1_N_J` | | 27 | `LED_RX_J` |
| 13 | `AUX_RSV` (NC, Prüfpad) | | 29 | `TXD2_J` |
| 15 | `DSR1_N_J` | | 31 | `RXD2_J` |
| 17 | `ADP_OE_N_J` | | 33 | `RTS2_N_J` |
| 19 | `ADP_INT_N_J` | | 35 | `CTS2_N_J` |

### 3.2 Pufferstufe (Schutzstufe B)

`U1` = FPGA nach Host (`A` = FPGA-Seite, `B` = Host-Seite), `U2` = Host nach FPGA. Pin-Bezeichnung nach üblicher 74x245-Belegung (1 DIR, 2..9 A1..A8, 10 GND, 11..18 B8..B1, 19 OE#, 20 VCC; vor Layout am Datenblatt prüfen).

| Quelle | Bauteil/Pin | Netz | Senke |
|---|---|---|---|
| `TXD1_J` | R1 | `TXD1_A` | U1-A1 (Pin 2) |
| `RTS1_N_J` | R2 | `RTS1_A` | U1-A2 (Pin 3) |
| `TXD2_J` | R3 | `TXD2_A` | U1-A3 (Pin 4) |
| `RTS2_N_J` | R4 | `RTS2_A` | U1-A4 (Pin 5) |
| U1-A5..A8 (Pins 6..9) | - | `0V` | |
| U1-DIR (1) | - | `+3V3_J5` | |
| U1-OE# (19) | - | `BUF_OE_N` | |
| U1-B1 (18) | `TXD1_B` | | R10 -> `HOST_RXD` und TX nach U4 (T1IN) |
| U1-B2 (17) | `RTS1_B` | | R11 -> `HOST_CTS_N` und nach U4 (T2IN) |
| U1-B3, B4 (16, 15) | `TXD2_B`, `RTS2_B` | | J3 (DNP) |
| U1-B5..B8 | - | NC | |
| U2-DIR (1) | - | `0V` | |
| U2-OE# (19) | - | `BUF_OE_N` | |
| U2-B1 (18) | `RXD1_B` | R40 (TTL) oder R42 (RS-232) | `HOST_TXD_S` / `RS_R1OUT` |
| U2-B2 (17) | `CTS1_B` | SJ1-B ("RTS") oder R43 | `HOST_P6_S` / `RS_R2OUT` |
| U2-B3 (16) | `DSR1_B` | SJ1-A ("DTR") | `HOST_P6_S` |
| U2-B4, B5 (15, 14) | `RXD2_B`, `CTS2_B` | | J3 (DNP) |
| U2-B6..B8 (13..11) | - | `0V` | |
| U2-A1 (2) | R5 | `RXD1_J` | J1-7 |
| U2-A2 (3) | R6 | `CTS1_N_J` | J1-11 |
| U2-A3 (4) | R7 | `DSR1_N_J` | J1-15 |
| U2-A4, A5 (5, 6) | R8, R9 | `RXD2_J`, `CTS2_N_J` | J1-31, J1-35 |
| `BUF_OE_N` | R27 (220 Ohm) | `ADP_OE_N_J` (Pull-up R14 nach `+3V3_J5`) | J1-17 |

Unbenutzte Puffer-Eingänge liegen auf `0V`, nicht offen. Pull-ups: `RXD1_J`, `CTS1_N_J`, `DSR1_N_J` je 10 kOhm nach `+3V3_J5` (R15, R16, R17), der Pull-up-Knoten liegt auf der Steckerseite des Reihenwiderstands (R5..R9).

### 3.3 Host-Seite (J2, FTDI-Pinout)

| J2-Pin | Netz | Richtung (vom Adapter aus) | Weiter an |
|---|---|---|---|
| 1 | `0V` | - | Masse |
| 2 | `HOST_CTS_N` | Ausgang | R11 von `RTS1_B`, 10 kOhm Pull-up nach `+3V3_J5`, ESD (D5) |
| 3 | `VCC_HOST` | Eingang des Adapters (Messung) | **nur** über JP1 und D1 mit `+3V3_J5`, sonst nicht verbunden; **nie** mit `+5V_J5` oder `+3V3_J5` direkt |
| 4 | `HOST_TXD` | Eingang | R12 (330 Ohm) -> `HOST_TXD_S` -> R40 -> U2-B1, ESD (D5) |
| 5 | `HOST_RXD` | Ausgang | R10 (1 kOhm) von `TXD1_B`, 10 kOhm Pull-up nach `+3V3_J5`, ESD (D6) |
| 6 | `HOST_P6` | Eingang | R13 (330 Ohm) -> `HOST_P6_S` -> SJ1 -> `DSR1_B` ("DTR") oder `CTS1_B` ("RTS"), ESD (D6) |

### 3.4 Sonstige Netze

| Bauteil | Anschlüsse |
|---|---|
| U3 24LC02 | 1, 2, 3 = `0V`; 4 = `0V`; 5 = `SDA_U`; 6 = `SCL_U`; 7 = `WP` (SJ2: `+3V3_J5` oder `0V`); 8 = `+3V3_J5`; `SDA_U` über R26 an `SDA_J`; `SCL_U` über R25 an `SCL_J`; R23/R24 4,7 kOhm Pull-ups an `SDA_J`/`SCL_J` |
| D2 (LED_TX) | `LED_TX_J` -> R20 (1 kOhm) -> Anode; Kathode `0V` |
| D3 (LED_RX) | `LED_RX_J` -> R21 -> Anode; Kathode `0V` |
| D4 (Betrieb) | `+3V3_J5` -> R22 -> Anode; Kathode `0V` |
| D1 / JP1 | D1-Anode an `+3V3_J5`, D1-Kathode an JP1-1, JP1-2 an J2-3 (`VCC_HOST`). Steckbrücke Standard **offen** |
| U4 MAX3232 (DNP) | 16 = `+3V3_J5`, 15 = `0V`; 11 (T1IN) = `TXD1_B`; 10 (T2IN) = `RTS1_B`; 12 (R1OUT) = `RS_R1OUT`; 9 (R2OUT) = `RS_R2OUT`; 14 (T1OUT) = J4-3; 7 (T2OUT) = J4-7; 13 (R1IN) = J4-2; 8 (R2IN) = J4-8; C1 zwischen 1 und 3, C2 zwischen 4 und 5, C3 von 2 nach `0V`, C4 von 6 nach `0V`; DB9-Pin 5 = `0V` |

## 4. Geprüfte Bibliotheksobjekte (KiCad 10.0.9 auf dieser VM)

Footprints vorhanden: `Package_DIP:DIP-20_W7.62mm`, `DIP-16_W7.62mm`, `DIP-8_W7.62mm`, `Connector_IDC:IDC-Header_2x20_P2.54mm_Vertical` und `_Horizontal`, `Connector_PinSocket_2.54mm:PinSocket_1x06_P2.54mm_Vertical`, `Connector_PinHeader_2.54mm:PinHeader_1x02/1x03/1x06_P2.54mm_Vertical`, `Connector_Dsub:DSUB-9_Male_Horizontal_P2.77x2.84mm_EdgePinOffset4.94mm_Housed_MountingHolesOffset7.48mm`, `LED_THT:LED_D3.0mm`, `Resistor_THT:R_Axial_DIN0207_L6.3mm_D2.5mm_P10.16mm_Horizontal`, `Capacitor_THT:C_Disc_D5.0mm_W2.5mm_P5.00mm`, `Capacitor_THT:CP_Radial_D5.0mm_P2.00mm`, `Diode_THT:D_DO-41_SOD81_P10.16mm_Horizontal`, `Diode_SMD:D_SOD-123`, `Package_SO:SOIC-20W_7.5x12.8mm_P1.27mm`, `SOIC-16_3.9x9.9mm_P1.27mm`, `SOIC-8_3.9x4.9mm_P1.27mm`, `MountingHole:MountingHole_3.2mm_M3`.

Symbole vorhanden: `Interface_UART:MAX3232`, `Memory_EEPROM:24LC02`, `Connector:Conn_01x06_Socket`, `Connector_Generic:Conn_02x20_Odd_Even`, `Diode:1N5819`, `Diode:SS14`, `Power_Protection:PRTR5V0U2X`, `Power_Protection:USBLC6-2SC6`, `Transistor_FET:BSS138`. **Nicht gefunden** unter den erwarteten Namen: 74LVC245 (die Client-Karte nutzt eigene Symbole; stattdessen Symbol `74xx:74HC245`/`74AHC245` als Platzhalter mit Wert 74LVC245A verwenden und die Pinbelegung vergleichen).
