#!/usr/bin/env bash
# program_flash.sh - store one bitstream in the TE0725 flash.
#
# A Hardware Manager "Program Device" of the .bit file loads the Field
# Programmable Gate Array (FPGA) and is lost when power is removed. This
# script writes the bitstream into the on-module flash, so the module
# loads it on the next power-up.
#
# Vivado 2022.2 on this machine is the Flatpak com.github.corna.Vivado.
# The host "vivado" binary fails on libtinfo.so.5. Set VIVADO_CMD to the
# Flatpak start. The sandbox must be allowed to read the bitstream.
#
# The bitstream must already contain BITSTREAM.CONFIG.SPI_32BIT_ADDR YES
# and BITSTREAM.CONFIG.SPI_BUSWIDTH 1. Those properties are in the master
# and revision 2 client constraint files. Rebuild before the first flash
# write. SPI here is the Serial Peripheral Interface.
#
# Environment:
#   VIVADO_CMD   command that starts Vivado (default: vivado)
#   HW_SERVER    Hardware Manager server (default: localhost:3121)
#   HW_TARGET    full target name, or empty to use the only open target.
#                The licensed adapter on this machine was
#                localhost:3121/xilinx_tcf/Xilinx/TE0000B18166A
#
# Usage:
#   vivado/program_flash.sh [--mcs-only] [--mcs FILE] BITSTREAM.bit
#     --mcs-only   write the memory file and do not touch the board
#     --mcs FILE   memory-file path (default: the bitstream path with .mcs)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ACTION=program
MCS=""
BIT=""

while [ $# -gt 0 ]; do
  case "$1" in
    --mcs-only) ACTION=mcs-only; shift ;;
    --mcs) MCS="${2:?}"; shift 2 ;;
    -h|--help) sed -n '2,28p' "$0"; exit 0 ;;
    --) shift; break ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *)
      if [ -n "$BIT" ]; then
        echo "only one bitstream path is accepted" >&2
        exit 2
      fi
      BIT="$1"
      shift
      ;;
  esac
done

if [ -z "$BIT" ]; then
  echo "usage: vivado/program_flash.sh [--mcs-only] [--mcs FILE] BITSTREAM.bit" >&2
  exit 2
fi
if [ ! -f "$BIT" ]; then
  echo "missing bitstream: $BIT" >&2
  exit 1
fi
BIT="$(readlink -f "$BIT")"
if [ -z "$MCS" ]; then
  MCS="${BIT%.*}.mcs"
fi
MCS="$(readlink -f "$MCS" 2>/dev/null || true)"
if [ -z "$MCS" ]; then
  # The memory file does not exist yet. Build its absolute path from the
  # parent directory, which must exist.
  echo "cannot resolve the memory-file path; pass --mcs with an existing directory" >&2
  exit 1
fi

VIVADO_CMD="${VIVADO_CMD:-vivado}"
# VIVADO_CMD may hold a command with arguments, so it is split on purpose.
# shellcheck disable=SC2206
VIVADO=($VIVADO_CMD)
if ! command -v "${VIVADO[0]}" >/dev/null 2>&1; then
  echo "cannot find '${VIVADO[0]}'. Set VIVADO_CMD, for example:" >&2
  echo "  export VIVADO_CMD='flatpak run com.github.corna.Vivado'" >&2
  exit 1
fi

SERVER="${HW_SERVER:-localhost:3121}"
TARGET="${HW_TARGET:-auto}"

echo "== $ACTION: $BIT -> $MCS"
"${VIVADO[@]}" -mode batch -nojournal -nolog \
  -source "$HERE/program_flash.tcl" \
  -tclargs "$BIT" "$MCS" "$ACTION" "$SERVER" "$TARGET"
