# Vivado timing reports and pad delays

Vivado 2022.2 is installed on Stefan's Bazzite machine as the Flathub package
`com.github.corna.Vivado`. The documented start is `flatpak run com.github.corna.Vivado`.
The cloud machine used to write these files does not have Vivado.

On 22 December 2026, Vivado 2022.2 ran `vivado/run_vivado.sh` for the master and
the default client configuration on pull request 9 head `8502e13`. That run used
the host launcher `/home/bazzite/.local/share/digital-ide/vivado-bin/vivado`
through `VIVADO_CMD`, because sourcing `settings64.sh` on the host failed on
`libtinfo.so.5`. The run produced the pad-path reports used for the measured
data-pad delays. The first parser pass ignored Setup and Hold path types and
used the clock-pin input-buffer delay. The committed package was written from
the measured data-pad minimum and maximum.

A later run on the same day, on head `52cf3d7`, recorded `report_io`, DRC
(design rule check) and CDC (clock-domain crossing) for the master and the
default client, and ran the SIO-2 client configurations in
[USER_RUN_CHECKLIST.md](USER_RUN_CHECKLIST.md). That run reported Critical
CDC-1 items. A CDC-fix rerun followed. The overlay-mask, PHANTOM\* drive, and
unused-synchronizer sources that landed in `a9f65c5` were then rebuilt. Those
results, and a later client build with `DMA_CTRL_EN=true`,
are recorded in [REMAINING_CHECKS.md](REMAINING_CHECKS.md). Timing was met.
`report_io` matched the pin constraints. DRC reported warnings and no errors.
CDC-1 Critical was zero on the master, the default client, the SIO-2 client,
the SIO-2 plus boot ROM client, and the `DMA_CTRL_EN=true` client. The three
`DMA_CTRL_EN=false` client images leave `ls_ctl_tx_oe_n` constant 1, so the
`f_phlda` to `ls_ctl_tx_oe_n` path was not present. The DMA image measured
that path at 9.886 ns against the 12 ns limit.

## Files

| File | Purpose | Status |
|---|---|---|
| `timing_reports.tcl` | Batch Tcl (Tool Command Language) for one top: synthesis (with the top-level generics), implementation, `report_timing_summary`, `report_timing` for the pad paths, `report_clock_interaction`, `report_cdc`, `check_timing`, `report_drc`, `report_io`, `report_methodology`, optional timing-simulation VHDL and SDF | ran on 22 December 2026 for the master, the default client, and the SIO-2 client configurations; results in `REMAINING_CHECKS.md` |
| `run_vivado.sh` | Shell wrapper: sources `$VIVADO_SETTINGS`, runs the Tcl for master and client, then runs the parser; `VIVADO_GENERICS` selects client generics | ran on 22 December 2026 through `VIVADO_CMD` and the host launcher named above |
| `create_projects.tcl` | Writes two saved Vivado GUI (graphical user interface) projects (`.xpr`) for the master and the default client | recreate path; `timing_reports.tcl` does not write a `.xpr` |
| `PERMANENT_BITSTREAM.md` | How to store the master or client bitstream in the TE0725 flash, by hand in Vivado or with `program_flash.sh` | documentation; hardware was not programmed |
| `program_flash.sh` | Writes a memory file from one bitstream and programs the TE0725 flash | `--mcs-only` writes the memory file; the flash write was not run |
| `program_flash.tcl` | Vivado batch script called by `program_flash.sh` | memory-file step uses `write_cfgmem`; flash programming was not run |
| `client_iob_post_synth.tcl` | After client synthesis, packs live strobe registers into the IOB (input/output block), same rule as `timing_reports.tcl` | attached to the client project `synth_1` run |
| `USER_RUN_CHECKLIST.md` | Checklist for the SIO-2 client configurations | Run A, Run B and optional Run C were run on 22 December 2026; results in `REMAINING_CHECKS.md` |
| `REMAINING_CHECKS.md` | Recorded `report_io`, DRC, CDC and checklist results | rewritten after the 22 December 2026 DMA clock-domain-crossing fix |
| `parse_timing_reports.py` | Reads the two `*_timing_paths.rpt` files and writes `sim/models/fpga_pad_delays_pkg.vhdl` | unit-tested; the committed measured package was written by hand from the data-pad values |
| `test/` | Synthetic sample reports (invented numbers) and a unit test | passes |

