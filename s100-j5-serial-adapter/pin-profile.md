# J5-Profil "serial v1": Pinbelegung der Erweiterungsbuchse

Teil der Spezifikation des Seriell-Adapters, Übersicht in [README.md](README.md).
Maschinenlesbare Fassung der Tabelle: [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv).

Abkürzungen (bei Erstnennung erklärt): **J5** = Bezeichnung des 2x20-Wannensteckers (Stiftleiste mit Schutzkragen, 2,54 mm Raster) auf der Client-Platine, Wert "Expansion"; **EXP0..EXP15** = die 16 Netznamen der freien FPGA-Leitungen; **FPGA** = Field Programmable Gate Array (frei programmierbarer Logikbaustein); **UART** = Universal Asynchronous Receiver/Transmitter (Funktion/Baustein für die asynchrone serielle Schnittstelle); **TXD/RXD** = Transmit/Receive Data (Sende-/Empfangsdaten); **RTS/CTS** = Request/Clear To Send (Hardware-Flusskontrolle); **DTR/DSR** = Data Terminal Ready/Data Set Ready (Bereitschaftsleitungen); **I2C** = Inter-Integrated Circuit (Zweidraht-Bus aus Takt SCL und Daten SDA); **EEPROM** = Electrically Erasable Programmable Read-Only Memory (elektrisch löschbarer Festwertspeicher); **LVCMOS33** = Low-Voltage CMOS mit 3,3 V (Pegelstandard der FPGA-Bank); **XDC** = Xilinx Design Constraints (Pin- und Timing-Vorgaben für Vivado); **MRCC** = Multi-Region Clock-Capable (taktfähiger FPGA-Pin); **ESD** = Electrostatic Discharge (elektrostatische Entladung); **OD** = Open Drain (Ausgang zieht nur nach Masse, High liefert ein Pull-up); **DCD** = Data Carrier Detect (Träger erkannt, Modemleitung); **VI** = Vectored Interrupt (Prioritäts-Unterbrechungsleitungen `VI0*` bis `VI7*` des S-100-Busses); **DNP** = Do Not Populate (nicht bestücken); **SIO-2** = IMSAI-Seriellkarte mit zwei 8251; **PIC-8** = IMSAI-Karte für Prioritäts-Interrupt und Uhr.

## 1. Geprüfte Grundlage (Pinnummern)

Die Pinzuordnung wurde auf dieser VM unabhängig neu geprüft: `kicad-cli sch export netlist` (KiCad 10.0.9) auf `s100-bus-client/s100-bus-client.kicad_sch`, danach Auswertung aller Knoten von `J5`. Zusätzlich `pcbnew` (Python) auf `s100-bus-client.kicad_pcb` für die Pad-Koordinaten.

- Pin 1 = `+5V`, Pin 3 = `+3.3V`, Pins 5, 7, ..., 35 = `EXP0` ... `EXP15` (Regel: **J5-Pin = 5 + 2 x n**), alle geraden Pins 2..40 und die Pins 37 und 39 = `0V`. Das stimmt mit dem Bericht `j5-mio-sio-discovery.md` überein, es gibt **keine Abweichung**.
- Pro Signal: Ball und Modulleiste stammen aus `s100-bus-client-fpga/te0725_s100_client_rev2.xdc`, Zeilen 134-149 (Ausgabe des Prüfskripts, alle 16 Zeilen mit dem Netz im Schaltplan übereinstimmend).
- Lage auf der Platine (aus `pcbnew`): Pin 1 bei (75,87 / 30,15) mm, Pin 2 bei (75,87 / 27,61) mm, Pin 39/40 bei x = 124,13 mm. Die geraden Pins (Masse) liegen also zur Platinenoberkante (y = 22,86 mm), die ungeraden (Signale) zur Platinenmitte hin. Die Kodierkerbe des Schutzkragens liegt nach dem Footprint auf der Seite der ungeraden Pins, mittig (x ca. 98 bis 102 mm); die Footprint-Lage ist geprüft, die Zuordnung zur realen Kerbe des gekauften Steckers ist **nicht geprüft** (Hersteller unbekannt, es gibt keine Teilenummer in der Stückliste).

