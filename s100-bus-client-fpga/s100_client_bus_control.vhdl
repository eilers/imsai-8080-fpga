-------------------------------------------------------------------------------
-- Bus ownership and direction controller for the revision 2 S-100 client card.
--
-- Terms used in this file:
--   DMA   = direct memory access: the card, not the CPU, drives the bus
--   DO    = data out, the byte the CPU writes (DO0..DO7)
--   DI    = data in, the byte the CPU reads (DI0..DI7)
--   A/S   = address lines A0..A15 and the status lines (sOUT, sINP, sMEMR, sWO*)
--   RX    = receive, signal flows from the bus into the FPGA
--   TX    = transmit, signal flows from the FPGA onto the bus
--   OE    = output enable of a level translator ('0' = enabled)
--   LVC   = 74LVC245A translator (3.3 V side, receive)
--   ACT   = 74ACT245 translator (5 V side, transmit)
--   HOLD* = bus request line to the permanent master ('*' = active low)
--   pHLDA = hold acknowledge from the permanent master
--   ADSB*, SDSB*, DODSB* = disable address, status, data out drivers of the
--           other master (one shared output of this card: dsb_n)
--   CDSB* = disable the control output drivers (pSYNC, pDBIN, pWR*) of the
--           other master (own output: cdsb_n)
--   XS I, XS II = the two bus transfer states of IEEE 696 (take over, give back)
--   PHI   = system clock of the S-100 bus (2 MHz), seen here as the pulse phi_rise
--   CP-A  = IMSAI front panel, revision 4
--
-- What this entity does
--   * Slave mode: A/S and DO are received, DI is driven for a selected read.
--     The DI enable follows pDBIN directly (no state machine in the path),
--     because the path through the state machine takes about 75 ns and the
--     limit is 70 ns.
--   * DMA master mode: take over the bus (XS I), own it, give it back (XS II).
--     The order follows IEEE 696-1983 and is documented in
--     s100-bus-client/docs/port-plan.md, section 8.4.
--
-- XS I (take over), times counted from the synchronized pHLDA:
--   1. HOLD* low.
--   2. The control lines (pSYNC, pDBIN, pWR*) are enabled directly from the raw
--      pHLDA pin, with idle levels already applied by the cycle generator. The
--      IMSAI bus master keeps driving them until ADSB*, SDSB*, or CDSB* falls.
--   3. ADSB*, SDSB*, and DODSB* stay high through the overlap.
--   4. After 250 ns in total (both masters drive the control lines): wait for
--      the next PHI edge, then ADSB*, SDSB*, DODSB*, and CDSB* fall together.
--   5. Wait 8 clocks, then A/S and DO drivers on.
-- XS II (give back):
--   0. After the last strobe the drivers stay on for 100 ns (hold time; the
--      CP-A ends MWRT about 40 ns after pWR*). A reset behaves the same.
--   1. A/S and DO drivers off, 30 ns pause.
--   2. HOLD* and CDSB* released together.
--   3. Wait for pHLDA low (at most 450 ns), then ADSB*, SDSB*, DODSB* released.
--   4. Control lines stay driven until pHLDA is low and 270 ns have passed.
--      IEEE 696 Table 9 tOV is a minimum overlap of 200 ns at 2 MHz. The
--      extra clocks cover pad and synchronizer delay. The IMSAI master starts
--      the next cycle on the following PHI edge, 500 ns after pHLDA falls, so
--      the hold ends before that cycle.
-- The CP-A forms MWRT from pWR* and sOUT. A glitch on pWR* would write memory,
-- so the control drivers always start at the idle levels.
--
-- Profile changes of the A/S, DO and DI groups pass through two clock periods
-- in which all groups are disabled (break before make). The 74LVC245A needs up
-- to 7.5 ns to disable, the 74ACT245 up to 11 ns, the FPGA adds 2 to 4 ns of
-- skew. One clock (10 ns) would leave about 0.5 ns margin, two clocks 10 ns.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity s100_client_bus_control is
  generic (
    -- All times in periods of clk (10 ns at 100 MHz).
    C_HLDA_WAIT   : positive := 4;      -- pHLDA to ADSB*/SDSB*/DODSB* (40 ns)
    C_OVERLAP     : positive := 25;     -- both masters drive control (250 ns)
    C_PHI_TIMEOUT : positive := 2000;   -- give up waiting for PHI (20 us)
    C_STROBE_HOLD : positive := 10;     -- drivers stay on after a strobe (100 ns)
    C_OFF_WAIT    : positive := 3;      -- drivers off before HOLD* up (30 ns)
    C_DSB_REL_MAX : positive := 45;     -- HOLD* up to DSB up, at most (450 ns)
    C_CTL_HOLD    : positive := 27;     -- pHLDA low to control off (270 ns; bus overlap stays >= 200 ns)
    C_TIMEOUT     : positive := 10000   -- limit for waiting on pHLDA (100 us)
  );
  port (
    clk            : in  std_logic;
    rst            : in  std_logic;  -- synchronous, active high

    -- Requests.
    slave_rd_req   : in  std_logic;  -- arm DI drive for a selected slave read
    dma_req        : in  std_logic;  -- own the bus as DMA master (level)
    dma_di_req     : in  std_logic;  -- DMA read phase: receive DI0..7 (level)
    dma_busy       : in  std_logic;  -- cycle generator is inside a cycle

    -- Bus inputs.
    phlda_raw      : in  std_logic;  -- pHLDA pin, not synchronized
    phlda          : in  std_logic;  -- pHLDA, synchronized
    phi_rise       : in  std_logic;  -- one clk wide pulse at each rising PHI
    pdbin_raw      : in  std_logic;  -- pDBIN pin, not synchronized

    -- Level-translator enables, active low.
    ls_bus_rx_oe_n : out std_logic;  -- A/S and strobes, receive
    ls_dma_tx_oe_n : out std_logic;  -- A/S, transmit
    ls_ctl_tx_oe_n : out std_logic;  -- pSYNC, pDBIN, pWR*, transmit
    ls_do_rx_oe_n  : out std_logic;
    ls_do_tx_oe_n  : out std_logic;
    ls_di_rx_oe_n  : out std_logic;
    ls_di_tx_oe_n  : out std_logic;  -- combinational from pdbin_raw

    -- FPGA drivers on the shared nets.
    f_a_drive      : out std_logic;  -- '1' = FPGA drives F_A and status lines
    f_d_drive      : out std_logic;  -- '1' = FPGA drives F_D0..7

    -- Open-collector bus lines, '0' = assert.
    hold_n         : out std_logic;  -- HOLD*
    dsb_n          : out std_logic;  -- ADSB*, SDSB*, DODSB*
    cdsb_n         : out std_logic;  -- CDSB*

    -- Status for the other blocks.
    dma_ready      : out std_logic;  -- XS I finished, bus owned
    dma_prof_ok    : out std_logic;  -- owned and the profile matches the request
    slave_ok       : out std_logic;  -- slave mode (also while HOLD* waits for pHLDA)

    -- For test and debugging.
    own_code       : out std_logic_vector(3 downto 0);
    prof_code      : out std_logic_vector(2 downto 0)
  );
