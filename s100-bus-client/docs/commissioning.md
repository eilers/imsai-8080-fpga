# Commissioning the revision 2 client card

Step-by-step checks for the S-100 client card in `s100-bus-client`. Do the steps in order. A later step assumes the earlier ones passed. Record the date, the bitstream generics, and the measured values.

This plan does not replace the schematic checks. The bus hand-over rules are in [port-plan.md](port-plan.md), section 8.4. The processor board has its own bring-up list in [s100-bus-master/MANUAL.md](../../s100-bus-master/MANUAL.md), chapter "Testing the demo".

Abbreviations: **CP-A** = IMSAI front panel, revision 4; **DMA** = Direct Memory Access (the client borrows the bus and runs its own cycle); **FPGA** = Field Programmable Gate Array; **MWRT** = Memory Write strobe, pin 68, formed by the CP-A; **pHLDA** = hold acknowledge, pin 26; **HOLD\*** = hold request, pin 74, active low; **XRDY** = front-panel ready, pin 3; **DO** = data out; **DI** = data in.

## 1. Before the card is plugged in

1. Backplane alone, as in the processor-board manual: rails, terminator at 2.7 V, jumpers.
2. Processor board alone: the demo counts, STOP freezes the lamps, RUN continues, DEPOSIT writes when a memory card is fitted. Leave the processor board's JP1 open. The CP-A drives MWRT.
3. Client card unpowered, continuity: `F_MWRT` reaches the FPGA only through the receive translator `U11` (74LVC245A, direction and enable tied to ground). The card has no driver for pin 68.

## 2. Power, with the FPGA not yet driving the bus

1. Plug in the client card. Switch on. Measure +8 V at the slot, then +5 V and +3.3 V on the card.
2. While the FPGA configures, address, data, and control drivers of the client stay off. The pull-ups on the translator enables hold those enables high.
3. Load the slave bitstream (`DMA_CTRL_EN` = false). The processor demo must still count. The client must not disturb STOP, RUN, or DEPOSIT.

## 3. Client as a slave

1. Read a byte the processor wrote, and write a byte the processor can read back, in the address window of the fitted personality.
2. An output-port cycle (`sOUT` high) must not write the client memory.
3. Press STOP during a fetch. The lamps freeze. The client must not drive DI. Press RUN.

## 4. Client as a DMA master

These steps need a bitstream with `DMA_CTRL_EN` = true, and a processor that can execute `OUT`. The address-counting demo on the processor board cannot write the DMA ports. The test controller uses ports F8h to FBh: F8h and F9h set the address, FAh the write byte, FBh bit 1 starts the cycle and bit 0 selects write.

1. With the processor running, start one DMA read and one DMA write. The processor count pauses for the hand-over and then continues.
2. A DMA write must pulse MWRT on pin 68. The pulse comes from the CP-A, not from the client. Confirm on the analyser that pin 68 follows the client's `pWR*` while `sOUT` is low, and that the client pin `F_MWRT` only listens.
3. Address and data of the DMA write stay valid until MWRT has fallen. The fitted CP-A has `U25` = 74LS00 and ends MWRT at most 58 ns after `pWR*` rises (25 °C datasheet maximum, with `U24` = N8T97). The client holds about 130 ns after `pWR*`.
4. Press STOP, then start a DMA request. The processor stays in the wait state and does not raise pHLDA until RUN. After RUN the cycle finishes and the hand-over proceeds. HOLD\* stays low for the whole wait.

## 5. Status lines during DMA (port-plan point C)

The client places status word 82h on a DMA read and 00h on a DMA write. Bit DO5 (M1) stays 0, otherwise the CP-A STOP switch would hold the DMA cycle. In DMA the client drives sM1 (pin 44), sHLTA (pin 48), sINTA (pin 96), and sSTACK (pin 98) low.

Do this with the processor stopped or running, one DMA read and one DMA write:

1. On the CP-A, the M1 lamp stays dark for the DMA cycle. Pin 47 (sMEMR) is high on the read and low on the write. Pin 97 (sWO\*) is low on the write and high on the read.
2. Pins 44, 48, 96, and 98 read low (below 0.4 V) while the client owns the bus. They do not sit at the terminator level of about 2.7 V.
3. Note any other card or lamp on the bus that treats sM1, sHLTA, or sSTACK as true when the line floats. Such a card would see a false status in the hand-over gap if the client did not drive these lines. The CP-A uses pin 98 only as a lamp.
4. After the hand-over, the processor status lamps follow the processor again.

## 6. Gap at the take-over (port-plan point D)

The processor board switches address, status, data, and the control lines off together with pHLDA. The client enables its control drivers from the raw pHLDA pin, with idle levels already set: pSYNC low, pDBIN low, pWR\* high. The simulation shows about 22 ns in which pSYNC and pDBIN are driven by neither side. pWR\* stays high in that gap, so the CP-A does not form MWRT.

Measure on the installed machine, one take-over, with the oscilloscope or a logic analyser of at least 100 MHz sample rate:

1. Probe pHLDA (pin 26), pSYNC (pin 76), pDBIN (pin 78), and pWR\* (pin 77). Trigger on the rising edge of pHLDA.
2. Record the time from pHLDA rising until the client drives pSYNC and pDBIN low. The planning estimate is about 40 ns.
3. In that gap, pSYNC and pDBIN must stay below the switching threshold of the cards on the bus. A rise toward the terminator level of 2.7 V means the gap is too long for this backplane.
4. pWR\* must stay high for the whole gap.
5. Repeat the measurement for the give-back: after pHLDA falls, pSYNC and pDBIN must not float before the processor drives them again.

## 7. Still open after these steps

- Output drive and slew of the translator enables and of the address and data pads that still use the Vivado default.
- Crosstalk of the fast FPGA edges at the level translators.
- The MWRT delay of the fitted CP-A. `U25` is marked 74LS00, and the hold-time calculation uses the 58 ns datasheet maximum. That delay has not been measured.

The FSM (Finite State Machine) encodings were read from the synthesis log. A Vivado 2022.2 synthesis-only client run on commit `53efd41`, with `ENABLE_SIO2=true`, `ADP_FORCE_ENABLE=true`, and `DMA_CTRL_EN=true`, exited 0. `client_vivado.log` records `own_reg`, `state_reg`, and `ui_state_reg` as one-hot, and `rx_state_reg`, `tx_state_reg`, and `gen_dma_ctrl.dma_sm_reg` as sequential. `prof` is requested as `one_hot` in the VHDL (VHSIC Hardware Description Language; VHSIC = Very High Speed Integrated Circuit) source, but Vivado did not infer or encode `prof` as an FSM, so that attribute is unconfirmed. The same result is in [port-plan.md](port-plan.md), finding 5.
