# Vivado preparation (NOT EXECUTED)

Vivado is not installed on the machine where these files were written. **Nothing
in this directory has been run against Vivado.** The Tcl commands and report
switches follow the Vivado documentation from memory and must be checked against
your Vivado version on the first run. Only the Python parser was tested, and only
on hand-made synthetic reports (`test/`), not on real Vivado output.

## Files

| File | Purpose | Status |
|---|---|---|
| `timing_reports.tcl` | Batch Tcl (non-project mode) for one top: synthesis, implementation, `report_timing_summary`, `report_timing` for the pad paths, `report_clock_interaction`, `report_cdc`, `check_timing`, optional timing-simulation VHDL and SDF | not executed |
| `run_vivado.sh` | Shell wrapper: sources `$VIVADO_SETTINGS`, runs the Tcl for master and client, then runs the parser | not executed (only the error messages without Vivado were seen) |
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

Part: `xc7a15tcsg324-1` (XC7A15T-1CSG324C on the Trenz TE0725). The tops are
`main` (master, `s100-bus-master-fpga/`) and `s100_client_main` (client rev 2,
`s100-bus-client-fpga/`) with their existing XDC files. The source lists in
`timing_reports.tcl` are the VHDL files the co-simulation compiles; the old
`s100_client_ram.vhdl` and the testbenches are not read.

`parse_timing_reports.py --placeholder` rewrites the committed placeholder
package. `python3 vivado/test/test_parse_timing_reports.py` checks that the
placeholder output equals the committed file.

## What to check on the first real run

- `report_timing -unconstrained` and `-report_unconstrained` exist in your
  version; the pad paths must then show `IBUF`/`OBUF` lines like the sample in `test/`.
  If a port is covered by a `set_false_path` in the XDC, it may not appear at all.
- Tri-state pads (`f_d`, `f_a`, ...) appear as `OBUFT`/`IOBUF`. The parser counts
  every `OBUF*` cell, including the `T` to `O` enable delay, as an output buffer.
  Look at `--verbose` output before trusting the maximum.
- The pad values do not include the clock-tree insertion delay (clock input to
  the register clock pin). The simulation covers this with the client clock phase sweep.
- `write_vhdl -mode timesim` and `write_sdf` are written for later use. The
  simulation suite does not read them yet.
