-------------------------------------------------------------------------------
-- DMA bus cycle generator for the revision 2 S-100 client card.
--
-- Terms used in this file:
--   DMA   = direct memory access: the card, not the CPU, drives the bus
--   DO    = data out, the byte written to memory (DO0..DO7)
--   DI    = data in, the byte read from memory (DI0..DI7)
--   T1, T2, T3, TW = clock periods of a bus cycle (one tick = 500 ns at 2 MHz);
--           TW is a wait tick inserted while a card is not ready
--   RDY, XRDY = ready lines; a low level holds the cycle in wait ticks.
--           The CP-A (IMSAI front panel) uses XRDY for its STOP switch.
--   pSYNC = marks the start of a cycle (high during T1)
--   pDBIN = read strobe, pWR* = write strobe (active low)
--   MWRT  = memory write pulse; the CP-A forms it from pWR* and sOUT, so this
--           block never drives it
--   CP-A  = IMSAI front panel, revision 4
--
-- Cycle shape (the same as the permanent bus master of this project):
--   setup   address and status stable, DO carries the status word, 100 ns
--   T1      pSYNC high, status word on DO0..DO7
--   T2      pSYNC low. Two clocks later: write data on DO, or DO off and DI
--           received. Then pDBIN high on a read. The status word stays on DO
--           until pSYNC has fallen.
--           At the end of T2 RDY and XRDY are sampled. Low means wait ticks.
--   T3      Write: pWR* low, rises 30 ns before the end. Read: pDBIN high,
--           DI is sampled 10 ns before the end, pDBIN falls at the end.
--   hold    address, status and data stay valid for 100 ns after the strobe.
--           The CP-A needs this: its MWRT ends about 40 ns after pWR* rises.
--
-- Status word on DO during T1 (8080 convention, as for the permanent master):
--   memory read  = 82 hex (MEMR, WO*)    memory write = 00 hex.
--   Bit DO5 (M1) is 0 in every DMA cycle, otherwise the STOP switch of the
--   CP-A would hold the cycle.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity s100_client_dma_cycle is
  generic (
    TICK_CLKS  : positive := 50;  -- one tick in periods of clk (500 ns)
    SETUP_CLKS : positive := 10;  -- address stable before pSYNC (100 ns)
    HOLD_CLKS  : positive := 10;  -- valid time after the strobe (100 ns)
    WR_END     : positive := 3    -- pWR* rises this many clk before T3 ends
  );
  port (
    clk         : in  std_logic;
    rst         : in  std_logic;

    -- Request from the personality (four-phase handshake).
    cyc_req     : in  std_logic;
    cyc_wr      : in  std_logic;                      -- '1' = write
    cyc_addr    : in  std_logic_vector(15 downto 0);
    cyc_wdata   : in  std_logic_vector(7 downto 0);
    cyc_ack     : out std_logic;                      -- high until cyc_req falls
    cyc_rdata   : out std_logic_vector(7 downto 0);

    -- From and to the bus controller.
    dma_ready   : in  std_logic;
    dma_prof_ok : in  std_logic;
    dma_di_req  : out std_logic;
    dma_busy    : out std_logic;

    -- Bus inputs.
    ready_in    : in  std_logic;                      -- RDY and XRDY both high
    f_d_in      : in  std_logic_vector(7 downto 0);   -- DI0..7 from the FPGA pins

    -- Values for the bus drivers (always driven; the translator enables of
    -- the controller decide when they reach the bus).
    a_o         : out std_logic_vector(15 downto 0);
    d_o         : out std_logic_vector(7 downto 0);
    s_out_o     : out std_logic;
    s_inp_o     : out std_logic;
    s_memr_o    : out std_logic;
    s_wo_n_o    : out std_logic;
    psync_o     : out std_logic;
    pdbin_o     : out std_logic;
    pwr_n_o     : out std_logic
  );
end entity s100_client_dma_cycle;

architecture rtl of s100_client_dma_cycle is
  type state_t is (C_IDLE, C_SETUP, C_T1, C_T2, C_TW, C_T3, C_HOLD, C_DI_OFF,
                   C_DONE);
  signal state   : state_t := C_IDLE;
  signal cnt     : natural range 0 to 1023 := 0;
  signal wr_r    : std_logic := '0';
  signal wdata_r : std_logic_vector(7 downto 0) := (others => '0');
  signal ready_s : std_logic_vector(1 downto 0) := (others => '1');
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of ready_s : signal is "TRUE";
  -- DI is asynchronous to clk. Two flops, second stage ungated, then the
  -- cycle samples the synchronized byte. ASYNC_REG marks the chain.
  -- DONT_TOUCH is omitted: with DMA_CTRL_EN false the read sample is unused,
  -- and keeping those flops left rdata_s with no routable load.
  signal rdata_meta : std_logic_vector(7 downto 0) := (others => '0');
  signal rdata_s    : std_logic_vector(7 downto 0) := (others => '0');
  attribute ASYNC_REG of rdata_meta : signal is "TRUE";
  attribute ASYNC_REG of rdata_s    : signal is "TRUE";
  signal di_req  : std_logic := '0';
  signal psync   : std_logic := '0';
  -- Status stays on DO for two clocks after pSYNC falls (20 ns at 100 MHz).
  signal t1_hold : integer range 0 to 2 := 0;
  signal pdbin   : std_logic := '0';
  -- Pad copy of pdbin. pdbin also feeds the cycle state machine, so that
  -- register stays in the fabric and cannot be packed into the IOB. The pad
  -- register drives only pdbin_o and is packed into the IOB so the clock-pin
  -- to pad delay can meet the 9 ns strobe budget. Both registers change on
  -- the same clock edge.
  -- pdbin_n is the next value of both registers. It reads the fabric copy
  -- pdbin, never pdbin_pad, so the pad flop Q does not return into the fabric.
  -- Both flops load pdbin_n, so the pad cannot drift from the state machine.
  -- equivalent_register_removal keeps synthesis from merging the two flops.
  signal pdbin_n   : std_logic;
  signal pdbin_pad : std_logic := '0';
  attribute equivalent_register_removal : string;
  attribute equivalent_register_removal of pdbin_pad : signal is "no";
  attribute equivalent_register_removal of pdbin : signal is "no";
  attribute keep : string;
  attribute keep of pdbin_pad : signal is "true";
  signal pwr_n   : std_logic := '1';
  signal d_r     : std_logic_vector(7 downto 0) := (others => '0');
  signal a_r     : std_logic_vector(15 downto 0) := (others => '0');
  signal rdata_r : std_logic_vector(7 downto 0) := (others => '0');

  constant STATUS_READ  : std_logic_vector(7 downto 0) := x"82";
  constant STATUS_WRITE : std_logic_vector(7 downto 0) := x"00";
