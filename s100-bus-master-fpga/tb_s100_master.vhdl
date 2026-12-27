-------------------------------------------------------------------------------
-- Testbench for s100_master: the 8080 status word and the status wires,
-- sSTACK (pin 98) in particular.
--
-- For every kind of bus cycle the bench starts a request, waits for pSYNC and
-- compares the status word that the core puts on the data-out wires with the
-- value of the 8080 status byte. It also compares each single status wire
-- (sM1, sOUT, sINP, sMEMR, sHLTA, sINTA, sWO*, sSTACK) with its bit of that
-- byte, from the rising edge of pSYNC until the acknowledge of the cycle.
-- A stack request on a cycle that cannot be a stack cycle (I/O, interrupt
-- acknowledge) must not set sSTACK.
--
-- HOLD* test: the core requests cycles without a pause (back-to-back, T3
-- straight into T1) while HOLD* is pulled low at many points of the cycle.
-- pHLDA must rise at the end of the running cycle (with a rising PHI edge,
-- at most one bus cycle after HOLD*), the bus must stay free while HOLD* is
-- low, and the cycles must resume after HOLD* is released.
-- Write hold: after every rising edge of pWR*, address, status and data
-- must stay unchanged (and the bus must not be handed over) for at least
-- 100 ns (IEEE 696-1983 tWRASD = 0.2 tCY); the CP-A front panel ends MWRT
-- 12..58 ns after pWR* on the fitted CP-A (U25 = 74LS00).
-- Read hold: after every falling edge of pDBIN, address and status must stay
-- unchanged (and the bus must not be handed over) for at least 50 ns
-- (IEEE 696-1983 Table 8 tDBAS), also between back-to-back reads with
-- different addresses and when pHLDA is granted at the end of a read.
-- Write strobe: pWR* must be at least 450 ns wide (IEEE 696-1983 tWR = 0.9 tCY),
-- DO must be valid at least 50 ns before pWR* falls (tDWR = 0.1 tCY), and
-- pWR* falls at the falling PHI edge of T2, 250 ns after pSYNC fell, whether
-- or not RDY/XRDY is low (IEEE 696-1983 2.7.5.2, printed page 26: the write
-- strobe is "held true during any inserted wait states"). Writes with one
-- and two wait states (RDY or XRDY low) check that pWR* is already low at the
-- first wait-state clock edge, stays low for the whole wait period, falls
-- once and rises once, and is 630 ns plus 500 ns per wait state wide.
-- HOLD* during HALT: after the halt cycle, pHLDA rises and the drivers turn
-- off. Releasing HOLD* returns to HALT while halt is still high.
--
-- Run with simulate.sh. The bench ends with "ALL OK" or stops with a failure.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.s100_pkg.all;

entity tb_s100_master is
end entity tb_s100_master;

architecture sim of tb_s100_master is
  signal clk      : std_logic := '0';
  signal bus_in   : s100_in_t;
  signal bus_out  : s100_out_t;
  signal reset    : std_logic;
  signal req      : std_logic := '0';
  signal ack      : std_logic;
  signal kind     : s100_cycle_t := CYC_MEM_READ;
  signal m1       : std_logic := '0';
  signal stack    : std_logic := '0';
  signal rdata    : std_logic_vector(7 downto 0);
  signal done     : boolean := false;
  signal hold_n   : std_logic := '1';
  signal pwr_hold_checks : natural := 0;
  signal pwr_width_checks : natural := 0;
  signal dbas_checks : natural := 0;
  signal addr_s   : std_logic_vector(23 downto 0) := x"001234";
  signal addr_inc : boolean := false;
  signal rdy_in   : std_logic := '1';
  signal xrdy_in  : std_logic := '1';
  signal halt_in  : std_logic := '0';
  signal pwr_falls : natural := 0;
  signal pwr_rises : natural := 0;

  constant T_PWR_HOLD     : time := 100 ns;   -- IEEE 696-1983 tWRASD = 0.2 tCY (Table 8); fitted CP-A MWRT ends 12..58 ns after pWR*
  constant T_DBAS         : time := 50 ns;    -- IEEE 696-1983 tDBAS (Table 8): address and status hold after pDBIN falls
  constant T_PWR_WIDTH    : time := 450 ns;   -- IEEE 696-1983 tWR = 0.9 tCY (Table 8)
  constant T_DWR          : time := 50 ns;    -- IEEE 696-1983 tDWR = 0.1 tCY (Table 8)
  constant T_HOLD_ACK_MAX : time := 1550 ns;  -- one bus cycle (3 x 500 ns) + synchronizer

  -- what the checker process expects while a cycle is running
  signal in_cycle : boolean := false;
  signal expected : std_logic_vector(7 downto 0) := (others => '0');
