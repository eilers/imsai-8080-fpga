-------------------------------------------------------------------------------
-- personality_bootrom.vhdl - 256 byte boot ROM overlay (hex loader) selected by
-- PHANTOM*.
--
-- After RESET* / POC* the boot overlay is active: memory reads in the window
-- ROM_BASE .. ROM_BASE + 255 are answered from bootrom_image_pkg, and the RAM
-- personality is masked for those addresses (phantom_ovl, see below). The overlay
-- ends with an OUT to DISABLE_PORT (the loader does this from a RAM trampoline,
-- because the next instruction fetch must already come from RAM).
--
-- PHANTOM* handling:
--   * Inside this FPGA the RAM personality is masked per address through
--     phantom_ovl, which is decoded from the second address synchronizer stage
--     so the overlay mask and the ROM address become valid together. PHANTOM*
--     is asserted combinationally from that same decode, and a register only
--     holds it until the strobe has ended. RAM reads and writes outside
--     the window stay possible, so the loader can write RAM while it runs.
--   * DRIVE_BUS_PHANTOM = true (default) also pulls the PHANTOM* bus line low
--     (phantom_drive, open collector) while the overlay is active and the address
--     is in the window, so that other memory cards step aside (IEEE 696 2.2.9.6).
--     The line is a wired-OR shared with other cards: it is only ever pulled low
--     (top level: '0' or 'Z', never '1'). phantom_drive is released in reset
--     (RESET*/POC*), while the bus is not in slave mode (DMA/HOLD), and after
--     OUT DISABLE_PORT. The window decode uses the second synchronizer stage,
--     so the pad does not feed the PHANTOM* pin through combinational logic.
--     Once asserted, PHANTOM* is held until the read/write strobe has ended (plus
--     the synchronizer delay and one more clock), even if the address already left
--     the window: IEEE 696 wants PHANTOM* to overlap the strobe by tPOV (30 ns) at
--     both ends, and a master with a short address hold would otherwise release it
--     too early.
--     Timing against real boards is NOT verified (two address synchronizer
--     clocks plus TN0702N3-G delay plus pull-up RC); see docs/sio2-personality.md.
--   * DRIVE_BUS_PHANTOM = false: the bus line stays released (Z).
--   * EXT_PHANTOM_SELECT = true: the ROM also answers when somebody else holds
--     PHANTOM* low while the address is in the window (the overlay is then
--     switched on from the bus, not by this personality). Ignored when
--     DRIVE_BUS_PHANTOM = true, because the own drive would feed back.
-- Writes into the window are not possible (ROM); the loader refuses them.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.bootrom_image_pkg.all;

entity personality_bootrom is
  generic (
    ROM_BASE          : std_logic_vector(15 downto 0) := x"0000";
    DISABLE_PORT      : std_logic_vector(7 downto 0)  := x"FD";
    DRIVE_BUS_PHANTOM : boolean := true;
    EXT_PHANTOM_SELECT : boolean := true
  );
  port (
    clk          : in  std_logic;
    rst          : in  std_logic;      -- RESET* / POC* (not SLAVE_CLR*)
    slave_ok     : in  std_logic;
    bus_rx_valid : in  std_logic;
    do_rx_valid  : in  std_logic;

    a_i         : in  std_logic_vector(15 downto 0);
    d_i         : in  std_logic_vector(7 downto 0);
    smemr_i     : in  std_logic;
    sout_i      : in  std_logic;
    sinp_i      : in  std_logic;
    sinta_i     : in  std_logic;
    pdbin_i     : in  std_logic;
    pwr_n_i     : in  std_logic;
    phantom_n_i : in  std_logic;

    slave_rd_req : out std_logic;
    slave_rdata  : out std_logic_vector(7 downto 0);

    phantom_ovl   : out std_logic;     -- '1' = mask the RAM personality for this address
    phantom_drive : out std_logic;     -- '1' = pull PHANTOM* low (open collector)
    boot_active   : out std_logic
  );
end entity personality_bootrom;

