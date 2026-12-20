# Timing-Quellen, Datenblattwerte und CP-A-Berechnung (`sim/`)

Stand: 20. Dezember 2026 (Branch `rev2-s100-bus-client`). Die Tabelle 8 der Norm
wurde am selben Tag gegen den Scan <https://www.parastream.com/downloads/support3rd/IEEE%20696-1983.pdf>
(Table 8: gedruckte Seite 36 = PDF-Seite 34; Table 9: gedruckte Seite 37) kontrolliert; die Werte stimmen mit der Tabelle in
Abschnitt 2 überein, außerdem sind dort `tWR = 0,9 tCY`, `tWRSY = 0`, `tDWR = 0,1 tCY`
und `tSYST = 30 ns` (`pSYNC` hoch bis `pSTVAL*` tief) ablesbar.

Dieses Dokument sammelt die primären Norm- und Datenblattquellen für alle
Verzögerungsmodelle und Bus-Monitore der S-100-Co-Simulation in `sim/`. Alle
Angaben sind nach Quellenqualität gekennzeichnet:

- **Primär (Norm / Datenblatt):** direkt aus der veröffentlichten Norm bzw. dem
  Hersteller-Datenblatt entnommen.
- **Sekundär:** aus Handbüchern, Büchern oder Hersteller-Webseiten/ECOs
  (Engineering Change Order, technische Änderungsmitteilung) entnommen.
- **Annahme / Platzhalter:** im Datenblatt nicht spezifiziert oder noch nicht am
  Aufbau gemessen; in `sim/models/s100_timing_pkg.vhdl` und
  `sim/models/fpga_pad_delays_pkg.vhdl` entsprechend markiert.

---

## 1. Abkürzungen

Jede Abkürzung wird hier vorab definiert und bei Erstverwendung im Text erklärt:

| Abkürzung | Bedeutung |
|---|---|
| `tCY` | Taktperiode des S-100-Systemtakts `PHI` ($\phi$); bei 2 MHz gilt $t_{\text{CY}} = 500\text{ ns}$ |
| `tAST` | Address Setup Time: Adressen stabil vor fallender Flanke von `pSTVAL*` während `pSYNC` hoch |
| `tAφ` | Address Setup Time: Adressen stabil vor steigender Flanke von `PHI` ($\phi$) während `pSYNC` hoch |
| `tSTDB` | Verzögerung von `pSTVAL*` tief bis `pDBIN` hoch |
| `tSTWR` | Verzögerung von `pSTVAL*` tief bis `pWR*` tief |
| `tSST` | Status Setup Time: Statusleitungen stabil vor `pSTVAL*` tief während `pSYNC` hoch |
| `tDBAS` | Hold Time (Haltezeit) für Adressen und Status nach fallender Flanke von `pDBIN` (Ende des Lesestrobes; nur Lesezyklen, nicht `DO`) |
| `tDBZ` | Verzögerung von `pDBIN` hoch/tief bis Slave-`DI`-Treiber aktiv bzw. hochohmig (`Hi-Z`) |
| `tWRASD` | Write Address, Status, and Data Hold Time: Haltezeit für Adressen, Status und `DO` nach steigender Flanke von `pWR*` (jeder Schreibzyklus) |
| `tWRMR` | Verzögerung von `pWR*` fallend/steigend bis `MWRT` steigend/fallend |
| `tDH` | Bus-Transfer-Haltezeit für Adressen, Status und `DO` vom Strobe-Ende bis zur Freigabe von `CDSB*` und `HOLD*` (DMA-Übergabe, Zustand TS II / XS II) |
| `tPOV` | Überlappung von `PHANTOM*` mit `pDBIN` bzw. `pWR*` |
| `MWRT` | Memory Write Strobe (Speicherschreibimpuls, S-100 Pin 68, aktiv hoch) |
| `pWR*` | Processor Write Strobe (Schreibstrobe, S-100 Pin 77, aktiv tief) |
| `pDBIN` | Processor Data Bus In (Lesestrobe, S-100 Pin 78, aktiv hoch) |
| `pSYNC` | Processor Sync (Zyklusbeginn T1, S-100 Pin 76, aktiv hoch) |
| `pSTVAL*` | Status Valid Strobe (S-100 Pin 25 nach IEEE 696, aktiv tief; beim IMSAI alternativ $\Phi_1$) |
| `DO` / `DI` | Data Out (`DO0`–`DO7`, Master → Bus) / Data In (`DI0`–`DI7`, Slave → Master) |
| `CDSB*`, `ADSB*`, `SDSB*`, `DODSB*` | Control / Address / Status / Data-Out Disable (aktiv tief, DMA-Abschaltung des permanenten Masters) |
| `HOLD*` / `pHLDA` | Bus-Übernahmeanforderung (aktiv tief) / Hold Acknowledge (aktiv hoch) |
| `CP-A` | IMSAI Control Panel A (Frontpanel, Revision 4) |
| `DMA` | Direct Memory Access (Speicherdirektzugriff durch temporären Master) |
| `VCC`, `VDD`, `VGS`, `VDS` | Versorgungsspannung (`VCC`/`VDD`), Gate-Source-Spannung, Drain-Source-Spannung |
| `TA` | Umgebungstemperatur (Ambient Temperature) |
| `CL`, `RL`, `RGEN` | Lastkapazität, Lastwiderstand, Generator-Quellwiderstand im Messaufbau |
| `tpd`, `tPLH`, `tPHL` | Durchlaufverzögerung (Propagation Delay), Low→High bzw. High→Low |
| `ten`, `tPZH`, `tPZL` | 3-State-Freigabezeit (Output Enable Time) |
| `tdis`, `tPHZ`, `tPLZ` | 3-State-Abschaltzeit (Output Disable Time) |
| `td(ON)`, `tr`, `td(OFF)`, `tf` | MOSFET-Einschaltverzögerung, Anstiegszeit, Ausschaltverzögerung, Abfallzeit |
| `IBUF`, `OBUF`, `OBUFT` | FPGA-Eingangs-, Ausgangs- bzw. 3-State-Ausgangspuffer |
| `TIOPI`, `TIOOP`, `TIOTP` | Artix-7-IOB-Laufzeiten: Pad → `IBUF`, `OBUF` → Pad, 3-State-Steuerung `T` → Pad |
| `TICKOF`, `TCKSKEW`, `TBCCKO_O` | Artix-7-Takt-zu-Ausgang-Zeit (ohne MMCM/PLL), Taktbaum-Skew, `BUFG`-Verzögerung |
| `NOS` | New Old Stock (historische Original-Lagerware) |

---

## 2. Norm-Quellen: IEEE 696-1983 (S-100-Bus)

Primärquelle: **ANSI/IEEE Std 696-1983** (*IEEE Standard 696 Interface Devices*,
genehmigt 8. September 1983). Öffentlich abrufbare Scans:

- <https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf>
- <https://www.parastream.com/downloads/support3rd/IEEE%20696-1983.pdf>

Sekundäre Referenz (Entwurf 1979 bzw. Fachbuch mit Abdruck der Entwurfstabellen
4 und 5):

- Entwurf Juli 1979: <https://www.s100computers.com/General%20Images/ieee696spec.pdf>
- Buch *Interfacing to S-100 / IEEE 696 Microcomputers* (Libes & Garetz):
  <https://www.s100computers.com/Hardware%20Manuals/Interfacing-S100.PDF>