## Use

```bash
# Documented Flathub start. The sandbox must be allowed to read the repository.
export VIVADO_CMD='flatpak run com.github.corna.Vivado'
# The 22 December 2026 pad-delay run used this host launcher instead, because
# sourcing settings64.sh on the host failed on libtinfo.so.5:
# export VIVADO_CMD=/home/bazzite/.local/share/digital-ide/vivado-bin/vivado
vivado/run_vivado.sh                 # master and client, writes vivado/out/ and the pad delay package
vivado/run_vivado.sh --which client --timesim
./sim/run_cosim.sh                   # use the new pad delays in the TIMING stage
```

### Saved GUI projects

`timing_reports.tcl` synthesizes in memory. It does not write a Vivado project
file. `create_projects.tcl` writes two saved projects that the GUI can open.
Give an output directory outside this repository if the checkout must stay
clean. Do not commit the generated `.xpr`, `.runs`, `.cache` or `.hw` trees.

```bash
# Documented Flathub start. The sandbox must be allowed to read the repository
# and the output directory.
flatpak run com.github.corna.Vivado -mode batch \
  -source vivado/create_projects.tcl \
  -tclargs /var/home/bazzite/Dokumente/Developer/imsai-8080-fpga-vivado-projects
```

Open a project:

```bash
flatpak run com.github.corna.Vivado \
  /var/home/bazzite/Dokumente/Developer/imsai-8080-fpga-vivado-projects/s100_bus_master/s100_bus_master.xpr
flatpak run com.github.corna.Vivado \
  /var/home/bazzite/Dokumente/Developer/imsai-8080-fpga-vivado-projects/s100_bus_client/s100_bus_client.xpr
```

Both projects use part `xc7a15tcsg324-1`. The master top is `main` with
Xilinx Design Constraints (XDC) file `s100-bus-master-fpga/te0725_s100.xdc`.
The client top is `s100_client_main` with XDC file
`s100-bus-client-fpga/te0725_s100_client_rev2.xdc` and default generics
`ENABLE_RAM=true ENABLE_SIO2=false ENABLE_BOOTROM=false`. The source lists are
the same as `timing_reports.tcl`. Testbenches and the revision 1 files
`s100_client_ram.vhdl` and `te0725_s100_client.xdc` are not added. The client
synthesis run `synth_1` sources `client_iob_post_synth.tcl` after synthesis.
The saved projects keep absolute paths to the repository that created them.

A Hardware Manager **Program Device** of the `.bit` file loads the FPGA
and is lost when the module power is removed. To keep the design, store
the bitstream in the TE0725 flash. The short procedure, by hand or with
`program_flash.sh`, is in
[PERMANENT_BITSTREAM.md](PERMANENT_BITSTREAM.md).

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

The 22 December 2026 run accepted the default client generics
`ENABLE_RAM true ENABLE_SIO2 false ENABLE_BOOTROM false`. The client source list
is the same file set and order as `sim/run_cosim.sh` (it now includes
`s100_slave_sync`, `usart8251`, `personality_sio2`, `bootrom_image_pkg`,
`personality_bootrom`; before, the list stopped at `personality_ram4a4` and an
`nvc` elaboration with that list fails with "design unit PERSONALITY_BOOTROM not
found"). The SIO-2 client checklist is in
[USER_RUN_CHECKLIST.md](USER_RUN_CHECKLIST.md).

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

## What to check in the reports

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
