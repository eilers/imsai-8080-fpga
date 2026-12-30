#!/bin/bash
# Run the adapter schematic/PCB compare, the logic simulation, and the ngspice decks.
# Each stage is recorded even if an earlier stage fails, so run.log is a full transcript.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p sim/results

# Cursor AppImage libraries break the KiCad Flatpak binaries.
unset LD_LIBRARY_PATH APPDIR APPIMAGE

have_pcbnew() {
  "$1" -c 'import pcbnew' >/dev/null 2>&1
}

KICAD_PY=python3
if ! have_pcbnew python3; then
  if command -v flatpak >/dev/null 2>&1 && flatpak info org.kicad.KiCad >/dev/null 2>&1; then
    KICAD_PY=flatpak_python
  else
    echo "FAIL: pcbnew is not available (need KiCad Python or the KiCad Flatpak)" >&2
    exit 1
  fi
fi

kicad_python() {
  if [ "$KICAD_PY" = python3 ]; then
    python3 "$@"
  else
    flatpak run --command=python3 org.kicad.KiCad "$@"
  fi
}

if ! command -v kicad-cli >/dev/null 2>&1; then
  if command -v flatpak >/dev/null 2>&1 && flatpak info org.kicad.KiCad >/dev/null 2>&1; then
    mkdir -p sim/bin
    cat > sim/bin/kicad-cli <<'EOF'
#!/bin/sh
unset LD_LIBRARY_PATH APPDIR APPIMAGE
exec flatpak run --command=kicad-cli org.kicad.KiCad "$@"
EOF
    chmod +x sim/bin/kicad-cli
    PATH="$PWD/sim/bin:$PATH"
    export PATH
  fi
fi

if ! command -v ngspice >/dev/null 2>&1; then
  if [ -x /home/linuxbrew/.linuxbrew/bin/ngspice ]; then
    PATH="/home/linuxbrew/.linuxbrew/bin:$PATH"
    export PATH
  fi
fi

status=0
run_stage() {
  local title=$1
  shift
  echo "== $title =="
  if "$@"; then
    :
  else
    echo "FAIL: $title"
    status=1
  fi
  echo
}

# Keep this shell so a failed stage still sets the exit status.
exec > >(tee sim/results/run.log)
echo "Adapter board simulation"
echo "Date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo
run_stage "schematic / PCB compare" kicad_python tools/compare_sch_pcb.py
run_stage "logic simulation" kicad_python sim/adapter_board_sim.py
run_stage "ngspice LED current" ngspice -b sim/ngspice/led_current.cir
run_stage "ngspice receive path" ngspice -b sim/ngspice/rx_path.cir
run_stage "ngspice OE pull-up" ngspice -b sim/ngspice/oe_pullup.cir
run_stage "ngspice WP jumper" ngspice -b sim/ngspice/wp_jumper.cir
if [ "$status" -eq 0 ]; then
  echo "ADAPTER SIM RESULT: PASS"
else
  echo "ADAPTER SIM RESULT: FAIL"
fi

exit "$status"
