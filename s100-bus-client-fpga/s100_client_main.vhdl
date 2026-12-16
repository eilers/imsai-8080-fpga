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
    UI_CLK_DIV     : positive := 20  -- 100 MHz / (2*UI_CLK_DIV) = 2.5 MHz 74HC595 clock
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

    -- 3.3 V expansion header J5 (16 pins, unassigned in RAM 4A-4 personality)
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
  signal bus_rst        : std_logic := '1';
  signal ram_rst        : std_logic := '1';

  -- Internal bus interface signals.
  signal f_ctl_i   : std_logic_vector(2 downto 0);
  signal f_ctl_o   : std_logic_vector(2 downto 0);
  signal f_as_o    : std_logic_vector(19 downto 0);
  signal f_as_oe   : std_logic;
  signal f_d_o     : std_logic_vector(7 downto 0);
  signal f_d_oe    : std_logic;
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

  -- Combined slave read mux (RAM / port FEh + optional DMA status port FAh/FBh).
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
  signal dma_a_q      : std_logic_vector(15 downto 0) := (others => '0');
  signal dma_d_q      : std_logic_vector(7 downto 0)  := (others => '0');
  signal dma_sout_s   : std_logic_vector(1 downto 0)  := "00";
  signal dma_sinp_s   : std_logic_vector(1 downto 0)  := "00";
  signal dma_pwr_s    : std_logic_vector(1 downto 0)  := "11";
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
      phantom_n_i  => phantom_i,
      slave_rd_req => ram_rd_req,
      slave_rdata  => ram_rdata,
      int_req      => ram_int_req,
      act_rd       => act_rd,
      act_wr       => act_wr,
      wp_active    => wp_active
    );

  slave_rd_req <= ram_rd_req or dma_io_rd_req;
  slave_rdata  <= dma_io_rdata when dma_io_rd_req = '1' else ram_rdata;

  ---------------------------------------------------------------------------
  -- Optional I/O-triggered DMA test controller (ports F8h..FBh)
  ---------------------------------------------------------------------------
  gen_dma_ctrl : if DMA_CTRL_EN generate
    dma_ctrl_proc : process (clk)
    begin
      if rising_edge(clk) then
        dma_pwr_s <= dma_pwr_s(0) & to_x01(f_pwr_n);

        if slave_ok = '0' or bus_rst = '1' then
          dma_sout_s <= "00";
          dma_sinp_s <= "00";
        elsif bus_rx_valid = '1' then
          dma_a_q    <= a_i;
          dma_sout_s <= dma_sout_s(0) & sout_i;
          dma_sinp_s <= dma_sinp_s(0) & sinp_i;
        end if;

        if do_rx_valid = '1' then
          dma_d_q <= d_i;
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
          if dma_pwr_s(1) = '1' or dma_sout_s(1) = '0' or slave_ok = '0' then
            dma_wr_seen <= '0';
          elsif slave_ok = '1' and dma_sout_s(1) = '1' and dma_pwr_s(1) = '0' and
                do_rx_valid = '1' and dma_wr_seen = '0' then
            dma_wr_seen <= '1';
            case dma_a_q(7 downto 0) is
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

    dma_io_rd_req <= '1' when (bus_rst = '0' and slave_ok = '1' and dma_sinp_s(1) = '1' and
                               (dma_a_q(7 downto 0) = x"FA" or dma_a_q(7 downto 0) = x"FB"))
                     else '0';
    dma_io_rdata <= dma_reg_rdat when dma_a_q(7 downto 0) = x"FA"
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
  f_phantom_n   <= 'Z';
  f_vi_n        <= (others => 'Z');

  ---------------------------------------------------------------------------
  -- Expansion header J5 (unassigned in RAM 4A-4 personality)
  ---------------------------------------------------------------------------
  exp <= (others => 'Z');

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
                  (not to_x01(f_poc_n)) &
                  ram_int_req &
                  wp_active &
                  wr_led &
                  rd_led &
                  to_x01(f_pinte);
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