architecture rtl of personality_bootrom is
  constant ROM_BITS : natural := 8;

  signal aq16 : std_logic_vector(15 downto 0);
  signal dq8  : std_logic_vector(7 downto 0);
  signal smemr_s, sout_s, sinp_s, sinta_s, pdbin_s, pwr_s, phantom_s : std_logic;

  signal active    : std_logic := '1';
  signal wr_seen   : std_logic := '0';
  signal rom_q     : std_logic_vector(7 downto 0) := (others => '0');
  signal win_a     : std_logic;
  signal sel_ok    : std_logic;
  signal rd_arm    : std_logic;
  signal hold_r    : std_logic := '0';
  signal strobe_q  : std_logic := '0';
  signal strobe_a  : std_logic;
begin
  assert BOOTROM_SIZE = 2 ** ROM_BITS
    report "personality_bootrom: image size must be 2**ROM_BITS" severity failure;
  assert ROM_BASE(ROM_BITS - 1 downto 0) = (ROM_BITS - 1 downto 0 => '0')
    report "personality_bootrom: ROM_BASE must be aligned to the window size" severity failure;

  u_sync : entity work.s100_slave_sync
    port map (
      clk => clk, rst => rst, slave_ok => slave_ok,
      bus_rx_valid => bus_rx_valid, do_rx_valid => do_rx_valid,
      a_i => a_i, d_i => d_i, smemr_i => smemr_i, sout_i => sout_i,
      sinp_i => sinp_i, sinta_i => sinta_i, pdbin_i => pdbin_i,
      pwr_n_i => pwr_n_i, phantom_n_i => phantom_n_i,
      a_q => aq16, d_q => dq8,
      smemr_s => smemr_s, sout_s => sout_s, sinp_s => sinp_s, sinta_s => sinta_s,
      pdbin_s => pdbin_s, pwr_s => pwr_s, phantom_s => phantom_s
    );

  -- Decode the overlay window from the second synchronizer stage. A decode of
  -- the raw pad would be a clock-domain crossing into the PHANTOM* drive and
  -- into the RAM overlay mask. A decode of the first stage made report_cdc
  -- classify that stage as CDC-1.
  win_a   <= '1' when aq16(15 downto ROM_BITS) = ROM_BASE(15 downto ROM_BITS) else '0';

  strobe_a <= pdbin_s or not pwr_s;

  phantom_ovl <= win_a and active;

  sel_ok <= '1' when (active = '1' or
                      (EXT_PHANTOM_SELECT and not DRIVE_BUS_PHANTOM and phantom_s = '0'))
            else '0';

  rd_arm <= '1' when (rst = '0' and slave_ok = '1' and smemr_s = '1' and sinta_s = '0' and
                      sout_s = '0' and sinp_s = '0' and win_a = '1' and sel_ok = '1')
            else '0';

  slave_rd_req <= rd_arm;
  slave_rdata  <= rom_q;
  boot_active  <= active;

  process (clk)
    variable hit : boolean;
  begin
    if rising_edge(clk) then
      rom_q <= BOOTROM_IMAGE(to_integer(unsigned(aq16(ROM_BITS - 1 downto 0))));

      hit := (rst = '0' and slave_ok = '1' and sout_s = '1' and pwr_s = '0' and
              do_rx_valid = '1' and aq16(7 downto 0) = DISABLE_PORT);
      if rst = '1' then
        active  <= '1';
        wr_seen <= '0';
      elsif pwr_s = '1' or sout_s = '0' or slave_ok = '0' then
        wr_seen <= '0';
      elsif hit and wr_seen = '0' then
        wr_seen <= '1';
        active  <= '0';
      end if;

      if rst = '1' then
        hold_r   <= '0';
        strobe_q <= '0';
      else
        strobe_q <= strobe_a;
        -- Hold PHANTOM* after the address leaves the window, until the strobe
        -- has ended. Assertion itself is combinational from win_a.
        hold_r <= (win_a or hold_r) and (strobe_a or strobe_q) and active and slave_ok;
      end if;
    end if;
  end process;

  phantom_drive <= '1' when DRIVE_BUS_PHANTOM and rst = '0' and active = '1'
                            and slave_ok = '1' and (win_a = '1' or hold_r = '1')
                   else '0';
end architecture rtl;
