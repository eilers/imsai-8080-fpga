-------------------------------------------------------------------------------
-- cpu8080_model.vhdl - TESTBENCH-ONLY behavioural Intel 8080 subset.
--
-- Executes real 8080 machine code through the existing master bus sequencer
-- (cosim_cmd / cosim_rsp, see test_master_8080.vhdl) so that every instruction
-- fetch, operand read, memory/stack access and IN/OUT shows up as a real S-100
-- bus cycle (status A2h / 82h / 00h / 86h / 04h / 42h / 10h).
--
-- Written from the public 8080 instruction set description; no third-party code.
-- Supported (the same subset as bootrom/asm8080.py):
--   NOP HLT XCHG PCHL RLC RRC  MOV MVI LXI INX DCX DAD INR DCR
--   ADD SUB ANA XRA ORA CMP  ADI SUI ANI XRI ORI CPI
--   JMP J<cc> CALL RET  IN OUT  LDA STA LDAX STAX  PUSH POP
-- Any other opcode stops the simulation with a failure (no silent NOP).
-- Flags: Z S C P are modelled, AC is not (no DAA / ADC / SBB in the subset).
--
-- Timing is approximate: every bus cycle takes what the master sequencer needs
-- (3 T states), and instructions with internal states (MOV r,r, INX, CALL, ...)
-- wait the missing T states so that the cycle spacing is close to a 2 MHz 8080.
-- It is NOT cycle exact (M1 is 3 T states on the bus here, not 4 or 5).
--
-- run = '0': the model leaves the bus to the test sequence. RESET (rsp.reset)
-- restarts it at address 0 like the CPU reset pin. halted = '1' after HLT.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.s100_pkg.all;
use work.cosim_ctrl_pkg.all;

entity cpu8080_model is
  generic (
    T_STATE : time := 500 ns   -- 2 MHz
  );
  port (
    run         : in  std_logic;
    cmd         : out cosim_cmd_t := COSIM_CMD_INIT;
    rsp         : in  cosim_rsp_t;
    halted      : out std_logic := '0';
    instr_count : out natural := 0;
    pc_out      : out std_logic_vector(15 downto 0) := (others => '0')
  );
end entity cpu8080_model;

