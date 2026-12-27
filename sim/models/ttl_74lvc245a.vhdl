-------------------------------------------------------------------------------
-- ttl_74lvc245a.vhdl - Behavioural and optional timing model for 74LVC245A
-- (3.3 V octal bus transceiver with 5 V tolerant inputs and 3-state outputs).
--
-- Pin convention matches KiCad symbol 74xx:74HC245:
--   dir  (pin 1)  : '1' = A -> B, '0' = B -> A
--   oe_n (pin 19) : active-low output enable
--   a    (pins 2..9)   : A0..A7
--   b    (pins 18..11) : B0..B7
--
-- Stage c timing: the board generator passes T_PD/T_EN/T_DIS from
-- s100_timing_pkg (TI SN74LVC245A data sheet min/typ/max, not verified on
-- hardware). T_EXT_AB/T_EXT_BA add the FPGA pad buffer delay per bit.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity ttl_74lvc245a is
  generic (
    T_PD  : time := 0 ns;
    T_EN  : time := 0 ns;
    T_DIS : time := 0 ns;
    -- Extra per-bit delay in each direction on top of T_PD, used by the board
    -- generator for the FPGA pad buffers on inout FPGA pins.
    T_EXT_AB : time_vector(7 downto 0) := (others => 0 ns);
    T_EXT_BA : time_vector(7 downto 0) := (others => 0 ns)
  );
  port (
    dir  : in    std_logic;
    oe_n : in    std_logic;
    a    : inout std_logic_vector(7 downto 0);
    b    : inout std_logic_vector(7 downto 0);
    -- '1' while this model strongly drives that pin. Defaulted so older
    -- instantiations stay valid. Used by the driver-count monitors.
    a_drv : out std_logic_vector(7 downto 0) := (others => '0');
    b_drv : out std_logic_vector(7 downto 0) := (others => '0')
  );
end entity ttl_74lvc245a;

architecture behav of ttl_74lvc245a is
  signal a_dly  : std_logic_vector(7 downto 0);
  signal b_dly  : std_logic_vector(7 downto 0);
  signal oe_eff : std_logic := '1';
  signal dir_x  : std_logic;

  function to_strong(v : std_logic_vector) return std_logic_vector is
    variable r : std_logic_vector(v'range);
  begin
    for i in v'range loop
      case v(i) is
        when '1' | 'H' => r(i) := '1';
        when '0' | 'L' => r(i) := '0';
        when 'Z'       => r(i) := 'Z';
        when others    => r(i) := 'X';
      end case;
    end loop;
    return r;
  end function;
begin
  dir_x <= to_x01(dir);
  gen_dly : for i in 0 to 7 generate
    a_dly(i) <= transport a(i) after T_PD + T_EXT_AB(i);
    b_dly(i) <= transport b(i) after T_PD + T_EXT_BA(i);
  end generate;

  oe_proc : process (oe_n)
  begin
    if to_x01(oe_n) = '0' then
      oe_eff <= transport '0' after T_EN;
    else
      oe_eff <= transport '1' after T_DIS;
    end if;
  end process;

  b <= to_strong(a_dly) when (oe_eff = '0' and dir_x = '1') else (others => 'Z');
  a <= to_strong(b_dly) when (oe_eff = '0' and dir_x = '0') else (others => 'Z');
  -- A flag is set only when this model actually drives a strong level.
  -- An enabled translator whose input is 'Z' leaves the output released.
  gen_drv : for i in 0 to 7 generate
    b_drv(i) <= '1' when (oe_eff = '0' and dir_x = '1' and
                          (a_dly(i) = '0' or a_dly(i) = '1' or a_dly(i) = 'L' or
                           a_dly(i) = 'H' or a_dly(i) = 'X')) else '0';
    a_drv(i) <= '1' when (oe_eff = '0' and dir_x = '0' and
                          (b_dly(i) = '0' or b_dly(i) = '1' or b_dly(i) = 'L' or
                           b_dly(i) = 'H' or b_dly(i) = 'X')) else '0';
  end generate;
end architecture behav;