| Parameter | Bedeutung | Min (ns) | Max (ns) | Wert bei 2 MHz ($t_{\text{CY}} = 500\text{ ns}$) | Dokument, Abschnitt / Tabelle / Seite | Quellen-URL | Qualität |
|---|---|---|---|---|---|---|---|
| `tCY` | Taktperiode $\phi$ (`PHI`) | 166 | 2000 | 500 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tSY` | `pSYNC` High-Impulsbreite | $0{,}7\,t_{\text{CY}}$ | — | min 350 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tAST` | Adressen stabil vor `pSTVAL*` tief während `pSYNC` hoch | 70 | — | min 70 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36; Fig. 12/13, S. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tAφ` | Adressen stabil vor $\phi$ steigend während `pSYNC` hoch | 80 | — | min 80 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tSST` | Status stabil vor `pSTVAL*` tief während `pSYNC` hoch | 40 | — | min 40 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tSTφ` (Status) | Status stabil vor $\phi$ steigend während `pSYNC` hoch | 50 | — | min 50 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tSTDB` | `pSTVAL*` tief bis `pDBIN` hoch | 20 | — | min 20 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36; Fig. 12, S. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tSTWR` | `pSTVAL*` tief bis `pWR*` tief | 30 | — | min 30 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36; Fig. 13, S. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDBAS` | Haltezeit Adressen und Status nach `pDBIN` tief | 50 | — | min 50 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 (Zeile *HOLD TIME FOR ADDRESSES AND STATUS AFTER pDBIN LOW*); Abschn. 2.7.2, S. 26; Fig. 12, S. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDBZ` (aktiv) | `pDBIN` hoch bis Slave-`DI`-Treiber aktiv | 10 | 70 | 10–70 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDBZ` (Hi-Z) | `pDBIN` tief bis Slave-`DI`-Treiber hochohmig | — | 70 | max 70 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDWR` | Setup-Zeit `DO` gültig vor `pWR*` tief | $0{,}1\,t_{\text{CY}}$ | — | min 50 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tWR` | `pWR*` Low-Impulsbreite | $0{,}9\,t_{\text{CY}}$ | — | min 450 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tWRASD` | Haltezeit Adressen, Status und `DO` nach `pWR*` hoch (jeder Schreibzyklus) | $0{,}2\,t_{\text{CY}}$ | — | **min 100 ns** | ANSI/IEEE Std 696-1983, Table 8, S. 36; Abschn. 2.7.5.2, S. 26; Fig. 13, S. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tWRMR` | Verzögerung `pWR*` tief → `MWRT` hoch und `pWR*` hoch → `MWRT` tief | — | 30 | max 30 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36; Abschn. 2.7.5.3, S. 26 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tPOV` | Überlappung `PHANTOM*` mit `pDBIN` bzw. `pWR*` | 30 | — | min 30 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36; Fig. 15, S. 37 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDH` | Haltezeit Adressen, Status und `DO` vom Strobe-Ende bis `CDSB*` steigend (nur Busübergabe) | $0{,}2\,t_{\text{CY}}$ | — | **min 100 ns** | ANSI/IEEE Std 696-1983, Table 9, S. 36; Abschn. 2.8.2.4.4, S. 28 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tOV` | Überlappung beider Master auf Steuerleitungen (Übergabe) | $0{,}4\,t_{\text{CY}}$ | — | min 200 ns (Entwurf 1979: $0{,}5\,t_{\text{CY}} = 250\text{ ns}$) | ANSI/IEEE Std 696-1983, Table 9, S. 37 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tSET` | `pHLDA` bis `ADSB*`/`SDSB*`/`DODSB*` tief | 0 | — | min 0 ns (Entwurf 1979: 30 ns) | ANSI/IEEE Std 696-1983, Table 9, S. 37 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| Status-Hold auf `DO` vor `pSYNC` fallend | In IEEE 696-1983 **nicht definiert** | — | — | Annahme `0 ns` in `tb_s100_system.vhdl` | IEEE 696 nutzt getrennte Statusleitungen (`tSST = 40 ns` vor `pSTVAL*`); `DO`-Multiplexing ist 8080/IMSAI-spezifisch | — | Annahme |

### Monitor-Grenzen im Testbench (`sim/tb/tb_s100_system.vhdl`): alt und neu

Alle Konstanten mit Normbezug heißen jetzt wie der Eintrag in Table 8
(`T_IEEE_TAST`, `T_IEEE_TSTDB`, `T_IEEE_TAPHI`, `T_IEEE_TWRASD`, `T_IEEE_TWR`).

| Prüfung | Alte Grenze | Neue Grenze (Konstante) | Normeintrag | Zuordnung / Bemerkung | Gating |
|---|---|---|---|---|---|
| Adresse stabil vor `pSYNC` fallend (Master und DMA) | **200 ns** (Herkunft undokumentiert) | **80 ns** (`T_IEEE_TAPHI`), gemessen vor der steigenden Flanke von $\phi$, die T1 beendet (neuer Monitor `aphi_mon`) | `tAφ` min 80 ns | `pSYNC` fällt im Entwurf zusammen mit dieser $\phi$-Flanke; `tAφ` ist die einzige Norm-Größe für die Adressstabilität am Ende von T1. Die 200 ns waren **strenger als die Norm** und sind entfallen; der gemessene Wert (min. 489,6 ns vor `pSYNC` fallend) bleibt als Telemetrie `min_addr_setup_before_psync_fall` sichtbar, `min_aphi` (410 ns) ist der Normwert | ja |
| Adresse stabil vor `pSTVAL*` tief (nur Master) | 70 ns (`T_AST`, vom Vorgänger ergänzt) | 70 ns (`T_IEEE_TAST`), unverändert | `tAST` min 70 ns | nur umbenannt | ja |
| `pSTVAL*` tief bis `pDBIN` hoch (nur Master) | 20 ns (`T_STDB`) | 20 ns (`T_IEEE_TSTDB`), unverändert | `tSTDB` min 20 ns | nur umbenannt | ja |
| Adresse stabil vor `pSYNC` **steigend** (nur DMA, Client) | **80 ns** (Herkunft undokumentiert) | 80 ns, unverändert, aber als **Projektgrenze** `T_DMA_ADDR_BEFORE_PSYNC` benannt | **kein Eintrag**: `tAφ` (ebenfalls 80 ns) bezieht sich auf $\phi$ und auf das Ende von T1, nicht auf die steigende Flanke von `pSYNC` | Die Übereinstimmung der Zahl 80 ist Zufall; die Prüfung wurde nicht abgeschwächt und nicht entfernt. Der Client treibt kein `pSTVAL*`, daher gibt es für DMA keine `tAST`-Prüfung | ja |
| Adresse und Status nach `pDBIN` fallend (jeder Lesezyklus) | nicht geprüft (Master: 0 ns bei Folgezyklus ohne Pause oder Busübergabe) | 50 ns (`T_IEEE_TDBAS`), `A[15:0]` und alle acht Statusleitungen, **jeder** Lesezyklus (Speicher, M1, Eingabe, Interrupt-Acknowledge; Master und DMA), neuer Monitor `rd_hold_mon`; das Loslassen einer Leitung zählt als Änderung | `tDBAS` min 50 ns | siehe Abschnitt 3a; Master jetzt min. 70 ns (`RD_HOLD_NS`), DMA-Lesen des Clients min. 150 ns (Messfenster) | **ja** (immer) |
| Adresse/Status/`DO` nach `pWR*` steigend | 100 ns (`T_MEM_HOLD_IEEE`, nur `A` und `DO`, nur Speicherschreiben, nur mit `--strict`) | 100 ns (`T_IEEE_TWRASD`), `A[15:0]`, **alle acht Statusleitungen** und `DO`, **jeder** Schreibzyklus (Speicher, I/O, DMA), neuer Monitor `wr_hold_mon` | `tWRASD` min 0,2 tCY = 100 ns | Der alte Monitor sah I/O-Schreibzyklen nicht (kein `MWRT`); 39 statt 15 Zyklen im Referenzlauf | **ja** (immer) |
| Breite von `pWR*` tief | nicht geprüft | 450 ns (`T_IEEE_TWR`), Monitor `pwr_width_mon`, alle Schreibzyklen (Master und DMA) | `tWR` min 0,9 tCY = 450 ns | Master-Schreiben jetzt 640 ns, siehe Abschnitt 5.4 (war bis zum Commit `fix(master): assert IEEE 696 tWR ...` ein Befund mit 390 ns) | **ja** (immer; `STRICT_TWR` und der Befundlauf sind entfallen) |
| `DO` stabil vor `pWR*` fallend | nicht geprüft | 50 ns (`T_IEEE_TDWR`) und `pSYNC` tief beim Fallen von `pWR*` (`DO` trägt vorher das Statuswort), Monitor `wr_setup_mon`, alle Schreibzyklen | `tDWR` min 0,1 tCY = 50 ns | neu; gemessen min. 239,6 ns (Master), 488,6 ns (DMA) | **ja** |
| `pSTVAL*` tief bis `pWR*` tief (nur Master) | nicht geprüft | 30 ns (`T_IEEE_TSTWR`), Monitor `wr_setup_mon` | `tSTWR` min 30 ns | neu; gemessen min. 510 ns | **ja** |
| Genau ein Fallen von `pWR*` je Buszyklus; Start 250 ns nach `pSYNC` fallend; `pWR*` beim ersten Wait-State-Takt schon tief und nicht hoch, solange `PWAIT` hoch ist | nicht geprüft | Monitor `wr_setup_mon` (zweite fallende Flanke vor dem nächsten `pSYNC` steigend = Fehler; Start außerhalb 250 ns ± 40 ns = Fehler; `pWR*` hoch bei `PWAIT` steigend oder `pWR*` steigend bei `PWAIT` hoch = Fehler) | Abschn. 2.7.3 / 2.7.5.2, S. 26: Strobes bleiben in Wait States wahr und stabil | neu (Wait-State-Fall in Szenario 4d, auch 4a) | **ja** |

Unverändert und **ohne** Normeintrag (Projektannahmen): `T_MEM_HOLD = 10 ns`
(Adresse/Daten nach `MWRT` fallend, Speicherplatinen mit Hinterkanten-Latch),
`T_STATUS_HOLD_MIN = 0 ns` (Status-Hold vor `pSYNC` fallend, in IEEE 696 nicht
definiert), `T_TURN_MIN = 40 ns` (Umschaltpause `F_D`, Datenblatt-Schätzung) und
`T_HOLD_ACK_MAX`. Die DI-Grenzen von 70 ns sind dagegen `tDBZ` aus Table 8.

