-------------------------------------------------------------------------------
-- cpa_mwrt.vhdl - Simple IMSAI CP-A Revision 4 front-panel model.
--
-- Verified against imsai_cp-a/imsai_cp-a.kicad_sch netlist:
--   U15 (74LS04): /~{SOUT}  = NOT sOUT
--   U25 (74LS00): /WR_OR_DEP = NOT (pWR* AND ~DEPOSIT)
--                 /~{MEM_WR} = NOT (/WR_OR_DEP AND /~{SOUT})
--                 /MWRITE_A  = NOT /~{MEM_WR}
--   U24 (8T97, OEa=GND): MWRT (pin 68) = /MWRITE_A
-- Result: MWRT is active HIGH ('1') whenever (pWR* = '0' or DEPOSIT = '1')
--         and sOUT = '0'.
--
-- Stage c delay: 40 ns across U15 + U25 + U24 is the project assumption
-- (s100-bus-client/docs/port-plan.md section 8.4; NOT measured on hardware).
-- The testbench passes it as T_MWRT; see CPA_MWRT/CPA_ASSUMED in s100_timing_pkg.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity cpa_mwrt is
  generic (
    T_MWRT : time := 40 ns
  );
  port (
    pwr_n   : in  std_logic;
    sout    : in  std_logic;
    deposit : in  std_logic := '0';  -- active high front-panel DEPOSIT pulse
    mwrt    : out std_logic
  );
end entity cpa_mwrt;

architecture behav of cpa_mwrt is
begin
  mwrt <= transport '1' after T_MWRT
            when ((to_x01(pwr_n) = '0' or to_x01(deposit) = '1') and to_x01(sout) = '0')
            else '0' after T_MWRT;
end architecture behav;
