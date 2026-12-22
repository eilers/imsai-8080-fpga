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
#   ./sim/run_cosim.sh --no-sweep       # TIMING: only the typical corner, no phase/ppm/corner matrix
#   ./sim/run_cosim.sh --strict         # also gate on the remaining CP-A corner findings
#   ./sim/run_cosim.sh --verbose        # print the full simulator log of every run
#   Exit code 0 only if every gating run passes (no error, PASS verdict).
set -eu

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WORK_DIR="$SCRIPT_DIR/work08"
WAVE_DIR="$SCRIPT_DIR/waves"

STAGES=("BEHAV" "STRUCT" "TIMING")
DO_GEN=1
GEN_ARGS=()
DO_SWEEP=1
STRICT=0
VERBOSE=0
# TIMING matrix. Corners that must pass; the client clock phase (ps, covers one
# 10 ns clock period) and frequency offset (ppm) are swept at each of them.
# +-100 ppm is an ASSUMED oscillator tolerance (TE0725 value not verified);
# +-2000 ppm is an accelerated drift that sweeps the phase through ~30 clock
# periods within one run and is not a tolerance claim.
GATE_CORNERS=(TYP MIN MAX SETUP_WC)
PHASES_PS=(0 1000 2000 3000 4000 5000 6000 7000 8000 9000)
PPMS=(-100 100 -2000 2000)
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
    --no-sweep)
      DO_SWEEP=0
      ;;
    --strict)
      STRICT=1
      ;;
    --verbose)
      VERBOSE=1
      ;;
    -h|--help)
      sed -n '2,20p' "$0"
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

# Boot ROM image: the committed package must match hexloader.asm (assembled by the own
# assembler). The program that tb_s100_sio2 sends to the loader is generated here.
python3 s100-bus-client-fpga/bootrom/build_bootrom.py --check
python3 s100-bus-client-fpga/bootrom/asm8080.py sim/tb/sio2_testprog.asm --entry 0x200 \
  --hex-vhdl sim/tb/sio2_testprog_pkg.vhdl --pkg sio2_testprog_pkg --const TESTPROG_HEX

if [[ $DO_GEN -eq 1 ]]; then
  echo "[1/3] Running KiCad netlist / XDC / VHDL verification & structural generation..."
  python3 sim/board_gen/gen_board.py ${GEN_ARGS[@]+"${GEN_ARGS[@]}"}
  python3 sim/board_gen/test_netlist_rules.py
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
  s100-bus-client-fpga/s100_slave_sync.vhdl \
  s100-bus-client-fpga/usart8251.vhdl \
  s100-bus-client-fpga/personality_sio2.vhdl \
  s100-bus-client-fpga/bootrom_image_pkg.vhdl \
  s100-bus-client-fpga/personality_bootrom.vhdl \
  s100-bus-client-fpga/s100_client_main.vhdl \
  sim/models/s100_timing_pkg.vhdl \
  sim/models/fpga_pad_delays_pkg.vhdl \
  sim/models/s100_own_pkg.vhdl \
  sim/models/s100_tov_window.vhdl \
  sim/models/ttl_74act245.vhdl \
  sim/models/ttl_74lvc245a.vhdl \
  sim/models/j5_pkg.vhdl \
  sim/models/series_220.vhdl \
  sim/models/j5_pin_adapt.vhdl \
  sim/models/j5_fpga_bridge.vhdl \
  sim/models/ttl_74hc595.vhdl \
  sim/models/oc_mosfet_stage.vhdl \
  sim/models/s100_backplane.vhdl \
  sim/models/cpa_mwrt.vhdl \
  sim/models/s100_ext_devices.vhdl \
  sim/models/s100_mem_card_model.vhdl \
  sim/models/uart_terminal_model.vhdl \
  sim/models/s100_boards_behav.vhdl \
  sim/board_gen/master_board_struct.vhdl \
  sim/board_gen/client_board_struct.vhdl \
  sim/tb/cosim_ctrl_pkg.vhdl \
  sim/models/cpu8080_model.vhdl \
  sim/tb/sio2_testprog_pkg.vhdl \
  sim/tb/test_master_8080.vhdl \
  sim/tb/tb_s100_system.vhdl \
  sim/tb/tb_s100_sio2.vhdl \
  sim/tb/tb_s100_config.vhdl \
  sim/tb/tb_harmful_neg.vhdl \
  sim/tb/tb_safety_neg.vhdl

