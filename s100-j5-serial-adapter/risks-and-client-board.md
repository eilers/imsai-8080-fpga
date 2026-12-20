# Risiken, Prüfung und Mängel der Client-Karte an J5

Teil der Spezifikation, Übersicht in [README.md](README.md). Nur Fehler, Risiken und Unbekanntes. Die Client-Karte (Revision 2) ist laut Auftraggeber **noch nicht bestellt**, wurde hier aber **nicht verändert**.

Abkürzungen: **J5** = 2x20-Erweiterungsstecker der Client-Karte ("Client-J5"; der Bus-Master hat ein anderes `J5`, 2x08); **FPGA** = Field Programmable Gate Array; **ESD** = Electrostatic Discharge; **PTC** = Positive Temperature Coefficient (rücksetzbare Sicherung); **LDO** = Low Dropout Regulator (Linearregler mit kleiner Mindestspannung); **FIFO** = First In First Out (Pufferspeicher); **VCCO** = Versorgung der Ausgangstreiber einer FPGA-Bank; **PUDC_B** = Pin, der festlegt, ob FPGA-Pins während der Konfiguration schwache Pull-ups haben; **TP** = Test Point (Prüfpunkt); **XDC** = Xilinx Design Constraints.

Kennzeichnung: **geprüft** = hier am Repository, an `kicad-cli`/`pcbnew` (KiCad 10.0.9 auf der VM) oder an der Simulation belegt. **Schätzung** = Rechnung aus Annahmen. **unverifiziert** = aus dem Gedächtnis oder ungeprüft.

## 1. Prüfung der J5-Pinnummern (Ergebnis)

Alle 40 Pins des Client-J5 wurden mit `kicad-cli sch export netlist` neu ausgelesen und stimmen mit dem Bericht `j5-mio-sio-discovery.md` überein (Pin 1 `+5V`, Pin 3 `+3.3V`, ungerade Pins 5..35 `EXP0..EXP15`, alle geraden Pins und 37, 39 `0V`). Auch die Ball- und Modulleisten-Zuordnung in `te0725_s100_client_rev2.xdc` (Zeilen 134-149) ist 16 von 16 konsistent. **Inkonsistenzen gefunden:**

| Nr | Befund | Beleg | Folge |
|---|---|---|---|
| K1 | `s100-bus-client/docs/port-plan.md` beschreibt noch einen 16-poligen Stecker, tatsächlich ist J5 ein 2x20-Stecker (40 Pins, 16 Signale) | Netzliste, `pcbnew` | Doku falsch, Hardware ist maßgeblich |
| K2 | Die Zuordnung J5-Pin zu `EXPn` steht in keiner Dokumentation (nur im Schaltplan und jetzt in `pin-profile.md`) | Repository durchsucht | nachgeholt |
| K3 | Namenskollision `J5` (Master 2x08 CP-A-Adapter, Client 2x20 Erweiterung) | Bericht R6 | Verwechslungsgefahr in Gesprächen und Skripten |
| K4 | Die Annahme im Auftrag/Bericht, `kicad-cli` sei auf der VM nicht installiert, trifft nicht zu: `kicad-cli` und das Python-Modul `pcbnew` in Version 10.0.9 sind vorhanden (Projekte sind mit 10.0.7 erstellt, laden aber) | Aufruf | Prüfungen wie ERC und DRC sind hier prinzipiell möglich (siehe README, Entwurfsdateien) |

## 2. Risiken des Adapters

Priorität H = kann Hardware beschädigen, M = verursacht Fehlfunktion oder Zeitverlust, N = lästig.

