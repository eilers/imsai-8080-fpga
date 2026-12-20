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
| Delay corner (`CORNER`) | `TYP`, `MIN`, `MAX`, `SETUP_WC` (gating); `HOLD_WC` (finding) |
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
`sim/models/fpga_pad_delays_pkg.vhdl` use DS181 v1.27.1 Table 17 (`XC7A15T-1`) max
values with **min/typ placeholders** (no routing) until Vivado reports are parsed
(`vivado/README.md`). The `IBUF` value (1.41 ns, DS181 `TIOPI`) is the cell only, without
routing and clock tree: it is not evidence until a Vivado report confirms it (the report
is run on the owner's machine, not here). `SETUP_WC` and `HOLD_WC` mix min and max per path role
(data and enables vs. strobes, disable and CP-A) to maximise the skew between them.

Every monitor must make a minimum number of measurements (`COV_MIN_*` in
`tb/tb_s100_system.vhdl`); otherwise the run fails with `COVERAGE FAIL`. A monitor
that never triggers can therefore no longer pass silently.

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
| `T_DMA_ADDR_BEFORE_PSYNC` | 80 ns | DMA address stable before `pSYNC` rising; **project limit**, no IEEE 696 entry (tAphi refers to phi) |

The former limit of 200 ns (address stable before `pSYNC` falling) had no documented
source and was stricter than the standard; it was replaced by tAphi. The measured value
stays visible (`min_addr_setup_before_psync_fall` about 490 ns, `min_aphi` 410 ns at the
slowest corner). Details and the full old/new table: `docs/timing-sources.md` section 2.

### Write hold of the master (`HOLD_NS = 110 ns`)

`s100-bus-master-fpga/s100_master.vhdl` (one file for the simulation and the real
master FPGA) releases `pWR*` `HOLD_NS` before the end of T3, so address, status and
data change 110 ns after `pWR*` rises (100 ns tWRASD plus one 10 ns `clk` cycle).
Back-to-back CP-A margin (hold minus CP-A delay `pWR*` to `MWRT`, simulated):

| CP-A variant | min / typ / max delay | hold margin at 110 ns | at 60 ns (old) |
|---|---|---|---|
| 3x SN7400 + N8T97 (original) | 12 / 34 / 65 ns | 98 / 76 / 45 ns | 48 / 26 / -5 ns |
| 3x SN74LS00 + N8T97 (ECO 24-0001) | 12 / 38 / 58 ns | 98 / 72 / 52 ns | 48 / 22 / 2 ns |

The monitor requires 10 ns, so the reserve is +35 ns (7400) and +42 ns (74LS00).

## Known findings (reported, not gating)

These runs fail or report in the cases listed at the end of the `run_cosim.sh` output
and stay non-gating until the design or the assumptions are decided; `--strict` makes
them gating. They show real design margins, not simulator errors:

1. `HOLD_WC`: the T1 status on DO changes up to 10.4 ns before `pSYNC` falls
   (strobe path late, data path early). IEEE 696 defines no status hold, 0 ns is an
   assumption. In the same corner the write hold is 99.6 ns, 0.4 ns below tWRASD
   (110 ns minus the 10.4 ns skew; 120 ns would give 109.6 ns).
2. `CPA_MODE=CORNER` at `SETUP_WC` (`CORNER_LS` behaves the same when run by hand): with a 12 ns CP-A the external
   `PHANTOM*` model asserts `PHANTOM*` only with the strobe and the client RAM is
   overwritten (scenario 7). Not related to the write hold.
3. **`pWR*` pulse width against tWR (450 ns)**: `pWR*` is low for 500 ns minus
   `HOLD_NS` = **390 ns**. tWR (0.9 tCY) plus tWRASD (0.2 tCY) is 1.1 tCY, more than one
   T state, so both cannot be met while `pWR*` only starts in T3 (it already was 440 ns
   at 60 ns hold, unmeasured). The client RAM works with it; the run
   `TIMING TYP pWR* width vs IEEE 696 tWR 450 ns` reports it. Fixing it needs `pWR*`
   to start in the second half of T2, a design change that is not made here.

## SIO-2 serial personality and boot ROM (`tb/tb_s100_sio2.vhdl`)

`run_cosim.sh` first checks that `s100-bus-client-fpga/bootrom_image_pkg.vhdl` matches
`bootrom/hexloader.asm` (`build_bootrom.py --check`) and generates the 8080 test program
package (`tb/sio2_testprog_pkg.vhdl`, git-ignored), then runs the SIO-2 testbench with four
configurations (`FAST`, `LOADER`, `REAL_BAUD`, `SIO_ONLY`) in BEHAV, STRUCT and TIMING.
Each run has its own watchdog and a coverage minimum; the verdict line is
`SIO2 RESULT [CFG/STAGE]: PASS`. Models: `models/uart_terminal_model.vhdl` (terminal on
the J5 pins), `models/cpu8080_model.vhdl` (testbench-only 8080 subset that executes the
loader from the boot ROM). Description, register map and the list of unverified items:
`s100-bus-client-fpga/docs/sio2-personality.md`.
