-------------------------------------------------------------------------------
-- personality_sio2.vhdl - IMSAI SIO-2 style serial personality, channel 1 only
-- (8251-like USART, data port BASE_PORT, control/status port BASE_PORT + 1).
--
-- Bus behaviour follows personality_ram4a4 (port FEh): the read is armed in T1
-- from sINP and the port address so s100_client_bus_control enters P_SLAVE_RD
-- before pDBIN rises; the byte is frozen once pDBIN is seen, so a character
-- that arrives during the cycle cannot change it. Reading the data port removes
-- the FIFO head after pDBIN falls, and only if the FIFO was not empty when the
-- byte was frozen. Writes act once per cycle on pWR* low.
--
-- Port map: IMSAI SIO-2 manual (not in the repository) p. 9-20/9-21 and the sample
-- program on p. 9-36: channel A data = board address + 02h, control/status = +03h
-- (A1 selects channel A, A0 = C/D); with board address 00h that is ports 02h/03h.
-- Channel B (+04h/+05h) and the board control port (+08h: interrupt enable, CTS and
-- carrier detect) are NOT implemented. See docs/sio2-personality.md.
-- Port FEh (RAM 4A-4 write protect) is not decoded here. INTA is never answered.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity personality_sio2 is
  generic (
    BASE_PORT    : std_logic_vector(7 downto 0) := x"02";  -- must be even
    BAUD_DIV     : positive := 651;
    FIFO_DEPTH   : positive := 16;
    CTS_ENABLE   : boolean  := false;
    RTS_AUTO     : boolean  := true;
    INT_LINE     : natural range 0 to 7 := 0;
    INT_ON_RX    : boolean  := false;
    INT_ON_TX    : boolean  := false;
    LED_STRETCH  : positive := 5_000_000  -- clocks an activity LED stays on (50 ms at 100 MHz)
  );
  port (
    clk          : in  std_logic;
    rst          : in  std_logic;
    slave_ok     : in  std_logic;
    bus_rx_valid : in  std_logic;
    do_rx_valid  : in  std_logic;

    a_i         : in  std_logic_vector(15 downto 0);
    d_i         : in  std_logic_vector(7 downto 0);
    smemr_i     : in  std_logic;
    sout_i      : in  std_logic;
    sinp_i      : in  std_logic;
    sinta_i     : in  std_logic;
    pdbin_i     : in  std_logic;
    pwr_n_i     : in  std_logic;

    slave_rd_req : out std_logic;
    slave_rdata  : out std_logic_vector(7 downto 0);

    -- '1' pulls the corresponding VI* line low (open collector in the top level).
    int_req      : out std_logic_vector(7 downto 0);

    -- J5 profile "serial v1" signals, 3.3 V, polarity as in pin-profile.md.
    txd1         : out std_logic;
    rxd1         : in  std_logic;
    rts1_n       : out std_logic;
    cts1_n       : in  std_logic;
    dsr1_n       : in  std_logic;
    led_tx       : out std_logic;
    led_rx       : out std_logic
  );
end entity personality_sio2;

architecture rtl of personality_sio2 is
  signal dq8      : std_logic_vector(7 downto 0);
  signal aq16     : std_logic_vector(15 downto 0);
  signal smemr_s, sout_s, sinp_s, sinta_s, pdbin_s, pwr_s, phantom_s : std_logic;

  signal port_hit : std_logic;
  signal rd_arm   : std_logic;
  signal rd_q          : std_logic_vector(7 downto 0) := (others => '0');
  signal rd_is_data_q  : std_logic := '0';
  signal rd_pop_ok_q   : std_logic := '0';
  signal rd_cyc        : std_logic := '0';

  signal wr_seen    : std_logic := '0';
  signal wr_data_r  : std_logic := '0';
  signal wr_ctl_r   : std_logic := '0';
  signal pop_r      : std_logic := '0';

  signal head      : std_logic_vector(7 downto 0);
  signal rx_avail  : std_logic;
  signal status    : std_logic_vector(7 downto 0);
  signal txrdy_pin, rxrdy_pin, tx_act, rx_act : std_logic;
  signal tx_stretch : natural range 0 to LED_STRETCH := 0;
  signal rx_stretch : natural range 0 to LED_STRETCH := 0;
