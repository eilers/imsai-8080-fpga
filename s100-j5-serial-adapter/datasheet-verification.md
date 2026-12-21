# Datenblattprüfung des Seriell-Adapters (Rev. 1)

Stand: 20.12.2026. Teil der Spezifikation, Übersicht in [README.md](README.md). Das Dokument hält fest, **was an welchem Primärdokument (mit Seite) geprüft wurde**, was daraus für den Schaltplan folgt und was **unverifiziert** bleibt.

Kennzeichnung: **geprüft** = im genannten Dokument gelesen (Seitenzahl = Seite des PDF, bei allen hier genutzten Dokumenten gleich der gedruckten Seitenzahl). **abgeleitet** = Rechnung oder Schluss aus geprüften Angaben (inklusive Netzliste `output/s100-j5-serial-adapter.net`). **unverifiziert** = nicht geprüft; Schritte zur Prüfung stehen im Text und in Abschnitt 8.

Abkürzungen (Erstnennung): **ESD** = Electrostatic Discharge (elektrostatische Entladung); **ERC/DRC** = Electrical/Design Rules Check (Schaltplan-/Leiterplattenprüfung von KiCad); **DNP** = Do Not Populate (nicht bestücken); **IDC** = Insulation Displacement Connector (Flachbandstecker); **USB** = Universal Serial Bus; **UART** = Universal Asynchronous Receiver/Transmitter (asynchrone serielle Schnittstelle); **LED** = Leuchtdiode; **DTE** = Data Terminal Equipment (Endgerät, zum Beispiel ein PC); **DCE** = Data Circuit-terminating Equipment (Modem-artiges Gegenstück); **I2C** = Inter-Integrated Circuit (Zweidrahtbus); **EEPROM** = Electrically Erasable Programmable Read-Only Memory (elektrisch löschbarer Festwertspeicher); **BOM** = Bill of Materials (Stückliste); **MPN** = Manufacturer Part Number (Herstellerbestellnummer); **PTH/NPTH** = Plated/Non-Plated Through Hole (durchkontaktiertes/nicht durchkontaktiertes Loch); **CAM** = Computer Aided Manufacturing (Fertigungsvorbereitung beim Platinenhersteller); **DFM** = Design for Manufacturing (Fertigungsprüfung); **VCC** = positive Versorgungsspannung; **TTL** = hier: serielle Logikpegel 0 V / 3,3 V; **RTS/CTS/DTR/DSR/DCD** = Handshake-Leitungen (Request/Clear To Send, Data Terminal/Set Ready, Data Carrier Detect); **FPGA** = Field Programmable Gate Array (frei programmierbarer Logikbaustein); **XDC** = Xilinx Design Constraints (Pin-Vorgaben).

## 0. Quellen und Beschaffung

| Kürzel | Dokument | Beschaffung am 20.12.2026 |
|---|---|---|
| NXP-ESD | Nexperia PRTR5V0U2X, Product data sheet, 1. April 2023 (v.4) | `assets.nexperia.com` antwortet auf `curl` mit HTTP 403 (die vom Vorgänger abgelegte "PDF" war eine HTML-Fehlerseite); Kopie aus dem Internet Archive (`web.archive.org`) |
| TI-245 | TI SN74LVC245A, SCAS218Y (Titelseite: "Revised December 2026") | `ti.com` |
| TI-232 | TI MAX3232, SLLS410O, Juni 2021 | `ti.com` |
| MC-02 | Microchip 24AA02/24LC02B, DS21709C (2003) | `ww1.microchip.com` |
| FTDI-K | FTDI TTL-232R Datasheet, Version 2.04, FT_000054 | Internet Archive (direkter Abruf HTTP 403) |
| FTDI-C | FTDI FT232R Datasheet, Version 2.16, FT_000053 | Internet Archive |
| SL-2102 | Silicon Labs CP2102N Data Sheet, Rev. 1.5 | Internet Archive (direkter Abruf HTTP 403) |
| SF / AF | SparkFun "Serial Basic Hookup Guide", Adafruit Produktseiten 70 (FTDI-Kabel) und 284 (FTDI Friend) | direkt (HTML) |
| WP | Wikipedia "RS-232" und "Null modem" (Sekundärquelle; die Norm TIA-232 ist nicht frei verfügbar, daher **unverifiziert**) | direkt |
| PCBWay | `https://www.pcbway.com/capabilities.html` | direkt (HTML) |

## 1. ESD-Array PRTR5V0U2X (D5, D6; D7, D8 DNP)

**Geprüft (NXP-ESD):**

