# Checklist: Vivado runs of the client card (Rev. 2)

**Status: Run A, Run B and optional Run C were run on 22 December 2026 on pull request 9 head `52cf3d7`.** Vivado 2022.2 is installed on Stefan's Bazzite machine as the Flathub package `com.github.corna.Vivado`. The documented start is `flatpak run com.github.corna.Vivado`. The runs used the host launcher `/home/bazzite/.local/share/digital-ide/vivado-bin/vivado` through `VIVADO_CMD`, because sourcing `settings64.sh` on the host failed on `libtinfo.so.5`. Results are in [REMAINING_CHECKS.md](REMAINING_CHECKS.md). Timing was met on all three client builds. `report_io` showed the `exp` pull-ups. DRC reported warnings and no errors. CDC reported Critical CDC-1 items. `f_phlda` to `ls_ctl_tx_oe_n` had no path because `ls_ctl_tx_oe_n` was constant 1. The SIO-2 plus boot ROM log has `CRITICAL WARNING` lines: the implementation re-read of the XDC did not find the `ASYNC_REG` cells that synthesis had already marked. The design was not changed after those findings.

Abbreviations (explained at first mention): **XDC** = Xilinx Design Constraints (pin and timing constraints); **LOC** = pin assignment (`PACKAGE_PIN`); **IOSTANDARD** = electrical level standard of a pin; **LVCMOS33** = Low-Voltage CMOS at 3.3 V; **DRC** = Design Rule Check (design-rule check in Vivado); **WNS/WHS** = Worst Negative Slack / Worst Hold Slack (worst setup or hold margin); **LUT/FF/BRAM** = Look-Up Table, Flip-Flop, Block RAM; **SIO-2** = serial personality (IMSAI SIO-2 style); **J5 profile "serial v1"** = assignment of the 16 expansion lines `exp[0..15]`; **CDC** = Clock Domain Crossing.

## 1. Preparation

```bash
git clone <Repository> && cd imsai-8080-fpga      # or: git pull in the existing clone
git checkout cursor/harmful-circuit-checks-4bce && git pull
export VIVADO_CMD='flatpak run com.github.corna.Vivado'   # documented Flathub start
# The 22 December 2026 pad-delay run and the remaining-check runs used:
# export VIVADO_CMD=/home/bazzite/.local/share/digital-ide/vivado-bin/vivado
python3 vivado/test/test_parse_timing_reports.py   # optional: parser self-test, does not need Vivado
```

Device: `xc7a15tcsg324-1` (TE0725). Please note the Vivado version with the result.

## 2. Commands

Client only (the master is not needed here). Each configuration in its own directory so that nothing is overwritten. The runtime values for the simulation (`sim/models/fpga_pad_delays_pkg.vhdl`) are written only when master and client run together with the default configuration.

```bash
# Quick test (synthesis only, minutes): catches syntax errors and missing files
vivado/run_vivado.sh --which client --synth-only --out vivado/out_client_default_synth

# Run A: default configuration (ENABLE_RAM=true, ENABLE_SIO2=false, ENABLE_BOOTROM=false)
vivado/run_vivado.sh --which client --out vivado/out_client_default

# Run B: SIO-2 configuration (RAM + serial personality)
VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" vivado/run_vivado.sh --which client --out vivado/out_client_sio2

# optional Run C: SIO-2 + boot ROM
VIVADO_GENERICS="ENABLE_SIO2=true ENABLE_BOOTROM=true ADP_FORCE_ENABLE=true" vivado/run_vivado.sh --which client --out vivado/out_client_sio2_rom
```

The generics appear in the header of the log file (`<out>/client_vivado.log`, line `timing_reports.tcl: top s100_client_main, generics: ...`) and in the line of the `synth_design` call. **Check that both `ENABLE_SIO2 true` and `ADP_FORCE_ENABLE true` appear there for Run B and Run C.** Without `ADP_FORCE_ENABLE`, the adapter buffers stay disabled and the DB9 transfers nothing. The 22 December 2026 runs accepted the VHDL boolean spelling `true`/`false`: Run A used `ENABLE_RAM true ENABLE_SIO2 false ENABLE_BOOTROM false`, and Run B and Run C used `ENABLE_SIO2=true` and `ADP_FORCE_ENABLE=true`.