---

## 3. Auslegung von `tDH` vs. `tWRASD` und Status von `--strict`

### Normlage (Primärquelle ANSI/IEEE Std 696-1983)

Die bisherige Unklarheit entstand, weil in `s100-bus-client/docs/port-plan.md`
Abschnitt 8.1 nur `tDH` aus Tabelle 9 zitiert wurde, nicht aber `tWRASD` aus
Tabelle 8. Die Primärnorm trennt beide Größen eindeutig:

1. **`tDH` gilt ausschließlich für die Busübergabe (DMA-Rückgabe, TS II / XS II):**
   > *"2.8.2.4.4 **tDH**. Hold time for data, addresses, and status from the end
   > of the read or write strobes to the release of **CDSB*** and **HOLD***."*
   > — ANSI/IEEE Std 696-1983, Abschn. 2.8.2.4.4 (S. 28) und Table 9 (S. 37):
   > `tDH = 0.2 tCY` min (100 ns bei 2 MHz).

2. **`tWRASD` gilt für jeden einzelnen Schreibzyklus (permanent wie temporär):**
   > *"Data out on the data bus shall be guaranteed valid for a specified period
   > both before and after the activation of the write strobe. Hence, either the
   > leading or the trailing edge of the write strobe may be used to strobe data
   > into the addressed slave. Address and status information must be held valid
   > for a specified period of time from the trailing edge of the write strobe."*
   > — ANSI/IEEE Std 696-1983, Abschn. 2.7.5.2 (S. 26), Fig. 13 (S. 35) und
   > Table 8 (S. 36): `tWRASD | HOLD TIME ADDRESSES, STATUS, AND DO FROM pWR* HIGH | MIN: 0.2 tCY` (**100 ns** bei 2 MHz).

**Ergebnis:** Die 100-ns-Haltezeit nach steigender Flanke von `pWR*` ist durch die
Primärnorm IEEE 696-1983 **eindeutig für jeden Schreibzyklus** vorgeschrieben —
allerdings unter dem Namen **`tWRASD`** (Table 8), nicht `tDH` (Table 9).

### Stand: `tWRASD` ist gating, `--strict` gilt nur noch für Befunde

Seit dem Commit `fix(master): extend write hold to 110 ns` setzt
`s100-bus-master-fpga/s100_master.vhdl` `HOLD_NS = 110`. Damit ist die
100-ns-Haltezeit `tWRASD` in **jedem** Schreibzyklus erfüllt (gemessen: Master min.
110 ns, DMA-Schreiben des Clients min. 129,7 ns, in allen 58 gating-Läufen) und der
Monitor `wr_hold_mon` gated immer, nicht erst mit `--strict`.

`--strict` schaltet jetzt nur noch die ausdrücklich als **Befund** geführten Läufe
scharf (`HOLD_WC`, `CPA_MODE=CORNER`/`CORNER_LS`); `tWR` ist seit der Verlegung des
`pWR*`-Starts in die zweite Hälfte von T2 kein Befund mehr (Abschnitt 5.4).
Der Status-Hold-Befund (`HOLD_WC`: Status ändert sich bis zu 10,4 ns vor `pSYNC`
fallend) bleibt nicht gating, bis eine Status-Hold-Spezifikation dokumentiert ist;
IEEE 696 definiert keine, siehe Tabelle in Abschnitt 2.

### Wahl von `HOLD_NS`: 110 ns statt 100 ns

- Takt des Masters: 100 MHz, also 10 ns je `clk`-Zyklus. Der Hold ist auf ganze
  Zyklen quantisiert (`HOLD_CLKS = HOLD_NS / 10`), 100 ns wären exakt 10 Zyklen ohne
  Rundungsreserve.
- Das Modell zeigt auf dem Bus für Strobe (`pWR*`) und Adresse/Daten/Status in den
  gating-Ecken `TYP`, `MIN`, `MAX`, `SETUP_WC` keinen Versatz (gemessener Hold
  = `HOLD_NS`); in der pessimistischen Ecke `HOLD_WC` (Strobe-Pfad max, Datenpfad
  min, unabhängige Bausteine) schrumpft er um 10,4 ns.
- 110 ns = 100 ns + **ein** Takt Reserve: besteht alle gating-Ecken, liegt in
  `HOLD_WC` aber bei **99,6 ns (0,4 ns unter `tWRASD`)**. Diese Ecke bleibt ein
  nicht-gating Befund. 120 ns (12 Takte) würden in `HOLD_WC` 109,6 ns ergeben; seit
  `pWR*` in T2 beginnt (Abschnitt 5.4), kostet ein längerer Hold keine Norm-Breite mehr
  (jede 10 ns weniger Breite bleiben innerhalb der 190 ns Reserve zu `tWR`).

### Zyklusbudget des Schreibzyklus (2 MHz, $t_{\text{CY}} = 500\text{ ns}$, ohne Wait States)

Vorher/nachher am FPGA-Ausgang (ohne Platinenverzögerung); nur die `pWR*`-Zeile und
die davon abhängige Vorderflanke von `MWRT` ändern sich:

| Zeit (ns) | T-Zustand | Ereignis | vorher | nachher |
|---|---|---|---|---|
| 0 | T1 beginnt | $\phi$ steigt | | |
| 10 | T1 | `pSYNC` hoch, Adresse und Status gültig (ein `clk` nach $\phi$) | | |
| 250 | T1 | $\phi$ fällt, `pSTVAL*` tief (`tAST` = 240 ns, Norm 70) | | |
| 500 | T2 beginnt | $\phi$ steigt | | |
| 510 | T2 | `pSYNC` tief, `DO` wechselt vom Statuswort auf das Schreibdatum | `tDWR`-Bezug | `tDWR`-Bezug |
| 750 | T2 | $\phi$ fällt, `RDY`/`XRDY` werden abgetastet | | |
| **760** | T2 | **`pWR*` tief** (zweite Hälfte von T2; `DO` seit 250 ns stabil, `tDWR` min 50) | 1010 (T3) | **760 (T2)** |
| ≈ 796 (typ.), ≤ 831 (max) | T2 | `MWRT` hoch (CP-A, steigende Flanke 36 / 71 ns) | ≈ 1046 … 1081 | ≈ 796 … 831 |
| 1000 | T3 beginnt | $\phi$ steigt | | |
| **1400** | T3 | **`pWR*` hoch** (`HOLD_NS` = 110 ns vor Zyklusende) | 1400 | 1400 |
| 1412 … 1465 | T3 | `MWRT` tief, CP-A-Kette 12 … 65 ns nach `pWR*` hoch (7400-Variante) | gleich | gleich |
| 1500 | nächste T1 | $\phi$ steigt; `pHLDA` steigt hier, wenn `HOLD*` ansteht | | |
| **1510** | nächste T1 | Adresse, Status und `DO` wechseln (Hold nach `pWR*` hoch = **110 ns**), `pSYNC` hoch | | |

Breite von `pWR*` tief (ohne Wait State): vorher 390 ns (1010 … 1400), **nachher 640 ns** (760 … 1400).
Wait States ändern den Start nicht (Stand nach der Angleichung an das Original, Abschnitt 5.4):
Mit einem Wait State (T1, T2, TW, T3) fällt `pWR*` ebenfalls bei 760 ns, bleibt durch das
TW tief, steigt bei 1900 ns (`HOLD_NS` vor Zyklusende), das nächste T1 beginnt bei
2000 ns; die Breite ist 1140 ns (Szenario 4d). Vor der Angleichung fiel `pWR*` erst
bei 1260 ns (nach `RDY` hoch) und war nur 640 ns breit.

Die Zykluslänge ändert sich nicht (T1, T2, [TW], T3 zu je 500 ns). Die simulierte
Gesamtzeit der Szenarien stieg von 159,075 µs auf 163,575 µs nur, weil Szenario 4d
(Schreiben mit einem Wait State) neu ist. Es gibt keinen Watchdog im Master; der
Watchdog des Testbenches (500 µs) bleibt unberührt. Die Datenbus-Umschaltpause von
50 ns (`D_GAP_CLKS = 5` in `main.vhdl`, `min_fd_turnaround`) liegt im Lesezyklus
und ist vom Schreib-Hold unabhängig (unverändert 50 ns). Bei der DMA-Übergabe steigt
`pHLDA` mit der $\phi$-Flanke, die T3 beendet; die Treiber werden dann 110 ns nach
`pWR*` hoch freigegeben (≥ `tDH` = 100 ns).

### 3a. `tDBAS`: Haltezeit nach dem Lesestrobe `pDBIN` (Stand: gating, Master behoben)

