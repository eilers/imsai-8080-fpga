-------------------------------------------------------------------------------
-- s100_own_pkg.vhdl - Driver-count helpers for the S-100 co-simulation.
--
-- A resolved std_logic hides two strong drivers that happen to drive the same
-- level: the bus stays '0' or '1' and an 'X' monitor stays quiet. These helpers
-- count strong drivers from the translator and device models so a second
-- driver fails even when the levels match.
--
-- Abbreviations: S-100 = IEEE 696 bus; FPGA = Field Programmable Gate Array;
-- OE = output enable; OC = open collector / open drain.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

package s100_own_pkg is
  -- Push-pull S-100 lines whose strong-driver count must stay at most 1.
  type push_drv_t is record
    a        : std_logic_vector(23 downto 0);
    do_bus   : std_logic_vector(7 downto 0);
    di_bus   : std_logic_vector(7 downto 0);
    psync    : std_logic;
    pstval_n : std_logic;
    pdbin    : std_logic;
    pwr_n    : std_logic;
    mwrt     : std_logic;
    sm1      : std_logic;
    sout     : std_logic;
    sinp     : std_logic;
    smemr    : std_logic;
    shlta    : std_logic;
    sinta    : std_logic;
    swo_n    : std_logic;
    sstack   : std_logic;
    phi      : std_logic;
    clock    : std_logic;
    phlda    : std_logic;
    pwait    : std_logic;
    pinte    : std_logic;
  end record;

  constant PUSH_DRV_NONE : push_drv_t := (
    a        => (others => '0'),
    do_bus   => (others => '0'),
    di_bus   => (others => '0'),
    psync    => '0',
    pstval_n => '0',
    pdbin    => '0',
    pwr_n    => '0',
    mwrt     => '0',
    sm1      => '0',
    sout     => '0',
    sinp     => '0',
    smemr    => '0',
    shlta    => '0',
    sinta    => '0',
    swo_n    => '0',
    sstack   => '0',
    phi      => '0',
    clock    => '0',
    phlda    => '0',
    pwait    => '0',
    pinte    => '0'
  );

  function drv_bit(driving : boolean) return std_logic;
  function add_drv(a, b : std_logic) return std_logic;
  function add_drv(a, b : std_logic_vector) return std_logic_vector;
  function add_drv(a, b : push_drv_t) return push_drv_t;
  function drv_count(v : std_logic_vector) return natural;
  function is_strong_01(v : std_logic) return boolean;
  -- OC FPGA pins may only be '0' or released. A released pin with a pull-up
  -- reads 'H' or 'Z'. A strong '1' is a push-pull high on an OC net.
  function oc_pin_bad(v : std_logic) return boolean;
  function oc_pin_bad(v : std_logic_vector) return boolean;
end package s100_own_pkg;

package body s100_own_pkg is
  function drv_bit(driving : boolean) return std_logic is
  begin
    if driving then
      return '1';
    end if;
    return '0';
  end function;

  function add_drv(a, b : std_logic) return std_logic is
    variable n : natural := 0;
  begin
    if a = '1' then n := n + 1; end if;
    if b = '1' then n := n + 1; end if;
    if n = 0 then
      return '0';
    elsif n = 1 then
      return '1';
    else
      -- 'X' marks two or more strong drivers on this flag wire.
      return 'X';
    end if;
  end function;

  function add_drv(a, b : std_logic_vector) return std_logic_vector is
    variable r : std_logic_vector(a'range);
  begin
    for i in a'range loop
      r(i) := add_drv(a(i), b(i));
    end loop;
    return r;
  end function;

  function add_drv(a, b : push_drv_t) return push_drv_t is
    variable r : push_drv_t;
  begin
    r.a        := add_drv(a.a, b.a);
    r.do_bus   := add_drv(a.do_bus, b.do_bus);
    r.di_bus   := add_drv(a.di_bus, b.di_bus);
    r.psync    := add_drv(a.psync, b.psync);
    r.pstval_n := add_drv(a.pstval_n, b.pstval_n);
    r.pdbin    := add_drv(a.pdbin, b.pdbin);
    r.pwr_n    := add_drv(a.pwr_n, b.pwr_n);
    r.mwrt     := add_drv(a.mwrt, b.mwrt);
    r.sm1      := add_drv(a.sm1, b.sm1);
    r.sout     := add_drv(a.sout, b.sout);
    r.sinp     := add_drv(a.sinp, b.sinp);
    r.smemr    := add_drv(a.smemr, b.smemr);
    r.shlta    := add_drv(a.shlta, b.shlta);
    r.sinta    := add_drv(a.sinta, b.sinta);
    r.swo_n    := add_drv(a.swo_n, b.swo_n);
    r.sstack   := add_drv(a.sstack, b.sstack);
    r.phi      := add_drv(a.phi, b.phi);
    r.clock    := add_drv(a.clock, b.clock);
    r.phlda    := add_drv(a.phlda, b.phlda);
    r.pwait    := add_drv(a.pwait, b.pwait);
    r.pinte    := add_drv(a.pinte, b.pinte);
    return r;
  end function;

  function drv_count(v : std_logic_vector) return natural is
    variable n : natural := 0;
  begin
    for i in v'range loop
      if v(i) = '1' or v(i) = 'X' then
        n := n + 1;
      end if;
    end loop;
    return n;
  end function;

  function is_strong_01(v : std_logic) return boolean is
  begin
    return v = '0' or v = '1';
  end function;

  function oc_pin_bad(v : std_logic) return boolean is
  begin
    -- '1' is a driven high. 'X' is a fight. 'U' at the start of simulation is ignored.
    return v = '1' or v = 'X';
  end function;

  function oc_pin_bad(v : std_logic_vector) return boolean is
  begin
    for i in v'range loop
      if oc_pin_bad(v(i)) then
        return true;
      end if;
    end loop;
    return false;
  end function;
end package body s100_own_pkg;
