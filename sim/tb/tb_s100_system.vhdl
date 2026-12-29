-------------------------------------------------------------------------------
-- tb_s100_system.vhdl - Full IMSAI S-100 co-simulation testbench connecting:
--   * CPU Master Board (main.vhdl + unmodified s100_master.vhdl + test_master_8080)
--   * Client Rev 2 Board (s100_client_main.vhdl + personality_ram4a4 + rev2 DMA)
--   * S-100 Backplane (270 Ohm weak pull-up active termination)
--   * CP-A Front Panel MWRT logic
--   * External I/O Port F0h, DMA SRAM, Interrupt responder, PHANTOM* ROM overlay
--
-- Supports:
--   SIM_STAGE = "BEHAV"  : Stage a (behavioural bus wrappers, 0 ns)
--   SIM_STAGE = "STRUCT" : Stage b (KiCad netlist structural boards, 0 ns)
--   SIM_STAGE = "TIMING" : Stage c (structural + min/typ/max delays from s100_timing_pkg
--                          and fpga_pad_delays_pkg; CORNER selects the values, the client
--                          clock has its own phase and frequency; see sim/README.md)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use work.s100_pkg.all;
use work.cosim_ctrl_pkg.all;
use work.s100_timing_pkg.all;
use work.s100_own_pkg.all;

entity tb_s100_system is
  generic (
    SIM_STAGE : string := "BEHAV";
    -- TIMING stage delay corner: TYP, MIN, MAX, HOLD_WC, SETUP_WC (see s100_timing_pkg)
    CORNER    : string := "TYP";
    -- CP-A MWRT delay: "ASSUMED" = 40 ns in every corner (project assumption),
    -- "CORNER" = min/typ/max of the corner, 3x SN7400 + N8T97 (original CP-A),
    -- "CORNER_LS" = same with 3x SN74LS00 + N8T97 (ECO 24-0001); sensitivity runs only
    CPA_MODE  : string := "ASSUMED";
    -- Client FPGA clock relative to the master clock. The two boards have
    -- independent oscillators, so phase and frequency are unrelated.
    --   CLIENT_PHASE_PS : delay of the first client clock edge in ps
    --   CLIENT_PPM      : client clock frequency offset in parts per million
    --                     (positive = client faster)
    CLIENT_PHASE_PS : natural := 0;
    CLIENT_PPM      : integer := 0;
    -- Empty is the legal run. CTL_LATE drives pSYNC again after the give-back
    -- window and must fail the driver-count monitor. The runner sets
    -- SIM_STAGE to the stage requested for that invocation.
    FAULT           : string := "";
    -- false runs the default client image, which must not take the bus.
    CLIENT_DMA      : boolean := true
  );
end entity tb_s100_system;

architecture sim of tb_s100_system is

  function sel_time(stage : string; dly : time) return time is
  begin
    if stage = "TIMING" then
      return dly;
    else
      return 0 ns;
    end if;
  end function;

  constant CLK_PERIOD : time := 10 ns;   -- 100 MHz FPGA clock
  constant POC_CLKS_C : positive := 250; -- 2.5 us POC* pulse for fast simulation
  constant CORNER_C   : corner_t := to_corner(CORNER);
  function cpa_delay(mode : string; c : corner_t) return time is
  begin
    if mode = "CORNER" then
      return pick(c, R_CPA, CPA_MWRT);
    elsif mode = "CORNER_LS" then
      return pick(c, R_CPA, CPA_MWRT_ECO_LS);
    end if;
    assert mode = "ASSUMED" report "unknown CPA_MODE '" & mode & "'" severity failure;
    return CPA_ASSUMED;
  end function;

  constant T_MWRT_DLY : time := sel_time(SIM_STAGE, cpa_delay(CPA_MODE, CORNER_C));
  constant T_DEV_DLY  : time := sel_time(SIM_STAGE, 25 ns);
  -- Address and data must stay valid this long after MWRT falls (memory
  -- boards that latch on the trailing edge of MWRT).
  constant T_MEM_HOLD : time := 10 ns;
  -- ANSI/IEEE Std 696-1983 Table 8 (p. 36) limits at tCY = 500 ns (2 MHz), named
  -- after the table entries. All of them gate the verdict.
  --   tAST   address stable before pSTVAL* low while pSYNC is high (master cycles only,
  --          the client never drives pSTVAL*)
  --   tSTDB  pSTVAL* low before pDBIN high (master cycles only)
  --   tAPHI  (tAphi) address stable before the rising edge of phi while pSYNC is high,
  --          i.e. before the end of T1; measured for master and DMA cycles
  --   tWRASD 0.2 tCY: address, status and DO hold after pWR* rising in EVERY write
  --          cycle (memory and I/O, master and DMA); sec. 2.7.5.2, p. 25. Table 9
  --          tDH (bus hand-over to CDSB* rising) is a separate parameter.
  --   tWR    0.9 tCY: pWR* low pulse width, every write (master and DMA). The master
  --          starts pWR* in the second half of T2, so tWR + tWRASD fit into
  --          one cycle plus the T2 half (see sim/README.md). With wait states
  --          the strobe is held true (sec. 2.7.5.2, p. 26), so it gets wider.
  --   tDBAS  hold time for addresses and status after pDBIN low (falling), every read
  --          type cycle (memory read, op-code fetch, I/O input, interrupt acknowledge;
  --          master and DMA). DO is not covered. Releasing an address or status line
  --          (for example for a DMA hand-over) counts as a change.
  --   tDWR   0.1 tCY: DO stable before pWR* falls, every write (master and DMA)
  --   tSTWR  30 ns: pSTVAL* low before pWR* low (master cycles only)
  constant T_IEEE_TAST   : time := 70 ns;
  constant T_IEEE_TSTDB  : time := 20 ns;
  constant T_IEEE_TAPHI  : time := 80 ns;
  constant T_IEEE_TWRASD : time := 100 ns;
  constant T_IEEE_TDBAS  : time := 50 ns;
  constant T_IEEE_TWR    : time := 450 ns;
  constant T_IEEE_TDWR   : time := 50 ns;
  constant T_IEEE_TSTWR  : time := 30 ns;
  -- Master write strobe start: pWR* falls at the falling PHI edge of T2, 250 ns
  -- after pSYNC fell, with and without wait states (IEEE 696 2.7.5.2). The
  -- tolerance covers the different pad / board delays of pSYNC and pWR*.
  constant T_PWR_START_NOM : time := 250 ns;
  constant T_PWR_START_TOL : time := 40 ns;
  -- Project limit without an IEEE 696 entry: the DMA master (client) must hold
  -- the address this long before pSYNC rises. (tAphi refers to phi, not to pSYNC.)
  constant T_DMA_ADDR_BEFORE_PSYNC : time := 80 ns;
  -- Neither master drives pSYNC, pDBIN or pWR* for longer than this during
  -- a client take-over or give-back. The DMA GHDL bench uses 40 ns against
  -- its ideal master. The 40 ns limit was set before the measured pad delays.
  constant T_FLOAT_MAX : time := 40 ns;
  -- IEEE 696 Table 9 tOV minimum at 2 MHz. tOV = control-line overlap time.
  constant T_IEEE_TOV  : time := 200 ns;
  -- Dead time required on the master's FPGA data port between the DI
  -- transceiver enable going off and the FPGA driving f_d (and vice versa):
  -- U16 74HCT32 about 30 ns worst case + U13 74LVC245A disable 7.5 ns +
  -- FPGA skew. Estimate from data sheets, not measured.
  constant T_TURN_MIN : time := 40 ns;
  -- HOLD* to pHLDA: at most one bus cycle (3 T states at 2 MHz) plus the
  -- synchronizer and the board delays.
  constant T_HOLD_ACK_MAX : time := 1600 ns;
  -- T1 status (DO[7:0] while pSYNC is high) must stay valid until pSYNC falls.
  -- 0 ns is the logical minimum: the slave latches status on the falling edge.
  -- ASSUMPTION: no IEEE 696 value for this hold is documented in the repo.
  constant T_STATUS_HOLD_MIN : time := 0 ns;
  -- DO changes in the first T_STATUS_SETTLE after pSYNC rises are the status
  -- itself appearing and are not checked.
  constant T_STATUS_SETTLE   : time := 100 ns;

  signal clk_100mhz   : std_logic := '0';
  signal clk_client   : std_logic := '0';
  signal sim_done     : boolean   := false;

  -- S-100 backplane bus wires
  signal a            : std_logic_vector(23 downto 0);
  signal do_bus       : std_logic_vector(7 downto 0);
  signal di_bus       : std_logic_vector(7 downto 0);
  signal psync        : std_logic;
  signal pstval_n     : std_logic;
  signal pdbin        : std_logic;
  signal pwr_n        : std_logic;
  signal mwrt         : std_logic;
  signal sm1          : std_logic;
  signal sout         : std_logic;
  signal sinp         : std_logic;
  signal smemr        : std_logic;
  signal shlta        : std_logic;
  signal sinta        : std_logic;
  signal swo_n        : std_logic;
  signal sstack       : std_logic;
  signal phi          : std_logic;
  signal clock        : std_logic;
  signal phlda        : std_logic;
  signal pwait        : std_logic;
  signal pinte        : std_logic;
  signal rdy          : std_logic;
  signal xrdy         : std_logic;
  signal int_n        : std_logic;
  signal nmi_n        : std_logic;
  signal hold_n       : std_logic;
  signal pwrfail_n    : std_logic;
  signal vi_n         : std_logic_vector(7 downto 0);
  signal tma_n        : std_logic_vector(3 downto 0);
  signal adsb_n       : std_logic;
  signal sdsb_n       : std_logic;
  signal dodsb_n      : std_logic;
  signal cdsb_n       : std_logic;
  signal reset_n      : std_logic;
  signal slave_clr_n  : std_logic;
  signal poc_n        : std_logic;
  signal phantom_n    : std_logic;
  signal ssw_dsb_n    : std_logic;

  signal m_led        : std_logic;
  signal c_led        : std_logic;
  signal c_ui_leds    : std_logic_vector(7 downto 0);
  signal c_exp        : work.j5_pkg.j5_logic_vector(15 downto 0);
  signal cpa_cd       : std_logic_vector(7 downto 0);
  signal status_bus   : std_logic_vector(7 downto 0);
  signal a_dly        : std_logic_vector(15 downto 0);
  signal status_dly   : std_logic_vector(7 downto 0);
  signal phlda_dly    : std_logic;

  -- External test stimuli
  signal tb_reset_pull     : std_logic := '0';
  signal tb_slave_clr_pull : std_logic := '0';
  signal tb_rdy_pull       : std_logic := '0';
  signal tb_xrdy_pull      : std_logic := '0';
  signal tb_deposit        : std_logic := '0';
  signal tb_adsb_pull      : std_logic := '0';
  signal tb_sdsb_pull      : std_logic := '0';
  signal tb_dodsb_pull     : std_logic := '0';
  signal tb_cdsb_pull      : std_logic := '0';
  signal tb_hold_pull      : std_logic := '0';
  signal ext_irq_arm       : std_logic := '0';
  signal ext_phantom_en    : std_logic := '0';
  signal ext_dma_mem_en    : std_logic := '1';
  -- Set during an INP FEh that must not be answered, so the DI monitor does
  -- not require a driven data byte. The client DI driver must stay off.
  signal di_unanswered_ok  : std_logic := '0';

  -- Protocol and 2 MHz timing monitor state
  signal poc_released      : boolean := false;
  signal ctl_overlap_ok    : boolean;
  signal bench_hold_grant  : boolean := false;
  -- CTL_LATE only. Released ('Z') on the legal run.
  signal tb_late_psync     : std_logic := 'Z';
  signal tb_late_drv       : std_logic := '0';
  signal m_bus_drv         : push_drv_t;
  signal c_bus_drv         : push_drv_t;
  -- FPGA pins whose board pulls keep the translator driving after the FPGA
  -- releases the pin. '0' or '1' means the FPGA is still driving.
  signal m_f_phi           : std_logic;
  signal m_f_clock         : std_logic;
  signal m_f_pwait         : std_logic;
  signal m_f_pinte         : std_logic;
  signal m_f_sstack        : std_logic;
  signal ext_di_strong     : std_logic_vector(7 downto 0);
  signal cpa_mwrt_strong   : std_logic;
  signal b2b_probe_active  : boolean := false;

  -- Master FPGA data port (main.vhdl): FPGA drives f_d / DI transceiver on
  signal m_d_oe            : std_logic := '0';
  signal m_di_en           : std_logic := '0';

  -- Observed T1 status/address captures (at falling edge of pSYNC)
  signal last_t1_status    : std_logic_vector(7 downto 0) := (others => '0');
  signal last_t1_addr      : std_logic_vector(15 downto 0) := (others => '0');
  signal last_t1_sstack    : std_logic := '0';
  signal last_t1_mwrt      : std_logic := '0';

  -- Timing telemetry
  signal max_di_valid_ns   : time := 0 ns;
  signal max_di_rel_ns     : time := 0 ns;
  signal min_addr_setup_ns : time := 9999 ns;
  signal max_mwrt_hold_ns  : time := 0 ns;
  signal min_dma_ad_margin : time := 9999 ns;
  signal b2b_ad_margin_ns  : time := 9999 ns;
  signal b2b_probe_seen    : boolean := false;
  signal do_timing_x_cnt   : natural := 0;
  signal min_turn_ns       : time := 9999 ns;

  -- Scenario & monitor pass/fail counters (one error counter per process)
  signal fail_cnt          : natural := 0;
  signal pass_cnt          : natural := 0;
  signal cont_err_cnt      : natural := 0;
  signal t1_err_cnt        : natural := 0;
  signal di_err_cnt        : natural := 0;
  signal mwrt_err_cnt      : natural := 0;
  signal mwrt_io_err_cnt   : natural := 0;
  signal turn_err_cnt      : natural := 0;
  signal status_err_cnt    : natural := 0;
  signal min_status_hold_ns : time := 9999 ns;
  signal stval_err_cnt      : natural := 0;
  signal min_ast_ns         : time := 9999 ns;
  signal min_stdb_ns        : time := 9999 ns;
  signal aphi_err_cnt       : natural := 0;
  signal twr_err_cnt        : natural := 0;
  signal wrhold_err_cnt     : natural := 0;
  signal dbas_err_cnt       : natural := 0;
  signal min_dbas_ns        : time := 9999 ns;  -- A/status hold after pDBIN falling, master reads (tDBAS)
  signal min_dbas_dma_ns    : time := 9999 ns;  -- same, DMA reads by the client
  signal min_aphi_ns        : time := 9999 ns;  -- address stable before phi rising while pSYNC high (tAphi)
  signal min_hold_ns        : time := 9999 ns;  -- A/status/DO hold after pWR* rising, master writes (tWRASD)
  signal min_hold_dma_ns    : time := 9999 ns;  -- same, DMA writes by the client
  signal min_pwr_width_ns   : time := 9999 ns;  -- pWR* low width, master writes (tWR)
  signal min_pwr_width_dma_ns : time := 9999 ns;
  signal wrsetup_err_cnt    : natural := 0;
  signal dma_keep_err_cnt   : natural := 0;
  signal min_dwr_ns         : time := 9999 ns;  -- DO stable before pWR* falling, master writes (tDWR)
  signal min_dwr_dma_ns     : time := 9999 ns;
  signal min_stwr_ns        : time := 9999 ns;  -- pSTVAL* low before pWR* low, master writes (tSTWR)
  signal min_pwr_start_ns   : time := 9999 ns;  -- pSYNC falling to pWR* falling, master writes
  signal max_pwr_start_ns   : time := 0 ns;

  -- Minimum number of measurements each monitor must have made, otherwise the
  -- run fails (a monitor that never fires would otherwise report "0 errors").
  -- The scenario list below is fixed, so each bound follows from it:
  --   * contention monitor: active for at least 75 % of the simulated time
  --   * DMA transfers: scenarios 6a (1 write) and 6b (read, write, read) = 4 cycles,
  --     of which 2 are writes
  --   * master bus cycles (pSYNC falls): the scenarios issue 71 in the reference run;
  --     the floor of 60 leaves room for the back-to-back loop length in 6a, which
  --     depends on when the grant arrives
  --   * DI reads: 30 master reads + 2 DMA reads = 32 in the reference run; floor 25
  --   * single MWRT writes: 12 in the reference run; floor 10
  --   * back-to-back write probe in scenario 2: exactly 1
  --   * F_D turn-arounds: one DI-enable and one FPGA-drive transition per master read
  constant COV_MIN_CONT_PERCENT : natural := 75;
  constant COV_MIN_T1_FALL      : natural := 60;
  constant COV_MIN_T1_DMA_RISE  : natural := 4;
  constant COV_MIN_DI_VALID     : natural := 25;
  constant COV_MIN_DI_RELEASE   : natural := 25;
  constant COV_MIN_MWRT_SINGLE  : natural := 10;
  constant COV_MIN_MWRT_DMA     : natural := 2;
  constant COV_MIN_MWRT_B2B     : natural := 1;
  constant COV_MIN_TURN_D_OE    : natural := 20;
  constant COV_MIN_TURN_DI_EN   : natural := 20;
  constant COV_MIN_STATUS       : natural := 60;  -- one per pSYNC fall, same bound as T1
  constant COV_MIN_STVAL        : natural := 60;  -- pSTVAL* falls once per master cycle, same bound as T1
  constant COV_MIN_STDB         : natural := 25;  -- one per master read (30 in the reference run)
  constant COV_MIN_APHI         : natural := 60;  -- one per T1 (master and DMA), same bound as T1
  constant COV_MIN_WRHOLD       : natural := 25;  -- one per write cycle (memory and I/O, master and DMA)
  constant COV_MIN_WR_DMA       : natural := 2;   -- DMA writes
  constant COV_MIN_DBAS         : natural := 25;  -- one per read cycle (master and DMA; 32 in the reference run)
  constant COV_MIN_DBAS_DMA     : natural := 2;   -- DMA reads
  constant COV_MIN_DBAS_B2B     : natural := 2;   -- reads followed at once by another cycle or a hand-over (the two probes in scenario 2; 3 in the reference run)
  constant COV_MIN_TWR          : natural := 25;  -- one per write cycle, same bound as tWRASD
  constant COV_MIN_WRSETUP      : natural := 25;  -- tDWR: one per write cycle
  constant COV_MIN_STWR         : natural := 20;  -- tSTWR: master writes only (37 in the reference run)
  constant COV_MIN_WRWAIT       : natural := 2;   -- master writes with wait states (scenarios 4a, 4d)

  -- Monitor coverage: number of measurements each monitor actually made
  signal cov_cont_cycles   : natural := 0;
  signal cov_t1_fall       : natural := 0;
  signal cov_t1_dma_rise   : natural := 0;
  signal cov_di_valid      : natural := 0;
  signal cov_di_release    : natural := 0;
  signal cov_mwrt_single   : natural := 0;
  signal cov_mwrt_dma      : natural := 0;
  signal cov_mwrt_b2b      : natural := 0;
  signal cov_turn_d_oe     : natural := 0;
  signal cov_turn_di_en    : natural := 0;
  signal cov_status        : natural := 0;
  signal cov_stval         : natural := 0;
  signal cov_stdb          : natural := 0;
  signal cov_aphi          : natural := 0;
  signal cov_wrhold        : natural := 0;
  signal cov_wr_dma        : natural := 0;
  signal cov_dbas          : natural := 0;
  signal cov_dbas_dma      : natural := 0;
  signal cov_dbas_chg      : natural := 0;
  signal cov_twr           : natural := 0;
  signal cov_wrsetup       : natural := 0;
  signal cov_stwr          : natural := 0;
  signal cov_wrwait        : natural := 0;
  signal cov_gb_psync      : natural := 0;
  signal cov_gb_pdbin      : natural := 0;
  signal cov_gb_pwr        : natural := 0;
  signal cov_tov_ov        : natural := 0;

  function any_drv(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) = '1' then
        return true;
      end if;
    end loop;
    return false;
  end function;

  function all_drv(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) /= '1' then
        return false;
      end if;
    end loop;
    return true;
  end function;

  -- U10 stays enabled. The master keeps driving these lines during HOLD
  -- and while a disable line is low.
  function master_state_on(d : push_drv_t) return boolean is
  begin
    return d.phi = '1' and d.phlda = '1' and d.pwait = '1'
      and d.clock = '1' and d.pinte = '1';
  end function;

  -- Lines the shared master enable drives, plus the always-enabled state
  -- lines. DO is not in this set: it releases on pHLDA. DI is not driven
  -- by the master. MWRT is driven only when JP1 is closed.
  function master_holds_bus(d : push_drv_t) return boolean is
  begin
    return all_drv(d.a)
      and d.psync = '1' and d.pstval_n = '1' and d.pdbin = '1' and d.pwr_n = '1'
      and d.sm1 = '1' and d.sout = '1' and d.sinp = '1' and d.smemr = '1'
      and d.shlta = '1' and d.sinta = '1' and d.swo_n = '1' and d.sstack = '1'
      and master_state_on(d);
  end function;

  -- R9, R11, R12, R13, and RN2.3 pull these FPGA nets to L or H. The
  -- translator drive flag stays set after the FPGA releases the pin, so the
  -- keep check must see a strong FPGA level.
  function fpga_drives(v : std_logic) return boolean is
  begin
    return v = '0' or v = '1';
  end function;

  function master_fpga_holds_pulled(phi_pin, clock_pin, pwait_pin, pinte_pin, sstack_pin : std_logic)
    return boolean is
  begin
    return fpga_drives(phi_pin) and fpga_drives(clock_pin) and fpga_drives(pwait_pin)
      and fpga_drives(pinte_pin) and fpga_drives(sstack_pin);
  end function;

  function master_shared_off(d : push_drv_t) return boolean is
  begin
    return not any_drv(d.a)
      and d.psync = '0' and d.pstval_n = '0' and d.pdbin = '0' and d.pwr_n = '0'
      and d.sm1 = '0' and d.sout = '0' and d.sinp = '0' and d.smemr = '0'
      and d.shlta = '0' and d.sinta = '0' and d.swo_n = '0' and d.sstack = '0';
  end function;

  function client_off(d : push_drv_t) return boolean is
  begin
    return not any_drv(d.a) and not any_drv(d.do_bus) and not any_drv(d.di_bus)
      and d.psync = '0' and d.pdbin = '0' and d.pwr_n = '0'
      and d.sout = '0' and d.sinp = '0' and d.smemr = '0' and d.swo_n = '0'
      and d.sm1 = '0' and d.shlta = '0' and d.sinta = '0' and d.sstack = '0';
  end function;

  -- After the master has the bus again, the client may drive DI to answer a read.
  function client_dma_off(d : push_drv_t) return boolean is
  begin
    return not any_drv(d.a) and not any_drv(d.do_bus)
      and d.psync = '0' and d.pdbin = '0' and d.pwr_n = '0'
      and d.sout = '0' and d.sinp = '0' and d.smemr = '0' and d.swo_n = '0';
  end function;

  function wr_kind(is_dma : boolean) return string is
  begin
    if is_dma then
      return " in a DMA write";
    end if;
    return " in a master write";
  end function;

  function rd_kind(is_dma : boolean) return string is
  begin
    if is_dma then
      return " in a DMA read";
    end if;
    return " in a master read";
  end function;

  function all_01(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) /= '0' and v(i) /= '1' then
        return false;
      end if;
    end loop;
    return true;
  end function;

  function is_weak_high(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) /= 'H' and v(i) /= 'Z' then
        return false;
      end if;
    end loop;
    return true;
  end function;

  function has_x_or_u(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) = 'X' or v(i) = 'U' or v(i) = 'W' or v(i) = '-' then
        return true;
      end if;
    end loop;
    return false;
  end function;

