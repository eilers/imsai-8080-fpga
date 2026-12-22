## te0725_s100_client_rev2.xdc
## S-100 client card, revision 2 (Trenz TE0725, Xilinx Artix-7 XC7A15T-1CSG324C).
## Source of the part and of the header-to-ball mapping: SCH-TE0725-04-21C-1-A.pdf
## (module schematic pages 5, 10 and 11). Stiftleiste J3 corresponds to module
## connector J2 (bank 34), J4 to module connector J1 (bank 35).
## Planning reference: s100-bus-client/docs/port-plan.md.
##
## Signal names use the f_ prefix for S-100 bus signals and ls_ prefix for the
## level-shifter enables. Names ending in _n are active low.

set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

## On-board 100 MHz oscillator and module LED.
set_property -dict {PACKAGE_PIN P17 IOSTANDARD LVCMOS33} [get_ports clk_100mhz]
create_clock -name clk_100mhz -period 10.000 [get_ports clk_100mhz]
set_property -dict {PACKAGE_PIN M16 IOSTANDARD LVCMOS33} [get_ports led]

## ---------------------------------------------------------------------------
## Header J3 (bank 34): address bus and bus-monitor inputs
## ---------------------------------------------------------------------------

## Address bus A0 to A15 (A16 to A23 are not wired to the bus; see expansion below).
set_property -dict {PACKAGE_PIN U4  IOSTANDARD LVCMOS33} [get_ports {f_a[0]}] ;# J3-21  B34_L8_P
set_property -dict {PACKAGE_PIN U3  IOSTANDARD LVCMOS33} [get_ports {f_a[1]}] ;# J3-22  B34_L8_N
set_property -dict {PACKAGE_PIN V2  IOSTANDARD LVCMOS33} [get_ports {f_a[2]}] ;# J3-23  B34_L9_N
set_property -dict {PACKAGE_PIN U2  IOSTANDARD LVCMOS33} [get_ports {f_a[3]}] ;# J3-24  B34_L9_P
set_property -dict {PACKAGE_PIN A6  IOSTANDARD LVCMOS33} [get_ports {f_a[4]}] ;# J4-32  B35_L3_P
set_property -dict {PACKAGE_PIN V1  IOSTANDARD LVCMOS33} [get_ports {f_a[5]}] ;# J3-25  B34_L7_N
set_property -dict {PACKAGE_PIN U1  IOSTANDARD LVCMOS33} [get_ports {f_a[6]}] ;# J3-26  B34_L7_P
set_property -dict {PACKAGE_PIN N5  IOSTANDARD LVCMOS33} [get_ports {f_a[7]}] ;# J3-27  B34_L13_P MRCC
set_property -dict {PACKAGE_PIN V6  IOSTANDARD LVCMOS33} [get_ports {f_a[8]}]   ;# J3-13 B34_L20_N
set_property -dict {PACKAGE_PIN V7  IOSTANDARD LVCMOS33} [get_ports {f_a[9]}]   ;# J3-14 B34_L20_P
set_property -dict {PACKAGE_PIN T6  IOSTANDARD LVCMOS33} [get_ports {f_a[10]}]  ;# J3-15 B34_L23_N
set_property -dict {PACKAGE_PIN R7  IOSTANDARD LVCMOS33} [get_ports {f_a[11]}]  ;# J3-16 B34_L23_P
set_property -dict {PACKAGE_PIN V4  IOSTANDARD LVCMOS33} [get_ports {f_a[12]}]  ;# J3-17 B34_L10_N
set_property -dict {PACKAGE_PIN V5  IOSTANDARD LVCMOS33} [get_ports {f_a[13]}]  ;# J3-18 B34_L10_P
set_property -dict {PACKAGE_PIN R6  IOSTANDARD LVCMOS33} [get_ports {f_a[14]}]  ;# J3-19 B34_L19_P
set_property -dict {PACKAGE_PIN R5  IOSTANDARD LVCMOS33} [get_ports {f_a[15]}]  ;# J3-20 B34_L19_N