begin
  assert BASE_PORT(0) = '0' report "personality_sio2: BASE_PORT must be even (data = base, control = base + 1)"
    severity failure;

  u_sync : entity work.s100_slave_sync
    generic map (
      SYNC_A_HI    => false,
      SYNC_DATA    => true,
      SYNC_PHANTOM => false
    )
    port map (
      clk => clk, rst => rst, slave_ok => slave_ok,
      bus_rx_valid => bus_rx_valid, do_rx_valid => do_rx_valid,
      a_i => a_i, d_i => d_i, smemr_i => smemr_i, sout_i => sout_i,
      sinp_i => sinp_i, sinta_i => sinta_i, pdbin_i => pdbin_i,
      pwr_n_i => pwr_n_i, phantom_n_i => '1',
      a_q => aq16, d_q => dq8,
      smemr_s => smemr_s, sout_s => sout_s, sinp_s => sinp_s, sinta_s => sinta_s,
      pdbin_s => pdbin_s, pwr_s => pwr_s, phantom_s => phantom_s
    );

  u_usart : entity work.usart8251
    generic map (
      BAUD_DIV => BAUD_DIV, FIFO_DEPTH => FIFO_DEPTH,
      CTS_ENABLE => CTS_ENABLE, RTS_AUTO => RTS_AUTO
    )
    port map (
      clk => clk, rst => rst,
      wr_data => wr_data_r, wr_ctl => wr_ctl_r, wdata => dq8,
      rd_pop => pop_r, rdata_head => head, rx_avail => rx_avail, status => status,
      rxd => rxd1, cts_n => cts1_n, dsr_n => dsr1_n,
      txd => txd1, rts_n => rts1_n, dtr_n => open,
      txrdy_pin => txrdy_pin, rxrdy_pin => rxrdy_pin,
      tx_act => tx_act, rx_act => rx_act
    );

  port_hit <= '1' when aq16(7 downto 1) = BASE_PORT(7 downto 1) else '0';

  rd_arm <= '1' when (rst = '0' and slave_ok = '1' and sinp_s = '1' and sinta_s = '0' and
                      smemr_s = '0' and sout_s = '0' and port_hit = '1')
            else '0';

  slave_rd_req <= rd_arm;
  slave_rdata  <= rd_q;

  process (clk)
    variable hit_wr : boolean;
  begin
    if rising_edge(clk) then
      -- Track the register until pDBIN is seen, then keep the byte frozen.
      if pdbin_s = '0' then
        if aq16(0) = '0' then
          rd_q <= head;
        else
          rd_q <= status;
        end if;
        rd_is_data_q <= not aq16(0);
        rd_pop_ok_q  <= rx_avail;
      end if;

      pop_r <= '0';
      if rst = '1' or slave_ok = '0' then
        rd_cyc <= '0';
      elsif pdbin_s = '1' and rd_arm = '1' then
        rd_cyc <= '1';
      elsif pdbin_s = '0' and rd_cyc = '1' then
        rd_cyc <= '0';
        if rd_is_data_q = '1' and rd_pop_ok_q = '1' then
          pop_r <= '1';
        end if;
      end if;

      wr_data_r <= '0';
      wr_ctl_r  <= '0';
      hit_wr := (rst = '0' and slave_ok = '1' and sout_s = '1' and pwr_s = '0' and
                 do_rx_valid = '1' and port_hit = '1');
      if pwr_s = '1' or sout_s = '0' or slave_ok = '0' or rst = '1' then
        wr_seen <= '0';
      elsif hit_wr and wr_seen = '0' then
        wr_seen <= '1';
        if aq16(0) = '0' then
          wr_data_r <= '1';
        else
          wr_ctl_r <= '1';
        end if;
      end if;

      if tx_act = '1' then
        tx_stretch <= LED_STRETCH;
      elsif tx_stretch /= 0 then
        tx_stretch <= tx_stretch - 1;
      end if;
      if rx_act = '1' then
        rx_stretch <= LED_STRETCH;
      elsif rx_stretch /= 0 then
        rx_stretch <= rx_stretch - 1;
      end if;
    end if;
  end process;

  led_tx <= '1' when tx_stretch /= 0 else '0';
  led_rx <= '1' when rx_stretch /= 0 else '0';

  process (txrdy_pin, rxrdy_pin)
    variable v : std_logic_vector(7 downto 0);
  begin
    v := (others => '0');
    if INT_ON_RX and rxrdy_pin = '1' then
      v(INT_LINE) := '1';
    end if;
    if INT_ON_TX and txrdy_pin = '1' then
      v(INT_LINE) := '1';
    end if;
    int_req <= v;
  end process;
end architecture rtl;
