# Revision 2 des S-100-Client: Entscheidungen und Port-Belegung

Stand: 20. Dezember 2026. Branch `rev2-s100-bus-client`.

Die Karte wird im Verzeichnis `s100-bus-client` ersetzt. Revision 1 bleibt in der
Git-Historie erhalten. Die Handbuch-Auszüge stehen in
`s100-bus-client/docs/imsai-personalities.md`.

---

## 1. Entscheidungen

Die Entscheidungen aus der Abstimmung:

- **Bauform:** Durchsteck-Bauteile (THT, Through-Hole Technology) sind auf der
  Bus-Client-Karte ausnahmsweise gestattet. Die Pegelwandler `U5` bis `U16`
  sitzen im SMD-Gehäuse `TSSOP-20` (SMD, Surface Mounted Device,
  oberflächenmontiert; TSSOP, Thin Shrink Small Outline Package). Die
  Abblockkondensatoren `C20` bis `C31` an diesen Bausteinen sind Chip-Bauform
  `0603`. Der Schutz am Erweiterungsstecker `J5` (IDC-Stecker, Insulation
  Displacement Connector) verwendet Widerstände `R21` bis `R36` in der
  Chip-Bauform `0402`, Schutzdioden `D9` bis `D24` im Gehäuse `SOD-523`
  (kleines Diodengehäuse), Sicherungen `F2` und `F3`
  in der Chip-Bauform `1206` und Kondensatoren `C32` und `C33` in der
  Chip-Bauform `0603`. Durchsteck bleiben die Transistoren `TO-92`, die axialen
  Widerstände, die Widerstandsnetzwerke im SIP-Gehäuse (Single In-line
  Package, einreihig), die Scheibenkondensatoren, die Elektrolytkondensatoren,
  die Leuchtdioden, das Schieberegister `74HC595` im `DIP-16` (DIP, Dual
  In-line Package, doppelreihiges Gehäuse), die Spannungsregler, die Sicherung
  `F1`, die Steckverbinder und die Prüfpunkte.
- **Adressbus:** 16 Adressleitungen `A0` bis `A15`. Die Leitungen `A16` bis `A23`
  und `TMA0*` bis `TMA3*` bleiben unbelegt.
- **DMA:** Die Karte ist aktiver DMA-Master (DMA, Direct Memory Access,
  Speicherdirektzugriff) und Slave.
- **Betriebsarten:** Alle Personalities gleichzeitig auf einer Karte oder je
  Personality auf einer eigenen Karte.
- **Erweiterung:** Oberer Stiftstecker (IDC, Insulation Displacement Connector,
  Flachbandstecker) nur mit `3,3 V`-Signalen, `+5 V`, `+3,3 V` und `0 V`. Keine
  Spannung von `±16 V`. Pegelwandlung übernehmen die Tochterkarten.
- **Konfiguration:** Port-Adressen, Interrupt-Verbindungen und
  Personality-Auswahl liegen im nichtflüchtigen Flash-Speicher des
  TE0725-Moduls. Programmierung über JTAG (Joint Test Action Group,
  Programmierschnittstelle).
- **PIC-8-Zeitgeber:** Takt `PHI` (Pin 24), wie im Handbuch beschrieben.

- **8-fach-DIP-Schalter:** Entfällt. Die Karte hat keinen Schalter mehr. Die
  Leuchtdioden (LEDs) bleiben als Anzeige erhalten.

Offen, weil aus den Entscheidungen nicht eindeutig ableitbar:

- **Flash-Programmierung im Feld:** Ob eine Änderung der Konfiguration ohne
  JTAG-Programmiergerät möglich sein soll (zum Beispiel über einen Bus-Port).

---

## 2. Quelle der Pin-Belegung

Die Modulpins stammen aus `s100-bus-master-fpga/te0725_s100.xdc`. Das Modul
(TE0725) und die Stiftleisten `J3` und `J4` sind identisch, daher übernehme ich
die Zuordnung für alle Signale, die beide Karten gleich nutzen.

**Geklärt:** Das Modul trägt laut Schaltplan `SCH-TE0725-04-21C-1-A.pdf` (Seiten
7 bis 12) den Baustein `XC7A15T-1CSG324C`. Die Kopfzeile der Master-Constraint-Datei
(`XC7A35T/100T`) ist falsch und wird im neuen Projekt korrigiert. Geprüft sind
die Zuordnungen der Stiftleisten zu den Netzen und Bällen:

- Die Stiftleiste `J3` der Karte entspricht dem Modul-Steckverbinder `J2` (Bank 34).
  Alle Stiftnummern in der Master-Datei stimmen mit dem Schaltplan
  (`SCH-TE0725-04-21C-1-A.pdf`, Seite 5) überein. Beispiele: Pin 3 ist
  `B34_L24_N` (Ball `T8`), Pin 29 ist `B34_L12_P` (Ball `T5`, `PHI`).
- Die Stiftleiste `J4` entspricht dem Modul-Steckverbinder `J1` (Bank 35). Auch
  hier stimmen alle Stiftnummern der Master-Datei überein. Beispiel: Pin 21 ist
  `B35_L16_P` (Ball `C2`, `EXP12`).
- Alle 84 Bank-Zuordnungen (Netz zu Ball, Seiten 10 und 11) stimmen mit der
  Master-Datei überein.
- Die Bänke 34 und 35 liegen laut Schaltplan über `0 Ω` auf `3,3 V`. Das bestätigt
  die Annahme für alle Signale.

---

Die vollständige Constraint-Datei mit dieser Belegung liegt unter
`s100-bus-client-fpga/te0725_s100_client_rev2.xdc`. Sie enthält 84 Header-Pins
plus Takt und LED. Alle Ball-Zuordnungen stimmen mit der Master-Datei überein, wo
sich die Pins überschneiden, und jeder Ball kommt nur einmal vor.

## 3. S-100-Signale und FPGA-Pins

