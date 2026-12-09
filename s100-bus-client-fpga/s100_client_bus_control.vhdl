-------------------------------------------------------------------------------
-- Bus direction controller for the revision 2 S-100 client card.
--
-- The card has six level-translator enables, one for each group of signals:
--   * address and status, received by 74LVC245A      (bus_rx_oe_n)
--   * address and status, driven by 74ACT245         (dma_tx_oe_n)
--   * DO0..7, received by 74LVC245A                  (do_rx_oe_n)
--   * DO0..7, driven by 74ACT245                     (do_tx_oe_n)
--   * DI0..7, received by 74LVC245A                  (di_rx_oe_n)
--   * DI0..7, driven by 74ACT245                     (di_tx_oe_n)
--
-- Enables are active low: '0' = enabled, '1' = disabled.
--
-- Terms used in this file:
--   DMA  = direct memory access: the card, not the CPU, drives the bus
--   DO   = data out, the byte the CPU writes (DO0..DO7)
--   DI   = data in, the byte the CPU reads (DI0..DI7)
--   RX   = receive, signal flows from the bus into the FPGA
--   TX   = transmit, signal flows from the FPGA onto the bus
--   OE   = output enable of the level translator
--   LVC  = 74LVC245A translator (3.3 V side, receive)
--   ACT  = 74ACT245 translator (5 V side, transmit)
--   HOLD = bus request line to the CPU (HOLD*, '*' = active low)
--   pHLDA = hold acknowledge from the CPU (CPU has released the bus)
--   DSB  = disable bus line, tells the CPU to release its drivers
--         (ADSB*, SDSB*, CDSB*, DODSB* are the S-100 names)
--
-- This entity decides which enables are active and when the FPGA drives the
-- shared nets F_A and F_D.  Rules, each checked in
-- tb_s100_client_bus_control:
--   * A receive enable and the transmit enable of the same group are never
--     active together.
--   * The FPGA drives F_A only while the address receiver is disabled.
--   * The FPGA drives F_D only while both data receivers are disabled.
--   * Every change of the enable profile passes through two clock periods
--     (S_BREAK, S_BREAK2) in which all groups are disabled (break before
--     make). One clock (10 ns at 100 MHz) is too short: the 74LVC245A needs up
--     to 7.5 ns to disable (85 C, 3.3 V), and the FPGA output enable path adds
--     2 to 4 ns of skew, which leaves about 0.5 ns margin before F_D is driven.
--     Two clocks give about 10 ns margin.
--   * HOLD* and DSB* are asserted only during DMA master operation.
--
-- Reset enters S_BREAK first, so a reset in the middle of a DMA cycle also
-- disables the drivers before the card listens again.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity s100_client_bus_control is
  port (
    clk            : in  std_logic;
    rst            : in  std_logic;  -- synchronous, active high

    -- Requests from the personality logic.
    slave_rd_req   : in  std_logic;  -- drive DI0..7 for a selected slave read
    dma_req        : in  std_logic;  -- take the bus as DMA master (level)
    dma_wr_req     : in  std_logic;  -- DMA write cycle, drive DO0..7 (level)
    dma_rd_req     : in  std_logic;  -- DMA read cycle, receive DI0..7 (level)

    -- Synchronized bus signal from the CPU.
    phlda          : in  std_logic;  -- pHLDA, hold acknowledge

    -- Level-translator enables, active low.
    ls_bus_rx_oe_n : out std_logic;
    ls_dma_tx_oe_n : out std_logic;
    ls_do_rx_oe_n  : out std_logic;
    ls_do_tx_oe_n  : out std_logic;
    ls_di_rx_oe_n  : out std_logic;
    ls_di_tx_oe_n  : out std_logic;

    -- FPGA drivers on the shared nets.
    f_a_drive      : out std_logic;  -- '1' = FPGA drives F_A0..F_A15
    f_d_drive      : out std_logic;  -- '1' = FPGA drives F_D0..F_D7

    -- Open-collector bus lines, '0' = assert (pull-up on the card).
    hold_n         : out std_logic;  -- HOLD*
    dma_dsb_n      : out std_logic;  -- ADSB*, SDSB*, CDSB*, DODSB* (shared)

    -- Current state, for test and debugging.
    state_code     : out std_logic_vector(2 downto 0)
  );
end entity s100_client_bus_control;

architecture rtl of s100_client_bus_control is
  type state_t is (S_IDLE, S_RD, S_HOLD, S_BREAK, S_BREAK2,
                   S_DMA_IDLE, S_DMA_WR, S_DMA_RD);

  -- One-hot encoding: while the state changes, at most two state bits move,
  -- and the all-off break states always sit between two active profiles.
  -- A binary encoding could decode a third, unintended state for a moment.
  signal state       : state_t := S_IDLE;
  signal after_break : state_t := S_IDLE;

  attribute fsm_encoding : string;
  attribute fsm_encoding of state : signal is "one_hot";

  function is_dma (s : state_t) return boolean is
  begin
    return s = S_DMA_IDLE or s = S_DMA_WR or s = S_DMA_RD;
  end function;
