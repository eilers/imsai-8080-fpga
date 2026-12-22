#!/usr/bin/env bash
# Run the checks that do not need Vivado or the boards:
#   generator and netlist rules, Vivado report parser unit test,
#   master and client GHDL benches, then the nvc co-simulation.
# Extra arguments are passed to run_cosim.sh.
set -eu
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

python3 sim/board_gen/test_netlist_rules.py
python3 vivado/test/test_parse_timing_reports.py
s100-bus-master-fpga/simulate.sh
s100-bus-client-fpga/simulate.sh
sim/run_cosim.sh "$@"
