-------------------------------------------------------------------------------
-- j5_fpga_bridge.vhdl - Connect FPGA std_logic expansion pins to J5 nets.
--
-- The FPGA port type is std_logic_vector. The J5 nets use j5_logic so a
-- same-level fight resolves to 'X'. This bridge copies one strong driver
-- across and drives 'X' when the J5 side reports a fight.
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
    return v = '0' or v = '1' or v = 'X';
  end function;

  function external(resolved, mine : std_logic) return boolean is
  begin
    if mine = 'Z' then
      return strong(resolved) or resolved = 'H' or resolved = 'L';
    end if;
    return resolved = 'X' or (strong(resolved) and resolved /= mine);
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
      variable fpga_seen  : std_logic;
      variable board_seen : j5_logic;
    begin
      loop
        wait on fpga(i), board(i), fpga_out, board_out;
        if board(i) = 'X' or fpga(i) = 'X' or fpga_out = 'X' or board_out = 'X' then
          -- This bridge's own 'X' hides a release. Drop the drive and resample.
          fpga_out  <= 'Z';
          board_out <= 'Z';
          wait for 1 ps;
          fpga_seen  := fpga(i);
          board_seen := board(i);
          if board_seen = 'X' or (strong(fpga_seen) and strong(board_seen)) then
            fpga_out  <= transport 'X' after 1 ps;
            board_out <= transport 'X' after 1 ps;
          elsif strong(fpga_seen) then
            board_out <= transport fpga_seen after 1 ps;
            fpga_out  <= transport 'Z' after 1 ps;
          elsif strong(board_seen) then
            fpga_out  <= transport board_seen after 1 ps;
            board_out <= transport 'Z' after 1 ps;
          else
            fpga_out  <= transport 'Z' after 1 ps;
            board_out <= transport 'Z' after 1 ps;
          end if;
          wait for 2 ps;
          -- A release during the fight may not change the resolved 'X'.
          while fpga_out = 'X' or board_out = 'X' loop
            wait for 1 ns;
            fpga_out  <= 'Z';
            board_out <= 'Z';
            wait for 1 ps;
            if board(i) = 'X' or (strong(fpga(i)) and strong(board(i))) then
              fpga_out  <= 'X';
              board_out <= 'X';
            else
              exit;
            end if;
          end loop;
        end if;
        if fpga_out /= 'X' and board_out /= 'X' then
          fpga_ext  := external(fpga(i), fpga_out);
          board_ext := external(board(i), board_out);
          if fpga_ext and not board_ext then
            board_out <= transport fpga(i) after 1 ps;
            fpga_out  <= transport 'Z' after 1 ps;
          elsif board_ext and not fpga_ext then
            fpga_out  <= transport board(i) after 1 ps;
            board_out <= transport 'Z' after 1 ps;
          elsif fpga_ext and board_ext then
            fpga_out  <= transport 'X' after 1 ps;
            board_out <= transport 'X' after 1 ps;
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
        end if;
      end loop;
    end process;
  end generate;
end architecture sim;
