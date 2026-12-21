# J5-Seriell-Adapter ("serial adapter") für die Client-Karte: Entwurfsspezifikation

Stand: 20.12.2026. Status: **Entwurfsdateien (KiCad-10-Projekt: Schaltplan und Platine, Rev. 1) vorhanden, ERC und DRC ohne Befund, Bauteile gegen Primär-Datenblätter geprüft ([datasheet-verification.md](datasheet-verification.md)), aber noch nicht in KiCad am Bildschirm geprüft und nicht für die Fertigung freigegeben** (Abschnitt 6). Branch `rev2-s100-bus-client`. Zielgruppe: Stefan (Auftraggeber). Rev 2 der Client-Karte ist laut Auftraggeber noch nicht bestellt.

Dateien in diesem Ordner:

| Datei | Inhalt |
|---|---|
| [README.md](README.md) | diese Datei: Ziel, Konzept, Stromversorgung, Mechanik, Registermodell, Stand der Entwurfsdateien, offene Fragen |
| [pin-profile.md](pin-profile.md) | J5-Profil "serial v1": Pinbelegung, Pull-ups, ID-EEPROM-Format |
| [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv) | dieselbe Tabelle maschinenlesbar (für VHDL und XDC später) |
| [bom-candidates.md](bom-candidates.md) | USB-Modul-Vergleich, Bauteilliste (auf den Schaltplan Rev. 1 abgeglichen) |
| [datasheet-verification.md](datasheet-verification.md) | Prüfung gegen Primär-Datenblätter (mit Seitenangaben), Prüfung für PCBWay, offene Punkte mit Prüfschritten |
| [risks-and-client-board.md](risks-and-client-board.md) | Risiken, Mängelliste der Client-Karte, Strombudget |
| [test-plan.md](test-plan.md) | Testplan Simulation und Hardware, Anforderungen an den Hex-Lader |
| `s100-j5-serial-adapter.kicad_pro/.kicad_sch/.kicad_pcb` | KiCad-10-Projekt (Schaltplan, Platine 90 x 60 mm), mit Skripten in `tools/` erzeugt (Abschnitt 6) |
| `output/` | ERC-/DRC-Berichte, Netzliste, Stückliste (CSV), Gerber- und Bohrdaten (ohne ZIP) |

Kennzeichnung im Text: **geprüft** = am Repository oder mit `kicad-cli` 10.0.9/`pcbnew` auf dieser VM belegt. **Schätzung** = gerechnet. **unverifiziert** = aus dem Gedächtnis oder nicht prüfbar (Quelle zur Prüfung wird genannt).

Abkürzungen (Erstnennung): **J5** = Bezeichnung des 2x20-Pfostenverbinders (Wannenstecker, 2,54 mm Raster) auf der Client-Karte, Wert "Expansion"; **UART** = Universal Asynchronous Receiver/Transmitter (Baustein bzw. Funktion für die asynchrone serielle Schnittstelle); **USB** = Universal Serial Bus; **TTL** = Transistor-Transistor-Logik (hier: serielle Pegel von 0 V und 3,3 V statt der +/-12 V von RS-232); **RS-232** = serielle Schnittstelle mit +/-3 bis +/-15 V; **ESD** = Electrostatic Discharge (elektrostatische Entladung); **FTDI** = Future Technology Devices International (Chip-Hersteller; "FTDI-Pinout" = 6-poliger Standardstecker für USB-Seriell-Kabel); **FPGA** = Field Programmable Gate Array (programmierbarer Logikbaustein); **XDC** = Xilinx Design Constraints (Pinzuordnung für Vivado); **SIO-2** = IMSAI-Karte mit zwei seriellen Kanälen; **MIO** = IMSAI Multiple Input/Output Karte; **8251** = Intel-UART-Baustein; **I2C** = Inter-Integrated Circuit (Zweidrahtbus); **EEPROM** = elektrisch löschbarer Festwertspeicher; **LED** = Leuchtdiode; **FIFO** = First In First Out (Pufferspeicher); **THT** = Through-Hole Technology (Durchsteckmontage); **SMD** = Surface Mounted Device; **DNP** = Do Not Populate (nicht bestücken); **DCE** = Data Circuit-terminating Equipment (Gerät auf der Modemseite einer RS-232-Verbindung, so wie die IMSAI SIO-2 am Computerende); **DTE** = Data Terminal Equipment (Endgerät, zum Beispiel ein PC); **ERC/DRC** = Electrical/Design Rules Check (Schaltplan-/Leiterplattenprüfung); **PTC** = rücksetzbare Sicherung; **VBUS** = 5-V-Leitung des USB-Kabels; **IDC** = Insulation Displacement Connector (Flachbandstecker); **ROM** = Read-Only Memory; **PHANTOM*** = S-100-Leitung zum Umschalten auf Boot-ROM; **CPU** = Central Processing Unit; **PCBWay** = Platinenhersteller.

## 1. Ziel und Entscheidungen des Auftraggebers

- Ziel: IMSAI von einem modernen PC-Terminal benutzen und Programme wie von einem Lochstreifenleser laden. Phase 1 nur Simulation (auf Hardware noch keine CPU: Master ist eine Demo; später MPU-A oder eigener 8080-Kern).
- Registermodell: **IMSAI SIO-2-kompatibel** (8251-artig, Daten- und Statusport), **nicht** das Original-MIO-Modell. Umfang: ein serieller Port plus Steuer-/Statusport, keine Parallelports, kein vollständiger MIO.
- PC-Anschluss: DB9-Buchse `J4` mit RS-232-Pegeln über den bestückten MAX3232 `U4`. Die TTL-Empfangspfade `R40`, `R44` und `R45` bleiben unbestückt, damit ein Modul an `J2` den RS-232-Pfad nicht überlagert. Begründung: Architekturentscheidung [0002](../design/0002-use-the-db9-rs232-port.md).
- Ein Kanal in Benutzung (Host-Skript sendet Intel-Hex). Pins für Kanal 2 reservieren.
- Boot-Lader: Boot-ROM-Personality mit Hex-Lader, aktiv über `PHANTOM*` (FPGA-Seite nicht Teil dieser Spezifikation).
- Handbuch (621 Seiten) liegt noch nicht im Repository. Alles zum SIO-2/8251-Registerverhalten ist deshalb **unverifiziert, aus dem Gedächtnis** (Abschnitt 5).

## 2. J5-Profil "serial v1" (Kurzfassung)

Volle Tabelle mit Ball, Pull-ups und Begründung: [pin-profile.md](pin-profile.md). Pinzuordnung (J5-Pin = 5 + 2 x n) **geprüft** mit `kicad-cli sch export netlist` gegen den Schaltplan und gegen die XDC.

