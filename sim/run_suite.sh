#!/usr/bin/env bash
# Run the checks that do not need Vivado or the boards:
#   generator and netlist rules, Vivado report parser unit test,
#   master and client GHDL benches, then the nvc co-simulation.
# Extra arguments are passed to run_cosim.sh.
set -eu
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# kicad-cli on this machine is the KiCad Flatpak. gen_board.py looks up an
# executable on PATH, so a wrapper is placed there when the host binary is absent.
# Cursor AppImage libraries break that Flatpak binary unless they are unset.
unset LD_LIBRARY_PATH APPDIR APPIMAGE
if ! command -v kicad-cli >/dev/null 2>&1; then
  mkdir -p "$ROOT/sim/bin"
  cat > "$ROOT/sim/bin/kicad-cli" <<'EOF'
#!/bin/sh
unset LD_LIBRARY_PATH APPDIR APPIMAGE
exec flatpak run --command=kicad-cli org.kicad.KiCad "$@"
EOF
  chmod +x "$ROOT/sim/bin/kicad-cli"
  PATH="$ROOT/sim/bin:$PATH"
  export PATH
fi

python3 sim/board_gen/test_netlist_rules.py
python3 vivado/test/test_parse_timing_reports.py
s100-bus-master-fpga/simulate.sh
s100-bus-client-fpga/simulate.sh
sim/run_cosim.sh "$@"
