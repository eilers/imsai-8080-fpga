# Timing sources, datasheet values, and CP-A calculation (`sim/`)

Status: 20 December 2026 (branch `rev2-s100-bus-client`). Table 8 of the standard
was checked on the same day against the scan <https://www.parastream.com/downloads/support3rd/IEEE%20696-1983.pdf>
(Table 8: printed page 36 = PDF page 34; Table 9: printed page 37); the values agree with the table in
Section 2, and `tWR = 0.9 tCY`, `tWRSY = 0`, `tDWR = 0.1 tCY`
and `tSYST = 30 ns` (`pSYNC` high until `pSTVAL*` low) can also be read there.

This document collects the primary standard and datasheet sources for all
delay models and bus monitors of the S-100 co-simulation in `sim/`. All
entries are marked by source quality:

- **Primary (standard / datasheet):** taken directly from the published standard or the
  manufacturer datasheet.
- **Secondary:** taken from manuals, books, or manufacturer websites/ECOs
  (Engineering Change Order, technical change notice).
- **Assumption / placeholder:** not specified in the datasheet or not yet measured on the
  hardware setup; marked accordingly in `sim/models/s100_timing_pkg.vhdl` and
  `sim/models/fpga_pad_delays_pkg.vhdl`.

---

## 1. Abbreviations

Every abbreviation is defined here in advance and explained at first use in the text:

| Abbreviation | Meaning |
|---|---|
| `tCY` | Clock period of the S-100 system clock `PHI` ($\phi$); at 2 MHz, $t_{\text{CY}} = 500\text{ ns}$ |
| `tAST` | Address Setup Time: addresses stable before the falling edge of `pSTVAL*` while `pSYNC` is high |
| `tAφ` | Address Setup Time: addresses stable before the rising edge of `PHI` ($\phi$) while `pSYNC` is high |
| `tSTDB` | Delay from `pSTVAL*` low to `pDBIN` high |
| `tSTWR` | Delay from `pSTVAL*` low to `pWR*` low |
| `tSST` | Status Setup Time: status lines stable before `pSTVAL*` low while `pSYNC` is high |
| `tDBAS` | Hold Time for addresses and status after the falling edge of `pDBIN` (end of the read strobe; read cycles only, not `DO`) |
| `tDBZ` | Delay from `pDBIN` high/low until the slave `DI` driver is active or high-impedance (`Hi-Z`) |
| `tWRASD` | Write Address, Status, and Data Hold Time: hold time for addresses, status, and `DO` after the rising edge of `pWR*` (every write cycle) |
| `tWRMR` | Delay from `pWR*` falling/rising to `MWRT` rising/falling |
| `tDH` | Bus-transfer hold time for addresses, status, and `DO` from the strobe end until `CDSB*` and `HOLD*` are released (DMA transfer, state TS II / XS II) |
| `tPOV` | Overlap of `PHANTOM*` with `pDBIN` or `pWR*` |
| `MWRT` | Memory Write Strobe (S-100 pin 68, active high) |
| `pWR*` | Processor Write Strobe (write strobe, S-100 pin 77, active low) |
| `pDBIN` | Processor Data Bus In (read strobe, S-100 pin 78, active high) |
| `pSYNC` | Processor Sync (cycle start T1, S-100 pin 76, active high) |
| `pSTVAL*` | Status Valid Strobe (S-100 pin 25 per IEEE 696, active low; on the IMSAI, alternatively $\Phi_1$) |
| `DO` / `DI` | Data Out (`DO0`–`DO7`, master → bus) / Data In (`DI0`–`DI7`, slave → master) |
| `CDSB*`, `ADSB*`, `SDSB*`, `DODSB*` | Control / Address / Status / Data-Out Disable (active low, DMA disable of the permanent master) |
| `HOLD*` / `pHLDA` | Bus-takeover request (active low) / Hold Acknowledge (active high) |
| `CP-A` | IMSAI Control Panel A (front panel, revision 4) |
| `DMA` | Direct Memory Access (direct memory access by a temporary master) |
| `VCC`, `VDD`, `VGS`, `VDS` | Supply voltage (`VCC`/`VDD`), gate-source voltage, drain-source voltage |
| `TA` | Ambient Temperature |
| `CL`, `RL`, `RGEN` | Load capacitance, load resistance, generator source resistance in the measurement setup |
| `tpd`, `tPLH`, `tPHL` | Propagation Delay, Low→High or High→Low |
| `ten`, `tPZH`, `tPZL` | 3-state enable time (Output Enable Time) |
| `tdis`, `tPHZ`, `tPLZ` | 3-state disable time (Output Disable Time) |
| `td(ON)`, `tr`, `td(OFF)`, `tf` | MOSFET turn-on delay, rise time, turn-off delay, fall time |
| `IBUF`, `OBUF`, `OBUFT` | FPGA input buffer, output buffer, or 3-state output buffer |
| `TIOPI`, `TIOOP`, `TIOTP` | Artix-7 IOB delays: pad → `IBUF`, `OBUF` → pad, 3-state control `T` → pad |
| `TICKOF`, `TCKSKEW`, `TBCCKO_O` | Artix-7 clock-to-output time (without MMCM/PLL), clock-tree skew, `BUFG` delay |
| `NOS` | New Old Stock (historical original inventory) |

---

## 2. Standard sources: IEEE 696-1983 (S-100 bus)

Primary source: **ANSI/IEEE Std 696-1983** (*IEEE Standard 696 Interface Devices*,
approved 8 September 1983). Publicly available scans:

- <https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf>
- <https://www.parastream.com/downloads/support3rd/IEEE%20696-1983.pdf>

Secondary reference (1979 draft, or a technical book that reprints draft tables
4 and 5):

- July 1979 draft: <https://www.s100computers.com/General%20Images/ieee696spec.pdf>
- Book *Interfacing to S-100 / IEEE 696 Microcomputers* (Libes & Garetz):
  <https://www.s100computers.com/Hardware%20Manuals/Interfacing-S100.PDF>