Die Stiftnummern sind die Belegung nach dem Pin-Tausch. Sie stimmen mit Abschnitt 9 und mit `s100-bus-client-fpga/te0725_s100_client_rev2.xdc` überein (XDC, die Pin-Zuweisung für Vivado). Die Signale selbst sind dieselben wie auf der Master-Karte, die Stiftnummern nicht. Die Stiftnummern von vor dem Tausch stehen in der Git-Historie.

| FPGA-Signal | Stiftleiste | S-100-Pin | Richtung auf der Karte |
|---|---|---|---|
| `F_A0` bis `F_A15` | `J3-21` bis `J3-24`, `J4-32`, `J3-25` bis `J3-27`, `J3-13` bis `J3-20` (`A0` bis `A3`, `A4`, `A5` bis `A7`, `A8` bis `A15`) | Adressleitungen `A0` bis `A15` (S-100-Pinnummern noch zu prüfen) | Eingang (Slave), Ausgang (DMA-Master) |
| `F_D0` bis `F_D7` | `J3-7`, `J3-8`, `J4-40`, `J3-9`, `J4-38`, `J3-10` bis `J3-12` (`D0` bis `D7`) | Datenbus `DO0` bis `DO7` und `DI0` bis `DI7` | gemeinsam, siehe Abschnitt 5 |
| `F_PHI` | `J3-29` | 24 | Eingang |
| `F_pHLDA` | `J3-35` | 26 | Eingang |
| `F_CLOCK` | `J3-32` | 49 | Eingang |
| `F_PINTE` | `J3-33` | 28 | Eingang |
| `F_pSYNC` | `J3-28` | 76 | Eingang (Ausgang über `F_pSYNC_O`, Abschnitt 4) |
| `F_pDBIN` | `J3-31` | 78 | Eingang (Ausgang über `F_pDBIN_O`, Abschnitt 4) |
| `F_pWR*` | `J3-34` | 77 | Eingang (Ausgang über `F_pWR_O*`, Abschnitt 4) |
| `F_sOUT` | `J3-4` | 45 | Eingang und Ausgang |
| `F_sINP` | `J4-44` | 46 | Eingang und Ausgang |
| `F_sMEMR` | `J4-42` | 47 | Eingang und Ausgang |
| `F_sINTA` | `J3-3` | 96 | Eingang |
| `F_sWO*` | `J4-41` | 97 | Eingang und Ausgang |
| `F_XRDY` | `J4-16` | 3 | Eingang |
| `F_MWRT` | `J3-37` | 68 | nur Eingang (den Impuls bildet der CP-A, Abschnitt 8.4) |
| `F_RDY` | `J4-14` | 72 | Open-Collector (offener Kollektor) |
| `F_INT*` | `J4-18` | 73 | Open-Collector |
| `F_HOLD*` | `J4-20` | 74 | Open-Collector |
| `F_VI0*` bis `F_VI7*` | `J3-48`, `J3-47`, `J3-43`, `J3-41`, `J3-38`, `J3-39`, `J3-42`, `J3-40` | 4 bis 11 | Open-Collector, bidirektional |
| `F_RESET*` | `J4-22` | 75 | Open-Collector, bidirektional |
| `F_SLAVE_CLR*` | `J4-24` | 54 | Open-Collector, bidirektional |
| `F_POC*` | `J4-26` | 99 | Open-Collector, bidirektional |
| `F_PHANTOM*` | `J3-44` | 67 | Open-Collector, bidirektional |

Hinweis zur Tabelle: Die S-100-Pinnummern stammen aus der Bezeichnung im
Handbuch und aus dem Ablauf des IEEE-696-Bus. Die Pinnummern sind vor der
Schaltplanerstellung gegen den Bus-Standard zu prüfen.

---

## 4. Neu belegte Pins

Die Stiftnummern sind die Belegung nach dem Pin-Tausch und stimmen mit Abschnitt 9 überein.

Aus der Master-Zuordnung werden durch die neue Architektur 31 Pins frei. Davon
belegen die sieben Freigaben der Pegelwandler, `F_DSB*`, `F_CDSB*` und die drei
Steuerausgänge zusammen 12 Pins, die LEDs 3. Die restlichen 16 gehen an den
Erweiterungsstecker (12 + 3 + 16 = 31).

| FPGA-Signal | Stiftleiste | Funktion |
|---|---|---|
| `F_DSB_DRV` | `J4-29` | Steuerleitung für `ADSB*`, `SDSB*` und `DODSB*` gemeinsam (drei Open-Collector-Schalter). Im übrigen Text `F_DSB*` |
| `F_CDSB_DRV` | `J4-31` | Steuerleitung für `CDSB*` (ein Open-Collector-Schalter). Getrennt von `F_DSB_DRV` (im übrigen Text `F_CDSB*` und `F_DSB*`), weil `CDSB*` zusammen mit `HOLD*` freigegeben wird, die anderen erst nach `pHLDA` (Abschnitt 8.4, E) |
| `F_pSYNC_O`, `F_pDBIN_O`, `F_pWR_O*` | `J4-28`, `J4-30`, `J3-36` | Ausgänge für die Steuerleitungen (pSYNC, pDBIN, pWR*). Getrennt von den Eingängen, damit der Empfänger nie gegen den FPGA-Ausgang treibt |
| `LS_CTL_TX_OE*` | `J3-30` | Freigabe der Sendebausteine für die Steuerleitungen. Wird direkt aus dem rohen `pHLDA` geschaltet (kombinatorischer Pfad, siehe XDC) |
| `LS_BUS_RX_OE*` | `J4-33` | Freigabe der Empfangsbausteine für Adresse und Status (aktiv niedrig) |
| `LS_DMA_TX_OE*` | `J4-35` | Freigabe der Sendebausteine für Adresse und Status (DMA-Master) |
| `LS_DO_RX_OE*` | `J4-34` | Freigabe des Empfangsbausteins für `DO0` bis `DO7` |
| `LS_DO_TX_OE*` | `J4-36` | Freigabe des Sendebausteins für `DO0` bis `DO7` (DMA-Master) |
| `LS_DI_RX_OE*` | `J4-37` | Freigabe des Empfangsbausteins für `DI0` bis `DI7` (DMA-Master liest) |
| `LS_DI_TX_OE*` | `J4-39` | Freigabe des Sendebausteins für `DI0` bis `DI7` (Slave liest) |
| `UI_SCK` | `J4-43` | Takt des Schieberegisters für die LEDs |
| `UI_LATCH` | `J4-48` | Übernahme der Bedienungsdaten |
| `UI_MOSI` | `J4-47` | Daten zu den LEDs |
| `EXP0` bis `EXP15` | `J4-4`, `J4-8`, `J4-3`, `J4-10`, `J4-12`, `J4-7`, `J4-9`, `J4-11`, `J4-13`, `J4-15`, `J4-17`, `J4-19`, `J4-21`, `J4-23`, `J4-25`, `J4-27` | Erweiterungsstecker J5, 3,3 V (16 Pins, Reihenfolge `EXP0` bis `EXP15`) |

