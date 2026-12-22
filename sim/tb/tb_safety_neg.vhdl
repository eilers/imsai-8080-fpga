-------------------------------------------------------------------------------
-- tb_safety_neg.vhdl - Negative tests for the board safety asserts.
--
-- Each FAULT forces one illegal condition. The matching assert must stop the
-- run. A clean finish means the assert is blind.
--   OC_MASTER   master HOLD* FPGA pin driven to '1'
--   OC_CLIENT   client HOLD* FPGA pin driven to '1'
--   WIN_MASTER  master bus transmit enable on while FPGA pHLDA is high
--   WIN_CLIENT  client control transmit enable on while FPGA pHLDA is low
--   FD_MASTER   master DI receiver enabled while the FPGA drives F_D
--   FD_CLIENT   client DO and DI receivers both enabled onto F_D
--
-- Abbreviations: FPGA = Field Programmable Gate Array; OE = output enable;
-- OC = open collector; pHLDA = hold acknowledge; DI = data in; DO = data out.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use std.env.all;
use work.s100_own_pkg.all;
use work.s100_timing_pkg.all;

entity tb_safety_neg is
  generic (
    FAULT     : string := "OC_MASTER";
    SIM_STAGE : string := "BEHAV"
  );
end entity tb_safety_neg;

architecture sim of tb_safety_neg is
  signal clk : std_logic := '0';
  signal a : std_logic_vector(23 downto 0);
  signal do_bus, di_bus : std_logic_vector(7 downto 0);
  signal psync, pstval_n, pdbin, pwr_n, mwrt : std_logic;
  signal sm1, sout, sinp, smemr, shlta, sinta, swo_n, sstack : std_logic;
  signal phi, clock, phlda, pwait, pinte : std_logic;
  signal rdy, xrdy, int_n, nmi_n, hold_n, pwrfail_n : std_logic;
  signal vi_n : std_logic_vector(7 downto 0);
  signal tma_n : std_logic_vector(3 downto 0);
  signal adsb_n, sdsb_n, dodsb_n, cdsb_n : std_logic;
  signal reset_n, slave_clr_n, poc_n, phantom_n, ssw_dsb_n : std_logic;
  signal cpa_cd : std_logic_vector(7 downto 0);
  signal m_led, c_led : std_logic;
  signal c_ui : std_logic_vector(7 downto 0);
  signal exp  : work.j5_pkg.j5_logic_vector(15 downto 0);
  signal m_drv, c_drv : push_drv_t;
  signal done : boolean := false;
