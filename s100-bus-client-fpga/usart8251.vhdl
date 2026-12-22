-------------------------------------------------------------------------------
-- usart8251.vhdl - behavioural model of an Intel 8251(A)-style USART
-- (asynchronous mode only) with a receive FIFO and RTS/CTS flow control.
--
-- Register behaviour. Sources (details and page numbers in
-- s100-bus-client-fpga/docs/sio2-personality.md):
--   * Intel 8251A datasheet (order no. 205222-002, Nov 1986, mark-ogden.uk):
--     Figures 8, 12, 13 (mode, command, status), pins DSR/CTS/RxRDY/TxRDY, BRKDET.
--   * IMSAI SIO-2 manual (not in the repository): the sample program on p. 9-36
--     uses mode CAh and command 27h and tests RxRDY with ANI 02h on the status port.
--   * After reset the first control write is the mode instruction, later control
--     writes are command instructions (IR in the command returns to the mode
--     instruction). Synchronous mode (mode bits 1:0 = 00) is NOT implemented:
--     the write sequence (1 or 2 sync characters) is followed, TX/RX stay off.
--   * Mode  : b1:0 baud factor (01 x1, 10 x16, 11 x64), b3:2 data bits (5..8),
--             b4 parity enable, b5 even parity, b7:6 stop bits (01 1, 10 1.5, 11 2).
--   * Command: b0 TxEN, b1 DTR, b2 RxE, b3 send break, b4 error reset, b5 RTS,
--             b6 internal reset, b7 enter hunt (ignored, sync mode only).
--   * Status : b0 TxRDY, b1 RxRDY, b2 TxEMPTY, b3 PE, b4 OE, b5 FE,
--             b6 BRKDET (SYNDET in sync mode), b7 DSR (1 = DSR pin low).
--             As in the 8251A the RxRDY status bit follows the RxRDY pin and is
--             therefore held at 0 while RxE (command bit 2) is 0; the TxRDY
--             status bit is the buffer-empty state only (no TxEN/CTS masking).
--   * BRKDET : set when RxD stays low for two consecutive frame times (8251A:
--             "two consecutive stop bit sequences"), cleared when RxD returns to 1.
--
-- Deviations from a real 8251 (by design):
--   * The receiver has a FIFO of FIFO_DEPTH bytes (RxRDY = FIFO not empty). When
--     the FIFO is full a new character is discarded and OE is set (a real 8251
--     overwrites its single holding register).
--   * PE/FE/OE are sticky flags that only the error reset command or a reset
--     clears (as in the 8251); the erroneous character itself is still stored.
--   * RTS_AUTO: the RTS pin is the RTS command bit AND "FIFO below the high
--     water mark" (hardware flow control towards the host).
--   * CTS_ENABLE: the transmitter only starts a character while CTS is active.
--
-- The baud clock input of a real 8251 is replaced by BAUD_DIV: system clocks
-- per baud-clock tick. One bit lasts BAUD_DIV * factor (1, 16 or 64) clocks.
-- Not synthesis-tuned for timing, but uses only synchronous logic.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity usart8251 is
  generic (
    BAUD_DIV   : positive := 651;    -- 100 MHz / (16 * 9600) = 651.04
    FIFO_DEPTH : positive := 16;
    CTS_ENABLE : boolean  := false;
    RTS_AUTO   : boolean  := true
  );
  port (
    clk        : in  std_logic;
    rst        : in  std_logic;      -- synchronous, active high

    -- CPU side: one-clock strobes from the bus personality.
    wr_data    : in  std_logic;
    wr_ctl     : in  std_logic;
    wdata      : in  std_logic_vector(7 downto 0);
    rd_pop     : in  std_logic;      -- remove the FIFO head (after a data read)
    rdata_head : out std_logic_vector(7 downto 0);
    rx_avail   : out std_logic;      -- FIFO not empty (status bit 1 is additionally gated by RxE)
    status     : out std_logic_vector(7 downto 0);

    -- Serial side (3.3 V logic levels, no RS-232 inversion).
    rxd        : in  std_logic;
    cts_n      : in  std_logic;
    dsr_n      : in  std_logic;
    txd        : out std_logic;
    rts_n      : out std_logic;
    dtr_n      : out std_logic;

    -- 8251 pins TxRDY / RxRDY (gated by TxEN / RxE) for interrupt logic.
    txrdy_pin  : out std_logic;
    rxrdy_pin  : out std_logic;

    tx_act     : out std_logic;
    rx_act     : out std_logic
  );