Die Abbildung von `EXP0` bis `EXP15` auf die Stiftreihe des Erweiterungssteckers J5
(IDC, Insulation Displacement Connector, Flachbandstecker) steht im Schaltplan
`s100-bus-client/debug.kicad_sch` und in `s100-j5-serial-adapter/pin-profile.md`.

Pins mit Open-Collector-Ausgang brauchen einen Pull-up auf `+3,3 V` im FPGA
(`PULLUP true` in der Constraint-Datei) und einen Widerstand am Bus. Die
Freigabe-Eingänge der Pegelwandler (OE*) brauchen einen Pull-up auf `+3,3 V`,
damit alle Bausteine beim Laden der Konfiguration abgeschaltet bleiben.

---

## 5. Pegelwandlung

Das Schema folgt dem Prinzip aus dem `s100-bus-master`: Empfangsrichtung mit
`74LVC245A` (3,3 V, fest auf Empfang), Senderichtung mit `74ACT245` (5 V, fest
auf Senden). Richtung und Freigabe sind je Baustein getrennt.

Kritische Stellen:

- **Gemeinsame FPGA-Pins:** Die Leitungen `F_A0` bis `F_A15`, `F_D0` bis `F_D7`
  und die Statusleitungen werden von einem Empfangsbaustein (Ausgang) und einem
  Sendebaustein (Eingang) gleichzeitig berührt. Es darf nie gleichzeitig ein
  Empfang und ein Senden aktiv sein. Das muss die FPGA-Logik sicherstellen,
  bevor die Freigabeleitungen geschaltet werden.
- **Datenleitung:** `F_D0` bis `F_D7` werden von zwei Empfangsbausteinen
  (`DO` und `DI`) getrieben. Beide dürfen nie gleichzeitig aktiv sein.
- **Verzögerung:** Beim Wechsel der Richtung muss eine Totzeit eingeplant
  werden, in der beide Freigaben inaktiv sind.
- **Steuerleitungen (pSYNC, pDBIN, pWR*):** Eigene Empfänger (`74LVC245A`, immer
  freigegeben) liefern die Eingänge `F_pSYNC`, `F_pDBIN`, `F_pWR*`. Eigene Sender
  (`74ACT245`, Freigabe `LS_CTL_TX_OE*`) bekommen die Ausgänge `F_pSYNC_O`,
  `F_pDBIN_O`, `F_pWR_O*`. Die Sender-Eingänge brauchen Ruhepegel (pSYNC und pDBIN
  tief, pWR* hoch) für den Fall, dass `LS_CTL_TX_OE*` vor dem FPGA-Ausgang aktiv wird.
- **Immer freigegebene Empfänger:** `pHLDA`, `PHI`, `RDY` und `XRDY` kommen über
  Empfänger ohne Abschaltung. Die Zustandsmaschine braucht sie auch in der Übergabe.
- **Statusleitungen sM1, sHLTA, sINTA, sSTACK:** Die Sender dieser vier Leitungen
  hängen an `LS_DMA_TX_OE*`. Ihre Eingänge liegen fest auf Masse (`0 V`), die Karte
  treibt sie im DMA tief. Ohne Treiber läge der Abschluss der Hauptplatine bei etwa
  2,7 V, das liest eine Karte als „wahr“. Besonders sM1 würde den STOP-Schalter des
  CP-A beeinflussen. `pHLDA`, Pin 25 und `MWRT` treibt die Karte nie.

---

## 6. Bedienung

- Acht Leuchtdioden werden über ein Schieberegister (`74HC595`, DIP-16) angesprochen.
  Benötigt werden drei FPGA-Pins (`UI_SCK`, `UI_LATCH`, `UI_MOSI`).
- Der DIP-Schalter und das Eingangs-Schieberegister (`74HC165`) entfallen.

---

## 7. Kritische Prüfung dieser Planung

Nur Fehler, Risiken und ungeprüfte Punkte:

- **Pinnummern des Moduls:** Die Zuordnung stammt aus der Master-Constraint-Datei.
  Der Baustein ist `XC7A15T-1CSG324C`. Die Kopfzeile der Master-Datei nennt falsch
  `XC7A35T/100T`. Die Zuordnung der Stiftleisten zu den Balls ist geprüft (Abschnitt 2).
- **Freie Pins:** Die Rechnung der freien Pins ist nach der Änderung von Abschnitt 4
  neu zu prüfen (Erweiterung jetzt 16 statt 21 Pins). Die Zuordnung auf konkrete Stiftnummern ist aber meine Auswahl und
  nicht geprüft: Einige Pins liegen in Bänken mit Taktfähigkeit (`MRCC`, `SRCC`).
  Das muss mit dem Modul-Datenblatt abgeglichen werden.
- **JTAG und Flash-Konfiguration:** Auf Wunsch zurückgestellt. Die Konfiguration
  wird später behandelt.