begin

  clk_100mhz <= not clk_100mhz after CLK_PERIOD / 2 when not sim_done else '0';

  -- the S-100 status lines as one vector (watched by the tWRASD monitor)
  status_bus <= sm1 & sout & sinp & smemr & shlta & sinta & swo_n & sstack;
  a_dly      <= transport a(15 downto 0) after 1 ps;
  status_dly <= transport status_bus after 1 ps;
  phlda_dly  <= transport phlda after 1 ps;

  -- Independent client oscillator: own phase and period.
  client_clk_gen : process
    constant HALF_FS : integer := integer(real(CLK_PERIOD / 2 / 1 fs) * 1.0e6 / (1.0e6 + real(CLIENT_PPM)));
  begin
    clk_client <= '0';
    wait for CLIENT_PHASE_PS * 1 ps + HALF_FS * 1 fs;
    while not sim_done loop
      clk_client <= '1';
      wait for HALF_FS * 1 fs;
      clk_client <= '0';
      wait for HALF_FS * 1 fs;
    end loop;
    wait;
  end process;

  watchdog : process
  begin
    wait for 800 us;
    if not sim_done then
      assert false report "WATCHDOG TIMEOUT at 800 us" severity failure;
    end if;
    wait;
  end process;

  -----------------------------------------------------------------------------
  -- Stage a: behavioural board wrappers
  -----------------------------------------------------------------------------
  gen_behav : if SIM_STAGE = "BEHAV" generate
    u_master : entity work.master_board_behav
      generic map (POC_CLKS => POC_CLKS_C, JP1_CLOSED => false)
      port map (
        clk_100mhz => clk_100mhz, led => m_led,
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
        bus_drv => m_bus_drv
      );

    u_client : entity work.client_board_behav
      generic map (DMA_CTRL_EN => CLIENT_DMA, ENABLE_PORT_FE => true, ENABLE_WP_INT => true)
      port map (
        clk_100mhz => clk_client, led => c_led, ui_leds => c_ui_leds,
        a => a(15 downto 0), do_bus => do_bus, di_bus => di_bus,
        psync => psync, pdbin => pdbin, pwr_n => pwr_n, mwrt => mwrt,
        sm1 => sm1, sout => sout, sinp => sinp, smemr => smemr,
        shlta => shlta, sinta => sinta, swo_n => swo_n, sstack => sstack,
        phi => phi, clock => clock, phlda => phlda, pinte => pinte,
        rdy => rdy, xrdy => xrdy, int_n => int_n, hold_n => hold_n, vi_n => vi_n,
        adsb_n => adsb_n, sdsb_n => sdsb_n, dodsb_n => dodsb_n, cdsb_n => cdsb_n,
        reset_n => reset_n, slave_clr_n => slave_clr_n, poc_n => poc_n, phantom_n => phantom_n,
        exp => c_exp, bus_drv => c_bus_drv
      );

    m_d_oe  <= <<signal .tb_s100_system.gen_behav.u_master.gen_fpga_run.u_fpga.d_oe  : std_logic>>;
    m_di_en <= <<signal .tb_s100_system.gen_behav.u_master.gen_fpga_run.u_fpga.di_en : std_logic>>;
    m_f_phi    <= <<signal .tb_s100_system.gen_behav.u_master.f_phi    : std_logic>>;
    m_f_clock  <= <<signal .tb_s100_system.gen_behav.u_master.f_clock  : std_logic>>;
    m_f_pwait  <= <<signal .tb_s100_system.gen_behav.u_master.f_pwait  : std_logic>>;
    m_f_pinte  <= <<signal .tb_s100_system.gen_behav.u_master.f_pinte  : std_logic>>;
    m_f_sstack <= <<signal .tb_s100_system.gen_behav.u_master.f_sstack : std_logic>>;
  end generate;

  -----------------------------------------------------------------------------
  -- Stage b / Stage c: structural netlist-generated board wrappers
  -----------------------------------------------------------------------------
  gen_struct : if SIM_STAGE = "STRUCT" or SIM_STAGE = "TIMING" generate
    u_master : entity work.master_board_struct
      generic map (
        POC_CLKS   => POC_CLKS_C,
        JP1_CLOSED => false,
        TIMING_EN  => (SIM_STAGE = "TIMING"),
        CORNER     => CORNER_C
      )
      port map (
        clk_100mhz => clk_100mhz, led => m_led,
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
        bus_drv => m_bus_drv
      );

    u_client : entity work.client_board_struct
      generic map (
        DMA_CTRL_EN    => CLIENT_DMA,
        ENABLE_PORT_FE => true,
        ENABLE_WP_INT  => true,
        TIMING_EN      => (SIM_STAGE = "TIMING"),
        CORNER         => CORNER_C
      )
      port map (
        clk_100mhz => clk_client, led => c_led, ui_leds => c_ui_leds,
        a => a(15 downto 0), do_bus => do_bus, di_bus => di_bus,
        psync => psync, pdbin => pdbin, pwr_n => pwr_n, mwrt => mwrt,
        sm1 => sm1, sout => sout, sinp => sinp, smemr => smemr,
        shlta => shlta, sinta => sinta, swo_n => swo_n, sstack => sstack,
        phi => phi, clock => clock, phlda => phlda, pinte => pinte,
        rdy => rdy, xrdy => xrdy, int_n => int_n, hold_n => hold_n, vi_n => vi_n,
        adsb_n => adsb_n, sdsb_n => sdsb_n, dodsb_n => dodsb_n, cdsb_n => cdsb_n,
        reset_n => reset_n, slave_clr_n => slave_clr_n, poc_n => poc_n, phantom_n => phantom_n,
        exp => c_exp, bus_drv => c_bus_drv
      );

    m_d_oe  <= <<signal .tb_s100_system.gen_struct.u_master.gen_fpga_run.u_fpga.d_oe  : std_logic>>;
    m_di_en <= <<signal .tb_s100_system.gen_struct.u_master.gen_fpga_run.u_fpga.di_en : std_logic>>;
    m_f_phi    <= <<signal .tb_s100_system.gen_struct.u_master.fpga_f_phi    : std_logic>>;
    m_f_clock  <= <<signal .tb_s100_system.gen_struct.u_master.fpga_f_clock  : std_logic>>;
    m_f_pwait  <= <<signal .tb_s100_system.gen_struct.u_master.fpga_f_pwait  : std_logic>>;
    m_f_pinte  <= <<signal .tb_s100_system.gen_struct.u_master.fpga_f_pinte  : std_logic>>;
    m_f_sstack <= <<signal .tb_s100_system.gen_struct.u_master.fpga_f_sstack : std_logic>>;
  end generate;

  -----------------------------------------------------------------------------
  -- Shared S-100 backplane, CP-A MWRT gate, and external S-100 devices
  -----------------------------------------------------------------------------
  u_backplane : entity work.s100_backplane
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

  u_cpa : entity work.cpa_mwrt
    generic map (T_MWRT => T_MWRT_DLY)
    port map (
      pwr_n   => pwr_n,
      sout    => sout,
      deposit => tb_deposit,
      mwrt    => mwrt,
      mwrt_strong => cpa_mwrt_strong
    );

  u_ext : entity work.s100_ext_devices
    generic map (T_DI_RESP => T_DEV_DLY)
    port map (
      a           => a(15 downto 0),
      do_bus      => do_bus,
      di_bus      => di_bus,
      pdbin       => pdbin,
      pwr_n       => pwr_n,
      mwrt        => mwrt,
      sout        => sout,
      sinp        => sinp,
      smemr       => smemr,
      sinta       => sinta,
      phlda       => phlda,
      poc_n       => poc_n,
      int_n       => int_n,
      phantom_n   => phantom_n,
      irq_arm     => ext_irq_arm,
      irq_vector  => x"FF",
      phantom_en  => ext_phantom_en,
      phantom_adr => x"2000",
      phantom_dat => x"C3",
      dma_mem_en  => ext_dma_mem_en,
      di_strong   => ext_di_strong
    );

  -- Open-collector testbench drivers
  reset_n     <= '0' when tb_reset_pull     = '1' else 'Z';
  slave_clr_n <= '0' when tb_slave_clr_pull = '1' else 'Z';
  rdy         <= '0' when tb_rdy_pull       = '1' else 'Z';
  xrdy        <= '0' when tb_xrdy_pull      = '1' else 'Z';
  hold_n      <= '0' when tb_hold_pull      = '1' else 'Z';
  adsb_n      <= '0' when tb_adsb_pull      = '1' else 'Z';
  sdsb_n      <= '0' when tb_sdsb_pull      = '1' else 'Z';
  dodsb_n     <= '0' when tb_dodsb_pull     = '1' else 'Z';
  cdsb_n      <= '0' when tb_cdsb_pull      = '1' else 'Z';

  -- Late second driver on pSYNC, after the IEEE 696 tOV give-back window.
  -- The legal run leaves this driver at 'Z'. The driver count includes it,
  -- so a same-level drive still fails once the window has closed.
  psync <= tb_late_psync;
  late_ctl : process
    variable held : std_logic;
  begin
    if FAULT /= "CTL_LATE" then
      wait;
    end if;
    wait until poc_released;
    wait until to_x01(phlda) = '1';
    wait until to_x01(phlda) = '0';
    wait for 300 ns;
    held := to_x01(psync);
    tb_late_psync <= held;
    tb_late_drv   <= '1';
    wait for 1 us;
    report "NEG RESULT: late control driver did not fail" severity note;
    finish;
  end process;

  -----------------------------------------------------------------------------
  -- Continuous bus monitors: 2 MHz timing & zero-contention checks
  -----------------------------------------------------------------------------
  -- IEEE 696 Table 9 tOV: both masters may drive the control lines together
  -- during the hand-over and give-back window. tOV = overlap time.
  u_tov : entity work.s100_tov_window
    port map (phlda => phlda, cdsb_n => cdsb_n, client_ctl => c_bus_drv.psync,
              overlap_ok => ctl_overlap_ok);

  -- Watch from the pHLDA rise. The test runner can still be finishing the
  -- cycle that requested DMA, so a check that starts only after that cycle
  -- misses a short release. DO releases on pHLDA and is not in this set.
  dma_keep_mon : process
  begin
    wait until to_x01(poc_n) = '1';
    loop
      wait until to_x01(phlda) = '1';
      while to_x01(phlda) = '1' loop
        if to_x01(adsb_n) /= '0' and to_x01(sdsb_n) /= '0' and to_x01(cdsb_n) /= '0' then
          if not master_holds_bus(m_bus_drv)
             or not master_fpga_holds_pulled(m_f_phi, m_f_clock, m_f_pwait, m_f_pinte, m_f_sstack) then
            dma_keep_err_cnt <= dma_keep_err_cnt + 1;
            assert false
              report "DMA: master released an address bit, a status line, pSYNC, pSTVAL*, pDBIN, pWR*, or a state line, or the FPGA released PHI, CLOCK, PWAIT, PINTE, or sSTACK, after pHLDA and before a disable line fell"
              severity error;
          end if;
        end if;
        exit when to_x01(phlda) /= '1'
               or to_x01(adsb_n) = '0' or to_x01(sdsb_n) = '0' or to_x01(cdsb_n) = '0';
        wait on phlda, adsb_n, sdsb_n, cdsb_n, m_bus_drv,
                m_f_phi, m_f_clock, m_f_pwait, m_f_pinte, m_f_sstack;
      end loop;
      if to_x01(phlda) = '1' then
        wait until to_x01(phlda) /= '1';
      end if;
    end loop;
  end process;

  -- Float time of pSYNC, pDBIN and pWR* while the bus changes master.
  -- Take-over starts when the client drives the line while the master still
  -- drives it. The master releases only after a disable line falls.
  -- Give-back starts when the client releases the line after pHLDA falls.
  -- A gap ends when one master drives the line again.
  -- A bench HOLD that the client did not request leaves the client off the
  -- control lines, so that hand-over is not a client take-over.
  float_psync : process
    variable t0 : time;
    variable gap : time;
    variable took : boolean;
  begin
    wait until poc_released;
    loop
      wait until to_x01(phlda) = '1';
      t0 := now;
      took := false;
      while to_x01(phlda) = '1' and c_bus_drv.psync /= '1' and m_bus_drv.psync = '1' and now - t0 < 2 us loop
        wait until c_bus_drv.psync = '1' or m_bus_drv.psync = '0' or to_x01(phlda) = '0' for 2 us - (now - t0);
      end loop;
      t0 := now;
      while to_x01(phlda) = '1' and c_bus_drv.psync /= '1' and m_bus_drv.psync /= '1' and now - t0 < 2 us loop
        wait until c_bus_drv.psync = '1' or m_bus_drv.psync = '1' or to_x01(phlda) = '0' for 2 us - (now - t0);
      end loop;
      took := c_bus_drv.psync = '1';
      if CLIENT_DMA and took then
        gap := now - t0;
        assert gap <= T_FLOAT_MAX
          report "pSYNC take-over gap " & time'image(gap) & " exceeds " & time'image(T_FLOAT_MAX)
          severity error;
      end if;
      wait until to_x01(phlda) = '0';
      if took then
        -- Measure how long the client keeps driving after pHLDA falls.
        -- A zero float because the master is already driving is not a hold.
        t0 := now;
        if c_bus_drv.psync = '1' then
          wait until c_bus_drv.psync = '0' for 2 us;
        end if;
        gap := now - t0;
        if CLIENT_DMA then
          cov_gb_psync <= cov_gb_psync + 1;
          assert c_bus_drv.psync = '0'
            report "pSYNC client still driving 2 us after give-back"
            severity error;
          assert gap >= T_IEEE_TOV
            report "pSYNC give-back hold " & time'image(gap) & " is shorter than tOV " &
                   time'image(T_IEEE_TOV)
            severity error;
        end if;
        t0 := now;
        if m_bus_drv.psync /= '1' and c_bus_drv.psync /= '1' then
          wait until m_bus_drv.psync = '1' or c_bus_drv.psync = '1' for 2 us;
        end if;
        gap := now - t0;
        if CLIENT_DMA then
          assert m_bus_drv.psync = '1' or c_bus_drv.psync = '1'
            report "pSYNC stayed floating after give-back"
            severity error;
          assert gap <= T_FLOAT_MAX
            report "pSYNC give-back gap " & time'image(gap) & " exceeds " & time'image(T_FLOAT_MAX)
            severity error;
        end if;
      end if;
    end loop;
  end process;

  float_pdbin : process
    variable t0 : time;
    variable gap : time;
    variable took : boolean;
  begin
    wait until poc_released;
    loop
      wait until to_x01(phlda) = '1';
      t0 := now;
      took := false;
      while to_x01(phlda) = '1' and c_bus_drv.pdbin /= '1' and m_bus_drv.pdbin = '1' and now - t0 < 2 us loop
        wait until c_bus_drv.pdbin = '1' or m_bus_drv.pdbin = '0' or to_x01(phlda) = '0' for 2 us - (now - t0);
      end loop;
      t0 := now;
      while to_x01(phlda) = '1' and c_bus_drv.pdbin /= '1' and m_bus_drv.pdbin /= '1' and now - t0 < 2 us loop
        wait until c_bus_drv.pdbin = '1' or m_bus_drv.pdbin = '1' or to_x01(phlda) = '0' for 2 us - (now - t0);
      end loop;
      took := c_bus_drv.pdbin = '1';
      if CLIENT_DMA and took then
        gap := now - t0;
        assert gap <= T_FLOAT_MAX
          report "pDBIN take-over gap " & time'image(gap) & " exceeds " & time'image(T_FLOAT_MAX)
          severity error;
      end if;
      wait until to_x01(phlda) = '0';
      if took then
        t0 := now;
        if c_bus_drv.pdbin = '1' then
          wait until c_bus_drv.pdbin = '0' for 2 us;
        end if;
        gap := now - t0;
        if CLIENT_DMA then
          cov_gb_pdbin <= cov_gb_pdbin + 1;
          assert c_bus_drv.pdbin = '0'
            report "pDBIN client still driving 2 us after give-back"
            severity error;
          assert gap >= T_IEEE_TOV
            report "pDBIN give-back hold " & time'image(gap) & " is shorter than tOV " &
                   time'image(T_IEEE_TOV)
            severity error;
        end if;
        t0 := now;
        if m_bus_drv.pdbin /= '1' and c_bus_drv.pdbin /= '1' then
          wait until m_bus_drv.pdbin = '1' or c_bus_drv.pdbin = '1' for 2 us;
        end if;
        gap := now - t0;
        if CLIENT_DMA then
          assert m_bus_drv.pdbin = '1' or c_bus_drv.pdbin = '1'
            report "pDBIN stayed floating after give-back"
            severity error;
          assert gap <= T_FLOAT_MAX
            report "pDBIN give-back gap " & time'image(gap) & " exceeds " & time'image(T_FLOAT_MAX)
            severity error;
        end if;
      end if;
    end loop;
  end process;

  float_pwr : process
    variable t0 : time;
    variable gap : time;
    variable took : boolean;
  begin
    wait until poc_released;
    loop
      wait until to_x01(phlda) = '1';
      t0 := now;
      took := false;
      while to_x01(phlda) = '1' and c_bus_drv.pwr_n /= '1' and m_bus_drv.pwr_n = '1' and now - t0 < 2 us loop
        wait until c_bus_drv.pwr_n = '1' or m_bus_drv.pwr_n = '0' or to_x01(phlda) = '0' for 2 us - (now - t0);
      end loop;
      t0 := now;
      while to_x01(phlda) = '1' and c_bus_drv.pwr_n /= '1' and m_bus_drv.pwr_n /= '1' and now - t0 < 2 us loop
        wait until c_bus_drv.pwr_n = '1' or m_bus_drv.pwr_n = '1' or to_x01(phlda) = '0' for 2 us - (now - t0);
      end loop;
      took := c_bus_drv.pwr_n = '1';
      if CLIENT_DMA and took then
        gap := now - t0;
        assert gap <= T_FLOAT_MAX
          report "pWR* take-over gap " & time'image(gap) & " exceeds " & time'image(T_FLOAT_MAX)
          severity error;
      end if;
      wait until to_x01(phlda) = '0';
      if took then
        t0 := now;
        if c_bus_drv.pwr_n = '1' then
          wait until c_bus_drv.pwr_n = '0' for 2 us;
        end if;
        gap := now - t0;
        if CLIENT_DMA then
          cov_gb_pwr <= cov_gb_pwr + 1;
          assert c_bus_drv.pwr_n = '0'
            report "pWR* client still driving 2 us after give-back"
            severity error;
          assert gap >= T_IEEE_TOV
            report "pWR* give-back hold " & time'image(gap) & " is shorter than tOV " &
                   time'image(T_IEEE_TOV)
            severity error;
        end if;
        t0 := now;
        if m_bus_drv.pwr_n /= '1' and c_bus_drv.pwr_n /= '1' then
          wait until m_bus_drv.pwr_n = '1' or c_bus_drv.pwr_n = '1' for 2 us;
        end if;
        gap := now - t0;
        if CLIENT_DMA then
          assert m_bus_drv.pwr_n = '1' or c_bus_drv.pwr_n = '1'
            report "pWR* stayed floating after give-back"
            severity error;
          assert gap <= T_FLOAT_MAX
            report "pWR* give-back gap " & time'image(gap) & " exceeds " & time'image(T_FLOAT_MAX)
            severity error;
        end if;
      end if;
    end loop;
  end process;

  -- tOV is a minimum overlap. A client take-over or give-back that overlaps
  -- for less than 200 ns fails even when no second driver sits outside the window.
  tov_min : process
    variable t0 : time;
    variable saw : boolean;
  begin
    wait until poc_released;
    loop
      wait until to_x01(phlda) = '1';
      -- Driver flags settle after the pad delay, so look through the hand-over.
      saw := m_bus_drv.psync = '1' and c_bus_drv.psync = '1';
      t0 := now;
      while not saw and to_x01(phlda) = '1' and now - t0 < 2 us loop
        wait until (m_bus_drv.psync = '1' and c_bus_drv.psync = '1') or to_x01(phlda) = '0'
          for 2 us - (now - t0);
        saw := m_bus_drv.psync = '1' and c_bus_drv.psync = '1';
      end loop;
      if saw then
        t0 := now;
        wait until m_bus_drv.psync /= '1' or c_bus_drv.psync /= '1' for 2 us;
        if CLIENT_DMA then
          cov_tov_ov <= cov_tov_ov + 1;
          assert now - t0 >= T_IEEE_TOV
            report "pSYNC take-over overlap " & time'image(now - t0) &
                   " is shorter than IEEE 696 tOV " & time'image(T_IEEE_TOV)
            severity error;
        end if;
      elsif CLIENT_DMA and c_bus_drv.psync = '1' then
        assert false
          report "pSYNC take-over had no overlap between the master and the client"
          severity error;
      end if;
      if to_x01(phlda) = '1' then
        wait until to_x01(phlda) = '0';
      end if;
      -- A bench HOLD* that the client did not request is not a give-back.
      if c_bus_drv.psync = '1' then
        saw := m_bus_drv.psync = '1' and c_bus_drv.psync = '1';
        t0 := now;
        while not saw and c_bus_drv.psync = '1' and now - t0 < 2 us loop
          wait until (m_bus_drv.psync = '1' and c_bus_drv.psync = '1') or c_bus_drv.psync = '0'
            for 2 us - (now - t0);
          saw := m_bus_drv.psync = '1' and c_bus_drv.psync = '1';
        end loop;
        if saw then
          t0 := now;
          wait until m_bus_drv.psync /= '1' or c_bus_drv.psync /= '1' for 2 us;
          if CLIENT_DMA then
            cov_tov_ov <= cov_tov_ov + 1;
            assert now - t0 >= T_IEEE_TOV
              report "pSYNC give-back overlap " & time'image(now - t0) &
                     " is shorter than IEEE 696 tOV " & time'image(T_IEEE_TOV)
              severity error;
          end if;
        elsif CLIENT_DMA then
          assert false
            report "pSYNC give-back had no overlap between the master and the client"
            severity error;
        end if;
      end if;
    end loop;
  end process;

  -- During a bench HOLD the client did not request, the client must stay off
  -- every driven line, and the master must keep driving while no disable line
  -- has fallen.
  bench_hold_mon : process (c_bus_drv, m_bus_drv, phlda, adsb_n, sdsb_n, cdsb_n, bench_hold_grant)
  begin
    if bench_hold_grant and to_x01(phlda) = '1' then
      assert client_off(c_bus_drv)
        report "client drove the bus during a HOLD* it did not request"
        severity error;
      if to_x01(adsb_n) /= '0' and to_x01(sdsb_n) /= '0' and to_x01(cdsb_n) /= '0' then
        assert master_holds_bus(m_bus_drv)
          report "master released an address bit, a status line, pSYNC, pSTVAL*, pDBIN, pWR*, or a state line while pHLDA was high and no disable line had fallen"
          severity error;
      end if;
    end if;
  end process;

  -- Unused J5 connector pins must not be driven by the client.
  j5_mon : process (c_exp)
  begin
    if poc_released then
      for i in c_exp'range loop
        if (i = 4 or i = 6 or i = 7 or i = 8 or i = 9 or (i >= 12 and i <= 15))
           and (c_exp(i) = '0' or c_exp(i) = '1' or c_exp(i) = 'X') then
          assert false report "J5 EXP" & integer'image(i) &
            " is strongly driven during the DMA co-simulation" severity error;
        end if;
      end loop;
    end if;
  end process;

  -- Driver-count monitor: a second strong driver fails even when the levels match.
  -- Event-driven, so a fight shorter than one 100 MHz clock still fails.
  -- Control-line overlap inside the tOV window is legal.
  -- Postponed so the window flag has settled in the same time step as pHLDA.
  own_mon : postponed process (all)
    variable both : push_drv_t;
    procedure flag(name : string; v : std_logic) is
    begin
      if poc_released and v = 'X' then
        assert false report "second strong driver on " & name severity error;
      end if;
    end procedure;
    procedure flag_ctl(name : string; v : std_logic) is
    begin
      if poc_released and v = 'X' and not ctl_overlap_ok then
        assert false report "second strong driver on " & name severity error;
      end if;
    end procedure;
  begin
    both := add_drv(m_bus_drv, c_bus_drv);
    for i in 0 to 7 loop
      both.di_bus(i) := add_drv(both.di_bus(i), ext_di_strong(i));
    end loop;
    both.mwrt := add_drv(both.mwrt, cpa_mwrt_strong);
    -- add_drv only accepts single-driver flags. A combined 'X' must stay 'X'.
    if tb_late_drv = '1' then
      if both.psync = '1' or both.psync = 'X' then
        both.psync := 'X';
      else
        both.psync := '1';
      end if;
    end if;
    if poc_released then
      for i in 0 to 23 loop
        flag("A(" & integer'image(i) & ")", both.a(i));
      end loop;
      for i in 0 to 7 loop
        flag("DO(" & integer'image(i) & ")", both.do_bus(i));
        flag("DI(" & integer'image(i) & ")", both.di_bus(i));
      end loop;
      flag_ctl("pSYNC", both.psync);
      flag("pSTVAL*", both.pstval_n);
      flag_ctl("pDBIN", both.pdbin);
      flag_ctl("pWR*", both.pwr_n);
      flag("MWRT", both.mwrt);
      flag("sM1", both.sm1);
      flag("sOUT", both.sout);
      flag("sINP", both.sinp);
      flag("sMEMR", both.smemr);
      flag("sHLTA", both.shlta);
      flag("sINTA", both.sinta);
      flag("sWO*", both.swo_n);
      flag("sSTACK", both.sstack);
      flag("PHI", both.phi);
      flag("CLOCK", both.clock);
      flag("pHLDA", both.phlda);
      flag("PWAIT", both.pwait);
      flag("PINTE", both.pinte);
    end if;
  end process;

  -- 1. Zero 'X'/'U' contention check on S-100 wires after POC* release
  contention_mon : process (clk_100mhz)
  begin
    if rising_edge(clk_100mhz) then
      if poc_released then
        cov_cont_cycles <= cov_cont_cycles + 1;
        if has_x_or_u(a(15 downto 0)) then
          cont_err_cnt <= cont_err_cnt + 1;
          assert false report "Contention/X detected on A[15:0]" severity error;
        end if;
        if has_x_or_u(do_bus) then
          cont_err_cnt <= cont_err_cnt + 1;
          if SIM_STAGE = "TIMING" and to_x01(mwrt) = '0' and to_x01(phlda) = '0' then
            -- typical signature of a too short dead time on F_D in main.vhdl
            -- data_sequencer (U16 74HCT32 up to 30 ns + U13 74LVC245A tDIS up to 7.5 ns)
            do_timing_x_cnt <= do_timing_x_cnt + 1;
            assert false report "Contention/X detected on DO[7:0] (F_D turn-around in " &
                                "main.vhdl data_sequencer shorter than DI disable delay?)"
              severity error;
          else
            assert false report "Contention/X detected on DO[7:0]" severity error;
          end if;
        end if;
        if has_x_or_u(di_bus) then
          cont_err_cnt <= cont_err_cnt + 1;
          assert false report "Contention/X detected on DI[7:0]" severity error;
        end if;
        if psync = 'X' or pdbin = 'X' or pwr_n = 'X' then
          cont_err_cnt <= cont_err_cnt + 1;
          assert false report "Contention/X detected on control strobes (pSYNC/pDBIN/pWR*)" severity error;
        end if;
        if sout = 'X' or sinp = 'X' or smemr = 'X' or swo_n = 'X' then
          cont_err_cnt <= cont_err_cnt + 1;
          assert false report "Contention/X detected on status lines" severity error;
        end if;
      end if;
    end if;
  end process;

  -- 2. Address setup & T1 status capture while pSYNC = '1' (before T2 data replaces status)
  t1_mon : process (clk_100mhz, psync)
    variable t_aset : time;
  begin
    if rising_edge(clk_100mhz) then
      if poc_released and psync = '1' then
        last_t1_status <= to_x01(do_bus);
        last_t1_addr   <= to_x01(a(15 downto 0));
        last_t1_sstack <= to_x01(sstack);
        last_t1_mwrt   <= to_x01(mwrt);
      end if;
    end if;

    if rising_edge(psync) and psync = '1' then
      if poc_released and to_x01(phlda) = '1' then
        cov_t1_dma_rise <= cov_t1_dma_rise + 1;
        if not all_01(a(15 downto 0)) then
          t1_err_cnt <= t1_err_cnt + 1;
          assert false report "DMA T1: address not 0/1 before pSYNC rising" severity error;
        end if;
        if not a(15 downto 0)'stable(T_DMA_ADDR_BEFORE_PSYNC) then
          t1_err_cnt <= t1_err_cnt + 1;
          assert false report "DMA T1: address setup before pSYNC rising < " &
                              time'image(T_DMA_ADDR_BEFORE_PSYNC) & " (project limit, no IEEE 696 entry)"
            severity error;
        end if;
      end if;
    elsif falling_edge(psync) and psync'last_value = '1' then
      if poc_released then
        cov_t1_fall <= cov_t1_fall + 1;
        if not all_01(a(15 downto 0)) then
          t1_err_cnt <= t1_err_cnt + 1;
          assert false report "T1 pSYNC fall: address contains X/Z/U" severity error;
        end if;
        t_aset := a(15 downto 0)'last_event;
        if t_aset < min_addr_setup_ns then
          min_addr_setup_ns <= t_aset;
        end if;
      end if;
    end if;
  end process;

  -- 3. 2 MHz DI valid <= 70 ns after pDBIN rising and DI release <= 70 ns after pDBIN falling,
  --    plus break-before-make check on DI bus transitions.
  di_timing_mon : process
    variable t_start : time;
    variable elapsed : time;
    variable unanswered : boolean;
  begin
    wait until poc_released;
    loop
      wait until rising_edge(pdbin) and pdbin = '1';
      unanswered := false;
      if to_x01(smemr) = '1' or to_x01(sinp) = '1' or to_x01(sinta) = '1' then
        t_start := now;
        -- Check break-before-make: di_bus must start from weak 'H'/'Z' before slave drives
        if not is_weak_high(di_bus) then
          di_err_cnt <= di_err_cnt + 1;
          assert false report "Break-before-make violation: DI bus already driven at pDBIN rising" severity error;
        end if;
        if di_unanswered_ok = '1' and to_x01(sinp) = '1' then
          -- An unselected INP FEh must leave DI floating for the whole strobe.
          unanswered := true;
          while to_x01(pdbin) = '1' loop
            if any_drv(c_bus_drv.di_bus) then
              di_err_cnt <= di_err_cnt + 1;
              assert false
                report "unanswered INP FEh: client drove DI" severity error;
              exit;
            end if;
            wait on pdbin, c_bus_drv;
          end loop;
        else
          while not all_01(di_bus) loop
            elapsed := now - t_start;
            if elapsed >= 70 ns then
              exit;
            end if;
            wait on di_bus for (70 ns - elapsed);
          end loop;
          elapsed := now - t_start;
          if not (all_01(di_bus) and elapsed <= 70 ns) then
            di_err_cnt <= di_err_cnt + 1;
            assert false
              report "2 MHz timing violation: DI not valid within 70 ns after pDBIN rising (elapsed=" &
                     time'image(elapsed) & ")" severity error;
          end if;
          cov_di_valid <= cov_di_valid + 1;
          if elapsed > max_di_valid_ns then
            max_di_valid_ns <= elapsed;
          end if;
        end if;
      end if;

      if not unanswered then
        wait until falling_edge(pdbin) and pdbin'last_value = '1';
      end if;
      t_start := now;
      while not is_weak_high(di_bus) loop
        elapsed := now - t_start;
        if elapsed >= 70 ns then
          exit;
        end if;
        wait on di_bus for (70 ns - elapsed);
      end loop;
      elapsed := now - t_start;
      if not (is_weak_high(di_bus) and elapsed <= 70 ns) then
        di_err_cnt <= di_err_cnt + 1;
        assert false
          report "2 MHz timing violation: DI not released within 70 ns after pDBIN falling (elapsed=" &
                 time'image(elapsed) & ")" severity error;
      end if;
      cov_di_release <= cov_di_release + 1;
      if elapsed > max_di_rel_ns then
        max_di_rel_ns <= elapsed;
      end if;
    end loop;
  end process;

  -- 4. MWRT hold after pWR* rising & Address/DO hold until MWRT falls
  mwrt_timing_mon : process
    variable t_pwr_rise : time;
    variable t_mwrt_end : time;
    variable a_snap     : std_logic_vector(15 downto 0);
    variable d_snap     : std_logic_vector(7 downto 0);
    variable ad_margin  : time;
    variable is_dma     : std_logic;
  begin
    wait until poc_released;
    loop
      wait until rising_edge(pwr_n);
      if to_x01(sout) = '0' then
        t_pwr_rise := now;
        a_snap     := to_x01(a(15 downto 0));
        d_snap     := to_x01(do_bus);
        is_dma     := to_x01(phlda);

        if to_x01(mwrt) = '1' then
          wait until to_x01(mwrt) = '0' for 100 ns;
        end if;
        t_mwrt_end := now;
        if to_x01(mwrt) /= '0' then
          mwrt_err_cnt <= mwrt_err_cnt + 1;
          assert false report "MWRT failed to fall within 100 ns after pWR* rising" severity error;
        end if;

        if (t_mwrt_end - t_pwr_rise) > max_mwrt_hold_ns then
          max_mwrt_hold_ns <= t_mwrt_end - t_pwr_rise;
        end if;

        -- Verify Address and DO remained intact at the moment MWRT fell
        if is_dma = '1' then
          cov_mwrt_dma <= cov_mwrt_dma + 1;
          if to_x01(a(15 downto 0)) /= a_snap or to_x01(do_bus) /= d_snap then
            mwrt_err_cnt <= mwrt_err_cnt + 1;
            assert false report "DMA write timing violation: A/DO changed before MWRT fell!" severity error;
          end if;
          -- Measure remaining hold margin until A or DO changes
          wait on a(15 downto 0), do_bus for 200 ns;
          ad_margin := now - t_mwrt_end;
          if ad_margin < min_dma_ad_margin then
            min_dma_ad_margin <= ad_margin;
          end if;
          if ad_margin < T_MEM_HOLD then
            mwrt_err_cnt <= mwrt_err_cnt + 1;
            assert false report "DMA write timing violation: A/DO hold after MWRT fell only " &
                                time'image(ad_margin) severity error;
          end if;
        elsif b2b_probe_active then
          b2b_probe_seen <= true;
          cov_mwrt_b2b <= cov_mwrt_b2b + 1;
          if to_x01(a(15 downto 0)) /= a_snap or to_x01(do_bus) /= d_snap then
            -- Calculate how early A/DO changed before MWRT fell
            ad_margin := -(a(15 downto 0)'last_event);
            if do_bus'last_event < a(15 downto 0)'last_event then
              ad_margin := -(do_bus'last_event);
            end if;
          else
            wait on a(15 downto 0), do_bus for 200 ns;
            ad_margin := now - t_mwrt_end;
          end if;
          b2b_ad_margin_ns <= ad_margin;
          if ad_margin < T_MEM_HOLD then
            -- pWR* trailing edge too close to the end of T3 (s100_master.vhdl HOLD_CLKS)
            mwrt_err_cnt <= mwrt_err_cnt + 1;
            assert false report "Back-to-back write (ST_T3->ST_T1) timing violation: A/DO hold " &
                                "after MWRT fell = " & time'image(ad_margin) &
                                " (pWR*->MWRT=" & time'image(t_mwrt_end - t_pwr_rise) & ")"
              severity error;
          end if;
        else
          cov_mwrt_single <= cov_mwrt_single + 1;
          if to_x01(a(15 downto 0)) /= a_snap or to_x01(do_bus) /= d_snap then
            mwrt_err_cnt <= mwrt_err_cnt + 1;
            assert false report "Single write timing violation: A/DO changed before MWRT fell!" severity error;
          else
            wait on a(15 downto 0), do_bus for 200 ns;
            ad_margin := now - t_mwrt_end;
          end if;
        end if;
      end if;
    end loop;
  end process;

  -- CP-A must keep MWRT low for the whole I/O write. Checking MWRT only after
  -- the cycle misses a pulse that has already returned to idle.
  mwrt_io_mon : process
  begin
    wait until poc_released;
    loop
      wait on mwrt, sout;
      if to_x01(mwrt) = '1' and to_x01(sout) = '1' then
        mwrt_io_err_cnt <= mwrt_io_err_cnt + 1;
        assert false
          report "MWRT rose while sOUT was active" severity error;
        wait until to_x01(mwrt) /= '1' or to_x01(sout) /= '1';
      end if;
    end loop;
  end process;

  -- 4b. T1 status hold: DO must not change while pSYNC is still high (after the
  --     status settled). Measures how long before pSYNC fell the first late
  --     DO change happened (hold = 0 ns when both change together).
  status_mon : process
    variable t_do_chg : time;
    variable pending  : boolean;
    variable hold     : time;
  begin
    wait until poc_released;
    loop
      wait until rising_edge(psync);
      pending := false;
      loop
        wait on do_bus, psync;
        exit when to_x01(psync) = '0';
        if do_bus'event and psync'last_event >= T_STATUS_SETTLE and not pending then
          t_do_chg := now;
          pending  := true;
        end if;
      end loop;
      cov_status <= cov_status + 1;
      hold := 0 ns;
      if pending and now > t_do_chg then
        hold := t_do_chg - now;
      end if;
      if hold < min_status_hold_ns then
        min_status_hold_ns <= hold;
      end if;
      if hold < T_STATUS_HOLD_MIN then
        status_err_cnt <= status_err_cnt + 1;
        assert false report "T1 status changed " & time'image(now - t_do_chg) &
                            " before pSYNC fell (hold " & time'image(hold) & " < " &
                            time'image(T_STATUS_HOLD_MIN) & ")" severity error;
      end if;
    end loop;
  end process;

  -- 4c. IEEE 696 pSTVAL* timing of master cycles: address stable T_IEEE_TAST before
  --     pSTVAL* falls, and pSTVAL* low at least T_IEEE_TSTDB before pDBIN rises.
  stval_mon : process
    variable t_stval_fall : time;
    variable have_stval   : boolean := false;
    variable gap          : time;
  begin
    wait until poc_released;
    loop
      wait on pstval_n, pdbin, psync;
      if rising_edge(psync) then
        have_stval := false;
      end if;
      if falling_edge(pstval_n) and to_x01(phlda) = '0' then
        cov_stval <= cov_stval + 1;
        t_stval_fall := now;
        have_stval   := true;
        if a(15 downto 0)'last_event < min_ast_ns then
          min_ast_ns <= a(15 downto 0)'last_event;
        end if;
        if not a(15 downto 0)'stable(T_IEEE_TAST) then
          stval_err_cnt <= stval_err_cnt + 1;
          assert false report "IEEE 696 tAST: address stable only " & time'image(a(15 downto 0)'last_event) &
                              " before pSTVAL* fell (< " & time'image(T_IEEE_TAST) & ")" severity error;
        end if;
      end if;
      if rising_edge(pdbin) and have_stval and to_x01(phlda) = '0' then
        cov_stdb <= cov_stdb + 1;
        gap := now - t_stval_fall;
        if gap < min_stdb_ns then
          min_stdb_ns <= gap;
        end if;
        if gap < T_IEEE_TSTDB then
          stval_err_cnt <= stval_err_cnt + 1;
          assert false report "IEEE 696 tSTDB: pSTVAL* low to pDBIN high only " & time'image(gap) &
                              " (< " & time'image(T_IEEE_TSTDB) & ")" severity error;
        end if;
      end if;
    end loop;
  end process;

  -- 4d. IEEE 696 tAphi: the address must be stable T_IEEE_TAPHI before the rising
  --     edge of phi that ends T1 (pSYNC still high, or fallen within the last 50 ns
  --     because the board paths of phi and pSYNC differ). The edge that starts T1
  --     is skipped: pSYNC is low or has just risen then. Master and DMA cycles.
  aphi_mon : process
    variable t_stable : time;
  begin
    wait until poc_released;
    loop
      wait until rising_edge(phi);
      if (to_x01(psync) = '1' and psync'last_event >= 200 ns) or
         (to_x01(psync) = '0' and psync'last_value = '1' and psync'last_event < 50 ns) then
        cov_aphi <= cov_aphi + 1;
        t_stable := a(15 downto 0)'last_event;
        if t_stable < min_aphi_ns then
          min_aphi_ns <= t_stable;
        end if;
        if t_stable < T_IEEE_TAPHI then
          aphi_err_cnt <= aphi_err_cnt + 1;
          assert false report "IEEE 696 tAphi: address stable only " & time'image(t_stable) &
                              " before phi rising during pSYNC (< " & time'image(T_IEEE_TAPHI) & ")"
            severity error;
        end if;
      end if;
    end loop;
  end process;

  -- 4e. IEEE 696 tWRASD, every write cycle (memory and I/O, master and DMA):
  --     A[15:0], status lines and DO must not change for T_IEEE_TWRASD after pWR*
  --     rises. Gating. (Releasing a bus line to the pull-up counts as a change.)
  wr_hold_mon : process
    variable t_rise : time;
    variable a_s    : std_logic_vector(15 downto 0);
    variable d_s    : std_logic_vector(7 downto 0);
    variable st_s   : std_logic_vector(7 downto 0);
    variable hold   : time;
    variable is_dma : boolean;
  begin
    wait until poc_released;
    loop
      wait until rising_edge(pwr_n);
      t_rise := now;
      a_s    := to_x01(a(15 downto 0));
      d_s    := to_x01(do_bus);
      st_s   := to_x01(status_bus);
      is_dma := to_x01(phlda) = '1';
      hold   := T_IEEE_TWRASD + 100 ns;
      while now - t_rise < T_IEEE_TWRASD + 100 ns loop
        wait on a(15 downto 0), do_bus, status_bus for (T_IEEE_TWRASD + 100 ns) - (now - t_rise);
        if now - t_rise < T_IEEE_TWRASD + 100 ns and
           (to_x01(a(15 downto 0)) /= a_s or to_x01(do_bus) /= d_s or to_x01(status_bus) /= st_s) then
          hold := now - t_rise;
          exit;
        end if;
      end loop;
      cov_wrhold <= cov_wrhold + 1;
      if is_dma then
        cov_wr_dma <= cov_wr_dma + 1;
        if hold < min_hold_dma_ns then
          min_hold_dma_ns <= hold;
        end if;
      elsif hold < min_hold_ns then
        min_hold_ns <= hold;
      end if;
      if hold < T_IEEE_TWRASD then
        wrhold_err_cnt <= wrhold_err_cnt + 1;
        assert false report "IEEE 696 tWRASD: address/status/DO held only " & time'image(hold) &
                            " after pWR* rising (< " & time'image(T_IEEE_TWRASD) & ")" &
                            wr_kind(is_dma)
          severity error;
      end if;
    end loop;
  end process;

  -- 4e2. IEEE 696 tDBAS (Table 8, printed p. 36; sec. 2.7.2, p. 25): A[15:0] and the
  --      status lines must not change for T_IEEE_TDBAS after pDBIN falls, in every
  --      read type cycle (memory read, M1 fetch, I/O input, interrupt acknowledge;
  --      master and DMA). DO is not part of tDBAS. Gating.
  --      Only a strobe that was driven high counts ('1'): the release of the control
  --      lines to the pull-up ('H') at a bus hand-over, followed by the other master
  --      driving '0', is not a read strobe ending.
  --      The values before the falling edge come from copies delayed by 1 ps, so a
  --      change in the same simulation instant as pDBIN falling (hold 0 ns, for
  --      example a back-to-back start or a DMA hand-over) is not missed.
  rd_hold_mon : process
    variable t_fall : time;
    variable a_s    : std_logic_vector(15 downto 0);
    variable st_s   : std_logic_vector(7 downto 0);
    variable hold   : time;
    variable is_dma : boolean;
  begin
    wait until poc_released;
    loop
      wait until falling_edge(pdbin) and pdbin'last_value = '1';
      t_fall := now;
      a_s    := to_x01(a_dly);
      st_s   := to_x01(status_dly);
      is_dma := to_x01(phlda_dly) = '1';
      hold   := T_IEEE_TDBAS + 100 ns;
      wait for 1 ps;
      if to_x01(a(15 downto 0)) /= a_s or to_x01(status_bus) /= st_s then
        hold := 0 ns;
      else
        while now - t_fall < T_IEEE_TDBAS + 100 ns loop
          wait on a(15 downto 0), status_bus for (T_IEEE_TDBAS + 100 ns) - (now - t_fall);
          if now - t_fall < T_IEEE_TDBAS + 100 ns and
             (to_x01(a(15 downto 0)) /= a_s or to_x01(status_bus) /= st_s) then
            hold := now - t_fall;
            exit;
          end if;
        end loop;
      end if;
      cov_dbas <= cov_dbas + 1;
      if hold < T_IEEE_TDBAS + 100 ns then
        cov_dbas_chg <= cov_dbas_chg + 1;
      end if;
      if is_dma then
        cov_dbas_dma <= cov_dbas_dma + 1;
        if hold < min_dbas_dma_ns then
          min_dbas_dma_ns <= hold;
        end if;
      elsif hold < min_dbas_ns then
        min_dbas_ns <= hold;
      end if;
      if hold < T_IEEE_TDBAS then
        dbas_err_cnt <= dbas_err_cnt + 1;
        assert false report "IEEE 696 tDBAS: address/status held only " & time'image(hold) &
                            " after pDBIN falling (< " & time'image(T_IEEE_TDBAS) & ")" &
                            rd_kind(is_dma)
          severity error;
      end if;
    end loop;
  end process;

  -- 4f. IEEE 696 tWR, every write cycle (master and DMA): pWR* low at least
  --     T_IEEE_TWR. Gating.
  pwr_width_mon : process
    variable t_fall : time;
    variable width  : time;
    variable is_dma : boolean;
  begin
    wait until poc_released;
    loop
      wait until falling_edge(pwr_n);
      t_fall := now;
      is_dma := to_x01(phlda) = '1';
      wait until rising_edge(pwr_n) for 2 us;
      width := now - t_fall;
      cov_twr <= cov_twr + 1;
      if is_dma then
        if width < min_pwr_width_dma_ns then
          min_pwr_width_dma_ns <= width;
        end if;
      elsif width < min_pwr_width_ns then
        min_pwr_width_ns <= width;
      end if;
      if width < T_IEEE_TWR then
        twr_err_cnt <= twr_err_cnt + 1;
        assert false report "IEEE 696 tWR: pWR* low only " & time'image(width) &
                            " (< " & time'image(T_IEEE_TWR) & ")" & wr_kind(is_dma) severity error;
      end if;
    end loop;
  end process;

  -- 4g. IEEE 696 tDWR (DO valid before pWR* low; the write data replaces the T1
  --     status word on DO when pSYNC falls, so pWR* must fall after pSYNC and DO
  --     must have been stable T_IEEE_TDWR) and tSTWR (pSTVAL* low before pWR*
  --     low, master cycles only) at every falling edge of pWR*. Also records where
  --     the strobe starts relative to pSYNC falling (start of T2), and checks that
  --     pWR* falls only once per bus cycle (never drops and rises again in a
  --     wait state): a second falling edge before the next pSYNC rising is an error.
  --     IEEE 696 2.7.5.2 (printed page 26): the write strobe is held true during
  --     inserted wait states, so in master writes pWR* must fall T_PWR_START_NOM
  --     (250 ns, the falling PHI edge of T2) after pSYNC fell whether or not a
  --     slave holds RDY/XRDY low, must already be low when PWAIT rises (first
  --     wait-state clock edge), and must not rise while PWAIT is high.
  --     Gating.
  wr_setup_mon : process
    variable t_stval_fall : time := 0 ns;
    variable t_psync_fall : time := 0 ns;
    variable have_stval   : boolean := false;
    variable falls        : natural := 0;
    variable dwr, stwr, start : time;
    variable is_dma       : boolean;
  begin
    wait until poc_released;
    loop
      wait on pstval_n, pwr_n, psync, pwait;
      if rising_edge(pwait) and to_x01(swo_n) = '0' and to_x01(phlda) = '0' then
        cov_wrwait <= cov_wrwait + 1;
        if to_x01(pwr_n) /= '0' then
          wrsetup_err_cnt <= wrsetup_err_cnt + 1;
          assert false report "IEEE 696 2.7.5.2: pWR* not yet low at the first wait-state clock edge (PWAIT rising) of a master write"
            severity error;
        end if;
      end if;
      if rising_edge(pwr_n) and to_x01(pwait) = '1' and to_x01(swo_n) = '0' and to_x01(phlda) = '0' then
        wrsetup_err_cnt <= wrsetup_err_cnt + 1;
        assert false report "IEEE 696 2.7.5.2: pWR* released while PWAIT is high (strobe must be held through wait states)"
          severity error;
      end if;
      if rising_edge(psync) then
        falls      := 0;
        have_stval := false;
      end if;
      if falling_edge(psync) then
        t_psync_fall := now;
      end if;
      if falling_edge(pstval_n) and to_x01(phlda) = '0' then
        t_stval_fall := now;
        have_stval   := true;
      end if;
      if falling_edge(pwr_n) then
        falls  := falls + 1;
        is_dma := to_x01(phlda) = '1';
        cov_wrsetup <= cov_wrsetup + 1;
        if falls > 1 then
          wrsetup_err_cnt <= wrsetup_err_cnt + 1;
          assert false report "pWR* fell twice in one bus cycle (strobe must stay stable in wait states)" &
                              wr_kind(is_dma) severity error;
        end if;
        -- While pSYNC is high DO carries the status word, not the write data.
        if to_x01(psync) /= '0' then
          wrsetup_err_cnt <= wrsetup_err_cnt + 1;
          assert false report "IEEE 696 tDWR: pWR* fell while pSYNC is high (DO still carries the status word)" &
                              wr_kind(is_dma) severity error;
        end if;
        dwr := do_bus'last_event;
        if is_dma then
          if dwr < min_dwr_dma_ns then
            min_dwr_dma_ns <= dwr;
          end if;
        elsif dwr < min_dwr_ns then
          min_dwr_ns <= dwr;
        end if;
        if dwr < T_IEEE_TDWR then
          wrsetup_err_cnt <= wrsetup_err_cnt + 1;
          assert false report "IEEE 696 tDWR: DO stable only " & time'image(dwr) &
                              " before pWR* fell (< " & time'image(T_IEEE_TDWR) & ")" & wr_kind(is_dma)
            severity error;
        end if;
        if not is_dma and have_stval then
          cov_stwr <= cov_stwr + 1;
          stwr  := now - t_stval_fall;
          start := now - t_psync_fall;
          if stwr < min_stwr_ns then
            min_stwr_ns <= stwr;
          end if;
          if start < min_pwr_start_ns then
            min_pwr_start_ns <= start;
          end if;
          if start > max_pwr_start_ns then
            max_pwr_start_ns <= start;
          end if;
          if start < T_PWR_START_NOM - T_PWR_START_TOL or start > T_PWR_START_NOM + T_PWR_START_TOL then
            wrsetup_err_cnt <= wrsetup_err_cnt + 1;
            assert false report "IEEE 696 2.7.5.2: pWR* fell " & time'image(start) &
                                " after pSYNC fell (expected " & time'image(T_PWR_START_NOM) &
                                " with and without wait states)" severity error;
          end if;
          if stwr < T_IEEE_TSTWR then
            wrsetup_err_cnt <= wrsetup_err_cnt + 1;
            assert false report "IEEE 696 tSTWR: pSTVAL* low to pWR* low only " & time'image(stwr) &
                                " (< " & time'image(T_IEEE_TSTWR) & ")" severity error;
          end if;
        end if;
      end if;
    end loop;
  end process;

  -- 5. Dead time on the master's FPGA data port (main.vhdl data_sequencer),
  --    checked on the FPGA enables so it holds in every stage: the FPGA may
  --    drive f_d only T_TURN_MIN after the DI transceiver enable went off,
  --    and the DI transceiver may be enabled only T_TURN_MIN after the FPGA
  --    stopped driving f_d.
  turn_mon : process
    variable t_di_off  : time := 0 ns;
    variable t_doe_off : time := 0 ns;
    variable gap       : time;
  begin
    wait on m_d_oe, m_di_en;
    if m_di_en'event and m_di_en = '0' then
      t_di_off := now;
    end if;
    if m_d_oe'event and m_d_oe = '0' then
      t_doe_off := now;
    end if;
    if poc_released then
      gap := 9999 ns;
      if m_d_oe'event and m_d_oe = '1' then
        gap := now - t_di_off;
        cov_turn_d_oe <= cov_turn_d_oe + 1;
      elsif m_di_en'event and m_di_en = '1' then
        gap := now - t_doe_off;
        cov_turn_di_en <= cov_turn_di_en + 1;
      end if;
      if gap < min_turn_ns then
        min_turn_ns <= gap;
      end if;
      if gap < T_TURN_MIN then
        turn_err_cnt <= turn_err_cnt + 1;
        assert false report "Master F_D turn-around dead time " & time'image(gap) &
                            " < " & time'image(T_TURN_MIN) & " (main.vhdl data_sequencer)"
          severity error;
      end if;
    end if;
  end process;

  -----------------------------------------------------------------------------
  -- Main 7-scenario self-checking test sequence
  -----------------------------------------------------------------------------
  test_runner : process

    procedure check(cond : boolean; msg : string) is
    begin
      if cond then
        pass_cnt <= pass_cnt + 1;
      else
        fail_cnt <= fail_cnt + 1;
        assert false report msg severity error;
      end if;
      wait for 0 ns;
    end procedure;

    procedure end_scenario(label_s : string; fail_at_start : natural) is
      variable mon_now : natural;
    begin
      mon_now := cont_err_cnt + t1_err_cnt + di_err_cnt + mwrt_err_cnt + mwrt_io_err_cnt + turn_err_cnt + status_err_cnt + stval_err_cnt + aphi_err_cnt + wrhold_err_cnt + dbas_err_cnt + twr_err_cnt + wrsetup_err_cnt;
      if fail_cnt = fail_at_start then
        report "[PASS] " & label_s & " (mon_errs=" & integer'image(mon_now) & ")" severity note;
      else
        report "[FAIL] " & label_s & " (" & integer'image(fail_cnt - fail_at_start) &
               " scenario assertion(s) failed, mon_errs=" & integer'image(mon_now) & ")" severity note;
      end if;
    end procedure;

    -- Two cycles with no idle state in between (T3 straight into T1), as the core
    -- presents the second request before the first one ends.
    procedure run_b2b_pair(
      kind1  : s100_cycle_t;
      addr1  : std_logic_vector(15 downto 0);
      kind2  : s100_cycle_t;
      addr2  : std_logic_vector(15 downto 0);
      wdata2 : std_logic_vector(7 downto 0);
      rdata1 : out std_logic_vector(7 downto 0);
      rdata2 : out std_logic_vector(7 downto 0)
    ) is
    begin
      cosim_cmd.kind       <= kind1;
      cosim_cmd.m1         <= '0';
      cosim_cmd.stack      <= '0';
      cosim_cmd.addr       <= x"00" & addr1;
      cosim_cmd.wdata      <= x"00";
      cosim_cmd.b2b_second <= '1';
      cosim_cmd.kind2      <= kind2;
      cosim_cmd.m1_2       <= '0';
      cosim_cmd.stack2     <= '0';
      cosim_cmd.addr2      <= x"00" & addr2;
      cosim_cmd.wdata2     <= wdata2;
      cosim_cmd.req        <= '1';
      wait until cosim_rsp.ack = '1';
      rdata1 := cosim_rsp.rdata;
      rdata2 := cosim_rsp.rdata2;
      cosim_cmd.req        <= '0';
      cosim_cmd.b2b_second <= '0';
      wait until cosim_rsp.ack = '0';
      wait for 300 ns;
    end procedure;

    procedure run_bus_cycle(
      kind   : s100_cycle_t;
      m1     : std_logic;
      stack  : std_logic;
      addr   : std_logic_vector(15 downto 0);
      wdata  : std_logic_vector(7 downto 0);
      rdata  : out std_logic_vector(7 downto 0)
    ) is
    begin
      cosim_cmd.kind       <= kind;
      cosim_cmd.m1         <= m1;
      cosim_cmd.stack      <= stack;
      cosim_cmd.addr       <= x"00" & addr;
      cosim_cmd.wdata      <= wdata;
      cosim_cmd.b2b_second <= '0';
      cosim_cmd.b2b_loop   <= '0';
      cosim_cmd.req        <= '1';
      wait until cosim_rsp.ack = '1';
      rdata := cosim_rsp.rdata;
      cosim_cmd.req <= '0';
      wait until cosim_rsp.ack = '0';
      wait for 300 ns; -- ensure ST_IDLE and client settle cleanly
    end procedure;

    procedure run_inp_fe_unanswered is
      variable dummy : std_logic_vector(7 downto 0);
    begin
      di_unanswered_ok <= '1';
      wait for 0 ns;
      run_bus_cycle(CYC_IO_READ, '0', '0', x"00FE", x"00", dummy);
      di_unanswered_ok <= '0';
      wait for 0 ns;
    end procedure;

    procedure run_dma_via_io(
      is_write : boolean;
      addr     : std_logic_vector(15 downto 0);
      wdata    : std_logic_vector(7 downto 0);
      rdata    : out std_logic_vector(7 downto 0);
      wait_rdy : boolean := false;
      b2b_starve_test : boolean := false
    ) is
      variable dummy        : std_logic_vector(7 downto 0);
      variable status       : std_logic_vector(7 downto 0);
      variable ctrl         : std_logic_vector(7 downto 0);
      variable t_psync_fall : time;
      variable t_keep_end   : time;
    begin
      run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00F8", addr(7 downto 0), dummy);
      run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00F9", addr(15 downto 8), dummy);
      run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FA", wdata, dummy);

      if is_write then
        ctrl := x"03"; -- bit1=go, bit0=wr
      else
        ctrl := x"02"; -- bit1=go, bit0=rd
      end if;

      if b2b_starve_test then
        -- Launch OUT FBh then immediately keep master busy in back-to-back fetches
        cosim_cmd.kind       <= CYC_IO_WRITE;
        cosim_cmd.m1         <= '0';
        cosim_cmd.stack      <= '0';
        cosim_cmd.addr       <= x"0000FB";
        cosim_cmd.wdata      <= ctrl;
        cosim_cmd.b2b_second <= '0';
        cosim_cmd.req        <= '1';
        wait until cosim_rsp.ack = '1';
        cosim_cmd.b2b_loop <= '1';
        cosim_cmd.req      <= '0';
        wait until cosim_rsp.ack = '0';
        rdata := x"00";
        return;
      end if;

      -- Trigger OUT FBh without an extra 300 ns idle wait so HOLD*/XS I are observed live
      cosim_cmd.kind       <= CYC_IO_WRITE;
      cosim_cmd.m1         <= '0';
      cosim_cmd.stack      <= '0';
      cosim_cmd.addr       <= x"0000FB";
      cosim_cmd.wdata      <= ctrl;
      cosim_cmd.b2b_second <= '0';
      cosim_cmd.b2b_loop   <= '0';
      cosim_cmd.req        <= '1';
      wait until cosim_rsp.ack = '1';
      cosim_cmd.req        <= '0';
      wait until cosim_rsp.ack = '0';

      -- Observe HOLD* -> pHLDA handshake (check current level first!)
      if to_x01(hold_n) /= '0' then
        wait until to_x01(hold_n) = '0' for 5 us;
      end if;
      check(to_x01(hold_n) = '0', "DMA: HOLD* not asserted by client after OUT FBh");

      if to_x01(phlda) /= '1' then
        wait until to_x01(phlda) = '1' for 5 us;
      end if;
      check(to_x01(phlda) = '1', "DMA: pHLDA not granted by master");

      -- Watch from the pHLDA rise. A later sample misses a release that
      -- ends in the first 30 ns. A later level check is not enough:
      -- the client pulls sM1, sHLTA, sINTA, and sSTACK low after the
      -- disable lines fall, and the backplane pulls a released line high.
      t_keep_end := now + 5 us;
      while to_x01(phlda) = '1' and to_x01(adsb_n) /= '0'
            and to_x01(sdsb_n) /= '0' and to_x01(cdsb_n) /= '0'
            and now < t_keep_end loop
        check(master_holds_bus(m_bus_drv)
              and master_fpga_holds_pulled(m_f_phi, m_f_clock, m_f_pwait, m_f_pinte, m_f_sstack),
              "DMA: master released an address bit, a status line, pSYNC, pSTVAL*, pDBIN, pWR*, or a state line, or the FPGA released PHI, CLOCK, PWAIT, PINTE, or sSTACK, after pHLDA and before a disable line fell");
        wait on m_bus_drv, adsb_n, sdsb_n, cdsb_n, phlda,
                m_f_phi, m_f_clock, m_f_pwait, m_f_pinte, m_f_sstack for 2 us;
        exit when to_x01(adsb_n) = '0' or to_x01(sdsb_n) = '0'
               or to_x01(cdsb_n) = '0' or to_x01(phlda) = '0';
      end loop;

      -- Verify XS I disables & U10 status pulls once DMA T1 (pSYNC='1') begins
      if not (to_x01(adsb_n) = '0' and to_x01(cdsb_n) = '0') then
        wait until to_x01(adsb_n) = '0' and to_x01(cdsb_n) = '0' for 5 us;
      end if;
      if to_x01(psync) /= '1' then
        wait until rising_edge(psync) for 5 us;
      end if;
      check(to_x01(psync) = '1', "DMA T1: pSYNC did not rise");
      check(to_x01(adsb_n) = '0' and to_x01(sdsb_n) = '0' and
            to_x01(dodsb_n) = '0' and to_x01(cdsb_n) = '0',
            "DMA XS I: disable lines ADSB*/SDSB*/DODSB*/CDSB* not all low");
      check(to_x01(sm1) = '0' and to_x01(shlta) = '0' and
            to_x01(sinta) = '0' and to_x01(sstack) = '0',
            "DMA U10: sM1/sHLTA/sINTA/sSTACK not pulled low during DMA");

      if wait_rdy then
        wait until falling_edge(psync) for 5 us;
        t_psync_fall := now;
        tb_rdy_pull <= '1';
        wait for 1100 ns; -- ~2 PHI cycles of RDY=0 during DMA T2/TW
        tb_rdy_pull <= '0';
        wait until to_x01(pwr_n) = '0' for 5 us;
        check(to_x01(pwr_n) = '0' and (now - t_psync_fall) >= 1400 ns,
              "DMA RDY-wait: pWR* did not delay for TW wait states (elapsed=" &
              time'image(now - t_psync_fall) & ")");
      end if;

      -- Wait for XS II completion (pHLDA back low & ADSB* released)
      if not (to_x01(phlda) = '0' and to_x01(adsb_n) = '1') then
        wait until to_x01(phlda) = '0' and to_x01(adsb_n) = '1' for 30 us;
      end if;
      check(to_x01(phlda) = '0' and to_x01(adsb_n) = '1',
            "DMA XS II: bus handover back to master timed out");

      wait for 600 ns;
      run_bus_cycle(CYC_IO_READ, '0', '0', x"00FB", x"00", status);
      check(status(1) = '1' and status(0) = '0',
            "DMA status port FBh unexpected: " & to_hstring(status));

      run_bus_cycle(CYC_IO_READ, '0', '0', x"00FA", x"00", rdata);
    end procedure;

    variable rd    : std_logic_vector(7 downto 0);
    variable rd2   : std_logic_vector(7 downto 0);
    variable t_s   : time;
    variable t_left : time;
    variable t_t2, t_wr : time;
    variable cyc_at_grant : natural;
    variable hold_granted_in_b2b : boolean;
    variable sc_fail : natural;
    variable mon_total : natural;
    variable cov_fail  : natural := 0;

    procedure cov_check(name : string; count : natural; minimum : natural) is
    begin
      if count < minimum then
        cov_fail := cov_fail + 1;
        report "COVERAGE FAIL: monitor '" & name & "' made " & integer'image(count) &
               " measurements, minimum is " & integer'image(minimum) severity error;
      end if;
    end procedure;

  begin
    report "=== Starting IMSAI S-100 Co-Simulation [SIM_STAGE=" & SIM_STAGE & "] ===" severity note;

    ---------------------------------------------------------------------------
    -- SCENARIO 1: Power-On Clear (POC*), RESET*, and SLAVE_CLR*
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    wait for 100 ns;
    check(to_x01(poc_n) = '0', "S1: POC* must be asserted low after startup");
    check(cosim_rsp.reset = '1', "S1: master reset must be active during POC*");
    check(to_x01(psync) = '0' and to_x01(pdbin) = '0' and to_x01(pwr_n) = '1',
          "S1: control strobes not idle during POC*");

    wait until to_x01(poc_n) = '1' and cosim_rsp.reset = '0' for 20 us;
    check(to_x01(poc_n) = '1' and cosim_rsp.reset = '0',
          "S1: POC* did not release after POC_CLKS");
    wait for 200 ns;
    poc_released <= true;

    -- Write 5Ah to 0410h, enable block-1 protection, verify protection blocks write & asserts INT*
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0410", x"5A", rd);
    run_bus_cycle(CYC_IO_WRITE,  '0', '0', x"00FE", x"06", rd); -- blk 1 (0400h..07FFh) protect (cmd=10)
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0410", x"33", rd);
    check(to_x01(int_n) = '0', "S1: write-protect violation did not assert INT*");
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"0410", x"00", rd);
    check(rd = x"5A", "S1: protected block was overwritten before reset! got=" & to_hstring(rd));

    -- Assert RESET* low: clears protection & INT* while preserving RAM contents
    tb_reset_pull <= '1';
    wait for 1 us;
    check(cosim_rsp.reset = '1' and to_x01(poc_n) = '0', "S1: RESET* did not assert master reset / POC*");
    tb_reset_pull <= '0';
    wait until cosim_rsp.reset = '0' and to_x01(poc_n) = '1' for 20 us;
    wait for 200 ns;
    check(to_x01(int_n) = '1', "S1: INT* not cleared by RESET*");
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0410", x"00", rd);
    check(rd = x"5A", "S1: RAM content 0410h not preserved across RESET*! got=" & to_hstring(rd));
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0410", x"5B", rd);
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"0410", x"00", rd);
    check(rd = x"5B", "S1: RESET* did not clear write protection, got=" & to_hstring(rd));

    -- Protect again then test SLAVE_CLR* pulse
    run_bus_cycle(CYC_IO_WRITE,  '0', '0', x"00FE", x"06", rd);
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0410", x"44", rd);
    check(to_x01(int_n) = '0', "S1: write-protect violation 2 did not assert INT*");
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"0410", x"00", rd);
    check(rd = x"5B", "S1: protected block was overwritten before SLAVE_CLR*! got=" & to_hstring(rd));
    tb_slave_clr_pull <= '1';
    wait for 200 ns;
    tb_slave_clr_pull <= '0';
    wait for 200 ns;
    check(to_x01(int_n) = '1', "S1: INT* not cleared by SLAVE_CLR*");
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0410", x"00", rd);
    check(rd = x"5B", "S1: RAM content 0410h not preserved across SLAVE_CLR*");
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0410", x"5C", rd);
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"0410", x"00", rd);
    check(rd = x"5C", "S1: SLAVE_CLR* did not clear write protection, got=" & to_hstring(rd));
    run_inp_fe_unanswered;
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"03", rd); -- select bank 0
    run_bus_cycle(CYC_IO_READ,  '0', '0', x"00FE", x"00", rd);
    check(rd = x"0F", "S1: INP FEh expected 0Fh after protection clear, got " & to_hstring(rd));
    run_inp_fe_unanswered;
    end_scenario("Scenario 1: POC*, RESET*, SLAVE_CLR*, RAM retention & protection reset", sc_fail);

    if not CLIENT_DMA then
      -- Default client image: slave cycles work, and a DMA port write must not take the bus.
      run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0010", x"3C", rd);
      run_bus_cycle(CYC_MEM_READ, '0', '0', x"0010", x"00", rd);
      check(rd = x"3C", "DMA_OFF: slave RAM read expected 3Ch, got " & to_hstring(rd));
      run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00F8", x"34", rd);
      run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00F9", x"12", rd);
      run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FA", x"D7", rd);
      run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FB", x"03", rd);
      wait for 5 us;
      check(to_x01(hold_n) = '1', "DMA_OFF: client asserted HOLD* with DMA_CTRL_EN false");
      check(to_x01(phlda) = '0', "DMA_OFF: master raised pHLDA with DMA_CTRL_EN false");
      check(client_off(c_bus_drv),
            "DMA_OFF: client drove the bus with DMA_CTRL_EN false");
      check(to_x01(hold_n) = '1' and to_x01(adsb_n) /= '0' and to_x01(sdsb_n) /= '0'
            and to_x01(dodsb_n) /= '0' and to_x01(cdsb_n) /= '0',
            "DMA_OFF: client pulled HOLD* or a disable line with DMA_CTRL_EN false");
      run_bus_cycle(CYC_MEM_READ, '0', '0', x"0010", x"00", rd);
      check(rd = x"3C", "DMA_OFF: master lost the bus after the ignored DMA request");
      if fail_cnt = 0 and cont_err_cnt = 0 then
        report "COSIM RESULT [" & SIM_STAGE & "]: PASS" severity note;
      else
        report "COSIM RESULT [" & SIM_STAGE & "]: FAIL" severity error;
      end if;
      sim_done <= true;
      wait for 20 ns;
      finish;
    end if;

    ---------------------------------------------------------------------------
    -- SCENARIO 2: Memory Write/Read, Status Words (A2/82/00/Stack), Port FEh
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0010", x"3C", rd);
    check(last_t1_status = x"00" and last_t1_sstack = '0',
          "S2: MEM_WRITE T1 status expected 00h, got " & to_hstring(last_t1_status));

    run_bus_cycle(CYC_MEM_WRITE, '0', '1', x"FFFE", x"E7", rd);
    check(last_t1_status = x"04" and last_t1_sstack = '1',
          "S2: STACK_WRITE T1 status expected 04h + sSTACK=1, got " & to_hstring(last_t1_status));

    run_bus_cycle(CYC_MEM_READ, '1', '0', x"0010", x"00", rd);
    check(last_t1_status = x"A2" and rd = x"3C",
          "S2: M1 FETCH expected status A2h & data 3Ch, got status=" &
          to_hstring(last_t1_status) & " data=" & to_hstring(rd));

    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0010", x"00", rd);
    check(last_t1_status = x"82" and rd = x"3C",
          "S2: MEM_READ expected status 82h & data 3Ch, got status=" &
          to_hstring(last_t1_status) & " data=" & to_hstring(rd));

    run_bus_cycle(CYC_MEM_READ, '0', '1', x"FFFE", x"00", rd);
    check(last_t1_status = x"86" and last_t1_sstack = '1' and rd = x"E7",
          "S2: STACK_READ expected status 86h & data E7h, got status=" &
          to_hstring(last_t1_status) & " data=" & to_hstring(rd));

    -- Also test 64 KiB boundary (0000h, 7FFFh, 8000h, FFFFh)
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"FFFF", x"91", rd);
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"8000", x"2B", rd);
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"FFFF", x"00", rd);
    check(rd = x"91", "S2: 64 KiB top address FFFFh readback failed");
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"8000", x"00", rd);
    check(rd = x"2B", "S2: 32 KiB boundary 8000h readback failed");

    -- Port FEh bank select + INP FEh status readback + unprotect
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0410", x"B4", rd);
    run_inp_fe_unanswered;
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"03", rd); -- select bank 0 (blocks 0..3)
    run_bus_cycle(CYC_IO_READ,  '0', '0', x"00FE", x"00", rd);
    check(rd = x"0F", "S2: INP FEh expected 0Fh (all 4 unprotected), got " & to_hstring(rd));
    run_inp_fe_unanswered;
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"06", rd); -- protect blk 1
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0410", x"33", rd);
    check(to_x01(int_n) = '0', "S2: write-protect violation did not assert INT*");
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"0410", x"00", rd);
    check(rd = x"B4", "S2: protected block 0410h was overwritten, got " & to_hstring(rd));
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"03", rd); -- select bank 0
    run_bus_cycle(CYC_IO_READ,  '0', '0', x"00FE", x"00", rd);
    check(rd = x"0D", "S2: INP FEh expected 0Dh (blk 1 protected), got " & to_hstring(rd));
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"05", rd); -- unprotect blk 1 (0001_01)
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"03", rd); -- select bank 0
    run_bus_cycle(CYC_IO_READ,  '0', '0', x"00FE", x"00", rd);
    check(rd = x"0F", "S2: INP FEh expected 0Fh after unprotect, got " & to_hstring(rd));
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0410", x"C5", rd);
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"0410", x"00", rd);
    check(rd = x"C5", "S2: write after unprotect of 0410h failed, got " & to_hstring(rd));
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"00", rd); -- clear wp_int
    wait for 200 ns;
    check(to_x01(int_n) = '1', "S2: INT* not cleared by OUT FEh function 00");

    -- Bank 15 / block 63: FFFFh is A15..A10 = 63. Protect FEh, select F3h, status F7h.
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"FFFF", x"A1", rd);
    run_bus_cycle(CYC_IO_WRITE,  '0', '0', x"00FE", x"FE", rd); -- protect blk 63
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"FFFF", x"00", rd);
    check(to_x01(int_n) = '0', "S2: block 63 write-protect violation did not assert INT*");
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"FFFF", x"00", rd);
    check(rd = x"A1", "S2: protected block 63 was overwritten, got " & to_hstring(rd));
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"F3", rd); -- select bank 15
    run_bus_cycle(CYC_IO_READ,  '0', '0', x"00FE", x"00", rd);
    check(rd = x"F7", "S2: INP FEh expected F7h (bank 15, block 63 protected), got " & to_hstring(rd));
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"FD", rd); -- unprotect blk 63
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"FFFF", x"B2", rd);
    run_bus_cycle(CYC_MEM_READ,  '0', '0', x"FFFF", x"00", rd);
    check(rd = x"B2", "S2: write after unprotect of block 63 failed, got " & to_hstring(rd));
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"00", rd);
    wait for 200 ns;
    check(to_x01(int_n) = '1', "S2: INT* not cleared after block 63 checks");

    -- Back-to-back write-then-read probe for Stage c MWRT hold inspection
    b2b_probe_active <= true;
    cosim_cmd.kind       <= CYC_MEM_WRITE;
    cosim_cmd.m1         <= '0';
    cosim_cmd.stack      <= '0';
    cosim_cmd.addr       <= x"000012";
    cosim_cmd.wdata      <= x"66";
    cosim_cmd.b2b_second <= '1';
    cosim_cmd.kind2      <= CYC_MEM_READ;
    cosim_cmd.m1_2       <= '0';
    cosim_cmd.stack2     <= '0';
    cosim_cmd.addr2      <= x"000010";
    cosim_cmd.wdata2     <= x"00";
    cosim_cmd.req        <= '1';
    wait until cosim_rsp.ack = '1';
    rd2 := cosim_rsp.rdata2;
    cosim_cmd.req        <= '0';
    cosim_cmd.b2b_second <= '0';
    wait until cosim_rsp.ack = '0';
    wait for 300 ns;
    b2b_probe_active <= false;
    check(b2b_probe_seen, "S2: back-to-back write probe was not seen by mwrt_timing_mon");
    check(rd2 = x"3C", "S2: back-to-back write->read readback 0010h failed");
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0012", x"00", rd);
    check(rd = x"66", "S2: back-to-back write at 0012h failed");

    -- Back-to-back read pairs: pDBIN falls at the end of T3 and the next cycle starts at
    -- once with a new address (read -> read, read -> write); tDBAS is checked by rd_hold_mon.
    run_b2b_pair(CYC_MEM_READ, x"0010", CYC_MEM_READ, x"0012", x"00", rd, rd2);
    check(rd = x"3C" and rd2 = x"66", "S2: back-to-back read->read 0010h/0012h failed, got " &
          to_hstring(rd) & "/" & to_hstring(rd2));
    run_b2b_pair(CYC_MEM_READ, x"0010", CYC_MEM_WRITE, x"0014", x"5A", rd, rd2);
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0014", x"00", rd2);
    check(rd = x"3C" and rd2 = x"5A", "S2: back-to-back read->write 0014h failed, got " &
          to_hstring(rd) & "/" & to_hstring(rd2));
    end_scenario("Scenario 2: Memory R/W, status words A2h/82h/00h/04h/86h, Port FEh", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 3: I/O Read/Write (10h / 42h) and MWRT-only write immunity
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"00F0", x"A5", rd);
    run_bus_cycle(CYC_IO_WRITE,  '0', '0', x"00F0", x"5A", rd);
    check(last_t1_status = x"10",
          "S3: OUT F0h status expected 10h, got " & to_hstring(last_t1_status));

    run_bus_cycle(CYC_IO_READ, '0', '0', x"00F0", x"00", rd);
    check(last_t1_status = x"42" and rd = x"5A",
          "S3: INP F0h expected status 42h & data 5Ah, got status=" &
          to_hstring(last_t1_status) & " data=" & to_hstring(rd));

    -- Critical rev 2 check: RAM at 00F0h MUST NOT have been overwritten by OUT F0h!
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"00F0", x"00", rd);
    check(rd = x"A5",
          "S3: RAM at 00F0h corrupted by OUT F0h! Rev 2 must write on MWRT, not pWR*");
    end_scenario("Scenario 3: I/O R/W (10h/42h) & MWRT-only RAM write immunity", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 4: Wait States with RDY and XRDY
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    -- 4a: RDY low during MEM_WRITE for 3 PHI cycles
    cosim_cmd.kind <= CYC_MEM_WRITE; cosim_cmd.m1 <= '0'; cosim_cmd.stack <= '0';
    cosim_cmd.addr <= x"000120"; cosim_cmd.wdata <= x"99"; cosim_cmd.req <= '1';
    wait until rising_edge(psync);
    wait until falling_edge(psync);
    tb_rdy_pull <= '1';
    wait until to_x01(pwait) = '1' for 2 us;
    check(to_x01(pwait) = '1', "S4: PWAIT did not assert when RDY=0 during write");
    check(to_x01(pwr_n) = '0', "S4: pWR* must already be low at the start of the first TW wait state");
    wait for 1200 ns;
    check(to_x01(pwr_n) = '0' and to_x01(pwait) = '1', "S4: pWR* must stay low through all TW wait states");
    tb_rdy_pull <= '0';
    wait until cosim_rsp.ack = '1';
    cosim_cmd.req <= '0';
    wait until cosim_rsp.ack = '0';
    wait for 300 ns;

    -- 4b: RDY low during MEM_READ for 3 PHI cycles
    cosim_cmd.kind <= CYC_MEM_READ; cosim_cmd.m1 <= '0'; cosim_cmd.stack <= '0';
    cosim_cmd.addr <= x"000120"; cosim_cmd.req <= '1';
    wait until rising_edge(psync);
    wait until falling_edge(psync);
    tb_rdy_pull <= '1';
    wait until to_x01(pwait) = '1' for 2 us;
    check(to_x01(pwait) = '1' and to_x01(pdbin) = '1',
          "S4: PWAIT/pDBIN expected high during read TW wait states");
    wait for 1200 ns;
    tb_rdy_pull <= '0';
    wait until cosim_rsp.ack = '1';
    rd := cosim_rsp.rdata;
    cosim_cmd.req <= '0';
    wait until cosim_rsp.ack = '0';
    wait for 300 ns;
    check(rd = x"99", "S4: wait-state readback expected 99h, got " & to_hstring(rd));

    -- 4c: XRDY low during M1 fetch for 2 PHI cycles
    cosim_cmd.kind <= CYC_MEM_READ; cosim_cmd.m1 <= '1'; cosim_cmd.stack <= '0';
    cosim_cmd.addr <= x"000120"; cosim_cmd.req <= '1';
    wait until rising_edge(psync);
    wait until falling_edge(psync);
    tb_xrdy_pull <= '1';
    wait until to_x01(pwait) = '1' for 2 us;
    check(to_x01(pwait) = '1', "S4: PWAIT did not assert when XRDY=0");
    wait for 800 ns;
    tb_xrdy_pull <= '0';
    wait until cosim_rsp.ack = '1';
    rd := cosim_rsp.rdata;
    cosim_cmd.req <= '0';
    wait until cosim_rsp.ack = '0';
    wait for 300 ns;
    check(rd = x"99", "S4: XRDY wait-state M1 fetch expected 99h, got " & to_hstring(rd));

    -- 4d: memory write with exactly one wait state (IEEE 696 2.7.5.2, printed
    -- page 26: the write strobe is held true during inserted wait states).
    -- RDY is low from the start of T2 and high again in the first half of TW.
    -- pWR* must fall at the falling PHI edge of T2 (250 ns after pSYNC fell, as
    -- in a write without wait state), already be low at the first wait-state
    -- clock edge (PWAIT rising), stay low through the wait state, fall and rise
    -- once, rise 1380 ns after pSYNC fell (120 ns before address and data
    -- change) and be 1130 ns wide. The monitors (tWR, tDWR, tWRASD, one falling
    -- edge per cycle, strobe start, strobe held while PWAIT is high) check the
    -- same cycle.
    cosim_cmd.kind <= CYC_MEM_WRITE; cosim_cmd.m1 <= '0'; cosim_cmd.stack <= '0';
    cosim_cmd.addr <= x"000124"; cosim_cmd.wdata <= x"5A"; cosim_cmd.req <= '1';
    wait until rising_edge(psync);
    wait until falling_edge(psync);
    t_t2 := now;
    tb_rdy_pull <= '1';
    wait until falling_edge(pwr_n) for 500 ns;
    t_wr := now;
    check(to_x01(pwr_n) = '0' and to_x01(pwait) = '0',
          "S4d: pWR* did not fall in T2 of a write with RDY=0 (or PWAIT already high)");
    check(t_wr - t_t2 >= 210 ns and t_wr - t_t2 <= 290 ns,
          "S4d: pWR* fell " & time'image(t_wr - t_t2) & " after the start of T2 (expected 250 ns +- pad delays)");
    wait until rising_edge(pwait) for 500 ns;
    check(to_x01(pwait) = '1' and to_x01(pwr_n) = '0',
          "S4d: expected PWAIT high and pWR* already low at the first wait-state clock edge");
    wait for 100 ns;
    check(to_x01(pwr_n) = '0', "S4d: pWR* not low in the middle of the wait state");
    tb_rdy_pull <= '0';
    wait for 300 ns;
    check(to_x01(pwr_n) = '0', "S4d: pWR* released at the end of the wait state");
    wait until rising_edge(pwr_n) for 1 us;
    check(to_x01(pwr_n) = '1' and now - t_wr >= T_IEEE_TWR,
          "S4d: pWR* width in the wait-state write only " & time'image(now - t_wr));
    check(now - t_wr >= 1090 ns and now - t_wr <= 1170 ns,
          "S4d: pWR* " & time'image(now - t_wr) & " wide (expected 1130 ns = rise at 1380 ns minus fall at 250 ns)");
    check(now - t_t2 >= 1360 ns and now - t_t2 <= 1430 ns,
          "S4d: pWR* rose " & time'image(now - t_t2) & " after pSYNC fell (expected 1380 ns)");
    report "S4d one-wait-state write: pWR* fell " & time'image(t_wr - t_t2) & " after T2 start, " &
           time'image(now - t_wr) & " wide, rose " & time'image(now - t_t2) & " after T2 start";
    if cosim_rsp.ack /= '1' then
      wait until cosim_rsp.ack = '1';
    end if;
    cosim_cmd.req <= '0';
    wait until cosim_rsp.ack = '0';
    wait for 300 ns;
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0124", x"00", rd);
    check(rd = x"5A", "S4d: one-wait-state write not stored, read back " & to_hstring(rd));
    end_scenario("Scenario 4: RDY & XRDY wait states (TW / PWAIT)", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 5: Interrupt Acknowledge (sINTA, 23h)
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"0038", x"11", rd);
    ext_irq_arm <= '1';
    wait until cosim_rsp.int_req = '1' and to_x01(int_n) = '0' for 2 us;
    check(cosim_rsp.int_req = '1' and to_x01(int_n) = '0', "S5: INT* not observed by master");
    ext_irq_arm <= '0';

    run_bus_cycle(CYC_INT_ACK, '1', '0', x"0038", x"00", rd);
    check(last_t1_status = x"23" and rd = x"FF",
          "S5: INTA expected status 23h & vector FFh (not RAM 11h), got status=" &
          to_hstring(last_t1_status) & " data=" & to_hstring(rd));
    check(to_x01(int_n) = '1', "S5: INT* did not clear after sINTA");
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0038", x"00", rd);
    check(rd = x"11", "S5: RAM at 0038h altered during sINTA");
    end_scenario("Scenario 5: Interrupt acknowledge (23h / sINTA, RAM tri-stated)", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 6a: HOLD* during back-to-back cycles (ST_T3 -> ST_T1)
    --   Regression for s100_master.vhdl: the master used to start the next
    --   T1 straight from T3 without looking at HOLD*, so a busy core starved
    --   DMA forever. pHLDA must now rise at the end of the running cycle, at
    --   the latest T_HOLD_ACK_MAX after HOLD* fell, while the core keeps a
    --   request pending all the time.
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    run_dma_via_io(true, x"1234", x"D7", rd, false, true);
    if to_x01(hold_n) /= '0' then
      wait until to_x01(hold_n) = '0' for 5 us;
    end if;
    check(to_x01(hold_n) = '0', "S6a: client did not assert HOLD*");
    t_s := now - hold_n'last_event;   -- time at which HOLD* fell
    t_left := t_s + T_HOLD_ACK_MAX - now;
    if to_x01(phlda) /= '1' and t_left > 0 ns then
      wait until to_x01(phlda) = '1' for t_left;
    end if;
    hold_granted_in_b2b := to_x01(phlda) = '1';
    cyc_at_grant := cosim_rsp.cyc_count;
    check(hold_granted_in_b2b,
          "S6a: pHLDA not granted within " & time'image(T_HOLD_ACK_MAX) & " after HOLD* " &
          "while the core requests back-to-back cycles (s100_master.vhdl ST_T3 ignores HOLD*?)");

    -- Without the fix the grant only comes once the core stops requesting
    if to_x01(phlda) /= '1' then
      cosim_cmd.b2b_loop <= '0';
      wait until to_x01(phlda) = '1' for 5 us;
    end if;
    check(to_x01(phlda) = '1', "S6a recovery: pHLDA still not granted");
    if not (to_x01(phlda) = '0' and to_x01(adsb_n) = '1') then
      wait until to_x01(phlda) = '0' and to_x01(adsb_n) = '1' for 30 us;
    end if;
    check(to_x01(phlda) = '0' and to_x01(adsb_n) = '1', "S6a recovery: DMA did not complete");
    -- the pending back-to-back request must resume after XS II
    wait for 3 us;
    check(not hold_granted_in_b2b or cosim_rsp.cyc_count > cyc_at_grant,
          "S6a: back-to-back cycles did not resume after the DMA hand-back");
    -- Reset while the client owns the next DMA cycle.
    run_dma_via_io(false, x"1234", x"00", rd, false, true);
    if to_x01(hold_n) /= '0' then
      wait until to_x01(hold_n) = '0' for 5 us;
    end if;
    if to_x01(phlda) /= '1' then
      wait until to_x01(phlda) = '1' for 5 us;
    end if;
    tb_reset_pull <= '1';
    wait for 500 ns;
    check(client_off(c_bus_drv),
          "S6a: client still drove the bus during RESET* while it owned the DMA cycle");
    check(to_x01(hold_n) /= '0',
          "S6a: HOLD* stayed low during RESET* while the client owned the DMA cycle");
    tb_reset_pull <= '0';
    wait until cosim_rsp.reset = '0' for 20 us;
    wait for 1 us;
    check(to_x01(hold_n) = '1', "S6a: HOLD* stayed low after RESET* during DMA");
    check(to_x01(phlda) = '0', "S6a: pHLDA stayed high after RESET* during DMA");
    check(client_dma_off(c_bus_drv),
          "S6a: client still drove the bus after RESET* during DMA");
    check(to_x01(adsb_n) /= '0' and to_x01(cdsb_n) /= '0',
          "S6a: a disable line stayed low after RESET* during DMA");
    cosim_cmd.b2b_loop <= '0';
    wait for 2 us;
    wait for 600 ns;
    run_bus_cycle(CYC_IO_READ, '0', '0', x"00FB", x"00", rd);
    check(rd = x"00", "S6a: RESET* during DMA did not clear the DMA status, got " & to_hstring(rd));
    run_dma_via_io(false, x"1234", x"00", rd, false, false);
    check(rd = x"D7", "S6a: DMA read after RESET* expected D7h, got " & to_hstring(rd));
    end_scenario("Scenario 6a: HOLD* handover during back-to-back cycles (ST_T3->ST_T1)", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 6b: Idle-Gap DMA Handover (XS I -> DMA R/W + Wait -> XS II)
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    -- Read back the DMA-written byte D7h at 1234h via DMA read
    run_dma_via_io(false, x"1234", x"00", rd, false, false);
    check(rd = x"D7", "S6b: DMA readback of 1234h expected D7h, got " & to_hstring(rd));

    -- DMA write with RDY=0 wait states, then DMA readback
    run_dma_via_io(true,  x"1235", x"6E", rd, true,  false);
    run_dma_via_io(false, x"1235", x"00", rd, false, false);
    check(rd = x"6E", "S6b: DMA RDY-wait write/readback of 1235h expected 6Eh, got " & to_hstring(rd));

    -- Verify master still cleanly reads client RAM after DMA handover
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0010", x"00", rd);
    check(rd = x"3C", "S6b: client RAM read after DMA XS II handover failed");
    end_scenario("Scenario 6b: Idle-gap DMA handover (XS I -> DMA R/W + RDY wait -> XS II)", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 7: PHANTOM* Memory Overlay (pin 67)
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"2000", x"77", rd);
    ext_phantom_en <= '1';
    wait for 50 ns;
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"2000", x"00", rd);
    check(rd = x"C3", "S7: PHANTOM* overlay read expected C3h, got " & to_hstring(rd));

    -- Attempt write while PHANTOM* active: client RAM must ignore write
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"2000", x"88", rd);
    ext_phantom_en <= '0';
    wait for 50 ns;
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"2000", x"00", rd);
    check(rd = x"77", "S7: Client RAM was overwritten while PHANTOM* was active! got=" & to_hstring(rd));

    -- 2000h is block 8. A protected write while PHANTOM* is low must not set INT*.
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"00", rd); -- clear any earlier INT*
    wait for 200 ns;
    check(to_x01(int_n) = '1', "S7: INT* not idle before protected PHANTOM* write");
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"22", rd); -- protect blk 8 (2000h..23FFh)
    ext_phantom_en <= '1';
    wait for 50 ns;
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"2000", x"88", rd);
    check(to_x01(int_n) = '1', "S7: PHANTOM* write into a protected block asserted INT*");
    ext_phantom_en <= '0';
    wait for 50 ns;
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"2000", x"00", rd);
    check(rd = x"77", "S7: protected PHANTOM* write changed 2000h, got " & to_hstring(rd));
    run_bus_cycle(CYC_MEM_WRITE, '0', '0', x"2000", x"88", rd);
    check(to_x01(int_n) = '0', "S7: protected write after PHANTOM* release did not assert INT*");
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"2000", x"00", rd);
    check(rd = x"77", "S7: protected write after PHANTOM* release changed 2000h, got " & to_hstring(rd));
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"21", rd); -- unprotect blk 8
    run_bus_cycle(CYC_IO_WRITE, '0', '0', x"00FE", x"00", rd);
    wait for 200 ns;
    check(to_x01(int_n) = '1', "S7: INT* not cleared after protected PHANTOM* checks");
    end_scenario("Scenario 7: PHANTOM* overlay read & write suppression", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 8: HALT plus HOLD. The master grants the bus while halted and
    -- returns to HALT afterwards. The bench pulls HOLD* because a halted
    -- master cannot run the OUT that starts a client DMA cycle. The client
    -- stays on the bus and must not drive the control lines for this grant.
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    cosim_cmd.halt_req <= '1';
    if to_x01(shlta) /= '1' then
      wait until to_x01(shlta) = '1' for 10 us;
    end if;
    check(to_x01(shlta) = '1', "S8: master did not halt");
    wait for 1 us;
    check(to_x01(pwait) = '1', "S8: PWAIT was not high while halted");
    tb_hold_pull <= '1';
    if to_x01(phlda) /= '1' then
      wait until to_x01(phlda) = '1' for 5 us;
    end if;
    check(to_x01(phlda) = '1', "S8: master did not grant HOLD* while halted");
    bench_hold_grant <= true;
    wait for 1 us;
    check(client_off(c_bus_drv), "S8: client drove the bus for a HOLD* it did not request");
    check(master_holds_bus(m_bus_drv),
          "S8: master released an address bit, a status line, pSYNC, pSTVAL*, pDBIN, pWR*, or a state line during a HOLD* the client did not request");
    check(to_x01(adsb_n) /= '0' and to_x01(sdsb_n) /= '0' and to_x01(dodsb_n) /= '0'
          and to_x01(cdsb_n) /= '0',
          "S8: client pulled a disable line for a HOLD* it did not request");
    tb_reset_pull <= '1';
    wait for 500 ns;
    check(client_off(c_bus_drv), "S8: client drove the bus during RESET* while HOLD* was granted");
    check(master_holds_bus(m_bus_drv),
          "S8: master released an address bit, a status line, pSYNC, pSTVAL*, pDBIN, pWR*, or a state line during RESET* while HOLD* was granted");
    check(to_x01(adsb_n) /= '0' and to_x01(sdsb_n) /= '0' and to_x01(dodsb_n) /= '0'
          and to_x01(cdsb_n) /= '0',
          "S8: client pulled a disable line during RESET* while HOLD* was granted");
    tb_reset_pull <= '0';
    wait until cosim_rsp.reset = '0' for 20 us;
    wait for 200 ns;
    tb_hold_pull <= '0';
    if to_x01(phlda) /= '0' then
      wait until to_x01(phlda) = '0' for 5 us;
    end if;
    bench_hold_grant <= false;
    check(to_x01(phlda) = '0', "S8: pHLDA did not fall after HOLD* was released");
    wait for 1 us;
    check(to_x01(shlta) = '1' and to_x01(pwait) = '1',
          "S8: master did not stay halted after the hold");
    cosim_cmd.halt_req <= '0';
    wait for 2 us;
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0010", x"00", rd);
    check(rd = x"3C", "S8: master did not resume after HALT and HOLD");
    run_dma_via_io(false, x"1234", x"00", rd, false, false);
    check(rd = x"D7", "S8: DMA read after HALT expected D7h, got " & to_hstring(rd));
    end_scenario("Scenario 8: HOLD while the master is halted", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 9: HOLD while XRDY is low. Grant waits until the wait state ends.
    -- The client stays on the bus. HOLD* is pulled by the bench because the
    -- client can start HOLD* only after an OUT cycle, and that cycle cannot
    -- finish while XRDY is already low.
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    tb_xrdy_pull <= '1';
    cosim_cmd.kind       <= CYC_MEM_READ;
    cosim_cmd.m1         <= '0';
    cosim_cmd.stack      <= '0';
    cosim_cmd.addr       <= x"000010";
    cosim_cmd.wdata      <= x"00";
    cosim_cmd.req        <= '1';
    if to_x01(pwait) /= '1' then
      wait until to_x01(pwait) = '1' for 5 us;
    end if;
    check(to_x01(pwait) = '1', "S9: master did not enter the XRDY wait");
    tb_hold_pull <= '1';
    wait for 2 us;
    check(to_x01(phlda) = '0', "S9: pHLDA rose while XRDY was low");
    tb_xrdy_pull <= '0';
    if to_x01(phlda) /= '1' then
      wait until to_x01(phlda) = '1' for 10 us;
    end if;
    check(to_x01(phlda) = '1', "S9: pHLDA did not rise after XRDY was released");
    bench_hold_grant <= true;
    wait for 500 ns;
    check(client_off(c_bus_drv), "S9: client drove the bus for a HOLD* it did not request");
    check(master_holds_bus(m_bus_drv),
          "S9: master released an address bit, a status line, pSYNC, pSTVAL*, pDBIN, pWR*, or a state line during a HOLD* the client did not request");
    check(to_x01(adsb_n) /= '0' and to_x01(sdsb_n) /= '0' and to_x01(dodsb_n) /= '0'
          and to_x01(cdsb_n) /= '0',
          "S9: client pulled a disable line for a HOLD* it did not request");
    tb_hold_pull <= '0';
    if cosim_rsp.ack /= '1' then
      wait until cosim_rsp.ack = '1' for 10 us;
    end if;
    check(cosim_rsp.ack = '1', "S9: the waited read did not finish");
    cosim_cmd.req <= '0';
    wait until cosim_rsp.ack = '0' for 5 us;
    if to_x01(phlda) /= '0' then
      wait until to_x01(phlda) = '0' for 10 us;
    end if;
    bench_hold_grant <= false;
    check(to_x01(phlda) = '0', "S9: pHLDA did not fall after HOLD* was released");
    run_bus_cycle(CYC_MEM_READ, '0', '0', x"0010", x"00", rd);
    check(rd = x"3C", "S9: master did not resume after the XRDY hold");
    end_scenario("Scenario 9: HOLD while XRDY is low", sc_fail);

    ---------------------------------------------------------------------------
    -- SCENARIO 10: each disable line releases the matching master drivers.
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    -- ADSB*, SDSB* and CDSB* drop the master's shared bus enable, so pDBIN
    -- and sMEMR float high. PHI, pHLDA, PWAIT, CLOCK and PINTE stay driven.
    -- The DMA memory model would then drive DI together with the client.
    -- Keep that model off for this check.
    ext_dma_mem_en <= '0';
    wait for 500 ns;
    check(master_holds_bus(m_bus_drv) and all_drv(m_bus_drv.do_bus),
          "S10: master was not driving every shared line, every state line, and every DO bit before ADSB*");
    tb_adsb_pull <= '1';
    wait for 300 ns;
    check(master_shared_off(m_bus_drv),
          "S10: master still drove an address bit, a status line, or a control line while ADSB* was low");
    check(master_state_on(m_bus_drv), "S10: master released a state line while ADSB* was low");
    check(all_drv(m_bus_drv.do_bus), "S10: ADSB* released a DO bit, which DODSB* owns");
    tb_adsb_pull <= '0';
    wait for 300 ns;
    check(master_holds_bus(m_bus_drv) and all_drv(m_bus_drv.do_bus),
          "S10: master did not drive every shared line and every DO bit again after ADSB* rose");

    tb_sdsb_pull <= '1';
    wait for 300 ns;
    check(master_shared_off(m_bus_drv),
          "S10: master still drove an address bit, a status line, or a control line while SDSB* was low");
    check(master_state_on(m_bus_drv), "S10: master released a state line while SDSB* was low");
    check(all_drv(m_bus_drv.do_bus), "S10: SDSB* released a DO bit, which DODSB* owns");
    tb_sdsb_pull <= '0';
    wait for 300 ns;
    check(master_holds_bus(m_bus_drv) and all_drv(m_bus_drv.do_bus),
          "S10: master did not drive every shared line and every DO bit again after SDSB* rose");

    tb_cdsb_pull <= '1';
    wait for 300 ns;
    check(master_shared_off(m_bus_drv),
          "S10: master still drove an address bit, a status line, or a control line while CDSB* was low");
    check(master_state_on(m_bus_drv), "S10: master released a state line while CDSB* was low");
    check(all_drv(m_bus_drv.do_bus), "S10: CDSB* released a DO bit, which DODSB* owns");
    tb_cdsb_pull <= '0';
    wait for 300 ns;
    check(master_holds_bus(m_bus_drv) and all_drv(m_bus_drv.do_bus),
          "S10: master did not drive every shared line and every DO bit again after CDSB* rose");

    check(all_drv(m_bus_drv.do_bus), "S10: master was not driving every DO bit before DODSB*");
    tb_dodsb_pull <= '1';
    wait for 300 ns;
    check(not any_drv(m_bus_drv.do_bus), "S10: master still drove a DO bit while DODSB* was low");
    check(master_holds_bus(m_bus_drv),
          "S10: DODSB* released a shared line or a state line");
    tb_dodsb_pull <= '0';
    wait for 300 ns;
    check(master_holds_bus(m_bus_drv) and all_drv(m_bus_drv.do_bus),
          "S10: master did not drive every shared line, every state line, and every DO bit after DODSB* rose");
    ext_dma_mem_en <= '1';
    end_scenario("Scenario 10: master release on ADSB*, SDSB*, CDSB* and DODSB*", sc_fail);

    ---------------------------------------------------------------------------
    -- Final Summary Report
    ---------------------------------------------------------------------------
    mon_total := cont_err_cnt + t1_err_cnt + di_err_cnt + mwrt_err_cnt + mwrt_io_err_cnt + turn_err_cnt + status_err_cnt + stval_err_cnt +
                 aphi_err_cnt + wrhold_err_cnt + dbas_err_cnt + twr_err_cnt + wrsetup_err_cnt + dma_keep_err_cnt;
    cov_check("contention (sampled cycles x 100 / elapsed cycles)",
              cov_cont_cycles * 100, COV_MIN_CONT_PERCENT * (now / CLK_PERIOD));
    cov_check("t1 (pSYNC fall)",         cov_t1_fall,     COV_MIN_T1_FALL);
    cov_check("t1 (DMA pSYNC rise)",     cov_t1_dma_rise, COV_MIN_T1_DMA_RISE);
    cov_check("di (valid)",              cov_di_valid,    COV_MIN_DI_VALID);
    cov_check("di (release)",            cov_di_release,  COV_MIN_DI_RELEASE);
    cov_check("mwrt (single write)",     cov_mwrt_single, COV_MIN_MWRT_SINGLE);
    cov_check("mwrt (DMA write)",        cov_mwrt_dma,    COV_MIN_MWRT_DMA);
    cov_check("mwrt (back-to-back)",     cov_mwrt_b2b,    COV_MIN_MWRT_B2B);
    cov_check("turn (FPGA drives F_D)",  cov_turn_d_oe,   COV_MIN_TURN_D_OE);
    cov_check("turn (DI enable)",        cov_turn_di_en,  COV_MIN_TURN_DI_EN);
    cov_check("status (T1 hold)",        cov_status,      COV_MIN_STATUS);
    cov_check("stval (tAST)",            cov_stval,       COV_MIN_STVAL);
    cov_check("stval (tSTDB)",           cov_stdb,        COV_MIN_STDB);
    cov_check("aphi (tAphi)",            cov_aphi,        COV_MIN_APHI);
    cov_check("wr hold (tWRASD)",        cov_wrhold,      COV_MIN_WRHOLD);
    cov_check("wr hold (DMA write)",     cov_wr_dma,      COV_MIN_WR_DMA);
    cov_check("rd hold (tDBAS)",         cov_dbas,        COV_MIN_DBAS);
    cov_check("rd hold (DMA read)",      cov_dbas_dma,    COV_MIN_DBAS_DMA);
    cov_check("rd hold (b2b / hand-over)", cov_dbas_chg,  COV_MIN_DBAS_B2B);
    cov_check("wr width (tWR)",          cov_twr,         COV_MIN_TWR);
    cov_check("wr setup (tDWR)",         cov_wrsetup,     COV_MIN_WRSETUP);
    cov_check("wr setup (tSTWR)",        cov_stwr,        COV_MIN_STWR);
    cov_check("wr strobe in wait states", cov_wrwait,     COV_MIN_WRWAIT);
    if CLIENT_DMA then
      cov_check("give-back hold measured", cov_gb_psync + cov_gb_pdbin + cov_gb_pwr, 1);
      cov_check("tOV overlap measured",    cov_tov_ov,  1);
    end if;
    report "=== Co-Simulation Summary [" & SIM_STAGE & "] ===" severity note;
    report "  Assertions passed: " & integer'image(pass_cnt) &
           ", failed: " & integer'image(fail_cnt) &
           ", monitor errors: " & integer'image(mon_total) &
           " (cont=" & integer'image(cont_err_cnt) &
           ", t1=" & integer'image(t1_err_cnt) &
           ", di=" & integer'image(di_err_cnt) &
           ", mwrt=" & integer'image(mwrt_err_cnt) &
           ", mwrt_io=" & integer'image(mwrt_io_err_cnt) &
           ", turn=" & integer'image(turn_err_cnt) &
           ", status=" & integer'image(status_err_cnt) &
           ", stval=" & integer'image(stval_err_cnt) &
           ", aphi=" & integer'image(aphi_err_cnt) &
           ", wrhold=" & integer'image(wrhold_err_cnt) &
           ", dbas=" & integer'image(dbas_err_cnt) &
           ", twr=" & integer'image(twr_err_cnt) &
           ", wrsetup=" & integer'image(wrsetup_err_cnt) & ")" &
           ", coverage failures: " & integer'image(cov_fail) severity note;
    report "  Monitor coverage: cont_cycles=" & integer'image(cov_cont_cycles) &
           ", t1_fall=" & integer'image(cov_t1_fall) &
           ", t1_dma_rise=" & integer'image(cov_t1_dma_rise) &
           ", di_valid=" & integer'image(cov_di_valid) &
           ", di_release=" & integer'image(cov_di_release) &
           ", mwrt_single=" & integer'image(cov_mwrt_single) &
           ", mwrt_dma=" & integer'image(cov_mwrt_dma) &
           ", mwrt_b2b=" & integer'image(cov_mwrt_b2b) &
           ", turn_d_oe=" & integer'image(cov_turn_d_oe) &
           ", turn_di_en=" & integer'image(cov_turn_di_en) &
           ", status=" & integer'image(cov_status) &
           ", stval=" & integer'image(cov_stval) &
           ", stdb=" & integer'image(cov_stdb) &
           ", aphi=" & integer'image(cov_aphi) &
           ", wrhold=" & integer'image(cov_wrhold) &
           ", wr_dma=" & integer'image(cov_wr_dma) &
           ", dbas=" & integer'image(cov_dbas) &
           ", dbas_dma=" & integer'image(cov_dbas_dma) &
           ", dbas_b2b=" & integer'image(cov_dbas_chg) &
           ", twr=" & integer'image(cov_twr) &
           ", wrsetup=" & integer'image(cov_wrsetup) &
           ", stwr=" & integer'image(cov_stwr) &
           ", wrwait=" & integer'image(cov_wrwait) severity note;
    report "  Timing telemetry: max_di_valid=" & time'image(max_di_valid_ns) &
           ", max_di_rel=" & time'image(max_di_rel_ns) &
           ", min_addr_setup_before_psync_fall=" & time'image(min_addr_setup_ns) &
           ", max_mwrt_hold=" & time'image(max_mwrt_hold_ns) &
           ", min_dma_ad_margin=" & time'image(min_dma_ad_margin) &
           ", b2b_ad_margin=" & time'image(b2b_ad_margin_ns) &
           ", min_fd_turnaround=" & time'image(min_turn_ns) &
           ", min_status_hold=" & time'image(min_status_hold_ns) &
           ", min_ast=" & time'image(min_ast_ns) &
           ", min_stdb=" & time'image(min_stdb_ns) &
           ", min_aphi=" & time'image(min_aphi_ns) &
           ", min_hold_after_pwr=" & time'image(min_hold_ns) &
           ", min_hold_after_pwr_dma=" & time'image(min_hold_dma_ns) &
           ", min_dbas=" & time'image(min_dbas_ns) &
           ", min_dbas_dma=" & time'image(min_dbas_dma_ns) &
           ", min_pwr_width=" & time'image(min_pwr_width_ns) &
           ", min_pwr_width_dma=" & time'image(min_pwr_width_dma_ns) &
           ", min_dwr=" & time'image(min_dwr_ns) &
           ", min_dwr_dma=" & time'image(min_dwr_dma_ns) &
           ", min_stwr=" & time'image(min_stwr_ns) &
           ", min_pwr_start=" & time'image(min_pwr_start_ns) &
           ", max_pwr_start=" & time'image(max_pwr_start_ns) &
           ", do_timing_x_clks=" & integer'image(do_timing_x_cnt) severity note;
    if fail_cnt = 0 and mon_total = 0 and cov_fail = 0 then
      report "COSIM RESULT [" & SIM_STAGE & "]: PASS" severity note;
    else
      report "COSIM RESULT [" & SIM_STAGE & "]: FAIL" severity error;
    end if;

    sim_done <= true;
    wait for 20 ns;
    finish;
  end process;

end architecture sim;
