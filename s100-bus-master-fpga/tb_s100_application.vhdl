-------------------------------------------------------------------------------
-- Testbench for s100_application (the demo) together with s100_master.
--
-- Two copies of the demo run side by side on an idle bus:
--   plain : STACK_DEMO = false, the demo as it is built into the FPGA image
--   stack : STACK_DEMO = true,  the test aid that makes sSTACK follow
--           address bit 4 on instruction fetches
--
-- At every rising edge of pSYNC the bench checks
--   * plain: sSTACK is low in every cycle,
--   * stack: sSTACK equals address bit 4 on instruction fetches and is low in
--            the I/O cycles (port F0h), which can never be stack cycles,
--   * both:  the status word on DO is A2h (fetch), A6h (stack fetch, stack
--            copy only), 10h (output) or 42h (input).
-- It runs long enough to pass the first port F0h cycles (after 256 fetches).
--
-- Run with simulate.sh. The bench ends with "ALL OK" or stops with a failure.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.s100_pkg.all;

entity tb_s100_application is
end entity tb_s100_application;

architecture sim of tb_s100_application is
  signal clk       : std_logic := '0';
  signal bus_idle  : s100_in_t;
  signal out_plain : s100_out_t;
  signal out_stack : s100_out_t;
  signal hold_n    : std_logic := '1';
  signal done      : boolean := false;

  signal fetches_plain, fetches_stack, stack_fetches, io_cycles : natural := 0;
begin
  clk <= not clk after 5 ns when not done;

  -- idle bus: no card answers, nothing pulls an open-collector line
  bus_idle <= (
    a => (others => '0'), d => x"00", d_valid => '1',
    sm1 => '0', sout => '0', sinp => '0', smemr => '0', shlta => '0', sinta => '0',
    swo_n => '1', sstack => '0',
    psync => '0', pstval_n => '1', pdbin => '0', pwr_n => '1',
    phlda => '0', phi => '0', clock => '0', pwait => '0', pinte => '0',
    mwrt => '0', rdy => '1', xrdy => '1', int_n => '1', nmi_n => '1',
    hold_n => hold_n, pwrfail_n => '1',
    vi_n => (others => '1'), tma_n => (others => '1'),
    sdsb_n => '1', cdsb_n => '1', adsb_n => '1', dodsb_n => '1',
    reset_n => '1', slave_clr_n => '1', poc_n => '1', phantom_n => '1',
    ssw_dsb_n => '1');

  plain : entity work.s100_application
    generic map (POC_CLKS => 100, STACK_DEMO => false)
    port map (clk => clk, bus_in => bus_idle, bus_out => out_plain);

  with_stack : entity work.s100_application
    generic map (POC_CLKS => 100, STACK_DEMO => true)
    port map (clk => clk, bus_in => bus_idle, bus_out => out_stack);

  check_plain : process
  begin
    loop
      wait until rising_edge(out_plain.psync);
      -- the status lines settle in the same clock as pSYNC
      wait for 1 ns;
      assert out_plain.sstack = '0' report "plain demo: sSTACK is high" severity failure;
      if out_plain.d = x"A2" then
        fetches_plain <= fetches_plain + 1;
      else
        assert out_plain.d = x"10" or out_plain.d = x"42"
          report "plain demo: unexpected status word" severity failure;
      end if;
    end loop;
  end process;

  check_stack : process
  begin
    loop
      wait until rising_edge(out_stack.psync);
      wait for 1 ns;
      if out_stack.smemr = '1' then
        fetches_stack <= fetches_stack + 1;
        assert out_stack.sstack = out_stack.a(4)
          report "stack demo: sSTACK does not follow address bit 4" severity failure;
        if out_stack.a(4) = '1' then
          stack_fetches <= stack_fetches + 1;
          assert out_stack.d = x"A6" report "stack demo: wrong status word of a stack fetch" severity failure;
        else
          assert out_stack.d = x"A2" report "stack demo: wrong status word of a fetch" severity failure;
        end if;
      else
        io_cycles <= io_cycles + 1;
        assert out_stack.sstack = '0' report "stack demo: sSTACK high in an I/O cycle" severity failure;
        assert out_stack.d = x"10" or out_stack.d = x"42"
          report "stack demo: unexpected I/O status word" severity failure;
      end if;
    end loop;
  end process;

  finish : process
  begin
    wait for 1500 us;
    assert fetches_plain > 256 and fetches_stack > 256
      report "too few fetches, the bench did not reach the port cycles" severity failure;
    assert stack_fetches > 100 report "too few stack fetches" severity failure;
    assert io_cycles >= 2 report "no I/O cycle seen" severity failure;
    hold_n <= '0';
    wait until out_plain.phlda = '1' for 5 us;
    assert out_plain.phlda = '1' report "application HOLD: no pHLDA" severity failure;
    assert out_plain.bus_enable = '1' report "application HOLD: shared bus enable dropped at pHLDA" severity failure;
    assert out_plain.do_enable = '0' report "application HOLD: DO stayed on after pHLDA" severity failure;
    wait for 2 us;
    assert out_plain.psync = '0' report "application HOLD: cycle started while HOLD* was low" severity failure;
    hold_n <= '1';
    wait until out_plain.phlda = '0' for 2 us;
    assert out_plain.phlda = '0' report "application HOLD: pHLDA stuck after release" severity failure;
    wait until rising_edge(out_plain.psync) for 5 us;
    assert out_plain.psync = '1' report "application HOLD: cycles did not resume" severity failure;
    report "fetches " & natural'image(fetches_stack) & ", stack fetches " &
           natural'image(stack_fetches) & ", I/O cycles " & natural'image(io_cycles);
    report "ALL OK";
    done <= true;
    wait;
  end process;
end architecture sim;