- **Richtungswechsel:** Die gemeinsamen Datenleitungen erfordern eine FPGA-Logik,
  die Richtung und Freigabe verriegelt. Ein Fehler dort führt zu Kurzschlüssen
  zwischen Ausgängen. Die Logik ist noch nicht geschrieben.
- **Pegel der Erweiterung:** Die Tochterkarten müssen die Pegel umsetzen. Dazu
  gibt es noch keine Festlegung, wie die Versorgung (`+5 V`) belastbar ist.
- **Handbuch-Angaben:** Die Port-Adressen der MIO, PIC-8 und RAM 4A-4 sind im
  Handbuch teils nur über die Texterkennung belegt (siehe
  `imsai-personalities.md`).


---

## 8. Timing-Prüfung: Busübergabe und Slave-Lesen

Stand 10.12.2026. Taktzyklus `tcy` = 500 ns bei 2 MHz (S-100 `CLOCK`, `PHI`).

### 8.1 Quellenlage der S-100-Werte

Es gibt zwei verschiedene Textfassungen. Ihre Werte weichen voneinander ab.

- **Veröffentlichte Norm IEEE 696-1983** (`IEEE_696_1983.pdf`, Scan): Tabelle 8
  (Lese-/Schreibzyklus, PDF-Seite 34, gedruckt Seite 36) und Tabelle 9
  (Busübergabe, PDF-Seite 35, gedruckt Seite 37). Übergabezustände: PDF-Seiten 25 und 26.
- **Entwurfstext** (`ieee696spec.pdf`, 43 Seiten, Abschrift ohne Spalten und ohne
  Legende): Tabelle 4 (PDF-Seiten 42 und 43) und Tabelle 5 (PDF-Seite 43).
  Die Werte der Tabelle 5 sind dort nicht lesbar (verstümmelt). Dieselben Zeilen
  stehen lesbar im Buch „IEEE S-100 Standard“ (`Interfacing-S100.PDF`, PDF-Seite 333,
  gedruckt Seite 317, Tabelle 5).

| Größe | Norm 1983 (Tab. 8/9) | Entwurf/Buch (Tab. 4/5) | Auslegung |
|---|---|---|---|
| pHLDA bis ADSB*, SDSB*, DODSB* tief (`tSET`) | mindestens 0 | mindestens 30 ns | mindestens 30 ns |
| Beide Master treiben Steuerleitungen (`tOV`) | mindestens 0,4 tcy | mindestens 0,5 tcy | mindestens 0,5 tcy = 250 ns |
| Haltezeit Adresse, Status, Daten (`tDH`) | 0,2 tcy, gemessen vom Strobe-Ende bis CDSB* steigend | 0,2 tcy | 0,2 tcy = 100 ns |
| HOLD* steigend bis ADSB*, SDSB*, DODSB* hoch (`tREL`) | höchstens 1,0 tcy | nicht angegeben | höchstens 500 ns |
| φ steigend bis CDSB* Flanke (`tφCDSB`) | 0 bis 0,3 tcy | nur „relativ zu φ“ | 0 bis 150 ns |
| Slave-DI aktiv nach pDBIN hoch | 10 bis 70 ns | 10 bis 25 + 0,1 tcy = 75 ns | höchstens 70 ns |
| Slave-DI hochohmig nach pDBIN tief | höchstens 70 ns | 25 + 0,1 tcy = 75 ns | höchstens 70 ns |
| Adressen stabil vor pSTVAL* tief (`tAST`) | 70 ns | 70 ns | 70 ns |
| pSTVAL* tief bis pDBIN hoch (`tSTDB`) | mindestens 20 ns | 20 ns | 20 ns |

Pegel in XS I (beide Master treiben sie): `pSYNC` tief, `pSTVAL*` hoch,
`pDBIN` tief, `pWR*` hoch, `pHLDA` hoch. Das steht im Entwurf auf PDF-Seite 33
(Abschnitt 2.8.2.3.4) und in der Norm 1983 als Tabelle 7 (PDF-Seite 26).

Die Reihenfolge in XS II unterscheidet sich: Die Norm 1983 beginnt mit der
Freigabe von CDSB* **und** HOLD*, die übrigen Disable-Signale folgen. Der
Entwurf gibt zuerst CDSB* frei, die übrigen Disable-Signale und HOLD* am Ende.
Entscheidung: Wir folgen der veröffentlichten Norm 1983. Das deckt sich mit der
Beschreibung im Wiki von Eilers (XFERI/XFERII: bei der Rückgabe zuerst XFERII*, dann
HOLD*, zuletzt XFERI*). Die Anpassungen an das Frontpanel CP-A Rev 4 und den eigenen
Bus-Master stehen in Abschnitt 8.4.

Abkürzungen: ADSB* = Address Disable, SDSB* = Status Disable, DODSB* = Data Out
Disable, CDSB* = Control Output Disable (alle aktiv tief); pDBIN = Lesestrobe des
Masters; pSTVAL* = Status gültig; pSYNC = Beginn eines Buszyklus; pWR* = Schreibstrobe;
pHLDA = Hold-Bestätigung der CPU; XS I und XS II = Übergabezustände eins und zwei;
DI = Daten zur CPU (Data In); φ = Systemtakt `PHI`.

### 8.2 Bauteilwerte

