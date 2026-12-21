# SIO-2-Persönlichkeit und Boot-ROM (Phase 1, nur Simulation)

Stand: Phase 1. Alles hier ist **nur in der Simulation** getestet (nvc, `./sim/run_cosim.sh`), nicht in Hardware und nicht synthetisiert. Die Pin-Datei (XDC, siehe Abkürzungen) und alle KiCad-Dateien sind unverändert.

## Abkürzungen

**SIO** = Serial Input/Output (IMSAI-Serienkarte; die **SIO-2** hat zwei Kanäle, hier wird nur Kanal 1 nachgebildet). **UART** = Universal Asynchronous Receiver/Transmitter (Baustein oder Funktion für asynchrone serielle Daten). **USART** = Universal Synchronous/Asynchronous Receiver/Transmitter (wie UART, zusätzlich synchron). **8251(A)** = Intel-USART-Baustein, Vorbild des Modells; die SIO-2 trägt laut Handbuch den 8251, das verfügbare Datenblatt beschreibt die verbesserte Version 8251A. **FIFO** = First In, First Out (Warteschlange; hier 16 Byte Empfangspuffer). **ROM** = Read-Only Memory (Festwertspeicher). **RAM** = Random Access Memory (Schreib-Lese-Speicher). **PHANTOM\*** = S-100-Busleitung, die RAM-Karten für einen Adressbereich sperrt, damit ein ROM dort antworten kann. **J5** = 2x20-Stecker der Client-Platine (Netze `EXP0..EXP15`). **TXD/RXD** = Transmit/Receive Data (Sende-/Empfangsdaten). **RTS/CTS** = Request/Clear To Send (Hardware-Flusskontrolle). **DTR/DSR** = Data Terminal Ready/Data Set Ready (Bereitschaftsleitungen). **DTE** = Data Terminal Equipment (Endgeräteseite einer RS-232-Strecke, zum Beispiel PC oder Terminal; sendet auf TXD an Pin 2 des 25-poligen Steckers). **DCE** = Data Circuit-terminating Equipment (Geräte-/Modemseite; empfängt auf Pin 2, sendet auf Pin 3). **RS-232** = serieller Standard mit +/-3 bis +/-15 V (EIA-Norm; **EIA** = Electronic Industries Association). **TTL** = Transistor-Transistor-Logik (5-V-Pegel). **PIC-8** = IMSAI-Karte für Prioritäts-Interrupts und Uhr (Priority Interrupt/Clock board). **SIOC** = IMSAI-Zusatzplatine mit einstellbarem Taktteiler für die SIO. **LED** = Leuchtdiode. **VI\*** = Vectored-Interrupt-Leitungen des S-100-Busses. **INTA** = Interrupt Acknowledge. **XDC** = Xilinx Design Constraints. **CPU** = Central Processing Unit (hier Intel 8080). **TB** = Testbench. **PE/OE/FE** = Parity/Overrun/Framing Error (Paritäts-, Überlauf-, Rahmenfehler). **TxRDY/RxRDY/TxE** = Sender bereit / Empfänger hat Zeichen / Sender leer (`TxE` heißt im Datenblatt TxEMPTY). **SYNDET/BRKDET** = Sync Detect / Break Detect (Synchronzeichen erkannt / Break erkannt, dasselbe Statusbit). **IE** = Interrupt Enable (Unterbrechung freigeben). **IR/ER** = Internal Reset/Error Reset (Bits im Command-Befehl). **ANI** = 8080-Befehl "AND Immediate" (AND mit Konstante). **OCR** = Optical Character Recognition (Texterkennung; das Handbuch ist ein Scan). **PDF** = Portable Document Format. **ASCII** = American Standard Code for Information Interchange. **EOF** = End Of File. **VHDL** = Hardwarebeschreibungssprache. **nvc** = quelloffener VHDL-Simulator. **FPGA** = Field Programmable Gate Array (frei programmierbarer Logikbaustein). **I2C** = Inter-Integrated Circuit (Zweidrahtbus aus Takt **SCL** und Daten **SDA**). **ADP** = Adapter (J5-Adapterkarte). **DMA** = Direct Memory Access (Buszugriff ohne CPU). **POC\*** = Power-On Clear (Einschalt-Rücksetzleitung des S-100-Busses). **DB9** = 9-poliger D-Sub-Stecker. **SBRK** = Send Break (Command-Bit). **BIOS** = Basic Input/Output System (hardwarenahe Ein-/Ausgaberoutinen von CP/M). **IEEE** = Institute of Electrical and Electronics Engineers (Normungsgremium; IEEE 696 ist die S-100-Norm). Großgeschriebene Wörter wie MOV, MVI oder OUT sind Assembler-Befehle des 8080. **IEEE 696** = IEEE-Standard 696-1983 des S-100-Busses (Zahlenwerte unten, soweit dort vorhanden). **MOSFET** = Metall-Oxid-Feldeffekttransistor (hier Q16, TN0702N3-G, als Pegelwandler zwischen Bus und FPGA). **Open Collector** = Ausgang, der eine Leitung nur nach Low ziehen oder loslassen kann, nie nach High treiben. **wired-OR** = mehrere solcher Ausgänge teilen sich eine Leitung (hier: Low gewinnt, ein Pull-up hält sie sonst auf High). **FPGA** = Field Programmable Gate Array. **tPOV** = Mindestüberlappung von PHANTOM\* mit dem Lese-/Schreibstrobe (IEEE 696). **FF** = Flipflop.

## Quellen und Prüfstand

