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

    def test_placeholder_still_writes_datasheet_values(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "pkg.vhdl"
            r = run("--placeholder", "--out", str(out))
            self.assertEqual(r.returncode, 0, r.stderr)
            text = out.read_text()
        self.assertIn("MASTER_IBUF : mmm_t := (mn => 0.500 ns, tp => 1.000 ns, mx => 1.410 ns);", text)
        self.assertNotEqual(text, COMMITTED.read_text())

    def test_setup_and_hold_path_types(self):
        report = """
Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Setup (Max at Slow Process Corner)
  Data Path Delay:        4.000ns
    M4                   IBUF (Prop_ibuf_I_O)         1.400     1.400 r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         3.500     4.900 r  ls_di_tx_oe_n_OBUF_inst/O

Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Hold (Min at Fast Process Corner)
  Data Path Delay:        2.000ns
    M4                   IBUF (Prop_ibuf_I_O)         0.250     0.250 r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         1.300     1.550 r  ls_di_tx_oe_n_OBUF_inst/O
"""
        with tempfile.TemporaryDirectory() as tmp:
            rpt = Path(tmp) / "setup_hold.rpt"
            rpt.write_text(report)
            out = Path(tmp) / "pkg.vhdl"
            r = run("--client", str(rpt), "--master", str(rpt), "--out", str(out))
            self.assertEqual(r.returncode, 0, r.stderr)
            text = out.read_text()
        self.assertIn("CLIENT_IBUF : mmm_t := (mn => 0.250 ns, tp => 0.825 ns, mx => 1.400 ns);", text)
        self.assertIn("CLIENT_OBUF : mmm_t := (mn => 1.300 ns, tp => 2.400 ns, mx => 3.500 ns);", text)
        self.assertIn("typical is the mean and was not measured", text)

    def test_clock_pin_ibuf_is_excluded(self):
        report = """
Slack (MET) :             1.000ns
  Source:                 clk_100mhz
  Destination:            count_reg[0]/D
  Path Type:              Min at Fast Process Corner
  Data Path Delay:        0.400ns
    P17                  IBUF (Prop_ibuf_I_O)         0.246     0.246 r  clk_100mhz_IBUF_inst/O

Slack (MET) :             1.000ns
  Source:                 clk_100mhz
  Destination:            count_reg[0]/D
  Path Type:              Max at Slow Process Corner
  Data Path Delay:        0.800ns
    P17                  IBUF (Prop_ibuf_I_O)         0.900     0.900 r  clk_100mhz_IBUF_inst/O

Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Min at Fast Process Corner
  Data Path Delay:        2.000ns
    M4                   IBUF (Prop_ibuf_I_O)         0.400     0.400 r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         1.300     1.700 r  ls_di_tx_oe_n_OBUF_inst/O

Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Max at Slow Process Corner
  Data Path Delay:        4.000ns
    M4                   IBUF (Prop_ibuf_I_O)         1.200     1.200 r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         3.400     4.600 r  ls_di_tx_oe_n_OBUF_inst/O
"""
        with tempfile.TemporaryDirectory() as tmp:
            rpt = Path(tmp) / "clock.rpt"
            rpt.write_text(report)
            out = Path(tmp) / "pkg.vhdl"
            r = run("--client", str(rpt), "--master", str(rpt), "--out", str(out))
            self.assertEqual(r.returncode, 0, r.stderr)
            text = out.read_text()
        # 0.246 ns is the clock IBUF minimum and must not become the data-pad minimum.
        self.assertIn("CLIENT_IBUF : mmm_t := (mn => 0.400 ns, tp => 0.800 ns, mx => 1.200 ns);", text)
        self.assertNotIn("0.246 ns", text)


if __name__ == "__main__":
    unittest.main()
