# J5-Seriell-Adapter ("serial adapter") für die Client-Karte: Entwurfsspezifikation

Stand: 20.12.2026. Status: **Entwurf zur Freigabe, keine Entwurfsdateien (Schaltplan/Platine) vorhanden.** Branch `rev2-s100-bus-client`. Zielgruppe: Stefan (Auftraggeber). Rev 2 der Client-Karte ist laut Auftraggeber noch nicht bestellt.

Dateien in diesem Ordner:

| Datei | Inhalt |
|---|---|
| [README.md](README.md) | diese Datei: Ziel, Konzept, Stromversorgung, Mechanik, Registermodell, Plan für Entwurfsdateien, offene Fragen |
| [pin-profile.md](pin-profile.md) | J5-Profil "serial v1": Pinbelegung, Pull-ups, ID-EEPROM-Format |
| [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv) | dieselbe Tabelle maschinenlesbar (für VHDL und XDC später) |
| [bom-candidates.md](bom-candidates.md) | USB-Modul-Vergleich, Bauteilliste, Netzliste auf Bauteilebene |
| [risks-and-client-board.md](risks-and-client-board.md) | Risiken, Mängelliste der Client-Karte, Strombudget |
| [test-plan.md](test-plan.md) | Testplan Simulation und Hardware, Anforderungen an den Hex-Lader |

Kennzeichnung im Text: **geprüft** = am Repository oder mit `kicad-cli` 10.0.9/`pcbnew` auf dieser VM belegt. **Schätzung** = gerechnet. **unverifiziert** = aus dem Gedächtnis oder nicht prüfbar (Quelle zur Prüfung wird genannt).

Abkürzungen (Erstnennung): **J5** = Bezeichnung des 2x20-Pfostenverbinders (Wannenstecker, 2,54 mm Raster) auf der Client-Karte, Wert "Expansion"; **UART** = Universal Asynchronous Receiver/Transmitter (Baustein bzw. Funktion für die asynchrone serielle Schnittstelle); **USB** = Universal Serial Bus; **TTL** = Transistor-Transistor-Logik (hier: serielle Pegel von 0 V und 3,3 V statt der +/-12 V von RS-232); **RS-232** = serielle Schnittstelle mit +/-3 bis +/-15 V; **ESD** = Electrostatic Discharge (elektrostatische Entladung); **FTDI** = Future Technology Devices International (Chip-Hersteller; "FTDI-Pinout" = 6-poliger Standardstecker für USB-Seriell-Kabel); **FPGA** = Field Programmable Gate Array (programmierbarer Logikbaustein); **XDC** = Xilinx Design Constraints (Pinzuordnung für Vivado); **SIO-2** = IMSAI-Karte mit zwei seriellen Kanälen; **MIO** = IMSAI Multiple Input/Output Karte; **8251** = Intel-UART-Baustein; **I2C** = Inter-Integrated Circuit (Zweidrahtbus); **EEPROM** = elektrisch löschbarer Festwertspeicher; **LED** = Leuchtdiode; **FIFO** = First In First Out (Pufferspeicher); **THT** = Through-Hole Technology (Durchsteckmontage); **SMD** = Surface Mounted Device; **DNP** = Do Not Populate (nicht bestücken); **ERC/DRC** = Electrical/Design Rules Check (Schaltplan-/Leiterplattenprüfung); **PTC** = rücksetzbare Sicherung; **VBUS** = 5-V-Leitung des USB-Kabels; **IDC** = Insulation Displacement Connector (Flachbandstecker); **ROM** = Read-Only Memory; **PHANTOM*** = S-100-Leitung zum Umschalten auf Boot-ROM; **CPU** = Central Processing Unit; **PCBWay** = Platinenhersteller.

## 1. Ziel und Entscheidungen des Auftraggebers

