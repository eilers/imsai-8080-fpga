-------------------------------------------------------------------------------
-- s100_client_main.vhdl - top level for the revision 2 S-100 client card
-- (Trenz TE0725, XC7A15T-1CSG324C).
--
-- Port names and vector widths match s100-bus-client-fpga/te0725_s100_client_rev2.xdc
-- and s100-bus-client/docs/port-plan.md section 9.
--
-- Features:
--   * Bidirectional buffers (inferred Xilinx IOBUF via 'Z' tri-states) for
--     the shared 3.3 V FPGA nets f_a[15:0], f_d[7:0], f_sout, f_sinp,
--     f_smemr, and f_swo_n.
--   * Active-high gate drive inversion for the low-side MOSFET disable switches:
--       f_dsb_drv  <= not dsb_n   (pulls ADSB*, SDSB*, DODSB* low via Q17..Q19)
--       f_cdsb_drv <= not cdsb_n  (pulls CDSB* low via Q20)
--   * Open-collector drivers ('0' or 'Z') through TN0702N3-G translators (Q1..Q16).
--   * Minimal 74HC595 shift-register LED driver on ui_sck, ui_mosi, ui_latch.
--   * 64 KiB IMSAI RAM 4A-4 style personality (writes on pin 68 MWRT).
--   * Optional I/O-triggered DMA test controller (ports F8h..FBh) when
--     DMA_CTRL_EN = true so simulation can exercise the rev 2 DMA bus interface
--     through the real XDC pins without extra non-XDC entity ports.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity s100_client_main is
  generic (
    ENABLE_PORT_FE : boolean := true;
    ENABLE_WP_INT  : boolean := true;
    DMA_CTRL_EN    : boolean := false;
    UI_CLK_DIV     : positive := 20; -- 100 MHz / (2*UI_CLK_DIV) = 2.5 MHz 74HC595 clock

    -- Personality selection. The defaults give the RAM 4A-4 personality alone,
    -- exactly as before. RAM, serial (SIO-2 style) and boot ROM can be combined.
    ENABLE_RAM       : boolean := true;
    ENABLE_SIO2      : boolean := false;
    ENABLE_BOOTROM   : boolean := false;

    -- Serial personality (J5 profile "serial v1", docs/sio2-personality.md).
    SIO_BASE_PORT    : std_logic_vector(7 downto 0) := x"02";  -- data; control/status = +1
    SIO_BAUD_DIV     : positive := 651;      -- clocks per baud tick, 9600 baud x16 at 100 MHz
    SIO_FIFO_DEPTH   : positive := 16;
    SIO_CTS_ENABLE   : boolean  := false;
    SIO_INT_LINE     : natural range 0 to 7 := 0;
    SIO_INT_ON_RX    : boolean  := false;
    SIO_INT_ON_TX    : boolean  := false;
    SIO_LED_STRETCH  : positive := 5_000_000;
    ADP_FORCE_ENABLE : boolean  := false;    -- drive ADP_OE_N low (adapter buffers on)

    -- Boot ROM personality. With ENABLE_BOOTROM the PHANTOM* bus line is pulled low
    -- (open collector) while the overlay is active, so other memory cards step aside;
    -- false keeps the line released. Without ENABLE_BOOTROM it is never driven.
    BOOTROM_DRIVE_PHANTOM : boolean := true
  );
  port (
    clk_100mhz     : in    std_logic;
    led            : out   std_logic;

    -- Shared 16-bit address bus (U5/U6 74LVC245A RX, U8/U9 74ACT245 TX)
    f_a            : inout std_logic_vector(15 downto 0);

    -- Always-enabled bus-monitor inputs (U11 74LVC245A RX)
    f_phi          : in    std_logic;
    f_phlda        : in    std_logic;
    f_clock        : in    std_logic;
    f_pinte        : in    std_logic;
    f_psync        : in    std_logic;
    f_pdbin        : in    std_logic;
    f_pwr_n        : in    std_logic;
    f_mwrt         : in    std_logic;

    -- Status lines (U7 74LVC245A RX; U10 74ACT245 TX except f_sinta which is RX-only)
    f_sout         : inout std_logic;
    f_sinp         : inout std_logic;
    f_smemr        : inout std_logic;
    f_sinta        : in    std_logic;
    f_swo_n        : inout std_logic;

    -- Level-shifter output enables (active low, pulled up to 3.3 V on PCB)
    ls_dma_tx_oe_n : out   std_logic;
    ls_do_tx_oe_n  : out   std_logic;
    ls_bus_rx_oe_n : out   std_logic;
    ls_di_rx_oe_n  : out   std_logic;
    ls_do_rx_oe_n  : out   std_logic;
    ls_di_tx_oe_n  : out   std_logic;
    ls_ctl_tx_oe_n : out   std_logic;

    -- User-interface 74HC595 shift register for 8 status LEDs (U17)
    ui_sck         : out   std_logic;
    ui_latch       : out   std_logic;
    ui_mosi        : out   std_logic;

    -- Shared 8-bit data port (U13/U15 74LVC245A RX, U14/U16 74ACT245 TX)
    f_d            : inout std_logic_vector(7 downto 0);

    -- Open-collector bus lines (TN0702N3-G translators Q1..Q16 with 3.3 V pull-ups)
    f_rdy          : inout std_logic;
    f_xrdy         : inout std_logic;
    f_int_n        : inout std_logic;
    f_hold_n       : inout std_logic;
    f_reset_n      : inout std_logic;
    f_slave_clr_n  : inout std_logic;
    f_poc_n        : inout std_logic;
    f_phantom_n    : inout std_logic;
    f_vi_n         : inout std_logic_vector(7 downto 0);

    -- Active-high gate drives for low-side disable MOSFETs (Q17..Q20)
    f_dsb_drv      : out   std_logic;
    f_cdsb_drv     : out   std_logic;

    -- Dedicated control outputs to U12 (74ACT245 TX)
    f_psync_o      : out   std_logic;
    f_pdbin_o      : out   std_logic;
    f_pwr_n_o      : out   std_logic;

    -- 3.3 V expansion header J5 (16 pins; profile "serial v1" when ENABLE_SIO2)
    exp            : inout std_logic_vector(15 downto 0)
  );
