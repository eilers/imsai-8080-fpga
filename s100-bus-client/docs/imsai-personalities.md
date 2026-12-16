# IMSAI-Karten: Port-Belegung und Verhalten

Quelle: `IMSAI 8080 Manual`, eingescannte PDF-Datei (Portable Document Format) mit 621 Seiten. Die Seitenangaben
beziehen sich auf die PDF-Seitennummer. Der Text stammt aus einer optischen
Zeichenerkennung (OCR). Die Bit-Tabellen der RAM 4A-4 wurden am Scan
gegengeprüft (PDF-Seiten 198 und 199). Andere Textstellen können Erkennungsfehler
enthalten.

Bit-Schreibweise: `D7 … D0` bezeichnet die Datenbits des Bytes, das per
`OUT` bzw. `INP` übertragen wird. `D0` ist das niederwertigste Bit.

---

## 1. IMSAI RAM 4A-4 (PDF-Seiten 181 bis 200)

### Funktion

- Bis zu 4 Blöcke zu je 1 KiB (Kibibyte, 1024 Byte) pro Karte, schreibgeschützt schaltbar.
- Bis zu 16 Karten je Bus, jede Karte mit eigener Kartenadresse.
- Jeder Block hat eine rote LED (Schutzzustand) und eine grüne LED (Zugriff).

### Kartenadresse

- Die Adressbits `A12` bis `A15` werden per Steckbrücken an der Stiftleiste
  `C5` decodiert. Die Steckbrücken bestimmen, welche Polarität jedes Bit haben
  muss (PDF-Seite 196 bis 197, Tabelle 1).
- Beim Port `FEh` gilt dieselbe Kartenadressierung, nur auf den Datenbits
  `D7` bis `D4` statt auf den Adressbits.

### Port `FEh`, OUT (Schutz setzen, freigeben, Interrupt löschen)

Datenbits (PDF-Seite 198, Tabelle 2):

| Datenbits | Bedeutung |
|-----------|-----------|
| `D7` bis `D4` | Kartenadresse (entspricht `A15` bis `A12`) |
| `D3` bis `D2` | Block innerhalb der Karte (entspricht `A11` bis `A10`) |
| `D1` `D0` | Funktion |

Funktionen (`D1 D0`):

- `00`: Interrupt löschen
- `01`: Adressierten Block freigeben (Unprotect)
- `10`: Adressierten Block schützen (Protect)
- `11`: Karte für den nächsten Statusabruf auswählen

Hinweise aus dem Handbuch:

- Die Adresse `FEh` ist fest. Sie kann durch Umverdrahten der Inverter an
  `C7` (Pins 1 bis 4) geändert werden (PDF-Seite 198, Fußnote).

### Port `FEh`, INP (Status lesen)

Ablauf: Zuerst `OUT FEh` mit Funktion `11` und der Kartenadresse. Danach
antwortet die ausgewählte Karte auf den nächsten `INP FEh` und wählt sich
anschließend wieder ab (PDF-Seite 198).

Datenbits (PDF-Seite 199, Tabelle 3):

- `D0` bis `D3`: Schutzzustand der Blöcke 0 bis 3. `1` = frei, `0` = geschützt.
- `D4` bis `D7`: Kartenadresse.

Warnung aus dem Handbuch: Ist das Interrupt-Flipflop gesetzt, antwortet die
Karte auf den nächsten Statusabruf auch dann, wenn zwischen Kartenauswahl und
Lesen eine Interrupt-Anforderung liegt. Das Handbuch empfiehlt, Kartenauswahl,
Lesen und Interrupt-Freigabe in einer Unterroutine ohne Interrupts zu
verbinden (PDF-Seite 199).

### Schreibschutz-Verletzung

- Ein Schreibzyklus in einen geschützten Block wird nicht ausgeführt. Der
  Speicherinhalt bleibt unverändert.
