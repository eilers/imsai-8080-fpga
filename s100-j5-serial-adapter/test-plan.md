# Testplan: Seriell-Adapter in Simulation und an der Hardware

Teil der Spezifikation, Übersicht in [README.md](README.md). Es wird **kein VHDL** geschrieben und nichts unter `sim/` verändert (anderer Bearbeiter). Die Vorschläge unten sind Anforderungen an künftige Dateien.

Abkürzungen: **UART** = Universal Asynchronous Receiver/Transmitter (Funktion/Baustein der asynchronen seriellen Schnittstelle); **FIFO** = First In First Out (Pufferspeicher); **TB** = Testbench (VHDL-Testumgebung); **VHDL** = Hardwarebeschreibungssprache; **nvc** = der in `sim/run_cosim.sh` benutzte VHDL-Simulator; **8N1** = 8 Datenbits, keine Parität, 1 Stoppbit; **CRC** = Cyclic Redundancy Check; **ROM** = Read-Only Memory; **PHANTOM*** = S-100-Leitung, die auf dem Bus ein anderes Gerät (hier den Boot-ROM) statt des RAMs auswählt; **CR/LF** = Wagenrücklauf/Zeilenvorschub (ASCII 13/10); **Intel-Hex** = Textformat für Programme (`:LLAAAATT...CC`); **IN/OUT** = 8080-Befehle für den Ein-/Ausgabebereich; **SIO-2** = IMSAI-Karte mit zwei seriellen Kanälen.

## 1. Stand und Zeitfenster der bestehenden Suite (geprüft)

- Die Hauptbench `sim/tb/tb_s100_system.vhdl` hat einen **Watchdog von 500 us** (Zeile 291 bis 295: `wait for 500 us` mit `WATCHDOG TIMEOUT at 500 us`).
- Ein Zeichen (8N1 = 10 Bits) dauert: 9600 Baud = 1,04 ms, 115200 Baud = 86,8 us. Selbst ein Zeichen bei 9600 Baud überschreitet den Watchdog. Eine 43-Zeichen-Hexzeile bei 115200 Baud braucht 3,7 ms.
- Folge: Ein UART-Test passt **nicht** in die bestehende Bench. Vorschlag (Beschluss liegt beim Bearbeiter von `sim/`): eigene Bench `tb_s100_serial.vhdl` mit eigenem Watchdog (Vorschlag 50 ms) und **beschleunigter Baudrate**: Generic `CLKS_PER_BIT` des UART-Kerns (zum Beispiel 4 bis 16 statt 868 Takte bei 100 MHz und 115200 Baud), dazu im UART-Modell dieselbe Zahl als Generic `BIT_CLKS`. Der Watchdog bleibt kurz genug, um Hänger zu finden.
- Die Beschleunigung ist nur zulässig, solange die Takt-Synchronisation (Abtastung in der Bitmitte) im Test dem Produktionswert in der Funktion entspricht: Im Testplan getrennt halten: (a) schnelle Läufe mit kleinem `CLKS_PER_BIT` für Funktionstest, (b) **ein** Lauf mit dem echten Teiler 868 für Baudratengenauigkeit (Dauer einige ms).
- Plattform: `sim/run_cosim.sh` nutzt `nvc`; auf dieser VM ist weder `nvc` noch `ghdl` installiert (laut Bericht, nicht erneut geprüft), also ist hier keine Simulation ausführbar.
- J5/`exp` ist in **keinem** Boardmodell angeschlossen (Bericht, Abschnitt 4.2; die Modelle liegen unter `sim/`, gehören dem anderen Bearbeiter).

## 2. Simulation

### 2.1 UART-Gegenstellenmodell (`sim/models/`, neue Datei, Vorschlag)

Anforderungen:

