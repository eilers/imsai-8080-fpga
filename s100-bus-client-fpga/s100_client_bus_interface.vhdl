-------------------------------------------------------------------------------
-- Bus interface of the revision 2 S-100 client card: pin-level wrapper around
-- the bus controller and the DMA cycle generator.
--
-- Terms used in this file:
--   DMA   = direct memory access: the card, not the CPU, drives the bus
--   DO, DI = data out (written by the bus master), data in (read by it)
--   A/S   = address lines A0..A15 and the status lines
--   pHLDA = hold acknowledge of the permanent bus master
--   PHI   = system clock of the S-100 bus (2 MHz)
--   RDY, XRDY = ready lines of the bus, low = please wait. The CP-A (IMSAI
--           front panel) uses XRDY for its STOP switch.
--
-- Pins are split into input (*_i), output (*_o) and output enable (*_oe).
-- A top level turns these into bidirectional pins (IOBUF) and into
-- open-collector outputs ('0' or 'Z') for hold_n, dsb_n and cdsb_n.
--
-- Bit order of f_as: 19 sWO*, 18 sMEMR, 17 sINP, 16 sOUT, 15..0 A15..A0.
-- Bit order of f_ctl: 2 pSYNC, 1 pDBIN, 0 pWR*.
--
-- Hardware conventions this block relies on (see port-plan.md, section 8.4):
--   * pHLDA, PHI, RDY and XRDY come through receivers that are always enabled.
--   * The four status lines sM1, sHLTA, sINTA and sSTACK are driven low by the
--     A/S transmitters (their inputs are tied to ground) whenever ls_dma_tx_oe_n
--     is low. Floating they would read high ("true") and an interrupt
--     controller would answer a DMA read.
--   * The card never drives pSTVAL*/Phi1 (pin 25), pHLDA or MWRT.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity s100_client_bus_interface is
  port (
    clk            : in  std_logic;
    rst            : in  std_logic;

    -- Pins, input side.
    f_phlda        : in  std_logic;
    f_phi          : in  std_logic;
    f_rdy          : in  std_logic;
    f_xrdy         : in  std_logic;
    f_ctl_i        : in  std_logic_vector(2 downto 0);   -- only pDBIN (bit 1) is used here
    f_d_i          : in  std_logic_vector(7 downto 0);

    -- Pins, output side.
    f_as_o         : out std_logic_vector(19 downto 0);
    f_as_oe        : out std_logic;
    f_d_o          : out std_logic_vector(7 downto 0);
    f_d_oe         : out std_logic;
    f_ctl_o        : out std_logic_vector(2 downto 0);
    ls_bus_rx_oe_n : out std_logic;
    ls_dma_tx_oe_n : out std_logic;
    ls_ctl_tx_oe_n : out std_logic;
    ls_do_rx_oe_n  : out std_logic;
    ls_do_tx_oe_n  : out std_logic;
    ls_di_rx_oe_n  : out std_logic;
    ls_di_tx_oe_n  : out std_logic;
    hold_n         : out std_logic;
    dsb_n          : out std_logic;
    cdsb_n         : out std_logic;

    -- Personality side.
    slave_rd_req   : in  std_logic;                      -- arm a slave read
    slave_rdata    : in  std_logic_vector(7 downto 0);   -- byte for DI0..7
    slave_ok       : out std_logic;                      -- slave mode, until pHLDA (also in O_REQ)
    dma_req        : in  std_logic;                      -- own the bus
    dma_ready      : out std_logic;                      -- bus owned
    cyc_req        : in  std_logic;
    cyc_wr         : in  std_logic;
    cyc_addr       : in  std_logic_vector(15 downto 0);
    cyc_wdata      : in  std_logic_vector(7 downto 0);
    cyc_ack        : out std_logic;
    cyc_rdata      : out std_logic_vector(7 downto 0);

    -- Debugging.
    own_code       : out std_logic_vector(3 downto 0);
    prof_code      : out std_logic_vector(2 downto 0)
  );
end entity s100_client_bus_interface;