architecture behav of cpu8080_model is
begin
  process
    type reg_file_t is array (0 to 7) of unsigned(7 downto 0);
    variable r  : reg_file_t := (others => x"00");  -- B C D E H L (M unused) A
    variable pc : unsigned(15 downto 0) := (others => '0');
    variable sp : unsigned(15 downto 0) := (others => '0');
    variable fz, fs, fc, fp : std_logic := '0';
    variable count   : natural := 0;
    variable aborted : boolean := false;
    variable extra   : natural;
    variable op      : std_logic_vector(7 downto 0);
    variable tmp8, imm8 : unsigned(7 downto 0);
    variable tmp16   : unsigned(15 downto 0);
    variable sum9    : unsigned(8 downto 0);
    variable sum17   : unsigned(16 downto 0);
    variable v16     : unsigned(15 downto 0);
    variable cond_ok : boolean;
    constant IA : natural := 7;

    procedure cycle(kind : s100_cycle_t; m1 : std_logic; stack : std_logic;
                    addr : unsigned(15 downto 0); wdata : unsigned(7 downto 0);
                    rdata : out unsigned(7 downto 0)) is
    begin
      if rsp.reset = '1' then
        aborted := true;
        rdata := x"00";
        return;
      end if;
      cmd.kind  <= kind;
      cmd.m1    <= m1;
      cmd.stack <= stack;
      cmd.addr  <= x"00" & std_logic_vector(addr);
      cmd.wdata <= std_logic_vector(wdata);
      cmd.req   <= '1';
      wait until rsp.ack = '1' or rsp.reset = '1';
      if rsp.reset = '1' and rsp.ack /= '1' then
        cmd.req <= '0';
        aborted := true;
        rdata := x"00";
        return;
      end if;
      rdata := unsigned(rsp.rdata);
      cmd.req <= '0';
      wait until rsp.ack = '0' or rsp.reset = '1';
    end procedure;

    procedure rd_mem(addr : unsigned(15 downto 0); data : out unsigned(7 downto 0)) is
    begin
      cycle(CYC_MEM_READ, '0', '0', addr, x"00", data);
    end procedure;

    procedure wr_mem(addr : unsigned(15 downto 0); data : unsigned(7 downto 0)) is
      variable d : unsigned(7 downto 0);
    begin
      cycle(CYC_MEM_WRITE, '0', '0', addr, data, d);
    end procedure;

    procedure push16(v : unsigned(15 downto 0)) is
      variable d : unsigned(7 downto 0);
    begin
      sp := sp - 1;
      cycle(CYC_MEM_WRITE, '0', '1', sp, v(15 downto 8), d);
      sp := sp - 1;
      cycle(CYC_MEM_WRITE, '0', '1', sp, v(7 downto 0), d);
    end procedure;

    procedure pop16(v : out unsigned(15 downto 0)) is
      variable l, h : unsigned(7 downto 0);
    begin
      cycle(CYC_MEM_READ, '0', '1', sp, x"00", l);
      sp := sp + 1;
      cycle(CYC_MEM_READ, '0', '1', sp, x"00", h);
      sp := sp + 1;
      v := h & l;
    end procedure;

    procedure fetch8(v : out unsigned(7 downto 0)) is
    begin
      rd_mem(pc, v);
      pc := pc + 1;
    end procedure;

    procedure fetch16(v : out unsigned(15 downto 0)) is
      variable l, h : unsigned(7 downto 0);
    begin
      fetch8(l);
      fetch8(h);
      v := h & l;
    end procedure;

    function parity_even(v : unsigned(7 downto 0)) return std_logic is
      variable x : std_logic := '1';
    begin
      for i in 0 to 7 loop
        x := x xor v(i);
      end loop;
      return x;
    end function;

    procedure set_zsp(v : unsigned(7 downto 0)) is
    begin
      if v = 0 then fz := '1'; else fz := '0'; end if;
      fs := v(7);
      fp := parity_even(v);
    end procedure;

    impure function pair_get(idx : natural) return unsigned is
    begin
      case idx is
        when 0 => return r(0) & r(1);
        when 1 => return r(2) & r(3);
        when 2 => return r(4) & r(5);
        when others => return sp;
      end case;
    end function;

    procedure pair_set(idx : natural; v : unsigned(15 downto 0)) is
    begin
      case idx is
        when 0 => r(0) := v(15 downto 8); r(1) := v(7 downto 0);
        when 1 => r(2) := v(15 downto 8); r(3) := v(7 downto 0);
        when 2 => r(4) := v(15 downto 8); r(5) := v(7 downto 0);
        when others => sp := v;
      end case;
    end procedure;

    -- Register operand (index 6 = memory at HL).
    procedure get_reg(idx : natural; v : out unsigned(7 downto 0)) is
    begin
      if idx = 6 then
        rd_mem(r(4) & r(5), v);
      else
        v := r(idx);
      end if;
    end procedure;

    procedure put_reg(idx : natural; v : unsigned(7 downto 0)) is
    begin
      if idx = 6 then
        wr_mem(r(4) & r(5), v);
      else
        r(idx) := v;
      end if;
    end procedure;

    -- sel: 0 ADD, 2 SUB, 4 ANA, 5 XRA, 6 ORA, 7 CMP
    procedure alu(sel : natural; b : unsigned(7 downto 0)) is
      variable a : unsigned(7 downto 0);
      variable res : unsigned(7 downto 0);
    begin
      a := r(IA);
      case sel is
        when 0 =>
          sum9 := ('0' & a) + ('0' & b);
          res := sum9(7 downto 0);
          fc := sum9(8);
          r(IA) := res;
        when 2 | 7 =>
          sum9 := ('0' & a) - ('0' & b);
          res := sum9(7 downto 0);
          fc := sum9(8);
          if sel = 2 then r(IA) := res; end if;
        when 4 =>
          res := a and b; fc := '0'; r(IA) := res;
        when 5 =>
          res := a xor b; fc := '0'; r(IA) := res;
        when 6 =>
          res := a or b; fc := '0'; r(IA) := res;
        when others =>
          assert false report "cpu8080_model: unsupported ALU operation (ADC/SBB)" severity failure;
          res := a;
      end case;
      set_zsp(res);
    end procedure;

    impure function cc_true(cc : natural) return boolean is
    begin
      case cc is
        when 0 => return fz = '0';
        when 1 => return fz = '1';
        when 2 => return fc = '0';
        when 3 => return fc = '1';
        when 4 => return fp = '0';
        when 5 => return fp = '1';
        when 6 => return fs = '0';
        when others => return fs = '1';
      end case;
    end function;

    impure function flags_byte return unsigned is
      variable f : std_logic_vector(7 downto 0);
    begin
      f := fs & fz & '0' & '0' & '0' & fp & '1' & fc;
      return unsigned(f);
    end function;
  begin
    halted <= '0';
    cmd <= COSIM_CMD_INIT;
    wait until run = '1';
    loop
      -- reset: PC = 0, wait until RESET is released
      if rsp.reset = '1' then
        cmd.req <= '0';
        pc := (others => '0');
        halted <= '0';
        wait until rsp.reset = '0';
        wait for 2 * T_STATE;
      end if;
      if run = '0' then
        cmd.req <= '0';
        wait until run = '1';
      end if;
      aborted := false;
      extra := 1;
      pc_out <= std_logic_vector(pc);
      cycle(CYC_MEM_READ, '1', '0', pc, x"00", tmp8);
      pc := pc + 1;
      op := std_logic_vector(tmp8);

      if not aborted then
        case op(7 downto 6) is
          when "01" =>
            if op = x"76" then
              halted <= '1';
              extra := 4;
              wait for extra * T_STATE;
              wait until rsp.reset = '1' or run = '0';
              halted <= '0';
              extra := 0;
            else
              get_reg(to_integer(unsigned(op(2 downto 0))), tmp8);
              put_reg(to_integer(unsigned(op(5 downto 3))), tmp8);
              if op(2 downto 0) /= "110" and op(5 downto 3) /= "110" then extra := 2; end if;
            end if;

          when "10" =>
            if op(5 downto 3) = "001" or op(5 downto 3) = "011" then
              assert false report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
            end if;
            get_reg(to_integer(unsigned(op(2 downto 0))), tmp8);
            alu(to_integer(unsigned(op(5 downto 3))), tmp8);

          when "00" =>
            case op(2 downto 0) is
              when "000" =>
                assert op = x"00" report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
              when "001" =>
                if op(3) = '0' then
                  fetch16(tmp16);
                  pair_set(to_integer(unsigned(op(5 downto 4))), tmp16);
                else
                  tmp16 := pair_get(2);
                  v16   := pair_get(to_integer(unsigned(op(5 downto 4))));
                  sum17 := ('0' & tmp16) + ('0' & v16);
                  pair_set(2, sum17(15 downto 0));
                  fc := sum17(16);
                  extra := 7;
                end if;
              when "010" =>
                if op = x"02" or op = x"12" then
                  wr_mem(pair_get(to_integer(unsigned(op(5 downto 4)))), r(IA));
                elsif op = x"0A" or op = x"1A" then
                  rd_mem(pair_get(to_integer(unsigned(op(5 downto 4)))), tmp8);
                  r(IA) := tmp8;
                elsif op = x"32" then
                  fetch16(tmp16);
                  wr_mem(tmp16, r(IA));
                elsif op = x"3A" then
                  fetch16(tmp16);
                  rd_mem(tmp16, tmp8);
                  r(IA) := tmp8;
                else
                  assert false report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
                end if;
              when "011" =>
                tmp16 := pair_get(to_integer(unsigned(op(5 downto 4))));
                if op(3) = '0' then tmp16 := tmp16 + 1; else tmp16 := tmp16 - 1; end if;
                pair_set(to_integer(unsigned(op(5 downto 4))), tmp16);
                extra := 2;
              when "100" | "101" =>
                get_reg(to_integer(unsigned(op(5 downto 3))), tmp8);
                if op(0) = '0' then tmp8 := tmp8 + 1; else tmp8 := tmp8 - 1; end if;
                set_zsp(tmp8);
                put_reg(to_integer(unsigned(op(5 downto 3))), tmp8);
                if op(5 downto 3) /= "110" then extra := 2; end if;
              when "110" =>
                fetch8(imm8);
                put_reg(to_integer(unsigned(op(5 downto 3))), imm8);
              when others =>
                if op = x"07" then
                  fc := r(IA)(7);
                  r(IA) := r(IA)(6 downto 0) & r(IA)(7);
                elsif op = x"0F" then
                  fc := r(IA)(0);
                  r(IA) := r(IA)(0) & r(IA)(7 downto 1);
                else
                  assert false report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
                end if;
            end case;

          when others =>
            case op(2 downto 0) is
              when "001" =>
                if op(3) = '0' then
                  pop16(tmp16);
                  if op(5 downto 4) = "11" then
                    r(IA) := tmp16(15 downto 8);
                    fs := tmp16(7); fz := tmp16(6); fp := tmp16(2); fc := tmp16(0);
                  else
                    pair_set(to_integer(unsigned(op(5 downto 4))), tmp16);
                  end if;
                elsif op = x"C9" then
                  pop16(tmp16);
                  pc := tmp16;
                elsif op = x"E9" then
                  pc := r(4) & r(5);
                  extra := 2;
                else
                  assert false report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
                end if;
              when "010" =>
                fetch16(tmp16);
                if cc_true(to_integer(unsigned(op(5 downto 3)))) then
                  pc := tmp16;
                end if;
              when "011" =>
                case op(5 downto 3) is
                  when "000" =>
                    fetch16(tmp16);
                    pc := tmp16;
                  when "010" =>  -- OUT
                    fetch8(imm8);
                    cycle(CYC_IO_WRITE, '0', '0', imm8 & imm8, r(IA), tmp8);
                  when "011" =>  -- IN
                    fetch8(imm8);
                    cycle(CYC_IO_READ, '0', '0', imm8 & imm8, x"00", tmp8);
                    r(IA) := tmp8;
                  when "101" =>  -- XCHG
                    tmp16 := r(4) & r(5);
                    r(4) := r(2); r(5) := r(3);
                    r(2) := tmp16(15 downto 8); r(3) := tmp16(7 downto 0);
                  when others =>
                    assert false report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
                end case;
              when "101" =>
                if op(3) = '0' then
                  if op(5 downto 4) = "11" then
                    tmp16 := r(IA) & flags_byte;
                  else
                    tmp16 := pair_get(to_integer(unsigned(op(5 downto 4))));
                  end if;
                  push16(tmp16);
                  extra := 2;
                elsif op = x"CD" then
                  fetch16(tmp16);
                  push16(pc);
                  pc := tmp16;
                  extra := 2;
                else
                  assert false report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
                end if;
              when "110" =>
                fetch8(imm8);
                case op(5 downto 3) is
                  when "000" => alu(0, imm8);
                  when "010" => alu(2, imm8);
                  when "100" => alu(4, imm8);
                  when "101" => alu(5, imm8);
                  when "110" => alu(6, imm8);
                  when "111" => alu(7, imm8);
                  when others =>
                    assert false report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
                end case;
              when others =>
                assert false report "cpu8080_model: unsupported opcode " & to_hstring(op) severity failure;
            end case;
        end case;
      end if;

      if not aborted then
        count := count + 1;
        instr_count <= count;
        if extra > 0 then
          wait for extra * T_STATE;
        end if;
      end if;
    end loop;
  end process;
end architecture behav;
