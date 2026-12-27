-------------------------------------------------------------------------------
-- Testbench: DMA bus ownership of the revision 2 S-100 client card against
-- models of its counterparts.
--
-- Terms used in this file:
--   DMA   = direct memory access: the card, not the CPU, drives the bus
--   XS I, XS II = the two bus transfer states of IEEE 696 (take over, give back)
--   CP-A  = IMSAI front panel, revision 4. It forms MWRT (memory write pulse)
--           from pWR* and sOUT with three gates (about 40 ns delay).
--   MWRT  = memory write pulse
--   LVC, ACT = the 74LVC245A (3.3 V, receive) and 74ACT245 (5 V, transmit)
--           level translators, modelled with their maximum delays
--   pad   = pin of the FPGA; all FPGA outputs reach the pad 8 ns after the clock
--   HOLD*, pHLDA = bus request and bus grant
--   ADSB*, SDSB*, DODSB*, CDSB* = disable lines (address, status, data out,
--           control outputs of the other master)
--
-- Models
--   * Permanent master: behaves like s100_master.vhdl. It starts cycles with
--     pSYNC/pDBIN at 2 MHz, grants HOLD* only between cycles (pHLDA 16 ns after
--     the PHI edge), keeps the shared address, status, and strobe enable on
--     after pHLDA until ADSB*, SDSB*, or CDSB* falls, releases DO on pHLDA,
--     honours the four disable lines through a 20 ns synchronizer, and drives
--     again as soon as pHLDA is low and no disable line is low.
--   * CP-A: MWRT = pWR* low AND sOUT low, 40 ns delay.
--   * Memory: writes on the trailing edge of MWRT (it samples address and data
--     then), reads while pDBIN and sMEMR are high.
--   * Bus terminator: every undriven line is pulled to a weak high.
--
-- Checks (each stops the simulation with a message):
--   * no line is ever driven '0' and '1' at once, and two strong drivers fail
--     even when they drive the same level
--   * break before make: 19 ns between disabling one translator group and
--     enabling a conflicting one
--   * XS I/XS II order and times (see s100_client_bus_control.vhdl)
--   * every MWRT pulse belongs to an announced write with the right address
--     and data; no other pulse occurs (a glitch on pWR* would write memory)
--   * slave read: DI valid within 70 ns after pDBIN high and released within
--     70 ns after pDBIN low, also while HOLD* waits for the grant (O_REQ);
--     there the read request follows slave_ok like in personality_ram4a4
--   * slave_ok is never '1' while the card drives or takes over the bus
--   * the gap in which pSYNC floats during the take over is measured
--   * while ADSB*, SDSB* and CDSB* are high, the master keeps driving every
--     address bit, every status line, pSYNC, pSTVAL*, pDBIN, and pWR*.
--     Watching only the shared enable is not enough.
--     sM1 = op-code fetch status; sHLTA = halt acknowledge; sINTA = interrupt
--     acknowledge; sSTACK = stack status; pSTVAL* = status valid, active low.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

entity tb_s100_client_dma is
  generic (
    -- Delay in ns of pHLDA after the PHI edge in which the master decides. The
    -- bus master of this project grants right at the PHI edge (0 ns); other
    -- masters grant later. Run the test with 0, 200 and 400.
    GRANT_NS : natural := 0
  );
end entity tb_s100_client_dma;

