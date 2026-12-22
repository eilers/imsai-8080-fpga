-------------------------------------------------------------------------------
-- tb_s100_client_top.vhdl - GHDL bench of the revision 2 client top level.
--
-- CFG selects the personality:
--   RAM     RAM 4A-4 write and read
--   SIO2    serial personality answers its data port
--   BOOTROM boot ROM answers address 0000h, and the RAM stays off in the window
--
-- Abbreviations: FPGA = Field Programmable Gate Array; RAM = random-access
-- memory; SIO-2 = serial personality; GHDL = GNU VHDL simulator.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use work.bootrom_image_pkg.all;

entity tb_s100_client_top is
  generic (
    CFG : string := "RAM"
  );
end entity tb_s100_client_top;

architecture sim of tb_s100_client_top is
  signal clk   : std_logic := '0';
  signal led   : std_logic;
  signal f_a   : std_logic_vector(15 downto 0) := (others => '0');
  signal f_phi, f_phlda, f_clock, f_pinte : std_logic := '0';
  signal f_psync, f_pdbin : std_logic := '0';
  signal f_pwr_n, f_mwrt  : std_logic := '1';
  signal f_sout, f_sinp, f_smemr, f_swo_n : std_logic := '0';
  signal f_sinta : std_logic := '0';
  signal ls_dma_tx_oe_n, ls_do_tx_oe_n, ls_bus_rx_oe_n : std_logic;
  signal ls_di_rx_oe_n, ls_do_rx_oe_n, ls_di_tx_oe_n, ls_ctl_tx_oe_n : std_logic;
  signal ui_sck, ui_latch, ui_mosi : std_logic;
  signal f_d   : std_logic_vector(7 downto 0);
  signal tb_d  : std_logic_vector(7 downto 0) := (others => 'Z');
  signal f_rdy, f_xrdy, f_int_n, f_hold_n : std_logic := 'H';
  signal f_reset_n, f_slave_clr_n, f_poc_n, f_phantom_n : std_logic := '0';
  signal f_vi_n : std_logic_vector(7 downto 0) := (others => 'H');
  signal f_dsb_drv, f_cdsb_drv : std_logic;
  signal f_psync_o, f_pdbin_o, f_pwr_n_o : std_logic;
  signal exp   : std_logic_vector(15 downto 0);
  signal done  : boolean := false;

  function cfg_ram return boolean is begin return CFG = "RAM"; end function;
  function cfg_sio return boolean is begin return CFG = "SIO2"; end function;
  function cfg_rom return boolean is begin return CFG = "BOOTROM"; end function;

  signal ram_rd_req : std_logic;
  signal ram_act_wr : std_logic;
  signal ram_answered : boolean := false;
  signal ram_wrote    : boolean := false;