1. Generics: `BIT_CLKS` (Takte je Bit), `PARITY` (none/even/odd), `STOP_BITS`.
2. Sendeseite: Zeichen aus einer Konstanten-Tabelle oder Datei (Intel-Hex-Text) auf `RXD1` des FPGA schicken, optional mit Lücken zwischen Zeichen, optional mit absichtlichem Rahmenfehler und Überlauf (zu schnell hintereinander).
3. Empfangsseite: `TXD1` des FPGA abtasten (Startbit-Flanke, Mitte jedes Bits), Zeichen in einen Puffer, Rahmenfehler melden (Stoppbit nicht High), Ergebnis mit Erwartungstext vergleichen.
4. Flusskontrolle: `RTS1_N` des FPGA lesen und Senden anhalten; `CTS1_N` und `DSR1_N` treiben.
5. Adapter-Durchverdrahtung: Das Modell hängt direkt an den `EXPn`-Leitungen laut `pin-profile.md` (EXP0 = `TXD1` usw.). Der Adapter-Puffer (74LVC245) und die Reihenwiderstände sind für die Funktion transparent und **nicht** zu simulieren. Pull-up-Effekte nur, wenn `ADP_OE_N` gesperrt bleibt.
6. ID-EEPROM: einfaches I2C-Slave-Modell (Adresse 0x50, Lesezugriffe), das den Datensatz aus `pin-profile.md`, Abschnitt 5 liefert. Testfälle: Magic falsch, CRC falsch, kein ACK (kein Adapter), Profilnummer falsch.

### 2.2 Testfälle (Bus-Ebene, über `CYC_IO_READ`/`CYC_IO_WRITE` des Master-Sequencers)

Alle Portadressen und Bit-Zuordnungen **unverifiziert, aus dem Gedächtnis** (SIO-2/8251), bis das Handbuch vorliegt. Quellen siehe README.

| Nr | Testfall | Erwartung |
|---|---|---|
| S1 | Reset (`RESET*`, `POC*`, `SLAVE_CLR*`): Status lesen | `TxRDY` gesetzt (Bit 0), `RxRDY` gelöscht (Bit 1), keine Fehlerbits |
| S2 | Modus- und Befehlsbyte schreiben (8N1, x16, Senden/Empfangen an) | Kein Busfehler, UART startet |
| S3 | Ein Zeichen schreiben (`OUT`) | `TxRDY` fällt, `TXD1` zeigt Startbit, 8 Datenbits (LSB zuerst), Stoppbit, danach `TxRDY` wieder 1 |
| S4 | Zeichen vom Modell senden, `RxRDY` pollen, lesen | Wert stimmt, `RxRDY` nach Lesen gelöscht (Nebeneffekt des Lesens) |
| S5 | Statusbyte stabil während Lesezyklus: Zeichenende fällt in einen Statuslesezyklus | Wert ändert sich im Zyklus nicht (siehe Bericht 2.3, Lesedaten einfrieren) |
| S6 | 16 Zeichen hintereinander mit `RTS1_N`-Pegel: FIFO füllt sich, `RTS1_N` geht bei Schwellwert auf High | keine Überläufe, kein Zeichenverlust bei Lesen im Takt der CPU |
| S7 | Rahmenfehler (Stoppbit 0) | `FE` gesetzt, wird durch Fehler-Reset gelöscht |
| S8 | Überlauf: Zeichen ohne Lesen, FIFO voll | `OE` gesetzt, ältestes oder neuestes Zeichen definiert verworfen (Entscheidung offen) |
| S9 | `RESET*` mitten im Empfang | Empfänger geht in Ruhe, kein halbes Zeichen |
| S10 | Port-Dekodierung: Zugriff auf Nachbarportadressen und Speicherzyklen gleicher Adresse | UART antwortet nicht, kein Buskonflikt (Daten bleiben hochohmig) |
| S11 | Adresse `A15..A8` ungleich `A7..A0` (andere Master legen keine gespiegelte Adresse an) | nur `A7..A0` entscheidet (so wie die RAM-Personality) |
| S12 | Hex-Upload (Intel-Hex, 3 Zeilen, mit Fehlerzeile), Lader als 8080-Programm nur wenn eine CPU vorhanden ist; sonst simulierter Master-Zyklus | Quittungsbytes in richtiger Reihenfolge, Prüfsummenfehler gemeldet |
| S13 | ID-Lesen: fünf Fälle aus 2.1 Punkt 6 | Bei gültiger ID: `ADP_OE_N` geht auf Low. Sonst bleibt er High |
| S14 | Echte Baudrate (868 Takte je Bit bei 100 MHz) | Zeichen kommt nach 86,8 us +/- 1 % an, kein Bitfehler (ein Lauf) |
| S15 | Zeit: `TXD1` Ruhepegel High nach Reset und während `ADP_OE_N` High | immer High (kein Zucken) |