Namensregel: Dieses Dokument nennt den Stecker der Client-Karte immer "Client-J5". Der Bus-Master hat ebenfalls ein `J5` (2x08, CP-A-Kabeladapter) und darf damit nicht verwechselt werden.

## 2. Das J5-Profil-Konzept

Ein **J5-Profil** ist ein Vertrag zwischen FPGA-Bitstream und Adapterkarte: Es legt für alle 16 `EXPn`-Leitungen Name, Richtung, aktiven Pegel, Ruhezustand und Pull-Widerstände fest. Jeder Adapter trägt sein Profil im ID-EEPROM (siehe Abschnitt 5). Spätere Adapter (Parallel-Port, PIC-8, MIO-artig) bekommen eigene Profile, **müssen aber die Kernsignale an denselben Stellen behalten**, damit das FPGA jede Karte vor dem Einschalten der Ausgänge identifizieren kann:

| Kernsignal (in jedem Profil gleich) | EXPn | J5-Pin | Zweck |
|---|---|---|---|
| `SCL` | EXP8 | 21 | I2C-Takt, ID-EEPROM |
| `SDA` | EXP9 | 23 | I2C-Daten, ID-EEPROM |
| `ADP_OE_N` | EXP6 | 17 | Freigabe der Adapterpuffer, aktiv Low (Adapter zieht per Pull-up auf "gesperrt") |

Alle übrigen 13 Leitungen sind profilabhängig. Regel für das FPGA: **Alle `EXPn` bleiben Eingänge (hochohmig), bis die ID gelesen und das Profil bekannt ist.** Erst danach setzt das FPGA die profilgerechten Richtungen und zieht `ADP_OE_N` auf Low. Das schützt gegen Fehlstecken (zum Beispiel ein Parallel-Adapter mit Ausgängen auf Pins, an denen das Serienprofil Ausgänge treibt).

## 3. Profil "serial v1" (Profilnummer 0x01)

Sicht: **FPGA**. Richtung "out" = FPGA treibt, "in" = FPGA liest. Pegel: 3,3 V LVCMOS33 (Bank 35, nicht 5-V-tolerant). Aktiv-Low-Signale tragen das Suffix `_N` (Repository-Konvention für VHDL-Ports, zum Beispiel `f_reset_n`; im Schaltplan als `*`).