- Das Interrupt-Flipflop wird gesetzt (PDF-Seite 186 und 199).
- Der Interrupt-Ausgang ist ein Open-Collector-Ausgang (Ausgang mit offenem Kollektor, der nur nach Masse ziehen kann). Er wird per Steckbrücke
  auf `PINT` (Interrupt-Anforderung, Pin 73) oder auf eine der Vektorleitungen (`VI`, Vectored Interrupt) `VI0*` bis `VI7*`
  (Pins 4 bis 11) gelegt (PDF-Seite 199, Abbildung 2).
- Das Handbuch nennt die direkte Verbindung auf `PINT` ausdrücklich nur für
  Systeme ohne PIC-8 (PDF-Seite 200).
- Der Interrupt wird durch `OUT FEh` mit Funktion `00` gelöscht. Das Handbuch
  nennt `SLAVE_CLR*` für diesen Zweck nicht.

### Reset

- Ein Systemreset hebt den Schutz aller Blöcke auf (PDF-Seiten 197 und 185).
  Das Handbuch nennt das Signal nicht namentlich.

### Hardware-Schutzschalter

- Der Front-Schalter `PROTECT/UNPROTECT` wird über Pin 20 (`UNPROT`) des Ein-/Ausgabebusses (`I/O`, Input/Output) angeschlossen
  angeschlossen (PDF-Seite 197).
- Bei der Frontplatte `CP-A` Rev. 4 liegt dieser Pin dauerhaft auf High. Dann muss der
  Schaltungseingang der Karte an Masse gelegt werden (PDF-Seite 197).

### Wartezyklen

- Eine Steckbrücke wählt 0 oder 1 Wartezyklus (PDF-Seite 195, Punkte A und B).

### Gültigkeit der Revisionen

- Das Kapitel gilt für RAM 4A-4 Rev. 2 und Rev. 3 (PDF-Seite 209). Die
  Unterschiede zwischen den beiden Revisionen sind nicht geprüft.

---

## 2. IMSAI PIC-8 (PDF-Seiten 344 bis 364)

### Funktion

- Prioritäts-Interrupt-Controller mit dem Intel-8214-Baustein. Überwacht die
  acht Prioritätsleitungen auf der Rückwandplatine (`VI0*` bis `VI7*`).
- Software-Statusregister für die aktuelle Priorität. Anforderungen mit
  niedrigerer Priorität werden unterdrückt, bis das Register zurückgesetzt wird.
  Wert `0` lässt alle Ebenen zu (PDF-Seite 346).
- Ein programmierbarer Zeitgeber (Programmable Clock) mit Intervallen von 0,1 ms
  bis 1 s.

### Steuerport

- Ein einziger `OUT`-Port steuert die Karte. Seine Adresse wird über die
  Sockelpositionen `E4` und `E5` festgelegt (PDF-Seite 347).
- Die Datenbits (PDF-Seite 347 bis 348):
  - `D0` bis `D3`: gehen an den 8214 (Prioritätsstatus)
  - `D4` bis `D6`: wählen eines von drei per Steckbrücke festgelegten Zeitgeber-Intervallen
    (oder das Abschalten)
  - `D7`: Benutzerausgang über einen Transistor mit Vorwiderstand

### Zeitgeber

- Der Takt ist der Phase-II-Takt mit 2 MHz (Megahertz, PDF-Seite 347). Er wird durch 200
  geteilt und ergibt 0,1 ms.
- Die Intervalle sind per Steckbrücke auf eine der Stufen 0,1 ms, 0,2 ms, 1 ms,
  2 ms, 10 ms, 20 ms, 100 ms, 200 ms oder 1000 ms festgelegt (PDF-Seite 346).
- Der Zeitgeber erzeugt eine Interrupt-Anforderung. Sie wird durch die
  Quittierung `sINTA` wieder zurückgenommen (PDF-Seite 347 bis 348).
- Die Anforderung wird über eine Steckbrücke auf eine der Vektorleitungen
  gelegt und vom 8214 wie jede andere Anforderung behandelt.

### Interrupt-Quittierung

