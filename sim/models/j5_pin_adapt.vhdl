-------------------------------------------------------------------------------
-- j5_pin_adapt.vhdl - FPGA expansion port net to the J5 pin net.
--
-- Both sides use j5_logic, so a same-level second driver resolves to 'X'.
-- The adapter copies one strong driver across. During a fight it keeps
-- driving a strong level, so the other driver makes the net 'X'. It does
-- not drive 'X' itself, so the end of the fight can be seen.
--
-- Abbreviations: FPGA = Field Programmable Gate Array; J5 = expansion header.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.j5_pkg.all;

entity j5_pin_adapt is
  port (
    fpga : inout j5_logic_vector(15 downto 0);
    pin  : inout j5_logic_vector(15 downto 0)
  );
end entity j5_pin_adapt;

architecture sim of j5_pin_adapt is
  function strong(v : j5_logic) return boolean is
  begin
    return v = '0' or v = '1';
  end function;

  function other_driver(resolved, mine : j5_logic) return boolean is
  begin
    if mine = 'Z' then
      return resolved = '0' or resolved = '1' or resolved = 'X'
          or resolved = 'H' or resolved = 'L';
    end if;
    return resolved = 'X' and mine /= 'X';
  end function;

  function level_of(resolved, mine, held : j5_logic) return j5_logic is
  begin
    if resolved = '0' or resolved = '1' then
      return resolved;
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
  g : for i in 15 downto 0 generate
    signal fpga_out : j5_logic := 'Z';
    signal pin_out  : j5_logic := 'Z';
  begin
    fpga(i) <= fpga_out;
    pin(i)  <= pin_out;

    p : process
      variable fpga_ext, pin_ext : boolean;
      variable fpga_lvl, pin_lvl : j5_logic := 'Z';
      variable fpga_drv, pin_drv : j5_logic;
    begin
      loop
        wait on fpga(i), pin(i), fpga_out, pin_out;

        if fpga(i) = '0' or fpga(i) = '1' then
          fpga_lvl := fpga(i);
        end if;
        if pin(i) = '0' or pin(i) = '1' then
          pin_lvl := pin(i);
        end if;

        fpga_ext := other_driver(fpga(i), fpga_out);
        pin_ext  := other_driver(pin(i), pin_out);
        fpga_drv := level_of(fpga(i), fpga_out, fpga_lvl);
        pin_drv  := level_of(pin(i), pin_out, pin_lvl);

        if fpga_ext and pin_ext then
          if strong(fpga_drv) then
            pin_out <= transport fpga_drv after 1 ps;
          elsif strong(pin_out) then
            pin_out <= transport pin_out after 1 ps;
          elsif strong(pin_lvl) then
            pin_out <= transport pin_lvl after 1 ps;
          end if;
          if strong(pin_drv) then
            fpga_out <= transport pin_drv after 1 ps;
          elsif strong(fpga_out) then
            fpga_out <= transport fpga_out after 1 ps;
          elsif strong(fpga_lvl) then
            fpga_out <= transport fpga_lvl after 1 ps;
          end if;
        elsif fpga(i) = 'X' and fpga_out = 'Z' then
          -- An external fight on the FPGA expansion port. Pass 'X' on so
          -- the connector check sees it.
          pin_out  <= transport 'X' after 1 ps;
          fpga_out <= transport 'Z' after 1 ps;
        elsif pin(i) = 'X' and pin_out = 'Z' then
          fpga_out <= transport 'X' after 1 ps;
          pin_out  <= transport 'Z' after 1 ps;
        elsif fpga_ext and not pin_ext then
          if strong(fpga_drv) then
            pin_out <= transport fpga_drv after 1 ps;
          elsif fpga(i) = 'X' then
            pin_out <= transport 'X' after 1 ps;
          elsif fpga(i) = 'H' or fpga(i) = 'L' then
            pin_out <= transport fpga(i) after 1 ps;
          else
            pin_out <= transport 'Z' after 1 ps;
          end if;
          fpga_out <= transport 'Z' after 1 ps;
        elsif pin_ext and not fpga_ext then
          if strong(pin_drv) then
            fpga_out <= transport pin_drv after 1 ps;
          elsif pin(i) = 'X' then
            fpga_out <= transport 'X' after 1 ps;
          elsif pin(i) = 'H' or pin(i) = 'L' then
            fpga_out <= transport pin(i) after 1 ps;
          else
            fpga_out <= transport 'Z' after 1 ps;
          end if;
          pin_out <= transport 'Z' after 1 ps;
        elsif fpga(i) = 'H' or fpga(i) = 'L' then
          pin_out  <= transport fpga(i) after 1 ps;
          fpga_out <= transport 'Z' after 1 ps;
        elsif pin(i) = 'H' or pin(i) = 'L' then
          fpga_out <= transport pin(i) after 1 ps;
          pin_out  <= transport 'Z' after 1 ps;
        else
          fpga_out <= transport 'Z' after 1 ps;
          pin_out  <= transport 'Z' after 1 ps;
        end if;
      end loop;
    end process;
  end generate;
end architecture sim;
