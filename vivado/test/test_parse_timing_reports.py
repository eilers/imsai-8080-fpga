#!/usr/bin/env python3
"""
Test of vivado/parse_timing_reports.py on hand-made SYNTHETIC reports.

The two .rpt files next to this test were written by hand in the layout of
Vivado report_timing output. They were NOT produced by Vivado and their numbers
are invented. The test only shows that the parser reads that layout and does the
arithmetic as documented; it says nothing about real Vivado output.

Run:  python3 vivado/test/test_parse_timing_reports.py
"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
PARSER = HERE.parent / "parse_timing_reports.py"
COMMITTED = HERE.parents[1] / "sim" / "models" / "fpga_pad_delays_pkg.vhdl"


def run(*args):
    return subprocess.run([sys.executable, str(PARSER), *args], capture_output=True, text=True)


class ParserTest(unittest.TestCase):
    def test_synthetic_reports(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "pkg.vhdl"
            r = run(
                "--client", str(HERE / "synthetic_client_timing_paths.rpt"),
                "--master", str(HERE / "synthetic_master_timing_paths.rpt"),
                "--out", str(out),
            )
            self.assertEqual(r.returncode, 0, r.stderr)
            text = out.read_text()
        # client: IBUF max 1.250 (unconstrained path, "Slack: inf"), min 0.700;
        #         OBUF max 3.900, min 1.600
        self.assertIn("CLIENT_IBUF : mmm_t := (mn => 0.700 ns, tp => 0.975 ns, mx => 1.250 ns);", text)
        self.assertIn("CLIENT_OBUF : mmm_t := (mn => 1.600 ns, tp => 2.750 ns, mx => 3.900 ns);", text)
        # master: OBUFT cells count as output buffers
        self.assertIn("MASTER_IBUF : mmm_t := (mn => 0.600 ns, tp => 0.850 ns, mx => 1.100 ns);", text)
        self.assertIn("MASTER_OBUF : mmm_t := (mn => 1.700 ns, tp => 2.750 ns, mx => 3.800 ns);", text)
        self.assertIn("GENERATED FILE", text)

    def test_empty_report_is_an_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            empty = Path(tmp) / "empty.rpt"
            empty.write_text("nothing here\n")
            r = run("--client", str(empty), "--master", str(empty), "--out", str(Path(tmp) / "x.vhdl"))
            self.assertNotEqual(r.returncode, 0)

    def test_placeholder_matches_committed_package(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "pkg.vhdl"
            r = run("--placeholder", "--out", str(out))
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(out.read_text(), COMMITTED.read_text())


if __name__ == "__main__":
    unittest.main()
