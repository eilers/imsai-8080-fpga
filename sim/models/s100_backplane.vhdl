-------------------------------------------------------------------------------
-- s100_backplane.vhdl - S-100 Motherboard V5 active terminator model.
--
-- Models the 270 Ohm resistor networks RR1..RR11 connected to the 2.7 V Vacc
-- rail on S100MotherboardV5 by driving weak high ('H') on every terminated
-- S-100 bus wire. Any strong '0' or '1' on the bus overrides 'H'.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity s100_backplane is
  port (
    a           : inout std_logic_vector(23 downto 0);
    do_bus      : inout std_logic_vector(7 downto 0);
    di_bus      : inout std_logic_vector(7 downto 0);
    psync       : inout std_logic;
    pstval_n    : inout std_logic;
    pdbin       : inout std_logic;
    pwr_n       : inout std_logic;
    mwrt        : inout std_logic;
    sm1         : inout std_logic;
    sout        : inout std_logic;
    sinp        : inout std_logic;
    smemr       : inout std_logic;
    shlta       : inout std_logic;
    sinta       : inout std_logic;
    swo_n       : inout std_logic;
    sstack      : inout std_logic;
    phi         : inout std_logic;
    clock       : inout std_logic;
    phlda       : inout std_logic;
    pwait       : inout std_logic;
    pinte       : inout std_logic;
    rdy         : inout std_logic;
    xrdy        : inout std_logic;
    int_n       : inout std_logic;
    nmi_n       : inout std_logic;
    hold_n      : inout std_logic;
    pwrfail_n   : inout std_logic;
    vi_n        : inout std_logic_vector(7 downto 0);
    tma_n       : inout std_logic_vector(3 downto 0);
    adsb_n      : inout std_logic;
    sdsb_n      : inout std_logic;
    dodsb_n     : inout std_logic;
    cdsb_n      : inout std_logic;
    reset_n     : inout std_logic;
    slave_clr_n : inout std_logic;
    poc_n       : inout std_logic;
    phantom_n   : inout std_logic;
    ssw_dsb_n   : inout std_logic
  );
end entity s100_backplane;

architecture behav of s100_backplane is
begin
  a           <= (others => 'H');
  do_bus      <= (others => 'H');
  di_bus      <= (others => 'H');
  psync       <= 'H';
  pstval_n    <= 'H';
  pdbin       <= 'H';
  pwr_n       <= 'H';
  mwrt        <= 'H';
  sm1         <= 'H';
  sout        <= 'H';
  sinp        <= 'H';
  smemr       <= 'H';
  shlta       <= 'H';
  sinta       <= 'H';
  swo_n       <= 'H';
  sstack      <= 'H';
  phi         <= 'H';
  clock       <= 'H';
  phlda       <= 'H';
  pwait       <= 'H';
  pinte       <= 'H';
  rdy         <= 'H';
  xrdy        <= 'H';
  int_n       <= 'H';
  nmi_n       <= 'H';
  hold_n      <= 'H';
  pwrfail_n   <= 'H';
  vi_n        <= (others => 'H');
  tma_n       <= (others => 'H');
  adsb_n      <= 'H';
  sdsb_n      <= 'H';
  dodsb_n     <= 'H';
  cdsb_n      <= 'H';
  reset_n     <= 'H';
  slave_clr_n <= 'H';
  poc_n       <= 'H';
  phantom_n   <= 'H';
  ssw_dsb_n   <= 'H';
end architecture behav;