## 3. What to read (per run, in `<out>/`)

| File | What to watch for | Expectation |
|---|---|---|
| `client_vivado.log` | Lines `ERROR`, `CRITICAL WARNING`, `[Synth 8-...]` with `usart8251`, `personality_sio2`; "ignored"/"unconnected"/"constant driver" on `exp`; the generics line | no `ERROR`; no `CRITICAL WARNING` except those named below; generics as intended |
| `client_utilization_synth.rpt`, `client_utilization.rpt` | LUT, FF, block RAM (`RAMB36`/`RAMB18`) | The 64-KiB RAM (`ram_t` 0..65535 x 8 bit) needs 512 kbit, that is 16 of the 25 RAMB36 of the XC7A15T (device counts from memory). Expected: RAM as block RAM, not as LUT RAM or flip-flops. SIO-2 (FIFO 16 x 8 bit) and boot ROM (256 bytes) should fit in LUT RAM/LUTs; total well below 50% of the LUTs |
| `client_io.rpt` | Pin table: `exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`, `exp[8]`, `exp[9]` with Pull Type `PULLUP`; all 86 ports with `LVCMOS33`; `exp[0..15]` in bank 35 | as in the XDC; no port without LOC |
| `client_drc.rpt` (after route), `client_drc_synth.rpt` | Rules `NSTD-1`/`UCIO-1` (port without IOSTANDARD/LOC), `CFGBVS-1`, `BIVC`/bank voltage, warnings about pull-ups on ports without a buffer | no `Error`; no `NSTD-1`/`UCIO-1`. A warning about a `PULLUP` on a port that has no buffer in the default configuration (all `exp` pins are constantly high-impedance there) is possible and harmless |
| `client_check_timing.rpt` | `no_input_delay`, `no_output_delay`, `unconstrained_internal_endpoints`, `no_clock` | Ports `f_*`, `exp[*]`, `ls_*`, `ui_*` without `set_input_delay`/`set_output_delay` will probably be named: **intentional** (asynchronous bus lines, excluded by `set_false_path`, a decision from the earlier XDC proposal). Not expected: `no_clock` on registers, a port that is unintentionally without LOC, unconstrained internal endpoints |
| `client_timing_summary.rpt` | WNS/WHS/TNS, `clk_100mhz`, "unconstrained" section | WNS ≥ 0 and WHS ≥ 0 for `clk_100mhz` (10 ns). Both configurations should meet timing at 100 MHz |
| `client_timing_paths.rpt` | `set_max_delay` pad to pad: `f_pdbin` → `ls_di_tx_oe_n` (12 ns), `f_phlda` → `ls_ctl_tx_oe_n` (12 ns), `f_phlda` → `ls_di_tx_oe_n` (12 ns); the three strobe outputs `f_psync_o`, `f_pdbin_o`, `f_pwr_n_o` (clock to pad at most 9 ns) | On 22 December 2026, `f_pdbin` to `ls_di_tx_oe_n` and `f_phlda` to `ls_di_tx_oe_n` were under 12 ns on every client build. `f_phlda` to `ls_ctl_tx_oe_n` had no path, because `ls_ctl_tx_oe_n` was constant 1. `f_psync_o` arrived at 8.709 ns and `f_pdbin_o` at 8.686 ns. `f_pwr_n_o` is constant, so no strobe path was reported. See `REMAINING_CHECKS.md`. |
| `client_cdc.rpt` | Synchronizer chains (`*_meta`, `*_s`, `*_sync`) recognized as safe (ASYNC_REG from the XDC); in Run B, additionally the chains `rxd_m/rxd_s`, `cts_m/cts_s`, `dsr_m/dsr_s` in `usart8251.vhdl` (2 flip-flops, **without** ASYNC_REG in the XDC) | The 22 December 2026 reports were written. A clean CDC result was not met: default client and SIO-2 client each had 26 CDC-1 Critical items, and the boot ROM build had 51. `cts_m`/`cts_s` was absent because synthesis removed it. See `REMAINING_CHECKS.md`. |
| `client_methodology.rpt` | Notes on clocks, unconstrained paths | informative, not required |
| `client_clock_interaction.rpt` | Clock domains | only `clk_100mhz` (bus clocks are data, not a clock) |

