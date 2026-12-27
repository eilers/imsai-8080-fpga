-------------------------------------------------------------------------------
-- s100_mem_card_model.vhdl - Testbench-only model of a second S-100 memory card (64 KiB
-- static RAM) that honours PHANTOM* like an IEEE 696 "normal memory slave": while PHANTOM*
-- is low it neither answers reads nor accepts writes (IEEE 696-1983 2.2.9.6).
--
-- Behaviour (asynchronous card, no clock):
--   * Read: DI is driven T_DI_RESP after pDBIN, sMEMR high and PHANTOM* high are all true
--     and stops T_DI_RESP after one of them goes away. A PHANTOM* release while pDBIN is
--     still high therefore makes the card start driving DI (contention if the boot ROM
--     still drives), which the testbench must catch.
--   * Write: the byte on DO is stored at the falling edge of MWRT when PHANTOM* was high at
--     the rising edge of MWRT and is still high at the falling edge.
--   * Back door (bd_we rising edge) loads the memory without a bus cycle, so the testbench
--     can put data under the boot ROM window that is different from the ROM image.
--   * Counters tell the testbench what happened: read cycles answered / blocked by
--     PHANTOM*, writes stored / blocked by PHANTOM*.
-- The card never drives PHANTOM* (it only listens).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package s100_mem_card_pkg is
  -- default memory content: a function of the address that differs from 00h/FFh
  function mem_card_default(addr : std_logic_vector(15 downto 0)) return std_logic_vector;
end package s100_mem_card_pkg;

package body s100_mem_card_pkg is
  function mem_card_default(addr : std_logic_vector(15 downto 0)) return std_logic_vector is
  begin
    return (addr(7 downto 0) xor addr(15 downto 8)) xor x"A5";
  end function;
end package body s100_mem_card_pkg;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.s100_mem_card_pkg.all;

entity s100_mem_card_model is
  generic (
    T_DI_RESP : time := 20 ns   -- DI drive / release delay (< 70 ns IEEE 696 limit)
  );
  port (
    a         : in  std_logic_vector(15 downto 0);
    do_bus    : in  std_logic_vector(7 downto 0);
    di_bus    : out std_logic_vector(7 downto 0);
    pdbin     : in  std_logic;
    mwrt      : in  std_logic;
    smemr     : in  std_logic;
    phantom_n : in  std_logic;

    bd_we     : in  std_logic := '0';
    bd_addr   : in  std_logic_vector(15 downto 0) := (others => '0');
    bd_data   : in  std_logic_vector(7 downto 0) := (others => '0');

    rd_answered : out natural;
    rd_blocked  : out natural;
    wr_stored   : out natural;
    wr_blocked  : out natural;
    di_strong   : out std_logic_vector(7 downto 0) := (others => '0')
  );
end entity s100_mem_card_model;

architecture behav of s100_mem_card_model is
  type mem_t is array (0 to 65535) of std_logic_vector(7 downto 0);

  function init_mem return mem_t is
    variable m : mem_t;
  begin
    for i in m'range loop
      m(i) := mem_card_default(std_logic_vector(to_unsigned(i, 16)));
    end loop;
    return m;
  end function;

  signal di_drv : std_logic_vector(7 downto 0) := (others => 'Z');
  signal n_rd_ans, n_rd_blk, n_wr_ok, n_wr_blk : natural := 0;

  function addr_ok(v : std_logic_vector(15 downto 0)) return boolean is
  begin
    for i in v'range loop
      if v(i) /= '0' and v(i) /= '1' then return false; end if;
    end loop;
    return true;
  end function;
begin
  rd_answered <= n_rd_ans;
  rd_blocked  <= n_rd_blk;
  wr_stored   <= n_wr_ok;
  wr_blocked  <= n_wr_blk;

  core : process (a, do_bus, pdbin, mwrt, smemr, phantom_n, bd_we)
    variable mem    : mem_t := init_mem;
    variable ax     : std_logic_vector(15 downto 0);
    variable wr_arm : boolean := false;
    variable sel    : boolean;
  begin
    ax := to_x01(a);

    if rising_edge(bd_we) and addr_ok(bd_addr) then
      mem(to_integer(unsigned(bd_addr))) := bd_data;
    end if;

    if rising_edge(pdbin) and to_x01(smemr) = '1' then
      if to_x01(phantom_n) = '1' then
        n_rd_ans <= n_rd_ans + 1;
      else
        n_rd_blk <= n_rd_blk + 1;
      end if;
    end if;

    if rising_edge(mwrt) then
      wr_arm := (to_x01(phantom_n) = '1');
      if not wr_arm then
        n_wr_blk <= n_wr_blk + 1;
      end if;
    elsif falling_edge(mwrt) then
      if wr_arm and to_x01(phantom_n) = '1' and addr_ok(ax) then
        mem(to_integer(unsigned(ax))) := to_x01(do_bus);
        n_wr_ok <= n_wr_ok + 1;
      end if;
      wr_arm := false;
    end if;

    sel := to_x01(pdbin) = '1' and to_x01(smemr) = '1' and to_x01(phantom_n) = '1' and addr_ok(ax);
    if sel then
      di_drv <= transport mem(to_integer(unsigned(ax))) after T_DI_RESP;
    else
      di_drv <= transport (others => 'Z') after T_DI_RESP;
    end if;
  end process;

  di_bus <= di_drv;
  gen_di_strong : for i in 0 to 7 generate
    di_strong(i) <= '1' when (di_drv(i) = '0' or di_drv(i) = '1') else '0';
  end generate;
end architecture behav;