| Signal (VHDL) | J5-Pin | EXPn | Richtung (FPGA) | Aktiv | FPGA-Ball | Modulleiste | Beschreibung |
|---|---|---|---|---|---|---|---|
| `TXD1` | 5 | EXP0 | out | High (Ruhe High = Mark) | K2 | J4-4 | Kanal 1, Sendedaten |
| `RXD1` | 7 | EXP1 | in | Ruhe High | H2 | J4-8 | Kanal 1, Empfangsdaten |
| `RTS1_N` | 9 | EXP2 | out | Low | K1 | J4-3 | Kanal 1: FPGA kann empfangen (zum Host-CTS) |
| `CTS1_N` | 11 | EXP3 | in | Low | F4 | J4-10 | Kanal 1: Host erlaubt Senden (v1: Firmware darf ignorieren) |
| `AUX_RSV` | 13 | EXP4 | z (reserviert) | - | E3 | J4-12 | Reserve, taktfähiger Pin (MRCC), v1 nicht verbunden; als Name für später **`DCD1_N`** (Data Carrier Detect, Eingang, aktiv Low) vorgemerkt, siehe Abschnitt 7 |
| `DSR1_N` | 15 | EXP5 | in | Low | G2 | J4-7 | Kanal 1: Host-Terminal bereit (DTR vom PC) |
| `ADP_OE_N` | 17 | EXP6 | out | Low | F3 | J4-9 | Kern: Puffer freigeben |
| `ADP_INT_N` | 19 | EXP7 | in (Open Drain am Adapter) | Low | D3 | J4-11 | Attention/Unterbrechung vom Adapter, v1 ungenutzt |
| `SCL` | 21 | EXP8 | out (Open Drain nachbilden) | - | J3 | J4-13 | Kern: I2C-Takt |
| `SDA` | 23 | EXP9 | in/out (Open Drain nachbilden) | - | G1 | J4-15 | Kern: I2C-Daten |
| `LED_TX` | 25 | EXP10 | out | High | E1 | J4-17 | LED Senden |
| `LED_RX` | 27 | EXP11 | out | High | D2 | J4-19 | LED Empfangen |
| `TXD2` | 29 | EXP12 | z (reserviert) | High | C2 | J4-21 | Kanal 2 (später) |
| `RXD2` | 31 | EXP13 | z (reserviert) | High | A1 | J4-23 | Kanal 2 (später) |
| `RTS2_N` | 33 | EXP14 | z (reserviert) | Low | B3 | J4-25 | Kanal 2 (später) |
| `CTS2_N` | 35 | EXP15 | z (reserviert) | Low | A3 | J4-27 | Kanal 2 (später) |
| `+5V` | 1 | - | - | - | - | - | Versorgung aus der Client-Karte (7805), Adapter v1 **verbindet ihn nicht** |
| `+3.3V` | 3 | - | - | - | - | - | Versorgung aus der Client-Karte (LM1117) |
| `0V` | 2, 4, ..., 40, 37, 39 | - | - | - | - | - | Masse (22 Pins) |

VHDL-Adoption (später, nicht Teil dieses Auftrags): `exp(0)` = `TXD1` usw. als Slices eines 16-Bit-Vektors; die Reihenfolge `EXP0..EXP15` entspricht dem XDC (`exp[0]` bis `exp[15]`).

### 3.1 Begründung der Belegung

- **Reihenfolge:** Kanal-1-Signale zuerst (Pin 5..15). Kern-Signale stehen in der Mitte (Pin 17..23). LEDs und Kanal 2 hinten. Zwischen allen Signalleitern liegt im Flachbandkabel ein Masseleiter (gerade Pins), das ist die Standardverschaltung eines Flachbandkabels.
- **Modemleitungen:** `RTS1_N`/`CTS1_N` sind begründet: Ein 8080 mit 2 MHz kann bei 115200 Baud nur mit Puffer und Pausen mithalten (README, Abschnitt "Risiken"), `RTS1_N` meldet dem Host "Puffer voll". `DSR1_N` bekommt das DTR-Signal des PCs: damit kann das Host-Skript dem FPGA "Terminal bereit" melden (im 8251-Statusregister ist ein DSR-Bit vorhanden, **unverifiziert, aus dem Gedächtnis**). `DTR`/`RI` als eigene Leitungen sind **nicht** begründet. `DCD` (Data Carrier Detect, Träger erkannt) hat in v1 keinen Kanal-1-Nutzen, bekommt aber den freien Platz EXP4 als Vormerkung für einen späteren SIO-2-Steuerport 08h (Abschnitt 7).
- **Zwei LEDs:** vom FPGA getrieben (330 Ohm, etwa 4,2 mA bei roter und 0,9 mA bei grüner LED, siehe Adapter-README), unabhängig von Puffern.
- **Taktfähige Pins:** EXP3 und EXP4 sind MRCC. EXP3 trägt in v1 `CTS1_N`. EXP4 bleibt in v1 unbenutzt (`AUX_RSV`) und ist für `DCD1_N` vorgemerkt (Abschnitt 7); damit ist **kein** Pin mehr als Reserve für einen externen Takt frei. Ein Baudratentakt aus 100 MHz benötigt keinen externen Takt.
- **Reserve:** v1 verbraucht alle 16 Leitungen (15 belegt, 1 Reserve). EXP4 ist die einzige freie Leitung und für `DCD1_N` vorgemerkt. Ein weiteres Signal (zum Beispiel ein zweites Kanal-DSR) gibt es nicht ohne Profil-Änderung.