end entity usart8251;

architecture rtl of usart8251 is
  type cfg_t is (CFG_MODE, CFG_SYNC1, CFG_SYNC2, CFG_CMD);
  type tx_t  is (TX_IDLE, TX_START, TX_DATA, TX_PAR, TX_STOP);
  type rx_t  is (RX_IDLE, RX_START, RX_DATA, RX_PAR, RX_STOP);
  type fifo_t is array (0 to FIFO_DEPTH - 1) of std_logic_vector(7 downto 0);

  signal cfg_state : cfg_t := CFG_MODE;
  signal mode_reg  : std_logic_vector(7 downto 0) := (others => '0');
  signal cmd_reg   : std_logic_vector(7 downto 0) := (others => '0');

  signal tx_state  : tx_t := TX_IDLE;
  signal tx_buf    : std_logic_vector(7 downto 0) := (others => '0');
  signal tx_sh     : std_logic_vector(7 downto 0) := (others => '0');
  signal tx_full   : std_logic := '0';
  signal tx_cnt    : natural range 0 to 64 * BAUD_DIV * 4 := 0;
  signal tx_idx    : natural range 0 to 7 := 0;
  signal txd_r     : std_logic := '1';

  signal rx_state  : rx_t := RX_IDLE;
  signal rx_sh     : std_logic_vector(7 downto 0) := (others => '0');
  signal rx_cnt    : natural range 0 to 64 * BAUD_DIV * 4 := 0;
  signal rx_idx    : natural range 0 to 7 := 0;
  signal rx_pe_c   : std_logic := '0';

  signal fifo      : fifo_t := (others => (others => '0'));
  signal wr_idx    : natural range 0 to FIFO_DEPTH - 1 := 0;
  signal rd_idx    : natural range 0 to FIFO_DEPTH - 1 := 0;
  signal count     : natural range 0 to FIFO_DEPTH := 0;
  signal last_rx   : std_logic_vector(7 downto 0) := (others => '0');

  signal pe_f, oe_f, fe_f, brk_f : std_logic := '0';
  signal rx_hold   : std_logic := '0';
  signal low_cnt   : natural range 0 to 2 * 11 * 64 * BAUD_DIV := 0;

  signal rxd_m, rxd_s, rxd_p : std_logic := '1';
  signal dsr_m, dsr_s        : std_logic := '1';
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of rxd_m : signal is "TRUE";
  attribute ASYNC_REG of rxd_s : signal is "TRUE";
  attribute ASYNC_REG of dsr_m : signal is "TRUE";
  attribute ASYNC_REG of dsr_s : signal is "TRUE";
  attribute DONT_TOUCH : string;
  attribute DONT_TOUCH of rxd_m : signal is "TRUE";
  attribute DONT_TOUCH of rxd_s : signal is "TRUE";
  attribute DONT_TOUCH of dsr_m : signal is "TRUE";
  attribute DONT_TOUCH of dsr_s : signal is "TRUE";

  constant HI_WATER : natural := (FIFO_DEPTH * 3) / 4;
  constant LO_WATER : natural := FIFO_DEPTH / 2;

  function xor_bits(v : std_logic_vector(7 downto 0); n : natural) return std_logic is
    variable r : std_logic := '0';
  begin
    for i in 0 to 7 loop
      if i < n then
        r := r xor v(i);
      end if;
    end loop;
    return r;
  end function;

  function nbits_of(m : std_logic_vector(7 downto 0)) return natural is
  begin
    return 5 + to_integer(unsigned(m(3 downto 2)));
  end function;

  function factor_of(m : std_logic_vector(7 downto 0)) return natural is
  begin
    case m(1 downto 0) is
      when "10"   => return 16;
      when "11"   => return 64;
      when others => return 1;
    end case;
  end function;

  -- Stop bit length in half bit times (1, 1.5, 2 bits); the invalid code 00 gives 1 bit.
  function stop_half_of(m : std_logic_vector(7 downto 0)) return natural is
  begin
    case m(7 downto 6) is
      when "10"   => return 3;
      when "11"   => return 4;
      when others => return 2;
    end case;
  end function;

  signal cts_ok   : std_logic;
  signal async_on : std_logic;
