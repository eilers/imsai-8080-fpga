-------------------------------------------------------------------------------
-- tb_s100_config.vhdl - Configuration window.
--
-- Both Field Programmable Gate Arrays (FPGAs) are held unconfigured: their
-- clocks stay low and their pins are not connected to the board nets.
-- Translator output enables must stay off only because of the schematic
-- pull-ups. Master U10 stays enabled, and the clock pull-downs must hold
-- PHI and CLOCK low on the bus.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use std.env.all;
use work.s100_own_pkg.all;

entity tb_s100_config is
  generic (
    -- Empty runs the legal configuration window. CFG_OE forces a master
    -- translator on. CFG_PHI drives PHI high. Both must fail the checks.
    FAULT : string := ""
  );
end entity tb_s100_config;

architecture sim of tb_s100_config is
  signal a        : std_logic_vector(23 downto 0);
  signal do_bus   : std_logic_vector(7 downto 0);
  signal di_bus   : std_logic_vector(7 downto 0);
  signal psync, pstval_n, pdbin, pwr_n, mwrt : std_logic;
  signal sm1, sout, sinp, smemr, shlta, sinta, swo_n, sstack : std_logic;
  signal phi, clock, phlda, pwait, pinte : std_logic;
  signal rdy, xrdy, int_n, nmi_n, hold_n, pwrfail_n : std_logic;
  signal vi_n     : std_logic_vector(7 downto 0);
  signal tma_n    : std_logic_vector(3 downto 0);
  signal adsb_n, sdsb_n, dodsb_n, cdsb_n : std_logic;
  signal reset_n, slave_clr_n, poc_n, phantom_n, ssw_dsb_n : std_logic;
  signal cpa_cd   : std_logic_vector(7 downto 0);
  signal m_led, c_led : std_logic;
  signal c_ui     : std_logic_vector(7 downto 0);
  signal exp      : std_logic_vector(15 downto 0);
  signal m_drv, c_drv : push_drv_t;
  signal clk_m, clk_c : std_logic := '0';

  function undriven(v : std_logic) return boolean is
  begin
    -- Terminator and pull-ups leave a released line at 'H' or 'Z'.
    -- An expansion pin with no driver and no pull-up stays 'U' or 'Z'.
    return v = 'H' or v = 'Z' or v = 'W' or v = 'U';
  end function;