echo "[3/3] Running co-simulation..."

# Configuration window and negative ownership tests. The negative runs must fail.
# Each requested stage is run. A STRUCT or TIMING request must not fall back
# to the behavioural boards.
for st in "${STAGES[@]}"; do
  CFG_LOG="$(mktemp -t cosim_cfg.XXXXXX)"
  nvc --std=2008 --work="$WORK_DIR" -e -gSIM_STAGE="$st" tb_s100_config >/dev/null
  if nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error tb_s100_config >"$CFG_LOG" 2>&1 \
     && grep -q "CONFIG RESULT: PASS" "$CFG_LOG"; then
    echo ">>> CONFIG $st: PASS"
  else
    echo ">>> CONFIG $st: FAIL"
    cat "$CFG_LOG"
    exit 1
  fi
  rm -f "$CFG_LOG"

  for fault in DI_SAME ADDR_SAME CTL_SAME CTL_MC JP1_CPA J5_SAME J5_FPGA_SAME J5_FPGA_PORT_SAME J5_FPGA_CONN; do
    NEG_LOG="$(mktemp -t cosim_neg.XXXXXX)"
    nvc --std=2008 --work="$WORK_DIR" -e -gSIM_STAGE="$st" -gFAULT="$fault" tb_harmful_neg >/dev/null
    set +e
    nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error tb_harmful_neg >"$NEG_LOG" 2>&1
    neg_rc=$?
    set -e
    needle="NEG: second strong driver"
    if [[ "$fault" == "J5_SAME" || "$fault" == "J5_FPGA_SAME" || "$fault" == "J5_FPGA_PORT_SAME" ]]; then
      needle="NEG: second strong driver on J5 EXP12"
    elif [[ "$fault" == "J5_FPGA_CONN" ]]; then
      needle="NEG: FPGA versus connector fight on J5 EXP0"
    fi
    if [[ $neg_rc -ne 0 ]] && grep -q "$needle" "$NEG_LOG"; then
      echo ">>> NEG $fault $st: FAIL as required"
    else
      echo ">>> NEG $fault $st: monitor did not fail"
      cat "$NEG_LOG"
      exit 1
    fi
    rm -f "$NEG_LOG"
  done
done

# Each safety assert must fail on its injected fault. NEEDLE is the message
# the assert prints. A run that exits 0, or fails for another reason, is blind.
run_safety_neg() {
  local fault="$1" needle="$2" top="$3" st="$4"
  local log rc
  log="$(mktemp -t cosim_safety.XXXXXX)"
  nvc --std=2008 --work="$WORK_DIR" -e -gSIM_STAGE="$st" -gFAULT="$fault" "$top" >/dev/null
  set +e
  nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error "$top" >"$log" 2>&1
  rc=$?
  set -e
  if [[ $rc -ne 0 ]] && grep -q "$needle" "$log"; then
    echo ">>> NEG $fault $st: FAIL as required"
  else
    echo ">>> NEG $fault $st: assert did not fail"
    cat "$log"
    rm -f "$log"
    exit 1
  fi
  rm -f "$log"
}

