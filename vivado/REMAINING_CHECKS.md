# Vivado remaining checks, CDC fix on pull request 9

Vivado 2022.2 ran on 22 December 2026 for the master, the default client, the
SIO-2 client, and the optional SIO-2 plus boot ROM client. Hardware was not
programmed. The sources are the clock-domain crossing fix on top of pull
request 9 head `d21235139239fef40c4eab30f9b22bd00b36f0e8`.

Abbreviations: **CDC** = clock-domain crossing; **DRC** = design rule check;
**FPGA** = Field Programmable Gate Array; **IOB** = Input/Output Block;
**IOSTANDARD** = electrical level standard of a pin; **LOC** = pin assignment
(`PACKAGE_PIN`); **LVCMOS33** = Low-Voltage CMOS at 3.3 V; **SIO-2** = serial
personality (IMSAI SIO-2 style); **WHS** = Worst Hold Slack; **WNS** = Worst
Negative Slack; **XDC** = Xilinx Design Constraints.

## Run identity

| Item | Value |
|---|---|
| Parent head | `d21235139239fef40c4eab30f9b22bd00b36f0e8` |
| Vivado | v2022.2 (64-bit), SW Build 3671981 |
| Launcher | `/home/bazzite/.local/share/digital-ide/vivado-bin/vivado` through `VIVADO_CMD` |
| Part | `xc7a15tcsg324-1` |
| Reports | `vivado/out/cdc-fix/` (git-ignored) |

A parser pass over the new master and default-client path reports produced the
same data-pad minimum and maximum as the package written after the first
CDC-fix implementation: master input buffer 0.231 / 1.508 ns, master output
buffer 1.212 / 3.705 ns, client input buffer 0.224 / 1.519 ns, client output
buffer 1.219 / 3.767 ns. Typical remains the arithmetic mean and was not
measured.

## Commands

```bash
export VIVADO_CMD=/home/bazzite/.local/share/digital-ide/vivado-bin/vivado
vivado/run_vivado.sh --which both --no-parse --out vivado/out/cdc-fix/default
VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --no-parse --out vivado/out/cdc-fix/client_sio2
VIVADO_GENERICS="ENABLE_SIO2=true ENABLE_BOOTROM=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --no-parse --out vivado/out/cdc-fix/client_sio2_rom
```

Master: finished 13:24:20 Europe/Berlin, exit 0.
Default client: finished 13:25:30 Europe/Berlin, exit 0.
SIO-2 client: finished 13:26:40 Europe/Berlin, exit 0.
SIO-2 plus boot ROM: finished 13:27:51 Europe/Berlin, exit 0.

## Timing

All four builds printed `All user specified timing constraints are met.`

| Build | WNS | WHS | Result |
|---|---|---|---|
| Master | +2.081 ns | +0.122 ns | pass |
| Default client | +0.256 ns | +0.024 ns | pass |
| SIO-2 client | +0.256 ns | +0.024 ns | pass |
| SIO-2 plus boot ROM | +0.256 ns | +0.023 ns | pass |

Client strobe arrival, clock pin to pad, all three client builds: `f_psync_o`
8.709 ns, `f_pdbin_o` 8.686 ns. Both are at most 9 ns. `f_pwr_n_o` is constant,
so Input/Output Block packing was skipped and no strobe path was reported.

Pad-to-pad, 12 ns planning limit:

| Build | Path | Delay | Slack | Result |
|---|---|---|---|---|
| Master | `f_ssw_dsb_n` → `f_d[7]` | 9.919 ns | +2.081 ns | pass |
| Default client | `f_pdbin` → `ls_di_tx_oe_n` | 9.292 ns | +2.708 ns | pass |
| Default client | `f_phlda` → `ls_di_tx_oe_n` | 9.993 ns | +2.007 ns | pass |
| SIO-2 client | `f_pdbin` → `ls_di_tx_oe_n` | 9.687 ns | +2.313 ns | pass |
| SIO-2 client | `f_phlda` → `ls_di_tx_oe_n` | 9.736 ns | +2.264 ns | pass |
| SIO-2 plus boot ROM | `f_pdbin` → `ls_di_tx_oe_n` | 9.864 ns | +2.136 ns | pass |
| SIO-2 plus boot ROM | `f_phlda` → `ls_di_tx_oe_n` | 9.659 ns | +2.341 ns | pass |
| All three client builds | `f_phlda` → `ls_ctl_tx_oe_n` | no path | — | fail |

