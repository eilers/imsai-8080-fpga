# Checkliste: erster Vivado-Lauf der Client-Karte (Rev. 2)

**Status: NICHT AUSGEFÜHRT.** Auf der Entwicklungs-VM gibt es kein Vivado. Alles hier folgt der Vivado-Dokumentation aus dem Gedächtnis und den Skripten in diesem Ordner. Die Skripte wurden nur auf Syntax und Argumentbehandlung geprüft (`tclsh` mit Platzhalterbefehlen, `bash -n`, ein Vivado-Ersatzbefehl, der nur seine Argumente ausgibt). Die XDC-Änderungen (Pull-ups auf den `exp`-Pins) sind **UNVERIFIED**.

Abkürzungen (bei Erstnennung erklärt): **XDC** = Xilinx Design Constraints (Pin- und Timing-Vorgaben); **LOC** = Pin-Zuordnung (`PACKAGE_PIN`); **IOSTANDARD** = elektrischer Pegelstandard eines Pins; **LVCMOS33** = Low-Voltage CMOS mit 3,3 V; **DRC** = Design Rule Check (Entwurfsregelprüfung in Vivado); **WNS/WHS** = Worst Negative Slack / Worst Hold Slack (schlechteste Setup- bzw. Hold-Reserve); **LUT/FF/BRAM** = Look-Up-Table, Flip-Flop, Block-RAM; **SIO-2** = serielle Persönlichkeit (IMSAI-SIO-2-Stil); **J5-Profil "serial v1"** = Belegung der 16 Erweiterungsleitungen `exp[0..15]`; **CDC** = Clock Domain Crossing (Taktdomänenübergang).

## 1. Vorbereitung

```bash
git clone <Repository> && cd imsai-8080-fpga      # oder: git pull im vorhandenen Klon
git checkout rev2-s100-bus-client && git pull
export VIVADO_SETTINGS=/pfad/zu/Xilinx/Vivado/<Version>/settings64.sh   # oder vivado im PATH
python3 vivado/test/test_parse_timing_reports.py   # optional: Parser-Selbsttest, braucht kein Vivado
```

Bauteil: `xc7a15tcsg324-1` (TE0725). Vivado-Version bitte beim Ergebnis notieren.

## 2. Befehle

Nur der Client (Master wird hier nicht gebraucht). Jede Konfiguration in ein eigenes Verzeichnis, damit nichts überschrieben wird. Die Laufzeitwerte für die Simulation (`sim/models/fpga_pad_delays_pkg.vhdl`) werden nur geschrieben, wenn Master und Client zusammen mit der Standardkonfiguration laufen.

```bash
# Schnelltest (nur Synthese, Minuten): fängt Syntaxfehler und fehlende Dateien ab
vivado/run_vivado.sh --which client --synth-only --out vivado/out_client_default_synth

# Lauf A: Standardkonfiguration (ENABLE_RAM=true, ENABLE_SIO2=false, ENABLE_BOOTROM=false)
vivado/run_vivado.sh --which client --out vivado/out_client_default

# Lauf B: SIO-2-Konfiguration (RAM + serielle Persönlichkeit)
VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" vivado/run_vivado.sh --which client --out vivado/out_client_sio2

# optional Lauf C: SIO-2 + Boot-ROM
VIVADO_GENERICS="ENABLE_SIO2=true ENABLE_BOOTROM=true ADP_FORCE_ENABLE=true" vivado/run_vivado.sh --which client --out vivado/out_client_sio2_rom
```

Die Generics stehen im Kopf der Logdatei (`<out>/client_vivado.log`, Zeile `timing_reports.tcl: top s100_client_main, generics: ...`) und in der Zeile des `synth_design`-Aufrufs. **Prüfen, dass dort wirklich `ENABLE_SIO2 true` steht.** Falls Vivado die Schreibweise `true`/`false` für VHDL-Booleans ablehnt (Fehlermeldung bei `synth_design -generic`), in `vivado/timing_reports.tcl` die Werte auf die von Vivado geforderte Form ändern oder die Standardwerte im VHDL ändern und mir die Meldung schicken.

## 3. Was ist zu lesen (je Lauf, in `<out>/`)

