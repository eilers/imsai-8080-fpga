#!/bin/bash
# Run the adapter schematic/PCB compare, the logic simulation, and the ngspice decks.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p sim/results
{
  echo "Adapter board simulation"
  echo "Date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo
  echo "== schematic / PCB compare =="
  python3 tools/compare_sch_pcb.py
  echo
  echo "== logic simulation =="
  python3 sim/adapter_board_sim.py
  echo
  echo "== ngspice LED current =="
  ngspice -b sim/ngspice/led_current.cir
  echo
  echo "== ngspice receive path =="
  ngspice -b sim/ngspice/rx_path.cir
  echo
  echo "== ngspice OE pull-up =="
  ngspice -b sim/ngspice/oe_pullup.cir
} | tee sim/results/run.log
