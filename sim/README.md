# S-100 co-simulation (`sim/`)

`./sim/run_cosim.sh` runs the master board, the client board, the backplane, the
CP-A MWRT gate and some slave devices in one VHDL-2008 testbench with the
open-source simulator [nvc](https://github.com/nickg/nvc) (developed with 1.23.1).

Stages: `BEHAV` (behavioural board wrappers), `STRUCT` (wrappers generated from the
KiCad netlists), `TIMING` (structural plus delay models, see below).

## Tools

| Tool | Needed for | Notes |
|---|---|---|
| `nvc` >= 1.23 | all stages | Not in Ubuntu 24.04 apt. Build the release tarball (`./configure && make && sudo make install`, needs `llvm-dev flex bison libffi-dev zlib1g-dev libzstd-dev pkg-config`). |
| `python3` | generator | standard library only |
| `kicad-cli` | netlist export in `sim/board_gen/gen_board.py` | The schematics use file format version 20260306, which needs KiCad 10 (Ubuntu: `ppa:kicad/kicad-10.0-releases`, package `kicad`). KiCad 7 from Ubuntu 24.04 cannot read them. |

## Calling it

```bash
./sim/run_cosim.sh                       # everything (generator + all stages)
./sim/run_suite.sh                       # netlist rules, parser test, GHDL benches, then co-simulation
KICAD_CLI=/opt/kicad/bin/kicad-cli ./sim/run_cosim.sh   # explicit kicad-cli
./sim/run_cosim.sh --no-export           # reuse sim/board_gen/*_netlist.xml, no kicad-cli
./sim/run_cosim.sh --no-gen              # reuse the generated *_board_struct.vhdl too
```

`kicad-cli` is looked up in this order: `$KICAD_CLI`, `kicad-cli` on `PATH`, the macOS
app bundle. The generated files in `sim/board_gen/` (`*_netlist.xml`,
`*_board_struct.vhdl`) are git-ignored. With `--no-export` they must already exist
(copy them from a machine with KiCad); the XML can then be stale against the
schematics, the script prints a warning.

Further options: `--stage BEHAV|STRUCT|TIMING` (one stage), `--no-sweep` (TIMING with
the TYP corner only, for quick checks), `--strict` (the findings below become gating),
`--verbose`. Exit code 0 means every gating run passed; the findings only change it
with `--strict`. A final verdict needs the
`COSIM RESULT [stage]: PASS` line, not only the simulator exit code, because nvc
exits 0 after an error-severity assert unless `--exit-severity=error` is given (the script does).

## What the TIMING stage runs

| Axis | Values |
|---|---|
| Delay corner (`CORNER`) | `TYP`, `MIN`, `MAX`, `SETUP_WC`, `HOLD_WC` (gating) |
| Client clock phase (`CLIENT_PHASE_PS`) | 0 to 9 ns in 1 ns steps against the master clock |
| Client clock offset (`CLIENT_PPM`) | -100, +100 (assumed oscillator tolerance), -2000, +2000 |
| CP-A delay (`CPA_MODE`) | `ASSUMED` = 40 ns (gating); `CORNER` = 12 / 34 / 65 ns (finding runs, 3x7400+8T97); `CORNER_LS` = 12 / 38 / 58 ns (finding runs, 3x74LS00+8T97, ECO 24-0001) |

Delay data (`sim/models/s100_timing_pkg.vhdl`, full source table and derivations in
`sim/docs/timing-sources.md`): 74LVC245A from TI SCAS218X and 74ACT245 from TI
SCAS452H / onsemi 74ACT245/D (min/typ/max); 74HCT04/32/02 typ and max from TI
(**min is a placeholder of 1 ns**); TN0702N3-G max `td(OFF)` = 30 ns from Microchip
DS20005941A (**min/typ are placeholders**); CP-A `CPA_MWRT` typ/max calculated from
TI SN7400 + Signetics N8T97 (**min partially placeholder**; `CPA_ASSUMED` = 40 ns
stays the default until measured); FPGA pad delays in
`sim/models/fpga_pad_delays_pkg.vhdl` are the data-pad minimum and maximum from
the Vivado 2022.2 run. Typical is the arithmetic mean of those two and was not
measured. Clock-pin input-buffer delays are not included. Clock-tree insertion
delay and fabric routing are not included. `SETUP_WC` and `HOLD_WC` mix min and max per path role
(data and enables vs. strobes, disable and CP-A) to maximise the skew between them.

Every monitor must make a minimum number of measurements (`COV_MIN_*` in
`tb/tb_s100_system.vhdl`); otherwise the run fails with `COVERAGE FAIL`. A monitor
that never triggers can therefore no longer pass silently.

## Ownership, configuration and netlist safety

Abbreviations: OE = output enable of a level translator; OC = open collector;
FPGA = Field Programmable Gate Array; J5 = client expansion header; TVS =
transient-voltage suppressor; PTC = positive-temperature-coefficient fuse;
MWRT = memory-write strobe; CP-A = IMSAI front panel.

`gen_board.py` fails unless the master, client and adapter netlists still have
an OE pull-up on every FPGA-driven translator enable, the master U10 pull-downs,
the J5 220 ohm series resistors, TVS diodes and PTC fuses, the adapter OE
pull-up, no client driver on MWRT, and the unchanged OC topology.
`test_netlist_rules.py` removes or rewires each of those parts and requires the
checker to report the fault.

`tb_s100_system.vhdl` and `tb_s100_sio2.vhdl` count strong drivers on every
push-pull S-100 line, event-driven. A second strong driver fails even when both
sides drive the same level. IEEE 696 Table 9 `tOV` (overlap time) allows both
masters to drive `pSYNC`, `pDBIN` and `pWR*` together during the hand-over and
give-back window. Hand-over lasts from pHLDA (hold acknowledge) rising until
CDSB* (control-output disable) falls. Give-back stays open while the client still drives the control lines after
pHLDA falls, for at most 340 ns. `tOV` is a minimum: the benches fail a
give-back overlap shorter than 200 ns. A second strong driver on those lines
outside the hand-over and give-back windows still fails.
The board models also count drivers on the shared
FPGA data and address nets, require OC FPGA pins to be only `0` or released,
and require transmit enables to stay inside the ownership window, including
client `F_D` receive/transmit exclusion.

`tb_s100_config.vhdl` holds both FPGAs unconfigured: clocks low, FPGA pins
disconnected, translators held off only by the pull-ups. Master PHI and CLOCK
must stay low, and address, data, strobes and J5 must stay undriven.

`tb_harmful_neg.vhdl` is a negative test. EXP means an expansion-header pin.
`DI_SAME`, `ADDR_SAME`, `CTL_SAME`
and `JP1_CPA` must each stop with `NEG: second strong driver`. `J5_SAME`,
`J5_FPGA_SAME`, and `J5_FPGA_PORT_SAME` must stop with
`NEG: second strong driver on J5 EXP12`. `J5_FPGA_CONN` must stop with
`NEG: FPGA versus connector fight on J5 EXP0`. A clean pass of those runs
fails `run_cosim.sh`.

`tb_safety_neg.vhdl` forces one illegal board condition per run.
`OC_MASTER` and `OC_CLIENT` drive an open-collector FPGA pin to `1`.
`WIN_MASTER` and `WIN_CLIENT` turn a transmit enable on outside its ownership
window. `FD_MASTER` and `FD_CLIENT` put two strong drivers on an FPGA data net.
`tb_s100_config.vhdl` generics `CFG_OE` and `CFG_PHI` turn a translator on and
drive PHI high during the configuration window. Each of those runs must fail
on the matching assert.

`CTL_LATE` waits until a DMA (direct memory access) give-back has finished and 300 ns have passed, so
the 200 ns `tOV` window has closed, then drives `pSYNC` at the same level the
master is driving. That run uses the stage requested on `run_cosim.sh`
(`BEHAV`, `STRUCT`, or `TIMING`) and must stop with `second strong driver on pSYNC`.

The client holds the control lines for 27 clocks (270 ns) after FPGA pHLDA
falls, so the measured bus overlap stays at least the IEEE 696 Table 9 `tOV`
minimum of 200 ns at 2 MHz. The master drives again when pHLDA falls, so that
hold is the overlap. `TIMING HOLD_WC` and `TIMING HOLD_WC CPA_MODE=CORNER`
are gating runs. A second strong driver on `pSYNC` fails the default suite.

`tb_s100_system.vhdl` also runs these checks:

- Scenario 8: HOLD* (hold request) while the master is halted. The bench
  pulls HOLD* because a halted master cannot run the `OUT` that starts
  client DMA (direct memory access).
- Scenario 9: HOLD* while XRDY (the external ready line) is low. pHLDA
  must stay low until the wait state ends.
- Scenario 10: ADSB* (address disable), SDSB* (status disable), CDSB*
  (control disable) and DODSB* (data-out disable) each release the matching
  master drivers. This master drops its shared bus enable when ADSB*,
  SDSB* or CDSB* is low, so pDBIN and the status lines float to the
  terminator. The external device model drives DI (data in) only for a
  strongly driven strobe, not for that floating high.
- `CLIENT_DMA=false`: the default client image ignores the DMA ports and
  does not assert HOLD*. `run_cosim.sh` runs this once per requested stage.
- Control-line float: pSYNC, pDBIN and pWR* may be driven by neither
  master for at most 40 ns during a client take-over or give-back. With the
  placeholder pad delays, TIMING MAX measured 21.61 ns on take-over and no
  give-back float, because the master drives again before the client
  releases. The 40 ns limit was set before the measured pad delays. The
  timing co-simulation with the measured pad delays passed that gate. The
  take-over float was not remeasured.

JP1 (the master MWRT jumper) closed against the CP-A is already the
`JP1_CPA` negative run.

Not done on this machine: board commissioning, and measurement of the CP-A
MWRT delay, translator overlap current, and J5 series resistance. Those
placeholders stay until the boards are measured. `vivado/README.md` is the
owner checklist.

## Gating checks: IEEE 696 limits

The verdict at the end of `run_cosim.sh` lists **gating checks** and **findings**
separately. These monitors in `tb/tb_s100_system.vhdl` gate (ANSI/IEEE Std 696-1983
Table 8, printed page 36, at 2 MHz; the PDF location is in `../docs/references/README.md`):

| Constant | Limit | Check |
|---|---|---|
| `T_IEEE_TAST` (tAST) | 70 ns | address stable before `pSTVAL*` low (master cycles) |
| `T_IEEE_TSTDB` (tSTDB) | 20 ns | `pSTVAL*` low before `pDBIN` high (master cycles) |
| `T_IEEE_TAPHI` (tAphi) | 80 ns | address stable before the rising edge of phi that ends T1 (master and DMA) |
| `T_IEEE_TWRASD` (tWRASD) | 100 ns | address, all status lines and DO stay valid after `pWR*` rising, **every** write cycle (memory, I/O, DMA) |
| `T_IEEE_TDBAS` (tDBAS) | 50 ns | address (`A[15:0]`) and all status lines stay valid after `pDBIN` falls, **every** read type cycle (memory read, M1 fetch, input, interrupt acknowledge; master and DMA); releasing a line counts as a change; monitor `rd_hold_mon`; master 70 ns |
| `T_IEEE_TWR` (tWR) | 450 ns | `pWR*` low pulse width, **every** write cycle (master and DMA); master 630 ns without wait state (1130 ns with one), DMA 469 ns |
| `T_IEEE_TDWR` (tDWR) | 50 ns | DO stable before `pWR*` falls, and `pSYNC` already low (DO carries the status word while `pSYNC` is high); every write cycle |
| `T_IEEE_TSTWR` (tSTWR) | 30 ns | `pSTVAL*` low before `pWR*` low (master cycles only) |
| one `pWR*` fall per cycle | - | a second falling edge of `pWR*` before the next `pSYNC` rising (strobe dropping in a wait state) is an error |
| `pWR*` start (IEEE 696 2.7.5.2) | 250 ns +- 40 ns | master writes: `pWR*` falls 250 ns after `pSYNC` fell (falling `phi` edge of T2), with and without wait states; already low when `PWAIT` rises (first wait-state clock edge); not released while `PWAIT` is high |
| `T_DMA_ADDR_BEFORE_PSYNC` | 80 ns | DMA address stable before `pSYNC` rising; **project limit**, no IEEE 696 entry (tAphi refers to phi) |

The former limit of 200 ns (address stable before `pSYNC` falling) had no documented
source and was stricter than the standard; it was replaced by tAphi. The measured value
stays visible (`min_addr_setup_before_psync_fall` about 490 ns, `min_aphi` 410 ns at the
slowest corner). Details and the full old/new table: `docs/timing-sources.md` section 2.

### Write strobe of the master (`HOLD_NS = 120 ns`, `pWR*` starts in T2)

Abbreviations: IEEE = Institute of Electrical and Electronics Engineers (standard 696-1983
for the S-100 bus); IMSAI = maker of the IMSAI 8080; MPU-A = the IMSAI processor card;
CP-A = the IMSAI front panel (Control Panel A); MWRT = memory write, S-100 pin 68;
RDY, XRDY = ready lines (pins 72 and 3); TW = wait state; DMA = direct memory access
(the client FPGA borrows the bus).

`s100-bus-master-fpga/s100_master.vhdl` (one file for the simulation and the real
master FPGA) lowers `pWR*` at the falling `phi` edge of T2 in every write cycle, whether
or not RDY or XRDY is low, keeps it low through all wait states TW and releases it
so that the hold after `pWR*` rises is `HOLD_NS`. Address,
status and data change 120 ns after `pWR*` rises (100 ns tWRASD plus two 10 ns `clk`
cycles). Timeline of a write without wait state (ns after the start of T1, no board delays):

| Time | State | Event | before | after |
|---|---|---|---|---|
| 10 | T1 | `pSYNC` high, address and status valid | | |
| 250 | T1 | `pSTVAL*` low | | |
| 510 | T2 | `pSYNC` low, status word stays on DO | | |
| 530 | T2 | DO changes from status word to write data (20 ns after `pSYNC` fell) | | |
| 750 | T2 | `phi` falls, RDY/XRDY sampled | | |
| **760** | T2 | **`pWR*` low** (tDWR: DO stable 230 ns, minimum 50) | 1010 (T3) | **760 (T2)** |
| 1390 | T3 | `pWR*` high | 1400 | 1390 |
| 1402 ... 1448 | T3 | `MWRT` low (CP-A 12 ... 58 ns after `pWR*` high, fitted `U25` = 74LS00) | same | same |
| 1510 | next T1 | address, status and DO change (120 ns hold) | same | same |

Without wait state `pWR*` is **630 ns** wide, 180 ns above tWR (450 ns); the
latest start that would still give 450 ns is 940 ns. With one wait state `pWR*` still
falls at 760 ns, stays low through the TW, rises at 1890 ns and the next T1 starts at
2000 ns; the width is 1130 ns (scenario 4d). Before the alignment `pWR*` fell only after
RDY was high (1260 ns with one wait state, 640 ns wide). A strobe that has fallen is never
released and asserted again, and the cycle length is unchanged.

| Event (ns after the start of T1) | no wait state | one wait state, before | one wait state, now |
|---|---|---|---|
| `pWR*` low | 760 | 1260 | **760** |
| `pWR*` high | 1390 | 1900 | 1890 |
| next T1 | 1500 | 2000 | 2000 |
| width | 630 | 640 | **1130** |

Why: this is what the original IMSAI MPU-A does (its 8080A `/WR` output goes through an
8T97 bus driver to pin 77; the 8080A lowers `/WR` at the start of the state after T2 and
holds it through wait states) and what IEEE 696-1983 section 2.7.5.2 (printed page 26)
asks for: the write strobe "is held true during any inserted wait states". See
`docs/timing-sources.md` section 5.4 and the research report
`internal/imsai-pwr-wait-state.md` in the project store (20 Dec 2026).

CP-A behaviour is derived from documents (re-drawn schematic, data sheets, the report) and
from this simulation. It was **not measured on a real CP-A**. The CP-A reads `pWR*` only
as a level (MWRT gate `U25A`, mode pin of the 8212 output latch `U5`); with wait states
only the falling edge of `pWR*`, and with it the leading edge of MWRT, moves earlier.

Back-to-back CP-A margin (hold minus CP-A delay `pWR*` to `MWRT`, simulated with
`CPA_MODE=CORNER` / `CORNER_LS` at `MIN` / `TYP` / `MAX`). With `HOLD_NS` = 120 ns,
`pWR*` rises at 1390 ns and address and data still change at 1510 ns, so each margin
is 10 ns larger than at 110 ns. The `MWRT` pulse is about 630 ns wide, 1130 ns with
one wait state:

| CP-A variant | min / typ / max delay | hold margin at 120 ns | at 60 ns (old) |
|---|---|---|---|
| 3x SN7400 + N8T97 (original) | 12 / 34 / 65 ns | 108 / 86 / 55 ns | 48 / 26 / -5 ns |
| 3x SN74LS00 + N8T97 (ECO 24-0001) | 12 / 38 / 58 ns | 108 / 82 / 62 ns | 48 / 22 / 2 ns |

The monitor requires 10 ns, so the reserve is +45 ns (7400) and +52 ns (74LS00).

### Read strobe of the master (`RD_HOLD_NS = 70 ns`, tDBAS)

IEEE (Institute of Electrical and Electronics Engineers) 696-1983 Table 8 (printed page 36)
defines `tDBAS`, the hold time for addresses and status **after `pDBIN` falls**, as 50 ns
minimum (also section 2.7.2, printed page 26: address and status stay valid until a
specified time after the trailing edge of the data strobe, `pDBIN` in a read). It applies
to every read type cycle, to address and status only (not to DO), and the Table 8 entry
`tWRASD` is its counterpart for writes. Before the fix `s100_master.vhdl` let `pDBIN` fall
with the rising `phi` edge that ends T3 and changed address and status (next cycle without
idle state) or released them (DMA hand-over, `pHLDA`) in the same `clk` cycle: **0 ns hold**.
Now `pDBIN` falls `RD_HOLD_NS` = 70 ns before that change (at 1440 ns instead of 1510 ns
after the start of T1, the next T1 starts at 1500 ns, address and status change at 1510 ns).
`pDBIN` is 930 ns wide instead of 1000 ns (tDB minimum 450 ns); the data is sampled at 1250 ns
and is not affected. The cycle length is unchanged. 70 ns keeps the
gating `HOLD_WC` corner (strobe path 10.4 ns late) at 59.6 ns; 60 ns would give 49.6 ns there.

Measured by `rd_hold_mon`: master min 70 ns (`HOLD_WC`: 59.6 ns), DMA reads of the client min
150 ns (end of the measurement window, no change inside it). The monitor must make at least
25 measurements (reference run 36), of which at least 2 reads must be followed at once by
another cycle (scenario 2 has a read-read and a read-write back-to-back pair); otherwise the run
fails with `COVERAGE FAIL`. `s100-bus-master-fpga/tb_s100_master.vhdl` checks the same at the
master outputs (back-to-back reads with changing addresses, reads followed by a hand-over).
The "about 10 ns" quoted for PHANTOM* in `s100-bus-client-fpga/docs/sio2-personality.md` was the
distance from the strobe end to the next `PHANTOM*` edge (`min_edge_after_strobe`), not the
address hold; details in `docs/timing-sources.md` section 3a.

## Known findings (reported, not gating)

These runs stay non-gating; `--strict` makes them gating. The last full run passed
all five finding runs.

The master and the client DMA cycle keep the status word on DO for two 10 ns clocks
after `pSYNC` falls. That covers the 10.4 ns `HOLD_WC` skew. The client RAM waits two
clocks after synchronized `MWRT` before it writes, so `PHANTOM*` can pass the same
two-flop synchronizer. The boot overlay mask is already in the FPGA clock and is
checked at that write decision and when a RAM read is armed. Scenario 7 then keeps
the overlay byte.

## SIO-2 serial personality and boot ROM (`tb/tb_s100_sio2.vhdl`)

`run_cosim.sh` first checks that `s100-bus-client-fpga/bootrom_image_pkg.vhdl` matches
`bootrom/hexloader.asm` (`build_bootrom.py --check`) and generates the 8080 test program
package (`tb/sio2_testprog_pkg.vhdl`, git-ignored), then runs the SIO-2 testbench with five
configurations (`FAST`, `LOADER`, `REAL_BAUD`, `SIO_ONLY`, `PHANTOM`; the last one drives
PHANTOM* and has a second memory card model, `models/s100_mem_card_model.vhdl`) in BEHAV, STRUCT and TIMING.
Each run has its own watchdog and a coverage minimum; the verdict line is
`SIO2 RESULT [CFG/STAGE]: PASS`. Models: `models/uart_terminal_model.vhdl` (terminal on
the J5 pins), `models/cpu8080_model.vhdl` (testbench-only 8080 subset that executes the
loader from the boot ROM). Description, register map and the list of unverified items:
`s100-bus-client-fpga/docs/sio2-personality.md`.
