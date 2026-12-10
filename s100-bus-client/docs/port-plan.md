# Revision 2 des S-100-Client: Entscheidungen und Port-Belegung

Stand: 9. Dezember 2026. Branch `rev2-s100-bus-client`.

Die Karte wird im Verzeichnis `s100-bus-client` ersetzt. Revision 1 bleibt in der
Git-Historie erhalten. Die Handbuch-Auszüge stehen in
`s100-bus-client/docs/imsai-personalities.md`.

---

## 1. Entscheidungen

Die Entscheidungen aus der Abstimmung:

- **Bauform:** Nur Durchsteck-Bauteile (THT, Through-Hole Technology): `DIP`
  (Dual In-line Package, Doppelreihiges Gehäuse) und `TO-92` (Transistorgehäuse).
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
  `B35_L16_P` (Ball `C2`, `VI0*`).
- Alle 84 Bank-Zuordnungen (Netz zu Ball, Seiten 10 und 11) stimmen mit der
  Master-Datei überein.
- Die Bänke 34 und 35 liegen laut Schaltplan über `0 Ω` auf `3,3 V`. Das bestätigt
  die Annahme für alle Signale.

---

Die vollständige Constraint-Datei mit dieser Belegung liegt unter
`s100-bus-client-fpga/te0725_s100_client_rev2.xdc`. Sie enthält 84 Header-Pins
plus Takt und LED. Alle Ball-Zuordnungen stimmen mit der Master-Datei überein, wo
sich die Pins überschneiden, und jeder Ball kommt nur einmal vor.

## 3. S-100-Signale und FPGA-Pins (übernommen)

Diese Signale bleiben gegenüber der Master-Zuordnung unverändert.

| FPGA-Signal | Stiftleiste | S-100-Pin | Richtung auf der Karte |
|---|---|---|---|
| `F_A0` bis `F_A15` | `J3-3, J3-4, J3-7` bis `J3-20` | Adressleitungen `A0` bis `A15` (Pinnummern noch zu prüfen) | Eingang (Slave), Ausgang (DMA-Master) |
| `F_D0` bis `F_D7` | `J4-3, J4-4, J4-7` bis `J4-12` | Datenbus `DO0` bis `DO7` und `DI0` bis `DI7` | gemeinsam, siehe Abschnitt 5 |
| `F_PHI` | `J3-29` | 24 | Eingang |
| `F_pHLDA` | `J3-30` | 26 | Eingang |
| `F_CLOCK` | `J3-32` | 49 | Eingang |
| `F_PINTE` | `J3-33` | 28 | Eingang |
| `F_pSYNC` | `J3-34` | 76 | Eingang und Ausgang |
| `F_pDBIN` | `J3-36` | 78 | Eingang und Ausgang |
| `F_pWR*` | `J3-37` | 77 | Eingang und Ausgang |
| `F_sOUT` | `J3-39` | 45 | Eingang und Ausgang |
| `F_sINP` | `J3-40` | 46 | Eingang und Ausgang |
| `F_sMEMR` | `J3-41` | 47 | Eingang und Ausgang |
| `F_sINTA` | `J3-43` | 96 | Eingang |
| `F_sWO*` | `J3-44` | 97 | Eingang und Ausgang |
| `F_XRDY` | `J4-14` | 3 | Eingang |
| `F_MWRT` | `J4-18` | 68 | Eingang und Ausgang |
| `F_RDY` | `J4-13` | 72 | Open-Collector (offener Kollektor) |
| `F_INT*` | `J4-15` | 73 | Open-Collector |
| `F_HOLD*` | `J4-17` | 74 | Open-Collector |
| `F_VI0*` bis `F_VI7*` | `J4-21` bis `J4-28` | 4 bis 11 | Open-Collector, bidirektional |
| `F_RESET*` | `J4-37` | 75 | Open-Collector, bidirektional |
| `F_SLAVE_CLR*` | `J4-38` | 54 | Open-Collector, bidirektional |
| `F_POC*` | `J4-39` | 99 | Open-Collector, bidirektional |
| `F_PHANTOM*` | `J4-40` | 67 | Open-Collector, bidirektional |

