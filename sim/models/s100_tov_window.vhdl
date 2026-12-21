-------------------------------------------------------------------------------
-- s100_tov_window.vhdl - IEEE 696 Table 9 tOV overlap window.
--
-- tOV is the time both bus masters may drive the control lines together
-- during a bus transfer. Table 9 sets a minimum of 0.4 cycle, 200 ns at
-- 2 MHz. This block marks the hand-over and give-back intervals in which
-- that overlap is legal. A second strong driver outside those intervals
-- is still a fight.
--
-- Hand-over (XS I): from pHLDA rising until CDSB* falls, and for at most
-- 1 us. The client waits 250 ns and then the next PHI edge before CDSB*.
-- Give-back (XS II): 200 ns after pHLDA falls, the Table 9 tOV minimum.
-- The client holds the control lines for 30 ns after synchronized pHLDA
-- is low, and the translators add their disable delay.
--
-- Abbreviations: IEEE = Institute of Electrical and Electronics Engineers;
-- pHLDA = hold acknowledge; CDSB* = control-output disable, active low;
-- XS I, XS II = bus-transfer states take over and give back; tOV = overlap time.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity s100_tov_window is
  port (
    phlda      : in  std_logic;
    cdsb_n     : in  std_logic;
    overlap_ok : out boolean := false
  );
end entity s100_tov_window;

architecture sim of s100_tov_window is
  constant T_XS1_MAX : time := 1 us;
  constant T_XS2     : time := 200 ns;
  signal xs1_ok : boolean := false;
  signal xs2_ok : boolean := false;
begin
  overlap_ok <= xs1_ok or xs2_ok;

  xs1 : process
  begin
    wait until to_x01(phlda) = '1';
    xs1_ok <= true;
    -- End at CDSB* low, at pHLDA low, or at the 1 us cap.
    wait until to_x01(cdsb_n) = '0' or to_x01(phlda) = '0' for T_XS1_MAX;
    xs1_ok <= false;
    wait until to_x01(phlda) = '0';
  end process;

  xs2 : process
    variable prev : std_logic := '0';
  begin
    wait on phlda;
    -- Open on the falling edge only. A level check would reopen while
    -- pHLDA stays low.
    if to_x01(prev) = '1' and to_x01(phlda) = '0' then
      xs2_ok <= true;
      wait for T_XS2;
      xs2_ok <= false;
    end if;
    prev := phlda;
  end process;
end architecture sim;