**Definition (Primärquelle ANSI/IEEE Std 696-1983, IEEE = Institute of Electrical and
Electronics Engineers; FPGA = Field-Programmable Gate Array):**
Table 8, gedruckte Seite 36 (PDF-Seite 34), Eintrag `tDBAS`:
*"HOLD TIME FOR ADDRESSES AND STATUS AFTER pDBIN LOW"*, **min 50 ns, kein Maximum**.
Bezugsflanke ist die **fallende Flanke von `pDBIN`** (Ende des Lesestrobes), nicht
`pSTVAL*` und nicht `pSYNC`. Abschn. 2.7.2 (gedruckte S. 26): Adresse und Status bleiben
stabil *"until a specified period after the trailing edge of the data strobe (`pDBIN` in
the read case, `pWR*` in the write case)"*; Fig. 12 (S. 35) zeigt `A0`–`A23` und `STATUS`
bis `tDBAS` nach `pDBIN` fallend gültig. Folgerungen:

- gilt für **alle vier Lesezyklusarten** (Op-Code-Fetch M1, Speicherlesen, Eingabe,
  Interrupt-Acknowledge; Abschn. 2.7.4.1, S. 26) und für jeden Master (permanent oder
  temporär/DMA = Direct Memory Access);
- gilt **nur für Adresse und Status**, nicht für `DO` (im Lesezyklus liest der Master
  `DI`);
- im **Schreibzyklus** gilt stattdessen `tWRASD` (100 ns nach `pWR*` steigend, Abschnitt 3);
- Busübergabe: Table 9 `tDH` (S. 37, Abschn. 2.8.2.4.4) betrifft den temporären Master
  (Strobe-Ende bis `CDSB*` steigend). Für den permanenten Master, der den Bus abgibt,
  nennt die Norm nur `tSET` (`pHLDA` bis `ADSB*`/`SDSB*`/`DODSB*` tief, min 0 ns). Die
  Norm sagt nicht ausdrücklich, dass `tDBAS` bei der Übergabe weiter gilt. **Auslegung
  (keine Normaussage):** Adresse und Status sollen auch dann 50 ns nach `pDBIN` fallend
  anliegen; der Monitor zählt das Loslassen (Hi-Z bzw. Pull-up) als Änderung.

**Vorher (Master, `s100_master.vhdl` vor dem Fix):** `pDBIN` fiel mit der steigenden
$\phi$-Flanke, die T3 beendet (Zeit 1510 ns nach T1-Beginn). Folgte ein Zyklus ohne Pause
(T3 direkt in T1) oder eine Busübergabe (`pHLDA`), wechselte die Adresse bzw. wurde
losgelassen im **selben Takt**: **Hold 0 ns** (Simulation BEHAV, STRUCT, TIMING TYP; der
Monitor fand es in Szenario 6a). Ohne Folgezyklus blieb die Adresse bis zum nächsten T1
stehen (gemessen mindestens im 150-ns-Messfenster).

**Nachher:** `pDBIN` endet `RD_HOLD_NS` = 70 ns vor dem Wechsel der Adresse:

| Zeit (ns nach T1-Beginn) | Ereignis | vorher | nachher |
|---|---|---|---|
| 10 | T1: `pSYNC` hoch, Adresse und Status gültig | | |
| 510 | T2: `pSYNC` tief, `pDBIN` hoch | | |
| 1250 | T3: $\phi$ fällt, `DI` wird abgetastet | | |
| **1440** (vorher 1510) | T3: **`pDBIN` tief** | 1510 | **1440** |
| 1500 | nächste T1: $\phi$ steigt | | |
| 1510 | Adresse und Status wechseln oder werden freigegeben (Busübergabe) | Hold **0 ns** | Hold **70 ns** |

- `pDBIN` ist jetzt 930 ns statt 1000 ns breit (Norm `tDB` min 0,9 tCY = 450 ns); die
  Daten werden bereits bei 1250 ns abgetastet, 190 ns vor dem Strobe-Ende.
- Die Zykluslänge (1500 ns), `pWR*` (ohne Wait State Start 760 ns, Ende 1400 ns, Breite
  640 ns; mit Wait States unverändert gegenüber dem Stand davor), `HOLD_NS` = 110 ns
  und die CP-A-Reserven am steigenden `pWR*` sind **unverändert**.
- `RD_HOLD_NS` = 70 ns statt 60 ns: In der Ecke `HOLD_WC` (Strobepfad 10,4 ns später als die
  Adress-/Statusleitungen, nicht gating) ergeben sich 59,6 ns; 60 ns hätten dort 49,6 ns
  und damit 0,4 ns unter `tDBAS` ergeben (wie bei `tWRASD` mit 99,6 ns, Abschnitt 3).
- Gemessen (Monitor `rd_hold_mon`, alle gating-Läufe): Master min. 70 ns (`HOLD_WC`:
  59,6 ns), DMA-Lesen des Clients min. 150 ns (Messfenster, kein Wechsel
  im Fenster). Das Standalone-Testbench `s100-bus-master-fpga/tb_s100_master.vhdl` prüft
  dasselbe an den Master-Ausgängen (Lesen ohne Pause mit wechselnder Adresse, Lesen mit
  anschließender Busübergabe).

**Die „etwa 10 ns“ aus dem PHANTOM\*-Bericht** (`s100-bus-client-fpga/docs/sio2-personality.md`)
waren nicht der Adress-Hold: Die Messgröße `min_edge_after_strobe` in `tb_s100_sio2.vhdl`
(Szenario P) ist der Abstand zwischen Strobe-Ende und der **nächsten Flanke von
`PHANTOM*`** (10 ns in BEHAV und STRUCT, 26 ns in TIMING TYP). Sie ergibt sich, weil der
Master die Adresse beim Strobe-Ende selbst wechselte (Hold 0 ns) und die einzige
Registerstufe des Clients `PHANTOM*` 10 ns später umschaltet. Nach dem Fix gibt es in
keinem Lauf mehr eine `PHANTOM*`-Flanke innerhalb von `tPOV` = 30 ns nach dem Strobe-Ende.
Das Strobe-Halten in `personality_bootrom.vhdl` bleibt auf Anweisung bestehen, bis am
Aufbau gemessen ist.

---

## 4. Bauteil-Quellentabelle (Master-, Client- und CP-A-Platine)

### 4.1 Pegelwandler und Gatter (`sim/models/s100_timing_pkg.vhdl`)