| Datei | Worauf achten | Erwartung |
|---|---|---|
| `client_vivado.log` | Zeilen `ERROR`, `CRITICAL WARNING`, `[Synth 8-...]` mit `usart8251`, `personality_sio2`; "ignored"/"unconnected"/"constant driver" bei `exp`; die Generics-Zeile | keine `ERROR`; keine `CRITICAL WARNING` außer den unten genannten; Generics wie gewünscht |
| `client_utilization_synth.rpt`, `client_utilization.rpt` | LUT, FF, Block-RAM (`RAMB36`/`RAMB18`) | Der 64-KiB-RAM (`ram_t` 0..65535 x 8 Bit) braucht 512 kbit, also 16 von 25 RAMB36 des XC7A15T (Zahlen des Bauteils aus dem Gedächtnis). Erwartet: RAM als Block-RAM, nicht als LUT-RAM oder Flip-Flops. SIO-2 (FIFO 16 x 8 Bit) und Boot-ROM (256 Byte) sollten in LUT-RAM/LUTs passen; Gesamt deutlich unter 50 % der LUTs |
| `client_io.rpt` | Pin-Tabelle: `exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`, `exp[8]`, `exp[9]` mit Pull Type `PULLUP`; alle 86 Ports mit `LVCMOS33`; `exp[0..15]` im Bank 35 | wie in der XDC; kein Port ohne LOC |
| `client_drc.rpt` (nach Route), `client_drc_synth.rpt` | Regeln `NSTD-1`/`UCIO-1` (Port ohne IOSTANDARD/LOC), `CFGBVS-1`, `BIVC`/Bank-Spannung, Warnungen zu Pull-ups an Ports ohne Puffer | keine `Error`; keine `NSTD-1`/`UCIO-1`. Eine Warnung zu einem `PULLUP` an einem Port, der in der Standardkonfiguration keinen Puffer hat (alle `exp` sind dort konstant hochohmig) ist möglich und harmlos |
| `client_check_timing.rpt` | `no_input_delay`, `no_output_delay`, `unconstrained_internal_endpoints`, `no_clock` | Ports `f_*`, `exp[*]`, `ls_*`, `ui_*` ohne `set_input_delay`/`set_output_delay` werden vermutlich genannt: **gewollt** (asynchrone Busleitungen, per `set_false_path` ausgenommen, Entscheidung aus dem früheren XDC-Vorschlag). Nicht erwartet: `no_clock` an Registern, ein Port, der ungewollt ohne LOC ist, unbeschränkte interne Endpunkte |
| `client_timing_summary.rpt` | WNS/WHS/TNS, `clk_100mhz`, Abschnitt "unconstrained" | WNS ≥ 0 und WHS ≥ 0 für `clk_100mhz` (10 ns). Beide Konfigurationen sollen bei 100 MHz einhalten |
| `client_timing_paths.rpt` | `set_max_delay` Pad zu Pad: `f_pdbin` → `ls_di_tx_oe_n` (12 ns), `f_phlda` → `ls_ctl_tx_oe_n` (12 ns), `f_phlda` → `ls_di_tx_oe_n` (12 ns); die drei Strobe-Ausgänge `f_psync_o`, `f_pdbin_o`, `f_pwr_n_o` (Takt bis Pad höchstens 9 ns) | Pad-zu-Pad-Pfade ≤ 12 ns (die Planungsgrenze, nicht abgeleitet) und deutlich unter dem 70-ns-Budget aus `port-plan.md` Abschnitt 8; Strobes ≤ 9 ns |
| `client_cdc.rpt` | Synchronisierer-Ketten (`*_meta`, `*_s`, `*_sync`) als sicher erkannt (ASYNC_REG aus der XDC); in Lauf B zusätzlich die Ketten `rxd_m/rxd_s`, `cts_m/cts_s`, `dsr_m/dsr_s` in `usart8251.vhdl` (2 Flip-Flops, **ohne** ASYNC_REG in der XDC) | Die Bus-Ketten ohne Beanstandung. Die drei USART-Ketten sind vermutlich als "2-FF-Synchronisierer" erkannt, aber ohne ASYNC_REG; das ist ein XDC-Vorschlag (siehe Bericht, offene Frage) und kein Fehler |
| `client_methodology.rpt` | Hinweise zu Takten, unkonstruierten Pfaden | informativ, keine Pflicht |
| `client_clock_interaction.rpt` | Taktdomänen | nur `clk_100mhz` (Bus-Takte sind Daten, kein Takt) |

