# SIO-2-Persönlichkeit und Boot-ROM (Phase 1, nur Simulation)

Stand: Phase 1. Alles hier ist **nur in der Simulation** getestet (nvc, `./sim/run_cosim.sh`), nicht in Hardware und nicht synthetisiert. Die XDC-Datei und alle KiCad-Dateien sind unverändert.

## Abkürzungen

**SIO-2** = Serial Input/Output board 2 (IMSAI-Seriellkarte mit zwei Kanälen; hier nur Kanal 1). **USART** = Universal Synchronous/Asynchronous Receiver/Transmitter. **8251(A)** = Intel-USART-Baustein, Vorbild des Modells. **FIFO** = First In, First Out (Warteschlange; hier 16 Byte Empfangspuffer). **ROM** = Read-Only Memory (Festwertspeicher). **RAM** = Random Access Memory. **PHANTOM\*** = S-100-Busleitung, die RAM-Karten für einen Adressbereich sperrt, damit ein ROM dort antworten kann. **J5** = 2x20-Stecker der Client-Platine (Netze `EXP0..EXP15`). **TXD/RXD** = Sende-/Empfangsdaten. **RTS/CTS** = Request/Clear To Send (Hardware-Flusskontrolle). **DSR** = Data Set Ready. **LED** = Leuchtdiode. **VI\*** = Vectored-Interrupt-Leitungen des S-100-Busses. **INTA** = Interrupt Acknowledge. **XDC** = Xilinx Design Constraints. **CPU** = Central Processing Unit (hier Intel 8080). **TB** = Testbench. **PE/OE/FE** = Parity/Overrun/Framing Error. **TxRDY/RxRDY/TxE** = Sender bereit / Empfänger hat Zeichen / Sender leer. **BRKDET** = Break Detect. **ASCII** = American Standard Code for Information Interchange. **EOF** = End Of File. **VHDL** = Hardwarebeschreibungssprache. **nvc** = quelloffener VHDL-Simulator.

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

Basis `SIO_BASE_PORT` (Default 02h, muss gerade sein). **Unverifiziert aus dem Gedächtnis**, siehe unten.

| Port | Lesen | Schreiben |
|---|---|---|
| Basis (02h) | Empfangsdaten (Kopf der FIFO, entfernt das Zeichen) | Sendedaten |
| Basis+1 (03h) | Status | Mode-Befehl (erster Schreibzugriff nach Reset), danach Command-Befehle |

Status: b0 TxRDY, b1 RxRDY, b2 TxE, b3 PE, b4 OE, b5 FE, b6 BRKDET, b7 DSR (aktiv wenn `DSR1_N` Low). Mode: b1:0 Taktfaktor (01 x1, 10 x16, 11 x64), b3:2 Datenbits 5..8, b4 Parität ein, b5 gerade, b7:6 Stoppbits. Command: b0 TxEN, b1 DTR, b2 RxE, b3 Break senden, b4 Fehler zurücksetzen, b5 RTS, b6 interner Reset (zurück zum Mode-Befehl), b7 Hunt (ignoriert). Synchronbetrieb ist **nicht** implementiert.

Abweichungen vom echten 8251 (Absicht): 16-Byte-FIFO statt Einzelregister (bei voller FIFO wird das neue Zeichen verworfen und OE gesetzt); PE/FE/OE sind klebend bis Fehler-Reset; RTS wird zusätzlich automatisch von der FIFO gesteuert (Hysterese: aus ab 12 Zeichen, wieder ein bei 8); CTS (Generic `SIO_CTS_ENABLE`) sperrt nur den **Start** eines Zeichens. Die Baudrate kommt nicht von einem Takteingang, sondern aus `SIO_BAUD_DIV` (Systemtakte pro Baudtakt; 651 ergibt 9600 Baud x16 bei 100 MHz).

Interrupt: `int_req[7:0]` (ein Bit, `SIO_INT_LINE`) zieht bei `SIO_INT_ON_RX` (RxRDY) bzw. `SIO_INT_ON_TX` (TxRDY) die entsprechende `VI*`-Leitung (Open Collector). INTA wird nicht beantwortet (kein RST-Vektor), Software muss den Interrupt über Polling-Status/Handler selbst bedienen.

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