begin
  -- Clocks are present at the board pins but the unconfigured wrappers hold
  -- the FPGA clocks low.
  clk_m <= not clk_m after 5 ns;
  clk_c <= not clk_c after 5 ns;

  u_bp : entity work.s100_backplane
    port map (
      a => a, do_bus => do_bus, di_bus => di_bus,
      psync => psync, pstval_n => pstval_n, pdbin => pdbin, pwr_n => pwr_n, mwrt => mwrt,
      sm1 => sm1, sout => sout, sinp => sinp, smemr => smemr,
      shlta => shlta, sinta => sinta, swo_n => swo_n, sstack => sstack,
      phi => phi, clock => clock, phlda => phlda, pwait => pwait, pinte => pinte,
      rdy => rdy, xrdy => xrdy, int_n => int_n, nmi_n => nmi_n, hold_n => hold_n,
      pwrfail_n => pwrfail_n, vi_n => vi_n, tma_n => tma_n,
      adsb_n => adsb_n, sdsb_n => sdsb_n, dodsb_n => dodsb_n, cdsb_n => cdsb_n,
      reset_n => reset_n, slave_clr_n => slave_clr_n, poc_n => poc_n,
      phantom_n => phantom_n, ssw_dsb_n => ssw_dsb_n
    );

  u_master : entity work.master_board_behav
    generic map (POC_CLKS => 20, JP1_CLOSED => false, FPGA_UNCONFIGURED => true)
    port map (
      clk_100mhz => clk_m, led => m_led,
      a => a, do_bus => do_bus, di_bus => di_bus,
      psync => psync, pstval_n => pstval_n, pdbin => pdbin, pwr_n => pwr_n, mwrt => mwrt,
      sm1 => sm1, sout => sout, sinp => sinp, smemr => smemr,
      shlta => shlta, sinta => sinta, swo_n => swo_n, sstack => sstack,
      phi => phi, clock => clock, phlda => phlda, pwait => pwait, pinte => pinte,
      rdy => rdy, xrdy => xrdy, int_n => int_n, nmi_n => nmi_n, hold_n => hold_n,
      pwrfail_n => pwrfail_n, vi_n => vi_n, tma_n => tma_n,
      adsb_n => adsb_n, sdsb_n => sdsb_n, dodsb_n => dodsb_n, cdsb_n => cdsb_n,
      reset_n => reset_n, slave_clr_n => slave_clr_n, poc_n => poc_n,
      phantom_n => phantom_n, ssw_dsb_n => ssw_dsb_n, cpa_cd => cpa_cd,
      bus_drv => m_drv
    );

  u_client : entity work.client_board_behav
    generic map (FPGA_UNCONFIGURED => true, DMA_CTRL_EN => true)
    port map (
      clk_100mhz => clk_c, led => c_led, ui_leds => c_ui,
      a => a(15 downto 0), do_bus => do_bus, di_bus => di_bus,
      psync => psync, pdbin => pdbin, pwr_n => pwr_n, mwrt => mwrt,
      sm1 => sm1, sout => sout, sinp => sinp, smemr => smemr,
      shlta => shlta, sinta => sinta, swo_n => swo_n, sstack => sstack,
      phi => phi, clock => clock, phlda => phlda, pinte => pinte,
      rdy => rdy, xrdy => xrdy, int_n => int_n, hold_n => hold_n, vi_n => vi_n,
      adsb_n => adsb_n, sdsb_n => sdsb_n, dodsb_n => dodsb_n, cdsb_n => cdsb_n,
      reset_n => reset_n, slave_clr_n => slave_clr_n, poc_n => poc_n, phantom_n => phantom_n,
      exp => exp, bus_drv => c_drv
    );

  inject : process
  begin
    wait for 1 us;
    if FAULT = "CFG_OE" then
      -- Strong '0' overrides the weak pull-up and turns the address translator on.
      <<signal u_master.ls_bus_oe_n : std_logic>> <= force '0';
    elsif FAULT = "CFG_PHI" then
      phi <= force '1';
    elsif FAULT /= "" then
      assert false report "unknown FAULT" severity failure;
    end if;
    wait;
  end process;

  check : process
  begin
    wait for 2 us;
    -- U10 is always enabled. Pull-downs on its inputs must hold the clocks low.
    assert phi = '0' report "CONFIG: PHI is not low while the master FPGA is unconfigured" severity failure;
    assert clock = '0' report "CONFIG: CLOCK is not low while the master FPGA is unconfigured" severity failure;
    assert phlda = '0' report "CONFIG: pHLDA is not low while the master FPGA is unconfigured" severity failure;
    assert pwait = '0' report "CONFIG: PWAIT is not low while the master FPGA is unconfigured" severity failure;
    assert pinte = '0' report "CONFIG: PINTE is not low while the master FPGA is unconfigured" severity failure;

    -- No board may strongly drive address, data or strobes.
    assert m_drv.a = (m_drv.a'range => '0') and c_drv.a = (c_drv.a'range => '0')
      report "CONFIG: a board is driving the address bus" severity failure;
    assert m_drv.do_bus = (m_drv.do_bus'range => '0') and c_drv.do_bus = (c_drv.do_bus'range => '0')
      report "CONFIG: a board is driving DO" severity failure;
    assert c_drv.di_bus = (c_drv.di_bus'range => '0')
      report "CONFIG: the client is driving DI" severity failure;
    assert m_drv.psync = '0' and c_drv.psync = '0' and m_drv.pdbin = '0' and c_drv.pdbin = '0'
      report "CONFIG: a board is driving a control strobe" severity failure;

    for i in 0 to 15 loop
      assert undriven(a(i)) report "CONFIG: address bit is strongly driven" severity failure;
      assert undriven(exp(i)) report "CONFIG: J5 EXP line is strongly driven" severity failure;
    end loop;
    for i in 0 to 7 loop
      assert undriven(do_bus(i)) report "CONFIG: DO is strongly driven" severity failure;
      assert undriven(di_bus(i)) report "CONFIG: DI is strongly driven" severity failure;
    end loop;
    assert undriven(psync) and undriven(pdbin) and undriven(pwr_n)
      report "CONFIG: a control strobe is strongly driven" severity failure;
    assert undriven(hold_n) and undriven(int_n) and undriven(phantom_n)
      report "CONFIG: an open-collector line is strongly driven" severity failure;

    report "CONFIG RESULT: PASS" severity note;
    finish;
  end process;
end architecture sim;