## 4. Erwartetes Ergebnis

- Lauf A und Lauf B: Synthese, Platzierung und Routing laufen ohne `ERROR` durch; keine Fehler im DRC; WNS/WHS ≥ 0 bei 100 MHz; Pad-zu-Pad- und Strobe-Grenzen eingehalten.
- Lauf B gegenüber A: mehr LUTs/FFs (USART, FIFO, Baudteiler), kein zusätzlicher Block-RAM (außer die Synthese legt die FIFO oder das ROM in Block-RAM; das ist unkritisch). `exp[0]`, `exp[2]`, `exp[10]`, `exp[11]` sind nun getrieben (OBUFT); `exp[1]`, `exp[3]`, `exp[5]` werden gelesen (IBUF).
- In der Standardkonfiguration steuert der Entwurf alle `exp`-Pins konstant hochohmig; dass Vivado dafür einen Puffer oder nur eine Warnung erzeugt, ist offen.

## 5. Welche Ergebnisse den Entwurf ändern würden

| Befund | Folge |
|---|---|
| `ERROR` bei `synth_design` in `usart8251.vhdl`/`personality_sio2.vhdl` (nicht synthesefähige Konstruktion, VHDL-2008-Unterstützung) | Quelltext der Persönlichkeit anpassen; Fehlermeldung wörtlich weitergeben |
| `-generic ENABLE_SIO2=true` wird nicht akzeptiert | Schreibweise der Generics im Tcl ändern (kein Eingriff in den Entwurf) |
| 64-KiB-RAM wird nicht als Block-RAM abgebildet (LUT-RAM oder Flip-Flops, LUT-Zahl in Lauf A im fünfstelligen Bereich) | RAM-Beschreibung in `personality_ram4a4.vhdl` auf das Block-RAM-Muster umstellen (Synchron-Lesen), neue Simulation nötig |
| Pad-zu-Pad > 12 ns oder deutlich nah an 70 ns | Logik am Pfad ändern (`ls_di_tx_oe_n`, `ls_ctl_tx_oe_n`), Grenze neu bewerten, Simulations-Pad-Delays aktualisieren |
| Strobe-Ausgang > 9 ns Takt-bis-Pad | Konstruktion bzw. Port-Plan Abschnitt 8.2 neu rechnen; Master/Client-Strobe-Timing mit dem Timing-Beauftragten abstimmen |
| WNS < 0 in Lauf B, aber nicht in A | Pfad in `client_timing_summary.rpt` ansehen (vermutlich FIFO/Baudteiler); Pipelining im USART |
| Fehlende `PULLUP`-Einträge in `client_io.rpt`, `UCIO-1`/`NSTD-1` | XDC prüfen; der Pull-up-Vorschlag ist nicht übernommen oder ein Port ist unbelegt |
| `CRITICAL WARNING` "set_false_path ... no valid object" oder ähnlich am XDC-Ende | Die Ausnahmen für `exp[*]` greifen nicht; XDC-Muster prüfen |
| Doppel-Treiber / `Multiple drivers` an `exp` | `s100_client_main.vhdl` prüfen |

## 6. Rückmeldung

Bitte schicken (oder in das Repository legen): `client_vivado.log`, `client_timing_summary.rpt`, `client_utilization.rpt`, `client_io.rpt`, `client_drc.rpt`, `client_check_timing.rpt` für Lauf A und Lauf B sowie die Vivado-Version. Die offenen Entscheidungen (Pull-ups auf `exp[8]`/`exp[9]`, `exp[6]`, `DRIVE`/`SLEW`, ASYNC_REG für die USART-Synchronisierer) stehen im Bericht zu dieser Vorbereitung und als Kommentar im Kopf des XDC-Abschnitts.

## 7. Was hier bewusst fehlt

- Kein `set_input_delay`/`set_output_delay` für die asynchronen seriellen Eingänge (`exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`). Die Pfade sind per `set_false_path` aus der Analyse genommen.
- Keine Änderung an PACKAGE_PIN/LOC. Alle 16 `exp`-Zeilen sind gegen das J5-Profil (`j5-profile-serial-v1.csv`) geprüft: Ball, Modulstecker, Bank-Pin und J5-Pin (5 + 2n) stimmen.
- Kein Lauf des Masters in dieser Checkliste (dessen Timing gehört dem anderen Auftrag).
