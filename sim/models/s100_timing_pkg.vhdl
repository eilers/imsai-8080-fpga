-------------------------------------------------------------------------------
-- s100_timing_pkg.vhdl - Min/typ/max delays and corner selection for the
-- TIMING stage of the co-simulation.
--
-- Every delay is a (min, typ, max) triple. The testbench picks a corner and
-- each delay role maps the corner to one of the three values:
--
--   corner      data/gates/FETs/pads  strobe path  enable  disable  CP-A chain
--   C_TYP       typ                   typ          typ     typ      typ
--   C_MIN       min                   min          min     min      min
--   C_MAX       max                   max          max     max      max
--   C_HOLD_WC   min                   max          min     max      max
--   C_SETUP_WC  max                   min          max     min      min
--
-- "Strobe path" is every transceiver and FPGA pad that carries pSYNC, pDBIN,
-- pWR*, MWRT or pSTVAL*; the generator tags them. C_HOLD_WC is the worst case
-- for hold times and bus collisions: addresses and data leave the boards
-- early, strobes late, devices turn on early and off late, and the CP-A
-- stretches MWRT as long as possible. C_SETUP_WC is the mirror image (late
-- data, early strobes, short MWRT). The CP-A chain only follows the corner
-- when the testbench is run with CPA_MODE => "CORNER".
--
-- Sources (all for the supply and temperature range named in the comments;
-- typ values are 25 C data sheet values):
--   74LVC245A  TI SN74LVC245A SCAS218Y, 3.3 V +-0.3 V, -40..85 C
--   74ACT245   onsemi 74AC245/74ACT245, ACT table, 5 V +-0.5 V, -40..85 C;
--              the larger of the tPLH/tPHL (resp. tPZH/tPZL, tPHZ/tPLZ)
--              limits is used because the models have one delay per kind
--   74HCT04/32/02  TI SN74HCT04/32/02, 4.5 V, -40..85 C. The data sheets give
--              no minimum, so min is a placeholder.
-------------------------------------------------------------------------------
package s100_timing_pkg is

  type corner_t is (C_TYP, C_MIN, C_MAX, C_HOLD_WC, C_SETUP_WC);
  type role_t is (R_DATA, R_STROBE, R_ENABLE, R_DISABLE, R_CPA);

  type mmm_t is record
    mn : time;
    tp : time;
    mx : time;
  end record;

  function to_corner(s : string) return corner_t;
  function pick(c : corner_t; r : role_t; d : mmm_t) return time;

  constant LVC245A_TPD  : mmm_t := (mn => 1.5 ns, tp => 3.8 ns,  mx => 6.3 ns);
  constant LVC245A_TEN  : mmm_t := (mn => 1.5 ns, tp => 4.4 ns,  mx => 8.5 ns);
  constant LVC245A_TDIS : mmm_t := (mn => 1.7 ns, tp => 4.1 ns,  mx => 7.5 ns);

  constant ACT245_TPD   : mmm_t := (mn => 1.0 ns, tp => 4.0 ns,  mx => 9.0 ns);
  constant ACT245_TEN   : mmm_t := (mn => 1.5 ns, tp => 5.5 ns,  mx => 12.0 ns);
  constant ACT245_TDIS  : mmm_t := (mn => 1.0 ns, tp => 5.5 ns,  mx => 11.0 ns);

  constant HCT04_TPD    : mmm_t := (mn => 1.0 ns, tp => 14.0 ns, mx => 25.0 ns);
  constant HCT32_TPD    : mmm_t := (mn => 1.0 ns, tp => 15.0 ns, mx => 30.0 ns);
  constant HCT02_TPD    : mmm_t := (mn => 1.0 ns, tp => 11.0 ns, mx => 25.0 ns);

  -- ASSUMPTION, not a data sheet value: TN0702N3-G switching times were not
  -- available; the earlier single value of 10 ns is kept as typ.
  constant FET_TPD      : mmm_t := (mn => 3.0 ns, tp => 10.0 ns, mx => 20.0 ns);

  -- ASSUMPTION, not measured: CP-A chain pWR* -> MWRT (74LS04, 74LS00 x2,
  -- 8T97/74LS367). typ 40 ns is the project assumption. The min is a
  -- placeholder; the max of 60 ns is the upper end of the 45..60 ns range the
  -- timing review derived from 74LS data sheet maxima for three stages.
  constant CPA_MWRT     : mmm_t := (mn => 15.0 ns, tp => 40.0 ns, mx => 60.0 ns);
  -- Value used in every corner unless CPA_MODE => "CORNER" (project decision:
  -- the 40 ns assumption stays until it is measured).
  constant CPA_ASSUMED  : time  := 40 ns;

end package s100_timing_pkg;

package body s100_timing_pkg is

  function to_corner(s : string) return corner_t is
  begin
    if    s = "TYP"      then return C_TYP;
    elsif s = "MIN"      then return C_MIN;
    elsif s = "MAX"      then return C_MAX;
    elsif s = "HOLD_WC"  then return C_HOLD_WC;
    elsif s = "SETUP_WC" then return C_SETUP_WC;
    end if;
    assert false report "unknown CORNER '" & s & "' (TYP, MIN, MAX, HOLD_WC, SETUP_WC)"
      severity failure;
    return C_TYP;
  end function;

  function pick(c : corner_t; r : role_t; d : mmm_t) return time is
  begin
    case c is
      when C_TYP => return d.tp;
      when C_MIN => return d.mn;
      when C_MAX => return d.mx;
      when C_HOLD_WC =>
        case r is
          when R_DATA | R_ENABLE             => return d.mn;
          when R_STROBE | R_DISABLE | R_CPA  => return d.mx;
        end case;
      when C_SETUP_WC =>
        case r is
          when R_DATA | R_ENABLE             => return d.mx;
          when R_STROBE | R_DISABLE | R_CPA  => return d.mn;
        end case;
    end case;
  end function;

end package body s100_timing_pkg;
