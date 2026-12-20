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
-- Sources (see sim/docs/timing-sources.md for full table, URLs, conditions):
--   74LVC245A      TI SN74LVC245A SCAS218X, 3.3 V +-0.3 V, -40..85 C, CL=50 pF
--   74ACT245       TI SN74ACT245 SCAS452H & onsemi 74ACT245/D (identical limits),
--                  5 V +-0.5 V, -40..85 C, CL=50 pF; envelope across H/L edges
--   74HCT04/32/02  TI SN74HCT04/32/02 (SCLS042F/064G/065G), 4.5 V, -40..85 C,
--                  CL=50 pF (Nexperia 74HC_HCT* matches max). No min specified.
--   TN0702N3-G     Microchip DS20005941A, TA=25 C, VDD=20 V, ID=0.5 A, RGEN=25 R.
--                  Only max switching times specified (td(ON)=20, td(OFF)=30,
--                  tr=20, tf=20 ns); no min/typ; RC pull-up not modeled here.
--   CP-A MWRT      4-stage chain from imsai_cp-a.kicad_sch & IMSAI CP-A Rev 4
--                  manual: U25A/B/C (SN7400, TI SDLS025D) + U24 (N8T97, Signetics
--                  1977 / Philips 1984). Parastream ECO 24-0001 variant (SN74LS00)
--                  is provided as CPA_MWRT_ECO_LS.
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

  -- datasheet (mn/tp/mx: TI SCAS218X)
  constant LVC245A_TPD  : mmm_t := (mn => 1.5 ns, tp => 3.8 ns,  mx => 6.3 ns);
  constant LVC245A_TEN  : mmm_t := (mn => 1.5 ns, tp => 4.4 ns,  mx => 8.5 ns);
  constant LVC245A_TDIS : mmm_t := (mn => 1.7 ns, tp => 4.1 ns,  mx => 7.5 ns);

  -- datasheet (mn/tp/mx: TI SCAS452H & onsemi 74ACT245/D)
  constant ACT245_TPD   : mmm_t := (mn => 1.0 ns, tp => 4.0 ns,  mx => 9.0 ns);
  constant ACT245_TEN   : mmm_t := (mn => 1.5 ns, tp => 5.5 ns,  mx => 12.0 ns);
  constant ACT245_TDIS  : mmm_t := (mn => 1.0 ns, tp => 5.5 ns,  mx => 11.0 ns);

  -- mn: placeholder (not in datasheet); tp/mx: datasheet (TI SCLS042F/064G/065G)
  constant HCT04_TPD    : mmm_t := (mn => 1.0 ns, tp => 14.0 ns, mx => 25.0 ns);
  constant HCT32_TPD    : mmm_t := (mn => 1.0 ns, tp => 15.0 ns, mx => 30.0 ns);
  constant HCT02_TPD    : mmm_t := (mn => 1.0 ns, tp => 11.0 ns, mx => 25.0 ns);

  -- mn/tp: placeholder (not in datasheet); mx: datasheet td(OFF) max (Microchip
  -- DS20005941A; note td(OFF)+tf = 50 ns max and RC pull-up is extra).
  constant FET_TPD      : mmm_t := (mn => 3.0 ns, tp => 10.0 ns, mx => 30.0 ns);

  -- CP-A chain pWR* rising -> MWRT falling (hold-critical):
  --   U25A (tPHL) + U25B (tPLH) + U25C (tPHL) + U24 (tPHL)
  -- Variant A (imsai_cp-a.kicad_sch & original CP-A Rev 4: 3x SN7400 + N8T97):
  --   mn: placeholder 3x3 ns + datasheet 3 ns (8T97) = 12 ns
  --   tp: datasheet 7 + 11 + 7 + 9 = 34 ns
  --   mx: datasheet 15 + 22 + 15 + 13 = 65 ns (rising edge pWR* fall->MWRT rise: 71 ns)
  constant CPA_MWRT        : mmm_t := (mn => 12.0 ns, tp => 34.0 ns, mx => 65.0 ns);
  -- Variant B (Parastream ECO 24-0001: 3x SN74LS00 + N8T97):
  --   mn: placeholder 3x3 ns + datasheet 3 ns = 12 ns; tp: datasheet 10+9+10+9 = 38 ns;
  --   mx: datasheet 15+15+15+13 = 58 ns
  constant CPA_MWRT_ECO_LS : mmm_t := (mn => 12.0 ns, tp => 38.0 ns, mx => 58.0 ns);
  -- placeholder (project assumption): used unless CPA_MODE => "CORNER" until measured.
  constant CPA_ASSUMED     : time  := 40 ns;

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