end entity s100_client_main;

architecture rtl of s100_client_main is

  -- Open-drain helper: '1' pulls the line low, '0' releases it to 'Z' (external pull-up).
  function od(pull : std_logic) return std_logic is
  begin
    if pull = '1' then
      return '0';
    else
      return 'Z';
    end if;
  end function;

  signal clk : std_logic;

  -- Synchronized reset signals (initialized active until bus reset lines stabilize).
  signal reset_sync     : std_logic_vector(1 downto 0) := "00";
  signal poc_sync       : std_logic_vector(1 downto 0) := "00";
  signal slave_clr_sync : std_logic_vector(1 downto 0) := "00";
  signal pinte_sync     : std_logic_vector(1 downto 0) := "00";
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of reset_sync     : signal is "TRUE";
  attribute ASYNC_REG of poc_sync       : signal is "TRUE";
  attribute ASYNC_REG of slave_clr_sync : signal is "TRUE";
  attribute ASYNC_REG of pinte_sync     : signal is "TRUE";
  attribute DONT_TOUCH : string;
  attribute DONT_TOUCH of reset_sync     : signal is "TRUE";
  attribute DONT_TOUCH of poc_sync       : signal is "TRUE";
  attribute DONT_TOUCH of slave_clr_sync : signal is "TRUE";
  attribute DONT_TOUCH of pinte_sync     : signal is "TRUE";
  signal bus_rst        : std_logic := '1';
  signal ram_rst        : std_logic := '1';

  -- Internal bus interface signals.
  signal f_ctl_i   : std_logic_vector(2 downto 0);
  signal f_ctl_o   : std_logic_vector(2 downto 0);
  signal f_as_o    : std_logic_vector(19 downto 0);
  signal f_as_oe   : std_logic;
  signal f_d_o     : std_logic_vector(7 downto 0);
  signal f_d_oe    : std_logic;
  -- Co-simulation drive flags. '1' means this FPGA strongly drives the pins.
  signal sim_as_strong : std_logic;
  signal sim_fd_strong : std_logic;
  signal a_i       : std_logic_vector(15 downto 0);
  signal d_i       : std_logic_vector(7 downto 0);
  signal smemr_i   : std_logic;
  signal sout_i    : std_logic;
  signal sinp_i    : std_logic;
  signal sinta_i   : std_logic;
  signal swo_n_i   : std_logic;
  signal mwrt_i    : std_logic;
  signal phantom_i : std_logic;
  signal phlda_i   : std_logic;
  signal phi_i     : std_logic;
  signal rdy_i     : std_logic;
  signal xrdy_i    : std_logic;
  signal pdbin_i   : std_logic;
  signal pwr_n_i   : std_logic;

  signal bus_rx_oe_n_i : std_logic;
  signal do_rx_oe_n_i  : std_logic;
  signal hold_n_i      : std_logic;
  signal dsb_n_i       : std_logic;
  signal cdsb_n_i      : std_logic;
  signal slave_ok      : std_logic;
  signal dma_ready     : std_logic;

  -- Receiver settle tracking (masks 20 ns P_OFF break-before-make 'Z' window).
  signal bus_rx_pipe  : std_logic_vector(2 downto 0) := "111";
  signal do_rx_pipe   : std_logic_vector(2 downto 0) := "111";
  signal bus_rx_valid : std_logic;
  signal do_rx_valid  : std_logic;

  -- RAM personality signals.
  signal ram_rd_req  : std_logic;
  signal ram_rdata   : std_logic_vector(7 downto 0);
  signal ram_int_req : std_logic;
  signal act_rd      : std_logic;
  signal act_wr      : std_logic;
  signal wp_active   : std_logic;

  -- Serial and boot ROM personality signals.
  signal sio_rd_req     : std_logic := '0';
  signal sio_rdata      : std_logic_vector(7 downto 0) := (others => '0');
  signal sio_int_req    : std_logic_vector(7 downto 0) := (others => '0');
  signal sio_txd1       : std_logic := '1';
  signal sio_rts1_n     : std_logic := '1';
  signal sio_rxd1_i     : std_logic := '1';
  signal sio_cts1_n_i   : std_logic := '1';
  signal sio_dsr1_n_i   : std_logic := '1';
  signal sio_led_tx     : std_logic := '0';
  signal sio_led_rx     : std_logic := '0';
  signal rom_rd_req     : std_logic := '0';
  signal rom_rdata      : std_logic_vector(7 downto 0) := (others => '0');
  signal rom_phantom_ovl   : std_logic := '0';
  signal rom_phantom_drive : std_logic := '0';
  signal ram_phantom_n  : std_logic;
  signal adp_oe_r       : std_logic := '0';
  constant INT_ON_ANY   : boolean := SIO_INT_ON_RX or SIO_INT_ON_TX;

  -- Combined slave read mux (RAM, serial, boot ROM + optional DMA status port FAh/FBh).
  signal slave_rd_req : std_logic;
  signal slave_rdata  : std_logic_vector(7 downto 0);

  -- Optional I/O-triggered DMA controller (ports F8h..FBh, enabled via DMA_CTRL_EN).
  signal dma_req       : std_logic := '0';
  signal cyc_req       : std_logic := '0';
  signal cyc_wr        : std_logic := '0';
  signal cyc_addr      : std_logic_vector(15 downto 0) := (others => '0');
  signal cyc_wdata     : std_logic_vector(7 downto 0)  := (others => '0');
  signal cyc_ack       : std_logic;
  signal cyc_rdata     : std_logic_vector(7 downto 0);
  signal dma_io_rd_req : std_logic := '0';
  signal dma_io_rdata  : std_logic_vector(7 downto 0) := (others => '0');

  type dma_sm_t is (D_IDLE, D_WAIT_BUS, D_RUN, D_DONE_ACK, D_WAIT_SLAVE);
  signal dma_sm       : dma_sm_t := D_IDLE;
  signal dma_reg_addr : std_logic_vector(15 downto 0) := (others => '0');
  signal dma_reg_wdat : std_logic_vector(7 downto 0)  := (others => '0');
  signal dma_reg_rdat : std_logic_vector(7 downto 0)  := (others => '0');
  signal dma_done_flg : std_logic := '0';
  signal dma_wr_seen  : std_logic := '0';

  -- Heartbeat & 74HC595 LED shift-register state.
  signal heartbeat : unsigned(26 downto 0) := (others => '0');
  signal rd_hold   : unsigned(19 downto 0) := (others => '0');
  signal wr_hold   : unsigned(19 downto 0) := (others => '0');
  signal led_byte  : std_logic_vector(7 downto 0) := (others => '0');

  type ui_state_t is (UI_IDLE, UI_LOAD, UI_CLK_LOW, UI_CLK_HIGH, UI_LATCH_HI);
  signal ui_state  : ui_state_t := UI_IDLE;
  signal ui_div    : natural range 0 to UI_CLK_DIV - 1 := 0;
  signal ui_bit    : natural range 0 to 7 := 7;
  signal ui_shreg  : std_logic_vector(7 downto 0) := (others => '0');
  signal ui_prev   : std_logic_vector(7 downto 0) := (others => '1');
  signal ui_sck_r  : std_logic := '0';
  signal ui_lat_r  : std_logic := '0';
  signal ui_mosi_r : std_logic := '0';

  -- Keep unused monitor inputs observable cleanly without synthesis errors.
  signal unused_clk_pinte : std_logic;

