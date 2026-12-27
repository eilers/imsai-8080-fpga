# Vivado remaining checks, DMA clock-domain crossings on pull request 9

Vivado 2022.2 ran on 22 December 2026 for the master, the default client, the
SIO-2 client, the optional SIO-2 plus boot ROM client, and the default client
with `DMA_CTRL_EN=true`. Hardware was not programmed. These five builds used
the DMA synchronizer sources that close the CDC-1 Critical crossings on the
`DMA_CTRL_EN=true` client.

The `DMA_CTRL_EN=true` image is the one that can toggle `ls_ctl_tx_oe_n`.
The slave images leave `DMA_CTRL_EN` at the VHDL (VHSIC Hardware Description
Language; VHSIC = Very High Speed Integrated Circuit) default false, so
`ls_ctl_tx_oe_n` stays constant 1 and the 12 ns path is absent. The slave
timing pass is not a pass of that 12 ns check. The slave image was not forced
to toggle the pin.

Abbreviations: **CDC** = clock-domain crossing; **DMA** = Direct Memory Access;
**DRC** = design rule check; **FPGA** = Field Programmable Gate Array;
**IOB** = Input/Output Block; **IOSTANDARD** = electrical level standard of a
pin; **LOC** = pin assignment (`PACKAGE_PIN`); **LVCMOS33** = Low-Voltage CMOS
at 3.3 V; **OE** = output enable; **PHANTOM\*** = the S-100 line that disables
memory cards so a boot ROM can answer, active low; **pHLDA** = hold
acknowledge; **SIO-2** = serial personality (IMSAI SIO-2 style); **WHS** =
Worst Hold Slack; **WNS** = Worst Negative Slack; **XDC** = Xilinx Design
Constraints.

## Run identity

| Item | Value |
|---|---|
| Sources | `01b36b77bc4349e80869c0a7ac9628a27df61784` |
| Vivado | v2022.2 (64-bit), SW Build 3671981 |
| Launcher | `flatpak run com.github.corna.Vivado` through `VIVADO_CMD` |
| Part | `xc7a15tcsg324-1` |
| Reports | `vivado/out/dma-cdc/` and `vivado/out/dma-cdc-slaves/` (git-ignored) |

## Commands

```bash
export VIVADO_CMD='flatpak run com.github.corna.Vivado'
vivado/run_vivado.sh --which master --no-parse --out vivado/out/dma-cdc-slaves/master
vivado/run_vivado.sh --which client --no-parse --out vivado/out/dma-cdc-slaves/default
VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --no-parse --out vivado/out/dma-cdc-slaves/sio2
VIVADO_GENERICS="ENABLE_SIO2=true ENABLE_BOOTROM=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --no-parse --out vivado/out/dma-cdc-slaves/sio2_rom
VIVADO_GENERICS="DMA_CTRL_EN=true" \
  vivado/run_vivado.sh --which client --no-parse --out vivado/out/dma-cdc
```

Master: finished 21:08:53 Europe/Berlin, exit 0.
Default client: finished 21:12:26 Europe/Berlin, exit 0.
SIO-2 client: finished 21:13:38 Europe/Berlin, exit 0.
SIO-2 plus boot ROM: finished 21:14:49 Europe/Berlin, exit 0.
DMA client: finished 21:11:24 Europe/Berlin, exit 0.

The DMA log records generics `ENABLE_RAM true ENABLE_SIO2 false ENABLE_BOOTROM false DMA_CTRL_EN true`.
Bitstreams were written. None of the five logs has a `CRITICAL WARNING` line.
Input/Output Block packing was applied to `f_psync_o` and `f_pdbin_o` on every
client build, and to `f_pwr_n_o` on the DMA client.

## Timing

All five builds printed `All user specified timing constraints are met.`

| Build | WNS | WHS | Result |
|---|---|---|---|
| Master | +2.138 ns | +0.122 ns | pass |
| Default client (`DMA_CTRL_EN=false`) | +0.256 ns | +0.095 ns | pass |
| SIO-2 client (`DMA_CTRL_EN=false`) | +0.256 ns | +0.023 ns | pass |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | +0.256 ns | +0.059 ns | pass |
| Default client (`DMA_CTRL_EN=true`) | +0.256 ns | +0.120 ns | pass |