begin
  clk <= not clk after 5 ns when not done;

  -- idle bus: nothing pulls any open-collector line, memory is not present
  bus_in <= (
    a => (others => '0'), d => x"00", d_valid => '1',
    sm1 => '0', sout => '0', sinp => '0', smemr => '0', shlta => '0', sinta => '0',
    swo_n => '1', sstack => '0',
    psync => '0', pstval_n => '1', pdbin => '0', pwr_n => '1',
    phlda => '0', phi => '0', clock => '0', pwait => '0', pinte => '0',
    mwrt => '0', rdy => rdy_in, xrdy => xrdy_in, int_n => '1', nmi_n => '1',
    hold_n => hold_n, pwrfail_n => '1',
    vi_n => (others => '1'), tma_n => (others => '1'),
    sdsb_n => '1', cdsb_n => '1', adsb_n => '1', dodsb_n => '1',
    reset_n => '1', slave_clr_n => '1', poc_n => '1', phantom_n => '1',
    ssw_dsb_n => '1');

  dut : entity work.s100_master
    generic map (POC_CLKS => 100)
    port map (
      clk => clk, bus_in => bus_in, bus_out => bus_out,
      reset => reset, phi_tick => open,
      cyc_req => req, cyc_kind => kind, cyc_m1 => m1, cyc_stack => stack,
      cyc_addr => addr_s, cyc_wdata => x"A5",
      cyc_rdata => rdata, cyc_ack => ack,
      halt => halt_in, inte => '0',
      int_req => open, nmi_req => open, in_hold => open);

  -- Every status wire must follow its bit of the expected status byte for
  -- the whole cycle: bit 0 sINTA, 1 sWO*, 2 sSTACK, 3 sHLTA, 4 sOUT,
  -- 5 sM1, 6 sINP, 7 sMEMR.
  checker : process (clk)
  begin
    if rising_edge(clk) and in_cycle then
      assert bus_out.sinta  = expected(0) report "sINTA differs from status bit 0"  severity failure;
      assert bus_out.swo_n  = expected(1) report "sWO* differs from status bit 1"   severity failure;
      assert bus_out.sstack = expected(2) report "sSTACK differs from status bit 2" severity failure;
      assert bus_out.shlta  = expected(3) report "sHLTA differs from status bit 3"  severity failure;
      assert bus_out.sout   = expected(4) report "sOUT differs from status bit 4"   severity failure;
      assert bus_out.sm1    = expected(5) report "sM1 differs from status bit 5"    severity failure;
      assert bus_out.sinp   = expected(6) report "sINP differs from status bit 6"   severity failure;
      assert bus_out.smemr  = expected(7) report "sMEMR differs from status bit 7"  severity failure;
    end if;
  end process;

  -- After pWR* rises, nothing that a memory latches on the trailing edge of
  -- MWRT may change for T_PWR_HOLD (IEEE 696 tWRASD, 100 ns; the master's
  -- HOLD_NS is 120 ns).
  pwr_hold_chk : process
    variable t_rise : time;
  begin
    wait until rising_edge(bus_out.pwr_n);
    t_rise := now;
    wait on bus_out.a, bus_out.d, bus_out.psync, bus_out.phlda,
            bus_out.bus_enable, bus_out.do_enable for T_PWR_HOLD;
    assert now - t_rise >= T_PWR_HOLD
      report "address/data/bus changed only " & time'image(now - t_rise) &
             " after pWR* rose (IEEE 696 tWRASD; fitted CP-A MWRT ends 12..58 ns after pWR*)" severity failure;
    pwr_hold_checks <= pwr_hold_checks + 1;
  end process;

  -- Next address while the core keeps a read request pending: the address
  -- changes after every acknowledge (like an advancing program counter), so a
  -- back-to-back start shows up as an address change at the end of T3.
  addr_step : process (clk)
  begin
    if rising_edge(clk) and addr_inc and ack = '1' then
      addr_s <= std_logic_vector(unsigned(addr_s) + 1);
    end if;
  end process;

  -- IEEE 696-1983 tDBAS: after pDBIN falls (end of every read type cycle) the
  -- address, all status lines and the driver enable must not change for
  -- T_DBAS. An event at the instant of the falling edge counts as a change.
  dbas_chk : process
    variable q : time;
  begin
    wait until falling_edge(bus_out.pdbin);
    wait for T_DBAS - 1 ps;
    q := bus_out.a'last_event;
    q := minimum(q, bus_out.sm1'last_event);
    q := minimum(q, bus_out.sout'last_event);
    q := minimum(q, bus_out.sinp'last_event);
    q := minimum(q, bus_out.smemr'last_event);
    q := minimum(q, bus_out.shlta'last_event);
    q := minimum(q, bus_out.sinta'last_event);
    q := minimum(q, bus_out.swo_n'last_event);
    q := minimum(q, bus_out.sstack'last_event);
    q := minimum(q, bus_out.bus_enable'last_event);
    assert q >= T_DBAS
      report "address/status/bus enable changed less than " & time'image(T_DBAS) &
             " after pDBIN fell (IEEE 696 tDBAS)" severity failure;
    dbas_checks <= dbas_checks + 1;
  end process;

  -- pWR* pulse width (tWR), data and address setup before pWR* falls (tDWR)
  -- and the position of the falling edge: in the second half of a T state
  -- (PHI low) with pSYNC already low.
  pwr_width_chk : process
    variable t_fall : time;
    variable n_fall : natural;
  begin
    wait until falling_edge(bus_out.pwr_n);
    t_fall := now;
    assert bus_out.d'last_event >= T_DWR and bus_out.a'last_event >= T_DWR
      report "pWR* fell only " & time'image(minimum(bus_out.d'last_event, bus_out.a'last_event)) &
             " after DO/address changed (IEEE 696 tDWR 50 ns)" severity failure;
    assert bus_out.phi = '0' and bus_out.psync = '0'
      report "pWR* must fall in the second half of T2 (PHI low, pSYNC low)" severity failure;
    assert bus_out.psync'last_event >= 240 ns and bus_out.psync'last_event <= 290 ns
      report "pWR* fell " & time'image(bus_out.psync'last_event) &
             " after pSYNC fell (expected 250 ns, with and without wait states)" severity failure;
    wait until rising_edge(bus_out.pwr_n) for 2 us;
    assert bus_out.pwr_n = '1' report "pWR* stuck low" severity failure;
    assert now - t_fall >= T_PWR_WIDTH
      report "pWR* only " & time'image(now - t_fall) & " wide (IEEE 696 tWR 450 ns)" severity failure;
    assert (((now - t_fall) - 620 ns) / 1 ns) mod 500 <= 20
      report "pWR* width " & time'image(now - t_fall) &
             " is not 630 ns plus a whole number of wait states (500 ns each)" severity failure;
    pwr_width_checks <= pwr_width_checks + 1;
  end process;

  pwr_edge_cnt : process (bus_out.pwr_n)
  begin
    if falling_edge(bus_out.pwr_n) then
      pwr_falls <= pwr_falls + 1;
    elsif rising_edge(bus_out.pwr_n) then
      pwr_rises <= pwr_rises + 1;
    end if;
  end process;

  stim : process
    variable t_hold : time;
    variable t_t2, t_wr, t_rise, t_w1 : time;
    variable falls0, rises0 : natural;

    -- Memory write with n wait states. The slave holds RDY (or XRDY) low from
    -- the start of T2. The master samples it at the falling PHI edges 250,
    -- 750, ... ns after the start of T2; the slave releases it at
    -- n * 500 + 50 ns, so exactly n TW states are inserted.
    procedure wait_write(n : positive; use_xrdy : boolean) is
    begin
      wait until rising_edge(clk);
      kind <= CYC_MEM_WRITE; m1 <= '0'; stack <= '0'; req <= '1';
      wait until falling_edge(bus_out.psync) for 2 us;
      t_t2 := now;
      falls0 := pwr_falls; rises0 := pwr_rises;
      if use_xrdy then xrdy_in <= '0'; else rdy_in <= '0'; end if;
      assert bus_out.pwr_n = '1' report "wait state: pWR* low before the falling PHI edge of T2" severity failure;
      wait until falling_edge(bus_out.pwr_n) for 400 ns;
      assert bus_out.pwr_n = '0' report "wait state: pWR* did not fall in T2 although RDY/XRDY is low" severity failure;
      assert now - t_t2 >= 240 ns and now - t_t2 <= 290 ns
        report "wait state: pWR* fell " & time'image(now - t_t2) & " after T2 start (expected 250 ns)"
        severity failure;
      t_wr := now;
      assert bus_out.pwait = '0' report "wait state: PWAIT already high in T2" severity failure;
      -- first wait-state clock edge: PWAIT rises with the rising PHI edge
      wait until rising_edge(bus_out.pwait) for 400 ns;
      assert bus_out.pwait = '1' report "wait state: no PWAIT after RDY/XRDY low in T2" severity failure;
      assert bus_out.pwr_n = '0'
        report "wait state: pWR* not yet low at the first wait-state clock edge" severity failure;
      -- pWR* must stay low for the whole wait period (until RDY/XRDY is released)
      while now - t_t2 < n * 500 ns + 50 ns loop
        assert bus_out.pwr_n = '0' and bus_out.pwait = '1'
          report "wait state: pWR* released or PWAIT low during the wait period (" &
                 time'image(now - t_t2) & " after T2 start)" severity failure;
        wait for 25 ns;
      end loop;
      if use_xrdy then xrdy_in <= '1'; else rdy_in <= '1'; end if;
      wait until rising_edge(clk) and ack = '1' for 2 us;
      assert ack = '1' report "wait state write: no acknowledge" severity failure;
      req <= '0';
      wait until rising_edge(bus_out.pwr_n) for 1 us;
      t_rise := now;
      assert bus_out.pwr_n = '1' report "wait state: pWR* stuck low" severity failure;
      assert t_rise - t_wr >= n * 500 ns + 620 ns and t_rise - t_wr <= n * 500 ns + 640 ns
        report "wait state: pWR* width " & time'image(t_rise - t_wr) & " (expected " &
               time'image(n * 500 ns + 630 ns) & " = 630 ns plus 500 ns per wait state)" severity failure;
      wait for 200 ns;
      assert pwr_falls - falls0 = 1 and pwr_rises - rises0 = 1
        report "wait state: pWR* fell " & integer'image(pwr_falls - falls0) & " and rose " &
               integer'image(pwr_rises - rises0) & " times in one cycle (expected once each)" severity failure;
      report "write with " & integer'image(n) & " wait state(s), XRDY=" & boolean'image(use_xrdy) &
             ": pWR* fell " & integer'image((t_wr - t_t2) / 1 ns) & " ns after T2 start, " &
             integer'image((t_rise - t_wr) / 1 ns) & " ns wide, rose " &
             integer'image((t_rise - t_t2) / 1 ns) & " ns after T2 start";
      wait for 1 us;
    end procedure;
    procedure cycle(k : s100_cycle_t; m1_in, stack_in : std_logic;
                    status : std_logic_vector(7 downto 0)) is
    begin
      wait until rising_edge(clk);
      kind <= k; m1 <= m1_in; stack <= stack_in; req <= '1';
      wait until bus_out.psync = '1' for 2 us;
      assert bus_out.psync = '1' report "no pSYNC for " & s100_cycle_t'image(k) severity failure;
      expected <= status;
      wait for 1 ns;
      assert bus_out.d_drive = '1' report "status word not driven during pSYNC" severity failure;
      assert bus_out.d = status
        report s100_cycle_t'image(k) & ": wrong status word on DO" severity failure;
      wait until falling_edge(bus_out.psync) for 2 us;
      assert bus_out.psync = '0' report "pSYNC stuck high" severity failure;
      assert bus_out.d = status and bus_out.d_drive = '1'
        report s100_cycle_t'image(k) & ": status word left DO before pSYNC fell" severity failure;
      in_cycle <= true;
      wait until rising_edge(clk) and ack = '1' for 2 us;
      assert ack = '1' report "no acknowledge for " & s100_cycle_t'image(k) severity failure;
      in_cycle <= false;
      req <= '0';
      report s100_cycle_t'image(k) & " m1=" & std_logic'image(m1_in) &
             " stack=" & std_logic'image(stack_in) &
             " -> sSTACK=" & std_logic'image(bus_out.sstack) & " ok";
      wait for 1 us;
    end procedure;
  begin
    wait until reset = '0';
    assert bus_out.sstack = '0' report "sSTACK is not low after reset" severity failure;

    -- memory reads: with and without M1 and STACK
    cycle(CYC_MEM_READ,  '1', '0', x"A2");
    cycle(CYC_MEM_READ,  '0', '0', x"82");
    cycle(CYC_MEM_READ,  '0', '1', x"86");   -- stack pop
    cycle(CYC_MEM_READ,  '0', '0', x"82");   -- sSTACK must fall again
    cycle(CYC_MEM_READ,  '1', '1', x"A6");
    -- memory writes
    cycle(CYC_MEM_WRITE, '0', '1', x"04");   -- stack push
    cycle(CYC_MEM_WRITE, '0', '0', x"00");
    -- cycles that can never be stack cycles ignore the request
    cycle(CYC_IO_READ,   '0', '1', x"42");
    cycle(CYC_IO_WRITE,  '0', '1', x"10");
    cycle(CYC_INT_ACK,   '1', '1', x"23");

    -- memory writes with wait states: pWR* falls at the falling PHI edge of
    -- T2 and stays low through every wait state (IEEE 696-1983 2.7.5.2)
    wait_write(1, false);
    wait_write(2, false);
    wait_write(1, true);

    -- back-to-back reads with a new address each time (T3 straight into T1):
    -- tDBAS is checked by dbas_chk on every pDBIN fall
    kind <= CYC_MEM_READ; m1 <= '1'; stack <= '0';
    addr_inc <= true;
    wait until rising_edge(clk);
    req <= '1';
    for k in 0 to 5 loop
      wait until rising_edge(bus_out.psync) for 3 us;
      assert bus_out.psync = '1' report "back-to-back reads: no pSYNC" severity failure;
    end loop;
    req <= '0';
    addr_inc <= false;
    wait until bus_out.pdbin = '0' for 2 us;
    wait for 2 us;

    -- HOLD* during back-to-back cycles, at offsets that sweep T1, T2, T3
    -- and the T3 -> T1 edge; reads and writes alternate
    for k in 0 to 31 loop
      if k mod 2 = 0 then
        kind <= CYC_MEM_READ;
      else
        kind <= CYC_MEM_WRITE;
      end if;
      m1 <= '0'; stack <= '0';
      req <= '1';                       -- request stays high: back-to-back cycles
      wait until rising_edge(bus_out.psync) for 3 us;
      wait until rising_edge(bus_out.psync) for 2 us;
      assert bus_out.psync = '1' report "HOLD test: no back-to-back cycle" severity failure;
      wait for k * 50 ns;
      hold_n <= '0';
      t_hold := now;
      wait until bus_out.phlda = '1' for T_HOLD_ACK_MAX;
      t_hold := now - t_hold;
      assert bus_out.phlda = '1'
        report "HOLD test: no pHLDA within one bus cycle after HOLD* (offset " &
               integer'image(k * 50) & " ns after pSYNC)" severity failure;
      assert bus_out.phi = '1' and bus_out.phi'last_event <= 10 ns
        report "HOLD test: pHLDA not at the rising PHI edge that ends the cycle" severity failure;
      assert bus_out.psync = '0' and bus_out.pdbin = '0' and bus_out.pwr_n = '1'
        report "HOLD test: a strobe is still active at pHLDA" severity failure;
      -- Shared bus enable stays on until a disable line falls, so the control
      -- lines can overlap. DO and DI still release with pHLDA.
      assert bus_out.bus_enable = '1' and bus_out.do_enable = '0' and bus_out.di_enable = '0'
        report "HOLD test: DO or DI stayed on, or the shared bus enable dropped at pHLDA" severity failure;
      -- no cycle while HOLD* is low, although the request is pending
      wait until bus_out.psync = '1' or bus_out.phlda = '0' for 2 us;
      assert bus_out.psync = '0' and bus_out.phlda = '1'
        report "HOLD test: cycle started or pHLDA dropped while HOLD* is low" severity failure;
      hold_n <= '1';
      wait until bus_out.phlda = '0' for 1 us;
      assert bus_out.phlda = '0' report "HOLD test: pHLDA stuck after HOLD* release" severity failure;
      wait until bus_out.psync = '1' for 1 us;
      assert bus_out.psync = '1'
        report "HOLD test: pending request did not resume after HOLD*" severity failure;
      report "HOLD* at +" & integer'image(k * 50) & " ns: pHLDA after " &
             time'image(t_hold) & " ok";
      req <= '0';
      wait for 2 us;
    end loop;
    assert pwr_hold_checks >= 16 report "too few pWR* hold checks" severity failure;
    assert dbas_checks >= 25 report "too few pDBIN hold checks (tDBAS)" severity failure;
    assert pwr_width_checks >= 17 report "too few pWR* width checks" severity failure;

    -- HOLD* while XRDY holds the cycle in TW, as the CP-A STOP switch does.
    -- The 8080 recognises HOLD in T2 or TW only when READY is active, and
    -- IEEE 696-1983 section 2.3.3.6 enters the hold state after BS3. pHLDA
    -- must stay low until XRDY returns and that cycle has finished.
    kind <= CYC_MEM_READ; m1 <= '1'; stack <= '0';
    req <= '1';
    wait until rising_edge(bus_out.psync) for 3 us;
    assert bus_out.psync = '1' report "STOP hold: no pSYNC" severity failure;
    wait until falling_edge(bus_out.psync) for 1 us;
    xrdy_in <= '0';
    wait until bus_out.pwait = '1' for 1 us;
    assert bus_out.pwait = '1' report "STOP hold: no PWAIT while XRDY is low" severity failure;
    hold_n <= '0';
    wait for 5 us;
    assert bus_out.phlda = '0'
      report "STOP hold: pHLDA rose while XRDY held the cycle in TW" severity failure;
    assert bus_out.pwait = '1' and bus_out.bus_enable = '1'
      report "STOP hold: master left the wait state or released the bus" severity failure;
    xrdy_in <= '1';
    wait until bus_out.phlda = '1' for 3 us;
    assert bus_out.phlda = '1'
      report "STOP hold: no pHLDA after XRDY returned and the cycle ended" severity failure;
    assert bus_out.pdbin = '0' and bus_out.pwr_n = '1'
      report "STOP hold: pHLDA rose before the read strobe ended" severity failure;
    hold_n <= '1';
    wait until bus_out.phlda = '0' for 1 us;
    assert bus_out.phlda = '0' report "STOP hold: pHLDA stuck after HOLD* release" severity failure;
    req <= '0';
    wait for 2 us;
    report "HOLD* during XRDY wait: pHLDA only after the cycle ok";

    -- HOLD* in HALT. The 8080 recognises HOLD while halted. The halt cycle
    -- must finish first. After HOLD* is released the master stays halted
    -- until halt drops.
    req <= '0';
    halt_in <= '1';
    wait until rising_edge(bus_out.psync) for 3 us;
    assert bus_out.psync = '1' report "HALT hold: no halt cycle" severity failure;
    assert bus_out.shlta = '1' report "HALT hold: sHLTA low in the halt cycle" severity failure;
    wait until bus_out.pwait = '1' for 2 us;
    assert bus_out.pwait = '1' and bus_out.psync = '0'
      report "HALT hold: master did not stay halted after the halt cycle" severity failure;
    hold_n <= '0';
    wait until bus_out.phlda = '1' for 2 us;
    assert bus_out.phlda = '1' report "HALT hold: no pHLDA while halted" severity failure;
    assert bus_out.phi = '1' and bus_out.phi'last_event <= 10 ns
      report "HALT hold: pHLDA not on a rising PHI edge" severity failure;
    assert bus_out.bus_enable = '1' and bus_out.do_enable = '0'
      report "HALT hold: DO stayed on, or the shared bus enable dropped at pHLDA" severity failure;
    wait for 2 us;
    assert bus_out.phlda = '1' and bus_out.psync = '0'
      report "HALT hold: cycle started while HOLD* is low" severity failure;
    hold_n <= '1';
    wait until bus_out.phlda = '0' for 1 us;
    assert bus_out.phlda = '0' report "HALT hold: pHLDA stuck after HOLD* release" severity failure;
    wait for 2 us;
    assert bus_out.pwait = '1' and bus_out.shlta = '1' and bus_out.psync = '0'
      report "HALT hold: master left HALT when HOLD* was released" severity failure;
    assert bus_out.bus_enable = '1'
      report "HALT hold: bus drivers stayed off after HOLD* release" severity failure;
    halt_in <= '0';
    wait until bus_out.pwait = '0' for 1 us;
    assert bus_out.pwait = '0' report "HALT hold: PWAIT stayed high after halt dropped" severity failure;
    wait for 1 us;

    -- halt asserted while the bus is already held: the halt cycle runs after
    -- HOLD* is released, it is not skipped.
    hold_n <= '0';
    wait until bus_out.phlda = '1' for 2 us;
    assert bus_out.phlda = '1' report "HALT after hold: no pHLDA in idle" severity failure;
    halt_in <= '1';
    wait for 2 us;
    assert bus_out.psync = '0' and bus_out.phlda = '1'
      report "HALT after hold: halt cycle started while the bus was held" severity failure;
    hold_n <= '1';
    wait until rising_edge(bus_out.psync) for 3 us;
    assert bus_out.psync = '1' and bus_out.shlta = '1'
      report "HALT after hold: halt cycle missing after HOLD* release" severity failure;
    wait until bus_out.pwait = '1' for 2 us;
    halt_in <= '0';
    wait until bus_out.pwait = '0' for 1 us;
    wait for 1 us;
    report "HOLD* during HALT: granted, and HALT resumed after release ok";

    report "ALL OK";
    done <= true;
    wait;
  end process;

  watchdog : process
  begin
    wait for 5 ms;
    assert done report "timeout" severity failure;
    wait;
  end process;
end architecture sim;
