#!/usr/bin/env python3
"""
parse_timing_reports.py - write sim/models/fpga_pad_delays_pkg.vhdl.

The package holds the FPGA pad buffer delays (input buffer, output buffer) of
both FPGAs as min/typ/max constants for the TIMING stage of sim/run_cosim.sh.
A report run writes this file. The committed package holds the measured
data-pad delays and was written by hand, not by this parser.

Two ways to produce it:

  --placeholder --out FILE
      Write the package with conservative placeholder values (assumptions, not
      measurements). --out is required. The committed measured package is not
      overwritten.

  --client CLIENT.rpt --master MASTER.rpt
      Parse `report_timing` output written by vivado/timing_reports.tcl (the
      files <top>_timing_paths.rpt) and write the delays found there.

Only the Python 3 standard library is used.

How the numbers are derived from the reports
--------------------------------------------
Each path block ("Slack (...)") has a "Path Type:" line. The line starts with
"Max" or "Setup" for the slow-corner maximum, or with "Min" or "Hold" for the
fast-corner minimum. The delay of every IBUF and OBUF cell on the path (the
"Prop_ibuf_*"/"Prop_obuf_*" lines, column "Incr") is collected. An IBUF on the
clock pin clk_100mhz is not a data-pad delay and is left out:

  max = largest delay seen on any "Max ..." path
  min = smallest delay seen on any "Min ..." path
  typ = (min + max) / 2   (Vivado reports no typical corner; typical was not measured)

If a report holds only one of the two path types, the missing side is taken
from the same value (min == max) and a warning is printed. Delays are the cell
delays only; routing between the buffers and logic delays are not included.
They show up in the "route" and "logic" parts of the full pin-to-pin path and
are printed per path as information (--verbose).
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUT = REPO_ROOT / "sim" / "models" / "fpga_pad_delays_pkg.vhdl"

# Datasheet max + placeholder min/typ (ns) for XC7A15T-1CSG324C (TE0725-04-21C-1-A),
# AMD/Xilinx DS181 v1.27.1 (Jul 2024), Table 17 (speed grade -1, VCCINT=1.0 V):
#   IBUF: mx = 1.41 ns datasheet (TIOPI, LVCMOS33, cell only - no fabric routing);
#         mn = 0.50 ns, tp = 1.00 ns placeholders (DS181 gives slow-corner max only)
#   OBUF: mx = 3.90 ns datasheet (TIOOP LVCMOS33_S8; conservatively covers Vivado
#         default LVCMOS33_S12 = 3.46 ns); tp = 2.93 ns datasheet (TIOOP LVCMOS33_F12);
#         mn = 1.50 ns placeholder (DS181 gives slow-corner max only)
PLACEHOLDER = {
    "IBUF": (0.50, 1.00, 1.41),
    "OBUF": (1.50, 2.93, 3.90),
}
PLACEHOLDER_COMMENTS = {
    "IBUF": "mn/tp: placeholder; mx: datasheet (DS181 v1.27.1 T17 TIOPI, cell only)",
    "OBUF": "mn: placeholder; tp/mx: datasheet (DS181 v1.27.1 T17 TIOOP F12/S8)",
}


@dataclass
class PathInfo:
    source: str = ""
    dest: str = ""
    kind: str = ""  # "max" or "min"
    data_path_delay: Optional[float] = None
    ibuf: List[float] = field(default_factory=list)
    obuf: List[float] = field(default_factory=list)


@dataclass
class BufferDelays:
    ibuf_min: Optional[float] = None
    ibuf_max: Optional[float] = None
    obuf_min: Optional[float] = None
    obuf_max: Optional[float] = None


_SLACK = re.compile(r"^\s*Slack\b")  # "Slack (MET) :" and, for unconstrained paths, "Slack:  inf"
_SOURCE = re.compile(r"^\s*Source:\s+(\S+)")
_DEST = re.compile(r"^\s*Destination:\s+(\S+)")
_PTYPE = re.compile(r"^\s*Path Type:\s+(Max|Min|Setup|Hold)\b", re.IGNORECASE)
_CLOCK_PIN = "clk_100mhz"
_DPD = re.compile(r"^\s*Data Path Delay:\s+(-?[\d.]+)\s*ns")
# e.g. "    G11                  IBUF (Prop_ibuf_I_O)         1.004     1.004 r  f_phlda_IBUF_inst/O"
_CELL = re.compile(r"\b(IBUF\w*|OBUF\w*|IBUFDS\w*)\s+\(Prop_\w+\)\s+(-?[\d.]+)\s+(-?[\d.]+)")


def clock_ibuf(source: str, line: str) -> bool:
    """True when this IBUF belongs to the clock pin, not to a data pad."""
    port = source.split("[", 1)[0]
    return port == _CLOCK_PIN or _CLOCK_PIN in line


def parse_report(text: str) -> List[PathInfo]:
    paths: List[PathInfo] = []
    cur: Optional[PathInfo] = None
    for line in text.splitlines():
        if _SLACK.match(line):
            cur = PathInfo()
            paths.append(cur)
            continue
        if cur is None:
            continue
        m = _SOURCE.match(line)
        if m and not cur.source:
            cur.source = m.group(1)
            continue
        m = _DEST.match(line)
        if m and not cur.dest:
            cur.dest = m.group(1)
            continue
        m = _PTYPE.match(line)
        if m:
            word = m.group(1).lower()
            # Setup is the slow-corner maximum check. Hold is the fast-corner minimum check.
            cur.kind = "max" if word in ("max", "setup") else "min"
            continue
        m = _DPD.match(line)
        if m:
            cur.data_path_delay = float(m.group(1))
            continue
        m = _CELL.search(line)
        if m:
            kind, incr = m.group(1), float(m.group(2))
            if kind.startswith("IBUF"):
                if not clock_ibuf(cur.source, line):
                    cur.ibuf.append(incr)
            elif kind.startswith("OBUF"):
                cur.obuf.append(incr)
    return paths


def summarize(paths: List[PathInfo], label: str, verbose: bool) -> BufferDelays:
    bd = BufferDelays()
    for p in paths:
        if verbose:
            print(
                f"  [{label}] {p.kind or '?':3s} {p.source or '?'} -> {p.dest or '?'}"
                f"  total={p.data_path_delay} ibuf={p.ibuf} obuf={p.obuf}"
            )
        if not p.kind:
            print(f"warning: [{label}] path without 'Path Type' ignored", file=sys.stderr)
            continue
        for d in p.ibuf:
            if p.kind == "max":
                bd.ibuf_max = d if bd.ibuf_max is None else max(bd.ibuf_max, d)
            else:
                bd.ibuf_min = d if bd.ibuf_min is None else min(bd.ibuf_min, d)
        for d in p.obuf:
            if p.kind == "max":
                bd.obuf_max = d if bd.obuf_max is None else max(bd.obuf_max, d)
            else:
                bd.obuf_min = d if bd.obuf_min is None else min(bd.obuf_min, d)
    return bd


def triple(mn: Optional[float], mx: Optional[float], what: str) -> Tuple[float, float, float]:
    if mn is None and mx is None:
        raise SystemExit(f"error: no {what} delay found in the reports")
    if mn is None:
        print(f"warning: no min {what} delay found, using max", file=sys.stderr)
        mn = mx
    if mx is None:
        print(f"warning: no max {what} delay found, using min", file=sys.stderr)
        mx = mn
    assert mn is not None and mx is not None
    if mn > mx:
        raise SystemExit(f"error: {what}: min {mn} ns is larger than max {mx} ns")
    return (mn, (mn + mx) / 2.0, mx)


def ns(v: float) -> str:
    """Write a delay without rounding the arithmetic mean to three decimals."""
    text = f"{v:.6f}".rstrip("0")
    if text.endswith("."):
        text += "000"
    else:
        whole, frac = text.split(".")
        if len(frac) < 3:
            text = f"{whole}.{frac.ljust(3, '0')}"
    return f"{text} ns"


def render(
    values: Dict[str, Dict[str, Tuple[float, float, float]]],
    source: str,
    comments: Optional[Dict[str, str]] = None,
) -> str:
    out: List[str] = []
    w = out.append
    w("-" * 79)
    w("-- fpga_pad_delays_pkg.vhdl - FPGA pad buffer delays for the TIMING stage.")
    w("--")
    w("-- GENERATED FILE, DO NOT EDIT BY HAND.")
    w("-- Generator: vivado/parse_timing_reports.py")
    w(f"-- Source:    {source}")
    w("--")
    w("-- IBUF = pad to fabric, OBUF = fabric to pad. They are applied once per")
    w("-- FPGA pin by sim/board_gen/gen_board.py. Clock-tree insertion delay and")
    w("-- internal fabric routing are not included; run Vivado report_timing for")
    w("-- post-route min/max numbers (sim/docs/timing-sources.md section 4.3).")
    w("-" * 79)
    w("library work;")
    w("use work.s100_timing_pkg.all;")
    w("")
    w("package fpga_pad_delays_pkg is")
    for fpga in ("MASTER", "CLIENT"):
        for buf in ("IBUF", "OBUF"):
            mn, tp, mx = values[fpga][buf]
            if comments and buf in comments:
                suffix = f" -- {comments[buf]}"
            elif comments is None:
                suffix = " -- min and max from the report; typical is the mean and was not measured"
            else:
                suffix = ""
            w(f"  constant {fpga}_{buf} : mmm_t := (mn => {ns(mn)}, tp => {ns(tp)}, mx => {ns(mx)});{suffix}")
    w("end package fpga_pad_delays_pkg;")
    return "\n".join(out) + "\n"


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--placeholder", action="store_true", help="write the placeholder package")
    ap.add_argument("--client", type=Path, help="client report_timing file")
    ap.add_argument("--master", type=Path, help="master report_timing file")
    ap.add_argument("--out", type=Path, default=None, help=f"output file (report run default {DEFAULT_OUT})")
    ap.add_argument("--verbose", action="store_true", help="print every parsed path")
    args = ap.parse_args()

    if args.placeholder == bool(args.client or args.master):
        ap.error("use either --placeholder or both --client and --master")

    if args.placeholder:
        if args.out is None:
            ap.error("--placeholder requires --out; the committed measured package is not overwritten")
        if args.out.resolve() == DEFAULT_OUT.resolve():
            ap.error("--placeholder must not overwrite the measured package; pass a different --out")
    elif args.out is None:
        args.out = DEFAULT_OUT

    values: Dict[str, Dict[str, Tuple[float, float, float]]] = {}
    comments: Optional[Dict[str, str]] = None
    if args.placeholder:
        for fpga in ("MASTER", "CLIENT"):
            values[fpga] = dict(PLACEHOLDER)
        comments = PLACEHOLDER_COMMENTS
        source = "DS181 v1.27.1 Table 17 max + placeholder min/typ (no Vivado report parsed)"
    else:
        if not (args.client and args.master):
            ap.error("--client and --master are both required")
        names = []
        for fpga, path in (("MASTER", args.master), ("CLIENT", args.client)):
            paths = parse_report(path.read_text())
            if not paths:
                raise SystemExit(f"error: no timing paths found in {path}")
            bd = summarize(paths, fpga, args.verbose)
            values[fpga] = {
                "IBUF": triple(bd.ibuf_min, bd.ibuf_max, f"{fpga} IBUF"),
                "OBUF": triple(bd.obuf_min, bd.obuf_max, f"{fpga} OBUF"),
            }
            names.append(f"{fpga.lower()}={path.name}")
        source = "Vivado report_timing output (" + ", ".join(names) + ")"

    args.out.write_text(render(values, source, comments))
    print(f"wrote {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
