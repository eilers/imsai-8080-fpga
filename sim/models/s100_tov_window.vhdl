-------------------------------------------------------------------------------
-- s100_tov_window.vhdl - IEEE 696 Table 9 tOV overlap window.
--
-- tOV is the time both bus masters may drive the control lines together
-- during a bus transfer. Table 9 sets a minimum of 0.4 cycle, 200 ns at
-- 2 MHz. This block marks the hand-over and give-back intervals in which
-- that overlap is legal. A second strong driver outside those intervals
-- is still a fight. The benches also require that a client take-over or
-- give-back overlap lasts at least 200 ns.
--
-- Hand-over (XS I): while pHLDA is high, CDSB* has not fallen, and the
-- client is driving. The 80 ns tail after CDSB* falls opens only while the
-- client is still driving, so the master disable delay stays inside the window.
-- Give-back (XS II): while the client still drives the control lines after
-- pHLDA falls, and only when the client drove them. tOV is a minimum, so
-- the window stays open until the client releases, at most 340 ns.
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
    client_ctl : in  std_logic := '0';
    overlap_ok : out boolean := false
  );
end entity s100_tov_window;

architecture sim of s100_tov_window is
  constant T_XS2_MAX : time := 340 ns;
  constant T_DIS_TAIL : time := 80 ns;
  signal xs1_ok : boolean := false;
  signal xs1_tail : boolean := false;
  signal xs2_ok : boolean := false;
begin
  -- Level check: CDSB* still high while pHLDA is high is the overlap itself.
  -- A bench HOLD that the client did not request leaves the client off the
  -- control lines. That grant is not a legal overlap.
  xs1_ok <= to_x01(phlda) = '1' and to_x01(cdsb_n) /= '0' and to_x01(client_ctl) = '1';
  -- The tail is a permission only while the client is still driving.
  overlap_ok <= xs1_ok or (xs1_tail and to_x01(client_ctl) = '1') or xs2_ok;

  xs1_release : process
    variable t0 : time := 0 ns;
  begin
    wait until to_x01(cdsb_n) = '0' and to_x01(phlda) = '1';
    t0 := now;
    loop
      -- Open only while the client is driving, and only inside the 80 ns tail.
      if to_x01(client_ctl) = '1' and (now - t0) < T_DIS_TAIL then
        xs1_tail <= true;
      else
        xs1_tail <= false;
      end if;
      exit when to_x01(cdsb_n) /= '0' or to_x01(phlda) /= '1'
             or (now - t0) >= T_DIS_TAIL;
      wait on cdsb_n, phlda, client_ctl for T_DIS_TAIL - (now - t0);
    end loop;
    xs1_tail <= false;
    wait until to_x01(cdsb_n) /= '0' or to_x01(phlda) /= '1';
  end process;

  xs2 : process
    variable prev : std_logic := '0';
    variable t0   : time := 0 ns;
  begin
    wait on phlda, client_ctl;
    if to_x01(phlda) = '1' then
      xs2_ok <= false;
    elsif phlda'event and to_x01(prev) = '1' and to_x01(phlda) = '0' and
          to_x01(client_ctl) = '1' then
      xs2_ok <= true;
      t0 := now;
      loop
        wait on phlda, client_ctl for T_XS2_MAX - (now - t0);
        if to_x01(phlda) = '1' then
          exit;
        elsif phlda'event and to_x01(phlda) = '0' then
          t0 := now;
        elsif to_x01(client_ctl) /= '1' then
          exit;
        elsif (now - t0) >= T_XS2_MAX then
          exit;
        end if;
      end loop;
      xs2_ok <= false;
    end if;
    prev := phlda;
  end process;
end architecture sim;