for st in "${STAGES[@]}"; do
  run_safety_neg OC_MASTER "master open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_MASTER_INT "master open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_MASTER_PHANTOM "master open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_MASTER_RESET "master open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_MASTER_POC "master open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_MASTER_ADSB "master open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_MASTER_VI "master open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_CLIENT "client open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_CLIENT_INT "client open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_CLIENT_PHANTOM "client open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_CLIENT_RESET "client open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_CLIENT_POC "client open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg OC_CLIENT_VI "client open-collector FPGA pin is not 0 or released" tb_safety_neg "$st"
  run_safety_neg WIN_MASTER "master bus transmit enable is on outside the ownership window" tb_safety_neg "$st"
  run_safety_neg WIN_CLIENT "client control transmit enable is on while pHLDA is low" tb_safety_neg "$st"
  run_safety_neg WIN_CLIENT_ADDR "client address" tb_safety_neg "$st"
  run_safety_neg WIN_CLIENT_DO "client DO transmit enable is on while pHLDA is low" tb_safety_neg "$st"
  run_safety_neg FD_MASTER "master F_D" tb_safety_neg "$st"
  run_safety_neg FD_CLIENT "client F_D" tb_safety_neg "$st"
  # Unconfigured FPGA address pins float, so an enabled translator can leave
  # the address at the terminator. The configuration check must still fail,
  # for example because a pulled status pin is then driven onto the bus.
  run_safety_neg CFG_OE "CONFIG: a " tb_s100_config "$st"
  run_safety_neg CFG_OE_CLIENT "CONFIG: a " tb_s100_config "$st"
  run_safety_neg CFG_PHI "CONFIG: PHI is not low" tb_s100_config "$st"
done

# A second driver left on pSYNC after the give-back window must fail.
# The negative uses the same stage as this invocation. A STRUCT or TIMING
# request must not fall back to the behavioural boards.
for st in "${STAGES[@]}"; do
  LATE_LOG="$(mktemp -t cosim_late.XXXXXX)"
  late_gens=(-gSIM_STAGE="$st" -gFAULT=CTL_LATE)
  if [[ "$st" == "TIMING" ]]; then
    late_gens+=(-gCORNER=TYP)
  fi
  nvc --std=2008 --work="$WORK_DIR" -e "${late_gens[@]}" tb_s100_system >/dev/null
  set +e
  nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error tb_s100_system >"$LATE_LOG" 2>&1
  late_rc=$?
  set -e
  if [[ $late_rc -ne 0 ]] \
     && grep -q "SIM_STAGE=$st" "$LATE_LOG" \
     && grep -q "second strong driver on pSYNC" "$LATE_LOG"; then
    echo ">>> NEG CTL_LATE $st: FAIL as required"
  else
    echo ">>> NEG CTL_LATE $st: monitor did not fail"
    cat "$LATE_LOG"
    exit 1
  fi
  rm -f "$LATE_LOG"
done
OVERALL_RC=0
FAILED_RUNS=()
FINDING_RUNS=()
LAST_WAVE=""
TELEMETRY_FILE="$(mktemp -t cosim_telemetry.XXXXXX)"
trap 'rm -f "$TELEMETRY_FILE"' EXIT
RUN_COUNT=0
GATE_COUNT=0
FINDING_COUNT=0
T_START=$SECONDS

