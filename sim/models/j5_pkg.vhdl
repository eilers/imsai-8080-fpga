-------------------------------------------------------------------------------
-- j5_pkg.vhdl - Resolution for the J5 connector and FPGA-side expansion nets.
--
-- std_logic resolves two '1' drivers to '1', so a same-level fight does not
-- change the net and no check sees it. This resolution returns 'X' when two
-- or more strong drivers are present, at the same level or at opposite levels.
-- A weak pull-up or pull-down is not a strong driver.
--
-- Abbreviations: J5 = client expansion header.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

package j5_pkg is
  function j5_resolved(v : std_ulogic_vector) return std_ulogic;
  subtype j5_logic is j5_resolved std_ulogic;
  type j5_logic_vector is array (natural range <>) of j5_logic;
  function to_j5(v : std_logic_vector) return j5_logic_vector;
  function to_slv(v : j5_logic_vector) return std_logic_vector;
end package j5_pkg;

package body j5_pkg is
  function j5_resolved(v : std_ulogic_vector) return std_ulogic is
    variable strong_n : natural := 0;
    variable strong_v : std_logic := 'Z';
    variable weak_v   : std_logic := 'Z';
  begin
    for i in v'range loop
      if v(i) = '0' or v(i) = '1' or v(i) = 'X' then
        strong_n := strong_n + 1;
        if strong_n = 1 then
          strong_v := v(i);
        elsif v(i) /= strong_v then
          strong_v := 'X';
        end if;
      elsif v(i) = 'H' then
        if weak_v = 'L' then
          weak_v := 'W';
        elsif weak_v = 'Z' then
          weak_v := 'H';
        end if;
      elsif v(i) = 'L' then
        if weak_v = 'H' then
          weak_v := 'W';
        elsif weak_v = 'Z' then
          weak_v := 'L';
        end if;
      elsif v(i) = 'W' then
        weak_v := 'W';
      elsif v(i) = 'U' then
        return 'U';
      end if;
    end loop;
    if strong_n > 1 then
      return 'X';
    elsif strong_n = 1 then
      return strong_v;
    else
      return weak_v;
    end if;
  end function;

  function to_j5(v : std_logic_vector) return j5_logic_vector is
    variable r : j5_logic_vector(v'range);
  begin
    for i in v'range loop
      r(i) := v(i);
    end loop;
    return r;
  end function;

  function to_slv(v : j5_logic_vector) return std_logic_vector is
    variable r : std_logic_vector(v'range);
  begin
    for i in v'range loop
      r(i) := v(i);
    end loop;
    return r;
  end function;
end package body j5_pkg;