Hinweis zur Tabelle: Die S-100-Pinnummern stammen aus der Bezeichnung im
Handbuch und aus dem Ablauf des IEEE-696-Bus. Die Pinnummern sind vor der
Schaltplanerstellung gegen den Bus-Standard zu prüfen.

---

## 4. Neu belegte Pins (Vorschlag)

Aus der Master-Zuordnung werden durch die neue Architektur 31 Pins frei. Das
reicht für die Basisfunktionen.

| FPGA-Signal | Stiftleiste | Funktion |
|---|---|---|
| `F_DMA_DSB` | `J4-33` | Gemeinsame Steuerleitung für `ADSB*`, `SDSB*`, `CDSB*` und `DODSB*` (vier Open-Collector-Schalter) |
| `LS_BUS_RX_OE*` | `J4-44` | Freigabe der Empfangsbausteine für Adresse und Status (aktiv niedrig) |
| `LS_DMA_TX_OE*` | `J3-47` | Freigabe der Sendebausteine für Adresse und Status (DMA-Master) |
| `LS_DO_RX_OE*` | `J4-42` | Freigabe des Empfangsbausteins für `DO0` bis `DO7` |
| `LS_DO_TX_OE*` | `J3-48` | Freigabe des Sendebausteins für `DO0` bis `DO7` (DMA-Master) |
| `LS_DI_RX_OE*` | `J4-43` | Freigabe des Empfangsbausteins für `DI0` bis `DI7` (DMA-Master liest) |
| `LS_DI_TX_OE*` | `J4-41` | Freigabe des Sendebausteins für `DI0` bis `DI7` (Slave liest) |
| `UI_SCK` | `J3-31` | Takt des Schieberegisters für die LEDs |
| `UI_LATCH` | `J3-35` | Übernahme der Bedienungsdaten |
| `UI_MOSI` | `J3-38` | Daten zu den LEDs |
| `EXP00` bis `EXP20` | `J3-21` bis `J3-28`, `J3-42`, `J4-16`, `J4-19`, `J4-20`, `J4-29` bis `J4-32`, `J4-34` bis `J4-36`, `J4-47`, `J4-48` | Erweiterungsstecker, 3,3 V (21 Pins) |

Die Zuordnung der Erweiterungspins ist eine Vorschlagsreihenfolge. Sie muss beim
Schaltplan noch auf die Stiftreihe des IDC-Steckers abgebildet werden.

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
- **Freie Pins:** Die Rechnung von 31 freien Pins stimmt mit den Bedarfszahlen
  überein. Die Zuordnung auf konkrete Stiftnummern ist aber meine Auswahl und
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

Geprüft am 9.12.2026. Quellen: IEEE-696 (S-100), Abschnitt 2.8.2.3 (Übergabezustände
XS I und XS II) und Tabellen 4 und 5; Intel-8080A-Datenblatt (A.C.-Kennwerte);
Datenblatt Texas Instruments SN74LVC245A (SCAS218X); Datenblatt onsemi 74ACT245.
Taktzyklus `tcy` = 500 ns bei 2 MHz (S-100 `CLOCK`).

| Größe | Quelle | Wert |
|---|---|---|
| pHLDA bis ADSB*, SDSB*, DODSB* (`tSET`) | IEEE-696 Tab. 5 | mindestens 30 ns |
| Beide Master treiben die Steuerleitungen gleichzeitig | IEEE-696 Tab. 5 | mindestens 0,5 tcy = 250 ns |
| Adressen/Status/Daten gültig nach Zyklusende | IEEE-696 Tab. 5 | 0,2 tcy = 100 ns |
| Adressen stabil vor pSTVAL* tief (`tAST`) | IEEE-696 Tab. 4 | 70 ns |
| pSTVAL* tief bis pDBIN hoch | IEEE-696 Tab. 4 | mindestens 20 ns |
| Slave-DI aktiv nach pDBIN hoch | IEEE-696 Tab. 4 | 10 ns bis 25 + 0,1 tcy = 75 ns |
| Slave-DI Hochohmig nach pDBIN tief | IEEE-696 Tab. 4 | bis 25 + 0,1 tcy = 75 ns |
| Datensetzzeit zu φ2 während DBIN (8080A) | 8080A-Datenblatt | 150 ns |
| Bus hochohmig nach HOLD (8080A) | 8080A-Datenblatt | bis 120 ns |
| 74LVC245A Abschaltzeit, 3,3 V, 85 °C | TI SN74LVC245A | maximal 7,5 ns |
| 74ACT245 Abschaltzeit, 5 V, 85 °C | onsemi 74ACT245 | maximal 11 ns |