Client strobe arrival, clock pin to pad, the three `DMA_CTRL_EN=false` builds:
`f_psync_o` 8.709 ns, `f_pdbin_o` 8.686 ns. Both are at most 9 ns. `f_pwr_n_o`
is constant in those builds, so Input/Output Block packing was skipped and no
strobe path was reported. `f_pdbin_o` is not constant.

DMA client strobe arrival: `f_psync_o` 8.709 ns, `f_pdbin_o` 8.686 ns,
`f_pwr_n_o` 8.671 ns. All three are at most 9 ns.

Pad-to-pad, 12 ns planning limit. A later `report_timing` from each start port
was used for the live paths:

| Build | Path | Delay | Slack | Result |
|---|---|---|---|---|
| Master | `f_ssw_dsb_n` → `f_d[7]` | 9.862 ns | +2.138 ns | pass |
| Default client (`DMA_CTRL_EN=false`) | `f_pdbin` → `ls_di_tx_oe_n` | 9.418 ns | +2.582 ns | pass |
| Default client (`DMA_CTRL_EN=false`) | `f_phlda` → `ls_di_tx_oe_n` | 9.704 ns | +2.296 ns | pass |
| SIO-2 client (`DMA_CTRL_EN=false`) | `f_pdbin` → `ls_di_tx_oe_n` | 9.523 ns | +2.477 ns | pass |
| SIO-2 client (`DMA_CTRL_EN=false`) | `f_phlda` → `ls_di_tx_oe_n` | 9.640 ns | +2.360 ns | pass |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | `f_pdbin` → `ls_di_tx_oe_n` | 9.382 ns | +2.618 ns | pass |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | `f_phlda` → `ls_di_tx_oe_n` | 9.782 ns | +2.218 ns | pass |
| All three `DMA_CTRL_EN=false` client builds | `f_phlda` → `ls_ctl_tx_oe_n` | no path | — | not measured |
| Default client (`DMA_CTRL_EN=true`) | `f_pdbin` → `ls_di_tx_oe_n` | 9.490 ns | +2.510 ns | pass |
| Default client (`DMA_CTRL_EN=true`) | `f_phlda` → `ls_di_tx_oe_n` | 9.655 ns | +2.345 ns | pass |
| Default client (`DMA_CTRL_EN=true`) | `f_phlda` → `ls_ctl_tx_oe_n` | 9.886 ns | +2.114 ns | pass |

On every `DMA_CTRL_EN=false` client build the routed net of `ls_ctl_tx_oe_n` is
constant 1. The output buffer input is the power net, so Vivado reports no path
from `f_phlda`. That missing path is expected for the slave image. It is not a
pass of the 12 ns take-over check.

On the DMA client the path exists. Slow-corner pad-to-pad delay is 9.886 ns
against the 12.000 ns limit, slack +2.114 ns. Logic 4.587 ns, route 5.299 ns,
three levels IBUF–LUT3–OBUF.

## `report_io`

The implementation flow wrote `report_io` for each build. The pin constraints
were not changed in this run. On the DMA client, `ls_ctl_tx_oe_n` is an
LVCMOS33 output on package pin T4, drive 12, slew FAST.

## DRC

Pass with warnings. No DRC error, and no `NSTD-1`, `UCIO-1`, or `RTSTAT-10`.

| Build | After route | Warnings |
|---|---|---|
| Master | 50 | `RPBF-3` incomplete I/O buffering on 50 ports |
| Default client (`DMA_CTRL_EN=false`) | 6 | `RPBF-3` on `f_int_n`, `f_phantom_n`, `f_poc_n`, `f_reset_n`, `f_slave_clr_n`, `f_swo_n` |
| SIO-2 client (`DMA_CTRL_EN=false`) | 18 | `RPBF-3` 13, DSP pipeline `DPIP-1` 3, `DPOP-1` 1, `DPOP-2` 1 |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | 21 | `RPBF-3` 12, `DPIP-1` 3, `DPOP-1` 1, `DPOP-2` 1, `IOSR-1` 4 |
| Default client (`DMA_CTRL_EN=true`) | 11 | `RPBF-3` 9, `IOSR-1` 2 |