* **IMSAI SIO-2 Handbuch** (Kapitel 9, "SIO 2 Rev. 3", 60 PDF-Seiten, gescannt): wegen des vermutlichen Urheberrechts **nicht im Repository**. Zitiert wird als "IMSAI SIO-2 Manual, page X, section Y, uploaded by Stefan, not committed". Seitenangaben unten sind die gedruckten Seitennummern; PDF-Seite = gedruckte Nummer + 6 ab Seite 9-20 (9-36 ist PDF-Seite 42), 9-1 bis 9-5 sind PDF-Seite 3 bis 7, 9A-n ist PDF-Seite 44 + n. Die Stücklisten (PDF-Seite 17 bis 21) und die Fotos tragen keine gedruckte Nummer. Gelesen mit OCR, die Schlüsselseiten (9-21, 9-23, 9-24, 9-30, 9-35, 9-36, 9A-14) zusätzlich als Bild geprüft. Das PDF enthält **keinen Schaltplan** der SIO-2 (nur Fotos, Bestückungspläne, Stücklisten): Aussagen, die nur der Schaltplan belegt (Polarität des Steuerports, RESET-Verdrahtung, Pinbelegung des Baudsockels B11), sind unten als offen geführt.
* Für die Programmierung des 8251 verweist das Handbuch selbst auf das Intel-Handbuch (page 9-20, section User Guide). Die Registerbits stammen daher aus dem **Intel 8251A-Datenblatt** (Bestell-Nr. 205222-002, Nov. 1986): <https://mark-ogden.uk/files/intel/publications/205222-002%208251A%20Programmable%20Communication%20Interface-Nov86.pdf> (frei abrufbar, nicht im Repository). Gegenprobe der Statusbits im Intel Peripheral Design Handbook 1979 (bitsavers.org). Achtung: Handbuch und Stückliste nennen den **8251** (nicht 8251A); ein Datenblatt des 8251 ohne "A" wurde nicht ausgewertet.

## Aufbau

```
s100_client_main (Generics wählen Persönlichkeiten)
 ├─ s100_client_bus_interface   (unverändert)
 ├─ personality_ram4a4          (RAM, Port FEh)      ENABLE_RAM  (Default true)
 ├─ personality_sio2            + usart8251          ENABLE_SIO2 (Default false)
 └─ personality_bootrom         + bootrom_image_pkg  ENABLE_BOOTROM (Default false)
```

Lese-Multiplexer (Priorität): DMA > SIO-2 > Boot-ROM > RAM. Jede Persönlichkeit liefert `rd_req` und `rdata`; der Multiplexer reicht genau eine an `slave_rd_req/slave_rdata` weiter. Mit den Default-Generics ist nur die RAM-Persönlichkeit aktiv und das Verhalten ist wie vorher (der bestehende System-Testlauf liefert unverändert 71 Prüfungen je Stufe).

Gemeinsame Eingangsaufbereitung: `s100_slave_sync.vhdl` (2-FF-Synchronisierer, gesteuert durch `bus_rx_valid/do_rx_valid`, wie bei der RAM-Persönlichkeit).

## Register (Kanal 1)

Basis `SIO_BASE_PORT` (Default 02h, muss gerade sein) = Datenport Kanal 1 = Board-Adresse 00h + 2. Das Handbuch bestätigt dieses Schema: Adressbit A0 wählt Steuerung/Daten (C/D des 8251, 1 = Steuerung), A1 wählt Kanal A, A2 Kanal B, A3 das Steuerport der Karte, A4..A7 sind per Steckbrücke (Sockel C7/D6) die Board-Adresse; die Karte belegt 16 Ports (IMSAI SIO-2 Manual, page 9-1 section Functional Description; page 9-20 and 9-21 section User Guide / SIO Board Addressing; page 9-33 and 9-34 section Board Address Selection; uploaded by Stefan, not committed). Das Beispielprogramm (page 9-36, section Sample sequence) benutzt `OUT 03h`, `IN 03h`, `IN 02h`, `OUT 02h` und lässt `ANI 02h` (RxRDY) maskieren.

| Port | Lesen | Schreiben | Stand |
|---|---|---|---|
| Basis (02h) | Empfangsdaten (Kopf der FIFO, entfernt das Zeichen) | Sendedaten | Handbuch page 9-20/9-21/9-36 |
| Basis+1 (03h) | Status | Mode-Befehl (erster Schreibzugriff nach Reset), danach Command-Befehle | Handbuch page 9-20/9-21/9-36 |
| 04h / 05h | nicht belegt (Kanal 2, Daten/Steuerung) | nicht belegt | Handbuch page 9-20/9-21; **nicht implementiert** |
| 08h | nicht belegt (Steuerport der Karte) | nicht belegt | Handbuch page 9-21/9-22; **nicht implementiert**, siehe Interrupt |

Steuerport 08h laut Handbuch (page 9-21 section SIO Control I/O Bit Definitions): Lesen b0, b1, b4, b5 immer 1, b2 = Carrier Detect A, b3 = CTS A, b6 = Carrier Detect B, b7 = CTS B; Schreiben b0 = Interrupt-Freigabe A, b1 = Carrier Detect A, b4 = Interrupt-Freigabe B, b5 = Carrier Detect B. Das Handbuch begründet es damit, dass sich CTS über den 8251 selbst nicht lesen lasse (page 9-22).