## Boot-ROM

256 Byte bei 0000h..00FFh (`ROM_BASE`), nach RESET\*/POC\* aktiv. Das Abbild wird aus `bootrom/hexloader.asm` mit dem eigenen Zwei-Pass-Assembler `bootrom/asm8080.py` erzeugt (`bootrom/build_bootrom.py`, Prüfung mit `--check`; kreuzgeprüft mit `z80dasm`). Aktuelles Abbild: 207 Byte belegt, Summe 29759, XOR 93 (in `bootrom_image_pkg.vhdl`, generiert, eingecheckt).

PHANTOM\*: Intern wird die RAM-Persönlichkeit je Adresse über `phantom_ovl` maskiert (RAM außerhalb des Fensters bleibt les- und schreibbar, damit der Loader RAM füllen kann). Optional (`BOOTROM_DRIVE_PHANTOM`, Default false) zieht das FPGA auch die Busleitung PHANTOM\* auf Low; mit `EXT_PHANTOM_SELECT` antwortet das ROM auch, wenn ein anderer PHANTOM\* im Fenster hält. Das Ende des Overlays ist ein `OUT FDh` (`DISABLE_PORT`), vom Loader aus einem 5-Byte-Trampolin im RAM (FFF0h) ausgeführt.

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
| `BOOTROM_DRIVE_PHANTOM` | false | PHANTOM\*-Leitung treiben |

Die Generics werden auch vom Verhaltensmodell `client_board_behav` und vom Platinengenerator (`sim/board_gen/gen_board.py`) durchgereicht.

## Tests

`sim/tb/tb_s100_sio2.vhdl`, vier Konfigurationen (`CFG`) in drei Stufen (BEHAV, STRUCT, TIMING; TIMING zusätzlich mit Eckenwerten): `FAST` (RAM+SIO+ROM, Baudteiler 8, CTS, Interrupt), `LOADER` (Teiler 16, Phantom-Treiber), `REAL_BAUD` (Teiler 651, ADP forciert), `SIO_ONLY`. Jeder Lauf hat einen Watchdog (12 ms, Loader 80 ms), Busmonitore (Dauerkontakt, DI gültig <= 70 ns, DI-Freigabe, `exp`-Pins) mit Mindest-Abdeckung.

| Szenario | Prüft |
|---|---|
| S0 | J5-Pins nach Reset, `ADP_OE_N` Hi-Z, unbelegte Ports |
| S1 | ROM-Abbild Byte für Byte plus Prüfsumme, Fenster-Maskierung, RAM-Regression, ROM aus, externes PHANTOM\* |
| S2 | Status nach Reset, DSR, Mode/Command-Folge, TxEN-Sperre |
| S3/S4 | Sendeframe und Baudzeit (Flankenraster), 7E1/8O1/8N2/5N1/7O2, Parität |
| S5/S6 | Empfang, RxRDY, Loopback (Muster, Burst) |
| S7 | PE, FE, BRKDET, klebende Flags, Fehler-Reset, Break senden |
| S8 | FIFO-Reihenfolge, RTS-Hysterese, Überlauf OE |
| S9 | CTS-Sperre nur am Frame-Start |
| S10 | Zeichenankunft während Status-/Datenlesezyklus (3 x 60 Zeitversätze, inkl. leere FIFO) |
| S11/S12 | Back-to-back-Zyklen (ROM->SIO, SIO->ROM, RAM->ROM), Polling mit 13,5 us pro Runde (2-MHz-Takt) |
| S13 | Interrupt auf VI3\*, Polarität, Sperre |
| S14 | RESET\*/SLAVE_CLR\*-Verhalten |
| R | Teiler 651 = 9600 Baud innerhalb 0,1 % |
| L | 8080-Modell führt den Loader aus dem ROM aus, Hex-Datei vom Terminalmodell, Fehlerantworten (`C`, `A`, `T`), Flusskontrolle, geladenes Testprogramm gibt `PASS` aus |

