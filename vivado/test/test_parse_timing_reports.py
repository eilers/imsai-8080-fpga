#!/usr/bin/env python3
"""
Test of vivado/parse_timing_reports.py.

vivado_client_timing_paths.rpt and vivado_master_timing_paths.rpt are Vivado
2022.2 report_timing outputs. The test parses those reports and checks that
the result matches the committed pad-delay package. The synthetic_*.rpt files
are hand-made reports for the parser edge cases. The clock test uses Vivado
2022.2 Hold and Setup path types.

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

MEASURED = {
    "MASTER_IBUF": "constant MASTER_IBUF : mmm_t := (mn => 0.231 ns, tp => 0.8695 ns, mx => 1.508 ns);",
    "MASTER_OBUF": "constant MASTER_OBUF : mmm_t := (mn => 1.212 ns, tp => 2.4635 ns, mx => 3.715 ns);",
    "CLIENT_IBUF": "constant CLIENT_IBUF : mmm_t := (mn => 0.224 ns, tp => 0.8715 ns, mx => 1.519 ns);",
    "CLIENT_OBUF": "constant CLIENT_OBUF : mmm_t := (mn => 1.219 ns, tp => 2.4905 ns, mx => 3.762 ns);",
}


def run(*args):
    return subprocess.run([sys.executable, str(PARSER), *args], capture_output=True, text=True)


def pad_report(ibuf_min, ibuf_max, obuf_min, obuf_max):
    return f"""
Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Setup (Max at Slow Process Corner)
  Data Path Delay:        4.000ns
    M4                   IBUF (Prop_ibuf_I_O)         {ibuf_max:.3f}     {ibuf_max:.3f} r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         {obuf_max:.3f}     {obuf_max:.3f} r  ls_di_tx_oe_n_OBUF_inst/O

Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Hold (Min at Fast Process Corner)
  Data Path Delay:        2.000ns
    M4                   IBUF (Prop_ibuf_I_O)         {ibuf_min:.3f}     {ibuf_min:.3f} r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         {obuf_min:.3f}     {obuf_min:.3f} r  ls_di_tx_oe_n_OBUF_inst/O
"""


class ParserTest(unittest.TestCase):
    def test_committed_package_holds_measured_values(self):
        text = COMMITTED.read_text()
        for line in MEASURED.values():
            self.assertIn(line, text)

    def test_vivado_reports_produce_the_committed_package(self):
        client = HERE / "vivado_client_timing_paths.rpt"
        master = HERE / "vivado_master_timing_paths.rpt"
        self.assertTrue(client.is_file(), "Vivado client timing report is missing")
        self.assertTrue(master.is_file(), "Vivado master timing report is missing")
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "pkg.vhdl"
            r = run("--client", str(client), "--master", str(master), "--out", str(out))
            self.assertEqual(r.returncode, 0, r.stderr)
            text = out.read_text()
        for line in MEASURED.values():
            self.assertIn(line, text)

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

    def test_placeholder_does_not_overwrite_measured_package(self):
        before = COMMITTED.read_text()
        bare = run("--placeholder")
        self.assertNotEqual(bare.returncode, 0, bare.stdout)
        self.assertEqual(COMMITTED.read_text(), before)
        onto_measured = run("--placeholder", "--out", str(COMMITTED))
        self.assertNotEqual(onto_measured.returncode, 0, onto_measured.stdout)
        self.assertEqual(COMMITTED.read_text(), before)
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "pkg.vhdl"
            r = run("--placeholder", "--out", str(out))
            self.assertEqual(r.returncode, 0, r.stderr)
            text = out.read_text()
        self.assertIn("MASTER_IBUF : mmm_t := (mn => 0.500 ns, tp => 1.000 ns, mx => 1.410 ns);", text)
        self.assertEqual(COMMITTED.read_text(), before)

    def test_measured_typical_is_the_unrounded_mean(self):
        with tempfile.TemporaryDirectory() as tmp:
            master = Path(tmp) / "master.rpt"
            client = Path(tmp) / "client.rpt"
            master.write_text(pad_report(0.231, 1.508, 1.212, 3.705))
            client.write_text(pad_report(0.224, 1.519, 1.219, 3.767))
            out = Path(tmp) / "pkg.vhdl"
            r = run("--client", str(client), "--master", str(master), "--out", str(out))
            self.assertEqual(r.returncode, 0, r.stderr)
            text = out.read_text()
        # These reports are synthetic. They are not the committed package.
        for line in (
            "constant MASTER_IBUF : mmm_t := (mn => 0.231 ns, tp => 0.8695 ns, mx => 1.508 ns);",
            "constant MASTER_OBUF : mmm_t := (mn => 1.212 ns, tp => 2.4585 ns, mx => 3.705 ns);",
            "constant CLIENT_IBUF : mmm_t := (mn => 0.224 ns, tp => 0.8715 ns, mx => 1.519 ns);",
            "constant CLIENT_OBUF : mmm_t := (mn => 1.219 ns, tp => 2.493 ns, mx => 3.767 ns);",
        ):
            self.assertIn(line, text)
        self.assertNotIn("tp => 0.870 ns", text)
        self.assertNotIn("tp => 2.459 ns", text)
        self.assertNotIn("tp => 2.458 ns", text)
        self.assertNotIn("tp => 0.871 ns", text)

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

    def test_one_sided_report_is_an_error(self):
        setup_only = """
Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Setup (Max at Slow Process Corner)
  Data Path Delay:        4.000ns
    M4                   IBUF (Prop_ibuf_I_O)         1.400     1.400 r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         3.500     4.900 r  ls_di_tx_oe_n_OBUF_inst/O