### 3.2 Pegel, Serienwiderstände, Pull-ups

Gilt für **alle** Leitungen: Bank 35 ist laut Repository auf 3,3 V gelegt (Brücke am TE0725-Modul, laut `port-plan.md`; **Modul-Schaltplan nicht im Repository, nicht geprüft**). Die Client-Karte hat auf den `EXPn` **keine** Serienwiderstände, keinen ESD-Schutz und keine Pull-ups (aus dem Netzlisten-Export bestätigt: J5 hängt nur an `EXPn`, `0V`, `+3.3V`, `+5V`).

| Signal | Maßnahme auf dem Adapter | FPGA (XDC-Vorschlag, gehört dem XDC-Bearbeiter) |
|---|---|---|
| `TXD1`, `RTS1_N`, `TXD2`, `RTS2_N` | 220 Ohm in Reihe direkt am Puffereingang (U2). Kein Pull-up nötig (Puffer ist gesperrt, solange `ADP_OE_N` High ist) | `LVCMOS33`, Vorschlag `SLEW SLOW`, `DRIVE 4` (unverifiziert, Vivado-Standard ist 12 mA schnell) |
| `RXD1`, `CTS1_N`, `DSR1_N`, `RXD2`, `CTS2_N` | 220 Ohm am Pufferausgang (U3) und 10 kOhm Pull-up nach `+3.3V` (definierter Zustand bei gesperrtem Puffer: Mark/inaktiv) | `PULLUP true` (für Betrieb ohne Adapter) |
| `ADP_OE_N` | 10 kOhm Pull-up nach `+3.3V` auf dem Adapter (gesperrt, solange das FPGA nicht konfiguriert ist oder keinen gültigen Adapter erkennt), 220 Ohm Reihenwiderstand zum Puffer-Anschluss `OE` | normaler Ausgang |
| `ADP_INT_N` | 10 kOhm Pull-up nach `+3.3V` auf dem Adapter, Open-Drain-Quelle | `PULLUP true` |
| `SCL`, `SDA` | 4,7 kOhm Pull-up nach `+3.3V` auf dem Adapter, 100 Ohm in Reihe am EEPROM | Ausgang nur 0/Z (Open-Drain-Nachbildung), `PULLUP true` für Betrieb ohne Adapter |
| `LED_TX`, `LED_RX` | 330 Ohm in Reihe zur LED nach `0V` | normaler Ausgang |
| `AUX_RSV` (später `DCD1_N`) | nicht verbunden (Prüfpad optional) | Eingang (hochohmig, kein Treiber) |

### 3.3 Welche Signale dürfen offen bleiben ("unbeschaltet am Adapter")

| Zustand | Auswirkung | Sicher? |
|---|---|---|
| Kein Adapter gesteckt (alle EXPn offen) | FPGA-Eingänge schwimmen ohne Pull-up. Mit `PULLUP true` sind `RXD1`, `CTS1_N`, `DSR1_N`, `ADP_INT_N`, `SCL`, `SDA` definiert. Der I2C-ID-Lesevorgang liefert kein ACK = "kein Adapter". | ja, wenn das FPGA bis dahin alle `EXPn` als Eingang lässt |
| `AUX_RSV`, Kanal-2-Signale offen | v1 treibt sie nie (Eingang/Z) | ja |
| `CTS1_N`, `DSR1_N` am Adapter offen | Pull-up am Adapter: inaktiv. Firmware darf `CTS1_N` nicht erzwingen | ja |
| `ADP_INT_N` offen | Pull-up: kein Ereignis | ja |
| `SCL`/`SDA` offen | Kein EEPROM = kein ACK. Adapter ohne ID bleibt gesperrt (`ADP_OE_N` High) | ja, aber dann nutzt der Adapter nichts |
| `ADP_OE_N` offen (nicht verbunden) | Adapter bleibt wegen Pull-up gesperrt | ja (fail-safe) |
| `+5V` (Pin 1) offen | v1 braucht ihn nicht | ja (beabsichtigt) |
| `0V`-Pins | **nie** offen: mindestens Pin 2 (und alle anderen) durchverbinden | nein |

