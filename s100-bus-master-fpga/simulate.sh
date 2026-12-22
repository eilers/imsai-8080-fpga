#!/bin/sh
# Analyses all VHDL files of the bus master and runs the testbenches with GHDL
# (GNU VHDL simulator, https://github.com/ghdl/ghdl).
# Uses a local ghdl if there is one, otherwise Docker, otherwise Podman.
# Exit status 0 only if every testbench prints "ALL OK"
# (tb_s100_master, tb_s100_application, tb_s100_master_oe).
set -eu
cd "$(dirname "$0")"

SCRIPT='
set -eu
mkdir -p /tmp/work
ghdl -a --std=08 --workdir=/tmp/work s100_pkg.vhdl s100_master.vhdl s100_application.vhdl main.vhdl tb_s100_master.vhdl tb_s100_application.vhdl tb_s100_master_oe.vhdl
for tb in tb_s100_master tb_s100_application tb_s100_master_oe; do
  echo "=== $tb"
  ghdl -e --std=08 --workdir=/tmp/work $tb
  ghdl -r --std=08 --workdir=/tmp/work $tb --stop-time=6ms
done
'

if command -v ghdl >/dev/null 2>&1; then
  out=$(sh -c "$SCRIPT" 2>&1) || { echo "$out"; exit 1; }
elif command -v docker >/dev/null 2>&1; then
  out=$(docker run --rm -v "$PWD":/w -w /w ghdl/ghdl:ubuntu22-mcode sh -c "$SCRIPT" 2>&1) || { echo "$out"; exit 1; }
elif command -v podman >/dev/null 2>&1; then
  out=$(podman run --rm -v "$PWD":/w:Z -w /w docker.io/ghdl/ghdl:ubuntu22-mcode sh -c "$SCRIPT" 2>&1) || { echo "$out"; exit 1; }
else
  echo "FAIL: ghdl, docker, and podman are all missing" >&2
  exit 1
fi
echo "$out"
[ "$(echo "$out" | grep -c "ALL OK")" -eq 3 ] || { echo "FAIL: all three master testbenches must report ALL OK"; exit 1; }