"""
        hold_only = """
Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Hold (Min at Fast Process Corner)
  Data Path Delay:        2.000ns
    M4                   IBUF (Prop_ibuf_I_O)         0.250     0.250 r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         1.300     1.550 r  ls_di_tx_oe_n_OBUF_inst/O
"""
        with tempfile.TemporaryDirectory() as tmp:
            setup = Path(tmp) / "setup.rpt"
            hold = Path(tmp) / "hold.rpt"
            setup.write_text(setup_only)
            hold.write_text(hold_only)
            out = Path(tmp) / "pkg.vhdl"
            r_setup = run("--client", str(setup), "--master", str(setup), "--out", str(out))
            r_hold = run("--client", str(hold), "--master", str(hold), "--out", str(out))
            self.assertNotEqual(r_setup.returncode, 0, r_setup.stdout)
            self.assertNotEqual(r_hold.returncode, 0, r_hold.stdout)
            self.assertIn("one-sided report", r_setup.stderr + r_setup.stdout)
            self.assertFalse(out.exists())

    def test_clock_pin_ibuf_on_hold_and_setup_is_excluded(self):
        # Clock maximum 1.500 ns is larger than the data-pad maximum 1.200 ns.
        # A leak of either the clock minimum or the clock maximum changes the
        # written input-buffer delay.
        report = """
Slack (MET) :             1.000ns
  Source:                 clk_100mhz
  Destination:            count_reg[0]/D
  Path Type:              Hold (Min at Fast Process Corner)
  Data Path Delay:        0.400ns
    P17                  IBUF (Prop_ibuf_I_O)         0.246     0.246 r  clk_100mhz_IBUF_inst/O

Slack (MET) :             1.000ns
  Source:                 clk_100mhz
  Destination:            count_reg[0]/D
  Path Type:              Setup (Max at Slow Process Corner)
  Data Path Delay:        1.800ns
    P17                  IBUF (Prop_ibuf_I_O)         1.500     1.500 r  clk_100mhz_IBUF_inst/O

Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Hold (Min at Fast Process Corner)
  Data Path Delay:        2.000ns
    M4                   IBUF (Prop_ibuf_I_O)         0.400     0.400 r  f_pdbin_IBUF_inst/O
    E5                   OBUF (Prop_obuf_I_O)         1.300     1.700 r  ls_di_tx_oe_n_OBUF_inst/O

Slack (MET) :             1.000ns
  Source:                 f_pdbin
  Destination:            ls_di_tx_oe_n
  Path Type:              Setup (Max at Slow Process Corner)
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
        self.assertIn("CLIENT_IBUF : mmm_t := (mn => 0.400 ns, tp => 0.800 ns, mx => 1.200 ns);", text)
        self.assertNotIn("0.246 ns", text)
        self.assertNotIn("1.500 ns", text)


if __name__ == "__main__":
    unittest.main()
