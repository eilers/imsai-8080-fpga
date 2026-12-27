-------------------------------------------------------------------------------
-- tb_s100_master_oe.vhdl - GHDL bench of main.vhdl translator enables.
--
-- The pull request made ls_bus_oe_n and ls_do_oe_n depend on ADSB*, SDSB*,
-- CDSB*, DODSB* and pHLDA. This bench instantiates main, waits until the
-- demo is driving the bus, then asserts each disable line and checks that
-- the matching enable releases.
--
-- Abbreviations: FPGA = Field Programmable Gate Array; OE = output enable;
-- ADSB* = address disable; SDSB* = status disable; CDSB* = control disable;
-- DODSB* = data-out disable; pHLDA = hold acknowledge; HOLD* = hold request.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use std.env.all;

entity tb_s100_master_oe is
end entity tb_s100_master_oe;

architecture sim of tb_s100_master_oe is
  signal clk        : std_logic := '0';
  signal led        : std_logic;
  signal f_a        : std_logic_vector(23 downto 0);
  signal f_phi, f_phlda, f_pwait, f_clock, f_pinte : std_logic;
  signal f_psync, f_pstval_n, f_pdbin, f_pwr_n : std_logic;
  signal f_sm1, f_sout, f_sinp, f_smemr, f_shlta, f_sinta, f_swo_n, f_sstack : std_logic;
  signal ls_bus_dir, spare1 : std_logic;
  signal f_d        : std_logic_vector(7 downto 0);
  signal f_rdy, f_xrdy, f_int_n, f_nmi_n, f_hold_n : std_logic := 'H';
  signal f_mwrt     : std_logic := '0';
  signal f_pwrfail_n : std_logic := 'H';
  signal f_vi_n     : std_logic_vector(7 downto 0) := (others => 'H');
  signal f_tma_n    : std_logic_vector(3 downto 0) := (others => 'H');
  signal f_sdsb_n, f_cdsb_n, f_adsb_n, f_dodsb_n : std_logic := 'H';
  signal f_reset_n, f_slave_clr_n, f_poc_n, f_phantom_n : std_logic := 'H';
  signal ls_data_dir, ls_do_oe_n, ls_di_oe_n, ls_bus_oe_n : std_logic;
  signal f_ssw_dsb_n : std_logic := '1';
  signal spare0     : std_logic;
  signal done       : boolean := false;