| Größe | Wert | Quelle |
|---|---|---|
| 8080A Datensetzzeit zu φ2 während DBIN | 150 ns | Intel 8080A, Spalte 8080A |
| 8080A Bus hochohmig nach HOLD | bis 120 ns | Intel 8080A, Spalte 8080A |
| 74LVC245A Laufzeit `tpd`, 3,3 V | höchstens 6,3 ns | Datenblatt (Angabe Stefan) |
| 74LVC245A Abschaltzeit, 3,3 V, 85 °C | höchstens 7,5 ns | TI SN74LVC245A |
| 74ACT245 Freigabe `tPZH`, 5 V, 85 °C | 11 ns (Tabelle ACT) | onsemi 74ACT245 |
| 74ACT245 Abschaltung `tPHZ`, 5 V, 85 °C | 11 ns (Tabelle ACT) | onsemi 74ACT245 |
| Artix-7 `-1`: CLK bis OQ / bis TQ | 0,48 ns / 0,56 ns | DS181 v1.22, Tabelle 24 „OSERDES Switching Characteristic“ (von Stefan bestätigt) |
| Artix-7 `-1`: Ausgangspuffer `LVCMOS33`, Flankensteilheit schnell, 12 mA (`TIOOP`) | 2,93 ns | DS181 v1.22, Tabelle 17 |
| Artix-7 `-1`: Ausgangspuffer `LVCMOS33`, langsam, 8 mA | 3,90 ns | DS181 v1.22, Tabelle 17 |
| Artix-7 `-1`, XC7A15T: Takteingang bis Ausgangspin (`TICKOF`, Standard `SSTL15` schnell) | 6,61 ns | DS181 v1.22, Tabellen 39 und 40 |
| Artix-7: `TIOOP` für `SSTL15` schnell | 1,45 ns | DS181 v1.22, Tabelle 17 |

Abweichung zur Angabe vom 10.12.2026 (von Stefan als Verwechslung der Tabelle bestätigt): Stefan nannte für den 74ACT245 `tPZH` = 9 ns
und `tPHZ` = 10 ns. Im selben Datenblatt stehen diese Werte in der Tabelle für den
Typ **AC**. In der Tabelle für den Typ **ACT** (5 V, −40 bis 85 °C) stehen 11 ns
und 11 ns. Das Bauteil ist der ACT-Typ, weil sein Eingang die 3,3-V-Pegel des FPGA
annimmt. Gerechnet wird mit den ACT-Werten. Mit 9 ns wären die Ergebnisse unten
2 ns besser.

Die Artix-7-Werte 0,48 ns und 0,56 ns gehören zum Ausgangs-Serialisierer (OSERDES) und
gelten nur für dessen Register. Der Ausgangspuffer und der Taktbaum sind darin nicht
enthalten. Für den Weg vom Takteingang des FPGA bis zum Pin gilt `TICKOF` aus den
Tabellen 39 und 40 (6,61 ns, gemessen mit `SSTL15`), korrigiert um den Unterschied der
Ausgangspuffer: 6,61 + (2,93 − 1,45) = **8,09 ns** für `LVCMOS33`, schnell, 12 mA.
Mit der langsamen Flanke (8 mA) wären es 9,06 ns. Das Datenblatt ist die Version 1.22
(Farnell-Kopie). Eine neuere Version kann abweichen und muss gegengeprüft werden.

### 8.3 Befunde

1. **Fehler im Controller (`s100_client_bus_control.vhdl`, Commit `8cd2bd4`).**
   Der Controller schaltet ADSB*, SDSB*, DODSB* und CDSB* gleichzeitig. Die Norm
   verlangt zuerst ADSB*, SDSB* und DODSB* mit den Steuerleitungen auf den Pegeln
   aus XS I, danach nach mindestens 0,5 tcy CDSB*. Die Flanken von CDSB* sind
   außerdem an φ gebunden (0 bis 0,3 tcy nach φ steigend). Die Rückgabe läuft in
   der Reihenfolge der Norm 1983. Der Controller treibt keine Steuerleitungen
   und hat keinen Takteingang für φ. Status: offen, Korrektur im Bus-Interface.

2. **Slave-Lesen über den Zustandsautomaten ist zu langsam.** Kette bis zum Treiben
   von DI: 6,3 ns (74LVC245A) + 30 ns (Synchronisierer und Zustandswechsel) + 20 ns
   (zwei Totzeit-Takte) + 8,09 ns (Takt bis Pin, `LVCMOS33` schnell) + 11 ns
   (74ACT245) = **75,4 ns** gegenüber 70 ns (Norm 1983). Die Grenze wird um 5,4 ns
   überschritten. Auch der Entwurfswert von 75 ns wird knapp verfehlt.
   Abschalten: 6,3 + 30 + 8,09 + 11 = 55,4 ns, das passt (Reserve 14,6 ns).
   Konsequenz: Die DI-Freigabe wird direkt aus pDBIN gesteuert. Der Zustand
   „Lesen vorbereitet“ wird aus der Adresse gesetzt, die 70 ns vor pSTVAL* stabil ist.
   Kette dann: 6,3 + Weg von Pin zu Pin im FPGA + 11 ns. Der Ausgangspuffer allein
   braucht 2,93 ns. Eingangspuffer und Leitungsführung sind nicht aus dem Datenblatt
   belegt und mit 3 bis 5 ns geschätzt. Das ergibt etwa 23 bis 25 ns.

3. **Abstand pHLDA bis DSB.** Die kürzeste Kette im Controller beträgt rund 20 ns.
   Das erfüllt die Norm 1983 (mindestens 0), aber nicht den Entwurf und das Buch
   (30 ns). Auslegung nach dem strengeren Wert: DSB erst setzen, wenn pHLDA am
   FPGA-Pin mindestens 40 ns stabil anliegt (Wartezustand).

4. **Haltezeit.** Nach dem Ende des Strobes (pWR* oder pDBIN) müssen Adresse,
   Status und Daten noch 0,2 tcy = 100 ns gültig bleiben, bevor CDSB* steigt. Der
   Controller beendet den Zyklus bisher anhand eines Anforderungspegels und nicht
   anhand des Strobe-Endes. Das muss gekoppelt werden.

5. **Vivado-Kodierung.** Auf diesem Rechner ist kein Vivado installiert. Das Attribut
   `fsm_encoding` muss im Synthesebericht geprüft werden.

6. **Ausgangspuffer des FPGA.** Gewählt wird `LVCMOS33` mit `SLEW FAST` und
   `DRIVE 12` für alle Ausgänge, die den 74ACT245 oder den 74LVC245A treiben
   (Zeit 2,93 ns statt 3,90 ns bei langsam). Das ist noch nicht in die XDC-Datei
   eingetragen. Schnelle Flanken erhöhen das Übersprechen auf dem Modul. Das ist bei
   den Pegelwandlern von 3,3 V zu prüfen.

