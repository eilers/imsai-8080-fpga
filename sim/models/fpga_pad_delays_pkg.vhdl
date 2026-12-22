-------------------------------------------------------------------------------
-- fpga_pad_delays_pkg.vhdl - FPGA pad buffer delays for the TIMING stage.
--
-- GENERATED FILE, DO NOT EDIT BY HAND.
-- Generator: vivado/parse_timing_reports.py
-- Source:    Vivado report_timing output (master=master_timing_paths.rpt, client=client_timing_paths.rpt)
--
-- IBUF = pad to fabric, OBUF = fabric to pad. They are applied once per
-- FPGA pin by sim/board_gen/gen_board.py. Clock-tree insertion delay and
-- internal fabric routing are not included; run Vivado report_timing for
-- post-route min/max numbers (sim/docs/timing-sources.md section 4.3).
-------------------------------------------------------------------------------
library work;
use work.s100_timing_pkg.all;

package fpga_pad_delays_pkg is
  constant MASTER_IBUF : mmm_t := (mn => 0.231 ns, tp => 0.8695 ns, mx => 1.508 ns); -- min and max from the report; typical is the mean and was not measured
  constant MASTER_OBUF : mmm_t := (mn => 1.212 ns, tp => 2.4635 ns, mx => 3.715 ns); -- min and max from the report; typical is the mean and was not measured
  constant CLIENT_IBUF : mmm_t := (mn => 0.224 ns, tp => 0.8715 ns, mx => 1.519 ns); -- min and max from the report; typical is the mean and was not measured
  constant CLIENT_OBUF : mmm_t := (mn => 1.219 ns, tp => 2.4905 ns, mx => 3.762 ns); -- min and max from the report; typical is the mean and was not measured
end package fpga_pad_delays_pkg;