begin
  clk <= not clk after 5 ns when not done else '0';

  -- Weak pull-ups on the FPGA outputs. A strong FPGA drive wins.
  f_a        <= (others => 'H');
  f_d        <= (others => 'H');
  f_phi      <= 'H';
  f_pwait    <= 'H';
  f_clock    <= 'H';
  f_pinte    <= 'H';
  f_psync    <= 'H';
  f_pstval_n <= 'H';
  f_pdbin    <= 'H';
  f_pwr_n    <= 'H';
  f_sm1      <= 'H';
  f_sout     <= 'H';
  f_sinp     <= 'H';
  f_smemr    <= 'H';
  f_shlta    <= 'H';
  f_sinta    <= 'H';
  f_swo_n    <= 'H';
  f_sstack   <= 'H';

  dut : entity work.main
    generic map (POC_CLKS => 40)
    port map (
      clk_100mhz => clk, led => led,
      f_a => f_a, f_phi => f_phi, f_phlda => f_phlda, f_pwait => f_pwait,
      f_clock => f_clock, f_pinte => f_pinte, f_psync => f_psync,
      f_pstval_n => f_pstval_n, f_pdbin => f_pdbin, f_pwr_n => f_pwr_n,
      f_sm1 => f_sm1, f_sout => f_sout, f_sinp => f_sinp, f_smemr => f_smemr,
      f_shlta => f_shlta, f_sinta => f_sinta, f_swo_n => f_swo_n,
      ls_bus_dir => ls_bus_dir, spare1 => spare1, f_d => f_d,
      f_rdy => f_rdy, f_xrdy => f_xrdy, f_int_n => f_int_n, f_nmi_n => f_nmi_n,
      f_hold_n => f_hold_n, f_mwrt => f_mwrt, f_pwrfail_n => f_pwrfail_n,
      f_sstack => f_sstack, f_vi_n => f_vi_n, f_tma_n => f_tma_n,
      f_sdsb_n => f_sdsb_n, f_cdsb_n => f_cdsb_n, f_adsb_n => f_adsb_n,
      f_dodsb_n => f_dodsb_n, f_reset_n => f_reset_n, f_slave_clr_n => f_slave_clr_n,
      f_poc_n => f_poc_n, f_phantom_n => f_phantom_n, ls_data_dir => ls_data_dir,
      ls_do_oe_n => ls_do_oe_n, ls_di_oe_n => ls_di_oe_n, ls_bus_oe_n => ls_bus_oe_n,
      f_ssw_dsb_n => f_ssw_dsb_n, spare0 => spare0
    );

  stim : process
  begin
    wait until ls_bus_oe_n = '0' for 20 us;
    assert ls_bus_oe_n = '0' report "master OE: bus enable never turned on" severity failure;
    wait until ls_do_oe_n = '0' for 20 us;
    assert ls_do_oe_n = '0' report "master OE: DO enable never turned on" severity failure;

    f_adsb_n <= '0';
    wait for 50 ns;
    assert ls_bus_oe_n = '1' report "master OE: ADSB* did not release ls_bus_oe_n" severity failure;
    f_adsb_n <= 'H';
    wait until ls_bus_oe_n = '0' for 5 us;
    assert ls_bus_oe_n = '0' report "master OE: bus enable did not return after ADSB*" severity failure;

    f_sdsb_n <= '0';
    wait for 50 ns;
    assert ls_bus_oe_n = '1' report "master OE: SDSB* did not release ls_bus_oe_n" severity failure;
    f_sdsb_n <= 'H';
    wait until ls_bus_oe_n = '0' for 5 us;

    f_cdsb_n <= '0';
    wait for 50 ns;
    assert ls_bus_oe_n = '1' report "master OE: CDSB* did not release ls_bus_oe_n" severity failure;
    f_cdsb_n <= 'H';
    wait until ls_bus_oe_n = '0' for 5 us;

    f_dodsb_n <= '0';
    wait for 50 ns;
    assert ls_do_oe_n = '1' report "master OE: DODSB* did not release ls_do_oe_n" severity failure;
    assert ls_bus_oe_n = '0' report "master OE: DODSB* released the shared bus enable" severity failure;
    f_dodsb_n <= 'H';
    wait for 200 ns;

    f_hold_n <= '0';
    wait until to_x01(f_phlda) = '1' for 10 us;
    assert to_x01(f_phlda) = '1' report "master OE: HOLD* did not raise pHLDA" severity failure;
    wait for 50 ns;
    -- Shared enable stays on through pHLDA so the control lines can overlap.
    assert ls_bus_oe_n = '0' report "master OE: pHLDA released ls_bus_oe_n before a disable line" severity failure;
    assert ls_do_oe_n = '1' report "master OE: pHLDA did not release ls_do_oe_n" severity failure;
    f_cdsb_n <= '0';
    wait for 50 ns;
    assert ls_bus_oe_n = '1' report "master OE: CDSB* did not release ls_bus_oe_n during HOLD" severity failure;
    f_cdsb_n <= 'H';
    f_hold_n <= 'H';
    wait until to_x01(f_phlda) = '0' for 5 us;
    wait until ls_bus_oe_n = '0' for 5 us;
    assert ls_bus_oe_n = '0' report "master OE: bus enable stayed off after HOLD*" severity failure;

    report "ALL OK";
    done <= true;
    finish;
  end process;
end architecture sim;
