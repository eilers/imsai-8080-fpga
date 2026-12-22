# Vivado remaining checks, overlay and synchronizer fixes on pull request 9

Vivado 2022.2 ran on 22 December 2026 for the master, the default client, the
SIO-2 client, and the optional SIO-2 plus boot ROM client. Hardware was not
programmed. Those four builds used the overlay-mask, PHANTOM\* drive, and unused
synchronizer sources that landed in
`a9f65c56d8ec03563062b7de292bea283250a52b`. Head
`cc8521452ca16f4ed8adfd854735e15d3943748d` changes only the GHDL (GNU VHDL
simulator) boot-window bench `tb_s100_client_top.vhdl`, so those four Field
Programmable Gate Array (FPGA) images were not rebuilt.

A later run on the same day, on head `cc85214`, built the default client with
`DMA_CTRL_EN=true`. That image is the one that can toggle `ls_ctl_tx_oe_n`.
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

| Item | Overlay and synchronizer builds | DMA client build |
|---|---|---|
| Sources | FPGA sources of `a9f65c56d8ec03563062b7de292bea283250a52b`; unchanged at `cc8521452ca16f4ed8adfd854735e15d3943748d` | `cc8521452ca16f4ed8adfd854735e15d3943748d` |
| Vivado | v2022.2 (64-bit), SW Build 3671981 | v2022.2 (64-bit), SW Build 3671981 |
| Launcher | `/home/bazzite/.local/share/digital-ide/vivado-bin/vivado` through `VIVADO_CMD` | `flatpak run com.github.corna.Vivado` through `VIVADO_CMD` |
| Part | `xc7a15tcsg324-1` | `xc7a15tcsg324-1` |
| Reports | `vivado/out/phantom-fix/` (git-ignored) | `vivado/out/dma-ctrl/` (git-ignored) |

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

DMA client, head `cc85214`:

```bash
export VIVADO_CMD='flatpak run com.github.corna.Vivado'
VIVADO_GENERICS="DMA_CTRL_EN=true" \
  vivado/run_vivado.sh --which client --no-parse --out vivado/out/dma-ctrl
```

The log records generics `ENABLE_RAM true ENABLE_SIO2 false ENABLE_BOOTROM false DMA_CTRL_EN true`.
Finished 20:49:04 Europe/Berlin, exit 0. Bitstream written. The log has no
`CRITICAL WARNING` line. Input/Output Block packing was applied to
`f_psync_o`, `f_pdbin_o`, and `f_pwr_n_o`.

## Timing

All four overlay builds printed `All user specified timing constraints are met.`
The DMA client printed the same line.

| Build | WNS | WHS | Result |
|---|---|---|---|
| Master | +2.138 ns | +0.122 ns | pass |
| Default client (`DMA_CTRL_EN=false`) | +0.256 ns | +0.080 ns | pass |
| SIO-2 client (`DMA_CTRL_EN=false`) | +0.256 ns | +0.023 ns | pass |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | +0.256 ns | +0.023 ns | pass |
| Default client (`DMA_CTRL_EN=true`) | +0.256 ns | +0.122 ns | pass |

Client strobe arrival, clock pin to pad, the three `DMA_CTRL_EN=false` builds:
`f_psync_o` 8.709 ns, `f_pdbin_o` 8.686 ns. Both are at most 9 ns. `f_pwr_n_o`
is constant in those builds, so Input/Output Block packing was skipped and no
strobe path was reported. `f_pdbin_o` is not constant.

DMA client strobe arrival: `f_psync_o` 8.709 ns, `f_pdbin_o` 8.686 ns,
`f_pwr_n_o` 8.671 ns. All three are at most 9 ns.

Pad-to-pad, 12 ns planning limit. The combined report uses `-unique_pins`, so a
later `report_timing` from each start port was used for the live paths:

