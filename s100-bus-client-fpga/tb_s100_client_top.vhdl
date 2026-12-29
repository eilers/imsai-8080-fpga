-------------------------------------------------------------------------------
-- tb_s100_client_top.vhdl - GHDL bench of the revision 2 client top level.
--
-- CFG selects the personality:
--   RAM     RAM 4A-4 write, read, port FEh write protection, INT*, RESET*,
--           unanswered INP FEh, bank 15 / block 63, and PHANTOM* with a
--           protected block
--   SIO2    serial personality answers its data port
--   BOOTROM boot ROM answers address 0000h. The overlay checks park the pad
--           address at 0100h, outside the window, until PHANTOM* is released,
--           then step into the window. The RAM must not answer or write that
--           window cycle, even though this FPGA still drives PHANTOM*.
--
-- Abbreviations: FPGA = Field Programmable Gate Array; RAM = random-access
-- memory; ROM = read-only memory; SIO-2 = serial personality; GHDL = GNU VHDL
-- simulator; PHANTOM* = the S-100 line that disables RAM so the boot ROM can
-- answer, active low; MWRT = memory-write strobe, active high; INT* =
-- interrupt request, active low.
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
  signal f_pwr_n          : std_logic := '1';
  signal f_mwrt           : std_logic;  -- CP-A model: high when pWR* is low and sOUT is low
  signal mwrt_suppress    : std_logic := '0';  -- window write holds MWRT until the delayed pulse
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
  signal ram_a_q    : std_logic_vector(15 downto 0) := (others => '0');
  signal ram_answered : boolean := false;
  signal ram_wrote    : boolean := false;
