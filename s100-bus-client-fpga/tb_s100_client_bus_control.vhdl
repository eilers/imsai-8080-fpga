-------------------------------------------------------------------------------
-- Testbench for s100_client_bus_control.
-- Terms (DMA, DO, DI, RX, TX, OE, HOLD, pHLDA, DSB) are explained in the
-- header of s100_client_bus_control.vhdl.
--
-- A checker process samples the outputs after every rising clock edge and
-- reports any violation of the interlock rules. A stimulus process runs the
-- slave read, the DMA write, the DMA read, and a reset during DMA.
-- The test passes only when no violation occurred and every state was reached.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_s100_client_bus_control is
end entity tb_s100_client_bus_control;

architecture test of tb_s100_client_bus_control is
  constant CLK_PERIOD : time := 10 ns;

  signal clk            : std_logic := '0';
  signal rst            : std_logic := '1';
  signal slave_rd_req   : std_logic := '0';
  signal dma_req        : std_logic := '0';
  signal dma_wr_req     : std_logic := '0';
  signal dma_rd_req     : std_logic := '0';
  signal phlda          : std_logic := '0';

  signal ls_bus_rx_oe_n : std_logic;
  signal ls_dma_tx_oe_n : std_logic;
  signal ls_do_rx_oe_n  : std_logic;
  signal ls_do_tx_oe_n  : std_logic;
  signal ls_di_rx_oe_n  : std_logic;
  signal ls_di_tx_oe_n  : std_logic;
  signal f_a_drive      : std_logic;
  signal f_d_drive      : std_logic;
  signal hold_n         : std_logic;
  signal dma_dsb_n      : std_logic;
  signal state_code     : std_logic_vector(2 downto 0);

  signal error_count : natural := 0;
  signal seen        : std_logic_vector(7 downto 0) := (others => '0');
  signal finished    : boolean := false;