Anschluss in `gen_board.py`/`client_board_*`: Die `exp`-Leitungen müssten als Port der Client-Boardmodelle herausgeführt werden (siehe Bericht 4.3). Das betrifft Dateien unter `sim/` und gehört nicht zu diesem Auftrag.

## 3. Hardware

| Stufe | Aufbau | Prüfung | Bestanden wenn |
|---|---|---|---|
| H0 | Adapter allein, Labornetzteil 3,3 V an J1-Pin 3 und Masse, USB-Modul gesteckt, **keine** Client-Karte | Strom (Soll unter 30 mA), Pegel an U1/U2-Pins, `HOST_RXD` im Ruhezustand High, I2C-Lesen mit USB-I2C-Werkzeug oder Logikanalysator: ACK auf Adresse 0x50, Datensatz korrekt | Spannungen und ID gültig |
| H1 | Rückspeiseprüfung: (a) USB gesteckt, 3,3 V aus; (b) 3,3 V an, USB getrennt | Strommessung am Eingang und am Modul: (a) weniger als 1 mA aus USB-Seite in J1-Netze, (b) kein Anlaufen des Moduls (Enumeration) | beide Fälle ohne Strom über die Schutzbauteile |
| H2 | Schleife (Loopback): Brücke zwischen J2-Pin 4 und 5 (TXD nach RXD) am Modul | Terminalprogramm (`screen`/`picocom` auf dem Mac, 115200 8N1), Zeichen kommen zurück | Echo korrekt, auch 1 Mbaud |
| H3 | Adapter an Client-Karte (J5-Kabel), FPGA-Testbild mit Echo `RXD1` nach `TXD1` | Terminal: Echo bei 9600 und 115200 | kein Zeichenverlust bei 1000 Zeichen |
| H4 | Wie H3 mit Flusskontrolle `RTS1_N` | Langer Text (100 kB) per Skript, FPGA liest langsam | kein Verlust bei aktivem RTS-Handshake, mit Verlust ohne (zeigt, dass FIFO und Flusskontrolle nötig sind) |
| H5 | Hex-Upload mit `pyserial` (unten) gegen ein FPGA-Testbild mit "Hexzeilen-Prüfer" (noch ohne CPU) | Quittungen, Prüfsummenfehler erkannt | alle Zeilen quittiert |
| H6 | Mit echter oder künftiger CPU: Boot-ROM über `PHANTOM*`, Lader, Programmstart | siehe Abschnitt 4 | Testprogramm läuft |

Messmittel: Multimeter, Logikanalysator mit mindestens 4 Kanälen (Prüfpunkte TP3..TP6), USB-Strommesser.

### 3.1 `pyserial`-Skript (Anforderungen, kein Code im Repository)

