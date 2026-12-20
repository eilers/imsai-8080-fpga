-------------------------------------------------------------------------------
-- fpga_pad_delays_pkg.vhdl - FPGA pad buffer delays for the TIMING stage.
--
-- GENERATED FILE, DO NOT EDIT BY HAND.
-- Generator: vivado/parse_timing_reports.py
-- Source:    placeholder assumptions (no Vivado report parsed)
--
-- IBUF = pad to fabric, OBUF = fabric to pad. They are applied once per
-- FPGA pin by sim/board_gen/gen_board.py. Clock-tree insertion delay is not
-- included; the client clock phase sweep in the testbench covers it.
-------------------------------------------------------------------------------
library work;
use work.s100_timing_pkg.all;

package fpga_pad_delays_pkg is
  constant MASTER_IBUF : mmm_t := (mn => 1.000 ns, tp => 3.000 ns, mx => 5.000 ns);
  constant MASTER_OBUF : mmm_t := (mn => 1.500 ns, tp => 2.930 ns, mx => 3.900 ns);
  constant CLIENT_IBUF : mmm_t := (mn => 1.000 ns, tp => 3.000 ns, mx => 5.000 ns);
  constant CLIENT_OBUF : mmm_t := (mn => 1.500 ns, tp => 2.930 ns, mx => 3.900 ns);
end package fpga_pad_delays_pkg;
