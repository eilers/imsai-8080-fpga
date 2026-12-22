#!/bin/sh
# Analyses the bus controller and the DMA cycle generator of revision 2 and runs
# the testbench with GHDL (GNU VHDL simulator, https://github.com/ghdl/ghdl).
# Uses a local ghdl if there is one, otherwise Docker, otherwise Podman.
# Exit status 0 only if the testbench prints "Test passed" in all three
# configurations of the master model (pHLDA 0, 200 and 400 ns after the PHI edge).
set -eu
cd "$(dirname "$0")"

SCRIPT='
set -eu
mkdir -p /tmp/work
ghdl -a --std=08 --workdir=/tmp/work s100_client_bus_control.vhdl s100_client_dma_cycle.vhdl s100_client_bus_interface.vhdl tb_tri_buf.vhdl tb_s100_client_dma.vhdl
ghdl -e --std=08 --workdir=/tmp/work tb_s100_client_dma
for delay in 0 200 400; do
  echo "== pHLDA delay after the PHI edge: $delay ns"
  ghdl -r --std=08 --workdir=/tmp/work tb_s100_client_dma --stop-time=3ms -gGRANT_NS=$delay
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
[ "$(echo "$out" | grep -c "Test passed")" = 3 ] || { echo "FAIL: testbench did not pass in all three configurations"; exit 1; }