| Signal | J5-Pin | EXPn | Richtung (FPGA) | Kurz |
|---|---|---|---|---|
| `TXD1` | 5 | EXP0 | out | Kanal 1 Senden |
| `RXD1` | 7 | EXP1 | in | Kanal 1 Empfangen |
| `RTS1_N` | 9 | EXP2 | out | Kanal 1 "kann empfangen" |
| `CTS1_N` | 11 | EXP3 | in | Kanal 1 "darf senden" (Firmware darf ignorieren) |
| `AUX_RSV` | 13 | EXP4 | z | Reserve (taktfähiger Pin), unverbunden; Name für später `DCD1_N` (Port 08h, Abschnitt 3.7) |
| `DSR1_N` | 15 | EXP5 | in | Host-Terminal bereit (DTR des PCs) |
| `ADP_OE_N` | 17 | EXP6 | out | Kern: Puffer freigeben (Pull-up am Adapter = gesperrt) |
| `ADP_INT_N` | 19 | EXP7 | in | Attention vom Adapter (Open Drain), v1 ungenutzt |
| `SCL` | 21 | EXP8 | out (od) | Kern: I2C-Takt zum ID-EEPROM |
| `SDA` | 23 | EXP9 | io (od) | Kern: I2C-Daten |
| `LED_TX` | 25 | EXP10 | out | LED Senden |
| `LED_RX` | 27 | EXP11 | out | LED Empfangen |
| `TXD2` | 29 | EXP12 | z | Kanal 2 (reserviert) |
| `RXD2` | 31 | EXP13 | z | Kanal 2 (reserviert) |
| `RTS2_N` | 33 | EXP14 | z | Kanal 2 (reserviert) |
| `CTS2_N` | 35 | EXP15 | z | Kanal 2 (reserviert) |

Pin 1 = `+5V` (Adapter v1 verbindet ihn **nicht**), Pin 3 = `+3.3V`, alle geraden Pins und 37, 39 = `0V`. Kernsignale `SCL`, `SDA`, `ADP_OE_N` bleiben in **jedem** künftigen Profil an EXP8, EXP9, EXP6, damit das FPGA jede Karte erkennen kann, bevor es Ausgänge treibt.

Prüfergebnis zur Pinnummerierung: keine Abweichung zwischen Client-Schaltplan, Leiterplatte, XDC und Bericht. Abweichungen gibt es nur in der Doku (`port-plan.md` spricht von 16 Pins, Details in [risks-and-client-board.md](risks-and-client-board.md), Abschnitt 1).

## 3. Konzept der Adapterkarte

### 3.1 Blockdiagramm

```
 Client-Karte                          Adapterkarte "serial v1"                              PC
 J5 (2x20) --- Flachbandkabel 1:1 ---> J1 (2x20, "TO CLIENT J5")
                                        |
   +3.3V (Pin 3) ------------------+----+--> +3V3_J5 --(C 10uF)--> U1, U2, U3, U4, LEDs, Pull-ups
   +5V   (Pin 1)  --- nicht verbunden (v1)
   0V    (gerade Pins)  ------------------> 0V (durchgehende Massefläche)
                                        |
   EXP0 TXD1  ---[220R]--> U1 (74LVC245, A->B) --[1k]---> HOST_RXD  ---+
   EXP2 RTS1* ---[220R]--> U1             ----[1k]---> HOST_CTS*  ---+--> J2: 6-Pin-Buchse
   EXP1 RXD1  <--[220R]--- U2 (74LVC245, B->A) <-- R42 -- ROUT1 von U4
   EXP3 CTS1* <--[220R]--- U2             <-- R43 -- ROUT2 von U4
   EXP5 DSR1* <--[220R]--- U2             (R44 unbestückt: DB9 hat kein DTR, Pull-up R35 hält DSR1* High)
   EXP12..15 (Kanal 2) --- U1/U2 --- J3 (DNP, Reserve)
   EXP6 ADP_OE* ---[220R]--> /OE von U1 und U2 (Pull-up 10k nach +3V3 = gesperrt)
   EXP8/EXP9 SCL/SDA <-----> U3 24LC02 ID-EEPROM (Adresse 0x50), 4,7k Pull-ups
   EXP10/11 LED_TX/RX ---[330]--> LED D2/D3 --> 0V
   TXD1_H/RTS1_H* --> U4 MAX3232 --> J4 DB9 (RS-232, DCE). J2 bleibt bestückt, R40/R44/R45 offen.
```

`U1` und `U2` bilden die **Schutzstufe B**: Zwischen dem PC-Anschluss und dem FPGA liegt eine gepufferte Trennung, die nur aus `+3V3_J5` versorgt wird. Netzliste: [bom-candidates.md](bom-candidates.md), Abschnitt 3.

### 3.2 Schutzstufen

| Stufe | Inhalt | Nutzen | Kosten |
|---|---|---|---|
| A | nur Widerstände (220 Ohm FPGA-Seite) und ESD-Dioden am PC-Anschluss | einfach, ohne aktive Bauteile | Rückspeisung bei unversorgtem Rechner nur durch Widerstände begrenzt (bis etwa 8 mA je Pin, Schätzung); 5-V-Module am TTL-Anschluss bedrohen die FPGA-Pins |
| **B (empfohlen)** | A plus zwei 74LVC245 (aus `+3V3_J5` versorgt), `ADP_OE_N`-Freigabe | verhindert Rückspeisung in den abgeschalteten Rechner (Ioff-Merkmal, für SN74LVC245A von TI im Datenblatt **geprüft**, siehe 6.5), sperrt Leitungen bis zur Adapter-Erkennung, begrenzt Pegel am FPGA auf 3,3 V (Eingangsspannung bis 5,5 V laut TI-Datenblatt **geprüft**) | zwei 20-polige Bausteine (Rev. 1: SOIC-20W, siehe 6.3), etwa 2 EUR (Schätzung) |

### 3.3 USB-UART-Modul

Der aktive PC-Anschluss ist der DB9 in Abschnitt 3.4. `J2` bleibt auf der Platine, aber `R40`, `R44` und `R45` sind unbestückt: ein TTL-Modul an `J2` sendet nicht in das FPGA. Die folgende Belegung gilt nur, falls diese drei Widerstände später wieder bestückt und `R42`/`R43` entfernt werden.

Auswahl und Vergleich: [bom-candidates.md](bom-candidates.md), Abschnitt 1. Kurzempfehlung: **Modul mit FTDI-Pinout (FT232RL oder FT231X, 3,3 V) oder CP2102N**. Alle Module werden **nur aus USB** versorgt. Die Adapterkarte versorgt sie nicht.

