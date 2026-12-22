-------------------------------------------------------------------------------
-- tb_s100_sio2.vhdl - Co-simulation testbench for the SIO-2 serial personality and the
-- boot ROM personality of the Rev 2 client (personality_sio2, personality_bootrom,
-- usart8251) behind the real S-100 bus path (master board, backplane, client board in
-- all three stages BEHAV / STRUCT / TIMING, see tb_s100_system.vhdl).
--
-- The host side of the J5 "serial v1" adapter is modelled by uart_terminal_model; the
-- bus master is the unchanged test_master_8080 sequencer, driven either by this
-- testbench (single IN/OUT/memory cycles, back-to-back pairs) or by
-- cpu8080_model (real 8080 code: the boot ROM loader).
--
-- CFG selects the personality set and the baud rate (one simulator run each):
--   FAST      RAM + SIO-2 + boot ROM, BAUD_DIV 8 (accelerated 100x), CTS and RX
--             interrupt enabled: all register, serial, flow control, ROM and RAM tests
--   LOADER    RAM + SIO-2 + boot ROM with PHANTOM* drive, BAUD_DIV 16: the 8080 model runs
--             the hex loader and a loaded test program, terminal honours RTS
--   REAL_BAUD SIO-2 only, BAUD_DIV 651 (9600 baud at 100 MHz), ADP_OE_N forced
--   SIO_ONLY  SIO-2 only without RAM and boot ROM, BAUD_DIV 8
--   PHANTOM   boot ROM with PHANTOM* drive (client RAM off) plus a second 64 KiB memory
--             card (s100_mem_card_model) that honours PHANTOM*: only the ROM may answer
--             0000h..00FFh while the overlay is active, the other card after OUT FDh, no
--             contention, PHANTOM* released in reset / overlay off, IEEE 696 tPOV monitors
-- Pass criterion: no failed check, no monitor error, all coverage minimums reached,
-- "SIO2 RESULT [cfg/stage]: PASS".
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use work.s100_pkg.all;
use work.cosim_ctrl_pkg.all;
use work.s100_timing_pkg.all;
use work.uart_model_pkg.all;
use work.uart_term_pkg.all;
use work.bootrom_image_pkg.all;
use work.sio2_testprog_pkg.all;
use work.s100_mem_card_pkg.all;
use work.s100_own_pkg.all;

entity tb_s100_sio2 is
  generic (
    SIM_STAGE       : string  := "BEHAV";
    CORNER          : string  := "TYP";
    CFG             : string  := "FAST";
    CLIENT_PHASE_PS : natural := 0
  );
end entity tb_s100_sio2;