## Bus-monitor inputs and bidirectional status lines.
## f_psync, f_pdbin and f_pwr_n are inputs only (always enabled receivers). The
## card drives these three lines through the separate outputs f_psync_o,
## f_pdbin_o and f_pwr_n_o (see header J4), so that the receiver never fights
## the FPGA output on the same pin.
set_property -dict {PACKAGE_PIN T5  IOSTANDARD LVCMOS33} [get_ports f_phi]      ;# J3-29 B34_L12_P MRCC, Phase II clock (PIC-8 timer)
set_property -dict {PACKAGE_PIN N4  IOSTANDARD LVCMOS33} [get_ports f_phlda] ;# J3-35  B34_L16_N pHLDA (DMA grant)
set_property -dict {PACKAGE_PIN R3  IOSTANDARD LVCMOS33} [get_ports f_clock]    ;# J3-32 B34_L11_P SRCC, CLOCK 2 MHz
set_property -dict {PACKAGE_PIN P4  IOSTANDARD LVCMOS33} [get_ports f_pinte]    ;# J3-33 B34_L14_P SRCC, PINTE
set_property -dict {PACKAGE_PIN P5  IOSTANDARD LVCMOS33} [get_ports f_psync] ;# J3-28  B34_L13_N pSYNC
set_property -dict {PACKAGE_PIN T3  IOSTANDARD LVCMOS33} [get_ports f_pdbin] ;# J3-31  B34_L11_N pDBIN
set_property -dict {PACKAGE_PIN P3  IOSTANDARD LVCMOS33} [get_ports f_pwr_n] ;# J3-34  B34_L14_N, pWR*
set_property -dict {PACKAGE_PIN R8  IOSTANDARD LVCMOS33} [get_ports f_sout] ;# J3-4  B34_L24_P sOUT
set_property -dict {PACKAGE_PIN F6  IOSTANDARD LVCMOS33} [get_ports f_sinp] ;# J4-44  B35_L19_N sINP
set_property -dict {PACKAGE_PIN E7  IOSTANDARD LVCMOS33} [get_ports f_smemr] ;# J4-42  B35_L6_P sMEMR
set_property -dict {PACKAGE_PIN T8  IOSTANDARD LVCMOS33} [get_ports f_sinta] ;# J3-3  B34_L24_N sINTA
set_property -dict {PACKAGE_PIN D7  IOSTANDARD LVCMOS33} [get_ports f_swo_n] ;# J4-41  B35_L6_N sWO*

## Level-shifter output enables (active low, pulled up to 3.3 V on the card).
set_property -dict {PACKAGE_PIN B4  IOSTANDARD LVCMOS33} [get_ports ls_dma_tx_oe_n] ;# J4-35  B35_L7_N
set_property -dict {PACKAGE_PIN C4  IOSTANDARD LVCMOS33} [get_ports ls_do_tx_oe_n] ;# J4-36  B35_L7_P

## User interface shift register for the 8 status LEDs (74HC595).
set_property -dict {PACKAGE_PIN G6  IOSTANDARD LVCMOS33} [get_ports ui_sck] ;# J4-43  B35_L19_P
set_property -dict {PACKAGE_PIN D8  IOSTANDARD LVCMOS33} [get_ports ui_latch] ;# J4-48  B35_L4_P
set_property -dict {PACKAGE_PIN C7  IOSTANDARD LVCMOS33} [get_ports ui_mosi] ;# J4-47  B35_L4_N

## ---------------------------------------------------------------------------
## Header J4 (bank 35): data bus, open-collector bus lines, DMA control
## ---------------------------------------------------------------------------

## Shared data bus DO0 to DO7 and DI0 to DI7 (through the level shifters).
set_property -dict {PACKAGE_PIN V9  IOSTANDARD LVCMOS33} [get_ports {f_d[0]}] ;# J3-7  B34_L21_N
set_property -dict {PACKAGE_PIN U9  IOSTANDARD LVCMOS33} [get_ports {f_d[1]}] ;# J3-8  B34_L21_P
set_property -dict {PACKAGE_PIN E6  IOSTANDARD LVCMOS33} [get_ports {f_d[2]}] ;# J4-40  B35_L5_P,
set_property -dict {PACKAGE_PIN N6  IOSTANDARD LVCMOS33} [get_ports {f_d[3]}] ;# J3-9  B34_L18_N
set_property -dict {PACKAGE_PIN C6  IOSTANDARD LVCMOS33} [get_ports {f_d[4]}] ;# J4-38  B35_L1_P,
set_property -dict {PACKAGE_PIN M6  IOSTANDARD LVCMOS33} [get_ports {f_d[5]}] ;# J3-10  B34_L18_P
set_property -dict {PACKAGE_PIN U6  IOSTANDARD LVCMOS33} [get_ports {f_d[6]}] ;# J3-11  B34_L22_N
set_property -dict {PACKAGE_PIN U7  IOSTANDARD LVCMOS33} [get_ports {f_d[7]}] ;# J3-12  B34_L22_P

