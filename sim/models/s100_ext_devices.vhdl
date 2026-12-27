-------------------------------------------------------------------------------
-- s100_ext_devices.vhdl - External S-100 bus peripherals for system integration
-- simulation (I/O port F0h responder, DMA-target memory slave, PIC-8 / sINTA
-- responder, PHANTOM* boot overlay ROM).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity s100_ext_devices is
  generic (
    T_DI_RESP : time := 20 ns  -- slave DI drive/release delay (< 70 ns IEEE 696 limit)
  );
  port (
    -- Bus wires
    a           : in    std_logic_vector(15 downto 0);
    do_bus      : in    std_logic_vector(7 downto 0);
    di_bus      : out   std_logic_vector(7 downto 0);
    pdbin       : in    std_logic;
    mwrt        : in    std_logic;
    pwr_n       : in    std_logic;
    sout        : in    std_logic;
    sinp        : in    std_logic;
    smemr       : in    std_logic;
    sinta       : in    std_logic;
    phlda       : in    std_logic;
    poc_n       : in    std_logic;
    int_n       : out   std_logic;
    phantom_n   : out   std_logic;

    -- Scenario control inputs from testbench
    irq_arm     : in    std_logic := '0';
    irq_vector  : in    std_logic_vector(7 downto 0) := x"CF";  -- RST 1
    phantom_en  : in    std_logic := '0';
    phantom_adr : in    std_logic_vector(15 downto 0) := x"0010";
    phantom_dat : in    std_logic_vector(7 downto 0) := x"C3";
    dma_mem_en  : in    std_logic := '1';  -- responds during DMA (pHLDA='1')
    di_strong   : out   std_logic_vector(7 downto 0) := (others => '0')
  );
end entity s100_ext_devices;

architecture behav of s100_ext_devices is
  type small_mem_t is array (0 to 255) of std_logic_vector(7 downto 0);
  signal dma_mem : small_mem_t := (others => x"00");
  signal io_f0_r : std_logic_vector(7 downto 0) := x"00";

  signal di_drv  : std_logic_vector(7 downto 0) := (others => 'Z');
  signal int_req : std_logic := '0';
  signal ph_hit  : boolean;

  function safe_idx(v : std_logic_vector(7 downto 0)) return integer is
    variable vx : std_logic_vector(7 downto 0);
  begin
    vx := to_x01(v);
    for i in vx'range loop
      if vx(i) /= '0' and vx(i) /= '1' then
        return 0;
      end if;
    end loop;
    return to_integer(unsigned(vx));
  end function;
begin
  -- Port F0h I/O write (OUT F0h)
  io_proc : process (pwr_n, poc_n)
  begin
    if to_x01(poc_n) = '0' then
      io_f0_r <= x"00";
    elsif rising_edge(pwr_n) then
      if to_x01(sout) = '1' and to_x01(a(7 downto 0)) = x"F0" then
        io_f0_r <= to_x01(do_bus);
      end if;
    end if;
  end process;

  -- External DMA target SRAM (only active when pHLDA = '1', i.e. DMA owner active;
  -- latches on trailing edge of MWRT like an async S-100 SRAM board).
  dma_mem_proc : process (mwrt)
  begin
    if falling_edge(mwrt) then
      if dma_mem_en = '1' and to_x01(phlda) = '1' then
        dma_mem(safe_idx(a(7 downto 0))) <= to_x01(do_bus);
      end if;
    end if;
  end process;

  -- Interrupt latch: asserts INT* when irq_arm = '1', clears on falling pDBIN of sINTA.
  irq_proc : process (irq_arm, pdbin, poc_n)
  begin
    if to_x01(poc_n) = '0' then
      int_req <= '0';
    elsif irq_arm = '1' then
      int_req <= '1';
    elsif falling_edge(pdbin) then
      if to_x01(sinta) = '1' then
        int_req <= '0';
      end if;
    end if;
  end process;

  int_n <= '0' when int_req = '1' else 'Z';

  -- PHANTOM* overlay decoder (pulls PHANTOM* low for phantom_adr while phantom_en='1').
  ph_hit <= (phantom_en = '1') and (to_x01(a) = phantom_adr) and
            (to_x01(smemr) = '1' or to_x01(mwrt) = '1' or to_x01(pwr_n) = '0');
  phantom_n <= '0' when ph_hit else 'Z';

  -- Read multiplexer onto DI0..DI7 (with realistic slave delay < 70 ns)
  di_proc : process (pdbin, sinp, sinta, smemr, phlda, a, io_f0_r, irq_vector, ph_hit, phantom_dat, dma_mem, dma_mem_en)
    variable val : std_logic_vector(7 downto 0);
    variable en  : boolean;
  begin
    en  := false;
    val := (others => '0');

    -- A line that floats up to the terminator is 'H', not a driven '1'.
    -- Disable-line checks release the master drivers, and those floating
    -- highs must not look like a read cycle.
    if pdbin = '1' then
      if sinta = '1' then
        en  := true;
        val := irq_vector;
      elsif sinp = '1' and to_x01(a(7 downto 0)) = x"F0" then
        en  := true;
        val := io_f0_r;
      elsif ph_hit and smemr = '1' then
        en  := true;
        val := phantom_dat;
      elsif dma_mem_en = '1' and phlda = '1' and smemr = '1' then
        en  := true;
        val := dma_mem(safe_idx(a(7 downto 0)));
      end if;
    end if;

    if en then
      di_drv <= transport val after T_DI_RESP;
    else
      di_drv <= transport (others => 'Z') after T_DI_RESP;
    end if;
  end process;

  di_bus <= di_drv;
  gen_di_strong : for i in 0 to 7 generate
    di_strong(i) <= '1' when (di_drv(i) = '0' or di_drv(i) = '1') else '0';
  end generate;
end architecture behav;