architecture sim of tb_s100_sio2 is

  function cfg_ram return boolean is begin return CFG /= "SIO_ONLY" and CFG /= "PHANTOM"; end function;
  function cfg_rom return boolean is begin return CFG = "FAST" or CFG = "LOADER" or CFG = "PHANTOM"; end function;
  function cfg_drive return boolean is begin return CFG = "LOADER" or CFG = "PHANTOM"; end function;
  function cfg_other return boolean is begin return CFG = "PHANTOM"; end function;
  function cfg_serial return boolean is begin return CFG /= "LOADER" and CFG /= "PHANTOM"; end function;
  function cfg_cts return boolean is begin return CFG = "FAST" or CFG = "SIO_ONLY"; end function;
  function cfg_int return boolean is begin return CFG = "FAST"; end function;
  function cfg_force_adp return boolean is begin return CFG = "REAL_BAUD"; end function;
  function cfg_full return boolean is begin return CFG = "FAST" or CFG = "SIO_ONLY"; end function;
  function cfg_baud_div return positive is
  begin
    if CFG = "REAL_BAUD" then return 651;
    elsif CFG = "LOADER" then return 16;
    else return 8;
    end if;
  end function;

  function sel_time(stage : string; dly : time) return time is
  begin
    if stage = "TIMING" then return dly; else return 0 ns; end if;
  end function;

  constant CLK_PERIOD  : time := 10 ns;
  constant POC_CLKS_C  : positive := 250;
  constant CORNER_C    : corner_t := to_corner(CORNER);
  constant T_MWRT_DLY  : time := sel_time(SIM_STAGE, CPA_ASSUMED);

  constant BAUD_DIV_C  : positive := cfg_baud_div;
  constant BIT_T       : time := BAUD_DIV_C * 16 * CLK_PERIOD;
  constant INT_LINE_C  : natural := 3;
  constant LED_STRETCH_C : positive := 2000;     -- 20 us
  constant FIFO_DEPTH_C  : positive := 16;
  constant HI_WATER_C    : natural := 12;        -- RTS_N inactive from this FIFO fill
  constant LO_WATER_C    : natural := 8;         -- RTS_N active again at or below this fill
  constant EDGE_TOL      : time := 25 ns;        -- terminal edge check tolerance

  constant P_DATA : std_logic_vector(7 downto 0) := x"02";
  constant P_CTL  : std_logic_vector(7 downto 0) := x"03";
  constant P_ROM_OFF : std_logic_vector(7 downto 0) := x"FD";

  type slv8_arr_t is array (natural range <>) of std_logic_vector(7 downto 0);
  constant MANUAL_CHARS : slv8_arr_t(0 to 1) := (x"41", x"7E");
  function sample_cnt return natural is   -- REAL_BAUD frames last 1 ms: keep one character there
  begin
    if cfg_full then return 2; else return 1; end if;
  end function;

  -- IEEE 696-1983 Table 8 / Fig. 15: PHANTOM* overlaps pDBIN and pWR* by at least tPOV.
  constant T_IEEE_TPOV      : time := 30 ns;
  -- Derived (not in the standard): shortest address-valid-to-strobe time with pSTVAL*
  -- is tAST (70 ns) + tSTDB (20 ns) = 90 ns; minus tPOV leaves this budget for the
  -- delay from a valid window address to PHANTOM* low at the bus.
  constant T_PH_ASSERT_BUDGET : time := 90 ns - T_IEEE_TPOV;
  -- ASSUMPTION: release (PHANTOM* high before a strobe outside the window) needs the same
  -- 30 ns as the assertion; the standard gives no number for it.
  constant T_PH_RELEASE_SETUP : time := T_IEEE_TPOV;
  -- ASSUMPTION: after the end of reset or of the overlay the FPGA needs no more than this
  -- (synchronizers, register, FET) before PHANTOM* must be released.
  constant T_PH_SETTLE        : time := 300 ns;

  constant MODE_8N1  : std_logic_vector(7 downto 0) := x"4E";  -- x16, 8 bits, no parity, 1 stop
  constant CMD_RUN   : std_logic_vector(7 downto 0) := x"37";  -- TxEN DTR RxE ER RTS
  constant CMD_RUN_NER : std_logic_vector(7 downto 0) := x"27";  -- same without error reset

  signal clk_100mhz   : std_logic := '0';
  signal clk_client   : std_logic := '0';
  signal sim_done     : boolean   := false;

  signal a            : std_logic_vector(23 downto 0);
  signal do_bus       : std_logic_vector(7 downto 0);
  signal di_bus       : std_logic_vector(7 downto 0);
  signal psync, pstval_n, pdbin, pwr_n, mwrt, sm1, sout, sinp, smemr, shlta, sinta : std_logic;
  signal swo_n, sstack, phi, clock, phlda, pwait, pinte, rdy, xrdy, int_n, nmi_n : std_logic;
  signal hold_n, pwrfail_n : std_logic;
  signal vi_n         : std_logic_vector(7 downto 0);
  signal tma_n        : std_logic_vector(3 downto 0);
  signal adsb_n, sdsb_n, dodsb_n, cdsb_n, reset_n, slave_clr_n, poc_n, phantom_n, ssw_dsb_n : std_logic;
  signal m_led, c_led : std_logic;
  signal c_ui_leds    : std_logic_vector(7 downto 0);
  signal cpa_cd       : std_logic_vector(7 downto 0);

  signal tb_reset_pull     : std_logic := '0';
  signal tb_slave_clr_pull : std_logic := '0';
  signal tb_phantom_pull   : std_logic := '0';
  signal tb_deposit        : std_logic := '0';
  signal ovl_exp           : boolean := true;
  signal ovl_off_t         : time := 0 ns;
  signal poc_released      : boolean := false;
  signal ctl_overlap_ok    : boolean;
  signal m_bus_drv         : push_drv_t;
  signal c_bus_drv         : push_drv_t;
  -- FPGA pins whose board pulls keep the translator driving after the FPGA
  -- releases the pin. '0' or '1' means the FPGA is still driving.
  signal m_f_phi           : std_logic;
  signal m_f_clock         : std_logic;
  signal m_f_pwait         : std_logic;
  signal m_f_pinte         : std_logic;
  signal m_f_sstack        : std_logic;
  signal other_di_strong   : std_logic_vector(7 downto 0) := (others => '0');
  signal cpa_mwrt_strong   : std_logic;

  -- J5 and the host side of the serial adapter
  signal exp          : work.j5_pkg.j5_logic_vector(15 downto 0);
  signal tb_j5_low    : std_logic_vector(15 downto 0) := (others => 'Z');
  signal dma_busy     : std_logic := '0';
  signal term_rxd     : std_logic;
  signal term_txd     : std_logic;
  signal term_rts_n   : std_logic;
  signal rxd_line     : std_logic;
  signal tb_cts_n     : std_logic := '0';
  signal tb_dsr_n     : std_logic := '0';
  signal loop_en      : std_logic := '0';

  -- bus master selection: testbench (tst_cmd) or 8080 model (cpu_cmd)
  signal tst_cmd      : cosim_cmd_t := COSIM_CMD_INIT;
  signal cpu_cmd      : cosim_cmd_t := COSIM_CMD_INIT;
  signal cpu_run      : std_logic := '0';
  signal cpu_halted   : std_logic;
  signal cpu_instr    : natural;
  signal cpu_pc       : std_logic_vector(15 downto 0);

  signal fail_cnt        : natural := 0;
  signal pass_cnt        : natural := 0;
  signal cont_err_cnt    : natural := 0;
  signal di_err_cnt      : natural := 0;
  signal exp_err_cnt     : natural := 0;
  signal dma_keep_err_cnt : natural := 0;

  signal cov_cont_cycles : natural := 0;
  signal cov_di_valid    : natural := 0;
  signal cov_di_release  : natural := 0;
  signal cov_sio_in      : natural := 0;
  signal cov_sio_out     : natural := 0;
  signal cov_win_rd      : natural := 0;
  signal cov_exp_chk     : natural := 0;
  signal cov_ph_in_low   : natural := 0;
  signal cov_ph_out_low  : natural := 0;
  signal cov_ph_in_high  : natural := 0;
  signal max_di_valid_ns : time := 0 ns;
  signal max_di_rel_ns   : time := 0 ns;

  signal oc_rd_ans, oc_rd_blk, oc_wr_ok, oc_wr_blk : natural := 0;
  signal oc_bd_we        : std_logic := '0';
  signal oc_bd_addr      : std_logic_vector(15 downto 0) := (others => '0');
  signal oc_bd_data      : std_logic_vector(7 downto 0) := (others => '0');

  signal ph_err_edge, ph_err_lvl, ph_err_stb, ph_err_hld : natural := 0;
  signal ph_err_cnt      : natural;
  signal di_x_err_cnt    : natural := 0;
  signal rst_active      : boolean := false;
  signal rst_t0          : time := 0 ns;
  signal rst_end_t       : time := 0 ns;
  signal max_ph_after_rst : time := 0 ns;
  signal ph_fall_cnt     : natural := 0;
  signal ph_fall_t       : time := 0 ns;
  signal ph_rise_t       : time := 0 ns;
  signal a_evt_t         : time := 0 ns;
  signal cov_ph_stb_on   : natural := 0;
  signal cov_ph_stb_off  : natural := 0;
  signal cov_ph_stb_nw   : natural := 0;
  signal cov_ph_rst_win  : natural := 0;
  signal cov_ph_off_win  : natural := 0;
  signal cov_ph_hold     : natural := 0;
  signal min_ph_setup    : time := time'high;
  signal min_ph_rel_setup : time := time'high;
  signal max_ph_assert   : time := 0 ns;
  signal max_ph_release  : time := 0 ns;
  signal min_ph_hold     : time := time'high;
  signal min_ph_edge_after : time := time'high;
  signal pwr_fall_t      : time := 0 ns;
  signal pwr_rise_t      : time := 0 ns;
  signal max_ph_off_dly  : time := 0 ns;

  signal cov_sweep_early : natural := 0;
  signal cov_sweep_late  : natural := 0;

  function all_01(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) /= '0' and v(i) /= '1' then return false; end if;
    end loop;
    return true;
  end function;

  function is_weak_high(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) /= 'H' and v(i) /= 'Z' then return false; end if;
    end loop;
    return true;
  end function;

  function has_x_or_u(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) = 'X' or v(i) = 'U' or v(i) = 'W' or v(i) = '-' then return true; end if;
    end loop;
    return false;
  end function;

  -- Content of the second memory card: default pattern, complement of the ROM image
  -- under the ROM window (loaded through its back door), so that a second driver on DI
  -- always disagrees with the ROM in every bit.
  function oc_exp(addr : std_logic_vector(15 downto 0)) return std_logic_vector is
  begin
    if addr(15 downto 8) = x"00" then
      return not BOOTROM_IMAGE(to_integer(unsigned(addr(7 downto 0))));
    end if;
    return mem_card_default(addr);
  end function;

  function t_min(x, y : time) return time is begin if x < y then return x; else return y; end if; end function;
  function t_max(x, y : time) return time is begin if x > y then return x; else return y; end if; end function;

  function hex_nibble(c : character) return natural is
  begin
    case c is
      when '0' to '9' => return character'pos(c) - character'pos('0');
      when 'A' to 'F' => return character'pos(c) - character'pos('A') + 10;
      when 'a' to 'f' => return character'pos(c) - character'pos('a') + 10;
      when others => return 0;
    end case;
  end function;

  function ch_to_slv(c : character) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned(character'pos(c), 8));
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

  -- Lines the shared master enable drives, plus the always-enabled state
  -- lines. DO is not in this set: it releases on pHLDA. DI is not driven
  -- by the master. MWRT is driven only when JP1 is closed.
  function master_holds_bus(d : push_drv_t) return boolean is
  begin
    return all_drv(d.a)
      and d.psync = '1' and d.pstval_n = '1' and d.pdbin = '1' and d.pwr_n = '1'
      and d.sm1 = '1' and d.sout = '1' and d.sinp = '1' and d.smemr = '1'
      and d.shlta = '1' and d.sinta = '1' and d.swo_n = '1' and d.sstack = '1'
      and d.phi = '1' and d.phlda = '1' and d.pwait = '1'
      and d.clock = '1' and d.pinte = '1';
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

begin

  clk_100mhz <= not clk_100mhz after CLK_PERIOD / 2 when not sim_done else '0';

  client_clk_gen : process
  begin
    clk_client <= '0';
    wait for CLIENT_PHASE_PS * 1 ps + CLK_PERIOD / 2;
    while not sim_done loop
      clk_client <= '1';
      wait for CLK_PERIOD / 2;
      clk_client <= '0';
      wait for CLK_PERIOD / 2;
    end loop;
    wait;
  end process;

  -- Per-testbench watchdog (the LOADER run is the longest one).
  watchdog : process
    variable limit : time;
  begin
    if CFG = "LOADER" then
      limit := 80 ms;
    elsif CFG = "REAL_BAUD" then
      limit := 12 ms;
    else
      limit := 12 ms;
    end if;
    wait for limit;
    if not sim_done then
      assert false report "WATCHDOG TIMEOUT at " & time'image(limit) & " (" & CFG & ")" severity failure;
    end if;
    wait;
  end process;

  -----------------------------------------------------------------------------
  -- Boards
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
    m_f_phi    <= <<signal .tb_s100_sio2.gen_behav.u_master.f_phi    : std_logic>>;
    m_f_clock  <= <<signal .tb_s100_sio2.gen_behav.u_master.f_clock  : std_logic>>;
    m_f_pwait  <= <<signal .tb_s100_sio2.gen_behav.u_master.f_pwait  : std_logic>>;
    m_f_pinte  <= <<signal .tb_s100_sio2.gen_behav.u_master.f_pinte  : std_logic>>;
    m_f_sstack <= <<signal .tb_s100_sio2.gen_behav.u_master.f_sstack : std_logic>>;

    u_client : entity work.client_board_behav
      generic map (
        DMA_CTRL_EN => true, ENABLE_PORT_FE => true, ENABLE_WP_INT => true,
        ENABLE_RAM => cfg_ram, ENABLE_SIO2 => true, ENABLE_BOOTROM => cfg_rom,
        SIO_BASE_PORT => P_DATA, SIO_BAUD_DIV => BAUD_DIV_C, SIO_FIFO_DEPTH => FIFO_DEPTH_C,
        SIO_CTS_ENABLE => cfg_cts, SIO_INT_LINE => INT_LINE_C, SIO_INT_ON_RX => cfg_int,
        SIO_INT_ON_TX => false, SIO_LED_STRETCH => LED_STRETCH_C,
        ADP_FORCE_ENABLE => cfg_force_adp, BOOTROM_DRIVE_PHANTOM => cfg_drive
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
        exp => exp, bus_drv => c_bus_drv
      );
  end generate;

  gen_struct : if SIM_STAGE = "STRUCT" or SIM_STAGE = "TIMING" generate
    u_master : entity work.master_board_struct
      generic map (
        POC_CLKS => POC_CLKS_C, JP1_CLOSED => false,
        TIMING_EN => (SIM_STAGE = "TIMING"), CORNER => CORNER_C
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
    m_f_phi    <= <<signal .tb_s100_sio2.gen_struct.u_master.fpga_f_phi    : std_logic>>;
    m_f_clock  <= <<signal .tb_s100_sio2.gen_struct.u_master.fpga_f_clock  : std_logic>>;
    m_f_pwait  <= <<signal .tb_s100_sio2.gen_struct.u_master.fpga_f_pwait  : std_logic>>;
    m_f_pinte  <= <<signal .tb_s100_sio2.gen_struct.u_master.fpga_f_pinte  : std_logic>>;
    m_f_sstack <= <<signal .tb_s100_sio2.gen_struct.u_master.fpga_f_sstack : std_logic>>;

    u_client : entity work.client_board_struct
      generic map (
        DMA_CTRL_EN => true, ENABLE_PORT_FE => true, ENABLE_WP_INT => true,
        ENABLE_RAM => cfg_ram, ENABLE_SIO2 => true, ENABLE_BOOTROM => cfg_rom,
        SIO_BASE_PORT => P_DATA, SIO_BAUD_DIV => BAUD_DIV_C, SIO_FIFO_DEPTH => FIFO_DEPTH_C,
        SIO_CTS_ENABLE => cfg_cts, SIO_INT_LINE => INT_LINE_C, SIO_INT_ON_RX => cfg_int,
        SIO_INT_ON_TX => false, SIO_LED_STRETCH => LED_STRETCH_C,
        ADP_FORCE_ENABLE => cfg_force_adp, BOOTROM_DRIVE_PHANTOM => cfg_drive,
        TIMING_EN => (SIM_STAGE = "TIMING"), CORNER => CORNER_C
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
        exp => exp, bus_drv => c_bus_drv
      );
  end generate;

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
    port map (pwr_n => pwr_n, sout => sout, deposit => tb_deposit, mwrt => mwrt,
              mwrt_strong => cpa_mwrt_strong);

  gen_other : if cfg_other generate
    u_other : entity work.s100_mem_card_model
      port map (
        a => a(15 downto 0), do_bus => do_bus, di_bus => di_bus,
        pdbin => pdbin, mwrt => mwrt, smemr => smemr, phantom_n => phantom_n,
        bd_we => oc_bd_we, bd_addr => oc_bd_addr, bd_data => oc_bd_data,
        rd_answered => oc_rd_ans, rd_blocked => oc_rd_blk,
        wr_stored => oc_wr_ok, wr_blocked => oc_wr_blk,
        di_strong => other_di_strong
      );
  end generate;

  reset_n     <= '0' when tb_reset_pull     = '1' else 'Z';
  slave_clr_n <= '0' when tb_slave_clr_pull = '1' else 'Z';
  phantom_n   <= '0' when tb_phantom_pull   = '1' else 'Z';

  -- Bus master: the 8080 model drives the sequencer while cpu_run = '1'.
  cosim_cmd <= cpu_cmd when cpu_run = '1' else tst_cmd;

  u_cpu : entity work.cpu8080_model
    port map (
      run => cpu_run, cmd => cpu_cmd, rsp => cosim_rsp,
      halted => cpu_halted, instr_count => cpu_instr, pc_out => cpu_pc
    );

  -----------------------------------------------------------------------------
  -- J5 adapter side: terminal, pulls, monitors for the unused pins
  -----------------------------------------------------------------------------
  u_term : entity work.uart_terminal_model
    port map (txd_in => term_txd, rxd_out => term_rxd, rts_n_in => term_rts_n);

  term_txd   <= to_x01(exp(0));
  term_rts_n <= to_x01(exp(2));
  rxd_line   <= to_x01(exp(0)) when loop_en = '1' else term_rxd;
  exp(1)     <= rxd_line;
  exp(3)     <= tb_cts_n;
  exp(5)     <= tb_dsr_n;
  -- Unused J5 pins stay undriven. A board or XDC pull-up then reads 'H'.
  -- Driving them high from the bench would hide a missing pull-up.
  exp(4)     <= tb_j5_low(4);
  exp(6)     <= 'Z';
  exp(7)     <= tb_j5_low(7);
  exp(8)     <= tb_j5_low(8);
  exp(9)     <= tb_j5_low(9);
  exp(15 downto 12) <= work.j5_pkg.to_j5(tb_j5_low(15 downto 12));

  -- J5 pins that must stay Hi-Z (EXP4, EXP6 unless forced, EXP7..9 inputs/tied off,
  -- EXP12..15 reserved), TXD1/RTS1_N/LEDs never undefined after the power-on clear.
  -- ADP_OE_N must also stay off while POC*/RESET* is active (safe default).
  exp_mon : process (exp)
  begin
    if to_x01(poc_n) = '0' and now > 50 ns and exp(6) = '0' then
      exp_err_cnt <= exp_err_cnt + 1;
      assert false report "ADP_OE_N low during POC*/RESET* (not a safe default)" severity error;
    end if;
    if poc_released then
      cov_exp_chk <= cov_exp_chk + 1;
      for i in exp'range loop
        case i is
          when 4 | 12 | 13 | 14 | 15 =>
            if exp(i) = '0' or exp(i) = '1' or exp(i) = 'X' then
              exp_err_cnt <= exp_err_cnt + 1;
              assert false report "J5 EXP" & integer'image(i) & " is " & std_logic'image(exp(i)) &
                                  ", reserved pin driven by the FPGA" severity error;
            end if;
          when 6 =>
            if not cfg_force_adp and (exp(6) = '0' or exp(6) = '1' or exp(6) = 'X') then
              exp_err_cnt <= exp_err_cnt + 1;
              assert false report "ADP_OE_N (EXP6) driven although ADP_FORCE_ENABLE is false" severity error;
            end if;
          when 0 | 2 | 10 | 11 =>
            -- A same-level second driver resolves to 'X'. '0' or '1' alone
            -- is not enough: the pin must be driven by one driver.
            if exp(i) /= '0' and exp(i) /= '1' then
              exp_err_cnt <= exp_err_cnt + 1;
              assert false report "J5 EXP" & integer'image(i) & " is " & std_logic'image(exp(i)) &
                                  " (output expected to be driven 0/1, a same-level second driver is X)"
                                  severity error;
            end if;
          when others => null;
        end case;
      end loop;
    end if;
  end process;

  -- The 220 ohm series model needs a moment to pass a pull-up or a low drive.
  -- A level that is still wrong after 20 ns is a missing pull-up or a stuck drive.
  j5_in_mon : process
    variable bad : boolean;
  begin
    wait on exp(7), exp(8), exp(9), tb_j5_low, poc_released;
    if poc_released then
      bad := false;
      for i in 7 to 9 loop
        if tb_j5_low(i) = '0' then
          bad := bad or exp(i) /= '0';
        else
          bad := bad or exp(i) /= 'H';
        end if;
      end loop;
      if bad then
        wait for 20 ns;
        for i in 7 to 9 loop
          if tb_j5_low(i) = '0' then
            if exp(i) /= '0' then
              assert false report "J5 EXP" & integer'image(i) &
                " did not follow the bench pull to low" severity error;
            end if;
          elsif exp(i) /= 'H' then
            assert false report "J5 EXP" & integer'image(i) & " is " & std_logic'image(exp(i)) &
                                ", expected the XDC pull-up (missing pull-up or FPGA drive)" severity error;
          end if;
        end loop;
      end if;
    end if;
  end process;

  -----------------------------------------------------------------------------
  -- Bus monitors
  -----------------------------------------------------------------------------
  -- IEEE 696 Table 9 tOV window. tOV = control-line overlap time.
  u_tov : entity work.s100_tov_window
    port map (phlda => phlda, cdsb_n => cdsb_n, client_ctl => c_bus_drv.psync,
              overlap_ok => ctl_overlap_ok);

  -- Watch from the pHLDA rise. The test runner can still be finishing the
  -- OUT cycle that requested DMA, so a check that starts only after that
  -- cycle misses a short release. DO releases on pHLDA and is not in this set.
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

  -- tOV is a minimum overlap. A client take-over or give-back shorter than
  -- 200 ns fails. tOV = IEEE 696 Table 9 overlap time.
  tov_min : process
    variable t0 : time;
    variable saw : boolean;
  begin
    wait until to_x01(poc_n) = '1';
    loop
      wait until to_x01(phlda) = '1';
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
        assert now - t0 >= 200 ns
          report "pSYNC take-over overlap " & time'image(now - t0) &
                 " is shorter than IEEE 696 tOV 200 ns"
          severity error;
      elsif c_bus_drv.psync = '1' then
        assert false
          report "pSYNC take-over had no overlap between the master and the client"
          severity error;
      end if;
      if to_x01(phlda) = '1' then
        wait until to_x01(phlda) = '0';
      end if;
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
          assert now - t0 >= 200 ns
            report "pSYNC give-back overlap " & time'image(now - t0) &
                   " is shorter than IEEE 696 tOV 200 ns"
            severity error;
        else
          assert false
            report "pSYNC give-back had no overlap between the master and the client"
            severity error;
        end if;
      end if;
    end loop;
  end process;

  -- Postponed so the tOV window flag has settled in the same time step as pHLDA.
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
      both.di_bus(i) := add_drv(both.di_bus(i), other_di_strong(i));
    end loop;
    both.mwrt := add_drv(both.mwrt, cpa_mwrt_strong);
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

  contention_mon : process (clk_100mhz)
  begin
    if rising_edge(clk_100mhz) then
      if poc_released then
        cov_cont_cycles <= cov_cont_cycles + 1;
        if has_x_or_u(a) or has_x_or_u(do_bus) or has_x_or_u(di_bus) or
           psync = 'X' or pdbin = 'X' or pwr_n = 'X' or sout = 'X' or sinp = 'X' or
           smemr = 'X' or swo_n = 'X' or phantom_n = 'X' then
          cont_err_cnt <= cont_err_cnt + 1;
          assert false report "Contention/X detected on the S-100 bus: A=" & to_string(a) &
                              " DO=" & to_string(do_bus) & " DI=" & to_string(di_bus) &
                              " pSYNC/pDBIN/pWR*=" & std_logic'image(psync) & std_logic'image(pdbin) &
                              std_logic'image(pwr_n) & " sOUT/sINP/sMEMR=" & std_logic'image(sout) &
                              std_logic'image(sinp) & std_logic'image(smemr) &
                              " PHANTOM*=" & std_logic'image(phantom_n) severity error;
        end if;
      end if;
    end if;
  end process;

  -- DI valid within 70 ns of pDBIN rising and released within 70 ns after it falls
  -- (2 MHz timing, same limits as tb_s100_system), for memory and I/O reads.
  di_timing_mon : process
    variable t_start : time;
    variable elapsed : time;
    variable a8      : std_logic_vector(7 downto 0);
    variable is_sio  : boolean;
    variable is_rom  : boolean;
    variable is_mem  : boolean;
  begin
    wait until poc_released;
    loop
      wait until rising_edge(pdbin) and pdbin = '1';
      if to_x01(smemr) = '1' or to_x01(sinp) = '1' then
        t_start := now;
        a8 := to_x01(a(7 downto 0));
        is_sio := to_x01(sinp) = '1' and a8(7 downto 1) = P_DATA(7 downto 1);
        is_rom := to_x01(smemr) = '1' and to_x01(a(15 downto 8)) = x"00";
        is_mem := (cfg_ram or cfg_other) and to_x01(smemr) = '1' and
                  not (tb_phantom_pull = '1' and not (cfg_rom and is_rom));
        if not is_weak_high(di_bus) then
          di_err_cnt <= di_err_cnt + 1;
          assert false report "Break-before-make violation: DI bus already driven at pDBIN rising" severity error;
        end if;
        while not all_01(di_bus) loop
          elapsed := now - t_start;
          if elapsed >= 70 ns then exit; end if;
          wait on di_bus for (70 ns - elapsed);
        end loop;
        elapsed := now - t_start;
        if not (all_01(di_bus) and elapsed <= 70 ns) then
          -- an unanswered cycle (nobody drives DI) is expected for SIO_ONLY memory reads
          if is_sio or is_mem then
            di_err_cnt <= di_err_cnt + 1;
            assert false report "2 MHz timing violation: DI not valid within 70 ns after pDBIN rising (elapsed=" &
                                time'image(elapsed) & ")" severity error;
          end if;
        else
          cov_di_valid <= cov_di_valid + 1;
          if elapsed > max_di_valid_ns then max_di_valid_ns <= elapsed; end if;
        end if;
        if is_sio then cov_sio_in <= cov_sio_in + 1; end if;
        if is_rom and (cfg_rom or cfg_ram) then cov_win_rd <= cov_win_rd + 1; end if;
      end if;

      wait until falling_edge(pdbin) and pdbin'last_value = '1';
      t_start := now;
      while not is_weak_high(di_bus) loop
        elapsed := now - t_start;
        if elapsed >= 70 ns then exit; end if;
        wait on di_bus for (70 ns - elapsed);
      end loop;
      elapsed := now - t_start;
      if not (is_weak_high(di_bus) and elapsed <= 70 ns) then
        di_err_cnt <= di_err_cnt + 1;
        assert false report "2 MHz timing violation: DI not released within 70 ns after pDBIN falling (elapsed=" &
                            time'image(elapsed) & ")" severity error;
      end if;
      cov_di_release <= cov_di_release + 1;
      if elapsed > max_di_rel_ns then max_di_rel_ns <= elapsed; end if;
    end loop;
  end process;

  sio_out_mon : process (pwr_n)
  begin
    if rising_edge(pwr_n) and poc_released and to_x01(sout) = '1' and
       to_x01(a(7 downto 1)) = P_DATA(7 downto 1) then
      cov_sio_out <= cov_sio_out + 1;
    end if;
  end process;

  -- PHANTOM* drive of the boot ROM: low exactly for the window while the overlay is
  -- active (only in the configuration with BOOTROM_DRIVE_PHANTOM); with the
  -- testbench pull released.
  phantom_mon : process (pdbin, pwr_n)
    variable in_win : boolean;
  begin
    if poc_released and tb_phantom_pull = '0' and
       ((rising_edge(pdbin) and to_x01(smemr) = '1') or
        (falling_edge(pwr_n) and to_x01(sout) = '0' and to_x01(sinp) = '0' and to_x01(mwrt) = '1')) then
      in_win := to_x01(a(15 downto 8)) = x"00";
      if phantom_n = '0' then
        if in_win then cov_ph_in_low <= cov_ph_in_low + 1;
        else cov_ph_out_low <= cov_ph_out_low + 1; end if;
      elsif in_win then
        cov_ph_in_high <= cov_ph_in_high + 1;
      end if;
    end if;
  end process;

  -----------------------------------------------------------------------------
  -- PHANTOM* monitors (configurations with PHANTOM* drive). They watch the bus only:
  -- the expected overlay state is rebuilt from RESET*/POC* and OUT FDh on the bus.
  -----------------------------------------------------------------------------
  ovl_track : process (reset_n, poc_n, pwr_n)
  begin
    if to_x01(reset_n) = '0' or to_x01(poc_n) = '0' then
      ovl_exp <= true;
    elsif rising_edge(pwr_n) and to_x01(sout) = '1' and to_x01(a(7 downto 0)) = P_ROM_OFF then
      ovl_exp   <= false;
      ovl_off_t <= now;
    end if;
  end process;

  rst_track : process (reset_n, poc_n)
  begin
    if to_x01(reset_n) = '0' or to_x01(poc_n) = '0' then
      if not rst_active then rst_t0 <= now; end if;
      rst_active <= true;
    else
      if rst_active then rst_end_t <= now; end if;
      rst_active <= false;
    end if;
  end process;

  pwr_edge_mon : process (pwr_n)
  begin
    if falling_edge(pwr_n) then pwr_fall_t <= now; end if;
    if rising_edge(pwr_n)  then pwr_rise_t <= now; end if;
  end process;

  ph_err_cnt <= ph_err_edge + ph_err_lvl + ph_err_stb + ph_err_hld;

  -- Edge times of PHANTOM* and of the address bus, and edges that must not happen.
  ph_edge_mon : process (phantom_n, a(15 downto 8))
  begin
    if a(15 downto 8)'event then
      a_evt_t <= now;
    end if;
    if cfg_drive and falling_edge(phantom_n) then
      ph_fall_t   <= now;
      ph_fall_cnt <= ph_fall_cnt + 1;
      if rst_active and now - rst_t0 > T_PH_SETTLE and now > 50 ns then
        ph_err_edge <= ph_err_edge + 1;
        assert false report "PHANTOM* asserted during RESET*/POC* (" & time'image(now - rst_t0) &
                            " after reset start)" severity error;
      elsif not ovl_exp then
        ph_err_edge <= ph_err_edge + 1;
        assert false report "PHANTOM* asserted while the boot overlay is disabled" severity error;
      end if;
    elsif cfg_drive and rising_edge(phantom_n) then
      ph_rise_t <= now;
    end if;
  end process;

  -- PHANTOM* must be high (released) in reset and while the overlay is disabled, also
  -- when the address bus holds a window address.
  ph_level_mon : process (clk_100mhz)
  begin
    if rising_edge(clk_100mhz) and not cfg_drive and now > 50 ns and tb_phantom_pull = '0' then
      if to_x01(phantom_n) = '0' then
        ph_err_lvl <= ph_err_lvl + 1;
        assert false report "PHANTOM* is low although the PHANTOM* drive is off (ENABLE_BOOTROM=false or " &
                            "BOOTROM_DRIVE_PHANTOM=false): the FPGA must leave the line released" severity error;
      end if;
    elsif rising_edge(clk_100mhz) and cfg_drive and now > 50 ns then
      if rst_active and now - rst_t0 > T_PH_SETTLE then
        if to_x01(phantom_n) = '0' then
          ph_err_lvl <= ph_err_lvl + 1;
          assert false report "PHANTOM* still low " & time'image(now - rst_t0) &
                              " after RESET*/POC* went active" severity error;
        elsif to_x01(a(15 downto 8)) = x"00" then
          cov_ph_rst_win <= cov_ph_rst_win + 1;
        end if;
      elsif poc_released and not rst_active and not ovl_exp and now - ovl_off_t > T_PH_SETTLE then
        if to_x01(phantom_n) = '0' then
          ph_err_lvl <= ph_err_lvl + 1;
          assert false report "PHANTOM* low " & time'image(now - ovl_off_t) &
                              " after OUT FDh (overlay disabled)" severity error;
        elsif to_x01(a(15 downto 8)) = x"00" then
          cov_ph_off_win <= cov_ph_off_win + 1;
        end if;
      end if;
    end if;
  end process;

  -- At every memory strobe (pDBIN rising with sMEMR, pWR* falling in a memory write cycle)
  -- PHANTOM* must be in the state the overlay requires, and must have been stable for
  -- tPOV (IEEE 696 Table 8 / Fig. 15: 30 ns before the strobe). Also the delay from the last
  -- address change to the PHANTOM* edge is checked against the derived budget.
  ph_strobe_mon : process
    variable win     : boolean;
    variable exp_low : boolean;
    variable d       : time;
  begin
    wait until poc_released;
    loop
      wait until (rising_edge(pdbin) and to_x01(smemr) = '1') or
                 (falling_edge(pwr_n) and to_x01(sout) = '0' and to_x01(sinp) = '0' and
                  to_x01(smemr) = '0' and to_x01(sinta) = '0');
      if cfg_drive and to_x01(phlda) = '0' then
        win     := to_x01(a(15 downto 8)) = x"00";
        exp_low := ovl_exp and win;
        if (to_x01(phantom_n) = '0') /= exp_low then
          ph_err_stb <= ph_err_stb + 1;
          assert false report "PHANTOM* is " & std_logic'image(phantom_n) & " at a memory strobe, address " &
                              to_hstring(a(15 downto 0)) & ", overlay " & boolean'image(ovl_exp) severity error;
        elsif exp_low then
          cov_ph_stb_on <= cov_ph_stb_on + 1;
          d := now - ph_fall_t;
          min_ph_setup <= t_min(min_ph_setup, d);
          if d < T_IEEE_TPOV then
            ph_err_stb <= ph_err_stb + 1;
            assert false report "IEEE 696 tPOV: PHANTOM* low only " & time'image(d) &
                                " before the strobe (minimum " & time'image(T_IEEE_TPOV) & ")" severity error;
          end if;
          if ph_fall_t >= rst_end_t and ph_fall_t - rst_end_t < 1 us and a_evt_t < rst_end_t then
            max_ph_after_rst <= t_max(max_ph_after_rst, ph_fall_t - rst_end_t);
          elsif ph_fall_t >= a_evt_t then
            d := ph_fall_t - a_evt_t;
            max_ph_assert <= t_max(max_ph_assert, d);
            if d > T_PH_ASSERT_BUDGET then
              ph_err_stb <= ph_err_stb + 1;
              assert false report "PHANTOM* assertion " & time'image(d) & " after the address, budget " &
                                  time'image(T_PH_ASSERT_BUDGET) severity error;
            end if;
          end if;
        else
          if win then cov_ph_stb_off <= cov_ph_stb_off + 1; else cov_ph_stb_nw <= cov_ph_stb_nw + 1; end if;
          d := now - ph_rise_t;
          min_ph_rel_setup <= t_min(min_ph_rel_setup, d);
          if d < T_PH_RELEASE_SETUP then
            ph_err_stb <= ph_err_stb + 1;
            assert false report "PHANTOM* released only " & time'image(d) &
                                " before the strobe (assumed minimum " & time'image(T_PH_RELEASE_SETUP) & ")"
                                severity error;
          end if;
          if ovl_exp and ph_rise_t >= a_evt_t and ph_rise_t > 0 ns then
            d := ph_rise_t - a_evt_t;
            max_ph_release <= t_max(max_ph_release, d);
            if d > T_PH_ASSERT_BUDGET then
              ph_err_stb <= ph_err_stb + 1;
              assert false report "PHANTOM* release " & time'image(d) & " after the address, budget " &
                                  time'image(T_PH_ASSERT_BUDGET) severity error;
            end if;
          end if;
        end if;
      end if;
    end loop;
  end process;

  -- IEEE 696 Fig. 15: an active PHANTOM* must also overlap the strobe by tPOV after its end,
  -- so it must not be released within tPOV after the strobe ended. A new assertion for the
  -- following cycle is not an overlap violation; its distance to the strobe end is only
  -- recorded (min_ph_edge_after), because it follows the address change of the master, which
  -- comes at least 70 ns (RD_HOLD_NS, IEEE 696 tDBAS 50 ns) after the end of a read strobe
  -- and 120 ns after the end of a write strobe (HOLD_NS, tWRASD).
  ph_hold_mon : process
    variable d       : time;
    variable t_end   : time;
    variable was_low : boolean;
  begin
    wait until poc_released;
    loop
      wait until (falling_edge(pdbin) and to_x01(smemr) = '1') or
                 (rising_edge(pwr_n) and to_x01(sout) = '0' and to_x01(sinp) = '0' and
                  to_x01(smemr) = '0' and to_x01(sinta) = '0');
      if cfg_drive and to_x01(phlda) = '0' then
        t_end   := now;
        was_low := to_x01(phantom_n) = '0';
        wait for T_IEEE_TPOV;
        d := phantom_n'last_event;
        if d < T_IEEE_TPOV then
          min_ph_edge_after <= t_min(min_ph_edge_after, T_IEEE_TPOV - d);
        end if;
        -- A release at the same simulation time as the strobe end is a tPOV miss.
        -- Coverage counts only a measured hold: PHANTOM* stayed low, or a rise
        -- after the strobe end was recorded.
        if was_low and ph_rise_t >= t_end and ph_rise_t < t_end + T_IEEE_TPOV then
          cov_ph_hold <= cov_ph_hold + 1;
          min_ph_hold <= t_min(min_ph_hold, ph_rise_t - t_end);
          ph_err_hld <= ph_err_hld + 1;
          assert false report "IEEE 696 tPOV: PHANTOM* released " & time'image(ph_rise_t - t_end) &
                              " after the strobe ended (minimum overlap " & time'image(T_IEEE_TPOV) & ")"
                              severity error;
        elsif was_low and (ph_rise_t > t_end or to_x01(phantom_n) = '0') then
          cov_ph_hold <= cov_ph_hold + 1;
          if ph_rise_t > t_end then
            min_ph_hold <= t_min(min_ph_hold, ph_rise_t - t_end);
          else
            min_ph_hold <= t_min(min_ph_hold, T_IEEE_TPOV);
          end if;
        end if;
      end if;
    end loop;
  end process;

  -- DMA control is enabled in this bench. HOLD* must stay released unless a
  -- DMA request is in progress.
  hold_idle : process (hold_n)
  begin
    if poc_released and to_x01(hold_n) = '0' and dma_busy = '0' then
      assert false report "SIO-2: HOLD* fell although no DMA request was issued" severity error;
    end if;
  end process;

  -- Event-driven contention check on DI (the clocked check above can miss a few ns).
  -- A 1 ps filter ignores delta cycles in which two drivers hand over in the same instant.
  di_x_mon : process
  begin
    wait until poc_released;
    loop
      wait on di_bus;
      if cfg_drive and has_x_or_u(di_bus) then
        wait for 1 ps;
        if has_x_or_u(di_bus) then
          di_x_err_cnt <= di_x_err_cnt + 1;
          assert false report "DI bus contention (two drivers): DI=" & to_string(di_bus) &
                              " A=" & to_hstring(a(15 downto 0)) & " PHANTOM*=" & std_logic'image(phantom_n)
                              severity error;
        end if;
      end if;
    end loop;
  end process;


  -----------------------------------------------------------------------------
  -- Test sequence
  -----------------------------------------------------------------------------
  test_runner : process
    variable rd, rd2, st : std_logic_vector(7 downto 0);
    variable sc_fail     : natural;
    variable mon_total   : natural;
    variable cov_fail    : natural := 0;
    variable ok          : boolean;
    variable t0          : time;
    variable t1          : time;
    variable fl          : natural;
    variable ph_in_low0  : natural;
    variable sum         : natural;
    variable chv         : std_logic_vector(7 downto 0);
    variable n_ans, n_blk, n_wo, n_wb, n_fall : natural;
    variable lcg         : natural;
    variable ad          : std_logic_vector(15 downto 0);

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
    begin
      if fail_cnt = fail_at_start then
        report "[PASS] " & label_s severity note;
      else
        report "[FAIL] " & label_s & " (" & integer'image(fail_cnt - fail_at_start) &
               " check(s) failed)" severity note;
      end if;
    end procedure;

    procedure cov_check(name : string; count : natural; minimum : natural) is
    begin
      if count < minimum then
        cov_fail := cov_fail + 1;
        report "COVERAGE FAIL: '" & name & "' = " & integer'image(count) &
               ", minimum is " & integer'image(minimum) severity error;
      end if;
    end procedure;

    ---------------------------------------------------------------------------
    -- Bus cycles
    ---------------------------------------------------------------------------
    procedure bus_cycle(kind : s100_cycle_t; addr : std_logic_vector(15 downto 0);
                        wdata : std_logic_vector(7 downto 0);
                        rdata : out std_logic_vector(7 downto 0); gap : time := 300 ns) is
    begin
      tst_cmd.kind       <= kind;
      tst_cmd.m1         <= '0';
      tst_cmd.stack      <= '0';
      tst_cmd.addr       <= x"00" & addr;
      tst_cmd.wdata      <= wdata;
      tst_cmd.b2b_second <= '0';
      tst_cmd.b2b_loop   <= '0';
      tst_cmd.req        <= '1';
      wait until cosim_rsp.ack = '1';
      rdata := cosim_rsp.rdata;
      tst_cmd.req <= '0';
      wait until cosim_rsp.ack = '0';
      if gap > 0 ns then wait for gap; end if;
    end procedure;

    procedure bus_pair(kind1 : s100_cycle_t; addr1 : std_logic_vector(15 downto 0); wd1 : std_logic_vector(7 downto 0);
                       kind2 : s100_cycle_t; addr2 : std_logic_vector(15 downto 0); wd2 : std_logic_vector(7 downto 0);
                       r1 : out std_logic_vector(7 downto 0); r2 : out std_logic_vector(7 downto 0)) is
    begin
      tst_cmd.kind       <= kind1;
      tst_cmd.m1         <= '0';
      tst_cmd.stack      <= '0';
      tst_cmd.addr       <= x"00" & addr1;
      tst_cmd.wdata      <= wd1;
      tst_cmd.b2b_second <= '1';
      tst_cmd.kind2      <= kind2;
      tst_cmd.m1_2       <= '0';
      tst_cmd.stack2     <= '0';
      tst_cmd.addr2      <= x"00" & addr2;
      tst_cmd.wdata2     <= wd2;
      tst_cmd.b2b_loop   <= '0';
      tst_cmd.req        <= '1';
      wait until cosim_rsp.ack = '1';
      r1 := cosim_rsp.rdata;
      r2 := cosim_rsp.rdata2;
      tst_cmd.req <= '0';
      wait until cosim_rsp.ack = '0';
      tst_cmd.b2b_second <= '0';
      wait for 300 ns;
    end procedure;

    procedure io_out(port_n : std_logic_vector(7 downto 0); data : std_logic_vector(7 downto 0);
                     gap : time := 300 ns) is
      variable d : std_logic_vector(7 downto 0);
    begin
      bus_cycle(CYC_IO_WRITE, port_n & port_n, data, d, gap);
    end procedure;

    procedure io_in(port_n : std_logic_vector(7 downto 0); data : out std_logic_vector(7 downto 0);
                    gap : time := 300 ns) is
    begin
      bus_cycle(CYC_IO_READ, port_n & port_n, x"00", data, gap);
    end procedure;

    procedure mem_wr(addr : std_logic_vector(15 downto 0); data : std_logic_vector(7 downto 0)) is
      variable d : std_logic_vector(7 downto 0);
    begin
      bus_cycle(CYC_MEM_WRITE, addr, data, d);
    end procedure;

    procedure mem_rd(addr : std_logic_vector(15 downto 0); data : out std_logic_vector(7 downto 0)) is
    begin
      bus_cycle(CYC_MEM_READ, addr, x"00", data);
    end procedure;

    procedure rd_status(s : out std_logic_vector(7 downto 0)) is
    begin
      io_in(P_CTL, s);
    end procedure;

    -- Poll the status port until (status and mask) = val; spacing as between the
    -- IN instructions of a polling loop. ok = false on timeout.
    procedure wait_status(mask : std_logic_vector(7 downto 0); val : std_logic_vector(7 downto 0);
                          tmo : time; s : out std_logic_vector(7 downto 0); good : out boolean;
                          spacing : time := 300 ns) is
      variable t_end : time := now + tmo;
      variable v     : std_logic_vector(7 downto 0);
    begin
      good := false;
      loop
        io_in(P_CTL, v, spacing);
        s := v;
        if (v and mask) = val then
          good := true;
          exit;
        end if;
        exit when now > t_end;
      end loop;
    end procedure;

    procedure sio_init(mode : std_logic_vector(7 downto 0); cmd : std_logic_vector(7 downto 0)) is
    begin
      io_out(P_CTL, x"00");
      io_out(P_CTL, x"00");
      io_out(P_CTL, x"00");
      io_out(P_CTL, x"40");
      io_out(P_CTL, mode);
      io_out(P_CTL, cmd);
    end procedure;

    procedure wait_term_rx(n : natural; tmo : time; good : out boolean) is
      variable t_end : time := now + tmo;
    begin
      good := false;
      loop
        if term.rx_count >= n then
          good := true;
          exit;
        end if;
        exit when now > t_end;
        wait for 200 ns;
      end loop;
    end procedure;

    -- Write one byte once TxRDY is set (polling), then continue.
    procedure tx_byte(data : std_logic_vector(7 downto 0); spacing : time := 300 ns) is
      variable s : std_logic_vector(7 downto 0);
      variable g : boolean;
    begin
      wait_status(x"01", x"01", 20 * BIT_T * 10, s, g, spacing);
      check(g, "TX: TxRDY never became 1");
      io_out(P_DATA, data, spacing);
    end procedure;

    -- Read one received byte once RxRDY is set.
    procedure rx_byte(data : out std_logic_vector(7 downto 0); spacing : time := 300 ns) is
      variable s : std_logic_vector(7 downto 0);
      variable g : boolean;
      variable d : std_logic_vector(7 downto 0);
    begin
      wait_status(x"02", x"02", 40 * BIT_T * 10, s, g, spacing);
      check(g, "RX: RxRDY never became 1");
      io_in(P_DATA, d, spacing);
      data := d;
    end procedure;

    procedure expect_frame(data : std_logic_vector(7 downto 0); flags : natural; what : string) is
      variable d : std_logic_vector(7 downto 0);
      variable f : natural;
      variable tt : time;
    begin
      if term.rx_count = 0 then
        check(false, what & ": terminal received no frame");
      else
        term.rx_pop(d, f, tt);
        check(d = data and f = flags, what & ": terminal got " & to_hstring(d) & " flags " &
              integer'image(f) & ", expected " & to_hstring(data) & " flags " & integer'image(flags));
      end if;
    end procedure;

    procedure term_cfg(nbits : natural; par : natural; stop : natural; honor : boolean := false) is
    begin
      term.configure(BIT_T, nbits, par, stop, EDGE_TOL, honor);
    end procedure;

    procedure send_string(text : string) is
    begin
      term.send_text(text);
    end procedure;

    procedure drain_term is
      variable d : std_logic_vector(7 downto 0);
      variable f : natural;
      variable tt : time;
    begin
      while term.rx_count > 0 loop
        term.rx_pop(d, f, tt);
      end loop;
    end procedure;

    procedure pulse_reset is
    begin
      tb_reset_pull <= '1';
      wait for 1 us;
      tb_reset_pull <= '0';
      wait until cosim_rsp.reset = '0' and to_x01(poc_n) = '1' for 20 us;
      wait for 500 ns;
    end procedure;

    procedure pulse_slave_clr is
    begin
      tb_slave_clr_pull <= '1';
      wait for 200 ns;
      tb_slave_clr_pull <= '0';
      wait for 500 ns;
    end procedure;

    -- Intel hex text into RAM through single bus write cycles (testbench helper).
    function mask_of(nbits : natural) return std_logic_vector is
    begin
      return std_logic_vector(to_unsigned(2 ** nbits - 1, 8));
    end function;

    type fmt_t is record
      mode  : std_logic_vector(7 downto 0);
      nbits : natural;
      par   : natural;
      stop  : natural;
    end record;
    type fmt_arr_t is array (natural range <>) of fmt_t;
    constant FORMATS : fmt_arr_t := (
      (x"7A", 7, PAR_EVEN, 1),
      (x"5E", 8, PAR_ODD,  1),
      (x"CE", 8, PAR_NONE, 2),
      (x"42", 5, PAR_NONE, 1),
      (x"DA", 7, PAR_ODD,  2)
    );

    type byte_vec_t is array (natural range <>) of std_logic_vector(7 downto 0);
    constant PATTERNS : byte_vec_t := (
      x"00", x"FF", x"55", x"AA", x"01", x"02", x"04", x"08", x"10", x"20", x"40", x"80",
      x"7F", x"FE", x"A5", x"5A", x"0D", x"0A", x"31", x"C3"
    );

    variable s_good : boolean;
    variable fmt    : fmt_t;
    variable cnt    : natural;
    variable ts     : time;

  begin
    report "=== Starting SIO-2 / boot ROM co-simulation [SIM_STAGE=" & SIM_STAGE & ", CFG=" & CFG & "] ===" severity note;
    term_cfg(8, PAR_NONE, 1);

    if cfg_other then
      for i in 0 to 255 loop
        oc_bd_addr <= x"00" & std_logic_vector(to_unsigned(i, 8));
        oc_bd_data <= oc_exp(x"00" & std_logic_vector(to_unsigned(i, 8)));
        wait for 1 ns;
        oc_bd_we <= '1';
        wait for 1 ns;
        oc_bd_we <= '0';
        wait for 1 ns;
      end loop;
    end if;

    wait until to_x01(poc_n) = '1' and cosim_rsp.reset = '0' for 20 us;
    wait for 200 ns;
    poc_released <= true;
    wait for 500 ns;

    ---------------------------------------------------------------------------
    -- Bus-level baseline: memory and unused I/O ports
    ---------------------------------------------------------------------------
    sc_fail := fail_cnt;
    check(exp(2) = '1' and exp(0) = '1', "S0: TXD1/RTS1_N must idle high after reset (got " &
          std_logic'image(exp(0)) & "/" & std_logic'image(exp(2)) & ")");
    check(exp(10) = '0' and exp(11) = '0', "S0: LEDs must be off after reset");
    if cfg_force_adp then
      check(exp(6) = '0', "S0: ADP_OE_N must be low with ADP_FORCE_ENABLE after reset");
    else
      check(exp(6) = 'Z' or exp(6) = 'H',
            "S0: ADP_OE_N must stay released without ADP_FORCE_ENABLE, got " &
            std_logic'image(exp(6)));
    end if;
    io_in(x"10", rd);
    check(rd = x"FF", "S0: unclaimed I/O port 10h must read FFh (bus pull-up), got " & to_hstring(rd));
    io_in(x"04", rd);
    check(rd = x"FF", "S0: port 04h (SIO-2 channel 2, not implemented) must not answer, got " & to_hstring(rd));
    io_in(x"01", rd);
    check(rd = x"FF", "S0: port 01h (below the base port) must not answer, got " & to_hstring(rd));
    if not cfg_ram and not cfg_rom then
      mem_rd(x"0100", rd);
      check(rd = x"FF", "S0: without RAM and ROM a memory read must see the bus pull-up, got " & to_hstring(rd));
    end if;
    end_scenario("S0: J5 pin states after reset, unclaimed ports", sc_fail);

    sc_fail := fail_cnt;
    check(to_x01(hold_n) /= '0', "S0b: HOLD* was low with DMA control enabled and no request");
    tb_j5_low(7) <= '0';
    tb_j5_low(8) <= '0';
    tb_j5_low(9) <= '0';
    wait for 200 ns;
    check(exp(7) = '0' and exp(8) = '0' and exp(9) = '0',
          "S0b: J5 interrupt or I2C input did not follow a low drive");
    tb_j5_low(7) <= 'Z';
    tb_j5_low(8) <= 'Z';
    tb_j5_low(9) <= 'Z';
    wait for 200 ns;
    check(exp(7) = 'H' and exp(8) = 'H' and exp(9) = 'H',
          "S0b: J5 interrupt or I2C input did not return to the pull-up, got " &
          std_logic'image(exp(7)) & std_logic'image(exp(8)) & std_logic'image(exp(9)));
    end_scenario("S0b: unused J5 inputs pulled low, HOLD* stays released", sc_fail);

    ---------------------------------------------------------------------------
    -- Boot ROM and RAM regression
    ---------------------------------------------------------------------------
    if CFG = "FAST" then
      sc_fail := fail_cnt;
      ok := true;
      sum := 0;
      for i in 0 to 255 loop
        mem_rd(std_logic_vector(to_unsigned(i, 16)), rd);
        sum := sum + to_integer(unsigned(rd));
        if rd /= BOOTROM_IMAGE(i) and ok then
          ok := false;
          check(false, "ROM: byte " & integer'image(i) & " is " & to_hstring(rd) & ", expected " &
                to_hstring(BOOTROM_IMAGE(i)));
        end if;
      end loop;
      check(ok, "ROM: image mismatch");
      check(sum = BOOTROM_SUM, "ROM: checksum of the 256 bytes read is " & integer'image(sum) &
            ", expected " & integer'image(BOOTROM_SUM));
      check(BOOTROM_IMAGE(0) = x"31", "ROM: first byte must be LXI SP (31h)");

      -- RAM outside the window works, writes into the window are masked
      mem_wr(x"0100", x"A5");
      mem_rd(x"0100", rd);
      check(rd = x"A5", "ROM overlay: RAM at 0100h must work, got " & to_hstring(rd));
      mem_wr(x"0020", x"99");
      mem_rd(x"0020", rd);
      check(rd = BOOTROM_IMAGE(16#20#), "ROM overlay: read at 0020h must be ROM, got " & to_hstring(rd));
      mem_wr(x"00FF", x"11");
      mem_rd(x"00FF", rd);
      check(rd = BOOTROM_IMAGE(255), "ROM overlay: read at 00FFh must be ROM, got " & to_hstring(rd));
      mem_wr(x"FFFF", x"3C");
      mem_rd(x"FFFF", rd);
      check(rd = x"3C", "ROM overlay: RAM at FFFFh must work, got " & to_hstring(rd));

      -- mixed back-to-back pairs of ROM and SIO status reads (read mux switch without idle)
      bus_pair(CYC_MEM_READ, x"0010", x"00", CYC_IO_READ, P_CTL & P_CTL, x"00", rd, rd2);
      check(rd = BOOTROM_IMAGE(16#10#) and rd2 = x"85",
            "B2B ROM->SIO: got " & to_hstring(rd) & "/" & to_hstring(rd2));
      bus_pair(CYC_IO_READ, P_CTL & P_CTL, x"00", CYC_MEM_READ, x"0011", x"00", rd, rd2);
      check(rd = x"85" and rd2 = BOOTROM_IMAGE(16#11#),
            "B2B SIO->ROM: got " & to_hstring(rd) & "/" & to_hstring(rd2));
      bus_pair(CYC_MEM_READ, x"0100", x"00", CYC_MEM_READ, x"0012", x"00", rd, rd2);
      check(rd = x"A5" and rd2 = BOOTROM_IMAGE(16#12#),
            "B2B RAM->ROM: got " & to_hstring(rd) & "/" & to_hstring(rd2));

      ph_in_low0 := cov_ph_in_low;
      io_out(P_ROM_OFF, x"00");
      mem_rd(x"0020", rd);
      check(rd = x"00", "ROM off: RAM at 0020h must still be empty (write during overlay was masked), got " &
            to_hstring(rd));
      mem_rd(x"00FF", rd);
      check(rd = x"00", "ROM off: RAM at 00FFh must be empty, got " & to_hstring(rd));
      mem_wr(x"0020", x"5A");
      mem_rd(x"0020", rd);
      check(rd = x"5A", "ROM off: RAM at 0020h must work, got " & to_hstring(rd));
      mem_rd(x"0100", rd);
      check(rd = x"A5", "ROM off: RAM at 0100h must be unchanged, got " & to_hstring(rd));

      -- external PHANTOM* selects the ROM again (EXT_PHANTOM_SELECT), RAM is masked
      tb_phantom_pull <= '1';
      wait for 100 ns;
      mem_rd(x"0020", rd);
      check(rd = BOOTROM_IMAGE(16#20#), "ext PHANTOM*: window read must give ROM, got " & to_hstring(rd));
      mem_wr(x"0020", x"77");
      mem_rd(x"0200", rd);
      check(rd = x"FF", "ext PHANTOM*: address outside the window must not be answered, got " & to_hstring(rd));
      tb_phantom_pull <= '0';
      wait for 100 ns;
      mem_rd(x"0020", rd);
      check(rd = x"5A", "ext PHANTOM* released: RAM must be back and unchanged, got " & to_hstring(rd));
      end_scenario("S1: boot ROM image/checksum, window masking, RAM regression, ROM off, ext PHANTOM*", sc_fail);
    end if;

    ---------------------------------------------------------------------------
    -- PHANTOM*: the boot ROM drives the bus line, a second memory card listens
    ---------------------------------------------------------------------------
    if cfg_other then
      sc_fail := fail_cnt;

      -- (a) overlay active after reset: only the ROM answers 0000h..00FFh
      n_ans := oc_rd_ans; n_blk := oc_rd_blk;
      ok := true;
      for i in 0 to 255 loop
        mem_rd(std_logic_vector(to_unsigned(i, 16)), rd);
        if rd /= BOOTROM_IMAGE(i) and ok then
          ok := false;
          check(false, "P(a): window byte " & integer'image(i) & " is " & to_hstring(rd) &
                ", expected ROM " & to_hstring(BOOTROM_IMAGE(i)));
        end if;
      end loop;
      check(ok, "P(a): window read mismatch");
      check(oc_rd_ans = n_ans, "P(a): the other card answered " & integer'image(oc_rd_ans - n_ans) &
            " window read(s) while PHANTOM* should block it");
      check(oc_rd_blk - n_blk = 256, "P(a): PHANTOM* must have blocked all 256 window reads of the other card, got " &
            integer'image(oc_rd_blk - n_blk));
      check(to_x01(phantom_n) = '0', "P(a): PHANTOM* must be low while the address is in the window");
      io_in(x"00", rd);
      check(rd = x"FF", "P(a): I/O read of port 00h (window address, PHANTOM* low) must not be answered, got " &
            to_hstring(rd));

      -- outside the window only the other card answers, PHANTOM* is released
      n_ans := oc_rd_ans;
      for i in 0 to 4 loop
        case i is
          when 0 => ad := x"0100";
          when 1 => ad := x"0101";
          when 2 => ad := x"0FFF";
          when 3 => ad := x"8000";
          when others => ad := x"FFFF";
        end case;
        mem_rd(ad, rd);
        check(rd = oc_exp(ad), "P(a): other card at " & to_hstring(ad) & " gave " & to_hstring(rd) &
              ", expected " & to_hstring(oc_exp(ad)));
        check(to_x01(phantom_n) = '1', "P(a): PHANTOM* must be released for address " & to_hstring(ad));
      end loop;
      check(oc_rd_ans - n_ans = 5, "P(a): the other card must answer the 5 reads outside the window");

      -- writes: the window write is blocked in the other card, the outside write is stored
      n_wo := oc_wr_ok; n_wb := oc_wr_blk;
      mem_wr(x"0020", x"99");
      check(oc_wr_blk - n_wb = 1 and oc_wr_ok = n_wo,
            "P(a): the other card must refuse the write at 0020h (PHANTOM*), blocked/stored " &
            integer'image(oc_wr_blk - n_wb) & "/" & integer'image(oc_wr_ok - n_wo));
      mem_wr(x"0100", x"3C");
      mem_rd(x"0100", rd);
      check(oc_wr_ok - n_wo = 1 and rd = x"3C", "P(a): the write outside the window must reach the other card, got " &
            to_hstring(rd));

      -- window edge and alternating window/non-window cycles, back to back and with gaps
      bus_pair(CYC_MEM_READ, x"00FF", x"00", CYC_MEM_READ, x"0101", x"00", rd, rd2);
      check(rd = BOOTROM_IMAGE(255) and rd2 = oc_exp(x"0101"),
            "P(a) B2B 00FFh->0101h: got " & to_hstring(rd) & "/" & to_hstring(rd2));
      bus_pair(CYC_MEM_READ, x"0101", x"00", CYC_MEM_READ, x"0000", x"00", rd, rd2);
      check(rd = oc_exp(x"0101") and rd2 = BOOTROM_IMAGE(0),
            "P(a) B2B 0101h->0000h: got " & to_hstring(rd) & "/" & to_hstring(rd2));
      bus_pair(CYC_MEM_READ, x"0001", x"00", CYC_MEM_READ, x"0002", x"00", rd, rd2);
      check(rd = BOOTROM_IMAGE(1) and rd2 = BOOTROM_IMAGE(2),
            "P(a) B2B 0001h->0002h: got " & to_hstring(rd) & "/" & to_hstring(rd2));
      lcg := 12345;
      ok := true;
      for i in 0 to 199 loop
        lcg := (lcg * 25173 + 13849) mod 65536;
        ad := std_logic_vector(to_unsigned(lcg, 16));
        if i mod 2 = 0 then ad(15 downto 8) := x"00"; end if;
        if ad = x"0100" then ad := x"0101"; end if;
        mem_rd(ad, rd);
        if ad(15 downto 8) = x"00" then
          if rd /= BOOTROM_IMAGE(to_integer(unsigned(ad(7 downto 0)))) and ok then
            ok := false;
            check(false, "P(a) mixed reads: ROM expected at " & to_hstring(ad) & ", got " & to_hstring(rd));
          end if;
        elsif rd /= oc_exp(ad) and ok then
          ok := false;
          check(false, "P(a) mixed reads: other card expected at " & to_hstring(ad) & ", got " & to_hstring(rd));
        end if;
      end loop;
      check(ok, "P(a) mixed reads");
      check(oc_rd_ans - n_ans >= 100, "P(a) mixed reads: the other card must have answered the outside reads");

      -- SLAVE_CLR* must not touch the overlay or the line
      mem_rd(x"0030", rd);
      pulse_slave_clr;
      mem_rd(x"0030", rd2);
      check(rd = BOOTROM_IMAGE(16#30#) and rd2 = BOOTROM_IMAGE(16#30#) and to_x01(phantom_n) = '0',
            "P(a): SLAVE_CLR* must leave the overlay and PHANTOM* unchanged");

      -- (b) OUT FDh with a window-aliased address (00FDh): PHANTOM* must be released
      -- while the address stays in the window, during the pWR* pulse of that cycle
      mem_rd(x"0000", rd);
      check(to_x01(phantom_n) = '0', "P(b): prepare: PHANTOM* low before OUT FDh");
      n_fall := ph_fall_cnt;
      bus_cycle(CYC_IO_WRITE, x"00FD", x"00", rd);
      check(to_x01(phantom_n) = '1', "P(b): PHANTOM* must be released after OUT FDh");
      check(to_x01(a(15 downto 8)) = x"00", "P(b): prepare: address bus still holds a window address");
      check(ph_rise_t >= pwr_fall_t and ph_rise_t <= pwr_rise_t,
            "P(b): PHANTOM* must rise inside the pWR* pulse of OUT FDh (pWR* " & time'image(pwr_fall_t) &
            ".." & time'image(pwr_rise_t) & ", rise " & time'image(ph_rise_t) & ")");
      if ph_rise_t >= pwr_fall_t then
        max_ph_off_dly <= t_max(max_ph_off_dly, ph_rise_t - pwr_fall_t);
        check(ph_rise_t - pwr_fall_t <= T_PH_SETTLE,
              "P(b): PHANTOM* release " & time'image(ph_rise_t - pwr_fall_t) & " after pWR* falling, limit " &
              time'image(T_PH_SETTLE));
      end if;
      wait for 3 us;
      check(ph_fall_cnt = n_fall and to_x01(phantom_n) = '1',
            "P(d): PHANTOM* must stay released with a window address on the bus while the overlay is off");

      -- after the overlay: the other card answers 0000h..00FFh, ROM silent, writes land
      n_ans := oc_rd_ans; n_blk := oc_rd_blk;
      ok := true;
      for i in 0 to 255 loop
        mem_rd(std_logic_vector(to_unsigned(i, 16)), rd);
        if rd /= oc_exp(std_logic_vector(to_unsigned(i, 16))) and ok then
          ok := false;
          check(false, "P(b): after OUT FDh window byte " & integer'image(i) & " is " & to_hstring(rd) &
                ", expected other card " & to_hstring(oc_exp(std_logic_vector(to_unsigned(i, 16)))));
        end if;
      end loop;
      check(ok, "P(b): window read mismatch after OUT FDh");
      check(oc_rd_ans - n_ans = 256 and oc_rd_blk = n_blk,
            "P(b): the other card must answer all 256 window reads, answered " & integer'image(oc_rd_ans - n_ans));
      check(ph_fall_cnt = n_fall, "P(b)/(d): PHANTOM* asserted again while the overlay is off");
      n_wo := oc_wr_ok;
      mem_wr(x"0020", x"99");
      mem_rd(x"0020", rd);
      check(oc_wr_ok - n_wo = 1 and rd = x"99", "P(b): write at 0020h must reach the other card now, got " &
            to_hstring(rd));
      bus_pair(CYC_MEM_READ, x"00FF", x"00", CYC_MEM_READ, x"0101", x"00", rd, rd2);
      check(rd = oc_exp(x"00FF") and rd2 = oc_exp(x"0101"),
            "P(b) B2B 00FFh->0101h: got " & to_hstring(rd) & "/" & to_hstring(rd2));

      -- SLAVE_CLR* does not switch the overlay on again
      pulse_slave_clr;
      mem_rd(x"0030", rd);
      check(rd = oc_exp(x"0030") and to_x01(phantom_n) = '1',
            "P(b): SLAVE_CLR* must not switch the overlay on, got " & to_hstring(rd));

      -- (d) RESET*: the overlay is on again, PHANTOM* is low for a window address and must
      -- be released for the whole reset even though the address bus still holds 0000h..
      pulse_reset;
      n_ans := oc_rd_ans;
      mem_rd(x"0000", rd);
      check(rd = BOOTROM_IMAGE(0) and to_x01(phantom_n) = '0',
            "P(d): RESET* must switch the overlay on again, got " & to_hstring(rd));
      check(oc_rd_ans = n_ans, "P(d): the other card answered a window read after the reset");
      n_fall := ph_fall_cnt;
      tb_reset_pull <= '1';
      wait for 1 us;
      check(to_x01(a(15 downto 8)) = x"00", "P(d): prepare: window address during RESET*");
      check(to_x01(phantom_n) = '1', "P(d): PHANTOM* must be released during RESET*");
      wait for 1 us;
      check(to_x01(phantom_n) = '1', "P(d): PHANTOM* must stay released while RESET* is held");
      tb_reset_pull <= '0';
      wait until cosim_rsp.reset = '0' and to_x01(poc_n) = '1' for 20 us;
      wait for 500 ns;
      mem_rd(x"0020", rd);
      check(rd = BOOTROM_IMAGE(16#20#) and to_x01(phantom_n) = '0',
            "P(d): the overlay must work again after RESET*, got " & to_hstring(rd));

      -- an ordinary OUT FDh (A = FDFDh) ends the overlay as well
      io_out(P_ROM_OFF, x"00");
      mem_rd(x"0020", rd);
      check(rd = x"99" and to_x01(phantom_n) = '1',
            "P(b): OUT FDh (A=FDFDh) must end the overlay, other card holds 99h at 0020h, got " & to_hstring(rd));

      -- (c) no contention anywhere in this scenario (monitors count, see summary)
      check(di_x_err_cnt = 0 and cont_err_cnt = 0 and ph_err_cnt = 0,
            "P(c): bus monitor errors during the PHANTOM* scenario (di_x=" & integer'image(di_x_err_cnt) &
            ", cont=" & integer'image(cont_err_cnt) & ", phantom=" & integer'image(ph_err_cnt) & ")");
      end_scenario("P: PHANTOM* drive with a second memory card (overlay, OUT FDh, reset, contention, tPOV)", sc_fail);
    end if;

    ---------------------------------------------------------------------------
    -- Register level and serial tests (FAST, REAL_BAUD, SIO_ONLY, LOADER init check)
    ---------------------------------------------------------------------------
    if cfg_serial then
      sc_fail := fail_cnt;
      io_in(P_CTL, st);
      check(st = x"85", "S2: status after reset must be 85h (TxRDY, TxEMPTY, DSR), got " & to_hstring(st));
      io_in(P_DATA, rd);
      check(rd = x"00", "S2: data port with empty FIFO, got " & to_hstring(rd));
      io_in(P_CTL, st);
      check(st = x"85", "S2: reading the empty data port must not change the status, got " & to_hstring(st));
      tb_dsr_n <= '1';
      wait for 200 ns;
      io_in(P_CTL, st);
      check(st = x"05", "S2: DSR inactive gives status 05h, got " & to_hstring(st));
      tb_dsr_n <= '0';
      wait for 200 ns;

      -- IMSAI SIO-2 manual p. 9-36 (sample program): after RESET* no software reset
      -- sequence, mode CAh (7 data bits, no parity, 2 stop bits, x16), command 27h
      -- (TxEN, DTR, RxE, RTS), loop: IN 03h, ANI 02h (RxRDY), IN 02h, OUT 02h.
      term_cfg(7, PAR_NONE, 2);
      io_out(P_CTL, x"CA");
      io_out(P_CTL, x"27");
      check(exp(2) = '0', "S2 manual sample: command 27h must activate RTS1_N");
      for i in 0 to sample_cnt - 1 loop
        term.send(MANUAL_CHARS(i));
        rx_byte(rd);
        check(rd = MANUAL_CHARS(i), "S2 manual sample: received " & to_hstring(rd) & ", expected " &
              to_hstring(MANUAL_CHARS(i)));
        io_out(P_DATA, rd);
        wait_term_rx(1, 3 * 10 * BIT_T, s_good);
        check(s_good, "S2 manual sample: echo frame missing");
        expect_frame(MANUAL_CHARS(i), 0, "S2 manual sample echo (7N2)");
      end loop;
      check(term.timing_errors = 0, "S2 manual sample: echo edges off the 7N2 bit grid");
      io_in(P_CTL, st);
      check(st(3) = '0' and st(4) = '0' and st(5) = '0', "S2 manual sample: no error flags, got " & to_hstring(st));
      term_cfg(8, PAR_NONE, 1);

      -- data written before the command instruction is held, nothing is sent
      io_out(P_CTL, x"00");
      io_out(P_CTL, x"00");
      io_out(P_CTL, x"00");
      io_out(P_CTL, x"40");
      io_out(P_CTL, MODE_8N1);
      check(exp(2) = '1', "S2: RTS1_N must stay inactive before the command instruction");
      io_out(P_DATA, x"A1");
      wait for 15 * BIT_T;
      check(term.rx_count = 0, "S2: no frame may start before TxEN (command instruction)");
      io_in(P_CTL, st);
      check(st(0) = '0' and st(2) = '0', "S2: byte waiting for TxEN: TxRDY=0, TxEMPTY=0, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN);
      check(exp(2) = '0', "S2: RTS1_N must go active with the RTS command bit");
      wait_term_rx(1, 3 * 10 * BIT_T, s_good);
      check(s_good, "S2: held byte not sent after TxEN");
      expect_frame(x"A1", 0, "S2 held byte");
      wait_status(x"05", x"05", 20 * BIT_T, st, s_good);
      check(s_good, "S2: TxRDY and TxEMPTY must return after the frame");
      end_scenario("S2: reset status, DSR, mode/command sequence, TxEN gating", sc_fail);

      -------------------------------------------------------------------------
      -- TX frame and baud
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      drain_term;
      io_out(P_DATA, x"55");
      io_in(P_CTL, st);
      check(st(0) = '1' and st(2) = '0', "S3: during the frame TxRDY=1 (buffer free), TxEMPTY=0, got " & to_hstring(st));
      check(exp(10) = '1', "S3: LED_TX must be on while sending");
      wait_term_rx(1, 3 * 10 * BIT_T, s_good);
      check(s_good, "S3: frame 55h not received");
      expect_frame(x"55", 0, "S3 single");
      wait_status(x"04", x"04", 20 * BIT_T, st, s_good);
      check(s_good, "S3: TxEMPTY must become 1");
      check(term.timing_errors = 0, "S3: terminal saw " & integer'image(term.timing_errors) &
            " edge(s) off the bit grid");
      wait for 3 * LED_STRETCH_C * CLK_PERIOD;
      check(exp(10) = '0', "S3: LED_TX must go off after the stretch time");

      drain_term;
      if cfg_full then
      for i in 1 to 12 loop
        tx_byte(ch_to_slv(character'val(character'pos('0') + i - 1)));
      end loop;
      wait_term_rx(12, 20 * 10 * BIT_T, s_good);
      check(s_good, "S3: 12 characters not received");
      cnt := 0;
      t0 := term.rx_start_time(0);
      for i in 1 to 11 loop
        t1 := term.rx_start_time(i);
        if (t1 - t0) /= 10 * BIT_T then cnt := cnt + 1; end if;
        t0 := t1;
      end loop;
      check(cnt = 0, "S3: " & integer'image(cnt) & " of 11 frame periods differ from 10 bit times (no gap allowed)");
      check(term.rx_text = "0123456789:;", "S3: text received: " & term.rx_text);
      drain_term;
      check(term.timing_errors = 0, "S3: terminal edge errors in the string");
      end if;

      if cfg_full then
      for i in PATTERNS'range loop
        tx_byte(PATTERNS(i));
      end loop;
      wait_term_rx(PATTERNS'length, 40 * 10 * BIT_T, s_good);
      check(s_good, "S3: pattern bytes not received");
      ok := true;
      for i in PATTERNS'range loop
        if term.rx_count > 0 then
          term.rx_pop(rd, fl, t0);
          if rd /= PATTERNS(i) or fl /= 0 then ok := false; end if;
        else
          ok := false;
        end if;
      end loop;
      check(ok, "S3: pattern bytes corrupted");
      end if;
      end_scenario("S3: TX frame, baud, back-to-back frames, LED_TX, byte patterns", sc_fail);

      if cfg_full then
      -------------------------------------------------------------------------
      -- frame formats
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      for f in FORMATS'range loop
        fmt := FORMATS(f);
        drain_term;
        io_out(P_CTL, x"40");
        io_out(P_CTL, fmt.mode);
        io_out(P_CTL, CMD_RUN);
        term_cfg(fmt.nbits, fmt.par, fmt.stop);
        tx_byte(x"5A");
        tx_byte(x"FF");
        tx_byte(x"21");
        wait_term_rx(3, 10 * 12 * BIT_T, s_good);
        check(s_good, "S4: format " & to_hstring(fmt.mode) & " TX frames missing");
        expect_frame(x"5A" and mask_of(fmt.nbits), 0, "S4 " & to_hstring(fmt.mode) & " TX 5A");
        expect_frame(x"FF" and mask_of(fmt.nbits), 0, "S4 " & to_hstring(fmt.mode) & " TX FF");
        expect_frame(x"21" and mask_of(fmt.nbits), 0, "S4 " & to_hstring(fmt.mode) & " TX 21");
        check(term.timing_errors = 0, "S4: format " & to_hstring(fmt.mode) & ": TX edges off the bit grid");
        -- RX in the same format, good frames and (with parity) a bad parity frame
        io_out(P_CTL, CMD_RUN);
        term.send(x"3C");
        term.send(x"FF");
        rx_byte(rd);
        check(rd = (x"3C" and mask_of(fmt.nbits)), "S4: format " & to_hstring(fmt.mode) & " RX 3C got " & to_hstring(rd));
        rx_byte(rd);
        check(rd = (x"FF" and mask_of(fmt.nbits)), "S4: format " & to_hstring(fmt.mode) & " RX FF got " & to_hstring(rd));
        io_in(P_CTL, st);
        check(st(3) = '0' and st(5) = '0', "S4: no error flags for good frames, got " & to_hstring(st));
        if fmt.par /= PAR_NONE then
          term.send(x"12", K_BAD_PARITY);
          rx_byte(rd);
          io_in(P_CTL, st);
          check(st(3) = '1', "S4: format " & to_hstring(fmt.mode) & " parity error flag, got " & to_hstring(st));
          io_out(P_CTL, CMD_RUN);
        end if;
      end loop;
      io_out(P_CTL, x"40");
      io_out(P_CTL, MODE_8N1);
      io_out(P_CTL, CMD_RUN);
      term_cfg(8, PAR_NONE, 1);
      drain_term;
      end_scenario("S4: 7E1 8O1 8N2 5N1 7O2 frames, TX and RX, parity flag", sc_fail);

      -------------------------------------------------------------------------
      -- RX and status
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      term.send(x"41");
      wait for 4 * BIT_T;
      io_in(P_CTL, st);
      check(st(1) = '0', "S5: RxRDY must stay 0 while the frame is still arriving, got " & to_hstring(st));
      check(exp(11) = '1', "S5: LED_RX must light while receiving");
      rx_byte(rd);
      check(rd = x"41", "S5: received " & to_hstring(rd) & ", expected 41h");
      io_in(P_CTL, st);
      check(st(1) = '0', "S5: RxRDY must clear after the data port was read, got " & to_hstring(st));
      io_in(P_DATA, rd);
      check(rd = x"41", "S5: second read of the empty data port returns the last character, got " & to_hstring(rd));
      wait for 3 * LED_STRETCH_C * CLK_PERIOD;
      check(exp(11) = '0', "S5: LED_RX must go off");
      -- RxE = 0: characters are ignored
      io_out(P_CTL, x"33");
      term.send(x"42");
      wait for 12 * BIT_T;
      io_in(P_CTL, st);
      check(st(1) = '0', "S5: character received although RxE=0, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN);
      term.send(x"43");
      rx_byte(rd);
      check(rd = x"43", "S5: RxE=1 again: received " & to_hstring(rd));
      -- 8251A datasheet: the RxRDY status bit has the same definition as the RxRDY pin,
      -- which RxE=0 holds at 0; the received character itself stays readable.
      term.send(x"44");
      wait_status(x"02", x"02", 40 * BIT_T * 10, st, s_good);
      check(s_good, "S5: RxRDY must be 1 with RxE=1 and a character waiting");
      io_out(P_CTL, x"33");
      io_in(P_CTL, st);
      check(st(1) = '0', "S5: RxRDY status must read 0 while RxE=0, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN_NER);
      io_in(P_CTL, st);
      check(st(1) = '1', "S5: RxRDY status must return with RxE=1 (character not lost), got " & to_hstring(st));
      io_out(P_CTL, x"33");
      io_in(P_DATA, rd);
      check(rd = x"44", "S5: character received before RxE=0 must stay readable, got " & to_hstring(rd));
      io_in(P_CTL, st);
      check(st(1) = '0', "S5: RxRDY must be 0 after the read with RxE=0, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN);
      end_scenario("S5: RX, RxRDY timing, empty-port read, RxE gating, LED_RX", sc_fail);

      -------------------------------------------------------------------------
      -- loopback (terminal wire connects TXD1 to RXD1)
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      loop_en <= '1';
      wait for 2 * BIT_T;
      ok := true;
      for i in PATTERNS'range loop
        tx_byte(PATTERNS(i));
        rx_byte(rd);
        if rd /= PATTERNS(i) then
          ok := false;
          check(false, "S6: loopback byte " & integer'image(i) & " sent " & to_hstring(PATTERNS(i)) &
                " received " & to_hstring(rd));
        end if;
      end loop;
      check(ok, "S6: loopback");
      -- burst: 8 bytes written back to back, read back in order
      for i in 0 to 7 loop
        tx_byte(std_logic_vector(to_unsigned(16#30# + i, 8)));
      end loop;
      for i in 0 to 7 loop
        rx_byte(rd);
        check(rd = std_logic_vector(to_unsigned(16#30# + i, 8)), "S6: loopback burst byte " & integer'image(i) &
              " got " & to_hstring(rd));
      end loop;
      loop_en <= '0';
      wait for 2 * BIT_T;
      io_out(P_CTL, CMD_RUN);
      drain_term;
      end_scenario("S6: TX to RX loopback, patterns and burst", sc_fail);

      -------------------------------------------------------------------------
      -- error flags: PE FE BRK, sticky until error reset
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      io_out(P_CTL, x"40");
      io_out(P_CTL, x"7A");     -- 7E1
      io_out(P_CTL, CMD_RUN);
      term_cfg(7, PAR_EVEN, 1);
      term.send(x"15", K_BAD_PARITY);
      rx_byte(rd);
      io_in(P_CTL, st);
      check(rd = x"15" and st(3) = '1' and st(5) = '0' and st(4) = '0',
            "S7: bad parity: data/status " & to_hstring(rd) & "/" & to_hstring(st));
      term.send(x"2A");
      rx_byte(rd);
      io_in(P_CTL, st);
      check(rd = x"2A" and st(3) = '1', "S7: PE must stay set after a good character, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN);   -- contains ER
      io_in(P_CTL, st);
      check(st(3) = '0', "S7: error reset must clear PE, got " & to_hstring(st));
      io_out(P_CTL, x"40");
      io_out(P_CTL, MODE_8N1);
      io_out(P_CTL, CMD_RUN);
      term_cfg(8, PAR_NONE, 1);
      -- framing error
      term.send(x"E5", K_BAD_STOP);
      rx_byte(rd);
      io_in(P_CTL, st);
      check(rd = x"E5" and st(5) = '1' and st(3) = '0' and st(4) = '0' and st(6) = '0',
            "S7: framing error: data/status " & to_hstring(rd) & "/" & to_hstring(st));
      term.send(x"11");
      rx_byte(rd);
      io_in(P_CTL, st);
      check(st(5) = '1', "S7: FE must stay set after a good character, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN);
      io_in(P_CTL, st);
      check(st(5) = '0', "S7: error reset must clear FE, got " & to_hstring(st));
      -- low for 18 bit times (framing error and a stored 00h, but shorter than two
      -- 10-bit frames): no BRKDET, neither during nor after the low phase
      -- (8251A: break needs two consecutive frames low)
      term.send(x"00", K_BREAK, 6);
      rx_byte(rd);
      wait for 2 * BIT_T;
      io_in(P_CTL, st);
      check(rd = x"00" and st(5) = '1' and st(6) = '0',
            "S7: 18-bit low must give FE but not BRKDET, data/status " & to_hstring(rd) & "/" & to_hstring(st));
      wait for 10 * BIT_T;
      io_in(P_CTL, st);
      check(st(6) = '0', "S7: no BRKDET after a 18-bit low, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN);
      -- break: FE and BRKDET while the line is low, BRKDET ends with the line
      term.send(x"00", K_BREAK, 30);
      wait_status(x"40", x"40", 60 * BIT_T, st, s_good);
      check(s_good and st(5) = '1', "S7: break must set BRKDET and FE, got " & to_hstring(st));
      io_in(P_DATA, rd);
      check(rd = x"00", "S7: break character reads 00h, got " & to_hstring(rd));
      wait_status(x"40", x"00", 60 * BIT_T, st, s_good);
      check(s_good, "S7: BRKDET must clear when the line returns to mark, got " & to_hstring(st));
      check(st(5) = '1', "S7: FE stays after the break, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN);
      -- DSR follows the input
      tb_dsr_n <= '1';
      wait for 300 ns;
      io_in(P_CTL, st);
      check(st(7) = '0', "S7: DSR bit must follow DSR1_N=1");
      tb_dsr_n <= '0';
      wait for 300 ns;
      io_in(P_CTL, st);
      check(st(7) = '1', "S7: DSR bit must follow DSR1_N=0");
      -- DTR/RTS: command bit RTS=0 releases RTS1_N
      io_out(P_CTL, x"17");
      check(exp(2) = '1', "S7: RTS1_N must be inactive with command RTS=0");
      io_out(P_CTL, CMD_RUN);
      check(exp(2) = '0', "S7: RTS1_N must be active again");
      -- send break from the transmitter
      io_out(P_CTL, x"0F");     -- TxEN, DTR, RxE, SBRK
      wait for 3 * 10 * BIT_T;
      check(exp(0) = '0', "S7: send-break must hold TXD1 low");
      io_out(P_CTL, x"27");
      wait for 2 * BIT_T;
      check(exp(0) = '1', "S7: TXD1 must return to mark after the break");
      drain_term;
      end_scenario("S7: PE, FE, BRKDET, sticky flags, error reset, DSR, RTS bit, send break", sc_fail);

      -------------------------------------------------------------------------
      -- FIFO, overrun and RTS flow control
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      io_out(P_CTL, CMD_RUN);
      check(exp(2) = '0', "S8: RTS1_N active with empty FIFO");
      for i in 1 to HI_WATER_C - 1 loop
        term.send(std_logic_vector(to_unsigned(16#40# + i, 8)));
      end loop;
      wait for (HI_WATER_C + 1) * 10 * BIT_T;
      check(exp(2) = '0', "S8: RTS1_N must stay active at " & integer'image(HI_WATER_C - 1) & " characters");
      term.send(std_logic_vector(to_unsigned(16#40# + HI_WATER_C, 8)));
      wait for 12 * BIT_T;
      check(exp(2) = '1', "S8: RTS1_N must go inactive at " & integer'image(HI_WATER_C) & " characters");
      for i in 1 to 3 loop
        rx_byte(rd);
        check(rd = std_logic_vector(to_unsigned(16#40# + i, 8)), "S8: FIFO order, byte " & integer'image(i) &
              " got " & to_hstring(rd));
      end loop;
      wait for 300 ns;
      check(exp(2) = '1', "S8: hysteresis: RTS1_N still inactive at " & integer'image(HI_WATER_C - 3) & " characters");
      rx_byte(rd);
      wait for 300 ns;
      check(exp(2) = '0', "S8: RTS1_N must go active again at " & integer'image(LO_WATER_C) & " characters");
      -- drain, then overrun: 20 characters, 16 fit
      st := x"00";
      cnt := 0;
      while true loop
        io_in(P_CTL, st);
        exit when st(1) = '0';
        io_in(P_DATA, rd);
        cnt := cnt + 1;
      end loop;
      check(cnt = HI_WATER_C - 4, "S8: " & integer'image(cnt) & " characters were left, expected " &
            integer'image(HI_WATER_C - 4));
      io_out(P_CTL, CMD_RUN);
      for i in 0 to 19 loop
        term.send(std_logic_vector(to_unsigned(16#61# + i, 8)));
      end loop;
      wait for 21 * 10 * BIT_T;
      io_in(P_CTL, st);
      check(st(4) = '1' and st(1) = '1', "S8: overrun: OE=1 RxRDY=1 expected, got " & to_hstring(st));
      check(exp(2) = '1', "S8: RTS1_N inactive with a full FIFO");
      cnt := 0;
      ok := true;
      while true loop
        io_in(P_CTL, st);
        exit when st(1) = '0';
        io_in(P_DATA, rd);
        if rd /= std_logic_vector(to_unsigned(16#61# + cnt, 8)) then ok := false; end if;
        cnt := cnt + 1;
      end loop;
      check(cnt = FIFO_DEPTH_C and ok, "S8: " & integer'image(cnt) & " characters read after the overrun, expected " &
            integer'image(FIFO_DEPTH_C) & " (the first ones, in order)");
      io_in(P_CTL, st);
      check(st(4) = '1', "S8: OE must be sticky, got " & to_hstring(st));
      io_out(P_CTL, CMD_RUN);
      io_in(P_CTL, st);
      check(st(4) = '0', "S8: error reset must clear OE, got " & to_hstring(st));
      check(exp(2) = '0', "S8: RTS1_N active again with an empty FIFO");
      end_scenario("S8: RX FIFO order, RTS hysteresis, overrun OE, error reset", sc_fail);

      -------------------------------------------------------------------------
      -- CTS gating of the transmitter
      -------------------------------------------------------------------------
      if cfg_cts then
        sc_fail := fail_cnt;
        drain_term;
        tb_cts_n <= '1';
        wait for 500 ns;
        io_out(P_DATA, x"58");
        wait for 4 * 10 * BIT_T;
        check(term.rx_count = 0, "S9: no frame while CTS1_N is inactive");
        io_in(P_CTL, st);
        check(st(0) = '0' and st(2) = '0', "S9: waiting byte: TxRDY=0 TxEMPTY=0, got " & to_hstring(st));
        tb_cts_n <= '0';
        wait_term_rx(1, 4 * 10 * BIT_T, s_good);
        check(s_good, "S9: byte not sent after CTS1_N went active");
        expect_frame(x"58", 0, "S9 after CTS");
        -- CTS removed in the middle of a frame: that frame completes, the next one waits
        io_out(P_DATA, x"59", 0 ns);
        wait for 4 * BIT_T + BIT_T / 2;
        tb_cts_n <= '1';
        wait for 500 ns;
        io_out(P_DATA, x"5A");
        wait for 3 * 10 * BIT_T;
        check(term.rx_count = 1, "S9: running frame must complete, next must wait (frames: " &
              integer'image(term.rx_count) & ")");
        expect_frame(x"59", 0, "S9 frame in progress");
        tb_cts_n <= '0';
        wait_term_rx(1, 4 * 10 * BIT_T, s_good);
        check(s_good, "S9: held byte not sent");
        expect_frame(x"5A", 0, "S9 held byte");
        check(term.timing_errors = 0, "S9: edge errors");
        end_scenario("S9: CTS1_N gating (start of frame only)", sc_fail);
      end if;

      -------------------------------------------------------------------------
      -- RX arrival versus register read cycle
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      ok := true;
      -- (a) status read cycle sweeps over the instant the character enters the FIFO
      for k in 0 to 59 loop
        chv := std_logic_vector(to_unsigned(16#20# + k, 8));
        term.send(chv);
        wait until falling_edge(rxd_line) for 2 us;
        wait for (BIT_T * 19) / 2 - 2400 ns + k * 50 ns;
        io_in(P_CTL, st, 0 ns);
        if st(1) = '1' then
          cov_sweep_early <= cov_sweep_early + 1;
        else
          cov_sweep_late <= cov_sweep_late + 1;
          wait_status(x"02", x"02", 3 * BIT_T, st, s_good);
          if not s_good then ok := false; end if;
        end if;
        io_in(P_DATA, rd);
        if rd /= chv then
          ok := false;
          check(false, "S10a: offset " & integer'image(k * 50 - 2400) & " ns: read " & to_hstring(rd) &
                ", expected " & to_hstring(chv));
        end if;
        io_in(P_CTL, st);
        if st(1) /= '0' then
          ok := false;
          check(false, "S10a: offset " & integer'image(k * 50 - 2400) & " ns: RxRDY still set after the read");
        end if;
        wait for 2 * BIT_T;
      end loop;
      check(ok, "S10a: status/data sweep");
      -- (b) data read cycle with a character already waiting while the next one arrives
      ok := true;
      for k in 0 to 59 loop
        chv := std_logic_vector(to_unsigned(16#80# + 2 * k, 8));
        term.send(chv);
        wait for 12 * BIT_T;
        term.send(std_logic_vector(unsigned(chv) + 1));
        wait until falling_edge(rxd_line) for 2 us;
        wait for (BIT_T * 19) / 2 - 2400 ns + k * 50 ns;
        io_in(P_DATA, rd, 0 ns);
        if rd /= chv then
          ok := false;
          check(false, "S10b: offset " & integer'image(k * 50 - 2400) & " ns: first read " & to_hstring(rd) &
                ", expected " & to_hstring(chv));
        end if;
        wait_status(x"02", x"02", 3 * BIT_T, st, s_good);
        io_in(P_DATA, rd);
        if not s_good or rd /= std_logic_vector(unsigned(chv) + 1) then
          ok := false;
          check(false, "S10b: offset " & integer'image(k * 50 - 2400) & " ns: second character lost or wrong: " &
                to_hstring(rd));
        end if;
        io_in(P_CTL, st);
        if st(1) /= '0' then
          ok := false;
          check(false, "S10b: offset " & integer'image(k * 50 - 2400) & " ns: extra character in FIFO");
        end if;
        wait for 2 * BIT_T;
      end loop;
      check(ok, "S10b: data read sweep");
      -- (c) data read cycle on an empty FIFO while the character arrives: it must not be popped unseen
      ok := true;
      for k in 0 to 59 loop
        chv := std_logic_vector(to_unsigned(16#C0# + k, 8));
        term.send(chv);
        wait until falling_edge(rxd_line) for 2 us;
        wait for (BIT_T * 19) / 2 - 2400 ns + k * 50 ns;
        io_in(P_DATA, rd, 0 ns);
        if rd = chv then
          io_in(P_CTL, st);
          if st(1) /= '0' then
            ok := false;
            check(false, "S10c: offset " & integer'image(k * 50 - 2400) & " ns: extra character in FIFO");
          end if;
        else
          wait_status(x"02", x"02", 3 * BIT_T, st, s_good);
          io_in(P_DATA, rd);
          if not s_good or rd /= chv then
            ok := false;
            check(false, "S10c: offset " & integer'image(k * 50 - 2400) & " ns: character lost during an empty read: " &
                  to_hstring(rd));
          end if;
        end if;
        wait for 2 * BIT_T;
      end loop;
      check(ok, "S10c: data read on empty FIFO sweep");
      io_out(P_CTL, CMD_RUN);
      end_scenario("S10: character arrival during status/data read cycles (3 x 60 offsets)", sc_fail);

      -------------------------------------------------------------------------
      -- back-to-back I/O cycles
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      drain_term;
      bus_pair(CYC_IO_WRITE, P_DATA & P_DATA, x"41", CYC_IO_WRITE, P_DATA & P_DATA, x"42", rd, rd2);
      wait_term_rx(2, 6 * 10 * BIT_T, s_good);
      check(s_good, "S11: two back-to-back OUT cycles: both characters must be sent");
      expect_frame(x"41", 0, "S11 first");
      expect_frame(x"42", 0, "S11 second");
      term.send(x"4D");
      wait for 12 * BIT_T;
      bus_pair(CYC_IO_READ, P_CTL & P_CTL, x"00", CYC_IO_READ, P_DATA & P_DATA, x"00", rd, rd2);
      check(rd(1) = '1' and rd2 = x"4D", "S11: IN status / IN data back to back: " & to_hstring(rd) & "/" & to_hstring(rd2));
      bus_pair(CYC_IO_READ, P_CTL & P_CTL, x"00", CYC_IO_READ, P_CTL & P_CTL, x"00", rd, rd2);
      check(rd = rd2 and rd(1) = '0', "S11: two status reads back to back: " & to_hstring(rd) & "/" & to_hstring(rd2));
      bus_pair(CYC_IO_WRITE, P_CTL & P_CTL, CMD_RUN, CYC_IO_READ, P_CTL & P_CTL, x"00", rd, rd2);
      check(rd2(0) = '1', "S11: OUT control then IN status back to back: " & to_hstring(rd2));
      bus_pair(CYC_IO_READ, P_DATA & P_DATA, x"00", CYC_IO_READ, P_DATA & P_DATA, x"00", rd, rd2);
      check(rd = rd2, "S11: two data reads of the empty port: " & to_hstring(rd) & "/" & to_hstring(rd2));
      end_scenario("S11: back-to-back IN/OUT pairs", sc_fail);

      -------------------------------------------------------------------------
      -- polling loop with 8080 spacing (IN, ANI, JZ = 27 T states = 13.5 us per round at 2 MHz)
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      drain_term;
      for i in 0 to 7 loop
        tx_byte(ch_to_slv(character'val(character'pos('a') + i)), 12 us);
      end loop;
      wait_term_rx(8, 40 * 10 * BIT_T, s_good);
      check(s_good, "S12: polled TX characters missing");
      check(term.rx_text = "abcdefgh", "S12: text " & term.rx_text);
      drain_term;
      for i in 0 to 7 loop
        term.send(ch_to_slv(character'val(character'pos('A') + i)));
      end loop;
      for i in 0 to 7 loop
        rx_byte(rd, 12 us);
        check(rd = ch_to_slv(character'val(character'pos('A') + i)), "S12: polled RX character " & integer'image(i) &
              " got " & to_hstring(rd));
      end loop;
      end_scenario("S12: polling loops at 13.5 us per round", sc_fail);

      -------------------------------------------------------------------------
      -- interrupt output
      -------------------------------------------------------------------------
      if cfg_int then
        sc_fail := fail_cnt;
        check(vi_n(INT_LINE_C) = 'H' or vi_n(INT_LINE_C) = '1', "S13: VI" & integer'image(INT_LINE_C) &
              "* must be inactive with an empty FIFO");
        term.send(x"21");
        wait for 12 * BIT_T;
        check(vi_n(INT_LINE_C) = '0', "S13: VI" & integer'image(INT_LINE_C) & "* must go low with RxRDY");
        for i in 0 to 7 loop
          if i /= INT_LINE_C then
            check(vi_n(i) /= '0', "S13: other VI* line " & integer'image(i) & " must stay inactive");
          end if;
        end loop;
        io_out(P_CTL, x"33");      -- RxE off: interrupt follows RxE
        wait for 300 ns;
        check(vi_n(INT_LINE_C) /= '0', "S13: RxRDY pin is gated by RxE");
        io_out(P_CTL, CMD_RUN);
        wait for 300 ns;
        check(vi_n(INT_LINE_C) = '0', "S13: VI* low again with RxE");
        io_in(P_DATA, rd);
        wait for 300 ns;
        check(rd = x"21" and vi_n(INT_LINE_C) /= '0', "S13: VI* must clear after the read");
        io_out(P_DATA, x"22");
        wait_term_rx(1, 4 * 10 * BIT_T, s_good);
        wait for 5 * BIT_T;
        check(vi_n(INT_LINE_C) /= '0', "S13: no TX interrupt when INT_ON_TX is false");
        drain_term;
        end_scenario("S13: RX interrupt on VI3*, polarity, gating, no TX interrupt", sc_fail);
      end if;

      -------------------------------------------------------------------------
      -- reset behaviour
      -------------------------------------------------------------------------
      sc_fail := fail_cnt;
      term.send(x"E5", K_BAD_STOP);
      term.send(x"11");
      wait for 3 * 10 * BIT_T;
      io_in(P_CTL, st);
      check(st(1) = '1' and st(5) = '1', "S14: prepare: data and FE pending, got " & to_hstring(st));
      pulse_slave_clr;
      io_in(P_CTL, st);
      check(st = x"85", "S14: SLAVE_CLR* must reset the USART, status " & to_hstring(st));
      check(exp(2) = '1' and exp(0) = '1', "S14: RTS1_N/TXD1 inactive after SLAVE_CLR*");
      if cfg_rom then
        mem_rd(x"0020", rd);
        check(rd = x"5A", "S14: SLAVE_CLR* must not switch the boot overlay on, got " & to_hstring(rd));
      end if;
      sio_init(MODE_8N1, CMD_RUN);
      term.send(x"E5", K_BAD_STOP);
      term.send(x"11");
      wait for 3 * 10 * BIT_T;
      io_out(P_DATA, x"77", 0 ns);
      wait for 5 * BIT_T + 100 ns;
      pulse_reset;
      wait for 12 * BIT_T;
      drain_term;
      term.clear_errors;
      io_in(P_CTL, st);
      check(st = x"85", "S14: RESET* must reset the USART, status " & to_hstring(st));
      check(exp(2) = '1' and exp(0) = '1' and exp(10) = '0' and exp(11) = '0', "S14: outputs after RESET*");
      if cfg_ram then
        mem_rd(x"0100", rd);
        check(rd = x"A5" or not cfg_rom, "S14: RAM content must survive RESET*, got " & to_hstring(rd));
      end if;
      if cfg_rom then
        mem_rd(x"0020", rd);
        check(rd = BOOTROM_IMAGE(16#20#), "S14: RESET* must switch the boot overlay on, got " & to_hstring(rd));
      end if;
      -- after the reset the control port expects a mode instruction again
      drain_term;
      io_out(P_CTL, MODE_8N1);
      io_out(P_CTL, CMD_RUN);
      io_out(P_DATA, x"6B");
      wait_term_rx(1, 4 * 10 * BIT_T, s_good);
      check(s_good, "S14: TX after mode+command following the reset");
      if term.rx_count > 0 then
        expect_frame(x"6B", 0, "S14 after reset");
      end if;
      end_scenario("S14: SLAVE_CLR* and RESET* behaviour (USART, boot overlay, pins)", sc_fail);
      end if;
    end if;

    ---------------------------------------------------------------------------
    -- REAL_BAUD: nominal 9600 baud
    ---------------------------------------------------------------------------
    if CFG = "REAL_BAUD" then
      sc_fail := fail_cnt;
      check(abs(real(BIT_T / 1 ns) - 1.0e9 / 9600.0) / (1.0e9 / 9600.0) < 0.001,
            "R: bit time " & time'image(BIT_T) & " deviates more than 0.1 % from 9600 baud");
      term.send(x"B7");
      rx_byte(rd);
      check(rd = x"B7", "R: received " & to_hstring(rd) & ", expected B7h");
      end_scenario("R: BAUD_DIV 651 gives 9600 baud within 0.1 %, one character each way", sc_fail);
    end if;

    ---------------------------------------------------------------------------
    -- LOADER: 8080 model runs the boot ROM hex loader
    ---------------------------------------------------------------------------
    if CFG = "LOADER" then
      sc_fail := fail_cnt;
      ph_in_low0 := cov_ph_in_low;
      mem_rd(x"0000", rd);
      check(rd = x"31", "L: first ROM byte is 31h (LXI SP), got " & to_hstring(rd));
      check(cov_ph_in_low > ph_in_low0, "L: PHANTOM* must be driven low for the ROM window (BOOTROM_DRIVE_PHANTOM)");
      mem_rd(x"0100", rd);
      mem_wr(x"0100", x"00");
      check(cov_ph_out_low = 0, "L: PHANTOM* must stay high outside the window");

      term_cfg(8, PAR_NONE, 1, true);
      cpu_run <= '1';
      wait_term_rx(1, 2 ms, s_good);
      check(s_good, "L: loader did not print the ready prompt");
      if term.rx_count > 0 then
        expect_frame(ch_to_slv('>'), 0, "L prompt");
      end if;
      -- error handling first: bad checksum, address in the ROM window, record type 02, EOF without start
      send_string(":01010000AB00" & LF);
      wait_term_rx(1, 3 ms, s_good);
      send_string(":01005000416E" & LF);
      wait_term_rx(2, 3 ms, s_good);
      send_string(":020000020000FC" & LF);
      wait_term_rx(3, 3 ms, s_good);
      send_string(":00000001FF" & LF);
      wait_term_rx(4, 3 ms, s_good);
      check(s_good and term.rx_text = "CATK", "L: loader error replies: '" & term.rx_text & "', expected CATK");
      drain_term;
      -- the test program (5 records at 0200h + 1 data record at 0300h + EOF with start 0200h)
      send_string(TESTPROG_HEX);
      wait until cpu_halted = '1' for 60 ms;
      check(cpu_halted = '1', "L: the loaded program did not reach HLT (pc " & to_hstring(cpu_pc) & ")");
      wait for 3 * 10 * BIT_T;
      check(term.rx_text = "......PASS" & CR & LF,
            "L: loader/test program output was '" & term.rx_text & "', expected six dots and PASS");
      check(term.timing_errors = 0, "L: terminal edge errors");
      report "L: " & integer'image(cpu_instr) & " instructions executed by the 8080 model, end at pc " &
             to_hstring(cpu_pc) severity note;
      cpu_run <= '0';
      wait for 2 us;
      -- RAM holds the program and the overlay is off
      mem_rd(x"0200", rd);
      check(rd = x"31", "L: program byte at 0200h, got " & to_hstring(rd));
      mem_rd(x"0305", rd);
      check(rd = x"06", "L: table byte at 0305h, got " & to_hstring(rd));
      mem_rd(x"0010", rd);
      check(rd = x"00", "L: overlay must be off after the loader (RAM at 0010h empty), got " & to_hstring(rd));
      mem_rd(x"FFF0", rd);
      check(rd = x"D3", "L: trampoline OUT opcode in RAM at FFF0h, got " & to_hstring(rd));
      end_scenario("L: 8080 model runs the hex loader from ROM, error replies, flow control, loaded program", sc_fail);
    end if;

    ---------------------------------------------------------------------------
    -- DMA hand-over while the serial or boot ROM personality is present.
    ---------------------------------------------------------------------------
    if cfg_ram or cfg_rom then
      sc_fail := fail_cnt;
      if cfg_ram then
        mem_wr(x"1234", x"5A");
      end if;
      dma_busy <= '1';
      io_out(x"F8", x"34");
      io_out(x"F9", x"12");
      io_out(x"FA", x"D7");
      io_out(x"FB", x"03");
      if to_x01(hold_n) /= '0' then
        wait until to_x01(hold_n) = '0' for 10 us;
      end if;
      check(to_x01(hold_n) = '0', "DMA: client did not assert HOLD*");
      if to_x01(phlda) /= '1' then
        wait until to_x01(phlda) = '1' for 10 us;
      end if;
      check(to_x01(phlda) = '1', "DMA: master did not grant the bus");
      -- Watch from the pHLDA rise. A later sample misses a release that
      -- ends in the first 30 ns. A later pulled-low level does not prove
      -- the master kept driving. DO releases on pHLDA, so this check does
      -- not require the master to keep driving DO.
      t0 := now + 5 us;
      while to_x01(phlda) = '1' and to_x01(adsb_n) /= '0'
            and to_x01(sdsb_n) /= '0' and to_x01(cdsb_n) /= '0'
            and now < t0 loop
        check(master_holds_bus(m_bus_drv)
              and master_fpga_holds_pulled(m_f_phi, m_f_clock, m_f_pwait, m_f_pinte, m_f_sstack),
              "DMA: master released an address bit, a status line, pSYNC, pSTVAL*, pDBIN, pWR*, or a state line, or the FPGA released PHI, CLOCK, PWAIT, PINTE, or sSTACK, after pHLDA and before a disable line fell");
        wait on m_bus_drv, adsb_n, sdsb_n, cdsb_n, phlda,
                m_f_phi, m_f_clock, m_f_pwait, m_f_pinte, m_f_sstack for 2 us;
        exit when to_x01(adsb_n) = '0' or to_x01(sdsb_n) = '0'
               or to_x01(cdsb_n) = '0' or to_x01(phlda) = '0';
      end loop;
      if to_x01(phlda) /= '0' then
        wait until to_x01(phlda) = '0' for 30 us;
      end if;
      check(to_x01(phlda) = '0' and to_x01(hold_n) /= '0', "DMA: hand-back did not finish");
      dma_busy <= '0';
      wait for 1 us;
      io_in(x"FB", rd);
      check(rd(1) = '1' and rd(0) = '0',
            "DMA: status port FBh did not show a finished cycle, got " & to_hstring(rd));
      if cfg_ram then
        -- The RAM answers only while the client is a slave. A DMA cycle must
        -- not change that byte, and the master must read it after the hand-back.
        mem_rd(x"1234", rd);
        check(rd = x"5A", "DMA: RAM byte changed or did not answer after the hand-over, got " & to_hstring(rd));
        mem_wr(x"1234", x"C3");
        mem_rd(x"1234", rd);
        check(rd = x"C3", "DMA: master RAM write failed after the hand-over, got " & to_hstring(rd));
      end if;
      if cfg_rom then
        -- OUT FDh in the earlier scenarios turns the overlay off. RESET*
        -- turns it on again, which is the state the DMA hand-over must leave intact.
        tb_reset_pull <= '1';
        wait for 500 ns;
        tb_reset_pull <= '0';
        wait for 2 us;
        mem_rd(x"0000", rd);
        check(rd = BOOTROM_IMAGE(0),
              "DMA: boot ROM window did not answer after the hand-over, got " & to_hstring(rd));
      end if;
      end_scenario("DMA: hand-over with SIO-2 or boot ROM enabled", sc_fail);
    end if;

    ---------------------------------------------------------------------------
    -- Final summary
    ---------------------------------------------------------------------------
    wait for 1 us;
    if (not cfg_drive and cov_ph_in_low > 0) or (cfg_drive and cov_ph_out_low > 0) then
      cov_fail := cov_fail + 1;
      report "PHANTOM* drive error: in-window low=" & integer'image(cov_ph_in_low) &
             ", out-of-window low=" & integer'image(cov_ph_out_low) severity error;
    end if;
    mon_total := cont_err_cnt + di_err_cnt + exp_err_cnt + ph_err_cnt + di_x_err_cnt + dma_keep_err_cnt;
    cov_check("contention (sampled cycles x 100 / elapsed cycles)", cov_cont_cycles * 100,
              75 * (now / CLK_PERIOD));
    if CFG = "FAST" then
      cov_check("DI valid", cov_di_valid, 600);
      cov_check("DI release", cov_di_release, 600);
      cov_check("SIO IN cycles seen on the bus", cov_sio_in, 450);
      cov_check("SIO OUT cycles seen on the bus", cov_sio_out, 70);
      cov_check("window (0000h..00FFh) reads seen on the bus", cov_win_rd, 250);
      cov_check("sweep: status read before arrival", cov_sweep_early, 5);
      cov_check("sweep: status read after arrival", cov_sweep_late, 5);
      cov_check("terminal frames received", term.frames_seen, 80);
      cov_check("J5 pin checks", cov_exp_chk, 1000);
    elsif CFG = "LOADER" then
      cov_check("DI valid", cov_di_valid, 1500);
      cov_check("DI release", cov_di_release, 1500);
      cov_check("SIO IN cycles seen on the bus", cov_sio_in, 400);
      cov_check("SIO OUT cycles seen on the bus", cov_sio_out, 10);
      cov_check("window (0000h..00FFh) reads seen on the bus", cov_win_rd, 500);
      cov_check("PHANTOM* low in window", cov_ph_in_low, 100);
      cov_check("terminal frames received", term.frames_seen, 10);
      cov_check("8080 instructions executed", cpu_instr, 1000);
      cov_check("PHANTOM* checks at window strobes (overlay on)", cov_ph_stb_on, 5000);
      cov_check("PHANTOM* checks at window strobes (overlay off)", cov_ph_stb_off, 1);
      cov_check("PHANTOM* checks at strobes outside the window", cov_ph_stb_nw, 1500);
      cov_check("PHANTOM* hold checks after the strobe", cov_ph_hold, 10000);
    elsif CFG = "PHANTOM" then
      cov_check("DI valid", cov_di_valid, 500);
      cov_check("DI release", cov_di_release, 500);
      cov_check("window (0000h..00FFh) reads seen on the bus", cov_win_rd, 400);
      cov_check("PHANTOM* low in window", cov_ph_in_low, 250);
      cov_check("PHANTOM* checks at window strobes (overlay on)", cov_ph_stb_on, 300);
      cov_check("PHANTOM* checks at window strobes (overlay off)", cov_ph_stb_off, 200);
      cov_check("PHANTOM* checks at strobes outside the window", cov_ph_stb_nw, 80);
      -- Only a measured hold counts. The old minimum of 600 also counted
      -- strobes where PHANTOM* was never low.
      cov_check("PHANTOM* hold checks after the strobe", cov_ph_hold, 300);
      cov_check("PHANTOM* low-level samples with a window address in RESET*", cov_ph_rst_win, 500);
      cov_check("PHANTOM* low-level samples with a window address, overlay off", cov_ph_off_win, 20000);
      cov_check("other card: reads blocked by PHANTOM*", oc_rd_blk, 300);
      cov_check("other card: reads answered", oc_rd_ans, 300);
      cov_check("other card: writes blocked by PHANTOM*", oc_wr_blk, 1);
      cov_check("other card: writes stored", oc_wr_ok, 2);
    elsif CFG = "REAL_BAUD" then
      cov_check("DI valid", cov_di_valid, 10);
      cov_check("SIO IN cycles seen on the bus", cov_sio_in, 10);
      cov_check("terminal frames received", term.frames_seen, 1);
    else
      cov_check("DI valid", cov_di_valid, 400);
      cov_check("SIO IN cycles seen on the bus", cov_sio_in, 400);
      cov_check("terminal frames received", term.frames_seen, 80);
    end if;

    report "=== SIO-2 Co-Simulation Summary [" & CFG & "/" & SIM_STAGE & "] ===" severity note;
    report "  Checks passed: " & integer'image(pass_cnt) & ", failed: " & integer'image(fail_cnt) &
           ", monitor errors: " & integer'image(mon_total) &
           " (cont=" & integer'image(cont_err_cnt) & ", di=" & integer'image(di_err_cnt) &
           ", exp=" & integer'image(exp_err_cnt) & "), coverage failures: " & integer'image(cov_fail) severity note;
    report "  Coverage: cont_cycles=" & integer'image(cov_cont_cycles) &
           ", di_valid=" & integer'image(cov_di_valid) & ", di_release=" & integer'image(cov_di_release) &
           ", sio_in=" & integer'image(cov_sio_in) & ", sio_out=" & integer'image(cov_sio_out) &
           ", win_rd=" & integer'image(cov_win_rd) & ", ph_in_low=" & integer'image(cov_ph_in_low) &
           ", ph_out_low=" & integer'image(cov_ph_out_low) &
           ", sweep_early/late=" & integer'image(cov_sweep_early) & "/" & integer'image(cov_sweep_late) &
           ", term_frames=" & integer'image(term.frames_seen) &
           ", exp_checks=" & integer'image(cov_exp_chk) &
           ", cpu_instr=" & integer'image(cpu_instr) severity note;
    report "  Timing: max_di_valid=" & time'image(max_di_valid_ns) & ", max_di_rel=" & time'image(max_di_rel_ns) severity note;
    if cfg_drive then
      report "  PHANTOM*: strobes on/off/outside=" & integer'image(cov_ph_stb_on) & "/" &
             integer'image(cov_ph_stb_off) & "/" & integer'image(cov_ph_stb_nw) &
             ", min_setup=" & time'image(min_ph_setup) & ", min_release_setup=" & time'image(min_ph_rel_setup) &
             ", min_release_after_strobe=" & time'image(min_ph_hold) &
             ", min_edge_after_strobe=" & time'image(min_ph_edge_after) &
             ", max_assert_delay=" & time'image(max_ph_assert) & ", max_release_delay=" & time'image(max_ph_release) &
             ", max_off_delay=" & time'image(max_ph_off_dly) &
             ", max_assert_after_reset=" & time'image(max_ph_after_rst) &
             ", rst_win=" & integer'image(cov_ph_rst_win) & ", off_win=" & integer'image(cov_ph_off_win) &
             ", errors=" & integer'image(ph_err_cnt) & ", di_x=" & integer'image(di_x_err_cnt) severity note;
    end if;
    if cfg_other then
      report "  Other card: answered=" & integer'image(oc_rd_ans) & ", blocked=" & integer'image(oc_rd_blk) &
             ", writes stored/blocked=" & integer'image(oc_wr_ok) & "/" & integer'image(oc_wr_blk) severity note;
    end if;
    if fail_cnt = 0 and mon_total = 0 and cov_fail = 0 then
      report "SIO2 RESULT [" & CFG & "/" & SIM_STAGE & "]: PASS" severity note;
    else
      report "SIO2 RESULT [" & CFG & "/" & SIM_STAGE & "]: FAIL" severity error;
    end if;

    sim_done <= true;
    wait for 20 ns;
    finish;
  end process;

end architecture sim;