7. **Der Controller erfüllt die Regeln aus Abschnitt 8.4 nicht.** Behoben mit
   `s100_client_bus_control.vhdl` (Stand 10.12.2026), siehe 8.5.

### 8.4 Verträglichkeit mit dem Frontpanel CP-A Rev 4 und dem eigenen Bus-Master

„TP-A Rev 4“ lese ich als das IMSAI-Frontpanel CP-A Rev 4 (Bedienfeld; im Repository
`imsai_cp-a/`). Quellen: Netzliste des Schaltplans `imsai_cp-a/imsai_cp-a.kicad_sch`
(mit `kicad-cli` exportiert), `s100-bus-master/MANUAL.md` und
`s100-bus-master-fpga/s100_master.vhdl` (Bus-Master, Gegenstelle für unsere Karte).

**Was die Gegenstelle tatsächlich tut**

1. Der CP-A hat keinen Anschluss an ADSB*, SDSB*, DODSB* oder CDSB*. Im Schaltplan gibt
   es dafür keine Netze. Er sieht nur Pegel auf pSYNC, pDBIN, pWR*, sOUT, sINP, DO5,
   PHI2, POC* und die Adressen A8 bis A15.
2. **Der CP-A erzeugt MWRT (Memory Write, Speicherschreiben) selbst.** Aus der
   Netzliste: Gatter U25 (74LS00) bildet `WR_OR_DEP = pWR* aktiv ODER DEPOSIT` und
   `MWRT = WR_OR_DEP UND NICHT sOUT`. Der Treiber U24 (74LS367) hat seine Freigabe
   dauerhaft an Masse. Folgen:
   - Jeder tiefe Impuls auf pWR*, auch ein Störimpuls beim Bus-Wechsel, schreibt in den
     Speicher, solange sOUT tief ist.
   - MWRT endet erst nach der Laufzeit von drei Bauteilen (zwei NAND-Stufen und der
     Treiber) nach dem Ende von pWR*. Die Haltezeit von Adresse und Daten nach pWR*
     muss diese Laufzeit plus die Haltezeit der Speicherkarte überdecken. Die
     Laufzeiten der 74LS-Bausteine sind noch nicht aus dem Datenblatt belegt.
3. Der STOP-Schalter wartet auf pSYNC hoch und DO5 hoch (Befehlsholzyklus) und zieht
   dann XRDY tief. DO5 ist im 8080-Statuswort das Bit M1.
4. Der Bus-Master (`s100_master.vhdl`, Zeilen 257 bis 274, 371 und 397):
   - Er nimmt HOLD* nach Lesart des Codes nur im Zustand `ST_IDLE`, also zwischen zwei
     Zyklen, an und setzt pHLDA mit der steigenden Flanke von PHI. Hält der CP-A ihn über XRDY in
     einem Wartezustand, wird HOLD* nicht bedient, bis RUN gedrückt wird.
   - Mit pHLDA zugleich schaltet er **alle** Treiber ab: Adresse, Status und Strobes
     (`bus_enable`) und Datenausgabe (`do_enable`). Er schaltet sie auch ab, wenn
     ADSB*, SDSB* oder CDSB* (alle drei für `bus_enable`) beziehungsweise DODSB*
     (für `do_enable`) tief sind. Die Strobes sind also nicht getrennt abschaltbar:
     Die Platine hat für Adresse, Status und Strobes eine gemeinsame Freigabe
     (`LS_BUS_OE*`, MANUAL.md Zeilen 289 bis 291).
   - pHLDA, PHI, CLOCK, PWAIT und PINTE bleiben getrieben.
   - Sobald er HOLD* hoch sieht (zwei Flip-Flops, dann steigende PHI-Flanke), nimmt er
     pHLDA zurück und treibt wieder, sofern keine Disable-Leitung tief ist.
5. Die IMSAI-Belegung weicht von der Norm ab (MANUAL.md, Tabelle „The lines an IMSAI
   uses differently“): Pin 25 ist Φ1, nicht pSTVAL*. MWRT (Pin 68) kommt vom CP-A. Die
   Pins 20, 21, 53, 70 und 71 treibt der CP-A.

**Daraus abgeleitete Auslegung (zu bestätigen)**

A. **Nie treiben:** pHLDA (Eingang, bleibt so), Pin 25, MWRT (Pin 68), die Pins 20, 21,
   53, 70, 71. `F_MWRT` ist in Abschnitt 3 deshalb ein reiner Eingang
   (vorher „Eingang und Ausgang“) (Ausgang nur mit Steckbrücke, wie beim Master `JP1`).

B. **Schreiben im DMA:** Die Karte treibt pWR* und hält sOUT tief. Den
   Speicherschreibimpuls bildet der CP-A. Die Haltezeit nach pWR* (100 ns, Zeile
   `tDH` in 8.1) gilt als Mindestwert. Sie ist zu erhöhen, falls die Summe der
   Laufzeiten im CP-A größer ist. Das ist noch nachzurechnen.

C. **Statuswort:** Im DMA-Zyklus legt die Karte während pSYNC dasselbe 8080-Statuswort
   auf DO0 bis DO7 wie der Master (Tabelle in MANUAL.md). Das Bit DO5 (M1) bleibt
   0. Sonst hält der STOP-Schalter des CP-A den DMA-Zyklus an. Die Statusleitungen
   sM1 (Pin 44), sHLTA (Pin 48), sINTA (Pin 96) und sSTACK (Pin 98) treibt die Karte im
   DMA tief (Abschnitt 5). Ohne Treiber zieht der Abschluss der Hauptplatine sie in der
   Übergabe auf etwa 2,7 V, das ist „wahr“.

