#!/usr/bin/env bash
# run_cosim.sh - Compile and run IMSAI S-100 co-simulation (Stage a, b, c) with nvc.
#
# Usage:
#   ./sim/run_cosim.sh                  # Run Stage a (BEHAV), Stage b (STRUCT), Stage c (TIMING)
#   ./sim/run_cosim.sh --stage STRUCT   # Run only one stage: BEHAV | STRUCT | TIMING
#   ./sim/run_cosim.sh --wave           # Write FST waveforms into sim/waves/ (openable in surfer)
#   ./sim/run_cosim.sh --surfer         # Same as --wave, and launch surfer on the selected stage
#   ./sim/run_cosim.sh --no-gen         # Skip regenerating sim/board_gen/*_board_struct.vhdl
#   ./sim/run_cosim.sh --no-export      # Regenerate, but reuse existing sim/board_gen/*_netlist.xml
#                                       # (no kicad-cli needed; XML may be stale)
#   KICAD_CLI=/path/to/kicad-cli ./sim/run_cosim.sh   # kicad-cli location (default: PATH, then macOS app)
#   Exit code 0 only if every selected stage passes (no error, PASS verdict).
set -eu

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WORK_DIR="$SCRIPT_DIR/work08"
WAVE_DIR="$SCRIPT_DIR/waves"

STAGES=("BEHAV" "STRUCT" "TIMING")
DO_GEN=1
GEN_ARGS=()
DO_WAVE=0
DO_SURFER=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --stage)
      shift
      [[ $# -gt 0 ]] || { echo "Missing value for --stage" >&2; exit 2; }
      case "$1" in
        BEHAV|STRUCT|TIMING) STAGES=("$1") ;;
        *) echo "Invalid --stage '$1' (expected BEHAV, STRUCT, or TIMING)" >&2; exit 2 ;;
      esac
      ;;
    --wave)
      DO_WAVE=1
      ;;
    --surfer)
      DO_WAVE=1
      DO_SURFER=1
      ;;
    --no-gen)
      DO_GEN=0
      ;;
    --no-export)
      GEN_ARGS+=(--no-export)
      ;;
    -h|--help)
      sed -n '2,14p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
  shift
done

cd "$REPO_ROOT"

if [[ $DO_GEN -eq 1 ]]; then
  echo "[1/3] Running KiCad netlist / XDC / VHDL verification & structural generation..."
  python3 sim/board_gen/gen_board.py ${GEN_ARGS[@]+"${GEN_ARGS[@]}"}
fi

echo "[2/3] Compiling VHDL-2008 sources with nvc..."
rm -rf "$WORK_DIR"
nvc --std=2008 --work="$WORK_DIR" -a \
  s100-bus-master-fpga/s100_pkg.vhdl \
  s100-bus-master-fpga/s100_master.vhdl \
  s100-bus-master-fpga/s100_application.vhdl \
  s100-bus-master-fpga/main.vhdl \
  s100-bus-client-fpga/s100_client_bus_control.vhdl \
  s100-bus-client-fpga/s100_client_dma_cycle.vhdl \
  s100-bus-client-fpga/s100_client_bus_interface.vhdl \
  s100-bus-client-fpga/personality_ram4a4.vhdl \
  s100-bus-client-fpga/s100_client_main.vhdl \
  sim/models/ttl_74act245.vhdl \
  sim/models/ttl_74lvc245a.vhdl \
  sim/models/ttl_74hc595.vhdl \
  sim/models/oc_mosfet_stage.vhdl \
  sim/models/s100_backplane.vhdl \
  sim/models/cpa_mwrt.vhdl \
  sim/models/s100_ext_devices.vhdl \
  sim/models/s100_boards_behav.vhdl \
  sim/board_gen/master_board_struct.vhdl \
  sim/board_gen/client_board_struct.vhdl \
  sim/tb/cosim_ctrl_pkg.vhdl \
  sim/tb/test_master_8080.vhdl \
  sim/tb/tb_s100_system.vhdl

echo "[3/3] Running co-simulation..."
OVERALL_RC=0
FAILED_STAGES=()
LAST_WAVE=""

for st in "${STAGES[@]}"; do
  echo "-----------------------------------------------------------------------"
  echo "Running tb_s100_system (SIM_STAGE=$st)"
  echo "-----------------------------------------------------------------------"
  nvc --std=2008 --work="$WORK_DIR" -e -gSIM_STAGE="$st" tb_s100_system
  LOG="$(mktemp -t "cosim_${st}.XXXXXX")"
  set +e
  if [[ $DO_WAVE -eq 1 ]]; then
    mkdir -p "$WAVE_DIR"
    LAST_WAVE="$WAVE_DIR/tb_s100_${st}.fst"
    nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error --format=fst --wave="$LAST_WAVE" tb_s100_system 2>&1 | tee "$LOG"
  else
    nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error tb_s100_system 2>&1 | tee "$LOG"
  fi
  rc=${PIPESTATUS[0]}
  set -e
  # A stage passes only if the simulator exits with 0 AND the testbench
  # printed its PASS verdict (guards against a run that ends early).
  if [[ $rc -eq 0 ]] && ! grep -q "COSIM RESULT \[$st\]: PASS" "$LOG"; then
    rc=1
  fi
  rm -f "$LOG"
  if [[ $rc -eq 0 ]]; then
    echo ">>> Stage $st: PASS"
  else
    echo ">>> Stage $st: FAIL (code $rc)"
    OVERALL_RC=1
    FAILED_STAGES+=("$st")
  fi
done

if [[ $OVERALL_RC -eq 0 ]]; then
  echo "=== All stages passed: ${STAGES[*]}"
else
  echo "=== FAILED stages: ${FAILED_STAGES[*]}"
fi

if [[ $DO_WAVE -eq 1 && -n "$LAST_WAVE" ]]; then
  echo "Waveform saved to: $LAST_WAVE"
  echo "Inspect with: surfer $LAST_WAVE"
  if [[ $DO_SURFER -eq 1 ]]; then
    surfer "$LAST_WAVE" >/dev/null 2>&1 &
  fi
fi

exit "$OVERALL_RC"