- **Pegel:** Modul auf 3,3 V Signalpegel einstellen (Lötbrücke/Jumper am Modul), mit dem Multimeter an TXD prüfen, **bevor** das Modul in J2 gesteckt wird.
- **Pinbelegung J2** (6-polige Buchsenleiste, FTDI-Standard, Pin 1 = GND, Pin 1 quadratisches Pad und Dreieck):

| J2-Pin | Signal (Sicht des PCs/Kabels) | Ader im FTDI-Kabel | Anschluss am Adapter |
|---|---|---|---|
| 1 | GND | schwarz | `0V` |
| 2 | CTS# (Eingang des PCs) | braun | `HOST_CTS_N` aus `RTS1_N` |
| 3 | VCC (Ausgang des Moduls, 3,3 V oder 5 V) | rot | **nur** `VCC_HOST` (JP1/D1), nie `+5V` |
| 4 | TXD (Ausgang des PCs) | orange | nach `RXD1` (über U2) |
| 5 | RXD (Eingang des PCs) | gelb | von `TXD1` (über U1) |
| 6 | RTS# oder DTR# (Ausgang des PCs, je nach Modul) | grün (RTS#) | 0-Ohm-Widerstand `R44`: nach `DSR1_N` (Standard, "DTR") oder `R45`: nach `CTS1_N` ("RTS") |

Namenskreuzung: Das FTDI-Kabel nennt Signale aus Sicht des PCs. `TXD` des Kabels (Pin 4) geht an `RXD1` des FPGA, `RXD` des Kabels (Pin 5) kommt von `TXD1` des FPGA. Siehe Netzliste.

