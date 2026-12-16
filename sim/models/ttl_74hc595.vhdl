-------------------------------------------------------------------------------
-- ttl_74hc595.vhdl - Behavioural model for 74HC595 8-bit shift register with
-- output storage latch (drives the 8 status LEDs on client rev 2).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity ttl_74hc595 is
  port (
    ser     : in  std_logic;
    srclk   : in  std_logic;
    srclr_n : in  std_logic;
    rclk    : in  std_logic;
    oe_n    : in  std_logic;
    q       : out std_logic_vector(7 downto 0);
    qh_p    : out std_logic
  );
end entity ttl_74hc595;

architecture behav of ttl_74hc595 is
  signal shift_r : std_logic_vector(7 downto 0) := (others => '0');
  signal latch_r : std_logic_vector(7 downto 0) := (others => '0');
begin
  shift_proc : process (srclk, srclr_n)
  begin
    if to_x01(srclr_n) = '0' then
      shift_r <= (others => '0');
    elsif rising_edge(srclk) then
      shift_r <= shift_r(6 downto 0) & to_x01(ser);
    end if;
  end process;

  latch_proc : process (rclk)
  begin
    if rising_edge(rclk) then
      latch_r <= shift_r;
    end if;
  end process;

  q    <= latch_r when to_x01(oe_n) = '0' else (others => 'Z');
  qh_p <= shift_r(7);
end architecture behav;