begin
  clk <= not clk after 5 ns when not done else '0';
  f_d <= tb_d;
  f_sout  <= 'H';
  f_sinp  <= 'H';
  f_smemr <= 'H';
  f_swo_n <= 'H';
  -- Unused J5 inputs stay undriven. Driving them high would hide a missing pull-up.

  dut : entity work.s100_client_main
    generic map (
      ENABLE_PORT_FE => true, ENABLE_WP_INT => true, DMA_CTRL_EN => false,
      ENABLE_RAM => cfg_ram or cfg_rom, ENABLE_SIO2 => cfg_sio, ENABLE_BOOTROM => cfg_rom,
      SIO_BASE_PORT => x"02", SIO_BAUD_DIV => 8, BOOTROM_DRIVE_PHANTOM => cfg_rom
    )
    port map (
      clk_100mhz => clk, led => led,
      f_a => f_a, f_phi => f_phi, f_phlda => f_phlda, f_clock => f_clock,
      f_pinte => f_pinte, f_psync => f_psync, f_pdbin => f_pdbin, f_pwr_n => f_pwr_n,
      f_mwrt => f_mwrt, f_sout => f_sout, f_sinp => f_sinp, f_smemr => f_smemr,
      f_sinta => f_sinta, f_swo_n => f_swo_n,
      ls_dma_tx_oe_n => ls_dma_tx_oe_n, ls_do_tx_oe_n => ls_do_tx_oe_n,
      ls_bus_rx_oe_n => ls_bus_rx_oe_n, ls_di_rx_oe_n => ls_di_rx_oe_n,
      ls_do_rx_oe_n => ls_do_rx_oe_n, ls_di_tx_oe_n => ls_di_tx_oe_n,
      ls_ctl_tx_oe_n => ls_ctl_tx_oe_n,
      ui_sck => ui_sck, ui_latch => ui_latch, ui_mosi => ui_mosi,
      f_d => f_d, f_rdy => f_rdy, f_xrdy => f_xrdy, f_int_n => f_int_n,
      f_hold_n => f_hold_n, f_reset_n => f_reset_n, f_slave_clr_n => f_slave_clr_n,
      f_poc_n => f_poc_n, f_phantom_n => f_phantom_n, f_vi_n => f_vi_n,
      f_dsb_drv => f_dsb_drv, f_cdsb_drv => f_cdsb_drv,
      f_psync_o => f_psync_o, f_pdbin_o => f_pdbin_o, f_pwr_n_o => f_pwr_n_o,
      exp => exp
    );

  ram_rd_req <= <<signal dut.ram_rd_req : std_logic>>;
  ram_act_wr <= <<signal dut.act_wr : std_logic>>;

  ram_mask_mon : process (clk)
  begin
    if rising_edge(clk) then
      if cfg_rom and ram_rd_req = '1' and f_a(15 downto 8) = x"00" then
        ram_answered <= true;
      end if;
      if cfg_rom and ram_act_wr = '1' and f_a(15 downto 8) = x"00" then
        ram_wrote <= true;
      end if;
    end if;
  end process;

  stim : process
    procedure idle is
    begin
      f_psync <= '0';
      f_pdbin <= '0';
      f_pwr_n <= '1';
      f_mwrt  <= '1';
      f_smemr <= '0';
      f_sinp  <= '0';
      f_sout  <= '0';
      f_swo_n <= '1';
      tb_d    <= (others => 'Z');
      wait for 200 ns;
    end procedure;

    procedure mem_write(addr : std_logic_vector(15 downto 0); data : std_logic_vector(7 downto 0)) is
    begin
      f_a     <= addr;
      f_smemr <= '0';
      f_swo_n <= '0';
      f_psync <= '1';
      tb_d    <= x"00";
      wait for 250 ns;
      f_psync <= '0';
      tb_d    <= data;
      f_pwr_n <= '0';
      wait for 200 ns;
      f_mwrt  <= '0';
      wait for 200 ns;
      f_mwrt  <= '1';
      f_pwr_n <= '1';
      wait for 200 ns;
      tb_d    <= (others => 'Z');
      f_swo_n <= '1';
      wait for 200 ns;
    end procedure;

    procedure mem_read(addr : std_logic_vector(15 downto 0); data : out std_logic_vector(7 downto 0)) is
    begin
      f_a     <= addr;
      f_smemr <= '1';
      f_swo_n <= '1';
      f_psync <= '1';
      tb_d    <= x"82";
      wait for 250 ns;
      f_psync <= '0';
      tb_d    <= (others => 'Z');
      f_pdbin <= '1';
      wait for 400 ns;
      assert ls_di_tx_oe_n = '0' report CFG & ": DI driver was not enabled on a selected read" severity failure;
      data := f_d;
      f_pdbin <= '0';
      wait for 200 ns;
      f_smemr <= '0';
      wait for 200 ns;
    end procedure;

    procedure io_read(port_n : std_logic_vector(7 downto 0); data : out std_logic_vector(7 downto 0)) is
    begin
      f_a     <= port_n & port_n;
      f_sinp  <= '1';
      f_smemr <= '0';
      f_psync <= '1';
      tb_d    <= x"42";
      wait for 250 ns;
      f_psync <= '0';
      tb_d    <= (others => 'Z');
      f_pdbin <= '1';
      wait for 400 ns;
      assert ls_di_tx_oe_n = '0' report CFG & ": DI driver was not enabled on a selected I/O read" severity failure;
      data := f_d;
      f_pdbin <= '0';
      wait for 200 ns;
      f_sinp  <= '0';
      wait for 200 ns;
    end procedure;

    variable rd : std_logic_vector(7 downto 0);
  begin
    wait for 100 ns;
    f_reset_n <= '1';
    f_poc_n   <= '1';
    f_slave_clr_n <= '1';
    f_phantom_n   <= 'H';
    wait for 2 us;
    idle;

    if cfg_ram then
      mem_write(x"1234", x"A5");
      mem_read(x"1234", rd);
      assert rd = x"A5" report "RAM: read did not return the written byte" severity failure;
    elsif cfg_sio then
      io_read(x"02", rd);
      assert rd = x"00"
        report "SIO2: empty receive FIFO must return 00h, got " & to_hstring(rd) severity failure;
    elsif cfg_rom then
      mem_read(x"0000", rd);
      assert rd = BOOTROM_IMAGE(0)
        report "BOOTROM: address 0000h did not return the first ROM byte" severity failure;
      mem_write(x"0020", x"99");
      mem_read(x"0020", rd);
      assert rd = BOOTROM_IMAGE(16#20#)
        report "BOOTROM: address 0020h did not return the ROM byte" severity failure;
      wait for 20 ns;
      assert not ram_answered
        report "BOOTROM: RAM answered a boot-window read before the overlay mask"
        severity failure;
      assert not ram_wrote
        report "BOOTROM: RAM wrote a boot-window address before the overlay mask"
        severity failure;
    else
      assert false report "unknown CFG" severity failure;
    end if;

    report "Test passed";
    done <= true;
    finish;
  end process;
end architecture sim;
