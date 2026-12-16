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
-- Stage c timing placeholders (NOT verified against hardware measurements):
--   TI SN74LVC245A (3.3 V, 85 C): tPD = 6.3 ns, tEN = 6.3 ns, tDIS = 7.5 ns
--   (see s100-bus-client/docs/port-plan.md section 8.2).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity ttl_74lvc245a is
  generic (
    T_PD  : time := 0 ns;
    T_EN  : time := 0 ns;
    T_DIS : time := 0 ns
  );
  port (
    dir  : in    std_logic;
    oe_n : in    std_logic;
    a    : inout std_logic_vector(7 downto 0);
    b    : inout std_logic_vector(7 downto 0)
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
  a_dly <= transport a after T_PD;
  b_dly <= transport b after T_PD;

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
end architecture behav;