Status (Handbuch: RxRDY = Bit 1, page 9-36; übrige Bits Datenblatt, Figure 13): b0 TxRDY, b1 RxRDY, b2 TxE, b3 PE, b4 OE, b5 FE, b6 BRKDET, b7 DSR (1 wenn `DSR1_N` Low). Mode (Datenblatt Figure 8; Beispiel `CAh` = 2 Stoppbits, keine Parität, 7 Datenbits, x16, Handbuch page 9-36): b1:0 Taktfaktor (01 x1, 10 x16, 11 x64), b3:2 Datenbits 5..8, b4 Parität ein, b5 gerade, b7:6 Stoppbits (01 = 1, 10 = 1,5, 11 = 2). Command (Datenblatt Figure 12; Beispiel `27h` = TxEN, DTR, RxE, RTS, Handbuch page 9-36): b0 TxEN, b1 DTR, b2 RxE, b3 Break senden, b4 Fehler zurücksetzen (ER), b5 RTS, b6 interner Reset (IR, zurück zum Mode-Befehl), b7 Hunt (EH, ignoriert). Synchronbetrieb ist **nicht** implementiert.

Reset: Nach RESET\* ist der erste Schreibzugriff auf Port 03h der Mode-Befehl; das Beispielprogramm des Handbuchs (page 9-36, "Reset IMSAI 8080 before running") schreibt direkt Mode und Command, ohne Vorlaufbytes. Die Software-Folge `00h 00h 00h 40h` (drei Nullbytes, dann IR) stammt aus dem Datenblatt (Hinweis "Internal Reset on Power-up") und steht nicht im Handbuch; das Modell akzeptiert beides.

Änderungen gegenüber der ersten Fassung (Datenblatt 8251A): Das Statusbit RxRDY folgt dem RxRDY-Pin und ist bei RxE = 0 immer 0 (das Zeichen bleibt in der FIFO les- und nach RxE = 1 wieder sichtbar); BRKDET erscheint erst, wenn RxD über zwei aufeinanderfolgende Zeichenzeiten Low bleibt (Start, Daten, Parität, ein Stoppbit je Zeichen, zweites Stoppbit in der Mitte abgetastet) und endet, sobald RxD wieder High ist. Das erste Zeichen eines Breaks (00h mit FE) wird wie bisher gespeichert.

Abweichungen vom echten 8251 (Absicht): 16-Byte-FIFO statt Einzelregister (bei voller FIFO wird das neue Zeichen verworfen und OE gesetzt, der echte Baustein überschreibt das alte); PE/FE/OE sind klebend bis Fehler-Reset; RTS wird zusätzlich automatisch von der FIFO gesteuert (Hysterese: aus ab 12 Zeichen, wieder ein bei 8); CTS (Generic `SIO_CTS_ENABLE`, Default aus = wie "CTS dauerhaft freigegeben" nach Handbuch page 9-29) sperrt nur den **Start** eines Zeichens. Die Baudrate kommt nicht von einem Takteingang, sondern aus `SIO_BAUD_DIV` (Systemtakte pro Baudtakt; eine Bitzeit dauert `SIO_BAUD_DIV` x Taktfaktor Takte). Das entspricht der echten Karte: ihr Baudtakt ist fest 16 x Baudrate, die Raten der Tabelle stimmen laut Handbuch nur bei x16 (page 9-27, 9-35). 651 ergibt bei 100 MHz genau 9600 Baud; die echte Karte teilt den 2-MHz-Takt durch 13 (153,8 kHz = 16 x 9615 Baud, page 9-5 section SIO Theory of Operation), `SIO_BAUD_DIV` = 650 würde diesen Takt exakt nachbilden. Die echte Karte erreicht asynchron höchstens 9600 Baud (page 9-1, 9-2); der Generic erlaubt mehr (J5-Profil nennt bis 115200 Baud).

Baudraten der SIO-2 (Steckbrücken im Sockel B11, Kanal A an Pin 12, Kanal B an Pin 11; Pin 1 = 9600, 2 = 4800, 3 = 2400, 4 = 1200, 5 = 600, 6 = 300, 7 = 150, 8 = 110 Baud bei x16; synchron das 16-fache): Handbuch page 9A-10 und 9A-14 (Sockel A5 der SIOC, "arranged identically with B11"), Beispiele page 9-35 (110 Baud = Pin 8, 1200 Baud = Pin 4). 110 Baud entsteht durch Teilung der 2400-Baud-Leitung durch 11 und 2 (page 9-5). Beliebige andere Raten (15 Hz bis 56 kHz Takt) über die SIOC-Platine (page 9A-1, 9A-10).

Interrupt: `int_req[7:0]` (ein Bit, `SIO_INT_LINE`) zieht bei `SIO_INT_ON_RX` (RxRDY) bzw. `SIO_INT_ON_TX` (TxRDY) die entsprechende `VI*`-Leitung (Open Collector). INTA wird nicht beantwortet (kein RST-Vektor), Software muss den Interrupt über Polling-Status/Handler selbst bedienen. Das passt zum Handbuch, soweit es reicht: Die SIO-2 selbst beantwortet INTA nicht, die Prioritätslogik liegt auf der PIC-8 (page 9-1). Das Handbuch kennt **mehr** als das Modell: vier ODER-verknüpfte Quellen TxRDY, TxEMPTY, RxRDY und SYNDET, pro Kanal per Steuerport-Bit (b0/b4) freigebbar, per Steckbrücke im Sockel D3 auf eine beliebige der Leitungen VI0..VI7 geführt (page 9-5, 9-21, 9-22, 9-30, 9-31). TxRDY und RxRDY fallen weg, wenn die Funktion per Command-Byte gesperrt wird (das Modell tut dies über die Pins `txrdy_pin`/`rxrdy_pin`); TxEMPTY fällt nur durch Schreiben eines Zeichens weg (nicht modelliert).

## J5-Profil "serial v1" (Top-Level-Port `exp`, XDC unverändert)

