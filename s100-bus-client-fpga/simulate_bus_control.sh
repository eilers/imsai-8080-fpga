#!/bin/sh
# Analyses the bus direction controller of revision 2 and runs its testbench
# with GHDL (GNU VHDL simulator, https://github.com/ghdl/ghdl).
# Uses a local ghdl if there is one, otherwise the Docker image ghdl/ghdl.
# Exit status 0 only if the testbench prints "Test passed".
set -eu
cd "$(dirname "$0")"

SCRIPT='
set -eu
mkdir -p /tmp/work
ghdl -a --std=08 --workdir=/tmp/work s100_client_bus_control.vhdl tb_s100_client_bus_control.vhdl
ghdl -e --std=08 --workdir=/tmp/work tb_s100_client_bus_control
ghdl -r --std=08 --workdir=/tmp/work tb_s100_client_bus_control --stop-time=2us
'

if command -v ghdl >/dev/null 2>&1; then
  out=$(sh -c "$SCRIPT" 2>&1) || { echo "$out"; exit 1; }
else
  out=$(docker run --rm -v "$PWD":/w -w /w ghdl/ghdl:ubuntu22-mcode sh -c "$SCRIPT" 2>&1) || { echo "$out"; exit 1; }
fi
echo "$out"
echo "$out" | grep -q "Test passed" || { echo "FAIL: testbench did not report Test passed"; exit 1; }