## 4. Elektrische Eckwerte je Richtung

- **FPGA nach Adapter** (`TXD1`, `RTS1_N`, `ADP_OE_N`, `LED_*`): Ausgangsspannung 3,3 V, Strom über 220 Ohm/330 Ohm/1 kOhm begrenzt (kleiner 15 mA im Fehlerfall bei Kurzschluss nach Masse an der Pufferseite: 3,3 V / 220 Ohm = 15 mA).
- **Adapter nach FPGA** (`RXD1`, `CTS1_N`, `DSR1_N`, `ADP_INT_N`): Pufferausgang 3,3 V über 220 Ohm, höchster Pegel 3,3 V (Puffer wird aus der J5-3,3-V-Schiene versorgt, kann also nie höher). Das ist der Kern der Schutzidee.
- **Bidirektional Open-Drain** (`SDA`): FPGA und EEPROM ziehen nach Masse. High liefert der 4,7-kOhm-Pull-up auf der Adapterkarte.
- **Flankenzeiten:** Leiterbahnen auf der Client-Karte 79 bis 98 mm, Flachbandkabel nach Empfehlung höchstens 30 cm. UART bei 115200 Baud (Bitzeit 8,7 us) und I2C mit 100 kHz sind dafür unkritisch. Schnelle Takte (SPI über 20 MHz) sind mit diesem Weg **nicht** ausgelegt.

## 5. Identifikation: ID-EEPROM (I2C-Adresse 0x50)

Vorschlag (Format noch nicht verabschiedet): 24xx02 (256 Byte), Adresse 7 Bit 0x50 (A0, A1, A2 auf Masse). Der Schreibschutz-Pin (WP) ist auf dem Adapter über eine Lötbrücke mit `+3.3V` (geschützt) oder `0V` (beschreibbar) verbunden, Standard geschützt.

| Offset | Länge | Inhalt |
|---|---|---|
| 0x00 | 4 | Magic `4A 35 49 44` = ASCII `J5ID` |
| 0x04 | 1 | Format-Version des Eintrags (1) |
| 0x05 | 1 | Profilnummer (0x01 = serial v1; 0x02 Parallel, 0x03 PIC-8, 0x04 MIO-artig sind nur Platzhalter, noch nicht definiert) |
| 0x06 | 1 | Profil-Revision (v1 = 1) |
| 0x07 | 1 | Hardware-Revision des Adapters |
| 0x08 | 2 | Merkmale (Bit 0 Kanal 1, Bit 1 Kanal 2 bestückt, Bit 2 RS-232 bestückt, Bit 3 Pufferstufe vorhanden, Bit 4 `DSR1_N` verdrahtet) |
| 0x0A | 2 | Reserviert (0) |
| 0x0C | 4 | Seriennummer |
| 0x10 | 1 | Prüfsumme CRC-8 (Polynom 0x07, Startwert 0) über die Bytes 0x00..0x0F |

Ohne EEPROM-Auswertung im FPGA funktioniert der Adapter trotzdem, wenn die Firmware `ADP_OE_N` fest auf Low legt (Bitstream-Option). Die ID-Auswertung ist eine Firmware-Aufgabe für später. Offen: Pull-up-Wirkung des FPGA vor der Konfiguration (Zustand der Pins bis zum Ende der Konfiguration ist laut Bericht R10 unbekannt, `PUDC_B` des Moduls ungeprüft). Dafür ist `ADP_OE_N` per Pull-up auf dem Adapter auf "gesperrt" gelegt.

## 6. Nicht entschieden (Zeichen: offene Punkte)