# run_one LABEL STAGE KIND [generic=value ...]
#   KIND: gate    - failure makes the script exit non-zero
#         finding - failure is reported as a known finding (listed under FINDINGS in the verdict)
#   The first run of each stage prints the full simulator log, later runs one line.
run_one() {
  local label="$1" st="$2" kind="$3"; shift 3
  local gens=(-gSIM_STAGE="$st")
  local g
  for g in "$@"; do gens+=("-g$g"); done
  RUN_COUNT=$((RUN_COUNT + 1))
  if [[ "$kind" == "finding" ]]; then FINDING_COUNT=$((FINDING_COUNT + 1)); else GATE_COUNT=$((GATE_COUNT + 1)); fi
  local LOG; LOG="$(mktemp -t "cosim_run.XXXXXX")"
  nvc --std=2008 --work="$WORK_DIR" -e "${gens[@]}" tb_s100_system >"$LOG" 2>&1 || { cat "$LOG"; rm -f "$LOG"; return 2; }
  : >"$LOG"
  local rc
  set +e
  if [[ $DO_WAVE -eq 1 && "$label" == "$st" ]]; then
    mkdir -p "$WAVE_DIR"
    LAST_WAVE="$WAVE_DIR/tb_s100_${st}.fst"
    nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error --format=fst --wave="$LAST_WAVE" tb_s100_system >"$LOG" 2>&1
  else
    nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error tb_s100_system >"$LOG" 2>&1
  fi
  rc=$?
  set -e
  # A run passes only if the simulator exits with 0 AND the testbench
  # printed its PASS verdict (guards against a run that ends early).
  if [[ $rc -eq 0 ]] && ! grep -q "COSIM RESULT \[$st\]: PASS" "$LOG"; then
    rc=1
  fi
  if [[ "$label" == "$st" || $VERBOSE -eq 1 ]]; then
    echo "-----------------------------------------------------------------------"
    echo "Running tb_s100_system ($label)"
    echo "-----------------------------------------------------------------------"
    cat "$LOG"
  fi
  if [[ $rc -eq 0 ]]; then
    grep "Timing telemetry:" "$LOG" | sed "s/^.*Timing telemetry: /$label|/" >>"$TELEMETRY_FILE" || true
    echo ">>> $label: PASS"
  elif [[ "$kind" == "finding" ]]; then
    echo ">>> $label: FAIL (known finding, not gating)"
    grep -E "\*\* Error" "$LOG" | sed 's/^[^:]*: [0-9a-z+ ]*: //' | sort | uniq -c | sort -rn | head -4 | sed 's/^/      /'
    FINDING_RUNS+=("$label")
    if [[ $STRICT -eq 1 ]]; then OVERALL_RC=1; fi
  else
    echo ">>> $label: FAIL (code $rc)"
    grep -E "\*\* Error" "$LOG" | head -3 | sed 's/^/      /'
    OVERALL_RC=1
    FAILED_RUNS+=("$label")
  fi
  rm -f "$LOG"
}

# run_sio2 LABEL STAGE CFG [generic=value ...]
#   tb_s100_sio2 (SIO-2 serial personality, boot ROM, 8080 model), see sim/README.md.
#   Prints the verdict and, for the first run of each CFG, the summary lines.
run_sio2() {
  local label="$1" st="$2" cfg="$3"; shift 3
  local gens=(-gSIM_STAGE="$st" -gCFG="$cfg")
  local g
  for g in "$@"; do gens+=("-g$g"); done
  RUN_COUNT=$((RUN_COUNT + 1))
  GATE_COUNT=$((GATE_COUNT + 1))
  local LOG; LOG="$(mktemp -t "cosim_sio2.XXXXXX")"
  if ! nvc --std=2008 --work="$WORK_DIR" -e "${gens[@]}" tb_s100_sio2 >"$LOG" 2>&1; then
    cat "$LOG"; rm -f "$LOG"
    echo ">>> $label: FAIL (elaboration)"
    OVERALL_RC=1; FAILED_RUNS+=("$label")
    return 0
  fi
  : >"$LOG"
  local rc
  set +e
  nvc --std=2008 --work="$WORK_DIR" -r --exit-severity=error tb_s100_sio2 >"$LOG" 2>&1
  rc=$?
  set -e
  if [[ $rc -eq 0 ]] && ! grep -q "SIO2 RESULT \[$cfg/$st\]: PASS" "$LOG"; then
    rc=1
  fi
  if [[ $rc -eq 0 ]]; then
    if [[ $VERBOSE -eq 1 ]]; then
      cat "$LOG"
    else
      grep -E "Checks passed|Coverage:|Timing:|PHANTOM\*:|Other card:" "$LOG" | sed 's/^.*Note: [0-9a-z+]*: /      /' | head -5
    fi
    echo ">>> $label: PASS"
  else
    grep -E "\*\* (Error|Fatal)|\[FAIL\]|COVERAGE FAIL" "$LOG" | head -12 | sed 's/^/      /'
    echo ">>> $label: FAIL (code $rc)"
    OVERALL_RC=1; FAILED_RUNS+=("$label")
  fi
  rm -f "$LOG"
}

