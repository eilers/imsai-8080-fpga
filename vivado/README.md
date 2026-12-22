# Vivado preparation (NOT EXECUTED)

Vivado is not installed on the machine where these files were written. **Nothing
in this directory has been run against Vivado.** The Tcl commands and report
switches follow the Vivado documentation from memory and must be checked against
your Vivado version on the first run. Only the Python parser was tested, and only
on hand-made synthetic reports (`test/`), not on real Vivado output.

## Files

| File | Purpose | Status |
|---|---|---|
| `timing_reports.tcl` | Batch Tcl (non-project mode) for one top: synthesis (with the top-level generics), implementation, `report_timing_summary`, `report_timing` for the pad paths, `report_clock_interaction`, `report_cdc`, `check_timing`, `report_drc`, `report_io`, `report_methodology`, optional timing-simulation VHDL and SDF | not executed (the argument handling was run with `tclsh` and stub commands, no Vivado) |
| `run_vivado.sh` | Shell wrapper: sources `$VIVADO_SETTINGS`, runs the Tcl for master and client, then runs the parser; `VIVADO_GENERICS` selects client generics | not executed (run with a fake `vivado` command that only prints its arguments) |
| `USER_RUN_CHECKLIST.md` | Checklist for the first real run on the owner's machine | not executed |
| `parse_timing_reports.py` | Reads the two `*_timing_paths.rpt` files and writes `sim/models/fpga_pad_delays_pkg.vhdl` | tested on synthetic samples only |
| `test/` | Synthetic sample reports (invented numbers) and a unit test | passes |

## Use

```bash
export VIVADO_SETTINGS=/path/to/Xilinx/Vivado/<version>/settings64.sh   # or put vivado on PATH
# alternatively a launcher that passes its arguments on to vivado:
# export VIVADO_CMD=/path/to/your/vivado-launcher.sh
vivado/run_vivado.sh                 # master and client, writes vivado/out/ and the pad delay package
vivado/run_vivado.sh --which client --timesim
./sim/run_cosim.sh                   # use the new pad delays in the TIMING stage
```

### Client generics (default and SIO-2 configuration)

The client top level has generics `ENABLE_RAM`, `ENABLE_SIO2`, `ENABLE_BOOTROM`, and `ADP_FORCE_ENABLE`.
`timing_reports.tcl` always starts from the default configuration
(`ENABLE_RAM=true ENABLE_SIO2=false ENABLE_BOOTROM=false`). `ADP_FORCE_ENABLE` keeps its VHDL default `false` unless `VIVADO_GENERICS` sets it. A serial build for the DB9 adapter needs both `ENABLE_SIO2=true` and `ADP_FORCE_ENABLE=true`. Without `ADP_FORCE_ENABLE`, the adapter buffers stay disabled and the DB9 transfers nothing. Overrides go through
the environment variable `VIVADO_GENERICS` (space-separated `NAME=VALUE`, client
only), which `run_vivado.sh` turns into `--generic NAME=VALUE` options:

```bash
# default configuration (RAM only), pad delay package is written when --which both
vivado/run_vivado.sh
# serial configuration, separate output directory, pad delay package is NOT written
VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" vivado/run_vivado.sh --which client --out vivado/out_sio2
```

The VHDL boolean spelling `true`/`false` in `synth_design -generic` is from memory
and not checked against a Vivado version. The client source list is the same file
set and order as `sim/run_cosim.sh` (it now includes `s100_slave_sync`,
`usart8251`, `personality_sio2`, `bootrom_image_pkg`, `personality_bootrom`;
before, the list stopped at `personality_ram4a4` and an `nvc` elaboration with that
list fails with "design unit PERSONALITY_BOOTROM not found"). The first real run
is described in [USER_RUN_CHECKLIST.md](USER_RUN_CHECKLIST.md).

Part: `xc7a15tcsg324-1` (XC7A15T-1CSG324C on the Trenz TE0725). The tops are
`main` (master, `s100-bus-master-fpga/`) and `s100_client_main` (client rev 2,
`s100-bus-client-fpga/`) with their existing XDC files. The source lists in
`timing_reports.tcl` are the VHDL files the co-simulation compiles; the old
`s100_client_ram.vhdl` and the testbenches are not read.

`python3 vivado/parse_timing_reports.py --placeholder --out FILE` writes the
datasheet placeholder package to `FILE`. The command refuses to write
`sim/models/fpga_pad_delays_pkg.vhdl`, which holds the measured data-pad
delays. A report run writes typical as the unrounded arithmetic mean of the
minimum and the maximum. `python3 vivado/test/test_parse_timing_reports.py`
checks the committed measured values, that typical is not rounded to three
decimals, that `--placeholder` leaves the measured package unchanged, and that
a clock-pin input buffer on Setup and Hold paths is left out.

## What to check on the first real run

- Vivado 2022.2 `report_timing` has no `-unconstrained` switch. Unconstrained
  paths are included by default. False-path I/O is collected with `-user_ignored`.
  The pad paths must show `IBUF`/`OBUF` lines like the sample in `test/`.
  If a port is covered by a `set_false_path` in the XDC, it may not appear in
  the default report.
- Tri-state pads (`f_d`, `f_a`, ...) appear as `OBUFT`/`IOBUF`. The parser counts
  every `OBUF*` cell, including the `T` to `O` enable delay, as an output buffer.
  Look at `--verbose` output before trusting the maximum.
- The pad values do not include the clock-tree insertion delay (clock input to
  the register clock pin). The simulation covers this with the client clock phase sweep.
- `write_vhdl -mode timesim` and `write_sdf` are written for later use. The
  simulation suite does not read them yet.