| Nr | Prio | Risiko | Bewertung | Gegenmaßnahme im Entwurf |
|---|---|---|---|---|
| A1 | H | **Rückspeisung** USB eingesteckt, S-100-Rechner aus: Modul-TXD (3,3 V) treibt über die Leitung in die abgeschalteten FPGA-Pins, über deren Schutzdioden in die 3,3-V-Schiene (Phantomversorgung) | Mit 330 Ohm Reihenwiderstand bis etwa 8 mA je Pin (Schätzung), viele Pins = Dutzende mA in ein unversorgtes Netz. Kann den Bootvorgang stören und die Bank-35-Schutzdioden belasten. | Schutzstufe B: 74LVC245 (Datenblatt-Merkmal "Ioff", **unverifiziert**, vor Bestellung prüfen) mit Versorgung aus `+3V3_J5`: bei ausgeschaltetem Rechner sind die Puffer hochohmig. Kein Weg von `VCC_HOST` zu `+3V3_J5` oder `+5V_J5` (nur über JP1/D1, Standard offen). |
| A2 | H | **Rückspeisung** Rechner an, USB nicht eingesteckt: Pufferausgang (3,3 V) treibt in den unversorgten Modulchip (Schutzdiode nach dessen VDD) | wenige mA, kann den Chip teilweise anlaufen lassen (Enumerierungsprobleme). | 1 kOhm Reihenwiderstand zum Modul (R10, R11) und 10 kOhm Pull-up auf `+3V3_J5` statt auf `VCC_HOST` |
| A3 | H | **VBUS an `+5V`/`+3.3V`**: Ein FTDI-Kabel/Modul liefert an Pin 3 die 5-V-VBUS. Wird sie mit `+5V_J5` verbunden, speist ein PC-USB-Port (500 mA) das S-100-Netz zurück bzw. der 7805 des Rechners treibt gegen den USB-Port | Zerstörung eines der beiden Regler oder eines USB-Ports möglich | `+5V_J5` auf dem Adapter **nicht verbunden**. J2-Pin 3 hängt nur über Schottky-Diode D1 und Steckbrücke JP1 an `+3V3_J5` (Standard offen). Kein Lötbrücken-Pfad nach `+5V`. |
| A4 | H | **3,3 V gegen 5 V**: Auf J2 steckt ein Modul oder Kabel mit 5-V-Pegel (CH340-Module, falsch gesetzte FTDI-Lötbrücke) | Ohne Puffer: Zerstörung der FPGA-Pins (nicht 5-V-tolerant). | Schutzstufe B: 74LVC245-Eingänge vertragen laut Datenblatt 5,5 V (**unverifiziert**) bei VCC = 3,3 V; J2-Eingänge zusätzlich mit 330 Ohm und ESD-Diode. Vor erstem Einstecken TXD-Pegel des Moduls messen. |
| A5 | H | **Verdrehtes oder falsches Modul** (Pinreihenfolge der 6-Pin-Module ist nicht einheitlich: Pin 1 kann GND oder DTR sein) | GND-Pin trifft DTR, VCC trifft TXD usw. Mit Schutzstufe B meist ohne Schaden, aber `VCC_HOST` kann 5 V auf `HOST_RXD`-Netz legen (1 kOhm und Pufferausgang stehen dagegen) | Beschriftung GND/CTS/VCC/TXD/RXD/RTS an J2 auf der Platine, Pin-1-Markierung, Buchsenleiste gepolt (Pin 1 quadratisch). Pinout des gekauften Moduls vor dem Stecken prüfen. |
| A6 | H | **Pin 1/Pin 3 benachbart**: `+5V` (Pin 1) und `+3.3V` (Pin 3) liegen nebeneinander in einer Reihe (2,54 mm). Ein Defekt am Kabel oder Adapter, der beide verbindet, legt 5 V auf das 3,3-V-Netz des FPGA-Moduls. | Artix-7-Bank-35 und Modul-3,3-V sind nicht 5-V-fest (Grenzwert etwa 4 V, **unverifiziert**) | Adapter v1 verbindet Pin 1 nicht. Kabel sichtsprüfen (Durchgangsprüfung zwischen Pin 1 und 3 vor dem Einschalten). Client-Karte: siehe C3. |
| A7 | M | **Hot-Plug des J5-Flachbandkabels** bei eingeschaltetem Rechner | IDC-Stecker haben keine voreilende Masse. Beim Stecken können Signalpins vor der Masse Kontakt haben (ESD, Schwingen). FPGA-Pins ohne Schutz. | Dokumentation: J5-Kabel nur im ausgeschalteten Zustand stecken. USB-Stecken ist unkritisch (Puffer). Reihenwiderstände 220 Ohm. |
| A8 | M | **Masseschleife** PC (Netzteil-Schutzleiter) - USB-Kabel - Adapter - Flachband - Client-Karte - S-100-Netzteil | Der IMSAI hat ein Metallchassis, das Netzteil ist geerdet oder nicht (unbekannt). Ausgleichsströme laufen über USB-Schirm und Flachbandmasse. Störungen bei 115200 Baud möglich, Zerstörung unwahrscheinlich. | 22 Massepins am Kabel (alle 40 Adern 1:1). USB-Isolator als spätere Option (nicht in v1, Aufwand und Kosten, begrenzt auf Full-Speed, **unverifiziert**). Rechner und PC möglichst am gleichen Netzstrang/gleicher Steckdosenleiste betreiben. |
| A9 | M | **115200 Baud gegen 2-MHz-8080**: Bitzeit 8,7 us, Zeichenzeit 86,8 us = 174 Zyklen zu je 0,5 us. Ein 8080-Befehl braucht 4 bis 18 Takte, im Mittel etwa 10 (5 us, Schätzung). Zwischen zwei Zeichen passen also etwa 17 Befehle, ein Hex-Lader braucht deutlich mehr. | Zeichen gehen verloren (Überlauf), wenn kein Puffer und keine Flusskontrolle vorhanden sind. Bei 9600 Baud (1,04 ms je Zeichen, etwa 200 Befehle) unkritisch. | FIFO im FPGA (mindestens eine Hex-Zeile, also 64 Byte, besser 256), `RTS1_N`, zeilenweise Quittung durch den Lader, Voreinstellung 9600 Baud. Siehe README, Abschnitt Testplan. |
| A10 | M | **Zustand der EXP-Pins vor/bei der Konfiguration** unbekannt (`PUDC_B` des Moduls ungeprüft, keine Pull-ups in der XDC) | `TXD1` kann beim Einschalten Zufallspegel zum PC schicken, Adapterpuffer könnten falsch freigegeben werden | `ADP_OE_N` hat Pull-up auf dem Adapter (gesperrt). `HOST_RXD` und `HOST_CTS_N` haben Pull-up auf `+3V3_J5`. Das FPGA hält alle `EXPn` bis zur ID-Prüfung als Eingang. |
| A11 | M | **DTR/RTS beim Öffnen des COM-Ports**: Betriebssysteme und Terminalprogramme setzen DTR/RTS beim Öffnen und Schließen (pyserial setzt beide standardmäßig aktiv) | `DSR1_N` zuckt bei jedem Öffnen. Würde das als Reset genutzt, resettet jedes Öffnen den Rechner. | `DSR1_N` nur als Statusbit verwenden (README, Fragen). |
| A12 | M | **Treiber/Gerätename**: Chips ohne Seriennummer (CH340) bekommen je nach USB-Port wechselnde Gerätenamen (`/dev/cu.usbserial-...`) | Skripte brechen | Modul mit Seriennummer (FTDI, CP2102N). |
| A13 | M | **Bauteil-Unverifiziertes**: Ioff und 5-V-Toleranz von 74LVC245A, Pinbelegung MAX3232, Lieferbarkeit DIP-Version, Footprint-Maße, EEPROM-Typ, Modul-Pinouts, LED-Ströme | Entwurf kann an einzelnen Punkten falsch liegen | Datenblattprüfung vor Layout (Liste in bom-candidates.md) |
| A14 | M | **8251/SIO-2-Registerverhalten nur aus dem Gedächtnis** | falsch emulierte Bits brechen Software, nicht die Hardware | Quelle prüfen (README, Abschnitt "Registermodell"), Kreuzprüfung mit dem z80pack-Simulator im Repository |
| A15 | N | **Fälschungen** (FT232, CH340-Module mit falscher Beschriftung) | Treiberprobleme | seriöser Händler |
| A16 | N | **Bank-35-Pegel 3,3 V** beruht auf 0-Ohm-Brücke am Modul, Modul-Schaltplan nicht im Repository | falsche Bank-Spannung (zum Beispiel 2,5 V) macht alle Pegelannahmen ungültig | vor dem ersten Anschluss 3,3 V an einem `EXPn`-Pin messen, wenn das FPGA einen Ausgang auf High treibt |