| EXP | Signal | Richtung | | EXP | Signal | Richtung |
|---|---|---|---|---|---|---|
| 0 | TXD1 | out | | 8 | SCL | Hi-Z (Phase 1) |
| 1 | RXD1 | in | | 9 | SDA | Hi-Z (Phase 1) |
| 2 | RTS1_N | out | | 10 | LED_TX | out |
| 3 | CTS1_N | in | | 11 | LED_RX | out |
| 4 | reserviert | Hi-Z | | 12..15 | reserviert | Hi-Z |
| 5 | DSR1_N | in | | 6 | ADP_OE_N | Hi-Z (sicherer Default) |
| 7 | ADP_INT_N | in (ungenutzt) | | | | |

`ADP_OE_N` bleibt Hi-Z (der Adapter zieht per Pull-up auf "gesperrt"), nur `ADP_FORCE_ENABLE = true` treibt Low. Das Auslesen der Adapter-ID über I2C ist nicht Teil von Phase 1. Ohne `ENABLE_SIO2` sind alle 16 Leitungen Hi-Z.

Polarität und RS-232 laut Handbuch: Die 8251-Eingänge DSR und CTS sind aktiv Low (Datenblatt: Statusbit b7 = 1, wenn der DSR-Pin Low ist; CTS Low erlaubt das Senden), `DSR1_N`/`CTS1_N` im J5-Profil sind ebenfalls aktiv Low, das Modell stimmt also pinweise überein. Die SIO-2 setzt RS-232-Empfänger 75189 und -Treiber 75188 ein (Stückliste, PDF-Seite 18 und 20; page 9-5, section SIO Theory of Operation); die Invertierung RS-232 "EIN" (positiv) = Pin Low wird indirekt bestätigt: "CTS dauerhaft freigeben" erreicht das Handbuch mit +5 V auf der RS-232-Seite (page 9-29, section Jumper Socket A3/B8), obwohl der 8251-Pin aktiv Low ist. Steckerbelegung der SIO-2 (page 9-23, section SIO Board I/O Pin Definitions; 25-poliger EIA-Stecker / 26-poliger Flachbandstecker): 2 BA TXD (Flachband 3), 3 BB RXD (5), 4 CA RTS (7), 5 CB CTS (9), 6 CC DSR (11), 7 AB Signalmasse (13), 8 CF Carrier Detect (15), 20 CD DTR (14), 15 DB und 17 DD Sende-/Empfangstakt (4, 8); TTL-Pegel für DTR, DSR, Datenaus und Datenein liegen auf freien Pins (die TTL-Linien sind dort invertiert gekennzeichnet). Mit den Steckbrückensockeln A3 (Kanal A) und B8 (Kanal B) lässt sich die Karte als "Terminal-Ende" (Brücken gerade durch, TXD auf Pin 2, entspricht DTE) oder als "Computer-Ende" (Paare TXD/RXD, RTS/CTS, DTR/DSR vertauscht, TXD auf Pin 3, entspricht DCE) verdrahten (page 9-24, 9-29); das Beispiel auf page 9-35 zeigt die gekreuzte Variante. Das Handbuch benutzt die Begriffe DTE/DCE nicht; die Zuordnung ist aus der Pinbeschreibung geschlossen. Das J5-Profil führt weder DTR noch Carrier Detect heraus (`dtr_n` bleibt offen).

## Boot-ROM

256 Byte bei 0000h..00FFh (`ROM_BASE`), nach RESET\*/POC\* aktiv. Das Abbild wird aus `bootrom/hexloader.asm` mit dem eigenen Zwei-Pass-Assembler `bootrom/asm8080.py` erzeugt (`bootrom/build_bootrom.py`, Prüfung mit `--check`; kreuzgeprüft mit `z80dasm`). Aktuelles Abbild: 207 Byte belegt, Summe 29759, XOR 93 (in `bootrom_image_pkg.vhdl`, generiert, eingecheckt).

Das Ende des Overlays ist ein `OUT FDh` (`DISABLE_PORT`), vom Loader aus einem 5-Byte-Trampolin im RAM (FFF0h) ausgeführt. Die interne RAM-Persönlichkeit wird zusätzlich je Adresse über `phantom_ovl` maskiert (RAM außerhalb des Fensters bleibt les- und schreibbar, damit der Loader RAM füllen kann).

### PHANTOM\*-Treiber (Busleitung Pin 67)

**Hardwarepfad (aus dem KiCad-Netzlisten-Export der Client-Platine geprüft, nichts geändert):** Bus-Pin 67 (Netz `PHANTOM*`) -> Q16 Drain (TN0702N3-G, Gate an +3,3 V, Source an Netz `F_PHANTOM*`) -> J3-44 und RN2 Pin 3 (10 kOhm gegen +3,3 V) -> FPGA-Pin L1 (`B34_L1_P`), XDC-Port `f_phantom_n` (`LVCMOS33`, `PULLUP true`). Q16 ist ein nicht invertierender, bidirektionaler Durchgangs-MOSFET: FPGA-Pin `'0'` zieht die Busleitung auf Low, `'Z'` lässt sie los (Ruhezustand über RN2 und den FPGA-Pull-up auf High; die Busleitung selbst hängt am Pull-up des Backplane). Vor der Konfiguration sind die FPGA-Pins hochohmig, die Leitung ist also losgelassen. Das FPGA liest die eigene Treiberwirkung zurück (Rückkopplung). Die Frontplatte hängt nur mit einem Eingang an PHANTOM\* (U16, Funktion nicht verifiziert); der Master-FPGA treibt PHANTOM\* nie.

**Verhalten (`DRIVE_BUS_PHANTOM`/`BOOTROM_DRIVE_PHANTOM`, jetzt Default true; ohne `ENABLE_BOOTROM` wird die Leitung nie angefasst):**

