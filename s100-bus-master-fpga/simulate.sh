#!/bin/sh
# Analyses all VHDL files of the bus master and runs the testbenches with GHDL
# (GNU VHDL simulator, https://github.com/ghdl/ghdl).
# Uses a local ghdl if there is one, otherwise the Docker image ghdl/ghdl.
# Exit status 0 only if the analysis succeeds and the testbench prints "ALL OK" (two benches: tb_s100_master, tb_s100_application).
set -eu
cd "$(dirname "$0")"

SCRIPT='
set -eu
mkdir -p /tmp/work
ghdl -a --std=08 --workdir=/tmp/work s100_pkg.vhdl s100_master.vhdl s100_application.vhdl main.vhdl tb_s100_master.vhdl tb_s100_application.vhdl
for tb in tb_s100_master tb_s100_application; do
  echo "=== $tb"
  ghdl -e --std=08 --workdir=/tmp/work $tb
  ghdl -r --std=08 --workdir=/tmp/work $tb --stop-time=6ms
done
'

if command -v ghdl >/dev/null 2>&1; then
  out=$(sh -c "$SCRIPT" 2>&1) || { echo "$out"; exit 1; }
else
  out=$(docker run --rm -v "$PWD":/w -w /w ghdl/ghdl:ubuntu22-mcode sh -c "$SCRIPT" 2>&1) || { echo "$out"; exit 1; }
fi
echo "$out"
[ "$(echo "$out" | grep -c "ALL OK")" -eq 2 ] || { echo "FAIL: both testbenches must report ALL OK"; exit 1; }
