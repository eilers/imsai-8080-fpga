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
