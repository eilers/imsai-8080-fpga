-------------------------------------------------------------------------------
-- test_master_8080.vhdl - Slim 8080-style bus sequencer driving the real,
-- unmodified s100_master.vhdl via a second architecture (cosim_seq) of
-- entity s100_application.
--
-- Supports single bus cycles, exact 2-cycle back-to-back (T3->T1) bursts,
-- and continuous back-to-back fetching (reproducing s100_application demo).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.s100_pkg.all;
use work.cosim_ctrl_pkg.all;

architecture cosim_seq of s100_application is
  signal reset     : std_logic;
  signal cyc_req   : std_logic := '0';
  signal cyc_kind  : s100_cycle_t := CYC_MEM_READ;
  signal cyc_m1    : std_logic := '0';
  signal cyc_stack : std_logic := '0';
  signal cyc_addr  : std_logic_vector(23 downto 0) := (others => '0');
  signal cyc_wdata : std_logic_vector(7 downto 0) := (others => '0');
  signal cyc_rdata : std_logic_vector(7 downto 0);
  signal cyc_ack   : std_logic;
  signal int_req   : std_logic;
  signal nmi_req   : std_logic;
  signal in_hold   : std_logic;

  type seq_state_t is (S_IDLE, S_RUN1, S_GAP1, S_RUN2, S_DONE, S_B2B_LOOP);
  signal seq_state : seq_state_t := S_IDLE;
  signal rsp_ack_r : std_logic := '0';
  signal rdata1_r  : std_logic_vector(7 downto 0) := (others => '0');
  signal rdata2_r  : std_logic_vector(7 downto 0) := (others => '0');
  signal cyc_cnt   : natural := 0;
  signal loop_pc   : unsigned(15 downto 0) := (others => '0');
begin

  master : entity work.s100_master
    generic map (
      POC_CLKS => POC_CLKS
    )
    port map (
      clk       => clk,
      bus_in    => bus_in,
      bus_out   => bus_out,
      reset     => reset,
      phi_tick  => open,
      cyc_req   => cyc_req,
      cyc_kind  => cyc_kind,
      cyc_m1    => cyc_m1,
      cyc_stack => cyc_stack,
      cyc_addr  => cyc_addr,
      cyc_wdata => cyc_wdata,
      cyc_rdata => cyc_rdata,
      cyc_ack   => cyc_ack,
      halt      => cosim_cmd.halt_req,
      inte      => cosim_cmd.inte_val,
      int_req   => int_req,
      nmi_req   => nmi_req,
      in_hold   => in_hold
    );

  seq_proc : process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        seq_state <= S_IDLE;
        cyc_req   <= '0';
        rsp_ack_r <= '0';
        cyc_cnt   <= 0;
        loop_pc   <= (others => '0');
      else
        case seq_state is
          when S_IDLE =>
            rsp_ack_r <= '0';
            cyc_req   <= '0';
            if cosim_cmd.b2b_loop = '1' then
              cyc_kind  <= CYC_MEM_READ;
              cyc_m1    <= '1';
              cyc_stack <= '0';
              cyc_addr  <= x"00" & std_logic_vector(loop_pc);
              cyc_wdata <= x"00";
              cyc_req   <= '1';
              seq_state <= S_B2B_LOOP;
            elsif cosim_cmd.req = '1' then
              cyc_kind  <= cosim_cmd.kind;
              cyc_m1    <= cosim_cmd.m1;
              cyc_stack <= cosim_cmd.stack;
              cyc_addr  <= cosim_cmd.addr;
              cyc_wdata <= cosim_cmd.wdata;
              cyc_req   <= '1';
              seq_state <= S_RUN1;
            end if;

          when S_RUN1 =>
            if cyc_ack = '1' then
              cyc_req  <= '0';
              rdata1_r <= cyc_rdata;
              cyc_cnt  <= cyc_cnt + 1;
              if cosim_cmd.b2b_second = '1' then
                -- Drop cyc_req for exactly 1 clk then present cycle 2 before phi_rise
                -- so s100_master transitions directly ST_T3 -> ST_T1 (zero idle cycle).
                seq_state <= S_GAP1;
              else
                rsp_ack_r <= '1';
                seq_state <= S_DONE;
              end if;
            end if;

          when S_GAP1 =>
            cyc_kind  <= cosim_cmd.kind2;
            cyc_m1    <= cosim_cmd.m1_2;
            cyc_stack <= cosim_cmd.stack2;
            cyc_addr  <= cosim_cmd.addr2;
            cyc_wdata <= cosim_cmd.wdata2;
            cyc_req   <= '1';
            seq_state <= S_RUN2;

          when S_RUN2 =>
            if cyc_ack = '1' then
              cyc_req   <= '0';
              rdata2_r  <= cyc_rdata;
              cyc_cnt   <= cyc_cnt + 1;
              rsp_ack_r <= '1';
              seq_state <= S_DONE;
            end if;

          when S_DONE =>
            if cosim_cmd.req = '0' then
              rsp_ack_r <= '0';
              seq_state <= S_IDLE;
            end if;

          when S_B2B_LOOP =>
            -- Matches s100_application.vhdl demo: drops cyc_req for 1 clk on cyc_ack,
            -- then immediately re-asserts cyc_req before the end of T3.
            if cyc_req = '0' then
              if cosim_cmd.b2b_loop = '0' then
                seq_state <= S_IDLE;
              else
                cyc_kind  <= CYC_MEM_READ;
                cyc_m1    <= '1';
                cyc_stack <= '0';
                cyc_addr  <= x"00" & std_logic_vector(loop_pc);
                cyc_req   <= '1';
              end if;
            elsif cyc_ack = '1' then
              cyc_req <= '0';
              loop_pc <= loop_pc + 1;
              cyc_cnt <= cyc_cnt + 1;
            end if;
        end case;
      end if;
    end if;
  end process;

  cosim_rsp.ack       <= rsp_ack_r;
  cosim_rsp.rdata     <= rdata1_r;
  cosim_rsp.rdata2    <= rdata2_r;
  cosim_rsp.reset     <= reset;
  cosim_rsp.in_hold   <= in_hold;
  cosim_rsp.int_req   <= int_req;
  cosim_rsp.nmi_req   <= nmi_req;
  cosim_rsp.cyc_count <= cyc_cnt;

end architecture cosim_seq;