run_sio2_set() {
  local st="$1"; shift
  local cfg
  for cfg in FAST LOADER REAL_BAUD SIO_ONLY PHANTOM; do
    run_sio2 "SIO2 $cfg $st${*:+ $*}" "$st" "$cfg" "$@"
  done
}

for st in "${STAGES[@]}"; do
  # Default client image: DMA_CTRL_EN false. A write to the DMA ports must
  # not take the bus. One run per requested stage; TIMING uses the TYP corner.
  if [[ "$st" == "TIMING" ]]; then
    run_one "DMA_OFF $st" "$st" gate CLIENT_DMA=false CORNER=TYP
  else
    run_one "DMA_OFF $st" "$st" gate CLIENT_DMA=false
  fi
  if [[ "$st" != "TIMING" ]]; then
    run_one "$st" "$st" gate
    run_sio2_set "$st"
    continue
  fi
  # Base TIMING run first (full log), then the corner/phase/frequency matrix.
  run_one TIMING TIMING gate CORNER=TYP
  run_sio2_set TIMING CORNER=TYP
  if [[ $DO_SWEEP -eq 1 ]]; then
    for corner in "${GATE_CORNERS[@]}"; do
      for ph in "${PHASES_PS[@]}"; do
        [[ "$corner" == "TYP" && "$ph" == "0" ]] && continue
        run_one "TIMING $corner phase=${ph}ps ppm=0" TIMING gate CORNER="$corner" CLIENT_PHASE_PS="$ph"
      done
      for ppm in "${PPMS[@]}"; do
        run_one "TIMING $corner phase=0ps ppm=$ppm" TIMING gate CORNER="$corner" CLIENT_PPM="$ppm"
      done
    done
    for corner in MIN MAX SETUP_WC; do
      run_sio2 "SIO2 FAST TIMING $corner phase=3000ps" TIMING FAST CORNER="$corner" CLIENT_PHASE_PS=3000
      run_sio2 "SIO2 PHANTOM TIMING $corner phase=3000ps" TIMING PHANTOM CORNER="$corner" CLIENT_PHASE_PS=3000
      run_sio2 "SIO2 LOADER TIMING $corner phase=3000ps" TIMING LOADER CORNER="$corner" CLIENT_PHASE_PS=3000
    done
    # HOLD_WC is a gating corner. A second strong driver on pSYNC fails the suite.
    run_one "TIMING HOLD_WC (strobe path late, data path early)" TIMING gate CORNER=HOLD_WC
    run_one "TIMING HOLD_WC CPA_MODE=CORNER (CP-A 12..65 ns)" TIMING gate CORNER=HOLD_WC CPA_MODE=CORNER
    # Known findings: the CP-A MWRT delay at its min/max instead of the 40 ns assumption.
    for corner in MIN MAX SETUP_WC; do
      run_one "TIMING $corner CPA_MODE=CORNER (CP-A 12..65 ns)" TIMING finding CORNER="$corner" CPA_MODE=CORNER
    done
    for corner in MIN MAX; do
      run_one "TIMING $corner CPA_MODE=CORNER_LS (CP-A 12..58 ns, 74LS00)" TIMING finding CORNER="$corner" CPA_MODE=CORNER_LS
    done
  fi
done

