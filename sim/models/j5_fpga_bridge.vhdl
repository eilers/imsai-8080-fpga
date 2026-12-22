-------------------------------------------------------------------------------
-- j5_fpga_bridge.vhdl - Connect the FPGA expansion pin net to the J5 nets.
--
-- Both sides use j5_logic, so a same-level fight resolves to 'X'. This
-- bridge copies one strong driver across. During a fight it keeps driving
-- a strong level, so the other driver makes the net 'X'. It does not drive
-- 'X' itself: a driven 'X' would hide the end of the fight.
--
-- Abbreviations: FPGA = Field Programmable Gate Array; J5 = expansion header.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.j5_pkg.all;

entity j5_fpga_bridge is
  port (
    fpga  : inout j5_logic_vector(15 downto 0);
    board : inout j5_logic_vector(15 downto 0)
  );
end entity j5_fpga_bridge;

architecture sim of j5_fpga_bridge is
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
    signal fpga_out  : j5_logic := 'Z';
    signal board_out : j5_logic := 'Z';
  begin
    fpga(i)  <= fpga_out;
    board(i) <= board_out;

    p : process
      variable fpga_ext, board_ext : boolean;
      variable fpga_lvl, board_lvl : j5_logic := 'Z';
      variable fpga_drv, board_drv : j5_logic;
    begin
      loop
        wait on fpga(i), board(i), fpga_out, board_out;

        if fpga(i) = '0' or fpga(i) = '1' then
          fpga_lvl := fpga(i);
        end if;
        if board(i) = '0' or board(i) = '1' then
          board_lvl := board(i);
        end if;

        fpga_ext  := other_driver(fpga(i), fpga_out);
        board_ext := other_driver(board(i), board_out);
        fpga_drv  := level_of(fpga(i), fpga_out, fpga_lvl);
        board_drv := level_of(board(i), board_out, board_lvl);

        if fpga_ext and board_ext then
          -- Keep driving both sides. The second driver makes each net 'X'.
          if strong(fpga_drv) then
            board_out <= transport fpga_drv after 1 ps;
          elsif strong(board_out) then
            board_out <= transport board_out after 1 ps;
          elsif strong(board_lvl) then
            board_out <= transport board_lvl after 1 ps;
          end if;
          if strong(board_drv) then
            fpga_out <= transport board_drv after 1 ps;
          elsif strong(fpga_out) then
            fpga_out <= transport fpga_out after 1 ps;
          elsif strong(fpga_lvl) then
            fpga_out <= transport fpga_lvl after 1 ps;
          end if;
        elsif fpga(i) = 'X' and fpga_out = 'Z' then
          board_out <= transport 'X' after 1 ps;
          fpga_out  <= transport 'Z' after 1 ps;
        elsif board(i) = 'X' and board_out = 'Z' then
          fpga_out  <= transport 'X' after 1 ps;
          board_out <= transport 'Z' after 1 ps;
        elsif fpga_ext and not board_ext then
          if strong(fpga_drv) then
            board_out <= transport fpga_drv after 1 ps;
          elsif fpga(i) = 'X' then
            board_out <= transport 'X' after 1 ps;
          elsif fpga(i) = 'H' or fpga(i) = 'L' then
            board_out <= transport fpga(i) after 1 ps;
          else
            board_out <= transport 'Z' after 1 ps;
          end if;
          fpga_out <= transport 'Z' after 1 ps;
        elsif board_ext and not fpga_ext then
          if strong(board_drv) then
            fpga_out <= transport board_drv after 1 ps;
          elsif board(i) = 'X' then
            fpga_out <= transport 'X' after 1 ps;
          elsif board(i) = 'H' or board(i) = 'L' then
            fpga_out <= transport board(i) after 1 ps;
          else
            fpga_out <= transport 'Z' after 1 ps;
          end if;
          board_out <= transport 'Z' after 1 ps;
        elsif fpga(i) = 'H' or fpga(i) = 'L' then
          board_out <= transport fpga(i) after 1 ps;
          fpga_out  <= transport 'Z' after 1 ps;
        elsif board(i) = 'H' or board(i) = 'L' then
          fpga_out  <= transport board(i) after 1 ps;
          board_out <= transport 'Z' after 1 ps;
        else
          fpga_out  <= transport 'Z' after 1 ps;
          board_out <= transport 'Z' after 1 ps;
        end if;
      end loop;
    end process;
  end generate;
end architecture sim;