begin
  assert not (ENABLE_SIO2 and ENABLE_RAM and ENABLE_PORT_FE and SIO_BASE_PORT(7 downto 1) = "1111111")
    report "SIO_BASE_PORT collides with RAM port FEh" severity failure;
  assert not (ENABLE_SIO2 and DMA_CTRL_EN and SIO_BASE_PORT(7 downto 2) = "111110")
    report "SIO_BASE_PORT collides with the DMA test ports F8h..FBh" severity failure;

  clk <= clk_100mhz;
  unused_clk_pinte <= to_x01(f_clock) xor to_x01(f_pinte) xor swo_n_i;

  ---------------------------------------------------------------------------
  -- Reset synchronization
  ---------------------------------------------------------------------------
  reset_sync_proc : process (clk)
  begin
    if rising_edge(clk) then
      reset_sync     <= reset_sync(0)     & to_x01(f_reset_n);
      poc_sync       <= poc_sync(0)       & to_x01(f_poc_n);
      slave_clr_sync <= slave_clr_sync(0) & to_x01(f_slave_clr_n);
      pinte_sync     <= pinte_sync(0)     & to_x01(f_pinte);
      bus_rst        <= (not reset_sync(1)) or (not poc_sync(1));
      ram_rst        <= (not reset_sync(1)) or (not poc_sync(1)) or (not slave_clr_sync(1));
    end if;
  end process;

  ---------------------------------------------------------------------------
  -- Bidirectional FPGA IOBUFs (inferred via 'Z' tri-state)
  ---------------------------------------------------------------------------
  f_a     <= f_as_o(15 downto 0) when f_as_oe = '1' else (others => 'Z');
  f_sout  <= f_as_o(16)          when f_as_oe = '1' else 'Z';
  f_sinp  <= f_as_o(17)          when f_as_oe = '1' else 'Z';
  f_smemr <= f_as_o(18)          when f_as_oe = '1' else 'Z';
  f_swo_n <= f_as_o(19)          when f_as_oe = '1' else 'Z';
  f_d     <= f_d_o               when f_d_oe  = '1' else (others => 'Z');
  sim_as_strong <= f_as_oe;
  sim_fd_strong <= f_d_oe;

  a_i       <= to_x01(f_a);
  d_i       <= to_x01(f_d);
  sout_i    <= to_x01(f_sout);
  sinp_i    <= to_x01(f_sinp);
  smemr_i   <= to_x01(f_smemr);
  sinta_i   <= to_x01(f_sinta);
  swo_n_i   <= to_x01(f_swo_n);
  mwrt_i    <= to_x01(f_mwrt);
  phantom_i <= to_x01(f_phantom_n);
  phlda_i   <= to_x01(f_phlda);
  phi_i     <= to_x01(f_phi);
  rdy_i     <= to_x01(f_rdy);
  xrdy_i    <= to_x01(f_xrdy);
  pdbin_i   <= to_x01(f_pdbin);
  pwr_n_i   <= to_x01(f_pwr_n);
  f_ctl_i   <= to_x01(f_psync) & pdbin_i & pwr_n_i;

  ---------------------------------------------------------------------------
  -- Receiver validity guard across 20 ns P_OFF break-before-make gaps
  ---------------------------------------------------------------------------
  rx_guard : process (clk)
  begin
    if rising_edge(clk) then
      bus_rx_pipe <= bus_rx_pipe(1 downto 0) & bus_rx_oe_n_i;
      do_rx_pipe  <= do_rx_pipe(1 downto 0)  & do_rx_oe_n_i;
    end if;
  end process;

  bus_rx_valid <= '1' when (bus_rx_oe_n_i = '0' and bus_rx_pipe = "000") else '0';
  do_rx_valid  <= '1' when (do_rx_oe_n_i  = '0' and do_rx_pipe  = "000") else '0';

  ---------------------------------------------------------------------------
  -- Bus controller + DMA cycle interface
  ---------------------------------------------------------------------------
  u_bus_if : entity work.s100_client_bus_interface
    port map (
      clk            => clk,
      rst            => bus_rst,
      f_phlda        => phlda_i,
      f_phi          => phi_i,
      f_rdy          => rdy_i,
      f_xrdy         => xrdy_i,
      f_ctl_i        => f_ctl_i,
      f_d_i          => d_i,
      f_as_o         => f_as_o,
      f_as_oe        => f_as_oe,
      f_d_o          => f_d_o,
      f_d_oe         => f_d_oe,
      f_ctl_o        => f_ctl_o,
      ls_bus_rx_oe_n => bus_rx_oe_n_i,
      ls_dma_tx_oe_n => ls_dma_tx_oe_n,
      ls_ctl_tx_oe_n => ls_ctl_tx_oe_n,
      ls_do_rx_oe_n  => do_rx_oe_n_i,
      ls_do_tx_oe_n  => ls_do_tx_oe_n,
      ls_di_rx_oe_n  => ls_di_rx_oe_n,
      ls_di_tx_oe_n  => ls_di_tx_oe_n,
      hold_n         => hold_n_i,
      dsb_n          => dsb_n_i,
      cdsb_n         => cdsb_n_i,
      slave_rd_req   => slave_rd_req,
      slave_rdata    => slave_rdata,
      slave_ok       => slave_ok,
      dma_req        => dma_req,
      dma_ready      => dma_ready,
      cyc_req        => cyc_req,
      cyc_wr         => cyc_wr,
      cyc_addr       => cyc_addr,
      cyc_wdata      => cyc_wdata,
      cyc_ack        => cyc_ack,
      cyc_rdata      => cyc_rdata,
      own_code       => open,
      prof_code      => open
    );

  ls_bus_rx_oe_n <= bus_rx_oe_n_i;
  ls_do_rx_oe_n  <= do_rx_oe_n_i;

  -- Dedicated control driver outputs (U12)
  f_psync_o <= f_ctl_o(2);
  f_pdbin_o <= f_ctl_o(1);
  f_pwr_n_o <= f_ctl_o(0);

  -- Active-high gate drive inversion for low-side MOSFETs (Q17..Q20)
  f_dsb_drv  <= not dsb_n_i;
  f_cdsb_drv <= not cdsb_n_i;

  ---------------------------------------------------------------------------
  -- 64 KiB RAM 4A-4 personality
  ---------------------------------------------------------------------------
  -- The PHANTOM* pin stays asynchronous and is synchronized inside the RAM.
  -- The overlay mask is decoded from the boot ROM address synchronizer, so it
  -- is already in clk and must not pass that pin synchronizer.
  ram_phantom_n <= phantom_i;

  gen_ram : if ENABLE_RAM generate
    u_ram : entity work.personality_ram4a4
      generic map (
        ENABLE_PORT_FE => ENABLE_PORT_FE,
        ENABLE_WP_INT  => ENABLE_WP_INT
      )
      port map (
        clk          => clk,
        rst          => ram_rst,
        slave_ok     => slave_ok,
        bus_rx_valid => bus_rx_valid,
        do_rx_valid  => do_rx_valid,
        a_i          => a_i,
        d_i          => d_i,
        smemr_i      => smemr_i,
        sout_i       => sout_i,
        sinp_i       => sinp_i,
        sinta_i      => sinta_i,
        pdbin_i      => pdbin_i,
        pwr_n_i      => pwr_n_i,
        mwrt_i       => mwrt_i,
        phantom_n_i  => ram_phantom_n,
        phantom_ovl_i => rom_phantom_ovl,
        slave_rd_req => ram_rd_req,
        slave_rdata  => ram_rdata,
        int_req      => ram_int_req,
        act_rd       => act_rd,
        act_wr       => act_wr,
        wp_active    => wp_active
      );
  end generate;

  gen_no_ram : if not ENABLE_RAM generate
    ram_rd_req  <= '0';
    ram_rdata   <= (others => '0');
    ram_int_req <= '0';
    act_rd      <= '0';
    act_wr      <= '0';
    wp_active   <= '0';
  end generate;

  ---------------------------------------------------------------------------
  -- Serial personality (IMSAI SIO-2 style USART, channel 1) on J5 "serial v1"
  ---------------------------------------------------------------------------
  gen_sio2 : if ENABLE_SIO2 generate
    u_sio2 : entity work.personality_sio2
      generic map (
        BASE_PORT   => SIO_BASE_PORT,
        BAUD_DIV    => SIO_BAUD_DIV,
        FIFO_DEPTH  => SIO_FIFO_DEPTH,
        CTS_ENABLE  => SIO_CTS_ENABLE,
        INT_LINE    => SIO_INT_LINE,
        INT_ON_RX   => SIO_INT_ON_RX,
        INT_ON_TX   => SIO_INT_ON_TX,
        LED_STRETCH => SIO_LED_STRETCH
      )
      port map (
        clk          => clk,
        rst          => ram_rst,  -- RESET*, POC* and SLAVE_CLR*
        slave_ok     => slave_ok,
        bus_rx_valid => bus_rx_valid,
        do_rx_valid  => do_rx_valid,
        a_i          => a_i,
        d_i          => d_i,
        smemr_i      => smemr_i,
        sout_i       => sout_i,
        sinp_i       => sinp_i,
        sinta_i      => sinta_i,
        pdbin_i      => pdbin_i,
        pwr_n_i      => pwr_n_i,
        slave_rd_req => sio_rd_req,
        slave_rdata  => sio_rdata,
        int_req      => sio_int_req,
        txd1         => sio_txd1,
        rxd1         => sio_rxd1_i,
        rts1_n       => sio_rts1_n,
        cts1_n       => sio_cts1_n_i,
        dsr1_n       => sio_dsr1_n_i,
        led_tx       => sio_led_tx,
        led_rx       => sio_led_rx
      );

    sio_rxd1_i   <= to_x01(exp(1));
    sio_cts1_n_i <= to_x01(exp(3));
    sio_dsr1_n_i <= to_x01(exp(5));

    process (clk)
    begin
      if rising_edge(clk) then
        adp_oe_r <= '1' when (ADP_FORCE_ENABLE and bus_rst = '0') else '0';
      end if;
    end process;
  end generate;

  ---------------------------------------------------------------------------
  -- Boot ROM personality (hex loader overlay selected by PHANTOM*)
  ---------------------------------------------------------------------------
  gen_bootrom : if ENABLE_BOOTROM generate
    u_bootrom : entity work.personality_bootrom
      generic map (
        DRIVE_BUS_PHANTOM => BOOTROM_DRIVE_PHANTOM
      )
      port map (
        clk           => clk,
        rst           => bus_rst,  -- RESET* and POC* only
        slave_ok      => slave_ok,
        bus_rx_valid  => bus_rx_valid,
        do_rx_valid   => do_rx_valid,
        a_i           => a_i,
        d_i           => d_i,
        smemr_i       => smemr_i,
        sout_i        => sout_i,
        sinp_i        => sinp_i,
        sinta_i       => sinta_i,
        pdbin_i       => pdbin_i,
        pwr_n_i       => pwr_n_i,
        phantom_n_i   => phantom_i,
        slave_rd_req  => rom_rd_req,
        slave_rdata   => rom_rdata,
        phantom_ovl   => rom_phantom_ovl,
        phantom_drive => rom_phantom_drive,
        boot_active   => open
      );
  end generate;

  slave_rd_req <= ram_rd_req or sio_rd_req or rom_rd_req or dma_io_rd_req;
  slave_rdata  <= dma_io_rdata when dma_io_rd_req = '1' else
                  sio_rdata    when sio_rd_req    = '1' else
                  rom_rdata    when rom_rd_req    = '1' else
                  ram_rdata;

  ---------------------------------------------------------------------------
  -- Optional I/O-triggered DMA test controller (ports F8h..FBh)
  ---------------------------------------------------------------------------
  gen_dma_ctrl : if DMA_CTRL_EN generate
    -- DMA I/O uses A7..A0 only. Address, data and status pass two-flop
    -- synchronizers into clk. The second stage is an ungated register so
    -- report_cdc sees a chain rather than a look-up table between the flops.
    signal dma_a_meta    : std_logic_vector(7 downto 0) := (others => '0');
    signal dma_a_q       : std_logic_vector(7 downto 0) := (others => '0');
    signal dma_d_meta    : std_logic_vector(7 downto 0) := (others => '0');
    signal dma_d_q       : std_logic_vector(7 downto 0) := (others => '0');
    signal dma_sout_meta : std_logic := '0';
    signal dma_sout_s    : std_logic := '0';
    signal dma_sinp_meta : std_logic := '0';
    signal dma_sinp_s    : std_logic := '0';
    signal dma_pwr_meta  : std_logic := '1';
    signal dma_pwr_s     : std_logic := '1';
    attribute ASYNC_REG of dma_a_meta    : signal is "TRUE";
    attribute ASYNC_REG of dma_a_q       : signal is "TRUE";
    attribute ASYNC_REG of dma_d_meta    : signal is "TRUE";
    attribute ASYNC_REG of dma_d_q       : signal is "TRUE";
    attribute ASYNC_REG of dma_sout_meta : signal is "TRUE";
    attribute ASYNC_REG of dma_sout_s    : signal is "TRUE";
    attribute ASYNC_REG of dma_sinp_meta : signal is "TRUE";
    attribute ASYNC_REG of dma_sinp_s    : signal is "TRUE";
    attribute ASYNC_REG of dma_pwr_meta  : signal is "TRUE";
    attribute ASYNC_REG of dma_pwr_s     : signal is "TRUE";
    attribute DONT_TOUCH of dma_a_meta    : signal is "TRUE";
    attribute DONT_TOUCH of dma_a_q       : signal is "TRUE";
    attribute DONT_TOUCH of dma_d_meta    : signal is "TRUE";
    attribute DONT_TOUCH of dma_d_q       : signal is "TRUE";
    attribute DONT_TOUCH of dma_sout_meta : signal is "TRUE";
    attribute DONT_TOUCH of dma_sout_s    : signal is "TRUE";
    attribute DONT_TOUCH of dma_sinp_meta : signal is "TRUE";
    attribute DONT_TOUCH of dma_sinp_s    : signal is "TRUE";
    attribute DONT_TOUCH of dma_pwr_meta  : signal is "TRUE";
    attribute DONT_TOUCH of dma_pwr_s     : signal is "TRUE";
  begin
    dma_ctrl_proc : process (clk)
    begin
      if rising_edge(clk) then
        dma_pwr_meta <= to_x01(f_pwr_n);
        dma_pwr_s    <= dma_pwr_meta;

        -- Second stages stay ungated. First stages hold while the receiver
        -- is off, matching personality_ram4a4.
        dma_a_q    <= dma_a_meta;
        dma_d_q    <= dma_d_meta;
        dma_sout_s <= dma_sout_meta;
        dma_sinp_s <= dma_sinp_meta;

        -- Address uses a plain clock enable, like personality_ram4a4. Nesting
        -- the sample under slave_ok made Vivado put a hold look-up table in
        -- front of dma_a_meta, and report_cdc then classified that bit as CDC-1.
        if bus_rx_valid = '1' then
          dma_a_meta <= a_i(7 downto 0);
        end if;

        if slave_ok = '0' or bus_rst = '1' then
          dma_sout_meta <= '0';
          dma_sinp_meta <= '0';
        elsif bus_rx_valid = '1' then
          dma_sout_meta <= sout_i;
          dma_sinp_meta <= sinp_i;
        end if;

        if do_rx_valid = '1' then
          dma_d_meta <= d_i;
        end if;

        if bus_rst = '1' then
          dma_req       <= '0';
          cyc_req       <= '0';
          cyc_wr        <= '0';
          cyc_addr      <= (others => '0');
          cyc_wdata     <= (others => '0');
          dma_sm        <= D_IDLE;
          dma_wr_seen   <= '0';
          dma_done_flg  <= '0';
          dma_reg_addr  <= (others => '0');
          dma_reg_wdat  <= (others => '0');
          dma_reg_rdat  <= (others => '0');
        else
          -- Register writes on ports F8h..FBh
          if dma_pwr_s = '1' or dma_sout_s = '0' or slave_ok = '0' then
            dma_wr_seen <= '0';
          elsif slave_ok = '1' and dma_sout_s = '1' and dma_pwr_s = '0' and
                do_rx_valid = '1' and dma_wr_seen = '0' then
            dma_wr_seen <= '1';
            case dma_a_q is
              when x"F8" => dma_reg_addr(7 downto 0)  <= dma_d_q;
              when x"F9" => dma_reg_addr(15 downto 8) <= dma_d_q;
              when x"FA" => dma_reg_wdat              <= dma_d_q;
              when x"FB" =>
                if dma_d_q(1) = '1' and dma_sm = D_IDLE then
                  cyc_wr       <= dma_d_q(0);
                  cyc_addr     <= dma_reg_addr;
                  cyc_wdata    <= dma_reg_wdat;
                  dma_done_flg <= '0';
                  dma_req      <= '1';
                  dma_sm       <= D_WAIT_BUS;
                end if;
              when others => null;
            end case;
          end if;

          case dma_sm is
            when D_IDLE =>
              null;
            when D_WAIT_BUS =>
              if dma_ready = '1' then
                cyc_req <= '1';
                dma_sm  <= D_RUN;
              end if;
            when D_RUN =>
              if cyc_ack = '1' then
                cyc_req      <= '0';
                dma_reg_rdat <= cyc_rdata;
                dma_sm       <= D_DONE_ACK;
              end if;
            when D_DONE_ACK =>
              if cyc_ack = '0' then
                dma_req      <= '0';
                dma_done_flg <= '1';
                dma_sm       <= D_WAIT_SLAVE;
              end if;
            when D_WAIT_SLAVE =>
              if slave_ok = '1' then
                dma_sm <= D_IDLE;
              end if;
          end case;
        end if;
      end if;
    end process;

    dma_io_rd_req <= '1' when (bus_rst = '0' and slave_ok = '1' and dma_sinp_s = '1' and
                               (dma_a_q = x"FA" or dma_a_q = x"FB"))
                     else '0';
    dma_io_rdata <= dma_reg_rdat when dma_a_q = x"FA"
                    else ("000000" & dma_done_flg & dma_req);
  end generate;

  gen_no_dma : if not DMA_CTRL_EN generate
    dma_req       <= '0';
    cyc_req       <= '0';
    cyc_wr        <= '0';
    cyc_addr      <= (others => '0');
    cyc_wdata     <= (others => '0');
    dma_io_rd_req <= '0';
    dma_io_rdata  <= (others => '0');
  end generate;

  ---------------------------------------------------------------------------
  -- Open-collector bus outputs (TN0702N3-G, drive '0' or 'Z')
  ---------------------------------------------------------------------------
  f_rdy         <= 'Z';
  f_xrdy        <= 'Z';
  f_int_n       <= od(ram_int_req);
  f_hold_n      <= od(not hold_n_i);
  f_reset_n     <= 'Z';
  f_slave_clr_n <= 'Z';
  f_poc_n       <= 'Z';

  -- PHANTOM* (Q16, TN0702N3-G pass stage, gate at 3.3 V, source = FPGA net F_PHANTOM* with
  -- RN2 pull-up, drain = bus pin 67): not inverting, '0' on the pin pulls the bus line low,
  -- 'Z' releases it. Pin L1 (XDC port f_phantom_n).
  gen_phantom_drive : if ENABLE_BOOTROM and BOOTROM_DRIVE_PHANTOM generate
    f_phantom_n <= od(rom_phantom_drive);
  end generate;
  gen_no_phantom_drive : if not (ENABLE_BOOTROM and BOOTROM_DRIVE_PHANTOM) generate
    f_phantom_n <= 'Z';
  end generate;

  gen_vi : for i in 0 to 7 generate
    gen_vi_on : if ENABLE_SIO2 and (INT_ON_ANY and i = SIO_INT_LINE) generate
      f_vi_n(i) <= od(sio_int_req(i));
    end generate;
    gen_vi_off : if not (ENABLE_SIO2 and (INT_ON_ANY and i = SIO_INT_LINE)) generate
      f_vi_n(i) <= 'Z';
    end generate;
  end generate;

  ---------------------------------------------------------------------------
  -- Expansion header J5. Profile "serial v1" (s100-j5-serial-adapter/pin-profile.md):
  -- EXP0 TXD1, EXP1 RXD1, EXP2 RTS1_N, EXP3 CTS1_N, EXP5 DSR1_N, EXP6 ADP_OE_N,
  -- EXP7 ADP_INT_N, EXP8 SCL, EXP9 SDA, EXP10 LED_TX, EXP11 LED_RX. Everything else
  -- (EXP4, EXP12..15 reserved) and all pins without the serial personality are Hi-Z.
  -- ADP_OE_N, SCL and SDA are released (Hi-Z, the adapter pull-ups win) unless
  -- ADP_FORCE_ENABLE pulls ADP_OE_N low; I2C ID EEPROM handling is not implemented.
  ---------------------------------------------------------------------------
  gen_exp_sio : if ENABLE_SIO2 generate
    exp(0)  <= sio_txd1;
    exp(1)  <= 'Z';
    exp(2)  <= sio_rts1_n;
    exp(3)  <= 'Z';
    exp(4)  <= 'Z';
    exp(5)  <= 'Z';
    exp(6)  <= '0' when adp_oe_r = '1' else 'Z';
    exp(7)  <= 'Z';
    exp(8)  <= 'Z';
    exp(9)  <= 'Z';
    exp(10) <= sio_led_tx;
    exp(11) <= sio_led_rx;
    exp(15 downto 12) <= (others => 'Z');
  end generate;
  gen_exp_idle : if not ENABLE_SIO2 generate
    exp <= (others => 'Z');
  end generate;

  ---------------------------------------------------------------------------
  -- Heartbeat LED and minimal 74HC595 status LED shift-register driver (U17)
  ---------------------------------------------------------------------------
  led_proc : process (clk)
    variable wr_led : std_logic;
    variable rd_led : std_logic;
  begin
    if rising_edge(clk) then
      heartbeat <= heartbeat + 1;

      if act_rd = '1' then
        rd_hold <= (others => '1');
      elsif rd_hold /= 0 then
        rd_hold <= rd_hold - 1;
      end if;

      if act_wr = '1' then
        wr_hold <= (others => '1');
      elsif wr_hold /= 0 then
        wr_hold <= wr_hold - 1;
      end if;

      wr_led := '1' when wr_hold /= 0 else '0';
      rd_led := '1' when rd_hold /= 0 else '0';

      led_byte <= dma_ready &
                  slave_ok &
                  (not poc_sync(1)) &
                  ram_int_req &
                  wp_active &
                  wr_led &
                  rd_led &
                  pinte_sync(1);
    end if;
  end process;

  ui_shift_proc : process (clk)
  begin
    if rising_edge(clk) then
      if bus_rst = '1' then
        ui_state  <= UI_IDLE;
        ui_div    <= 0;
        ui_bit    <= 7;
        ui_sck_r  <= '0';
        ui_lat_r  <= '0';
        ui_mosi_r <= '0';
        ui_prev   <= (others => '1');
      elsif ui_div /= UI_CLK_DIV - 1 then
        ui_div <= ui_div + 1;
      else
        ui_div <= 0;
        case ui_state is
          when UI_IDLE =>
            ui_sck_r <= '0';
            ui_lat_r <= '0';
            if led_byte /= ui_prev then
              ui_shreg <= led_byte;
              ui_prev  <= led_byte;
              ui_bit   <= 7;
              ui_state <= UI_LOAD;
            end if;

          when UI_LOAD =>
            ui_mosi_r <= ui_shreg(ui_bit);
            ui_sck_r  <= '0';
            ui_state  <= UI_CLK_LOW;

          when UI_CLK_LOW =>
            ui_sck_r <= '1';
            ui_state <= UI_CLK_HIGH;

          when UI_CLK_HIGH =>
            ui_sck_r <= '0';
            if ui_bit = 0 then
              ui_lat_r <= '1';
              ui_state <= UI_LATCH_HI;
            else
              ui_bit   <= ui_bit - 1;
              ui_state <= UI_LOAD;
            end if;

          when UI_LATCH_HI =>
            ui_lat_r <= '0';
            ui_state <= UI_IDLE;
        end case;
      end if;
    end if;
  end process;

  ui_sck   <= ui_sck_r;
  ui_latch <= ui_lat_r;
  ui_mosi  <= ui_mosi_r;

  led <= heartbeat(heartbeat'high) or (unused_clk_pinte and '0');
end architecture rtl;