| Build | Path | Delay | Slack | Result |
|---|---|---|---|---|
| Master | `f_ssw_dsb_n` → `f_d[7]` | 9.862 ns | +2.138 ns | pass |
| Default client (`DMA_CTRL_EN=false`) | `f_pdbin` → `ls_di_tx_oe_n` | 9.384 ns | +2.616 ns | pass |
| Default client (`DMA_CTRL_EN=false`) | `f_phlda` → `ls_di_tx_oe_n` | 9.761 ns | +2.239 ns | pass |
| SIO-2 client (`DMA_CTRL_EN=false`) | `f_pdbin` → `ls_di_tx_oe_n` | 9.493 ns | +2.507 ns | pass |
| SIO-2 client (`DMA_CTRL_EN=false`) | `f_phlda` → `ls_di_tx_oe_n` | 9.721 ns | +2.279 ns | pass |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | `f_pdbin` → `ls_di_tx_oe_n` | 9.162 ns | +2.838 ns | pass |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | `f_phlda` → `ls_di_tx_oe_n` | 9.574 ns | +2.426 ns | pass |
| All three `DMA_CTRL_EN=false` client builds | `f_phlda` → `ls_ctl_tx_oe_n` | no path | — | not measured |
| Default client (`DMA_CTRL_EN=true`) | `f_pdbin` → `ls_di_tx_oe_n` | 9.241 ns | +2.759 ns | pass |
| Default client (`DMA_CTRL_EN=true`) | `f_phlda` → `ls_di_tx_oe_n` | 9.422 ns | +2.578 ns | pass |
| Default client (`DMA_CTRL_EN=true`) | `f_phlda` → `ls_ctl_tx_oe_n` | 9.763 ns | +2.237 ns | pass |

On every `DMA_CTRL_EN=false` client build the routed net of `ls_ctl_tx_oe_n` is
constant 1. The output buffer input is the power net, so Vivado reports no path
from `f_phlda`. That missing path is expected for the slave image. It is not a
pass of the 12 ns take-over check.

On the DMA client the path exists. Slow-corner pad-to-pad delay is 9.763 ns
against the 12.000 ns limit, slack +2.237 ns. Logic 4.587 ns, route 5.176 ns,
three levels IBUF–LUT3–OBUF. The design was not changed.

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

## CDC

CDC-1 Critical is zero on the master and on the three `DMA_CTRL_EN=false`
client builds. Every reported crossing on those builds is CDC-3, a two-flop
synchronizer with `ASYNC_REG`. No new false path was added for these
crossings. The existing `set_false_path` from the asynchronous bus ports to
the registers remains.

| Build | CDC-1 Critical | CDC-2 Warning | CDC-3 Info |
|---|---|---|---|
| Master | 0 | 0 | 17 |
| Default client (`DMA_CTRL_EN=false`) | 0 | 0 | 37 |
| SIO-2 client (`DMA_CTRL_EN=false`) | 0 | 0 | 61 |
| SIO-2 plus boot ROM (`DMA_CTRL_EN=false`) | 0 | 0 | 83 |
| Default client (`DMA_CTRL_EN=true`) | 26 | 3 | 37 |

The DMA client reports 26 CDC-1 Critical crossings, all with exception False
Path and depth 0: `f_a[7:0]` into `gen_dma_ctrl.dma_a_q_reg`, `f_d[7:0]` into
`gen_dma_ctrl.dma_d_q_reg`, `f_sinp` into `gen_dma_ctrl.dma_sinp_s_reg[0]`,
`f_sout` into `gen_dma_ctrl.dma_sout_s_reg[0]`, and `f_d[7:0]` into
`u_bus_if/u_cyc/rdata_r_reg`. CDC-2 Warning is 3: `f_pwr_n` into
`gen_dma_ctrl.dma_pwr_s_reg[0]`, `f_phi` into `u_bus_if/phi_q_reg[0]`, and
`f_xrdy` into `u_bus_if/u_cyc/ready_s_reg[0]`. Those DMA crossings were not
changed in this record update.

The boot ROM build reports `f_a[7:0]` into `a_m_lo_reg` and `f_a[15:8]` into
`gen_a_hi.a_m_hi_reg` as CDC-3. The SIO-2 build reports only `f_a[7:0]` into
the serial synchronizer. The USART chains `rxd_m` and `dsr_m` are CDC-3.
`cts_m` is absent while Clear To Send is disabled.

`ASYNC_REG` is a VHDL attribute on the synchronizer signals. The XDC no longer
looks up those cells, so the implementation re-read does not raise
`CRITICAL WARNING`. None of the four overlay logs, and not the DMA log,
contains a `CRITICAL WARNING` line.

Clock interaction on the DMA client is only `clk_100mhz` to `clk_100mhz`.

## Other checklist notes

Utilization: master 97 look-up tables, 227 flip-flops. Default client
(`DMA_CTRL_EN=false`) 285 look-up tables, 296 flip-flops, 16 RAMB36. SIO-2
client 591 look-up tables, 542 flip-flops, 16 RAMB36. SIO-2 plus boot ROM 608
look-up tables, 591 flip-flops, 16 RAMB36 and 1 RAMB18. DMA client 434
look-up tables, 498 flip-flops, 16 RAMB36.