Unused synchronizer chains are no longer kept by `DONT_TOUCH`. The SIO-2
personality does not instantiate the high address bits, the PHANTOM\* chain, or
the Clear To Send chain while `SIO_CTS_ENABLE` is false. The boot ROM does not
instantiate the data chain, and it instantiates the PHANTOM\* chain only when it
does not drive the line. On the master, `int_s` and `nmi_s` keep `ASYNC_REG`
for the benches, and `DONT_TOUCH` was removed so Vivado can drop the unused
second stages. Those two chains are absent from the master CDC report.

The DMA read-data chain `rdata_meta`/`rdata_s` keeps `ASYNC_REG` and does not
keep `DONT_TOUCH`. With `DMA_CTRL_EN=false` that sample is unused, and
`DONT_TOUCH` had left `rdata_s[7:0]` with no routable load.

## CDC

CDC-1 Critical is zero on the master, on the three `DMA_CTRL_EN=false` client
builds, and on the `DMA_CTRL_EN=true` client. Every reported crossing on those
builds is CDC-3, a two-flop synchronizer with `ASYNC_REG`. No new false path
was added for these crossings. The existing `set_false_path` from the
asynchronous bus ports to the registers remains. No crossing was hidden as a
static control.

| Build | CDC-1 Critical | CDC-2 Warning | CDC-3 Info |
|---|---|---|---|
| Master | 0 | 0 | 17 |
| Default client (`DMA_CTRL_EN=false`) | 0 | 0 | 37 |
| SIO-2 client (`DMA_CTRL_EN=false`) | 0 | 0 | 61 |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | 0 | 0 | 83 |
| Default client (`DMA_CTRL_EN=true`) | 0 | 0 | 66 |

The previous `DMA_CTRL_EN=true` image on head `cc85214` reported 26 CDC-1
Critical crossings: `f_a[7:0]` into a single `dma_a_q` sample, `f_d[7:0]` into
a single `dma_d_q` sample, `f_sinp` and `f_sout` into gated `dma_sinp_s[0]`
and `dma_sout_s[0]`, and `f_d[7:0]` into a single `rdata_r` sample. Those
crossings now pass two-flop synchronizers. The second stage of each new chain
is an ungated register. DMA I/O uses only `A7..A0`. `f_pwr_n`, `f_phi`, and
`f_xrdy` already had two-flop chains and now carry `ASYNC_REG`.

The boot ROM build reports `f_a[7:0]` into `a_m_lo_reg` and `f_a[15:8]` into
`gen_a_hi.a_m_hi_reg` as CDC-3. The SIO-2 build reports only `f_a[7:0]` into
the serial synchronizer. The USART chains `rxd_m` and `dsr_m` are CDC-3.
`cts_m` is absent while Clear To Send is disabled.

`ASYNC_REG` is a VHDL attribute on the synchronizer signals. The XDC no longer
looks up those cells, so the implementation re-read does not raise
`CRITICAL WARNING`. None of the five logs contains a `CRITICAL WARNING` line.

Clock interaction on the DMA client is only `clk_100mhz` to `clk_100mhz`.

## Other checklist notes

Utilization: master 97 look-up tables, 227 flip-flops. Default client
(`DMA_CTRL_EN=false`) 285 look-up tables, 296 flip-flops, 16 RAMB36. SIO-2
client 591 look-up tables, 542 flip-flops, 16 RAMB36. SIO-2 plus boot ROM 609
look-up tables, 591 flip-flops, 16 RAMB36 and 1 RAMB18. DMA client 435
look-up tables, 530 flip-flops, 16 RAMB36.

## Still open

- Board commissioning is not possible on this machine.
- CP-A MWRT delay, translator overlap current, and J5 series resistance are
  still unmeasured. The timing placeholders stay.
- PHANTOM\* timing on the real bus is still unmeasured.