begin
  -----------------------------------------------------------------------------
  -- State register
  -----------------------------------------------------------------------------
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        state       <= S_BREAK;
        after_break <= S_IDLE;
      else
        case state is
          when S_IDLE =>
            if dma_req = '1' then
              state <= S_HOLD;
            elsif slave_rd_req = '1' then
              state       <= S_BREAK;
              after_break <= S_RD;
            end if;

          when S_RD =>
            if slave_rd_req = '0' then
              state       <= S_BREAK;
              after_break <= S_IDLE;
            end if;

          when S_HOLD =>
            if dma_req = '0' then
              state       <= S_BREAK;
              after_break <= S_IDLE;
            elsif phlda = '1' then
              state       <= S_BREAK;
              after_break <= S_DMA_IDLE;
            end if;

          when S_DMA_IDLE =>
            if dma_req = '0' then
              state       <= S_BREAK;
              after_break <= S_IDLE;
            elsif dma_wr_req = '1' then
              state       <= S_BREAK;
              after_break <= S_DMA_WR;
            elsif dma_rd_req = '1' then
              state       <= S_BREAK;
              after_break <= S_DMA_RD;
            end if;

          when S_DMA_WR =>
            if dma_req = '0' then
              state       <= S_BREAK;
              after_break <= S_IDLE;
            elsif dma_wr_req = '0' then
              state       <= S_BREAK;
              after_break <= S_DMA_IDLE;
            end if;

          when S_DMA_RD =>
            if dma_req = '0' then
              state       <= S_BREAK;
              after_break <= S_IDLE;
            elsif dma_rd_req = '0' then
              state       <= S_BREAK;
              after_break <= S_DMA_IDLE;
            end if;

          when S_BREAK =>
            state <= S_BREAK2;

          when S_BREAK2 =>
            state <= after_break;
        end case;
      end if;
    end if;
  end process;

  -----------------------------------------------------------------------------
  -- Output decoding (each output depends only on the state register)
  -----------------------------------------------------------------------------
  process (state, after_break)
    variable v_bus_rx_oe_n : std_logic;
    variable v_dma_tx_oe_n : std_logic;
    variable v_do_rx_oe_n  : std_logic;
    variable v_do_tx_oe_n  : std_logic;
    variable v_di_rx_oe_n  : std_logic;
    variable v_di_tx_oe_n  : std_logic;
    variable v_a_drive     : std_logic;
    variable v_d_drive     : std_logic;
    variable v_hold_n      : std_logic;
    variable v_dsb_n       : std_logic;
    variable v_code        : std_logic_vector(2 downto 0);
  begin
    -- Defaults: every group disabled, nothing driven, bus lines released.
    v_bus_rx_oe_n := '1';
    v_dma_tx_oe_n := '1';
    v_do_rx_oe_n  := '1';
    v_do_tx_oe_n  := '1';
    v_di_rx_oe_n  := '1';
    v_di_tx_oe_n  := '1';
    v_a_drive     := '0';
    v_d_drive     := '0';
    v_hold_n      := '1';
    v_dsb_n       := '1';

    case state is
      when S_IDLE =>
        -- Slave listens: address and DO are received.
        v_bus_rx_oe_n := '0';
        v_do_rx_oe_n  := '0';
        v_code        := "000";

      when S_RD =>
        -- Slave read: address is received, FPGA drives DI0..7.
        v_bus_rx_oe_n := '0';
        v_di_tx_oe_n  := '0';
        v_d_drive     := '1';
        v_code        := "001";

      when S_HOLD =>
        -- Waiting for pHLDA. Still listening as a slave.
        v_bus_rx_oe_n := '0';
        v_do_rx_oe_n  := '0';
        v_hold_n      := '0';
        v_code        := "010";

      when S_BREAK | S_BREAK2 =>
        -- Everything disabled for two clocks. HOLD* and DSB* follow the next
        -- state, so they are asserted before the DMA drivers turn on.
        if is_dma(after_break) then
          v_hold_n := '0';
          v_dsb_n  := '0';
        end if;
        if state = S_BREAK then
          v_code := "011";
        else
          v_code := "111";
        end if;

      when S_DMA_IDLE =>
        -- Card owns the bus, but no transfer is running.
        v_hold_n := '0';
        v_dsb_n  := '0';
        v_code   := "100";

      when S_DMA_WR =>
        -- DMA write: address and DO0..7 are driven by the FPGA.
        v_dma_tx_oe_n := '0';
        v_do_tx_oe_n  := '0';
        v_a_drive     := '1';
        v_d_drive     := '1';
        v_hold_n      := '0';
        v_dsb_n       := '0';
        v_code        := "101";

      when S_DMA_RD =>
        -- DMA read: address is driven, DI0..7 are received into the FPGA.
        v_dma_tx_oe_n := '0';
        v_di_rx_oe_n  := '0';
        v_a_drive     := '1';
        v_hold_n      := '0';
        v_dsb_n       := '0';
        v_code        := "110";
    end case;

    ls_bus_rx_oe_n <= v_bus_rx_oe_n;
    ls_dma_tx_oe_n <= v_dma_tx_oe_n;
    ls_do_rx_oe_n  <= v_do_rx_oe_n;
    ls_do_tx_oe_n  <= v_do_tx_oe_n;
    ls_di_rx_oe_n  <= v_di_rx_oe_n;
    ls_di_tx_oe_n  <= v_di_tx_oe_n;
    f_a_drive      <= v_a_drive;
    f_d_drive      <= v_d_drive;
    hold_n         <= v_hold_n;
    dma_dsb_n      <= v_dsb_n;
    state_code     <= v_code;
  end process;
end architecture rtl;
