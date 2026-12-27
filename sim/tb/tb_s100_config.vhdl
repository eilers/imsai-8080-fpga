-------------------------------------------------------------------------------
-- tb_s100_config.vhdl - Configuration window.
--
-- Both Field Programmable Gate Arrays (FPGAs) are held unconfigured: their
-- clocks stay low and their pins are not connected to the board nets.
-- Translator output enables must stay off only because of the schematic
-- pull-ups. Master U10 stays enabled, and the clock pull-downs must hold
-- PHI and CLOCK low on the bus.
--
-- SIM_STAGE selects the behavioural boards or the structural netlist boards.
-- TIMING uses the structural boards with the typical delay corner.
--
-- Abbreviations: FPGA = Field Programmable Gate Array; OE = output enable;
-- PHI = processor clock; CLOCK = 2 MHz bus clock; pHLDA = hold acknowledge.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use std.env.all;
use work.s100_own_pkg.all;
use work.s100_timing_pkg.all;

entity tb_s100_config is
  generic (
    SIM_STAGE : string := "BEHAV";
    -- Empty runs the legal configuration window. CFG_OE forces a master
    -- translator on. CFG_OE_CLIENT forces a client translator on.
    -- CFG_PHI drives PHI high. Each fault must fail the checks.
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
  signal exp      : work.j5_pkg.j5_logic_vector(15 downto 0);
  signal m_drv, c_drv : push_drv_t;
  signal clk_m, clk_c : std_logic := '0';

  -- A released S-100 line sits at the terminator 'H' or at 'Z'.
  -- 'U' means the line never left the uninitialized state and fails.
  function released(v : std_logic) return boolean is
  begin
    return v = 'H' or v = 'Z';
  end function;

  function any_driven(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) = '1' then
        return true;
      end if;
    end loop;
    return false;
  end function;
begin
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

  gen_behav : if SIM_STAGE = "BEHAV" generate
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
  end generate;

  gen_struct : if SIM_STAGE = "STRUCT" or SIM_STAGE = "TIMING" generate
    u_master : entity work.master_board_struct
      generic map (
        POC_CLKS => 20, JP1_CLOSED => false, FPGA_UNCONFIGURED => true,
        TIMING_EN => (SIM_STAGE = "TIMING"), CORNER => C_TYP
      )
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

    u_client : entity work.client_board_struct
      generic map (
        FPGA_UNCONFIGURED => true, DMA_CTRL_EN => true,
        TIMING_EN => (SIM_STAGE = "TIMING"), CORNER => C_TYP
      )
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
  end generate;

  inject : process
  begin
    wait for 1 us;
    if FAULT = "CFG_OE" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_s100_config.gen_behav.u_master.ls_bus_oe_n : std_logic>> <= force '0';
      else
        <<signal .tb_s100_config.gen_struct.u_master.fpga_ls_bus_oe_n : std_logic>> <= force '0';
      end if;
    elsif FAULT = "CFG_OE_CLIENT" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_s100_config.gen_behav.u_client.ls_dma_tx_oe_n : std_logic>> <= force '0';
      else
        <<signal .tb_s100_config.gen_struct.u_client.fpga_ls_dma_tx_oe_n : std_logic>> <= force '0';
      end if;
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
    assert phi = '0' report "CONFIG: PHI is not low while the master FPGA is unconfigured" severity failure;
    assert clock = '0' report "CONFIG: CLOCK is not low while the master FPGA is unconfigured" severity failure;
    assert phlda = '0' report "CONFIG: pHLDA is not low while the master FPGA is unconfigured" severity failure;
    assert pwait = '0' report "CONFIG: PWAIT is not low while the master FPGA is unconfigured" severity failure;
    assert pinte = '0' report "CONFIG: PINTE is not low while the master FPGA is unconfigured" severity failure;

    assert not any_driven(m_drv.a) and not any_driven(c_drv.a)
      report "CONFIG: a board is driving the address bus" severity failure;
    assert not any_driven(m_drv.do_bus) and not any_driven(c_drv.do_bus)
      report "CONFIG: a board is driving DO" severity failure;
    assert not any_driven(c_drv.di_bus)
      report "CONFIG: the client is driving DI" severity failure;
    assert m_drv.psync = '0' and c_drv.psync = '0' and m_drv.pdbin = '0' and c_drv.pdbin = '0'
      report "CONFIG: a board is driving a control strobe" severity failure;
    assert m_drv.pwr_n = '0' and c_drv.pwr_n = '0'
      report "CONFIG: a board is driving pWR*" severity failure;

    for i in 0 to 23 loop
      assert released(a(i)) report "CONFIG: address bit is strongly driven or uninitialized" severity failure;
    end loop;
    for i in 0 to 15 loop
      assert released(exp(i))
        report "CONFIG: J5 EXP line is strongly driven or uninitialized" severity failure;
    end loop;
    for i in 0 to 7 loop
      assert released(do_bus(i)) report "CONFIG: DO is strongly driven or uninitialized" severity failure;
      assert released(di_bus(i)) report "CONFIG: DI is strongly driven or uninitialized" severity failure;
    end loop;
    assert released(psync) and released(pdbin) and released(pwr_n) and released(pstval_n)
      report "CONFIG: a control strobe is strongly driven or uninitialized" severity failure;
    assert released(mwrt) report "CONFIG: MWRT is strongly driven or uninitialized" severity failure;
    assert released(sm1) and released(sout) and released(sinp) and released(smemr)
      and released(shlta) and released(sinta) and released(swo_n) and released(sstack)
      report "CONFIG: a status line is strongly driven or uninitialized" severity failure;
    assert released(adsb_n) and released(sdsb_n) and released(dodsb_n) and released(cdsb_n)
      report "CONFIG: a disable line is strongly driven or uninitialized" severity failure;
    assert released(reset_n) and released(slave_clr_n) and released(poc_n)
      report "CONFIG: RESET*, SLAVE_CLR* or POC* is strongly driven or uninitialized" severity failure;
    assert released(hold_n) and released(int_n) and released(phantom_n)
      report "CONFIG: an open-collector line is strongly driven or uninitialized" severity failure;

    report "CONFIG RESULT: PASS" severity note;
    finish;
  end process;
end architecture sim;