* Aktiv Low, nur `'0'` oder `'Z'`, nie `'1'` (`od()` im Top-Level). PHANTOM\* wird gezogen, solange das Overlay aktiv ist, der Bus im Slave-Modus ist und die Adresse im Fenster 0000h..00FFh liegt, für Lese- **und** Schreibzyklen (IEEE 696: Speicher-Slaves müssen bei PHANTOM\* Low für beides gesperrt sein) und auch für I/O-Zyklen mit Fensteradresse.
* Ein einziges Register (`drive_r`, Startwert `'0'` = losgelassen) steuert den Ausgangstreiber direkt; kein kombinatorischer Pfad zum Pin, damit kein Glitch entsteht. Das Register wird in RESET\*/POC\*, außerhalb des Slave-Modus (DMA/HOLD) und nach `OUT FDh` gelöscht. SLAVE\_CLR\* ändert nichts.
* Die Freigabe nach dem Fenster wird bis zum Strobe-Ende plus Synchronisierer plus einem Takt gehalten (Strobe-Halten). Grund: IEEE 696 verlangt tPOV = 30 ns Überlappung auch nach dem Strobe; der Master hielt die Adresse nach pDBIN bisher nur 0 ns, wenn ein Zyklus ohne Pause folgte (IEEE tDBAS: 50 ns; die früher genannten „etwa 10 ns“ waren der Abstand der nächsten PHANTOM\*-Flanke zum Strobe-Ende, siehe `sim/docs/timing-sources.md` Abschnitt 3a). Seit `RD_HOLD_NS` = 70 ns in `s100_master.vhdl` hält er Adresse und Status 70 ns nach pDBIN tief. Das Strobe-Halten bleibt bestehen (Entscheidung: beibehalten, bis am Aufbau gemessen ist); es deckt auch Master ab, deren Adresse früher wechselt.
* `OUT FDh`: PHANTOM\* wird noch im pWR\*-Puls des Zyklus losgelassen (Simulation: etwa 40 ns nach der fallenden pWR\*-Flanke); ab dann antwortet die andere Karte.
* `EXT_PHANTOM_SELECT` wird ignoriert, solange das FPGA selbst treibt (sonst Rückkopplung).

**IEEE-696-Werte und Annahmen:** tPOV = 30 ns (Tabelle 8/Bild 15, gedruckt S. 36-37), tAST 70 ns, tSTDB 20 ns, tDBAS 50 ns, tWRASD 100 ns. Daraus **abgeleitet** (nicht im Standard): Adresse gültig bis PHANTOM\* Low höchstens etwa 60 ns (90 ns minus 30 ns tPOV; das Budget der Testbench). Der im Standardtext genannte Pull-up-Wert (360 Ohm?) ist aus dem Text nicht sicher lesbar, **unverifiziert**. Annahme: die RC-Anstiegszeit des Pull-ups und die Verzögerung von Q16 sind in der Simulation nur als feste Durchlaufzeit modelliert.

**Zeitverhalten der Simulation (TYP/MIN/MAX/SETUP\_WC/HOLD\_WC, Busseite):** Adresse -> PHANTOM\* Low 10..44 ns (Budget 60 ns), PHANTOM\* Low gegenüber dem Strobe-Beginn mit mindestens etwa 445 ns Vorlauf (der Simulationsmaster hat lange T-Zustände; echte 8080-Zyklen sind knapper), Freigabe 30..43 ns nach Adressende, bis 57 ns im ungünstigsten Lauf (Strobe-Halten), nach RESET\*-Ende bis 67 ns bis zur ersten Zuweisung. Keine Überlappungsverletzung tPOV in der Simulation. **Nicht modelliert:** Anstiegszeit durch Pull-up-RC, Backplane-Laufzeiten, Eingangsstufe der anderen Karten.

**Messen auf der Hardware (alles offen):**

1. Zeit von Adresse gültig (A15..A8) bis PHANTOM\* Low am Bus-Pin 67, bei verschiedenen Karten/Backplanes. Zu messen sind die Verzögerungen durch Synchronisierer (2 FF), Treiberregister, Q16 und die Fallzeit.
2. Anstiegszeit (Release) von PHANTOM\* über den Pull-up gegen die Leitungskapazität, bis eine fremde Karte wieder freigegeben ist; Vergleich mit dem Beginn des nächsten Zyklus.
3. Überlappung mit anderen Karten: PHANTOM\* muss mindestens 30 ns vor dem Strobe Low sein und 30 ns nach dem Strobe Low bleiben; außerdem die Zeit vom Zyklusbeginn nach RESET\* bis zur ersten Zuweisung (erster Befehlsabruf).
4. Verhalten mit einer echten RAM-Karte im selben Slot-Bereich und mit eingestecktem Frontpanel: Sperrt die Karte Lesen und Schreiben, bleibt der Datenbus frei von Konflikten, ändert das Frontpanel (U16) etwas?
5. Anfangszustand beim Einschalten: Leitung bleibt vor/während der Konfiguration und im Reset losgelassen (Oszilloskop am Pin 67 beim Einschalten).

Loader-Protokoll (Mode 8N1 x16, ASCII, Hexziffern Großbuchstaben): Loader sendet `>` (bereit). Host sendet Intel-Hex-Zeilen; je gutem Datensatz antwortet der Loader `.`. Fehler: `C` Prüfsumme, `A` Adresse unter 0100h, `T` Satztyp nicht 00/01. EOF-Satz (01): Adresse ungleich 0000h = Startadresse, Loader schaltet das Overlay ab und springt; 0000h = nur `K` und auf die nächste Datei warten. Grenzen: keine Prüfung gegen Stack (FFE0h) und Trampolin; keine erweiterten Adresssätze.

