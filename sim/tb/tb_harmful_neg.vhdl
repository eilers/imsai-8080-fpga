-------------------------------------------------------------------------------
-- tb_harmful_neg.vhdl - Negative tests for the ownership monitors.
--
-- Each FAULT must make a monitor fail. The runner treats a clean PASS as a
-- failure of the check itself.
--   DI_SAME   second DI driver, same level as the first
--   ADDR_SAME testbench drives address while the master drives the same level
--   JP1_CPA   master JP1 closed while the CP-A also drives MWRT
--   CTL_SAME  testbench drives pSYNC while the master drives it
--   J5_SAME   two testbench drivers put the same level on J5 EXP12
--   J5_FPGA_SAME  two same-level drivers on the FPGA expansion pin net
--   J5_FPGA_PORT_SAME  two same-level drivers on the FPGA expansion port
--   J5_FPGA_CONN  the FPGA and a connector driver fight on J5 EXP0
--
-- Abbreviations: J5 = client expansion header; EXP = expansion-header pin.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use std.env.all;
use work.s100_own_pkg.all;
use work.s100_timing_pkg.all;

entity tb_harmful_neg is
  generic (
    FAULT     : string := "DI_SAME";
    SIM_STAGE : string := "BEHAV"
  );
end entity tb_harmful_neg;