- Ziel: IMSAI von einem modernen PC-Terminal benutzen und Programme wie von einem Lochstreifenleser laden. Phase 1 nur Simulation (auf Hardware noch keine CPU: Master ist eine Demo; später MPU-A oder eigener 8080-Kern).
- Registermodell: **IMSAI SIO-2-kompatibel** (8251-artig, Daten- und Statusport), **nicht** das Original-MIO-Modell. Umfang: ein serieller Port plus Steuer-/Statusport, keine Parallelports, kein vollständiger MIO.
- PC-Anschluss: steckbares USB-UART-Modul (Durchsteckmontage) plus 3,3-V-TTL-Stiftleiste. RS-232-Stufe (MAX3232) nur als Footprint/Option.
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
| `AUX_RSV` | 13 | EXP4 | z | Reserve (taktfähiger Pin), unverbunden |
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
   +3.3V (Pin 3) ------------------+----+--> +3V3_J5 --(C 10uF)--> U1, U2, U3, U4(opt), LEDs, Pull-ups
   +5V   (Pin 1)  --- nicht verbunden (v1)
   0V    (gerade Pins)  ------------------> 0V (durchgehende Massefläche)
                                        |
   EXP0 TXD1  ---[220R]--> U1 (74LVC245, A->B) --[1k]---> HOST_RXD  ---+
   EXP2 RTS1* ---[220R]--> U1             ----[1k]---> HOST_CTS*  ---+--> J2: 6-Pin-Buchse
   EXP1 RXD1  <--[220R]--- U2 (74LVC245, B->A) <-[330R]- HOST_TXD   ---+     (FTDI-Pinout)
   EXP3 CTS1* <--[220R]--- U2             <-[330R]- HOST_P6 (DTR*|RTS*)  +--> USB-UART-Modul
   EXP5 DSR1* <--[220R]--- U2                           (SJ1 wählt DTR/RTS) |   oder TTL-Kabel
   EXP12..15 (Kanal 2) --- U1/U2 --- J3 (DNP, Reserve)                     +--> (ESD-Dioden D5, D6)
   EXP6 ADP_OE* ---[220R]--> /OE von U1 und U2 (Pull-up 10k nach +3V3 = gesperrt)
   EXP8/EXP9 SCL/SDA <-----> U3 24LC02 ID-EEPROM (Adresse 0x50), 4,7k Pull-ups
   EXP10/11 LED_TX/RX ---[1k]--> LED D2/D3 --> 0V
   (optional, DNP)  TXD1_B/RTS1_B --> U4 MAX3232 --> J4 DB9 (RS-232)  und  R1OUT/R2OUT --> U2 (statt HOST_*)