- Pinbelegung SOT143B (Tabelle 2, S. 2): **1 = GND, 2 = I/O 1, 3 = I/O 2, 4 = VCC**. Gehäuse laut Tabelle 3 (S. 2): 4 Anschlüsse, 1,9 mm Raster, 2,9 x 1,3 x 1 mm. Die Skizze zeigt in der Draufsicht unten links Pin 1, unten rechts Pin 2, oben rechts Pin 3, oben links Pin 4.
- Symbol (S. 2): zwei Diodenpaare (I/O nach GND und nach VCC) und eine zusätzliche Diode zwischen VCC (Pin 4) und GND (Pin 1).
- Grenzwerte (Tabelle 5, S. 3): Sperr-Arbeitsspannung VRWM **5,5 V**; ESD **+/-8 kV Kontaktentladung nach IEC 61000-4-2**; -40 bis 85 Grad C. Kennwerte (Tabelle 6, S. 4): Durchbruchspannung VBR 6 bis 9 V; Flussspannung 0,7 V typisch; Sperrstrom bei 3 V typisch unter 1 nA, höchstens 100 nA; Kapazität I/O gegen GND **1 pF typisch, 1,5 pF höchstens**; I/O gegen I/O 0,6 pF; Versorgungspin gegen GND 16 pF; Klemmspannung 17 V typisch bei 2,5 A (8/20 µs).
- Offener Versorgungspin: S. 1: "additional ESD protection diode to ensure signal line protection even if no supply voltage is available"; S. 6: die Zusatzdiode zwischen GND und VCC "prevents charging of the supply". Eine ausdrückliche Aussage "Pin 4 darf offen bleiben" gibt es **nicht**; der Fall "keine Versorgungsspannung" ist aber als Auslegungsfall genannt.

**Zuordnung KiCad gegen Datenblatt (abgeleitet, am Projekt gemessen):** Symbol `Power_Protection:PRTR5V0U2X` hat Pin 1 GND, 2 I/O1, 3 I/O2, 4 VCC. Im Footprint `Package_TO_SOT_SMD:SOT-143` ist Pad 1 das breite Pad, die Nummerierung 1-2-3-4 läuft gegen den Uhrzeigersinn wie in der Skizze. **Stimmt, kein Fehler.** Netzliste: `D5` Pad 1 `0V`, Pad 2 `HOST_CTS*`, Pad 3 `HOST_TXD`, Pad 4 offen. `D6` Pad 1 `0V`, Pad 2 `HOST_RXD`, Pad 3 `HOST_P6`, Pad 4 offen. Beschriftung im Schaltplan und in den Platinenfeldern wurde von "Datenblatt nicht geprüft" auf "geprüft" geändert.

**Bewertung des offenen Pins 4 (abgeleitet):** Dies ist der im Datenblatt genannte Betrieb ohne Versorgung. Die Signalleitung wird nach unten durch die untere Diode (Flussspannung 0,7 V), nach oben über die obere Diode und die Zusatzdiode (VBR 6 bis 9 V plus Flussspannung) begrenzt. Im Betrieb sind Leckstrom (höchstens 100 nA) und Kapazität (1,5 pF) unkritisch. **VCC an `+3V3_J5`** würde enger klemmen (etwa 4 V), aber bei einem 5-V-Modul Strom in die Schiene treiben und bei ausgeschalteter Client-Karte rückspeisen, also genau den Pfad öffnen, den der Adapter vermeiden soll. **VCC an GND** wäre falsch (Klemmung bei 0,7 V). **Entscheidung: offen lassen** (unverändert). Das Datenblatt gibt für den offenen Pin keine eigene Klemmspannung an; ob 8 kV am Pin zu Eingangspegeln führen, die die nachfolgenden 330 Ohm/1 kOhm und die Puffer überstehen, ist **unverifiziert** (Prüfung: IEC-61000-4-2-Test am Aufbau, bei Heimgebrauch verzichtbar).

**Eignung an 3,3-V-Leitungen:** ja, VRWM 5,5 V gilt auch für 5-V-Module. Das Array schützt nicht gegen Dauerüberspannung über 5,5 V.

## 2. MAX3232 (U4, bestückt) und DB9 (J4, bestückt)

**Geprüft (TI-232):**