echo "-----------------------------------------------------------------------"
echo "Run time: $((SECONDS - T_START)) s for $RUN_COUNT simulator runs"
if [[ -s "$TELEMETRY_FILE" ]]; then
  echo "Worst-case TIMING telemetry over all PASSING runs (ns):"
  awk -F'|' '
    function val(s, key,   m) { if (match(s, key "=[-0-9]+ fs")) { m = substr(s, RSTART + length(key) + 1, RLENGTH - length(key) - 4); return m / 1e6 } return "" }
    function upd(key, kind, label, line,   v) {
      v = val(line, key); if (v == "") return
      if (!(key in best) || (kind == "min" && v < best[key]) || (kind == "max" && v > best[key])) { best[key] = v; who[key] = label }
    }
    $1 !~ /^TIMING/ { next }
    { n_runs++
      upd("max_di_valid", "max", $1, $2); upd("max_di_rel", "max", $1, $2)
      upd("min_addr_setup_before_psync_fall", "min", $1, $2); upd("max_mwrt_hold", "max", $1, $2)
      upd("min_dma_ad_margin", "min", $1, $2); upd("b2b_ad_margin", "min", $1, $2)
      upd("min_fd_turnaround", "min", $1, $2); upd("min_status_hold", "min", $1, $2)
      upd("min_ast", "min", $1, $2); upd("min_stdb", "min", $1, $2); upd("min_hold_after_pwr", "min", $1, $2)
      upd("min_hold_after_pwr_dma", "min", $1, $2); upd("min_aphi", "min", $1, $2)
      upd("min_pwr_width", "min", $1, $2); upd("min_pwr_width_dma", "min", $1, $2)
      upd("min_dwr", "min", $1, $2); upd("min_dwr_dma", "min", $1, $2); upd("min_stwr", "min", $1, $2)
      upd("min_dbas", "min", $1, $2); upd("min_dbas_dma", "min", $1, $2)
      upd("min_pwr_start", "min", $1, $2); upd("max_pwr_start", "max", $1, $2) }
    END { printf "  (%d TIMING runs passed)\n", n_runs
          n = split("max_di_valid max_di_rel min_addr_setup_before_psync_fall max_mwrt_hold min_dma_ad_margin b2b_ad_margin min_fd_turnaround min_status_hold min_ast min_stdb min_aphi min_hold_after_pwr min_hold_after_pwr_dma min_dbas min_dbas_dma min_pwr_width min_pwr_width_dma min_dwr min_dwr_dma min_stwr min_pwr_start max_pwr_start", k, " ")
          for (i = 1; i <= n; i++) if (k[i] in best) printf "  %-36s %9.3f   (%s)\n", k[i], best[k[i]], who[k[i]] }
  ' "$TELEMETRY_FILE"
fi

echo "======================================================================="
echo "GATING CHECKS (a failure makes the exit code non-zero): IEEE 696 tAST, tSTDB, tAphi,"
echo "  tWR (450 ns), tDWR (50 ns), tSTWR (30 ns), tWRASD (100 ns hold in every write cycle),"
echo "  tDBAS (50 ns address/status hold after pDBIN falls in every read cycle), tDBZ,"
echo "  MWRT hold, bus contention, scenarios (incl. a write with one wait state)."
if [[ ${#FAILED_RUNS[@]} -eq 0 ]]; then
  echo "  RESULT: PASS (${STAGES[*]}: $GATE_COUNT gating runs, $FINDING_COUNT finding runs)"
else
  echo "  RESULT: FAIL: ${#FAILED_RUNS[@]} of $GATE_COUNT gating runs, first: ${FAILED_RUNS[0]}"
  for f in "${FAILED_RUNS[@]:1:4}"; do echo "                    then: $f"; done
fi
echo "FINDINGS (known design margins, not gating; --strict makes them gating):"
if [[ ${#FINDING_RUNS[@]} -gt 0 ]]; then
  echo "  ${#FINDING_RUNS[@]} finding run(s) fail:"
  for f in "${FINDING_RUNS[@]}"; do echo "      $f"; done
else
  echo "  none of the finding runs fails"
fi
if [[ $STRICT -eq 1 ]]; then
  if [[ $OVERALL_RC -eq 0 ]]; then
    echo "STRICT: all gating checks and all finding runs passed"
  else
    echo "STRICT: findings gate too, exit code 1"
  fi
fi
echo "EXIT CODE: $OVERALL_RC"

if [[ $DO_WAVE -eq 1 && -n "$LAST_WAVE" ]]; then
  echo "Waveform saved to: $LAST_WAVE"
  echo "Inspect with: surfer $LAST_WAVE"
  if [[ $DO_SURFER -eq 1 ]]; then
    surfer "$LAST_WAVE" >/dev/null 2>&1 &
  fi
fi

exit "$OVERALL_RC"