## 3. Mängel der Client-Karte (Rev 2) bezogen auf Adapter

Rev 2 ist nicht bestellt: Alles unten Genannte lässt sich kostengünstig auf der Client-Karte beheben. **Empfehlung "Client" heißt: auf der Client-Karte ändern. "Adapter" heißt: auf der Adapterkarte ausgleichen.** Aufwand: L = wenige Minuten bis eine Stunde Schaltplan/Layout, M = Layoutänderung mit Neuroute einzelner Leitungen, H = mehrere Stunden und Änderung am Umriss/Bauteilplatz. Nutzen: H = verhindert Zerstörung oder Blockade, M = senkt Risiko deutlich, L = Bequemlichkeit.

| Nr | Mangel | Beleg | Option "Client" (Aufwand, Nutzen) | Option "Adapter" (Aufwand, Nutzen) | Empfehlung |
|---|---|---|---|---|---|
| C1 | **Kein Serienwiderstand, kein ESD-Schutz an `EXP0..EXP15`**: alle 16 Leitungen hängen direkt an Bank-35-Pins (Netzliste: nur `J5` und `J4`/`J3`) | geprüft | 16 Widerstände 220 Ohm (zum Beispiel 2 x Widerstandsnetzwerk 8 isoliert, DIP-16, Aufwand M: 16 Leitungen aufteilen), optional Dioden-/TVS-Arrays (SMD, Aufwand M, Nutzen M). Nutzen H: schützt FPGA gegen alles hinter dem Kabel (Adapter, Kabel, Hot-Plug, ESD). | Widerstände (R1..R9) und Puffer sind bereits im Entwurf. Schützt aber nur gegen Fehler **auf** dem Adapter, nicht gegen Kabel, Hot-Plug oder fremde Adapter. | **Client ändern**: Serienwiderstände 220 Ohm. Adapter-Schutz bleibt zusätzlich. |
| C2 | **Stecker J5 mechanisch**: senkrechter 2x20-Wannenstecker 1,6 mm vom oberen Platinenrand. Gesteckte Kabelbuchse (Stecker plus Buchse etwa 16 bis 20 mm Bauhöhe, **Schätzung**) ragt über den Steckplatzabstand von 0,75 Zoll = 19,05 mm hinaus (Quelle: IEEE 696-1983, Abschnitt 4.2.2, gedruckte Seite 38: 19,05 mm, mindestens 18,80 mm; IEEE = Institute of Electrical and Electronics Engineers; die Backplane V5 dieses Projekts nutzt ebenfalls 19,05 mm; der frühere Wert 17,78 mm war falsch; der **Wert des IMSAI-Käfigs selbst ist in den vorliegenden IMSAI-Handbüchern nicht abgedruckt**, 19,05 mm ist der IEEE-Wert und kein am IMSAI-Käfig gemessenes Maß). Der Wannenstecker allein (Würth 61204021721, Schachthöhe 9,10 ± 0,15 mm, Worst Case 9,25 mm) lässt zwischen Schachtoberkante und der Rückseite der Nachbarkarte **19,05 - 1,6 (Platine) - 9,25 = 8,2 mm** (**7,95 mm** beim IEEE-Minimum 18,80 mm). Die gesteckte Kabelbuchse (Schätzung 16 bis 20 mm Bauhöhe) ist deutlich höher als der Stecker allein; der Nachbarsteckplatz auf der Bestückungsseite ist wahrscheinlich nicht nutzbar. **Unbekannt** bleibt die Höhe von Käfig und Deckel über der Kartenoberkante. **Entscheidung des Anwenders:** Die J5-Bohrungen (J5 = Steckverbinder der Client-Karte für den Adapter) bleiben bei 1,1 mm (von Würth empfohlener Bohrdurchmesser). Ein **Muster** aus Wannenstecker, Kabelbuchse und Flachbandkabel soll im IMSAI-Käfig angepasst werden, **bevor** die Client-Karte bestellt wird; dieser Test ist noch **nicht** durchgeführt. Die Kodierkerbe liegt zur Platinenmitte. | `pcbnew`: Körper y = 24,4 bis 33,3 mm, Kante y = 22,86 mm | Rechtwinkliger Wannenstecker (`IDC-Header_2x20_P2.54mm_Horizontal` existiert in KiCad) am oberen Rand, Steckrichtung nach oben aus dem Kartenkäfig. Aufwand M bis H (Footprint, Bohrungen, Beschriftung, 16 Leitungen neu führen, Umrisskontrolle), Nutzen H für den Kartenkäfig. | Nicht ausgleichbar. Ein "flaches" Kabel hilft nicht gegen die Höhe der Buchse. | **Client ändern**, nachdem ein Muster der Buchse am Original-Käfig gemessen wurde. |
| C3 | **Versorgungspins ungeschützt**: je ein Pin `+5V` (Pin 1) und `+3.3V` (Pin 3), direkt an den Netzen, keine Sicherung, Leiterbahn 0,4 mm (Netzklasse `Power`), `+5V` und `+3.3V` liegen nebeneinander. | geprüft (Netzliste, `.kicad_pro`) | je ein rücksetzbare Sicherung (PTC, 250 bis 500 mA) in Reihe an Pin 1 und Pin 3, neue Netze `J5_5V`/`J5_3V3`. Aufwand L bis M. Nutzen M (Kabelkurzschluss legt sonst Modul-3,3-V und 7805 lahm, bei 5 V auf 3,3 V ist FPGA gefährdet). Spannungsabfall am PTC (etwa 0,5 bis 2 Ohm) bei 40 mA: 20 bis 80 mV, tolerierbar. | PTC F1 auf dem Adapter schützt nur vor Fehlern am Adapter, nicht vor dem Kabel. | **Client ändern**: PTC. Pin-Reihenfolge: ein Masse-Pin zwischen Pin 1 und Pin 3 würde Kurzschluss 5 V auf 3,3 V verhindern, bedeutet aber Neuzuordnung J5 (Aufwand M, Nutzen M). Optional. |
| C4 | **Kein Strombudget dokumentiert**: Die Vorgabe 0,8 A für `+3.3V` (`.kicad-mcp/project_spec.json`) ist nicht nachgerechnet. Das Modul (XC7A15T, Verbrauch im Repository nicht belegt) belastet denselben LM1117 (laut Datenblatt etwa 0,8 A, **unverifiziert**) | geprüft (Netzliste: Modul, 6 x 74LVC245A, 74HC595, Pull-ups, Q1..Q16) | Strom am Modul messen oder aus dem Vivado-Leistungsbericht lesen, dann Budget festlegen. Aufwand L. Nutzen M. | Adapter bleibt unter 100 mA (siehe README). | **Messen**, nicht ändern. Adapter-Budget 100 mA je Schiene festlegen, bis gemessen wurde. |
| C5 | **Kein Reset-, Takt-, ID-, I2C-, Interruptpin** | geprüft | zusätzliche Pins nicht möglich (alle 84 Modulpins vergeben, J5 ist die einzige Reserve) | Im Profil `serial v1` gelöst: `ADP_OE_N`, I2C-ID, `ADP_INT_N`, `AUX_RSV` aus den 16 EXP-Leitungen. Kosten: weniger Signale für Nutzdaten. | **Adapter/Profil** (erledigt). |
| C6 | **Keine definierte Einschaltsequenz/Pull-ups**: Der Zustand der `EXPn` bis zum Ende der Konfiguration hängt von `PUDC_B` ab (Modul-Schaltplan nicht im Repository) | R10 im Bericht, XDC ohne Pull-ups | Pull-ups/Pull-downs auf der Client-Karte nur für `ADP_OE_N`-Leitung (EXP6) wären nötig, wenn der Zustand unbestimmt ist. Aufwand L. Nutzen M. | Pull-up `ADP_OE_N` auf dem Adapter (steht im Entwurf). Funktioniert für alle Profile, die den Kern einhalten. | **Adapter**. Zusätzlich `PUDC_B`-Verhalten prüfen (Schaltplan/Messung). |
| C7 | **Keine Prüfpunkte an J5** (25 TP auf der Karte: 22 an Bus-/Steuersignalen, 3 an `0V`; keiner an `+3.3V`, `+5V`, `+8V` oder `EXPn`) | geprüft (Netzliste, TP1..TP25) | 3 bis 4 Prüfpunkte (`+3.3V`, `+5V`, 0V, ein EXPn) neben J5. Aufwand L. Nutzen L. | Prüfpunkte auf dem Adapter (TP1..TP6) | **Adapter** (nur Prüfpunkte), Client unverändert. |
| C8 | **Bezeichnung J5 doppelt** (Master/Client) | geprüft | Umbenennen auf zum Beispiel `J6`: berührt Netzlisten, `gen_board.py` und Dokumentation (Aufwand M), Nutzen L | Dokumentationsregel "Client-J5" und "Master-J5" | **Adapter/Doku**, nicht umbenennen. |
| C9 | **XDC ohne `SLEW`, `DRIVE`, `PULLUP` an `exp`** (Vivado-Standard: 12 mA, schnelle Flanke) | XDC Zeilen 134-149 | XDC-Änderung (nicht Teil dieses Auftrags, gehört dem anderen Bearbeiter), Aufwand L. | Reihenwiderstände 220 Ohm dämpfen | **XDC später anpassen** (siehe pin-profile.md, Abschnitt 3.2). |
| C10 | **Dokumentation veraltet** (`port-plan.md` 16-polig, kein ERC/DRC-Nachweis für J5, `bom.csv` Rev 1) | Bericht R4, R5 | Aufwand L | - | **Doku nachziehen**, bevor Rev 2 bestellt wird. |

