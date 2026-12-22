-------------------------------------------------------------------------------
-- s100_boards_behav.vhdl - Stage a behavioural board-level wrappers for both
-- the S-100 CPU-replacement master board and the S-100 client rev 2 board.
--
-- These wrappers implement the board transceivers (74ACT245 / 74LVC245A),
-- TN0702N3-G open-collector MOSFET translators, low-side disable switches,
-- 74HC595 LED shift register, and on-board pull-ups/pull-downs behaviourally
-- (0 ns Stage a). For Stage b/c netlist-derived structural wrappers, see
-- sim/board_gen/gen_board.py.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.s100_own_pkg.all;

entity master_board_behav is
  generic (
    POC_CLKS   : positive := 200;
    JP1_CLOSED : boolean  := false;
    -- True models the Field Programmable Gate Array (FPGA) before the
    -- bitstream is loaded: every FPGA output is high-impedance and the
    -- FPGA clock is held low. Translators then stay off only because of
    -- the schematic pull-ups.
    FPGA_UNCONFIGURED : boolean := false
  );
  port (
    clk_100mhz  : in    std_logic;
    led         : out   std_logic;
    -- S-100 P1 edge connector bus signals
    a           : inout std_logic_vector(23 downto 0);
    do_bus      : inout std_logic_vector(7 downto 0);
    di_bus      : inout std_logic_vector(7 downto 0);
    psync       : inout std_logic;
    pstval_n    : inout std_logic;
    pdbin       : inout std_logic;
    pwr_n       : inout std_logic;
    mwrt        : inout std_logic;
    sm1         : inout std_logic;
    sout        : inout std_logic;
    sinp        : inout std_logic;
    smemr       : inout std_logic;
    shlta       : inout std_logic;
    sinta       : inout std_logic;
    swo_n       : inout std_logic;
    sstack      : inout std_logic;
    phi         : inout std_logic;
    clock       : inout std_logic;
    phlda       : inout std_logic;
    pwait       : inout std_logic;
    pinte       : inout std_logic;
    rdy         : inout std_logic;
    xrdy        : inout std_logic;
    int_n       : inout std_logic;
    nmi_n       : inout std_logic;
    hold_n      : inout std_logic;
    pwrfail_n   : inout std_logic;
    vi_n        : inout std_logic_vector(7 downto 0);
    tma_n       : inout std_logic_vector(3 downto 0);
    adsb_n      : inout std_logic;
    sdsb_n      : inout std_logic;
    dodsb_n     : inout std_logic;
    cdsb_n      : inout std_logic;
    reset_n     : inout std_logic;
    slave_clr_n : inout std_logic;
    poc_n       : inout std_logic;
    phantom_n   : inout std_logic;
    ssw_dsb_n   : inout std_logic;
    -- CP-A data cable (J5)
    cpa_cd      : inout std_logic_vector(7 downto 0);
    -- Strong-driver flags for the push-pull S-100 lines this board drives.
    bus_drv     : out   push_drv_t := PUSH_DRV_NONE
  );
end entity master_board_behav;

architecture behav of master_board_behav is
  signal f_a        : std_logic_vector(23 downto 0);
  signal f_phi      : std_logic;
  signal f_phlda    : std_logic;
  signal f_pwait    : std_logic;
  signal f_clock    : std_logic;
  signal f_pinte    : std_logic;
  signal f_psync    : std_logic;
  signal f_pstval_n : std_logic;
  signal f_pdbin    : std_logic;
  signal f_pwr_n    : std_logic;
  signal f_sm1      : std_logic;
  signal f_sout     : std_logic;
  signal f_sinp     : std_logic;
  signal f_smemr    : std_logic;
  signal f_shlta    : std_logic;
  signal f_sinta    : std_logic;
  signal f_swo_n    : std_logic;
  signal f_sstack   : std_logic;
  signal ls_bus_dir : std_logic;
  signal spare1     : std_logic;

  signal f_d           : std_logic_vector(7 downto 0);
  signal f_rdy         : std_logic;
  signal f_xrdy        : std_logic;
  signal f_int_n       : std_logic;
  signal f_nmi_n       : std_logic;
  signal f_hold_n      : std_logic;
  signal f_mwrt        : std_logic;
  signal f_pwrfail_n   : std_logic;
  signal f_vi_n        : std_logic_vector(7 downto 0);
  signal f_tma_n       : std_logic_vector(3 downto 0);
  signal f_sdsb_n      : std_logic;
  signal f_cdsb_n      : std_logic;
  signal f_adsb_n      : std_logic;
  signal f_dodsb_n     : std_logic;
  signal f_reset_n     : std_logic;
  signal f_slave_clr_n : std_logic;
  signal f_poc_n       : std_logic;
  signal f_phantom_n   : std_logic;
  signal ls_data_dir   : std_logic;
  signal ls_do_oe_n    : std_logic;
  signal ls_di_oe_n    : std_logic;
  signal ls_bus_oe_n   : std_logic;
  signal f_ssw_dsb_n   : std_logic;
  signal spare0        : std_logic;

  -- On-board logic gates U15 (74HCT04), U16 (74HCT32), U17 (74HCT02)
  signal ssw_n           : std_logic;
  signal di_oe_gated_n   : std_logic;
  signal cd_oe_n         : std_logic;
  signal jp1_mwrt        : std_logic;

  -- Unused A/B channels tied to 0 V (must have concurrent drivers for inout ports)
  signal nc_u8_b7  : std_logic;
  signal nc_u9_b57 : std_logic_vector(2 downto 0);
  signal nc_u10_b57 : std_logic_vector(2 downto 0);
  signal gnd_u8_a7  : std_logic := '0';
  signal gnd_u9_a57 : std_logic_vector(2 downto 0) := (others => '0');
  signal gnd_u10_a57 : std_logic_vector(2 downto 0) := (others => '0');

  signal clk_fpga : std_logic;
  -- FPGA pins. When FPGA_UNCONFIGURED the board nets are not connected to
  -- these pins, so the FPGA cannot drive the translators.
  signal pin_f_a        : std_logic_vector(23 downto 0);
  signal pin_f_phi      : std_logic;
  signal pin_f_phlda    : std_logic;
  signal pin_f_pwait    : std_logic;
  signal pin_f_clock    : std_logic;
  signal pin_f_pinte    : std_logic;
  signal pin_f_psync    : std_logic;
  signal pin_f_pstval_n : std_logic;
  signal pin_f_pdbin    : std_logic;
  signal pin_f_pwr_n    : std_logic;
  signal pin_f_sm1      : std_logic;
  signal pin_f_sout     : std_logic;
  signal pin_f_sinp     : std_logic;
  signal pin_f_smemr    : std_logic;
  signal pin_f_shlta    : std_logic;
  signal pin_f_sinta    : std_logic;
  signal pin_f_swo_n    : std_logic;
  signal pin_f_sstack   : std_logic;
  signal pin_ls_bus_dir : std_logic;
  signal pin_spare1     : std_logic;
  signal pin_f_d        : std_logic_vector(7 downto 0);
  signal pin_f_rdy      : std_logic;
  signal pin_f_xrdy     : std_logic;
  signal pin_f_int_n    : std_logic;
  signal pin_f_nmi_n    : std_logic;
  signal pin_f_hold_n   : std_logic;
  signal pin_f_mwrt     : std_logic;
  signal pin_f_pwrfail_n : std_logic;
  signal pin_f_vi_n     : std_logic_vector(7 downto 0);
  signal pin_f_tma_n    : std_logic_vector(3 downto 0);
  signal pin_f_sdsb_n   : std_logic;
  signal pin_f_cdsb_n   : std_logic;
  signal pin_f_adsb_n   : std_logic;
  signal pin_f_dodsb_n  : std_logic;
  signal pin_f_reset_n  : std_logic;
  signal pin_f_slave_clr_n : std_logic;
  signal pin_f_poc_n    : std_logic;
  signal pin_f_phantom_n : std_logic;
  signal pin_ls_data_dir : std_logic;
  signal pin_ls_do_oe_n : std_logic;
  signal pin_ls_di_oe_n : std_logic;
  signal pin_ls_bus_oe_n : std_logic;
  signal pin_f_ssw_dsb_n : std_logic;
  signal pin_spare0     : std_logic;
  signal pin_led        : std_logic;

  signal u5_b_drv, u6_b_drv, u7_b_drv, u8_b_drv, u9_b_drv, u10_b_drv : std_logic_vector(7 downto 0);
  signal u11_b_drv, u12_b_drv, u13_a_drv, u14_a_drv : std_logic_vector(7 downto 0);
  signal m_fd_strong : std_logic;
