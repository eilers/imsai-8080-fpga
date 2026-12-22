-------------------------------------------------------------------------------
-- fpga_pad_delays_pkg.vhdl - FPGA pad buffer delays for the TIMING stage.
--
-- Data-pad delays from the Vivado 2022.2 run on pull request 9 head 8502e13.
-- Clock-pin IBUF delays are not included. Vivado reported a fast-corner
-- minimum and a slow-corner maximum only. Typical is the arithmetic mean of
-- those two values. Typical was not measured.
--
-- IBUF = pad to fabric, OBUF = fabric to pad. They are applied once per
-- FPGA pin by sim/board_gen/gen_board.py. Clock-tree insertion delay and
-- internal fabric routing are not included.
-------------------------------------------------------------------------------
library work;
use work.s100_timing_pkg.all;

package fpga_pad_delays_pkg is
  -- min and max measured; typical is the mean and was not measured
  constant MASTER_IBUF : mmm_t := (mn => 0.231 ns, tp => 0.8695 ns, mx => 1.508 ns);
  constant MASTER_OBUF : mmm_t := (mn => 1.212 ns, tp => 2.4635 ns, mx => 3.715 ns);
  constant CLIENT_IBUF : mmm_t := (mn => 0.224 ns, tp => 0.8715 ns, mx => 1.519 ns);
  constant CLIENT_OBUF : mmm_t := (mn => 1.219 ns, tp => 2.497 ns, mx => 3.775 ns);
end package fpga_pad_delays_pkg;