Modelle: `sim/models/uart_terminal_model.vhdl` (Terminal/UART, prüft Flankenraster, Fehlerframes), `sim/models/cpu8080_model.vhdl` (8080-Teilmenge: NOP HLT XCHG PCHL RLC RRC MOV MVI LXI INX DCX DAD INR DCR ADD SUB ANA XRA ORA CMP ADI SUI ANI XRI ORI CPI JMP/Jcc CALL RET IN OUT LDA STA LDAX STAX PUSH POP; unbekannte Opcodes brechen mit `failure` ab; steuert den Master-Sequenzer als Busmaster). Laufzeit Gesamtsuite: ca. 121 s, 78 Läufe.

## Unverifiziert aus dem Gedächtnis (Prüfquellen)

| Punkt | Quelle zur Prüfung |
|---|---|
| SIO-2-Kanal-1-Ports 02h/03h, Port-Paarung Daten/Status | IMSAI-SIO-2-Handbuch, z80pack `imsai` (`iosim.c`), IMSAI-Emulatoren |
| Kanal-2-Ports (hier nicht implementiert) | dieselben |
| 8251-Registerbits (Status b0..b7, Mode-/Command-Bitlage, Reset-Folge 00h 00h 00h 40h) | Intel 8251A-Datenblatt |
| TxRDY-/TxE-Zeitverhalten, Verhalten bei Mode-Wechsel, Break-Erkennung | 8251A-Datenblatt (AC-Kennlinien/Beschreibung), Verhalten mit z80pack vergleichen |
| IMSAI-spezifische Pegel: DSR/CTS-Polarität, Interrupt-Verdrahtung der SIO-2 | SIO-2-Handbuch/Schaltplan |
| Tatsächliche Monitor-Befehle/Speicherbelegung, die die SIO-2 voraussetzen (z. B. IMSAI-Monitor, CP/M-BIOS) | CP/M-IMSAI-BIOS-Quellen, z80pack |
| PHANTOM\*-Verhalten anderer RAM-Karten (Timing von `BOOTROM_DRIVE_PHANTOM`) | IEEE 696, Datenblätter der verwendeten Karten, Messung |
| Port FDh als Overlay-Abschaltung | frei gewählt (kein Standard); mit IMSAI-Konventionen abgleichen |

## Risiken

* Die RAM-Persönlichkeit wird nur über Generics umgangen; eine Änderung ihres Verhaltens bei Default-Generics wurde durch den unveränderten System-Testlauf (71 Prüfungen je Stufe) und den RAM-Teil von S1/S14 geprüft. Berührt wurde nur der Lese-Multiplexer und `ram_phantom_n <= phantom_i and not rom_phantom_ovl`.
* Der Overlay-Pfad wirkt über eine Registerstufe; bei Hardware mit echtem PHANTOM\*-Treiber (`BOOTROM_DRIVE_PHANTOM`) ist das Timing nicht verifiziert.
* Zeitverhalten bei 100 MHz/Synthese nicht untersucht (kein Vivado-Lauf); neue Pfade am Top-Level (`exp`) sind in der XDC durch `set_false_path` auf `exp[*]` abgedeckt.
* Nur Simulation; der Loader ist 8080-Maschinencode, gegen echte Hardware oder z80pack ungetestet.

## XDC-Vorschläge (nur Vorschlag, nichts geändert)

* `PULLUP true` für `exp[1]` (RXD1), `exp[3]` (CTS1_N), `exp[5]` (DSR1_N) und `exp[7]` (ADP_INT_N), damit offene Eingänge ohne Adapter als "Ruhe/inaktiv" gelesen werden; Alternative: externer Pull-up auf dem Adapter (so im Profil vorgesehen).
* `PULLUP true` auf `exp[6]` (`ADP_OE_N`) vermeiden, solange der Adapter selbst den Pull-up trägt; sonst Doppelpull-up.
* `DRIVE 8` und `SLEW SLOW` für `exp[0]`, `exp[2]`, `exp[10]`, `exp[11]` (langsame Signale, weniger Überschwingen am Flachbandkabel).