- Parameter: Port (Mac: `/dev/cu.usbserial-*`), Baudrate, Datei (`.hex`), Zeilenverzögerung.
- Ablauf je Zeile: Zeile senden (`:LLAAAATT...CC` plus `\r`), auf **Quittungszeichen** warten (zum Beispiel `.`), Zeitüberschreitung 1 s, dann Wiederholung maximal 3 mal. Fehlerzeichen `?` bricht ab.
- Nach der letzten Zeile (Typ 01 Dateiende) auf Start-Meldung warten. Danach Programmausgabe anzeigen.
- Objekt zuerst ohne Port anlegen (`serial.Serial()`), `dtr=False` und `rts=False` setzen, erst dann `port` zuweisen und `open()` aufrufen (pyserial schaltet DTR/RTS sonst beim Öffnen ein, auch das Betriebssystem kann beim Öffnen kurz DTR setzen, unverifiziert; `DSR1_N` zuckt dann, siehe Risiko A11).
- Optional Modus ohne Quittung (reines Ausspielen mit fester Zeichenpause, zum Beispiel 2 ms je Zeichen bei 9600 Baud nicht nötig).
- Aus dem Repository nutzbarer Software-Vorrat: `simulator/` enthält `tapes/*.hex` (laut Bericht Papierband-Bibliothek des Webfrontends). Prüfen, dass die Dateien reine 16-Bit-Adressen (Typ 00/01) enthalten.

## 4. Anforderungen des Boot-ROM/Hex-Laders an die serielle Schnittstelle

(Die FPGA-Seite des Boot-ROMs ist nicht Teil dieses Auftrags.)

1. **Statusabfrage:** Nur Abfrage per Polling (`IN status`, Bit-Test, Verzweigung). Keine Interrupts nötig. Statusbyte muss während eines Lesezyklus stabil sein.
2. **Lesen des Datenports löscht `RxRDY`**, Schreiben setzt `TxRDY` zurück. Das Verhalten entspricht dem 8251-Modell (unverifiziert).
3. **Mindestbefehle:** Rücksetzen/Initialisieren der Schnittstelle (beim 8251: drei Nullbytes, Reset-Befehl 0x40, Modusbyte, Befehlsbyte), dann Pollen. Werte (unverifiziert, aus dem Gedächtnis): Modus 0x4E (8N1, Teiler 16), Befehl 0x37 (Senden/Empfangen an, `DTR`, `RTS` aktiv, Fehler zurücksetzen).
4. **Baudrate:** fest im FPGA (Generic), nicht vom Lader programmierbar. Das Original-SIO-2 stellt die Rate über Steckbrücken ein (unverifiziert).
5. **Pufferung:** mindestens eine Hex-Zeile (bei 16-Byte-Datensätzen 43 Zeichen plus CR/LF), also **FIFO mit 64 Byte** (besser 256), `RTS1_N` ab etwa 3/4 gefüllt auf High. Begründung: siehe Risiko A9 (bei 115200 Baud bleiben dem 8080 nur etwa 17 Befehle je Zeichen, Schätzung).
6. **Quittung je Zeile:** Lader sendet nach jeder gültigen Zeile ein Zeichen (zum Beispiel `.`), bei Prüfsummenfehler `?`. Der Host wartet darauf. Das macht den Upload unabhängig von der Rechengeschwindigkeit des 8080. Durchsatz: eine Zeile mit 16 Byte plus Quittung braucht bei 115200 Baud etwa 4 ms plus USB-Latenz (1 bis 16 ms), ergibt grob 1 bis 4 kB/s (Schätzung). Ein 8-kB-Programm braucht damit einige Sekunden.
7. **Hex-Formate:** Typ 00 (Daten), Typ 01 (Ende, Startadresse optional per eigener Zeile oder Befehl `G aaaa`). Typen 02, 04, 05 nicht nötig (16-Bit-Adressen).
8. **Abschalten des Boot-ROM:** Der Lader muss `PHANTOM*` abschalten (Ausgabe an einen Steuerport, noch festzulegen), bevor er in das geladene Programm springt. Beschreibung gehört in die Spezifikation der Boot-ROM-Personality.
9. **Echo:** Zeichen für Zeichen zurückschicken ist optional (verlangsamt). Empfehlung: kein Echo während des Hex-Ladens, Echo im Terminalmodus.
10. **Fehlerbits:** Lader prüft `OE`, `FE`, `PE` und meldet `?`, statt Zeichen stillschweigend zu verlieren.
11. **Zeitverhalten beim Start:** Der Lader meldet sich nach Reset mit einer Textzeile (zum Beispiel `IMSAI>`), damit ein Terminalprogramm sofort sichtbar Lebenszeichen sieht.
