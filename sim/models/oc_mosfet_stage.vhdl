-------------------------------------------------------------------------------
-- oc_mosfet_stage.vhdl - Models for the TN0702N3-G open-collector MOSFET
-- translator stages on both S-100 boards.
--
-- Two circuit topologies exist in the KiCad schematics:
--   1. oc_mosfet_stage (bidirectional pass-gate, e.g. client Q1..Q16,
--      master Q1..Q7, Q9..Q29): Gate tied to +3.3 V, Source on FPGA net
--      (with 10 kOhm pull-up RN* to +3.3 V), Drain on S-100 bus net.
--      Pulling either side to '0' pulls the other side to '0' without
--      self-latching at '0'.
--   2. oc_lowside_switch (unidirectional open-drain driver, client Q17..Q20):
--      Source tied to 0 V, Gate driven active-high by f_dsb_drv / f_cdsb_drv
--      (with 10 kOhm pull-down R11/R12), Drain on ADSB*/SDSB*/DODSB*/CDSB*.
--
-- Stage c timing (NOT verified against hardware measurements):
--   TN0702N3-G switch delay: see FET_TPD in s100_timing_pkg (mx = 30 ns td(OFF)
--   from Microchip DS20005941A; mn/tp placeholders; RC pull-up not modeled).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity oc_mosfet_stage is
  generic (
    T_PD        : time := 0 ns;
    HAS_PULLUP  : boolean := true; -- board 10 kOhm pull-up (RN*) on f_sig
    -- Extra delay for the FPGA pad buffers (output buffer when the FPGA pulls
    -- the bus low, input buffer when the bus pulls the FPGA pin low).
    T_EXT_F2B   : time := 0 ns;
    T_EXT_B2F   : time := 0 ns
  );
  port (
    f_sig   : inout std_logic;
    bus_sig : inout std_logic
  );
end entity oc_mosfet_stage;

architecture behav of oc_mosfet_stage is
  constant T_F2B : time := T_PD + T_EXT_F2B;
  constant T_B2F : time := T_PD + T_EXT_B2F;
begin
  -- Optional on-board 10 kOhm pull-up resistor to 3.3 V on the FPGA side.
  f_sig <= 'H' when HAS_PULLUP else 'Z';

  -- Non-latching bidirectional pass-FET state machine:
  -- drives ONLY the opposite side while the initiating side stays '0'.
  pass_proc : process
  begin
    f_sig   <= 'H' when HAS_PULLUP else 'Z';
    bus_sig <= 'Z';

    if to_x01(f_sig) /= '0' and to_x01(bus_sig) /= '0' then
      wait on f_sig, bus_sig;
    end if;

    if to_x01(f_sig) = '0' then
      if T_F2B > 0 ns then
        wait for T_F2B;
      end if;
      while to_x01(f_sig) = '0' loop
        bus_sig <= '0';
        wait on f_sig;
      end loop;
      bus_sig <= 'Z';
      if T_F2B > 0 ns then
        wait for T_F2B;
      else
        wait for 0 ns;
      end if;
    elsif to_x01(bus_sig) = '0' then
      if T_B2F > 0 ns then
        wait for T_B2F;
      end if;
      while to_x01(bus_sig) = '0' loop
        f_sig <= '0';
        wait on bus_sig;
      end loop;
      f_sig <= 'H' when HAS_PULLUP else 'Z';
      if T_B2F > 0 ns then
        wait for T_B2F;
      else
        wait for 0 ns;
      end if;
    end if;
  end process;
end architecture behav;

-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity oc_lowside_switch is
  generic (
    T_PD : time := 0 ns
  );
  port (
    gate    : in    std_logic;
    bus_sig : inout std_logic
  );
end entity oc_lowside_switch;

architecture behav of oc_lowside_switch is
begin
  bus_sig <= transport '0' after T_PD when to_x01(gate) = '1'
             else 'Z' after T_PD;
end architecture behav;
