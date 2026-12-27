-------------------------------------------------------------------------------
-- Testbench helper: a bus driver (level translator) with propagation delay
-- and separate enable and disable delays.
--
--   d      data input
--   oe_n   output enable, active low
--   q      output, 'Z' while disabled
--   drv    '1' on each bit this model is driving with a strong level
--
-- Typical values (data sheet maxima, 3.3 V / 5 V, 85 C):
--   74LVC245A  T_PD 6.3 ns   T_EN 6.3 ns   T_DIS 7.5 ns
--   74ACT245   T_PD 8 ns     T_EN 11 ns    T_DIS 11 ns
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity tb_tri_buf is
  generic (
    W     : positive := 1;
    T_PD  : time := 6 ns;
    T_EN  : time := 6 ns;
    T_DIS : time := 7 ns
  );
  port (
    d    : in  std_logic_vector(W - 1 downto 0);
    oe_n : in  std_logic;
    q    : out std_logic_vector(W - 1 downto 0);
    drv  : out std_logic_vector(W - 1 downto 0) := (others => '0')
  );
end entity tb_tri_buf;

architecture sim of tb_tri_buf is
  signal d_dly  : std_logic_vector(W - 1 downto 0);
  signal oe_eff : std_logic := '1';

  -- A translator output is a strong level. A weak high from the bus
  -- terminator becomes '1'. A floating input (only possible while the other
  -- side is switching off) is passed on as 'Z'; the testbench rules check that
  -- a transmitter is only enabled while its FPGA driver is on.
  function strong (v : std_logic_vector) return std_logic_vector is
    variable r : std_logic_vector(v'range);
  begin
    for i in v'range loop
      case v(i) is
        when '1' | 'H' => r(i) := '1';
        when '0' | 'L' => r(i) := '0';
        when 'Z'       => r(i) := 'Z';   -- input floats: output stays undecided
        when others    => r(i) := 'X';
      end case;
    end loop;
    return r;
  end function;
begin
  d_dly <= transport d after T_PD;

  process (oe_n)
  begin
    if oe_n = '0' then
      oe_eff <= transport '0' after T_EN;
    else
      oe_eff <= transport '1' after T_DIS;
    end if;
  end process;

  q <= strong(d_dly) when oe_eff = '0' else (others => 'Z');

  -- A flag is set only when this model actually drives a strong level.
  -- An enabled translator whose input is 'Z' leaves that bit released.
  gen_drv : for i in 0 to W - 1 generate
    drv(i) <= '1' when (oe_eff = '0' and
                        (d_dly(i) = '0' or d_dly(i) = '1' or d_dly(i) = 'L' or
                         d_dly(i) = 'H' or d_dly(i) = 'X')) else '0';
  end generate;
end architecture sim;