- Pinbelegung SOIC-16 (Tabelle 5-1, S. 3): 1 C1+, 2 V+, 3 C1-, 4 C2+, 5 C2-, 6 V-, 7 DOUT2, 8 RIN2, 9 ROUT2, 10 DIN2, 11 DIN1, 12 ROUT1, 13 RIN1, 14 DOUT1, 15 GND, 16 VCC. Netzliste `U4`: 11 `TXD1_H`, 10 `RTS1_H*`, 12 `RS_R1OUT`, 9 `RS_R2OUT`, 14 `RS_TXD`, 7 `RS_RTS`, 13 `RS_RXD`, 8 `RS_CTS`, 1/3 `CP_C1P`/`CP_C1N`, 4/5 `CP_C2P`/`CP_C2N`, 2 `CP_VP`, 6 `CP_VN`, 15 `0V`, 16 `+3V3_J5`. **Stimmt.**
- Kondensatoren (Bild 9-1, S. 11; Tabelle 9-1, S. 12): bei VCC = 3,3 V (3 V bis 3,6 V) **C1 bis C4 je 0,1 µF**; C3 von V+ nach VCC **oder GND** (Fußnote S. 11); keramisch ohne Polarität zulässig; Abblockkondensator 0,1 µF an VCC. Schaltplan: `C6` (C1+ nach C1-), `C7` (C2+ nach C2-), `C8` (V+ nach 0V), `C9` (V- nach 0V), `C10` (VCC), alle 100 nF X7R 16 V, wie das Datenblatt. V+ erreicht höchstens 7 V, V- höchstens -7 V (Tabelle 6.1, S. 4): 16-V-Keramik reicht. **Stimmt.**
- Treiber und Empfänger **invertieren** (Tabellen 8-1 und 8-2, S. 10: DIN = L gibt DOUT = H, DIN = H gibt DOUT = L; RIN = L gibt ROUT = H, RIN offen gibt ROUT = H). Dass RS-232 "H" am Anschluss eine positive Spannung bedeutet, ist nur in WP belegt (**Norm unverifiziert**). Verdrahtung (abgeleitet): `TXD1_H` an DIN1 gibt an DOUT1 (`RS_TXD`) das invertierte Signal (Ruhe High = Mark gibt negative Spannung); `RTS1_H*` (aktiv Low) an DIN2 gibt an DOUT2 (`RS_RTS`) positive Spannung = RTS aktiv; `RS_RXD` (RIN1) gibt an ROUT1 `RS_R1OUT` den Logikpegel nach `RXD1_H` (über `R42`, bestückt); `RS_CTS` (RIN2) gibt an ROUT2 `CTS1_H*` (über `R43`, bestückt). Die TTL-Brücken `R40`, `R44` und `R45` sind unbestückt.
- `DIN`-Eingänge schweben nie (abgeleitet): `TXD1_H`/`RTS1_H*` liegen über `R10`/`R11` (1 kOhm) an `HOST_RXD`/`HOST_CTS*` mit den Pull-ups `R19`/`R32` (10 kOhm), auch wenn die Puffer gesperrt sind.

**DB9 `J4`** (Symbol `DE9_Receptacle_MountingHoles`, Footprint `DSUB-9_Female_Horizontal_P2.77x2.84mm_EdgePinOffset4.94mm_Housed_MountingHolesOffset7.48mm`): **Buchse (weiblich) mit DCE-Belegung**, Vorgabe: gekreuzt wie das Computerende der IMSAI SIO-2 (Handbuch S. 9-23 Steckerbelegung, S. 9-24 und 9-29 Jumper: Terminalende gerade = DTE, Computerende gekreuzt = DCE, Beispiel S. 9-35). Belegung: Pin 2 TXD (Ausgang, `RS_TXD` von DOUT1, kommt am PC-RXD an), Pin 3 RXD (Eingang, `RS_RXD` an RIN1, kommt vom PC-TXD), Pin 5 Masse, Pin 7 RTS-Leitung (Eingang, `RS_CTS` an RIN2, vom PC-RTS), Pin 8 CTS-Leitung (Ausgang, `RS_RTS` von DOUT2, zum PC-CTS); Pins 1, 4, 6, 9 (DCD, DTR, DSR, RI) **nicht angeschlossen** (Netzliste: `unconnected-(J4-Pad1/4/6/9)`). Das Handbuch kreuzt auch DTR/DSR und liefert Carrier Detect am Computerende; der MAX3232 hat nur zwei Treiber und zwei Empfänger (beide Paare sind belegt), daher fehlen diese Leitungen und die Gegenstelle muss auf 3-Draht- bzw. RTS/CTS-Betrieb stehen. Ein **gerades 1:1-Kabel** (Pin n an Pin n) verbindet damit einen PC (DTE) mit dem Adapter; ein Nullmodemkabel ist nicht nötig. Der Footprint wurde von Stecker (male) auf Buchse (female) gewechselt, weil ein DCE-Gerät mit dem männlichen Ende eines geraden Kabels verbunden wird; die Buchsen-Variante ist an der Gehäuseaußenkante spiegelsymmetrisch zur Stecker-Variante und liegt deshalb mit demselben Umriss an derselben Stelle (Ursprung Pin 1 von x = 60,0 auf x = 71,08 mm). **unverifiziert:** Pinbelegung gegen die Norm TIA-232 (die Belegung folgt dem Handbuch), mechanische Passung der gekauften Buchse (Datenblatt der konkret gekauften DB9 gegen Footprint prüfen).

## 3. USB-UART-Modul an J2 (FTDI-Reihenfolge)

**Geprüft (FTDI-K):** Kabel TTL-232R-5V und TTL-232R-3V3, 6-poliger 0,1-Zoll-Stecker (Bild 4.1, S. 11; Tabelle 4.1, S. 11 und 12): **1 GND (schwarz), 2 CTS# (braun, Eingang), 3 VCC (rot, Ausgang), 4 TXD (orange, Ausgang), 5 RXD (gelb, Eingang), 6 RTS# (grün, Ausgang)**. TTL-232R-**3V3**: "operates at +3.3V levels (signals only, VCC = +5V)" (S. 11). Ausgangspegel High mindestens **2,2 V** bei 3 mA, typisch 2,8 V; Eingangsschwelle 1,0 bis 1,5 V (Tabelle 4.5, S. 13).