Gesamtempfehlung: **Vor der Bestellung von Rev 2 drei Änderungen auf der Client-Karte erwägen:** (C1) 220-Ohm-Serienwiderstände, (C2) rechtwinkliger Stecker am oberen Rand, (C3) PTC an Pin 1 und Pin 3. Alles andere lässt sich auf dem Adapter oder im Profil ausgleichen. Die Entscheidung liegt beim Auftraggeber und ist mit dem Bearbeiter der Client-Karte abzustimmen (Datei- und Layoutkonflikte).

## 4. Strombudget (Zahlen)

Quelle der Netzstruktur: `power.kicad_sch` und Netzliste. `+8V` -> Polyfuse F1 3 A -> L7805 (U1, Kühlkörper HS1) -> `+5V` -> LM1117T-3.3 (U2) -> `+3.3V`. Das 3,3-V-Netz hängt also **hinter** dem 7805 (Kaskade): Strom auf `+3.3V` fließt auch durch den 7805.

Lasten laut Netzliste (geprüft: welche Bauteile an welcher Schiene hängen; Ströme sind Schätzungen aus Datenblattwerten im Gedächtnis):

| Schiene | Verbraucher | Strom (Schätzung) |
|---|---|---|
| `+3.3V` | TE0725-Modul (XC7A15T), Stifte J3/J4 5, 6, 45, 46 | im Repository nicht belegt, grob 0,2 bis 0,5 A, **unverifiziert; messen** |
| `+3.3V` | 6 x 74LVC245A, 74HC595, 16 Pull-ups der Open-Collector-Stufen, Widerstandsnetzwerke | wenige 10 mA |
| `+3.3V` | 8 LED über 74HC595 mit 470 Ohm | bis 22 mA |
| `+5V` | 6 x 74ACT245, Eingang LM1117 (trägt die 3,3-V-Last mit), R10 | eigene Last etwa 50 bis 100 mA plus der gesamte 3,3-V-Strom |
| Grenzen | LM1117: laut Datenblatt etwa 0,8 A; 7805: 1,5 A absolut, aber thermisch begrenzt; F1: 3 A | Polyfuse (3 A) schützt den 7805 nicht (zu hoch), nur die Zuleitung |

