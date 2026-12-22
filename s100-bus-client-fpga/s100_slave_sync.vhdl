-------------------------------------------------------------------------------
-- s100_slave_sync.vhdl - slave-side bus input capture shared by the I/O and
-- ROM personalities (personality_sio2, personality_bootrom).
--
-- Same capture rules as personality_ram4a4 (which keeps its own copy so the RAM
-- personality stays untouched): address and status are sampled only while the
-- A/S receivers are enabled and settled (bus_rx_valid), data only while the DO
-- receiver is (do_rx_valid), so the 20 ns break-before-make window never feeds
-- 'X' into the synchronizers. Address, data and status each pass a two-stage
-- synchronizer, so a_q is valid in the same clock as smemr_s / sinp_s / sout_s.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity s100_slave_sync is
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
    phantom_n_i : in  std_logic;

    a_q       : out std_logic_vector(15 downto 0);
    d_q       : out std_logic_vector(7 downto 0);
    smemr_s   : out std_logic;
    sout_s    : out std_logic;
    sinp_s    : out std_logic;
    sinta_s   : out std_logic;
    pdbin_s   : out std_logic;
    pwr_s     : out std_logic;     -- pWR*, '0' = write strobe active
    phantom_s : out std_logic      -- PHANTOM*, '0' = asserted
  );
end entity s100_slave_sync;

architecture rtl of s100_slave_sync is
  signal a_m      : std_logic_vector(15 downto 0) := (others => '0');
  signal a_r      : std_logic_vector(15 downto 0) := (others => '0');
  signal d_m      : std_logic_vector(7 downto 0)  := (others => '0');
  signal d_r      : std_logic_vector(7 downto 0)  := (others => '0');
  signal smemr_m, smemr_r : std_logic := '0';
  signal sout_m,  sout_r  : std_logic := '0';
  signal sinp_m,  sinp_r  : std_logic := '0';
  signal sinta_m, sinta_r : std_logic := '0';
  signal pdbin_m, pdbin_r : std_logic := '0';
  signal pwr_m,   pwr_r   : std_logic := '1';
  signal phan_m,  phan_r  : std_logic := '1';
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of a_m     : signal is "TRUE";
  attribute ASYNC_REG of a_r     : signal is "TRUE";
  attribute ASYNC_REG of d_m     : signal is "TRUE";
  attribute ASYNC_REG of d_r     : signal is "TRUE";
  attribute ASYNC_REG of smemr_m : signal is "TRUE";
  attribute ASYNC_REG of smemr_r : signal is "TRUE";
  attribute ASYNC_REG of sout_m  : signal is "TRUE";
  attribute ASYNC_REG of sout_r  : signal is "TRUE";
  attribute ASYNC_REG of sinp_m  : signal is "TRUE";
  attribute ASYNC_REG of sinp_r  : signal is "TRUE";
  attribute ASYNC_REG of sinta_m : signal is "TRUE";
  attribute ASYNC_REG of sinta_r : signal is "TRUE";
  attribute ASYNC_REG of pdbin_m : signal is "TRUE";
  attribute ASYNC_REG of pdbin_r : signal is "TRUE";
  attribute ASYNC_REG of pwr_m   : signal is "TRUE";
  attribute ASYNC_REG of pwr_r   : signal is "TRUE";
  attribute ASYNC_REG of phan_m  : signal is "TRUE";
  attribute ASYNC_REG of phan_r  : signal is "TRUE";
  attribute DONT_TOUCH : string;
  attribute DONT_TOUCH of a_m     : signal is "TRUE";
  attribute DONT_TOUCH of a_r     : signal is "TRUE";
  attribute DONT_TOUCH of d_m     : signal is "TRUE";
  attribute DONT_TOUCH of d_r     : signal is "TRUE";
  attribute DONT_TOUCH of smemr_m : signal is "TRUE";
  attribute DONT_TOUCH of smemr_r : signal is "TRUE";
  attribute DONT_TOUCH of sout_m  : signal is "TRUE";
  attribute DONT_TOUCH of sout_r  : signal is "TRUE";
  attribute DONT_TOUCH of sinp_m  : signal is "TRUE";
  attribute DONT_TOUCH of sinp_r  : signal is "TRUE";
  attribute DONT_TOUCH of sinta_m : signal is "TRUE";
  attribute DONT_TOUCH of sinta_r : signal is "TRUE";
  attribute DONT_TOUCH of pdbin_m : signal is "TRUE";
  attribute DONT_TOUCH of pdbin_r : signal is "TRUE";
  attribute DONT_TOUCH of pwr_m   : signal is "TRUE";
  attribute DONT_TOUCH of pwr_r   : signal is "TRUE";
  attribute DONT_TOUCH of phan_m  : signal is "TRUE";
  attribute DONT_TOUCH of phan_r  : signal is "TRUE";
begin
  process (clk)
  begin
    if rising_edge(clk) then
      pdbin_m <= pdbin_i;      pdbin_r <= pdbin_m;
      pwr_m   <= pwr_n_i;      pwr_r   <= pwr_m;
      phan_m  <= phantom_n_i;  phan_r  <= phan_m;

      -- Second stages are plain registers. A clock enable on the second flop
      -- made Vivado insert a LUT between the stages, and report_cdc then
      -- classified the first flop as CDC-1.
      a_r <= a_m;
      d_r <= d_m;
      if bus_rx_valid = '1' then
        a_m <= a_i;
      end if;
      if do_rx_valid = '1' then
        d_m <= d_i;
      end if;

      if slave_ok = '0' or rst = '1' then
        smemr_m <= '0'; smemr_r <= '0';
        sout_m  <= '0'; sout_r  <= '0';
        sinp_m  <= '0'; sinp_r  <= '0';
        sinta_m <= '0'; sinta_r <= '0';
      else
        smemr_r <= smemr_m;
        sout_r  <= sout_m;
        sinp_r  <= sinp_m;
        sinta_r <= sinta_m;
        if bus_rx_valid = '1' then
          smemr_m <= smemr_i;
          sout_m  <= sout_i;
          sinp_m  <= sinp_i;
          sinta_m <= sinta_i;
        end if;
      end if;
    end if;
  end process;

  a_q       <= a_r;
  d_q       <= d_r;
  smemr_s   <= smemr_r;
  sout_s    <= sout_r;
  sinp_s    <= sinp_r;
  sinta_s   <= sinta_r;
  pdbin_s   <= pdbin_r;
  pwr_s     <= pwr_r;
  phantom_s <= phan_r;
end architecture rtl;
