# Vivado remaining checks, overlay and synchronizer fixes on pull request 9

Vivado 2022.2 ran on 22 December 2026 for the master, the default client, the
SIO-2 client, and the optional SIO-2 plus boot ROM client. Hardware was not
programmed. The sources are the overlay-mask, PHANTOM\* drive, and unused
synchronizer changes on top of pull request 9 head
`33aa89cc021ce772dd80289135043283d07eeffc`.

Abbreviations: **CDC** = clock-domain crossing; **DRC** = design rule check;
**FPGA** = Field Programmable Gate Array; **IOB** = Input/Output Block;
**IOSTANDARD** = electrical level standard of a pin; **LOC** = pin assignment
(`PACKAGE_PIN`); **LVCMOS33** = Low-Voltage CMOS at 3.3 V; **PHANTOM\*** = the
S-100 line that disables memory cards so a boot ROM can answer, active low;
**SIO-2** = serial personality (IMSAI SIO-2 style); **WHS** = Worst Hold Slack;
**WNS** = Worst Negative Slack; **XDC** = Xilinx Design Constraints.

## Run identity

| Item | Value |
|---|---|
| Parent head | `33aa89cc021ce772dd80289135043283d07eeffc` |
| Vivado | v2022.2 (64-bit), SW Build 3671981 |
| Launcher | `/home/bazzite/.local/share/digital-ide/vivado-bin/vivado` through `VIVADO_CMD` |
| Part | `xc7a15tcsg324-1` |
| Reports | `vivado/out/phantom-fix/` (git-ignored) |

## Commands

```bash
export VIVADO_CMD=/home/bazzite/.local/share/digital-ide/vivado-bin/vivado
vivado/run_vivado.sh --which both --no-parse --out vivado/out/phantom-fix/default
VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --no-parse --out vivado/out/phantom-fix/client_sio2
VIVADO_GENERICS="ENABLE_SIO2=true ENABLE_BOOTROM=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --no-parse --out vivado/out/phantom-fix/client_sio2_rom
```

Master: finished 18:30:29 Europe/Berlin, exit 0.
Default client: finished 18:31:37 Europe/Berlin, exit 0.
SIO-2 client: finished 18:32:52 Europe/Berlin, exit 0.
SIO-2 plus boot ROM: finished 18:34:08 Europe/Berlin, exit 0.

The boot ROM checkpoint contains `drive_r_reg` as an `FDRE` with the clock
inverted, which is the falling-edge PHANTOM\* drive register.

## Timing

All four builds printed `All user specified timing constraints are met.`

| Build | WNS | WHS | Result |
|---|---|---|---|
| Master | +2.138 ns | +0.122 ns | pass |
| Default client | +0.256 ns | +0.080 ns | pass |
| SIO-2 client | +0.256 ns | +0.023 ns | pass |
| SIO-2 plus boot ROM | +0.256 ns | +0.023 ns | pass |

Client strobe arrival, clock pin to pad, all three client builds: `f_psync_o`
8.709 ns, `f_pdbin_o` 8.686 ns. Both are at most 9 ns. `f_pwr_n_o` is constant,
so Input/Output Block packing was skipped and no strobe path was reported.

Pad-to-pad, 12 ns planning limit. The combined report uses `-unique_pins`, so a
later `report_timing` from each start port was used for the two live paths:

| Build | Path | Delay | Slack | Result |
|---|---|---|---|---|
| Master | `f_ssw_dsb_n` → `f_d[7]` | 9.862 ns | +2.138 ns | pass |
| Default client | `f_pdbin` → `ls_di_tx_oe_n` | 9.384 ns | +2.616 ns | pass |
| Default client | `f_phlda` → `ls_di_tx_oe_n` | 9.761 ns | +2.239 ns | pass |
| SIO-2 client | `f_pdbin` → `ls_di_tx_oe_n` | 9.493 ns | +2.507 ns | pass |
| SIO-2 client | `f_phlda` → `ls_di_tx_oe_n` | 9.721 ns | +2.279 ns | pass |
| SIO-2 plus boot ROM | `f_pdbin` → `ls_di_tx_oe_n` | 9.162 ns | +2.838 ns | pass |
| SIO-2 plus boot ROM | `f_phlda` → `ls_di_tx_oe_n` | 9.574 ns | +2.426 ns | pass |
| All three client builds | `f_phlda` → `ls_ctl_tx_oe_n` | no path | — | fail |

On every client build the routed net of `ls_ctl_tx_oe_n` is constant 1. The
output buffer input is the power net, so Vivado reports no path from `f_phlda`.
The 12 ns check for that path therefore did not run on a live combinational
path.

## `report_io`

The implementation flow wrote `report_io` for each build. The pin constraints
were not changed in this run.

## DRC

Pass with warnings. No DRC error, and no `NSTD-1`, `UCIO-1`, or `RTSTAT-10`.

| Build | After route | Warnings |
|---|---|---|
| Master | 50 | `RPBF-3` incomplete I/O buffering on 50 ports |
| Default client | 6 | `RPBF-3` on `f_int_n`, `f_phantom_n`, `f_poc_n`, `f_reset_n`, `f_slave_clr_n`, `f_swo_n` |
| SIO-2 client | 18 | `RPBF-3` 13, DSP pipeline `DPIP-1` 3, `DPOP-1` 1, `DPOP-2` 1 |
| SIO-2 plus boot ROM | 21 | `RPBF-3` 12, `DPIP-1` 3, `DPOP-1` 1, `DPOP-2` 1, `IOSR-1` 4 |

Unused synchronizer chains are no longer kept by `DONT_TOUCH`. The SIO-2
personality does not instantiate the high address bits, the PHANTOM\* chain, or
the Clear To Send chain while `SIO_CTS_ENABLE` is false. The boot ROM does not
instantiate the data chain, and it instantiates the PHANTOM\* chain only when it
does not drive the line. On the master, `int_s` and `nmi_s` keep `ASYNC_REG`
for the benches, and `DONT_TOUCH` was removed so Vivado can drop the unused
second stages. Those two chains are absent from the master CDC report.

## CDC

CDC-1 Critical is zero on every build. Every reported crossing is CDC-3, a
two-flop synchronizer with `ASYNC_REG`. No new false path was added for these
crossings. The existing `set_false_path` from the asynchronous bus ports to
the registers remains.

| Build | CDC-1 Critical | CDC-2 Warning | CDC-3 Info |
|---|---|---|---|
| Master | 0 | 0 | 17 |
| Default client | 0 | 0 | 37 |
| SIO-2 client | 0 | 0 | 61 |
| SIO-2 plus boot ROM | 0 | 0 | 83 |

The boot ROM build reports `f_a[7:0]` into `a_m_lo_reg` and `f_a[15:8]` into
`gen_a_hi.a_m_hi_reg` as CDC-3. The SIO-2 build reports only `f_a[7:0]` into
the serial synchronizer. The USART chains `rxd_m` and `dsr_m` are CDC-3.
`cts_m` is absent while Clear To Send is disabled.

`ASYNC_REG` is a VHDL attribute on the synchronizer signals. The XDC no longer
looks up those cells, so the implementation re-read does not raise
`CRITICAL WARNING`. None of the four logs contains a `CRITICAL WARNING` line.

## Other checklist notes

Utilization: master 97 look-up tables, 227 flip-flops. Default client 285
look-up tables, 296 flip-flops, 16 RAMB36. SIO-2 client 591 look-up tables,
542 flip-flops, 16 RAMB36. SIO-2 plus boot ROM 608 look-up tables, 591
flip-flops, 16 RAMB36 and 1 RAMB18.