## Open-collector bus lines (TN0702N3-G level translators). PULLUP keeps the
## FPGA side high while the FPGA releases the line.
set_property -dict {PACKAGE_PIN J2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports f_rdy] ;# J4-14  B35_L22_N, RDY
set_property -dict {PACKAGE_PIN H1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports f_xrdy] ;# J4-16  B35_L17_P XRDY
set_property -dict {PACKAGE_PIN F1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports f_int_n] ;# J4-18  B35_L18_P, INT*
set_property -dict {PACKAGE_PIN E2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports f_hold_n] ;# J4-20  B35_L14_P SRCC HOLD*
set_property -dict {PACKAGE_PIN T1  IOSTANDARD LVCMOS33} [get_ports f_mwrt] ;# J3-37  B34_L17_N, MWRT, input only (the CP-A creates MWRT)
set_property -dict {PACKAGE_PIN C1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports f_reset_n] ;# J4-22  B35_L16_N RESET*
set_property -dict {PACKAGE_PIN B1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports f_slave_clr_n] ;# J4-24  B35_L9_P SLAVE_CLR*
set_property -dict {PACKAGE_PIN B2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports f_poc_n] ;# J4-26  B35_L10_N POC*
set_property -dict {PACKAGE_PIN L1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports f_phantom_n] ;# J3-44  B34_L1_P, PHANTOM*

## Vectored interrupt lines VI0* to VI7* (open collector, bidirectional).
set_property -dict {PACKAGE_PIN M2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {f_vi_n[0]}] ;# J3-48  B34_L4_N
set_property -dict {PACKAGE_PIN M3  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {f_vi_n[1]}] ;# J3-47  B34_L4_P
set_property -dict {PACKAGE_PIN M1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {f_vi_n[2]}] ;# J3-43  B34_L1_N,
set_property -dict {PACKAGE_PIN N1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {f_vi_n[3]}] ;# J3-41  B34_L3_N,
set_property -dict {PACKAGE_PIN R1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {f_vi_n[4]}] ;# J3-38  B34_L17_P
set_property -dict {PACKAGE_PIN R2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {f_vi_n[5]}] ;# J3-39  B34_L15_N,
set_property -dict {PACKAGE_PIN N2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {f_vi_n[6]}] ;# J3-42  B34_L3_P
set_property -dict {PACKAGE_PIN P2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {f_vi_n[7]}] ;# J3-40  B34_L15_P,

## Disable lines. The FPGA drives the gate of a low side switch: '1' pulls the
## bus line low, '0' releases it. f_dsb_drv pulls ADSB*, SDSB* and DODSB* low
## together (three switches on the card); f_cdsb_drv pulls CDSB* low and is
## released together with HOLD*. The signals are active high, the bus control
## logic (dsb_n, cdsb_n) is active low: the top level inverts them. A pull-down on
## the card keeps the lines released while the FPGA is not configured.
set_property -dict {PACKAGE_PIN D4  IOSTANDARD LVCMOS33} [get_ports f_dsb_drv] ;# J4-29  B35_L11_N
set_property -dict {PACKAGE_PIN A5  IOSTANDARD LVCMOS33} [get_ports f_cdsb_drv] ;# J4-31  B35_L3_N

## Control line outputs (pSYNC, pDBIN, pWR*) to the control line drivers.
## Fast slew rate and 12 mA keep the clock-to-pad delay at the value assumed in
## port-plan.md section 8.
set_property -dict {PACKAGE_PIN A4  IOSTANDARD LVCMOS33 SLEW FAST DRIVE 12} [get_ports f_psync_o] ;# J4-28  B35_L8_P
set_property -dict {PACKAGE_PIN D5  IOSTANDARD LVCMOS33 SLEW FAST DRIVE 12} [get_ports f_pdbin_o] ;# J4-30  B35_L11_P SRCC
set_property -dict {PACKAGE_PIN M4  IOSTANDARD LVCMOS33 SLEW FAST DRIVE 12} [get_ports f_pwr_n_o] ;# J3-36  B34_L16_P,
## The 9 ns strobe budget is clock pin to output pin (TICKOF in port-plan.md
## section 8.2). IOB packing of the strobe registers is applied after synthesis
## in vivado/timing_reports.tcl, and only when the pad is still driven by a flop.
## f_pdbin_o and f_pwr_n_o are constant in the default DMA_CTRL_EN=false build.