| Parameter | Meaning | Min (ns) | Max (ns) | Value at 2 MHz ($t_{\text{CY}} = 500\text{ ns}$) | Document, section / table / page | Source URL | Quality |
|---|---|---|---|---|---|---|---|
| `tCY` | Clock period $\phi$ (`PHI`) | 166 | 2000 | 500 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tSY` | `pSYNC` high pulse width | $0.7\,t_{\text{CY}}$ | — | min 350 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tAST` | Addresses stable before `pSTVAL*` low while `pSYNC` is high | 70 | — | min 70 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36; Fig. 12/13, p. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tAφ` | Addresses stable before $\phi$ rising while `pSYNC` is high | 80 | — | min 80 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tSST` | Status stable before `pSTVAL*` low while `pSYNC` is high | 40 | — | min 40 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tSTφ` (Status) | Status stable before $\phi$ rising while `pSYNC` is high | 50 | — | min 50 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tSTDB` | `pSTVAL*` low to `pDBIN` high | 20 | — | min 20 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36; Fig. 12, p. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tSTWR` | `pSTVAL*` low to `pWR*` low | 30 | — | min 30 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36; Fig. 13, p. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tDBAS` | Hold time for addresses and status after `pDBIN` low | 50 | — | min 50 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 (row *HOLD TIME FOR ADDRESSES AND STATUS AFTER pDBIN LOW*); Sect. 2.7.2, p. 26; Fig. 12, p. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tDBZ` (active) | `pDBIN` high until slave `DI` driver active | 10 | 70 | 10–70 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tDBZ` (Hi-Z) | `pDBIN` low until slave `DI` driver high-impedance | — | 70 | max 70 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tDWR` | Setup time: `DO` valid before `pWR*` low | $0.1\,t_{\text{CY}}$ | — | min 50 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tWR` | `pWR*` low pulse width | $0.9\,t_{\text{CY}}$ | — | min 450 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tWRASD` | Hold time for addresses, status, and `DO` after `pWR*` high (every write cycle) | $0.2\,t_{\text{CY}}$ | — | **min 100 ns** | ANSI/IEEE Std 696-1983, Table 8, p. 36; Sect. 2.7.5.2, p. 26; Fig. 13, p. 35 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tWRMR` | Delay `pWR*` low → `MWRT` high and `pWR*` high → `MWRT` low | — | 30 | max 30 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36; Sect. 2.7.5.3, p. 26 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tPOV` | Overlap of `PHANTOM*` with `pDBIN` or `pWR*` | 30 | — | min 30 ns | ANSI/IEEE Std 696-1983, Table 8, p. 36; Fig. 15, p. 37 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tDH` | Hold time for addresses, status, and `DO` from the strobe end until `CDSB*` rising (bus transfer only) | $0.2\,t_{\text{CY}}$ | — | **min 100 ns** | ANSI/IEEE Std 696-1983, Table 9, p. 36; Sect. 2.8.2.4.4, p. 28 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tOV` | Overlap of both masters on the control lines (transfer) | $0.4\,t_{\text{CY}}$ | — | min 200 ns (1979 draft: $0.5\,t_{\text{CY}} = 250\text{ ns}$) | ANSI/IEEE Std 696-1983, Table 9, p. 37 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| `tSET` | `pHLDA` to `ADSB*`/`SDSB*`/`DODSB*` low | 0 | — | min 0 ns (1979 draft: 30 ns) | ANSI/IEEE Std 696-1983, Table 9, p. 37 | [IEEE_696_1983.pdf](https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf) | Primary (standard) |
| Status hold on `DO` before `pSYNC` falling | **Not defined** in IEEE 696-1983 | — | — | Assumption `0 ns` in `tb_s100_system.vhdl`; master and DMA cycle hold the status word for two clocks (20 ns) after `pSYNC` falling | IEEE 696 uses separate status lines (`tSST = 40 ns` before `pSTVAL*`); `DO` multiplexing is 8080/IMSAI-specific. The stop circuit of the CP-A reads `DO5` | — | Assumption, run passes |

### Monitor limits in the testbench (`sim/tb/tb_s100_system.vhdl`): old and new

All constants with a standard reference are now named like the entry in Table 8
(`T_IEEE_TAST`, `T_IEEE_TSTDB`, `T_IEEE_TAPHI`, `T_IEEE_TWRASD`, `T_IEEE_TWR`).

| Check | Old limit | New limit (constant) | Standard entry | Mapping / note | Gating |
|---|---|---|---|---|---|
| Address stable before `pSYNC` falling (master and DMA) | **200 ns** (origin undocumented) | **80 ns** (`T_IEEE_TAPHI`), measured before the rising edge of $\phi$ that ends T1 (new monitor `aphi_mon`) | `tAφ` min 80 ns | In the design, `pSYNC` falls together with this $\phi$ edge; `tAφ` is the only standard quantity for address stability at the end of T1. The 200 ns were **stricter than the standard** and have been dropped; the measured value (min. 489.6 ns before `pSYNC` falling) remains visible as telemetry `min_addr_setup_before_psync_fall`, and `min_aphi` (410 ns) is the standard value | yes |
| Address stable before `pSTVAL*` low (master only) | 70 ns (`T_AST`, added by the predecessor) | 70 ns (`T_IEEE_TAST`), unchanged | `tAST` min 70 ns | renamed only | yes |
| `pSTVAL*` low to `pDBIN` high (master only) | 20 ns (`T_STDB`) | 20 ns (`T_IEEE_TSTDB`), unchanged | `tSTDB` min 20 ns | renamed only | yes |
| Address stable before `pSYNC` **rising** (DMA only, client) | **80 ns** (origin undocumented) | 80 ns, unchanged, but named as the **project limit** `T_DMA_ADDR_BEFORE_PSYNC` | **no entry**: `tAφ` (also 80 ns) refers to $\phi$ and to the end of T1, not to the rising edge of `pSYNC` | The agreement of the number 80 is coincidental; the check was neither weakened nor removed. The client does not drive `pSTVAL*`, so there is no `tAST` check for DMA | yes |
| Address and status after `pDBIN` falling (every read cycle) | not checked (master: 0 ns on a following cycle without a pause or a bus transfer) | 50 ns (`T_IEEE_TDBAS`), `A[15:0]` and all eight status lines, **every** read cycle (memory, M1, input, interrupt acknowledge; master and DMA), new monitor `rd_hold_mon`; releasing a line counts as a change | `tDBAS` min 50 ns | see Section 3a; master now min. 70 ns (`RD_HOLD_NS`), client DMA read min. 150 ns (measurement window) | **yes** (always) |
| Address/status/`DO` after `pWR*` rising | 100 ns (`T_MEM_HOLD_IEEE`, only `A` and `DO`, only memory writes, only with `--strict`) | 100 ns (`T_IEEE_TWRASD`), `A[15:0]`, **all eight status lines**, and `DO`, **every** write cycle (memory, I/O, DMA), new monitor `wr_hold_mon` | `tWRASD` min 0.2 tCY = 100 ns | The old monitor did not see I/O write cycles (no `MWRT`); 39 instead of 15 cycles in the reference run | **yes** (always) |
| Width of `pWR*` low | not checked | 450 ns (`T_IEEE_TWR`), monitor `pwr_width_mon`, all write cycles (master and DMA) | `tWR` min 0.9 tCY = 450 ns | Master write now 630 ns, see Section 5.4 (until the commit `fix(master): assert IEEE 696 tWR ...` this was a finding with 390 ns) | **yes** (always; `STRICT_TWR` and the finding run have been dropped) |
| `DO` stable before `pWR*` falling | not checked | 50 ns (`T_IEEE_TDWR`) and `pSYNC` low when `pWR*` falls (`DO` previously carries the status word), monitor `wr_setup_mon`, all write cycles | `tDWR` min 0.1 tCY = 50 ns | new; measured min. 219.6 ns (master), 468.6 ns (DMA) | **yes** |
| `pSTVAL*` low to `pWR*` low (master only) | not checked | 30 ns (`T_IEEE_TSTWR`), monitor `wr_setup_mon` | `tSTWR` min 30 ns | new; measured min. 510 ns | **yes** |
| Exactly one fall of `pWR*` per bus cycle; start 250 ns after `pSYNC` falling; `pWR*` already low on the first wait-state clock and not high while `PWAIT` is high | not checked | Monitor `wr_setup_mon` (second falling edge before the next `pSYNC` rising = error; start outside 250 ns ± 40 ns = error; `pWR*` high when `PWAIT` rises or `pWR*` rising while `PWAIT` is high = error) | Sect. 2.7.3 / 2.7.5.2, p. 26: strobes remain true and stable in wait states | new (wait-state case in scenario 4d, also 4a) | **yes** |

Unchanged and **without** a standard entry (project assumptions): `T_MEM_HOLD = 10 ns`
(address/data after `MWRT` falling, memory boards with a trailing-edge latch),
`T_STATUS_HOLD_MIN = 0 ns` (status hold before `pSYNC` falling, not
defined in IEEE 696), `T_TURN_MIN = 40 ns` (turnaround pause `F_D`, datasheet estimate) and
`T_HOLD_ACK_MAX`. The DI limits of 70 ns, by contrast, are `tDBZ` from Table 8.

---

## 3. Interpretation of `tDH` vs. `tWRASD` and status of `--strict`

### What the standard says (primary source ANSI/IEEE Std 696-1983)

The previous ambiguity arose because Section 8.1 of `s100-bus-client/docs/port-plan.md`
cited only `tDH` from Table 9, and not `tWRASD` from
Table 8. The primary standard separates the two quantities unambiguously:

1. **`tDH` applies exclusively to the bus transfer (DMA return, TS II / XS II):**
   > *"2.8.2.4.4 **tDH**. Hold time for data, addresses, and status from the end
   > of the read or write strobes to the release of **CDSB*** and **HOLD***."*
   > — ANSI/IEEE Std 696-1983, Sect. 2.8.2.4.4 (p. 28) and Table 9 (p. 37):
   > `tDH = 0.2 tCY` min (100 ns at 2 MHz).

2. **`tWRASD` applies to every individual write cycle (permanent as well as temporary):**
   > *"Data out on the data bus shall be guaranteed valid for a specified period
   > both before and after the activation of the write strobe. Hence, either the
   > leading or the trailing edge of the write strobe may be used to strobe data
   > into the addressed slave. Address and status information must be held valid
   > for a specified period of time from the trailing edge of the write strobe."*
   > — ANSI/IEEE Std 696-1983, Sect. 2.7.5.2 (p. 26), Fig. 13 (p. 35), and
   > Table 8 (p. 36): `tWRASD | HOLD TIME ADDRESSES, STATUS, AND DO FROM pWR* HIGH | MIN: 0.2 tCY` (**100 ns** at 2 MHz).

**Result:** The 100 ns hold time after the rising edge of `pWR*` is required by the
primary standard IEEE 696-1983 **unambiguously for every write cycle** —
under the name **`tWRASD`** (Table 8), however, whereas **`tDH`** (Table 9) names a different quantity.

### Status: `tWRASD` is gating; `--strict` now applies only to findings

Since the increase to 120 ns,
`s100-bus-master-fpga/s100_master.vhdl` sets `HOLD_NS = 120`. The
100 ns hold time `tWRASD` is therefore met in **every** write cycle, including the corner
`HOLD_WC` (measured: master min. 120 ns in the gating runs, 109.6 ns in
`HOLD_WC`; client DMA write min. 129.7 ns in the gating runs, 119.6 ns
in `HOLD_WC`). The monitor `wr_hold_mon` gates always, and does not wait for `--strict`.

`--strict` now arms only the runs that are explicitly kept as **findings**
(`HOLD_WC`, `CPA_MODE=CORNER`/`CORNER_LS`); `tWR` has not been a finding since the `pWR*` start
was moved into the second half of T2 (Section 5.4).
The status hold remains a project assumption of 0 ns. Master and DMA cycle hold
the status word for two clocks after `pSYNC` falling. In the last run, `HOLD_WC`
reported no change of `DO` before `pSYNC` fell. IEEE 696 does not define
this hold time; see the table in Section 2.

### Choice of `HOLD_NS`: 120 ns

- Master clock: 100 MHz, that is 10 ns per `clk` cycle. The hold is quantized to whole
  cycles (`HOLD_CLKS = HOLD_NS / 10`).
- On the bus, the model shows no skew between the strobe (`pWR*`) and address/data/status in the
  gating corners `TYP`, `MIN`, `MAX`, `SETUP_WC` (measured hold
  = `HOLD_NS`); in the pessimistic corner `HOLD_WC` (strobe path max, data path
  min, independent devices) it shrinks by 10.4 ns.
- 110 ns left 99.6 ns in `HOLD_WC` and therefore lay 0.4 ns below `tWRASD`.
  120 ns = 100 ns + **two** clocks of margin yield **109.6 ns** in `HOLD_WC`.
  Since `pWR*` begins in T2 (Section 5.4), the longer hold costs no
  standard width: `pWR*` remains 630 ns wide, 180 ns above `tWR`.

### Cycle budget of the write cycle (2 MHz, $t_{\text{CY}} = 500\text{ ns}$, without wait states)

Before/after at the FPGA output (without board delay); only the `pWR*` row and
the leading edge of `MWRT` that depends on it change:

| Time (ns) | T-state | Event | before | after |
|---|---|---|---|---|
| 0 | T1 begins | $\phi$ rises | | |
| 10 | T1 | `pSYNC` high, address and status valid (one `clk` after $\phi$) | | |
| 250 | T1 | $\phi$ falls, `pSTVAL*` low (`tAST` = 240 ns, standard 70) | | |
| 500 | T2 begins | $\phi$ rises | | |
| 510 | T2 | `pSYNC` low, status word remains on `DO` | | |
| 530 | T2 | `DO` changes from the status word to the write data (20 ns after `pSYNC` low) | `tDWR` reference | `tDWR` reference |
| 750 | T2 | $\phi$ falls, `RDY`/`XRDY` are sampled | | |
| **760** | T2 | **`pWR*` low** (second half of T2; `DO` stable for 230 ns, `tDWR` min 50) | 1010 (T3) | **760 (T2)** |
| ≈ 795 (typ.), ≤ 817 (max) | T2 | `MWRT` high (CP-A, rising edge 35 / 57 ns, fitted `U25` = 74LS00) | ≈ 1045 … 1067 | ≈ 795 … 817 |
| 1000 | T3 begins | $\phi$ rises | | |
| **1390** | T3 | **`pWR*` high** (hold 120 ns until the change at 1510 ns) | 1400 | 1390 |
| 1402 … 1448 | T3 | `MWRT` low, CP-A chain 12 … 58 ns after `pWR*` high (fitted `U25` = 74LS00) | same | same |
| 1500 | next T1 | $\phi$ rises; `pHLDA` rises here if `HOLD*` is pending | | |
| **1510** | next T1 | Address, status, and `DO` change (hold after `pWR*` high = **120 ns**), `pSYNC` high | | |

Width of `pWR*` low (without wait state): before 390 ns (1010 … 1400), **after 630 ns** (760 … 1390).
Wait states do not change the start (status after the alignment with the original, Section 5.4):
With one wait state (T1, T2, TW, T3), `pWR*` likewise falls at 760 ns, stays low through
TW, rises at 1890 ns, and the next T1 begins at
2000 ns; the width is 1130 ns (scenario 4d). Before the alignment, `pWR*` fell only
at 1260 ns (after `RDY` high) and was only 640 ns wide.

The cycle length does not change (T1, T2, [TW], T3 of 500 ns each). The simulated
total time of the scenarios rose from 159.075 µs to 163.575 µs only because scenario 4d
(write with one wait state) is new. There is no watchdog in the master; the
testbench watchdog (500 µs) is unaffected. The data-bus turnaround pause of
50 ns (`D_GAP_CLKS = 5` in `main.vhdl`, `min_fd_turnaround`) lies in the read cycle
and is independent of the write hold (unchanged at 50 ns). On a DMA transfer,
`pHLDA` rises with the $\phi$ edge that ends T3; the drivers are then released 120 ns after
`pWR*` high (≥ `tDH` = 100 ns).

### 3a. `tDBAS`: hold time after the read strobe `pDBIN` (status: gating, master fixed)

**Definition (primary source ANSI/IEEE Std 696-1983, IEEE = Institute of Electrical and
Electronics Engineers; FPGA = Field-Programmable Gate Array):**
Table 8, printed page 36 (PDF page 34), entry `tDBAS`:
*"HOLD TIME FOR ADDRESSES AND STATUS AFTER pDBIN LOW"*, **min 50 ns, no maximum**.
The reference edge is the **falling edge of `pDBIN`** (end of the read strobe); the reference is neither
`pSTVAL*` nor `pSYNC`. Sect. 2.7.2 (printed p. 26): address and status remain
stable *"until a specified period after the trailing edge of the data strobe (`pDBIN` in
the read case, `pWR*` in the write case)"*; Fig. 12 (p. 35) shows `A0`–`A23` and `STATUS`
valid until `tDBAS` after `pDBIN` falling. Consequences:

- applies to **all four read-cycle types** (opcode fetch M1, memory read, input,
  interrupt acknowledge; Sect. 2.7.4.1, p. 26) and to every master (permanent or
  temporary/DMA = Direct Memory Access);
- applies **only to address and status**; `DO` is outside this hold (in a read cycle the master
  reads `DI`);
- in a **write cycle**, `tWRASD` applies instead (100 ns after `pWR*` rising, Section 3);
- bus transfer: Table 9 `tDH` (p. 37, Sect. 2.8.2.4.4) concerns the temporary master
  (strobe end until `CDSB*` rising). For the permanent master that releases the bus,
  the standard names only `tSET` (`pHLDA` to `ADSB*`/`SDSB*`/`DODSB*` low, min 0 ns). The
  standard does not state expressly that `tDBAS` continues to apply during the transfer. **Interpretation
  (not a statement of the standard):** address and status should still be present 50 ns after `pDBIN` falling; the monitor counts
  release (Hi-Z or pull-up) as a change.

**Before (master, `s100_master.vhdl` before the fix):** `pDBIN` fell with the rising
$\phi$ edge that ends T3 (time 1510 ns after the start of T1). If a cycle followed without a pause
(T3 directly into T1) or a bus transfer (`pHLDA`) followed, the address changed or was
released in the **same clock**: **hold 0 ns** (simulation BEHAV, STRUCT, TIMING TYP; the
monitor found this in scenario 6a). Without a following cycle, the address remained until the next T1
(measured at least in the 150 ns measurement window).

**After:** `pDBIN` ends `RD_HOLD_NS` = 70 ns before the address change:

| Time (ns after start of T1) | Event | before | after |
|---|---|---|---|
| 10 | T1: `pSYNC` high, address and status valid | | |
| 510 | T2: `pSYNC` low, `pDBIN` high | | |
| 1250 | T3: $\phi$ falls, `DI` is sampled | | |
| **1440** (previously 1510) | T3: **`pDBIN` low** | 1510 | **1440** |
| 1500 | next T1: $\phi$ rises | | |
| 1510 | Address and status change or are released (bus transfer) | hold **0 ns** | hold **70 ns** |

- `pDBIN` is now 930 ns wide instead of 1000 ns (standard `tDB` min 0.9 tCY = 450 ns); the
  data are already sampled at 1250 ns, 190 ns before the strobe end.
- The cycle length (1500 ns) remains. Since the increase
  to 120 ns, `pWR*` and `HOLD_NS` stand at start 760 ns, end 1390 ns, width 630 ns without a wait state.
- `RD_HOLD_NS` = 70 ns instead of 60 ns: In the `HOLD_WC` corner (strobe path 10.4 ns later than the
  address/status lines, not gating) the result is 59.6 ns; 60 ns would have yielded 49.6 ns
  there and therefore 0.4 ns below `tDBAS` (Section 3).
- Measured (monitor `rd_hold_mon`, all gating runs): master min. 70 ns (`HOLD_WC`:
  59.6 ns), client DMA read min. 150 ns (measurement window, no change
  in the window). The standalone testbench `s100-bus-master-fpga/tb_s100_master.vhdl` checks
  the same thing at the master outputs (read without a pause with a changing address, read
  followed by a bus transfer).

**The “about 10 ns” from the PHANTOM\* report** (`s100-bus-client-fpga/docs/sio2-personality.md`)
were not the address hold: the measured quantity `min_edge_after_strobe` in `tb_s100_sio2.vhdl`
(scenario P) is the interval between the strobe end and the **next edge of
`PHANTOM*`** (10 ns in BEHAV and STRUCT, 26 ns in TIMING TYP). It arises because the
master itself changed the address at the strobe end (hold 0 ns) and the single
register stage of the client switches `PHANTOM*` 10 ns later. After the fix, no
run has a `PHANTOM*` edge within `tPOV` = 30 ns after the strobe end.
The strobe hold in `personality_bootrom.vhdl` remains in place by instruction until it has been
measured on the hardware setup.

---

## 4. Component source table (master, client, and CP-A boards)

### 4.1 Level shifters and gates (`sim/models/s100_timing_pkg.vhdl`)

| Component | Parameter | Min (ns) | Typ (ns) | Max (ns) | Conditions | Document, section / table / page | Source URL | Quality |
|---|---|---|---|---|---|---|---|---|
| **SN74LVC245A** (TI) | `tpd` (A↔B) | **1.5** | **3.8** | **6.3** (25 °C: 6.1) | $V_{\text{CC}} = 3.3\text{ V} \pm 0.3\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$ (typ 25 °C), $C_L = 50\text{ pF}$, $R_L = 500\,\Omega$ | TI SCAS218X (Rev. X, Jan 2015), Switching Characteristics, p. 7 | [sn74lvc245a.pdf](https://www.ti.com/lit/ds/symlink/sn74lvc245a.pdf) | Primary (datasheet) |
| **SN74LVC245A** (TI) | `ten` (`OE*`→A/B) | **1.5** | **4.4** | **8.5** (25 °C: 8.3) | as above | TI SCAS218X, p. 7 | [sn74lvc245a.pdf](https://www.ti.com/lit/ds/symlink/sn74lvc245a.pdf) | Primary (datasheet) |
| **SN74LVC245A** (TI) | `tdis` (`OE*`→A/B) | **1.7** | **4.1** | **7.5** (25 °C: 7.3) | as above | TI SCAS218X, p. 7 | [sn74lvc245a.pdf](https://www.ti.com/lit/ds/symlink/sn74lvc245a.pdf) | Primary (datasheet) |
| **SN74ACT245** (TI) / **74ACT245** (onsemi) | `tPLH` / `tPHL` | **1.5** / **1.0** | **4.0** / **4.0** | **8.0** / **9.0** | $V_{\text{CC}} = 5.0\text{ V} \pm 0.5\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$ (typ 25 °C), $C_L = 50\text{ pF}$ (TI and onsemi identical) | TI SCAS452H (Rev. H, Apr 2024), Sect. 5.6, p. 6; onsemi 74ACT245/D (Rev. 0, Mar 2024), AC Char. ACT, p. 5 | [sn74act245.pdf](https://www.ti.com/lit/ds/symlink/sn74act245.pdf), [74act245-d.pdf](https://www.onsemi.com/download/data-sheet/pdf/74act245-d.pdf) | Primary (datasheet) |
| **SN74ACT245** / **74ACT245** | `tPZH` / `tPZL` | **1.5** / **1.5** | **5.0** / **5.5** | **11.0** / **12.0** | as above (envelope in the model: 1.5 / 5.5 / 12.0 ns) | TI SCAS452H, p. 6; onsemi 74ACT245/D, p. 5 | [sn74act245.pdf](https://www.ti.com/lit/ds/symlink/sn74act245.pdf), [74act245-d.pdf](https://www.onsemi.com/download/data-sheet/pdf/74act245-d.pdf) | Primary (datasheet) |
| **SN74ACT245** / **74ACT245** | `tPHZ` / `tPLZ` | **1.0** / **1.5** | **5.5** / **5.0** | **11.0** / **11.0** | as above (envelope in the model: 1.0 / 5.5 / 11.0 ns) | TI SCAS452H, p. 6; onsemi 74ACT245/D, p. 5 | [sn74act245.pdf](https://www.ti.com/lit/ds/symlink/sn74act245.pdf), [74act245-d.pdf](https://www.onsemi.com/download/data-sheet/pdf/74act245-d.pdf) | Primary (datasheet) |
| **SN74HCT32** (TI) | `tpd` (A/B → Y) | — *(not spec.)* | **15** (5.5 V: 13) | **30** (25 °C: 24; 5.5 V: 27 / 22) | $V_{\text{CC}} = 4.5\text{ V}$ (or 5.5 V), $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | TI SCLS064G (Rev. G, Oct 2022), Sect. 5.5, p. 6 | [sn74hct32.pdf](https://www.ti.com/lit/ds/symlink/sn74hct32.pdf) | Primary (datasheet; min = placeholder 1 ns) |
| **74HCT32** (Nexperia) | `tpd` (nA/nB → nY) | — *(not spec.)* | **11** (5 V / 15 pF: 9) | **30** (25 °C: 24; 125 °C: 36) | $V_{\text{CC}} = 4.5\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ (5 V only for 15 pF typ) | Nexperia 74HC_HCT32 (Rev. 10, Apr 2025), Table 7, p. 7 | [74HC_HCT32.pdf](https://assets.nexperia.com/documents/data-sheet/74HC_HCT32.pdf) | Primary (datasheet; min = placeholder 1 ns) |
| **SN74HCT04** (TI) | `tpd` (A → Y) | — *(not spec.)* | **14** (5.5 V: 13) | **25** (25 °C: 20; 5.5 V: 23 / 18) | $V_{\text{CC}} = 4.5\text{ V}$ (or 5.5 V), $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | TI SCLS042F (Rev. F, Oct 2022), Sect. 5.5, p. 6 | [sn74hct04.pdf](https://www.ti.com/lit/ds/symlink/sn74hct04.pdf) | Primary (datasheet; min = placeholder 1 ns) |
| **74HCT04** (Nexperia) | `tpd` (nA → nY) | — *(not spec.)* | **10** (5 V / 15 pF: 8) | **24** (25 °C: 19; 125 °C: 29) | $V_{\text{CC}} = 4.5\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | Nexperia 74HC_HCT04 (Rev. 10, Feb 2024), Table 7, p. 7 | [74HC_HCT04.pdf](https://assets.nexperia.com/documents/data-sheet/74HC_HCT04.pdf) | Primary (datasheet; min = placeholder 1 ns) |
| **SN74HCT02** (TI) | `tpd` (A/B → Y) | — *(not spec.)* | **11** (5.5 V: 10) | **25** (25 °C: 20; 5.5 V: 22 / 18) | $V_{\text{CC}} = 4.5\text{ V}$ (or 5.5 V), $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | TI SCLS065G (Rev. G, Oct 2022), Sect. 5.5, p. 6 | [sn74hct02.pdf](https://www.ti.com/lit/ds/symlink/sn74hct02.pdf) | Primary (datasheet; min = placeholder 1 ns) |
| **74HCT02** (Nexperia) | `tpd` (nA/nB → nY) | — *(not spec.)* | **11** (5 V / 15 pF: 9) | **24** (25 °C: 19; 125 °C: 29) | $V_{\text{CC}} = 4.5\text{ V}$, $T_A = -40\ldots 85\,^\circ\text{C}$, $C_L = 50\text{ pF}$ | Nexperia 74HC_HCT02 (Rev. 9, Feb 2024), Table 7, p. 6 | [74HC_HCT02.pdf](https://assets.nexperia.com/documents/data-sheet/74HC_HCT02.pdf) | Primary (datasheet; min = placeholder 1 ns) |
| **TN0702N3-G** (Microchip / Supertex) | `td(ON)` / `tr` | — | — | **20** / **20** | $T_A = 25\,^\circ\text{C}$, $V_{\text{DD}} = 20\text{ V}$, $I_D = 0.5\text{ A}$, $R_{\text{GEN}} = 25\,\Omega$ (sample) | Microchip DS20005941A (Rev. A, Sep 2020), Sect. 1.0 AC Char. & Fig. 4-1, p. 4 & 8 | [TN0702-20005941A.pdf](https://ww1.microchip.com/downloads/en/DeviceDoc/TN0702-N-Channel-Enhancement-Mode-Vertical-DMOS-FET-Data-Sheet-20005941A.pdf) | Primary (datasheet; min/typ not spec., placeholder in the model) |
| **TN0702N3-G** (Microchip) | `td(OFF)` / `tf` | — | — | **30** / **20** | as above (`t(OFF) = td(OFF) + tf` up to **50 ns**); additionally $C_{\text{ISS}} = 130/200\text{ pF}$, $C_{\text{OSS}} = 70/125\text{ pF}$, $C_{\text{RSS}} = 30/60\text{ pF}$, $R_{\text{DS(ON)}} \le 2.5\,\Omega$ at $V_{\text{GS}} = 3\text{ V}$ | Microchip DS20005941A, Sect. 1.0, p. 3–4 | [TN0702-20005941A.pdf](https://ww1.microchip.com/downloads/en/DeviceDoc/TN0702-N-Channel-Enhancement-Mode-Vertical-DMOS-FET-Data-Sheet-20005941A.pdf) | Primary (datasheet; in a real pass-FET circuit, additional RC rise via the 270-$\Omega$ bus termination or 10-k$\Omega$ pull-up) |

### 4.2 CP-A front-panel components (IMSAI CP-A Rev 4 / Parastream CP-A-R)

| Component | Role in CP-A (`imsai_cp-a.kicad_sch`) | Parameter | Min (ns) | Typ (ns) | Max (ns) | Conditions | Document, section / page | Source URL | Quality |
|---|---|---|---|---|---|---|---|---|---|
| **SN7400N** (TI) | `U25` (original CP-A Rev 4 & repository schematic; 3 stages `U25A/B/C`) | `tPLH` / `tPHL` | — *(not spec.)* | **11** / **7** | **22** / **15** | $V_{\text{CC}} = 5\text{ V}$, $T_A = 25\,^\circ\text{C}$, $R_L = 400\,\Omega$, $C_L = 15\text{ pF}$ | TI SDLS025D (Rev. D, May 2017), Sect. 6.8, p. 8 | [sn7400.pdf](https://www.ti.com/lit/ds/symlink/sn7400.pdf) | Primary (datasheet; min = assumption) |
| **SN74LS00N** (TI) | `U25` under Parastream ECO 24-0001 (replacement for 7400) | `tPLH` / `tPHL` | — *(not spec.)* | **9** / **10** | **15** / **15** | $V_{\text{CC}} = 5\text{ V}$, $T_A = 25\,^\circ\text{C}$, $R_L = 2\text{ k}\Omega$, $C_L = 15\text{ pF}$ | TI SDLS025D (Rev. D, May 2017), Sect. 6.9, p. 8 | [sn74ls00.pdf](https://www.ti.com/lit/ds/symlink/sn74ls00.pdf) | Primary (datasheet; min = assumption) |
| **N8T97B / N8T97N** (Signetics / Philips) | `U24` (`MWRT` driver pin 4→5, `OEa` = GND; original & Parastream NOS) | `tPLH` (`toff`) / `tPHL` (`ton`) | **3** / **3** | **7** / **9** | **12** / **13** | $V_{\text{CC}} = 5.0\text{ V}$, $T_A = 25\,^\circ\text{C}$, $C_L = 50\text{ pF}$, $R_L = 200\,\Omega / 1\text{ k}\Omega$ | Signetics 1977 *Bipolar Microprocessor Data Book*, p. 96–98; Philips 1984 *IC09N TTL Logic Series*, p. 5-51 | [1977_Bipolar_Microprocessor.pdf](https://bitsavers.org/components/signetics/_dataBooks/1977_Bipolar_Microprocessor.pdf), [1984_IC09N_Philips_TTL_Logic_Series.pdf](http://bitsavers.computerhistory.org/components/philips/_dataBooks/1984_IC09N_Philips_TTL_Logic_Series.pdf) | Primary (datasheet) |
| **SN74LS04N** (TI) | `U15` (`sOUT` inverter, not in the critical `pWR*` path) | `tPLH` / `tPHL` | — | **9** / **10** | **15** / **15** | $V_{\text{CC}} = 5\text{ V}$, $T_A = 25\,^\circ\text{C}$, $R_L = 2\text{ k}\Omega$, $C_L = 15\text{ pF}$ | TI SDLS029C (Rev. C, Jan 2004), p. 6 | [sn74ls04.pdf](https://www.ti.com/lit/ds/symlink/sn74ls04.pdf) | Primary (datasheet) |
| **SN74LS367AN** (onsemi) | Comparison value (named in `port-plan.md` 8.4, but the schematic/Parastream use `8T97`) | `tPLH` / `tPHL` | — | **10** / **9** | **16** / **22** | $V_{\text{CC}} = 5.0\text{ V}$, $T_A = 25\,^\circ\text{C}$, $C_L = 45\text{ pF}$, $R_L = 667\,\Omega$ | onsemi SN74LS365A/D (Rev. 8, Jul 2006), AC Char., p. 4 | [SN74LS367AN (Octopart)](https://datasheet.octopart.com/SN74LS367AN-ON-Semiconductor-datasheet-11776308.pdf) | Primary (datasheet, comparison only) |
| **IMSAI CP-A Rev 4** / **Parastream CP-A-R** | Assembly evidence for `U15`/`U24`/`U25` | — | — | — | — | Original BOM: `U25 = SN7400N`, `U24 = N8T97B`, `U15 = SN74LS04N`; ECO 24-0001 permits `U25 = 74LS00` | IMSAI CP-A Reference Manual p. 4-16/4-17; Parastream ECO 24-0001 (29 August 2024); repository `imsai_cp-a/imsai_cp-a.kicad_sch` | [IMSAI CP-A Manual](https://www.parastream.com/downloads/support3rd/IMSAI%20CP-A%20Reference%20Manual.pdf), [ECO 24-0001](https://www.parastream.com/imsai/library/eco/pdf/ECO%2024-0001.pdf), [Parastream CP-A-R](https://www.parastream.com/imsai/boards/cp-a-r.aspx) | Secondary (manual/ECO) + repository netlist |

### 4.3 FPGA `XC7A15T-1CSG324C` on Trenz `TE0725-04-21C-1-A` (`sim/models/fpga_pad_delays_pkg.vhdl`)

The committed package holds the measured data-pad delays from the Vivado 2022.2
run on 22 December 2026 after the bus-enable change. Master input buffer
0.231 / 0.8695 / 1.508 ns, master output buffer 1.212 / 2.4635 / 3.715 ns,
client input buffer 0.224 / 0.8715 / 1.519 ns, client output buffer
1.219 / 2.4905 / 3.762 ns. Typical is the
arithmetic mean and was not measured. The table below is the DS181 datasheet
source. Its placeholder minimum and typical values are not the committed
package.

The device and speed grade are uniquely documented in the repository (`README.md`,
`s100-bus-client/docs/port-plan.md` Sect. 2, both XDC files,
`vivado/README.md`) and agree with the Trenz product page:
**`XC7A15T-1CSG324C`** (Artix-7, speed grade **`-1`**, Commercial `0..85 °C`,
$V_{\text{CCINT}} = 1.0\text{ V}$, banks 34/35 at `3.3 V` / `LVCMOS33`).

**Important:** DS181 gives only **worst-case maximum values** for Artix-7
(slow process corner, worst voltage/temperature) — **no min or
typ values** and **no internal routing delay**. Reliable min/max values
including routing are available only from a real Vivado run (`vivado/run_vivado.sh`).

| Parameter | Meaning | Min (ns) | Typ (ns) | Max (ns) | Conditions (`-1`, 1.0 V) | Document, table / page | Source URL | Quality |
|---|---|---|---|---|---|---|---|---|
| `TIOPI` (`LVCMOS33`) | IBUF cell: pad → I pin (without fabric routing) | — *(placeholder 0.50 ns)* | — *(placeholder 1.00 ns)* | **1.41** | `XC7A15T-1`, `LVCMOS33` (all drive/slew), HR bank, worst case | AMD/Xilinx DS181 (v1.27.1, 3 Jul 2024), Table 17 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer), [Farnell Mirror DS181 v1.25](https://www.farnell.com/datasheets/2714338.pdf) | Primary (datasheet max; min/typ placeholder; routing not included!) |
| `TIOOP` / `TIOTP` (`LVCMOS33_F12`) | OBUF / 3-state: O/T pin → pad (`SLEW FAST DRIVE 12`, client strobes & enables) | — *(placeholder 1.50 ns)* | — *(in the model as `tp`: 2.93)* | **2.93** / **2.95** | `XC7A15T-1`, `LVCMOS33`, FAST, 12 mA | AMD/Xilinx DS181 (v1.27.1), Table 17 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primary (datasheet max; min placeholder) |
| `TIOOP` / `TIOTP` (`LVCMOS33_S12`) | OBUF / 3-state: Vivado default for `LVCMOS33` without `SLEW`/`DRIVE` | — | — | **3.46** / **3.48** | `XC7A15T-1`, `LVCMOS33`, SLOW, 12 mA | AMD/Xilinx DS181 (v1.27.1), Table 17 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primary (datasheet max) |
| `TIOOP` / `TIOTP` (`LVCMOS33_S8`) | OBUF / 3-state (SLOW, 8 mA; conservative `mx` in the model) | — | — | **3.90** / **3.91** | `XC7A15T-1`, `LVCMOS33`, SLOW, 8 mA (S4 would be 4.18 / 4.20 ns) | AMD/Xilinx DS181 (v1.27.1), Table 17 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primary (datasheet max) |
| `TBCCKO_O` / `TBGCKO_O` | Global Clock Buffer (`BUFG` / `BUFGCTRL`) I0 → O | — | — | **0.10** | `XC7A15T-1`, 1.0 V | AMD/Xilinx DS181 (v1.27.1), Table 32 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primary (datasheet max) |
| `TCKSKEW` | Global Clock Tree Skew (`XC7A15T`) | — | — | **0.26** | `XC7A15T-1`, 1.0 V (worst case between I/O flip-flops) | AMD/Xilinx DS181 (v1.27.1), Table 36 | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primary (datasheet max) |
| `TICKOF` / `TICKOFFAR` | Clock input → output pin via OUTFF without MMCM/PLL (`SSTL15` FAST) | — | — | **6.61** / **6.61** | `XC7A15T-1`; converted to `LVCMOS33_F12`: $6.61 + (2.93 - 1.45) = 8.09\text{ ns}$ (`S12`: $8.62\text{ ns}$; `S8`: $9.06\text{ ns}$) | AMD/Xilinx DS181 (v1.27.1), Tables 39 & 40 (cf. `port-plan.md` 8.2) | [AMD DS181 v1.27.1](https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer) | Primary (datasheet max; conversion derived) |
| TE0725 100 MHz oscillator | Frequency tolerance (`CLIENT_PPM` in `run_cosim.sh`) | — | — | **±100 ppm** *(assumption)* | The Trenz TRM names 100 MHz but gives no ppm figure; to be checked in the schematic `SCH-TE0725-04-21C-1-A.pdf` (not in the repository) | Trenz Wiki `TE0725 TRM` & product page `TE0725-04-21C-1-A` | [TE0725 TRM](https://wiki.trenz-electronic.de/display/PD/TE0725+TRM), [TE0725-04-21C-1-A](https://www.trenz-electronic.de/en/FPGA-Module-with-AMD-Artix-7A15T-1C-2-x-50-Pin-Header-3.5-x-7.3-cm/TE0725-04-21C-1-A) | Assumption (TRM without ppm value) |

---

## 5. CP-A chain (`pWR*` → `MWRT`): circuit analysis and margin calculation

### 5.1 Verified signal chain (4 stages instead of the 3 previously assumed)

From the netlist export of `imsai_cp-a/imsai_cp-a.kicad_sch` (cross-checked
against the IMSAI CP-A Rev 4 Reference Manual p. 4-16/4-17 and Parastream ECO
24-0001), `pWR*` (S-100 pin 77, net `/~{PWR}`) passes through to `MWRT` (S-100 pin
68, net `/MWRITE`) **four** gate/driver stages — not three, as previously assumed in
`port-plan.md` 8.4 and `s100_timing_pkg.vhdl`:

1. **Stage 1 — `U25A`** (pins 1, 2 → pin 3, `/WR_OR_DEP`): `NOT (pWR* AND ~DEPOSIT)`
   - when `pWR*` rises (end of the write pulse): output falls → `tPHL`
   - when `pWR*` falls (start of the write pulse): output rises → `tPLH`
2. **Stage 2 — `U25B`** (pins 4, 5 → pin 6, `/~{MEM_WR}`): `NOT (/WR_OR_DEP AND /~{SOUT})`
   - when `pWR*` rises: output rises → `tPLH`
   - when `pWR*` falls: output falls → `tPHL`
3. **Stage 3 — `U25C`** (pins 9, 10 → pin 8, `/MWRITE_A`, wired as an inverter): `NOT /~{MEM_WR}`
   - when `pWR*` rises: output falls → `tPHL`
   - when `pWR*` falls: output rises → `tPLH`
4. **Stage 4 — `U24`** (`N8T97`, pin 4 `I2` → pin 5 `O2a`, `OEa` pin 1 at GND, non-inverting): `/MWRITE` = `MWRT`
   - when `pWR*` rises: output falls → `tPHL` (`ton`)
   - when `pWR*` falls: output rises → `tPLH` (`toff`)

*Note on `U15` (`74LS04`):* `U15` inverts `sOUT` → `/~{SOUT}` for `U25B`
pin 5. Because `sOUT` is already stable in T1 (at least 500 ns before `pWR*` in T3),
`U15` is **not** in the time-critical `pWR* → MWRT` path.

**Verification status of the components:**
- **Verified (repository schematic + original manual + Parastream website):**
  `U24 = N8T97B/N` (Signetics NOS), `U15 = 74LS04`, circuit topology with 3
  NAND stages in `U25` + `U24`.
- **Two real assembly variants for `U25`:** Original CP-A Rev 4 and
  `imsai_cp-a.kicad_sch` use **`SN7400N`** (variant A). Parastream, however,
  lists **ECO 24-0001** as active on the product page, according to which currently
  delivered boards/kits may be fitted with **`SN74LS00N`** instead of `7400`
  (variant B). On 21 December 2026 the fitted CP-A was inspected: `U25` is marked
  74LS00. The hold-time calculation for this machine therefore uses variant B,
  maximum 58 ns at 25 °C. The repository schematic still names `U25` as `SN7400N`.
  `U24` was not re-read in that inspection; the calculation keeps `U24` = N8T97.
- **Not documented in the datasheet (assumption):** Neither `SN7400` nor `SN74LS00` specifies
  a minimum propagation delay. For min, **3 ns per
  NAND stage** is assumed conservatively ($3 \times 3 + 3 = 12\text{ ns}$).

### 5.2 Calculation (min / typ / max)

**Hold-critical edge `pWR* ↑ → MWRT ↓`** (chain: `tPHL(U25A) + tPLH(U25B) + tPHL(U25C) + tPHL(U24)`):

- **Variant A (`3 × SN7400 + N8T97`, repository schematic & original CP-A Rev 4):**
  - Min (assumption 3 ns/gate + 3 ns 8T97): $3 + 3 + 3 + 3 = \mathbf{12\text{ ns}}$
  - Typ (datasheet): $7 + 11 + 7 + 9 = \mathbf{34\text{ ns}}$
  - Max (datasheet, 25 °C): $15 + 22 + 15 + 13 = \mathbf{65\text{ ns}}$
  - *(Rising edge `pWR* ↓ → MWRT ↑`: typ $11+7+11+7 = \mathbf{36\text{ ns}}$, max $22+15+22+12 = \mathbf{71\text{ ns}}$.)*
- **Variant B (`3 × SN74LS00 + N8T97`, Parastream ECO 24-0001):**
  - Min (assumption 3 ns/gate + 3 ns 8T97): $3 + 3 + 3 + 3 = \mathbf{12\text{ ns}}$
  - Typ (datasheet): $10 + 9 + 10 + 9 = \mathbf{38\text{ ns}}$
  - Max (datasheet, 25 °C): $15 + 15 + 15 + 13 = \mathbf{58\text{ ns}}$
  - *(Rising edge `pWR* ↓ → MWRT ↑`: typ $9+10+9+7 = \mathbf{35\text{ ns}}$, max $15+15+15+12 = \mathbf{57\text{ ns}}$.)*
- **Variant C (`3 × SN74LS00 + SN74LS367A`, comparison value for an LS replacement of U24):**
  - Typ: $10 + 9 + 10 + 9 = \mathbf{38\text{ ns}}$; max: $15 + 15 + 15 + 22 = \mathbf{67\text{ ns}}$.

*Additional risk from bus capacitance & temperature:* The TTL maximum values apply at
$T_A = 25\,^\circ\text{C}$ and $C_L = 15\text{ pF}$ (`U25`) or $50\text{ pF}$
(`U24`). On a fully populated S-100 backplane (typ. 100–200 pF) and at a
case temperature of 50–70 °C, the real delay may be a few nanoseconds
higher still. Notably, even in the typ case (34–38 ns), the
original IMSAI CP-A exceeds the IEEE 696-1983 limit `tWRMR ≤ 30 ns`.

### 5.3 Effect on MWRT hold and back-to-back margin at the master

The master (`s100_master.vhdl`) raises `pWR*` `HOLD_NS` before the end of T3. In a
back-to-back write cycle (`ST_T3 → ST_T1`), address `A[15:0]` and data
`DO[7:0]` change exactly `HOLD_NS` after `pWR* ↑` (without strobe/data skew). The monitor requires
`T_MEM_HOLD = 10 ns` after the falling `MWRT` edge. Margin = `HOLD_NS − t_CPA`.

| Variant (`pWR* ↑ → MWRT ↓`) | CP-A min / typ / max | Margin at `HOLD_NS = 60 ns` (old) | Margin at **`HOLD_NS = 120 ns`** (calculation) | simulated (`b2b_ad_margin`, corner `MIN`/`TYP`/`MAX`) | Margin above `T_MEM_HOLD` (max case) |
|---|---|---|---|---|---|
| Assumption `CPA_ASSUMED` | 40 ns fixed | +20 ns | +80 ns | in all gating runs: 80 ns | +70 ns |
| **Variant A: `3 × SN7400 + N8T97` (repository/original)** | 12\* / 34 / 65 ns | +48 / +26 / **−5 ns (FAIL)** | **+108 / +86 / +55 ns** | **108 / 86 / 55 ns** (`CPA_MODE=CORNER`) | **+45 ns** |
| **Variant B: `3 × SN74LS00 + N8T97` (ECO 24-0001)** | 12\* / 38 / 58 ns | +48 / +22 / +2 ns | **+108 / +82 / +62 ns** | **108 / 82 / 62 ns** (`CPA_MODE=CORNER_LS`) | **+52 ns** |
| Variant C: `3 × SN74LS00 + SN74LS367A` (comparison) | — / 38 / 67 ns | — / +22 / −7 ns | — / +82 / +53 ns | not simulated | +43 ns |

*\* Min includes the assumption of 3 ns per `7400`/`74LS00` stage (not specified in the datasheet).*

**After the increase to `HOLD_NS` = 120 ns:** `pWR*` rises at 1390 ns; address and
data still change at 1510 ns. The back-to-back margin is `HOLD_NS − t_CPA`,
that is, 10 ns larger than at 110 ns. The `MWRT` pulse is about 630 ns wide.

In the pessimistic corner `HOLD_WC` (strobe 10.4 ns later than the data lines),
the remaining margin is **+44.6 ns** (A, max) and **+51.6 ns** (B, max). The finding runs
`HOLD_WC` and `SETUP_WC` with the CP-A corner pass in the last run. The status word
remains on `DO` for two clocks after `pSYNC`. The client RAM waits two clocks after synchronized
`MWRT` before it writes, and it applies the boot overlay mask from the FPGA clock
at that decision.

### 5.4 Width of `pWR*` against `tWR`: `pWR*` begins in the second half of T2

**Standard (IEEE 696-1983, Table 8, p. 36, checked against the scan):** `tWR` (`pWR*` low pulse width)
min $0.9\,t_{\text{CY}}$ = **450 ns**; `tWRASD` min $0.2\,t_{\text{CY}}$ = **100 ns**;
`tDWR` (setup: `DO` valid before `pWR*` low) min $0.1\,t_{\text{CY}}$ = **50 ns**;
`tSTWR` (`pSTVAL*` low to `pWR*` low) min **30 ns**; `tWRSY` (`pWR*` high to
`pSYNC` high) min 0 ns. `tWR + tWRASD = 1.1 tCY` does not fit in one T-state, so the
strobe must begin before T3. On wait states (Sect. 2.7.5.2, p. 26, and 2.7.3, p. 26):

> *"The write strobe is asserted true by the master after a minimum specified time
> from the assertion of the status valid strobe. It is held true during any inserted
> wait states and returns to the false state shortly before the address, status, and
> data buses are allowed to change."* and *"Data output, address, status, and the read
> and write strobes are held stable during wait states."*

**Implementation (`s100_master.vhdl`):** `pWR*` falls in every write cycle on the falling
$\phi$ edge of T2 (760 ns after the start of T1, 250 ns after `pSYNC` falling), **regardless**
of whether `RDY`/`XRDY` are high or low on that edge. `RDY`/`XRDY` are sampled on
the same edge; if either is low, a wait state (TW) follows, and `pWR*` stays
low through all TW. It is never released and asserted again. It rises such that
address and data are still held for 120 ns. Without a wait state: start 760 ns, end 1390 ns, width
**630 ns**; with *n* wait states, width 630 ns + *n* · 500 ns. `DO` has carried the
write data since 530 ns (20 ns after `pSYNC` falling), and therefore before the start of `pWR*` even
in a wait-state cycle (`tDWR`: 230 ns instead of min. 50 ns). The latest permitted start for
a 450 ns width would be 940 ns (440 ns after the start of T2).

| Quantity | Standard | before | after (measured, min. over all 60 gating TIMING runs) | Margin |
|---|---|---|---|---|
| `tWR` width of `pWR*` (master) | 450 ns | 390 ns (−60 ns, finding) | **630 ns** | **+180 ns** |
| `tWR` width of `pWR*` (DMA, client, unchanged) | 450 ns | 469 ns | 469.1 ns (`TYP`, ppm = 2000) | +19 ns |
| `tDWR` `DO` stable before `pWR*` (master / DMA) | 50 ns | not checked (≈ 500 ns) | 219.6 ns / 468.6 ns (`SETUP_WC`) | +170 ns / +419 ns |
| `tSTWR` `pSTVAL*` to `pWR*` (master) | 30 ns | not checked (760 ns) | 510 ns | +480 ns |
| `tWRASD` hold after `pWR*` high (master / DMA) | 100 ns | 110 / 129.7 ns | 120 / 129.7 ns (`HOLD_WC`: 109.6 / 119.6 ns) | +20 / +29.7 ns |
| Start of `pWR*` after `pSYNC` falling | | 500 ns | 250 ns (with and without wait state) | |

**Wait state (scenario 4d, and 4a with three wait states):** `pWR*` falls exactly once,
250 ns after `pSYNC` falls (that is, at 760 ns after the start of T1, as without a wait
state), is already low on the first wait-state clock (`PWAIT` rises), stays low through the
wait state, is 1130 ns wide, and rises 1380 ns after `pSYNC` falling (cycle
2000 ns long, end at 1890 ns after the start of T1). The monitor `wr_setup_mon` reports
every second falling edge in the same cycle, a start outside 250 ns ± 40 ns
after `pSYNC` falling, `pWR*` still high on the first wait-state clock, and `pWR*` high
while `PWAIT` is high.

Timeline from the start of T1 (ns), master FPGA output, without board delay:

| Event | without wait state | one wait state, before | one wait state, **now** |
|---|---|---|---|
| `pSTVAL*` low | 250 | 250 | 250 |
| `DO` and `pSYNC` low | 510 | 510 | 510 |
| `pWR*` low | 760 | 1260 | **760** |
| `pWR*` high | 1390 | 1900 | 1890 |
| `MWRT` low (CP-A, 12 … 58 ns after `pWR*` high, fitted `U25` = 74LS00) | 1402 … 1448 | 1912 … 1958 | 1902 … 1948 |
| next T1, address/`DO` change | 1500 / 1510 | 2000 / 2010 | 2000 / 2010 |
| Width of `pWR*` | 630 | 640 | **1130** |

**Alignment with the original and the standard (decision after the research report):**
The original IMSAI processor board (MPU-A) routes `/WR` of the 8080A to pin 77 only through a
bus driver (8T97). According to the manufacturer texts (Intel MCS-80 User's Manual
1977, National Series 8000 Handbook 1978, INS8080A Sect. 3.2.6.2), `/WR` falls on the
rising $\phi_1$ edge of the state after T2 and stays low through all inserted wait
states. IEEE 696-1983 Sect. 2.7.5.2 (printed page 26) requires the same
("held true during any inserted wait states"). The master now follows both; it
no longer starts the strobe only after `RDY` goes high. Source and derivation:
`internal/imsai-pwr-wait-state.md` in the project store (research report, 20 December 2026).

**CP-A:** The CP-A reads `pWR*` only as a level at the `MWRT` gate `U25A` and at the mode pin
of the output latch `U5` (8212); no wait/XRDY logic reads `pWR*`. With wait states,
only the **falling** edge of `pWR*` (and therefore the leading edge of
`MWRT`) shifts forward by up to 500 ns per wait state. The rising edge remains
120 ns before the change of address and data. The CP-A behavior is derived from documents
(redrawn schematic, datasheets, research report) and from simulation, and has
**not been measured on a real CP-A**.

**Abbreviations:** IEEE = Institute of Electrical and Electronics Engineers (standard 696-1983
for the S-100 bus); IMSAI = manufacturer of the IMSAI 8080; MPU-A = IMSAI processor board;
CP-A = IMSAI front panel (Control Panel A); MWRT = Memory Write (S-100 pin 68); RDY, XRDY =
Ready lines (pin 72, pin 3); DMA = Direct Memory Access (bus transfer to the client).

**Remaining deviation from the standard:** The master samples `RDY` on the falling $\phi$ edge,
earlier than the standard (“rising edge of $\phi$ in T2”), with more than the required
`tRDYφ` of 70 ns. This is unchanged. The wording of the standard on wait states
has been met since the alignment.

---

---

## 6. Storage location for local standard and datasheet PDFs

Copyrighted documents such as `IEEE_696_1983.pdf` do **not** belong
in the Git repository. They are stored locally in `docs/references/`; `.gitignore` contains
`docs/references/*` and `!docs/references/README.md`, so that only
`docs/references/README.md` (file names and download URLs) is versioned. In the
repository itself, this source list remains, with exact URLs, table/page references,
and extracted characteristic values.

---

## 7. Note on the FPGA input buffer (`IBUF`)

`MASTER_IBUF` and `CLIENT_IBUF` are the data-pad minimum and maximum from the
Vivado 2022.2 run on 22 December 2026. Master input buffer 0.231 ns to 1.508 ns.
Client input buffer 0.224 ns to 1.519 ns. Typical is the arithmetic mean and was
not measured. Clock-pin input-buffer delays are not included. The values include
no routing after the buffer and no clock tree.