begin
  clk <= not clk after 5 ns when not done else '0';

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
      generic map (POC_CLKS => 40, JP1_CLOSED => false)
      port map (
        clk_100mhz => clk, led => m_led,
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
      generic map (DMA_CTRL_EN => false)
      port map (
        clk_100mhz => clk, led => c_led, ui_leds => c_ui,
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
        POC_CLKS => 40, JP1_CLOSED => false,
        TIMING_EN => (SIM_STAGE = "TIMING"), CORNER => C_TYP
      )
      port map (
        clk_100mhz => clk, led => m_led,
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
        DMA_CTRL_EN => false,
        TIMING_EN => (SIM_STAGE = "TIMING"), CORNER => C_TYP
      )
      port map (
        clk_100mhz => clk, led => c_led, ui_leds => c_ui,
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

  stim : process
  begin
    wait for 8 us;
    if FAULT = "OC_MASTER" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_master.f_hold_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_f_hold_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_MASTER_INT" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_master.f_int_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_f_int_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_MASTER_PHANTOM" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_master.f_phantom_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_f_phantom_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_MASTER_RESET" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_master.f_reset_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_f_reset_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_MASTER_POC" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_master.f_poc_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_f_poc_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_MASTER_ADSB" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_master.f_adsb_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_f_adsb_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_MASTER_VI" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_master.f_vi_n : std_logic_vector(7 downto 0)>> <= force x"FF";
      else
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_f_vi_n : std_logic_vector(7 downto 0)>> <= force x"FF";
      end if;
    elsif FAULT = "OC_CLIENT" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_hold_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.fpga_f_hold_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_CLIENT_INT" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_int_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.fpga_f_int_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_CLIENT_PHANTOM" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_phantom_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.fpga_f_phantom_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_CLIENT_RESET" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_reset_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.fpga_f_reset_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_CLIENT_POC" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_poc_n : std_logic>> <= force '1';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.fpga_f_poc_n : std_logic>> <= force '1';
      end if;
    elsif FAULT = "OC_CLIENT_VI" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_vi_n : std_logic_vector(7 downto 0)>> <= force x"FF";
      else
        <<signal .tb_safety_neg.gen_struct.u_client.fpga_f_vi_n : std_logic_vector(7 downto 0)>> <= force x"FF";
      end if;
    elsif FAULT = "WIN_MASTER" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_master.f_adsb_n : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_behav.u_master.ls_bus_oe_n : std_logic>> <= force '0';
      else
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_f_adsb_n : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_struct.u_master.core_ls_bus_oe_n : std_logic>> <= force '0';
      end if;
    elsif FAULT = "WIN_CLIENT" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_phlda : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_behav.u_client.ls_ctl_tx_oe_n : std_logic>> <= force '0';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.core_f_phlda : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_struct.u_client.core_ls_ctl_tx_oe_n : std_logic>> <= force '0';
      end if;
    elsif FAULT = "WIN_CLIENT_ADDR" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_phlda : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_behav.u_client.ls_dma_tx_oe_n : std_logic>> <= force '0';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.core_f_phlda : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_struct.u_client.core_ls_dma_tx_oe_n : std_logic>> <= force '0';
      end if;
    elsif FAULT = "WIN_CLIENT_DO" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.f_phlda : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_behav.u_client.ls_do_tx_oe_n : std_logic>> <= force '0';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.core_f_phlda : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_struct.u_client.core_ls_do_tx_oe_n : std_logic>> <= force '0';
      end if;
    elsif FAULT = "FD_MASTER" then
      if SIM_STAGE = "BEHAV" then
        wait until <<signal .tb_safety_neg.gen_behav.u_master.m_fd_strong : std_logic>> = '1' for 1 ms;
        assert <<signal .tb_safety_neg.gen_behav.u_master.m_fd_strong : std_logic>> = '1'
          report "FD_MASTER: master never drove F_D" severity failure;
        <<signal .tb_safety_neg.gen_behav.u_master.ls_di_oe_n : std_logic>> <= force '0';
      else
        wait until <<signal .tb_safety_neg.gen_struct.u_master.sim_fd_strong : std_logic>> = '1' for 1 ms;
        assert <<signal .tb_safety_neg.gen_struct.u_master.sim_fd_strong : std_logic>> = '1'
          report "FD_MASTER: master never drove F_D" severity failure;
        <<signal .tb_safety_neg.gen_struct.u_master.fpga_ls_di_oe_n : std_logic>> <= force '0';
      end if;
    elsif FAULT = "FD_CLIENT" then
      if SIM_STAGE = "BEHAV" then
        <<signal .tb_safety_neg.gen_behav.u_client.ls_do_rx_oe_n : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_behav.u_client.ls_di_rx_oe_n : std_logic>> <= force '0';
      else
        <<signal .tb_safety_neg.gen_struct.u_client.core_ls_do_rx_oe_n : std_logic>> <= force '0';
        <<signal .tb_safety_neg.gen_struct.u_client.core_ls_di_rx_oe_n : std_logic>> <= force '0';
      end if;
    else
      assert false report "unknown FAULT" severity failure;
    end if;
    wait for 2 us;
    report "NEG RESULT: safety assert did not fail" severity note;
    done <= true;
    finish;
  end process;
end architecture sim;