Verfügbarer Strom für J5 (Schätzung): 0,8 A minus Modul (0,2 bis 0,5 A) minus restliche Karte (etwa 0,1 A) = **etwa 0,2 bis 0,5 A**, aber nur eine Ader am Kabel (AWG28 etwa 0,5 A, Schätzung) und eine Leiterbahn 0,4 mm. **Festgelegtes Budget für einen J5-Adapter: höchstens 100 mA aus `+3.3V` und 100 mA aus `+5V`**, bis das Modul gemessen wurde.

Wärme (Schätzung): 7805 mit etwa 8 V Eingang (S-100-Nennwert, im echten Gerät oft höher, unverifiziert): bei 0,6 A Gesamtstrom (3,3-V-Last 0,5 A, 5-V-Last 0,1 A) etwa (8-5) V x 0,6 A = 1,8 W; bei 11 V etwa 3,6 W. LM1117: (5-3,3) V x 0,5 A etwa 0,85 W. Der Adapter v1 (40 mA) erhöht das um etwa 0,12 W. Beachten: Bei stark belasteter Schiene kann `+8V` unter 7 V fallen (Linearregler braucht etwa 2 V Reserve), unverifiziert.

Adapterverbrauch aus `+3.3V` (Schätzung):

| Zustand | Strom |
|---|---|
| Grundlast (2 Puffer ruhig, EEPROM ruhend, Betriebs-LED, Pull-ups) | etwa 5 bis 10 mA |
| plus 2 Aktivitäts-LED, EEPROM-Lesen, alle Pull-ups auf Low | etwa 15 mA |
| plus MAX3232 mit Last (DB9 bestückt) | etwa 25 bis 30 mA |
| JP1 geschlossen (Modul über `VCC_HOST` versorgt, falls ein Modul das braucht) | zusätzlich Modulstrom 20 bis 50 mA (Datenblatt) |
| `+5V` | **0 mA** (Pin 1 nicht verbunden) |