begin
  clk <= not clk after CLK_PERIOD / 2 when not finished else '0';

  dut : entity work.s100_client_bus_control
    port map (
      clk            => clk,
      rst            => rst,
      slave_rd_req   => slave_rd_req,
      dma_req        => dma_req,
      dma_wr_req     => dma_wr_req,
      dma_rd_req     => dma_rd_req,
      phlda          => phlda,
      ls_bus_rx_oe_n => ls_bus_rx_oe_n,
      ls_dma_tx_oe_n => ls_dma_tx_oe_n,
      ls_do_rx_oe_n  => ls_do_rx_oe_n,
      ls_do_tx_oe_n  => ls_do_tx_oe_n,
      ls_di_rx_oe_n  => ls_di_rx_oe_n,
      ls_di_tx_oe_n  => ls_di_tx_oe_n,
      f_a_drive      => f_a_drive,
      f_d_drive      => f_d_drive,
      hold_n         => hold_n,
      dma_dsb_n      => dma_dsb_n,
      state_code     => state_code
    );

  -----------------------------------------------------------------------------
  -- Checker: evaluated after every rising edge (1 ns after the edge, so all
  -- signals of the edge have settled).
  -----------------------------------------------------------------------------
  checker : process
    -- Enable profile: bus_rx, dma_tx, do_rx, do_tx, di_rx, di_tx.
    variable prev_profile : std_logic_vector(5 downto 0) := (others => '1');
    variable cur_profile  : std_logic_vector(5 downto 0);
    constant ALL_OFF      : std_logic_vector(5 downto 0) := (others => '1');
    variable last_active  : std_logic_vector(5 downto 0) := (others => '1');
    variable off_run      : natural := 0;
    variable state_index  : natural;
  begin
    loop
      wait until rising_edge(clk);
      wait for 1 ns;

      cur_profile := ls_bus_rx_oe_n & ls_dma_tx_oe_n & ls_do_rx_oe_n &
                     ls_do_tx_oe_n & ls_di_rx_oe_n & ls_di_tx_oe_n;

      -- Rule 1: no receive and transmit enabled together in one group.
      if ls_bus_rx_oe_n = '0' and ls_dma_tx_oe_n = '0' then
        report "ADDRESS group: receive and transmit enabled together"
          severity error;
        error_count <= error_count + 1;
      end if;
      if ls_do_rx_oe_n = '0' and ls_do_tx_oe_n = '0' then
        report "DO group: receive and transmit enabled together"
          severity error;
        error_count <= error_count + 1;
      end if;
      if ls_di_rx_oe_n = '0' and ls_di_tx_oe_n = '0' then
        report "DI group: receive and transmit enabled together"
          severity error;
        error_count <= error_count + 1;
      end if;

      -- Rule 2: FPGA drives F_A only while the address receiver is off and
      -- the address transmitter is on.
      if f_a_drive = '1' and (ls_bus_rx_oe_n = '0' or ls_dma_tx_oe_n = '1') then
        report "F_A driven while address path is not transmitting"
          severity error;
        error_count <= error_count + 1;
      end if;

      -- Rule 3: FPGA drives F_D only while both data receivers are off and
      -- at least one data transmitter is on.
      if f_d_drive = '1' and (ls_do_rx_oe_n = '0' or ls_di_rx_oe_n = '0') then
        report "F_D driven while a data receiver is enabled"
          severity error;
        error_count <= error_count + 1;
      end if;
      if f_d_drive = '1' and ls_do_tx_oe_n = '1' and ls_di_tx_oe_n = '1' then
        report "F_D driven while no data transmitter is enabled"
          severity error;
        error_count <= error_count + 1;
      end if;

      -- Rule 4: break before make. A change of the enable profile between two
      -- non-idle profiles is not allowed; clocks with all groups disabled
      -- must lie between them.
      if cur_profile /= prev_profile and
         cur_profile /= ALL_OFF and prev_profile /= ALL_OFF then
        report "enable profile changed without a break cycle"
          severity error;
        error_count <= error_count + 1;
      end if;
      prev_profile := cur_profile;

      -- Rule 4b: the break lasts two clocks. A single all-off clock is too
      -- short for the level translators (see header of the controller).
      if cur_profile = ALL_OFF then
        off_run := off_run + 1;
      else
        if off_run = 1 and cur_profile /= last_active then
          report "profile changed after a one-clock break" severity error;
          error_count <= error_count + 1;
        end if;
        last_active := cur_profile;
        off_run := 0;
      end if;

      -- Rule 5: DSB* asserted only together with HOLD*.
      if dma_dsb_n = '0' and hold_n = '1' then
        report "DSB* asserted without HOLD*" severity error;
        error_count <= error_count + 1;
      end if;

      -- Rule 6: DSB* and HOLD* are asserted in every DMA state and in the
      -- break that leads into or out of DMA. In the slave states they are
      -- released.
      if state_code = "100" or state_code = "101" or state_code = "110" then
        if hold_n /= '0' or dma_dsb_n /= '0' then
          report "DMA state without HOLD* or DSB*" severity error;
          error_count <= error_count + 1;
        end if;
      end if;
      if (state_code = "000" or state_code = "001") and
         (hold_n /= '1' or dma_dsb_n /= '1') then
        report "slave state with HOLD* or DSB* asserted" severity error;
        error_count <= error_count + 1;
      end if;

      -- Coverage of all states.
      state_index := to_integer(unsigned(state_code));
      seen(state_index) <= '1';
    end loop;
  end process checker;

  -----------------------------------------------------------------------------
  -- Stimulus
  -----------------------------------------------------------------------------
  stimulus : process
    procedure cycles (n : in natural) is
    begin
      for i in 1 to n loop
        wait until rising_edge(clk);
      end loop;
    end procedure cycles;
  begin
    -- Reset.
    rst <= '1';
    cycles(3);
    rst <= '0';
    cycles(2);

    -- Slave read: the FPGA drives DI0..7 for six clocks.
    slave_rd_req <= '1';
    cycles(6);
    slave_rd_req <= '0';
    cycles(4);

    -- DMA cycles. HOLD* is requested first; the CPU does not grant yet.
    dma_req <= '1';
    cycles(4);
    phlda <= '1';
    cycles(2);

    dma_wr_req <= '1';
    cycles(5);
    dma_wr_req <= '0';
    cycles(3);

    dma_rd_req <= '1';
    cycles(5);
    dma_rd_req <= '0';
    cycles(3);

    dma_req <= '0';
    cycles(3);
    phlda <= '0';
    cycles(4);

    -- Reset in the middle of a DMA write. The card must break before it
    -- listens again.
    dma_req <= '1';
    phlda <= '1';
    cycles(3);
    dma_wr_req <= '1';
    cycles(2);
    rst <= '1';
    cycles(1);
    rst <= '0';
    dma_wr_req <= '0';
    dma_req <= '0';
    phlda <= '0';
    cycles(4);

    finished <= true;
    wait for 1 ns;

    if seen /= "11111111" then
      report "not all states were reached: " & to_string(seen)
        severity error;
    end if;

    if error_count = 0 and seen = "11111111" then
      report "Test passed" severity note;
    else
      report "Test failed" severity error;
    end if;

    wait;
  end process stimulus;
end architecture test;