end entity s100_client_bus_control;

architecture rtl of s100_client_bus_control is
  type own_t is (O_SLAVE, O_REQ, O_ABORT,
                 O_X1_WAIT, O_X1_OV, O_X1_PHI, O_X1_PROF,
                 O_OWNED,
                 O_X2_HOLD, O_X2_OFF, O_X2_HLDA, O_X2_CTL);

  -- P_DMA_A (A/S driven, DO and DI off) is only an intermediate step between
  -- P_DMA_DO and P_DMA_DI, so the address stays driven during a cycle.
  type prof_t is (P_OFF, P_SLAVE, P_SLAVE_RD, P_DMA_DO, P_DMA_DI, P_DMA_A);

  signal own   : own_t  := O_SLAVE;
  signal prof  : prof_t := P_OFF;
  signal want  : prof_t;
  signal brk   : natural range 0 to 1 := 1;

  signal hold_r   : std_logic := '0';  -- HOLD* asserted
  signal dsb_r    : std_logic := '0';  -- ADSB*/SDSB*/DODSB* asserted
  signal cdsb_r   : std_logic := '0';  -- CDSB* asserted
  signal ctl_on_r : std_logic := '0';  -- control drivers on (registered part)

  signal cnt      : natural range 0 to 65535 := 0;
  signal tmo      : natural range 0 to 65535 := 0;
  signal low_cnt  : natural range 0 to 65535 := 0;

  attribute fsm_encoding : string;
  attribute fsm_encoding of own  : signal is "one_hot";
  attribute fsm_encoding of prof : signal is "one_hot";
