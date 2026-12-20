# J5-Profil "serial v1": Pinbelegung der Erweiterungsbuchse

Teil der Spezifikation des Seriell-Adapters, Übersicht in [README.md](README.md).
Maschinenlesbare Fassung der Tabelle: [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv).

Abkürzungen (bei Erstnennung erklärt): **J5** = Bezeichnung des 2x20-Wannensteckers (Stiftleiste mit Schutzkragen, 2,54 mm Raster) auf der Client-Platine, Wert "Expansion"; **EXP0..EXP15** = die 16 Netznamen der freien FPGA-Leitungen; **FPGA** = Field Programmable Gate Array (frei programmierbarer Logikbaustein); **UART** = Universal Asynchronous Receiver/Transmitter (Funktion/Baustein für die asynchrone serielle Schnittstelle); **TXD/RXD** = Transmit/Receive Data (Sende-/Empfangsdaten); **RTS/CTS** = Request/Clear To Send (Hardware-Flusskontrolle); **DTR/DSR** = Data Terminal Ready/Data Set Ready (Bereitschaftsleitungen); **I2C** = Inter-Integrated Circuit (Zweidraht-Bus aus Takt SCL und Daten SDA); **EEPROM** = Electrically Erasable Programmable Read-Only Memory (elektrisch löschbarer Festwertspeicher); **LVCMOS33** = Low-Voltage CMOS mit 3,3 V (Pegelstandard der FPGA-Bank); **XDC** = Xilinx Design Constraints (Pin- und Timing-Vorgaben für Vivado); **MRCC** = Multi-Region Clock-Capable (taktfähiger FPGA-Pin); **ESD** = Electrostatic Discharge (elektrostatische Entladung); **OD** = Open Drain (Ausgang zieht nur nach Masse, High liefert ein Pull-up).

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
| `AUX_RSV` | 13 | EXP4 | z (reserviert) | - | E3 | J4-12 | Reserve, taktfähiger Pin (MRCC), v1 nicht verbunden |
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
- **Modemleitungen:** `RTS1_N`/`CTS1_N` sind begründet: Ein 8080 mit 2 MHz kann bei 115200 Baud nur mit Puffer und Pausen mithalten (README, Abschnitt "Risiken"), `RTS1_N` meldet dem Host "Puffer voll". `DSR1_N` bekommt das DTR-Signal des PCs: damit kann das Host-Skript dem FPGA "Terminal bereit" melden (im 8251-Statusregister ist ein DSR-Bit vorhanden, **unverifiziert, aus dem Gedächtnis**). `DTR`/`RI`/`DCD` als eigene Leitungen sind **nicht** begründet (kein Pin frei, kein Kanal-1-Nutzen).
- **Zwei LEDs:** vom FPGA getrieben (1 kOhm, etwa 1,3 mA, siehe Adapter), unabhängig von Puffern.
- **Taktfähige Pins:** EXP3 und EXP4 sind MRCC. Nur EXP4 bleibt als Reserve (`AUX_RSV`) für einen späteren Takt; EXP3 trägt in v1 `CTS1_N`. Falls ein externer Takt jemals nötig wird, ist nur ein Pin frei. Ein Baudratentakt aus 100 MHz benötigt keinen externen Takt.
- **Reserve:** v1 verbraucht alle 16 Leitungen (15 belegt, 1 Reserve). Ein drittes Signal (zum Beispiel ein zweites Kanal-DSR) gibt es nicht ohne Profil-Änderung.

### 3.2 Pegel, Serienwiderstände, Pull-ups

Gilt für **alle** Leitungen: Bank 35 ist laut Repository auf 3,3 V gelegt (Brücke am TE0725-Modul, laut `port-plan.md`; **Modul-Schaltplan nicht im Repository, nicht geprüft**). Die Client-Karte hat auf den `EXPn` **keine** Serienwiderstände, keinen ESD-Schutz und keine Pull-ups (aus dem Netzlisten-Export bestätigt: J5 hängt nur an `EXPn`, `0V`, `+3.3V`, `+5V`).

| Signal | Maßnahme auf dem Adapter | FPGA (XDC-Vorschlag, gehört dem XDC-Bearbeiter) |
|---|---|---|
| `TXD1`, `RTS1_N`, `TXD2`, `RTS2_N` | 220 Ohm in Reihe direkt am Puffereingang (U2). Kein Pull-up nötig (Puffer ist gesperrt, solange `ADP_OE_N` High ist) | `LVCMOS33`, Vorschlag `SLEW SLOW`, `DRIVE 4` (unverifiziert, Vivado-Standard ist 12 mA schnell) |
| `RXD1`, `CTS1_N`, `DSR1_N`, `RXD2`, `CTS2_N` | 220 Ohm am Pufferausgang (U3) und 10 kOhm Pull-up nach `+3.3V` (definierter Zustand bei gesperrtem Puffer: Mark/inaktiv) | `PULLUP true` (für Betrieb ohne Adapter) |
| `ADP_OE_N` | 10 kOhm Pull-up nach `+3.3V` auf dem Adapter (gesperrt, solange das FPGA nicht konfiguriert ist oder keinen gültigen Adapter erkennt), 220 Ohm Reihenwiderstand zum Puffer-Anschluss `OE` | normaler Ausgang |
| `ADP_INT_N` | 10 kOhm Pull-up nach `+3.3V` auf dem Adapter, Open-Drain-Quelle | `PULLUP true` |
| `SCL`, `SDA` | 4,7 kOhm Pull-up nach `+3.3V` auf dem Adapter, 100 Ohm in Reihe am EEPROM | Ausgang nur 0/Z (Open-Drain-Nachbildung), `PULLUP true` für Betrieb ohne Adapter |
| `LED_TX`, `LED_RX` | 1 kOhm in Reihe zur LED nach `0V` | normaler Ausgang |
| `AUX_RSV` | nicht verbunden (Prüfpad optional) | Eingang |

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

- **FPGA nach Adapter** (`TXD1`, `RTS1_N`, `ADP_OE_N`, `LED_*`): Ausgangsspannung 3,3 V, Strom über 220 Ohm/1 kOhm begrenzt (kleiner 15 mA im Fehlerfall bei Kurzschluss nach Masse an der Pufferseite: 3,3 V / 220 Ohm = 15 mA).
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