architecture sim of tb_s100_client_dma is
  constant PAD : time := 8 ns;   -- FPGA clock to pad

  type mem_t is array (0 to 1023) of std_logic_vector(7 downto 0);

  function hasx (v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if v(i) = 'X' or v(i) = 'U' or v(i) = 'W' then
        return true;
      end if;
    end loop;
    return false;
  end function;

  function idx (a : std_logic_vector(15 downto 0)) return natural is
  begin
    if hasx(a) then
      return 0;
    end if;
    return to_integer(unsigned(a(9 downto 0)));
  end function;

  -- A translator output is a strong level.
  function lvc (s : std_logic) return std_logic is
  begin
    case s is
      when '1' | 'H' => return '1';
      when '0' | 'L' => return '0';
      when others    => return 'X';
    end case;
  end function;

  signal clk : std_logic := '0';
  signal rst : std_logic := '1';
  signal phi : std_logic := '0';

  -- Bus lines. Bit order of b_as: 19 sWO*, 18 sMEMR, 17 sINP, 16 sOUT, 15..0 A.
  -- Bit order of b_ctl: 2 pSYNC, 1 pDBIN, 0 pWR*.
  -- Bit order of b_st: 3 sM1, 2 sHLTA, 1 sINTA, 0 sSTACK.
  signal b_as    : std_logic_vector(19 downto 0);
  signal b_ctl   : std_logic_vector(2 downto 0);
  signal b_st    : std_logic_vector(3 downto 0);
  signal b_pstval_n : std_logic;
  signal b_do    : std_logic_vector(7 downto 0);
  signal b_di    : std_logic_vector(7 downto 0);
  signal b_phlda : std_logic;
  signal b_hold_n, b_adsb_n, b_sdsb_n, b_dodsb_n, b_cdsb_n : std_logic;
  signal b_rdy, b_xrdy : std_logic;
  signal mwrt    : std_logic;

  -- FPGA nets and pins
  signal f_as    : std_logic_vector(19 downto 0);
  signal f_d     : std_logic_vector(7 downto 0);
  signal f_ctl_i : std_logic_vector(2 downto 0);
  signal f_phlda, f_phi, f_rdy, f_xrdy : std_logic := '1';
  signal d_as_o  : std_logic_vector(19 downto 0);
  signal d_d_o   : std_logic_vector(7 downto 0);
  signal d_ctl_o : std_logic_vector(2 downto 0);

  -- Controller
  signal slave_rd_req : std_logic := '0';
  signal slave_auto   : std_logic := '0';  -- read request gated by slave_ok
  signal slave_rd_req_dut : std_logic;
  signal dma_req      : std_logic := '0';
  signal c_bus_rx_oe_n, c_dma_tx_oe_n, c_ctl_tx_oe_n, c_do_rx_oe_n,
         c_do_tx_oe_n, c_di_rx_oe_n, c_di_tx_oe_n : std_logic;
  signal c_a_drive, c_d_drive : std_logic;
  signal c_hold_n, c_dsb_n, c_cdsb_n : std_logic;
  signal dma_ready, slave_ok : std_logic;
  signal own_code  : std_logic_vector(3 downto 0);
  signal prof_code : std_logic_vector(2 downto 0);

  -- Cycle generator
  signal cyc_req   : std_logic := '0';
  signal cyc_wr    : std_logic := '0';
  signal cyc_addr  : std_logic_vector(15 downto 0) := (others => '0');
  signal cyc_wdata : std_logic_vector(7 downto 0) := (others => '0');
  signal cyc_ack   : std_logic;
  signal cyc_rdata : std_logic_vector(7 downto 0);

  -- Pad-level versions of all FPGA outputs
  signal p_bus_rx_oe_n, p_dma_tx_oe_n, p_ctl_tx_oe_n, p_do_rx_oe_n,
         p_do_tx_oe_n, p_di_rx_oe_n, p_di_tx_oe_n : std_logic;
  signal p_a_drive, p_d_drive : std_logic;
  signal p_hold_n, p_dsb_n, p_cdsb_n : std_logic;
  -- True once the client has driven the control lines during this grant.
  -- A pHLDA fall after a HOLD the client did not request does not set it.
  signal client_ctl_drove : boolean := false;
  signal p_as_o  : std_logic_vector(19 downto 0);
  signal p_ctl_o : std_logic_vector(2 downto 0);
  signal p_d_o   : std_logic_vector(7 downto 0);

  constant SLAVE_RDATA : std_logic_vector(7 downto 0) := x"A5";

  -- Permanent master model
  signal m_phlda_r : std_logic := '0';
  signal m_as      : std_logic_vector(19 downto 0) := (others => '0');
  signal m_ctl     : std_logic_vector(2 downto 0) := "001";
  signal m_st      : std_logic_vector(3 downto 0) := (others => '0');
  signal m_pstval_n : std_logic := '1';
  signal m_do      : std_logic_vector(7 downto 0) := (others => '0');
  signal m_bus_oe_n, m_do_oe_n : std_logic := '1';
  signal m_as_drv  : std_logic_vector(19 downto 0);
  signal m_ctl_drv : std_logic_vector(2 downto 0);
  signal m_st_drv  : std_logic_vector(3 downto 0);
  signal m_pstval_drv : std_logic_vector(0 downto 0);
  signal m_keep_on : std_logic := '0';
  signal hold_d, adsb_d, sdsb_d, cdsb_d, dodsb_d : std_logic := '1';
  signal m_cycles  : natural := 0;
  signal mask_hold : boolean := false;   -- the master ignores HOLD*

  -- Memory and CP-A model
  signal mem         : mem_t := (others => (others => '0'));
  signal mem_q       : std_logic_vector(7 downto 0);
  signal mem_rd_en   : boolean := true;
  signal rd_oe_n     : std_logic;
  signal wr_count    : natural := 0;
  signal exp_wr_n    : natural := 0;
  signal exp_wr_addr : std_logic_vector(15 downto 0) := (others => '0');
  signal exp_wr_data : std_logic_vector(7 downto 0) := (others => '0');

  -- Test control and measurements
  signal xrdy_low      : std_logic := '0';
  signal arm_wait      : std_logic := '0';
  signal slave_test    : std_logic := '0';
  signal slave_hits    : natural := 0;
  signal gap_check_en  : std_logic := '1';
  signal gap_count     : natural := 0;
  signal last_dbin_width : time := 0 ns;
begin
  clk <= not clk after 5 ns;
  phi <= not phi after 250 ns;

  -----------------------------------------------------------------------------
  -- Bus terminator: undriven lines are pulled weakly high
  -----------------------------------------------------------------------------
  b_as      <= (others => 'H');
  b_ctl     <= (others => 'H');
  b_st      <= (others => 'H');
  b_pstval_n <= 'H';
  b_do      <= (others => 'H');
  b_di      <= (others => 'H');
  b_hold_n  <= 'H';
  b_adsb_n  <= 'H';
  b_sdsb_n  <= 'H';
  b_dodsb_n <= 'H';
  b_cdsb_n  <= 'H';
  b_rdy     <= 'H';
  b_xrdy    <= 'H';

  b_xrdy <= '0' when xrdy_low = '1' else 'Z';

  -----------------------------------------------------------------------------
  -- Device under test
  -----------------------------------------------------------------------------
  u_dut : entity work.s100_client_bus_interface
    port map (
      clk => clk, rst => rst,
      f_phlda => f_phlda, f_phi => f_phi, f_rdy => f_rdy, f_xrdy => f_xrdy,
      f_ctl_i => f_ctl_i, f_d_i => f_d,
      f_as_o => d_as_o, f_as_oe => c_a_drive,
      f_d_o => d_d_o, f_d_oe => c_d_drive, f_ctl_o => d_ctl_o,
      ls_bus_rx_oe_n => c_bus_rx_oe_n, ls_dma_tx_oe_n => c_dma_tx_oe_n,
      ls_ctl_tx_oe_n => c_ctl_tx_oe_n, ls_do_rx_oe_n => c_do_rx_oe_n,
      ls_do_tx_oe_n => c_do_tx_oe_n, ls_di_rx_oe_n => c_di_rx_oe_n,
      ls_di_tx_oe_n => c_di_tx_oe_n,
      hold_n => c_hold_n, dsb_n => c_dsb_n, cdsb_n => c_cdsb_n,
      slave_rd_req => slave_rd_req_dut, slave_rdata => SLAVE_RDATA,
      slave_ok => slave_ok,
      dma_req => dma_req, dma_ready => dma_ready,
      cyc_req => cyc_req, cyc_wr => cyc_wr, cyc_addr => cyc_addr,
      cyc_wdata => cyc_wdata, cyc_ack => cyc_ack, cyc_rdata => cyc_rdata,
      own_code => own_code, prof_code => prof_code);

  -- Like personality_ram4a4: a selected read is only armed while slave_ok.
  slave_rd_req_dut <= slave_rd_req or (slave_auto and slave_ok);

  -- Always-enabled input buffers (6 ns)
  f_phlda <= transport lvc(b_phlda) after 6 ns;
  f_phi   <= transport lvc(phi) after 6 ns;
  f_rdy   <= transport lvc(b_rdy)  after 6 ns;
  f_xrdy  <= transport lvc(b_xrdy) after 6 ns;

  -- FPGA outputs reach the pad 8 ns after the clock
  p_bus_rx_oe_n <= transport c_bus_rx_oe_n after PAD;
  p_dma_tx_oe_n <= transport c_dma_tx_oe_n after PAD;
  p_ctl_tx_oe_n <= transport c_ctl_tx_oe_n after PAD;
  p_do_rx_oe_n  <= transport c_do_rx_oe_n  after PAD;
  p_do_tx_oe_n  <= transport c_do_tx_oe_n  after PAD;
  p_di_rx_oe_n  <= transport c_di_rx_oe_n  after PAD;
  p_di_tx_oe_n  <= transport c_di_tx_oe_n  after PAD;
  p_a_drive     <= transport c_a_drive     after PAD;
  p_d_drive     <= transport c_d_drive     after PAD;
  p_hold_n      <= transport c_hold_n      after PAD;
  p_dsb_n       <= transport c_dsb_n       after PAD;
  p_cdsb_n      <= transport c_cdsb_n      after PAD;
  p_as_o  <= transport d_as_o  after PAD;
  p_ctl_o <= transport d_ctl_o after PAD;
  p_d_o   <= transport d_d_o   after PAD;

  f_as <= p_as_o when p_a_drive = '1' else (others => 'Z');
  f_d  <= p_d_o  when p_d_drive = '1' else (others => 'Z');

  -- Open-collector lines (MOSFET switch, 10 ns)
  b_hold_n  <= '0' after 10 ns when p_hold_n = '0' else 'Z' after 10 ns;
  b_adsb_n  <= '0' after 10 ns when p_dsb_n = '0'  else 'Z' after 10 ns;
  b_sdsb_n  <= '0' after 10 ns when p_dsb_n = '0'  else 'Z' after 10 ns;
  b_dodsb_n <= '0' after 10 ns when p_dsb_n = '0'  else 'Z' after 10 ns;
  b_cdsb_n  <= '0' after 10 ns when p_cdsb_n = '0' else 'Z' after 10 ns;

  -- Level translators
  u_as_rx : entity work.tb_tri_buf
    generic map (W => 20, T_PD => 6300 ps, T_EN => 6300 ps, T_DIS => 7500 ps)
    port map (d => b_as, oe_n => p_bus_rx_oe_n, q => f_as);
  u_as_tx : entity work.tb_tri_buf
    generic map (W => 20, T_PD => 8 ns, T_EN => 11 ns, T_DIS => 11 ns)
    port map (d => f_as, oe_n => p_dma_tx_oe_n, q => b_as);
  u_ctl_rx : entity work.tb_tri_buf
    generic map (W => 3, T_PD => 6300 ps, T_EN => 6300 ps, T_DIS => 7500 ps)
    port map (d => b_ctl, oe_n => p_bus_rx_oe_n, q => f_ctl_i);
  u_ctl_tx : entity work.tb_tri_buf
    generic map (W => 3, T_PD => 8 ns, T_EN => 11 ns, T_DIS => 11 ns)
    port map (d => p_ctl_o, oe_n => p_ctl_tx_oe_n, q => b_ctl);
  u_do_rx : entity work.tb_tri_buf
    generic map (W => 8, T_PD => 6300 ps, T_EN => 6300 ps, T_DIS => 7500 ps)
    port map (d => b_do, oe_n => p_do_rx_oe_n, q => f_d);
  u_do_tx : entity work.tb_tri_buf
    generic map (W => 8, T_PD => 8 ns, T_EN => 11 ns, T_DIS => 11 ns)
    port map (d => f_d, oe_n => p_do_tx_oe_n, q => b_do);
  u_di_rx : entity work.tb_tri_buf
    generic map (W => 8, T_PD => 6300 ps, T_EN => 6300 ps, T_DIS => 7500 ps)
    port map (d => b_di, oe_n => p_di_rx_oe_n, q => f_d);
  u_di_tx : entity work.tb_tri_buf
    generic map (W => 8, T_PD => 8 ns, T_EN => 11 ns, T_DIS => 11 ns)
    port map (d => f_d, oe_n => p_di_tx_oe_n, q => b_di);

  -----------------------------------------------------------------------------
  -- Permanent master model
  -----------------------------------------------------------------------------
  hold_d  <= transport lvc(b_hold_n)  after 20 ns;
  adsb_d  <= transport lvc(b_adsb_n)  after 20 ns;
  sdsb_d  <= transport lvc(b_sdsb_n)  after 20 ns;
  cdsb_d  <= transport lvc(b_cdsb_n)  after 20 ns;
  dodsb_d <= transport lvc(b_dodsb_n) after 20 ns;

  -- Shared enable stays on after pHLDA until a disable line falls.
  m_bus_oe_n <= '0' when (adsb_d = '1' and cdsb_d = '1' and sdsb_d = '1') else '1';
  m_do_oe_n  <= '0' when (m_phlda_r = '0' and dodsb_d = '1') else '1';

  u_m_as : entity work.tb_tri_buf
    generic map (W => 20, T_PD => 0 ns, T_EN => 16 ns, T_DIS => 40 ns)
    port map (d => m_as, oe_n => m_bus_oe_n, q => b_as, drv => m_as_drv);
  u_m_ctl : entity work.tb_tri_buf
    generic map (W => 3, T_PD => 0 ns, T_EN => 16 ns, T_DIS => 40 ns)
    port map (d => m_ctl, oe_n => m_bus_oe_n, q => b_ctl, drv => m_ctl_drv);
  u_m_st : entity work.tb_tri_buf
    generic map (W => 4, T_PD => 0 ns, T_EN => 16 ns, T_DIS => 40 ns)
    port map (d => m_st, oe_n => m_bus_oe_n, q => b_st, drv => m_st_drv);
  u_m_pstval : entity work.tb_tri_buf
    generic map (W => 1, T_PD => 0 ns, T_EN => 16 ns, T_DIS => 40 ns)
    port map (d(0) => m_pstval_n, oe_n => m_bus_oe_n, q(0) => b_pstval_n, drv => m_pstval_drv);
  u_m_do : entity work.tb_tri_buf
    generic map (W => 8, T_PD => 0 ns, T_EN => 16 ns, T_DIS => 40 ns)
    port map (d => m_do, oe_n => m_do_oe_n, q => b_do);

  b_phlda <= transport m_phlda_r after 16 ns;

  -- While no disable line has fallen, the master must keep driving every
  -- address bit, every status line, pSYNC, pSTVAL*, pDBIN, and pWR*.
  -- The translator enable delay is 16 ns. A check of m_bus_oe_n alone
  -- would pass if one of those lines was released. The delayed '1' waits
  -- for that enable. The immediate '0' stops the check as soon as a
  -- disable line falls, before the 40 ns disable delay.
  m_keep_on <= '1' after 17 ns
                 when (adsb_d = '1' and sdsb_d = '1' and cdsb_d = '1')
                 else '0';

  master_keep : process (m_keep_on, m_as_drv, m_ctl_drv, m_st_drv, m_pstval_drv)
    variable addr_on : boolean;
  begin
    if m_keep_on = '1' then
      addr_on := true;
      for i in 0 to 15 loop
        if m_as_drv(i) /= '1' then
          addr_on := false;
        end if;
      end loop;
      assert addr_on
        report "master released an address bit while the shared enable was supposed to stay on"
        severity failure;
      assert m_as_drv(16) = '1' and m_as_drv(17) = '1'
         and m_as_drv(18) = '1' and m_as_drv(19) = '1'
         and m_st_drv(0) = '1' and m_st_drv(1) = '1'
         and m_st_drv(2) = '1' and m_st_drv(3) = '1'
        report "master released a status line while the shared enable was supposed to stay on"
        severity failure;
      assert m_ctl_drv(0) = '1' and m_ctl_drv(1) = '1' and m_ctl_drv(2) = '1'
         and m_pstval_drv(0) = '1'
        report "master released pSYNC, pSTVAL*, pDBIN, or pWR* while the shared enable was supposed to stay on"
        severity failure;
    end if;
  end process;

  master : process
    type mst_t is (M_IDLE, M_T1, M_T2, M_T3, M_HOLD);
    variable st   : mst_t := M_IDLE;
    variable addr : unsigned(15 downto 0) := x"0400";

    procedure start_cycle is
    begin
      addr   := addr + 1;
      m_as   <= "1100" & std_logic_vector(addr);  -- memory read
      m_st   <= "0000";                            -- sM1/sHLTA/sINTA/sSTACK low
      m_pstval_n <= '0';                           -- status valid
      m_do   <= x"82";                             -- status word
      m_ctl  <= "101";                             -- pSYNC high
      m_cycles <= m_cycles + 1;
      st     := M_T1;
    end procedure;
  begin
    wait until rising_edge(phi);
    case st is
      when M_T1 =>
        m_ctl <= "011";            -- pSYNC low, pDBIN high
        m_pstval_n <= '1';
        m_do  <= x"00";
        st    := M_T2;
      when M_T2 =>
        st := M_T3;
      when M_T3 =>
        m_ctl <= "001";            -- idle levels
        m_pstval_n <= '1';
        if hold_d = '0' and not mask_hold then
          st := M_IDLE;
        else
          start_cycle;
        end if;
      when M_IDLE =>
        if hold_d = '0' and not mask_hold then
          m_phlda_r <= '1' after GRANT_NS * 1 ns;
          st := M_HOLD;
        elsif p_ctl_tx_oe_n = '0' then
          -- The client still holds the control lines for IEEE 696 tOV.
          -- Starting pSYNC now would fight that idle drive.
          null;
        else
          start_cycle;
        end if;
      when M_HOLD =>
        if hold_d = '1' then
          m_phlda_r <= '0' after GRANT_NS * 1 ns;
          st := M_IDLE;
        end if;
    end case;
  end process;

  -----------------------------------------------------------------------------
  -- CP-A model and memory
  -----------------------------------------------------------------------------
  mwrt <= transport '1' after 40 ns
            when (lvc(b_ctl(0)) = '0' and lvc(b_as(16)) = '0')
            else '0' after 40 ns;

  mem_q   <= mem(idx(b_as(15 downto 0)));
  rd_oe_n <= '0' when (mem_rd_en and lvc(b_ctl(1)) = '1' and lvc(b_as(18)) = '1')
             else '1';
  u_mem : entity work.tb_tri_buf
    generic map (W => 8, T_PD => 25 ns, T_EN => 25 ns, T_DIS => 15 ns)
    port map (d => mem_q, oe_n => rd_oe_n, q => b_di);

  mem_write : process
    variable ad : std_logic_vector(15 downto 0);
    variable da : std_logic_vector(7 downto 0);
  begin
    wait until falling_edge(mwrt);
    ad := b_as(15 downto 0);
    da := b_do;
    assert not hasx(ad) and not hasx(da)
      report "MWRT ended with undefined address or data" severity failure;
    assert wr_count < exp_wr_n
      report "MWRT pulse without an announced write (glitch on pWR*?)"
      severity failure;
    assert ad = exp_wr_addr and da = exp_wr_data
      report "MWRT ended with wrong address or data (hold time too short?)"
      severity failure;
    mem(idx(ad)) <= da;
    wr_count <= wr_count + 1;
    -- Assumed hold time of the memory after the trailing edge of MWRT.
    wait for 20 ns;
    assert b_as(15 downto 0) = ad and b_do = da
      report "address or data changed within 20 ns after the end of MWRT"
      severity failure;
  end process;

  -- Status word during pSYNC of a DMA cycle: only 82 hex (read) or 00 hex
  -- (write), bit M1 = 0, and it agrees with the status lines sMEMR and sWO*.
  status_chk : process
  begin
    wait until rising_edge(b_ctl(2));
    if dma_ready = '1' and mem_rd_en then
      wait for 100 ns;
      assert b_do(5) = '0'
        report "M1 bit set in a DMA cycle (CP-A STOP would hold the cycle)"
        severity failure;
      assert b_do = x"82" or b_do = x"00"
        report "status word is neither 82 hex nor 00 hex" severity failure;
      assert b_do(7) = b_as(18) and b_do(1) = b_as(19)
        report "status word differs from sMEMR/sWO* lines" severity failure;
      assert b_as(16) = '0' and b_as(17) = '0'
        report "sOUT or sINP set in a memory cycle" severity failure;
    end if;
  end process;

  -----------------------------------------------------------------------------
  -- Checks
  -----------------------------------------------------------------------------
  ctl_drove : process (b_phlda, p_ctl_tx_oe_n)
  begin
    if b_phlda = '1' and p_ctl_tx_oe_n = '0' then
      client_ctl_drove <= true;
    elsif b_phlda = '1' and b_phlda'event then
      client_ctl_drove <= false;
    end if;
  end process;

  contention : process
    variable ctl_overlap : boolean;
    variable t_fall : time := 0 ns;
    variable t_cdsb : time := 0 ns;
  begin
    wait on b_as, b_ctl, b_st, b_pstval_n, b_do, b_di, b_phlda, mwrt, f_as, f_d,
            m_bus_oe_n, m_do_oe_n, p_dma_tx_oe_n, p_ctl_tx_oe_n,
            p_do_tx_oe_n, p_di_tx_oe_n, rd_oe_n, b_cdsb_n,
            client_ctl_drove
      for 10 ns;
    if b_phlda'event and b_phlda = '0' then
      t_fall := now;
    end if;
    if b_cdsb_n'event and b_cdsb_n = '0' then
      t_cdsb := now;
    end if;
    if now > 200 ns then
      assert not hasx(b_as)  report "contention on address/status lines: " & to_string(b_as) & " master_oe_n=" & std_logic'image(m_bus_oe_n) & " dma_tx_oe_n=" & std_logic'image(p_dma_tx_oe_n) & " own=" & to_string(own_code) severity failure;
      assert not hasx(b_ctl) report "contention on pSYNC/pDBIN/pWR*: b_ctl=" & to_string(b_ctl) & " master=" & to_string(m_ctl) & " master_oe_n=" & std_logic'image(m_bus_oe_n) & " ctl_tx_oe_n=" & std_logic'image(p_ctl_tx_oe_n) & " client=" & to_string(p_ctl_o) & " own=" & to_string(own_code) severity failure;
      assert not hasx(b_st) report "contention on sM1/sHLTA/sINTA/sSTACK" severity failure;
      assert b_pstval_n /= 'X' report "contention on pSTVAL*" severity failure;
      assert not hasx(b_do)  report "contention on DO lines"                severity failure;
      assert not hasx(b_di)  report "contention on DI lines"                severity failure;
      assert not hasx(f_as)  report "contention on FPGA address nets"       severity failure;
      assert not hasx(f_d)   report "contention on FPGA data nets"          severity failure;
      assert mwrt /= 'X'     report "undefined MWRT"                        severity failure;
      -- Same-level fights leave the resolved line at 0 or 1. Count the enables.
      assert not (m_bus_oe_n = '0' and p_dma_tx_oe_n = '0')
        report "second strong driver on address/status" severity failure;
      assert not (m_do_oe_n = '0' and p_do_tx_oe_n = '0')
        report "second strong driver on DO" severity failure;
      assert not (rd_oe_n = '0' and p_di_tx_oe_n = '0')
        report "second strong driver on DI" severity failure;
      -- Give-back overlap is legal only when the client actually drove.
      -- The design holds the control lines for 27 clocks (270 ns) after FPGA
      -- pHLDA falls. 340 ns covers that hold plus the translator delay.
      -- The wait above wakes this process when that window ends.
      ctl_overlap := (b_phlda = '1' and p_ctl_tx_oe_n = '0'
                      and (b_cdsb_n /= '0' or (now - t_cdsb) < 80 ns))
                     or (b_phlda = '0' and client_ctl_drove
                         and (now - t_fall) < 340 ns);
      assert ctl_overlap or not (m_bus_oe_n = '0' and p_ctl_tx_oe_n = '0')
        report "second strong driver on pSYNC/pDBIN/pWR*" severity failure;
    end if;
  end process;

  rules : process (p_bus_rx_oe_n, p_dma_tx_oe_n, p_ctl_tx_oe_n, p_do_rx_oe_n,
                   p_do_tx_oe_n, p_di_rx_oe_n, p_di_tx_oe_n, p_a_drive,
                   p_d_drive, p_hold_n, p_dsb_n, p_cdsb_n)
    variable t_bus_rx_off, t_dma_tx_off, t_do_rx_off, t_do_tx_off,
             t_di_rx_off, t_di_tx_off, t_a_drv_off, t_d_drv_off : time := 0 ns;
    variable t_hold_rise, t_cdsb_rise, t_dsb_rise, t_ctl_fall,
             t_asdo_off : time := 0 ns;
    variable hold_rose, cdsb_rose : boolean := false;

    procedure chk (what : string; partner_off : boolean; t_off : time) is
    begin
      assert partner_off and (now - t_off >= 19 ns)
        report "break before make violated: " & what severity failure;
    end procedure;
  begin
    if now > 100 ns then
      -- Remember when a group was last disabled.
      if p_bus_rx_oe_n'event and p_bus_rx_oe_n = '1' then t_bus_rx_off := now; end if;
      if p_dma_tx_oe_n'event and p_dma_tx_oe_n = '1' then t_dma_tx_off := now; t_asdo_off := now; end if;
      if p_do_rx_oe_n'event  and p_do_rx_oe_n  = '1' then t_do_rx_off  := now; end if;
      if p_do_tx_oe_n'event  and p_do_tx_oe_n  = '1' then t_do_tx_off  := now; t_asdo_off := now; end if;
      if p_di_rx_oe_n'event  and p_di_rx_oe_n  = '1' then t_di_rx_off  := now; end if;
      if p_di_tx_oe_n'event  and p_di_tx_oe_n  = '1' then t_di_tx_off  := now; end if;
      if p_a_drive'event     and p_a_drive     = '0' then t_a_drv_off  := now; end if;
      if p_d_drive'event     and p_d_drive     = '0' then t_d_drv_off  := now; end if;

      -- Break before make on every pair that shares a net.
      if p_bus_rx_oe_n'event and p_bus_rx_oe_n = '0' then
        chk("bus_rx after dma_tx", p_dma_tx_oe_n = '1', t_dma_tx_off);
        chk("bus_rx after FPGA drive of F_A", p_a_drive = '0', t_a_drv_off);
      end if;
      if p_dma_tx_oe_n'event and p_dma_tx_oe_n = '0' then
        chk("dma_tx after bus_rx", p_bus_rx_oe_n = '1', t_bus_rx_off);
      end if;
      if p_a_drive'event and p_a_drive = '1' then
        chk("FPGA drive of F_A after bus_rx", p_bus_rx_oe_n = '1', t_bus_rx_off);
      end if;
      if p_do_rx_oe_n'event and p_do_rx_oe_n = '0' then
        chk("do_rx after do_tx", p_do_tx_oe_n = '1', t_do_tx_off);
        chk("do_rx after FPGA drive of F_D", p_d_drive = '0', t_d_drv_off);
      end if;
      if p_do_tx_oe_n'event and p_do_tx_oe_n = '0' then
        chk("do_tx after do_rx", p_do_rx_oe_n = '1', t_do_rx_off);
      end if;
      if p_di_rx_oe_n'event and p_di_rx_oe_n = '0' then
        chk("di_rx after di_tx", p_di_tx_oe_n = '1', t_di_tx_off);
        chk("di_rx after FPGA drive of F_D", p_d_drive = '0', t_d_drv_off);
      end if;
      if p_di_tx_oe_n'event and p_di_tx_oe_n = '0' then
        chk("di_tx after di_rx", p_di_rx_oe_n = '1', t_di_rx_off);
      end if;
      if p_d_drive'event and p_d_drive = '1' then
        chk("FPGA drive of F_D after do_rx", p_do_rx_oe_n = '1', t_do_rx_off);
        chk("FPGA drive of F_D after di_rx", p_di_rx_oe_n = '1', t_di_rx_off);
      end if;

      -- A transmitter is only enabled while the FPGA drives its input.
      if p_dma_tx_oe_n = '0' then
        assert p_a_drive = '1'
          report "A/S transmitter enabled while the FPGA does not drive F_A"
          severity failure;
      end if;
      if p_do_tx_oe_n = '0' or p_di_tx_oe_n = '0' then
        assert p_d_drive = '1'
          report "data transmitter enabled while the FPGA does not drive F_D"
          severity failure;
      end if;

      -- A/S and DO drivers only while the other master is disabled.
      if p_dma_tx_oe_n = '0' or p_do_tx_oe_n = '0' then
        assert p_hold_n = '0' and p_dsb_n = '0' and p_cdsb_n = '0'
          report "A/S or DO driver on without HOLD*, ADSB*/SDSB*/DODSB* and CDSB*"
          severity failure;
      end if;

      -- Control drivers only with HOLD* asserted (they start at the idle
      -- levels; the check for the levels is the MWRT check).
      if p_ctl_tx_oe_n'event and p_ctl_tx_oe_n = '0' then
        assert p_hold_n = '0' report "control drivers on without HOLD*" severity failure;
        t_ctl_fall := now;
      end if;

      -- XS I: CDSB* only after 250 ns of both masters driving control.
      if p_cdsb_n'event and p_cdsb_n = '0' then
        assert now - t_ctl_fall >= 250 ns
          report "CDSB* earlier than 250 ns after the control drivers" severity failure;
      end if;

      -- XS II: drivers off at least 20 ns before HOLD* is released.
      if p_hold_n'event and p_hold_n = '1' then
        t_hold_rise := now;
        hold_rose := true;
        assert p_dma_tx_oe_n = '1' and p_do_tx_oe_n = '1'
          report "HOLD* released while A/S or DO drivers are on" severity failure;
        assert now - t_asdo_off >= 19 ns
          report "HOLD* released less than 20 ns after the A/S, DO drivers went off"
          severity failure;
      end if;
      -- HOLD* and CDSB* are released together.
      if p_cdsb_n'event and p_cdsb_n = '1' then
        t_cdsb_rise := now;
        cdsb_rose := true;
        assert hold_rose and (now - t_hold_rise <= 10 ns)
          report "CDSB* not released together with HOLD*" severity failure;
        hold_rose := false;
      end if;
      -- ADSB*, SDSB*, DODSB* released at most 500 ns after HOLD*.
      if p_dsb_n'event and p_dsb_n = '1' then
        t_dsb_rise := now;
        assert now - t_hold_rise <= 490 ns
          report "ADSB*/SDSB*/DODSB* released later than 490 ns after HOLD*"
          severity failure;
        -- The permanent master releases pHLDA within 450 ns here; the disable
        -- lines must not go up before that (another master might enable its
        -- drivers on the disable lines alone).
        assert b_phlda = '0' or now - t_hold_rise >= 440 ns
          report "ADSB*/SDSB*/DODSB* released before pHLDA went low"
          severity failure;
      end if;
      -- Control drivers stay on 30 ns after ADSB*/SDSB*/DODSB* went up.
      if p_ctl_tx_oe_n'event and p_ctl_tx_oe_n = '1' then
        assert now - t_dsb_rise >= 29 ns
          report "control drivers off less than 30 ns after ADSB*/SDSB*/DODSB* up"
          severity failure;
        assert b_phlda = '0' and b_phlda'last_event >= 29 ns
          report "control drivers off before the master had 30 ns with pHLDA low"
          severity failure;
        assert p_dsb_n = '1' and p_hold_n = '1' and p_cdsb_n = '1'
          report "control drivers off while a disable line or HOLD* is still asserted"
          severity failure;
      end if;
    end if;
  end process;

  -- XS I at the bus: timing relative to pHLDA and PHI.
  xs1_bus : process
    variable t_phlda : time := 0 ns;
    variable t_phi   : time := 0 ns;
  begin
    wait on b_phlda, b_adsb_n, b_sdsb_n, b_dodsb_n, b_cdsb_n, phi;
    if b_phlda'event and b_phlda = '1' then
      t_phlda := now;
    end if;
    if phi'event and phi = '1' then
      t_phi := now;
    end if;
    if (b_adsb_n'event and b_adsb_n = '0')
       or (b_sdsb_n'event and b_sdsb_n = '0')
       or (b_dodsb_n'event and b_dodsb_n = '0') then
      assert now - t_phlda >= 30 ns
        report "ADSB*/SDSB*/DODSB* asserted less than 30 ns after pHLDA"
        severity failure;
    end if;
    if b_cdsb_n'event and b_cdsb_n = '0' then
      assert now - t_phi <= 150 ns
        report "CDSB* more than 0.3 tcy after the PHI edge" severity failure;
    end if;
  end process;

  -- Take-over: the master keeps driving after pHLDA until a disable line
  -- falls. The client must overlap that drive, and must not drive address
  -- until 8 clocks (80 ns) after CDSB* falls.
  gap : process
    variable t_ctl : time;
    variable t_cdsb : time;
  begin
    wait until rising_edge(b_phlda);
    if gap_check_en = '1' then
      assert m_bus_oe_n = '0'
        report "master released the shared enable at pHLDA, before a disable line fell"
        severity failure;
      assert m_as_drv = (m_as_drv'range => '1')
        report "master released an address or status line at pHLDA, before a disable line fell"
        severity failure;
      assert m_st_drv = (m_st_drv'range => '1')
        report "master released sM1, sHLTA, sINTA, or sSTACK at pHLDA, before a disable line fell"
        severity failure;
      assert m_ctl_drv = (m_ctl_drv'range => '1') and m_pstval_drv(0) = '1'
        report "master released pSYNC, pSTVAL*, pDBIN, or pWR* at pHLDA, before a disable line fell"
        severity failure;
      if p_ctl_tx_oe_n /= '0' then
        wait until p_ctl_tx_oe_n = '0' for 2 us;
      end if;
      assert p_ctl_tx_oe_n = '0' report "pSYNC never driven after pHLDA" severity failure;
      assert m_bus_oe_n = '0'
        report "master released the shared enable before the client drove the control lines"
        severity failure;
      assert m_as_drv = (m_as_drv'range => '1')
        report "master released an address or status line before the client drove the control lines"
        severity failure;
      assert m_st_drv = (m_st_drv'range => '1')
        report "master released sM1, sHLTA, sINTA, or sSTACK before the client drove the control lines"
        severity failure;
      assert m_ctl_drv = (m_ctl_drv'range => '1') and m_pstval_drv(0) = '1'
        report "master released pSYNC, pSTVAL*, pDBIN, or pWR* before the client drove the control lines"
        severity failure;
      t_ctl := now;
      if b_cdsb_n /= '0' then
        wait until b_cdsb_n = '0' for 2 us;
      end if;
      -- A withdrawn request can give the bus back before CDSB* falls.
      if b_cdsb_n = '0' then
        t_cdsb := now;
        assert now - t_ctl >= 200 ns
          report "pSYNC take-over overlap " & time'image(now - t_ctl) &
                 " is shorter than IEEE 696 tOV 200 ns"
          severity failure;
        gap_count <= gap_count + 1;
        if p_dma_tx_oe_n = '0' then
          assert false report "client drove address before the 8-clock wait" severity failure;
        end if;
        wait until p_dma_tx_oe_n = '0' for 2 us;
        if p_dma_tx_oe_n = '0' then
          assert now - t_cdsb >= 80 ns
            report "client address enable turned on " & time'image(now - t_cdsb) &
                   " after CDSB*, before the 8-clock wait"
            severity failure;
        end if;
      end if;
    end if;
  end process;

  -- pDBIN pulse width (for the wait state test).
  dbin_width : process
    variable t_rise : time := 0 ns;
  begin
    wait on b_ctl(1);
    if b_ctl(1)'event and b_ctl(1) = '1' then
      t_rise := now;
    elsif b_ctl(1)'event and b_ctl(1) = '0' then
      last_dbin_width <= now - t_rise;
    end if;
  end process;

  -- Slave read: DI valid and released within 70 ns of pDBIN.
  slave_chk : process
  begin
    wait until rising_edge(b_ctl(1));
    if slave_test = '1' then
      wait for 70 ns;
      assert b_di = SLAVE_RDATA
        report "slave read: DI not valid 70 ns after pDBIN" severity failure;
      slave_hits <= slave_hits + 1;
      wait until falling_edge(b_ctl(1));
      wait for 70 ns;
      assert b_di = "HHHHHHHH"
        report "slave read: DI still driven 70 ns after pDBIN fell" severity failure;
    end if;
  end process;

  -- slave_ok (which enables slave reads and writes in the personality) only
  -- while the card neither drives nor takes over the bus.
  slave_ok_chk : process (clk)
  begin
    if rising_edge(clk) and now > 200 ns and slave_ok = '1' then
      assert c_a_drive = '0' and c_dma_tx_oe_n = '1' and c_do_tx_oe_n = '1' and
             c_di_rx_oe_n = '1' and c_dsb_n = '1' and c_cdsb_n = '1' and dma_ready = '0'
        report "slave_ok = '1' while the card drives or takes over the bus (own=" &
               to_string(own_code) & ")" severity failure;
    end if;
  end process;

  -- The slave DI driver must never switch on once pHLDA is high: pDBIN
  -- floats (reads high) for a moment during the take over, and a DMA slave
  -- may answer then.
  di_tx_hlda_chk : process (p_di_tx_oe_n)
  begin
    if now > 200 ns and p_di_tx_oe_n'event and p_di_tx_oe_n = '0' then
      assert lvc(b_phlda) = '0'
        report "slave DI driver switched on while pHLDA is high" severity failure;
    end if;
  end process;

  -- Wait state: XRDY low from 100 ns after pSYNC fell, for 1.3 us.
  rdy_proc : process
  begin
    wait until arm_wait = '1';
    wait until falling_edge(b_ctl(2));
    wait for 100 ns;
    xrdy_low <= '1';
    wait for 1300 ns;
    xrdy_low <= '0';
    wait until arm_wait = '0';
  end process;

  -----------------------------------------------------------------------------
  -- Stimulus
  -----------------------------------------------------------------------------
  stim : process
    variable nwr : natural := 0;
    variable m0  : natural;

    procedure open_bus is
    begin
      dma_req <= '1';
      wait until dma_ready = '1' for 60 us;
      assert dma_ready = '1' report "XS I did not finish" severity failure;
    end procedure;

    procedure after_reset is
    begin
      wait until slave_ok = '1' for 60 us;
      assert slave_ok = '1' report "no slave mode after reset" severity failure;
      wait for 200 ns;
      assert p_hold_n = '1' report "HOLD* stayed asserted after reset" severity failure;
      assert p_dsb_n = '1' and p_cdsb_n = '1'
        report "a disable line stayed asserted after reset" severity failure;
      assert m_bus_oe_n = '0' report "master did not drive the bus again after reset" severity failure;
      assert m_as_drv = (m_as_drv'range => '1')
        report "master did not drive every address and status line again after reset" severity failure;
      assert m_st_drv = (m_st_drv'range => '1')
        report "master did not drive sM1, sHLTA, sINTA, and sSTACK again after reset" severity failure;
      assert m_ctl_drv = (m_ctl_drv'range => '1') and m_pstval_drv(0) = '1'
        report "master did not drive pSYNC, pSTVAL*, pDBIN, and pWR* again after reset" severity failure;
      assert p_dma_tx_oe_n = '1' and p_ctl_tx_oe_n = '1' and p_do_tx_oe_n = '1'
        report "client still drove the bus after reset" severity failure;
    end procedure;

    procedure close_bus is
      variable t0 : time;
    begin
      dma_req <= '0';
      wait until b_phlda = '0' for 60 us;
      t0 := now;
      wait until p_ctl_tx_oe_n = '1' for 2 us;
      assert p_ctl_tx_oe_n = '1' report "client control drivers stayed on after give-back" severity failure;
      assert now - t0 >= 200 ns
        report "give-back hold " & time'image(now - t0) & " is shorter than IEEE 696 tOV 200 ns"
        severity failure;
      assert now - t0 <= 340 ns
        report "give-back hold " & time'image(now - t0) &
               " is longer than the 270 ns design hold plus translator delay"
        severity failure;
      wait until slave_ok = '1' for 60 us;
      assert slave_ok = '1' report "XS II did not finish" severity failure;
    end procedure;

    procedure dma_write (a : std_logic_vector(15 downto 0);
                         d : std_logic_vector(7 downto 0)) is
    begin
      nwr := nwr + 1;
      exp_wr_addr <= a;
      exp_wr_data <= d;
      exp_wr_n    <= nwr;
      cyc_wr <= '1'; cyc_addr <= a; cyc_wdata <= d; cyc_req <= '1';
      wait until cyc_ack = '1' for 40 us;
      assert cyc_ack = '1' report "write cycle did not finish" severity failure;
      cyc_req <= '0';
      wait until cyc_ack = '0' for 1 us;
      assert cyc_ack = '0' report "ack stuck" severity failure;
    end procedure;

    procedure dma_read (a : std_logic_vector(15 downto 0);
                        expect : std_logic_vector(7 downto 0)) is
    begin
      cyc_wr <= '0'; cyc_addr <= a; cyc_req <= '1';
      wait until cyc_ack = '1' for 40 us;
      assert cyc_ack = '1' report "read cycle did not finish" severity failure;
      assert cyc_rdata = expect
        report "read returned wrong data" severity failure;
      cyc_req <= '0';
      wait until cyc_ack = '0' for 1 us;
      assert cyc_ack = '0' report "ack stuck" severity failure;
    end procedure;

    procedure master_runs is
    begin
      m0 := m_cycles;
      wait for 8 us;
      assert m_cycles >= m0 + 3
        report "permanent master did not resume its cycles" severity failure;
    end procedure;
  begin
    rst <= '1';
    wait for 100 ns;
    rst <= '0';
    master_runs;

    -- 1. Normal session: writes, reads, wait state.
    report "session 1: writes and reads";
    open_bus;
    dma_write(x"0123", x"5A");
    dma_write(x"0124", x"A5");
    dma_read (x"0123", x"5A");
    arm_wait <= '1';
    dma_read (x"0124", x"A5");
    assert last_dbin_width >= 1200 ns
      report "wait state did not stretch pDBIN" severity failure;
    arm_wait <= '0';
    dma_read (x"0200", x"00");
    close_bus;
    master_runs;

    -- 2. Request withdrawn at once: HOLD* stays until the grant, the bus is
    -- taken over and given back, and the lines never float.
    report "session 2: request withdrawn";
    dma_req <= '1';
    wait for 300 ns;
    dma_req <= '0';
    wait until slave_ok = '1' for 60 us;
    assert slave_ok = '1' report "withdrawn request did not return to slave mode" severity failure;
    master_runs;

    -- 2b. The master ignores HOLD*: the card gives up after the time limit.
    report "session 2b: master masks HOLD*";
    mask_hold <= true;
    dma_req <= '1';
    wait for 2 us;
    dma_req <= '0';
    wait until slave_ok = '1' for 200 us;
    assert slave_ok = '1' report "no slave mode after the time limit" severity failure;
    assert c_hold_n = '1' report "HOLD* still asserted after the time limit" severity failure;
    mask_hold <= false;
    master_runs;

    -- 3. Slave read.
    report "slave read";
    mem_rd_en <= false;
    slave_rd_req <= '1';
    wait for 300 ns;
    slave_test <= '1';
    wait for 8 us;
    slave_test <= '0';
    slave_rd_req <= '0';
    wait for 300 ns;
    mem_rd_en <= true;
    assert slave_hits >= 3 report "too few slave reads checked" severity failure;
    master_runs;

    -- 3b. Slave read while HOLD* waits for the grant (O_REQ). The permanent
    -- master still runs its cycles, so the card must answer them until
    -- pHLDA; the take over afterwards must run without contention.
    report "slave read while HOLD* is pending";
    mem_rd_en  <= false;
    slave_auto <= '1';
    mask_hold  <= true;
    wait for 300 ns;
    m0 := slave_hits;
    dma_req <= '1';
    wait for 300 ns;
    assert own_code = "0001" report "card not in O_REQ after dma_req" severity failure;
    slave_test <= '1';
    wait for 6 us;
    slave_test <= '0';
    assert own_code = "0001" and slave_ok = '1'
      report "slave_ok not '1' while HOLD* waits for pHLDA" severity failure;
    assert slave_hits >= m0 + 3 report "too few slave reads checked in O_REQ" severity failure;
    mask_hold <= false;
    wait until dma_ready = '1' for 60 us;
    assert dma_ready = '1' report "XS I did not finish after slave reads in O_REQ" severity failure;
    slave_auto <= '0';
    mem_rd_en  <= true;
    dma_read(x"0123", x"5A");
    close_bus;
    master_runs;

    -- 4. Reset in the middle of a cycle.
    report "reset during a DMA cycle";
    open_bus;
    cyc_wr <= '1'; cyc_addr <= x"0300"; cyc_wdata <= x"77"; cyc_req <= '1';
    wait for 800 ns;
    dma_req <= '0';
    cyc_req <= '0';
    rst <= '1';
    wait for 30 ns;
    rst <= '0';
    after_reset;
    master_runs;

    -- 5. The card works again after the reset.
    report "session 3: after reset";
    open_bus;
    dma_write(x"0300", x"11");
    dma_read (x"0300", x"11");
    dma_read (x"0123", x"5A");
    close_bus;
    master_runs;

    -- 6. Reset while pWR* is low. The write must still end with valid address
    -- and data (the CP-A ends MWRT about 40 ns after pWR*).
    report "reset during the write strobe";
    open_bus;
    nwr := nwr + 1;
    exp_wr_addr <= x"0310";
    exp_wr_data <= x"66";
    exp_wr_n    <= nwr;
    cyc_wr <= '1'; cyc_addr <= x"0310"; cyc_wdata <= x"66"; cyc_req <= '1';
    wait for 1300 ns;
    dma_req <= '0';
    cyc_req <= '0';
    rst <= '1';
    wait for 30 ns;
    rst <= '0';
    after_reset;
    wait for 200 ns;
    assert mem(784) = x"66" report "write interrupted by reset lost its data" severity failure;
    master_runs;

    -- 7. Reset at many points of XS I and of the request phase.
    report "reset sweep during take over";
    for k in 0 to 39 loop
      dma_req <= '1';
      wait for 50 ns + k * 70 ns;
      dma_req <= '0';
      rst <= '1';
      wait for 30 ns;
      rst <= '0';
      after_reset;
      wait for 1 us;
    end loop;
    master_runs;

    -- 8. Reset at many points of XS II.
    report "reset sweep during give back";
    for k in 0 to 24 loop
      open_bus;
      dma_req <= '0';
      wait for k * 40 ns;
      rst <= '1';
      wait for 30 ns;
      rst <= '0';
      after_reset;
      wait for 1 us;
    end loop;
    master_runs;

    -- 9. Still working after all resets.
    report "session 4: after all resets";
    open_bus;
    dma_write(x"0320", x"C3");
    dma_read (x"0320", x"C3");
    close_bus;
    master_runs;

    assert wr_count = exp_wr_n
      report "number of memory writes differs from the number announced"
      severity failure;
    assert gap_count >= 2 report "gap was not measured" severity failure;
    report "take-over overlaps measured: " & integer'image(gap_count);
    report "Test passed";
    finish;
    wait;
  end process;
end architecture sim;
