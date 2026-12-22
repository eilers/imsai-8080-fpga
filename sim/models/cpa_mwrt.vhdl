-------------------------------------------------------------------------------
-- cpa_mwrt.vhdl - Simple IMSAI CP-A Revision 4 front-panel model.
--
-- Verified against imsai_cp-a/imsai_cp-a.kicad_sch netlist and IMSAI CP-A Rev 4
-- Reference Manual (p. 4-16/4-17; Parastream ECO 24-0001 allows 74LS00 for U25):
--   U15 (74LS04): /~{SOUT}  = NOT sOUT  (static from T1, not on pWR* edge)
--   U25 (schematic 7400; fitted CP-A and ECO 24-0001: 74LS00):
--                 /WR_OR_DEP = NOT (pWR* AND ~DEPOSIT)
--                 /~{MEM_WR} = NOT (/WR_OR_DEP AND /~{SOUT})
--                 /MWRITE_A  = NOT /~{MEM_WR}
--   U24 (8T97, OEa=GND): MWRT (pin 68) = /MWRITE_A
-- Result: MWRT is active HIGH ('1') whenever (pWR* = '0' or DEPOSIT = '1')
--         and sOUT = '0'.
--
-- Stage c delay: 4-stage datasheet sum (U25A+U25B+U25C+U24) gives 12/34/65 ns
-- for 7400+8T97 (12/38/58 ns for ECO 24-0001 74LS00+8T97); see sim/docs/timing-sources.md.
-- Default testbench runs keep CPA_ASSUMED = 40 ns until measured on hardware;
-- CPA_MODE => "CORNER" uses CPA_MWRT in s100_timing_pkg.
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
    mwrt    : out std_logic;
    -- CP-A always drives MWRT strongly ('0' or '1'), never 'Z'.
    mwrt_strong : out std_logic := '1'
  );
end entity cpa_mwrt;

architecture behav of cpa_mwrt is
begin
  mwrt <= transport '1' after T_MWRT
            when ((to_x01(pwr_n) = '0' or to_x01(deposit) = '1') and to_x01(sout) = '0')
            else '0' after T_MWRT;
  mwrt_strong <= '1';
end architecture behav;