begin
  async_on <= '1' when cfg_state = CFG_CMD and mode_reg(1 downto 0) /= "00" else '0';

  gen_cts : if CTS_ENABLE generate
    signal cts_m, cts_s : std_logic := '1';
    attribute ASYNC_REG of cts_m : signal is "TRUE";
    attribute ASYNC_REG of cts_s : signal is "TRUE";
    attribute DONT_TOUCH of cts_m : signal is "TRUE";
    attribute DONT_TOUCH of cts_s : signal is "TRUE";
  begin
    process (clk)
    begin
      if rising_edge(clk) then
        cts_m <= cts_n;
        cts_s <= cts_m;
      end if;
    end process;
    cts_ok <= '1' when cts_s = '0' else '0';
  end generate;

  gen_no_cts : if not CTS_ENABLE generate
    cts_ok <= '1';
  end generate;

  process (clk)
    variable bit_clks  : natural range 1 to 64 * BAUD_DIV;
    variable stop_clks : natural range 1 to 64 * BAUD_DIV * 4;
    variable nb        : natural range 5 to 8;
    variable par       : std_logic;
    variable total     : std_logic;
    variable ok_when   : std_logic;
    variable v_count   : natural range 0 to FIFO_DEPTH;
    variable v_wr      : natural range 0 to FIFO_DEPTH - 1;
    variable v_rd      : natural range 0 to FIFO_DEPTH - 1;
    variable start_ok  : boolean;
    variable chr       : std_logic_vector(7 downto 0);
    variable ch_pe, ch_fe : std_logic;
    variable do_reset  : boolean;
    variable brk_thr   : natural range 0 to 2 * 11 * 64 * BAUD_DIV;
    variable frame_b   : natural range 0 to 11;
  begin
    if rising_edge(clk) then
      rxd_m <= rxd;   rxd_s <= rxd_m;   rxd_p <= rxd_s;
      dsr_m <= dsr_n; dsr_s <= dsr_m;

      bit_clks  := factor_of(mode_reg) * BAUD_DIV;
      stop_clks := (bit_clks * stop_half_of(mode_reg)) / 2;
      nb        := nbits_of(mode_reg);
      do_reset  := (rst = '1');

      if wr_ctl = '1' and cfg_state = CFG_CMD and wdata(6) = '1' then
        do_reset := true;  -- IR: internal reset, back to the mode instruction
      end if;

      if do_reset then
        cfg_state <= CFG_MODE;
        mode_reg  <= (others => '0');
        cmd_reg   <= (others => '0');
        tx_state  <= TX_IDLE;
        tx_full   <= '0';
        txd_r     <= '1';
        rx_state  <= RX_IDLE;
        wr_idx <= 0; rd_idx <= 0; count <= 0;
        pe_f <= '0'; oe_f <= '0'; fe_f <= '0'; brk_f <= '0';
        rx_hold <= '0';
      else
        -- Control port writes.
        if wr_ctl = '1' then
          case cfg_state is
            when CFG_MODE =>
              mode_reg <= wdata;
              if wdata(1 downto 0) = "00" then
                cfg_state <= CFG_SYNC1;
              else
                cfg_state <= CFG_CMD;
              end if;
            when CFG_SYNC1 =>
              if mode_reg(6) = '1' then
                cfg_state <= CFG_CMD;
              else
                cfg_state <= CFG_SYNC2;
              end if;
            when CFG_SYNC2 =>
              cfg_state <= CFG_CMD;
            when CFG_CMD =>
              cmd_reg <= wdata;
              if wdata(4) = '1' then
                pe_f <= '0'; oe_f <= '0'; fe_f <= '0';
              end if;
          end case;
        end if;

        ---------------------------------------------------------------------
        -- Transmitter
        ---------------------------------------------------------------------
        start_ok := (tx_full = '1' and cmd_reg(0) = '1' and cts_ok = '1' and
                     cmd_reg(3) = '0' and async_on = '1');

        case tx_state is
          when TX_IDLE | TX_STOP =>
            if tx_state = TX_STOP and tx_cnt /= 0 then
              tx_cnt <= tx_cnt - 1;
            elsif start_ok then
              tx_sh    <= tx_buf;
              tx_full  <= '0';
              txd_r    <= '0';
              tx_cnt   <= bit_clks - 1;
              tx_state <= TX_START;
            else
              tx_state <= TX_IDLE;
              if cmd_reg(3) = '1' and async_on = '1' then
                txd_r <= '0';
              else
                txd_r <= '1';
              end if;
            end if;

          when TX_START =>
            if tx_cnt = 0 then
              txd_r    <= tx_sh(0);
              tx_idx   <= 0;
              tx_cnt   <= bit_clks - 1;
              tx_state <= TX_DATA;
            else
              tx_cnt <= tx_cnt - 1;
            end if;

          when TX_DATA =>
            if tx_cnt = 0 then
              tx_cnt <= bit_clks - 1;
              if tx_idx = nb - 1 then
                if mode_reg(4) = '1' then
                  par := xor_bits(tx_sh, nb);
                  if mode_reg(5) = '0' then
                    par := not par;
                  end if;
                  txd_r    <= par;
                  tx_state <= TX_PAR;
                else
                  txd_r    <= '1';
                  tx_cnt   <= stop_clks - 1;
                  tx_state <= TX_STOP;
                end if;
              else
                tx_idx <= tx_idx + 1;
                txd_r  <= tx_sh(tx_idx + 1);
              end if;
            else
              tx_cnt <= tx_cnt - 1;
            end if;

          when TX_PAR =>
            if tx_cnt = 0 then
              txd_r    <= '1';
              tx_cnt   <= stop_clks - 1;
              tx_state <= TX_STOP;
            else
              tx_cnt <= tx_cnt - 1;
            end if;
        end case;

        -- A data write wins over the load above (buffer stays full).
        if wr_data = '1' then
          tx_buf  <= wdata;
          tx_full <= '1';
        end if;

        ---------------------------------------------------------------------
        -- Receiver and FIFO
        ---------------------------------------------------------------------
        v_count := count;
        v_wr    := wr_idx;
        v_rd    := rd_idx;

        if rd_pop = '1' and v_count > 0 then
          last_rx <= fifo(v_rd);
          v_rd    := (v_rd + 1) mod FIFO_DEPTH;
          v_count := v_count - 1;
        end if;

        if cmd_reg(2) = '0' or async_on = '0' then
          rx_state <= RX_IDLE;
        else
          case rx_state is
            when RX_IDLE =>
              if rxd_p = '1' and rxd_s = '0' then
                rx_cnt   <= bit_clks / 2;
                rx_state <= RX_START;
              end if;

            when RX_START =>
              if rx_cnt = 0 then
                if rxd_s = '0' then
                  rx_sh    <= (others => '0');
                  rx_idx   <= 0;
                  rx_cnt   <= bit_clks - 1;
                  rx_state <= RX_DATA;
                else
                  rx_state <= RX_IDLE;
                end if;
              else
                rx_cnt <= rx_cnt - 1;
              end if;

            when RX_DATA =>
              if rx_cnt = 0 then
                rx_sh(rx_idx) <= rxd_s;
                rx_cnt <= bit_clks - 1;
                if rx_idx = nb - 1 then
                  if mode_reg(4) = '1' then
                    rx_state <= RX_PAR;
                  else
                    rx_pe_c  <= '0';
                    rx_state <= RX_STOP;
                  end if;
                else
                  rx_idx <= rx_idx + 1;
                end if;
              else
                rx_cnt <= rx_cnt - 1;
              end if;

            when RX_PAR =>
              if rx_cnt = 0 then
                total := xor_bits(rx_sh, nb) xor rxd_s;
                if mode_reg(5) = '1' then
                  ok_when := '0';
                else
                  ok_when := '1';
                end if;
                if total /= ok_when then
                  rx_pe_c <= '1';
                else
                  rx_pe_c <= '0';
                end if;
                rx_cnt   <= bit_clks - 1;
                rx_state <= RX_STOP;
              else
                rx_cnt <= rx_cnt - 1;
              end if;

            when RX_STOP =>
              if rx_cnt = 0 then
                chr   := rx_sh;
                ch_pe := rx_pe_c;
                if rxd_s = '0' then
                  ch_fe := '1';
                else
                  ch_fe := '0';
                end if;
                if ch_pe = '1' then pe_f <= '1'; end if;
                if ch_fe = '1' then
                  fe_f <= '1';
                end if;
                if v_count >= FIFO_DEPTH then
                  oe_f <= '1';
                else
                  fifo(v_wr) <= chr;
                  v_wr    := (v_wr + 1) mod FIFO_DEPTH;
                  v_count := v_count + 1;
                end if;
                rx_state <= RX_IDLE;
              else
                rx_cnt <= rx_cnt - 1;
              end if;
          end case;
        end if;

        -- Break: RxD low for two frames (start + data + parity + one stop bit
        -- each, second stop bit sampled at its centre); ends with RxD = 1.
        if mode_reg(4) = '1' then
          frame_b := 2 + nb;
        else
          frame_b := 1 + nb;
        end if;
        brk_thr := 2 * (frame_b + 1) * bit_clks - bit_clks / 2;
        if rxd_s = '1' then
          brk_f   <= '0';
          low_cnt <= 0;
        elsif cmd_reg(2) = '1' and async_on = '1' then
          if low_cnt < brk_thr then
            low_cnt <= low_cnt + 1;
          else
            brk_f <= '1';
          end if;
        else
          low_cnt <= 0;
        end if;

        wr_idx <= v_wr;
        rd_idx <= v_rd;
        count  <= v_count;

        if v_count >= HI_WATER then
          rx_hold <= '1';
        elsif v_count <= LO_WATER then
          rx_hold <= '0';
        end if;
      end if;
    end if;
  end process;

  rdata_head <= fifo(rd_idx) when count > 0 else last_rx;
  rx_avail   <= '1' when count > 0 else '0';

  status(0) <= not tx_full;
  status(1) <= '1' when count > 0 and cmd_reg(2) = '1' else '0';
  status(2) <= '1' when tx_state = TX_IDLE and tx_full = '0' else '0';
  status(3) <= pe_f;
  status(4) <= oe_f;
  status(5) <= fe_f;
  status(6) <= brk_f;
  status(7) <= not dsr_s;

  txd   <= txd_r;
  dtr_n <= not cmd_reg(1);
  rts_n <= '0' when cmd_reg(5) = '1' and (rx_hold = '0' or not RTS_AUTO) else '1';

  txrdy_pin <= '1' when tx_full = '0' and cmd_reg(0) = '1' and cts_ok = '1' and async_on = '1' else '0';
  rxrdy_pin <= '1' when count > 0 and cmd_reg(2) = '1' else '0';

  tx_act <= '1' when tx_state /= TX_IDLE else '0';
  rx_act <= '1' when rx_state /= RX_IDLE else '0';
end architecture rtl;
