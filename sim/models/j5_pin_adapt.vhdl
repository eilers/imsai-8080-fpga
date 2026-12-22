-------------------------------------------------------------------------------
-- j5_pin_adapt.vhdl - FPGA std_logic expansion pins to a J5 pin net.
--
-- The FPGA port is std_logic_vector, which resolves two '1' drivers to '1'.
-- The pin net uses j5_logic, so a same-level second driver resolves to 'X'.
-- The adapter is the only simulation driver on the FPGA port signal.
-- A driven pin, including a fight 'X', is copied to the FPGA port. A released
-- pin is driven from the FPGA port. The adapter does not copy its own FPGA
-- drive back onto the pin.
--
-- Abbreviations: FPGA = Field Programmable Gate Array; J5 = expansion header.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.j5_pkg.all;

entity j5_pin_adapt is
  port (
    fpga : inout std_logic_vector(15 downto 0);
    pin  : inout j5_logic_vector(15 downto 0)
  );
end entity j5_pin_adapt;

architecture sim of j5_pin_adapt is
  function pin_driven(v : j5_logic) return boolean is
  begin
    return v = '0' or v = '1' or v = 'X' or v = 'H' or v = 'L';
  end function;

  function fpga_driven(v : std_logic) return boolean is
  begin
    return v = '0' or v = '1' or v = 'X' or v = 'H' or v = 'L';
  end function;
begin
  g : for i in 15 downto 0 generate
    signal fpga_out : std_logic := 'Z';
    signal pin_out  : j5_logic := 'Z';
  begin
    fpga(i) <= fpga_out;
    pin(i)  <= pin_out;

    p : process (fpga(i), pin(i), fpga_out, pin_out)
    begin
      -- 1 ps delay lets the resolved nets update before the next decision.
      -- A zero-delay copy reads the old FPGA level after this adapter releases
      -- and drives that level back onto the pin.
      if pin(i) = 'X' then
        fpga_out <= 'X' after 1 ps;
        pin_out  <= 'Z' after 1 ps;
      elsif pin_driven(pin(i)) and (pin_out = 'Z' or pin(i) /= pin_out) then
        -- Another driver holds the pin. Copy it to the FPGA port.
        fpga_out <= pin(i) after 1 ps;
        pin_out  <= 'Z' after 1 ps;
      elsif fpga_driven(fpga(i)) and (fpga_out = 'Z' or fpga(i) /= fpga_out) then
        -- The FPGA port is driven from outside this adapter.
        pin_out  <= fpga(i) after 1 ps;
        fpga_out <= 'Z' after 1 ps;
      elsif pin_out /= 'Z' and fpga_driven(fpga(i)) then
        pin_out  <= fpga(i) after 1 ps;
        fpga_out <= 'Z' after 1 ps;
      elsif fpga_out /= 'Z' and pin_driven(pin(i)) then
        fpga_out <= pin(i) after 1 ps;
        pin_out  <= 'Z' after 1 ps;
      else
        fpga_out <= 'Z' after 1 ps;
        pin_out  <= 'Z' after 1 ps;
      end if;
    end process;
  end generate;
end architecture sim;
