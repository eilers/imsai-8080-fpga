-------------------------------------------------------------------------------
-- series_220.vhdl - Digital model of a 220 ohm series resistor.
--
-- A strong level on one side appears on the other after 1 ps. A released
-- side stays released. Two strong drivers resolve to 'X', including when
-- both sides drive the same level. The J5 nets use j5_logic, whose
-- resolution returns 'X' for two strong drivers, so a same-level fight
-- changes the net and wakes this model.
--
-- During a fight on one side the model drives 'X' on the other side, so the
-- connector check sees the fight. It does not release both outputs. A release
-- is visible because the fighting side is left undriven by this model.
-- The delay breaks the combinational loop of the two inout ports.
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
    if mine = 'Z' or mine = 'X' then
      -- A drive of 'X' hides the other drivers. This model does not drive 'X'.
      return resolved = '0' or resolved = '1' or resolved = 'X'
          or resolved = 'H' or resolved = 'L';
    end if;
    -- Same-level or opposite second driver resolves to 'X'.
    return resolved = 'X';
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

      -- An 'X' on one side is a fight. Pass it through so the connector
      -- check sees it. Leave the fighting side undriven by this model, so
      -- the end of the fight changes that side and wakes the model.
      -- Pass an external 'X' to the other side. An 'X' that this model is
      -- itself driving is not a new fight, so the 'X' does not bounce back.
      if a = 'X' and a_out /= 'X' then
        a_out <= 'Z';
        b_out <= transport 'X' after 1 ps;
      elsif b = 'X' and b_out /= 'X' then
        b_out <= 'Z';
        a_out <= transport 'X' after 1 ps;
      elsif b_out = 'X' and a /= 'X' then
        -- The fight on a has ended. Drop the copied 'X' and forward again.
        b_out <= transport 'Z' after 1 ps;
      elsif a_out = 'X' and b /= 'X' then
        a_out <= transport 'Z' after 1 ps;
      elsif a = 'X' or b = 'X' then
        null;
      elsif a_ext and b_ext then
        -- Keep a strong drive on the far side of each external driver.
        -- Do not release, and do not drive 'X'.
        if strong(b_drv) then
          a_out <= transport b_drv after 1 ps;
        end if;
        if strong(a_drv) then
          b_out <= transport a_drv after 1 ps;
        end if;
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