architecture sim of tb_harmful_neg is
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
  signal ext_di : std_logic_vector(7 downto 0);
  signal cpa_strong : std_logic;
  signal tb_di : std_logic_vector(7 downto 0) := (others => 'Z');
  signal slave_di : std_logic_vector(7 downto 0) := (others => 'Z');
  signal tb_a  : std_logic_vector(15 downto 0) := (others => 'Z');
  signal tb_psync : std_logic := 'Z';
  signal tb_j5_a, tb_j5_b : work.j5_pkg.j5_logic := 'Z';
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
      generic map (POC_CLKS => 40, JP1_CLOSED => FAULT = "JP1_CPA")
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
      generic map (
        DMA_CTRL_EN => false,
        ENABLE_SIO2 => FAULT = "J5_FPGA_CONN",
        J5_FPGA_FIGHT => FAULT = "J5_FPGA_SAME",
        J5_FPGA_PORT_FIGHT => FAULT = "J5_FPGA_PORT_SAME"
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

  gen_struct : if SIM_STAGE = "STRUCT" or SIM_STAGE = "TIMING" generate
    u_master : entity work.master_board_struct
      generic map (
        POC_CLKS => 40, JP1_CLOSED => FAULT = "JP1_CPA",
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
        ENABLE_SIO2 => FAULT = "J5_FPGA_CONN",
        J5_FPGA_FIGHT => FAULT = "J5_FPGA_SAME",
        J5_FPGA_PORT_FIGHT => FAULT = "J5_FPGA_PORT_SAME",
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

  u_cpa : entity work.cpa_mwrt
    port map (pwr_n => pwr_n, sout => sout, mwrt => mwrt, mwrt_strong => cpa_strong);

  u_ext : entity work.s100_ext_devices
    port map (
      a => a(15 downto 0), do_bus => do_bus, di_bus => di_bus,
      pdbin => pdbin, pwr_n => pwr_n, mwrt => mwrt, sout => sout, sinp => sinp,
      smemr => smemr, sinta => sinta, phlda => phlda, poc_n => poc_n,
      int_n => int_n, phantom_n => phantom_n, di_strong => ext_di
    );

  di_bus <= tb_di;
  di_bus <= slave_di;
  a(15 downto 0) <= tb_a;
  psync <= tb_psync;
  -- Two drivers on one J5 net. j5_logic resolves a same-level fight to 'X'.
  exp(12) <= tb_j5_a when FAULT /= "J5_FPGA_CONN" else 'Z';
  exp(12) <= tb_j5_b when FAULT /= "J5_FPGA_CONN" else 'Z';
  exp(0)  <= tb_j5_a when FAULT = "J5_FPGA_CONN" else 'Z';

  own_mon : process (all)
    variable both : push_drv_t;
  begin
    both := add_drv(m_drv, c_drv);
    for i in 0 to 7 loop
      both.di_bus(i) := add_drv(both.di_bus(i), ext_di(i));
      if tb_di(i) = '0' or tb_di(i) = '1' then
        both.di_bus(i) := add_drv(both.di_bus(i), '1');
      end if;
      if slave_di(i) = '0' or slave_di(i) = '1' then
        both.di_bus(i) := add_drv(both.di_bus(i), '1');
      end if;
    end loop;
    for i in 0 to 15 loop
      if tb_a(i) = '0' or tb_a(i) = '1' then
        both.a(i) := add_drv(both.a(i), '1');
      end if;
    end loop;
    if tb_psync = '0' or tb_psync = '1' then
      both.psync := add_drv(both.psync, '1');
    end if;
    both.mwrt := add_drv(both.mwrt, cpa_strong);
    if both.di_bus(0) = 'X' then
      assert false report "NEG: second strong driver on DI(0)" severity error;
    end if;
    if both.a(0) = 'X' then
      assert false report "NEG: second strong driver on A(0)" severity error;
    end if;
    if both.psync = 'X' then
      assert false report "NEG: second strong driver on pSYNC" severity error;
    end if;
    if both.mwrt = 'X' then
      assert false report "NEG: second strong driver on MWRT" severity error;
    end if;
    if exp(12) = 'X' then
      assert false report "NEG: second strong driver on J5 EXP12" severity error;
    end if;
    if exp(0) = 'X' then
      assert false report "NEG: FPGA versus connector fight on J5 EXP0" severity error;
    end if;
  end process;

  stim : process
  begin
    wait for 8 us;  -- past POC, master is driving the bus
    if FAULT = "DI_SAME" then
      -- Two drivers, both driving 5Ah. The resolved line stays 5Ah, so an
      -- 'X' monitor would stay quiet. The driver count must still fail.
      slave_di <= x"5A";
      tb_di    <= x"5A";
    elsif FAULT = "ADDR_SAME" then
      tb_a <= to_x01(a(15 downto 0));
    elsif FAULT = "CTL_SAME" then
      -- Same-level fight on pSYNC. Drive the level the master is already
      -- driving so an X-only monitor would stay quiet.
      tb_psync <= to_x01(psync);
    elsif FAULT = "CTL_MC" then
      -- Master and a second control driver at the same level.
      tb_psync <= to_x01(psync);
    elsif FAULT = "JP1_CPA" then
      null; -- JP1 is closed from time 0; CP-A always drives MWRT
    elsif FAULT = "J5_SAME" then
      -- Both drivers put '1' on the connector net. std_logic would stay '1'.
      tb_j5_a <= '1';
      tb_j5_b <= '1';
    elsif FAULT = "J5_FPGA_SAME" then
      -- The client board places two '1' drivers on the FPGA expansion pin.
      null;
    elsif FAULT = "J5_FPGA_PORT_SAME" then
      -- The client board places two '1' drivers on the FPGA expansion port.
      null;
    elsif FAULT = "J5_FPGA_CONN" then
      -- FPGA drives EXP0. The connector drives that same level and holds it.
      if exp(0) /= '0' and exp(0) /= '1' then
        wait until exp(0) = '0' or exp(0) = '1' for 2 us;
      end if;
      if exp(0) = '0' or exp(0) = '1' then
        tb_j5_a <= exp(0);
      else
        tb_j5_a <= '1';
      end if;
    else
      assert false report "unknown FAULT" severity failure;
    end if;
    wait for 2 us;
    -- If the monitor did not fire, say so. The runner requires a failure.
    report "NEG RESULT: monitor did not fail" severity note;
    done <= true;
    finish;
  end process;
end architecture sim;