## Level-shifter output enables (active low, pulled up to 3.3 V on the card).
## ls_ctl_tx_oe_n enables the control line drivers (pSYNC, pDBIN, pWR*) and is
## switched directly from the raw pHLDA input (combinational path, see the
## timing section at the end).
set_property -dict {PACKAGE_PIN B6  IOSTANDARD LVCMOS33} [get_ports ls_bus_rx_oe_n] ;# J4-33  B35_L2_N
set_property -dict {PACKAGE_PIN C5  IOSTANDARD LVCMOS33} [get_ports ls_di_rx_oe_n] ;# J4-37  B35_L1_N,
set_property -dict {PACKAGE_PIN B7  IOSTANDARD LVCMOS33} [get_ports ls_do_rx_oe_n] ;# J4-34  B35_L2_P
set_property -dict {PACKAGE_PIN E5  IOSTANDARD LVCMOS33 SLEW FAST DRIVE 12} [get_ports ls_di_tx_oe_n] ;# J4-39  B35_L5_N,
set_property -dict {PACKAGE_PIN T4  IOSTANDARD LVCMOS33 SLEW FAST DRIVE 12} [get_ports ls_ctl_tx_oe_n] ;# J3-30  B34_L12_N,

## ---------------------------------------------------------------------------
## Expansion header (3.3 V only, 16 pins), order exp[0] to exp[15]
## ---------------------------------------------------------------------------

## Internal weak pull-ups. Vivado 2022.2 report_io on 22 December 2026 showed
## PULLUP on these pins. Hardware was not checked.
## on the J5 profile "serial v1" lines that float when no adapter is plugged in.
## Source: s100-j5-serial-adapter/pin-profile.md section 3.2 and
## s100-bus-client-fpga/docs/sio2-personality.md ("XDC-Vorschlaege"). PACKAGE_PIN and
## IOSTANDARD are unchanged. Pull-ups added on:
##   exp[1]  RXD1      idle high (mark), the adapter has a 10 kOhm pull-up as well
##   exp[3]  CTS1_N    high = inactive
##   exp[5]  DSR1_N    high = inactive
##   exp[7]  ADP_INT_N high = no event (open drain at the adapter)
##   exp[8]  SCL       I2C idle high, the FPGA only drives 0 or Z (adapter: 4.7 kOhm)
##   exp[9]  SDA       I2C idle high, the FPGA only drives 0 or Z (adapter: 4.7 kOhm)
## No pull-up on:
##   exp[6]  ADP_OE_N  the adapter holds it high (10 kOhm); an additional FPGA pull-up
##                     would only parallel it and does not help without an adapter
##                     (nothing is connected to OE then). sio2-personality.md also says avoid it.
##   exp[0] TXD1, exp[2] RTS1_N, exp[10] LED_TX, exp[11] LED_RX  outputs (driven)
##   exp[4] AUX_RSV, exp[12]..exp[15] channel 2  reserved, not read by the design
## Not added: set_input_delay/set_output_delay for these asynchronous serial lines;
## they stay covered by the set_false_path statements at the end of this file.
## The pin state before the end of configuration is not controlled by these
## properties (PUDC_B of the module is not checked).
## DRIVE/SLEW are not set (Vivado default); open point, see vivado/USER_RUN_CHECKLIST.md.

set_property -dict {PACKAGE_PIN K2  IOSTANDARD LVCMOS33} [get_ports {exp[0]}] ;# J4-4  B35_L23_P
set_property -dict {PACKAGE_PIN H2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {exp[1]}] ;# J4-8  B35_L15_P
set_property -dict {PACKAGE_PIN K1  IOSTANDARD LVCMOS33} [get_ports {exp[2]}] ;# J4-3  B35_L23_N
set_property -dict {PACKAGE_PIN F4  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {exp[3]}] ;# J4-10  B35_L13_P MRCC
set_property -dict {PACKAGE_PIN E3  IOSTANDARD LVCMOS33} [get_ports {exp[4]}] ;# J4-12  B35_L12_P MRCC
set_property -dict {PACKAGE_PIN G2  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {exp[5]}] ;# J4-7  B35_L15_N
set_property -dict {PACKAGE_PIN F3  IOSTANDARD LVCMOS33} [get_ports {exp[6]}] ;# J4-9  B35_L13_N
set_property -dict {PACKAGE_PIN D3  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {exp[7]}] ;# J4-11  B35_L12_N
set_property -dict {PACKAGE_PIN J3  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {exp[8]}] ;# J4-13  B35_L22_P,
set_property -dict {PACKAGE_PIN G1  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {exp[9]}] ;# J4-15  B35_L17_N,
set_property -dict {PACKAGE_PIN E1  IOSTANDARD LVCMOS33} [get_ports {exp[10]}] ;# J4-17  B35_L18_N,
set_property -dict {PACKAGE_PIN D2  IOSTANDARD LVCMOS33} [get_ports {exp[11]}] ;# J4-19  B35_L14_N
set_property -dict {PACKAGE_PIN C2  IOSTANDARD LVCMOS33} [get_ports {exp[12]}] ;# J4-21  B35_L16_P
set_property -dict {PACKAGE_PIN A1  IOSTANDARD LVCMOS33} [get_ports {exp[13]}] ;# J4-23  B35_L9_N
set_property -dict {PACKAGE_PIN B3  IOSTANDARD LVCMOS33} [get_ports {exp[14]}] ;# J4-25  B35_L10_P
set_property -dict {PACKAGE_PIN A3  IOSTANDARD LVCMOS33} [get_ports {exp[15]}] ;# J4-27  B35_L8_N