```

`U1` und `U2` bilden die **Schutzstufe B**: Zwischen dem PC-Anschluss und dem FPGA liegt eine gepufferte Trennung, die nur aus `+3V3_J5` versorgt wird. Netzliste: [bom-candidates.md](bom-candidates.md), Abschnitt 3.

### 3.2 Schutzstufen

| Stufe | Inhalt | Nutzen | Kosten |
|---|---|---|---|
| A | nur Widerstände (220 Ohm FPGA-Seite) und ESD-Dioden am PC-Anschluss | einfach, ohne aktive Bauteile | Rückspeisung bei unversorgtem Rechner nur durch Widerstände begrenzt (bis etwa 8 mA je Pin, Schätzung); 5-V-Module am TTL-Anschluss bedrohen die FPGA-Pins |
| **B (empfohlen)** | A plus zwei 74LVC245 (aus `+3V3_J5` versorgt), `ADP_OE_N`-Freigabe | verhindert Rückspeisung in den abgeschalteten Rechner (Ioff-Merkmal, **unverifiziert**), sperrt Leitungen bis zur Adapter-Erkennung, begrenzt Pegel am FPGA auf 3,3 V (5-V-Eingänge der LVC-Reihe: **unverifiziert**) | zwei DIP-20-Bausteine, etwa 2 EUR (Schätzung) |

### 3.3 USB-UART-Modul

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
| 6 | RTS# oder DTR# (Ausgang des PCs, je nach Modul) | grün | Lötbrücke SJ1: nach `DSR1_N` (Standard, "DTR") oder `CTS1_N` ("RTS") |

Namenskreuzung: Das FTDI-Kabel nennt Signale aus Sicht des PCs. `TXD` des Kabels (Pin 4) geht an `RXD1` des FPGA, `RXD` des Kabels (Pin 5) kommt von `TXD1` des FPGA. Siehe Netzliste.

Die Pinreihenfolge der 6-poligen Module ist **nicht einheitlich** (Pin 1 kann GND oder DTR sein, manche Module vertauschen CTS und RTS). Vor dem Kauf Pinbelegung prüfen, Modul nur gesteckt lassen, wenn die Beschriftung zu J2 passt. Wird dieselbe 6-polige Buchsenleiste für ein 3,3-V-TTL-Kabel (zum Beispiel FTDI TTL-232R-3V3) genutzt, gilt dieselbe Belegung. **Modul und Kabel nie gleichzeitig stecken.** Das Kabel TTL-232R-3V3 hat 3,3-V-Pegel, aber 5 V an der roten VCC-Ader.

### 3.4 RS-232-Option (DNP)

MAX3232-Treiber (3,3 V-Typ, DIP-16) `U4` und D-Sub-9-Stecker `J4`. Anschluss: `TXD1_B` und `RTS1_B` (Puffer-Ausgang von U1) an `T1IN`/`T2IN`, Empfänger `R1OUT`/`R2OUT` über 0-Ohm-Brücken `R42`/`R43` statt `R40`/`R41` an U2. Entweder TTL oder RS-232 (**nie beide bestückt**). Belegung am DB9 als Endgerät (DTE, wie ein PC): Pin 2 RXD (Eingang), Pin 3 TXD (Ausgang), Pin 7 RTS (Ausgang), Pin 8 CTS (Eingang), Pin 5 Masse. Ladekondensatoren 100 nF (für 3,3 V Versorgung laut Datenblatt, **unverifiziert**). Bei Bedarf eines "Gerät"-Anschlusses (DCE) wären Pin 2/3 und 7/8 zu tauschen (Lötbrücken, Entscheidung offen). Der Adapter liefert keine ±12 V außerhalb der Ladungspumpe: keine RS-232-Last über 3 kOhm.

### 3.5 Schutz, Pull-ups, Rückspeisung

- Serienwiderstände: 220 Ohm zwischen J1 und den Puffern (FPGA-Seite), 330 Ohm an den PC-Eingängen, **1 kOhm** an den Ausgängen zum Modul (begrenzt Strom in ein unversorgtes Modul auf etwa 3 mA, Schätzung).
- ESD-Dioden (zwei SMD-Arrays, zum Beispiel PRTR5V0U2X oder USBLC6-2SC6) an den vier J2-Signalleitungen. **ESD** wird hier nur gegen Berührung/Statik geschützt, nicht gegen Dauerüberspannung.
- Pull-ups 10 kOhm nach `+3V3_J5`: `HOST_RXD` (Ruhepegel High = Mark zum PC, solange U1 gesperrt ist), `HOST_CTS_N`, `RXD1`, `CTS1_N`, `DSR1_N`, `ADP_OE_N`, `ADP_INT_N`. Pull-up an TXD (`HOST_RXD`) geht bewusst nach `+3V3_J5`, **nicht** nach `VCC_HOST` (Modulspannung kann 5 V sein).
- **Rückspeisung** (siehe [risks-and-client-board.md](risks-and-client-board.md), A1 bis A3): (1) USB an, Rechner aus: Puffer ohne Versorgung hochohmig, kein Pfad nach `+3V3_J5`. (2) Rechner an, USB getrennt: 1 kOhm vor dem Modul. (3) `VCC_HOST` (J2-Pin 3) ist nur über **Steckbrücke JP1 und Schottky-Diode D1** (Anode `+3V3_J5`, Kathode `VCC_HOST`) mit dem 3,3-V-Netz verbindbar, Standard **offen**. JP1 schließt man nur für Module, die ihre I/O-Spannung aus dem Zielsystem beziehen (zum Beispiel Modul mit Pegelversorgungsanschluss `VCCIO`). `+5V_J5` (J1-Pin 1) ist auf dem Adapter **nirgends angeschlossen**; es gibt keine Brücke dorthin. Der USB-VBUS erreicht damit keine der beiden J5-Versorgungsschienen.

### 3.6 Mechanik, Stecker, Kabel

- **Kabel:** Flachbandkabel 40-adrig, Buchsen (Pfostenbuchse 2x20 mit Zugentlastung) an **beiden** Enden mit **derselben** Seite, gerade Verbindung Pin n zu Pin n (kein Kreuzen, kein Drehen). Länge Vorschlag höchstens 30 cm (Schätzung: Flankenzeit/Reflexion bei 220 Ohm unkritisch bis über 1 m, aber kein Messwert).
- **J1 auf dem Adapter:** derselbe Footprint wie Client-J5 (`IDC-Header_2x20_P2.54mm_Vertical`), damit die Kodierkerbe zu Pin 1 gleich liegt (beim Client **geprüft**: Kerbe auf der Seite der ungeraden Pins). Pin 1 mit Dreieck und quadratischem Pad markieren, "TO CLIENT J5" beschriften. Rote Ader des Flachbandkabels = Pin 1.
- **Warum nicht direkt aufstecken:** Der Stecker steht senkrecht auf der Client-Karte. Eine Adapterkarte parallel zur Client-Karte würde den Nachbarsteckplatz (0,7 Zoll = 17,78 mm, unverifiziert) blockieren. Aber auch die gesteckte **Kabelbuchse** (Schätzung 16 bis 20 mm Bauhöhe über der Client-Karte) kann den benachbarten Steckplatz stören (Mangel C2 in [risks-and-client-board.md](risks-and-client-board.md): empfohlene Lösung rechtwinkliger Stecker auf der Client-Karte).
- **Adapterplatine (Vorschlag):** 90 x 60 mm, zweilagig, 1,6 mm, vier Befestigungsbohrungen M3 (3,2 mm) in den Ecken mit 3,5 mm Randabstand (Standoffs). Maße **Schätzung**: J1 Gehäuse 58,5 x 8,9 mm (aus Footprint), zwei DIP-20 je etwa 27 x 9 mm, DIP-16, DIP-8, Buchsenleiste 15 mm, Modul liegt flach auf J2 mit USB-Anschluss über den Rand überstehend. Ohne DB9 geht auch 80 x 50 mm.

```
   Oberkante (Kabel zur Client-Karte)
 +----------------------------------------------------------+
 | o                  [ J1 2x20, Pin 1 links, Kerbe unten ] o |
 |   Betriebs-LED  LED_TX LED_RX        TP0V TP3V3 TP.. TP..    |
 |   [U3 ID]   [U1 245]   [U2 245]   [U4 MAX3232 DNP]          |
 |   JP1 SJ1 SJ2                                               |
 | o  J2 (6-Pin-Buchse, Modul liegt darüber, USB-Stecker       o |
 |    ragt über die linke/untere Kante)     [J4 DB9 DNP, Kante]  |
 +----------------------------------------------------------+
