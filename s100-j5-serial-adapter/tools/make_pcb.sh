#!/bin/bash
# Full regeneration of the board: schematic -> placement -> Freerouting -> pours/vias/silk
set -e
cd "$(dirname "$0")/.."
python3 tools/gen_schematic.py
python3 tools/gen_pcb.py build
python3 tools/route_pcb.py ${PASSES:-30}
python3 tools/finish_pcb.py