Die Pinreihenfolge der 6-poligen Module ist **nicht einheitlich** (Pin 1 kann GND oder DTR sein, manche Module vertauschen CTS und RTS). Vor dem Kauf Pinbelegung prüfen, Modul nur gesteckt lassen, wenn die Beschriftung zu J2 passt. Das FTDI-Kabel TTL-232R-3V3 hat dieselbe Reihenfolge (FTDI-Datenblatt FT_000054, Bild 4.1 und Tabelle 4.1: GND, CTS#, VCC, TXD, RXD, RTS#), 3,3-V-Signalpegel, aber 5 V an der roten VCC-Ader. **Es steckt nicht direkt in J2:** Das Kabel endet in einer **Buchse** (Adafruit Produkt 70: "6-pin socket"), `J2` ist ebenfalls eine Buchsenleiste. Nötig ist ein Zwischenstück (Stiftleiste 1x6 an beiden Seiten) oder `J2` wird als Stiftleiste bestückt (Footprint dafür nicht geändert). Wegen der 5 V an Pin 3 gilt: Pin 3 ist nur über `JP1`/`D1` mit dem Adapter verbunden (Standard offen), die Diode sperrt 5 V. **Modul und Kabel nie gleichzeitig stecken.** Pin 6 ist beim FTDI-Kabel RTS#: dann `R45` statt `R44` bestücken.

### 3.4 RS-232-Anschluss über DB9

MAX3232-Treiber (3,3-V-Typ, SOIC-16) `U4`, Ladekondensatoren `C6` bis `C10` und DB9-Buchse `J4` sind bestückt. Anschluss: `TXD1_H` und `RTS1_H*` (Puffer-Ausgänge von U1) an `DIN1`/`DIN2`, Empfänger `ROUT1`/`ROUT2` über die 0-Ohm-Widerstände `R42`/`R43` an `RXD1_H`/`CTS1_H*` (U2). Die TTL-Brücken `R40`, `R44` und `R45` sind **nicht** bestückt. `R40` und `R42` dürfen nie zusammen bestückt sein, ebenso `R43` und `R45`.

Belegung am DB9 als **DCE** (Data Circuit-terminating Equipment, Modemseite, gekreuzt wie das Computerende der IMSAI SIO-2, Handbuch S. 9-23, 9-24, 9-29, Beispiel S. 9-35): Pin 2 TXD (Ausgang des Adapters, kommt am PC-RXD an), Pin 3 RXD (Eingang, kommt vom PC-TXD), Pin 7 RTS-Leitung (Eingang, vom PC-RTS, am Adapter `CTS1*`), Pin 8 CTS-Leitung (Ausgang, zum PC-CTS, am Adapter `RTS1*`), Pin 5 Masse. Pins 1, 4, 6, 9 (DCD, DTR, DSR, RI) bleiben unbelegt: der MAX3232 hat nur zwei Treiber und zwei Empfänger, beide Paare sind für TXD/RXD und RTS/CTS belegt. Deshalb bleibt `DSR1*` über `R35` auf High; das Statusbit DSR der 8251-Nachbildung liest dann "nicht bereit". Die Personality sperrt Senden und Empfangen nicht an DSR. `SIO_CTS_ENABLE` ist standardmäßig false, fehlendes CTS blockiert das Senden also nicht.

Ladekondensatoren 100 nF (für 3,3 V Versorgung laut TI-Datenblatt SLLS410O, Bild 9-1 und Tabelle 9-1, **geprüft**). Der DB9 `J4` ist eine **Buchse (female) mit DCE-Belegung**: Ein PC (DTE, Data Terminal Equipment) wird mit einem **geraden 1:1-Kabel** (Pin n an Pin n; Buchse am PC-Ende, Stecker am Adapter-Ende) angeschlossen, ein Nullmodemkabel ist **nicht** nötig. Ein USB-RS-232-Adapter mit DB9-Stecker und echten RS-232-Pegeln passt direkt oder über dieses gerade Kabel. Ein TTL-USB-Kabel an `J2` erreicht das FPGA nicht, solange `R40` fehlt. Die Belegung folgt dem Handbuch, nicht einer eigenen Auslegung von TIA-232; die Norm selbst ist **unverifiziert**. Der Adapter liefert keine ±12 V außerhalb der Ladungspumpe: keine RS-232-Last über 3 kOhm.

Das FPGA muss die Puffer freigeben: Bitstream mit `ENABLE_SIO2=true` und `ADP_FORCE_ENABLE=true`. Ohne `ADP_FORCE_ENABLE` bleiben `U1` und `U2` gesperrt, und der DB9-Port überträgt nichts.

### 3.5 Schutz, Pull-ups, Rückspeisung

- Serienwiderstände: 220 Ohm zwischen J1 und den Puffern (FPGA-Seite), 330 Ohm an den PC-Eingängen, **1 kOhm** an den Ausgängen zum Modul (begrenzt Strom in ein unversorgtes Modul auf etwa 3 mA, Schätzung).
- ESD-Dioden (zwei SMD-Arrays PRTR5V0U2X von Nexperia, Versorgungspin 4 absichtlich offen; Datenblatt vom 1. April 2023 geprüft) an den vier J2-Signalleitungen. **ESD** wird hier nur gegen Berührung/Statik geschützt, nicht gegen Dauerüberspannung.
- Pull-ups 10 kOhm nach `+3V3_J5`: `HOST_RXD` (Ruhepegel High = Mark zum PC, solange U1 gesperrt ist), `HOST_CTS_N`, `RXD1`, `CTS1_N`, `DSR1_N`, `ADP_OE_N`, `ADP_INT_N`. Pull-up an TXD (`HOST_RXD`) geht bewusst nach `+3V3_J5`, **nicht** nach `VCC_HOST` (Modulspannung kann 5 V sein).
- **Rückspeisung** (siehe [risks-and-client-board.md](risks-and-client-board.md), A1 bis A3): (1) USB an, Rechner aus: Puffer ohne Versorgung hochohmig, kein Pfad nach `+3V3_J5`. (2) Rechner an, USB getrennt: 1 kOhm vor dem Modul. (3) `VCC_HOST` (J2-Pin 3) ist nur über **Steckbrücke JP1 und Schottky-Diode D1** (Anode `+3V3_J5`, Kathode `VCC_HOST`) mit dem 3,3-V-Netz verbindbar, Standard **offen**. JP1 schließt man nur für Module, die ihre I/O-Spannung aus dem Zielsystem beziehen (zum Beispiel Modul mit Pegelversorgungsanschluss `VCCIO`). `+5V_J5` (J1-Pin 1) ist auf dem Adapter **nirgends angeschlossen**; es gibt keine Brücke dorthin. Der USB-VBUS erreicht damit keine der beiden J5-Versorgungsschienen. Der Pfad "über Schutzdioden der Puffer" existiert **nicht**: Die 74LVC245A haben nur Klemmdioden nach Masse (TI SCAS218Y, Abschnitt 7.3.4); Rückspeisestrom fließt nur über die Pull-ups (Abschnitt 4, Punkt 9).

### 3.6 Mechanik, Stecker, Kabel

- **Kabel:** Flachbandkabel 40-adrig, Buchsen (Pfostenbuchse 2x20 mit Zugentlastung) an **beiden** Enden mit **derselben** Seite, gerade Verbindung Pin n zu Pin n (kein Kreuzen, kein Drehen). Länge Vorschlag höchstens 30 cm (Schätzung: Flankenzeit/Reflexion bei 220 Ohm unkritisch bis über 1 m, aber kein Messwert).
- **J1 auf dem Adapter:** derselbe Footprint wie Client-J5 (`IDC-Header_2x20_P2.54mm_Vertical`), damit die Kodierkerbe zu Pin 1 gleich liegt (beim Client **geprüft**: Kerbe auf der Seite der ungeraden Pins). Pin 1 mit Dreieck und quadratischem Pad markieren, "TO CLIENT J5" beschriften. Rote Ader des Flachbandkabels = Pin 1.
- **Warum nicht direkt aufstecken:** Der Stecker steht senkrecht auf der Client-Karte. Eine Adapterkarte parallel zur Client-Karte würde den Nachbarsteckplatz (0,75 Zoll = 19,05 mm nach IEEE 696-1983, Abschnitt 4.2.2, gedruckte Seite 38, mindestens 18,80 mm; IEEE = Institute of Electrical and Electronics Engineers; der frühere Wert 17,78 mm war falsch; **nicht am IMSAI-Käfig gemessen**, die IMSAI-Handbücher drucken den Wert nicht, die Backplane V5 dieses Projekts nutzt ebenfalls 19,05 mm) blockieren. Rechnung für den Stecker allein (Würth 61204021721, Schacht Worst Case 9,25 mm): 19,05 - 1,6 - 9,25 = 8,2 mm Luft bis zur Nachbarkarte (7,95 mm bei 18,80 mm); Käfig- und Deckelhöhe über der Kartenoberkante sind weiter unbekannt. Aber auch die gesteckte **Kabelbuchse** (Schätzung 16 bis 20 mm Bauhöhe über der Client-Karte) kann den benachbarten Steckplatz stören (Mangel C2 in [risks-and-client-board.md](risks-and-client-board.md): empfohlene Lösung rechtwinkliger Stecker auf der Client-Karte).
- **Client-J5-Bohrungen und Muster:** Die J5-Bohrungen der Client-Karte bleiben bei 1,1 mm (von Würth empfohlener Bohrdurchmesser; J5 = Steckverbinder der Client-Karte für den Adapter). Ein Muster aus Wannenstecker, Kabelbuchse und Flachbandkabel soll im IMSAI-Käfig angepasst werden, **bevor** die Client-Karte bestellt wird; dieser Test ist noch **nicht** durchgeführt.
- **Adapterplatine (Vorschlag):** 90 x 60 mm, zweilagig, 1,6 mm, vier Befestigungsbohrungen M3 (3,2 mm) in den Ecken mit 3,5 mm Randabstand (Standoffs). Maße **Schätzung**: J1 Gehäuse 58,5 x 8,9 mm (aus Footprint), zwei DIP-20 je etwa 27 x 9 mm, DIP-16, DIP-8, Buchsenleiste 15 mm, Modul liegt flach auf J2 mit USB-Anschluss über den Rand überstehend. Ohne DB9 geht auch 80 x 50 mm.

```
   Oberkante (Kabel zur Client-Karte)
 +----------------------------------------------------------+
 | o                  [ J1 2x20, Pin 1 links, Kerbe unten ] o |
 |   Betriebs-LED  LED_TX LED_RX        TP0V TP3V3 TP.. TP..    |
 |   [U3 ID]   [U1 245]   [U2 245]   [U4 MAX3232]               |
 |   JP1                                                     |
 | o  J2 (6-Pin-Buchse, TTL-Empfang offen)                     o |
 |                                          [J4 DB9, Kante]  |
 +----------------------------------------------------------+
```

- **Strombudget** (Zahlen und Herleitung: [risks-and-client-board.md](risks-and-client-board.md), Abschnitt 4): Das 3,3-V-Netz kommt aus dem 5-V-Netz: `+8V` -> Polyfuse 3 A -> L7805 -> `+5V` -> LM1117T-3.3 -> `+3.3V` (aus `power.kicad_sch`, geprüft). Verfügbarer Strom für J5 grob 0,2 bis 0,5 A (Schätzung, der Verbrauch des TE0725-Moduls ist im Repository nicht belegt). Adapterstrom: etwa 10 mA Grundlast, höchstens etwa 30 mA mit RS-232, 0 mA aus `+5V`. Budget für jeden J5-Adapter: **100 mA je Schiene**, bis der Modulstrom gemessen ist.

### 3.7 Port 08h der SIO-2: nicht implementiert, Hardware vorbereitet

**Port 08h** ist der Steuerport der SIO-2-Karte (Adressbit A3, bei Board-Adresse 00h also Adresse 08h; Handbuch S. 9-21, 9-22): Interrupt-Freigabe, Lesen von CTS (Clear To Send, Sendeerlaubnis) und Carrier Detect (DCD, Data Carrier Detect, Träger erkannt). Die VHDL-Personality und die Simulation implementieren ihn **nicht** (Entscheidung des Auftraggebers: vorerst weglassen). Die Hardware hält die Signale erreichbar, damit er später ergänzt werden kann; EXP bezeichnet dabei die J5-Erweiterungsleitung, VI einen Vectored-Interrupt-Bus-Pin (`VI0*..VI7*`), DNP "do not place" (nicht bestückt). Stand, Prüfung und Seitenangaben: [pin-profile.md](pin-profile.md), Abschnitt 7.

| Signal | Stand | Pin/Netz |
|---|---|---|
| Interrupt | erreichbar, **nicht** über J5: FPGA-Port `f_vi_n[7:0]` auf der Client-Karte über Open-Collector-Stufe `Q5..Q12` auf die Bus-Leitungen `VI0*..VI7*`; `ADP_INT_N` (EXP7) ist ein anderes Signal (Adapter zu FPGA) | `F_VI0*..F_VI7*` (J3-48, 47, 43, 41, 38, 39, 42, 40), Bus-Pins 4 bis 11 |
| CTS | erreichbar | `CTS1_N` = EXP3 = J5-Pin 11, Eingang, aktiv Low |
| Carrier Detect | in v1 **nicht verdrahtet**: `J4` Pin 1 unbelegt, MAX3232 `U4` hat keinen freien Empfänger; EXP4 ist als `DCD1_N` (Eingang, aktiv Low) vorgemerkt, auf dem Adapter noch ohne Verbindung (`U2` hat einen freien Kanal) | `AUX_RSV` = EXP4 = J5-Pin 13 |
| Freie EXP-Pins | keiner mehr; EXP12..15 bleiben für Kanal 2 reserviert | - |

## 4. Risiken (Kurzfassung, Details in [risks-and-client-board.md](risks-and-client-board.md))

1. **Rückspeisung** (USB an, Rechner aus; Rechner an, USB aus). Gegenmaßnahme: Puffer aus `+3V3_J5`, 1 kOhm, keine Verbindung von VBUS/`VCC_HOST` zu `+5V`/`+3.3V` ohne Diode und Steckbrücke.
2. **Falsche Pegel/Pinreihenfolge** am TTL-Anschluss (CH340-Module mit 5 V, vertauschtes Modul). Gegenmaßnahme: Messen vor dem Stecken, 5-V-feste Puffereingänge (unverifiziert), Beschriftung.
3. **Client-J5 ohne jeden Schutz** (kein Widerstand, keine ESD-Diode, kein Pull-up, kein Sicherungselement, `+5V` neben `+3.3V`). Beim Hot-Plug und bei Kabel- oder Adapterfehlern ist das FPGA direkt betroffen.
4. **115200 Baud gegen 8080 mit 2 MHz**: etwa 17 Befehle je Zeichen (Schätzung), FIFO im FPGA und Zeilenquittung nötig; Voreinstellung 9600 Baud.
5. **Verwechslung der beiden J5** (Master 2x08, Client 2x20) in Doku und Gesprächen.
6. **Unverifizierte Datenblattaussagen** (Ioff, 5-V-Toleranz, Pinbelegung MAX3232, Moduldaten): vor Layout prüfen.
7. **Masseschleife** PC/Netzteil/Gehäuse; USB-Isolator als spätere Option.
8. **Neu in Rev. 1: Modul-Ausrichtung.** J2 sitzt am Platinenrand, Pin 1 (GND) oben. Ob das gewählte Modul mit dem USB-Stecker nach außen oder über der Karte liegt, hängt von seiner Pinreihenfolge ab (unverifiziert).
9. **Neu in Rev. 1: Rückspeisung über die 47-kOhm-Pull-ups.** Ein 5-V-Modul an einem Rechner im Betrieb kann bei ausgeschalteter Client-Karte über `R33`/`R35` (und den Pull-up der übrigen Leitungen) etwa 0,26 mA nach `+3V3_J5` einspeisen (Rechnung `tools/backfeed_estimate.py`: 106 µA je Modulausgang; Schiene schwimmt auf etwa 1,7 V, `D4` glimmt; nicht gemessen). Ein 3,3-V-Modul speist etwa 0,17 mA ein.
10. **Neu in Rev. 1: ESD-Arrays mit offenem Versorgungspin** (PRTR5V0U2X): Das Datenblatt nennt "Schutz auch ohne Versorgungsspannung" (S. 1), gibt für den offenen Pin aber keine Klemmspannung an; Entscheidung "offen lassen" begründet in datasheet-verification.md, Abschnitt 1.
11. **Neu in Rev. 1: Autorouter.** Leiterbahnen sind nicht von Hand optimiert (Länge 2 m, Umwege, 58 Signal-Vias); DRC-sauber, aber die Prüfung am Bildschirm in KiCad steht aus.
12. **Neu in Rev. 1: Gehäuse SOIC/DIP gemischt.** Der Auftraggeber hat SOIC/TSSOP zugelassen; Handlöten von SOIC-20W und 0805 ist machbar, aber nicht auf Lieferbarkeit geprüft.

## 5. Registermodell SIO-2 (8251-artig): nur das, was der Adapter und das Testkonzept brauchen

**Alles in diesem Abschnitt ist unverifiziert, aus dem Gedächtnis.** Das Handbuch liegt nicht im Repository.

| Punkt | Annahme (aus dem Gedächtnis) | Prüfung durch |
|---|---|---|
| Portadressen (SIO-2, Kanal A) | Datenport 02h, Status-/Steuerport 03h (Kanal B: 04h/05h). Der SIO-2 hat zusätzlich Ports für Baudrate/Interrupt, Einzelheiten unbekannt | IMSAI-Handbuch (SIO-2-Seiten), Abgleich mit `simio.c`/`imsai-sio` in z80pack (`simulator/` im Repository) |
| Status lesen (8251) | Bit 0 `TxRDY`, Bit 1 `RxRDY`, Bit 2 `TxEMPTY`, Bit 3 `PE` (Parität), Bit 4 `OE` (Überlauf), Bit 5 `FE` (Rahmenfehler), Bit 6 `SYNDET/BRK`, Bit 7 `DSR` | Intel-8251A-Datenblatt |
| Daten lesen | Lesen löscht `RxRDY`. Statuslesen hat keinen Nebeneffekt | Intel-8251A-Datenblatt, Handbuch |
| Steuerport schreiben (8251) | nach Reset zuerst Modusbyte, dann Befehlsbyte. Intern-Reset durch Befehlsbit 6. Modus 0x4E = 8N1, Teiler 16. Befehl 0x37 = Senden/Empfangen an, `DTR`, `RTS`, Fehler zurücksetzen | Intel-8251A-Datenblatt |
| Baudrate | beim SIO-2 per Steckbrücken/Teiler auf der Karte, nicht per Programm | Handbuch (SIO-2) |
| Abweichung zum MIO | MIO nutzt einen klassischen UART (TMS 6011/AY-5-1013-Familie) mit Status über das Steuerport `CTL` und Steckbrücken; Quelle der Aussage: Bericht `j5-mio-sio-discovery.md` (Web, nicht im Repository). Der Auftraggeber hat bewusst das SIO-2-Modell gewählt | MIO-Handbuch, 76h.org |

Quellen, die die Annahmen prüfen würden (alle nicht im Repository): IMSAI SIO-2 Handbuch (im angekündigten 621-Seiten-PDF möglicherweise enthalten, **unbekannt**), Intel 8251A Datenblatt, z80pack-Quellcode (`imsaisim`, im `simulator/`-Docker-Bild des Repositorys vorhanden, aber nur als Nachbildung), AY-5-1013A-Datenblatt (nur MIO).

## 6. Entwurfsdateien (KiCad 10): Stand Rev. 1

**Kennzeichnung:** **geprüft** = mit `kicad-cli` 10.0.9 oder `pcbnew` auf dieser VM belegt. **unverifiziert** = nicht geprüft. Die Dateien wurden **nicht** im KiCad-Editor am Bildschirm angesehen (keine grafische Oberfläche auf der VM); die Sichtprüfung erfolgte nur über SVG-Bilder aus `kicad-cli`.

### 6.1 Dateien und Erzeugung

| Datei / Ordner | Inhalt |
|---|---|
| `s100-j5-serial-adapter.kicad_pro` | Projekt: Netzklassen `Default` (0,25 mm, Via 0,8/0,4 mm), `Power` und `GND` (0,4 mm), Abstand 0,2 mm; Mindestwerte Leiterbahn/Abstand 0,127 mm, Kupfer-Randabstand 0,5 mm, Lochabstand 0,25 mm, Text mindestens 0,8 mm mit 0,15 mm Strichstärke (aus dem Client-Projekt übernommen) |
| `s100-j5-serial-adapter.kicad_sch` | Schaltplan, Blatt A1, 88 Symbole, Netze über globale Bezeichner, Masse `0V`, Versorgung `+3V3_J5` |
| `s100-j5-serial-adapter.kicad_pcb` | Platine 90 x 60 mm, 2 Lagen, 1,6 mm, Ecken mit 2 mm Radius, vier M3-Bohrungen (nicht durchkontaktiert) 3,5 mm vom Rand |
| `sym-lib-table`, `fp-lib-table` | nur KiCad-Standardbibliotheken (Symbole und Footprints), **keine** eigene Bibliothek nötig (kein Ordner `*.pretty` im Projekt) |
| `tools/` | Python-Skripte, die Schaltplan und Platine erzeugen: `make_pcb.sh` (Gesamtablauf), `gen_schematic.py`, `gen_pcb.py` (Bauteilplatzierung, Netze, Umriss, Beschriftung, Masseflächen), `route_pcb.py` (Autorouter Freerouting 2.6.0 über Specctra-DSN/SES), `finish_pcb.py` (Masse-Vias, Flächenfüllung, Bezeichner), `export_outputs.sh`, `check_profile.py` (Abgleich J1 gegen die CSV), `drc_summary.py`, `render.sh` |
| `output/` | `erc_report.txt`, `drc_report.txt`, Netzliste `.net`, `s100-j5-serial-adapter-bom.csv`, `gerber/` (Gerber, Bohrdateien, Bohrkarten; keine ZIP-Datei) |

Die Skripte sind die Quelle. **Nach einer Änderung im KiCad-Editor** weichen die Skripte ab; dann nur noch die KiCad-Dateien pflegen. Erneutes Ausführen von `tools/make_pcb.sh` erzeugt Schaltplan **und** Platine neu (alle Handänderungen gehen verloren). Freerouting (Java-Programm) liegt nicht im Repository, Aufruf über Umgebungsvariable `FREEROUTING`.

### 6.2 Schaltung (Rev. 1)

- **J1** (Wannenstecker 2x20, wie Client-J5): Profil "serial v1" exakt nach [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv), **geprüft** durch `tools/check_profile.py` (40 Pins, 0 Abweichungen). Pin 1 (`+5V`) und Pin 13 (`AUX_RSV`) sind nicht verbunden (Nicht-verbunden-Flagge), Pin 3 = `+3V3_J5`, gerade Pins sowie 37 und 39 = `0V`.
- **FPGA-Seite:** `R1` bis `R9` 220 Ohm in Reihe an jedem Signal; Kanal-1-Ausgänge zum Puffer, Kanal-1-Eingänge vom Puffer; `ADP_OE*` über `R27` (220 Ohm) auf `BUF_OE*`, `R14` 10 kOhm Pull-up (Standard = Puffer gesperrt); `ADP_INT*` mit Pull-up `R18`.
- **Puffer:** `U1` (FPGA nach PC) und `U2` (PC nach FPGA), jeweils 74LVC245A im SOIC-20W-Gehäuse, **beide mit DIR = 0V (Richtung B nach A)**; bei `U1` sind die B-Pins die FPGA-Seite und die A-Pins die PC-Seite, bei `U2` umgekehrt. Nicht benutzte Eingänge liegen auf `0V`, nicht benutzte Ausgänge bleiben offen. 100 nF je Baustein (`C3`, `C4`). Kanal 2 ist über U1/U2 bis `J3` durchverdrahtet.
- **PC-Seite:** `J2` (Buchsenleiste 1x6, FTDI-Reihenfolge GND, CTS#, VCC, TXD, RXD, DTR#), ESD-Arrays `D5`, `D6` (PRTR5V0U2X, Versorgungspin offen), 1 kOhm (`R10`, `R11`) an den Modul-Eingängen, 330 Ohm (`R12`, `R13`) an den Modul-Ausgängen. **47 kOhm** Pull-ups (`R33` bis `R37`) an den PC-seitigen Puffereingängen, `R19`/`R32` 10 kOhm an den Modul-Eingangsleitungen.
- **Wahl RS-232 statt TTL** mit 0-Ohm-Widerständen: `R42`/`R43` (RS-232-Empfänger nach `RXD1` und `CTS1*`, bestückt), `R40` (TXD des Moduls nach `RXD1`, **nicht bestückt**), `R44` (DTR# nach `DSR1*`, **nicht bestückt**), `R45` (RTS# nach `CTS1*`, **nicht bestückt**). **Nie `R40` und `R42` zusammen bestücken, nie `R43` und `R45` zusammen bestücken.**
- **`VCC_HOST` (J2 Pin 3):** nur über `JP1` und Schottky-Diode `D1` (1N5819, Anode `+3V3_J5`, Kathode zu JP1) erreichbar, Standard **offen**. `+5V` des Client-J5 ist nirgends angeschlossen.
- **ID-EEPROM:** `U3` 24LC02B (DIP-8, Adresse 0x50 bis 0x57, da A0 bis A2 nicht angeschlossen sind; kein anderer I2C-Teilnehmer in diesem Bereich), 100 Ohm Reihenwiderstände `R25`/`R26`, **Pull-ups 4,7 kOhm auf der EEPROM-Seite** (`R23`/`R24`), `WP` über `R53` (0 Ohm, bestückt) auf `+3V3_J5` = schreibgeschützt; `R52` (0 Ohm, nicht bestückt) nach `0V` zum Programmieren.
- **LEDs:** `D2` grün (`LED_TX`), `D3` gelb (`LED_RX`), `D4` rot (Betrieb), je **330 Ohm** (`R20`, `R21`, `R22`): bei 3,3 V fließen mit einer roten LED (Uf 1,9 V) (3,3 V - 1,9 V) / 330 Ohm = 4,2 mA und mit einer grünen LED (Uf 3,0 V) (3,3 V - 3,0 V) / 330 Ohm = 0,9 mA (Flussspannungen angenommen, LED-Typ nicht festgelegt).
- **RS-232 bestückt:** `U4` (MAX3232, SOIC-16), `C6` bis `C10`, `J4` (DB9-Buchse, DCE, abgewinkelt, an der Unterkante).
- **Optionen (nicht bestückt):** `J3` (Kanal 2, 1x6), `D7`/`D8`, `R48` bis `R51`, TTL-Brücken `R40`/`R44`/`R45`. Testpunkte `TP1` bis `TP7`.
- Alle 3,3-V-Teile hängen an `+3V3_J5`; `C1` 10 uF Elektrolyt plus `C2` 100 nF am Eingang.

### 6.3 Abweichungen von der Spezifikation in den Abschnitten 3 bis 4 und in `bom-candidates.md`

Maßgeblich ist ab jetzt der Schaltplan; die Bezeichner in `bom-candidates.md` (zum Beispiel `R40`/`R41`, `SJ1`) sind **überholt**, die erzeugte Stückliste `output/s100-j5-serial-adapter-bom.csv` ersetzt Abschnitt 3 und 4 dort.

1. **Gehäuse:** `U1`/`U2` SOIC-20W (nicht DIP-20), `U3` DIP-8, `U4` SOIC-16 (nicht DIP-16), Widerstände/Kondensatoren 0805. Grund: kleiner, handlötbar, vom Auftraggeber zugelassen (SOIC/TSSOP); ein DIP-20 wäre etwa 25 mm lang. 74LVC245A gibt es laut TI-Datenblatt SCAS218Y in DW (SOIC-20), PW (TSSOP-20) und N (PDIP-20); **gewählt DW (SOIC-20W)**, handlötbar. Die Pegelwandler der Client-Karte sitzen im Gehäuse TSSOP-20. Durchsteck-Bauteile sind auf der Client-Karte ausnahmsweise gestattet. Die eingecheckte Stückliste `s100-bus-client/bom/bom.csv` ist ein älterer Export und nennt noch DIP-20.
2. **Lötbrücken** (`SJ1`, `SJ2`) sind durch **0-Ohm-Widerstände** ersetzt (leichter zu ändern und in der Stückliste sichtbar).
3. **Pull-ups:** Zusätzlich zu den 10 kOhm an den FPGA-seitigen Pins hat jede PC-seitige Eingangsleitung einen **47 kOhm** Pull-up nach `+3V3_J5` (statt eines einzelnen am Modul-TXD); die Pull-ups an den Modul-Eingängen sind 10 kOhm.
4. **I2C-Pull-ups** (4,7 kOhm) liegen auf der EEPROM-Seite der 100-Ohm-Widerstände (Platzgründe), nicht am J1-Stecker.
5. **ESD-Arrays** haben den Versorgungspin offen (`VCC` nicht beschaltet).
6. **Platine:** statt der Skizze in 3.6 sitzt `J1` an der Oberkante, `J2` (Modul) am rechten Rand, `J3` am linken Rand, `J4` (DB9) an der Unterkante. Die Pin-1-Seite des Moduls liegt oben.

### 6.4 Prüfergebnis (Rev. 1)

- **ERC** (`kicad-cli sch erc --severity-all`, KiCad 10.0.9 dieser VM, 21.12.2026): 0 Fehler, 5 Warnungen. Drei Warnungen `lib_symbol_mismatch` an den LED-Symbolen `D2` bis `D4`, dazu `lib_symbol_issues` und `footprint_link_issues` an `J4`, weil diese KiCad-Installation das Symbol `DE9_Receptacle_MountingHoles` und den Footprint `DSUB-9_Female_Horizontal_...` nicht mehr unter diesem Namen führt. Die eingebettete Geometrie von Schaltplan und Platine ist unverändert. Bewusst ausgeschaltet sind `four_way_junction`, `simulation_model_issue` und `footprint_filter`.
- **DRC** (`kicad-cli pcb drc --all-track-errors --severity-all --schematic-parity`): 0 Fehler, 73 Warnungen, alle `lib_footprint_mismatch` oder `lib_footprint_issues` gegen die hier installierten Bibliotheken. 0 nicht verbundene Anschlüsse, 0 Abweichungen zwischen Schaltplan und Platine. Der frühere Lauf mit 0 Warnungen entstand mit dem damaligen Bibliotheksstand.
- **Platine:** 557 Leiterbahnabschnitte (0,25 mm Signal, 0,4 mm Versorgung), 58 Signal-Vias plus 103 Masse-Vias (0,8/0,4 mm), 88 Bauteile, Masseflächen auf beiden Lagen mit Durchkontaktierungen im Raster 5 mm; Kupferflächen auf `0V` bilden ein zusammenhängendes Netz auf beiden Lagen (Skript geprüft, DRC meldet keine isolierten Inseln).
- **Autorouter:** Die Leiterbahnführung stammt von Freerouting 2.6.0, Gesamtlänge **2009 mm** (mit `pcbnew` gemessen; viele Umwege), 58 Signal-Vias. Sie ist **elektrisch (DRC) in Ordnung, aber nicht von Hand optimiert**. Für UART mit höchstens 115200 Baud und I2C 100 kHz kein Problem; Abschlüsse/Impedanz sind nicht ausgelegt.
- Fertigungsdaten (Gerber, Bohrdaten) liegen in `output/gerber/`. **Gegen die veröffentlichten PCBWay-Fertigungsgrenzen geprüft** (Seite "capabilities", Ergebnis und Messwerte in [datasheet-verification.md](datasheet-verification.md), Abschnitt 7): kein Verstoß; Hinweise: Lötstopp-Aufweitung 0 (PCBWay nennt Öffnung >= 2 mil), Stiftloch-Reserve 0,015 mm, 8 Referenzen nur auf der Fab-Lage. **Nicht bei PCBWay hochgeladen**; die Gerber-Dateien wurden nicht in einem Gerber-Betrachter angesehen.

### 6.5 Was noch geprüft werden muss (unverifiziert)

1. **Pinbelegung und Reihenfolge des tatsächlichen USB-UART-Moduls** gegen J2 (Pin 1 oben, GND), sowie die Lage des Modul-USB-Steckers (J2 liegt am rechten Rand; passt das Modul nach außen oder liegt es über der Karte?).
2. **PRTR5V0U2X** (SOT143B): Pinbelegung (Pin 1 = GND, 2/3 = I/O, 4 = VCC) und Footprint-Zuordnung sind gegen das Nexperia-Datenblatt vom 1. April 2023 **geprüft**. **Unverifiziert** bleibt die Klemmspannung bei offenem Versorgungspin (nicht im Datenblatt).
3. **MAX3232** (SOIC-16): Pinbelegung und Kondensatorwerte gegen TI SLLS410O **geprüft** (stimmt). **Unverifiziert:** DB9-Pinbelegung gegen die Norm TIA-232 (die Belegung folgt dem IMSAI-SIO-2-Handbuch) und die Passung der gekauften DB9-Buchse.
4. **Verfügbarkeit** der Teile (Stückliste, Spalte "Candidate part") und MPN für einen Bestückungsservice: nicht geprüft.
   Weitere offene Punkte mit Prüfschritten: [datasheet-verification.md](datasheet-verification.md), Abschnitt 8 (Modulpinbelegung, LED-Typ, Schiene bei ausgeschalteter Client-Karte, I2C-Takt).
5. **SIO-2-/8251-Verhalten** (Abschnitt 5): weiter unverifiziert (Handbuch fehlt).
6. 74LVC245A: **geprüft** im TI-Datenblatt SCAS218Y: Ioff-Strom höchstens 1 uA bei 25 Grad, 10 uA bis 85 Grad und 20 uA bis 125 Grad (5,5 V an Ein- oder Ausgang, VCC = 0 V), Eingangsspannung 0 bis 5,5 V im Betrieb (6,5 V absolut), VCC 1,65 bis 3,6 V, Eingang High ab 2 V bei 3,3 V Versorgung. Damit sind die Aussagen in 3.2 zu Ioff und 5-V-Toleranz jetzt **belegt** (nur für SN74LVC245A von TI; andere Hersteller nicht geprüft).

## 7. Offene Fragen an den Auftraggeber (nur echte Entscheidungen)

1. **USB-Modul:** (a) 6-Pin-FTDI-Pinout-Modul mit FT232RL oder FT231X, (b) 6-Pin-Modul mit CP2102N, (c) CH340-Modul, (d) nur TTL-Stiftleiste, kein Modul vorgesehen. **Empfehlung: (a) oder (b), beide kaufen und testen** (Steckmodul macht den Typ austauschbar). CH340 nur mit Pegelmessung. Auswirkung: Pinbelegung J2, Schutzstufe.
2. **RS-232-Stufe (MAX3232, DB9):** entschieden und umgesetzt: bestückt, DCE (gekreuzt wie das Computerende der SIO-2, gerades Kabel zum PC). TTL-Empfang über `R40`/`R44`/`R45` bleibt unbestückt. Siehe Architekturentscheidung [0002](../design/0002-use-the-db9-rs232-port.md).
3. **Schutzstufe:** (a) nur Widerstände und ESD, (b) zusätzlich zwei 74LVC245-Puffer. **Empfehlung (b)**, weil die Client-Karte keinen eigenen Schutz hat. Vorher Datenblatt (Ioff, 5-V-Eingänge, DIP-Lieferbarkeit) prüfen.
4. **Adaptergröße/Befestigung:** (a) 90 x 60 mm mit DB9-Platz, (b) 80 x 50 mm ohne DB9, (c) kleinere Karte ohne Kanal-2-Stecker. **Empfehlung (a)**, wenn Frage 2 (a) oder (b); sonst (b).
5. **Client-Karte J5 jetzt ändern?** (a) Serienwiderstände 220 Ohm (C1), rechtwinkliger Stecker am Rand (C2) und PTC an Pin 1 und 3 (C3), (b) nur Serienwiderstände, (c) nichts ändern und alles am Adapter kompensieren. **Empfehlung (a)** vor der Bestellung von Rev 2. Mit dem Bearbeiter der Client-Karte abstimmen.
6. **Kanal 2:** (a) nur Pins reservieren, (b) zusätzlich Buchsenleiste J3 (DNP) auf dem Adapter vorsehen. **Empfehlung (b)** (billig, aber ohne Funktion in v1).
7. **Auswertung des DTR-Signals (`DSR1_N`):** (a) nur Statusbit, (b) zusätzlich Reset des Rechners (Arduino-Trick). **Empfehlung (a)**, weil das Öffnen eines COM-Ports DTR bewegt (Risiko A11).
8. **Rückspeisung über die 47-kOhm-Pull-ups (Risiko E1):** (a) so lassen (nur 5-V-Module betroffen, Strom unter 0,5 mA, Schätzung), (b) Pull-ups auf `VCC_HOST` legen (dann zusätzlich Modulspannung 5 V am Puffer, schlechter), (c) die 47-kOhm-Pull-ups weglassen (Eingänge schweben ohne Modul). **Empfehlung (a)**, später messen.
9. **Modul-Ausrichtung am Rand (J2):** (a) wie jetzt am rechten Rand, Modul steht nach außen über, (b) J2 nach innen verschieben und Modul über der Karte liegen lassen. Hängt von der Pinreihenfolge des gekauften Moduls ab. **Empfehlung (a), erst Modul in die Hand nehmen.**
10. **Handbuch:** Bitte PDF im Repository ablegen (Pfad nennen). Davon hängen die Registerangaben in Abschnitt 5 und die Testfälle S1 bis S11 ab.