begin
  clk <= not clk after 5 ns when not done else '0';
  f_d <= tb_d;
  f_sout  <= 'H';
  f_sinp  <= 'H';
  f_smemr <= 'H';
  f_swo_n <= 'H';
  -- Open-collector INT* needs a pull-up. The initial 'H' on the signal is not a driver.
  f_int_n <= 'H';
  -- CP-A Rev.4: MWRT is high only while pWR* is low and sOUT is low.
  f_mwrt <= '1' when mwrt_suppress = '0' and to_x01(f_pwr_n) = '0' and to_x01(f_sout) = '0'
            else '0';
  -- Unused J5 inputs stay undriven. Driving them high would hide a missing pull-up.

  dut : entity work.s100_client_main
    generic map (
      ENABLE_PORT_FE => true, ENABLE_WP_INT => true, DMA_CTRL_EN => false,
      ENABLE_RAM => true, ENABLE_SIO2 => cfg_sio, ENABLE_BOOTROM => cfg_rom,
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

  -- The RAM personality stays enabled in every configuration of this bench so
  -- the synchronized address a_q can be named. GHDL does not resolve that
  -- external name from inside a generate statement.
  ram_a_q <= <<signal dut.gen_ram.u_ram.a_q : std_logic_vector(15 downto 0)>>;

  -- Watch the RAM request for the whole cycle, not only on the rising clock.
  -- The window is the synchronized RAM address a_q, not the raw pad f_a.
  -- The overlay mask is combinational from the boot ROM address, so it settles
  -- in the same timestep. Wait 1 fs before judging, so that settle is not
  -- counted as a RAM answer. A real request stays high for clocks.
  ram_mask_mon : process
  begin
    wait on ram_rd_req, ram_act_wr, ram_a_q;
    wait for 1 fs;
    if cfg_rom and ram_a_q(15 downto 8) = x"00" then
      if ram_rd_req = '1' then
        ram_answered <= true;
      end if;
      if ram_act_wr = '1' then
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
      mwrt_suppress <= '0';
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
      wait for 400 ns;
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

    -- Leave the boot window so PHANTOM* is released and the RAM pin
    -- synchronizer sees the line high. A later step into the window then
    -- reaches the RAM before that pin synchronizer can clear again.
    procedure park_outside_window is
    begin
      idle;
      f_a <= x"0100";
      wait for 300 ns;
      assert f_phantom_n /= '0'
        report "BOOTROM: PHANTOM* stayed low at address 0100h"
        severity failure;
    end procedure;

    -- Write that steps from 0100h into the window and raises MWRT before the
    -- PHANTOM* pin synchronizer can hide a missing overlay mask.
    procedure window_write_from_outside(data : std_logic_vector(7 downto 0)) is
    begin
      park_outside_window;
      f_a     <= x"0100";
      mwrt_suppress <= '1';
      f_smemr <= '0';
      f_swo_n <= '0';
      f_psync <= '1';
      tb_d    <= x"00";
      wait for 250 ns;
      f_psync <= '0';
      tb_d    <= data;
      f_pwr_n <= '0';
      wait for 200 ns;
      -- Raise MWRT while the address is still 0100h, then step into the window
      -- before the write decision. The decision then lands while the PHANTOM*
      -- pin synchronizer still sees the released line. MWRT is active high.
      mwrt_suppress <= '0';
      wait for 10 ns;
      f_a    <= x"0020";
      wait for 80 ns;
      f_pwr_n <= '1';
      wait for 200 ns;
      tb_d    <= (others => 'Z');
      f_swo_n <= '1';
      wait for 200 ns;
    end procedure;

    procedure io_write(port_n : std_logic_vector(7 downto 0); data : std_logic_vector(7 downto 0)) is
    begin
      f_a     <= port_n & port_n;
      f_smemr <= '0';
      f_sinp  <= '0';
      f_sout  <= '1';
      f_swo_n <= '0';
      f_psync <= '1';
      tb_d    <= x"10";
      wait for 250 ns;
      f_psync <= '0';
      tb_d    <= data;
      f_pwr_n <= '0';
      for i in 1 to 40 loop
        wait for 10 ns;
        assert f_mwrt = '0'
          report CFG & ": MWRT rose during an I/O write" severity failure;
      end loop;
      f_pwr_n <= '1';
      wait for 200 ns;
      tb_d    <= (others => 'Z');
      f_sout  <= '0';
      f_swo_n <= '1';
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

    -- INP FEh while the port is not selected must leave the DI driver off.
    procedure io_read_silent(port_n : std_logic_vector(7 downto 0)) is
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
      for i in 1 to 40 loop
        wait for 10 ns;
        assert ls_di_tx_oe_n = '1'
          report CFG & ": DI driver enabled on an unanswered I/O read" severity failure;
      end loop;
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

      io_read_silent(x"FE");

      -- OUT FEh must not raise MWRT, so RAM at the I/O address FEFEh stays intact.
      mem_write(x"FEFE", x"5A");
      io_write(x"FE", x"06");
      mem_read(x"FEFE", rd);
      assert rd = x"5A"
        report "RAM: OUT FEh wrote RAM at FEFEh, got " & to_hstring(rd) severity failure;
      io_write(x"FE", x"05"); -- undo the protect of block 1 from that OUT

      -- Block 1 is 0400h..07FFh. OUT FEh 06h protects it (D7..D2 = 1, D1 D0 = 10).
      mem_write(x"0410", x"5A");
      io_write(x"FE", x"06");
      mem_write(x"0410", x"33");
      assert to_x01(f_int_n) = '0'
        report "RAM: write-protect violation did not pull INT*" severity failure;
      mem_read(x"0410", rd);
      assert rd = x"5A"
        report "RAM: protected block was overwritten, got " & to_hstring(rd) severity failure;
      mem_write(x"0010", x"11");
      mem_read(x"0010", rd);
      assert rd = x"11"
        report "RAM: neighbour block 0 was not writable while block 1 was protected"
        severity failure;

      io_write(x"FE", x"03"); -- select bank 0
      io_read(x"FE", rd);
      assert rd = x"0D"
        report "RAM: INP FEh expected 0Dh (block 1 protected), got " & to_hstring(rd)
        severity failure;
      io_read_silent(x"FE");

      io_write(x"FE", x"05"); -- unprotect block 1
      io_write(x"FE", x"03");
      io_read(x"FE", rd);
      assert rd = x"0F"
        report "RAM: INP FEh expected 0Fh after unprotect, got " & to_hstring(rd)
        severity failure;
      io_write(x"FE", x"00"); -- clear write-protect interrupt
      wait for 200 ns;
      assert to_x01(f_int_n) = '1'
        report "RAM: INT* stayed low after OUT FEh function 00" severity failure;
      mem_write(x"0410", x"77");
      mem_read(x"0410", rd);
      assert rd = x"77"
        report "RAM: write after unprotect failed, got " & to_hstring(rd) severity failure;

      -- Bank 15 / block 63: FFFFh is A15..A10 = 63. Protect FEh, select F3h, status F7h.
      mem_write(x"FFFF", x"A1");
      io_write(x"FE", x"FE"); -- protect block 63
      mem_write(x"FFFF", x"00");
      assert to_x01(f_int_n) = '0'
        report "RAM: block 63 write-protect violation did not pull INT*" severity failure;
      mem_read(x"FFFF", rd);
      assert rd = x"A1"
        report "RAM: protected block 63 was overwritten, got " & to_hstring(rd)
        severity failure;
      io_write(x"FE", x"F3"); -- select bank 15
      io_read(x"FE", rd);
      assert rd = x"F7"
        report "RAM: INP FEh expected F7h (bank 15, block 63 protected), got " &
               to_hstring(rd)
        severity failure;
      io_write(x"FE", x"FD"); -- unprotect block 63
      mem_write(x"FFFF", x"B2");
      mem_read(x"FFFF", rd);
      assert rd = x"B2"
        report "RAM: write after unprotect of block 63 failed, got " & to_hstring(rd)
        severity failure;
      io_write(x"FE", x"00");
      wait for 200 ns;
      assert to_x01(f_int_n) = '1'
        report "RAM: INT* not cleared after block 63 checks" severity failure;

      -- 2000h is block 8. A protected write while PHANTOM* is low must not set INT*.
      mem_write(x"2000", x"77");
      io_write(x"FE", x"22"); -- protect block 8
      f_phantom_n <= '0';
      wait for 200 ns;
      mem_write(x"2000", x"88");
      assert to_x01(f_int_n) = '1'
        report "RAM: PHANTOM* write into a protected block pulled INT*" severity failure;
      f_phantom_n <= 'H';
      wait for 200 ns;
      mem_read(x"2000", rd);
      assert rd = x"77"
        report "RAM: protected PHANTOM* write changed 2000h, got " & to_hstring(rd)
        severity failure;
      mem_write(x"2000", x"88");
      assert to_x01(f_int_n) = '0'
        report "RAM: protected write after PHANTOM* release did not pull INT*"
        severity failure;
      mem_read(x"2000", rd);
      assert rd = x"77"
        report "RAM: protected write after PHANTOM* release changed 2000h, got " &
               to_hstring(rd)
        severity failure;
      io_write(x"FE", x"21"); -- unprotect block 8
      io_write(x"FE", x"00");
      wait for 200 ns;
      assert to_x01(f_int_n) = '1'
        report "RAM: INT* not cleared after protected PHANTOM* checks" severity failure;

      io_write(x"FE", x"06");
      mem_write(x"0410", x"88");
      assert to_x01(f_int_n) = '0'
        report "RAM: second write-protect violation did not pull INT*" severity failure;
      f_slave_clr_n <= '0';
      wait for 200 ns;
      f_slave_clr_n <= '1';
      wait for 400 ns;
      assert to_x01(f_int_n) = '1'
        report "RAM: INT* not cleared by SLAVE_CLR*" severity failure;
      mem_read(x"0410", rd);
      assert rd = x"77"
        report "RAM: SLAVE_CLR* changed protected RAM content, got " & to_hstring(rd)
        severity failure;
      mem_write(x"0410", x"99");
      mem_read(x"0410", rd);
      assert rd = x"99"
        report "RAM: write after SLAVE_CLR* failed, protection was not cleared, got " &
               to_hstring(rd)
        severity failure;

      io_write(x"FE", x"06");
      mem_write(x"0410", x"AA");
      assert to_x01(f_int_n) = '0'
        report "RAM: write-protect violation before RESET* did not pull INT*"
        severity failure;
      f_reset_n <= '0';
      wait for 200 ns;
      f_reset_n <= '1';
      wait for 400 ns;
      assert to_x01(f_int_n) = '1'
        report "RAM: INT* not cleared by RESET*" severity failure;
      mem_read(x"0410", rd);
      assert rd = x"99"
        report "RAM: RESET* changed protected RAM content, got " & to_hstring(rd)
        severity failure;
      mem_write(x"0410", x"BB");
      mem_read(x"0410", rd);
      assert rd = x"BB"
        report "RAM: write after RESET* failed, protection was not cleared, got " &
               to_hstring(rd)
        severity failure;
      io_read_silent(x"FE");
    elsif cfg_sio then
      io_read(x"02", rd);
      assert rd = x"00"
        report "SIO2: empty receive FIFO must return 00h, got " & to_hstring(rd) severity failure;
    elsif cfg_rom then
      mem_read(x"0000", rd);
      assert rd = BOOTROM_IMAGE(0)
        report "BOOTROM: address 0000h did not return the first ROM byte" severity failure;
      park_outside_window;
      mem_read(x"0020", rd);
      assert rd = BOOTROM_IMAGE(16#20#)
        report "BOOTROM: address 0020h did not return the ROM byte" severity failure;
      window_write_from_outside(x"99");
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