begin
  gnd_u8_a7   <= '0';
  gnd_u9_a57  <= (others => '0');
  gnd_u10_a57 <= (others => '0');
  clk_fpga <= '0' when FPGA_UNCONFIGURED else clk_100mhz;

  -- Direct pin connection. A pair of assignments on an inout net fights.
  gen_fpga_run : if not FPGA_UNCONFIGURED generate
    u_fpga : entity work.main
      generic map (POC_CLKS => POC_CLKS)
      port map (
        clk_100mhz => clk_fpga, led => led,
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
    m_fd_strong <= <<signal u_fpga.sim_fd_strong : std_logic>>;
  end generate;

  -- Unconfigured: the FPGA image is present but its pins are not wired to the
  -- board nets. Clock is held low. Output enables stay high only through the
  -- pull-ups below.
  gen_fpga_cfg : if FPGA_UNCONFIGURED generate
    u_fpga : entity work.main
      generic map (POC_CLKS => POC_CLKS)
      port map (
        clk_100mhz => clk_fpga, led => pin_led,
        f_a => pin_f_a, f_phi => pin_f_phi, f_phlda => pin_f_phlda, f_pwait => pin_f_pwait,
        f_clock => pin_f_clock, f_pinte => pin_f_pinte, f_psync => pin_f_psync,
        f_pstval_n => pin_f_pstval_n, f_pdbin => pin_f_pdbin, f_pwr_n => pin_f_pwr_n,
        f_sm1 => pin_f_sm1, f_sout => pin_f_sout, f_sinp => pin_f_sinp, f_smemr => pin_f_smemr,
        f_shlta => pin_f_shlta, f_sinta => pin_f_sinta, f_swo_n => pin_f_swo_n,
        ls_bus_dir => pin_ls_bus_dir, spare1 => pin_spare1, f_d => pin_f_d,
        f_rdy => pin_f_rdy, f_xrdy => pin_f_xrdy, f_int_n => pin_f_int_n, f_nmi_n => pin_f_nmi_n,
        f_hold_n => pin_f_hold_n, f_mwrt => pin_f_mwrt, f_pwrfail_n => pin_f_pwrfail_n,
        f_sstack => pin_f_sstack, f_vi_n => pin_f_vi_n, f_tma_n => pin_f_tma_n,
        f_sdsb_n => pin_f_sdsb_n, f_cdsb_n => pin_f_cdsb_n, f_adsb_n => pin_f_adsb_n,
        f_dodsb_n => pin_f_dodsb_n, f_reset_n => pin_f_reset_n, f_slave_clr_n => pin_f_slave_clr_n,
        f_poc_n => pin_f_poc_n, f_phantom_n => pin_f_phantom_n, ls_data_dir => pin_ls_data_dir,
        ls_do_oe_n => pin_ls_do_oe_n, ls_di_oe_n => pin_ls_di_oe_n, ls_bus_oe_n => pin_ls_bus_oe_n,
        f_ssw_dsb_n => pin_f_ssw_dsb_n, spare0 => pin_spare0
      );
    pin_f_mwrt      <= f_mwrt;
    pin_f_ssw_dsb_n <= f_ssw_dsb_n;
    m_fd_strong     <= '0';
    led             <= '0';
  end generate;

  -- Schematic output-enable pull-ups. They are the only thing that holds the
  -- translators off while the FPGA pins are high-impedance.
  ls_bus_oe_n <= 'H';
  ls_do_oe_n  <= 'H';
  ls_di_oe_n  <= 'H';

  -- On-board gates and pull-ups/pull-downs
  ssw_n         <= not to_x01(f_ssw_dsb_n);
  di_oe_gated_n <= to_x01(ls_di_oe_n) or ssw_n;
  cd_oe_n       <= to_x01(ls_bus_oe_n) or ssw_n;
  jp1_mwrt      <= not (to_x01(pwr_n) or to_x01(sout));
  mwrt          <= jp1_mwrt when JP1_CLOSED else 'Z';

  -- Pull-downs R9..R13 on CPU state FPGA nets, RN2.3 on F_sSTACK, R42 on POC*
  f_phi    <= 'L';
  f_phlda  <= 'L';
  f_pwait  <= 'L';
  f_clock  <= 'L';
  f_pinte  <= 'L';
  f_sstack <= 'H';
  poc_n    <= 'H';
  cpa_cd   <= (others => 'H');

  -- U5, U6, U7: A0..A23 (74ACT245, DIR=+5V -> FPGA to bus)
  u5 : entity work.ttl_74act245
    port map (dir => '1', oe_n => ls_bus_oe_n, a => f_a(7 downto 0), b => a(7 downto 0),
              b_drv => u5_b_drv);
  u6 : entity work.ttl_74act245
    port map (dir => '1', oe_n => ls_bus_oe_n, a => f_a(15 downto 8), b => a(15 downto 8),
              b_drv => u6_b_drv);
  u7 : entity work.ttl_74act245
    port map (dir => '1', oe_n => ls_bus_oe_n, a => f_a(23 downto 16), b => a(23 downto 16),
              b_drv => u7_b_drv);

  -- U8: Status lines (74ACT245, DIR=+5V)
  u8 : entity work.ttl_74act245
    port map (
      dir => '1', oe_n => ls_bus_oe_n,
      a(0) => f_sm1, a(1) => f_sout, a(2) => f_sinp, a(3) => f_smemr,
      a(4) => f_shlta, a(5) => f_sinta, a(6) => f_swo_n, a(7) => gnd_u8_a7,
      b(0) => sm1, b(1) => sout, b(2) => sinp, b(3) => smemr,
      b(4) => shlta, b(5) => sinta, b(6) => swo_n, b(7) => nc_u8_b7,
      b_drv => u8_b_drv
    );

  -- U9: Strobes + sSTACK (74ACT245, DIR=+5V)
  u9 : entity work.ttl_74act245
    port map (
      dir => '1', oe_n => ls_bus_oe_n,
      a(0) => f_psync, a(1) => f_pstval_n, a(2) => f_pdbin, a(3) => f_pwr_n, a(4) => f_sstack,
      a(5) => gnd_u9_a57(0), a(6) => gnd_u9_a57(1), a(7) => gnd_u9_a57(2),
      b(0) => psync, b(1) => pstval_n, b(2) => pdbin, b(3) => pwr_n, b(4) => sstack,
      b(5) => nc_u9_b57(0), b(6) => nc_u9_b57(1), b(7) => nc_u9_b57(2),
      b_drv => u9_b_drv
    );

  -- U10: Processor state (74ACT245, DIR=+5V, OE*=0V always enabled)
  u10 : entity work.ttl_74act245
    port map (
      dir => '1', oe_n => '0',
      a(0) => f_phi, a(1) => f_phlda, a(2) => f_pwait, a(3) => f_clock, a(4) => f_pinte,
      a(5) => gnd_u10_a57(0), a(6) => gnd_u10_a57(1), a(7) => gnd_u10_a57(2),
      b(0) => phi, b(1) => phlda, b(2) => pwait, b(3) => clock, b(4) => pinte,
      b(5) => nc_u10_b57(0), b(6) => nc_u10_b57(1), b(7) => nc_u10_b57(2),
      b_drv => u10_b_drv
    );

  -- U11 (DO TX), U13 (DI RX), U12 (CP-A cable TX), U14 (CP-A cable RX)
  u11 : entity work.ttl_74act245
    port map (dir => '1', oe_n => ls_do_oe_n, a => f_d, b => do_bus, b_drv => u11_b_drv);
  u13 : entity work.ttl_74lvc245a
    port map (dir => '0', oe_n => di_oe_gated_n, a => f_d, b => di_bus, a_drv => u13_a_drv);
  u12 : entity work.ttl_74act245
    port map (dir => '1', oe_n => cd_oe_n, a => f_d, b => cpa_cd, b_drv => u12_b_drv);
  u14 : entity work.ttl_74lvc245a
    port map (dir => '0', oe_n => f_ssw_dsb_n, a => f_d, b => cpa_cd, a_drv => u14_a_drv);

  -- Open-collector TN0702N3-G pass-FET stages Q1..Q7, Q9..Q29
  q1  : entity work.oc_mosfet_stage port map (f_sig => f_rdy,         bus_sig => rdy);
  q2  : entity work.oc_mosfet_stage port map (f_sig => f_xrdy,        bus_sig => xrdy);
  q3  : entity work.oc_mosfet_stage port map (f_sig => f_int_n,       bus_sig => int_n);
  q4  : entity work.oc_mosfet_stage port map (f_sig => f_nmi_n,       bus_sig => nmi_n);
  q5  : entity work.oc_mosfet_stage port map (f_sig => f_hold_n,      bus_sig => hold_n);
  q6  : entity work.oc_mosfet_stage port map (f_sig => f_mwrt,        bus_sig => mwrt);
  q7  : entity work.oc_mosfet_stage port map (f_sig => f_pwrfail_n,   bus_sig => pwrfail_n);
  gen_vi : for i in 0 to 7 generate
    q_vi : entity work.oc_mosfet_stage port map (f_sig => f_vi_n(i), bus_sig => vi_n(i));
  end generate;
  gen_tma : for i in 0 to 3 generate
    q_tma : entity work.oc_mosfet_stage port map (f_sig => f_tma_n(i), bus_sig => tma_n(i));
  end generate;
  q21 : entity work.oc_mosfet_stage port map (f_sig => f_sdsb_n,      bus_sig => sdsb_n);
  q22 : entity work.oc_mosfet_stage port map (f_sig => f_cdsb_n,      bus_sig => cdsb_n);
  q23 : entity work.oc_mosfet_stage port map (f_sig => f_adsb_n,      bus_sig => adsb_n);
  q24 : entity work.oc_mosfet_stage port map (f_sig => f_dodsb_n,     bus_sig => dodsb_n);
  q25 : entity work.oc_mosfet_stage port map (f_sig => f_reset_n,     bus_sig => reset_n);
  q26 : entity work.oc_mosfet_stage port map (f_sig => f_slave_clr_n, bus_sig => slave_clr_n);
  q27 : entity work.oc_mosfet_stage port map (f_sig => f_poc_n,       bus_sig => poc_n);
  q28 : entity work.oc_mosfet_stage port map (f_sig => f_phantom_n,   bus_sig => phantom_n);
  q29 : entity work.oc_mosfet_stage port map (f_sig => f_ssw_dsb_n,   bus_sig => ssw_dsb_n);

  bus_drv.a(7 downto 0)   <= u5_b_drv;
  bus_drv.a(15 downto 8)  <= u6_b_drv;
  bus_drv.a(23 downto 16) <= u7_b_drv;
  bus_drv.do_bus          <= u11_b_drv;
  bus_drv.di_bus          <= (others => '0');
  bus_drv.sm1             <= u8_b_drv(0);
  bus_drv.sout            <= u8_b_drv(1);
  bus_drv.sinp            <= u8_b_drv(2);
  bus_drv.smemr           <= u8_b_drv(3);
  bus_drv.shlta           <= u8_b_drv(4);
  bus_drv.sinta           <= u8_b_drv(5);
  bus_drv.swo_n           <= u8_b_drv(6);
  bus_drv.psync           <= u9_b_drv(0);
  bus_drv.pstval_n        <= u9_b_drv(1);
  bus_drv.pdbin           <= u9_b_drv(2);
  bus_drv.pwr_n           <= u9_b_drv(3);
  bus_drv.sstack          <= u9_b_drv(4);
  bus_drv.phi             <= u10_b_drv(0);
  bus_drv.phlda           <= u10_b_drv(1);
  bus_drv.pwait           <= u10_b_drv(2);
  bus_drv.clock           <= u10_b_drv(3);
  bus_drv.pinte           <= u10_b_drv(4);
  bus_drv.mwrt            <= '1' when JP1_CLOSED else '0';

  -- Shared FPGA data net F_D: FPGA, DI receiver and cable receiver.
  fd_own : process (all)
    variable n : natural;
  begin
    for i in 0 to 7 loop
      n := 0;
      if m_fd_strong = '1' then n := n + 1; end if;
      if u13_a_drv(i) = '1' then n := n + 1; end if;
      if u14_a_drv(i) = '1' then n := n + 1; end if;
      assert n <= 1
        report "master F_D(" & integer'image(i) & ") has " & integer'image(n) &
               " strong drivers"
        severity error;
    end loop;
  end process;

  -- Enable windows and open-collector levels are checked after the delta
  -- cycles settle. A combinational enable that follows pDBIN would otherwise
  -- fail for one delta while the strobe and the enable update.
  win_own : postponed process (all)
  begin
    if not FPGA_UNCONFIGURED then
      -- pHLDA high with the disable lines still high is the IEEE 696 tOV
      -- overlap. A disable line low must turn the shared enable off.
      if to_x01(ls_bus_oe_n) = '0' and
         (to_x01(f_adsb_n) = '0' or to_x01(f_cdsb_n) = '0' or to_x01(f_sdsb_n) = '0') then
        assert false report "master bus transmit enable is on outside the ownership window" severity error;
      end if;
      if to_x01(ls_do_oe_n) = '0' and (to_x01(f_phlda) = '1' or to_x01(f_dodsb_n) = '0') then
        assert false report "master DO transmit enable is on outside the ownership window" severity error;
      end if;
      if oc_pin_bad(f_rdy) or oc_pin_bad(f_xrdy) or oc_pin_bad(f_int_n) or oc_pin_bad(f_nmi_n) or
         oc_pin_bad(f_hold_n) or oc_pin_bad(f_mwrt) or oc_pin_bad(f_pwrfail_n) or
         oc_pin_bad(f_vi_n) or oc_pin_bad(f_tma_n) or
         oc_pin_bad(f_sdsb_n) or oc_pin_bad(f_cdsb_n) or oc_pin_bad(f_adsb_n) or oc_pin_bad(f_dodsb_n) or
         oc_pin_bad(f_reset_n) or oc_pin_bad(f_slave_clr_n) or oc_pin_bad(f_poc_n) or
         oc_pin_bad(f_phantom_n) or oc_pin_bad(f_ssw_dsb_n) then
        assert false report "master open-collector FPGA pin is not 0 or released" severity error;
      end if;
    end if;
  end process;
end architecture behav;

-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.s100_own_pkg.all;

entity client_board_behav is
  generic (
    DMA_CTRL_EN    : boolean := true;
    ENABLE_PORT_FE : boolean := true;
    ENABLE_WP_INT  : boolean := true;
    ENABLE_RAM       : boolean := true;
    ENABLE_SIO2      : boolean := false;
    ENABLE_BOOTROM   : boolean := false;
    SIO_BASE_PORT    : std_logic_vector(7 downto 0) := x"02";
    SIO_BAUD_DIV     : positive := 651;
    SIO_FIFO_DEPTH   : positive := 16;
    SIO_CTS_ENABLE   : boolean  := false;
    SIO_INT_LINE     : natural range 0 to 7 := 0;
    SIO_INT_ON_RX    : boolean  := false;
    SIO_INT_ON_TX    : boolean  := false;
    SIO_LED_STRETCH  : positive := 5_000_000;
    ADP_FORCE_ENABLE : boolean  := false;
    BOOTROM_DRIVE_PHANTOM : boolean := true;
    FPGA_UNCONFIGURED     : boolean := false;
    J5_FPGA_FIGHT         : boolean := false;
    J5_FPGA_PORT_FIGHT    : boolean := false
  );
  port (
    clk_100mhz  : in    std_logic;
    led         : out   std_logic;
    ui_leds     : out   std_logic_vector(7 downto 0);
    -- S-100 P1 edge connector bus signals wired on client rev 2
    a           : inout std_logic_vector(15 downto 0);
    do_bus      : inout std_logic_vector(7 downto 0);
    di_bus      : inout std_logic_vector(7 downto 0);
    psync       : inout std_logic;
    pdbin       : inout std_logic;
    pwr_n       : inout std_logic;
    mwrt        : inout std_logic;
    sm1         : inout std_logic;
    sout        : inout std_logic;
    sinp        : inout std_logic;
    smemr       : inout std_logic;
    shlta       : inout std_logic;
    sinta       : inout std_logic;
    swo_n       : inout std_logic;
    sstack      : inout std_logic;
    phi         : inout std_logic;
    clock       : inout std_logic;
    phlda       : inout std_logic;
    pinte       : inout std_logic;
    rdy         : inout std_logic;
    xrdy        : inout std_logic;
    int_n       : inout std_logic;
    hold_n      : inout std_logic;
    vi_n        : inout std_logic_vector(7 downto 0);
    adsb_n      : inout std_logic;
    sdsb_n      : inout std_logic;
    dodsb_n     : inout std_logic;
    cdsb_n      : inout std_logic;
    reset_n     : inout std_logic;
    slave_clr_n : inout std_logic;
    poc_n       : inout std_logic;
    phantom_n   : inout std_logic;
    exp         : inout work.j5_pkg.j5_logic_vector(15 downto 0);
    bus_drv     : out   push_drv_t := PUSH_DRV_NONE
  );
end entity client_board_behav;

architecture behav of client_board_behav is
  signal f_a            : std_logic_vector(15 downto 0);
  signal f_phi          : std_logic;
  signal f_phlda        : std_logic;
  signal f_clock        : std_logic;
  signal f_pinte        : std_logic;
  signal f_psync        : std_logic;
  signal f_pdbin        : std_logic;
  signal f_pwr_n        : std_logic;
  signal f_mwrt         : std_logic;
  signal f_sout         : std_logic;
  signal f_sinp         : std_logic;
  signal f_smemr        : std_logic;
  signal f_sinta        : std_logic;
  signal f_swo_n        : std_logic;
  signal ls_dma_tx_oe_n : std_logic;
  signal ls_do_tx_oe_n  : std_logic;
  signal ls_bus_rx_oe_n : std_logic;
  signal ls_di_rx_oe_n  : std_logic;
  signal ls_do_rx_oe_n  : std_logic;
  signal ls_di_tx_oe_n  : std_logic;
  signal ls_ctl_tx_oe_n : std_logic;
  signal ui_sck         : std_logic;
  signal ui_latch       : std_logic;
  signal ui_mosi        : std_logic;
  signal f_d            : std_logic_vector(7 downto 0);
  signal f_rdy          : std_logic;
  signal f_xrdy         : std_logic;
  signal f_int_n        : std_logic;
  signal f_hold_n       : std_logic;
  signal f_reset_n      : std_logic;
  signal f_slave_clr_n  : std_logic;
  signal f_poc_n        : std_logic;
  signal f_phantom_n    : std_logic;
  signal f_vi_n         : std_logic_vector(7 downto 0);
  signal f_dsb_drv      : std_logic;
  signal f_cdsb_drv     : std_logic;
  signal f_psync_o      : std_logic;
  signal f_pdbin_o      : std_logic;
  signal f_pwr_n_o      : std_logic;

  signal nc_u7_a57   : std_logic_vector(2 downto 0);
  signal gnd_u7_b57  : std_logic_vector(2 downto 0) := (others => '0');
  signal gnd_u10_a47 : std_logic_vector(3 downto 0) := (others => '0');
  signal nc_u12_b37  : std_logic_vector(4 downto 0);
  signal gnd_u12_a37 : std_logic_vector(4 downto 0) := (others => '0');
  signal nc_u17_qhp  : std_logic;
  signal clk_fpga    : std_logic;
  signal pin_f_a     : std_logic_vector(15 downto 0);
  signal pin_f_phi, pin_f_phlda, pin_f_clock, pin_f_pinte : std_logic;
  signal pin_f_psync, pin_f_pdbin, pin_f_pwr_n, pin_f_mwrt, pin_f_sinta : std_logic;
  signal pin_f_d     : std_logic_vector(7 downto 0);
  signal pin_f_sout, pin_f_sinp, pin_f_smemr, pin_f_swo_n : std_logic;
  signal pin_ls_dma_tx_oe_n, pin_ls_do_tx_oe_n, pin_ls_bus_rx_oe_n : std_logic;
  signal pin_ls_di_rx_oe_n, pin_ls_do_rx_oe_n, pin_ls_di_tx_oe_n, pin_ls_ctl_tx_oe_n : std_logic;
  signal pin_f_rdy, pin_f_xrdy, pin_f_int_n, pin_f_hold_n : std_logic;
  signal pin_f_reset_n, pin_f_slave_clr_n, pin_f_poc_n, pin_f_phantom_n : std_logic;
  signal pin_f_vi_n : std_logic_vector(7 downto 0);
  signal pin_f_dsb_drv, pin_f_cdsb_drv : std_logic;
  signal pin_f_psync_o, pin_f_pdbin_o, pin_f_pwr_n_o : std_logic;
  signal pin_exp : std_logic_vector(15 downto 0);
  -- FPGA expansion port net. Each FPGA std_logic pin is connected to one
  -- j5_logic element, so two strong drivers resolve to 'X'.
  signal fpga_port : work.j5_pkg.j5_logic_vector(15 downto 0);
  -- FPGA expansion pin net. j5_logic makes a same-level second driver 'X'.
  signal fpga_pin : work.j5_pkg.j5_logic_vector(15 downto 0);
  signal fpga_exp : work.j5_pkg.j5_logic_vector(15 downto 0);
  signal pin_led : std_logic;
  signal pin_ui_sck, pin_ui_latch, pin_ui_mosi : std_logic;
  signal u5_a_drv, u6_a_drv, u8_b_drv, u9_b_drv, u10_b_drv, u12_b_drv : std_logic_vector(7 downto 0);
  signal u13_a_drv, u14_b_drv, u15_a_drv, u16_b_drv : std_logic_vector(7 downto 0);
  signal c_as_strong, c_fd_strong : std_logic;
  -- True for at most 340 ns after FPGA pHLDA falls, and only when the client
  -- was driving the control lines. A later pHLDA fall restarts the window.
  -- A bench HOLD that the client did not request does not open this
  -- permission. tOV = IEEE 696 overlap time.
  signal ctl_giveback_ok : boolean := false;
begin
  gnd_u7_b57  <= (others => '0');
  gnd_u10_a47 <= (others => '0');
  gnd_u12_a37 <= (others => '0');
  clk_fpga    <= '0' when FPGA_UNCONFIGURED else clk_100mhz;

  gen_fpga_run : if not FPGA_UNCONFIGURED generate
  u_fpga : entity work.s100_client_main
    generic map (
      ENABLE_PORT_FE => ENABLE_PORT_FE,
      ENABLE_WP_INT  => ENABLE_WP_INT,
      DMA_CTRL_EN    => DMA_CTRL_EN,
      ENABLE_RAM       => ENABLE_RAM,
      ENABLE_SIO2      => ENABLE_SIO2,
      ENABLE_BOOTROM   => ENABLE_BOOTROM,
      SIO_BASE_PORT    => SIO_BASE_PORT,
      SIO_BAUD_DIV     => SIO_BAUD_DIV,
      SIO_FIFO_DEPTH   => SIO_FIFO_DEPTH,
      SIO_CTS_ENABLE   => SIO_CTS_ENABLE,
      SIO_INT_LINE     => SIO_INT_LINE,
      SIO_INT_ON_RX    => SIO_INT_ON_RX,
      SIO_INT_ON_TX    => SIO_INT_ON_TX,
      SIO_LED_STRETCH  => SIO_LED_STRETCH,
      ADP_FORCE_ENABLE => ADP_FORCE_ENABLE,
      BOOTROM_DRIVE_PHANTOM => BOOTROM_DRIVE_PHANTOM
    )
    port map (
      clk_100mhz     => clk_fpga,
      led            => led,
      f_a            => f_a,
      f_phi          => f_phi,
      f_phlda        => f_phlda,
      f_clock        => f_clock,
      f_pinte        => f_pinte,
      f_psync        => f_psync,
      f_pdbin        => f_pdbin,
      f_pwr_n        => f_pwr_n,
      f_mwrt         => f_mwrt,
      f_sout         => f_sout,
      f_sinp         => f_sinp,
      f_smemr        => f_smemr,
      f_sinta        => f_sinta,
      f_swo_n        => f_swo_n,
      ls_dma_tx_oe_n => ls_dma_tx_oe_n,
      ls_do_tx_oe_n  => ls_do_tx_oe_n,
      ls_bus_rx_oe_n => ls_bus_rx_oe_n,
      ls_di_rx_oe_n  => ls_di_rx_oe_n,
      ls_do_rx_oe_n  => ls_do_rx_oe_n,
      ls_di_tx_oe_n  => ls_di_tx_oe_n,
      ls_ctl_tx_oe_n => ls_ctl_tx_oe_n,
      ui_sck         => ui_sck,
      ui_latch       => ui_latch,
      ui_mosi        => ui_mosi,
      f_d            => f_d,
      f_rdy          => f_rdy,
      f_xrdy         => f_xrdy,
      f_int_n        => f_int_n,
      f_hold_n       => f_hold_n,
      f_reset_n      => f_reset_n,
      f_slave_clr_n  => f_slave_clr_n,
      f_poc_n        => f_poc_n,
      f_phantom_n    => f_phantom_n,
      f_vi_n         => f_vi_n,
      f_dsb_drv      => f_dsb_drv,
      f_cdsb_drv     => f_cdsb_drv,
      f_psync_o      => f_psync_o,
      f_pdbin_o      => f_pdbin_o,
      f_pwr_n_o      => f_pwr_n_o,
      exp(0)         => fpga_port(0),
      exp(1)         => fpga_port(1),
      exp(2)         => fpga_port(2),
      exp(3)         => fpga_port(3),
      exp(4)         => fpga_port(4),
      exp(5)         => fpga_port(5),
      exp(6)         => fpga_port(6),
      exp(7)         => fpga_port(7),
      exp(8)         => fpga_port(8),
      exp(9)         => fpga_port(9),
      exp(10)        => fpga_port(10),
      exp(11)        => fpga_port(11),
      exp(12)        => fpga_port(12),
      exp(13)        => fpga_port(13),
      exp(14)        => fpga_port(14),
      exp(15)        => fpga_port(15)
    );
    c_as_strong <= <<signal u_fpga.sim_as_strong : std_logic>>;
    c_fd_strong <= <<signal u_fpga.sim_fd_strong : std_logic>>;
  end generate;

  gen_fpga_cfg : if FPGA_UNCONFIGURED generate
    u_fpga : entity work.s100_client_main
      generic map (
        ENABLE_PORT_FE => ENABLE_PORT_FE, ENABLE_WP_INT => ENABLE_WP_INT,
        DMA_CTRL_EN => DMA_CTRL_EN, ENABLE_RAM => ENABLE_RAM,
        ENABLE_SIO2 => ENABLE_SIO2, ENABLE_BOOTROM => ENABLE_BOOTROM,
        SIO_BASE_PORT => SIO_BASE_PORT, SIO_BAUD_DIV => SIO_BAUD_DIV,
        SIO_FIFO_DEPTH => SIO_FIFO_DEPTH, SIO_CTS_ENABLE => SIO_CTS_ENABLE,
        SIO_INT_LINE => SIO_INT_LINE, SIO_INT_ON_RX => SIO_INT_ON_RX,
        SIO_INT_ON_TX => SIO_INT_ON_TX, SIO_LED_STRETCH => SIO_LED_STRETCH,
        ADP_FORCE_ENABLE => ADP_FORCE_ENABLE,
        BOOTROM_DRIVE_PHANTOM => BOOTROM_DRIVE_PHANTOM
      )
      port map (
        clk_100mhz => clk_fpga, led => pin_led,
        f_a => pin_f_a, f_phi => pin_f_phi, f_phlda => pin_f_phlda, f_clock => pin_f_clock,
        f_pinte => pin_f_pinte, f_psync => pin_f_psync, f_pdbin => pin_f_pdbin, f_pwr_n => pin_f_pwr_n,
        f_mwrt => pin_f_mwrt, f_sout => pin_f_sout, f_sinp => pin_f_sinp,
        f_smemr => pin_f_smemr, f_sinta => pin_f_sinta, f_swo_n => pin_f_swo_n,
        ls_dma_tx_oe_n => pin_ls_dma_tx_oe_n, ls_do_tx_oe_n => pin_ls_do_tx_oe_n,
        ls_bus_rx_oe_n => pin_ls_bus_rx_oe_n, ls_di_rx_oe_n => pin_ls_di_rx_oe_n,
        ls_do_rx_oe_n => pin_ls_do_rx_oe_n, ls_di_tx_oe_n => pin_ls_di_tx_oe_n,
        ls_ctl_tx_oe_n => pin_ls_ctl_tx_oe_n,
        ui_sck => pin_ui_sck, ui_latch => pin_ui_latch, ui_mosi => pin_ui_mosi,
        f_d => pin_f_d, f_rdy => pin_f_rdy, f_xrdy => pin_f_xrdy, f_int_n => pin_f_int_n,
        f_hold_n => pin_f_hold_n, f_reset_n => pin_f_reset_n, f_slave_clr_n => pin_f_slave_clr_n,
        f_poc_n => pin_f_poc_n, f_phantom_n => pin_f_phantom_n, f_vi_n => pin_f_vi_n,
        f_dsb_drv => pin_f_dsb_drv, f_cdsb_drv => pin_f_cdsb_drv,
        f_psync_o => pin_f_psync_o, f_pdbin_o => pin_f_pdbin_o, f_pwr_n_o => pin_f_pwr_n_o,
        exp => pin_exp
      );
    c_as_strong <= '0';
    c_fd_strong <= '0';
    led         <= '0';
  end generate;

  -- Output-enable pull-ups R1..R9. Translators stay off only through these
  -- while the FPGA is unconfigured.
  ls_bus_rx_oe_n <= 'H';
  ls_dma_tx_oe_n <= 'H';
  ls_ctl_tx_oe_n <= 'H';
  ls_do_rx_oe_n  <= 'H';
  ls_do_tx_oe_n  <= 'H';
  ls_di_rx_oe_n  <= 'H';
  ls_di_tx_oe_n  <= 'H';

  -- J5 series resistors and XDC pull-ups on the FPGA-side inputs.
  -- Negative run: two same-level drivers on the FPGA expansion port.
  fpga_port(12) <= '1' when J5_FPGA_PORT_FIGHT else 'Z';
  fpga_port(12) <= '1' when J5_FPGA_PORT_FIGHT else 'Z';
  u_j5_pin : entity work.j5_pin_adapt
    port map (fpga => fpga_port, pin => fpga_pin);
  -- Negative run: two same-level drivers on the FPGA expansion pin.
  fpga_pin(12) <= '1' when J5_FPGA_FIGHT else 'Z';
  fpga_pin(12) <= '1' when J5_FPGA_FIGHT else 'Z';
  u_j5_bridge : entity work.j5_fpga_bridge
    port map (fpga => fpga_pin, board => fpga_exp);
  gen_j5 : for i in 0 to 15 generate
    u_j5 : entity work.series_220
      port map (a => fpga_exp(i), b => exp(i));
  end generate;
  fpga_exp(1) <= 'H';
  fpga_exp(3) <= 'H';
  fpga_exp(5) <= 'H';
  fpga_exp(7) <= 'H';
  fpga_exp(8) <= 'H';
  fpga_exp(9) <= 'H';

  -- U5, U6 (74LVC245A RX), U8, U9 (74ACT245 TX) for A0..A15
  u5 : entity work.ttl_74lvc245a port map (dir => '0', oe_n => ls_bus_rx_oe_n, a => f_a(7 downto 0),  b => a(7 downto 0), a_drv => u5_a_drv);
  u6 : entity work.ttl_74lvc245a port map (dir => '0', oe_n => ls_bus_rx_oe_n, a => f_a(15 downto 8), b => a(15 downto 8), a_drv => u6_a_drv);
  u8 : entity work.ttl_74act245  port map (dir => '1', oe_n => ls_dma_tx_oe_n, a => f_a(7 downto 0),  b => a(7 downto 0), b_drv => u8_b_drv);
  u9 : entity work.ttl_74act245  port map (dir => '1', oe_n => ls_dma_tx_oe_n, a => f_a(15 downto 8), b => a(15 downto 8), b_drv => u9_b_drv);

  -- U7: Status RX (74LVC245A)
  u7 : entity work.ttl_74lvc245a
    port map (
      dir => '0', oe_n => ls_bus_rx_oe_n,
      a(0) => f_sout, a(1) => f_sinp, a(2) => f_smemr, a(3) => f_swo_n, a(4) => f_sinta,
      a(5) => nc_u7_a57(0), a(6) => nc_u7_a57(1), a(7) => nc_u7_a57(2),
      b(0) => sout, b(1) => sinp, b(2) => smemr, b(3) => swo_n, b(4) => sinta,
      b(5) => gnd_u7_b57(0), b(6) => gnd_u7_b57(1), b(7) => gnd_u7_b57(2)
    );

  -- U10: Status TX (74ACT245), also pulls sM1/sHLTA/sINTA/sSTACK low during DMA
  u10 : entity work.ttl_74act245
    port map (
      dir => '1', oe_n => ls_dma_tx_oe_n,
      a(0) => f_swo_n, a(1) => f_smemr, a(2) => f_sinp, a(3) => f_sout,
      a(4) => gnd_u10_a47(0), a(5) => gnd_u10_a47(1), a(6) => gnd_u10_a47(2), a(7) => gnd_u10_a47(3),
      b(0) => swo_n, b(1) => smemr, b(2) => sinp, b(3) => sout,
      b(4) => sm1, b(5) => shlta, b(6) => sinta, b(7) => sstack,
      b_drv => u10_b_drv
    );

  -- U11: Always-enabled bus-monitor inputs (74LVC245A)
  u11 : entity work.ttl_74lvc245a
    port map (
      dir => '0', oe_n => '0',
      a(0) => f_psync, a(1) => f_pdbin, a(2) => f_pwr_n, a(3) => f_phlda,
      a(4) => f_phi, a(5) => f_clock, a(6) => f_pinte, a(7) => f_mwrt,
      b(0) => psync, b(1) => pdbin, b(2) => pwr_n, b(3) => phlda,
      b(4) => phi, b(5) => clock, b(6) => pinte, b(7) => mwrt
    );

  -- U12: Dedicated DMA control outputs (74ACT245)
  u12 : entity work.ttl_74act245
    port map (
      dir => '1', oe_n => ls_ctl_tx_oe_n,
      a(0) => f_psync_o, a(1) => f_pdbin_o, a(2) => f_pwr_n_o,
      a(3) => gnd_u12_a37(0), a(4) => gnd_u12_a37(1), a(5) => gnd_u12_a37(2),
      a(6) => gnd_u12_a37(3), a(7) => gnd_u12_a37(4),
      b(0) => psync, b(1) => pdbin, b(2) => pwr_n,
      b(3) => nc_u12_b37(0), b(4) => nc_u12_b37(1), b(5) => nc_u12_b37(2),
      b(6) => nc_u12_b37(3), b(7) => nc_u12_b37(4),
      b_drv => u12_b_drv
    );

  -- U13..U16: Data bus DO/DI RX/TX
  u13 : entity work.ttl_74lvc245a port map (dir => '0', oe_n => ls_do_rx_oe_n, a => f_d, b => do_bus, a_drv => u13_a_drv);
  u14 : entity work.ttl_74act245  port map (dir => '1', oe_n => ls_do_tx_oe_n, a => f_d, b => do_bus, b_drv => u14_b_drv);
  u15 : entity work.ttl_74lvc245a port map (dir => '0', oe_n => ls_di_rx_oe_n, a => f_d, b => di_bus, a_drv => u15_a_drv);
  u16 : entity work.ttl_74act245  port map (dir => '1', oe_n => ls_di_tx_oe_n, a => f_d, b => di_bus, b_drv => u16_b_drv);

  -- U17: 74HC595 LED shift register
  u17 : entity work.ttl_74hc595
    port map (
      ser     => ui_mosi,
      srclk   => ui_sck,
      srclr_n => '1',
      rclk    => ui_latch,
      oe_n    => '0',
      q       => ui_leds,
      qh_p    => nc_u17_qhp
    );

  -- On-board resistors
  poc_n     <= 'H';
  f_psync_o <= 'L';
  f_pdbin_o <= 'L';
  f_pwr_n_o <= 'H';
  f_dsb_drv <= 'L';
  f_cdsb_drv <= 'L';

  -- Q1..Q16: TN0702N3-G bidirectional pass-FETs
  q1  : entity work.oc_mosfet_stage port map (f_sig => f_rdy,         bus_sig => rdy);
  q2  : entity work.oc_mosfet_stage port map (f_sig => f_xrdy,        bus_sig => xrdy);
  q3  : entity work.oc_mosfet_stage port map (f_sig => f_int_n,       bus_sig => int_n);
  q4  : entity work.oc_mosfet_stage port map (f_sig => f_hold_n,      bus_sig => hold_n);
  gen_vi : for i in 0 to 7 generate
    q_vi : entity work.oc_mosfet_stage port map (f_sig => f_vi_n(i), bus_sig => vi_n(i));
  end generate;
  q13 : entity work.oc_mosfet_stage port map (f_sig => f_reset_n,     bus_sig => reset_n);
  q14 : entity work.oc_mosfet_stage port map (f_sig => f_slave_clr_n, bus_sig => slave_clr_n);
  q15 : entity work.oc_mosfet_stage port map (f_sig => f_poc_n,       bus_sig => poc_n);
  q16 : entity work.oc_mosfet_stage port map (f_sig => f_phantom_n,   bus_sig => phantom_n);

  -- Q17..Q20: TN0702N3-G low-side disable switches
  q17 : entity work.oc_lowside_switch port map (gate => f_dsb_drv,  bus_sig => adsb_n);
  q18 : entity work.oc_lowside_switch port map (gate => f_dsb_drv,  bus_sig => sdsb_n);
  q19 : entity work.oc_lowside_switch port map (gate => f_dsb_drv,  bus_sig => dodsb_n);
  q20 : entity work.oc_lowside_switch port map (gate => f_cdsb_drv, bus_sig => cdsb_n);

  bus_drv.a(7 downto 0)   <= u8_b_drv;
  bus_drv.a(15 downto 8)  <= u9_b_drv;
  bus_drv.a(23 downto 16) <= (others => '0');
  bus_drv.do_bus          <= u14_b_drv;
  bus_drv.di_bus          <= u16_b_drv;
  bus_drv.swo_n           <= u10_b_drv(0);
  bus_drv.smemr           <= u10_b_drv(1);
  bus_drv.sinp            <= u10_b_drv(2);
  bus_drv.sout            <= u10_b_drv(3);
  bus_drv.sm1             <= u10_b_drv(4);
  bus_drv.shlta           <= u10_b_drv(5);
  bus_drv.sinta           <= u10_b_drv(6);
  bus_drv.sstack          <= u10_b_drv(7);
  bus_drv.psync           <= u12_b_drv(0);
  bus_drv.pdbin           <= u12_b_drv(1);
  bus_drv.pwr_n           <= u12_b_drv(2);
  bus_drv.pstval_n        <= '0';
  bus_drv.mwrt            <= '0';
  bus_drv.phi             <= '0';
  bus_drv.clock           <= '0';
  bus_drv.phlda           <= '0';
  bus_drv.pwait           <= '0';
  bus_drv.pinte           <= '0';

  fd_own : process (all)
    variable n : natural;
  begin
    for i in 0 to 7 loop
      n := 0;
      if c_fd_strong = '1' then n := n + 1; end if;
      if u13_a_drv(i) = '1' then n := n + 1; end if;
      if u15_a_drv(i) = '1' then n := n + 1; end if;
      assert n <= 1
        report "client F_D(" & integer'image(i) & ") has " & integer'image(n) &
               " strong drivers"
        severity error;
    end loop;
    for i in 0 to 15 loop
      n := 0;
      if c_as_strong = '1' then n := n + 1; end if;
      if i < 8 then
        if u5_a_drv(i) = '1' then n := n + 1; end if;
      else
        if u6_a_drv(i - 8) = '1' then n := n + 1; end if;
      end if;
      assert n <= 1
        report "client F_A(" & integer'image(i) & ") has " & integer'image(n) &
               " strong drivers"
        severity error;
    end loop;
  end process;

  ctl_giveback : process
    variable prev : std_logic := '0';
    variable t0   : time := 0 ns;
  begin
    wait on f_phlda, ls_ctl_tx_oe_n;
    if to_x01(prev) = '1' and to_x01(f_phlda) = '0' and
       to_x01(ls_ctl_tx_oe_n) = '0' then
      ctl_giveback_ok <= true;
      t0 := now;
      loop
        wait on f_phlda, ls_ctl_tx_oe_n for 340 ns - (now - t0);
        if to_x01(f_phlda) = '1' then
          exit;
        elsif f_phlda'event and to_x01(f_phlda) = '0' then
          if to_x01(ls_ctl_tx_oe_n) = '0' then
            t0 := now;
            ctl_giveback_ok <= true;
          else
            exit;
          end if;
        elsif to_x01(ls_ctl_tx_oe_n) /= '0' then
          exit;
        elsif (now - t0) >= 340 ns then
          exit;
        end if;
      end loop;
      ctl_giveback_ok <= false;
    end if;
    prev := f_phlda;
  end process;

  win_own : postponed process (all)
  begin
    if not FPGA_UNCONFIGURED then
      -- DI transmit only as a slave read, with pHLDA low.
      -- Use the FPGA-side samples. The receive translators delay the bus, so a
      -- bus-level compare would fail during the legal disable delay.
      if to_x01(ls_di_tx_oe_n) = '0' and (to_x01(f_phlda) = '1' or to_x01(f_pdbin) = '0') then
        assert false report "client DI transmit enable is on outside the slave-read window" severity error;
      end if;
      -- Address, DO and control transmit only after the master has granted the bus.
      if to_x01(ls_dma_tx_oe_n) = '0' and to_x01(f_phlda) = '0' then
        assert false report "client address/status transmit enable is on while pHLDA is low" severity error;
      end if;
      if to_x01(ls_do_tx_oe_n) = '0' and to_x01(f_phlda) = '0' then
        assert false report "client DO transmit enable is on while pHLDA is low" severity error;
      end if;
      -- Give-back holds the control drivers for 27 clocks (270 ns) after
      -- FPGA pHLDA falls. IEEE 696 tOV is a 200 ns minimum. The permission
      -- stays open for that hold plus translator delay, at most 340 ns.
      if to_x01(ls_ctl_tx_oe_n) = '0' and to_x01(f_phlda) = '0' and not ctl_giveback_ok then
        assert false report "client control transmit enable is on while pHLDA is low" severity error;
      end if;
      -- Shared F_D: a receiver toward the FPGA must not overlap a transmitter or the FPGA drive.
      if c_fd_strong = '1' and (to_x01(ls_do_rx_oe_n) = '0' or to_x01(ls_di_rx_oe_n) = '0') then
        assert false report "client F_D receive enable overlaps FPGA drive" severity error;
      end if;
      if to_x01(ls_do_rx_oe_n) = '0' and to_x01(ls_di_tx_oe_n) = '0' then
        assert false report "client DO receive and DI transmit enables overlap" severity error;
      end if;
      if to_x01(ls_di_rx_oe_n) = '0' and to_x01(ls_do_tx_oe_n) = '0' then
        assert false report "client DI receive and DO transmit enables overlap" severity error;
      end if;
      if oc_pin_bad(f_rdy) or oc_pin_bad(f_xrdy) or oc_pin_bad(f_int_n) or oc_pin_bad(f_hold_n) or
         oc_pin_bad(f_reset_n) or oc_pin_bad(f_slave_clr_n) or oc_pin_bad(f_poc_n) or
         oc_pin_bad(f_phantom_n) or oc_pin_bad(f_vi_n) then
        assert false report "client open-collector FPGA pin is not 0 or released" severity error;
      end if;
    end if;
  end process;
end architecture behav;
