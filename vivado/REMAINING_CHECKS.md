# Vivado remaining checks, pull request 9 head 52cf3d7

Vivado 2022.2 ran on 22 December 2026 for the master, the default client, the
SIO-2 client, and the optional SIO-2 plus boot ROM client. Hardware was not
programmed. The design was not edited after the findings below.

Abbreviations: **CDC** = clock-domain crossing; **DRC** = design rule check;
**FPGA** = Field Programmable Gate Array; **IOB** = Input/Output Block;
**IOSTANDARD** = electrical level standard of a pin; **LOC** = pin assignment
(`PACKAGE_PIN`); **LVCMOS33** = Low-Voltage CMOS at 3.3 V; **SIO-2** = serial
personality (IMSAI SIO-2 style); **WHS** = Worst Hold Slack; **WNS** = Worst
Negative Slack; **XDC** = Xilinx Design Constraints.

## Run identity

| Item | Value |
|---|---|
| Head | `52cf3d749a2a510ac5bd6a665bb64c86b4168332` |
| Vivado | v2022.2 (64-bit), SW Build 3671981 |
| Launcher | `/home/bazzite/.local/share/digital-ide/vivado-bin/vivado` through `VIVADO_CMD` |
| Documented Flathub start | `flatpak run com.github.corna.Vivado` also starts the same 2022.2 build |
| Part | `xc7a15tcsg324-1` |
| Reports | `vivado/out/remaining/` (git-ignored) |

The pad-delay package `sim/models/fpga_pad_delays_pkg.vhdl` was left unchanged.
A parser pass over the new master and default-client path reports produced the
same data-pad minimum and maximum as the committed package.

## Commands

```bash
export VIVADO_CMD=/home/bazzite/.local/share/digital-ide/vivado-bin/vivado
vivado/run_vivado.sh --which both --no-parse --out vivado/out/remaining/default
VIVADO_GENERICS="ENABLE_SIO2=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --out vivado/out/remaining/client_sio2
VIVADO_GENERICS="ENABLE_SIO2=true ENABLE_BOOTROM=true ADP_FORCE_ENABLE=true" \
  vivado/run_vivado.sh --which client --out vivado/out/remaining/client_sio2_rom
```

Default master and client: 11:44:19 to 11:46:15 Europe/Paris, exit 0.
SIO-2 client: 11:46:28 to 11:47:39 Europe/Paris, exit 0.
SIO-2 plus boot ROM: 11:47:39 to 11:48:50 Europe/Paris, exit 0.

## Timing

All four builds printed `All user specified timing constraints are met.`

| Build | WNS | WHS | Result |
|---|---|---|---|
| Master | +2.369 ns | +0.158 ns | pass |
| Default client | +0.256 ns | +0.051 ns | pass |
| SIO-2 client | +0.256 ns | +0.024 ns | pass |
| SIO-2 plus boot ROM | +0.256 ns | +0.055 ns | pass |

Client strobe arrival, clock pin to pad, all three client builds: `f_psync_o`
8.709 ns, `f_pdbin_o` 8.686 ns. Both are at most 9 ns. `f_pwr_n_o` is constant,
so Input/Output Block packing was skipped and no strobe path was reported.

Pad-to-pad, 12 ns planning limit:

| Build | Path | Delay | Slack | Result |
|---|---|---|---|---|
| Master | `f_ssw_dsb_n` → `f_d[7]` | 9.631 ns | +2.369 ns | pass |
| Default client | `f_pdbin` → `ls_di_tx_oe_n` | 9.902 ns | +2.098 ns | pass |
| Default client | `f_phlda` → `ls_di_tx_oe_n` | 9.510 ns | +2.490 ns | pass |
| SIO-2 client | `f_pdbin` → `ls_di_tx_oe_n` | 9.375 ns | +2.625 ns | pass |
| SIO-2 client | `f_phlda` → `ls_di_tx_oe_n` | 9.826 ns | +2.174 ns | pass |
| SIO-2 plus boot ROM | `f_pdbin` → `ls_di_tx_oe_n` | 9.064 ns | +2.936 ns | pass |
| SIO-2 plus boot ROM | `f_phlda` → `ls_di_tx_oe_n` | 9.886 ns | +2.114 ns | pass |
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
| Master | 50 | `RPBF-3` incomplete I/O buffering on 50 ports |
| Default client | 6 | `RPBF-3` on `f_int_n`, `f_phantom_n`, `f_poc_n`, `f_reset_n`, `f_slave_clr_n`, `f_swo_n` |
| SIO-2 client | 18 | `RPBF-3` 13, DSP pipeline `DPIP-1` 3, `DPOP-1` 1, `DPOP-2` 1 |
| SIO-2 plus boot ROM | 21 | the SIO-2 set plus `IOSR-1` 4; `RPBF-3` 12 |

## CDC

The reports were written. A clean CDC result was not met. The design was not
changed.

| Build | CDC-1 Critical | CDC-2 Warning | CDC-3 Info |
|---|---|---|---|
| Master | 8 (`f_d[7:0]` into `d_r_reg`) | 8 synchronizers without `ASYNC_REG` | 1 (`f_ssw_dsb_n`) |
| Default client | 26 (`f_a[15:0]` into `gen_ram.u_ram/a_q_reg`, `f_d[7:0]` into `gen_ram.u_ram/d_q_reg`, `f_pinte` into `led_byte_reg[0]`, `f_poc_n` into `led_byte_reg[5]`) | 1 (`f_phlda`) | 11 |
| SIO-2 client | 26 (`f_a[15:0]` into `gen_ram.u_ram/a_q_reg`, `f_d[7:0]` into `gen_ram.u_ram/d_q_reg`, `f_pinte` into `led_byte_reg[0]`, `f_poc_n` into `led_byte_reg[5]`) | 3 (`exp[5]`/`dsr_m`, `exp[1]`/`rxd_m`, `f_phlda`) | 11 |
| SIO-2 plus boot ROM | 51 | 4 | 6 |

The SIO-2 USART chain `cts_m`/`cts_s` is absent because synthesis removed it:
`SIO_CTS_ENABLE` stays false, and port `cts_n` has no load. The boot ROM
build reports the first stage of several `s100_slave_sync` inputs as CDC-1
rather than as a recognized two-flop chain.

## Other checklist notes

`check_timing` found 0 `no_clock` and 0 unconstrained internal endpoints on
every build. Ports without input or output delay remain, matching the
asynchronous-bus decision in the XDC.

The SIO-2 plus boot ROM log has 10 `CRITICAL WARNING` lines. During synthesis,
`set_property ASYNC_REG` was applied to `gen_ram.u_ram/pwr_meta_reg` and the
matching `smemr`, `sout`, `sinp` and `sinta` cells. When the XDC was read again
for implementation, the same `set_property` commands on lines 215, 216 and
221–228 found no object. The boot ROM CDC report does not list those RAM
`*_meta_reg` cells.

Utilization: default client 284 look-up tables, 270 flip-flops, 16 RAMB36.
SIO-2 client 596 look-up tables, 472 flip-flops, 16 RAMB36. SIO-2 plus boot
ROM 631 look-up tables, 500 flip-flops, 16 RAMB36 and 1 RAMB18.
