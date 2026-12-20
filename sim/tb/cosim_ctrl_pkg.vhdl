-------------------------------------------------------------------------------
-- cosim_ctrl_pkg.vhdl - Shared simulation control package connecting
-- tb_s100_system to test_master_8080 (architecture cosim_seq of s100_application)
-- without modifying s100-bus-master-fpga/main.vhdl or s100_master.vhdl.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.s100_pkg.all;

package cosim_ctrl_pkg is

  type cosim_cmd_t is record
    req        : std_logic;
    kind       : s100_cycle_t;
    m1         : std_logic;
    stack      : std_logic;
    addr       : std_logic_vector(23 downto 0);
    wdata      : std_logic_vector(7 downto 0);
    -- Back-to-back pair: immediately launch a second cycle on T3->T1 without ST_IDLE
    b2b_second : std_logic;
    kind2      : s100_cycle_t;
    m1_2       : std_logic;
    stack2     : std_logic;
    addr2      : std_logic_vector(23 downto 0);
    wdata2     : std_logic_vector(7 downto 0);
    -- Continuous back-to-back loop (models s100_application.vhdl demo behaviour)
    b2b_loop   : std_logic;
    halt_req   : std_logic;
    inte_val   : std_logic;
  end record;

  constant COSIM_CMD_INIT : cosim_cmd_t := (
    req        => '0',
    kind       => CYC_MEM_READ,
    m1         => '0',
    stack      => '0',
    addr       => (others => '0'),
    wdata      => (others => '0'),
    b2b_second => '0',
    kind2      => CYC_MEM_READ,
    m1_2       => '0',
    stack2     => '0',
    addr2      => (others => '0'),
    wdata2     => (others => '0'),
    b2b_loop   => '0',
    halt_req   => '0',
    inte_val   => '0'
  );

  type cosim_rsp_t is record
    ack       : std_logic;
    rdata     : std_logic_vector(7 downto 0);
    rdata2    : std_logic_vector(7 downto 0);
    reset     : std_logic;
    in_hold   : std_logic;
    int_req   : std_logic;
    nmi_req   : std_logic;
    cyc_count : natural;
  end record;

  constant COSIM_RSP_INIT : cosim_rsp_t := (
    ack       => '0',
    rdata     => (others => '0'),
    rdata2    => (others => '0'),
    reset     => '1',
    in_hold   => '0',
    int_req   => '0',
    nmi_req   => '0',
    cyc_count => 0
  );

  signal cosim_cmd : cosim_cmd_t := COSIM_CMD_INIT;
  signal cosim_rsp : cosim_rsp_t := COSIM_RSP_INIT;

end package cosim_ctrl_pkg;