Pegel in XS I (IEEE-696, 2.8.2.3.4), beide Master treiben sie: `pSYNC` tief,
`pSTVAL*` hoch, `pDBIN` tief, `pWR*` hoch, `pHLDA` hoch.

**Befunde:**

1. **Fehler im Controller (`s100_client_bus_control.vhdl`, Commit `8cd2bd4`).**
   Der Controller schaltet ADSB*, SDSB*, DODSB* und CDSB* gleichzeitig. Die Norm
   verlangt aber zuerst ADSB*, SDSB* und DODSB* mit den Steuerleitungen auf den
   Pegeln aus XS I. Erst danach, nach mindestens 0,5 tcy, folgt CDSB*. Die Rückgabe
   läuft umgekehrt (XS II). Der Controller treibt außerdem keine Steuerleitungen.
   Status: offen. Die Korrektur gehört zur Steuerleitungs-Treibergruppe im nächsten Schritt.

2. **Slave-Lesen liegt an der Grenze.** Die Kette ist: Eingang pDBIN über den
   74LVC245A (etwa 8 ns), Synchronisierer und Zustandsübergang (etwa 30 ns),
   zwei Totzeit-Takte (20 ns), Ausgangsverzögerung des FPGA (etwa 4 ns) und
   Freigabe des 74ACT245 (bis 11 ns). Das ergibt im ungünstigsten Fall etwa
   73 ns gegenüber der Grenze von 75 ns. Die 4 ns Ausgangsverzögerung des FPGA
   sind eine Annahme, nicht aus dem Artix-7-Datenblatt gelesen. Die Reserve ist also praktisch null.
   Der 8080 lässt rund 200 ns, die harte Grenze ist also die S-100-Norm.
   Konsequenz: Die Freigabe des DI-Treibers muss direkt aus pDBIN gesteuert
   werden. Der Zustand „Lesen vorbereitet“ wird aus der Adresse gesetzt, die
   70 ns vor pSTVAL* stabil ist. Die Kette bis zur Freigabe ist dann etwa 25 ns.

3. **Übergabe-Mindestzeit nicht eingehalten (Korrektur).** Die kürzeste Kette von
   pHLDA bis zur DSB-Freigabe ist rund 20 ns: Synchronisierer, Zustandswechsel und
   die Verzögerung des Eingangs. Die Norm verlangt mindestens 30 ns (`tSET`).
   Die frühere Aussage „eingehalten“ war falsch. Die Korrektur: DSB erst
   aktivieren, wenn pHLDA mindestens 40 ns am FPGA-Pin stabil anliegt (Wartezustand).

4. **Haltezeit nach DMA-Schreiben offen.** Die Norm verlangt 100 ns Haltezeit für
   Adressen, Status und Daten nach dem Zyklusende. Der Controller beendet den
   Schreibzyklus aber anhand des Anforderungspegels, nicht anhand des Endes von pWR*.
   Das muss an den Strobe gekoppelt werden.

5. **Vivado-Kodierung der Zustandsmaschine nicht prüfbar.** Auf diesem Rechner
   ist kein Vivado installiert. Das Attribut `fsm_encoding` muss im Synthesebericht
   geprüft werden.

**Nicht bestätigt:** Die Werte aus Tabelle 4 und 5 stammen aus einer
Texterkennung des Normentexts. Sie stimmen mit der Schnittstellen-Beschreibung
überein (30 ns, 0,5 tcy, 0,2 tcy). Vor der Schaltplan-Freigabe sollte der
Normentext direkt geprüft werden.