Fazit: Adapter v1 hält sich unter dem 100-mA-Budget, mit offenem JP1 unter 30 mA.

## 5. Neue Risiken aus Schaltplan und Platine Rev. 1 (20.12.2026)

Nur Befunde aus dem Entwurf; Einzelheiten und Prüfstand: [README.md](README.md), Abschnitt 6.

| Nr | Befund | Beleg | Folge / Maßnahme |
|---|---|---|---|
| E1 | 47-kOhm-Pull-ups (`R33` bis `R37`) an den PC-seitigen Puffereingängen führen nach `+3V3_J5`. Ein 5-V-Modul bei ausgeschalteter Client-Karte speist darüber Strom in `+3V3_J5` zurück | Schaltplan; Strom **Schätzung** (etwa 0,1 mA je Leitung, 2 Leitungen) | Wirkung auf den Client-3,3-V-Regler nicht gemessen. Entscheidung offen (README Abschnitt 7) |
| E2 | ESD-Arrays PRTR5V0U2X mit offenem Versorgungspin | Schaltplan | Datenblatt wurde nicht geprüft (heruntergeladene Datei war kein PDF) |
| E3 | Modul-Ausrichtung an J2 (Platinenrand) und Pinreihenfolge | Platine | **unverifiziert**, vor Bestellung Modul im Maßstab prüfen |
| E4 | Autorouter: lange Leiterbahnen (2009 mm gesamt), 58 Signal-Vias, ein Teil der Masseflächen ist durch Leiterbahnen zerschnitten (durch Vias verbunden) | `pcbnew`-Auswertung | DRC sauber; Rückstrompfade nicht untersucht, bei 115200 Baud unkritisch (Schätzung) |
| E5 | Footprints in den Bibliotheken passen nicht automatisch zu den gekauften Teilen (Wannenstecker, Buchsenleiste, DB9 mit Gehäuse, LEDs) | nur KiCad-Standardfootprints | Maße gegen die Bauteile-Datenblätter prüfen, besonders DB9 (Gehäusekante bündig mit der Platinenkante angenommen) |
| E6 | Kanal 2 (`J3`, `D7`/`D8`, `R48` bis `R51`) ist unbestückt; die Puffer-Pins von Kanal 2 sind dennoch verdrahtet (Ausgänge offen, Eingänge mit 47 kOhm hochgezogen) | Schaltplan | Kein Fehler, aber nie getestet |
| E7 | Programmierung des ID-EEPROMs: `WP` liegt über `R53` fest auf `+3V3_J5` (schreibgeschützt), Schreiben nur mit `R53` entfernt und `R52` bestückt | Schaltplan | Programmiervorgang im Testplan noch nicht beschrieben |