**Geprüft (SF, AF):** SparkFun Serial Basic: Beschriftung "DTR / RXI / TXO / VCC / CTS / GND", "mimics the common DTR/RX/TX/VCC/CTS/GND pinout found on hundreds of FTDI-to-USB derivatives"; DTR Ausgang, VCC 3,3 V (Standard) oder 5 V. Adafruit FTDI Friend (Produkt 284): "By default ... matches our FTDI cables. The 6th pin is RTS", Pegel 3,3 V, Versorgung 5 V, DTR wählbar. Adafruit FTDI-Kabel (Produkt 70): "6-pin **socket** at the end".

**Folgerungen:**

| Punkt | Ergebnis |
|---|---|
| Namensrichtung (abgeleitet) | Die Namen auf J2 gelten aus Sicht des Moduls: Pin 4 `TXD` = **Ausgang des Moduls**, geht über `R12` (330 Ohm), `R40` (0 Ohm) zu U2 und `RXD1`; Pin 5 `RXD` = **Eingang des Moduls**, kommt von `TXD1` über U1 und `R10` (1 kOhm). Pin 2 `CTS#` = Eingang des Moduls, gespeist von `RTS1*` (U1, `R11`). Pin 6 = Ausgang des Moduls (`R13`, dann `R44` nach `DSR1*` oder `R45` nach `CTS1*`). **Stimmt.** |
| Pin 6 | FTDI-Kabel und Adafruit-Standard: **RTS#**; SparkFun und viele Breakouts: **DTR#**. Bestückung: `R44` (Standard, DTR nach `DSR1*`) oder `R45` (RTS nach `CTS1*`). In Firmware v1 ist `CTS1*` optional; mit dem FTDI-Kabel bei `R44` kommt RTS# als "DSR" an, das ist harmlos, solange die Firmware es nicht als Hardware-Handshake auswertet. |
| Modul mit Stiftleiste | Module mit **männlicher Stiftleiste** in FTDI-Reihenfolge (SparkFun Serial Basic/FTDI Basic mit eingelöteter Leiste, Adafruit FTDI Friend, handelsübliche FT232RL-/CP2102-/CH340-Module mit 6 Pins) stecken direkt. **unverifiziert pro Modul:** Beschriftung am gekauften Modul gegen die Silkscreen von J2 halten, die Reihenfolge ist nicht genormt. |
| **FTDI-Kabel** | **Nicht direkt steckbar**: Das Kabel endet in einer Buchse (AF Produkt 70), `J2` ist ebenfalls eine Buchsenleiste. Die bisherige Aussage "passt direkt in die 6-polige Buchsenleiste" war **falsch** und ist korrigiert. Abhilfe: Stiftleiste 1x6 als Zwischenstück, oder `J2` als Stiftleiste bestücken (Footprint dafür **nicht** geändert). |
| Versorgung | `VCC_HOST` (J2 Pin 3) hängt nur über `JP1` (Standard offen) und `D1` (1N5819, Anode an `+3V3_J5`, Kathode an `JP1`) am 3,3-V-Netz. Ohne Brücke ist Pin 3 reiner Messeingang (das Modul speist ihn selbst: 3,3 V oder 5 V). Mit Brücke versorgt der Adapter ein Modul mit eigenem Pegeleingang (VIO) mit 3,3 V minus Flussspannung der Diode; ein Modul mit 5 V an Pin 3 sperrt die Diode (Kathode 5 V, Anode 3,3 V). **Stimmt** wie beabsichtigt. Die Diodenspannung bei kleinem Strom (etwa 0,2 bis 0,3 V bei 1N5819) ist eine **Schätzung**, nicht aus einem Datenblatt belegt. |
| Pegel CP2102N (SL-2102, Tabelle 3.1, S. 10; Tabelle 3.7, S. 13) | VDD 3,0 bis 3,6 V, **VIO 1,71 V bis VDD**; Eingang High mindestens VIO - 0,6 V; Ausgang High mindestens VIO - 0,7 V bei 4,75 mA; Eingangsstrom bei VIO < VIN < VIO + 2 V höchstens 150 µA. Bei VIO = 3,0 V und einem Eingang mit 3,3 V (U1-Ausgang) ist das zulässig (der Strom ist durch 1 kOhm begrenzt). |
| Pegel FT232R (FTDI-C) | VCCIO 1,8 bis 5,25 V (Tabelle 5.2, S. 15); Ausgang High bei 3,3 V mindestens 2,1 V bei 1 mA (Tabelle 5.4, S. 16), bei 5 V mindestens 3,2 V bei 2 mA (Tabelle 5.3, S. 15); Eingangsschwelle 1,0 bis 1,5 V; **Eingänge mit internem 200-kOhm-Pull-up nach VCCIO** (S. 8 und 11). Die Eingangsschwelle der 74LVC245A (2,0 V) liegt unter VOH aller drei Module bei kleinem Strom (Reserve mindestens 0,1 V beim FT232R, 0,2 V beim TTL-232R-3V3, jeweils bei Nennlast 1 bis 3 mA, die hier nicht fließt). Sicher, aber **unverifiziert am Aufbau** (Oszilloskop an `RXD1`). |
| Silkscreen | Vorhanden: Pin 1 quadratisch, alle sechs Namen aus Sicht des Moduls (GND CTS# VCC TXD RXD DTR#), Kurztext "USB-UART module (FTDI order)". Fehlt: Hinweis "3,3 V I/O", `R44`/`R45`-Wahl DTR/RTS, Steckrichtung. Nicht ergänzt (Platz neben `TP5` knapp, kein Fehler). |

## 4. 74LVC245A (U1, U2)

**Geprüft (TI-245):**

- Pinbelegung (Tabelle 4-1, S. 3): 1 DIR, 2 bis 9 A1 bis A8, 10 GND, 11 bis 18 B8 bis B1, 19 OE (aktiv Low), 20 VCC. Wahrheitstabelle (Tabelle 7-1, S. 11): **OE = L und DIR = L: B nach A**; DIR = H: A nach B; OE = H: alle Ausgänge hochohmig. Abschnitt 7.1 (S. 9): "To establish the high-impedance state during power up or power down, tie the OE pin to VCC through a pull-up resistor"; "Typically, a 10 kOhm resistor is sufficient."
- **Richtung je Gruppe (abgeleitet, Netzliste):** `U1` DIR = `0V` (B nach A): B-Seite (Pins 18, 17, 16, 15) = FPGA-Seite `TXD1_F`, `RTS1_F*`, `TXD2_F`, `RTS2_F*` (Ausgänge des FPGA); A-Seite (Pins 2, 3, 4, 5) = Host-Seite `TXD1_H`, `RTS1_H*`, `TXD2_H`, `RTS2_H*`. **Richtig.** `U2` DIR = `0V` (B nach A): B-Seite (Pins 18 bis 14) = Host-Seite `CTS2_H*`, `RXD2_H`, `DSR1_H*`, `CTS1_H*`, `RXD1_H` (Eingänge des Adapters); A-Seite (Pins 2 bis 6) = FPGA-Seite `CTS2_F*`, `RXD2_F`, `DSR1_F*`, `CTS1_F*`, `RXD1_F`. **Richtig.** `ADP_INT*` (J1 Pin 19) hängt auf dem Adapter nur an `R18` (10 kOhm nach `+3V3_J5`), also ohne Treiber; `SCL`/`SDA` laufen direkt zum EEPROM (kein einrichtungsweiser Puffer).
- **Freigabe und Standardzustand (abgeleitet):** `BUF_OE*` (Pin 19 beider Bausteine) liegt über `R14` (10 kOhm) an `+3V3_J5` = Ausgänge hochohmig, bis der FPGA `ADP_OE*` (J1 Pin 17) über `R27` (220 Ohm) nach Low zieht. **Sicherer Standardzustand, Wert entspricht dem Datenblatt.** `TP7` liegt auf `BUF_OE*`.
- **Nicht genutzte Pins:** unbenutzte Eingänge müssen auf VCC oder GND liegen (Fußnote Tabelle 5.3, S. 5; Abschnitte 7.3.3, S. 10, und 8.2.1.2, S. 13). Netzliste: `U1` Pins 11 bis 14 und `U2` Pins 11 bis 13 (unbenutzte B-Eingänge) auf `0V`, **in Ordnung**. Unbenutzte Ausgänge dürfen offen bleiben (Abschnitt 8.2.1.3, S. 13): `U1` Pins 6 bis 9 und `U2` Pins 7 bis 9 offen, mit "nicht verbunden"-Markierung.
- **5-V-Toleranz und Rückspeisung:** Eingangsspannung 0 bis **5,5 V** bei VCC 1,65 bis 3,6 V (Tabelle 5.3, S. 5), absolut 6,5 V (Tabelle 5.1, S. 4); Ein- und Ausgänge haben nur **negative** Klemmdioden, keine nach VCC (Abschnitt 7.3.4, S. 10). Teilweise abgeschaltet (VCC = 0 V): Ioff höchstens **+/-1 µA bei 25 Grad C, +/-10 µA bei 85 Grad C** bei 5,5 V (Tabelle 5.5, S. 6; Abschnitt 7.3.2, S. 10). Ausgangsstrom +/-24 mA bei 3 V (S. 5); VOL höchstens 0,55 V bei 24 mA; VOH mindestens 2,2 V bei -24 mA (-40 bis 85 Grad C) (S. 6). **Folge:** Der bisher in `README.md` genannte Rückspeisepfad "über die Puffer-Schutzdioden" **existiert nicht**; Strom fließt nur über die Pull-up-Widerstände.
- **Rückspeisung bei ausgeschalteter Client-Karte (neu gerechnet, `tools/backfeed_estimate.py`, Schätzung):** Annahme: PC und Modul an, Modulausgänge High. Wege nach `+3V3_J5`: Modul-TXD über `R12` (330 Ohm), `R40` (0 Ohm) und `R33` (47 kOhm); Modul-Pin 6 über `R13`, `R44` und `R35` (47 kOhm); Modul-Eingänge (`HOST_RXD`, `HOST_CTS*`) über `R19`/`R32` (10 kOhm) in die 200-kOhm-Pull-ups des Moduls (FT232R-Typ). Ergebnis: je Modulausgang 5 V / 47,33 kOhm = **106 µA** (3,3 V: 70 µA); Summe bei 5-V-Modul **259 µA**, wenn die Client-Karte die Schiene auf 0 V hält; schwimmt die Schiene, steigt sie auf etwa **1,7 V** (3,3-V-Modul: 1,65 V) und es fließen noch etwa 170 µA (3,3-V-Modul: 85 µA); `D4` (rot, `R22` 330 Ohm, mit 330 Ohm neu gerechnet) leuchtet dabei schwach. Mit einem Modul, dessen Eingänge hart (10 kOhm) nach 5 V ziehen (kein FT232R), kämen bis 0,5 mA hinzu (Annahme). **Bewertung:** unkritisch für die Bauteile (Ioff gilt bei 0 V), aber real: *die Betriebs-LED glimmt bei ausgeschalteter Client-Karte*. **unverifiziert:** Verhalten der 74LVC245A bei Schienenspannung zwischen 0 und 1,65 V (unter dem Mindest-VCC, "Data retention" erst ab 1,5 V, Tabelle 5.3) und Verhalten der Client-Schiene `+3.3V` bei ausgeschalteter Karte. Prüfung: Karte aus, Modul an, Spannung an `TP2` messen.

## 5. LEDs (D2 TX grün, D3 RX gelb, D4 Betrieb rot)

**Signale (abgeleitet):** `LED_TX` (EXP10, J1 Pin 25) und `LED_RX` (EXP11, J1 Pin 27) kommen **direkt vom FPGA** (Ausgänge, `te0725_s100_client_rev2.xdc` Zeilen 167 und 168: `E1`, `D2`, LVCMOS33) über `R20`/`R21` (330 Ohm) an die Anoden, Kathoden an `0V`. `D4` liegt über `R22` (330 Ohm) an `+3V3_J5`. Die Treiberstärke steht in der XDC nicht (Vorgabe von Vivado für LVCMOS33: 12 mA, **unverifiziert**); der Vorwiderstand begrenzt den Strom weit darunter.

**Rechnung (Schätzung, Flussspannungen sind übliche Erfahrungswerte, die Stückliste legt keine konkrete LED fest):** I = (3,3 V - Uf) / R:

| LED-Typ (Uf bei wenigen mA) | 1 kOhm | 680 Ohm | 470 Ohm | 330 Ohm |
|---|---|---|---|---|
| rot, AlGaInP (1,8 V) | 1,5 mA | 2,2 mA | 3,2 mA | 4,5 mA |
| gelb (2,0 V) | 1,3 mA | 1,9 mA | 2,8 mA | 3,9 mA |
| grün GaP/AlGaInP (2,1 V) | 1,2 mA | 1,8 mA | 2,6 mA | 3,6 mA |
| **grün InGaN (3,0 V)** | **0,3 mA** | 0,4 mA | 0,6 mA | 0,9 mA |

**Entscheidung (Auftraggeber): `R20`, `R21`, `R22` sind 330 Ohm** (vorher 1 kOhm; die anderen 1-kOhm-Widerstände sind unverändert). Strom bei 3,3 V: rote LED (Uf 1,9 V angenommen) (3,3 V - 1,9 V) / 330 Ohm = **4,2 mA**; grüne LED (Uf 3,0 V angenommen, InGaN) (3,3 V - 3,0 V) / 330 Ohm = **0,9 mA**. Der LED-Typ ist weiter nicht festgelegt. Die Tabelle oben zeigt die Spalten für andere Widerstandswerte als Vergleich.

## 6. ID-EEPROM 24LC02B (U3)

**Geprüft (MC-02):** Pinbelegung PDIP-8 (S. 1, Tabelle S. 11): 1 A0, 2 A1, 3 A2, 4 VSS, 5 SDA, 6 SCL, 7 WP, 8 VCC. **A0, A1, A2 sind "Not Connected"** ("not used by the 24XX02", S. 1 und S. 11). Steuerbyte `1010` plus **drei "don't care"-Bits** (S. 6): der Baustein antwortet auf **0x50 bis 0x57**; kein anderer I2C-Teilnehmer darf in diesem Bereich liegen. `WP` an VCC sperrt Schreiben im gesamten Speicher, Lesen frei (S. 11): `R53` (0 Ohm, bestückt) nach `+3V3_J5` = geschützt; `R52` (nach `0V`, DNP) = beschreibbar. **Stimmt.** VCC 2,5 bis 5,5 V (24LC02B), **Takt bis 400 kHz** (Tabelle auf S. 1; Tabelle 1-2, Nr. 1, S. 3); der frühere Vermerk "100 kHz" war zu streng. Pegel (Tabelle 1-1, S. 2): VIH 0,7 VCC (2,31 V bei 3,3 V), VIL 0,3 VCC (0,99 V), VOL höchstens 0,40 V bei 3 mA (bei VCC = 2,5 V). Anstiegszeit (Tabelle 1-2, Nr. 4, S. 3): höchstens 300 ns bei 2,5 bis 5,5 V. Pull-up-Hinweis (S. 11): "typical 10 kOhm for 100 kHz, 2 kOhm for 400 kHz".

**Schaltung (abgeleitet):**

- `SDA`/`SCL` gehen **ohne Puffer** über `R26`/`R25` (100 Ohm) an den EEPROM, die Pull-ups `R24`/`R23` (4,7 kOhm nach `+3V3_J5`) liegen auf der EEPROM-Seite (`SDA_U`/`SCL_U`). **Richtig** (SDA ist bidirektional und darf nicht durch einen einseitigen Puffer laufen). Wegen der 100 Ohm erhält der FPGA den EEPROM-Low-Pegel unverfälscht; beim Treiben durch den FPGA fallen am Pull-up-Strom (0,7 mA) 0,07 V über 100 Ohm ab (gegen VIL 0,99 V).
- Anstiegszeit: 0,8473 x R x C (30 bis 70 Prozent, Definition der I2C-Spezifikation, **nicht geprüft**) mit 4,7 kOhm und geschätzten 100 pF etwa 0,4 µs: für 100 kHz ausreichend, für 400 kHz (300 ns) zu langsam (bräuchte C unter etwa 75 pF). **Empfehlung:** I2C mit höchstens 100 kHz betreiben (Profil-Loader). Die Gesamtkapazität ist **unverifiziert** (Messung an `TP5`/`TP6`).

## 7. Fertigungsprüfung für PCBWay (Rev. 1)

PCBWay-Angaben (Seite "capabilities", 20.12.2026; Normalprozess, Außenlage 35 µm): Leiterbahn/Abstand **>= 5/6 mil (0,127/0,152 mm)**; Bohrer 0,15 bis 6,0 mm (unter 0,2 mm Aufpreis); Restring **>= 0,15 mm (6 mil)**; Lochabstand Bauteilloch **>= 16 mil (0,406 mm)**, Via (<= 0,45 mm) **>= 11 mil (0,28 mm)**; Lochtoleranz **PTH +/-0,08 mm, NPTH +/-0,05 mm**; Leiterbahn zum Platinenrand **>= 0,25 mm** (Fräsen); Lötstopp-Öffnung **>= 2 mil** (Tabelle Nr. 23), Lötstoppbrücke grün **>= 4 mil (0,10 mm)**; Schrift: Strichbreite **>= 0,15 mm**, Höhe **>= 0,8 mm**, Verhältnis 1:5 am besten; SMD-Padbreite >= 12 mil (0,3 mm); Größe bis 600 x 1200 mm, Dicke 0,2 bis 3,2 mm, Außenmaß-Toleranz +/-0,2 mm.

Geometrie der Platine (mit `pcbnew` und `kicad-cli pcb drc` gemessen):

| Prüfpunkt | Platine | Ergebnis |
|---|---|---|
| Abmessung, Dicke, Lagen | 90 x 60 mm (Koordinaten 100 bis 190 / 80 bis 140), 1,6 mm, 2 Lagen | in Ordnung |
| Leiterbahnbreite | 0,25 mm (475 Stück), 0,40 mm (82 Stück) | in Ordnung |
| Abstand Kupfer/Kupfer | Netzklasse 0,2 mm; DRC 0 Verstöße | in Ordnung (>= 0,152 mm) |
| Bohrungen | Via 0,4 mm Bohrung / 0,8 mm Pad (161 Stück); PTH 1,0 mm (70), 0,8 mm (10), 0,9 mm (6), 1,1 mm (2), 3,2 mm (2, J4-Haltebohrungen); NPTH 3,2 mm (4, Montage) | in Ordnung |
| Restring | Via 0,20 mm; PTH kleinster Wert **0,30 mm** (J4, Pad 1,6 mm / Bohrung 1,0 mm) | in Ordnung (>= 0,15 mm) |
| Lochabstand | kleinster Abstand Bauteilloch-Bauteilloch 1,20 mm; Via beteiligt 0,68 mm (Rand zu Rand) | in Ordnung |
| Stiftleisten-Loch | Bohrung 1,0 mm minus 0,08 mm = 0,92 mm; Stift 0,64 mm quadratisch hat die Diagonale 0,905 mm | in Ordnung, Reserve nur **0,015 mm** (Standardwert von KiCad; bei klemmenden Stiften Bohrung 1,05 mm) |
| Kupfer zum Rand | Regel 0,5 mm, DRC ohne Verstoß | in Ordnung (>= 0,25 mm) |
| Lötstoppbrücke | DRC mit Mindestbrücke 0,1016 mm und Öffnungsaufweitung 0,05 mm: 0 Verstöße (Nachweis der Prüfwirkung: mit Testwert 0,9 mm meldet derselbe Lauf 199 Brücken) | in Ordnung |
| Lötstopp-Öffnung | Platinendatei: Aufweitung `0` (Öffnung = Pad), Mindestbrücke `0` | **Hinweis:** PCBWay nennt "Öffnung >= 2 mil" (0,05 mm). Ob die CAM-Vorbereitung 0,05 mm zugibt, ist **unverifiziert**. Ein Wert 0,05 mm ist nach DRC ohne Brückenverstoß möglich, **nicht geändert** (Entscheidung offen) |
| Silk-Schrift | 76 Texte 0,8 mm / 0,15 mm Strich; 10 Texte 1,0 mm / 0,15 mm; 16 Texte 0,9 mm / 0,18 mm; 1 Text 1,0 mm / 0,18 mm; 1 Text 1,2 mm / 0,2 mm | in Ordnung (Verhältnis 1 : 5 bis 1 : 5,3) |
| Silk-Linien | 352 Linien, alle 0,15 mm | in Ordnung |
| Silk über Pad | Gerber mit `--subtract-soldermask` erzeugt; DRC `silk_over_copper` 0 | in Ordnung |
| Silk am Rand | Umriss des DB9 `J4` (Buchse): die Silk-Linien (0,15 mm breit) laufen von y = 129,44 bis y = 139,92 und enden damit an der unteren Platinenkante (Kante bei y = 140, Linienende 139,995): bei x = 150,055 und x = 181,025 (KiCad-Koordinaten, Eckpunkte (150,06 / 139,92) und (181,03 / 129,44)) stoßen sie an die Kante, **überschreiten sie aber nicht**; DRC ohne Verstoß. Das Gehäuse des DB9 ragt dagegen gewollt über die Kante: F.Fab-Umriss bis y = 146,55 (vorher mit Stecker 146,38) und F.Courtyard-Rechteck x = 149,53 bis 181,53, y = 128,91 bis 147,09 (vorher bis 146,94), also etwa 7,1 mm (vorher 6,9 mm) über die Kante; Pads und Haltebohrungen liegen innerhalb der Platine (Pad-Kupfer bis y = 135,84, Haltepads bis y = 134,50) | **Hinweis**, harmlos (der Gehäuseteil außerhalb steht über die Platine hinaus, wie bei jedem Winkel-D-Sub); die Buchse liegt 0,15 mm tiefer außerhalb als der Stecker, sonst unverändert |
| Silk-Titelzeilen | Texte bei (145,0 / 81,8) und (145,0 / 83,55) unterschreiten bei verschärfter Regel den Abstand 0,15 mm | **Hinweis**, rein kosmetisch |
| Referenzen nur auf F.Fab (nicht im Bestückungsdruck) | 8 von 88 Bauteilen (vorher 9; `R26` steht jetzt gedreht auf der Silk): `R44` (131,0 / 129,5), `R35` (132,5 / 124,5), `R36` (135,0 / 124,5), `D3` (150,1 / 108,5), `R48` (163,0 / 125,0, DNP), `R11` (160,5 / 125,0), `R38` (156,0 / 105,0), `R22` (147,6 / 116,0) (KiCad-Koordinaten, Bauteilmitte) | Hinweis, siehe unten |

**Referenzen nur auf F.Fab:** Diese Lage geht nicht in die Fertigungsdateien für den Bestückungsdruck. Für Bestückung durch PCBWay reichen Stückliste und Bestückungsdatei (Referenzen stehen in der Stückliste); zum Handlöten fehlt die Beschriftung; dafür den Schaltplan-Plan oder `output/s100-j5-serial-adapter-bom.csv` verwenden. Vorschlag (nicht umgesetzt): Layout lockern (Neurouten nötig).

**Nicht geprüft (unverifiziert):** (1) Gerber-Dateien in einem Gerber-Betrachter (nur Geometrie in `pcbnew`/`kicad-cli` geprüft; PCBWay bietet einen Online-Betrachter, lokal `gerbv`); (2) die DFM-Prüfung von PCBWay beim Hochladen; (3) MPN für den Bestückungsservice (Stückliste enthält nur allgemeine Beschreibungen).

## 8. Offene Punkte (unverifiziert) und wie man sie prüft

| Nr. | Punkt | Prüfschritte |
|---|---|---|
| 1 | Klemmverhalten des ESD-Arrays mit offenem VCC-Pin bei 8 kV | Nexperia-Anwendungsunterstützung fragen oder IEC-61000-4-2-Test; im Heimgebrauch verzichtbar |
| 2 | USB-RS-232-Adapter und gerades DB9-Kabel | Adapter muss echte RS-232-Pegel liefern, nicht TTL; Kabel 1:1, Stecker am Adapterende in die Buchse `J4` |
| 3 | DB9-Belegung gegen die Norm TIA-232 und Passung des gekauften Steckers | Norm (kostenpflichtig) oder Datenblatt des gekauften DB9 |
| 4 | LED-Typ und Helligkeit | Datenblatt der gekauften LED (Uf und Lichtstärke bei 2 mA) |
| 5 | Verhalten der Schiene `+3V3_J5` bei ausgeschalteter Client-Karte | Messung an `TP2` mit angestecktem Modul |
| 6 | Pegel `RXD1` (VOH des Moduls gegen VIH 2,0 V) | Oszilloskop an `TP4` |
| 7 | I2C-Anstiegszeit und Takt | Oszilloskop an `TP5`/`TP6`, Takt höchstens 100 kHz |
| 8 | Lötstopp-Aufweitung, Gerber-Ansicht, MPN für Bestückung | PCBWay-Upload und DFM-Bericht abwarten |
