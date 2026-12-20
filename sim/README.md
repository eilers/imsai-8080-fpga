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
the TYP corner only, for quick checks), `--strict` (the known findings below become
gating, plus the IEEE 696 tDH check on every write), `--verbose`.
Exit code 0 means every gating run passed. A final verdict needs the
`COSIM RESULT [stage]: PASS` line, not only the simulator exit code, because nvc
exits 0 after an error-severity assert unless `--exit-severity=error` is given (the script does).

## What the TIMING stage runs

| Axis | Values |
|---|---|
| Delay corner (`CORNER`) | `TYP`, `MIN`, `MAX`, `SETUP_WC` (gating); `HOLD_WC` (finding) |
| Client clock phase (`CLIENT_PHASE_PS`) | 0 to 9 ns in 1 ns steps against the master clock |
| Client clock offset (`CLIENT_PPM`) | -100, +100 (assumed oscillator tolerance), -2000, +2000 |
| CP-A delay (`CPA_MODE`) | `ASSUMED` = 40 ns (gating); `CORNER` = 12 / 34 / 65 ns (finding runs, 3x7400+8T97) |

Delay data (`sim/models/s100_timing_pkg.vhdl`, full source table and derivations in
`sim/docs/timing-sources.md`): 74LVC245A from TI SCAS218X and 74ACT245 from TI
SCAS452H / onsemi 74ACT245/D (min/typ/max); 74HCT04/32/02 typ and max from TI
(**min is a placeholder of 1 ns**); TN0702N3-G max `td(OFF)` = 30 ns from Microchip
DS20005941A (**min/typ are placeholders**); CP-A `CPA_MWRT` typ/max calculated from
TI SN7400 + Signetics N8T97 (**min partially placeholder**; `CPA_ASSUMED` = 40 ns
stays the default until measured); FPGA pad delays in
`sim/models/fpga_pad_delays_pkg.vhdl` use DS181 v1.27.1 Table 17 (`XC7A15T-1`) max
values with **min/typ placeholders** (no routing) until Vivado reports are parsed
(`vivado/README.md`). `SETUP_WC` and `HOLD_WC` mix min and max per path role
(data and enables vs. strobes, disable and CP-A) to maximise the skew between them.

Every monitor must make a minimum number of measurements (`COV_MIN_*` in
`tb/tb_s100_system.vhdl`); otherwise the run fails with `COVERAGE FAIL`. A monitor
that never triggers can therefore no longer pass silently.

## Known findings (reported, not gating)

`HOLD_WC` and the CP-A min/max runs fail in the cases listed at the end of the
`run_cosim.sh` output. They show real design margins (status changes before pSYNC
falls; back-to-back MWRT hold margin; PHANTOM* vs. client RAM write at CP-A 12 ns), not
simulator errors, and they stay non-gating until the design or the assumptions are
decided. `--strict` makes them gating (together with IEEE 696 `tWRASD` 100 ns after `pWR*`).