- Ob das FPGA-seitige Verhalten von `DSR1_N` (DTR vom PC) einen Reset des Rechners auslösen darf (Arduino-Trick). Empfehlung: nein in v1 (nur Statusbit), siehe README, Fragen.
- Ob `CTS1_N` in der Firmware ausgewertet wird. Empfehlung: abschaltbar per Generic, Standard aus.

## 7. Port 08h (SIO-2 Steuerport): vorbereitet, nicht implementiert

**Entscheidung des Auftraggebers:** Der Port 08h der SIO-2 (bei Board-Adresse 00h) wird in der VHDL-Personality **vorerst weggelassen**. Weder VHDL (`personality_sio2.vhdl`, `usart8251.vhdl`, `s100_client_main.vhdl`) noch die Simulation enthalten Register, Interrupt-Freigaben, TxEMPTY oder SYNDET dieses Ports; es gibt dafür kein Testszenario. Die Hardware hält die dafür nötigen Signale erreichbar, damit der Port später ohne neue Platine ergänzt werden kann. Pinbelegung, Ball-Zuordnung (XDC) und Profil bleiben unverändert.

Was das Handbuch (IMSAI SIO-2 Rev. 3, gedruckte Seitenzahlen, PDF-Seite = gedruckte Seite + 6) über den Port sagt, nur als Verweis: Adressbit A3 wählt den Steuerport (S. 9-21, 9-22). Lesen: Bit 2/6 = Carrier Detect Kanal A/B, Bit 3/7 = CTS Kanal A/B, Bit 0, 1, 4, 5 immer 1 (S. 9-21, 9-22). Schreiben: Bit 0/4 = Interrupt-Freigabe Kanal A/B, Bit 1/5 = Carrier-Detect-Ausgabe Kanal A/B, Bit 2, 3, 6, 7 ohne Funktion (S. 9-21, 9-22). Der Interrupt entsteht aus ODER von TxRDY, TxEMPTY, RxRDY und SYNDET (S. 9-21, 9-22).

| Signal | Erreichbar? | Weg (Netz, Bauteil, Pin) | Richtung, aktiver Pegel | Änderung durch diese Vorbereitung |
|---|---|---|---|---|
| Interrupt-Ausgang (`VI0*` bis `VI7*`) | **ja**, nicht über J5 | Client-Karte: FPGA-Port `f_vi_n[7:0]` an `J3-48, J3-47, J3-43, J3-41, J3-38, J3-39, J3-42, J3-40` (Bälle `M2, M3, M1, N1, R1, R2, N2, P2`) nach Netz `F_VI0*..F_VI7*`, über `Q5..Q12` (Open-Collector-Stufe) auf `VI0*..VI7*` an Bus-Pins 4 bis 11 (`P1`) | FPGA treibt (Open Collector), aktiv Low | keine (Netzliste der Client-Karte geprüft, siehe unten) |
| CTS (Clear To Send, Sendeerlaubnis vom Host) | **ja** | `CTS1_N` = EXP3 = J5-Pin 11 = Ball `F4`; auf dem Adapter `J1-11`, `R6` (220 Ohm), `U2` (Puffer Host zu FPGA), `CTS1_H*`; Quelle: MAX3232-Empfänger über `R43` (bestückt). Modul-Pin 6 über `R45` bleibt unbestückt. Ohne Gegenstelle hält Pull-up `R34` den Eingang High. Siehe README 3.4 | Eingang, aktiv Low | keine |
| Carrier Detect (`DCD1_N`) | **nein, in v1 nicht verdrahtet**; Pin EXP4 ist dafür vorgemerkt | `J1-13` = EXP4 = Ball `E3` hat auf dem Adapter **keine Verbindung** (Netz `unconnected-(J1-Pin_13-Pad13)`). `J4` Pin 1 (DB9 DCD) ist ebenfalls unverbunden, und der `U4` (MAX3232) hat nur zwei Empfänger, beide belegt (RXD, CTS), also **keinen freien RS-232-Empfänger** für DCD | vorgemerkt: Eingang (FPGA), aktiv Low | Nur die Namens-Vormerkung (`AUX_RSV` bleibt im CSV, siehe unten); **kein** Schaltplan- oder Platinenwechsel |
| Freie EXP-Pins | **keiner mehr frei** | Nach der Vormerkung von EXP4 sind alle 16 Leitungen vergeben oder reserviert (EXP12..15 = Kanal 2, `ADP_INT_N` EXP7 = Attention Adapter zu FPGA) | - | - |