| Bauteil | Parameter | Min (ns) | Typ (ns) | Max (ns) | Bedingungen | Dokument, Abschnitt / Tabelle / Seite | Quellen-URL | Qualität |
|---|---|---|---|---|---|---|---|---|
| **SN74LVC245A** (TI) | `tpd` (A↔B) | **1,5** | **3,8** | **6,3** (25 °C: 6,1) | $V_{\text{CC}} = 3{,}3\text{ V} \pm 0{,}3\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$ (Typ 25 °C), $C_L = 50\text{ pF}$, $R_L = 500\,\Omega$ | TI SCAS218X (Rev. X, Jan 2015), Switching Characteristics, S. 7 | [sn74lvc245a.pdf](https://www.ti.com/lit/ds/symlink/sn74lvc245a.pdf) | Primär (Datenblatt) |
| **SN74LVC245A** (TI) | `ten` (`OE*`→A/B) | **1,5** | **4,4** | **8,5** (25 °C: 8,3) | wie oben | TI SCAS218X, S. 7 | [sn74lvc245a.pdf](https://www.ti.com/lit/ds/symlink/sn74lvc245a.pdf) | Primär (Datenblatt) |
| **SN74LVC245A** (TI) | `tdis` (`OE*`→A/B) | **1,7** | **4,1** | **7,5** (25 °C: 7,3) | wie oben | TI SCAS218X, S. 7 | [sn74lvc245a.pdf](https://www.ti.com/lit/ds/symlink/sn74lvc245a.pdf) | Primär (Datenblatt) |
| **SN74ACT245** (TI) / **74ACT245** (onsemi) | `tPLH` / `tPHL` | **1,5** / **1,0** | **4,0** / **4,0** | **8,0** / **9,0** | $V_{\text{CC}} = 5{,}0\text{ V} \pm 0{,}5\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$ (Typ 25 °C), $C_L = 50\text{ pF}$ (TI und onsemi identisch) | TI SCAS452H (Rev. H, Apr 2024), Abschn. 5.6, S. 6; onsemi 74ACT245/D (Rev. 0, Mär 2024), AC Char. ACT, S. 5 | [sn74act245.pdf](https://www.ti.com/lit/ds/symlink/sn74act245.pdf), [74act245-d.pdf](https://www.onsemi.com/download/data-sheet/pdf/74act245-d.pdf) | Primär (Datenblatt) |
| **SN74ACT245** / **74ACT245** | `tPZH` / `tPZL` | **1,5** / **1,5** | **5,0** / **5,5** | **11,0** / **12,0** | wie oben (Hüllkurve im Modell: 1,5 / 5,5 / 12,0 ns) | TI SCAS452H, S. 6; onsemi 74ACT245/D, S. 5 | [sn74act245.pdf](https://www.ti.com/lit/ds/symlink/sn74act245.pdf), [74act245-d.pdf](https://www.onsemi.com/download/data-sheet/pdf/74act245-d.pdf) | Primär (Datenblatt) |
| **SN74ACT245** / **74ACT245** | `tPHZ` / `tPLZ` | **1,0** / **1,5** | **5,5** / **5,0** | **11,0** / **11,0** | wie oben (Hüllkurve im Modell: 1,0 / 5,5 / 11,0 ns) | TI SCAS452H, S. 6; onsemi 74ACT245/D, S. 5 | [sn74act245.pdf](https://www.ti.com/lit/ds/symlink/sn74act245.pdf), [74act245-d.pdf](https://www.onsemi.com/download/data-sheet/pdf/74act245-d.pdf) | Primär (Datenblatt) |
| **SN74HCT32** (TI) | `tpd` (A/B → Y) | — *(nicht spez.)* | **15** (5,5 V: 13) | **30** (25 °C: 24; 5,5 V: 27 / 22) | $V_{\text{CC}} = 4{,}5\text{ V}$ (bzw. 5,5 V), $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | TI SCLS064G (Rev. G, Okt 2022), Abschn. 5.5, S. 6 | [sn74hct32.pdf](https://www.ti.com/lit/ds/symlink/sn74hct32.pdf) | Primär (Datenblatt; Min = Platzhalter 1 ns) |
| **74HCT32** (Nexperia) | `tpd` (nA/nB → nY) | — *(nicht spez.)* | **11** (5 V / 15 pF: 9) | **30** (25 °C: 24; 125 °C: 36) | $V_{\text{CC}} = 4{,}5\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ (5 V nur für 15 pF Typ) | Nexperia 74HC_HCT32 (Rev. 10, Apr 2025), Table 7, S. 7 | [74HC_HCT32.pdf](https://assets.nexperia.com/documents/data-sheet/74HC_HCT32.pdf) | Primär (Datenblatt; Min = Platzhalter 1 ns) |
| **SN74HCT04** (TI) | `tpd` (A → Y) | — *(nicht spez.)* | **14** (5,5 V: 13) | **25** (25 °C: 20; 5,5 V: 23 / 18) | $V_{\text{CC}} = 4{,}5\text{ V}$ (bzw. 5,5 V), $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | TI SCLS042F (Rev. F, Okt 2022), Abschn. 5.5, S. 6 | [sn74hct04.pdf](https://www.ti.com/lit/ds/symlink/sn74hct04.pdf) | Primär (Datenblatt; Min = Platzhalter 1 ns) |
| **74HCT04** (Nexperia) | `tpd` (nA → nY) | — *(nicht spez.)* | **10** (5 V / 15 pF: 8) | **24** (25 °C: 19; 125 °C: 29) | $V_{\text{CC}} = 4{,}5\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | Nexperia 74HC_HCT04 (Rev. 10, Feb 2024), Table 7, S. 7 | [74HC_HCT04.pdf](https://assets.nexperia.com/documents/data-sheet/74HC_HCT04.pdf) | Primär (Datenblatt; Min = Platzhalter 1 ns) |
| **SN74HCT02** (TI) | `tpd` (A/B → Y) | — *(nicht spez.)* | **11** (5,5 V: 10) | **25** (25 °C: 20; 5,5 V: 22 / 18) | $V_{\text{CC}} = 4{,}5\text{ V}$ (bzw. 5,5 V), $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | TI SCLS065G (Rev. G, Okt 2022), Abschn. 5.5, S. 6 | [sn74hct02.pdf](https://www.ti.com/lit/ds/symlink/sn74hct02.pdf) | Primär (Datenblatt; Min = Platzhalter 1 ns) |
| **74HCT02** (Nexperia) | `tpd` (nA/nB → nY) | — *(nicht spez.)* | **11** (5 V / 15 pF: 9) | **24** (25 °C: 19; 125 °C: 29) | $V_{\text{CC}} = 4{,}5\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | Nexperia 74HC_HCT02 (Rev. 9, Feb 2024), Table 7, S. 6 | [74HC_HCT02.pdf](https://assets.nexperia.com/documents/data-sheet/74HC_HCT02.pdf) | Primär (Datenblatt; Min = Platzhalter 1 ns) |
| **TN0702N3-G** (Microchip / Supertex) | `td(ON)` / `tr` | — | — | **20** / **20** | $T_A = 25\,^\circ\text{C}$, $V_{\text{DD}} = 20\text{ V}$, $I_D = 0{,}5\text{ A}$, $R_{\text{GEN}} = 25\,\Omega$ (Stichprobe) | Microchip DS20005941A (Rev. A, Sep 2020), Abschn. 1.0 AC Char. & Fig. 4-1, S. 4 & 8 | [TN0702-20005941A.pdf](https://ww1.microchip.com/downloads/en/DeviceDoc/TN0702-N-Channel-Enhancement-Mode-Vertical-DMOS-FET-Data-Sheet-20005941A.pdf) | Primär (Datenblatt; Min/Typ nicht spez., im Modell Platzhalter) |
| **TN0702N3-G** (Microchip) | `td(OFF)` / `tf` | — | — | **30** / **20** | wie oben (`t(OFF) = td(OFF) + tf` bis **50 ns**); zusätzlich $C_{\text{ISS}} = 130/200\text{ pF}$, $C_{\text{OSS}} = 70/125\text{ pF}$, $C_{\text{RSS}} = 30/60\text{ pF}$, $R_{\text{DS(ON)}} \le 2{,}5\,\Omega$ bei $V_{\text{GS}} = 3\text{ V}$ | Microchip DS20005941A, Abschn. 1.0, S. 3–4 | [TN0702-20005941A.pdf](https://ww1.microchip.com/downloads/en/DeviceDoc/TN0702-N-Channel-Enhancement-Mode-Vertical-DMOS-FET-Data-Sheet-20005941A.pdf) | Primär (Datenblatt; in realer Pass-FET-Schaltung zusätzlich RC-Anstieg über 270-$\Omega$-Busabschluss bzw. 10-k$\Omega$-Pull-up) |

### 4.2 CP-A-Frontpanel-Bauteile (IMSAI CP-A Rev 4 / Parastream CP-A-R)

| Bauteil | Rolle in CP-A (`imsai_cp-a.kicad_sch`) | Parameter | Min (ns) | Typ (ns) | Max (ns) | Bedingungen | Dokument, Abschnitt / Seite | Quellen-URL | Qualität |
|---|---|---|---|---|---|---|---|---|---|
| **SN7400N** (TI) | `U25` (Original CP-A Rev 4 & Repo-Schaltplan; 3 Stufen `U25A/B/C`) | `tPLH` / `tPHL` | — *(nicht spez.)* | **11** / **7** | **22** / **15** | $V_{\text{CC}} = 5\text{ V}$, $T_A = 25\,^\circ\text{C}$, $R_L = 400\,\Omega$, $C_L = 15\text{ pF}$ | TI SDLS025D (Rev. D, Mai 2017), Abschn. 6.8, S. 8 | [sn7400.pdf](https://www.ti.com/lit/ds/symlink/sn7400.pdf) | Primär (Datenblatt; Min = Annahme) |
| **SN74LS00N** (TI) | `U25` bei Parastream ECO 24-0001 (Ersatz für 7400) | `tPLH` / `tPHL` | — *(nicht spez.)* | **9** / **10** | **15** / **15** | $V_{\text{CC}} = 5\text{ V}$, $T_A = 25\,^\circ\text{C}$, $R_L = 2\text{ k}\Omega$, $C_L = 15\text{ pF}$ | TI SDLS025D (Rev. D, Mai 2017), Abschn. 6.9, S. 8 | [sn74ls00.pdf](https://www.ti.com/lit/ds/symlink/sn74ls00.pdf) | Primär (Datenblatt; Min = Annahme) |
| **N8T97B / N8T97N** (Signetics / Philips) | `U24` (`MWRT`-Treiber Pin 4→5, `OEa` = GND; Original & Parastream NOS) | `tPLH` (`toff`) / `tPHL` (`ton`) | **3** / **3** | **7** / **9** | **12** / **13** | $V_{\text{CC}} = 5{,}0\text{ V}$, $T_A = 25\,^\circ\text{C}$, $C_L = 50\text{ pF}$, $R_L = 200\,\Omega / 1\text{ k}\Omega$ | Signetics 1977 *Bipolar Microprocessor Data Book*, S. 96–98; Philips 1984 *IC09N TTL Logic Series*, S. 5-51 | [1977_Bipolar_Microprocessor.pdf](https://bitsavers.org/components/signetics/_dataBooks/1977_Bipolar_Microprocessor.pdf), [1984_IC09N_Philips_TTL_Logic_Series.pdf](http://bitsavers.computerhistory.org/components/philips/_dataBooks/1984_IC09N_Philips_TTL_Logic_Series.pdf) | Primär (Datenblatt) |
| **SN74LS04N** (TI) | `U15` (`sOUT`-Inverter, nicht im kritischen `pWR*`-Pfad) | `tPLH` / `tPHL` | — | **9** / **10** | **15** / **15** | $V_{\text{CC}} = 5\text{ V}$, $T_A = 25\,^\circ\text{C}$, $R_L = 2\text{ k}\Omega$, $C_L = 15\text{ pF}$ | TI SDLS029C (Rev. C, Jan 2004), S. 6 | [sn74ls04.pdf](https://www.ti.com/lit/ds/symlink/sn74ls04.pdf) | Primär (Datenblatt) |
| **SN74LS367AN** (onsemi) | Vergleichswert (in `port-plan.md` 8.4 genannt, im Schaltplan/Parastream jedoch `8T97`) | `tPLH` / `tPHL` | — | **10** / **9** | **16** / **22** | $V_{\text{CC}} = 5{,}0\text{ V}$, $T_A = 25\,^\circ\text{C}$, $C_L = 45\text{ pF}$, $R_L = 667\,\Omega$ | onsemi SN74LS365A/D (Rev. 8, Jul 2006), AC Char., S. 4 | [SN74LS367AN (Octopart)](https://datasheet.octopart.com/SN74LS367AN-ON-Semiconductor-datasheet-11776308.pdf) | Primär (Datenblatt, nur Vergleich) |
| **IMSAI CP-A Rev 4** / **Parastream CP-A-R** | Bestückungsnachweis `U15`/`U24`/`U25` | — | — | — | — | Original-BOM: `U25 = SN7400N`, `U24 = N8T97B`, `U15 = SN74LS04N`; ECO 24-0001 erlaubt `U25 = 74LS00` | IMSAI CP-A Reference Manual S. 4-16/4-17; Parastream ECO 24-0001 (29.08.2024); Repo `imsai_cp-a/imsai_cp-a.kicad_sch` | [IMSAI CP-A Manual](https://www.parastream.com/downloads/support3rd/IMSAI%20CP-A%20Reference%20Manual.pdf), [ECO 24-0001](https://www.parastream.com/imsai/library/eco/pdf/ECO%2024-0001.pdf), [Parastream CP-A-R](https://www.parastream.com/imsai/boards/cp-a-r.aspx) | Sekundär (Handbuch/ECO) + Repo-Netzliste |

### 4.3 FPGA `XC7A15T-1CSG324C` auf Trenz `TE0725-04-21C-1-A` (`sim/models/fpga_pad_delays_pkg.vhdl`)

Bauteil und Speed Grade sind im Repository eindeutig belegt (`README.md`,
`s100-bus-client/docs/port-plan.md` Abschn. 2, beide XDC-Dateien,
`vivado/README.md`) und stimmen mit der Trenz-Produktseite überein:
**`XC7A15T-1CSG324C`** (Artix-7, Speed Grade **`-1`**, Commercial `0..85 °C`,
$V_{\text{CCINT}} = 1{,}0\text{ V}$, Bänke 34/35 auf `3,3 V` / `LVCMOS33`).

**Wichtig:** DS181 gibt für Artix-7 ausschließlich **Worst-Case-Maximalwerte**
(Slow Process Corner, schlechteste Spannung/Temperatur) an — **keine Min- oder
Typ-Werte** und **keine interne Routing-Verzögerung**. Belastbare Min/Max-Werte
inkl. Routing liefert erst ein realer Vivado-Lauf (`vivado/run_vivado.sh`).

| Parameter | Bedeutung | Min (ns) | Typ (ns) | Max (ns) | Bedingungen (`-1`, 1,0 V) | Dokument, Tabelle / Seite | Quellen-URL | Qualität |
|---|---|---|---|---|---|---|---|---|
| `TIOPI` (`LVCMOS33`) | IBUF-Zelle: Pad → I-Pin (ohne Fabric-Routing) | — *(Platzhalter 0,50 ns)* | — *(Platzhalter 1,00 ns)* | **1,41** | `XC7A15T-1`, `LVCMOS33` (alle Drive/Slew), HR-Bank, Worst-Case | AMD/Xilinx DS181 (v1.27.1, 3. Jul 2024), Table 17 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer), [Farnell Mirror DS181 v1.25](https://www.farnell.com/datasheets/2714338.pdf) | Primär (Datenblatt Max; Min/Typ Platzhalter; Routing nicht enthalten!) |
| `TIOOP` / `TIOTP` (`LVCMOS33_F12`) | OBUF / 3-State: O/T-Pin → Pad (`SLEW FAST DRIVE 12`, Client-Strobes & Enables) | — *(Platzhalter 1,50 ns)* | — *(im Modell als `tp`: 2,93)* | **2,93** / **2,95** | `XC7A15T-1`, `LVCMOS33`, FAST, 12 mA | AMD/Xilinx DS181 (v1.27.1), Table 17 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primär (Datenblatt Max; Min Platzhalter) |
| `TIOOP` / `TIOTP` (`LVCMOS33_S12`) | OBUF / 3-State: Vivado-Default für `LVCMOS33` ohne `SLEW`/`DRIVE` | — | — | **3,46** / **3,48** | `XC7A15T-1`, `LVCMOS33`, SLOW, 12 mA | AMD/Xilinx DS181 (v1.27.1), Table 17 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primär (Datenblatt Max) |
| `TIOOP` / `TIOTP` (`LVCMOS33_S8`) | OBUF / 3-State (SLOW, 8 mA; konservatives `mx` im Modell) | — | — | **3,90** / **3,91** | `XC7A15T-1`, `LVCMOS33`, SLOW, 8 mA (S4 wäre 4,18 / 4,20 ns) | AMD/Xilinx DS181 (v1.27.1), Table 17 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primär (Datenblatt Max) |
| `TBCCKO_O` / `TBGCKO_O` | Global Clock Buffer (`BUFG` / `BUFGCTRL`) I0 → O | — | — | **0,10** | `XC7A15T-1`, 1,0 V | AMD/Xilinx DS181 (v1.27.1), Table 32 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primär (Datenblatt Max) |
| `TCKSKEW` | Global Clock Tree Skew (`XC7A15T`) | — | — | **0,26** | `XC7A15T-1`, 1,0 V (Worst-Case zwischen I/O-Flip-Flops) | AMD/Xilinx DS181 (v1.27.1), Table 36 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primär (Datenblatt Max) |
| `TICKOF` / `TICKOFFAR` | Takteingang → Ausgangspin über OUTFF ohne MMCM/PLL (`SSTL15` FAST) | — | — | **6,61** / **6,61** | `XC7A15T-1`; umgerechnet auf `LVCMOS33_F12`: $6{,}61 + (2{,}93 - 1{,}45) = 8{,}09\text{ ns}$ (`S12`: $8{,}62\text{ ns}$; `S8`: $9{,}06\text{ ns}$) | AMD/Xilinx DS181 (v1.27.1), Tables 39 & 40 (vgl. `port-plan.md` 8.2) | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primär (Datenblatt Max; Umrechnung abgeleitet) |
| TE0725 100-MHz-Oszillator | Frequenz-Toleranz (`CLIENT_PPM` in `run_cosim.sh`) | — | — | **±100 ppm** *(Annahme)* | Trenz-TRM nennt 100 MHz, aber keine ppm-Angabe; im Schaltplan `SCH-TE0725-04-21C-1-A.pdf` (nicht im Repo) zu prüfen | Trenz Wiki `TE0725 TRM` & Produktseite `TE0725-04-21C-1-A` | [TE0725 TRM](https://wiki.trenz-electronic.de/display/PD/TE0725+TRM), [TE0725-04-21C-1-A](https://www.trenz-electronic.de/en/FPGA-Module-with-AMD-Artix-7A15T-1C-2-x-50-Pin-Header-3.5-x-7.3-cm/TE0725-04-21C-1-A) | Annahme (TRM ohne ppm-Wert) |

---

## 5. CP-A-Kette (`pWR*` → `MWRT`): Schaltungsanalyse und Reserve-Rechnung

### 5.1 Verifizierte Signalkette (4 Stufen statt bisher angenommener 3)

Aus dem Netzlisten-Export von `imsai_cp-a/imsai_cp-a.kicad_sch` (gegengeprüft
mit dem IMSAI CP-A Rev 4 Reference Manual S. 4-16/4-17 und Parastream ECO
24-0001) durchläuft `pWR*` (S-100 Pin 77, Netz `/~{PWR}`) bis `MWRT` (S-100 Pin
68, Netz `/MWRITE`) **vier** Gatter-/Treiberstufen — nicht drei, wie in
`port-plan.md` 8.4 und `s100_timing_pkg.vhdl` bisher angenommen:

1. **Stufe 1 — `U25A`** (Pins 1, 2 → Pin 3, `/WR_OR_DEP`): `NOT (pWR* AND ~DEPOSIT)`
   - bei `pWR*` steigend (Ende Schreibimpuls): Ausgang fällt → `tPHL`
   - bei `pWR*` fallend (Beginn Schreibimpuls): Ausgang steigt → `tPLH`
2. **Stufe 2 — `U25B`** (Pins 4, 5 → Pin 6, `/~{MEM_WR}`): `NOT (/WR_OR_DEP AND /~{SOUT})`
   - bei `pWR*` steigend: Ausgang steigt → `tPLH`
   - bei `pWR*` fallend: Ausgang fällt → `tPHL`
3. **Stufe 3 — `U25C`** (Pins 9, 10 → Pin 8, `/MWRITE_A`, als Inverter beschaltet): `NOT /~{MEM_WR}`
   - bei `pWR*` steigend: Ausgang fällt → `tPHL`
   - bei `pWR*` fallend: Ausgang steigt → `tPLH`
4. **Stufe 4 — `U24`** (`N8T97`, Pin 4 `I2` → Pin 5 `O2a`, `OEa` Pin 1 an GND, nicht-invertierend): `/MWRITE` = `MWRT`
   - bei `pWR*` steigend: Ausgang fällt → `tPHL` (`ton`)
   - bei `pWR*` fallend: Ausgang steigt → `tPLH` (`toff`)

*Hinweis zu `U15` (`74LS04`):* `U15` invertiert `sOUT` → `/~{SOUT}` für `U25B`
Pin 5. Da `sOUT` bereits in T1 (mindestens 500 ns vor `pWR*` in T3) stabil
anliegt, liegt `U15` **nicht** im zeitkritischen `pWR* → MWRT`-Pfad.

**Verifizierungsstatus der Bauteile:**
- **Verifiziert (Repo-Schaltplan + Original-Handbuch + Parastream-Webseite):**
  `U24 = N8T97B/N` (Signetics NOS), `U15 = 74LS04`, Schaltungstopologie mit 3
  NAND-Stufen in `U25` + `U24`.
- **Zwei reale Bestückungsvarianten für `U25`:** Original CP-A Rev 4 und
  `imsai_cp-a.kicad_sch` verwenden **`SN7400N`** (Variante A). Parastream weist
  auf der Produktseite jedoch **ECO 24-0001** als aktiv aus, wonach auf aktuell
  gelieferten Boards/Kits **`SN74LS00N`** anstelle von `7400` bestückt sein kann
  (Variante B). Welche Bestückung auf Stefans bestelltem CP-A-R tatsächlich
  sitzt, ist durch Sichtprüfung und Messung an der Hardware zu klären.
- **Nicht im Datenblatt belegt (Annahme):** Weder `SN7400` noch `SN74LS00` geben
  eine minimale Durchlaufverzögerung an. Für `Min` wird konservativ **3 ns je
  NAND-Stufe** angenommen ($3 \times 3 + 3 = 12\text{ ns}$).

### 5.2 Rechenweg (Min / Typ / Max)

**Hold-kritische Flanke `pWR* ↑ → MWRT ↓`** (Kette: `tPHL(U25A) + tPLH(U25B) + tPHL(U25C) + tPHL(U24)`):

- **Variante A (`3 × SN7400 + N8T97`, Repo-Schaltplan & Original CP-A Rev 4):**
  - Min (Annahme 3 ns/Gatter + 3 ns 8T97): $3 + 3 + 3 + 3 = \mathbf{12\text{ ns}}$
  - Typ (Datenblatt): $7 + 11 + 7 + 9 = \mathbf{34\text{ ns}}$
  - Max (Datenblatt, 25 °C): $15 + 22 + 15 + 13 = \mathbf{65\text{ ns}}$
  - *(Steigende Flanke `pWR* ↓ → MWRT ↑`: Typ $11+7+11+7 = \mathbf{36\text{ ns}}$, Max $22+15+22+12 = \mathbf{71\text{ ns}}$.)*
- **Variante B (`3 × SN74LS00 + N8T97`, Parastream ECO 24-0001):**
  - Min (Annahme 3 ns/Gatter + 3 ns 8T97): $3 + 3 + 3 + 3 = \mathbf{12\text{ ns}}$
  - Typ (Datenblatt): $10 + 9 + 10 + 9 = \mathbf{38\text{ ns}}$
  - Max (Datenblatt, 25 °C): $15 + 15 + 15 + 13 = \mathbf{58\text{ ns}}$
  - *(Steigende Flanke `pWR* ↓ → MWRT ↑`: Typ $9+10+9+7 = \mathbf{35\text{ ns}}$, Max $15+15+15+12 = \mathbf{57\text{ ns}}$.)*
- **Variante C (`3 × SN74LS00 + SN74LS367A`, Vergleichswert bei LS-Ersatz für U24):**
  - Typ: $10 + 9 + 10 + 9 = \mathbf{38\text{ ns}}$; Max: $15 + 15 + 15 + 22 = \mathbf{67\text{ ns}}$.

*Zusatzrisiko Buskapazität & Temperatur:* Die TTL-Maximalwerte gelten bei
$T_A = 25\,^\circ\text{C}$ und $C_L = 15\text{ pF}$ (`U25`) bzw. $50\text{ pF}$
(`U24`). Bei voll bestückter S-100-Backplane (typ. 100–200 pF) und
Gehäusetemperatur 50–70 °C kann die reale Verzögerung noch einige Nanosekunden
höher liegen. Bemerkenswert: Bereits im Typ-Fall (34–38 ns) überschreitet der
originale IMSAI CP-A das IEEE-696-1983-Limit `tWRMR ≤ 30 ns`.

### 5.3 Auswirkung auf MWRT-Hold- und Back-to-Back-Reserve am Master

Der Master (`s100_master.vhdl`) hebt `pWR*` `HOLD_NS` vor dem Ende von T3 an. Im
Back-to-Back-Schreibzyklus (`ST_T3 → ST_T1`) wechseln Adresse `A[15:0]` und Daten
`DO[7:0]` genau `HOLD_NS` nach `pWR* ↑` (ohne Strobe/Daten-Skew). Der Monitor verlangt
`T_MEM_HOLD = 10 ns` nach fallender `MWRT`-Flanke. Reserve = `HOLD_NS − t_CPA`.

| Variante (`pWR* ↑ → MWRT ↓`) | CP-A Min / Typ / Max | Reserve bei `HOLD_NS = 60 ns` (alt) | Reserve bei **`HOLD_NS = 110 ns`** (neu, Rechnung) | simuliert (`b2b_ad_margin`, Ecke `MIN`/`TYP`/`MAX`) | Reserve über `T_MEM_HOLD` (Max-Fall) |
|---|---|---|---|---|---|
| Annahme `CPA_ASSUMED` | 40 ns fest | +20 ns | +70 ns | in allen gating-Läufen: 70 ns | +60 ns |
| **Variante A: `3 × SN7400 + N8T97` (Repo/Original)** | 12\* / 34 / 65 ns | +48 / +26 / **−5 ns (FAIL)** | **+98 / +76 / +45 ns** | **98 / 76 / 45 ns** (`CPA_MODE=CORNER`) | **+35 ns** |
| **Variante B: `3 × SN74LS00 + N8T97` (ECO 24-0001)** | 12\* / 38 / 58 ns | +48 / +22 / +2 ns | **+98 / +72 / +52 ns** | **98 / 72 / 52 ns** (`CPA_MODE=CORNER_LS`) | **+42 ns** |
| Variante C: `3 × SN74LS00 + SN74LS367A` (Vergleich) | — / 38 / 67 ns | — / +22 / −7 ns | — / +72 / +43 ns | nicht simuliert | +33 ns |

*\* Min enthält die Annahme 3 ns je `7400`/`74LS00`-Stufe (im Datenblatt nicht spezifiziert).*

**Nach der Verlegung des `pWR*`-Starts in T2 und der Angleichung der Wait-State-Zyklen
(Abschnitt 5.4) unverändert:** Die
steigende Flanke von `pWR*` (1400 ns) und damit die fallende Flanke von `MWRT` und
der Adress-/Datenwechsel (1510 ns) liegen wie zuvor; die Back-to-Back-Reserve hängt nur
von `HOLD_NS − t_CPA` ab. Neu gemessen (`b2b_ad_margin`, gleiche Läufe vor und nach der
Änderung, identische Zahlen): Variante A (7400) 98 / 76 / 45 ns, Variante B (74LS00)
98 / 72 / 52 ns für Min / Typ / Max. Nur die Vorderflanke von `MWRT` kommt früher
(ca. 250 ns früher), der `MWRT`-Impuls ist damit etwa 640 statt 390 ns breit.

In der pessimistischen Ecke `HOLD_WC` (Strobe 10,4 ns später als die Datenleitungen)
bleiben als Reserve **+34,6 ns** (A, Max) und **+41,6 ns** (B, Max); alle Läufe mit
`CPA_MODE=CORNER`/`CORNER_LS` in den Ecken `MIN`/`MAX` bestehen jetzt (vorher scheiterte
`MAX` mit −5 ns). Die verbleibenden Befunde sind unabhängig vom Hold: `HOLD_WC` scheitert
am Status-Hold (Abschnitt 3), `SETUP_WC` mit CP-A 12 ns am Szenario 7
(`PHANTOM*`-Fremdgerätemodell setzt `PHANTOM*` erst mit dem Strobe, der Client-RAM
wird überschrieben).

### 5.4 Breite von `pWR*` gegen `tWR`: `pWR*` beginnt in der zweiten Hälfte von T2

**Norm (IEEE 696-1983, Table 8, S. 36, am Scan geprüft):** `tWR` (`pWR*` Low-Impulsbreite)
min $0{,}9\,t_{\text{CY}}$ = **450 ns**; `tWRASD` min $0{,}2\,t_{\text{CY}}$ = **100 ns**;
`tDWR` (Setup `DO` gültig vor `pWR*` tief) min $0{,}1\,t_{\text{CY}}$ = **50 ns**;
`tSTWR` (`pSTVAL*` tief bis `pWR*` tief) min **30 ns**; `tWRSY` (`pWR*` hoch bis
`pSYNC` hoch) min 0 ns. `tWR + tWRASD = 1,1 tCY` passt nicht in einen T-Zustand, der
Strobe muss also vor T3 beginnen. Zu Wait States (Abschn. 2.7.5.2, S. 26, und 2.7.3, S. 26):

> *"The write strobe is asserted true by the master after a minimum specified time
> from the assertion of the status valid strobe. It is held true during any inserted
> wait states and returns to the false state shortly before the address, status, and
> data buses are allowed to change."* und *"Data output, address, status, and the read
> and write strobes are held stable during wait states."*

**Umsetzung (`s100_master.vhdl`):** `pWR*` fällt in jedem Schreibzyklus mit dem fallenden
$\phi$-Rand von T2 (760 ns nach Beginn von T1, 250 ns nach `pSYNC` fallend), **unabhängig**
davon, ob `RDY`/`XRDY` an diesem Rand hoch oder tief sind. `RDY`/`XRDY` werden an
demselben Rand abgetastet; ist eines tief, folgt ein Wait State (TW), und `pWR*` bleibt
durch alle TW tief. Es wird nie freigegeben und erneut gesetzt. Es steigt `HOLD_NS` =
110 ns vor dem Ende von T3. Ohne Wait State: Start 760 ns, Ende 1400 ns, Breite
**640 ns**; mit *n* Wait States Breite 640 ns + *n* · 500 ns. `DO` trägt das
Schreibdatum seit 510 ns (10 ns nach Beginn von T2), also vor dem Start von `pWR*` auch
im Wait-State-Zyklus (`tDWR`: 250 ns statt min. 50 ns). Der späteste zulässige Start für
450 ns Breite wäre 940 ns (440 ns nach Beginn von T2).

| Größe | Norm | vorher | nachher (gemessen, min. über alle 60 gating-TIMING-Läufe) | Reserve |
|---|---|---|---|---|
| `tWR` Breite `pWR*` (Master) | 450 ns | 390 ns (−60 ns, Befund) | **640 ns** | **+190 ns** |
| `tWR` Breite `pWR*` (DMA, Client, unverändert) | 450 ns | 469 ns | 469,1 ns (`TYP`, ppm = 2000) | +19 ns |
| `tDWR` `DO` stabil vor `pWR*` (Master / DMA) | 50 ns | nicht geprüft (≈ 500 ns) | 239,6 ns / 488,6 ns (`SETUP_WC`) | +190 ns |
| `tSTWR` `pSTVAL*` bis `pWR*` (Master) | 30 ns | nicht geprüft (760 ns) | 510 ns | +480 ns |
| `tWRASD` Hold nach `pWR*` hoch (Master / DMA) | 100 ns | 110 / 129,7 ns | 110 / 129,7 ns (`HOLD_WC`: 99,6 ns, Befund) | +10 / +29,7 ns |
| Start von `pWR*` nach `pSYNC` fallend | | 500 ns | 250 ns (mit und ohne Wait State) | |

**Wait State (Szenario 4d, und 4a mit drei Wait States):** `pWR*` fällt genau einmal,
250 ns nach dem Fallen von `pSYNC` (also bei 760 ns nach Beginn von T1, wie ohne Wait
State), ist beim ersten Wait-State-Takt (`PWAIT` steigt) schon tief, bleibt durch den
Wait State tief, ist 1140 ns breit und steigt 1390 ns nach `pSYNC` fallend (Zyklus
2000 ns lang, Ende bei 1900 ns nach Beginn von T1). Der Monitor `wr_setup_mon` meldet
jede zweite fallende Flanke im selben Zyklus, einen Start außerhalb von 250 ns ± 40 ns
nach `pSYNC` fallend, `pWR*` noch hoch beim ersten Wait-State-Takt und `pWR*` hoch
während `PWAIT` hoch ist.

Zeitleiste von T1-Beginn (ns), Master-FPGA-Ausgang, ohne Platinenverzögerung:

| Ereignis | ohne Wait State | ein Wait State, vorher | ein Wait State, **jetzt** |
|---|---|---|---|
| `pSTVAL*` tief | 250 | 250 | 250 |
| `DO` und `pSYNC` tief | 510 | 510 | 510 |
| `pWR*` tief | 760 | 1260 | **760** |
| `pWR*` hoch | 1400 | 1900 | 1900 |
| `MWRT` tief (CP-A, 12 … 65 ns nach `pWR*` hoch) | 1412 … 1465 | 1912 … 1965 | 1912 … 1965 |
| nächstes T1, Adresse/`DO` wechseln | 1500 / 1510 | 2000 / 2010 | 2000 / 2010 |
| Breite `pWR*` | 640 | 640 | **1140** |

**Angleichung an das Original und die Norm (Entscheidung nach dem Recherchebericht):**
Die originale IMSAI-Prozessorkarte (MPU-A) führt `/WR` des 8080A nur über einen
Bustreiber (8T97) auf Pin 77. Nach den Herstellertexten (Intel MCS-80 User's Manual
1977, National Series 8000 Handbook 1978, INS8080A Abschn. 3.2.6.2) fällt `/WR` mit der
steigenden $\phi_1$-Flanke des Zustands nach T2 und bleibt durch alle eingefügten Wait
States tief. IEEE 696-1983 Abschn. 2.7.5.2 (gedruckte Seite 26) verlangt dasselbe
("held true during any inserted wait states"). Der Master folgt jetzt beidem; er
startet den Strobe nicht mehr erst nach `RDY` hoch. Quelle und Herleitung:
`internal/imsai-pwr-wait-state.md` im Projektspeicher (Recherchebericht, 20.12.2026).

**CP-A:** Das CP-A liest `pWR*` nur als Pegel am `MWRT`-Gatter `U25A` und am Mode-Pin
des Ausgabelatches `U5` (8212); keine Wait-/XRDY-Logik liest `pWR*`. Bei Wait States
verschiebt sich nur die **fallende** Flanke von `pWR*` (und damit die Vorderflanke von
`MWRT`) um bis zu 500 ns je Wait State nach vorn; die steigende Flanke von `pWR*` und die
Reserven in Abschnitt 5.3 bleiben unverändert. Das CP-A-Verhalten ist aus Dokumenten
(Schaltplan-Neuzeichnung, Datenblätter, Recherchebericht) und der Simulation abgeleitet,
**nicht an einem echten CP-A gemessen**.

**Abkürzungen:** IEEE = Institute of Electrical and Electronics Engineers (Norm 696-1983
für den S-100-Bus); IMSAI = Hersteller des IMSAI 8080; MPU-A = IMSAI-Prozessorkarte;
CP-A = IMSAI-Frontpanel (Control Panel A); MWRT = Memory Write (S-100 Pin 68); RDY, XRDY =
Ready-Leitungen (Pin 72, Pin 3); DMA = Direct Memory Access (Busübergabe an den Client).

**Rest-Abweichung von der Norm:** Der Master tastet `RDY` an der fallenden $\phi$-Flanke
ab, früher als die Norm („steigende Flanke von $\phi$ in T2“), mit mehr als der nötigen
`tRDYφ` von 70 ns. Das ist unverändert. Der Wortlaut der Norm zu den Wait States ist
seit der Angleichung erfüllt.

---

---

## 6. Ablageort für lokale Norm- und Datenblatt-PDFs

Urheberrechtlich geschützte Dokumente wie `IEEE_696_1983.pdf` gehören **nicht**
ins Git-Repository. Sie liegen lokal in `docs/references/`; `.gitignore` enthält
`docs/references/*` und `!docs/references/README.md`, sodass nur
`docs/references/README.md` (Dateinamen und Download-URLs) versioniert ist. Im
Repository selbst verbleibt diese Quellenliste mit exakten URLs, Tabellen-/Seitenverweisen
und extrahierten Kennwerten.

---

## 7. Hinweis zum FPGA-Eingangspuffer (`IBUF`)

`MASTER_IBUF` und `CLIENT_IBUF` stehen auf dem Datenblatt-Zellwert
`TIOPI` = **1,41 ns** (max). Der Wert enthält **kein** Routing (Pad bis Zelle, nicht
bis zum ersten Flip-Flop) und keinen Taktbaum. Er muss durch einen Vivado-Bericht
(`vivado/run_vivado.sh`, `vivado/README.md`) bestätigt werden, den Stefan später
auf seinem Rechner erzeugt; bis dahin gilt er nicht als Nachweis.
