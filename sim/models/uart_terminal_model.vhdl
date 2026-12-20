-------------------------------------------------------------------------------
-- uart_terminal_model.vhdl - TESTBENCH-ONLY model of the host terminal behind the
-- J5 serial adapter (PC with a USB UART): receives frames from TXD1 and sends
-- frames to RXD1.
--
-- The test sequence talks to the model through the shared variable `term`
-- (protected type, package uart_model_pkg): queue bytes to send (with optional
-- frame error, bad parity, break or gap), read back what was received, and read the
-- timing and format error counters. Not synthesizable.
--
-- Receive side: samples every bit in its middle, checks start bit, parity and stop
-- bit, and checks that every edge inside a frame lies on a bit boundary
-- (multiple of bit_time from the start edge) within the configured tolerance. That
-- is the baud rate and frame length check of the FPGA transmitter.
-- Send side: optionally waits for RTS (FPGA "can receive") before each character.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package uart_model_pkg is
  constant PAR_NONE : natural := 0;
  constant PAR_EVEN : natural := 1;
  constant PAR_ODD  : natural := 2;

  constant K_NORMAL     : natural := 0;
  constant K_BAD_STOP   : natural := 1;  -- stop bit 0 (framing error)
  constant K_BAD_PARITY : natural := 2;
  constant K_BREAK      : natural := 3;  -- line low for (nbits + 4 + gap_bits) bit times

  constant FLAG_STOP_ERR   : natural := 1;
  constant FLAG_PARITY_ERR : natural := 2;

  type term_t is protected
    procedure configure(p_bit_time : time; p_nbits : natural; p_parity : natural;
                        p_stop_bits : natural; p_tol : time; p_honor_rts : boolean);
    impure function bit_time return time;
    impure function nbits return natural;
    impure function parity return natural;
    impure function stop_bits return natural;
    impure function tol return time;
    impure function honor_rts return boolean;

    procedure send(data : std_logic_vector(7 downto 0); kind : natural := K_NORMAL;
                   gap_bits : natural := 0);
    procedure send_text(text : string);
    impure function tx_idle return boolean;
    procedure tx_next(data : out std_logic_vector(7 downto 0); kind : out natural;
                      gap_bits : out natural; valid : out boolean);
    procedure tx_done;
    procedure set_busy(b : boolean);

    procedure rx_put(data : std_logic_vector(7 downto 0); flags : natural; t0 : time);
    impure function rx_count return natural;
    procedure rx_pop(data : out std_logic_vector(7 downto 0); flags : out natural; t0 : out time);
    impure function rx_start_time(idx : natural) return time;
    procedure rx_flush;
    impure function rx_text return string;

    procedure note_timing_error;
    impure function timing_errors return natural;
    impure function frames_seen return natural;
    procedure note_frame;
    procedure clear_errors;
  end protected;

end package uart_model_pkg;

