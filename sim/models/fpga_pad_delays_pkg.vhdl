-------------------------------------------------------------------------------
-- fpga_pad_delays_pkg.vhdl - FPGA pad buffer delays for the TIMING stage.
--
-- GENERATED FILE, DO NOT EDIT BY HAND.
-- Generator: vivado/parse_timing_reports.py
-- Source:    DS181 v1.27.1 Table 17 max + placeholder min/typ (no Vivado report parsed)
--
-- IBUF = pad to fabric, OBUF = fabric to pad. They are applied once per
-- FPGA pin by sim/board_gen/gen_board.py. Clock-tree insertion delay and
-- internal fabric routing are not included; run Vivado report_timing for
-- post-route min/max numbers (sim/docs/timing-sources.md section 4.3).
-------------------------------------------------------------------------------
library work;
use work.s100_timing_pkg.all;

package fpga_pad_delays_pkg is
  constant MASTER_IBUF : mmm_t := (mn => 0.500 ns, tp => 1.000 ns, mx => 1.410 ns); -- mn/tp: placeholder; mx: datasheet (DS181 v1.27.1 T17 TIOPI, cell only)
  constant MASTER_OBUF : mmm_t := (mn => 1.500 ns, tp => 2.930 ns, mx => 3.900 ns); -- mn: placeholder; tp/mx: datasheet (DS181 v1.27.1 T17 TIOOP F12/S8)
  constant CLIENT_IBUF : mmm_t := (mn => 0.500 ns, tp => 1.000 ns, mx => 1.410 ns); -- mn/tp: placeholder; mx: datasheet (DS181 v1.27.1 T17 TIOPI, cell only)
  constant CLIENT_OBUF : mmm_t := (mn => 1.500 ns, tp => 2.930 ns, mx => 3.900 ns); -- mn: placeholder; tp/mx: datasheet (DS181 v1.27.1 T17 TIOOP F12/S8)
end package fpga_pad_delays_pkg;