```

- **Strombudget** (Zahlen und Herleitung: [risks-and-client-board.md](risks-and-client-board.md), Abschnitt 4): Das 3,3-V-Netz kommt aus dem 5-V-Netz: `+8V` -> Polyfuse 3 A -> L7805 -> `+5V` -> LM1117T-3.3 -> `+3.3V` (aus `power.kicad_sch`, geprüft). Verfügbarer Strom für J5 grob 0,2 bis 0,5 A (Schätzung, der Verbrauch des TE0725-Moduls ist im Repository nicht belegt). Adapterstrom: etwa 10 mA Grundlast, höchstens etwa 30 mA mit RS-232, 0 mA aus `+5V`. Budget für jeden J5-Adapter: **100 mA je Schiene**, bis der Modulstrom gemessen ist.

## 4. Risiken (Kurzfassung, Details in [risks-and-client-board.md](risks-and-client-board.md))

1. **Rückspeisung** (USB an, Rechner aus; Rechner an, USB aus). Gegenmaßnahme: Puffer aus `+3V3_J5`, 1 kOhm, keine Verbindung von VBUS/`VCC_HOST` zu `+5V`/`+3.3V` ohne Diode und Steckbrücke.
2. **Falsche Pegel/Pinreihenfolge** am TTL-Anschluss (CH340-Module mit 5 V, vertauschtes Modul). Gegenmaßnahme: Messen vor dem Stecken, 5-V-feste Puffereingänge (unverifiziert), Beschriftung.
3. **Client-J5 ohne jeden Schutz** (kein Widerstand, keine ESD-Diode, kein Pull-up, kein Sicherungselement, `+5V` neben `+3.3V`). Beim Hot-Plug und bei Kabel- oder Adapterfehlern ist das FPGA direkt betroffen.
4. **115200 Baud gegen 8080 mit 2 MHz**: etwa 17 Befehle je Zeichen (Schätzung), FIFO im FPGA und Zeilenquittung nötig; Voreinstellung 9600 Baud.
5. **Verwechslung der beiden J5** (Master 2x08, Client 2x20) in Doku und Gesprächen.
6. **Unverifizierte Datenblattaussagen** (Ioff, 5-V-Toleranz, Pinbelegung MAX3232, Moduldaten): vor Layout prüfen.
7. **Masseschleife** PC/Netzteil/Gehäuse; USB-Isolator als spätere Option.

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

## 6. Plan für Entwurfsdateien (KiCad)

**Ergebnis der Prüfung dieser VM:** `kicad-cli` **ist** installiert (Version 10.0.9, `/usr/bin/kicad-cli`), das Python-Modul `pcbnew` ist importierbar, und die Systembibliotheken (Symbole/Footprints) liegen unter `/usr/share/kicad`. Die Annahme im Auftrag ("vermutlich nicht installiert") trifft nicht zu. Damit sind ERC und DRC hier **prinzipiell möglich**, und die Netzlisten-Auswertung wurde bereits für die J5-Prüfung benutzt.

Trotzdem wurden **keine KiCad-Dateien erzeugt**, aus zwei Gründen: (1) Mehrere offene Entscheidungen (Abschnitt 7: Modultyp, RS-232, Schutzstufe, Größe, Änderungen an der Client-Karte) ändern die Netzliste und den Umriss. Dateien jetzt zu schreiben wäre Wegwerfarbeit. (2) Von Hand geschriebene KiCad-10-Dateien (Symbole eingebettet, Koordinaten, Netze) wären erst durch ERC/DRC und Sichtprüfung im Editor belastbar. Eine Sichtprüfung ist auf der VM nicht möglich.

**Nächster Schritt (auf dem Mac mit KiCad 10 oder per Skript mit anschließender ERC-Prüfung):**

1. Neues Projekt `s100-j5-serial-adapter` im Ordner `s100-j5-serial-adapter/` (Dateien `s100-j5-serial-adapter.kicad_pro/.kicad_sch/.kicad_pcb`, wie bei `s100-bus-client/` direkt im Ordner, nicht in Unterordner).
2. Bibliotheken wie in `s100-bus-client/fp-lib-table`: projektlokal mit `${KIPRJMOD}`, `ProtoFlow.pretty` (DIP-20, axiale Widerstände, Scheibenkondensatoren) aus `s100-bus-client/` kopieren; `mals-library-pcb` wird **nicht** gebraucht (kein S-100-Kantenstecker). Übrige Footprints aus den KiCad-Standardbibliotheken (Kandidaten in [bom-candidates.md](bom-candidates.md), Abschnitt 4, auf der VM geprüft). Symbole: `Connector_Generic:Conn_02x20_Odd_Even` (wie Client-J5), `Connector:Conn_01x06_Socket`, `Interface_UART:MAX3232`, `Memory_EEPROM:24LC02`.
3. Namenskonventionen wie auf den bestehenden Karten: Masse **`0V`** (nicht `GND`), `+3V3_J5` als Versorgungsnetz, aktiv-tiefe Signale mit `*` (im Schaltplan `RTS1*`, in VHDL `rts1_n`; die `_N`-Namen in [bom-candidates.md](bom-candidates.md) sind für die Netzliste in `*` umzusetzen). `+3V3_J5` und `0V` mit `PWR_FLAG` versehen. J1-Pin 1 (`+5V_J5`) und `AUX_RSV` (J1-Pin 13) mit "nicht verbunden"-Flagge.
4. Netzklassen nach `s100-bus-client.kicad_pro`: `Default` 0,25 mm Leiterbahn/0,127 mm Abstand, Via 0,6/0,3 mm; `Power` (`+3V3_J5`) 0,4 mm/0,2 mm; `GND` (`0V`) 0,4 mm/0,2 mm mit Massefläche auf beiden Lagen. Entwurfsregeln für PCBWay: Mindestleiterbahn 0,127 mm, Mindestabstand 0,127 mm, Kupfer-Randabstand 0,5 mm, Mindestlochabstand 0,25 mm (so im Client-Projekt eingestellt, **geprüft**; die Fertigungsgrenzen von PCBWay selbst sind **unverifiziert**).
5. Nach jedem Schritt `kicad-cli sch erc --severity-all --exit-code-violations s100-j5-serial-adapter.kicad_sch` und `kicad-cli pcb drc --severity-all --exit-code-violations s100-j5-serial-adapter.kicad_pcb` (Befehle auf dieser VM mit `--help` geprüft). Regel `.cursor/rules/kicad.mdc` des Repositorys beachten (ERC/DRC nach jeder Änderung, keine Fertigungsreife ohne Prüfbeleg).
6. Netzlisten-Abgleich: Netzliste exportieren (`kicad-cli sch export netlist --format kicadxml`) und mit der Tabelle in [bom-candidates.md](bom-candidates.md), Abschnitt 3 sowie mit [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv) vergleichen (Skript wie die J5-Prüfung dieser Spezifikation).
7. Erst danach BOM, Positionsdatei und Fertigungsdaten für PCBWay (Muster: `s100-bus-client/bom/`, `pcbway_production/`).

Rolle der Datei [j5-profile-serial-v1.csv](j5-profile-serial-v1.csv): Quelle für VHDL-Portliste und XDC-Zeilen (zum Beispiel `exp[0]` = `TXD1`). Die XDC selbst gehört dem anderen Bearbeiter und wird hier nicht verändert.

## 7. Offene Fragen an den Auftraggeber (nur echte Entscheidungen)

1. **USB-Modul:** (a) 6-Pin-FTDI-Pinout-Modul mit FT232RL oder FT231X, (b) 6-Pin-Modul mit CP2102N, (c) CH340-Modul, (d) nur TTL-Stiftleiste, kein Modul vorgesehen. **Empfehlung: (a) oder (b), beide kaufen und testen** (Steckmodul macht den Typ austauschbar). CH340 nur mit Pegelmessung. Auswirkung: Pinbelegung J2, Schutzstufe.
2. **RS-232-Stufe (MAX3232, DB9):** (a) Footprint bestücken lassen (DNP), (b) bestückt liefern, (c) weglassen. **Empfehlung (a).** Wenn (b): DTE oder DCE Verdrahtung festlegen (Empfehlung DTE wie ein PC).
3. **Schutzstufe:** (a) nur Widerstände und ESD, (b) zusätzlich zwei 74LVC245-Puffer. **Empfehlung (b)**, weil die Client-Karte keinen eigenen Schutz hat. Vorher Datenblatt (Ioff, 5-V-Eingänge, DIP-Lieferbarkeit) prüfen.
4. **Adaptergröße/Befestigung:** (a) 90 x 60 mm mit DB9-Platz, (b) 80 x 50 mm ohne DB9, (c) kleinere Karte ohne Kanal-2-Stecker. **Empfehlung (a)**, wenn Frage 2 (a) oder (b); sonst (b).
5. **Client-Karte J5 jetzt ändern?** (a) Serienwiderstände 220 Ohm (C1), rechtwinkliger Stecker am Rand (C2) und PTC an Pin 1 und 3 (C3), (b) nur Serienwiderstände, (c) nichts ändern und alles am Adapter kompensieren. **Empfehlung (a)** vor der Bestellung von Rev 2. Mit dem Bearbeiter der Client-Karte abstimmen.
6. **Kanal 2:** (a) nur Pins reservieren, (b) zusätzlich Buchsenleiste J3 (DNP) auf dem Adapter vorsehen. **Empfehlung (b)** (billig, aber ohne Funktion in v1).
7. **Auswertung des DTR-Signals (`DSR1_N`):** (a) nur Statusbit, (b) zusätzlich Reset des Rechners (Arduino-Trick). **Empfehlung (a)**, weil das Öffnen eines COM-Ports DTR bewegt (Risiko A11).
8. **Handbuch:** Bitte PDF im Repository ablegen (Pfad nennen). Davon hängen die Registerangaben in Abschnitt 5 und die Testfälle S1 bis S11 ab.