D. **XS I (Übernahme):** Mit diesem Master gibt es keine Überlappung der Steuerleitungen:
   Er schaltet sie mit pHLDA gleichzeitig mit Adresse und Status ab. Die Karte
   schaltet die Steuerleitungen direkt aus dem rohen pHLDA frei (ohne Zustandsautomat,
   `LS_CTL_TX_OE*`) mit vorbelegten Ruhepegeln (pSYNC tief, pDBIN tief, pWR* hoch).
   Die Lücke beträgt etwa 20 ns (Schätzung: Der Master schaltet etwa 19 ns nach dem
   pHLDA-Wechsel ab, unsere Treiber sind etwa 40 ns danach aktiv: 16 ns pHLDA zum Bus,
   6,3 ns 74LVC245A, etwa 5 ns FPGA, 11 ns 74ACT245). Die Simulation zeigt 22 ns.
   Ob der Abschluss (270 Ω nach 2,7 V) in dieser Zeit pSYNC oder pDBIN über die
   Schaltschwelle hebt, hängt von der Leitungskapazität ab. Das ist mit dem Oszilloskop
   zu messen. Die Lücke betrifft nur pSYNC und pDBIN. pWR* bleibt in der Lücke hoch und
   löst keinen MWRT aus.

E. **XS I und XS II, Reihenfolge (so im VHDL umgesetzt):**
   XS I: HOLD* tief. Nach pHLDA (zwei Flip-Flops) 40 ns später ADSB*, SDSB* und DODSB*
   tief (`F_DSB*`). Nach 250 ns Überlappung auf die nächste steigende PHI-Flanke
   warten, dann CDSB* tief (`F_CDSB*`) und die Adress-, Status- und DO-Treiber
   freigeben.
   XS II:
   1. Strobe-Ende, danach 100 ns Haltezeit (`C_STROBE_HOLD`, auch bei Reset).
   2. Eigene Adresse-, Status- und DO-Treiber abschalten und 30 ns warten. Der Master
      treibt frühestens etwa 30 ns (Schätzung) nach HOLD* hoch wieder.
   3. HOLD* und CDSB* gemeinsam freigeben (Beginn XS II nach Norm 1983).
   4. Warten, bis pHLDA tief ist (höchstens 450 ns). ADSB*, SDSB* und DODSB* bleiben
      bis dahin tief. Sie halten den Master vom Bus fern.
   5. ADSB*, SDSB* und DODSB* freigeben. Eigene Steuerleitungen noch 30 ns nach
      pHLDA tief treiben (`C_CTL_HOLD`), dann abschalten (Ende XS II). In diesen
      30 ns treiben beide Seiten die Ruhepegel (pSYNC tief, pDBIN tief, pWR* hoch)
      gleichzeitig, das ist ein Gleichlauf ohne Kurzschluss. Eine längere Zeit
      (zuerst 100 ns) führte in der Simulation zu Konflikten, wenn der Master spät
      antwortet.
   Diese Folge erfüllt die Norm 1983, das Wiki und den Master. Sie vermeidet, dass beide
   Seiten Adresse oder Status treiben.

F. **HOLD* ohne Antwort:** Wurde HOLD* gesetzt, hält die Karte es, bis der Master
   antwortet (wegen pSYNC und pDBIN: Zurücknehmen von HOLD* nach einer späten
   Antwort ließe beide Leitungen schwimmen, das hat die Reset-Reihe in der Simulation
   gefunden). Erst nach `C_TIMEOUT` (100 µs) bricht die Karte ab (`O_ABORT`). Im
   STOP-Zustand des CP-A kann die Wartezeit länger sein. Die Persönlichkeit
   (RAM, PIC-8, MIO) muss „wartet auf Freigabe“ sehen.

G. **Reset im Zyklus:** Ein Reset während des Schreibimpulses schaltet die Treiber erst
   nach dem Strobe-Ende und der Haltezeit ab (`O_X2_HOLD`). Sonst käme ein Impuls
   mit falscher Adresse oder falschen Daten in den Speicher (CP-A bildet MWRT aus
   jedem pWR*).

### 8.5 Stand der Umsetzung und Nachweise

Dateien in `s100-bus-client-fpga/`: `s100_client_bus_control.vhdl` (Übergabe),
`s100_client_dma_cycle.vhdl` (Zyklus: Statuswort 82h lesen, 00h schreiben, sMEMR,
sWO*, sOUT und sINP tief, M1 = 0), `s100_client_bus_interface.vhdl` (Pin-Ebene),
`tb_s100_client_dma.vhdl` (Testumgebung mit Modell des Masters, des CP-A-Gatters
für MWRT, einer Speicherkarte und der Pegelwandler), `simulate_bus_control.sh`.
Der Test läuft mit pHLDA 0, 200 und 400 ns nach der PHI-Flanke und mit Resets an
65 Zeitpunkten in XS I und XS II. 16 Mutanten (absichtlich eingebaute Fehler) werden
alle erkannt.

Nicht nachgewiesen (nur Simulation mit geschätzten Zeiten):
- Echte Laufzeiten im FPGA (Pad-Verzögerung, Zustandskodierung von Vivado,
  `set_max_delay` in der XDC sind Planungswerte).
- Die Lücke aus D am eingebauten Master (Oszilloskop).
- Laufzeiten von 74LS00 und 74LS367 im CP-A (nur geschätzt 40 ns).
- Die Lücken-Annahme des Abschlusses der Hauptplatine.

Abkürzungen: A/S/DO = Adresse, Status und Datenausgabe (Data Out); DMA = Direct Memory
Access (Speicherzugriff ohne Prozessor); NAND = Und-Gatter mit invertiertem Ausgang;
OSERDES = Ausgangs-Serialisierer im FPGA; XDC = Datei mit Pin- und Pegelzuordnung für
Vivado; STOP, RUN = Schalter am CP-A; XRDY = Wartesignal des Frontpanels (Pin 3).

**Offene Prüfpunkte für Stefan**

1. Erledigt: Es gibt noch keine Speicherkarte. Das Statuswort auf DO ist für den CP-A
   nötig (M1 = 0) und bleibt (C).