begin
  -----------------------------------------------------------------------------
  -- Wanted profile (combinational from the ownership state and the requests)
  -----------------------------------------------------------------------------
  process (own, slave_rd_req, dma_di_req, cnt)
  begin
    case own is
      when O_SLAVE | O_REQ | O_ABORT =>
        if slave_rd_req = '1' then
          want <= P_SLAVE_RD;
        else
          want <= P_SLAVE;
        end if;
      when O_OWNED =>
        if dma_di_req = '1' then
          want <= P_DMA_DI;
        else
          want <= P_DMA_DO;
        end if;
      when O_X1_PROF =>
        -- Stay off until the master has had time to disable. HOLD_WC turns
        -- the client on early and the master off late.
        if cnt < 8 then
          want <= P_OFF;
        else
          want <= P_DMA_DO;
        end if;
      when O_X2_HOLD =>
        want <= P_DMA_DO;
      when others =>
        want <= P_OFF;
    end case;
  end process;

  -----------------------------------------------------------------------------
  -- Profile register with break before make
  -----------------------------------------------------------------------------
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' and (own = O_SLAVE or own = O_REQ or own = O_ABORT) then
        -- Not the bus owner: drivers off at once. An owner leaves through
        -- O_X2_HOLD so a running write strobe ends with valid address and data.
        prof <= P_OFF;
        brk  <= 1;
      elsif brk /= 0 then
        brk <= brk - 1;
      elsif prof /= want then
        if prof = P_OFF then
          prof <= want;
        elsif (prof = P_DMA_A or prof = P_DMA_DO or prof = P_DMA_DI)
              and (want = P_DMA_DO or want = P_DMA_DI) then
          -- Between the two DMA profiles only the data groups change.
          if prof = P_DMA_A then
            prof <= want;
          else
            prof <= P_DMA_A;
            brk  <= 1;
          end if;
        else
          prof <= P_OFF;
          brk  <= 1;
        end if;
      end if;
    end if;
  end process;

  -----------------------------------------------------------------------------
  -- Ownership sequencer
  -----------------------------------------------------------------------------
  process (clk)
    variable leave : boolean;
  begin
    if rising_edge(clk) then
      leave := (dma_req = '0') or (rst = '1');

      -- Time since pHLDA was last seen high (restarts while it is high).
      if phlda = '1' then
        low_cnt <= 0;
      elsif low_cnt < 65535 then
        low_cnt <= low_cnt + 1;
      end if;

      case own is
        when O_SLAVE =>
          cnt <= 0;
          tmo <= 0;
          if dma_req = '1' and rst = '0' then
            hold_r <= '1';
            own    <= O_REQ;
          end if;

        when O_REQ =>
          cnt <= 0;
          if phlda = '1' then
            -- Granted. Even if the request is gone already, the master floats
            -- its lines now, so the card takes over and gives back properly.
            ctl_on_r <= '1';
            own      <= O_X1_WAIT;
          elsif leave then
            -- The request is gone, but HOLD* stays until the grant arrives or
            -- the time limit ends: if the master grants a moment later it
            -- floats pSYNC and pDBIN, and only this card can drive them idle.
            if tmo >= C_TIMEOUT then
              hold_r <= '0';
              tmo    <= 0;
              own    <= O_ABORT;
            else
              tmo <= tmo + 1;
            end if;
          else
            tmo <= 0;
          end if;

        when O_ABORT =>
          -- The master did not grant within C_TIMEOUT (it masks HOLD*). HOLD*
          -- is released now. A late grant is waited out here.
          if tmo < C_TIMEOUT then
            tmo <= tmo + 1;
          end if;
          if (phlda = '0' and tmo >= 60) or tmo >= C_TIMEOUT then
            own <= O_SLAVE;
          end if;

        when O_X1_WAIT =>
          if leave then
            cnt <= 0;
            own <= O_X2_OFF;
          else
            cnt <= cnt + 1;
            if cnt = C_HLDA_WAIT - 1 then
              -- ADSB*, SDSB*, and DODSB* stay high through the overlap.
              -- The master has one shared enable for address, status, and
              -- strobes, so an early ADSB* would release pSYNC before tOV.
              own   <= O_X1_OV;
            end if;
          end if;

        when O_X1_OV =>
          if leave then
            cnt <= 0;
            own <= O_X2_OFF;
          else
            cnt <= cnt + 1;
            tmo <= 0;
            if cnt = C_OVERLAP - 1 then
              own <= O_X1_PHI;
            end if;
          end if;

        when O_X1_PHI =>
          if leave then
            cnt <= 0;
            own <= O_X2_OFF;
          else
            tmo <= tmo + 1;
            if phi_rise = '1' or tmo >= C_PHI_TIMEOUT then
              dsb_r  <= '1';
              cdsb_r <= '1';
              cnt    <= 0;
              own    <= O_X1_PROF;
            end if;
          end if;

        when O_X1_PROF =>
          if leave then
            cnt <= 0;
            own <= O_X2_OFF;
          elsif cnt < 8 then
            cnt <= cnt + 1;
          elsif prof = want then
            own <= O_OWNED;
          end if;

        when O_OWNED =>
          cnt <= 0;
          if rst = '1' then
            -- Reset in the middle of a cycle: the strobes end at once (cycle
            -- generator), the drivers stay for the hold time.
            own <= O_X2_HOLD;
          elsif dma_req = '0' and dma_busy = '0' then
            own <= O_X2_HOLD;
          end if;

        when O_X2_HOLD =>
          -- The CP-A ends MWRT about 40 ns after pWR*, and the memory needs
          -- address and data a little longer. Keep the drivers on.
          cnt <= cnt + 1;
          if cnt >= C_STROBE_HOLD - 1 then
            cnt <= 0;
            own <= O_X2_OFF;
          end if;

        when O_X2_OFF =>
          -- Drivers are switched off by want = P_OFF. Wait until they are off
          -- and the translators have had time to disable.
          if prof = P_OFF and brk = 0 then
            cnt <= cnt + 1;
            if cnt >= C_OFF_WAIT - 1 then
              hold_r <= '0';
              cdsb_r <= '0';
              cnt    <= 0;
              own    <= O_X2_HLDA;
            end if;
          else
            cnt <= 0;
          end if;

        when O_X2_HLDA =>
          cnt <= cnt + 1;
          if phlda = '0' or cnt >= C_DSB_REL_MAX - 1 then
            dsb_r <= '0';
            tmo   <= 0;
            own   <= O_X2_CTL;
          end if;

        when O_X2_CTL =>
          tmo <= tmo + 1;
          if (phlda = '0' and low_cnt >= C_CTL_HOLD) or tmo >= C_TIMEOUT then
            ctl_on_r <= '0';
            own      <= O_SLAVE;
          end if;
      end case;
    end if;
  end process;

  -----------------------------------------------------------------------------
  -- Output decoding. Every output depends only on registers, except
  -- ls_ctl_tx_oe_n (raw pHLDA) and ls_di_tx_oe_n (raw pDBIN, raw pHLDA):
  -- these two are direct paths on purpose.
  -----------------------------------------------------------------------------
  process (prof)
  begin
    ls_bus_rx_oe_n <= '1';
    ls_dma_tx_oe_n <= '1';
    ls_do_rx_oe_n  <= '1';
    ls_do_tx_oe_n  <= '1';
    ls_di_rx_oe_n  <= '1';
    f_a_drive      <= '0';
    f_d_drive      <= '0';
    prof_code      <= "000";

    case prof is
      when P_OFF =>
        null;
      when P_SLAVE =>
        ls_bus_rx_oe_n <= '0';
        ls_do_rx_oe_n  <= '0';
        prof_code      <= "001";
      when P_SLAVE_RD =>
        ls_bus_rx_oe_n <= '0';
        f_d_drive      <= '1';
        prof_code      <= "010";
      when P_DMA_DO =>
        ls_dma_tx_oe_n <= '0';
        ls_do_tx_oe_n  <= '0';
        f_a_drive      <= '1';
        f_d_drive      <= '1';
        prof_code      <= "011";
      when P_DMA_DI =>
        ls_dma_tx_oe_n <= '0';
        ls_di_rx_oe_n  <= '0';
        f_a_drive      <= '1';
        prof_code      <= "100";
      when P_DMA_A =>
        ls_dma_tx_oe_n <= '0';
        f_a_drive      <= '1';
        prof_code      <= "101";
    end case;
  end process;

  -- Raw pHLDA blocks the slave DI driver: during the take over pDBIN floats
  -- for a moment and reads high, while a read may still be armed (O_REQ).
  ls_di_tx_oe_n  <= '0' when (prof = P_SLAVE_RD and pdbin_raw = '1' and phlda_raw = '0')
                    else '1';
  ls_ctl_tx_oe_n <= '0' when (ctl_on_r = '1' or (hold_r = '1' and phlda_raw = '1'))
                    else '1';

  hold_n <= not hold_r;
  dsb_n  <= not dsb_r;
  cdsb_n <= not cdsb_r;

  dma_ready   <= '1' when own = O_OWNED else '0';
  dma_prof_ok <= '1' when own = O_OWNED and prof = want and brk = 0 else '0';
  -- Slave mode lasts until the hand-over really starts. In O_REQ (HOLD* low,
  -- no grant yet) and O_ABORT the permanent master still runs its cycles, so
  -- reads and writes addressed to this card must still be served. The
  -- synchronized pHLDA ends it: then the master has finished its last cycle
  -- (pDBIN is low), and from O_X1_WAIT on the profile is P_OFF or a DMA one,
  -- so the card never drives DI while it owns or takes over the bus.
  slave_ok    <= '1' when (own = O_SLAVE or own = O_REQ or own = O_ABORT) and phlda = '0'
                 else '0';

  with own select own_code <=
    "0000" when O_SLAVE,
    "0001" when O_REQ,
    "0010" when O_ABORT,
    "0011" when O_X1_WAIT,
    "0100" when O_X1_OV,
    "0101" when O_X1_PHI,
    "0110" when O_X1_PROF,
    "0111" when O_OWNED,
    "1000" when O_X2_OFF,
    "1001" when O_X2_HLDA,
    "1010" when O_X2_CTL,
    "1011" when O_X2_HOLD;
end architecture rtl;