package body uart_model_pkg is
  type term_t is protected body
    constant QMAX : natural := 4096;
    type byte_arr is array (0 to QMAX - 1) of std_logic_vector(7 downto 0);
    type nat_arr  is array (0 to QMAX - 1) of natural;

    variable c_bit_time  : time    := 104166 ns;
    variable c_nbits     : natural := 8;
    variable c_parity    : natural := PAR_NONE;
    variable c_stop      : natural := 1;
    variable c_tol       : time    := 2 us;
    variable c_honor_rts : boolean := false;

    variable txq_d : byte_arr;
    variable txq_k : nat_arr;
    variable txq_g : nat_arr;
    variable tx_head, tx_tail : natural := 0;
    variable tx_busy : boolean := false;

    variable rxq_d : byte_arr;
    variable rxq_f : nat_arr;
    type time_arr is array (0 to QMAX - 1) of time;
    variable rxq_t : time_arr;
    variable rx_head, rx_tail : natural := 0;

    variable n_timing : natural := 0;
    variable n_frames : natural := 0;

    procedure configure(p_bit_time : time; p_nbits : natural; p_parity : natural;
                        p_stop_bits : natural; p_tol : time; p_honor_rts : boolean) is
    begin
      c_bit_time := p_bit_time; c_nbits := p_nbits; c_parity := p_parity;
      c_stop := p_stop_bits; c_tol := p_tol; c_honor_rts := p_honor_rts;
    end procedure;

    impure function bit_time return time is begin return c_bit_time; end function;
    impure function nbits return natural is begin return c_nbits; end function;
    impure function parity return natural is begin return c_parity; end function;
    impure function stop_bits return natural is begin return c_stop; end function;
    impure function tol return time is begin return c_tol; end function;
    impure function honor_rts return boolean is begin return c_honor_rts; end function;

    procedure send(data : std_logic_vector(7 downto 0); kind : natural := K_NORMAL;
                   gap_bits : natural := 0) is
    begin
      assert tx_tail - tx_head < QMAX report "uart model: send queue full" severity failure;
      txq_d(tx_tail mod QMAX) := data;
      txq_k(tx_tail mod QMAX) := kind;
      txq_g(tx_tail mod QMAX) := gap_bits;
      tx_tail := tx_tail + 1;
    end procedure;

    procedure send_text(text : string) is
    begin
      for i in text'range loop
        send(std_logic_vector(to_unsigned(character'pos(text(i)), 8)));
      end loop;
    end procedure;

    impure function tx_idle return boolean is
    begin
      return tx_head = tx_tail and not tx_busy;
    end function;

    procedure tx_next(data : out std_logic_vector(7 downto 0); kind : out natural;
                      gap_bits : out natural; valid : out boolean) is
    begin
      if tx_head = tx_tail then
        valid := false;
        data := (others => '0'); kind := 0; gap_bits := 0;
      else
        valid := true;
        data := txq_d(tx_head mod QMAX);
        kind := txq_k(tx_head mod QMAX);
        gap_bits := txq_g(tx_head mod QMAX);
        tx_head := tx_head + 1;
        tx_busy := true;
      end if;
    end procedure;

    procedure tx_done is begin tx_busy := false; end procedure;
    procedure set_busy(b : boolean) is begin tx_busy := b; end procedure;

    procedure rx_put(data : std_logic_vector(7 downto 0); flags : natural; t0 : time) is
    begin
      if rx_tail - rx_head < QMAX then
        rxq_d(rx_tail mod QMAX) := data;
        rxq_f(rx_tail mod QMAX) := flags;
        rxq_t(rx_tail mod QMAX) := t0;
        rx_tail := rx_tail + 1;
      end if;
    end procedure;

    impure function rx_count return natural is begin return rx_tail - rx_head; end function;

    impure function rx_start_time(idx : natural) return time is
    begin
      return rxq_t((rx_head + idx) mod QMAX);
    end function;

    procedure rx_pop(data : out std_logic_vector(7 downto 0); flags : out natural; t0 : out time) is
    begin
      if rx_head = rx_tail then
        data := (others => 'X'); flags := 0; t0 := 0 ns;
        assert false report "uart model: rx_pop on empty log" severity failure;
      else
        data := rxq_d(rx_head mod QMAX);
        flags := rxq_f(rx_head mod QMAX);
        t0 := rxq_t(rx_head mod QMAX);
        rx_head := rx_head + 1;
      end if;
    end procedure;

    procedure rx_flush is begin rx_head := rx_tail; end procedure;

    impure function rx_text return string is
      variable s : string(1 to rx_tail - rx_head);
    begin
      for i in 1 to rx_tail - rx_head loop
        s(i) := character'val(to_integer(unsigned(rxq_d((rx_head + i - 1) mod QMAX))));
      end loop;
      return s;
    end function;

    procedure note_timing_error is begin n_timing := n_timing + 1; end procedure;
    impure function timing_errors return natural is begin return n_timing; end function;
    impure function frames_seen return natural is begin return n_frames; end function;
    procedure note_frame is begin n_frames := n_frames + 1; end procedure;
    procedure clear_errors is begin n_timing := 0; end procedure;
  end protected body;
end package body uart_model_pkg;

library ieee;
use ieee.std_logic_1164.all;
use work.uart_model_pkg.all;

package uart_term_pkg is
  shared variable term : term_t;
end package uart_term_pkg;

-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.uart_model_pkg.all;
use work.uart_term_pkg.all;

entity uart_terminal_model is
  port (
    txd_in   : in  std_logic;   -- FPGA TXD1 as seen by the host
    rxd_out  : out std_logic := '1';  -- host transmit line to FPGA RXD1
    rts_n_in : in  std_logic    -- FPGA RTS1_N (host CTS), only used with honor_rts
  );
end entity uart_terminal_model;

architecture behav of uart_terminal_model is
  signal frame_active : boolean := false;
  signal t_frame0     : time    := 0 ns;
begin
  rx_proc : process
    variable t0      : time;
    variable bt      : time;
    variable data    : std_logic_vector(7 downto 0);
    variable flags   : natural;
    variable ones    : natural;
    variable nb      : natural;
    variable par_bit : std_logic;
  begin
    wait until falling_edge(txd_in);
    bt := term.bit_time;
    nb := term.nbits;
    t0 := now;
    t_frame0 <= t0;
    frame_active <= true;
    flags := 0;
    data := (others => '0');
    wait for bt / 2;
    if to_x01(txd_in) /= '0' then
      term.note_timing_error;
      assert false report "terminal model: start bit not low in its middle" severity error;
    end if;
    ones := 0;
    for i in 0 to nb - 1 loop
      wait for bt;
      data(i) := to_x01(txd_in);
      if to_x01(txd_in) = '1' then ones := ones + 1; end if;
    end loop;
    if term.parity /= PAR_NONE then
      wait for bt;
      par_bit := to_x01(txd_in);
      if par_bit = '1' then ones := ones + 1; end if;
      if (term.parity = PAR_EVEN and (ones mod 2) /= 0) or
         (term.parity = PAR_ODD and (ones mod 2) /= 1) then
        flags := flags + FLAG_PARITY_ERR;
      end if;
    end if;
    wait for bt;
    if to_x01(txd_in) /= '1' then
      flags := flags + FLAG_STOP_ERR;
    end if;
    term.note_frame;
    term.rx_put(data, flags, t0);
    -- keep the edge check window open for further stop bits, but end it before the
    -- next start edge so that edge cannot be missed
    if term.stop_bits > 1 then
      wait for bt / 2 + bt * (term.stop_bits - 1) - bt / 4;
    end if;
    frame_active <= false;
  end process;

  edge_proc : process (txd_in)
    variable off, rem_t : time;
    variable bt : time;
  begin
    if frame_active then
      bt := term.bit_time;
      off := now - t_frame0;
      if off > 0 ns then
        rem_t := off - (off / bt) * bt;
        if rem_t > term.tol and (bt - rem_t) > term.tol then
          term.note_timing_error;
          assert false report "terminal model: TXD1 edge " & time'image(off) &
                              " after the start edge is not on a bit boundary (bit time " &
                              time'image(bt) & ")" severity error;
        end if;
      end if;
    end if;
  end process;

  tx_proc : process
    variable data  : std_logic_vector(7 downto 0);
    variable kind  : natural;
    variable gap   : natural;
    variable valid : boolean;
    variable bt    : time;
    variable ones  : natural;
    variable par   : std_logic;
    variable nb    : natural;

    procedure bit_out(v : std_logic) is
    begin
      rxd_out <= v;
      wait for bt;
    end procedure;
  begin
    rxd_out <= '1';
    wait for 100 ns;
    term.tx_next(data, kind, gap, valid);
    if not valid then
      wait for 200 ns;
    else
      bt := term.bit_time;
      nb := term.nbits;
      if term.honor_rts then
        while to_x01(rts_n_in) /= '0' loop
          wait for 200 ns;
        end loop;
      end if;
      if kind = K_BREAK then
        rxd_out <= '0';
        wait for bt * (nb + 4 + gap);
        rxd_out <= '1';
        gap := 0;
      else
        ones := 0;
        for i in 0 to nb - 1 loop
          if data(i) = '1' then ones := ones + 1; end if;
        end loop;
        bit_out('0');
        for i in 0 to nb - 1 loop
          bit_out(data(i));
        end loop;
        if term.parity /= PAR_NONE then
          if (term.parity = PAR_EVEN and (ones mod 2) = 0) or
             (term.parity = PAR_ODD and (ones mod 2) = 1) then
            par := '0';
          else
            par := '1';
          end if;
          if kind = K_BAD_PARITY then
            par := not par;
          end if;
          bit_out(par);
        end if;
        if kind = K_BAD_STOP then
          bit_out('0');
          rxd_out <= '1';
          wait for bt * term.stop_bits;
        else
          bit_out('1');
          if term.stop_bits > 1 then
            wait for bt * (term.stop_bits - 1);
          end if;
        end if;
      end if;
      if gap > 0 then
        wait for bt * gap;
      end if;
      term.tx_done;
    end if;
  end process;
end architecture behav;