On every client build the routed net of `ls_ctl_tx_oe_n` is constant 1. The
output buffer input is the power net, so Vivado reports no path from `f_phlda`.
The 12 ns check for that path therefore did not run on a live combinational
path.

## `report_io`

Pass for the master and for every client build. Each design has 86 user I/O
ports, every assigned port has a package pin, and every assigned port uses
`LVCMOS33`. On the client, `exp[0..15]` sit in bank 35. `exp[1]`, `exp[3]`,
`exp[5]`, `exp[7]`, `exp[8]` and `exp[9]` have pull type `PULLUP`.

## DRC

Pass with warnings. No DRC error, and no `NSTD-1` or `UCIO-1`.

| Build | After route | Warnings |
|---|---|---|
| Master | 53 | `RPBF-3` incomplete I/O buffering on 52 ports; `RTSTAT-10` on unused `int_s[1]` and `nmi_s[1]` |
| Default client | 6 | `RPBF-3` on `f_int_n`, `f_phantom_n`, `f_poc_n`, `f_reset_n`, `f_slave_clr_n`, `f_swo_n` |
| SIO-2 client | 20 | `RPBF-3` 14, DSP pipeline `DPIP-1` 3, `DPOP-1` 1, `DPOP-2` 1, `RTSTAT-10` 1 |
| SIO-2 plus boot ROM | 23 | `RPBF-3` 13, `DPIP-1` 3, `DPOP-1` 1, `DPOP-2` 1, `IOSR-1` 4, `RTSTAT-10` 1 |

`DONT_TOUCH` keeps unused second-stage synchronizer nets. On the SIO-2 client
those nets include `a_r[15:8]`, `phan_r` and `cts_s`. On the boot ROM build
they also include boot ROM `d_r[7:0]` and `phan_r`.

## CDC

CDC-1 Critical is zero on every build. Every reported crossing is CDC-3, a
two-flop synchronizer with `ASYNC_REG`. No new false path was added for these
crossings. The existing `set_false_path` from the asynchronous bus ports to
the registers remains.

| Build | CDC-1 Critical | CDC-2 Warning | CDC-3 Info |
|---|---|---|---|
| Master | 0 | 0 | 19 |
| Default client | 0 | 0 | 37 |
| SIO-2 client | 0 | 0 | 70 |
| SIO-2 plus boot ROM | 0 | 0 | 101 |

The earlier CDC-1 destinations are now the first stage of a recognized chain:
master `f_d[7:0]` into `d_meta_reg`, client `f_a[15:0]` into
`gen_ram.u_ram/a_meta_reg`, `f_d[7:0]` into `gen_ram.u_ram/d_meta_reg`,
`f_pinte` into `pinte_sync_reg[0]`, and `f_poc_n` into `poc_sync_reg[0]`.
The boot ROM build reports `f_a[15:0]` into `gen_bootrom.u_bootrom/u_sync/a_m_reg`
as CDC-3. The SIO-2 USART chains `rxd_m`, `dsr_m` and `cts_m` are present and
CDC-3. `DONT_TOUCH` kept `cts_m`/`cts_s` even though `SIO_CTS_ENABLE` stays
false.

`ASYNC_REG` is a VHDL attribute on the synchronizer signals. The XDC no longer
looks up those cells, so the implementation re-read does not raise
`CRITICAL WARNING`. None of the four logs contains a `CRITICAL WARNING` line.

## Other checklist notes

`check_timing` found 0 `no_clock` and 0 unconstrained internal endpoints on
every build. Ports without input or output delay remain, matching the
asynchronous-bus decision in the XDC.

Utilization: default client 285 look-up tables, 296 flip-flops, 16 RAMB36.
SIO-2 client 595 look-up tables, 562 flip-flops, 16 RAMB36. SIO-2 plus boot
ROM 619 look-up tables, 628 flip-flops, 16 RAMB36 and 1 RAMB18.