## Generics (Top-Level)

| Generic | Default | Bedeutung |
|---|---|---|
| `ENABLE_RAM` / `ENABLE_SIO2` / `ENABLE_BOOTROM` | true / false / false | Persönlichkeiten |
| `SIO_BASE_PORT` | 02h | Datenport, Status +1 |
| `SIO_BAUD_DIV`, `SIO_FIFO_DEPTH` | 651, 16 | Baudteiler, FIFO-Tiefe (16..64) |
| `SIO_CTS_ENABLE` | false | CTS sperrt den Sendestart |
| `SIO_INT_LINE`, `SIO_INT_ON_RX`, `SIO_INT_ON_TX` | 0, false, false | Interrupt |
| `SIO_LED_STRETCH` | 5 000 000 | LED-Verlängerung in Takten (50 ms) |
| `ADP_FORCE_ENABLE` | false | `ADP_OE_N` auf Low treiben |
| `BOOTROM_DRIVE_PHANTOM` | true | PHANTOM\*-Leitung (open collector, nur Low) treiben, wirkt nur mit `ENABLE_BOOTROM` |

Die Generics werden auch vom Verhaltensmodell `client_board_behav` und vom Platinengenerator (`sim/board_gen/gen_board.py`) durchgereicht.

## Tests

`sim/tb/tb_s100_sio2.vhdl`, fünf Konfigurationen (`CFG`) in drei Stufen (BEHAV, STRUCT, TIMING; TIMING zusätzlich mit Eckenwerten): `FAST` (RAM+SIO+ROM, Baudteiler 8, CTS, Interrupt), `LOADER` (Teiler 16, Phantom-Treiber), `REAL_BAUD` (Teiler 651, ADP forciert), `SIO_ONLY`, `PHANTOM` (RAM aus, Boot-ROM mit Treiber plus zweite Speicherkarte `sim/models/s100_mem_card_model.vhdl`, die nur bei PHANTOM\* High antwortet). `LOADER` läuft zusätzlich in TIMING mit den Ecken MIN/MAX/SETUP\_WC und enthält die gleichen PHANTOM\*-Monitore.. Jeder Lauf hat einen Watchdog (12 ms, Loader 80 ms), Busmonitore (Dauerkontakt, DI gültig <= 70 ns, DI-Freigabe, `exp`-Pins) mit Mindest-Abdeckung.

| Szenario | Prüft |
|---|---|
| S0 | J5-Pins nach Reset, `ADP_OE_N` Hi-Z, unbelegte Ports |
| P | PHANTOM\*-Treiber (nur `PHANTOM`): (a) nur das ROM antwortet in 0000h..00FFh, solange PHANTOM\* Low ist, auch bei Back-to-back-Zyklen und 200 gemischten Lesezyklen; (b) nach `OUT FDh` (auch mit Fensteradresse 00FDh) wird PHANTOM\* im pWR\*-Puls losgelassen und die andere Karte antwortet in allen 256 Fensteradressen, Schreibzugriffe landen dort; (c) kein Buskonflikt (Datenbus nie X/doppelt getrieben); (d) PHANTOM\* in RESET\*/POC\* und bei ausgeschaltetem Overlay losgelassen, auch mit Fensteradresse am Bus; (e) Zeitmonitor: Zuweisung <= 60 ns nach Adresse, Freigabe nicht früher als tPOV = 30 ns nach dem Strobe, Zuweisung rechtzeitig vor dem Strobe. Ein weiterer Monitor meldet jedes Low auf PHANTOM\* bei `ENABLE_BOOTROM=false`/Treiber aus. |
| S1 | ROM-Abbild Byte für Byte plus Prüfsumme, Fenster-Maskierung, RAM-Regression, ROM aus, externes PHANTOM\* |
| S2 | Status nach Reset, DSR, **Beispielprogramm des Handbuchs (page 9-36: ohne Vorlaufbytes Mode `CAh`, Command `27h`, 7N2-Echo über Port 02h/03h)**, Mode/Command-Folge, TxEN-Sperre |
| S3/S4 | Sendeframe und Baudzeit (Flankenraster), 7E1/8O1/8N2/5N1/7O2, Parität |
| S5/S6 | Empfang, RxRDY (Statusbit folgt RxE, Zeichen bleibt lesbar), Loopback (Muster, Burst) |
| S7 | PE, FE, BRKDET (18 Bitzeiten Low: kein BRKDET, 42: BRKDET), klebende Flags, Fehler-Reset, Break senden |
| S8 | FIFO-Reihenfolge, RTS-Hysterese, Überlauf OE |
| S9 | CTS-Sperre nur am Frame-Start |
| S10 | Zeichenankunft während Status-/Datenlesezyklus (3 x 60 Zeitversätze, inkl. leere FIFO) |
| S11/S12 | Back-to-back-Zyklen (ROM->SIO, SIO->ROM, RAM->ROM), Polling mit 13,5 us pro Runde (2-MHz-Takt) |
| S13 | Interrupt auf VI3\*, Polarität, Sperre |
| S14 | RESET\*/SLAVE_CLR\*-Verhalten |
| R | Teiler 651 = 9600 Baud innerhalb 0,1 % |
| L | 8080-Modell führt den Loader aus dem ROM aus, Hex-Datei vom Terminalmodell, Fehlerantworten (`C`, `A`, `T`), Flusskontrolle, geladenes Testprogramm gibt `PASS` aus |