Hinweise zu den Zeilen:

- **Interrupt:** Der Interrupt von Port 08h würde auf die Bus-Leitungen `VI0*..VI7*` gehen (IMSAI-Weg: Steckbrücke im Sockel D3 wählt die Leitung, S. 9-30, 9-31; Kanalausgang A = Pin 12, B = Pin 13 des Sockels, S. 9-30). Das ist **nicht** `ADP_INT_N` (EXP7, Richtung Adapter zu FPGA, v1 ungenutzt) und braucht keinen neuen J5-Pin. Die FPGA-Pads existieren bereits (`f_vi_n`, XDC Zeilen 94 bis 102); die vorhandene Personality benutzt davon über ihre Generics nur eine Leitung für RxRDY/TxRDY. Es fehlt auf der Client-Karte **nichts**. Das Handbuch sagt, dass die Karte mit der PIC-8 zusammenarbeitet (S. 9-1) und alle 8 Prioritätsleitungen am Sockel D3 erscheinen (S. 9-31); wer INTA beantwortet, steht im geprüften Handbuchtext dieser Seiten **nicht** (Annahme des Projekts: die PIC-8).
- **CTS:** Das Handbuch liest CTS über den Steuerport, weil der 8251 den CTS-Zustand nicht über ein Register liefert (S. 9-22). Das FPGA hat `CTS1_N` bereits am Pin EXP3; das Bit 3 von Port 08h bräuchte nur einen Lesepfad im VHDL. Die Handbuchpolarität des Bits 3 steht **nicht im Handbuchtext** (Bit heißt nur "Clear To Send").
- **Carrier Detect:** Das Handbuch nennt Carrier Detect am Steckverbinder (EIA-25-Pin-Nr. 8, Name CF, Flachband-Pin 15, S. 9-23) und im Steuerport (S. 9-21, 9-22). Ob die SIO-2 das Signal liest oder selbst ausgibt, entscheidet die Steckbrücke `BJ` (S. 9-22, 9-29, 9-31). Eine **Ausgabe** (Schreibbit 1/5) bräuchte einen Weg FPGA zu Host; mit EXP4 und dem Eingangspuffer `U2` ist nur **Lesen** (Eingang) vorbereitet. Aktiver Pegel von Bit 2 und 6 sowie des Kanalpegels am Stecker: **nicht im Handbuchtext**.
- **Wie EXP4 später erreichbar wird (nicht umgesetzt):** `U2` hat einen freien Kanal (A6 = Pin 7 mit B6 = Pin 13, B-Eingang liegt auf 0V). Ein neues Adapter-Layout braucht dafür (a) `J1-13` über 220 Ohm an `U2` Pin 7, (b) `DCD1_H*` an `U2` Pin 13 mit 47 kOhm Pull-up nach `+3V3_J5`, (c) eine DCD-Quelle: ein RS-232-Baustein mit mehr als zwei Empfängern oder ein zweiter Empfänger-Baustein am DB9 Pin 1 (nicht ausgewählt, nicht geprüft). Der Schaltplan und die Platine werden dafür **jetzt nicht** geändert (der DB9 wird parallel von DTE auf DCE umgestellt; ob DCD am DB9 ein- oder ausgegeben wird, hängt von dieser Rolle ab und ist dann zu entscheiden).
- **FPGA-Seite:** `exp(4)` bleibt hochohmig, ein Port wird nicht umbenannt, der XDC bleibt unverändert (Ball `E3`).
- **Siehe auch:** README, Abschnitt 3.7.
