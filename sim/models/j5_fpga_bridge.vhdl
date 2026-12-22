-------------------------------------------------------------------------------
-- j5_fpga_bridge.vhdl - Connect FPGA std_logic expansion pins to J5 nets.
--
-- The FPGA port type is std_logic_vector. The J5 nets use j5_logic so a
-- same-level fight resolves to 'X'. This bridge copies one strong driver
-- across. During a fight it keeps driving the J5 side, so that net stays
-- 'X' for the whole fight. It does not release both outputs to resample.
--
-- Abbreviations: FPGA = Field Programmable Gate Array; J5 = expansion header.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.j5_pkg.all;

entity j5_fpga_bridge is
  port (
    fpga  : inout std_logic_vector(15 downto 0);
    board : inout j5_logic_vector(15 downto 0)
  );
end entity j5_fpga_bridge;

architecture sim of j5_fpga_bridge is
  function strong(v : std_logic) return boolean is
  begin
    return v = '0' or v = '1';
  end function;

  function board_external(resolved, mine : j5_logic) return boolean is
  begin
    if mine = 'Z' then
      return resolved = '0' or resolved = '1' or resolved = 'X'
          or resolved = 'H' or resolved = 'L';
    end if;
    return resolved = 'X';
  end function;

  function fpga_external(resolved, mine : std_logic) return boolean is
  begin
    if mine = 'Z' then
      return resolved = '0' or resolved = '1' or resolved = 'X'
          or resolved = 'H' or resolved = 'L';
    end if;
    -- std_logic hides a same-level second driver. Only a mismatch or 'X'
    -- is visible while this bridge drives the FPGA pin.
    return resolved = 'X' or ((resolved = '0' or resolved = '1') and resolved /= mine);
  end function;
begin
  g : for i in 15 downto 0 generate
    signal fpga_out  : std_logic := 'Z';
    signal board_out : j5_logic := 'Z';
  begin
    fpga(i)  <= fpga_out;
    board(i) <= board_out;

    p : process
      variable fpga_ext, board_ext : boolean;
      variable fpga_lvl : std_logic := 'Z';
      variable board_lvl : j5_logic := 'Z';
    begin
      loop
        wait on fpga(i), board(i), fpga_out, board_out;

        if fpga(i) = '0' or fpga(i) = '1' then
          if fpga_out = 'Z' or fpga(i) /= fpga_out then
            fpga_lvl := fpga(i);
          else
            fpga_lvl := 'Z';
          end if;
        end if;
        if board(i) = '0' or board(i) = '1' then
          if board_out = 'Z' or board(i) /= board_out then
            board_lvl := board(i);
          else
            board_lvl := 'Z';
          end if;
        end if;

        fpga_ext  := fpga_external(fpga(i), fpga_out);
        board_ext := board_external(board(i), board_out);

        -- The board net is 'X' while this bridge drives it only when the
        -- board side has its own strong driver.
        if board(i) = 'X' then
          board_ext := true;
        end if;

        if board_ext and (fpga_ext or board(i) = 'X') then
          -- Keep driving the board side. Releasing it would drop the J5 net
          -- out of 'X'. The FPGA side may be released so its pin can be read.
          if strong(fpga_lvl) then
            board_out <= transport fpga_lvl after 1 ps;
          elsif strong(board_lvl) then
            board_out <= transport board_lvl after 1 ps;
          elsif strong(fpga_out) then
            board_out <= transport fpga_out after 1 ps;
          elsif strong(board_out) then
            board_out <= transport board_out after 1 ps;
          end if;
          if fpga_out /= 'Z' and board(i) = 'X' then
            fpga_out <= transport 'Z' after 1 ps;
          end if;
        elsif fpga_ext and not board_ext then
          board_out <= transport fpga(i) after 1 ps;
          fpga_out  <= transport 'Z' after 1 ps;
        elsif board_ext and not fpga_ext then
          if board(i) = '0' or board(i) = '1' then
            fpga_out <= transport board(i) after 1 ps;
          elsif strong(board_lvl) then
            fpga_out <= transport board_lvl after 1 ps;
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
