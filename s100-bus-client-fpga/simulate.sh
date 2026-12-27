#!/bin/sh
# Revision 2 client simulation with GHDL (GNU VHDL simulator).
# Runs the DMA bus-control bench and the top-level RAM, SIO-2, and boot ROM
# benches. The revision 1 RAM bench (s100_client_ram.vhdl) is not the client image.
set -eu
cd "$(dirname "$0")"

./simulate_bus_control.sh

SCRIPT='
set -eu
mkdir -p /tmp/work
ghdl -a --std=08 --workdir=/tmp/work \
  s100_client_bus_control.vhdl s100_client_dma_cycle.vhdl s100_client_bus_interface.vhdl \
  personality_ram4a4.vhdl s100_slave_sync.vhdl usart8251.vhdl personality_sio2.vhdl \
  bootrom_image_pkg.vhdl personality_bootrom.vhdl s100_client_main.vhdl \
  tb_s100_client_top.vhdl
ghdl -e --std=08 --workdir=/tmp/work tb_s100_client_top
for cfg in RAM SIO2 BOOTROM; do
  echo "== top-level CFG=$cfg"
  ghdl -r --std=08 --workdir=/tmp/work tb_s100_client_top --stop-time=2ms -gCFG=$cfg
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
[ "$(echo "$out" | grep -c "Test passed")" = 3 ] || { echo "FAIL: top-level client benches did not all pass"; exit 1; }