begin
  process (clk)
  begin
    if rising_edge(clk) then
      ready_s <= ready_s(0) & ready_in;
      -- First stage only while DI is received. The second stage is a plain
      -- register, so report_cdc sees a two-flop chain.
      rdata_s <= rdata_meta;
      if di_req = '1' then
        rdata_meta <= f_d_in;
      end if;
      pdbin   <= pdbin_n;

      if rst = '1' then
        state  <= C_IDLE;
        cnt    <= 0;
        psync  <= '0';
        pwr_n  <= '1';
        di_req <= '0';
        t1_hold <= 0;
      else
        if t1_hold = 1 then
          t1_hold <= 0;
          if wr_r = '1' then
            d_r <= wdata_r;
          else
            di_req <= '1';
          end if;
        elsif t1_hold > 1 then
          t1_hold <= t1_hold - 1;
        end if;

        case state is
          when C_IDLE =>
            cnt <= 0;
            if cyc_req = '1' and dma_ready = '1' and dma_prof_ok = '1' then
              wr_r    <= cyc_wr;
              wdata_r <= cyc_wdata;
              a_r     <= cyc_addr;
              if cyc_wr = '1' then
                d_r <= STATUS_WRITE;
              else
                d_r <= STATUS_READ;
              end if;
              state <= C_SETUP;
            end if;

          when C_SETUP =>
            cnt <= cnt + 1;
            if cnt = SETUP_CLKS - 1 then
              psync <= '1';
              cnt   <= 0;
              state <= C_T1;
            end if;

          when C_T1 =>
            cnt <= cnt + 1;
            if cnt = TICK_CLKS - 1 then
              psync <= '0';
              cnt   <= 0;
              t1_hold <= 2;
              state <= C_T2;
            end if;

          when C_T2 =>
            cnt <= cnt + 1;
            if cnt = TICK_CLKS - 1 then
              cnt <= 0;
              if ready_s(1) = '1' and (wr_r = '1' or pdbin = '1') then
                if wr_r = '1' then
                  pwr_n <= '0';
                end if;
                state <= C_T3;
              else
                state <= C_TW;
              end if;
            end if;

          when C_TW =>
            cnt <= cnt + 1;
            if cnt = TICK_CLKS - 1 then
              cnt <= 0;
              if ready_s(1) = '1' and (wr_r = '1' or pdbin = '1') then
                if wr_r = '1' then
                  pwr_n <= '0';
                end if;
                state <= C_T3;
              end if;
            end if;

          when C_T3 =>
            cnt <= cnt + 1;
            if wr_r = '1' and cnt = TICK_CLKS - 1 - WR_END then
              pwr_n <= '1';
            end if;
            if wr_r = '0' and cnt = TICK_CLKS - 2 then
              rdata_r <= rdata_s;
            end if;
            if cnt = TICK_CLKS - 1 then
              cnt   <= 0;
              state <= C_HOLD;
            end if;

          when C_HOLD =>
            cnt <= cnt + 1;
            if cnt = HOLD_CLKS - 1 then
              cnt    <= 0;
              di_req <= '0';
              d_r    <= STATUS_WRITE;
              state  <= C_DI_OFF;
            end if;

          when C_DI_OFF =>
            -- Wait until DO is driven again (after a read) before the
            -- handshake ends, so the next cycle starts from a known profile.
            if dma_prof_ok = '1' and di_req = '0' then
              state <= C_DONE;
            end if;

          when C_DONE =>
            if cyc_req = '0' then
              state <= C_IDLE;
            end if;
        end case;
      end if;
    end if;
  end process;

  -- Next pDBIN. Hold uses the fabric register, so pdbin_pad can sit in the IOB.
  pdbin_n <= '0' when rst = '1' else
             '0' when state = C_T3 and cnt = TICK_CLKS - 1 else
             '1' when (state = C_T2 or state = C_TW) and wr_r = '0'
                      and dma_prof_ok = '1' and di_req = '1' else
             pdbin;

  pad_reg : process (clk)
  begin
    if rising_edge(clk) then
      pdbin_pad <= pdbin_n;
    end if;
  end process;

  cyc_ack    <= '1' when state = C_DONE else '0';
  cyc_rdata  <= rdata_r;
  dma_di_req <= di_req;
  dma_busy   <= '0' when state = C_IDLE else '1';

  a_o      <= a_r;
  d_o      <= d_r;
  s_out_o  <= '0';
  s_inp_o  <= '0';
  s_memr_o <= not wr_r;
  s_wo_n_o <= not wr_r;
  psync_o  <= psync;
  pdbin_o  <= pdbin_pad;
  pwr_n_o  <= pwr_n;
end architecture rtl;