Modelle: `sim/models/uart_terminal_model.vhdl` (Terminal/UART, prüft Flankenraster, Fehlerframes), `sim/models/cpu8080_model.vhdl` (8080-Teilmenge: NOP HLT XCHG PCHL RLC RRC MOV MVI LXI INX DCX DAD INR DCR ADD SUB ANA XRA ORA CMP ADI SUI ANI XRI ORI CPI JMP/Jcc CALL RET IN OUT LDA STA LDAX STAX PUSH POP; unbekannte Opcodes brechen mit `failure` ab; steuert den Master-Sequenzer als Busmaster). Laufzeit Gesamtsuite: ca. 181 s, 89 Läufe (Ausstieg 0; 82 gatende Läufe, drei bekannte Befund-Läufe, nicht gating, bleiben rot).

## Abgleich mit dem SIO-2-Handbuch und dem 8251A-Datenblatt

Kurzform der Zitate: "Handbuch S. X" = "IMSAI SIO-2 Manual, page X, section Y, uploaded by Stefan, not committed" (Abschnitt Y steht in der Tabelle); "DB" = Intel 8251A-Datenblatt 205222-002 (Quelle siehe oben).

### Bestätigt (Handbuch oder Datenblatt)

| Punkt | Beleg |
|---|---|
| Kanal-1-Ports 02h (Daten) / 03h (Steuerung/Status), A0 = C/D, A1 = Kanal A | Handbuch S. 9-20/9-21 (User Guide, SIO Board Addressing), Beispielprogramm S. 9-36 (Sample sequence); Board-Adresse 00h entspricht dem Beispiel "0-" auf S. 9-35 (Example Jumpers) |
| Chip 8251 (zwei Stück je Karte, Kanal A und B) | Handbuch S. 9-1 (Functional Description), Stückliste (PDF-Seite 20) |
| RxRDY = Statusbit 1 | Handbuch S. 9-36 (`ANI 02h`, "mask out all but receiver ready") |
| Mode `CAh` = 7 Datenbits, 2 Stoppbits, keine Parität, x16; Command `27h` = TxEN, DTR, RxE, RTS | Handbuch S. 9-36 und DB Figure 8/12 |
| Weitere Mode-, Command- und Statusbits (TxRDY b0, TxE b2, PE b3, OE b4, FE b5, SYNDET/BRKDET b6, DSR b7; EH, IR, RTS, ER, SBRK, RxE, DTR, TxEN) | DB Figure 8, 12, 13 (Handbuch verweist dafür auf Intel, S. 9-20) |
| Nach RESET\* zuerst Mode-Befehl, keine Software-Resetfolge nötig | Handbuch S. 9-36; Folge 00h 00h 00h 40h und IR (Command b6) nach DB "Internal Reset on Power-up" |
| Statusbit TxRDY = Puffer leer, ohne TxEN/CTS-Maskierung; DSR b7 = 1 bei DSR-Pin Low; CTS Low erlaubt Senden | DB Figure 13 mit Note 1, Pinbeschreibung |
| CTS ist nicht über den 8251 lesbar; Steuerport spiegelt CTS/Carrier Detect | Handbuch S. 9-22 (User Guide) |
| Baudtakt fest 16 x Baudrate, Raten gelten für x16; 2 MHz / 13 | Handbuch S. 9-5 (SIO Theory of Operation), S. 9-27 |
| Baudtabelle 9600/4800/2400/1200/600/300/150/110 | Handbuch S. 9A-10, S. 9A-14 (SIOC, Sockel A5 "identisch mit B11"), Beispiele S. 9-35 |
| Kanal 1 als Terminal-/Computer-Ende (DTE/DCE) verdrahtbar, Steckerbelegung | Handbuch S. 9-23, 9-24, 9-29 |
| DSR/CTS aktiv Low am 8251-Pin, RS-232-Empfänger invertieren | DB; Handbuch S. 9-29 (CTS dauerhaft frei über +5 V), 75188/75189 laut Stückliste (PDF-Seite 18, 20) |
| INTA beantwortet die SIO-2 nicht (Prioritätslogik auf PIC-8), Leitung per Steckbrücke auf VI0..VI7 | Handbuch S. 9-1, 9-30, 9-31 |
| TxRDY-/RxRDY-Interrupts entfallen bei gesperrter Funktion | Handbuch S. 9-21 |

### Weiterhin offen (nicht bestätigt, nicht widerlegt)

