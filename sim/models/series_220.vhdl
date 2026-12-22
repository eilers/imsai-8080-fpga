-------------------------------------------------------------------------------
-- series_220.vhdl - Digital model of a 220 ohm series resistor.
--
-- A strong level on one side appears on the other after 1 ps. A released
-- side stays released. Two strong drivers resolve to 'X', including when
-- both sides drive the same level. The J5 nets use j5_logic, whose
-- resolution returns 'X' for two strong drivers, so a same-level fight
-- changes the net and wakes this model. The delay breaks the combinational
-- loop of the two inout ports. The resistor does not short the two nets
-- into one VHDL signal.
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
  -- What this model itself drives on each side. A resolved value that only
  -- matches this drive is not an external driver. Without that distinction
  -- the delayed copy latches the last level after the external driver releases.
  signal a_out : j5_logic := 'Z';
  signal b_out : j5_logic := 'Z';

  function strong(v : std_logic) return boolean is
  begin
    return v = '0' or v = '1' or v = 'X';
  end function;

  function external(resolved, mine : j5_logic) return boolean is
  begin
    if mine = 'Z' then
      return strong(resolved) or resolved = 'H' or resolved = 'L';
    end if;
    -- j5_logic resolves two strong drivers to 'X', including a same-level
    -- fight. A mismatch with this model's own drive is an external driver.
    return resolved = 'X' or (strong(resolved) and resolved /= mine);
  end function;
begin
  a <= a_out;
  b <= b_out;

  process
    variable a_ext, b_ext : boolean;
    variable a_seen, b_seen : j5_logic;
  begin
    loop
    wait on a, b, a_out, b_out;
    if a = 'X' or b = 'X' or a_out = 'X' or b_out = 'X' then
      -- This model's own 'X' hides a release. Drop the drive and resample
      -- the external drivers before deciding again.
      a_out <= 'Z';
      b_out <= 'Z';
      wait for 1 ps;
      a_seen := a;
      b_seen := b;
      if strong(a_seen) and strong(b_seen) then
        a_out <= transport 'X' after 1 ps;
        b_out <= transport 'X' after 1 ps;
      elsif strong(a_seen) then
        b_out <= transport a_seen after 1 ps;
        a_out <= transport 'Z' after 1 ps;
      elsif strong(b_seen) then
        a_out <= transport b_seen after 1 ps;
        b_out <= transport 'Z' after 1 ps;
      elsif a_seen = 'H' or a_seen = 'L' then
        b_out <= transport a_seen after 1 ps;
        a_out <= transport 'Z' after 1 ps;
      elsif b_seen = 'H' or b_seen = 'L' then
        a_out <= transport b_seen after 1 ps;
        b_out <= transport 'Z' after 1 ps;
      else
        a_out <= transport 'Z' after 1 ps;
        b_out <= transport 'Z' after 1 ps;
      end if;
      wait for 2 ps;
      -- A release during the fight may not change the resolved 'X'.
      -- Resample until only one external driver remains.
      while a_out = 'X' or b_out = 'X' loop
        wait for 1 ns;
        a_out <= 'Z';
        b_out <= 'Z';
        wait for 1 ps;
        if strong(a) and strong(b) then
          a_out <= 'X';
          b_out <= 'X';
        else
          exit;
        end if;
      end loop;
      -- The poll left both outputs released. Forward the remaining driver.
    end if;
    if a_out /= 'X' and b_out /= 'X' then
    a_ext := external(a, a_out);
    b_ext := external(b, b_out);
    if a_ext and not b_ext then
      b_out <= transport a after 1 ps;
      a_out <= transport 'Z' after 1 ps;
    elsif b_ext and not a_ext then
      a_out <= transport b after 1 ps;
      b_out <= transport 'Z' after 1 ps;
    elsif a_ext and b_ext then
      a_out <= transport 'X' after 1 ps;
      b_out <= transport 'X' after 1 ps;
    elsif a = 'H' or a = 'L' then
      -- No strong driver. A pull-up or pull-down on one side still reaches
      -- the other side through the resistor.
      b_out <= transport a after 1 ps;
      a_out <= transport 'Z' after 1 ps;
    elsif b = 'H' or b = 'L' then
      a_out <= transport b after 1 ps;
      b_out <= transport 'Z' after 1 ps;
    else
      a_out <= transport 'Z' after 1 ps;
      b_out <= transport 'Z' after 1 ps;
    end if;
    end if;
    end loop;
  end process;
end architecture sim;
