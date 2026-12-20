# Timing-Quellen, Datenblattwerte und CP-A-Berechnung (`sim/`)

Stand: 20. Dezember 2026 (Branch `rev2-s100-bus-client`).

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
| `tDBAS` | Hold Time (Haltezeit) für Adressen und Status nach fallender Flanke von `pDBIN` |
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
| `tDBAS` | Haltezeit Adressen und Status nach `pDBIN` tief | 50 | — | min 50 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDBZ` (aktiv) | `pDBIN` hoch bis Slave-`DI`-Treiber aktiv | 10 | 70 | 10–70 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDBZ` (Hi-Z) | `pDBIN` tief bis Slave-`DI`-Treiber hochohmig | — | 70 | max 70 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDWR` | Setup-Zeit `DO` gültig vor `pWR*` tief | $0{,}1\,t_{\text{CY}}$ | — | min 50 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tWR` | `pWR*` Low-Impulsbreite | $0{,}9\,t_{\text{CY}}$ | — | min 450 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tWRASD` | Haltezeit Adressen, Status und `DO` nach `pWR*` hoch (jeder Schreibzyklus) | $0{,}2\,t_{\text{CY}}$ | — | **min 100 ns** | ANSI/IEEE Std 696-1983, Table 8, S. 36; Abschn. 2.7.5.2, S. 25; Fig. 13, S. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tWRMR` | Verzögerung `pWR*` tief → `MWRT` hoch und `pWR*` hoch → `MWRT` tief | — | 30 | max 30 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36; Abschn. 2.7.5.3, S. 26 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tPOV` | Überlappung `PHANTOM*` mit `pDBIN` bzw. `pWR*` | 30 | — | min 30 ns | ANSI/IEEE Std 696-1983, Table 8, S. 36; Fig. 15, S. 37 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tDH` | Haltezeit Adressen, Status und `DO` vom Strobe-Ende bis `CDSB*` steigend (nur Busübergabe) | $0{,}2\,t_{\text{CY}}$ | — | **min 100 ns** | ANSI/IEEE Std 696-1983, Table 9, S. 36; Abschn. 2.8.2.4.4, S. 28 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tOV` | Überlappung beider Master auf Steuerleitungen (Übergabe) | $0{,}4\,t_{\text{CY}}$ | — | min 200 ns (Entwurf 1979: $0{,}5\,t_{\text{CY}} = 250\text{ ns}$) | ANSI/IEEE Std 696-1983, Table 9, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| `tSET` | `pHLDA` bis `ADSB*`/`SDSB*`/`DODSB*` tief | 0 | — | min 0 ns (Entwurf 1979: 30 ns) | ANSI/IEEE Std 696-1983, Table 9, S. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primär (Norm) |
| Status-Hold auf `DO` vor `pSYNC` fallend | In IEEE 696-1983 **nicht definiert** | — | — | Annahme `0 ns` in `tb_s100_system.vhdl` | IEEE 696 nutzt getrennte Statusleitungen (`tSST = 40 ns` vor `pSTVAL*`); `DO`-Multiplexing ist 8080/IMSAI-spezifisch | — | Annahme |

### Hinweise zu den bestehenden Monitor-Grenzen (200 ns / 80 ns)

Die Monitorgrenzen in `sim/tb/tb_s100_system.vhdl` (`t1_mon`: 200 ns Adresse stabil
vor `pSYNC` fallend; 80 ns vor `pSYNC` steigend bei DMA) werden gemäß Entscheidung
vorerst **nicht** verändert. Die IEEE-696-1983-Werte `tAST = 70 ns` (vor `pSTVAL*`
tief) und `tSTDB = 20 ns` laufen bereits als zusätzliche Monitore (`stval_mon`).
Auffällig: `80 ns` existiert in IEEE 696-1983 Table 8 als `tAφ` (Adressen stabil
vor $\phi$ steigend während `pSYNC` hoch), bezieht sich dort aber auf $\phi$ und
nicht auf die steigende Flanke von `pSYNC`.

---

## 3. Auslegung von `tDH` vs. `tWRASD` und Status von `--strict`

### Normlage (Primärquelle ANSI/IEEE Std 696-1983)

Die bisherige Unklarheit entstand, weil in `s100-bus-client/docs/port-plan.md`
Abschnitt 8.1 nur `tDH` aus Tabelle 9 zitiert wurde, nicht aber `tWRASD` aus
Tabelle 8. Die Primärnorm trennt beide Größen eindeutig:

1. **`tDH` gilt ausschließlich für die Busübergabe (DMA-Rückgabe, TS II / XS II):**
   > *"2.8.2.4.4 **tDH**. Hold time for data, addresses, and status from the end
   > of the read or write strobes to the release of **CDSB*** and **HOLD***."*
   > — ANSI/IEEE Std 696-1983, Abschn. 2.8.2.4.4 (S. 28) und Table 9 (S. 36):
   > `tDH = 0.2 tCY` min (100 ns bei 2 MHz).

2. **`tWRASD` gilt für jeden einzelnen Schreibzyklus (permanent wie temporär):**
   > *"Data out on the data bus shall be guaranteed valid for a specified period
   > both before and after the activation of the write strobe. Hence, either the
   > leading or the trailing edge of the write strobe may be used to strobe data
   > into the addressed slave. Address and status information must be held valid
   > for a specified period of time from the trailing edge of the write strobe."*
   > — ANSI/IEEE Std 696-1983, Abschn. 2.7.5.2 (S. 25), Fig. 13 (S. 35) und
   > Table 8 (S. 36): `tWRASD | HOLD TIME ADDRESSES, STATUS, AND DO FROM pWR* HIGH | MIN: 0.2 tCY` (**100 ns** bei 2 MHz).

**Ergebnis:** Die 100-ns-Haltezeit nach steigender Flanke von `pWR*` ist durch die
Primärnorm IEEE 696-1983 **eindeutig für jeden Schreibzyklus** vorgeschrieben —
allerdings unter dem Namen **`tWRASD`** (Table 8), nicht `tDH` (Table 9).

### Bewertung von `--strict` als Standard

`--strict` wird derzeit **nicht** als Standard von `sim/run_cosim.sh` aktiviert,
aus zwei Gründen:

1. `--strict` schaltet in `run_cosim.sh` gleichzeitig die bekannten, per
   Entscheidung ausdrücklich **nicht-gating** gehaltenen Befundläufe (`HOLD_WC`
   und `CPA_MODE=CORNER`) scharf.
2. `s100-bus-master-fpga/s100_master.vhdl` setzt derzeit `HOLD_NS = 60` (60 ns
   vor Ende von T3), sodass alle 57+ TIMING-Läufe gegen `tWRASD = 100 ns`
   sofort rot würden (Back-to-Back-Schreiben erreicht nur 60 ns). Eine Änderung
   des Master-VHDL ist nicht Teil dieser Aufgabe; das Erhöhen von `HOLD_NS` auf
   $\ge 100\text{ ns}$ (z. B. 100–110 ns) würde gleichzeitig `tWRASD` erfüllen
   **und** die kritische CP-A-Back-to-Back-Reserve (Abschnitt 5) sanieren.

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

Der Master (`s100_master.vhdl`) hebt `pWR*` genau `HOLD_NS = 60 ns` vor Ende von
T3 an. Im Back-to-Back-Schreibzyklus (`ST_T3 → ST_T1`) wechseln Adresse `A[15:0]`
und Daten `DO[7:0]` exakt 60 ns nach `pWR* ↑` (ohne Strobe/Daten-Skew). Der
Monitor verlangt `T_MEM_HOLD = 10 ns` nach fallender `MWRT`-Flanke.

| Variante (`pWR* ↑ → MWRT ↓`) | CP-A Min / Typ / Max | Back-to-Back-Reserve `60 ns − t_CPA` (Min / Typ / Max, ohne Skew) | Reserve ggü. `T_MEM_HOLD = 10 ns` (Max) | Zusatzverlust bei `HOLD_WC`-Skew (~10,4 ns) |
|---|---|---|---|---|
| Bisherige Annahme (`CPA_ASSUMED`) | — / **40 ns** / — | — / **+20 ns** / — | +10 ns *(nur Typ-Annahme)* | ca. +9,6 ns *(knapp < 10 ns)* |
| Bisheriges `CPA_MWRT` (alt) | 15 / 40 / 60 ns | +45 / +20 / **0 ns** | −10 ns (FAIL) | ca. −10,4 ns |
| **Variante A: `3 × SN7400 + N8T97` (Repo/Original, neu in `CPA_MWRT`)** | **12**\* / **34** / **65 ns** | **+48** / **+26** / **−5 ns** | **−15 ns (FAIL, negativ!)** | **ca. −15,4 ns** |
| **Variante B: `3 × SN74LS00 + N8T97` (ECO 24-0001, `CPA_MWRT_ECO_LS`)** | **12**\* / **38** / **58 ns** | **+48** / **+22** / **+2 ns** | **−8 ns (FAIL)** | **ca. −8,4 ns** |
| Variante C: `3 × SN74LS00 + SN74LS367A` (Vergleich) | — / 38 / 67 ns | — / +22 / **−7 ns** | −17 ns (FAIL, negativ!) | ca. −17,4 ns |

*\* Min enthält Annahme 3 ns je `7400`/`74LS00`-Stufe (im Datenblatt nicht spezifiziert).*

**Folgerung:** Bei `HOLD_NS = 60 ns` im Master hat die verifizierte
CP-A-Kette im Datenblatt-Maximum **keine ausreichende Reserve** — in der
Original-Bestückung (`3 × 7400 + 8T97`) wird die Back-to-Back-Hold-Reserve mit
**−5 ns sogar negativ** (Adresse/Daten kippen vor dem Ende von `MWRT`), und auch
mit ECO 24-0001 (`3 × 74LS00 + 8T97`) verbleiben ohne Skew nur **+2 ns** (< 10 ns
Monitor-Mindestwert). Mit `HOLD_NS = 100 ns` (was gleichzeitig IEEE 696-1983
`tWRASD` erfüllt) stiege die Reserve auf **+35 ns** (Variante A) bzw. **+42 ns**
(Variante B) — selbst bei `HOLD_WC`-Skew noch über +24 ns.

---

## 6. Empfohlener Ablageort für lokale Norm- und Datenblatt-PDFs

Urheberrechtlich geschützte Dokumente wie `IEEE_696_1983.pdf` gehören **nicht**
ins Git-Repository. Vorschlag für lokale Ablage:

- Verzeichnis `docs/references/` (oder `sim/docs/pdfs/`), mit einem Eintrag
  `docs/references/*.pdf` (bzw. `sim/docs/pdfs/*.pdf`) in `.gitignore`, damit
  lokal heruntergeladene PDFs nicht versehentlich committet werden.
- Im Repository selbst verbleibt diese Quellenliste mit exakten URLs,
  Tabellen-/Seitenverweisen und extrahierten Kennwerten.