architecture rtl of s100_client_bus_interface is
  signal phlda_q    : std_logic_vector(1 downto 0) := "00";
  signal phi_q      : std_logic_vector(2 downto 0) := "000";
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of phlda_q : signal is "TRUE";
  attribute ASYNC_REG of phi_q   : signal is "TRUE";
  attribute DONT_TOUCH : string;
  attribute DONT_TOUCH of phlda_q : signal is "TRUE";
  signal phlda_s    : std_logic;
  signal phi_rise   : std_logic;
  signal ready_in   : std_logic;
  signal dma_di_req : std_logic;
  signal dma_busy   : std_logic;
  signal dma_ready_i, dma_prof_ok : std_logic;
  signal a_o        : std_logic_vector(15 downto 0);
  signal d_o        : std_logic_vector(7 downto 0);
  signal s_out_o, s_inp_o, s_memr_o, s_wo_n_o : std_logic;
  signal psync_o, pdbin_o, pwr_n_o : std_logic;
begin
  -- Synchronizers for the signals that arrive asynchronously to clk.
  process (clk)
  begin
    if rising_edge(clk) then
      phlda_q <= phlda_q(0) & f_phlda;
      phi_q   <= phi_q(1 downto 0) & f_phi;
    end if;
  end process;
  phlda_s  <= phlda_q(1);
  phi_rise <= phi_q(1) and not phi_q(2);

  -- RDY and XRDY are both high when the bus is ready (the cycle generator
  -- synchronizes this level).
  ready_in <= f_rdy and f_xrdy;

  u_ctrl : entity work.s100_client_bus_control
    port map (
      clk => clk, rst => rst,
      slave_rd_req => slave_rd_req, dma_req => dma_req,
      dma_di_req => dma_di_req, dma_busy => dma_busy,
      phlda_raw => f_phlda, phlda => phlda_s, phi_rise => phi_rise,
      pdbin_raw => f_ctl_i(1),
      ls_bus_rx_oe_n => ls_bus_rx_oe_n, ls_dma_tx_oe_n => ls_dma_tx_oe_n,
      ls_ctl_tx_oe_n => ls_ctl_tx_oe_n, ls_do_rx_oe_n => ls_do_rx_oe_n,
      ls_do_tx_oe_n => ls_do_tx_oe_n, ls_di_rx_oe_n => ls_di_rx_oe_n,
      ls_di_tx_oe_n => ls_di_tx_oe_n,
      f_a_drive => f_as_oe, f_d_drive => f_d_oe,
      hold_n => hold_n, dsb_n => dsb_n, cdsb_n => cdsb_n,
      dma_ready => dma_ready_i, dma_prof_ok => dma_prof_ok, slave_ok => slave_ok,
      own_code => own_code, prof_code => prof_code);

  u_cyc : entity work.s100_client_dma_cycle
    port map (
      clk => clk, rst => rst,
      cyc_req => cyc_req, cyc_wr => cyc_wr, cyc_addr => cyc_addr,
      cyc_wdata => cyc_wdata, cyc_ack => cyc_ack, cyc_rdata => cyc_rdata,
      dma_ready => dma_ready_i, dma_prof_ok => dma_prof_ok,
      dma_di_req => dma_di_req, dma_busy => dma_busy,
      ready_in => ready_in, f_d_in => f_d_i,
      a_o => a_o, d_o => d_o,
      s_out_o => s_out_o, s_inp_o => s_inp_o, s_memr_o => s_memr_o,
      s_wo_n_o => s_wo_n_o,
      psync_o => psync_o, pdbin_o => pdbin_o, pwr_n_o => pwr_n_o);

  dma_ready <= dma_ready_i;

  f_as_o  <= s_wo_n_o & s_memr_o & s_inp_o & s_out_o & a_o;
  f_ctl_o <= psync_o & pdbin_o & pwr_n_o;
  f_d_o   <= slave_rdata when slave_rd_req = '1' else d_o;

  -- The personality (address decode, ports) reads the address, status and
  -- strobe pins itself. Here only pDBIN (f_ctl_i(1)) is used, for the direct
  -- DI enable.
end architecture rtl;