## ---------------------------------------------------------------------------
## Timing: the S-100 bus is asynchronous to the 100 MHz clock. Bus signals are
## synchronized in logic; the constraints only exclude them from timing analysis.
## ---------------------------------------------------------------------------
set_false_path -from [get_ports {f_* exp[*]}] -to [all_registers]
## The three strobes are checked instead of being excluded.
## Budget: clock pin to pad of at most 9.000 ns, that is set_output_delay -max 1.000
## on the 10 ns clock. port-plan.md section 8.2 gives 8.09 ns (TICKOF based, 12 mA
## fast): TICKOF is clock input pin to output pin, so the 9 ns limit applies to
## this 100 MHz clock. The 0.9 ns above 8.09 ns is reserve, not a derived value.
## No -min value is set: there is no documented hold requirement for these pins.
## Vivado 2022.2 XDC does not accept remove_from_collection, so the false-path
## destinations are listed without the three strobe ports.
set_false_path -from [all_registers] -to [get_ports {led f_a[*] f_d[*] f_sout f_sinp f_smemr f_swo_n f_rdy f_xrdy f_int_n f_hold_n f_reset_n f_slave_clr_n f_poc_n f_phantom_n f_vi_n[*] f_dsb_drv f_cdsb_drv ls_dma_tx_oe_n ls_do_tx_oe_n ls_bus_rx_oe_n ls_di_rx_oe_n ls_do_rx_oe_n ls_di_tx_oe_n ls_ctl_tx_oe_n ui_sck ui_latch ui_mosi exp[*]}]
set_output_delay -clock clk_100mhz -max 1.000 [get_ports {f_psync_o f_pdbin_o f_pwr_n_o}]

## Two combinational paths are deliberate and must not be left unconstrained:
##   f_pdbin  -> ls_di_tx_oe_n  (slave read: data on the bus within 70 ns of pDBIN)
##   f_phlda  -> ls_ctl_tx_oe_n (take over of pSYNC/pDBIN/pWR* without a gap)
## The limits below are planning values. On 22 December 2026 Vivado 2022.2
## measured f_pdbin to ls_di_tx_oe_n under 12 ns on every client build.
## f_phlda to ls_ctl_tx_oe_n had no path, because ls_ctl_tx_oe_n was constant 1.
## See vivado/REMAINING_CHECKS.md. The pad to pad delay inside the FPGA must
## be small against the 70 ns budget of port-plan.md section 8.
set_max_delay -from [get_ports f_pdbin] -to [get_ports ls_di_tx_oe_n]  12.000
set_max_delay -from [get_ports f_phlda] -to [get_ports ls_ctl_tx_oe_n] 12.000

## f_phlda is the second input of the same expression as f_pdbin, so it needs
## the same limit as f_pdbin above. 12.000 ns is the existing planning value,
## not a derived one. On 22 December 2026 Vivado 2022.2 measured this path
## under 12 ns on every client build. See vivado/REMAINING_CHECKS.md.
set_max_delay -from [get_ports f_phlda] -to [get_ports ls_di_tx_oe_n] 12.000

## ASYNC_REG on the synchronizer flops (two stages each: *_meta and *_s in
## personality_ram4a4.vhdl, *_sync in s100_client_main.vhdl). Keeps the stages
## together, stops synthesis from merging or moving them, and lets report_cdc
## recognize the chains. Vivado 2022.2 XDC does not accept foreach, so each
## group is named here.
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *pdbin_meta_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *pdbin_s_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *pwr_meta_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *pwr_s_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *mwrt_meta_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *mwrt_s_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *phantom_meta_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *phantom_s_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *smemr_meta_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *smemr_s_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *sout_meta_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *sout_s_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *sinp_meta_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *sinp_s_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *sinta_meta_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *sinta_s_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *reset_sync_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *poc_sync_reg*]
set_property ASYNC_REG TRUE [get_cells -hierarchical -quiet *slave_clr_sync_reg*]
