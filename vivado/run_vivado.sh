#!/usr/bin/env bash
# run_vivado.sh - run vivado/timing_reports.tcl for the master and/or client FPGA
# and turn the reports into sim/models/fpga_pad_delays_pkg.vhdl.
#
# Vivado 2022.2 is installed on Stefan's Bazzite machine as Flathub package
# com.github.corna.Vivado. The documented start is:
#   flatpak run com.github.corna.Vivado
# The cloud machine used to write this script does not have Vivado.
# The pad-delay run and the later report_io / DRC / CDC run on 22 December 2026
# used:
#   VIVADO_CMD=/home/bazzite/.local/share/digital-ide/vivado-bin/vivado
# because sourcing settings64.sh on the host failed on libtinfo.so.5.
# Those later results are in vivado/REMAINING_CHECKS.md.
#
# Environment:
#   VIVADO_SETTINGS  path of the Xilinx settings script to source (for example
#                    <install dir>/Vivado/<version>/settings64.sh). Optional if
#                    "vivado" is already on PATH.
#   VIVADO_CMD       command that starts Vivado with its normal arguments
#                    (default: vivado). Set it if you start Vivado through a
#                    launcher script of your own; the launcher must pass its
#                    arguments on to vivado unchanged.
#   VIVADO_GENERICS  optional, client only: space-separated NAME=VALUE overrides of
#                    top-level generics. A serial build for the DB9 adapter needs
#                    "ENABLE_SIO2=true ADP_FORCE_ENABLE=true". Without VIVADO_GENERICS
#                    the client is built in its default configuration (ENABLE_RAM=true
#                    ENABLE_SIO2=false ENABLE_BOOTROM=false, set explicitly in
#                    timing_reports.tcl; ADP_FORCE_ENABLE stays at the VHDL default false).
#                    Boolean values are written true/false.
#                    With VIVADO_GENERICS set the pad delay package is NOT written
#                    (it must come from the default configuration); use a separate
#                    --out directory so the default reports are not overwritten:
#                      VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" vivado/run_vivado.sh \
#                        --which client --out vivado/out_sio2
#
# Usage:
#   VIVADO_SETTINGS=/path/to/settings64.sh vivado/run_vivado.sh [options]
#     --which master|client|both   (default both)
#     --out DIR                    report directory (default vivado/out)
#     --timesim                    also write timing-simulation VHDL and SDF
#     --synth-only                 stop after synthesis
#     --no-parse                   do not write the pad delay package
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WHICH=both
OUT="$HERE/out"
EXTRA=()
PARSE=1

while [ $# -gt 0 ]; do
  case "$1" in
    --which) WHICH="${2:?}"; shift 2 ;;
    --out) OUT="${2:?}"; shift 2 ;;
    --timesim|--synth-only) EXTRA+=("$1"); shift ;;
    --no-parse) PARSE=0; shift ;;
    -h|--help) sed -n '2,32p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

case "$WHICH" in
  master|client) TOPS=("$WHICH") ;;
  both) TOPS=(master client) ;;
  *) echo "--which must be master, client or both" >&2; exit 2 ;;
esac

if [ -n "${VIVADO_SETTINGS:-}" ]; then
  if [ ! -f "$VIVADO_SETTINGS" ]; then
    echo "VIVADO_SETTINGS does not point to a file: $VIVADO_SETTINGS" >&2
    exit 1
  fi
  # shellcheck disable=SC1090
  source "$VIVADO_SETTINGS"
fi

VIVADO_CMD="${VIVADO_CMD:-vivado}"
# VIVADO_CMD may hold a command with arguments, so it is split on purpose.
# shellcheck disable=SC2206
VIVADO=($VIVADO_CMD)
if ! command -v "${VIVADO[0]}" >/dev/null 2>&1; then
  echo "cannot find '${VIVADO[0]}'. Set VIVADO_SETTINGS (settings64.sh) or VIVADO_CMD." >&2
  exit 1
fi

GENERIC_ARGS=()
if [ -n "${VIVADO_GENERICS:-}" ]; then
  for g in $VIVADO_GENERICS; do
    case "$g" in
      [A-Za-z_]*=?*) GENERIC_ARGS+=(--generic "$g") ;;
      *) echo "VIVADO_GENERICS: '$g' is not NAME=VALUE" >&2; exit 2 ;;
    esac
  done
  if [ "$WHICH" = master ]; then
    echo "VIVADO_GENERICS only applies to the client; use --which client or both" >&2
    exit 2
  fi
  if [ "$PARSE" = 1 ]; then
    echo "VIVADO_GENERICS is set: the pad delay package will not be written (default configuration only)." >&2
    PARSE=0
  fi
fi

mkdir -p "$OUT"
for top in "${TOPS[@]}"; do
  echo "== $top: synthesis, implementation, reports -> $OUT"
  top_args=(${EXTRA[@]+"${EXTRA[@]}"})
  if [ "$top" = client ]; then
    top_args+=(${GENERIC_ARGS[@]+"${GENERIC_ARGS[@]}"})
  fi
  "${VIVADO[@]}" -mode batch -nojournal -log "$OUT/${top}_vivado.log" \
    -source "$HERE/timing_reports.tcl" -tclargs "$top" "$OUT" ${top_args[@]+"${top_args[@]}"}
done

if [ "$PARSE" = 1 ] && [ "$WHICH" = both ]; then
  python3 "$HERE/parse_timing_reports.py" \
    --client "$OUT/client_timing_paths.rpt" --master "$OUT/master_timing_paths.rpt"
  echo "Pad delay package written. Run sim/run_cosim.sh to use it."
elif [ "$PARSE" = 1 ]; then
  echo "Pad delay package not written: both client and master reports are needed (--which both)."
fi