| Punkt | Grund / Prüfquelle |
|---|---|
| Kanal 2 (04h/05h) und Steuerport 08h (Interrupt-Freigabe, CTS, Carrier Detect) | Handbuch beschreibt sie (S. 9-21/9-22), das Modell **bildet sie nicht nach**. Polarität der CTS-/Carrier-Bits im Steuerport steht nicht im Text, nur im fehlenden Schaltplan |
| Interrupt-Quellen TxEMPTY und SYNDET, Freigabe per Steuerport-Bit | nicht modelliert (siehe Interrupt oben); VI\*-Polarität nicht im Handbuch (S-100: aktiv Low) |
| RESET\*-Anschluss des 8251 | nur durch das Beispielprogramm (S. 9-36) nahegelegt, kein Schaltplan im PDF |
| 8251 (Handbuch) gegen 8251A (Datenblatt) | BRKDET und die Sperre der Statusaktualisierung beim Lesen sind 8251A-Merkmale (DB); Datenblatt des 8251 ohne "A" nicht ausgewertet |
| Abschalten von TxEN/CTS während einer Sendung | DB: das USART sendet die zuvor geschriebenen Daten noch aus; das Modell sendet nur das laufende Zeichen, ein gepuffertes Zeichen wartet |
| Pinzuordnung des Baudsockels B11 | Das Handbuch verweist auf den (im PDF fehlenden) Schaltplan; die Zuordnung steht nur indirekt (SIOC Sockel A5, Beispiele S. 9-35) fest; Pin 14 (75 Baud) gibt es laut S. 9A-14 nur am SIOC-Sockel |
| Handbuch widerspricht sich | maximale Synchronrate 56 000 Baud (S. 9-1) gegen 38 400 Baud (S. 9-2); Oberadresse im Speicherbetrieb "hex FF or octal 376" (S. 9-20) gegen FEh (S. 9-1, 9-4, 9-21, 9-34). Beides betrifft den Code nicht (Speicherbetrieb und Synchronbetrieb sind nicht implementiert) |
| Speicherbetrieb (Memory-Mapped, Oberadresse FEh, Sockel D6) | nicht implementiert (S. 9-1, 9-4, 9-34) |
| DB9-Anschluss des J5-Adapters | Bestückt: DCE (Data Circuit-terminating Equipment, Modemseite), gekreuzt wie das Computerende der SIO-2 (S. 9-23, 9-24, 9-29, Beispiel S. 9-35); ein gerades Kabel verbindet den Adapter mit einem PC (Adapter-README, Abschnitt 3.4). DTR/DSR/DCD sind am DB9 nicht belegt (MAX3232 hat nur zwei Treiber/Empfänger). Die Puffer brauchen `ADP_FORCE_ENABLE=true`. |
| Tatsächliche Monitor-Befehle/Speicherbelegung, die die SIO-2 voraussetzen (z. B. IMSAI-Monitor, CP/M-BIOS) | CP/M-IMSAI-BIOS-Quellen, z80pack |
| PHANTOM\*-Treiberzeiten (Adresse -> Low, Release, RC-Anstieg, Überlappung tPOV = 30 ns) am echten Bus | Messung (siehe Abschnitt PHANTOM\*-Treiber), IEEE 696 Tabelle 8/Bild 15 |
| Abgeleitetes Budget "Adresse -> PHANTOM\* Low <= 60 ns" und Pull-up-Wert (360 Ohm?) | IEEE 696 im Original prüfen, Backplane-Schaltplan |
| Verhalten echter RAM-Karten (sperren sie Lesen und Schreiben bei PHANTOM\* Low, wie schnell?) und Funktion von U16 im Frontpanel | Datenblätter/Schaltpläne der Karten, Messung |
| Port FDh als Overlay-Abschaltung | frei gewählt, im Handbuch nicht vorgesehen; die Karte belegt 16 Ports ab ihrer Board-Adresse, FDh kollidiert nur bei Board-Adresse F0h |
| Zeitverhalten TxRDY/TxE gegen den echten Baustein (Taktverzögerungen bis 28 Takte laut DB), Verhalten bei Mode-Wechsel | DB (AC-Kennlinien), Vergleich mit z80pack |

## Risiken

* Die RAM-Persönlichkeit wird nur über Generics umgangen; eine Änderung ihres Verhaltens bei Default-Generics wurde durch den unveränderten System-Testlauf (71 Prüfungen je Stufe) und den RAM-Teil von S1/S14 geprüft. Berührt wurde nur der Lese-Multiplexer und `ram_phantom_n <= phantom_i and not rom_phantom_ovl`.
* PHANTOM\*-Treiber: Zeitverhalten gegenüber echten Karten nicht verifiziert (siehe Messliste). Karten mit schnellem Strobe oder ohne Sperre bei Schreibzyklen können mit dem Overlay kollidieren (Datenbus-Konflikt zwischen ROM und RAM-Karte bzw. versehentlich überschriebenes RAM).
* Das Treiberregister wird asynchron von Adresseingängen gespeist (Synchronisierer, aber nur ein Register hinter der Dekodierung); eine Metastabilität kann einen kurzen Low-Puls auf PHANTOM\* erzeugen. Die Wahrscheinlichkeit ist klein, aber nicht null; Gegenmaßnahme wäre eine zweite Registerstufe (+10 ns).
* Der Treiber kann den Bus nie nach High ziehen (nur `'0'`/`'Z'`), und ohne `ENABLE_BOOTROM` bleibt die Leitung losgelassen; beides wird in der Simulation geprüft. Im Slave-Modus aus (DMA) wird nicht getrieben.
* Der Simulationsmaster hielt die Adresse nach pDBIN bei einem Folgezyklus ohne Pause nur 0 ns (IEEE tDBAS: 50 ns); behoben in `s100_master.vhdl` (Hold jetzt 70 ns, gating-Monitor `rd_hold_mon`). Das Strobe-Halten im Client bleibt bestehen, bis am Aufbau gemessen ist.
* Zeitverhalten bei 100 MHz/Synthese nicht untersucht (kein Vivado-Lauf); neue Pfade am Top-Level (`exp`) sind in der XDC durch `set_false_path` auf `exp[*]` abgedeckt.
* Nur Simulation; der Loader ist 8080-Maschinencode, gegen echte Hardware oder z80pack ungetestet.

## XDC-Vorschläge (nur Vorschlag, nichts geändert)

* `PULLUP true` für `exp[1]` (RXD1), `exp[3]` (CTS1_N), `exp[5]` (DSR1_N) und `exp[7]` (ADP_INT_N), damit offene Eingänge ohne Adapter als "Ruhe/inaktiv" gelesen werden; Alternative: externer Pull-up auf dem Adapter (so im Profil vorgesehen).
* `PULLUP true` auf `exp[6]` (`ADP_OE_N`) vermeiden, solange der Adapter selbst den Pull-up trägt; sonst Doppelpull-up.
* `DRIVE 8` und `SLEW SLOW` für `exp[0]`, `exp[2]`, `exp[10]`, `exp[11]` (langsame Signale, weniger Überschwingen am Flachbandkabel).
