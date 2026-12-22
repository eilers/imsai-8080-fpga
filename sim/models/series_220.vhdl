-------------------------------------------------------------------------------
-- series_220.vhdl - Digital model of a 220 ohm series resistor.
--
-- A strong level on one side appears on the other after 1 ps. A released
-- side stays released. Two opposite strong drivers resolve to 'X'. The
-- delay breaks the combinational loop of the two inout ports. The resistor
-- does not short the two nets into one VHDL signal.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity series_220 is
  port (
    a : inout std_logic;
    b : inout std_logic
  );
end entity series_220;

architecture sim of series_220 is
  -- What this model itself drives on each side. A resolved value that only
  -- matches this drive is not an external driver. Without that distinction
  -- the delayed copy latches the last level after the external driver releases.
  signal a_out : std_logic := 'Z';
  signal b_out : std_logic := 'Z';

  function driven(v : std_logic) return boolean is
  begin
    return v = '0' or v = '1' or v = 'X' or v = 'H' or v = 'L';
  end function;

  function external(resolved, mine : std_logic) return boolean is
  begin
    if mine = 'Z' then
      return driven(resolved);
    end if;
    -- Same level can still be an external drive. Treat a mismatch as external.
    -- A match is treated as external only when the other side is not the source.
    return driven(resolved) and resolved /= mine;
  end function;
begin
  a <= a_out;
  b <= b_out;

  process (a, b, a_out, b_out)
    variable a_ext, b_ext : boolean;
  begin
    a_ext := external(a, a_out);
    b_ext := external(b, b_out);
    if a_ext and not b_ext then
      b_out <= transport a after 1 ps;
      a_out <= transport 'Z' after 1 ps;
    elsif b_ext and not a_ext then
      a_out <= transport b after 1 ps;
      b_out <= transport 'Z' after 1 ps;
    elsif a_ext and b_ext then
      -- Both sides driven: each side sees the other. Equal levels stay equal.
      a_out <= transport b after 1 ps;
      b_out <= transport a after 1 ps;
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
  end process;
end architecture sim;