2. Lampen und andere Karten am Bus, die sM1, sHLTA oder sSTACK auswerten. Die Karte
   treibt diese Leitungen im DMA tief (Abschnitt 5).
3. Oszilloskop-Messung der Lücke aus D am eingebauten Master.
4. Laufzeiten 74LS00 und 74LS367 aus den Datenblättern für B (Haltezeit 100 ns
   Strobe-Ende, siehe E.1).
5. Der Erweiterungsstecker hat nur noch 16 statt 21 Pins (Abschnitt 4).

## 9. Pin-Zuordnung nach dem Pin-Tausch (aktuell)

Die Tabellen in den Abschnitten 3 und 4 nennen dieselben Stiftnummern in Kurzform. Die folgende Tabelle ist die vollständige Zuordnung. Sie entspricht der Datei `s100-bus-client-fpga/te0725_s100_client_rev2.xdc` (Constraint-Datei des FPGA, XDC) und dem Schaltplan `s100-bus-client/fpga.kicad_sch`. Die Umbelegung sorgt dafür, dass die Signale, die zu einem Pegelwandler gehören, auf Stiftplätzen der Stiftleiste liegen, die möglichst nah bei diesem Pegelwandler liegen. Die Takte `F_PHI`, `F_CLOCK` und `F_PINTE` sind davon ausgenommen, weil sie auf Takteingängen (MRCC und SRCC) liegen müssen.

Hinweis: `Ball` ist die Bezeichnung des Anschlusspunkts am FPGA. `B34` und `B35` sind die Bänke des FPGA. Beide arbeiten mit 3,3 V.

| FPGA-Port (XDC) | Netz im Schaltplan | Stiftleiste | Ball | Bank-Pin | Anmerkung |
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
| `f_psync` | `F_pSYNC` | `J3-28` | `P5` | `B34_L13_N` | pSYNC |
| `f_phi` | `None` | `J3-29` | `T5` | `B34_L12_P` | MRCC, Phase II clock (PIC-8 timer) |
| `ls_ctl_tx_oe_n` | `LS_CTL_TX_OE*` | `J3-30` | `T4` | `B34_L12_N,` |  |
| `f_pdbin` | `F_pDBIN` | `J3-31` | `T3` | `B34_L11_N` | pDBIN |
| `f_clock` | `None` | `J3-32` | `R3` | `B34_L11_P` | SRCC, CLOCK 2 MHz |
| `f_pinte` | `None` | `J3-33` | `P4` | `B34_L14_P` | SRCC, PINTE |
| `f_pwr_n` | `F_pWR*` | `J3-34` | `P3` | `B34_L14_N,` | pWR* |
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
| `exp[6]` | `EXP6` | `J4-9` | `F3` | `B35_L13_N` |  |
| `exp[3]` | `EXP3` | `J4-10` | `F4` | `B35_L13_P` | MRCC |
| `exp[7]` | `EXP7` | `J4-11` | `D3` | `B35_L12_N` |  |
| `exp[4]` | `EXP4` | `J4-12` | `E3` | `B35_L12_P` | MRCC |
| `exp[8]` | `EXP8` | `J4-13` | `J3` | `B35_L22_P,` |  |
| `f_rdy` | `F_RDY` | `J4-14` | `J2` | `B35_L22_N,` | RDY |
| `exp[9]` | `EXP9` | `J4-15` | `G1` | `B35_L17_N,` |  |
| `f_xrdy` | `F_XRDY` | `J4-16` | `H1` | `B35_L17_P` | XRDY |
| `exp[10]` | `EXP10` | `J4-17` | `E1` | `B35_L18_N,` |  |
| `f_int_n` | `F_INT*` | `J4-18` | `F1` | `B35_L18_P,` | INT* |
| `exp[11]` | `EXP11` | `J4-19` | `D2` | `B35_L14_N` |  |
| `f_hold_n` | `F_HOLD*` | `J4-20` | `E2` | `B35_L14_P` | SRCC HOLD* |
| `exp[12]` | `EXP12` | `J4-21` | `C2` | `B35_L16_P` |  |
| `f_reset_n` | `F_RESET*` | `J4-22` | `C1` | `B35_L16_N` | RESET* |
| `exp[13]` | `EXP13` | `J4-23` | `A1` | `B35_L9_N` |  |
| `f_slave_clr_n` | `F_SLAVE_CLR*` | `J4-24` | `B1` | `B35_L9_P` | SLAVE_CLR* |
| `exp[14]` | `EXP14` | `J4-25` | `B3` | `B35_L10_P` |  |
| `f_poc_n` | `F_POC*` | `J4-26` | `B2` | `B35_L10_N` | POC* |
| `exp[15]` | `EXP15` | `J4-27` | `A3` | `B35_L8_N` |  |
| `f_psync_o` | `F_pSYNC_O` | `J4-28` | `A4` | `B35_L8_P` |  |
| `f_dsb_drv` | `F_DSB_DRV` | `J4-29` | `D4` | `B35_L11_N` |  |
| `f_pdbin_o` | `F_pDBIN_O` | `J4-30` | `D5` | `B35_L11_P` | SRCC |
| `f_cdsb_drv` | `F_CDSB_DRV` | `J4-31` | `A5` | `B35_L3_N` |  |
| `f_a[4]` | `F_A4` | `J4-32` | `A6` | `B35_L3_P` |  |
| `ls_bus_rx_oe_n` | `LS_BUS_RX_OE*` | `J4-33` | `B6` | `B35_L2_N` |  |
| `ls_do_rx_oe_n` | `LS_DO_RX_OE*` | `J4-34` | `B7` | `B35_L2_P` |  |
| `ls_dma_tx_oe_n` | `LS_DMA_TX_OE*` | `J4-35` | `B4` | `B35_L7_N` |  |
| `ls_do_tx_oe_n` | `LS_DO_TX_OE*` | `J4-36` | `C4` | `B35_L7_P` |  |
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