- Bei `sINTA` (Interrupt-Quittierung, Interrupt Acknowledge) gibt der PIC-8 einen Restart-Befehl (`RST`) auf den Datenbus aus.
  Die Ebene steht in den Bits 3 bis 5 (Befehlsform `11AAA111`, also
  `RST n = C7h + 8·n`).

### Offen

- Die Belegung des 8214 im Detail steht im Intel-Datenblatt und nicht im
  Handbuch.

---

## 3. IMSAI MIO (PDF-Seiten 403 bis etwa 474; Ende nicht eindeutig geprüft)

### Umfang

Der MIO bietet laut Handbuch vier Ports (PDF-Seite 405 und 411):

- zwei parallele Ports `PIO` (Parallel Input/Output)
- einen Steuerport `CTL` (Control)
- einen seriellen Port `SIO` (Serial Input/Output)
- eine Kassetten-Schnittstelle `CRI` (Cassette Recorder Interface)

### Adressierung

- Die Gruppenadresse wird per Steckbrücke aus 64 Gruppen zu je vier Ports
  gewählt. Die Reihenfolge der vier Ports innerhalb der Gruppe ist ebenfalls
  per Steckbrücke frei wählbar (PDF-Seite 405).

### Parallele Ports `PIO`

- Ausgabeport: 8 Datenleitungen und 3 Steuer- und Handshake-Leitungen. Dazu
  gehört `ODR` (Output Data Ready) (PDF-Seite 408).
- Eingabeport: 8 Datenleitungen und 2 Steuer- und Handshake-Leitungen. Dazu
  gehört `IDA` (Input Data Accepted) (PDF-Seite 408).
- Strobe-Arten: positive Flanke, negative Flanke, positiver Pegel, negativer
  Pegel. Außerdem ist ein dauerhaftes Durchschalten des Eingangs möglich
  (PDF-Seite 407 bis 408).
- Die Statussignale der PIO-Ports lassen sich über `CTL` abfragen oder für
  Interrupts verwenden.

### Serieller Port `SIO`

- UART (Universal Asynchronous Receiver/Transmitter).
- Baudrate per Steckbrücke 45,5 bis 9600 Baud.
- Wortlänge, Parität (ein/aus, gerade/ungerade) per Steckbrücke.
- Ausgang und Eingang jeweils als `TTL` (Transistor-Transistor-Logik), `EIA` (Pegelnorm der Electronic Industries Alliance) oder Stromschleife.
- Statussignale: `TRDY` (Sendebereit), `RRDY` (Empfangsbereit), `PE` (Paritätsfehler), `OE` (Überlauf),
  `FE` (Rahmenfehler) und deren Negationen. `SIOS` ist die ODER-Verknüpfung
  der drei Fehler (PDF-Seite 407 und 411).

### Steuerport `CTL`

- Eingabebits: Statussignale und serielle Eingangsdaten.
- Ausgabebits: serielle Ausgangsdaten und Steuerfunktionen.
- Die genaue Bitbelegung steht in den Kapiteln ab PDF-Seite 413 und ist hier
  noch nicht ausgewertet.

### Kassetten-Schnittstelle `CRI`

- Aufzeichnungsrate 500 bis 62.500 Bit/s.
- Phase des Signals per Steckbrücke einstellbar (PDF-Seite 408).

### Interrupts

- Jedes Statussignal kann auf eine Vektorleitung des PIC-8 oder direkt auf die
  CPU-Interrupt-Leitung gelegt werden (PDF-Seite 406 und 411).

### Offen

- Bitbelegung von `CTL` und Ablauf der Strobes im Detail (PDF-Seiten 413 bis 473).

---

## Offene Punkte aus dem Handbuch

- MIO: Bitbelegung von `CTL` und Detailablauf (siehe oben).
- PIC-8: 8214-Belegung im Intel-Datenblatt prüfen.
- RAM 4A-4: Unterschiede zwischen Rev. 2 und Rev. 3 prüfen.
- Systemreset: Welches S-100-Signal im Handbuch gemeint ist, ist nicht
  eindeutig.