## 4. Expected result

- Run A, Run B and Run C on 22 December 2026: synthesis, placement, and routing completed without `ERROR`; DRC reported warnings and no errors; WNS and WHS were at least 0 at 100 MHz. The live pad-to-pad paths and the reported strobes met the limits. `f_phlda` to `ls_ctl_tx_oe_n` had no path.
- Run B compared with A: 596 look-up tables and 472 flip-flops, against 284 and 270. Both use 16 RAMB36. Run C uses 631 look-up tables, 500 flip-flops, 16 RAMB36 and 1 RAMB18.
- The SIO-2 plus boot ROM log has 10 `CRITICAL WARNING` lines: the implementation re-read of the XDC did not find `ASYNC_REG` cells that synthesis had marked.

## 5. Which results would change the design

| Finding | Consequence |
|---|---|
| `ERROR` at `synth_design` in `usart8251.vhdl`/`personality_sio2.vhdl` (construct that cannot be synthesized, VHDL-2008 support) | Adapt the personality source; pass the error message on verbatim |
| `-generic ENABLE_SIO2=true` or `-generic ADP_FORCE_ENABLE=true` is not accepted | The 22 December 2026 runs accepted these generics. If a later run rejects them, change the spelling in the Tcl. |
| 64-KiB RAM is not mapped as block RAM (LUT RAM or flip-flops, LUT count in Run A in the five-digit range) | Change the RAM description in `personality_ram4a4.vhdl` to the block-RAM pattern (synchronous read); a new simulation is needed |
| Pad-to-pad > 12 ns or clearly close to 70 ns | Change the logic on the path (`ls_di_tx_oe_n`, `ls_ctl_tx_oe_n`), reassess the limit, update the simulation pad delays |
| Strobe output > 9 ns clock-to-pad | Recalculate the design or port-plan Section 8.2; coordinate master/client strobe timing with the timing owner |
| WNS < 0 in Run B, but not in A | Inspect the path in `client_timing_summary.rpt` (probably FIFO/baud divider); pipelining in the USART |
| Missing `PULLUP` entries in `client_io.rpt`, `UCIO-1`/`NSTD-1` | Check the XDC. The 22 December 2026 `report_io` showed the `exp` pull-ups. A missing entry would mean a later XDC change, or a port is unassigned |
| `CRITICAL WARNING` "set_false_path ... no valid object" or similar at the end of the XDC | The exceptions for `exp[*]` do not take effect; check the XDC patterns |
| Double driver / `Multiple drivers` on `exp` | Check `s100_client_main.vhdl` |

## 6. Feedback

The 22 December 2026 results are in [REMAINING_CHECKS.md](REMAINING_CHECKS.md). `report_io` showed pull-ups on `exp[8]` and `exp[9]`. `exp[6]` has no FPGA pull-up. `DRIVE` and `SLEW` on the expansion outputs are still unset. CDC Critical findings and the missing `f_phlda` to `ls_ctl_tx_oe_n` path are recorded and not fixed.

## 7. What is deliberately omitted here

- No `set_input_delay`/`set_output_delay` for the asynchronous serial inputs (`exp[1]`, `exp[3]`, `exp[5]`, `exp[7]`). The paths are taken out of the analysis by `set_false_path`.
- No change to PACKAGE_PIN/LOC. All 16 `exp` rows were checked against the J5 profile (`j5-profile-serial-v1.csv`): ball, module connector, bank pin, and J5 pin (5 + 2n) match.
- No master run in this checklist (its timing belongs to the other assignment).
