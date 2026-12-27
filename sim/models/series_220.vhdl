-------------------------------------------------------------------------------
-- series_220.vhdl - Digital model of a 220 ohm series resistor.
--
-- A strong level on one side appears on the other after 1 ps. A released
-- side stays released. Two strong drivers resolve to 'X', including when
-- both sides drive the same level. The J5 nets use j5_logic, whose
-- resolution returns 'X' for two strong drivers, so a same-level fight
-- changes the net and wakes this model.
--
-- When both sides have an external driver, this model keeps driving both
-- sides with a strong level. Each net then has two strong drivers and stays
-- 'X' for the whole fight, including a same-level fight and an
-- opposite-level fight. An 'X' that this model itself caused is not copied
-- back as a new fight. The delay breaks the combinational loop of the two
-- inout ports.
--
-- Abbreviations: J5 = client expansion header.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.j5_pkg.all;

entity series_220 is
  port (
    a : inout j5_logic;
    b : inout j5_logic
  );
end entity series_220;

architecture sim of series_220 is
  signal a_out : j5_logic := 'Z';
  signal b_out : j5_logic := 'Z';

  function strong(v : j5_logic) return boolean is
  begin
    return v = '0' or v = '1';
  end function;

  function driven_by_other(resolved, mine : j5_logic) return boolean is
  begin
    if mine = 'Z' then
      return resolved = '0' or resolved = '1' or resolved = 'X'
          or resolved = 'H' or resolved = 'L';
    end if;
    -- Same-level or opposite second driver resolves to 'X'.
    -- An 'X' that this model is driving is handled by the caller.
    return resolved = 'X' and mine /= 'X';
  end function;

  function level_of(resolved, mine, held : j5_logic) return j5_logic is
  begin
    if resolved = '0' or resolved = '1' then
      if mine = 'Z' or resolved /= mine then
        return resolved;
      end if;
    end if;
    if held = '0' or held = '1' then
      return held;
    end if;
    if mine = '0' or mine = '1' then
      return mine;
    end if;
    return 'Z';
  end function;
begin
  a <= a_out;
  b <= b_out;

  process
    variable a_ext, b_ext : boolean;
    variable a_lvl, b_lvl : j5_logic := 'Z';
    variable a_drv, b_drv : j5_logic;
  begin
    loop
      wait on a, b, a_out, b_out;

      if a = '0' or a = '1' then
        if a_out = 'Z' or a /= a_out then
          a_lvl := a;
        elsif a = a_out then
          a_lvl := 'Z';
        end if;
      end if;
      if b = '0' or b = '1' then
        if b_out = 'Z' or b /= b_out then
          b_lvl := b;
        elsif b = b_out then
          b_lvl := 'Z';
        end if;
      end if;

      a_ext := driven_by_other(a, a_out);
      b_ext := driven_by_other(b, b_out);
      a_drv := level_of(a, a_out, a_lvl);
      b_drv := level_of(b, b_out, b_lvl);

      -- Both sides have an external driver. Keep a strong drive on both
      -- sides so each j5 net stays 'X' until one external driver releases.
      if a_ext and b_ext then
        if strong(a_drv) then
          b_out <= transport a_drv after 1 ps;
        elsif strong(b_out) then
          b_out <= transport b_out after 1 ps;
        elsif strong(b_lvl) then
          b_out <= transport b_lvl after 1 ps;
        end if;
        if strong(b_drv) then
          a_out <= transport b_drv after 1 ps;
        elsif strong(a_out) then
          a_out <= transport a_out after 1 ps;
        elsif strong(a_lvl) then
          a_out <= transport a_lvl after 1 ps;
        end if;
      elsif a = 'X' and a_out = 'Z' then
        -- An external fight 'X' on a. Pass it to b.
        b_out <= transport 'X' after 1 ps;
      elsif b = 'X' and b_out = 'Z' then
        a_out <= transport 'X' after 1 ps;
      elsif a_ext and not b_ext then
        if strong(a_drv) then
          b_out <= transport a_drv after 1 ps;
        elsif a = 'H' or a = 'L' then
          b_out <= transport a after 1 ps;
        else
          b_out <= transport 'Z' after 1 ps;
        end if;
        a_out <= transport 'Z' after 1 ps;
      elsif b_ext and not a_ext then
        if strong(b_drv) then
          a_out <= transport b_drv after 1 ps;
        elsif b = 'H' or b = 'L' then
          a_out <= transport b after 1 ps;
        else
          a_out <= transport 'Z' after 1 ps;
        end if;
        b_out <= transport 'Z' after 1 ps;
      elsif a = 'H' or a = 'L' then
        b_out <= transport a after 1 ps;
        a_out <= transport 'Z' after 1 ps;
      elsif b = 'H' or b = 'L' then
        a_out <= transport b after 1 ps;
        b_out <= transport 'Z' after 1 ps;
      else
        a_out <= transport 'Z' after 1 ps;
        b_out <= transport 'Z' after 1 ps;
      end if;
    end loop;
  end process;
end architecture sim;
